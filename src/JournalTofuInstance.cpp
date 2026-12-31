/*
 * mod-forever-journal, Tofu Worldview fork: the numbers of a boss, a rare, or a world boss in the mode picked, and what the number of players does to them. Addon side: the instance page, World Bosses, and Rares.
 *
 *   INSN:<req>:<instance>:<boss>:<variant> -> INSNR:<req>:<rows>, INSND rows, INSNE: a fight's numbers
 *   INSC:<req>:<creature>                  -> the same for a world boss or a rare, by itself
 *   INSA:<req>:<creature>                  -> its abilities, rows as AD's (JournalIndex.cpp, HandleAbilities)
 *   INSL:<req>:<creature>                  -> its loot, rows as LD's (HandleLoot), boss 0
 *   INSG:<req>:<instance>:<variant>        -> INSGR:<req>:<players now>:<1 inside>:<made for>:<lets in>:<1 scales>, INSGD rows <players>,<health>,<damage>,<mana> in thousandths, INSGE
 *   INSF:<req>:<instance>:<boss>:<variant> -> INSFR:<req>:<rows>, INSFD rows, INSFE: when a fight's creatures do what
 *   INSW:<req>:<creature>                  -> the same for a world boss or a rare
 *   INSP and INST: JournalTofuInstancePlaces.cpp
 *
 * Rows of INSN and INSC. Every number is the stock one, for the players the mode is made for; the addon multiplies with INSG's.
 *   C,<creature>,<lowest level>,<highest level>,<health>,<mana>,<armor>,<hit from>,<hit to>,<ms between hits>,<school mask>,<1 also hits with the off hand>,<1 an add>,<name>
 *   R,<creature>,<school 1 to 6>,<resistance>
 *   I,<creature>,<mechanics, bit = enum Mechanics, up to 31>,<others, OTHER_* below>,<school mask>      only when there is one
 *   D,<creature>,<spell>,<kind>,<from>,<to>,<school mask>,<ms between ticks>,<ms it lasts>,<radius in yards>,<1 follows the group>
 * Health, mana, armor, and hits are those of the highest level. Hits and damage are before armor and resistance. <spell> is the ability the addon lists, also when a spell that one triggers does it.
 * Rows of INSF and INSW. <spell> and <spells> (with / between, or -) are abilities the addon lists; what isn't known has no row or -.
 *   T,<creature>,<spell>,<first use from>,<to>,<next use from>,<to>        ms from the pull, and between two uses; 0 for a next use: only once
 *   M,<creature>,<health percentage>,<spells it casts or starts then>       from high to low
 *   H,<creature>,<phase>,<health percentage it starts at, or ->,<name>,<spells>,<what starts or ends it, or ->        bosses whose phases are written by hand (mod_forever_journal_tofu_dungeon_phase); they say more than M, which such a boss has too
 * Timers and marks are read in the boss scripts by tools/extract_script_fights.py, and in SmartAI at startup.
 * Kinds of D: d damage, t damage of each tick, w a weapon hit, p percent of the target's maximum health, q the same each tick, s to whoever hits the creature, h healing, i healing of each tick, k kills at once.
 *
 * The numbers are worked out the way the core does it: Creature::SelectLevel and Creature::CalculateMinMaxDamage for the creature, SpellEffectInfo::CalcValue and Spell::EffectWeaponDmg for spells. What a C++ script decides at run time is not in them.
 *
 * Released under the MIT License.
 */

#include "JournalTofuInstance.h"
#include "Journal.h"
#include "JournalTofu.h"

#include "Creature.h"
#include "CreatureData.h"
#include "DBCStores.h"
#include "Group.h"
#include "Map.h"
#include "ObjectMgr.h"
#include "Player.h"
#include "SpellInfo.h"
#include "SpellMgr.h"
#include "StringFormat.h"
#include "World.h"
#include <algorithm>
#include <cmath>
#include <unordered_set>

#if __has_include("DynamicScaling.h")
#include "DynamicScaling.h"
#define TOFU_JOURNAL_HAS_SCALING 1
#endif

namespace Journal
{
namespace
{
    using Args = std::vector<std::string_view>;

    constexpr uint32 OTHER_TAUNT = 1;
    constexpr uint32 OTHER_KNOCKBACK = 2;
    constexpr uint32 OTHER_PULL = 4;
    constexpr uint32 OTHER_INTERRUPT = 8;
    constexpr uint32 OTHER_AREA = 16;

    // A triggered spell may trigger another; no real ability goes deeper.
    constexpr uint32 MAX_DEPTH = 3;
    constexpr std::size_t MAX_PARTS = 5;

    // ---- the creature ---------------------------------------------------------------------------

    struct Hit
    {
        float low = 0.0f;
        float high = 0.0f;
    };

    float HealthRate(uint32 rank)
    {
        switch (rank)
        {
            case CREATURE_ELITE_NORMAL: return sWorld->getRate(RATE_CREATURE_NORMAL_HP);
            case CREATURE_ELITE_RAREELITE: return sWorld->getRate(RATE_CREATURE_ELITE_RAREELITE_HP);
            case CREATURE_ELITE_WORLDBOSS: return sWorld->getRate(RATE_CREATURE_ELITE_WORLDBOSS_HP);
            case CREATURE_ELITE_RARE: return sWorld->getRate(RATE_CREATURE_ELITE_RARE_HP);
            default: return sWorld->getRate(RATE_CREATURE_ELITE_ELITE_HP);
        }
    }

    float SpellRate(uint32 rank)
    {
        switch (rank)
        {
            case CREATURE_ELITE_NORMAL: return sWorld->getRate(RATE_CREATURE_NORMAL_SPELLDAMAGE);
            case CREATURE_ELITE_RAREELITE: return sWorld->getRate(RATE_CREATURE_ELITE_RAREELITE_SPELLDAMAGE);
            case CREATURE_ELITE_WORLDBOSS: return sWorld->getRate(RATE_CREATURE_ELITE_WORLDBOSS_SPELLDAMAGE);
            case CREATURE_ELITE_RARE: return sWorld->getRate(RATE_CREATURE_ELITE_RARE_SPELLDAMAGE);
            default: return sWorld->getRate(RATE_CREATURE_ELITE_ELITE_SPELLDAMAGE);
        }
    }

    // DamageModifier already holds the realm's rate (ObjectMgr::CheckCreatureTemplate).
    Hit HitOf(CreatureTemplate const* t, CreatureBaseStats const* stats)
    {
        float const base = stats->GenerateBaseDamage(t);
        float const power = float(stats->AttackPower) / 14.0f * t->BaseVariance;
        float const times = t->DamageModifier * float(t->BaseAttackTime) / 1000.0f;
        return { (base + power) * times, (base * 1.5f + power) * times };
    }

    // An aura a creature can't get stands for the mechanic players know it by.
    uint32 MechanicOf(AuraType aura)
    {
        switch (aura)
        {
            case SPELL_AURA_MOD_CONFUSE: return MECHANIC_DISORIENTED;
            case SPELL_AURA_MOD_CHARM: return MECHANIC_CHARM;
            case SPELL_AURA_MOD_FEAR: return MECHANIC_FEAR;
            case SPELL_AURA_MOD_STUN: return MECHANIC_STUN;
            case SPELL_AURA_MOD_ROOT: return MECHANIC_ROOT;
            case SPELL_AURA_MOD_SILENCE:
            case SPELL_AURA_MOD_PACIFY_SILENCE: return MECHANIC_SILENCE;
            case SPELL_AURA_MOD_DECREASE_SPEED: return MECHANIC_SNARE;
            case SPELL_AURA_MOD_DISARM: return MECHANIC_DISARM;
            default: return MECHANIC_NONE;
        }
    }

    std::string ImmunityRow(uint32 base, CreatureTemplate const* t)
    {
        uint32 mechanics = 0;
        uint32 others = 0;
        uint32 schools = 0;
        if (t->HasFlagsExtra(CREATURE_FLAG_EXTRA_NO_TAUNT))
            others |= OTHER_TAUNT;
        if (t->HasFlagsExtra(CREATURE_FLAG_EXTRA_IMMUNITY_KNOCKBACK))
            others |= OTHER_KNOCKBACK;
        if (t->HasFlagsExtra(CREATURE_FLAG_EXTRA_AVOID_AOE))
            others |= OTHER_AREA;
        if (CreatureImmunities const* immune = sSpellMgr->GetCreatureImmunities(t->CreatureImmunitiesId))
        {
            schools = uint32(immune->School.to_ulong());
            for (uint32 m = 1; m < 32; ++m)
                if (immune->Mechanic[m])
                    mechanics |= 1u << m;
            if (immune->Mechanic[MECHANIC_TAUNTED])
                others |= OTHER_TAUNT;
            if (immune->Mechanic[MECHANIC_INTERRUPT])
                others |= OTHER_INTERRUPT;
            if (immune->ImmuneAoE)
                others |= OTHER_AREA;
            for (SpellEffects effect : immune->Effect)
                switch (effect)
                {
                    case SPELL_EFFECT_ATTACK_ME: others |= OTHER_TAUNT; break;
                    case SPELL_EFFECT_KNOCK_BACK:
                    case SPELL_EFFECT_KNOCK_BACK_DEST: others |= OTHER_KNOCKBACK; break;
                    case SPELL_EFFECT_PULL_TOWARDS:
                    case SPELL_EFFECT_PULL_TOWARDS_DEST: others |= OTHER_PULL; break;
                    case SPELL_EFFECT_INTERRUPT_CAST: others |= OTHER_INTERRUPT; break;
                    default: break;
                }
            for (AuraType aura : immune->Aura)
            {
                if (aura == SPELL_AURA_MOD_TAUNT)
                    others |= OTHER_TAUNT;
                else if (uint32 mechanic = MechanicOf(aura))
                    mechanics |= 1u << mechanic;
            }
        }
        if (!mechanics && !others && !schools)
            return "";
        return Acore::StringFormat("I,{},{},{},{}", base, mechanics, others, schools);
    }

    // ---- its spells -----------------------------------------------------------------------------

    struct Part
    {
        char kind = 'd';
        int32 low = 0;
        int32 high = 0;
        uint32 school = 0;
        uint32 every = 0;
        uint32 lasts = 0;
        uint32 radius = 0;
        bool scales = true;

        bool operator==(Part const&) const = default;
    };

    struct Caster
    {
        CreatureTemplate const* creature = nullptr;
        CreatureBaseStats const* stats = nullptr;
        Hit hit;
    };

    // An effect whose amount grows with the creature's level (SpellEffectInfo::CalcValue).
    bool GrowsWithLevel(SpellInfo const* spell, SpellEffectInfo const& effect)
    {
        if (!spell->HasAttribute(SPELL_ATTR0_SCALES_WITH_CREATURE_LEVEL))
            return false;
        if (SpellInfo const* next = sSpellMgr->GetSpellInfo(effect.TriggerSpell))
            if (next->HasAttribute(SPELL_ATTR0_SCALES_WITH_CREATURE_LEVEL))
                return false;
        switch (effect.Effect)
        {
            case SPELL_EFFECT_SCHOOL_DAMAGE:
            case SPELL_EFFECT_HEALTH_LEECH:
            case SPELL_EFFECT_HEAL:
            case SPELL_EFFECT_WEAPON_DAMAGE:
            case SPELL_EFFECT_NORMALIZED_WEAPON_DMG:
            case SPELL_EFFECT_FORCE_CAST_WITH_VALUE:
            case SPELL_EFFECT_TRIGGER_SPELL_WITH_VALUE:
            case SPELL_EFFECT_TRIGGER_MISSILE_SPELL_WITH_VALUE:
                return true;
            default:
                break;
        }
        switch (effect.ApplyAuraName)
        {
            case SPELL_AURA_PERIODIC_DAMAGE:
            case SPELL_AURA_PERIODIC_HEAL:
            case SPELL_AURA_DAMAGE_SHIELD:
            case SPELL_AURA_PERIODIC_LEECH:
            case SPELL_AURA_PERIODIC_TRIGGER_SPELL_WITH_VALUE:
                return true;
            default:
                return false;
        }
    }

    struct Range
    {
        int32 low = 0;
        int32 high = 0;
    };

    // What an effect's amount can come to for this creature. given: the amount a spell passed on to the one it triggers.
    Range AmountOf(Caster const& caster, SpellInfo const* spell, SpellEffectInfo const& effect, Range const* given)
    {
        if (given)
            return *given;
        int32 const own = int32(caster.creature->maxlevel);
        float points = float(effect.BasePoints);
        if (effect.RealPointsPerLevel != 0.0f)
        {
            int32 level = own;
            if (spell->MaxLevel > 0 && level > int32(spell->MaxLevel))
                level = int32(spell->MaxLevel);
            else if (level < int32(spell->BaseLevel))
                level = int32(spell->BaseLevel);
            level -= int32(std::max(spell->BaseLevel, spell->SpellLevel));
            points += float(int32(float(level) * effect.RealPointsPerLevel));
        }
        float low = points + float(effect.DieSides ? std::min(1, effect.DieSides) : 0);
        float high = points + float(effect.DieSides ? std::max(1, effect.DieSides) : 0);
        if (effect.RealPointsPerLevel == 0.0f && spell->SpellLevel && int32(spell->SpellLevel) != own && GrowsWithLevel(spell, effect))
            if (CreatureBaseStats const* then = sObjectMgr->GetCreatureBaseStats(uint8(spell->SpellLevel), uint8(caster.creature->unit_class)))
            {
                float const at = then->GenerateBaseDamage(caster.creature);
                if (at > 0.0f)
                {
                    low *= caster.stats->GenerateBaseDamage(caster.creature) / at;
                    high *= caster.stats->GenerateBaseDamage(caster.creature) / at;
                }
            }
        return { int32(low), int32(high) };
    }

    uint32 RadiusOf(SpellEffectInfo const& effect)
    {
        if (!effect.HasRadius() || !(effect.IsTargetingArea() || effect.IsAreaAuraEffect()))
            return 0;
        return uint32(std::lround(std::max(0.0f, effect.CalcRadius())));
    }

    // What a spell and those it triggers do, in their order. every: the ms between two casts when an aura repeats this spell, else 0.
    void Collect(Caster const& caster, SpellInfo const* spell, Range const* given, uint32 every, uint32 lasts, uint32 depth, std::unordered_set<uint32>& seen, std::vector<Part>& into)
    {
        if (!spell || depth > MAX_DEPTH || !seen.insert(spell->Id).second)
            return;

        uint32 const school = spell->SchoolMask;
        uint32 const duration = uint32(std::max<int32>(0, spell->GetMaxDuration()));
        float const rate = spell->HasAttribute(SPELL_ATTR3_IGNORE_CASTER_MODIFIERS) ? 1.0f : SpellRate(caster.creature->rank);
        auto add = [&](Part part)
        {
            if (part.kind != 'k' && part.high <= 1) // the point a scripted spell keeps in its data
                return;
            part.low = std::max(part.low, 0);
            if (into.size() < MAX_PARTS && std::find(into.begin(), into.end(), part) == into.end())
                into.push_back(part);
        };
        auto rated = [&](Range r) { return Range{ int32(float(r.low) * rate), int32(float(r.high) * rate) }; };

        // Every weapon effect of a spell is one hit: percent and bonus in the order they stand in, the bonus the sum of them all (Spell::EffectWeaponDmg).
        bool weapon = false;
        uint32 weaponRadius = 0;
        Range bonus;
        float percent = 1.0f;
        for (SpellEffectInfo const& effect : spell->GetEffects())
        {
            Range const r = AmountOf(caster, spell, effect, given);
            switch (effect.Effect)
            {
                case SPELL_EFFECT_WEAPON_DAMAGE:
                case SPELL_EFFECT_WEAPON_DAMAGE_NOSCHOOL:
                case SPELL_EFFECT_NORMALIZED_WEAPON_DMG:
                    bonus.low += r.low;
                    bonus.high += r.high;
                    break;
                case SPELL_EFFECT_WEAPON_PERCENT_DAMAGE:
                    percent *= float(r.high) / 100.0f;
                    break;
                default:
                    continue;
            }
            weapon = true;
            weaponRadius = std::max(weaponRadius, RadiusOf(effect));
        }
        if (weapon)
        {
            float low = caster.hit.low;
            float high = caster.hit.high;
            for (SpellEffectInfo const& effect : spell->GetEffects())
                switch (effect.Effect)
                {
                    case SPELL_EFFECT_WEAPON_DAMAGE:
                    case SPELL_EFFECT_WEAPON_DAMAGE_NOSCHOOL:
                    case SPELL_EFFECT_NORMALIZED_WEAPON_DMG:
                        low += float(bonus.low);
                        high += float(bonus.high);
                        break;
                    case SPELL_EFFECT_WEAPON_PERCENT_DAMAGE:
                        low *= percent;
                        high *= percent;
                        break;
                    default:
                        break;
                }
            add({ 'w', int32(low), int32(high), school, every, every ? lasts : 0, weaponRadius, true });
        }

        for (SpellEffectInfo const& effect : spell->GetEffects())
        {
            if (Abilities::HarmsOnlyCaster(effect))
                continue;
            Range const r = AmountOf(caster, spell, effect, given);
            uint32 const radius = RadiusOf(effect);
            SpellInfo const* next = effect.TriggerSpell ? sSpellMgr->GetSpellInfo(effect.TriggerSpell) : nullptr;
            switch (effect.Effect)
            {
                case SPELL_EFFECT_SCHOOL_DAMAGE:
                case SPELL_EFFECT_HEALTH_LEECH:
                {
                    Range const d = rated(r);
                    add({ every ? 't' : 'd', d.low, d.high, school, every, every ? lasts : 0, radius, true });
                    break;
                }
                case SPELL_EFFECT_HEAL:
                    add({ 'h', r.low, r.high, school, every, every ? lasts : 0, radius, false });
                    break;
                case SPELL_EFFECT_INSTAKILL:
                    add({ 'k', 0, 0, school, 0, 0, radius, false });
                    break;
                case SPELL_EFFECT_TRIGGER_SPELL:
                case SPELL_EFFECT_TRIGGER_SPELL_2:
                case SPELL_EFFECT_TRIGGER_MISSILE:
                case SPELL_EFFECT_FORCE_CAST:
                case SPELL_EFFECT_FORCE_CAST_2:
                    Collect(caster, next, nullptr, every, lasts, depth + 1, seen, into);
                    break;
                case SPELL_EFFECT_TRIGGER_SPELL_WITH_VALUE:
                case SPELL_EFFECT_TRIGGER_MISSILE_SPELL_WITH_VALUE:
                case SPELL_EFFECT_FORCE_CAST_WITH_VALUE:
                    Collect(caster, next, &r, every, lasts, depth + 1, seen, into);
                    break;
                default:
                    break;
            }
            if (!effect.IsAura())
                continue;
            switch (effect.ApplyAuraName)
            {
                case SPELL_AURA_PERIODIC_DAMAGE:
                case SPELL_AURA_PERIODIC_LEECH:
                {
                    Range const d = rated(r);
                    add({ 't', d.low, d.high, school, effect.Amplitude, duration, radius, true });
                    break;
                }
                case SPELL_AURA_PERIODIC_DAMAGE_PERCENT:
                    add({ effect.Amplitude ? 'q' : 'p', r.low, r.high, school, effect.Amplitude, duration, radius, true });
                    break;
                case SPELL_AURA_PERIODIC_HEAL:
                    add({ 'i', r.low, r.high, school, effect.Amplitude, duration, radius, true });
                    break;
                case SPELL_AURA_DAMAGE_SHIELD:
                {
                    Range const d = rated(r);
                    add({ 's', d.low, d.high, school, 0, duration, radius, false });
                    break;
                }
                case SPELL_AURA_PERIODIC_TRIGGER_SPELL:
                    Collect(caster, next, nullptr, effect.Amplitude, duration, depth + 1, seen, into);
                    break;
                case SPELL_AURA_PERIODIC_TRIGGER_SPELL_WITH_VALUE:
                    Collect(caster, next, &r, effect.Amplitude, duration, depth + 1, seen, into);
                    break;
                default:
                    break;
            }
        }
    }

    std::vector<std::string> NumberRows(std::vector<Index::Fighter> const& fighters, uint8 difficulty)
    {
        std::vector<std::string> rows;
        for (Index::Fighter const& f : fighters)
        {
            CreatureTemplate const* t = f.creature;
            CreatureBaseStats const* stats = sObjectMgr->GetCreatureBaseStats(t->maxlevel, uint8(t->unit_class));
            if (!stats)
                continue;
            Caster const caster{ t, stats, HitOf(t, stats) };
            uint32 const health = uint32(float(std::max<uint32>(1, stats->GenerateHealth(t))) * HealthRate(t->rank));
            rows.push_back(Acore::StringFormat("C,{},{},{},{},{},{},{},{},{},{},{},{},{}", f.base, std::min(t->minlevel, t->maxlevel), t->maxlevel, health, stats->GenerateMana(t), uint32(stats->GenerateArmor(t)), uint32(caster.hit.low), uint32(caster.hit.high), t->BaseAttackTime, 1u << t->dmgschool, t->HasFlagsExtra(CREATURE_FLAG_EXTRA_USE_OFFHAND_ATTACK) ? 1 : 0, f.add ? 1 : 0, Escape(t->Name, 60)));
            for (uint32 school = SPELL_SCHOOL_HOLY; school < MAX_SPELL_SCHOOL; ++school)
                if (t->resistance[school])
                    rows.push_back(Acore::StringFormat("R,{},{},{}", f.base, school, t->resistance[school]));
            if (std::string row = ImmunityRow(f.base, t); !row.empty())
                rows.push_back(std::move(row));
            for (Abilities::Ability const& a : Abilities::For(f.base, difficulty))
            {
                std::unordered_set<uint32> seen;
                std::vector<Part> parts;
                Collect(caster, sSpellMgr->GetSpellInfo(a.spell), nullptr, 0, 0, 0, seen, parts);
                for (Part const& p : parts)
                    rows.push_back(Acore::StringFormat("D,{},{},{},{},{},{},{},{},{},{}", f.base, a.spell, p.kind, p.low, p.high, p.school, p.every, p.lasts, p.radius, p.scales ? 1 : 0));
            }
        }
        return rows;
    }

    // ---- when it does what ------------------------------------------------------------------------

    std::string Joined(std::vector<uint32> const& spells)
    {
        std::string out;
        for (uint32 spell : spells)
            out += (out.empty() ? "" : "/") + std::to_string(spell);
        return out.empty() ? "-" : out;
    }

    std::vector<std::string> TimingRows(std::vector<Index::Fighter> const& fighters, uint8 difficulty)
    {
        auto range = [](uint32 from, uint32 to) { return from == Abilities::UNKNOWN ? std::string("-,-") : Acore::StringFormat("{},{}", from, to); };
        std::vector<std::string> rows;
        for (Index::Fighter const& f : fighters)
        {
            Abilities::Timing const timing = Abilities::TimingOf(f.base, difficulty);
            for (Abilities::Timer const& t : timing.timers)
                rows.push_back(Acore::StringFormat("T,{},{},{},{}", f.base, t.spell, range(t.firstMin, t.firstMax), range(t.againMin, t.againMax)));
            for (Abilities::Mark const& m : timing.marks)
                rows.push_back(Acore::StringFormat("M,{},{},{}", f.base, m.health, Joined(m.spells)));
            for (Abilities::Phase const& p : timing.phases)
                rows.push_back(Acore::StringFormat("H,{},{},{},{},{},{}", f.base, p.number, p.health ? std::to_string(p.health) : std::string("-"), Escape(p.name, 60), Joined(p.spells), Escape(p.note, 120)));
        }
        return rows;
    }

    // ---- the number of players ------------------------------------------------------------------

    struct Factors
    {
        float health = 1.0f;
        float damage = 1.0f;
        float mana = 1.0f;
    };

    // What mod-dynamic-scaling makes of a boss with this many players, as its ComputeMultipliers does; false when it leaves the mode alone.
    bool ScaleOf([[maybe_unused]] Index::Mode const& mode, [[maybe_unused]] uint32 players, [[maybe_unused]] Factors& out)
    {
#ifdef TOFU_JOURNAL_HAS_SCALING
        DSConfig const& config = sDynamicScaling->Config();
        if (!config.enable || !config.instanceEnable || (mode.raid && !config.instanceIncludeRaids) || (!mode.raid && mode.difficulty == DUNGEON_DIFFICULTY_HEROIC && !config.instanceIncludeHeroics))
            return false;
        InstanceScalingRow const* row = sDynamicScaling->FindInstanceRow(mode.map, mode.difficulty);
        if ((row && row->mode != ScalingMode::Default ? row->mode : config.instanceDefaultMode) != ScalingMode::Advanced)
            return false;
        uint8 expected = row && row->expectedPlayers ? row->expectedPlayers : mode.players;
        if (!expected)
            expected = 5;
        float const boss = config.advancedBossMult;
        out.health = sDynamicScaling->AdvancedMultiplier(config.advancedHealthFloor, players, expected, true) * (row ? row->healthMult : 1.0f) * config.advancedHealthMult * boss;
        out.damage = sDynamicScaling->AdvancedMultiplier(config.advancedDamageFloor, players, expected, true) * (row ? row->damageMult : 1.0f) * config.advancedDamageMult * boss;
        out.mana = sDynamicScaling->AdvancedMultiplier(config.advancedManaFloor, players, expected, true) * (row ? row->manaMult : 1.0f);
        return true;
#else
        return false;
#endif
    }

    // Inside the instance everyone in there, else the player's group: those online, bots too. Game masters never count, as in mod-dynamic-scaling.
    uint32 PlayersNow(Player* player, uint32 mapId, bool& inside)
    {
        uint32 count = 0;
        Map* map = player->FindMap();
        inside = map && map->GetId() == mapId && map->IsDungeon();
        if (inside)
        {
            for (auto const& ref : map->GetPlayers())
                if (Player* other = ref.GetSource())
                    if (!other->IsGameMaster())
                        ++count;
        }
        else if (Group* group = player->GetGroup())
        {
            for (GroupReference* ref = group->GetFirstMember(); ref; ref = ref->next())
                if (Player* other = ref->GetSource())
                    if (!other->IsGameMaster())
                        ++count;
        }
        return std::max<uint32>(1, count);
    }

    // ---- the commands ---------------------------------------------------------------------------

    void Answer(Player* player, std::string const& command, std::string const& req, std::string const& meta, std::vector<std::string> const& rows)
    {
        Send(player, command + "R:" + req + ":" + meta);
        SendRows(player, command + "D:" + req, rows);
        Send(player, command + "E:" + req);
    }

    void HandleScale(Player* player, std::string const& req, Args const& args)
    {
        Index::Mode mode;
        if (!Index::FindMode(args, 2, 3, mode))
        {
            SendError(player, req, "bad");
            return;
        }
        bool inside = false;
        uint32 const now = PlayersNow(player, mode.map, inside);
        std::vector<std::string> rows;
        for (uint32 n = 1; n <= mode.players; ++n)
        {
            Factors f;
            if (!ScaleOf(mode, n, f))
                break;
            rows.push_back(Acore::StringFormat("{},{},{},{}", n, std::lround(f.health * 1000.0f), std::lround(f.damage * 1000.0f), std::lround(f.mana * 1000.0f)));
        }
        Answer(player, "INSG", req, Acore::StringFormat("{}:{}:{}:{}:{}", now, inside ? 1 : 0, Index::MadeFor(mode), mode.players, rows.empty() ? 0 : 1), rows);
    }

    void HandleInstance(Player* player, std::string_view command, std::string const& req, Args const& args)
    {
        if (command == "INSG")
        {
            HandleScale(player, req, args);
            return;
        }
        if (Places::Handle(player, command, req, args))
            return;

        std::vector<Index::Fighter> fighters;
        if (command == "INSN" || command == "INSF")
        {
            Index::Mode mode;
            if (!Index::FindFight(args, 2, mode, fighters))
            {
                SendError(player, req, "bad");
                return;
            }
            std::vector<std::string> const rows = command == "INSN" ? NumberRows(fighters, mode.difficulty) : TimingRows(fighters, mode.difficulty);
            Answer(player, std::string(command), req, std::to_string(rows.size()), rows);
            return;
        }

        uint32 entry = 0;
        if (args.size() < 3 || !ParseUInt(args[2], entry) || !Index::FindLoneFight(entry, fighters))
        {
            SendError(player, req, "bad");
            return;
        }
        std::vector<std::string> rows;
        if (command == "INSC")
            rows = NumberRows(fighters, REGULAR_DIFFICULTY);
        else if (command == "INSA")
            rows = Index::AbilityRows(fighters, REGULAR_DIFFICULTY);
        else if (command == "INSW")
            rows = TimingRows(fighters, REGULAR_DIFFICULTY);
        else if (command == "INSL")
            rows = Index::LootRows(fighters.front().creature);
        else
        {
            SendError(player, req, "bad");
            return;
        }
        Answer(player, std::string(command), req, std::to_string(rows.size()), rows);
    }
}
}

uint32 Journal::Index::MadeFor(Mode const& mode)
{
    uint32 madeFor = mode.players;
    float nearest = 0.0f;
    for (uint32 n = 1; n <= mode.players; ++n)
    {
        Factors f;
        if (!ScaleOf(mode, n, f))
            break;
        float const off = std::fabs(f.health - 1.0f);
        if (n == 1 || off < nearest)
        {
            nearest = off;
            madeFor = n;
        }
    }
    return madeFor;
}

void AddJournalTofuInstance()
{
    Journal::RegisterCommand("INS", Journal::HandleInstance);
}

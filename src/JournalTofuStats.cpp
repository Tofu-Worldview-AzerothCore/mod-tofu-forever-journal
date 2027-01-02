/*
 * mod-forever-journal, Tofu Worldview fork: the Attributes tab, server side. Addon side: addon/Journal/TofuStats.lua.
 *
 * A snapshot of a character from the core's own numbers: every stat with its hidden parts, what they come to against a target, what one ability does. It also answers the game's own inspect window for players the character can attack (InspectEnemies). Nothing is stored and nothing is measured in a fight.
 *
 *   CSTS:<req>              -> CSTSR:<req>:<rows>, CSTSD rows, CSTSE
 *       <key>,<total>[,<rating>,<percent from rating>,<percent from everything else>]    every stat of the character
 *       ap and rap: <total>,<white damage per second it adds>. manaMax is the most mana, whatever the character's power is. hpRegen, hpRegenCombat, mana5, and mana5c are per 5 seconds
 *   CSTH:<req>:<key>        -> CSTHD rows <spell>,<amount>,<how>,<T, I, or S>,<ID>,<rank>,<group>,<slot>,<part>,<text>    what is behind a stat
 *       how: f adds the amount, p multiplies by a percent, r adds that much of the stat's rating. T is a talent (its Talent.dbc ID and its rank from 0), I an item (its entry), S any other spell (0, 0); spell 0 is no spell.
 *       group (enum Group): 1 gear, 2 talents, racials, and other passives, 3 buffs, 4 debuffs on the character, 6 what everyone has, 7 a rate of worldserver.conf, 8 the character's own rate, a challenge, or a stop (text says which). For gear, slot is the client's inventory slot (0 for a set) and part (enum Part) what of the piece it is; text is an enchant's, suffix's, or set's name, else -.
 *   CSTD:<req>:<target>:<behind 0 or 1>:<armor>:<resilience>:<spell or 0>[:<raid>:<=set>] -> CSTDD rows <key>,<value>[,<value>...]    caps, swings, and effective health against a target. The spell is the one whose own talents count for the spell hit cap; with 0 the one they help most (row hitSpell says which)
 *       raid 1 counts the raid buffs and debuffs that are missing (JournalTofuRaidBuffs.h), and the set is of Try Gear, below: the numbers are for both. plain,1: they could not be put on now (in combat and the like), so the numbers are for what is there
 *       hp,<the most health>
 *       cap..., maxDual, maxParry, maxHaste: <have>,<need>,<rating missing, negative when over>,<what raid buffs would add>,<rating missing with them>
 *       by_<cap>_<n>: <spell>,<amount>,<kind>,<ID>,<rank>,<class>,<tree>,<flags>,<group>    what a cap's part besides rating comes from. Kind: 0 a spell, 1 a talent, 2 a worn item, 3 the defense skill, 4 resilience. Flags: 1 CSTH does not list it for the stat, 2 somebody else's buff. Then its group, 5 for a debuff on the target
 *       gr_<cap>: <gear>,<talents>,<buffs>,<debuffs>    how much of the cap's rating comes from each group
 *       as_<cap>_<line>_<n>: the same up to <tree>, then <group>    a raid buff that is missing now; those of one line do not add up
 *   CSTL:<req>              -> CSTLD rows <spell>,<W, R, or S>,<D, H, or U>    the abilities for the slots: W with a melee weapon, R with a ranged one, S a spell; D damage, H healing, U one that can't be worked out; and one row goals,<letters of the gear goals the character can use>
 *   CSTB:<req>:<spell>:<D or H>:<target>:<behind>:<armor>:<resilience>[:<raid>:<=set>] -> CSTBD rows <key>,<value>    one ability against a target, raid and set as for CSTD
 *   CSTP:<req>              -> CSTPR, CSTPE    the character has a stat pinned; the addon keeps which
 *
 * The pet that is out (addon/Journal/TofuCharPet.lua), a hunter's, a warlock's demon, and any other the core keeps as a Pet. No rows without one; the core keeps no stats of a pet that is away.
 *   CSTA:<req>              -> CSTAD rows    pet,<number>,<happiness>,<most happiness, 0 for a pet without>,<creature>; then <key>,<total> as in CSTS (mhDmg: <least>,<most>; run: <yards a second>,<percent>), and cap_<key>,<have>,<need> against a raid boss 3 levels above the pet
 *   CSTE:<req>:<key>        -> CSTED rows as CSTHD, with the groups 2 the pet's own talents, 3 buffs, 4 debuffs, 6 what the pet has by itself, 9 what its owner gives it, and 10 its happiness
 *
 * Try Gear (addon/Journal/TofuTryGear.lua). The figures come from a character dressed in the tried gear for the length of the request (JournalTofuDressing.h); nothing is equipped. Refused in combat and the like: error combat, dead, later (casting, trading, and so on), or off (Journal.TryGear.Enable, or a character that came out different). Other errors: gone when an item isn't there any more, together when the set can't be worn at once.
 *   CSTI:<req>              -> CSTID rows <=ID>,<entry>,<slots>,<where>,<bag>,<bound 0, 1, or 2>,<enchant>,<gem>,<gem>,<gem>,<suffix>,<seed>,<alone>    everything the character could wear, worn or not. The ID is the item's number in base 36. Slots: a bit for each slot it fits, by equipment slot. Where: E worn, B bags, K bank. Bag: for a worn item its slot; else 0 for the backpack or the bank itself, or the bag's place. Ammunition in the bags is there too, as =T<entry> with no slots; for what is loaded, where is E and bag -1. Bound: 1 soulbound or bound to the account, 2 would bind if it were equipped (also what binds when picked up and came from a GM command, which the core leaves unbound). The enchant to the seed are as in an item link. Alone: 1 when nothing fits in the off hand beside it
 *   CSTG:<req>:<goal>:<=set>:<target>:<behind>:<armor>:<resilience>:<seconds>:<raid> -> CSTGD rows    worn gear against the set
 *       g_<goal>,<worn>,<tried>    goal: M melee, R ranged, D spell damage (the average of the character's strongest damage spells), H healing on one target within the seconds (5 to 60, or 0 for the biggest single heal), P, S, B effective health (physical, the lowest school, half and half), T tank (B; T and P want no crits from the target and a shield for who uses one first), G health per 5 seconds out of combat, N mana per 5 seconds while not casting, and mh, oh, avoid
 *       by_<n>,<spell>,<casts>     for D and H, the spells the tried set's number comes from
 *       s_<key>,<worn>,<tried>     each stat of CSTS that differs
 *       c_<cap>,<worn>,<tried>     each cap reached in only one of them: the rating missing
 *       short,<rating>             for T and P, when the tried set leaves the target a chance to crit: the defense rating missing
 *       ammo,<entry>               what the tried bow, crossbow, or gun shoots, 0 for nothing
 *       With raid 1 both sides have the raid buffs and debuffs.
 *   CSTM:<req>:<goal>:<keep caps 0 or 1>:<locked slots>:<at>:<idle>:<=set>:<target>:<behind>:<armor>:<resilience>:<seconds>:<raid> -> CSTMD rows more,<0 or 1>; at,<n>; idle,<n>; value,<n>; set,<=set>    looks for a better set for a short while. While more is 1 the addon asks again with what came back
 *   CSTO:<req>:<goal>:<slot>:<=set>:<target>:<behind>:<armor>:<resilience>:<seconds>:<raid> -> CSTOD rows now,<value>, then <=ID>,<value or ->,<caps lost>    what the goal comes to with each item that fits a slot, the rest of the set as it is. "-": it can't be worn with the rest. Caps lost: how many caps the worn gear reaches are not reached with it
 *   <=set>: "=" and the slots that differ from what is worn, with "." between: a letter (A is slot 0) and the item's ID, or 0 for empty. T is the ammunition, by its entry in decimal; it is there only when it is not what is loaded.
 *
 * <target>: S a creature of the same level, D a dungeon boss (2 levels up), R a raid boss (3 levels up), P a player of the same level with the armor and resilience sent, T the character's target.
 *
 * What it rests on (core 020e207): the attack table and hit rules of Unit.cpp and Object.cpp (JournalTofuStatsMath.h), and for abilities the core's own SpellDamageBonusDone, SpellHealingBonusDone, SpellDoneCritChance, and CalcCastTime, with the extra rules of Spell::EffectSchoolDMG, Spell::EffectWeaponDmg, and the class scripts repeated in ExtraDamage, WeaponPercent, and Follow. Check those three after a core update that changes class spells.
 *
 * Released under the MIT License.
 */

#include "ArenaTeam.h"
#include "ArenaTeamMgr.h"
#include "Config.h"
#include "DBCStores.h"
#include "Item.h"
#include "Journal.h"
#include "JournalTofu.h"
#include "JournalTofuDressing.h"
#include "JournalTofuExperience.h"
#include "JournalTofuRaidBuffs.h"
#include "JournalTofuServiceGoals.h"
#include "JournalTofuStatsMath.h"
#include "ObjectAccessor.h"
#include "ObjectMgr.h"
#include "Opcodes.h"
#include "Pet.h"
#include "Player.h"
#include "ScriptMgr.h"
#include "SpellAuraEffects.h"
#include "SpellInfo.h"
#include "SpellMgr.h"
#include "World.h"
#include "WorldPacket.h"
#include "WorldSession.h"
#include <algorithm>
#include <array>
#include <charconv>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <functional>
#include <initializer_list>
#include <map>
#include <memory>
#include <set>
#include <string>
#include <vector>

namespace
{
    using namespace Journal;
    using namespace Journal::StatsMath;

    constexpr uint32 WEAPON_COMBO = 5;       // finishers are worked out with 5 combo points
    constexpr uint32 MAX_ARMOR_ASKED = 60000;
    constexpr uint32 MAX_RESILIENCE_ASKED = 3000;

    std::string Num(double value)
    {
        if (!std::isfinite(value))
            value = 0.0;
        char text[32];
        std::snprintf(text, sizeof(text), "%.2f", value);
        std::string out = text;
        while (out.back() == '0')
            out.pop_back();
        if (out.back() == '.')
            out.pop_back();
        return out == "-0" ? "0" : out;
    }

    void Answer(Player* player, std::string const& command, std::string const& req, std::string const& meta, std::vector<std::string> const& rows)
    {
        Send(player, command + "R:" + req + ":" + std::to_string(rows.size()) + (meta.empty() ? "" : ":" + meta));
        if (!rows.empty())
            SendRows(player, command + "D:" + req, rows);
        Send(player, command + "E:" + req);
    }

    // The unit the character has targeted, when it can see it.
    Unit* TargetOf(Player* player)
    {
        ObjectGuid const guid = player->GetTarget();
        Unit* unit = guid ? ObjectAccessor::GetUnit(*player, guid) : nullptr;
        return unit && unit->IsInWorld() && player->CanSeeOrDetect(unit) ? unit : nullptr;
    }

    // ---- every stat ----------------------------------------------------------------------------

    enum class Misc : uint8
    {
        ANY,    // every aura of the type
        MASK,   // its misc value shares a bit with the row's
        VALUE,  // its misc value is the row's
        STAT,   // its misc value is the row's attribute, or -1 for all of them
    };

    struct AuraStat
    {
        std::string key;
        AuraType type;
        bool multiplies = false; // the auras multiply (percent), else they add up
        Misc misc = Misc::ANY;
        int32 value = 0;
    };

    bool Counts(AuraStat const& stat, AuraEffect const* effect)
    {
        switch (stat.misc)
        {
            case Misc::MASK: return (effect->GetMiscValue() & stat.value) != 0;
            case Misc::VALUE: return effect->GetMiscValue() == stat.value;
            case Misc::STAT: return effect->GetMiscValue() == stat.value || effect->GetMiscValue() == -1;
            default: return true;
        }
    }

    char const* const SCHOOL_KEY[MAX_SPELL_SCHOOL] = { "phys", "holy", "fire", "nature", "frost", "shadow", "arcane" };
    char const* const STAT_KEY[MAX_STATS] = { "str", "agi", "sta", "int", "spi" };

    // Stats that are nothing but the sum (or product) of their auras: the total is worked out here.
    std::vector<AuraStat> const& PureStats()
    {
        static std::vector<AuraStat> const list = []
        {
            std::vector<AuraStat> l =
            {
                { "hpPct", SPELL_AURA_MOD_INCREASE_HEALTH_PERCENT, true },
                { "apVs", SPELL_AURA_MOD_MELEE_ATTACK_POWER_VERSUS },
                { "rapVs", SPELL_AURA_MOD_RANGED_ATTACK_POWER_VERSUS },
                { "apPct", SPELL_AURA_MOD_ATTACK_POWER_PCT, true },
                { "rapPct", SPELL_AURA_MOD_RANGED_ATTACK_POWER_PCT, true },
                { "critDmg", SPELL_AURA_MOD_CRIT_DAMAGE_BONUS, true, Misc::MASK, SPELL_SCHOOL_MASK_NORMAL },
                { "critDmgSpell", SPELL_AURA_MOD_CRIT_DAMAGE_BONUS, true, Misc::MASK, SPELL_SCHOOL_MASK_MAGIC },
                { "critVs", SPELL_AURA_MOD_CRIT_PERCENT_VERSUS },
                { "dmgVs", SPELL_AURA_MOD_DAMAGE_DONE_VERSUS, true },
                { "dmgVsFlat", SPELL_AURA_MOD_DAMAGE_DONE_CREATURE },
                { "spVs", SPELL_AURA_MOD_FLAT_SPELL_DAMAGE_VERSUS },
                { "enemyDodge", SPELL_AURA_MOD_ENEMY_DODGE, true },
                { "critHeal", SPELL_AURA_MOD_CRITICAL_HEALING_AMOUNT, true },
                { "healPct", SPELL_AURA_MOD_HEALING_DONE_PERCENT, true },
                { "costPct", SPELL_AURA_MOD_POWER_COST_SCHOOL_PCT },
                { "blockPct", SPELL_AURA_MOD_SHIELD_BLOCKVALUE_PCT },
                { "blockCrit", SPELL_AURA_MOD_BLOCK_CRIT_CHANCE },
                { "reflect", SPELL_AURA_REFLECT_SPELLS },
                { "deflect", SPELL_AURA_DEFLECT_SPELLS },
                { "aoeAvoid", SPELL_AURA_MOD_AOE_DAMAGE_AVOIDANCE, true, Misc::MASK, SPELL_SCHOOL_MASK_ALL },
                { "healTaken", SPELL_AURA_MOD_HEALING_PCT, true },
                { "takenMelee", SPELL_AURA_MOD_MELEE_DAMAGE_TAKEN_PCT, true },
                { "takenRanged", SPELL_AURA_MOD_RANGED_DAMAGE_TAKEN_PCT, true },
                { "takenMeleeFlat", SPELL_AURA_MOD_MELEE_DAMAGE_TAKEN },
                { "takenRangedFlat", SPELL_AURA_MOD_RANGED_DAMAGE_TAKEN },
                { "takenBleed", SPELL_AURA_MOD_MECHANIC_DAMAGE_TAKEN_PERCENT, true, Misc::VALUE, MECHANIC_BLEED },
                { "breath", SPELL_AURA_MOD_WATER_BREATHING, true },
                { "threatCrit", SPELL_AURA_MOD_CRITICAL_THREAT, true },
                { "stealth", SPELL_AURA_MOD_STEALTH_LEVEL },
                { "stealthDet", SPELL_AURA_MOD_STEALTH_DETECT },
                { "invisDet", SPELL_AURA_MOD_INVISIBILITY_DETECT },
                { "notice", SPELL_AURA_MOD_DETECTED_RANGE },
                { "safeFall", SPELL_AURA_SAFE_FALL },
                { "minSpeed", SPELL_AURA_MOD_MINIMUM_SPEED },
                { "petDmg", SPELL_AURA_PET_DAMAGE_MULTI, true },
                { "water", SPELL_AURA_WATER_BREATHING },
                { "rage", SPELL_AURA_MOD_RAGE_FROM_DAMAGE_DEALT, true },
                { "regenCast", SPELL_AURA_MOD_MANA_REGEN_INTERRUPT },
                { "regenCombat", SPELL_AURA_MOD_REGEN_DURING_COMBAT },
                { "resStun", SPELL_AURA_MOD_MECHANIC_RESISTANCE, false, Misc::VALUE, MECHANIC_STUN },
                { "resFear", SPELL_AURA_MOD_MECHANIC_RESISTANCE, false, Misc::VALUE, MECHANIC_FEAR },
                { "resRoot", SPELL_AURA_MOD_MECHANIC_RESISTANCE, false, Misc::VALUE, MECHANIC_ROOT },
                { "resSnare", SPELL_AURA_MOD_MECHANIC_RESISTANCE, false, Misc::VALUE, MECHANIC_SNARE },
                { "resCharm", SPELL_AURA_MOD_MECHANIC_RESISTANCE, false, Misc::VALUE, MECHANIC_CHARM },
                { "resPoly", SPELL_AURA_MOD_MECHANIC_RESISTANCE, false, Misc::VALUE, MECHANIC_POLYMORPH },
                { "resSilence", SPELL_AURA_MOD_MECHANIC_RESISTANCE, false, Misc::VALUE, MECHANIC_SILENCE },
                { "resInterrupt", SPELL_AURA_MOD_MECHANIC_RESISTANCE, false, Misc::VALUE, MECHANIC_INTERRUPT },
                { "resDisarm", SPELL_AURA_MOD_MECHANIC_RESISTANCE, false, Misc::VALUE, MECHANIC_DISARM },
                { "resBleed", SPELL_AURA_MOD_MECHANIC_RESISTANCE, false, Misc::VALUE, MECHANIC_BLEED },
                { "resMagic", SPELL_AURA_MOD_DEBUFF_RESISTANCE, false, Misc::VALUE, DISPEL_MAGIC },
                { "resCurse", SPELL_AURA_MOD_DEBUFF_RESISTANCE, false, Misc::VALUE, DISPEL_CURSE },
                { "resDisease", SPELL_AURA_MOD_DEBUFF_RESISTANCE, false, Misc::VALUE, DISPEL_DISEASE },
                { "resPoison", SPELL_AURA_MOD_DEBUFF_RESISTANCE, false, Misc::VALUE, DISPEL_POISON },
                { "dispel", SPELL_AURA_MOD_DISPEL_RESIST },
            };
            for (uint8 i = 0; i < MAX_SPELL_SCHOOL; ++i)
            {
                l.push_back({ std::string("done_") + SCHOOL_KEY[i], SPELL_AURA_MOD_DAMAGE_PERCENT_DONE, true, Misc::MASK, 1 << i });
                l.push_back({ std::string("taken_") + SCHOOL_KEY[i], SPELL_AURA_MOD_DAMAGE_PERCENT_TAKEN, true, Misc::MASK, 1 << i });
                l.push_back({ std::string("takenFlat_") + SCHOOL_KEY[i], SPELL_AURA_MOD_DAMAGE_TAKEN, false, Misc::MASK, 1 << i });
                l.push_back({ std::string("threat_") + SCHOOL_KEY[i], SPELL_AURA_MOD_THREAT, true, Misc::MASK, 1 << i });
            }
            return l;
        }();
        return list;
    }

    // How long effects last on the character: the auras that add up or the strongest of those that don't, whichever is stronger (WorldObject::ModSpellDuration).
    struct Lasting
    {
        char const* key;
        AuraType adds;
        AuraType alone;
        int32 value;
    };

    Lasting const LASTING[] =
    {
        { "durStun", SPELL_AURA_MECHANIC_DURATION_MOD, SPELL_AURA_MECHANIC_DURATION_MOD_NOT_STACK, MECHANIC_STUN },
        { "durFear", SPELL_AURA_MECHANIC_DURATION_MOD, SPELL_AURA_MECHANIC_DURATION_MOD_NOT_STACK, MECHANIC_FEAR },
        { "durRoot", SPELL_AURA_MECHANIC_DURATION_MOD, SPELL_AURA_MECHANIC_DURATION_MOD_NOT_STACK, MECHANIC_ROOT },
        { "durSnare", SPELL_AURA_MECHANIC_DURATION_MOD, SPELL_AURA_MECHANIC_DURATION_MOD_NOT_STACK, MECHANIC_SNARE },
        { "durSilence", SPELL_AURA_MECHANIC_DURATION_MOD, SPELL_AURA_MECHANIC_DURATION_MOD_NOT_STACK, MECHANIC_SILENCE },
        { "durInterrupt", SPELL_AURA_MECHANIC_DURATION_MOD, SPELL_AURA_MECHANIC_DURATION_MOD_NOT_STACK, MECHANIC_INTERRUPT },
        { "durDisarm", SPELL_AURA_MECHANIC_DURATION_MOD, SPELL_AURA_MECHANIC_DURATION_MOD_NOT_STACK, MECHANIC_DISARM },
        { "durMagic", SPELL_AURA_MOD_AURA_DURATION_BY_DISPEL, SPELL_AURA_MOD_AURA_DURATION_BY_DISPEL_NOT_STACK, DISPEL_MAGIC },
        { "durCurse", SPELL_AURA_MOD_AURA_DURATION_BY_DISPEL, SPELL_AURA_MOD_AURA_DURATION_BY_DISPEL_NOT_STACK, DISPEL_CURSE },
        { "durDisease", SPELL_AURA_MOD_AURA_DURATION_BY_DISPEL, SPELL_AURA_MOD_AURA_DURATION_BY_DISPEL_NOT_STACK, DISPEL_DISEASE },
        { "durPoison", SPELL_AURA_MOD_AURA_DURATION_BY_DISPEL, SPELL_AURA_MOD_AURA_DURATION_BY_DISPEL_NOT_STACK, DISPEL_POISON },
    };

    // Auras that are a part of a stat worked out in Collect: only for the hover's list.
    std::vector<AuraStat> const& PartStats()
    {
        static std::vector<AuraStat> const list = []
        {
            std::vector<AuraStat> l =
            {
                { "hp", SPELL_AURA_MOD_INCREASE_HEALTH }, { "hp", SPELL_AURA_MOD_BASE_HEALTH_PCT, true }, { "hp", SPELL_AURA_MOD_INCREASE_HEALTH_2 }, { "hp", SPELL_AURA_MOD_INCREASE_HEALTH_PERCENT, true },
                { "ap", SPELL_AURA_MOD_ATTACK_POWER }, { "ap", SPELL_AURA_MOD_ATTACK_POWER_OF_STAT_PERCENT }, { "ap", SPELL_AURA_MOD_ATTACK_POWER_OF_ARMOR }, { "ap", SPELL_AURA_MOD_ATTACK_POWER_PCT, true },
                { "rap", SPELL_AURA_MOD_RANGED_ATTACK_POWER }, { "rap", SPELL_AURA_MOD_RANGED_ATTACK_POWER_OF_STAT_PERCENT }, { "rap", SPELL_AURA_MOD_RANGED_ATTACK_POWER_PCT, true },
                { "mhDmg", SPELL_AURA_MOD_DAMAGE_DONE, false, Misc::MASK, SPELL_SCHOOL_MASK_NORMAL }, { "mhDmg", SPELL_AURA_MOD_DAMAGE_PERCENT_DONE, true, Misc::MASK, SPELL_SCHOOL_MASK_NORMAL },
                { "ohDmg", SPELL_AURA_MOD_OFFHAND_DAMAGE_PCT, true },
                { "mhit", SPELL_AURA_MOD_HIT_CHANCE }, { "rhit", SPELL_AURA_MOD_HIT_CHANCE }, { "shit", SPELL_AURA_MOD_SPELL_HIT_CHANCE },
                { "mcrit", SPELL_AURA_MOD_WEAPON_CRIT_PERCENT }, { "mcrit", SPELL_AURA_MOD_CRIT_PCT }, { "rcrit", SPELL_AURA_MOD_WEAPON_CRIT_PERCENT }, { "rcrit", SPELL_AURA_MOD_CRIT_PCT },
                { "mhaste", SPELL_AURA_MOD_MELEE_HASTE, true }, { "mhaste", SPELL_AURA_MOD_MELEE_RANGED_HASTE, true }, { "mhaste", SPELL_AURA_MOD_ATTACKSPEED, true }, { "mhaste", SPELL_AURA_MELEE_SLOW, true },
                { "rhaste", SPELL_AURA_MOD_RANGED_HASTE, true }, { "rhaste", SPELL_AURA_HASTE_RANGED, true }, { "rhaste", SPELL_AURA_MOD_RANGED_AMMO_HASTE, true }, { "rhaste", SPELL_AURA_MOD_MELEE_RANGED_HASTE, true }, { "rhaste", SPELL_AURA_MELEE_SLOW, true },
                { "shaste", SPELL_AURA_HASTE_SPELLS, true }, { "shaste", SPELL_AURA_MOD_CASTING_SPEED_NOT_STACK, true }, { "shaste", SPELL_AURA_MELEE_SLOW, true },
                { "expMh", SPELL_AURA_MOD_EXPERTISE }, { "expOh", SPELL_AURA_MOD_EXPERTISE },
                { "arp", SPELL_AURA_MOD_ARMOR_PENETRATION_PCT },
                { "spen", SPELL_AURA_MOD_TARGET_RESISTANCE, false, Misc::MASK, SPELL_SCHOOL_MASK_MAGIC },
                { "missMelee", SPELL_AURA_MOD_ATTACKER_MELEE_HIT_CHANCE }, { "missRanged", SPELL_AURA_MOD_ATTACKER_RANGED_HIT_CHANCE }, { "missSpell", SPELL_AURA_MOD_ATTACKER_SPELL_HIT_CHANCE },
                { "dodge", SPELL_AURA_MOD_DODGE_PERCENT }, { "parry", SPELL_AURA_MOD_PARRY_PERCENT }, { "block", SPELL_AURA_MOD_BLOCK_PERCENT }, { "blockValue", SPELL_AURA_MOD_SHIELD_BLOCKVALUE },
                { "critTakenMelee", SPELL_AURA_MOD_ATTACKER_MELEE_CRIT_CHANCE }, { "critTakenRanged", SPELL_AURA_MOD_ATTACKER_RANGED_CRIT_CHANCE }, { "critTakenSpell", SPELL_AURA_MOD_ATTACKER_SPELL_CRIT_CHANCE },
                { "critTakenMelee", SPELL_AURA_MOD_ATTACKER_SPELL_AND_WEAPON_CRIT_CHANCE }, { "critTakenRanged", SPELL_AURA_MOD_ATTACKER_SPELL_AND_WEAPON_CRIT_CHANCE }, { "critTakenSpell", SPELL_AURA_MOD_ATTACKER_SPELL_AND_WEAPON_CRIT_CHANCE },
                { "absorb", SPELL_AURA_SCHOOL_ABSORB }, { "thorns", SPELL_AURA_DAMAGE_SHIELD },
                { "heal", SPELL_AURA_MOD_HEALING_DONE }, { "heal", SPELL_AURA_MOD_SPELL_HEALING_OF_ATTACK_POWER }, { "heal", SPELL_AURA_MOD_SPELL_HEALING_OF_STAT_PERCENT },
                { "hpRegen", SPELL_AURA_MOD_REGEN }, { "hpRegen", SPELL_AURA_MOD_HEALTH_REGEN_PERCENT, true }, { "hpRegen", SPELL_AURA_MOD_HEALTH_REGEN_IN_COMBAT },
                { "hpRegenCombat", SPELL_AURA_MOD_HEALTH_REGEN_IN_COMBAT }, { "hpRegenCombat", SPELL_AURA_MOD_REGEN_DURING_COMBAT },
                { "mana5", SPELL_AURA_MOD_POWER_REGEN, false, Misc::VALUE, POWER_MANA }, { "mana5", SPELL_AURA_MOD_POWER_REGEN_PERCENT, true, Misc::VALUE, POWER_MANA }, { "mana5", SPELL_AURA_MOD_MANA_REGEN_FROM_STAT },
                { "mana5c", SPELL_AURA_MOD_POWER_REGEN, false, Misc::VALUE, POWER_MANA }, { "mana5c", SPELL_AURA_MOD_MANA_REGEN_INTERRUPT }, { "mana5c", SPELL_AURA_MOD_MANA_REGEN_FROM_STAT },
                { "energy", SPELL_AURA_MOD_POWER_REGEN_PERCENT, true, Misc::VALUE, POWER_ENERGY },
                { "run", SPELL_AURA_MOD_INCREASE_SPEED }, { "run", SPELL_AURA_MOD_SPEED_ALWAYS }, { "run", SPELL_AURA_MOD_SPEED_NOT_STACK }, { "run", SPELL_AURA_MOD_INCREASE_MOUNTED_SPEED }, { "run", SPELL_AURA_MOD_MOUNTED_SPEED_ALWAYS }, { "run", SPELL_AURA_MOD_MOUNTED_SPEED_NOT_STACK }, { "run", SPELL_AURA_MOD_DECREASE_SPEED },
                { "swim", SPELL_AURA_MOD_INCREASE_SWIM_SPEED },
                { "fly", SPELL_AURA_MOD_INCREASE_FLIGHT_SPEED }, { "fly", SPELL_AURA_MOD_INCREASE_MOUNTED_FLIGHT_SPEED }, { "fly", SPELL_AURA_MOD_MOUNTED_FLIGHT_SPEED_ALWAYS }, { "fly", SPELL_AURA_MOD_FLIGHT_SPEED_NOT_STACKING },
                { "slow", SPELL_AURA_MOD_DECREASE_SPEED },
                { "xp", SPELL_AURA_MOD_XP_PCT, true }, { "xpQuest", SPELL_AURA_MOD_XP_QUEST_PCT, true }, { "rep", SPELL_AURA_MOD_REPUTATION_GAIN }, { "honor", SPELL_AURA_MOD_HONOR_GAIN_PCT },
                { "size", SPELL_AURA_MOD_SCALE }, { "size", SPELL_AURA_MOD_SCALE_2 },
            };
            for (Lasting const& lasting : LASTING)
            {
                l.push_back({ lasting.key, lasting.adds, true, Misc::VALUE, lasting.value });
                l.push_back({ lasting.key, lasting.alone, true, Misc::VALUE, lasting.value });
            }
            for (uint8 i = 0; i < MAX_STATS; ++i)
            {
                l.push_back({ STAT_KEY[i], SPELL_AURA_MOD_STAT, false, Misc::STAT, i });
                l.push_back({ STAT_KEY[i], SPELL_AURA_MOD_PERCENT_STAT, true, Misc::STAT, i });
                l.push_back({ STAT_KEY[i], SPELL_AURA_MOD_TOTAL_STAT_PERCENTAGE, true, Misc::STAT, i });
                l.push_back({ std::string(STAT_KEY[i]) + "Pct", SPELL_AURA_MOD_TOTAL_STAT_PERCENTAGE, true, Misc::STAT, i });
            }
            for (uint8 i = 0; i < MAX_SPELL_SCHOOL; ++i)
            {
                std::string const res = i ? std::string("res_") + SCHOOL_KEY[i] : "armor";
                l.push_back({ res, SPELL_AURA_MOD_RESISTANCE, false, Misc::MASK, 1 << i });
                l.push_back({ res, SPELL_AURA_MOD_RESISTANCE_EXCLUSIVE, false, Misc::MASK, 1 << i });
                l.push_back({ res, SPELL_AURA_MOD_RESISTANCE_PCT, true, Misc::MASK, 1 << i });
                l.push_back({ std::string("sp_") + SCHOOL_KEY[i], SPELL_AURA_MOD_DAMAGE_DONE, false, Misc::MASK, 1 << i });
                l.push_back({ std::string("sp_") + SCHOOL_KEY[i], SPELL_AURA_MOD_SPELL_DAMAGE_OF_STAT_PERCENT, false, Misc::MASK, 1 << i });
                l.push_back({ std::string("sp_") + SCHOOL_KEY[i], SPELL_AURA_MOD_SPELL_DAMAGE_OF_ATTACK_POWER });
                l.push_back({ std::string("scrit_") + SCHOOL_KEY[i], SPELL_AURA_MOD_SPELL_CRIT_CHANCE });
                l.push_back({ std::string("scrit_") + SCHOOL_KEY[i], SPELL_AURA_MOD_CRIT_PCT });
                l.push_back({ std::string("scrit_") + SCHOOL_KEY[i], SPELL_AURA_MOD_SPELL_CRIT_CHANCE_SCHOOL, false, Misc::MASK, 1 << i });
            }
            return l;
        }();
        return list;
    }

    float PureTotal(Unit const* unit, AuraStat const& stat)
    {
        float product = 1.0f;
        int32 sum = 0;
        for (AuraEffect const* effect : unit->GetAuraEffectsByType(stat.type))
            if (Counts(stat, effect))
            {
                sum += effect->GetAmount();
                product *= 1.0f + effect->GetAmount() / 100.0f;
            }
        return stat.multiplies ? (product - 1.0f) * 100.0f : float(sum);
    }

    // Armor penetration of the player's auras for a swing (spell null) or an ability, as Unit::CalcArmorReducedDamage picks them.
    float PenetrationAuras(Player* player, SpellInfo const* spell)
    {
        return float(player->GetTotalAuraModifier(SPELL_AURA_MOD_ARMOR_PENETRATION_PCT, [player, spell](AuraEffect const* effect)
        {
            if (effect->GetSpellInfo()->EquippedItemClass != -1)
                return player->HasItemFitToSpellRequirements(effect->GetSpellInfo());
            return !spell || effect->IsAffectedOnSpell(spell) || (effect->GetMiscValue() & spell->GetSchoolMask()) || (!effect->GetMiscValue() && !effect->HasSpellClassMask());
        }));
    }

    bool HasWeapon(Player* player, WeaponAttackType type)
    {
        return player->GetWeaponForAttack(type, true) != nullptr;
    }

    // The damage range of a weapon, every part of it together.
    void WeaponRange(Player* player, WeaponAttackType type, bool normalized, bool withPercent, float& least, float& most)
    {
        least = most = 0.0f;
        for (uint8 i = 0; i < MAX_ITEM_PROTO_DAMAGES; ++i)
        {
            float a = 0.0f, b = 0.0f;
            player->CalculateMinMaxDamage(type, normalized, withPercent, a, b, i);
            least += a;
            most += b;
        }
    }

    float SwingSeconds(Unit const* unit, WeaponAttackType type)
    {
        return std::max(0.1f, unit->GetFloatValue(static_cast<uint16>(UNIT_FIELD_BASEATTACKTIME) + type) / 1000.0f);
    }

    // What worldserver.conf multiplies behind a stat, with every rate read as it is now, so .reload config shows at once. 1 for a stat without one.
    double ServerRate(std::string_view key)
    {
        static std::map<std::string, ServerConfigs, std::less<>> const RATES =
        {
            { "run", RATE_MOVESPEED_PLAYER }, { "swim", RATE_MOVESPEED_PLAYER }, { "fly", RATE_MOVESPEED_PLAYER }, { "xp", RATE_XP_KILL }, { "xpQuest", RATE_XP_QUEST }, { "xpExplore", RATE_XP_EXPLORE },
            { "rep", RATE_REPUTATION_GAIN }, { "honor", RATE_HONOR }, { "arena", RATE_ARENA_POINTS }, { "hpRegen", RATE_HEALTH }, { "mana5", RATE_POWER_MANA }, { "mana5c", RATE_POWER_MANA }, { "energy", RATE_POWER_ENERGY },
        };
        auto const found = RATES.find(key);
        return found == RATES.end() ? 1.0 : sWorld->getRate(found->second);
    }

    // The character's own changes to a kind of experience, none for any other stat.
    std::vector<ExperienceChange> OwnChanges(Player* player, std::string_view key)
    {
        if (key == "xp")
            return ExperienceChanges(player, ExperienceFrom::KILLS);
        if (key == "xpQuest")
            return ExperienceChanges(player, ExperienceFrom::QUESTS);
        if (key == "xpExplore")
            return ExperienceChanges(player, ExperienceFrom::EXPLORATION);
        return {};
    }

    double LowLevelBoost(Player* player)
    {
        return sWorld->getBoolConfig(CONFIG_LOW_LEVEL_REGEN_BOOST) && player->GetLevel() < 15 ? 2.066 - player->GetLevel() * 0.066 : 1.0;
    }

    // White damage per second that a point of attack power is worth with the weapons in hand, before the target's armor (Player::CalculateMinMaxDamage).
    double DamagePerPower(Player* player, WeaponAttackType type)
    {
        if (type != BASE_ATTACK && !HasWeapon(player, type))
            return 0.0;
        UnitMods const mod = type == BASE_ATTACK ? UNIT_MOD_DAMAGE_MAINHAND : type == OFF_ATTACK ? UNIT_MOD_DAMAGE_OFFHAND : UNIT_MOD_DAMAGE_RANGED;
        return player->GetAPMultiplier(type, false) / 14.0 * player->GetPctModifierValue(mod, BASE_PCT) * player->GetPctModifierValue(mod, TOTAL_PCT) / SwingSeconds(player, type);
    }

    // The health that spirit gives back every 2 seconds out of combat (Player::RegenerateHealth).
    double SpiritHealth(Player* player)
    {
        return player->OCTRegenHPPerSpirit() * sWorld->getRate(RATE_HEALTH) * LowLevelBoost(player) * player->GetTotalAuraMultiplier(SPELL_AURA_MOD_HEALTH_REGEN_PERCENT);
    }

    // The health gear and auras give back in and out of combat alike, per 2 seconds. The core keeps the gear's health regeneration to itself, so it is read from the items (an enchant's is not counted).
    double HealthRegenAlways(Player* player)
    {
        int32 gear = 0;
        for (uint8 slot = EQUIPMENT_SLOT_START; slot < EQUIPMENT_SLOT_END; ++slot)
            if (Item const* item = player->GetItemByPos(INVENTORY_SLOT_BAG_0, slot))
                for (uint32 i = 0; i < item->GetTemplate()->StatsCount && i < MAX_ITEM_PROTO_STATS; ++i)
                    if (item->GetTemplate()->ItemStat[i].ItemStatType == ITEM_MOD_HEALTH_REGEN)
                        gear += item->GetTemplate()->ItemStat[i].ItemStatValue;
        return player->GetTotalAuraModifier(SPELL_AURA_MOD_HEALTH_REGEN_IN_COMBAT) + gear / 2.5;
    }

    // Health per 5 seconds, standing out of combat (Player::RegenerateHealth runs every 2 seconds).
    double HealthRegen(Player* player)
    {
        return (SpiritHealth(player) + player->GetTotalAuraModifier(SPELL_AURA_MOD_REGEN) * 0.4 + HealthRegenAlways(player)) * 2.5;
    }

    std::vector<std::string> Collect(Player* player)
    {
        std::vector<std::string> rows;
        auto add = [&rows](std::string const& key, double total) { rows.push_back(key + "," + Num(total)); };
        // A stat with a rating: the rating, what it is worth, and the rest.
        auto rated = [&](std::string const& key, double total, CombatRating rating)
        {
            double const points = player->GetUInt32Value(static_cast<uint16>(PLAYER_FIELD_COMBAT_RATING_1) + rating);
            double const worth = player->GetRatingBonusValue(rating);
            rows.push_back(key + "," + Num(total) + "," + Num(points) + "," + Num(worth) + "," + Num(total - worth));
        };

        for (uint8 i = 0; i < MAX_STATS; ++i)
        {
            add(STAT_KEY[i], player->GetStat(Stats(i)));
            add(std::string(STAT_KEY[i]) + "Pct", (player->GetPctModifierValue(UnitMods(UNIT_MOD_STAT_START + i), BASE_PCT) * player->GetPctModifierValue(UnitMods(UNIT_MOD_STAT_START + i), TOTAL_PCT) - 1.0f) * 100.0f);
        }
        add("hp", player->GetMaxHealth());
        add("power", player->GetMaxPower(player->getPowerType()) / (player->getPowerType() == POWER_RAGE || player->getPowerType() == POWER_RUNIC_POWER ? 10.0 : 1.0));
        add("powerType", player->getPowerType());
        double const melee = player->GetTotalAttackPowerValue(BASE_ATTACK), ranged = player->GetTotalAttackPowerValue(RANGED_ATTACK);
        rows.push_back("ap," + Num(melee) + "," + Num(melee * (DamagePerPower(player, BASE_ATTACK) + DamagePerPower(player, OFF_ATTACK))));
        rows.push_back("rap," + Num(ranged) + "," + Num(ranged * DamagePerPower(player, RANGED_ATTACK)));

        // Weapons.
        struct Hand { WeaponAttackType type; char const* key; };
        for (Hand const& hand : { Hand{ BASE_ATTACK, "mh" }, Hand{ OFF_ATTACK, "oh" }, Hand{ RANGED_ATTACK, "rw" } })
        {
            bool const has = hand.type == BASE_ATTACK || HasWeapon(player, hand.type);
            float least = 0.0f, most = 0.0f;
            if (has)
                WeaponRange(player, hand.type, false, true, least, most);
            rows.push_back(std::string(hand.key) + "Dmg," + Num(least) + "," + Num(most));
            add(std::string(hand.key) + "Speed", has ? SwingSeconds(player, hand.type) : 0);
            add(std::string(hand.key) + "Skill", has ? player->GetWeaponSkillValue(hand.type) : 0);
        }
        add("ammo", player->GetAmmoDPS());
        add("ohPenalty", HasWeapon(player, OFF_ATTACK) ? (0.5 * player->GetTotalAuraMultiplier(SPELL_AURA_MOD_OFFHAND_DAMAGE_PCT) - 1.0) * 100.0 : 0);

        rated("mhit", player->m_modMeleeHitChance, CR_HIT_MELEE);
        rated("rhit", player->m_modRangedHitChance, CR_HIT_RANGED);
        rated("shit", player->m_modSpellHitChance, CR_HIT_SPELL);
        rated("mcrit", player->GetFloatValue(PLAYER_CRIT_PERCENTAGE), CR_CRIT_MELEE);
        rated("rcrit", player->GetFloatValue(PLAYER_RANGED_CRIT_PERCENTAGE), CR_CRIT_RANGED);
        rated("mhaste", (1.0f / std::max(0.01f, player->m_modAttackSpeedPct[BASE_ATTACK]) - 1.0f) * 100.0f, CR_HASTE_MELEE);
        rated("rhaste", (1.0f / std::max(0.01f, player->m_modAttackSpeedPct[RANGED_ATTACK]) - 1.0f) * 100.0f, CR_HASTE_RANGED);
        rated("shaste", (1.0f / std::max(0.01f, player->GetFloatValue(UNIT_MOD_CAST_SPEED)) - 1.0f) * 100.0f, CR_HASTE_SPELL);
        rated("expMh", player->GetExpertiseDodgeOrParryReduction(BASE_ATTACK) * 4.0f, CR_EXPERTISE);
        rated("expOh", HasWeapon(player, OFF_ATTACK) ? player->GetExpertiseDodgeOrParryReduction(OFF_ATTACK) * 4.0f : 0.0f, CR_EXPERTISE);
        float const auras = PenetrationAuras(player, nullptr);
        rated("arp", auras + player->GetRatingBonusValue(CR_ARMOR_PENETRATION), CR_ARMOR_PENETRATION);
        add("spen", player->GetSpellPenetrationItemMod() - player->GetTotalAuraModifierByMiscMask(SPELL_AURA_MOD_TARGET_RESISTANCE, SPELL_SCHOOL_MASK_MAGIC));
        add("heal", player->SpellBaseHealingBonusDone(SPELL_SCHOOL_MASK_ALL));
        for (uint8 i = SPELL_SCHOOL_HOLY; i < MAX_SPELL_SCHOOL; ++i)
        {
            add(std::string("sp_") + SCHOOL_KEY[i], player->SpellBaseDamageBonusDone(SpellSchoolMask(1 << i)));
            rated(std::string("scrit_") + SCHOOL_KEY[i], player->GetFloatValue(static_cast<uint16>(PLAYER_SPELL_CRIT_PERCENTAGE1) + i), CR_CRIT_SPELL);
            add(std::string("res_") + SCHOOL_KEY[i], player->GetResistance(SpellSchools(i)));
        }

        // Not being hit. The base 5% every target has is left out of the miss chances.
        rated("dodge", player->GetUnitDodgeChance(), CR_DODGE);
        rated("parry", player->GetRealParry(), CR_PARRY);
        rated("block", player->GetUnitBlockChance(), CR_BLOCK);
        add("blockValue", player->GetShieldBlockValue());
        add("missMelee", player->GetUnitMissChance(BASE_ATTACK) - 5.0f);
        add("missRanged", player->GetUnitMissChance(RANGED_ATTACK) - 5.0f);
        add("missSpell", -player->GetTotalAuraModifier(SPELL_AURA_MOD_ATTACKER_SPELL_HIT_CHANCE));
        rated("defense", player->GetDefenseSkillValue(), CR_DEFENSE_SKILL);

        // Being hit.
        add("armor", player->GetArmor());
        add("resilience", player->GetUInt32Value(static_cast<uint16>(PLAYER_FIELD_COMBAT_RATING_1) + CR_CRIT_TAKEN_MELEE));
        double const cut = player->GetRatingBonusValue(CR_CRIT_TAKEN_MELEE);
        add("resilCut", std::min(cut * 2.0, 100.0));
        add("resilCritCut", std::min(cut * 2.2, 33.0));
        float const both = float(player->GetTotalAuraModifier(SPELL_AURA_MOD_ATTACKER_SPELL_AND_WEAPON_CRIT_CHANCE));
        add("critTakenMelee", both + player->GetTotalAuraModifier(SPELL_AURA_MOD_ATTACKER_MELEE_CRIT_CHANCE) - player->GetMeleeCritChanceReduction());
        add("critTakenRanged", both + player->GetTotalAuraModifier(SPELL_AURA_MOD_ATTACKER_RANGED_CRIT_CHANCE) - player->GetMeleeCritChanceReduction());
        add("critTakenSpell", both + player->GetMaxNegativeAuraModifierByMiscMask(SPELL_AURA_MOD_ATTACKER_SPELL_CRIT_CHANCE, SPELL_SCHOOL_MASK_MAGIC) + player->GetMaxPositiveAuraModifierByMiscMask(SPELL_AURA_MOD_ATTACKER_SPELL_CRIT_CHANCE, SPELL_SCHOOL_MASK_MAGIC) - player->GetSpellCritChanceReduction());
        double absorb = 0.0;
        for (AuraEffect const* effect : player->GetAuraEffectsByType(SPELL_AURA_SCHOOL_ABSORB))
            absorb += std::max(0, effect->GetAmount());
        add("absorb", absorb);
        double thorns = 0.0;
        for (AuraEffect const* effect : player->GetAuraEffectsByType(SPELL_AURA_DAMAGE_SHIELD))
            thorns += std::max(0, effect->GetAmount());
        add("thorns", thorns);

        // Regeneration, per 5 seconds (Player::RegenerateHealth runs every 2 seconds).
        double const spirit = SpiritHealth(player);
        double const always = HealthRegenAlways(player);
        add("hpRegen", HealthRegen(player));
        add("hpRegenCombat", ((player->HasRegenDuringCombatAura() ? spirit * player->GetTotalAuraModifier(SPELL_AURA_MOD_REGEN_DURING_COMBAT) / 100.0 : 0.0) + always) * 2.5);
        bool const mana = player->GetMaxPower(POWER_MANA) > 0;
        double const manaRate = ServerRate("mana5") * LowLevelBoost(player) * 5.0;
        add("manaMax", player->GetMaxPower(POWER_MANA));
        add("mana5", mana ? player->GetFloatValue(static_cast<uint16>(UNIT_FIELD_POWER_REGEN_FLAT_MODIFIER) + POWER_MANA) * manaRate : 0);
        add("mana5c", mana ? player->GetFloatValue(static_cast<uint16>(UNIT_FIELD_POWER_REGEN_INTERRUPTED_FLAT_MODIFIER) + POWER_MANA) * manaRate : 0);
        add("energy", player->getPowerType() == POWER_ENERGY ? (10.0 + player->GetFloatValue(static_cast<uint16>(UNIT_FIELD_POWER_REGEN_FLAT_MODIFIER) + POWER_ENERGY)) * ServerRate("energy") : 0);

        // Movement in yards a second, and how much of the game's stock speed that is.
        struct Move { UnitMoveType type; char const* key; double stock; };
        for (Move const& move : { Move{ MOVE_RUN, "run", 7.0 }, Move{ MOVE_SWIM, "swim", 4.722222 }, Move{ MOVE_FLIGHT, "fly", 7.0 } })
            rows.push_back(std::string(move.key) + "," + Num(player->GetSpeed(move.type)) + "," + Num(player->GetSpeed(move.type) / move.stock * 100.0));
        add("slow", player->GetMaxNegativeAuraModifier(SPELL_AURA_MOD_DECREASE_SPEED));
        add("size", player->GetObjectScale() * 100.0);
        add("reach", player->GetCombatReach());

        // What the character gets more or less of: the server's rate, its own choices, and its auras, in percent on top of the game's own.
        auto gains = [&](char const* key, double auras)
        {
            double factor = auras * ServerRate(key);
            for (ExperienceChange const& change : OwnChanges(player, key))
                factor *= 1.0 + change.percent / 100.0;
            add(key, (factor - 1.0) * 100.0);
        };
        gains("xp", player->GetTotalAuraMultiplier(SPELL_AURA_MOD_XP_PCT));
        gains("xpQuest", player->GetTotalAuraMultiplier(SPELL_AURA_MOD_XP_QUEST_PCT));
        gains("xpExplore", 1.0);
        gains("rep", 1.0 + player->GetTotalAuraModifier(SPELL_AURA_MOD_REPUTATION_GAIN) / 100.0);
        gains("honor", 1.0 + player->GetMaxPositiveAuraModifier(SPELL_AURA_MOD_HONOR_GAIN_PCT) / 100.0);
        gains("arena", 1.0);

        for (AuraStat const& stat : PureStats())
            add(stat.key, PureTotal(player, stat));
        for (Lasting const& lasting : LASTING)
            add(lasting.key, std::min(player->GetTotalAuraModifierByMiscValue(lasting.adds, lasting.value), player->GetMaxNegativeAuraModifierByMiscValue(lasting.alone, lasting.value)));
        return rows;
    }

    void HandleStats(Player* player, std::string const& req)
    {
        Answer(player, "CSTS", req, "", Collect(player));
    }

    // ---- where a stat comes from ---------------------------------------------------------------

    enum Group : uint8 { GROUP_GEAR = 1, GROUP_TALENTS, GROUP_BUFFS, GROUP_DEBUFFS, GROUP_TARGET, GROUP_BASE, GROUP_SERVER, GROUP_OWN };
    enum Part : uint8 { PART_ITEM, PART_ENCHANT, PART_TEMPORARY, PART_GEM, PART_SOCKETS, PART_SUFFIX, PART_EFFECT, PART_SET };

    // What item stats don't have a number for, past the last ITEM_MOD_*.
    enum : uint32 { GEAR_ARMOR = 100, GEAR_FERAL_POWER = 101, GEAR_RESISTANCE = 110 /* + the school */ };

    struct Origin
    {
        uint8 group = GROUP_BUFFS;
        uint8 slot = 0;
        uint8 part = PART_ITEM;
        uint32 item = 0; // a gem's or a piece's entry
        std::string text;
        auto operator<=>(Origin const&) const = default;
    };

    Part PartOf(uint8 enchantSlot)
    {
        switch (enchantSlot)
        {
            case TEMP_ENCHANTMENT_SLOT: return PART_TEMPORARY;
            case SOCK_ENCHANTMENT_SLOT:
            case SOCK_ENCHANTMENT_SLOT_2:
            case SOCK_ENCHANTMENT_SLOT_3: return PART_GEM;
            case BONUS_ENCHANTMENT_SLOT: return PART_SOCKETS;
            case PERM_ENCHANTMENT_SLOT:
            case PRISMATIC_ENCHANTMENT_SLOT: return PART_ENCHANT;
            default: return PART_SUFFIX;
        }
    }

    // The enchantment in a slot of a worn item, null when it does nothing now (Player::ApplyEnchantment's own tests).
    SpellItemEnchantmentEntry const* WorkingEnchant(Player* player, Item const* item, uint8 slot)
    {
        auto skilled = [player](SpellItemEnchantmentEntry const* e) { return !e->requiredSkill || e->requiredSkillValue <= player->GetSkillValue(e->requiredSkill); };
        SpellItemEnchantmentEntry const* e = sSpellItemEnchantmentStore.LookupEntry(item->GetEnchantmentId(EnchantmentSlot(slot)));
        if (!e || e->requiredLevel > player->GetLevel() || !skilled(e) || (e->EnchantmentCondition && !player->EnchantmentFitsRequirements(e->EnchantmentCondition, -1)))
            return nullptr;
        if (PartOf(slot) == PART_GEM && !item->GetTemplate()->Socket[slot - SOCK_ENCHANTMENT_SLOT].Color)
        {
            SpellItemEnchantmentEntry const* socket = sSpellItemEnchantmentStore.LookupEntry(item->GetEnchantmentId(PRISMATIC_ENCHANTMENT_SLOT));
            if (!socket || !skilled(socket))
                return nullptr;
        }
        return e;
    }

    Origin EnchantOrigin(Item const* item, uint8 slot, SpellItemEnchantmentEntry const* e)
    {
        Origin o{ GROUP_GEAR, uint8(item->GetSlot() + 1), uint8(PartOf(slot)), item->GetEntry(), "" };
        if (o.part == PART_GEM && e->GemID)
            o.item = e->GemID;
        else if (o.part != PART_SOCKETS)
            o.text = DbcString(e->description);
        return o;
    }

    // Everything the worn items give without an aura: visit(<where from>, <ITEM_MOD_* or GEAR_*>, <amount>). As Player::_ApplyItemBonuses and Player::ApplyEnchantment add it.
    void VisitGear(Player* player, std::function<void(Origin const&, uint32, double)> const& visit)
    {
        for (uint8 slot = EQUIPMENT_SLOT_START; slot < EQUIPMENT_SLOT_END; ++slot)
        {
            Item const* item = player->GetItemByPos(INVENTORY_SLOT_BAG_0, slot);
            if (!item || item->IsBroken())
                continue;
            ItemTemplate const* proto = item->GetTemplate();
            Origin const own{ GROUP_GEAR, uint8(slot + 1), PART_ITEM, item->GetEntry(), "" };
            auto give = [&](uint32 type, double amount) { if (amount) visit(own, type, amount); };

            // An heirloom's stats follow the character's level.
            ScalingStatDistributionEntry const* ssd = proto->ScalingStatDistribution ? sScalingStatDistributionStore.LookupEntry(proto->ScalingStatDistribution) : nullptr;
            ScalingStatValuesEntry const* ssv = proto->ScalingStatValue ? sScalingStatValuesStore.LookupEntry(ssd ? std::min<uint32>(player->GetLevel(), ssd->MaxLevel) : player->GetLevel()) : nullptr;
            for (uint32 i = 0; i < MAX_ITEM_PROTO_STATS; ++i)
            {
                if (ssv && ssd)
                {
                    if (ssd->StatMod[i] >= 0)
                        give(ssd->StatMod[i], int32(ssv->getssdMultiplier(proto->ScalingStatValue) * ssd->Modifier[i] / 10000));
                }
                else if (!ssv && i < proto->StatsCount)
                    give(proto->ItemStat[i].ItemStatType, proto->ItemStat[i].ItemStatValue);
            }
            double armor = proto->Armor;
            if (ssv)
            {
                give(ITEM_MOD_SPELL_POWER, ssv->getSpellBonus(proto->ScalingStatValue));
                if (uint32 const scaled = ssv->getArmorMod(proto->ScalingStatValue))
                    armor = scaled;
                if (player->getClass() == CLASS_DRUID)
                    give(GEAR_FERAL_POWER, ssv->getFeralBonus(proto->ScalingStatValue) + proto->getFeralBonus(ssv->getDPSMod(proto->ScalingStatValue)));
            }
            else if (player->getClass() == CLASS_DRUID)
                give(GEAR_FERAL_POWER, proto->getFeralBonus());
            give(GEAR_ARMOR, armor);
            give(ITEM_MOD_BLOCK_VALUE, proto->Block);
            int32 const resist[MAX_SPELL_SCHOOL] = { 0, int32(proto->HolyRes), int32(proto->FireRes), int32(proto->NatureRes), int32(proto->FrostRes), int32(proto->ShadowRes), int32(proto->ArcaneRes) };
            for (uint32 i = SPELL_SCHOOL_HOLY; i < MAX_SPELL_SCHOOL; ++i)
                give(GEAR_RESISTANCE + i, resist[i]);

            ItemRandomSuffixEntry const* suffix = item->GetItemRandomPropertyId() < 0 ? sItemRandomSuffixStore.LookupEntry(uint32(-item->GetItemRandomPropertyId())) : nullptr;
            for (uint8 e = 0; e < MAX_ENCHANTMENT_SLOT; ++e)
                if (SpellItemEnchantmentEntry const* enchant = WorkingEnchant(player, item, e))
                    for (uint8 k = 0; k < MAX_SPELL_ITEM_ENCHANTMENT_EFFECTS; ++k)
                    {
                        if (enchant->type[k] != ITEM_ENCHANTMENT_TYPE_STAT && enchant->type[k] != ITEM_ENCHANTMENT_TYPE_RESISTANCE)
                            continue;
                        uint32 amount = enchant->amount[k];
                        for (uint8 n = 0; !amount && suffix && n < MAX_ITEM_ENCHANTMENT_EFFECTS; ++n)
                            if (suffix->Enchantment[n] == enchant->ID)
                                amount = uint32(suffix->AllocationPct[n] * item->GetItemSuffixFactor() / 10000);
                        uint32 type = enchant->spellid[k];
                        if (enchant->type[k] == ITEM_ENCHANTMENT_TYPE_RESISTANCE)
                            type = type ? GEAR_RESISTANCE + type : uint32(GEAR_ARMOR);
                        if (amount)
                            visit(EnchantOrigin(item, e, enchant), type, amount);
                    }
        }
    }

    // How an item's stat counts for one of the page's: by how much (0 not at all), and whether as rating.
    struct GearUse { double factor = 0.0; bool rating = false; };

    GearUse UseOf(Player* player, std::string_view key, uint32 type)
    {
        auto any = [type](std::initializer_list<uint32> types) { return std::find(types.begin(), types.end(), type) != types.end(); };
        struct Rated { char const* key; std::initializer_list<uint32> types; };
        static Rated const RATED[] =
        {
            { "mhit", { ITEM_MOD_HIT_MELEE_RATING, ITEM_MOD_HIT_RATING } }, { "rhit", { ITEM_MOD_HIT_RANGED_RATING, ITEM_MOD_HIT_RATING } }, { "shit", { ITEM_MOD_HIT_SPELL_RATING, ITEM_MOD_HIT_RATING } },
            { "mcrit", { ITEM_MOD_CRIT_MELEE_RATING, ITEM_MOD_CRIT_RATING } }, { "rcrit", { ITEM_MOD_CRIT_RANGED_RATING, ITEM_MOD_CRIT_RATING } },
            { "mhaste", { ITEM_MOD_HASTE_MELEE_RATING, ITEM_MOD_HASTE_RATING } }, { "rhaste", { ITEM_MOD_HASTE_RANGED_RATING, ITEM_MOD_HASTE_RATING } }, { "shaste", { ITEM_MOD_HASTE_SPELL_RATING, ITEM_MOD_HASTE_RATING } },
            { "expMh", { ITEM_MOD_EXPERTISE_RATING } }, { "expOh", { ITEM_MOD_EXPERTISE_RATING } }, { "arp", { ITEM_MOD_ARMOR_PENETRATION_RATING } },
            { "dodge", { ITEM_MOD_DODGE_RATING } }, { "parry", { ITEM_MOD_PARRY_RATING } }, { "block", { ITEM_MOD_BLOCK_RATING } }, { "defense", { ITEM_MOD_DEFENSE_SKILL_RATING } },
        };
        for (Rated const& r : RATED)
            if (key == r.key)
                return { any(r.types) ? 1.0 : 0.0, true };
        if (key.starts_with("scrit_"))
            return { any({ ITEM_MOD_CRIT_SPELL_RATING, ITEM_MOD_CRIT_RATING }) ? 1.0 : 0.0, true };
        struct Flat { char const* key; std::initializer_list<uint32> types; };
        static Flat const FLAT[] =
        {
            { "str", { ITEM_MOD_STRENGTH } }, { "agi", { ITEM_MOD_AGILITY } }, { "sta", { ITEM_MOD_STAMINA } }, { "int", { ITEM_MOD_INTELLECT } }, { "spi", { ITEM_MOD_SPIRIT } },
            { "hp", { ITEM_MOD_HEALTH } }, { "ap", { ITEM_MOD_ATTACK_POWER, GEAR_FERAL_POWER } }, { "rap", { ITEM_MOD_ATTACK_POWER, ITEM_MOD_RANGED_ATTACK_POWER } },
            { "heal", { ITEM_MOD_SPELL_POWER, ITEM_MOD_SPELL_HEALING_DONE } }, { "hpRegen", { ITEM_MOD_HEALTH_REGEN } }, { "hpRegenCombat", { ITEM_MOD_HEALTH_REGEN } }, { "mana5", { ITEM_MOD_MANA_REGENERATION } }, { "mana5c", { ITEM_MOD_MANA_REGENERATION } },
            { "spen", { ITEM_MOD_SPELL_PENETRATION } }, { "blockValue", { ITEM_MOD_BLOCK_VALUE } }, { "armor", { GEAR_ARMOR } }, { "resilience", { ITEM_MOD_RESILIENCE_RATING, ITEM_MOD_CRIT_TAKEN_RATING, ITEM_MOD_CRIT_TAKEN_MELEE_RATING } },
        };
        for (Flat const& f : FLAT)
            if (key == f.key)
                return { any(f.types) ? 1.0 : 0.0 };
        if (key == "power")
            return { type == ITEM_MOD_MANA && player->getPowerType() == POWER_MANA ? 1.0 : 0.0 };
        if (key.starts_with("sp_"))
            return { any({ ITEM_MOD_SPELL_POWER, ITEM_MOD_SPELL_DAMAGE_DONE }) ? 1.0 : 0.0 };
        if (key.starts_with("res_"))
            return { type > GEAR_RESISTANCE && type < GEAR_RESISTANCE + MAX_SPELL_SCHOOL && key.substr(4) == SCHOOL_KEY[type - GEAR_RESISTANCE] ? 1.0 : 0.0 };
        return { };
    }

    // The rating behind a stat, MAX_COMBAT_RATING for one without.
    CombatRating RatingOf(std::string_view key)
    {
        static std::map<std::string, CombatRating, std::less<>> const list =
        {
            { "mhit", CR_HIT_MELEE }, { "rhit", CR_HIT_RANGED }, { "shit", CR_HIT_SPELL }, { "mcrit", CR_CRIT_MELEE }, { "rcrit", CR_CRIT_RANGED }, { "mhaste", CR_HASTE_MELEE }, { "rhaste", CR_HASTE_RANGED }, { "shaste", CR_HASTE_SPELL },
            { "expMh", CR_EXPERTISE }, { "expOh", CR_EXPERTISE }, { "arp", CR_ARMOR_PENETRATION }, { "dodge", CR_DODGE }, { "parry", CR_PARRY }, { "block", CR_BLOCK }, { "defense", CR_DEFENSE_SKILL }, { "resilience", CR_CRIT_TAKEN_MELEE },
        };
        if (key.starts_with("scrit_"))
            return CR_CRIT_SPELL;
        auto const found = list.find(key);
        return found == list.end() ? CombatRating(MAX_COMBAT_RATING) : found->second;
    }

    // Where an aura on the character belongs. Whatever lasts for a time is a buff, also one a trinket or a talent set off.
    Origin OriginOf(Player* player, AuraEffect const* effect)
    {
        Aura const* aura = effect->GetBase();
        if (GetTalentSpellPos(effect->GetId()))
            return { GROUP_TALENTS, 0, PART_ITEM, 0, "" };
        bool const lasting = aura->IsPassive() || aura->IsPermanent();
        if (ObjectGuid const guid = aura->GetCastItemGUID(); guid && lasting)
            if (Item const* item = player->GetItemByGuid(guid))
                if (item->IsEquipped())
                {
                    for (uint8 e = 0; e < MAX_ENCHANTMENT_SLOT; ++e)
                        if (SpellItemEnchantmentEntry const* enchant = WorkingEnchant(player, item, e))
                            for (uint8 k = 0; k < MAX_SPELL_ITEM_ENCHANTMENT_EFFECTS; ++k)
                                if (enchant->type[k] == ITEM_ENCHANTMENT_TYPE_EQUIP_SPELL && enchant->spellid[k] == effect->GetId())
                                    return EnchantOrigin(item, e, enchant);
                    return { GROUP_GEAR, uint8(item->GetSlot() + 1), PART_EFFECT, item->GetEntry(), "" };
                }
        if (lasting)
            for (ItemSetEffect const* set : player->ItemSetEff)
                if (set)
                    for (SpellInfo const* spell : set->spells)
                        if (spell && spell->Id == effect->GetId())
                        {
                            ItemSetEntry const* entry = sItemSetStore.LookupEntry(set->setid);
                            return { GROUP_GEAR, 0, PART_SET, 0, entry ? DbcString(entry->name) : "" };
                        }
        if (aura->IsPassive() && effect->GetCasterGUID() == player->GetGUID())
            return { GROUP_TALENTS, 0, PART_ITEM, 0, "" };
        AuraApplication const* applied = aura->GetApplicationOfTarget(player->GetGUID());
        return { uint8(applied && !applied->IsPositive() ? GROUP_DEBUFFS : GROUP_BUFFS), 0, PART_ITEM, 0, "" };
    }

    // Whether an aura that asks for a weapon counts for the stat with the ones worn.
    bool Fits(Player* player, std::string_view key, SpellInfo const* spell)
    {
        if (spell->EquippedItemClass == -1)
            return true;
        if (key == "arp")
            return player->HasItemFitToSpellRequirements(spell);
        if (key != "expMh" && key != "expOh" && key != "mcrit" && key != "rcrit")
            return true;
        Item const* weapon = player->GetWeaponForAttack(key == "expOh" ? OFF_ATTACK : key == "rcrit" ? RANGED_ATTACK : BASE_ATTACK, true);
        return weapon && weapon->IsFitToSpellRequirements(spell);
    }

    // What an aura adds to the stat, with the sign and in the unit of the stat's total. Some give a share of another stat.
    double AmountOf(Player* player, std::string_view key, AuraEffect const* effect)
    {
        double const amount = effect->GetAmount();
        auto share = [&](int32 stat) { return stat >= 0 && stat < MAX_STATS ? player->GetStat(Stats(stat)) * amount / 100.0 : 0.0; };
        switch (effect->GetAuraType())
        {
            case SPELL_AURA_MOD_ATTACK_POWER_OF_STAT_PERCENT:
            case SPELL_AURA_MOD_RANGED_ATTACK_POWER_OF_STAT_PERCENT:
            case SPELL_AURA_MOD_MANA_REGEN_FROM_STAT: return share(effect->GetMiscValue());
            case SPELL_AURA_MOD_SPELL_DAMAGE_OF_STAT_PERCENT: return share(effect->GetMiscValueB());
            case SPELL_AURA_MOD_SPELL_HEALING_OF_STAT_PERCENT: return share(effect->GetSpellInfo()->Effects[effect->GetEffIndex()].MiscValue);
            case SPELL_AURA_MOD_SPELL_DAMAGE_OF_ATTACK_POWER:
            case SPELL_AURA_MOD_SPELL_HEALING_OF_ATTACK_POWER: return player->GetTotalAttackPowerValue(BASE_ATTACK) * amount / 100.0;
            case SPELL_AURA_MOD_ATTACK_POWER_OF_ARMOR: return amount ? player->GetArmor() / amount : 0.0;
            case SPELL_AURA_MOD_TARGET_RESISTANCE: return -amount;
            // The core takes these off the enemy's hit; the page shows what they add to its miss.
            case SPELL_AURA_MOD_ATTACKER_MELEE_HIT_CHANCE:
            case SPELL_AURA_MOD_ATTACKER_RANGED_HIT_CHANCE:
            case SPELL_AURA_MOD_ATTACKER_SPELL_HIT_CHANCE: return -amount;
            // Every 2 seconds in the core, every 5 on the page. SPELL_AURA_MOD_REGEN counts 5 seconds itself.
            case SPELL_AURA_MOD_HEALTH_REGEN_IN_COMBAT: return amount * 2.5;
            case SPELL_AURA_MOD_REGEN_DURING_COMBAT: return key == "hpRegenCombat" ? SpiritHealth(player) * amount / 40.0 : amount;
            // A share of the mana from spirit, all of it at 100% (Player::UpdateManaRegen).
            case SPELL_AURA_MOD_MANA_REGEN_INTERRUPT:
                if (key != "mana5c")
                    return amount;
                return std::sqrt(player->GetStat(STAT_INTELLECT)) * player->OCTRegenMPPerSpirit() * player->GetTotalAuraMultiplierByMiscValue(SPELL_AURA_MOD_POWER_REGEN_PERCENT, POWER_MANA) * 5.0 * amount / std::max(100, player->GetTotalAuraModifier(SPELL_AURA_MOD_MANA_REGEN_INTERRUPT));
            case SPELL_AURA_MOD_RATING_FROM_STAT: return int32(share(effect->GetMiscValueB()));
            default: return amount;
        }
    }

    // How much of a rating each group gives.
    std::array<double, GROUP_DEBUFFS + 1> RatingByGroup(Player* player, std::string_view key)
    {
        std::array<double, GROUP_DEBUFFS + 1> sum = { };
        VisitGear(player, [&](Origin const& from, uint32 type, double amount) { sum[from.group] += UseOf(player, key, type).factor * amount; });
        CombatRating const rating = RatingOf(key);
        for (AuraType type : { SPELL_AURA_MOD_RATING, SPELL_AURA_MOD_RATING_FROM_STAT })
            for (AuraEffect const* effect : player->GetAuraEffectsByType(type))
                if (effect->GetMiscValue() & (1 << rating))
                    sum[OriginOf(player, effect).group] += AmountOf(player, key, effect);
        return sum;
    }

    // The 15% ranged haste every hunter has since patch 3.1, and what mod-individual-progression takes it away with before.
    constexpr uint32 AUTO_SHOT_HASTE = 34082;
    constexpr uint32 AUTO_SHOT_NO_HASTE = 89507;

    void HandleSources(Player* player, std::string const& req, std::vector<std::string_view> const& args)
    {
        if (args.size() < 3)
            return SendError(player, req, "none");
        std::string_view const key = args[2];
        struct Source
        {
            Origin from;
            uint32 spell = 0;
            char how = 'f';
            auto operator<=>(Source const&) const = default;
        };
        std::map<Source, double> amounts;
        VisitGear(player, [&](Origin const& from, uint32 type, double amount)
        {
            if (GearUse const use = UseOf(player, key, type); use.factor)
                amounts[{ from, 0, use.rating ? 'r' : 'f' }] += amount * use.factor;
        });
        // Before patch 3.1 the progression module takes the shots' own 15% away with a spell of its own: neither is a source then.
        bool const noOwnHaste = key == "rhaste" && player->HasAura(AUTO_SHOT_HASTE) && player->HasAura(AUTO_SHOT_NO_HASTE);
        for (std::vector<AuraStat> const* list : { &PureStats(), &PartStats() })
            for (AuraStat const& stat : *list)
                if (key == stat.key)
                    for (AuraEffect const* effect : player->GetAuraEffectsByType(stat.type))
                        if (Counts(stat, effect) && effect->GetAmount() && Fits(player, key, effect->GetSpellInfo()) && !(noOwnHaste && (effect->GetId() == AUTO_SHOT_HASTE || effect->GetId() == AUTO_SHOT_NO_HASTE)))
                            amounts[{ OriginOf(player, effect), effect->GetId(), stat.multiplies ? 'p' : 'f' }] += AmountOf(player, key, effect);
        if (CombatRating const rating = RatingOf(key); rating != MAX_COMBAT_RATING)
            for (AuraType type : { SPELL_AURA_MOD_RATING, SPELL_AURA_MOD_RATING_FROM_STAT })
                for (AuraEffect const* effect : player->GetAuraEffectsByType(type))
                    if (effect->GetMiscValue() & (1 << rating))
                        amounts[{ OriginOf(player, effect), effect->GetId(), key == "resilience" ? 'f' : 'r' }] += AmountOf(player, key, effect);
        std::vector<std::string> rows;
        // What comes from no aura and no item.
        auto rate = [&rows](double percent, Group group, std::string const& name)
        {
            if (std::fabs(percent) >= 0.005)
                rows.push_back("0," + Num(percent) + ",p,S,0,0," + std::to_string(group) + ",0,0," + (name.empty() ? "-" : Escape(name)));
        };
        rate((ServerRate(key) - 1.0) * 100.0, GROUP_SERVER, "");
        for (ExperienceChange const& change : OwnChanges(player, key))
            rate(change.percent, GROUP_OWN, change.name);
        for (auto const& [what, amount] : amounts)
        {
            if (std::fabs(amount) < 0.005)
                continue;
            std::string kind = ",S,0,0,";
            if (TalentSpellPos const* talent = what.spell ? GetTalentSpellPos(what.spell) : nullptr)
                kind = ",T," + std::to_string(talent->talent_id) + "," + std::to_string(uint32(talent->rank)) + ",";
            else if (what.from.item)
                kind = ",I," + std::to_string(what.from.item) + ",0,";
            rows.push_back(std::to_string(what.spell) + "," + Num(amount) + "," + what.how + kind + std::to_string(what.from.group) + "," + std::to_string(what.from.slot) + "," + std::to_string(what.from.part) + "," + Escape(what.from.text));
        }
        Answer(player, "CSTH", req, "", rows);
    }

    // ---- a target ------------------------------------------------------------------------------

    struct Target
    {
        Unit* unit = nullptr; // the real one, for T
        char kind = 'S';
        int32 level = 1;
        bool player = false;
        bool pet = false;
        bool behind = true;
        float missMelee = 5.0f;
        float missRanged = 5.0f;
        float spellHit = 0.0f;   // added to the hit chance of spells
        float dodge = 5.0f;
        float parry = 0.0f;
        float block = 0.0f;
        float blockValue = 0.0f;
        float armor = 0.0f;
        std::array<float, MAX_SPELL_SCHOOL> resist = { };
        int32 defense = 5;
        float critMelee = 0.0f;  // added to a melee crit chance: auras and resilience
        float critRanged = 0.0f;
        float critSpell = 0.0f;
        float cut = 0.0f;        // resilience: the share off everything, and off a crit first
        float critCut = 0.0f;
        // What a raid's debuffs add that the core doesn't count for a real target.
        float raidCrit = 0.0f;
        float raidSpellCrit = 0.0f;
        float physicalTaken = 1.0f;
        float magicTaken = 1.0f;
        float Takes(SpellSchoolMask mask) const { return (mask & SPELL_SCHOOL_MASK_NORMAL) ? physicalTaken : magicTaken; }
    };

    // Reads <target>, <behind>, <armor>, <resilience> from args. False when T has no target.
    bool ReadTarget(Player* player, std::vector<std::string_view> const& args, std::size_t at, Target& t)
    {
        t.kind = args.size() > at && !args[at].empty() ? args[at][0] : 'S';
        t.behind = !(args.size() > at + 1 && args[at + 1] == "0");
        int32 const own = player->GetLevel();
        if (t.kind == 'T')
        {
            Unit* unit = TargetOf(player);
            if (!unit || unit == player)
                return false;
            t.unit = unit;
            t.level = unit->getLevelForTarget(player);
            t.player = unit->IsPlayer();
            t.pet = unit->IsPet();
            t.missMelee = unit->GetUnitMissChance(BASE_ATTACK);
            t.missRanged = unit->GetUnitMissChance(RANGED_ATTACK);
            t.spellHit = float(unit->GetTotalAuraModifierByMiscMask(SPELL_AURA_MOD_ATTACKER_SPELL_HIT_CHANCE, SPELL_SCHOOL_MASK_MAGIC));
            t.dodge = unit->GetUnitDodgeChance();
            t.parry = unit->GetUnitParryChance();
            t.block = unit->GetUnitBlockChance();
            if (Creature* creature = unit->ToCreature())
            {
                if (creature->HasFlagsExtra(CREATURE_FLAG_EXTRA_NO_DODGE))
                    t.dodge = 0.0f;
                if (creature->HasFlagsExtra(CREATURE_FLAG_EXTRA_NO_PARRY))
                    t.parry = 0.0f;
                if (creature->HasFlagsExtra(CREATURE_FLAG_EXTRA_NO_BLOCK))
                    t.block = 0.0f;
            }
            t.blockValue = float(unit->GetShieldBlockValue());
            t.armor = float(unit->GetArmor());
            for (uint8 i = SPELL_SCHOOL_HOLY; i < MAX_SPELL_SCHOOL; ++i)
                t.resist[i] = float(unit->GetResistance(SpellSchools(i)));
            t.defense = unit->GetDefenseSkillValue(player);
            float const both = float(unit->GetTotalAuraModifier(SPELL_AURA_MOD_ATTACKER_SPELL_AND_WEAPON_CRIT_CHANCE));
            t.critMelee = both + unit->GetTotalAuraModifier(SPELL_AURA_MOD_ATTACKER_MELEE_CRIT_CHANCE) - unit->GetMeleeCritChanceReduction();
            t.critRanged = both + unit->GetTotalAuraModifier(SPELL_AURA_MOD_ATTACKER_RANGED_CRIT_CHANCE) - unit->GetMeleeCritChanceReduction();
            t.critSpell = both + unit->GetMaxNegativeAuraModifierByMiscMask(SPELL_AURA_MOD_ATTACKER_SPELL_CRIT_CHANCE, SPELL_SCHOOL_MASK_MAGIC) + unit->GetMaxPositiveAuraModifierByMiscMask(SPELL_AURA_MOD_ATTACKER_SPELL_CRIT_CHANCE, SPELL_SCHOOL_MASK_MAGIC) - unit->GetSpellCritChanceReduction();
            float const reduction = unit->GetMeleeCritChanceReduction();
            t.cut = std::min(reduction * 2.0f, 100.0f) / 100.0f;
            t.critCut = std::min(reduction * 2.2f, 33.0f) / 100.0f;
            return true;
        }
        if (t.kind == 'P')
        {
            uint32 armor = 0, resilience = 0;
            if (args.size() > at + 2)
                ParseUInt(args[at + 2], armor);
            if (args.size() > at + 3)
                ParseUInt(args[at + 3], resilience);
            t.level = own;
            t.player = true;
            t.parry = 5.0f;
            t.armor = float(std::min(armor, MAX_ARMOR_ASKED));
            float const reduction = std::min(resilience, MAX_RESILIENCE_ASKED) * player->GetRatingMultiplier(CR_CRIT_TAKEN_MELEE);
            t.cut = std::min(reduction * 2.0f, 100.0f) / 100.0f;
            t.critCut = std::min(reduction * 2.2f, 33.0f) / 100.0f;
            t.critMelee = t.critRanged = t.critSpell = -reduction;
        }
        else
        {
            if (t.kind != 'D' && t.kind != 'R')
                t.kind = 'S';
            t.level = own + (t.kind == 'R' ? 3 : t.kind == 'D' ? 2 : 0);
            t.dodge = t.kind == 'R' ? 5.85f : 5.0f;
            t.parry = t.kind == 'R' ? 13.4f : 5.0f;
            t.block = 5.0f;
            t.blockValue = t.level / 2.0f;
            if (CreatureBaseStats const* base = sObjectMgr->GetCreatureBaseStats(uint8(std::min(t.level, 83)), CLASS_WARRIOR))
                t.armor = base->BaseArmor;
        }
        t.defense = t.level * 5;
        return true;
    }

    // Puts the debuffs of a raid on a creature. A real one gets only what it doesn't have.
    void AddRaidDebuffs(Player* player, Target& t)
    {
        if (t.player)
            return;
        RaidBuffs::Debuffs const d = RaidBuffs::OnBoss(player->GetLevel());
        if (!t.unit)
        {
            t.armor *= d.armor;
            t.physicalTaken = d.physical;
            t.magicTaken = d.magic;
            t.critMelee += d.crit;
            t.critRanged += d.crit;
            t.critSpell += d.crit + d.spellCrit;
            t.spellHit += d.spellHit;
            return;
        }
        auto rest = [](float full, float have) { return have > 0.0f ? full / have : full; };
        t.armor *= std::min(1.0f, rest(d.armor, t.unit->GetTotalAuraMultiplierByMiscMask(SPELL_AURA_MOD_RESISTANCE_PCT, SPELL_SCHOOL_MASK_NORMAL)));
        t.physicalTaken = std::max(1.0f, rest(d.physical, t.unit->GetTotalAuraMultiplierByMiscMask(SPELL_AURA_MOD_DAMAGE_PERCENT_TAKEN, SPELL_SCHOOL_MASK_NORMAL)));
        t.magicTaken = std::max(1.0f, rest(d.magic, t.unit->GetTotalAuraMultiplierByMiscMask(SPELL_AURA_MOD_DAMAGE_PERCENT_TAKEN, SPELL_SCHOOL_MASK_FIRE)));
        float const crit = float(t.unit->GetTotalAuraModifier(SPELL_AURA_MOD_ATTACKER_SPELL_AND_WEAPON_CRIT_CHANCE));
        t.raidCrit = std::max(0.0f, d.crit - crit);
        t.raidSpellCrit = t.raidCrit + std::max(0.0f, d.spellCrit - float(t.unit->GetTotalAuraModifierByMiscMask(SPELL_AURA_MOD_ATTACKER_SPELL_CRIT_CHANCE, SPELL_SCHOOL_MASK_MAGIC)));
        t.critMelee += t.raidCrit;
        t.critRanged += t.raidCrit;
        t.critSpell += t.raidSpellCrit;
        t.spellHit += std::max(0.0f, d.spellHit - t.spellHit);
    }

    // A swing's miss, dodge, parry, and block before they share one roll.
    struct Odds
    {
        float miss = 0.0f;
        float dodge = 0.0f;
        float parry = 0.0f;
        float block = 0.0f;
        float crit = 0.0f;
    };

    Odds PhysicalOdds(Player* player, Target const& t, WeaponAttackType type, bool swing, SpellInfo const* spell)
    {
        Odds o;
        bool const ranged = type == RANGED_ATTACK;
        int32 const skill = player->GetWeaponSkillValue(type, t.unit);
        int32 const diff = skill - t.level * 5;
        float hit = ranged ? player->m_modRangedHitChance : player->m_modMeleeHitChance;
        if (spell)
        {
            float chance = 100.0f;
            player->ApplySpellMod(spell->Id, SPELLMOD_RESIST_MISS_CHANCE, chance);
            hit += chance - 100.0f;
        }
        o.miss = spell && spell->HasAttribute(SPELL_ATTR7_NO_ATTACK_MISS) ? 0.0f : PhysicalMiss(ranged ? t.missRanged : t.missMelee, swing && !ranged && player->HasOffhandWeaponForAttack(), diff, t.player, hit);
        if (!ranged && !(spell && spell->HasAttribute(SPELL_ATTR0_NO_ACTIVE_DEFENSE)))
        {
            float const expertise = player->GetExpertiseDodgeOrParryReduction(type);
            float const bonus = diff * 0.04f;
            if (t.dodge > 0.0f && !(t.behind && t.player) && !(spell && spell->HasAttribute(SPELL_ATTR7_NO_ATTACK_DODGE)))
                o.dodge = std::max(0.0f, (t.dodge - expertise + player->GetTotalAuraModifierByMiscValue(SPELL_AURA_MOD_COMBAT_RESULT_CHANCE, VICTIMSTATE_DODGE)) * player->GetTotalAuraMultiplier(SPELL_AURA_MOD_ENEMY_DODGE) - bonus);
            if (t.parry > 0.0f && !t.behind && !(spell && spell->HasAttribute(SPELL_ATTR7_NO_ATTACK_PARRY)))
                o.parry = std::max(0.0f, t.parry - expertise - bonus);
            if (swing && t.block > 0.0f && !t.behind)
                o.block = std::max(0.0f, t.block - bonus);
        }
        return o;
    }

    float PhysicalCrit(Player* player, Target const& t, WeaponAttackType type, float own)
    {
        return std::max(0.0f, own + (type == RANGED_ATTACK ? t.critRanged : t.critMelee) + SkillCrit(t.defense - int32(player->GetLevel()) * 5, t.player));
    }

    // The share of physical damage that gets through the target's armor.
    float ThroughArmor(Player* player, Target const& t, SpellInfo const* spell)
    {
        float armor = t.armor + player->GetTotalAuraModifierByMiscMask(SPELL_AURA_MOD_TARGET_RESISTANCE, SPELL_SCHOOL_MASK_NORMAL);
        if (spell)
            player->ApplySpellMod(spell->Id, SPELLMOD_IGNORE_ARMOR, armor);
        for (AuraEffect const* effect : player->GetAuraEffectsByType(SPELL_AURA_MOD_ABILITY_IGNORE_TARGET_RESIST))
            if ((effect->GetMiscValue() & SPELL_SCHOOL_MASK_NORMAL) && effect->IsAffectedOnSpell(spell))
                armor = std::floor(AddPct(armor, -effect->GetAmount()));
        return 1.0f - ArmorStops(ArmorAfterPenetration(armor, float(t.level), PenetrationAuras(player, spell) + player->GetRatingBonusValue(CR_ARMOR_PENETRATION)), player->GetLevel());
    }

    float ThroughResist(Player* player, Target const& t, SpellSchoolMask mask)
    {
        if (mask & SPELL_SCHOOL_MASK_NORMAL)
            return 1.0f;
        // Holy resistance exists for creatures only.
        if ((mask & SPELL_SCHOOL_MASK_HOLY) && t.player)
            return 1.0f;
        float const base = t.resist[GetFirstSchoolInMask(mask)] + player->GetTotalAuraModifierByMiscMask(SPELL_AURA_MOD_TARGET_RESISTANCE, mask) - player->GetSpellPenetrationItemMod();
        return 1.0f - AverageResist(std::max(base, 0.0f) + std::max(t.level - int32(player->GetLevel()), 0) * 5.0f, player->GetLevel());
    }

    float SpellMiss(Player* player, Target const& t, SpellInfo const* spell)
    {
        if (spell && (spell->HasAttribute(SPELL_ATTR3_ALWAYS_HIT) || spell->HasAttribute(SPELL_ATTR7_NO_ATTACK_MISS)))
            return 0.0f;
        float hit = 100.0f - SpellBaseMiss(t.level - int32(player->GetLevel()), sWorld->getRate(t.player ? RATE_MISS_CHANCE_MULTIPLIER_TARGET_PLAYER : RATE_MISS_CHANCE_MULTIPLIER_TARGET_CREATURE));
        if (spell)
        {
            int32 chance = int32(hit);
            player->ApplySpellMod(spell->Id, SPELLMOD_RESIST_MISS_CHANCE, chance);
            hit = float(chance) + player->GetTotalAuraModifierByMiscMask(SPELL_AURA_MOD_INCREASES_SPELL_PCT_TO_HIT, spell->GetSchoolMask());
        }
        return 100.0f - std::clamp(hit + t.spellHit + player->m_modSpellHitChance, 1.0f, 100.0f);
    }

    // What a swing's damage becomes with bonuses against this target, before armor and crits.
    float AgainstTarget(Player* player, Target const& t, float damage, WeaponAttackType type, SpellInfo const* spell, SpellSchoolMask mask)
    {
        if (damage <= 0.0f)
            return 0.0f;
        Unit* victim = t.unit ? t.unit : player;
        uint32 done = uint32(damage);
        // With no real target the player stands in for one, so that an ability's own modifiers count; a plain swing has none.
        if (t.unit || spell)
            done = player->MeleeDamageBonusDone(victim, done, type, spell, mask);
        if (t.unit)
            done = t.unit->MeleeDamageBonusTaken(player, done, type, spell, mask);
        return float(done) * t.Takes(mask);
    }

    float SwingCritFactor(Player* player, Target const& t, WeaponAttackType type)
    {
        float extra = 0.0f;
        if (type != RANGED_ATTACK)
            extra = (player->GetTotalAuraMultiplierByMiscMask(SPELL_AURA_MOD_CRIT_DAMAGE_BONUS, SPELL_SCHOOL_MASK_NORMAL) - 1.0f) * 100.0f;
        if (t.unit)
        {
            extra += t.unit->GetTotalAuraModifier(type == RANGED_ATTACK ? SPELL_AURA_MOD_ATTACKER_RANGED_CRIT_DAMAGE : SPELL_AURA_MOD_ATTACKER_MELEE_CRIT_DAMAGE);
            extra += player->GetTotalAuraModifierByMiscMask(SPELL_AURA_MOD_CRIT_PERCENT_VERSUS, t.unit->GetCreatureTypeMask());
        }
        return 2.0f * (1.0f + extra / 100.0f);
    }

    // ---- the caps against a target --------------------------------------------------------------

    enum SourceKind : uint8 { SOURCE_SPELL, SOURCE_TALENT, SOURCE_ITEM, SOURCE_SKILL, SOURCE_RESILIENCE };
    enum SourceFlags : uint8 { SOURCE_EXTRA = 1, SOURCE_OTHERS = 2 };

    struct CapSource
    {
        uint32 spell = 0;
        uint8 kind = SOURCE_SPELL;
        uint32 id = 0;
        int32 rank = 0;
        int32 playerClass = 0; // of a talent or a raid buff
        int32 tree = -1;
        uint8 flags = 0;
        uint8 group = GROUP_BUFFS;
        auto operator<=>(CapSource const&) const = default;
    };

    using AddRow = std::function<void(std::string const&, std::initializer_list<double>)>;

    // A talent by one of its ranks' spells, with its class and tree.
    CapSource TalentSource(uint32 spell)
    {
        CapSource s;
        s.spell = spell;
        if (TalentSpellPos const* pos = GetTalentSpellPos(spell))
        {
            s.kind = SOURCE_TALENT;
            s.group = GROUP_TALENTS;
            s.id = pos->talent_id;
            s.rank = pos->rank;
            if (TalentEntry const* talent = sTalentStore.LookupEntry(pos->talent_id))
                if (TalentTabEntry const* tab = sTalentTabStore.LookupEntry(talent->TalentTab))
                {
                    s.tree = int32(tab->tabpage);
                    for (int32 i = 1; i < MAX_CLASSES; ++i)
                        if (tab->ClassMask & (1u << (i - 1)))
                            s.playerClass = i;
                }
        }
        return s;
    }

    CapSource SourceOf(Player* player, AuraEffect const* effect, uint8 flags = 0)
    {
        CapSource s = TalentSource(effect->GetId());
        Origin const from = OriginOf(player, effect);
        s.group = from.group;
        if (s.kind != SOURCE_TALENT && from.item)
        {
            s.kind = SOURCE_ITEM;
            s.id = from.item;
        }
        s.flags = flags | (effect->GetCasterGUID() != player->GetGUID() ? SOURCE_OTHERS : 0);
        return s;
    }

    // Raid buffs the page can assume. Spell hit: Misery (33193) or Improved Faerie Fire (33602), 3% on the target. Spell haste: Wrath of Air Totem (3738), 5%, and Swift Retribution (53648) or Improved Moonkin Form (48396), 3%. The two of a pair do not add up (spell_group 1051 and 1056).
    constexpr uint32 MISERY = 33193, MISERY_DEBUFF = 33196, IMPROVED_FAERIE_FIRE = 33602, WRATH_OF_AIR = 3738, WRATH_OF_AIR_BUFF = 2895, SWIFT_RETRIBUTION = 53648, IMPROVED_MOONKIN = 48396;
    constexpr float RAID_SPELL_HIT = 3.0f, RAID_WRATH_OF_AIR = 5.0f, RAID_HASTE = 3.0f;

    // The talent behind one of the two spell hit debuffs, 0 for any other aura.
    uint32 HitDebuff(AuraEffect const* effect)
    {
        SpellInfo const* spell = effect->GetSpellInfo();
        if (spell->GetFirstRankSpell()->Id == MISERY_DEBUFF)
            return MISERY;
        if (spell->SpellFamilyName == SPELLFAMILY_DRUID && (spell->SpellFamilyFlags[0] & 0x400))
            return IMPROVED_FAERIE_FIRE;
        return 0;
    }

    // What the character's own talents add to the hit chance of one spell alone.
    int32 OwnSpellHit(Player* player, SpellInfo const* spell, int32 chance)
    {
        int32 const before = chance;
        player->ApplySpellMod(spell->Id, SPELLMOD_RESIST_MISS_CHANCE, chance);
        return chance - before + player->GetTotalAuraModifierByMiscMask(SPELL_AURA_MOD_INCREASES_SPELL_PCT_TO_HIT, spell->GetSchoolMask());
    }

    // The spell whose talents count: the one asked for, else the damage spell that talents help most. Null when none is helped.
    SpellInfo const* HitSpell(Player* player, std::string_view asked, int32 chance)
    {
        uint32 id = 0;
        if (ParseUInt(asked, id) && id && player->HasActiveSpell(id))
            if (SpellInfo const* spell = sSpellMgr->GetSpellInfo(id); spell && spell->DmgClass == SPELL_DAMAGE_CLASS_MAGIC)
                return spell;
        SpellInfo const* best = nullptr;
        int32 most = 0;
        for (auto const& known : player->GetSpellMap())
        {
            SpellInfo const* spell = sSpellMgr->GetSpellInfo(known.first);
            if (!spell || spell->DmgClass != SPELL_DAMAGE_CLASS_MAGIC || spell->IsPositive() || !player->HasActiveSpell(known.first))
                continue;
            if (!spell->HasEffect(SPELL_EFFECT_SCHOOL_DAMAGE) && !spell->HasEffect(SPELL_EFFECT_HEALTH_LEECH) && !spell->HasAura(SPELL_AURA_PERIODIC_DAMAGE) && !spell->HasAura(SPELL_AURA_PERIODIC_LEECH))
                continue;
            int32 const helped = OwnSpellHit(player, spell, chance);
            if (helped > most)
            {
                most = helped;
                best = spell;
            }
        }
        return best;
    }

    // The bar of every cap, and the most a stat can do. whiteCrit: the main hand's share of swings that miss, avoidance, and glancing blows leave.
    void AddCaps(Player* player, Target const& t, std::string_view askedSpell, double whiteCrit, AddRow const& add)
    {
        // As in WorkOut: asking for modifiers must not use up those of a spell being cast.
        struct Hold
        {
            Player* player;
            Spell* spell;
            explicit Hold(Player* p) : player(p), spell(p->m_spellModTakingSpell) { p->m_spellModTakingSpell = nullptr; }
            ~Hold() { player->m_spellModTakingSpell = spell; }
        } const hold(player);

        int32 const own = player->GetLevel();
        auto points = [player](CombatRating cr) { return int32(player->GetUInt32Value(static_cast<uint16>(PLAYER_FIELD_COMBAT_RATING_1) + cr)); };
        // enough(<what a rating is worth>, <with raid buffs>) says whether the cap is reached.
        auto cap = [&](std::string const& key, double have, double need, CombatRating cr, auto enough, double assumed = 0.0)
        {
            float const worth = player->GetRatingMultiplier(cr);
            auto missing = [&](bool raid)
            {
                if (worth <= 0.0f)
                    return 0;
                double const now = points(cr);
                return LeastRating(now + (need - have - (raid ? assumed : 0.0)) / worth, [&](int rating) { return enough(float(rating) * worth, raid); }) - points(cr);
            };
            add(key, { have, need, double(missing(false)), assumed, double(missing(true)) });
        };
        // stat: the page's key of the stat the cap belongs to.
        auto sources = [&](std::string const& key, std::string_view stat, std::map<CapSource, double> const& list)
        {
            auto const rating = RatingByGroup(player, stat);
            add("gr_" + key, { rating[GROUP_GEAR], rating[GROUP_TALENTS], rating[GROUP_BUFFS], rating[GROUP_DEBUFFS] });
            int32 n = 0;
            for (auto const& [s, amount] : list)
                if (std::fabs(amount) >= 0.005)
                    add("by_" + key + "_" + std::to_string(++n), { double(s.spell), amount, double(s.kind), double(s.id), double(s.rank), double(s.playerClass), double(s.tree), double(s.flags), double(s.group) });
        };
        auto assume = [&](std::string const& key, int32 line, double amount, Group group, std::initializer_list<CapSource> buffs)
        {
            int32 n = 0;
            for (CapSource const& s : buffs)
                add("as_" + key + "_" + std::to_string(line) + "_" + std::to_string(++n), { double(s.spell), amount, double(s.kind), double(s.id), double(s.rank), double(s.playerClass), double(s.tree), double(group) });
        };
        auto auras = [&](std::map<CapSource, double>& list, AuraType type, uint8 flags = 0)
        {
            for (AuraEffect const* effect : player->GetAuraEffectsByType(type))
                list[SourceOf(player, effect, flags)] += effect->GetAmount();
        };

        // Hit with weapons.
        int32 const skill = player->GetWeaponSkillValue(BASE_ATTACK, t.unit);
        float const baseMiss = t.missMelee + SkillMiss(skill - t.level * 5, t.player);
        std::map<CapSource, double> hit;
        auras(hit, SPELL_AURA_MOD_HIT_CHANCE);
        float const flatMelee = player->m_modMeleeHitChance - player->GetRatingBonusValue(CR_HIT_MELEE);
        cap("capMelee", player->m_modMeleeHitChance, baseMiss, CR_HIT_MELEE, [&](float worth, bool) { return NeverMisses(baseMiss, flatMelee + worth); });
        sources("capMelee", "mhit", hit);
        if (player->HasOffhandWeaponForAttack())
            cap("maxDual", player->m_modMeleeHitChance, baseMiss + 19.0f, CR_HIT_MELEE, [&](float worth, bool) { return NeverMisses(baseMiss + 19.0f, flatMelee + worth); });
        if (HasWeapon(player, RANGED_ATTACK))
        {
            float const miss = t.missRanged + SkillMiss(player->GetWeaponSkillValue(RANGED_ATTACK, t.unit) - t.level * 5, t.player);
            float const flat = player->m_modRangedHitChance - player->GetRatingBonusValue(CR_HIT_RANGED);
            cap("capRanged", player->m_modRangedHitChance, miss, CR_HIT_RANGED, [&](float worth, bool) { return NeverMisses(miss, flat + worth); });
            sources("capRanged", "rhit", hit);
        }

        // Spell hit. The cap is what the levels ask for; talents for some spells only and debuffs on the target count toward it, as the character window leaves them out.
        {
            float const miss = SpellBaseMiss(t.level - own, sWorld->getRate(t.player ? RATE_MISS_CHANCE_MULTIPLIER_TARGET_PLAYER : RATE_MISS_CHANCE_MULTIPLIER_TARGET_CREATURE));
            int32 const chance = int32(std::lround(100.0f - miss));
            SpellInfo const* spell = HitSpell(player, askedSpell, chance);
            int32 const talents = spell ? OwnSpellHit(player, spell, chance) : 0;
            std::map<CapSource, double> list;
            auras(list, SPELL_AURA_MOD_SPELL_HIT_CHANCE);
            if (spell)
            {
                for (AuraEffect const* effect : player->GetAuraEffectsByType(SPELL_AURA_ADD_FLAT_MODIFIER))
                    if (effect->GetMiscValue() == SPELLMOD_RESIST_MISS_CHANCE && effect->IsAffectedOnSpell(spell))
                        list[SourceOf(player, effect, SOURCE_EXTRA)] += effect->GetAmount();
                for (AuraEffect const* effect : player->GetAuraEffectsByType(SPELL_AURA_MOD_INCREASES_SPELL_PCT_TO_HIT))
                    if (effect->GetMiscValue() & spell->GetSchoolMask())
                        list[SourceOf(player, effect, SOURCE_EXTRA)] += effect->GetAmount();
            }
            float debuff = 0.0f;
            if (t.unit)
                for (AuraEffect const* effect : t.unit->GetAuraEffectsByType(SPELL_AURA_MOD_ATTACKER_SPELL_HIT_CHANCE))
                    if (uint32 const talent = HitDebuff(effect); talent && float(effect->GetAmount()) > debuff)
                    {
                        debuff = float(effect->GetAmount());
                        for (uint32 other : { MISERY, IMPROVED_FAERIE_FIRE })
                        {
                            CapSource s = TalentSource(other);
                            s.flags = SOURCE_EXTRA | SOURCE_OTHERS;
                            s.group = GROUP_TARGET;
                            list.erase(s);
                            if (other == talent)
                                list[s] = debuff;
                        }
                    }
            // Anything else on the target makes it easier or harder to hit in itself.
            float const itself = t.spellHit - debuff;
            float const assumed = t.player ? 0.0f : std::max(0.0f, RAID_SPELL_HIT - debuff);
            float const flat = player->m_modSpellHitChance - player->GetRatingBonusValue(CR_HIT_SPELL);
            cap("capSpell", player->m_modSpellHitChance + talents + debuff, std::max(0.0f, miss - itself), CR_HIT_SPELL,
                [&](float worth, bool raid) { return SpellNeverMisses(chance + talents + int32(t.spellHit) + (raid ? int32(assumed) : 0), flat + worth); }, assumed);
            sources("capSpell", "shit", list);
            if (assumed > 0.0f)
                assume("capSpell", 1, assumed, GROUP_TARGET, { TalentSource(MISERY), TalentSource(IMPROVED_FAERIE_FIRE) });
            if (talents)
                add("hitSpell", { double(spell->Id) });
        }

        // Expertise, each hand with its own. What takes from the target's dodge counts as the expertise it saves.
        for (WeaponAttackType hand : { BASE_ATTACK, OFF_ATTACK })
        {
            if (hand == OFF_ATTACK && !HasWeapon(player, OFF_ATTACK))
                continue;
            std::string const off = hand == OFF_ATTACK ? "Off" : "";
            Item const* weapon = player->GetWeaponForAttack(hand, true);
            int32 const diff = int32(player->GetWeaponSkillValue(hand, t.unit)) - t.level * 5;
            float const expertise = player->GetExpertiseDodgeOrParryReduction(hand) * 4.0f;
            float const flat = expertise - player->GetRatingBonusValue(CR_EXPERTISE);
            std::map<CapSource, double> list;
            for (AuraEffect const* effect : player->GetAuraEffectsByType(SPELL_AURA_MOD_EXPERTISE))
                if (effect->GetSpellInfo()->EquippedItemClass == -1 || (weapon && weapon->IsFitToSpellRequirements(effect->GetSpellInfo())))
                    list[SourceOf(player, effect)] += effect->GetAmount();
            if (t.dodge > 0.0f && !(t.behind && t.player))
            {
                int32 const less = player->GetTotalAuraModifierByMiscValue(SPELL_AURA_MOD_COMBAT_RESULT_CHANCE, VICTIMSTATE_DODGE);
                float const factor = player->GetTotalAuraMultiplier(SPELL_AURA_MOD_ENEMY_DODGE);
                float const full = std::max(0.0f, t.dodge - diff * 0.04f);
                std::map<CapSource, double> dodge = list;
                for (AuraEffect const* effect : player->GetAuraEffectsByType(SPELL_AURA_MOD_COMBAT_RESULT_CHANCE))
                    if (effect->GetMiscValue() == VICTIMSTATE_DODGE)
                        dodge[SourceOf(player, effect, SOURCE_EXTRA)] -= effect->GetAmount() * 4.0;
                for (AuraEffect const* effect : player->GetAuraEffectsByType(SPELL_AURA_MOD_ENEMY_DODGE))
                    dodge[SourceOf(player, effect, SOURCE_EXTRA)] -= (full + less) * effect->GetAmount() / 100.0 * 4.0;
                cap("capDodge" + off, expertise + (full - (full + less) * factor) * 4.0f, full * 4.0f, CR_EXPERTISE, [&](float worth, bool) { return NeverAvoids(t.dodge, diff, less, factor, std::max(0.0f, flat + worth)); });
                sources("capDodge" + off, "expMh", dodge);
            }
            // A creature's parry is shown from behind too: it is the most expertise can do.
            float const parry = t.kind == 'R' ? 13.4f : t.parry;
            if (parry > 0.0f)
                cap("maxParry" + off, expertise, std::max(0.0f, parry - diff * 0.04f) * 4.0f, CR_EXPERTISE, [&](float worth, bool) { return NeverAvoids(parry, diff, 0, 1.0f, std::max(0.0f, flat + worth)); });
        }

        // Armor penetration, and what all of it ignores of this target's armor.
        {
            float const passive = PenetrationAuras(player, nullptr);
            std::map<CapSource, double> list;
            for (AuraEffect const* effect : player->GetAuraEffectsByType(SPELL_AURA_MOD_ARMOR_PENETRATION_PCT))
                if (effect->GetSpellInfo()->EquippedItemClass == -1 || player->HasItemFitToSpellRequirements(effect->GetSpellInfo()))
                    list[SourceOf(player, effect)] += effect->GetAmount();
            cap("capArp", passive + player->GetRatingBonusValue(CR_ARMOR_PENETRATION), 100.0, CR_ARMOR_PENETRATION, [&](float worth, bool) { return passive + worth >= 100.0f; });
            sources("capArp", "arp", list);
            add("maxArp", { t.armor - ArmorAfterPenetration(t.armor, float(t.level), 100.0f), t.armor });
        }

        // The defense at which a creature of this level (5% to crit) cannot crit the character. Whatever else lowers its crit chance counts as the defense it saves.
        if (!t.player)
        {
            float const taken = player->GetTotalAuraModifier(SPELL_AURA_MOD_ATTACKER_MELEE_CRIT_CHANCE) + player->GetTotalAuraModifier(SPELL_AURA_MOD_ATTACKER_SPELL_AND_WEAPON_CRIT_CHANCE) - player->GetMeleeCritChanceReduction();
            int32 const base = player->GetSkillValue(SKILL_DEFENSE);
            std::map<CapSource, double> list;
            CapSource plain;
            plain.kind = SOURCE_SKILL;
            plain.group = GROUP_BASE;
            list[plain] = base;
            plain.kind = SOURCE_RESILIENCE;
            list[plain] = player->GetMeleeCritChanceReduction() / 0.04;
            for (AuraType type : { SPELL_AURA_MOD_ATTACKER_MELEE_CRIT_CHANCE, SPELL_AURA_MOD_ATTACKER_SPELL_AND_WEAPON_CRIT_CHANCE })
                for (AuraEffect const* effect : player->GetAuraEffectsByType(type))
                    list[SourceOf(player, effect, SOURCE_EXTRA)] -= effect->GetAmount() / 0.04;
            cap("capDefense", player->GetDefenseSkillValue() - taken / 0.04, t.level * 5 + 125, CR_DEFENSE_SKILL, [&](float worth, bool) { return NeverCrits(base + int32(worth), t.level, taken); });
            sources("capDefense", "defense", list);
        }

        // Spell haste: at 50% the global cooldown is as short as it gets.
        {
            float const factor = 1.0f / std::max(0.01f, player->GetFloatValue(UNIT_MOD_CAST_SPEED));
            float const others = factor / (1.0f + player->GetRatingBonusValue(CR_HASTE_SPELL) / 100.0f);
            float totem = 0.0f, aura = 0.0f;
            std::map<CapSource, double> list;
            for (AuraType type : { SPELL_AURA_HASTE_SPELLS, SPELL_AURA_MOD_CASTING_SPEED_NOT_STACK, SPELL_AURA_MELEE_SLOW })
                for (AuraEffect const* effect : player->GetAuraEffectsByType(type))
                {
                    list[SourceOf(player, effect)] += effect->GetAmount();
                    if (effect->GetId() == WRATH_OF_AIR_BUFF)
                        totem = std::max(totem, float(effect->GetAmount()));
                    if (type == SPELL_AURA_MELEE_SLOW && effect->GetAmount() <= int32(RAID_HASTE))
                        aura = std::max(aura, float(effect->GetAmount()));
                }
            bool const needsTotem = !t.player && totem < RAID_WRATH_OF_AIR, needsAura = !t.player && aura < RAID_HASTE;
            float const raid = (needsTotem ? (100.0f + RAID_WRATH_OF_AIR) / (100.0f + totem) : 1.0f) * (needsAura ? (100.0f + RAID_HASTE) / (100.0f + aura) : 1.0f);
            cap("maxHaste", (factor - 1.0f) * 100.0f, 50.0, CR_HASTE_SPELL, [&](float worth, bool with) { return ShortestCooldown(others * (1.0f + worth / 100.0f) * (with ? raid : 1.0f)); }, factor * (raid - 1.0f) * 100.0f);
            sources("maxHaste", "shaste", list);
            int32 line = 0;
            if (needsTotem)
            {
                CapSource s;
                s.spell = WRATH_OF_AIR;
                s.playerClass = CLASS_SHAMAN;
                assume("maxHaste", ++line, RAID_WRATH_OF_AIR - totem, GROUP_BUFFS, { s });
            }
            if (needsAura)
                assume("maxHaste", ++line, RAID_HASTE - aura, GROUP_BUFFS, { TalentSource(SWIFT_RETRIBUTION), TalentSource(IMPROVED_MOONKIN) });
        }

        // The most the other stats can do.
        add("maxArmor", { MostArmor(float(t.level)) });
        add("maxResist", { ResistConstant(float(t.level)) * 3.0 });
        float const lost = SkillCrit(t.defense - own * 5, t.player);
        add("maxCrit", { std::max(0.0, whiteCrit - t.critMelee - lost), 100.0 - t.critMelee - lost });
        add("maxCritRanged", { 100.0 - t.critRanged - lost });
        add("maxCritSpell", { 100.0 - t.critSpell - (t.player ? 0.0f : LevelSpellCrit(t.level - own)) });
        float const resilience = player->GetRatingMultiplier(CR_CRIT_TAKEN_MELEE);
        if (resilience > 0.0f)
            add("maxResilience", { double(LeastRating(15.0 / resilience, [&](int r) { return float(r) * resilience * 2.2f >= 33.0f; })), double(LeastRating(50.0 / resilience, [&](int r) { return float(r) * resilience * 2.0f >= 100.0f; })) });
        // What agility, rating, and rating's defense can ever add (Player::UpdateDodgePercentage, UpdateParryPercentage, GetMissPercentageFromDefence), by class.
        struct Limit { float dodge; float parry; };
        static std::array<Limit, MAX_CLASSES> const LIMITS =
        {{
            { }, { 88.129021f, 47.003525f }, { 88.129021f, 47.003525f }, { 145.560408f, 145.560408f }, { 145.560408f, 145.560408f }, { 150.37594f, 0.0f }, { 88.129021f, 47.003525f }, { 145.560408f, 145.560408f }, { 150.37594f, 0.0f }, { 150.37594f, 0.0f }, { }, { 116.890707f, 0.0f },
        }};
        Limit const& limit = LIMITS[player->getClass()];
        add("maxAvoid", { limit.dodge, player->CanParry() ? limit.parry : 0.0, 16.0 });
    }

    // The swings of every weapon against a target, as rows mh, oh, rw, and <hand>Hit. Returns the main hand's crit chance at which a white swing has no normal hits left.
    double AddSwings(Player* player, Target const& t, AddRow const& add)
    {
        double whiteCrit = 0.0;
        // White swings: miss, dodge, parry, block, glancing, crit, hit, the average hit, seconds, on paper per second, per second.
        float const through = ThroughArmor(player, t, nullptr);
        struct Hand { WeaponAttackType type; char const* key; };
        for (Hand const& hand : { Hand{ BASE_ATTACK, "mh" }, Hand{ OFF_ATTACK, "oh" }, Hand{ RANGED_ATTACK, "rw" } })
        {
            if (hand.type != BASE_ATTACK && !HasWeapon(player, hand.type))
                continue;
            float least = 0.0f, most = 0.0f;
            WeaponRange(player, hand.type, false, true, least, most);
            float const paper = (least + most) / 2.0f;
            float const seconds = SwingSeconds(player, hand.type);
            Odds const o = PhysicalOdds(player, t, hand.type, true, nullptr);
            float const own = player->GetFloatValue(hand.type == BASE_ATTACK ? PLAYER_CRIT_PERCENTAGE : hand.type == OFF_ATTACK ? PLAYER_OFFHAND_CRIT_PERCENTAGE : PLAYER_RANGED_CRIT_PERCENTAGE);
            float const crit = PhysicalCrit(player, t, hand.type, own);
            float const factor = SwingCritFactor(player, t, hand.type);
            // Wands do magic damage: armor does not stop it.
            Item* weapon = player->GetWeaponForAttack(hand.type, true);
            uint32 const school = weapon ? weapon->GetTemplate()->Damage[0].DamageType : uint32(SPELL_SCHOOL_NORMAL);
            float const passes = school == SPELL_SCHOOL_NORMAL ? through : ThroughResist(player, t, SpellSchoolMask(1 << school));
            float const lands = AgainstTarget(player, t, paper, hand.type, nullptr, SPELL_SCHOOL_MASK_NORMAL) * passes;
            Swing s;
            double average = 0.0;
            if (hand.type == RANGED_ATTACK)
            {
                // A shot is an ability to the core: it lands or not first, then it crits or not, and it never glances.
                s.miss = o.miss;
                s.crit = (100.0f - o.miss) * std::min(crit, 100.0f) / 100.0f;
                s.hit = 100.0f - s.miss - s.crit;
            }
            else
            {
                float const glance = !t.player && !t.pet && int32(player->GetLevel()) <= t.level ? Glancing(t.defense - std::min<int32>(player->GetWeaponSkillValue(hand.type, t.unit), player->GetLevel() * 5)) : 0.0f;
                s = RollSwing(o.miss, o.dodge, o.parry, o.block, glance, crit);
                if (hand.type == BASE_ATTACK)
                    whiteCrit = s.crit + s.hit;
            }
            average = s.hit / 100.0 * lands + s.crit / 100.0 * lands * factor * (1.0f - t.critCut) + s.glance / 100.0 * lands * GlancingKept(t.level - int32(player->GetLevel())) + s.block / 100.0 * std::max(0.0f, lands - t.blockValue);
            average *= 1.0f - t.cut;
            // What a swing that lands does: least and most of a normal hit, of a glancing blow, and of a crit, a crit's average, and how many times a normal hit a crit does.
            float const kept = passes * (1.0f - t.cut);
            float const low = AgainstTarget(player, t, least, hand.type, nullptr, SPELL_SCHOOL_MASK_NORMAL) * kept;
            float const high = AgainstTarget(player, t, most, hand.type, nullptr, SPELL_SCHOOL_MASK_NORMAL) * kept;
            float const times = factor * (1.0f - t.critCut);
            int32 const above = t.level - int32(player->GetLevel());
            add(std::string(hand.key) + "Hit", { low, high, s.glance > 0.0f ? low * GlancingLeast(above) : 0.0f, s.glance > 0.0f ? high * GlancingMost(above) : 0.0f, low * times, high * times, lands * (1.0f - t.cut) * times, times });
            add(hand.key, { s.miss, s.dodge, s.parry, s.block, s.glance, s.crit, s.hit, paper, seconds, paper / seconds, average / seconds, (1.0f - passes) * 100.0f });
        }

        return whiteCrit;
    }

    // What spells come to against a target, as the row spell.
    void AddSpells(Player* player, Target const& t, AddRow const& add)
    {
        // Spells of no school in particular: the miss, the best school's crit, what resistance stops, and what 100 damage comes to.
        uint8 best = SPELL_SCHOOL_HOLY;
        for (uint8 i = SPELL_SCHOOL_HOLY; i < MAX_SPELL_SCHOOL; ++i)
            if (player->GetFloatValue(static_cast<uint16>(PLAYER_SPELL_CRIT_PERCENTAGE1) + i) > player->GetFloatValue(static_cast<uint16>(PLAYER_SPELL_CRIT_PERCENTAGE1) + best))
                best = i;
        float const spellMiss = SpellMiss(player, t, nullptr);
        float const spellCrit = std::max(0.0f, player->GetFloatValue(static_cast<uint16>(PLAYER_SPELL_CRIT_PERCENTAGE1) + best) + t.critSpell + (t.player ? 0.0f : LevelSpellCrit(t.level - int32(player->GetLevel()))));
        float worst = 1.0f;
        for (uint8 i = SPELL_SCHOOL_FIRE; i < MAX_SPELL_SCHOOL; ++i)
            worst = std::min(worst, ThroughResist(player, t, SpellSchoolMask(1 << i)));
        float const spellFactor = 1.5f * player->GetTotalAuraMultiplierByMiscMask(SPELL_AURA_MOD_CRIT_DAMAGE_BONUS, 1 << best);
        add("spell", { spellMiss, spellCrit, (1.0f - worst) * 100.0f, (1.0f - spellMiss / 100.0f) * worst * WithCrit(100.0f, spellCrit, spellFactor, t.critCut, t.cut), spellFactor * (1.0f - t.critCut) });

    }

    // Rows ehp_<school> and avoid.
    void AddHealth(Player* player, Target const& t, AddRow const& add)
    {
        // Effective health: how much damage of a school it takes to kill the character. Resilience counts against players.
        double const health = player->GetMaxHealth();
        float const own = t.player ? 1.0f - std::min(player->GetMeleeCritChanceReduction() * 2.0f, 100.0f) / 100.0f : 1.0f;
        for (uint8 i = 0; i < MAX_SPELL_SCHOOL; ++i)
        {
            double takes = player->GetTotalAuraMultiplierByMiscMask(SPELL_AURA_MOD_DAMAGE_PERCENT_TAKEN, 1 << i) * own;
            float const stopped = i ? AverageResist(float(player->GetResistance(SpellSchools(i))), float(t.level)) : ArmorStops(float(player->GetArmor()), float(t.level));
            if (i == 0)
                takes *= player->GetTotalAuraMultiplier(SPELL_AURA_MOD_MELEE_DAMAGE_TAKEN_PCT);
            takes *= 1.0f - stopped;
            add(std::string("ehp_") + SCHOOL_KEY[i], { takes > 0.0001 ? health / takes : 0.0, stopped * 100.0f });
        }
        // Avoiding an attack from the front: the miss, dodge, parry, and block of an attacker of this level.
        int32 const worse = t.level * 5 - int32(player->GetLevel()) * 5;
        float const slip = worse * 0.04f;
        add("avoid", { std::max(0.0f, player->GetUnitMissChance(BASE_ATTACK) - slip), std::max(0.0f, player->GetUnitDodgeChance() - slip), std::max(0.0f, player->GetUnitParryChance() - slip), std::max(0.0f, player->GetUnitBlockChance() - slip) });
    }

    // Puts on what a request for the cards asks for: args[at] the raid buffs, args[at + 1] a set. False when it can't be done now. The character stays dressed as long as out lives. Below, with Try Gear.
    bool DressFor(Player* player, std::vector<std::string_view> const& args, std::size_t at, Target& t, std::unique_ptr<Dressing::Dressed>& out);

    void HandleTarget(Player* player, std::string const& req, std::vector<std::string_view> const& args)
    {
        Target t;
        if (!ReadTarget(player, args, 2, t))
            return SendError(player, req, "none");
        std::vector<std::string> rows;
        auto add = [&rows](std::string const& key, std::initializer_list<double> values)
        {
            std::string row = key;
            for (double value : values)
                row += "," + Num(value);
            rows.push_back(row);
        };
        std::unique_ptr<Dressing::Dressed> dressed;
        if (!DressFor(player, args, 7, t, dressed))
            add("plain", { 1.0 });
        add("target", { double(t.level), t.armor, t.player ? 1.0 : 0.0, t.cut * 100.0 });
        add("hp", { double(player->GetMaxHealth()) });
        double const whiteCrit = AddSwings(player, t, add);
        AddCaps(player, t, args.size() > 6 ? args[6] : std::string_view(), whiteCrit, add);
        AddSpells(player, t, add);
        AddHealth(player, t, add);
        Answer(player, "CSTD", req, "", rows);
    }

    // ---- one ability ---------------------------------------------------------------------------

    enum Notes : uint32
    {
        NOTE_COMBO    = 0x01, // worked out with 5 combo points
        NOTE_SCRIPT   = 0x02, // the game gives it special rules that may be missing here
        NOTE_RAGE     = 0x04, // worked out with 30 rage
        NOTE_SWING    = 0x08, // takes the place of the next white swing
        NOTE_CHANNEL  = 0x10,
        NOTE_DISEASE  = 0x20, // does more on a target with the caster's diseases
        NOTE_POISON   = 0x40, // worked out with 5 doses of Deadly Poison
    };

    // A point between two numbers. roll: -1 the first, 0 the middle, 1 the second.
    double Between(double least, double most, double roll)
    {
        return (least + most) / 2.0 + (most - least) / 2.0 * roll;
    }

    struct Work
    {
        double roll = 0.0;         // set before the work: how the dice of weapons and effects fall (Between)
        double direct = 0.0;       // on the target, averaged over misses and crits
        double overTime = 0.0;
        double hit = 0.0;          // the direct part when it lands and does not crit, past armor or resistance
        double critHit = 0.0;      // the same when it crits
        double paperDirect = 0.0;  // before anything of the target
        double paperOverTime = 0.0;
        double miss = 0.0;         // of the ability itself: missed, dodged, or parried
        double crit = 0.0;
        double stopped = 0.0;      // the share armor or resistance stops
        bool rolled = false;       // the three above are filled in
        bool area = false;
        bool sharesDirect = false; // past 10 enemies the damage is split
        bool sharesOver = false;
        uint32 most = 1;           // enemies it can hit; 0 any number
        double chain = 1.0;        // what each further enemy of a chain takes of the one before
        uint32 duration = 0;       // of the over time part, ms
        uint32 notes = 0;
    };

    // A spell's effect value with 5 combo points for a finisher. roll: how its dice fall, from -1 (lowest) over 0 (average) to 1 (highest).
    double AverageValue(Player* player, SpellInfo const* spell, uint8 index, int32 const* base = nullptr, double roll = 0.0)
    {
        SpellEffectInfo const& effect = spell->Effects[index];
        double value = base ? *base : effect.BasePoints;
        if (!base)
        {
            if (effect.RealPointsPerLevel != 0.0f)
            {
                int32 level = player->GetLevel();
                if (spell->MaxLevel > 0 && level > int32(spell->MaxLevel))
                    level = spell->MaxLevel;
                else if (level < int32(spell->BaseLevel))
                    level = spell->BaseLevel;
                value += int32((level - int32(std::max(spell->BaseLevel, spell->SpellLevel))) * effect.RealPointsPerLevel);
            }
            value += effect.DieSides > 1 ? Between(1.0, effect.DieSides, roll) : effect.DieSides;
        }
        if (spell->NeedsComboPoints())
            value += effect.PointsPerComboPoint * WEAPON_COMBO;
        return player->ApplyEffectModifiers(spell, index, float(value));
    }

    // Damage the core adds to a school damage effect by class (Spell::EffectSchoolDMG and the class scripts).
    double ExtraDamage(Player* player, SpellInfo const* spell, uint8 index, double damage, double roll, uint32& notes)
    {
        flag96 const& flags = spell->SpellFamilyFlags;
        double const ap = player->GetTotalAttackPowerValue(BASE_ATTACK);
        float const level = float(player->GetLevel());
        switch (spell->SpellFamilyName)
        {
            case SPELLFAMILY_WARRIOR:
                if ((flags[1] & 0x200) && spell->GetCategory() == 1209) // Shield Slam
                {
                    float const limit = player->HasAura(2565) ? 2.0f : 1.0f;
                    return damage + player->ApplyEffectModifiers(spell, index, float(static_cast<Unit*>(player)->GetShieldBlockValue(uint32(level * 24.5f * limit), uint32(level * 34.5f * limit))));
                }
                if ((flags[1] & 0x100) || spell->GetFirstRankSpell()->Id == 23881) // Victory Rush, Bloodthirst
                    return damage * ap / 100.0;
                if (spell->Id == 46968) // Shockwave
                    return damage + ap * AverageValue(player, spell, EFFECT_2) / 100.0;
                if (spell->GetFirstRankSpell()->Id == 12809) // Concussion Blow
                    return ap * AverageValue(player, spell, EFFECT_2) / 100.0;
                break;
            case SPELLFAMILY_DRUID:
                if ((flags[0] & 0x00800000) && spell->SpellVisual[0] == 6587) // Ferocious Bite, no extra energy
                    return damage + WEAPON_COMBO * ap * 0.07;
                break;
            case SPELLFAMILY_ROGUE:
                if (flags[1] & 0x8) // Envenom
                {
                    notes |= NOTE_POISON;
                    return damage * WEAPON_COMBO + ap * 0.09 * WEAPON_COMBO + (player->HasAura(37169) ? WEAPON_COMBO * 40 : 0);
                }
                if (flags[0] & 0x20000) // Eviscerate
                    return damage + ap * 0.07 * WEAPON_COMBO + (player->HasAura(37169) ? WEAPON_COMBO * 40 : 0);
                break;
            case SPELLFAMILY_HUNTER:
                if (flags[1] & 0x1) // Steady Shot
                {
                    float least = 0.0f, most = 0.0f;
                    for (uint8 i = 0; i < MAX_ITEM_PROTO_DAMAGES; ++i)
                    {
                        least += player->GetWeaponDamageRange(RANGED_ATTACK, MINDAMAGE, i);
                        most += player->GetWeaponDamageRange(RANGED_ATTACK, MAXDAMAGE, i);
                    }
                    return damage + Between(least, most, roll) + player->GetAmmoDPS() * player->GetAttackTime(RANGED_ATTACK) * 0.001;
                }
                break;
            case SPELLFAMILY_PALADIN:
                if (flags[1] & 0x40000) // Hammer of the Righteous
                {
                    float least = 0.0f, most = 0.0f;
                    WeaponRange(player, BASE_ATTACK, false, false, least, most);
                    return damage + AverageValue(player, spell, EFFECT_2) * Between(least, most, roll) * 1000.0 / std::max(1u, player->GetAttackTime(BASE_ATTACK));
                }
                if (flags[1] & 0x100000) // Shield of Righteousness
                    return damage + (static_cast<Unit*>(player)->GetShieldBlockValue(uint32(level * 29.5f), uint32(level * 34.5f)) + (player->GetAuraEffect(64882, EFFECT_0) ? 225 : 0)) * AverageValue(player, spell, EFFECT_1) / 100.0;
                break;
            case SPELLFAMILY_DEATHKNIGHT:
                if (flags[0] & 0x00040000) // Blood Boil
                    notes |= NOTE_DISEASE;
                break;
            default:
                break;
        }
        return damage;
    }

    // What the class scripts add to one tick (spell_warr_rend, spell_dru_rip, spell_rog_rupture).
    double ExtraTick(Player* player, SpellInfo const* spell, uint8 index)
    {
        double const ap = player->GetTotalAttackPowerValue(BASE_ATTACK);
        switch (spell->GetFirstRankSpell()->Id)
        {
            case 772: // Rend
            {
                float least = 0.0f, most = 0.0f;
                for (uint8 i = 0; i < MAX_ITEM_PROTO_DAMAGES; ++i)
                {
                    least += player->GetWeaponDamageRange(BASE_ATTACK, MINDAMAGE, i);
                    most += player->GetWeaponDamageRange(BASE_ATTACK, MAXDAMAGE, i);
                }
                return player->ApplyEffectModifiers(spell, index, float(((least + most) / 2.0 + ap * player->GetAttackTime(BASE_ATTACK) / 14000.0) * 0.2));
            }
            case 1079: // Rip
                return ap * WEAPON_COMBO / 100.0;
            case 1943: // Rupture
                return ap * 0.0375;
            default:
                return 0.0;
        }
    }

    // The percent a weapon ability does beyond its own (Spell::EffectWeaponDmg), and its flat extra damage. unit: the real target, or nullptr.
    float WeaponPercent(Player* player, SpellInfo const* spell, WeaponAttackType type, Unit* unit, double& flat, bool& normalized, uint32& notes)
    {
        flag96 const& flags = spell->SpellFamilyFlags;
        float percent = 100.0f;
        switch (spell->SpellFamilyName)
        {
            case SPELLFAMILY_ROGUE:
                if ((flags[1] & 0x40000) || (flags[0] & 0x6000000)) // Fan of Knives, Hemorrhage, Ghostly Strike
                {
                    if (Item* weapon = player->GetWeaponForAttack(type, true))
                        if (weapon->GetTemplate()->SubClass == ITEM_SUBCLASS_WEAPON_DAGGER)
                            AddPct(percent, 50.0f);
                }
                else if (flags[1] & 0x6) // Mutilate
                {
                    if (unit && unit->HasAuraState(AURA_STATE_DEADLY_POISON, spell, player))
                        AddPct(percent, 20.0f);
                    else
                        notes |= NOTE_SCRIPT;
                }
                break;
            case SPELLFAMILY_PALADIN:
                if (spell->Id == 53385) // Divine Storm
                    normalized = true;
                break;
            case SPELLFAMILY_SHAMAN:
                if (player->GetAuraEffect(SPELL_AURA_DUMMY, SPELLFAMILY_SHAMAN, 688, EFFECT_0))
                    AddPct(percent, 25.0f);
                break;
            case SPELLFAMILY_HUNTER:
                if (flags[1] & 0x800000) // Kill Shot
                    flat += player->GetTotalAttackPowerValue(RANGED_ATTACK) * 0.4;
                break;
            case SPELLFAMILY_DEATHKNIGHT:
                if (flags[0] & 0x1) // Plague Strike
                {
                    if (AuraEffect const* glyph = player->GetAuraEffect(58657, EFFECT_0))
                        AddPct(percent, glyph->GetAmount());
                }
                else if (flags[0] & 0x10) // Death Strike
                {
                    if (AuraEffect const* glyph = player->GetAuraEffect(59336, EFFECT_0))
                        AddPct(percent, float(std::min<int32>(player->GetPower(POWER_RUNIC_POWER), glyph->GetSpellInfo()->Effects[EFFECT_1].BasePoints + 1)));
                }
                else if ((flags[0] & 0x1400000) || (flags[1] & 0x20000)) // Blood Strike, Heart Strike, Obliterate
                {
                    float each = float(AverageValue(player, spell, EFFECT_2));
                    if (AuraEffect const* set = player->GetAuraEffectDummy(64736))
                        AddPct(each, set->GetAmount());
                    if (!(flags[0] & 0x1000000))
                        each /= 2.0f;
                    if (unit)
                        AddPct(percent, each * unit->GetDiseasesByCaster(player->GetGUID()));
                    notes |= NOTE_DISEASE;
                }
                else if (flags[1] & 0x20000000) // Rune Strike
                    flat += player->GetTotalAttackPowerValue(BASE_ATTACK) * 0.15;
                break;
            default:
                break;
        }
        return percent;
    }

    bool IsWeaponEffect(uint32 effect)
    {
        return effect == SPELL_EFFECT_WEAPON_DAMAGE || effect == SPELL_EFFECT_WEAPON_DAMAGE_NOSCHOOL || effect == SPELL_EFFECT_NORMALIZED_WEAPON_DMG || effect == SPELL_EFFECT_WEAPON_PERCENT_DAMAGE;
    }

    WeaponAttackType AttackOf(SpellInfo const* spell)
    {
        if (spell->HasAttribute(SPELL_ATTR3_REQUIRES_OFF_HAND_WEAPON))
            return OFF_ATTACK;
        return spell->IsRangedWeaponSpell() ? RANGED_ATTACK : BASE_ATTACK;
    }

    // Tells the page which enemies an effect reaches.
    void Reach(SpellInfo const* spell, SpellEffectInfo const& effect, bool direct, Work& work)
    {
        bool const area = effect.IsTargetingArea() || effect.IsAreaAuraEffect() || effect.Effect == SPELL_EFFECT_PERSISTENT_AREA_AURA;
        if (area)
        {
            work.area = true;
            work.most = spell->MaxAffectedTargets;
            work.sharesDirect = work.sharesDirect || direct;
        }
        else if (effect.ChainTarget > 1 && !work.area)
        {
            work.most = std::max(work.most, effect.ChainTarget);
            work.chain = effect.DamageMultiplier > 0.0f ? effect.DamageMultiplier : 1.0;
        }
    }

    struct Hit
    {
        float lands = 100.0f; // chance
        float crit = 0.0f;
        float factor = 2.0f;
        float passes = 1.0f;  // the share armor or resistance lets through
    };

    Hit HitOf(Player* player, SpellInfo const* spell, Target const& t, bool healing, Work& work)
    {
        Hit h;
        SpellSchoolMask const mask = spell->GetSchoolMask();
        WeaponAttackType const type = AttackOf(spell);
        bool const physicalRules = spell->DmgClass == SPELL_DAMAGE_CLASS_MELEE || spell->DmgClass == SPELL_DAMAGE_CLASS_RANGED;
        float const own = player->SpellDoneCritChance(nullptr, spell, mask, type, false);
        if (healing)
        {
            h.crit = std::max(0.0f, own);
            h.factor = Unit::SpellCriticalHealingBonus(player, spell, 10000, player) / 10000.0f;
        }
        else
        {
            if (physicalRules)
            {
                Odds const o = PhysicalOdds(player, t, type, false, spell);
                h.lands = std::max(0.0f, 100.0f - o.miss - o.dodge - o.parry);
            }
            else
                h.lands = 100.0f - SpellMiss(player, t, spell);
            if (t.unit)
                h.crit = std::max(0.0f, t.unit->SpellTakenCritChance(player, spell, mask, own, type, false) + (own > 0.0f ? physicalRules ? t.raidCrit : t.raidSpellCrit : 0.0f));
            else if (own > 0.0f && physicalRules)
                h.crit = PhysicalCrit(player, t, type, own);
            else if (own > 0.0f)
                h.crit = std::max(0.0f, own + t.critSpell + (t.player ? 0.0f : LevelSpellCrit(t.level - int32(player->GetLevel()))));
            h.factor = Unit::SpellCriticalDamageBonus(player, spell, 10000, t.unit) / 10000.0f;
            h.passes = Unit::IsDamageReducedByArmor(mask, spell) ? ThroughArmor(player, t, spell) : ThroughResist(player, t, mask);
        }
        h.crit = std::min(h.crit, 100.0f);
        if (!work.rolled)
        {
            work.rolled = true;
            work.miss = 100.0f - h.lands;
            work.crit = h.crit;
            work.stopped = (1.0f - h.passes) * 100.0f;
        }
        return h;
    }

    // How long an over time effect runs, haste and combo points counted.
    int32 DurationOf(Player* player, SpellInfo const* spell)
    {
        int32 duration = spell->NeedsComboPoints() ? spell->GetMaxDuration() : spell->GetDuration();
        if (duration > 0)
            player->ApplySpellMod(spell->Id, SPELLMOD_DURATION, duration);
        return std::max(duration, 0);
    }

    void Evaluate(Player* player, SpellInfo const* spell, Target const& t, bool healing, Work& work, uint8 depth, int32 const* base = nullptr);

    // The spells the class scripts cast in place of, or on top of, this one. False: the spell has nothing of its own to work out.
    bool Follow(Player* player, SpellInfo const* spell, Target const& t, bool healing, Work& work, uint8 depth)
    {
        auto cast = [&](uint32 id, int32 const* base = nullptr)
        {
            if (SpellInfo const* other = sSpellMgr->GetSpellInfo(id))
                Evaluate(player, other, t, healing, work, depth + 1, base);
        };
        uint32 const first = spell->GetFirstRankSpell()->Id;
        uint8 const rank = spell->GetRank();
        switch (first)
        {
            case 47541: // Death Coil
            {
                double value = AverageValue(player, spell, EFFECT_0, nullptr, work.roll);
                if (!healing)
                    if (AuraEffect const* sigil = player->GetAuraEffect(64962, EFFECT_1))
                        value += sigil->GetBaseAmount();
                int32 const amount = int32(value * (healing ? 1.5 : 1.0));
                cast(healing ? 47633 : 47632, &amount);
                return false;
            }
            case 20473: // Holy Shock
                cast(sSpellMgr->GetSpellWithRank(healing ? 25914 : 25912, rank, true));
                return false;
            case 47540: // Penance
                cast(sSpellMgr->GetSpellWithRank(healing ? 47757 : 47758, rank, true));
                return false;
            case 1535: // Fire Nova
                if (!healing)
                    cast(sSpellMgr->GetSpellWithRank(8349, rank, true));
                return false;
            case 1464: // Slam
                if (!healing)
                {
                    int32 const amount = int32(AverageValue(player, spell, EFFECT_0, nullptr, work.roll));
                    cast(50783, &amount);
                }
                return false;
            case 5308: // Execute, with 30 rage in all
                if (!healing)
                {
                    work.notes |= NOTE_RAGE;
                    int32 rage = std::max(0, 300 - spell->CalcPowerCost(player, SpellSchoolMask(spell->SchoolMask)));
                    if (AuraEffect const* glyph = player->GetAuraEffect(58367, EFFECT_0))
                        rage += glyph->GetAmount() * 10;
                    int32 const amount = int32(AverageValue(player, spell, EFFECT_0, nullptr, work.roll) + rage * spell->Effects[EFFECT_0].DamageMultiplier + player->GetTotalAttackPowerValue(BASE_ATTACK) * 0.2f);
                    cast(20647, &amount);
                }
                return false;
            case 20271: // the three Judgements: what they do comes from the seal
            case 53407:
            case 53408:
                if (!healing)
                {
                    uint32 id = 54158;
                    for (AuraEffect const* effect : player->GetAuraEffectsByType(SPELL_AURA_DUMMY))
                        if (effect->GetSpellInfo()->GetSpellSpecific() == SPELL_SPECIFIC_SEAL && effect->GetEffIndex() == EFFECT_2 && sSpellMgr->GetSpellInfo(effect->GetAmount()))
                        {
                            id = effect->GetAmount();
                            break;
                        }
                    cast(id);
                }
                return false;
            case 53301: // Explosive Shot: each tick of its aura casts 53352 with the aura's amount (HandlePeriodicDummyAuraTick). The cast can miss and the ticks can't, which on average is the miss chance 53352 is worked out with.
                if (!healing)
                    if (SpellInfo const* tick = sSpellMgr->GetSpellInfo(53352))
                    {
                        int32 const duration = DurationOf(player, spell);
                        uint32 const amplitude = spell->Effects[EFFECT_0].Amplitude;
                        uint32 const ticks = amplitude ? duration / amplitude + (spell->HasAttribute(SPELL_ATTR5_EXTRA_INITIAL_PERIOD) ? 1 : 0) : 0;
                        int32 const amount = int32(AverageValue(player, spell, EFFECT_0, nullptr, work.roll));
                        Work each;
                        each.roll = work.roll;
                        Evaluate(player, tick, t, false, each, depth + 1, &amount);
                        work.overTime += each.direct * ticks;
                        work.paperOverTime += each.paperDirect * ticks;
                        work.miss = each.miss;
                        work.crit = each.crit;
                        work.stopped = each.stopped;
                        work.rolled = true;
                        work.duration = std::max<uint32>(work.duration, duration);
                    }
                return false;
            case 47897: // Shadowflame
                if (!healing)
                    cast(spell->Id == 47897 ? 47960 : 61291);
                break;
            case 44457: // Living Bomb: the explosion at its end
                if (!healing)
                    cast(uint32(AverageValue(player, spell, EFFECT_1)));
                break;
            case 33763: // Lifebloom: the bloom at its end
                if (healing)
                {
                    int32 const amount = int32(AverageValue(player, spell, EFFECT_1, nullptr, work.roll));
                    cast(33778, &amount);
                }
                break;
            default:
                break;
        }
        return true;
    }

    // Adds what a spell does. base: the first effect's value when a script sets it.
    void Evaluate(Player* player, SpellInfo const* spell, Target const& t, bool healing, Work& work, uint8 depth, int32 const* base)
    {
        if (depth > 2)
            return;
        Unit* victim = t.unit && !healing ? t.unit : player;
        if (spell->NeedsComboPoints())
            work.notes |= NOTE_COMBO;

        // The channel or persistent area whose ticks cast another spell sets the reach of what it casts.
        bool weapon = false;
        for (uint8 i = 0; i < MAX_SPELL_EFFECTS; ++i)
        {
            SpellEffectInfo const& effect = spell->Effects[i];
            int32 const* value = i == EFFECT_0 ? base : nullptr;
            if (!healing && IsWeaponEffect(effect.Effect))
            {
                weapon = true;
                Reach(spell, effect, true, work);
            }
            else if (!healing && (effect.Effect == SPELL_EFFECT_SCHOOL_DAMAGE || effect.Effect == SPELL_EFFECT_HEALTH_LEECH))
            {
                double damage = ExtraDamage(player, spell, i, AverageValue(player, spell, i, value, work.roll), work.roll, work.notes);
                damage = player->SpellDamageBonusDone(victim, spell, uint32(std::max(0.0, damage)), SPELL_DIRECT_DAMAGE, i);
                double const paper = damage;
                if (t.unit)
                    damage = t.unit->SpellDamageBonusTaken(player, spell, uint32(damage), SPELL_DIRECT_DAMAGE);
                damage *= t.Takes(spell->GetSchoolMask());
                Hit const h = HitOf(player, spell, t, false, work);
                work.paperDirect += paper;
                work.direct += h.lands / 100.0 * h.passes * WithCrit(float(damage), h.crit, h.factor, t.critCut, t.cut);
                work.hit += h.passes * WithCrit(float(damage), 0.0f, h.factor, t.critCut, t.cut);
                work.critHit += h.passes * WithCrit(float(damage), 100.0f, h.factor, t.critCut, t.cut);
                Reach(spell, effect, true, work);
            }
            else if (healing && effect.Effect == SPELL_EFFECT_HEAL)
            {
                double const heal = player->SpellHealingBonusDone(player, spell, uint32(std::max(0.0, AverageValue(player, spell, i, value, work.roll))), HEAL, i);
                Hit const h = HitOf(player, spell, t, true, work);
                work.paperDirect += heal;
                work.direct += WithCrit(float(heal), h.crit, h.factor, 0.0f, 0.0f);
                work.hit += heal;
                work.critHit += heal * h.factor;
                Reach(spell, effect, false, work);
            }
            else if (effect.Effect == SPELL_EFFECT_TRIGGER_SPELL || effect.Effect == SPELL_EFFECT_TRIGGER_MISSILE)
            {
                SpellInfo const* other = sSpellMgr->GetSpellInfo(effect.TriggerSpell);
                if (other && other->Id != spell->Id)
                    Evaluate(player, other, t, healing, work, depth + 1);
            }
            else if (effect.IsAura() && effect.Amplitude > 0)
            {
                int32 const duration = DurationOf(player, spell);
                uint32 const ticks = duration > 0 ? duration / effect.Amplitude : 0;
                if (!ticks)
                    continue;
                bool const damages = effect.ApplyAuraName == SPELL_AURA_PERIODIC_DAMAGE || effect.ApplyAuraName == SPELL_AURA_PERIODIC_LEECH;
                bool const heals = effect.ApplyAuraName == SPELL_AURA_PERIODIC_HEAL;
                // Death and Decay ticks through a script that casts 52212 with the tick's own amount.
                bool const decay = spell->GetFirstRankSpell()->Id == 43265 && i == EFFECT_0;
                if (decay && !healing)
                {
                    int32 const amount = int32(AverageValue(player, spell, i));
                    if (SpellInfo const* tick = sSpellMgr->GetSpellInfo(52212))
                    {
                        Work each;
                        Evaluate(player, tick, t, false, each, depth + 1, &amount);
                        work.overTime += each.direct * ticks;
                        work.paperOverTime += each.paperDirect * ticks;
                        work.miss = each.miss;
                        work.crit = each.crit;
                        work.stopped = each.stopped;
                        work.rolled = true;
                    }
                    work.area = true;
                    work.most = 0;
                    work.sharesOver = true;
                    work.duration = std::max<uint32>(work.duration, duration);
                }
                else if (effect.ApplyAuraName == SPELL_AURA_PERIODIC_TRIGGER_SPELL)
                {
                    SpellInfo const* other = sSpellMgr->GetSpellInfo(effect.TriggerSpell);
                    if (!other || other->Id == spell->Id)
                        continue;
                    Work each;
                    Evaluate(player, other, t, healing, each, depth + 1);
                    if (each.paperDirect <= 0.0 && each.paperOverTime <= 0.0)
                        continue;
                    work.overTime += (each.direct + each.overTime) * ticks;
                    work.paperOverTime += (each.paperDirect + each.paperOverTime) * ticks;
                    if (!work.rolled)
                    {
                        work.miss = each.miss;
                        work.crit = each.crit;
                        work.stopped = each.stopped;
                        work.rolled = true;
                    }
                    if (each.area)
                    {
                        work.area = true;
                        work.most = each.most;
                        work.sharesOver = work.sharesOver || each.sharesDirect;
                    }
                    work.notes |= each.notes;
                    work.duration = std::max<uint32>(work.duration, duration);
                }
                else if ((damages && !healing) || (heals && healing))
                {
                    double tick = AverageValue(player, spell, i, value);
                    if (damages)
                        tick += ExtraTick(player, spell, i);
                    tick = damages ? player->SpellDamageBonusDone(victim, spell, uint32(std::max(0.0, tick)), DOT, i) : player->SpellHealingBonusDone(player, spell, uint32(std::max(0.0, tick)), DOT, i);
                    double const paper = tick;
                    if (damages && t.unit)
                        tick = t.unit->SpellDamageBonusTaken(player, spell, uint32(tick), DOT);
                    if (damages)
                        tick *= t.Takes(spell->GetSchoolMask());
                    Hit h = HitOf(player, spell, t, healing, work);
                    // Ticks crit only when an aura says so, and Rupture.
                    bool crits = spell->SpellFamilyName == SPELLFAMILY_ROGUE && (spell->SpellFamilyFlags[0] & 0x100000);
                    for (AuraEffect const* aura : player->GetAuraEffectsByType(SPELL_AURA_ABILITY_PERIODIC_CRIT))
                        crits = crits || aura->IsAffectedOnSpell(spell);
                    float chance = 0.0f;
                    if (crits)
                    {
                        chance = player->SpellDoneCritChance(nullptr, spell, spell->GetSchoolMask(), spell->DmgClass == SPELL_DAMAGE_CLASS_RANGED ? RANGED_ATTACK : BASE_ATTACK, true);
                        if (!healing && t.unit)
                            chance = t.unit->SpellTakenCritChance(player, spell, spell->GetSchoolMask(), chance, BASE_ATTACK, true) + (spell->DmgClass == SPELL_DAMAGE_CLASS_MELEE || spell->DmgClass == SPELL_DAMAGE_CLASS_RANGED ? t.raidCrit : t.raidSpellCrit);
                        else if (!healing && (spell->DmgClass == SPELL_DAMAGE_CLASS_MELEE || spell->DmgClass == SPELL_DAMAGE_CLASS_RANGED))
                            chance = PhysicalCrit(player, t, BASE_ATTACK, chance);
                        else if (!healing)
                            chance += t.critSpell + (t.player ? 0.0f : LevelSpellCrit(t.level - int32(player->GetLevel())));
                    }
                    work.paperOverTime += paper * ticks;
                    work.overTime += (healing ? 1.0 : h.lands / 100.0 * h.passes) * WithCrit(float(tick), chance, h.factor, healing ? 0.0f : t.critCut, healing ? 0.0f : t.cut) * ticks;
                    Reach(spell, effect, false, work);
                    work.duration = std::max<uint32>(work.duration, duration);
                }
            }
        }

        if (weapon)
        {
            WeaponAttackType const type = AttackOf(spell);
            if (type == BASE_ATTACK || HasWeapon(player, type))
            {
                double fixed = 0.0, flat = 0.0;
                float weaponPercent = 100.0f;
                bool normalized = false;
                float const percent = WeaponPercent(player, spell, type, t.unit, flat, normalized, work.notes);
                for (uint8 i = 0; i < MAX_SPELL_EFFECTS; ++i)
                {
                    uint32 const effect = spell->Effects[i].Effect;
                    if (!IsWeaponEffect(effect))
                        continue;
                    double const value = AverageValue(player, spell, i, i == EFFECT_0 ? base : nullptr, work.roll);
                    if (effect == SPELL_EFFECT_WEAPON_PERCENT_DAMAGE)
                        weaponPercent *= float(value / 100.0);
                    else
                        fixed += value;
                    normalized = normalized || effect == SPELL_EFFECT_NORMALIZED_WEAPON_DMG;
                }
                SpellSchoolMask const mask = spell->GetSchoolMask();
                bool const physical = (mask & SPELL_SCHOOL_MASK_NORMAL) != 0;
                float total = 1.0f;
                if (physical)
                    total = player->GetPctModifierValue(type == BASE_ATTACK ? UNIT_MOD_DAMAGE_MAINHAND : type == OFF_ATTACK ? UNIT_MOD_DAMAGE_OFFHAND : UNIT_MOD_DAMAGE_RANGED, TOTAL_PCT);
                else if (type == OFF_ATTACK)
                    total = 0.5f * player->GetTotalAuraMultiplier(SPELL_AURA_MOD_OFFHAND_DAMAGE_PCT);
                if (type == OFF_ATTACK && spell->SpellFamilyName == SPELLFAMILY_DEATHKNIGHT)
                    fixed *= 2.0;
                float least = 0.0f, most = 0.0f;
                WeaponRange(player, type, normalized, physical, least, most);
                double damage = (Between(least, most, work.roll) + (fixed + flat) * total) * weaponPercent / 100.0 * percent / 100.0;
                double const paper = player->MeleeDamageBonusDone(player, uint32(std::max(0.0, damage)), type, spell, mask);
                damage = AgainstTarget(player, t, float(damage), type, spell, mask);
                Hit const h = HitOf(player, spell, t, false, work);
                work.paperDirect += paper;
                work.direct += h.lands / 100.0 * h.passes * WithCrit(float(damage), h.crit, h.factor, t.critCut, t.cut);
                work.hit += h.passes * WithCrit(float(damage), 0.0f, h.factor, t.critCut, t.cut);
                work.critHit += h.passes * WithCrit(float(damage), 100.0f, h.factor, t.critCut, t.cut);
            }
        }
    }

    // Everything one cast does. roll: how the dice fall (Between); the averages need 0.
    Work WorkOut(Player* player, SpellInfo const* spell, Target const& t, bool healing, double roll = 0.0)
    {
        // Asking the core for modifiers while a spell is being cast would count as that spell using them up.
        struct Hold
        {
            Player* player;
            Spell* spell;
            explicit Hold(Player* p) : player(p), spell(p->m_spellModTakingSpell) { p->m_spellModTakingSpell = nullptr; }
            ~Hold() { player->m_spellModTakingSpell = spell; }
        } const hold(player);
        Work work;
        work.roll = roll;
        if (Follow(player, spell, t, healing, work, 0))
            Evaluate(player, spell, t, healing, work, 0);
        if (spell->IsChanneled())
            work.notes |= NOTE_CHANNEL;
        if (spell->HasAttribute(SPELL_ATTR0_ON_NEXT_SWING) || spell->HasAttribute(SPELL_ATTR0_ON_NEXT_SWING_NO_DAMAGE))
            work.notes |= NOTE_SWING;
        SpellScriptsBounds const scripts = sObjectMgr->GetSpellScriptsBounds(spell->Id);
        if (scripts.first != scripts.second)
            work.notes |= NOTE_SCRIPT;
        return work;
    }

    // The abilities whose damage the scripts work out in ways this file does not repeat: Starfall, Killing Spree, Seed of Corruption, Corpse Explosion.
    bool CannotWorkOut(SpellInfo const* spell)
    {
        switch (spell->GetFirstRankSpell()->Id)
        {
            case 48505:
            case 51690:
            case 27243:
            case 49158:
                return true;
            default:
                return false;
        }
    }

    bool Offered(Player* player, uint32 id, SpellInfo const* spell)
    {
        if (!spell || spell->IsPassive() || !player->HasActiveSpell(id) || spell->HasAttribute(SPELL_ATTR0_DO_NOT_DISPLAY) || spell->HasAttribute(SPELL_ATTR0_IS_TRADESKILL))
            return false;
        // Attack, Auto Shot, and Shoot are the white swings.
        if (id == 6603 || id == 75 || id == 5019)
            return false;
        // Only the highest rank the character knows.
        for (uint32 next = sSpellMgr->GetNextSpellInChain(id); next; next = sSpellMgr->GetNextSpellInChain(next))
            if (player->HasActiveSpell(next))
                return false;
        return true;
    }

    bool UsesWeapon(SpellInfo const* spell)
    {
        return spell->DmgClass == SPELL_DAMAGE_CLASS_MELEE || spell->DmgClass == SPELL_DAMAGE_CLASS_RANGED;
    }

    std::vector<SpellInfo const*> SpellsFor(Player* player, Target const& t, bool healing);

    // The gear goals this character can use, by their letters: a suggestion for any other could change nothing.
    std::string GoalsOf(Player* player, Target const& t)
    {
        std::string goals = "MPSBTG";
        // These wear a relic where others have a ranged weapon.
        uint8 const cls = player->getClass();
        if (cls != CLASS_PALADIN && cls != CLASS_SHAMAN && cls != CLASS_DRUID && cls != CLASS_DEATH_KNIGHT)
            goals += 'R';
        if (!SpellsFor(player, t, false).empty())
            goals += 'D';
        if (!SpellsFor(player, t, true).empty())
            goals += 'H';
        if (player->GetMaxPower(POWER_MANA) > 0)
            goals += 'N';
        return goals;
    }

    void HandleList(Player* player, std::string const& req)
    {
        Target t;
        t.level = player->GetLevel();
        t.defense = t.level * 5;
        std::vector<std::string> rows;
        for (auto const& known : player->GetSpellMap())
        {
            SpellInfo const* spell = sSpellMgr->GetSpellInfo(known.first);
            if (!Offered(player, known.first, spell))
                continue;
            if (CannotWorkOut(spell))
            {
                rows.push_back(std::to_string(spell->Id) + ",S,U");
                continue;
            }
            for (bool healing : { false, true })
            {
                Work const work = WorkOut(player, spell, t, healing);
                if (work.paperDirect + work.paperOverTime >= 1.0)
                    rows.push_back(std::to_string(spell->Id) + (healing || !UsesWeapon(spell) ? ",S," : spell->DmgClass == SPELL_DAMAGE_CLASS_RANGED ? ",R," : ",W,") + (healing ? "H" : "D"));
            }
        }
        rows.push_back("goals," + GoalsOf(player, t));
        Answer(player, "CSTL", req, "", rows);
    }

    struct Pace
    {
        double cast = 0.0;      // ms, as are the next three
        int32 cooldown = 0;
        double every = 0.0;     // between two uses
        double busy = 0.0;      // until something else can be cast
        double holds = 0.0;     // of the over time part
        double perSecond = 0.0;
    };

    Pace PaceOf(Player* player, SpellInfo const* spell, Work const& work)
    {
        Pace pace;
        // How often it can be used: the cast or channel, the global cooldown, and the cooldown, whichever is longest.
        double& cast = pace.cast;
        cast = spell->CalcCastTime(player);
        if (spell->IsChanneled())
        {
            double length = DurationOf(player, spell);
            if (spell->HasAttribute(SPELL_ATTR5_SPELL_HASTE_AFFECTS_PERIODIC))
                length *= player->GetFloatValue(UNIT_MOD_CAST_SPEED);
            cast = std::max(cast, length);
        }
        int32 global = spell->StartRecoveryTime;
        if (global >= 1000 && global <= 1500)
        {
            player->ApplySpellMod(spell->Id, SPELLMOD_GLOBAL_COOLDOWN, global);
            if (spell->StartRecoveryTime == 1500 && !UsesWeapon(spell) && !spell->HasAttribute(SPELL_ATTR0_USES_RANGED_SLOT) && !spell->HasAttribute(SPELL_ATTR0_IS_ABILITY))
                global = int32(global * player->GetFloatValue(UNIT_MOD_CAST_SPEED));
            global = std::clamp(global, 1000, 1500);
        }
        int32& cooldown = pace.cooldown;
        cooldown = std::max(spell->RecoveryTime, spell->CategoryRecoveryTime);
        if (cooldown > 0)
            player->ApplySpellMod(spell->Id, SPELLMOD_COOLDOWN, cooldown);
        cooldown = std::max(cooldown, 0);
        if (work.notes & NOTE_SWING)
            global = int32(SwingSeconds(player, BASE_ATTACK) * 1000.0f);
        pace.busy = std::max({ cast, double(global), 100.0 });
        pace.every = std::max(pace.busy, double(cooldown));
        pace.holds = work.duration && !spell->IsChanneled() ? work.duration : 0.0;
        pace.perSecond = PerSecond(float(work.direct), float(work.overTime), float(pace.every / 1000.0), float(pace.holds / 1000.0));
        return pace;
    }

    void HandleAbility(Player* player, std::string const& req, std::vector<std::string_view> const& args)
    {
        uint32 id = 0;
        if (args.size() < 5 || !ParseUInt(args[2], id))
            return SendError(player, req, "bad");
        SpellInfo const* spell = sSpellMgr->GetSpellInfo(id);
        if (!Offered(player, id, spell) || CannotWorkOut(spell))
            return SendError(player, req, "unknown");
        bool const healing = args[3] == "H";
        Target t;
        if (!ReadTarget(player, args, 4, t))
        {
            if (!healing)
                return SendError(player, req, "none");
            t = Target();
            t.level = player->GetLevel();
        }
        std::unique_ptr<Dressing::Dressed> dressed;
        DressFor(player, args, 8, t, dressed);
        Work const work = WorkOut(player, spell, t, healing);

        Pace const pace = PaceOf(player, spell, work);
        double const cast = pace.cast, every = pace.every;
        int32 const cooldown = pace.cooldown;

        std::vector<std::string> rows;
        auto add = [&rows](char const* key, double value) { rows.push_back(std::string(key) + "," + Num(value)); };
        add("direct", work.direct);
        add("over", work.overTime);
        add("paperDirect", work.paperDirect);
        add("paperOver", work.paperOverTime);
        add("miss", work.miss);
        add("crit", work.crit);
        add("stopped", work.stopped);
        add("area", work.area ? 1 : 0);
        add("sharesDirect", work.sharesDirect ? 1 : 0);
        add("sharesOver", work.sharesOver ? 1 : 0);
        add("most", work.most);
        add("chain", work.chain);
        add("duration", work.duration / 1000.0);
        add("cast", cast / 1000.0);
        add("cooldown", cooldown / 1000.0);
        add("every", every / 1000.0);
        add("perSecond", pace.perSecond);
        add("notes", work.notes);
        // One use that lands: the least and most it does, the same for a crit, a crit's average, and how many times a normal hit a crit does.
        if (work.hit > 0.0)
        {
            Work const least = WorkOut(player, spell, t, healing, -1.0);
            Work const most = WorkOut(player, spell, t, healing, 1.0);
            add("hitLeast", least.hit);
            add("hitMost", most.hit);
            add("critLeast", least.critHit);
            add("critMost", most.critHit);
            add("critAverage", work.critHit);
            add("critTimes", work.critHit / work.hit);
        }
        ServiceGoals::Did(player, ServiceGoals::CRUNCHING);
        Answer(player, "CSTB", req, "", rows);
    }

    // ---- Try Gear ------------------------------------------------------------------------------

    using Dressing::Dressed;
    using Dressing::Set;

    constexpr uint8 GEAR_SLOTS[] = { EQUIPMENT_SLOT_HEAD, EQUIPMENT_SLOT_NECK, EQUIPMENT_SLOT_SHOULDERS, EQUIPMENT_SLOT_CHEST, EQUIPMENT_SLOT_WAIST, EQUIPMENT_SLOT_LEGS, EQUIPMENT_SLOT_FEET, EQUIPMENT_SLOT_WRISTS, EQUIPMENT_SLOT_HANDS, EQUIPMENT_SLOT_FINGER1, EQUIPMENT_SLOT_FINGER2, EQUIPMENT_SLOT_TRINKET1, EQUIPMENT_SLOT_TRINKET2, EQUIPMENT_SLOT_BACK, EQUIPMENT_SLOT_MAINHAND, EQUIPMENT_SLOT_OFFHAND, EQUIPMENT_SLOT_RANGED };
    constexpr std::pair<uint8, uint8> GEAR_PAIRS[] = { { EQUIPMENT_SLOT_MAINHAND, EQUIPMENT_SLOT_OFFHAND }, { EQUIPMENT_SLOT_FINGER1, EQUIPMENT_SLOT_FINGER2 }, { EQUIPMENT_SLOT_TRINKET1, EQUIPMENT_SLOT_TRINKET2 } };
    constexpr uint32 SEARCH_STEPS = std::size(GEAR_SLOTS) + std::size(GEAR_PAIRS);
    constexpr std::size_t PAIR_BEST = 8;                             // of each slot of a pair, how many are tried together
    constexpr std::chrono::milliseconds SEARCH_TIME{ 20 };           // for one request; the step it is in is finished

    constexpr std::chrono::milliseconds SEARCH_REST{ 100 };          // between two requests, whoever sends them

    // A weapon that leaves no room for anything in the off hand, Titan's Grip or not.
    bool NeedsBothHands(ItemTemplate const* proto)
    {
        return proto->Class == ITEM_CLASS_WEAPON && (proto->SubClass == ITEM_SUBCLASS_WEAPON_POLEARM || proto->SubClass == ITEM_SUBCLASS_WEAPON_STAFF || proto->SubClass == ITEM_SUBCLASS_WEAPON_FISHING_POLE);
    }

    bool BlocksOffHand(Player* player, ItemTemplate const* proto)
    {
        return NeedsBothHands(proto) || (proto->InventoryType == INVTYPE_2HWEAPON && !player->CanTitanGrip());
    }

    // The slots an item can go in, a bit each (Player::FindEquipSlot and Player::CanEquipItem).
    uint32 SlotsOf(Player* player, ItemTemplate const* proto)
    {
        auto bit = [](uint8 slot) { return 1u << slot; };
        switch (proto->InventoryType)
        {
            case INVTYPE_HEAD: return bit(EQUIPMENT_SLOT_HEAD);
            case INVTYPE_NECK: return bit(EQUIPMENT_SLOT_NECK);
            case INVTYPE_SHOULDERS: return bit(EQUIPMENT_SLOT_SHOULDERS);
            case INVTYPE_CHEST:
            case INVTYPE_ROBE: return bit(EQUIPMENT_SLOT_CHEST);
            case INVTYPE_WAIST: return bit(EQUIPMENT_SLOT_WAIST);
            case INVTYPE_LEGS: return bit(EQUIPMENT_SLOT_LEGS);
            case INVTYPE_FEET: return bit(EQUIPMENT_SLOT_FEET);
            case INVTYPE_WRISTS: return bit(EQUIPMENT_SLOT_WRISTS);
            case INVTYPE_HANDS: return bit(EQUIPMENT_SLOT_HANDS);
            case INVTYPE_FINGER: return bit(EQUIPMENT_SLOT_FINGER1) | bit(EQUIPMENT_SLOT_FINGER2);
            case INVTYPE_TRINKET: return bit(EQUIPMENT_SLOT_TRINKET1) | bit(EQUIPMENT_SLOT_TRINKET2);
            case INVTYPE_CLOAK: return bit(EQUIPMENT_SLOT_BACK);
            case INVTYPE_WEAPONMAINHAND: return bit(EQUIPMENT_SLOT_MAINHAND);
            case INVTYPE_WEAPON: return bit(EQUIPMENT_SLOT_MAINHAND) | (player->CanDualWield() && !NeedsBothHands(proto) ? bit(EQUIPMENT_SLOT_OFFHAND) : 0);
            case INVTYPE_2HWEAPON: return bit(EQUIPMENT_SLOT_MAINHAND) | (player->CanDualWield() && player->CanTitanGrip() && !NeedsBothHands(proto) ? bit(EQUIPMENT_SLOT_OFFHAND) : 0);
            case INVTYPE_WEAPONOFFHAND: return player->CanDualWield() ? bit(EQUIPMENT_SLOT_OFFHAND) : 0;
            case INVTYPE_SHIELD:
            case INVTYPE_HOLDABLE: return bit(EQUIPMENT_SLOT_OFFHAND);
            case INVTYPE_RANGED:
            case INVTYPE_RANGEDRIGHT:
            case INVTYPE_THROWN:
            case INVTYPE_RELIC: return player->FindEquipSlot(proto, EQUIPMENT_SLOT_RANGED, true) == EQUIPMENT_SLOT_RANGED ? bit(EQUIPMENT_SLOT_RANGED) : 0;
            default: return 0;
        }
    }

    struct Piece
    {
        Item* item = nullptr;
        uint32 slots = 0;
        char where = 'E';
        uint8 bag = 0;           // for a worn item, its slot
    };

    struct Wardrobe
    {
        std::vector<Piece> pieces;
        std::vector<ItemTemplate const*> ammo;   // in the bags, the best first

        Item* Find(ObjectGuid::LowType id, uint8 slot) const
        {
            for (Piece const& piece : pieces)
                if (piece.item->GetGUID().GetCounter() == id)
                    return piece.slots & (1u << slot) ? piece.item : nullptr;
            return nullptr;
        }
    };

    // Everything the character could wear: what it wears, and what is in its bags and its bank.
    Wardrobe Gather(Player* player)
    {
        Wardrobe out;
        auto take = [&](Item* item, char where, uint8 bag)
        {
            if (!item)
                return;
            ItemTemplate const* proto = item->GetTemplate();
            if (where == 'B' && proto->Class == ITEM_CLASS_PROJECTILE && player->CanUseItem(proto) == EQUIP_ERR_OK)
                out.ammo.push_back(proto);
            uint32 const slots = SlotsOf(player, proto);
            if (!slots)
                return;
            if (where != 'E')
            {
                if (player->CanUseItem(item) != EQUIP_ERR_OK)
                    return;
                if (ScalingStatDistributionEntry const* scaling = proto->ScalingStatDistribution ? sScalingStatDistributionStore.LookupEntry(proto->ScalingStatDistribution) : nullptr; scaling && scaling->MaxLevel < DEFAULT_MAX_LEVEL && scaling->MaxLevel < player->GetLevel())
                    return;
                // A game mode can forbid it.
                uint16 dest = 0;
                if (!sScriptMgr->OnPlayerCanEquipItem(player, NULL_SLOT, dest, item, true, true))
                    return;
            }
            out.pieces.push_back({ item, slots, where, bag });
        };
        for (uint8 slot : GEAR_SLOTS)
            take(player->GetItemByPos(INVENTORY_SLOT_BAG_0, slot), 'E', slot);
        auto range = [&](uint8 first, uint8 end, char where)
        {
            for (uint8 slot = first; slot < end; ++slot)
                take(player->GetItemByPos(INVENTORY_SLOT_BAG_0, slot), where, 0);
        };
        auto bags = [&](uint8 first, uint8 end, char where)
        {
            for (uint8 slot = first; slot < end; ++slot)
                if (Bag* bag = player->GetBagByPos(slot))
                    for (uint32 i = 0; i < bag->GetBagSize(); ++i)
                        take(bag->GetItemByPos(uint8(i)), where, uint8(slot - first + 1));
        };
        range(INVENTORY_SLOT_ITEM_START, INVENTORY_SLOT_ITEM_END, 'B');
        bags(INVENTORY_SLOT_BAG_START, INVENTORY_SLOT_BAG_END, 'B');
        range(BANK_SLOT_ITEM_START, BANK_SLOT_ITEM_END, 'K');
        bags(BANK_SLOT_BAG_START, BANK_SLOT_BAG_END, 'K');
        std::stable_sort(out.ammo.begin(), out.ammo.end(), [](ItemTemplate const* a, ItemTemplate const* b) { return a->Damage[0].DamageMin + a->Damage[0].DamageMax > b->Damage[0].DamageMin + b->Damage[0].DamageMax; });
        return out;
    }

    bool NeedsAmmo(Item const* weapon)
    {
        ItemTemplate const* proto = weapon ? weapon->GetTemplate() : nullptr;
        return proto && proto->Class == ITEM_CLASS_WEAPON && (proto->SubClass == ITEM_SUBCLASS_WEAPON_BOW || proto->SubClass == ITEM_SUBCLASS_WEAPON_CROSSBOW || proto->SubClass == ITEM_SUBCLASS_WEAPON_GUN);
    }

    // What a set's ranged weapon shoots: what is loaded (the character's own, read before it is dressed) when it fits, else the best that does from the bags. best: the best of them all, and what is loaded only when nothing does more. 0 when there is none.
    uint32 AmmoFor(uint32 loaded, Wardrobe const& wardrobe, Set const& set, bool best = false)
    {
        Item const* weapon = set[EQUIPMENT_SLOT_RANGED];
        if (!NeedsAmmo(weapon))
            return loaded;
        uint32 const wants = weapon->GetTemplate()->SubClass == ITEM_SUBCLASS_WEAPON_GUN ? ITEM_SUBCLASS_BULLET : ITEM_SUBCLASS_ARROW;
        ItemTemplate const* now = loaded ? sObjectMgr->GetItemTemplate(loaded) : nullptr;
        if (now && now->SubClass != wants)
            now = nullptr;
        if (now && !best)
            return loaded;
        auto damage = [](ItemTemplate const* ammo) { return ammo->Damage[0].DamageMin + ammo->Damage[0].DamageMax; };
        for (ItemTemplate const* ammo : wardrobe.ammo)
            if (ammo->SubClass == wants)
                return now && damage(now) >= damage(ammo) ? loaded : ammo->ItemId;
        return now ? loaded : 0;
    }

    // Whether all of a set can be worn at once: the hands, and what may be worn only once (Player::CanEquipUniqueItem).
    bool CanWearTogether(Player* player, Set const& set)
    {
        if (set[EQUIPMENT_SLOT_OFFHAND] && set[EQUIPMENT_SLOT_MAINHAND])
        {
            if (BlocksOffHand(player, set[EQUIPMENT_SLOT_MAINHAND]->GetTemplate()))
                return false;
        }
        std::set<Item const*> items;
        std::set<uint32> once;
        std::map<uint32, uint32> limited;
        auto count = [&](ItemTemplate const* proto)
        {
            if (proto->HasFlag(ITEM_FLAG_UNIQUE_EQUIPPABLE) && !once.insert(proto->ItemId).second)
                return false;
            if (proto->ItemLimitCategory)
            {
                ItemLimitCategoryEntry const* limit = sItemLimitCategoryStore.LookupEntry(proto->ItemLimitCategory);
                if (!limit || ++limited[proto->ItemLimitCategory] > limit->maxCount)
                    return false;
            }
            return true;
        };
        for (uint8 slot : GEAR_SLOTS)
        {
            Item const* item = set[slot];
            if (!item)
                continue;
            if (!items.insert(item).second || !count(item->GetTemplate()))
                return false;
            for (uint32 i = SOCK_ENCHANTMENT_SLOT; i <= PRISMATIC_ENCHANTMENT_SLOT; ++i)
                if (i != BONUS_ENCHANTMENT_SLOT)
                    if (SpellItemEnchantmentEntry const* enchant = sSpellItemEnchantmentStore.LookupEntry(item->GetEnchantmentId(EnchantmentSlot(i))))
                        if (ItemTemplate const* gem = sObjectMgr->GetItemTemplate(enchant->GemID))
                            if (!count(gem))
                                return false;
        }
        return true;
    }

    std::string Base36(uint32 value)
    {
        char text[16];
        return std::string(text, std::to_chars(text, text + sizeof(text), value, 36).ptr);
    }

    // ammo: 0 when the set needs no other than what is loaded.
    std::string WriteSet(Set const& worn, Set const& set, uint32 ammo = 0)
    {
        std::string out = "=";
        for (uint8 slot : GEAR_SLOTS)
            if (set[slot] != worn[slot])
                out += (out.size() > 1 ? "." : "") + std::string(1, char('A' + slot)) + (set[slot] ? Base36(set[slot]->GetGUID().GetCounter()) : "0");
        if (ammo)
            out += (out.size() > 1 ? ".T" : "T") + std::to_string(ammo);
        return out;
    }

    // Fills set, which holds what is worn, and ammo, when the set names some. Returns the error, or nothing.
    std::string_view ReadSet(Player* player, Wardrobe const& wardrobe, std::string_view text, Set& set, uint32* ammo = nullptr)
    {
        if (text.empty() || text[0] != '=')
            return "gone";
        text.remove_prefix(1);
        while (!text.empty())
        {
            std::string_view const part = text.substr(0, text.find('.'));
            text.remove_prefix(std::min(text.size(), part.size() + 1));
            if (part.size() > 1 && part[0] == 'T')
            {
                uint32 entry = 0;
                if (!ParseUInt(part.substr(1), entry) || std::none_of(wardrobe.ammo.begin(), wardrobe.ammo.end(), [entry](ItemTemplate const* one) { return one->ItemId == entry; }))
                    return "gone";
                if (ammo)
                    *ammo = entry;
                continue;
            }
            uint8 const slot = part.empty() ? uint8(EQUIPMENT_SLOT_END) : uint8(part[0] - 'A');
            if (std::find(std::begin(GEAR_SLOTS), std::end(GEAR_SLOTS), slot) == std::end(GEAR_SLOTS))
                return "gone";
            uint32 id = 0;
            auto const read = std::from_chars(part.data() + 1, part.data() + part.size(), id, 36);
            if (read.ec != std::errc() || read.ptr != part.data() + part.size())
                return "gone";
            set[slot] = id ? wardrobe.Find(id, slot) : nullptr;
            if (id && !set[slot]) // sold, banked away, or never the character's
                return "gone";
        }
        return set == Dressing::WornBy(player) || CanWearTogether(player, set) ? std::string_view() : "together";
    }

    // Why a character can't be dressed now, or nothing. The world thread runs this, as for every message of the Journal.
    std::string_view CannotDress(Player* player)
    {
        if (Dressing::Broken() || !sConfigMgr->GetOption<bool>("Journal.TryGear.Enable", true, false))
            return "off";
        if (!player->IsAlive())
            return "dead";
        if (player->IsInCombat() || player->InArena())
            return "combat";
        if (!player->IsInWorld() || player->IsBeingTeleported() || player->IsNonMeleeSpellCast(false) || player->GetVehicle() || player->HasUnitState(UNIT_STATE_STUNNED) || player->GetTradeData() || player->duel)
            return "later";
        // Charges that the game takes away with the item that gathers them: Lightning and Thunder Capacitor, the Trial of the Crusader caster trinkets, Tiny Abomination in a Jar, and Shadowmourne.
        for (uint32 charges : { 37658, 54842, 67713, 67759, 71432, 71905 })
            if (player->HasAura(charges))
                return "later";
        for (WeaponAttackType type : { BASE_ATTACK, OFF_ATTACK, RANGED_ATTACK })
            if (!player->IsInFeralForm() && !player->CanUseAttackType(type))
                return "later";
        return {};
    }

    bool DressFor(Player* player, std::vector<std::string_view> const& args, std::size_t at, Target& t, std::unique_ptr<Dressed>& out)
    {
        bool const raid = args.size() > at && args[at] == "1";
        std::string_view const text = args.size() > at + 1 ? args[at + 1] : std::string_view("=");
        if (!raid && text == "=")
            return true;
        if (!CannotDress(player).empty())
            return false;
        Wardrobe const wardrobe = Gather(player);
        Set set = Dressing::WornBy(player);
        uint32 ammo = 0;
        if (!ReadSet(player, wardrobe, text, set, &ammo).empty())
            return false;
        if (!ammo)
            ammo = AmmoFor(player->GetUInt32Value(PLAYER_AMMO_ID), wardrobe, set);
        out = std::make_unique<Dressed>(player);
        if (raid)
        {
            out->Raid();
            AddRaidDebuffs(player, t);
        }
        out->Wear(set, ammo);
        return true;
    }

    struct Goal
    {
        char kind = 'M';
        Target target;
        double seconds = 10.0;                 // for H; 0 is the biggest single heal
        std::vector<SpellInfo const*> nukes;   // for D
        std::vector<SpellInfo const*> heals;   // for H
        std::string spellId = "0";             // whose own talents count for the spell hit cap; 0: the spell they help most
        bool shield = false;                   // T and P: the character could use one of its shields
        bool raid = false;                     // with the raid buffs and debuffs that are missing
        bool shots = false;                    // D: a hunter, whose spells are shots
    };

    constexpr std::size_t SAMPLE = 5;                    // damage spells in the average
    constexpr int32 LONGEST_COOLDOWN = 60 * IN_MILLISECONDS; // of a spell that counts for D or H

    // The spells for spell damage or healing, by what they do with the gear that is on. The same for every request while that gear stays on.
    std::vector<SpellInfo const*> SpellsFor(Player* player, Target const& t, bool healing)
    {
        std::vector<std::pair<double, SpellInfo const*>> rated;
        for (auto const& known : player->GetSpellMap())
        {
            SpellInfo const* spell = sSpellMgr->GetSpellInfo(known.first);
            // A hunter's magic shots are their spell damage, though the core counts them as ranged attacks.
            bool const magicShot = !healing && player->getClass() == CLASS_HUNTER && spell && spell->DmgClass == SPELL_DAMAGE_CLASS_RANGED && !(spell->GetSchoolMask() & SPELL_SCHOOL_MASK_NORMAL);
            if (!Offered(player, known.first, spell) || CannotWorkOut(spell) || (UsesWeapon(spell) && !magicShot))
                continue;
            // A heal for the caster or its pet alone is no healer's spell.
            if (healing && (spell->GetMaxRange(true) <= 0.0f || spell->Effects[0].TargetA.GetTarget() == TARGET_UNIT_PET || spell->GetFirstRankSpell()->Id == 47541)) // Death Coil heals only the undead
                continue;
            Work const work = WorkOut(player, spell, t, healing);
            Pace const pace = PaceOf(player, spell, work);
            if (work.direct + work.overTime >= 1.0 && pace.cooldown <= LONGEST_COOLDOWN)
                rated.emplace_back(pace.perSecond, spell);
        }
        std::sort(rated.begin(), rated.end(), [](auto const& a, auto const& b) { return a.first != b.first ? a.first > b.first : a.second->Id < b.second->Id; });
        if (!healing && rated.size() > SAMPLE)
            rated.resize(SAMPLE);
        std::vector<SpellInfo const*> out;
        for (auto const& [value, spell] : rated)
            out.push_back(spell);
        return out;
    }

    // The target and the seconds, from args[at] on. all: the spells of every goal, not only of this one.
    bool ReadGoal(Player* player, std::vector<std::string_view> const& args, std::string_view kind, std::size_t at, bool all, Goal& goal, std::string_view& error)
    {
        if (!ReadTarget(player, args, at, goal.target))
        {
            error = "none";
            return false;
        }
        uint32 seconds = 0;
        if (args.size() <= at + 4 || !ParseUInt(args[at + 4], seconds) || seconds > 60 || (seconds && seconds < 5))
            return false;
        goal.kind = kind[0];
        goal.shots = player->getClass() == CLASS_HUNTER;
        goal.seconds = seconds;
        goal.raid = args.size() > at + 5 && args[at + 5] == "1";
        if (all || goal.kind == 'D')
            goal.nukes = SpellsFor(player, goal.target, false);
        if (all || goal.kind == 'H')
            goal.heals = SpellsFor(player, goal.target, true);
        if ((goal.kind == 'D' && goal.nukes.empty()) || (goal.kind == 'H' && goal.heals.empty()))
        {
            error = "unknown";
            return false;
        }
        if (goal.kind == 'D')
            goal.spellId = std::to_string(goal.nukes.front()->Id);
        // After the spells are picked: they are the same with and without a raid.
        if (goal.raid)
            AddRaidDebuffs(player, goal.target);
        return true;
    }

    // The spells a number comes from and how often each is cast.
    using Uses = std::vector<std::pair<uint32, uint32>>;

    // The average damage per second of the sample, each spell used as often as it can be.
    double SpellDamage(Player* player, Goal const& goal, Uses* uses = nullptr)
    {
        double sum = 0.0;
        for (SpellInfo const* spell : goal.nukes)
        {
            sum += PaceOf(player, spell, WorkOut(player, spell, goal.target, false)).perSecond;
            if (uses)
                uses->emplace_back(spell->Id, 1);
        }
        return goal.nukes.empty() ? 0.0 : sum / goal.nukes.size();
    }

    // Healing per second on one target within the goal's seconds, mana left out; for 0 seconds the biggest single heal.
    double Healing(Player* player, Goal const& goal, Uses* uses = nullptr)
    {
        std::vector<Heal> heals;
        for (SpellInfo const* spell : goal.heals)
        {
            Work const work = WorkOut(player, spell, goal.target, true);
            Pace const pace = PaceOf(player, spell, work);
            heals.push_back({ work.direct, work.overTime, pace.cast / 1000.0, pace.busy / 1000.0, pace.cooldown / 1000.0, pace.holds / 1000.0, spell->IsChanneled() });
        }
        std::vector<uint32> casts(heals.size());
        double const value = goal.seconds > 0.0 ? HealingWithin(heals, goal.seconds, casts) : BiggestHeal(heals, casts);
        if (uses)
            for (std::size_t i = 0; i < heals.size(); ++i)
                if (casts[i])
                    uses->emplace_back(goal.heals[i]->Id, casts[i]);
        return value;
    }

    void AddGoals(Player* player, Goal const& goal, std::map<std::string, double>& out)
    {
        std::map<std::string, std::vector<double>> rows;
        AddRow const add = [&rows](std::string const& key, std::initializer_list<double> values) { rows[key] = values; };
        AddSwings(player, goal.target, add);
        AddHealth(player, goal.target, add);
        auto swing = [&](char const* key) { return rows.contains(key) ? rows[key][10] : 0.0; };
        out["mh"] = swing("mh");
        out["oh"] = swing("oh");
        out["M"] = out["mh"] + out["oh"];
        out["R"] = swing("rw");
        double const physical = rows[std::string("ehp_") + SCHOOL_KEY[0]][0];
        double magic = 0.0;
        for (uint8 i = SPELL_SCHOOL_HOLY; i < MAX_SPELL_SCHOOL; ++i)
            if (double const value = rows[std::string("ehp_") + SCHOOL_KEY[i]][0]; value > 0.0 && (magic == 0.0 || value < magic))
                magic = value;
        out["P"] = physical;
        out["S"] = magic;
        // Damage that is half physical and half of that school.
        out["B"] = physical > 0.0 && magic > 0.0 ? 2.0 / (1.0 / physical + 1.0 / magic) : std::max(physical, magic);
        std::vector<double> const& avoid = rows["avoid"];
        out["avoid"] = std::min(100.0, avoid[0] + avoid[1] + avoid[2]);
        out["T"] = out["B"];
        out["G"] = HealthRegen(player);
        // Mana per 5 seconds while nothing is being cast.
        out["N"] = player->GetMaxPower(POWER_MANA) > 0 ? player->GetFloatValue(static_cast<uint16>(UNIT_FIELD_POWER_REGEN_FLAT_MODIFIER) + POWER_MANA) * ServerRate("mana5") * LowLevelBoost(player) * 5.0 : 0.0;
        out["D"] = SpellDamage(player, goal);
        out["H"] = Healing(player, goal);
    }

    // What a set is worth for the goal. wants comes first and is better when smaller: for a tank the shield it doesn't hold and the defense missing until the target can't crit.
    struct Worth
    {
        double wants = 0.0;
        double value = 0.0;
        bool Beats(Worth const& other) const
        {
            return wants != other.wants ? wants < other.wants : value > other.value * 1.00001 + 0.001;
        }
    };

    double TankWants(Player* player, Goal const& goal)
    {
        double wants = 0.0;
        if (goal.shield)
            if (Item const* off = player->GetItemByPos(INVENTORY_SLOT_BAG_0, EQUIPMENT_SLOT_OFFHAND); !off || off->GetTemplate()->InventoryType != INVTYPE_SHIELD)
                wants += 10000.0;
        if (!goal.target.player)
        {
            float const taken = player->GetTotalAuraModifier(SPELL_AURA_MOD_ATTACKER_MELEE_CRIT_CHANCE) + player->GetTotalAuraModifier(SPELL_AURA_MOD_ATTACKER_SPELL_AND_WEAPON_CRIT_CHANCE) - player->GetMeleeCritChanceReduction();
            int32 const defense = player->GetDefenseSkillValue();
            int32 missing = 0;
            while (missing < 1000 && !NeverCrits(defense + missing, goal.target.level, taken))
                ++missing;
            wants += missing;
        }
        return wants;
    }

    // Only the number the search is after.
    Worth ValueOf(Player* player, Goal const& goal)
    {
        if (goal.kind == 'D')
            return { 0.0, SpellDamage(player, goal) };
        if (goal.kind == 'H')
            return { 0.0, Healing(player, goal) };
        std::map<std::string, double> all;
        Goal plain = goal;
        plain.nukes.clear();
        plain.heals.clear();
        AddGoals(player, plain, all);
        return { goal.kind == 'T' || goal.kind == 'P' ? TankWants(player, goal) : 0.0, all[std::string(1, goal.kind)] };
    }

    // The rating each cap worth reaching still misses; 0 or less when it is reached.
    std::map<std::string, double> CapsNow(Player* player, Goal const& goal)
    {
        std::map<std::string, double> out;
        AddCaps(player, goal.target, goal.spellId, 0.0, [&out](std::string const& key, std::initializer_list<double> values)
        {
            if (key.starts_with("cap") && values.size() > 2)
                out[key] = values.begin()[2];
        });
        return out;
    }

    // Healing and regeneration never miss, and spells need no cap of weapons. A hunter's spell damage is shots, which need ranged hit.
    bool CapCounts(Goal const& goal, std::string const& key)
    {
        if (goal.kind == 'H' || goal.kind == 'G' || goal.kind == 'N')
            return false;
        if (goal.kind == 'D')
            return goal.shots ? key == "capRanged" : key.starts_with("capSpell");
        return true;
    }

    // The caps the gear that is on reaches, of those that count for the goal.
    std::vector<std::string> CapsMet(Player* player, Goal const& goal)
    {
        std::vector<std::string> met;
        for (auto const& [key, missing] : CapsNow(player, goal))
            if (missing <= 0.0 && CapCounts(goal, key))
                met.push_back(key);
        return met;
    }

    // How many of those are lost with what is on now.
    int32 CapsLost(Player* player, Goal const& goal, std::vector<std::string> const& met)
    {
        if (met.empty())
            return 0;
        std::map<std::string, double> const caps = CapsNow(player, goal);
        return int32(std::count_if(met.begin(), met.end(), [&caps](std::string const& key) { auto const it = caps.find(key); return it != caps.end() && it->second > 0.0; }));
    }

    bool IsGoal(std::string_view text)
    {
        return text.size() == 1 && std::string_view("MRDHPSBTGN").find(text[0]) != std::string_view::npos;
    }

    // One piece of work with tried gear at a time on the whole server, so that nobody can hold the world up. The addon asks again by itself after "busy".
    bool TakeTurn()
    {
        static std::chrono::steady_clock::time_point last;
        auto const now = std::chrono::steady_clock::now();
        if (now - last < SEARCH_REST)
            return false;
        last = now;
        return true;
    }

    void HandleGear(Player* player, std::string const& req)
    {
        Wardrobe const wardrobe = Gather(player);
        std::vector<std::string> rows;
        for (Piece const& piece : wardrobe.pieces)
        {
            Item const* item = piece.item;
            ItemTemplate const* proto = item->GetTemplate();
            uint32 const bound = item->IsSoulBound() || item->IsBoundAccountWide() ? 1 : proto->Bonding == BIND_WHEN_EQUIPPED || proto->Bonding == BIND_WHEN_PICKED_UP || proto->Bonding == BIND_QUEST_ITEM ? 2 : 0; // as Player::VisualizeItem
            std::string row = "=" + Base36(item->GetGUID().GetCounter()) + "," + std::to_string(proto->ItemId) + "," + std::to_string(piece.slots) + "," + piece.where + "," + std::to_string(piece.bag) + "," + std::to_string(bound);
            for (EnchantmentSlot slot : { PERM_ENCHANTMENT_SLOT, SOCK_ENCHANTMENT_SLOT, SOCK_ENCHANTMENT_SLOT_2, SOCK_ENCHANTMENT_SLOT_3 })
                row += "," + std::to_string(item->GetEnchantmentId(slot));
            row += "," + std::to_string(item->GetItemRandomPropertyId()) + "," + std::to_string(item->GetItemSuffixFactor()) + "," + (BlocksOffHand(player, proto) ? "1" : "0");
            rows.push_back(row);
        }
        uint32 const loaded = player->GetUInt32Value(PLAYER_AMMO_ID);
        std::set<uint32> listed;
        for (ItemTemplate const* ammo : wardrobe.ammo)
            if (listed.insert(ammo->ItemId).second)
                rows.push_back("=T" + std::to_string(ammo->ItemId) + "," + std::to_string(ammo->ItemId) + ",0," + (ammo->ItemId == loaded ? "E,-1" : "B,0") + ",0,0,0,0,0,0,0,0");
        Answer(player, "CSTI", req, "", rows);
    }

    void HandleTried(Player* player, std::string const& req, std::vector<std::string_view> const& args)
    {
        Goal goal;
        std::string_view error;
        if (args.size() < 9 || !IsGoal(args[2]) || !ReadGoal(player, args, args[2], 4, true, goal, error))
            return SendError(player, req, error.empty() ? "bad" : error);
        error = CannotDress(player);
        if (!error.empty())
            return SendError(player, req, error);
        Wardrobe const wardrobe = Gather(player);
        Set const worn = Dressing::WornBy(player);
        Set tried = worn;
        uint32 ammo = 0;
        error = ReadSet(player, wardrobe, args[3], tried, &ammo);
        if (!error.empty())
            return SendError(player, req, error);

        struct Figures
        {
            std::map<std::string, double> goals;
            std::map<std::string, double> caps;
            std::map<std::string, double> stats;
            Uses uses;
        };
        auto look = [&]
        {
            Figures f;
            AddGoals(player, goal, f.goals);
            f.caps = CapsNow(player, goal);
            if (goal.kind == 'D')
                SpellDamage(player, goal, &f.uses);
            else if (goal.kind == 'H')
                Healing(player, goal, &f.uses);
            for (std::string const& row : Collect(player))
                if (std::size_t const comma = row.find(','); comma != std::string::npos && !row.substr(0, comma).ends_with("Dmg"))
                    f.stats[row.substr(0, comma)] = std::strtod(row.c_str() + comma + 1, nullptr);
            return f;
        };
        Figures before, after;
        uint32 const loaded = player->GetUInt32Value(PLAYER_AMMO_ID);
        if (!ammo)
            ammo = AmmoFor(loaded, wardrobe, tried);
        bool const same = tried == worn && ammo == loaded;
        if (same && !goal.raid)
            after = before = look();
        else
        {
            Dressed dressed(player);
            if (goal.raid)
                dressed.Raid();
            before = look();
            dressed.Wear(tried, ammo);
            after = same ? before : look();
        }

        std::vector<std::string> rows;
        for (auto const& [key, value] : before.goals)
            rows.push_back("g_" + key + "," + Num(value) + "," + Num(after.goals[key]));
        for (auto const& [key, value] : before.stats)
            if (std::fabs(value - after.stats[key]) >= 0.005)
                rows.push_back("s_" + key + "," + Num(value) + "," + Num(after.stats[key]));
        for (auto const& [key, missing] : before.caps)
            if (after.caps.contains(key) && (missing <= 0.0) != (after.caps[key] <= 0.0))
                rows.push_back("c_" + key + "," + Num(missing) + "," + Num(after.caps[key]));
        for (std::size_t i = 0; i < after.uses.size(); ++i)
            rows.push_back("by_" + std::to_string(i + 1) + "," + std::to_string(after.uses[i].first) + "," + std::to_string(after.uses[i].second));
        if ((goal.kind == 'T' || goal.kind == 'P') && after.caps.contains("capDefense") && after.caps["capDefense"] > 0.0)
            rows.push_back("short," + Num(after.caps["capDefense"]));
        if (NeedsAmmo(tried[EQUIPMENT_SLOT_RANGED]))
            rows.push_back("ammo," + std::to_string(ammo));
        Answer(player, "CSTG", req, "", rows);
    }

    // Puts an item in a slot of a set as the page does (try in TofuTryGear.lua): from another slot the two change places, and the hands give way.
    void PutIn(Player* player, Set const& worn, Set& set, uint8 slot, Item* item)
    {
        Item* const before = set[slot];
        for (uint8 other : GEAR_SLOTS)
            if (other != slot && set[other] == item)
                set[other] = before && (SlotsOf(player, before->GetTemplate()) & (1u << other)) ? before : worn[other] && worn[other] != item ? worn[other] : nullptr;
        set[slot] = item;
        Item*& main = set[EQUIPMENT_SLOT_MAINHAND];
        if (main && set[EQUIPMENT_SLOT_OFFHAND] && BlocksOffHand(player, main->GetTemplate()))
        {
            if (slot == EQUIPMENT_SLOT_MAINHAND)
                set[EQUIPMENT_SLOT_OFFHAND] = nullptr;
            else
            {
                Item* const own = worn[EQUIPMENT_SLOT_MAINHAND];
                main = own && own != item && !BlocksOffHand(player, own->GetTemplate()) ? own : nullptr;
            }
        }
    }

    // What the goal comes to with everything that fits one slot.
    void HandleOptions(Player* player, std::string const& req, std::vector<std::string_view> const& args)
    {
        Goal goal;
        std::string_view error;
        uint32 slot = 0;
        if (args.size() < 10 || !IsGoal(args[2]) || !ParseUInt(args[3], slot) || std::find(std::begin(GEAR_SLOTS), std::end(GEAR_SLOTS), slot) == std::end(GEAR_SLOTS) || !ReadGoal(player, args, args[2], 5, false, goal, error))
            return SendError(player, req, error.empty() ? "bad" : error);
        error = CannotDress(player);
        if (!error.empty())
            return SendError(player, req, error);
        if (!TakeTurn())
            return SendError(player, req, "busy");
        Wardrobe const wardrobe = Gather(player);
        Set const worn = Dressing::WornBy(player);
        Set now = worn;
        uint32 ammo = 0;
        error = ReadSet(player, wardrobe, args[4], now, &ammo);
        if (!error.empty())
            return SendError(player, req, error);

        uint32 const loaded = player->GetUInt32Value(PLAYER_AMMO_ID);
        std::vector<std::string> rows;
        {
            Dressed dressed(player);
            if (goal.raid)
                dressed.Raid();
            std::vector<std::string> const met = CapsMet(player, goal);
            auto wear = [&](Set const& set)
            {
                dressed.Wear(set, AmmoFor(ammo ? ammo : loaded, wardrobe, set));
                return ValueOf(player, goal);
            };
            Worth const mine = wear(now);
            rows.push_back("now," + Num(mine.value));
            for (Piece const& piece : wardrobe.pieces)
            {
                if (!(piece.slots & (1u << slot)))
                    continue;
                Set set = now;
                PutIn(player, worn, set, uint8(slot), piece.item);
                std::string const id = "=" + Base36(piece.item->GetGUID().GetCounter());
                if (!CanWearTogether(player, set))
                {
                    rows.push_back(id + ",-,0");
                    continue;
                }
                Worth const worth = wear(set);
                rows.push_back(id + "," + Num(worth.value) + "," + std::to_string(std::max(CapsLost(player, goal, met), worth.wants > mine.wants && worth.wants < 10000.0 ? 1 : 0)));
            }
        }
        Answer(player, "CSTO", req, "", rows);
    }

    // Looks for a better set one slot at a time, and two at a time for weapons, rings, and trinkets, until a whole round finds nothing. A part of the round is done with each request.
    void HandleBest(Player* player, std::string const& req, std::vector<std::string_view> const& args)
    {
        Goal goal;
        std::string_view error;
        uint32 locked = 0, at = 0, idle = 0;
        if (args.size() < 13 || !IsGoal(args[2]) || !ParseUInt(args[4], locked) || !ParseUInt(args[5], at) || !ParseUInt(args[6], idle) || !ReadGoal(player, args, args[2], 8, false, goal, error))
            return SendError(player, req, error.empty() ? "bad" : error);
        bool const keep = args[3] != "0";
        error = CannotDress(player);
        if (!error.empty())
            return SendError(player, req, error);
        if (!TakeTurn())
            return SendError(player, req, "busy");
        Wardrobe const wardrobe = Gather(player);
        Set const worn = Dressing::WornBy(player);
        Set best = worn;
        error = ReadSet(player, wardrobe, args[7], best);
        if (!error.empty())
            return SendError(player, req, error);

        auto const stop = std::chrono::steady_clock::now() + SEARCH_TIME;
        if ((goal.kind == 'T' || goal.kind == 'P') && (player->getClass() == CLASS_WARRIOR || player->getClass() == CLASS_PALADIN))
            goal.shield = std::any_of(wardrobe.pieces.begin(), wardrobe.pieces.end(), [](Piece const& piece) { return piece.item->GetTemplate()->InventoryType == INVTYPE_SHIELD; });
        Worth value;
        uint32 const loaded = player->GetUInt32Value(PLAYER_AMMO_ID);
        bool const shoots = goal.kind == 'R' || (goal.kind == 'D' && goal.shots); // else better ammunition changes nothing the goal is about
        {
            Dressed dressed(player);
            if (goal.raid)
                dressed.Raid();
            std::vector<std::string> const met = keep ? CapsMet(player, goal) : std::vector<std::string>();
            auto wear = [&](Set const& set)
            {
                dressed.Wear(set, AmmoFor(loaded, wardrobe, set, shoots));
                return ValueOf(player, goal);
            };
            auto lost = [&] { return CapsLost(player, goal, met); };
            value = wear(best);
            int32 bestLost = lost();
            // Takes a set when a tank wants less with it, else when it keeps more caps, or as many and is better.
            auto offer = [&](Set const& set)
            {
                if (set == best || !CanWearTogether(player, set))
                    return false;
                Worth const now = wear(set);
                bool const better = now.Beats(value);
                if (now.wants > value.wants || (!better && !bestLost))
                    return false;
                int32 const nowLost = lost();
                if (now.wants == value.wants && (nowLost > bestLost || (nowLost == bestLost && !better)))
                    return false;
                best = set;
                value = now;
                bestLost = nowLost;
                return true;
            };
            auto choices = [&](uint8 slot)
            {
                std::vector<Item*> out;
                if (locked & (1u << slot))
                    out.push_back(best[slot]);
                else
                    for (Piece const& piece : wardrobe.pieces)
                        if (piece.slots & (1u << slot))
                            out.push_back(piece.item);
                return out;
            };

            at %= SEARCH_STEPS;
            auto const start = stop - SEARCH_TIME;
            bool first = true;
            for (; idle < SEARCH_STEPS && std::chrono::steady_clock::now() < stop; at = (at + 1) % SEARCH_STEPS)
            {
                // A step for two slots takes long: it waits for the next request unless there is time.
                if (!first && at >= std::size(GEAR_SLOTS) && std::chrono::steady_clock::now() - start > SEARCH_TIME / 3)
                    break;
                first = false;
                bool found = false;
                if (at < std::size(GEAR_SLOTS))
                {
                    uint8 const slot = GEAR_SLOTS[at];
                    if (!(locked & (1u << slot)))
                        for (Item* item : choices(slot))
                        {
                            Set set = best;
                            set[slot] = item;
                            // A two-handed weapon empties the off hand.
                            if (slot == EQUIPMENT_SLOT_MAINHAND && set[EQUIPMENT_SLOT_OFFHAND] && !(locked & (1u << EQUIPMENT_SLOT_OFFHAND)) && !CanWearTogether(player, set))
                                set[EQUIPMENT_SLOT_OFFHAND] = nullptr;
                            found = offer(set) || found;
                        }
                }
                else
                {
                    auto const [one, two] = GEAR_PAIRS[at - std::size(GEAR_SLOTS)];
                    if ((locked & (1u << one)) == 0 || (locked & (1u << two)) == 0)
                    {
                        // The best few of each slot on their own, then all of those together.
                        auto few = [&](uint8 slot, uint8 other)
                        {
                            std::vector<std::pair<Worth, Item*>> rated;
                            for (Item* item : choices(slot))
                            {
                                Set set = best;
                                set[slot] = item;
                                set[other] = nullptr;
                                rated.emplace_back(CanWearTogether(player, set) ? wear(set) : Worth{ 100000.0, 0.0 }, item);
                            }
                            std::stable_sort(rated.begin(), rated.end(), [](auto const& a, auto const& b) { return a.first.wants != b.first.wants ? a.first.wants < b.first.wants : a.first.value > b.first.value; });
                            if (rated.size() > PAIR_BEST)
                                rated.resize(PAIR_BEST);
                            return rated;
                        };
                        auto const left = few(one, two), right = few(two, one);
                        for (auto const& [a, mine] : left)
                            for (auto const& [b, other] : right)
                            {
                                Set set = best;
                                set[one] = mine;
                                set[two] = other;
                                found = offer(set) || found;
                            }
                    }
                }
                idle = found ? 0 : idle + 1;
            }
        }
        uint32 const ammo = AmmoFor(loaded, wardrobe, best, shoots);
        Answer(player, "CSTM", req, "", { std::string("more,") + (idle < SEARCH_STEPS ? "1" : "0"), "at," + std::to_string(at), "idle," + std::to_string(idle), "value," + Num(value.value), "set," + WriteSet(worn, best, NeedsAmmo(best[EQUIPMENT_SLOT_RANGED]) && ammo != loaded ? ammo : 0) });
    }

    // ---- the pet that is out -------------------------------------------------------------------

    // Groups of CSTE past those of the enum Group.
    enum PetGroup : uint8 { PET_GROUP_OWNER = 9, PET_GROUP_HAPPINESS = 10 };

    // What gives a pet a share of its owner's stats. The core puts most of them on in the pet's own name.
    bool IsScaling(uint32 spell)
    {
        static std::set<uint32> const list =
        {
            SPELL_PET_SCALING_MASTER_03, SPELL_PET_SCALING_MASTER_06, SPELL_HUNTER_PET_SCALING_01, SPELL_HUNTER_PET_SCALING_02, SPELL_HUNTER_PET_SCALING_03, SPELL_HUNTER_PET_SCALING_04,
            SPELL_WARLOCK_PET_SCALING_01, SPELL_WARLOCK_PET_SCALING_02, SPELL_WARLOCK_PET_SCALING_03, SPELL_WARLOCK_PET_SCALING_04, SPELL_WARLOCK_PET_SCALING_05,
            SPELL_INFERNAL_SCALING_01, SPELL_INFERNAL_SCALING_02, SPELL_INFERNAL_SCALING_03, SPELL_INFERNAL_SCALING_04, SPELL_MAGE_PET_SCALING_01, SPELL_MAGE_PET_SCALING_02, SPELL_MAGE_PET_SCALING_03, SPELL_MAGE_PET_SCALING_04,
            SPELL_SHADOWFIEND_SCALING_01, SPELL_SHADOWFIEND_SCALING_02, SPELL_SHADOWFIEND_SCALING_03, SPELL_SHADOWFIEND_SCALING_04, SPELL_DK_PET_SCALING_01, SPELL_DK_PET_SCALING_02, SPELL_DK_PET_SCALING_03,
        };
        return list.count(spell) > 0;
    }

    // The words for a share of the owner's stats.
    char const* OwnerStat(Player* owner, std::string_view key)
    {
        bool const hunter = owner->getClass() == CLASS_HUNTER;
        if (key == "str") return "Your Strength";
        if (key == "agi") return "Your Agility";
        if (key == "sta") return "Your Stamina";
        if (key == "int") return "Your Intellect";
        if (key == "spi") return "Your Spirit";
        if (key == "armor") return "Your Armor";
        if (key.starts_with("res_")) return "Your Resistance";
        if (key == "ap" || key == "sp") return hunter ? "Your Ranged Attack Power" : owner->getPowerType() == POWER_MANA ? "Your Spell Power" : "Your Attack Power";
        if (key == "mhit" || key == "shit" || key == "expMh") return hunter ? "Your Ranged Hit" : owner->getPowerType() == POWER_MANA ? "Your Spell Hit" : "Your Melee Hit";
        return "Your Own Stats";
    }

    // The school a pet has the most spell power in, for the one row of it.
    uint8 PetSchool(Pet* pet)
    {
        uint8 best = SPELL_SCHOOL_HOLY;
        for (uint8 i = SPELL_SCHOOL_HOLY + 1; i < MAX_SPELL_SCHOOL; ++i)
            if (pet->SpellBaseDamageBonusDone(SpellSchoolMask(1 << i)) > pet->SpellBaseDamageBonusDone(SpellSchoolMask(1 << best)))
                best = i;
        return best;
    }

    void HandlePetStats(Player* player, std::string const& req)
    {
        std::vector<std::string> rows;
        Pet* pet = player->GetPet();
        if (!pet || !pet->IsInWorld() || pet->isBeingLoaded())
            return Answer(player, "CSTA", req, "", rows);
        auto add = [&rows](std::string const& key, std::initializer_list<double> values)
        {
            std::string row = key;
            for (double value : values)
                row += "," + Num(value);
            rows.push_back(row);
        };
        bool const hunted = pet->getPetType() == HUNTER_PET;
        rows.push_back("pet," + std::to_string(pet->GetCharmInfo() ? pet->GetCharmInfo()->GetPetNumber() : 0) + "," + std::to_string(hunted ? pet->GetPower(POWER_HAPPINESS) : 0) + "," + std::to_string(hunted ? pet->GetMaxPower(POWER_HAPPINESS) : 0) + "," + std::to_string(pet->GetEntry()));
        for (uint8 i = 0; i < MAX_STATS; ++i)
            add(STAT_KEY[i], { pet->GetStat(Stats(i)) });
        add("hp", { double(pet->GetMaxHealth()) });
        add("power", { double(pet->GetMaxPower(pet->getPowerType())) });
        add("powerType", { double(pet->getPowerType()) });
        add("ap", { pet->GetTotalAttackPowerValue(BASE_ATTACK) });
        add("mhDmg", { pet->GetFloatValue(UNIT_FIELD_MINDAMAGE), pet->GetFloatValue(UNIT_FIELD_MAXDAMAGE) });
        add("mhSpeed", { SwingSeconds(pet, BASE_ATTACK) });
        add("mhaste", { (1.0 / std::max(0.01f, pet->m_modAttackSpeedPct[BASE_ATTACK]) - 1.0) * 100.0 });
        add("mhit", { pet->m_modMeleeHitChance });
        double const crit = pet->GetTotalAuraModifier(SPELL_AURA_MOD_CRIT_PCT);
        add("mcrit", { 5.0 + pet->GetTotalAuraModifier(SPELL_AURA_MOD_WEAPON_CRIT_PERCENT) + crit }); // Unit::GetUnitCriticalChance
        double const expertise = pet->GetTotalAuraModifier(SPELL_AURA_MOD_EXPERTISE);
        add("expMh", { expertise });
        uint8 const school = PetSchool(pet);
        add("sp", { double(pet->SpellBaseDamageBonusDone(SpellSchoolMask(1 << school))) });
        add("shit", { pet->m_modSpellHitChance });
        add("scrit", { double(pet->m_baseSpellCritChance + pet->GetTotalAuraModifierByMiscMask(SPELL_AURA_MOD_SPELL_CRIT_CHANCE_SCHOOL, 1 << school)) }); // Unit::SpellDoneCritChance
        add("dodge", { pet->GetUnitDodgeChance() });
        add("parry", { pet->GetUnitParryChance() });
        add("armor", { double(pet->GetArmor()) });
        for (uint8 i = SPELL_SCHOOL_HOLY; i < MAX_SPELL_SCHOOL; ++i)
            add(std::string("res_") + SCHOOL_KEY[i], { double(pet->GetResistance(SpellSchools(i))) });
        add("run", { pet->GetSpeed(MOVE_RUN), pet->GetSpeed(MOVE_RUN) / 7.0 * 100.0 });
        for (AuraStat const& stat : PureStats())
            if (float const total = PureTotal(pet, stat); std::fabs(total) >= 0.005f)
                add(stat.key, { total });

        // The raid boss of ReadTarget, by the pet's level.
        Target boss;
        ReadTarget(player, { "R" }, 0, boss);
        int32 const diff = -15; // a boss is 3 levels up, 5 points of skill each
        add("cap_mhit", { pet->m_modMeleeHitChance, boss.missMelee + SkillMiss(diff, false) });
        add("cap_expMh", { expertise, (boss.dodge - diff * 0.04f) * 4.0f });
        add("cap_shit", { pet->m_modSpellHitChance, SpellBaseMiss(3, sWorld->getRate(RATE_MISS_CHANCE_MULTIPLIER_TARGET_CREATURE)) });
        Answer(player, "CSTA", req, "", rows);
    }

    void HandlePetSources(Player* player, std::string const& req, std::vector<std::string_view> const& args)
    {
        Pet* pet = player->GetPet();
        if (args.size() < 3 || !pet || !pet->IsInWorld() || pet->isBeingLoaded())
            return SendError(player, req, "none");
        std::string const asked(args[2]);
        std::string const key = asked == "sp" || asked == "scrit" ? asked + "_" + SCHOOL_KEY[PetSchool(pet)] : asked;
        struct Source
        {
            uint32 group = GROUP_BUFFS;
            uint32 spell = 0;
            char how = 'f';
            std::string text;
            auto operator<=>(Source const&) const = default;
        };
        std::map<Source, double> amounts;
        for (std::vector<AuraStat> const* list : { &PureStats(), &PartStats() })
            for (AuraStat const& stat : *list)
                if (key == stat.key)
                    for (AuraEffect const* effect : pet->GetAuraEffectsByType(stat.type))
                    {
                        if (!Counts(stat, effect) || !effect->GetAmount())
                            continue;
                        // What the core asks of a player only is not in a pet's total.
                        AuraType const type = effect->GetAuraType();
                        if (type == SPELL_AURA_MOD_SPELL_DAMAGE_OF_STAT_PERCENT || type == SPELL_AURA_MOD_SPELL_DAMAGE_OF_ATTACK_POWER || type == SPELL_AURA_MOD_SPELL_CRIT_CHANCE || type == SPELL_AURA_MOD_ATTACK_POWER_OF_STAT_PERCENT || (asked == "scrit" && type == SPELL_AURA_MOD_CRIT_PCT))
                            continue;
                        Aura const* aura = effect->GetBase();
                        Source source{ GROUP_BUFFS, effect->GetId(), stat.multiplies ? 'p' : 'f', "" };
                        AuraApplication const* applied = aura->GetApplicationOfTarget(pet->GetGUID());
                        if (IsScaling(effect->GetId()))
                        {
                            source.group = PET_GROUP_OWNER;
                            source.spell = 0;
                            source.text = OwnerStat(player, asked);
                        }
                        else if (GetTalentSpellPos(effect->GetId()) && effect->GetCasterGUID() == pet->GetGUID())
                            source.group = GROUP_TALENTS;
                        else if (aura->IsPassive() || aura->IsPermanent())
                            source.group = effect->GetCasterGUID() == pet->GetGUID() ? uint32(GROUP_BASE) : uint32(PET_GROUP_OWNER);
                        else if (applied && !applied->IsPositive())
                            source.group = GROUP_DEBUFFS;
                        amounts[source] += effect->GetAmount();
                    }
        if (asked == "mhDmg")
        {
            amounts[{ GROUP_BASE, 0, 'f', "Its level" }] = (pet->GetWeaponDamageRange(BASE_ATTACK, MINDAMAGE) + pet->GetWeaponDamageRange(BASE_ATTACK, MAXDAMAGE)) / 2.0;
            amounts[{ GROUP_BASE, 0, 'f', "Its attack power" }] = pet->GetTotalAttackPowerValue(BASE_ATTACK) / 14.0 * pet->GetAttackTime(BASE_ATTACK) / 1000.0;
            // Guardian::UpdateDamagePhysical
            if (pet->getPetType() == HUNTER_PET)
                if (HappinessState const mood = pet->GetHappinessState(); mood != CONTENT)
                    amounts[{ PET_GROUP_HAPPINESS, 0, 'p', mood == HAPPY ? "Happy" : "Unhappy" }] = mood == HAPPY ? 25.0 : -25.0;
        }
        std::vector<std::string> rows;
        for (auto const& [what, amount] : amounts)
            if (std::fabs(amount) >= 0.005)
                rows.push_back(std::to_string(what.spell) + "," + Num(amount) + "," + what.how + ",S,0,0," + std::to_string(what.group) + ",0,0," + (what.text.empty() ? "-" : Escape(what.text)));
        Answer(player, "CSTE", req, "", rows);
    }

    void HandleCharacterStats(Player* player, std::string_view command, std::string const& req, std::vector<std::string_view> const& args)
    {
        if (command == "CSTS")
            HandleStats(player, req);
        else if (command == "CSTH")
            HandleSources(player, req, args);
        else if (command == "CSTD")
            HandleTarget(player, req, args);
        else if (command == "CSTL")
            HandleList(player, req);
        else if (command == "CSTB")
            HandleAbility(player, req, args);
        else if (command == "CSTI")
            HandleGear(player, req);
        else if (command == "CSTG")
            HandleTried(player, req, args);
        else if (command == "CSTM")
            HandleBest(player, req, args);
        else if (command == "CSTO")
            HandleOptions(player, req, args);
        else if (command == "CSTA")
            HandlePetStats(player, req);
        else if (command == "CSTE")
            HandlePetSources(player, req, args);
        else if (command == "CSTP")
        {
            ServiceGoals::OnStatPinned(player);
            Answer(player, "CSTP", req, "", {});
        }
        else
            SendError(player, req, "unknown");
    }

    // Nobody sees the spells of items that are only tried on (Dressing::Quiet).
    class JournalTofuDressingServer : public ServerScript
    {
    public:
        JournalTofuDressingServer() : ServerScript("JournalTofuDressingServer", { SERVERHOOK_CAN_PACKET_SEND }) { }

        bool CanPacketSend(WorldSession* /*session*/, WorldPacket const& packet) override
        {
            if (!Dressing::Quiet())
                return true;
            uint16 const opcode = packet.GetOpcode();
            return opcode != SMSG_SPELL_START && opcode != SMSG_SPELL_GO && opcode != SMSG_PLAY_SPELL_VISUAL && opcode != SMSG_PLAY_SPELL_IMPACT;
        }
    };

    // The game's inspect window for a player the character can attack: the core answers nothing for one (WorldSession::HandleInspectOpcode, HandleInspectHonorStatsOpcode, HandleInspectArenaTeamsOpcode), so the same answers are given here. Everyone else is left to the core. The client asks only with the launcher's Wow.exe change (claude/cj/info.md).
    class InspectEnemies : public ServerScript
    {
    public:
        InspectEnemies() : ServerScript("JournalTofuInspectEnemies", { SERVERHOOK_CAN_PACKET_RECEIVE }) { }

        bool CanPacketReceive(WorldSession* session, WorldPacket const& packet) override
        {
            uint16 const opcode = packet.GetOpcode();
            if (opcode != CMSG_INSPECT && opcode != MSG_INSPECT_HONOR_STATS && opcode != MSG_INSPECT_ARENA_TEAMS)
                return true;
            Player* viewer = session ? session->GetPlayer() : nullptr;
            if (!viewer || !viewer->IsInWorld() || packet.size() < sizeof(uint64) || !GetConfig().enabled)
                return true;
            Player* other = ObjectAccessor::GetPlayer(*viewer, ObjectGuid(packet.read<uint64>(0)));
            if (!other || !viewer->IsWithinDistInMap(other, INSPECT_DISTANCE, false) || !viewer->CanSeeOrDetect(other) || !viewer->IsValidAttackTarget(other))
                return true;

            if (opcode == CMSG_INSPECT)
            {
                WorldPacket data(SMSG_INSPECT_TALENT, other->GetPackGUID().size() + 4 + 0x47);
                data << other->GetPackGUID();
                if (sWorld->getBoolConfig(CONFIG_TALENTS_INSPECTING) || viewer->CanBeGameMaster())
                    other->BuildPlayerTalentsInfoData(&data);
                else
                    data << uint32(0) << uint8(0) << uint8(0);
                other->BuildEnchantmentsInfoData(&data);
                session->SendPacket(&data);
            }
            else if (opcode == MSG_INSPECT_HONOR_STATS)
            {
                WorldPacket data(MSG_INSPECT_HONOR_STATS, 8 + 1 + 4 * 4);
                data << other->GetGUID();
                data << uint8(other->GetHonorPoints());
                data << uint32(other->GetUInt32Value(PLAYER_FIELD_KILLS));
                data << uint32(other->GetUInt32Value(PLAYER_FIELD_TODAY_CONTRIBUTION));
                data << uint32(other->GetUInt32Value(PLAYER_FIELD_YESTERDAY_CONTRIBUTION));
                data << uint32(other->GetUInt32Value(PLAYER_FIELD_LIFETIME_HONORABLE_KILLS));
                session->SendPacket(&data);
            }
            else
                for (uint8 i = 0; i < MAX_ARENA_SLOT; ++i)
                    if (uint32 const id = other->GetArenaTeamId(i))
                        if (ArenaTeam* team = sArenaTeamMgr->GetArenaTeamById(id))
                            team->Inspect(session, other->GetGUID());
            return false;
        }
    };
}

void AddJournalTofuStats()
{
    new InspectEnemies();
    new JournalTofuDressingServer();
    Journal::RegisterCommand("CST", HandleCharacterStats, 1.0f);
}

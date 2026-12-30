/*
 * mod-forever-journal, Tofu Worldview fork: the Group page's server side (addon side: TofuGroup.lua, claude/cj/character.md): who the members are, offline ones included, what each could bring to a raid by their talents, spells, and pet, and the role each is meant to play. A role is a label for organizing: nothing in the game reads it, and no bot plays by it.
 *
 *   GRPB:<req> -> GRPBR:<req>:<rows>, GRPBD rows, GRPBE: what can bring a buff or a debuff (SOURCES)
 *       <source>,<category>,<strength: 1 a lesser one, 2 the full one>,<slot>,<spell with its name and icon>,<class, 0 for a racial>,<talent tree 1 to 3, 0 for none>,<ranks of the talent, 0 for none>
 *   GRPS:<req> -> GRPSR:<req>:<rows>:<may set anybody's role 0/1>, GRPSD rows, GRPSE: the asking player's group, or the player alone
 *       M,<guid>,<race>,<class>,<gender>,<level>,<online 0/1>,<points in each of the three trees>,<role by itself>,<role set by hand, 0 for none>,<name>
 *       B,<guid>,<source * 10 + ranks learned>,...      only of members online, and only of those that bring something
 *   GRPC:<req>:<guid>:<role, 0 to follow the talents again> -> GRPCR:<req>:<rows>, GRPCE; roles: 1 tank, 2 healer, 3 damage. The leader and the assistants set anybody's, everybody their own.
 *   GRPN:0:role, unasked, to every member with the addon when a role changed.
 *
 * The role by itself is an altbot's own role (mod-tofubots-adjustments), else the talents'. A role set by hand lasts until the member leaves the group; it is kept in acore_characters.mod_forever_journal_tofu_group_role.
 *
 * Released under the MIT License.
 */

#include "DBCStores.h"
#include "DatabaseEnv.h"
#include "Group.h"
#include "GroupScript.h"
#include "Journal.h"
#include "JournalTofu.h"
#include "Log.h"
#include "ObjectAccessor.h"
#include "ObjectMgr.h"
#include "PetDefines.h"
#include "Player.h"
#include "QueryResult.h"
#include "SpellMgr.h"
#include "StringFormat.h"
#include "WorldScript.h"
#include "WorldSession.h"
#include <algorithm>
#include <array>
#include <memory>
#include <mutex>
#include <unordered_map>
#include <vector>

#if __has_include("BotRoles.h") && __has_include("BotToggles.h") && __has_include("TofuOffRoles.h")
#include "BotRoles.h"
#include "BotToggles.h"
#define TOFU_GROUP_HAS_BOT_ROLES 1
#endif

namespace
{
    using namespace Journal;

    // ---- what brings what ------------------------------------------------------------------------

    enum class Kind : uint8
    {
        Spell,  // the character knows `spell`, the first rank
        Talent, // it has at least one point in the talent whose first rank is `spell`
        Pet,    // its hunter pet is of the family `value`; `spell` is that family's ability
        Level   // it is at least level `value`: a rogue's poisons are bought, not learned
    };

    // What one character can keep up only one of at a time. 0: no such limit.
    enum Slot : uint8
    {
        FREE,
        BLESSING,
        AIR_TOTEM,
        EARTH_TOTEM,
        FIRE_TOTEM,
        WATER_TOTEM,
        SHOUT,
        CURSE,
        DEMON,
        JUDGEMENT
    };

    struct Source
    {
        uint8 category; // TofuGroup.lua names them: CATEGORIES
        uint8 strength;
        Slot slot;
        Kind kind;
        uint8 cls;
        uint32 spell;
        uint32 value = 0;
    };

    constexpr uint8 WAR = CLASS_WARRIOR, PAL = CLASS_PALADIN, HUN = CLASS_HUNTER, ROG = CLASS_ROGUE, PRI = CLASS_PRIEST, DEK = CLASS_DEATH_KNIGHT, SHA = CLASS_SHAMAN, MAG = CLASS_MAGE, WLK = CLASS_WARLOCK, DRU = CLASS_DRUID;
    constexpr uint32 FAMILY_WORM = 42, FAMILY_RHINO = 43, FAMILY_WASP = 44, FAMILY_CORE_HOUND = 45;

    // The categories of wowtbc.gg's raid composition planner, and hit (Heroic Presence). The IDs are checked against the DBC files at every start (OnStartup).
    constexpr Source SOURCES[] = {
        // 1 strength and agility
        { 1, 2, EARTH_TOTEM, Kind::Talent, SHA, 16259 },  // Enhancing Totems
        { 1, 1, EARTH_TOTEM, Kind::Spell, SHA, 8075 },    // Strength of Earth Totem
        { 1, 1, FREE, Kind::Spell, DEK, 57330 },          // Horn of Winter
        // 2 attack power
        { 2, 2, BLESSING, Kind::Talent, PAL, 20042 },     // Improved Blessing of Might
        { 2, 2, SHOUT, Kind::Talent, WAR, 12318 },        // Commanding Presence
        { 2, 1, BLESSING, Kind::Spell, PAL, 19740 },      // Blessing of Might
        { 2, 1, SHOUT, Kind::Spell, WAR, 6673 },          // Battle Shout
        // 3 attack power, percent
        { 3, 2, FREE, Kind::Talent, DEK, 53137 },         // Abomination's Might
        { 3, 2, FREE, Kind::Talent, HUN, 19506 },         // Trueshot Aura
        { 3, 2, FREE, Kind::Talent, SHA, 30802 },         // Unleashed Rage
        // 4 melee and ranged crit
        { 4, 2, FREE, Kind::Talent, DRU, 17007 },         // Leader of the Pack
        { 4, 2, FREE, Kind::Talent, WAR, 29801 },         // Rampage
        // 5 melee haste
        { 5, 2, FREE, Kind::Talent, DEK, 55610 },         // Improved Icy Talons
        { 5, 2, AIR_TOTEM, Kind::Talent, SHA, 29192 },    // Improved Windfury Totem
        { 5, 1, AIR_TOTEM, Kind::Spell, SHA, 8512 },      // Windfury Totem
        // 6 spell power
        { 6, 2, FREE, Kind::Talent, WLK, 47236 },         // Demonic Pact
        { 6, 2, FIRE_TOTEM, Kind::Talent, SHA, 30706 },   // Totem of Wrath
        { 6, 1, FIRE_TOTEM, Kind::Spell, SHA, 8227 },     // Flametongue Totem
        // 7 spell crit
        { 7, 2, FREE, Kind::Talent, SHA, 51466 },         // Elemental Oath
        { 7, 2, FREE, Kind::Talent, DRU, 24858 },         // Moonkin Form
        // 8 spell haste
        { 8, 2, AIR_TOTEM, Kind::Spell, SHA, 3738 },      // Wrath of Air Totem
        // 9 haste
        { 9, 2, FREE, Kind::Talent, DRU, 48384 },         // Improved Moonkin Form
        { 9, 2, FREE, Kind::Talent, PAL, 53379 },         // Swift Retribution
        // 10 damage
        { 10, 2, FREE, Kind::Talent, MAG, 31579 },        // Arcane Empowerment
        { 10, 2, FREE, Kind::Talent, HUN, 34455 },        // Ferocious Inspiration
        { 10, 2, FREE, Kind::Talent, PAL, 31869 },        // Sanctified Retribution
        // 11 hit
        { 11, 2, FREE, Kind::Spell, 0, 6562 },            // Heroic Presence
        { 11, 2, FREE, Kind::Spell, 0, 28878 },           // Heroic Presence, the casters' one
        // 12 Bloodlust and Heroism
        { 12, 2, FREE, Kind::Spell, SHA, 2825 },          // Bloodlust
        { 12, 2, FREE, Kind::Spell, SHA, 32182 },         // Heroism
        // 13 all stats, percent
        { 13, 2, BLESSING, Kind::Spell, PAL, 20217 },     // Blessing of Kings
        // 14 all stats
        { 14, 2, FREE, Kind::Talent, DRU, 17050 },        // Improved Mark of the Wild
        { 14, 1, FREE, Kind::Spell, DRU, 1126 },          // Mark of the Wild
        // 15 stamina
        { 15, 2, FREE, Kind::Talent, PRI, 14749 },        // Improved Power Word: Fortitude
        { 15, 1, FREE, Kind::Spell, PRI, 1243 },          // Power Word: Fortitude
        // 16 health
        { 16, 2, SHOUT, Kind::Talent, WAR, 12318 },       // Commanding Presence
        { 16, 2, DEMON, Kind::Talent, WLK, 18694 },       // Improved Imp
        { 16, 1, SHOUT, Kind::Spell, WAR, 469 },          // Commanding Shout
        { 16, 1, DEMON, Kind::Spell, WLK, 688 },          // Summon Imp, for Blood Pact
        // 17 intellect
        { 17, 2, FREE, Kind::Spell, MAG, 1459 },          // Arcane Intellect
        { 17, 1, DEMON, Kind::Talent, WLK, 54037 },       // Improved Felhunter
        { 17, 1, DEMON, Kind::Spell, WLK, 691 },          // Summon Felhunter, for Fel Intelligence
        // 18 spirit
        { 18, 2, FREE, Kind::Spell, PRI, 14752 },         // Divine Spirit
        { 18, 1, DEMON, Kind::Talent, WLK, 54037 },       // Improved Felhunter
        { 18, 1, DEMON, Kind::Spell, WLK, 691 },          // Summon Felhunter
        // 19 mana every 5 seconds
        { 19, 2, BLESSING, Kind::Talent, PAL, 20244 },    // Improved Blessing of Wisdom
        { 19, 2, WATER_TOTEM, Kind::Talent, SHA, 16187 }, // Restorative Totems
        { 19, 1, BLESSING, Kind::Spell, PAL, 19742 },     // Blessing of Wisdom
        { 19, 1, WATER_TOTEM, Kind::Spell, SHA, 5675 },   // Mana Spring Totem
        // 20 Replenishment
        { 20, 2, FREE, Kind::Talent, HUN, 53290 },        // Hunting Party
        { 20, 2, FREE, Kind::Talent, MAG, 44557 },        // Enduring Winter
        { 20, 2, FREE, Kind::Talent, PAL, 31876 },        // Judgements of the Wise
        { 20, 2, FREE, Kind::Talent, PRI, 34914 },        // Vampiric Touch
        { 20, 2, FREE, Kind::Talent, WLK, 54117 },        // Improved Soul Leech
        // 21 armor
        { 21, 2, FREE, Kind::Talent, SHA, 16176 },        // Ancestral Healing
        { 21, 2, FREE, Kind::Talent, PRI, 14892 },        // Inspiration
        // 22 damage taken
        { 22, 2, BLESSING, Kind::Talent, PAL, 20911 },    // Blessing of Sanctuary
        { 22, 2, FREE, Kind::Talent, PRI, 57470 },        // Renewed Hope
        { 22, 2, FREE, Kind::Talent, WAR, 50720 },        // Vigilance
        // 23 healing received
        { 23, 2, FREE, Kind::Talent, PAL, 20138 },        // Improved Devotion Aura
        { 23, 2, FREE, Kind::Talent, DRU, 65139 },        // Tree of Life

        // 31 armor, the large debuff
        { 31, 2, FREE, Kind::Spell, WAR, 7386 },          // Sunder Armor
        { 31, 2, FREE, Kind::Spell, ROG, 8647 },          // Expose Armor
        { 31, 2, FREE, Kind::Pet, HUN, 55749, FAMILY_WORM }, // Acid Spit
        // 32 armor, the small one
        { 32, 2, FREE, Kind::Spell, DRU, 770 },           // Faerie Fire
        { 32, 2, CURSE, Kind::Spell, WLK, 702 },          // Curse of Weakness
        { 32, 2, FREE, Kind::Pet, HUN, 56626, FAMILY_WASP }, // Sting
        // 33 physical damage taken
        { 33, 2, FREE, Kind::Talent, WAR, 29836 },        // Blood Frenzy
        { 33, 2, FREE, Kind::Talent, ROG, 51682 },        // Savage Combat
        // 34 bleed damage taken
        { 34, 2, FREE, Kind::Talent, DRU, 33917 },        // Mangle
        { 34, 2, FREE, Kind::Talent, WAR, 46854 },        // Trauma
        { 34, 2, FREE, Kind::Pet, HUN, 57386, FAMILY_RHINO }, // Stampede
        // 35 crit taken
        { 35, 2, FREE, Kind::Talent, PAL, 20335 },        // Heart of the Crusader
        { 35, 2, FREE, Kind::Talent, ROG, 31226 },        // Master Poisoner
        { 35, 2, FIRE_TOTEM, Kind::Talent, SHA, 30706 },  // Totem of Wrath
        // 36 spell damage taken
        { 36, 2, FREE, Kind::Talent, DRU, 48506 },        // Earth and Moon
        { 36, 2, FREE, Kind::Talent, DEK, 51099 },        // Ebon Plaguebringer
        { 36, 2, CURSE, Kind::Spell, WLK, 1490 },         // Curse of the Elements
        // 37 spell crit taken
        { 37, 2, FREE, Kind::Talent, WLK, 17793 },        // Improved Shadow Bolt
        { 37, 2, FREE, Kind::Talent, MAG, 11095 },        // Improved Scorch
        { 37, 2, FREE, Kind::Talent, MAG, 11180 },        // Winter's Chill
        // 38 spell hit taken
        { 38, 2, FREE, Kind::Talent, DRU, 33600 },        // Improved Faerie Fire
        { 38, 2, FREE, Kind::Talent, PRI, 33191 },        // Misery
        // 39 attack power
        { 39, 2, FREE, Kind::Talent, WAR, 12324 },        // Improved Demoralizing Shout
        { 39, 2, FREE, Kind::Talent, DRU, 16858 },        // Feral Aggression
        { 39, 2, FREE, Kind::Talent, PAL, 9452 },         // Vindication
        { 39, 2, CURSE, Kind::Talent, WLK, 18179 },       // Improved Curse of Weakness
        { 39, 1, CURSE, Kind::Spell, WLK, 702 },          // Curse of Weakness
        { 39, 1, FREE, Kind::Spell, WAR, 1160 },          // Demoralizing Shout
        { 39, 1, FREE, Kind::Spell, DRU, 99 },            // Demoralizing Roar
        // 40 attack speed
        { 40, 2, FREE, Kind::Talent, DEK, 49175 },        // Improved Icy Touch
        { 40, 2, FREE, Kind::Talent, DRU, 48483 },        // Infected Wounds
        { 40, 2, FREE, Kind::Talent, WAR, 12287 },        // Improved Thunder Clap
        { 40, 2, FREE, Kind::Talent, PAL, 53695 },        // Judgements of the Just
        { 40, 1, FREE, Kind::Spell, DEK, 45477 },         // Icy Touch
        { 40, 1, FREE, Kind::Spell, WAR, 6343 },          // Thunder Clap
        // 41 hit
        { 41, 2, FREE, Kind::Talent, DRU, 5570 },         // Insect Swarm
        { 41, 2, FREE, Kind::Spell, HUN, 3043 },          // Scorpid Sting
        // 42 casting speed
        { 42, 2, CURSE, Kind::Spell, WLK, 1714 },         // Curse of Tongues
        { 42, 2, FREE, Kind::Level, ROG, 5761, 24 },      // Mind-numbing Poison
        { 42, 2, FREE, Kind::Talent, MAG, 31589 },        // Slow
        { 42, 2, FREE, Kind::Pet, HUN, 58604, FAMILY_CORE_HOUND }, // Lava Breath
        // 43 healing received
        { 43, 2, FREE, Kind::Talent, HUN, 19434 },        // Aimed Shot
        { 43, 2, FREE, Kind::Talent, WAR, 12294 },        // Mortal Strike
        { 43, 2, FREE, Kind::Level, ROG, 13218, 32 },     // Wound Poison
        // 44 health for attackers
        { 44, 2, JUDGEMENT, Kind::Spell, PAL, 20271 },    // Judgement of Light
        { 44, 2, FREE, Kind::Talent, DRU, 34297 },        // Improved Leader of the Pack
        // 45 mana for attackers
        { 45, 2, JUDGEMENT, Kind::Spell, PAL, 53408 },    // Judgement of Wisdom
    };

    TalentEntry const* TalentOf(uint32 spell)
    {
        TalentSpellPos const* pos = GetTalentSpellPos(spell);
        return pos ? sTalentStore.LookupEntry(pos->talent_id) : nullptr;
    }

    uint32 RanksOf(TalentEntry const& talent)
    {
        return uint32(std::count_if(talent.RankID.begin(), talent.RankID.end(), [](uint32 spell) { return spell != 0; }));
    }

    // The family of the pet a hunter has with him, also while it is away (mounted, dismissed, dead); 0 without one.
    uint32 PetFamily(Player* player)
    {
        PetStable const* stable = player->IsClass(CLASS_HUNTER) ? player->GetPetStable() : nullptr;
        CreatureTemplate const* pet = stable && stable->CurrentPet ? sObjectMgr->GetCreatureTemplate(stable->CurrentPet->CreatureId) : nullptr;
        return pet ? pet->family : 0;
    }

    // What a character has of a source: 0 nothing, else the ranks of the talent, or 1.
    uint32 Has(Player* player, Source const& source, uint32 petFamily)
    {
        if (source.cls && player->getClass() != source.cls)
            return 0;
        switch (source.kind)
        {
            case Kind::Spell:
                return player->HasSpell(source.spell) ? 1 : 0;
            case Kind::Pet:
                return petFamily == source.value ? 1 : 0;
            case Kind::Level:
                return player->GetLevel() >= source.value ? 1 : 0;
            case Kind::Talent:
                if (TalentEntry const* talent = TalentOf(source.spell))
                    for (uint32 rank = MAX_TALENT_RANK; rank > 0; --rank)
                        if (talent->RankID[rank - 1] && player->HasTalent(talent->RankID[rank - 1], player->GetActiveSpec()))
                            return rank;
                return 0;
        }
        return 0;
    }

    // ---- roles -----------------------------------------------------------------------------------

    enum GroupRole : uint8
    {
        ROLE_NONE,
        ROLE_TANK,
        ROLE_HEALER,
        ROLE_DAMAGE
    };

    constexpr uint32 THICK_HIDE = 16931; // all its ranks: what tells a bear from a cat, as for bots
    constexpr uint32 CAT_FORM_LEVEL = 20;

    // The role of a talent tree (0 to 2) by the same rules as mod-tofubots-adjustments' Roles::FromTalents, for a character that isn't in the world.
    GroupRole RoleOfTree(uint8 cls, uint32 tree, bool thickHide, uint32 level)
    {
        switch (cls)
        {
            case CLASS_WARRIOR: return tree == 2 ? ROLE_TANK : ROLE_DAMAGE;
            case CLASS_PALADIN: return tree == 0 ? ROLE_HEALER : tree == 1 ? ROLE_TANK : ROLE_DAMAGE;
            case CLASS_PRIEST: return tree == 2 ? ROLE_DAMAGE : ROLE_HEALER;
            case CLASS_DEATH_KNIGHT: return tree == 0 ? ROLE_TANK : ROLE_DAMAGE;
            case CLASS_SHAMAN: return tree == 2 ? ROLE_HEALER : ROLE_DAMAGE;
            case CLASS_DRUID: return tree == 0 ? ROLE_DAMAGE : tree == 2 ? ROLE_HEALER : thickHide || level < CAT_FORM_LEVEL ? ROLE_TANK : ROLE_DAMAGE;
            default: return ROLE_DAMAGE;
        }
    }

    // The tree with the most points, the first of equals; without points the one the bots' setup takes.
    uint32 TreeOf(uint8 cls, std::array<uint32, 3> const& points)
    {
        if (points[0] + points[1] + points[2] == 0)
            return cls == CLASS_PALADIN || cls == CLASS_MAGE ? 2 : cls == CLASS_PRIEST || cls == CLASS_WARLOCK ? 1 : 0;
        return uint32(std::max_element(points.begin(), points.end()) - points.begin());
    }

#ifdef TOFU_GROUP_HAS_BOT_ROLES
    GroupRole FromBotRole(TofuBots::Roles::Role role)
    {
        using TofuBots::Roles::Role;
        return role == Role::Auto ? ROLE_NONE : role == Role::Tank ? ROLE_TANK : role == Role::Healer ? ROLE_HEALER : ROLE_DAMAGE;
    }
#endif

    std::mutex sRolesLock;
    std::unordered_map<uint32, uint8> sRoles; // by character: the role set by hand; group hooks run on map threads too

    uint8 SetRoleOf(uint32 guid)
    {
        std::lock_guard<std::mutex> guard(sRolesLock);
        auto const itr = sRoles.find(guid);
        return itr != sRoles.end() ? itr->second : uint8(ROLE_NONE);
    }

    void StoreRole(uint32 guid, uint8 role)
    {
        {
            std::lock_guard<std::mutex> guard(sRolesLock);
            if (role == ROLE_NONE)
            {
                if (!sRoles.erase(guid))
                    return;
            }
            else
                sRoles[guid] = role;
        }
        if (role == ROLE_NONE)
            CharacterDatabase.Execute("DELETE FROM `mod_forever_journal_tofu_group_role` WHERE `guid` = {}", guid);
        else
            CharacterDatabase.Execute("REPLACE INTO `mod_forever_journal_tofu_group_role` (`guid`, `role`) VALUES ({}, {})", guid, role);
    }

    // A battleground's or battlefield's raid is no group anybody organizes, and its end must not clear the roles of the group a player came from.
    bool IsMadeByServer(Group const* group) { return group->isBGGroup() || group->isBFGroup(); }

    bool MaySetAny(Player* player, Group const* group)
    {
        return group && !IsMadeByServer(group) && (group->IsLeader(player->GetGUID()) || group->IsAssistant(player->GetGUID()));
    }

    // ---- the members -----------------------------------------------------------------------------

    struct Member
    {
        uint32 guid = 0;
        std::string name;
        uint32 race = 0;
        uint8 cls = 0;
        uint32 gender = 0;
        uint32 level = 0;
        bool online = false;
        bool known = false; // read from memory or from the database
        std::array<uint32, 3> points = {};
        GroupRole role = ROLE_DAMAGE;
        std::string brings;
        // Of one offline only.
        uint32 specMask = 1;
        bool thickHide = false;
    };

    void ReadOnline(Member& m, Player* player)
    {
        m.online = m.known = true;
        m.race = player->getRace();
        m.cls = player->getClass();
        m.gender = player->getGender();
        m.level = player->GetLevel();
        uint8 points[3] = { 0, 0, 0 };
        player->GetTalentTreePoints(points);
        m.points = { points[0], points[1], points[2] };
#ifdef TOFU_GROUP_HAS_BOT_ROLES
        m.role = FromBotRole(TofuBots::Roles::Of(player));
#else
        m.role = RoleOfTree(m.cls, TreeOf(m.cls, m.points), player->HasTalent(THICK_HIDE, player->GetActiveSpec()), m.level);
#endif
        uint32 const family = PetFamily(player);
        for (std::size_t i = 0; i < std::size(SOURCES); ++i)
            if (uint32 const ranks = Has(player, SOURCES[i], family))
                m.brings += "," + std::to_string((i + 1) * 10 + ranks);
    }

    void AnswerMembers(Player* viewer, std::string const& req, std::vector<Member>& members)
    {
        std::vector<std::string> rows;
        for (Member& m : members)
        {
            if (!m.known)
                continue;
            if (!m.online)
            {
                m.role = RoleOfTree(m.cls, TreeOf(m.cls, m.points), m.thickHide, m.level);
#ifdef TOFU_GROUP_HAS_BOT_ROLES
                if (auto const role = TofuBots::Roles::Named(TofuBots::Toggles::GetValue(m.guid, "role")))
                    if (GroupRole const own = FromBotRole(*role))
                        m.role = own;
#endif
            }
            rows.push_back(Acore::StringFormat("M,{},{},{},{},{},{},{},{},{},{},{},{}", m.guid, m.race, m.cls, m.gender, m.level, m.online ? 1 : 0, m.points[0], m.points[1], m.points[2], uint32(m.role), uint32(SetRoleOf(m.guid)), Escape(m.name, 40)));
            if (!m.brings.empty())
                rows.push_back("B," + std::to_string(m.guid) + m.brings);
        }
        Send(viewer, Acore::StringFormat("GRPSR:{}:{}:{}", req, rows.size(), MaySetAny(viewer, viewer->GetGroup()) ? 1 : 0));
        SendRows(viewer, "GRPSD:" + req, rows);
        Send(viewer, "GRPSE:" + req);
    }

    void HandleMembers(Player* player, std::string const& req)
    {
        auto members = std::make_shared<std::vector<Member>>();
        auto add = [&members](ObjectGuid guid, std::string const& name)
        {
            Member& m = members->emplace_back();
            m.guid = guid.GetCounter();
            m.name = name;
            if (Player* here = ObjectAccessor::FindConnectedPlayer(guid))
                ReadOnline(m, here);
        };
        if (Group const* group = player->GetGroup())
            for (Group::MemberSlot const& slot : group->GetMemberSlots())
                add(slot.guid, slot.name);
        else
            add(player->GetGUID(), player->GetName());

        std::string away;
        for (Member const& m : *members)
            if (!m.known)
                away += (away.empty() ? "" : ",") + std::to_string(m.guid);
        if (away.empty())
        {
            AnswerMembers(player, req, *members);
            return;
        }

        WorldSession* session = player->GetSession();
        ObjectGuid const asked = player->GetGUID();
        auto current = [session, asked]() -> Player*
        {
            Player* viewer = session->GetPlayer();
            return viewer && viewer->GetGUID() == asked && viewer->IsInWorld() ? viewer : nullptr;
        };
        auto find = [members](uint32 guid) -> Member*
        {
            auto const itr = std::find_if(members->begin(), members->end(), [guid](Member const& m) { return m.guid == guid && !m.online; });
            return itr != members->end() ? &*itr : nullptr;
        };
        session->GetQueryProcessor().AddCallback(CharacterDatabase.AsyncQuery(Acore::StringFormat("SELECT CAST(`guid` AS UNSIGNED), CAST(`race` AS UNSIGNED), CAST(`class` AS UNSIGNED), CAST(`gender` AS UNSIGNED), CAST(`level` AS UNSIGNED), CAST(`activeTalentGroup` AS UNSIGNED) FROM `characters` WHERE `guid` IN ({})", away))
            .WithChainingCallback([current, find, away](QueryCallback& next, QueryResult result)
            {
                if (!current())
                    return;
                if (result)
                    do
                    {
                        Field* f = result->Fetch();
                        Member* m = find(uint32(f[0].Get<uint64>()));
                        if (!m)
                            continue;
                        m->known = true;
                        m->race = uint32(f[1].Get<uint64>());
                        m->cls = uint8(f[2].Get<uint64>());
                        m->gender = uint32(f[3].Get<uint64>());
                        m->level = uint32(f[4].Get<uint64>());
                        m->specMask = 1u << uint32(f[5].Get<uint64>());
                    } while (result->NextRow());
                next.SetNextQuery(CharacterDatabase.AsyncQuery(Acore::StringFormat("SELECT CAST(`guid` AS UNSIGNED), CAST(`spell` AS UNSIGNED), CAST(`specMask` AS UNSIGNED) FROM `character_talent` WHERE `guid` IN ({})", away)));
            })
            .WithCallback([members, current, find, req](QueryResult result)
            {
                Player* viewer = current();
                if (!viewer)
                    return;
                if (result)
                    do
                    {
                        Field* f = result->Fetch();
                        Member* m = find(uint32(f[0].Get<uint64>()));
                        uint32 const spell = uint32(f[1].Get<uint64>());
                        if (!m || !(uint32(f[2].Get<uint64>()) & m->specMask))
                            continue;
                        TalentSpellPos const* pos = GetTalentSpellPos(spell);
                        TalentEntry const* talent = pos ? sTalentStore.LookupEntry(pos->talent_id) : nullptr;
                        TalentTabEntry const* tab = talent ? sTalentTabStore.LookupEntry(talent->TalentTab) : nullptr;
                        if (tab && tab->tabpage < 3)
                            m->points[tab->tabpage] += pos->rank + 1;
                        if (spell == THICK_HIDE)
                            m->thickHide = true;
                    } while (result->NextRow());
                AnswerMembers(viewer, req, *members);
            }));
    }

    void HandleSources(Player* player, std::string const& req)
    {
        std::vector<std::string> rows;
        for (std::size_t i = 0; i < std::size(SOURCES); ++i)
        {
            Source const& s = SOURCES[i];
            uint32 tree = 0, ranks = 0;
            if (s.kind == Kind::Talent)
                if (TalentEntry const* talent = TalentOf(s.spell))
                {
                    ranks = RanksOf(*talent);
                    if (TalentTabEntry const* tab = sTalentTabStore.LookupEntry(talent->TalentTab))
                        tree = tab->tabpage + 1;
                }
            rows.push_back(Acore::StringFormat("{},{},{},{},{},{},{},{}", i + 1, uint32(s.category), uint32(s.strength), uint32(s.slot), s.spell, uint32(s.cls), tree, ranks));
        }
        Send(player, "GRPBR:" + req + ":" + std::to_string(rows.size()));
        SendRows(player, "GRPBD:" + req, rows);
        Send(player, "GRPBE:" + req);
    }

    void HandleChange(Player* player, std::string const& req, std::vector<std::string_view> const& args)
    {
        uint32 guid = 0, role = 0;
        if (args.size() < 4 || !ParseUInt(args[2], guid) || !ParseUInt(args[3], role) || role > ROLE_DAMAGE)
        {
            SendError(player, req, "bad request");
            return;
        }
        Group const* group = player->GetGroup();
        ObjectGuid const target = ObjectGuid::Create<HighGuid::Player>(guid);
        if (!group || IsMadeByServer(group) || !group->IsMember(target))
        {
            SendError(player, req, "not in your group");
            return;
        }
        if (target != player->GetGUID() && !MaySetAny(player, group))
        {
            SendError(player, req, "not allowed");
            return;
        }
        StoreRole(guid, uint8(role));
        Send(player, "GRPCR:" + req + ":0");
        Send(player, "GRPCE:" + req);
        for (Group::MemberSlot const& slot : group->GetMemberSlots())
            if (Player* member = ObjectAccessor::FindConnectedPlayer(slot.guid))
                if (AddonFeatures(member))
                    Send(member, "GRPN:0:role");
    }

    void HandleGroup(Player* player, std::string_view command, std::string const& req, std::vector<std::string_view> const& args)
    {
        if (command == "GRPS")
            HandleMembers(player, req);
        else if (command == "GRPB")
            HandleSources(player, req);
        else if (command == "GRPC")
            HandleChange(player, req, args);
        else
            SendError(player, req, "bad request");
    }

    class JournalTofuGroupRoles : public GroupScript
    {
    public:
        JournalTofuGroupRoles() : GroupScript("JournalTofuGroupRoles", { GROUPHOOK_ON_REMOVE_MEMBER, GROUPHOOK_ON_DISBAND }) { }

        void OnRemoveMember(Group* group, ObjectGuid guid, RemoveMethod /*method*/, ObjectGuid /*kicker*/, char const* /*reason*/) override
        {
            if (group && !IsMadeByServer(group))
                StoreRole(guid.GetCounter(), ROLE_NONE);
        }

        void OnDisband(Group* group) override
        {
            if (group && !IsMadeByServer(group))
                for (Group::MemberSlot const& slot : group->GetMemberSlots())
                    StoreRole(slot.guid.GetCounter(), ROLE_NONE);
        }
    };

    class JournalTofuGroupWorld : public WorldScript
    {
    public:
        JournalTofuGroupWorld() : WorldScript("JournalTofuGroupWorld", { WORLDHOOK_ON_STARTUP }) { }

        void OnStartup() override
        {
            for (Source const& s : SOURCES)
                if (!sSpellMgr->GetSpellInfo(s.spell) || (s.kind == Kind::Talent && !TalentOf(s.spell)))
                    LOG_ERROR("module", "mod-forever-journal: the Group page's spell {} (category {}) is missing or not the talent expected", s.spell, uint32(s.category));

            // Whoever left a group while the server was down.
            CharacterDatabase.DirectExecute("DELETE r FROM `mod_forever_journal_tofu_group_role` r LEFT JOIN `group_member` m ON m.`memberGuid` = r.`guid` WHERE m.`memberGuid` IS NULL");
            QueryResult result = CharacterDatabase.Query("SELECT CAST(`guid` AS UNSIGNED), CAST(`role` AS UNSIGNED) FROM `mod_forever_journal_tofu_group_role`");
            if (!result)
                return;
            std::lock_guard<std::mutex> guard(sRolesLock);
            do
            {
                Field* f = result->Fetch();
                sRoles[uint32(f[0].Get<uint64>())] = uint8(f[1].Get<uint64>());
            } while (result->NextRow());
        }
    };
}

void AddJournalTofuGroup()
{
    Journal::RegisterCommand("GRP", HandleGroup, 1.0f);
    new JournalTofuGroupRoles();
    new JournalTofuGroupWorld();
}

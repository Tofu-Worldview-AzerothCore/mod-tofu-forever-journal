/*
 * mod-forever-journal, Tofu Worldview fork: what vendors sell, and where they stand (JournalTofuVendorGoods.h). Not a tab. Addon side: CoreVendorGoods.lua, for every page that lists goods.
 *
 *   VND:<req>:<kind>:<id>[.<id>...]  -> VNDR:<req>:<rows>, VNDD rows, VNDE
 *       kind T: what costs one of these items (a badge, an emblem); F: what asks for a standing with one of these factions; E: what the vendors of one of these game events sell, while it runs
 *       G,<item>,<asked id>,<quality>,<class>,<subclass>,<inventory type>,<item level>,<level>,<classes>,<races>,<side 0 both, 1 Alliance, 2 Horde>,<stage>,<price "item*count/...", or ->,<honor>,<arena points>,<copper>,<faction>,<standing>,<vendors "n/n/n">,<races that need no standing>,<name>,<the stage it is gone at, 0 for never>,<the profession of the recipe it teaches, or 0>,<that recipe's spell>
 *       V,<n>,<vendor>,<stage>,<side>,<zone>,<name>,<title>,<the stage it is gone at, 0 for never>,<the standings its list asks for all at once "faction*rank/...", or ->,<state>,<can talk 0/1>,<reason>       one row for vendors of one zone with the same name, title, and state, before the goods that name it
 *   VNDM:<req>:<kind>:<id>:<vendor>[:<zone name>]  -> VNDMR:<req>:<ok|none>:<where>:<zone>:<x>:<y>, VNDME: flags the vendor on the world map; x and y in tenths of a percent of the zone's map, the zone 0 inside an instance or without a map
 *
 * The core's vendor lists are read, so the database decides, not this file. Listed: every seller, of both factions, each with its side, whether the character can talk to it, and its state (Vendors::Why): there now, absent (an event, or who holds something), gone (a progression stage or an arena season that is over), or never placed. Only a seller that is there or can be again brings goods into the list; the others are named with the goods that are listed anyway. A spawn or an item of a stage still to come has its stage. A vendor that a fight or a script calls is listed where that is (JournalTofuSummonedHomes.h, SCRIPT_PLACED). An item that costs several of the asked ones stands under each.
 * A standing is the item's own, the one a condition on the vendor's row asks for, or the one a condition on the dialogue option that opens the list asks for (NeedsOf). Kind F also lists what Glowcaps and Apexis pieces buy and the cities' tabards at the Argent Tournament, with the standing 0 when none is asked for.
 *
 * Released under the MIT License.
 */

#include "JournalTofuVendorGoods.h"

#include "AreaDefines.h"
#include "ArenaSeasonMgr.h"
#include "Battlefield.h"
#include "BattlefieldMgr.h"
#include "ConditionMgr.h"
#include "Config.h"
#include "Creature.h"
#include "DBCStores.h"
#include "DatabaseEnv.h"
#include "GameEventMgr.h"
#include "GameObject.h"
#include "GameObjectData.h"
#include "Journal.h"
#include "JournalShared.h"
#include "JournalSources.h"
#include "JournalTofu.h"
#include "JournalTofuPvpSpend.h"
#include "JournalTofuProfessions.h"
#include "JournalTofuSpawnEras.h"
#include "JournalTofuSummonedHomes.h"
#include "MapMgr.h"
#include "ObjectMgr.h"
#include "Player.h"
#include "SpellInfo.h"
#include "SpellMgr.h"
#include <algorithm>
#include <bit>
#include <cmath>
#include <limits>
#include <map>
#include <set>
#include <tuple>
#include <unordered_map>
#include <utility>

namespace
{
    using namespace Journal;
    using Vendors::Spot;

    constexpr uint8 FOR_GOOD = 255;
    constexpr std::size_t MAX_ASKED = 40;

    // The game event of each spawn that has one.
    std::unordered_map<uint32, int32> const& SpawnEvents()
    {
        static std::unordered_map<uint32, int32> const events = []()
        {
            std::unordered_map<uint32, int32> out;
            if (QueryResult result = WorldDatabase.Query("SELECT CAST(`guid` AS UNSIGNED), CAST(`eventEntry` AS SIGNED) FROM `game_event_creature`"))
                do
                {
                    Field* f = result->Fetch();
                    out[uint32(f[0].Get<uint64>())] = int32(f[1].Get<int64>());
                } while (result->NextRow());
            return out;
        }();
        return events;
    }

    // The spawns of each creature.
    std::unordered_map<uint32, std::vector<uint32>> const& Spawns()
    {
        static std::unordered_map<uint32, std::vector<uint32>> const spawns = []()
        {
            std::unordered_map<uint32, std::vector<uint32>> out;
            for (auto const& [spawn, data] : sObjectMgr->GetAllCreatureData())
                out[data.id].push_back(uint32(spawn));
            for (auto& [entry, list] : out)
                std::sort(list.begin(), list.end());
            return out;
        }();
        return spawns;
    }

    // Where each creature of SUMMONED_HOMES lives.
    Vendors::SummonedHome const* SummonedHomeOf(uint32 entry)
    {
        static std::unordered_map<uint32, Vendors::SummonedHome const*> const homes = []()
        {
            std::unordered_map<uint32, Vendors::SummonedHome const*> out;
            for (Vendors::SummonedHome const& h : Vendors::SUMMONED_HOMES)
                out[h.entry] = &h;
            return out;
        }();
        auto const itr = homes.find(entry);
        return itr == homes.end() ? nullptr : itr->second;
    }

    // The spawns of the objects that call a creature.
    std::unordered_map<uint32, std::vector<GameObjectData const*>> const& CallingObjects()
    {
        static std::unordered_map<uint32, std::vector<GameObjectData const*>> const objects = []()
        {
            std::set<uint32> wanted;
            for (Vendors::SummonedHome const& h : Vendors::SUMMONED_HOMES)
                if (h.object)
                    wanted.insert(h.object);
            std::unordered_map<uint32, std::vector<GameObjectData const*>> out;
            for (auto const& [spawn, data] : sObjectMgr->GetAllGOData())
                if (wanted.count(data.id))
                    out[data.id].push_back(&data);
            return out;
        }();
        return objects;
    }

    // mod-individual-progression's era phases (IndividualProgressionEras.cpp): one bit each for vanilla, TBC, and Wrath. A spawn of some eras only has just their bits, and every player has one.
    constexpr uint32 ERA_BIT_VANILLA = 1u << 22;
    constexpr uint32 ERA_BIT_TBC = 1u << 23;
    constexpr uint32 ERA_BIT_WRATH = 1u << 24;
    constexpr uint32 ERA_BITS = ERA_BIT_VANILLA | ERA_BIT_TBC | ERA_BIT_WRATH;

    // Vendors that a core script puts into the world, so that they have no spawn. like: it stands where that creature does; else at x and y of the map.
    struct ScriptPlaced { uint32 entry; uint16 map; uint32 like; float x; float y; float z; };
    constexpr ScriptPlaced SCRIPT_PLACED[] =
    {
        // Zangarmarsh's Field Scouts (OutdoorPvPZM.h)
        { 18564, 530, 0, 296.625f, 7818.4f, 42.6294f },
        { 18581, 530, 0, 374.395f, 6230.08f, 22.8351f },
        // Wintergrasp's keep (BattlefieldWG.h)
        { 32296, 571, 0, 5373.47f, 2789.06f, 409.323f },
        { 32294, 571, 0, 5373.47f, 2789.06f, 409.323f },
        { 31101, 571, 0, 5296.56f, 2789.87f, 409.275f },
        { 31051, 571, 0, 5296.56f, 2789.87f, 409.275f },
        { 39173, 571, 0, 5372.67f, 2786.74f, 409.442f },
        { 39172, 571, 0, 5372.67f, 2786.74f, 409.442f },
        // Icecrown Citadel turns the Horde's armor vendors into these in an Alliance raid (instance_icecrown_citadel.cpp)
        { 37999, 631, 37992, 0.0f, 0.0f, 0.0f },
        { 37998, 631, 37993, 0.0f, 0.0f, 0.0f },
        { 38283, 631, 38284, 0.0f, 0.0f, 0.0f },
        { 37997, 631, 37991, 0.0f, 0.0f, 0.0f },
        { 38840, 631, 38841, 0.0f, 0.0f, 0.0f },
        { 38182, 631, 38181, 0.0f, 0.0f, 0.0f },
    };

    uint8 TeamSide(TeamId team) { return team == TEAM_ALLIANCE ? 1 : team == TEAM_HORDE ? 2 : 0; }

    uint8 WintergraspHolder()
    {
        Battlefield* field = sBattlefieldMgr->GetBattlefieldByBattleId(BATTLEFIELD_BATTLEID_WG);
        return field && field->IsEnabled() ? TeamSide(field->GetDefenderTeam()) : 0;
    }

    uint8 VentureBayHolder()
    {
        return sGameEventMgr->IsActiveEvent(65) ? 1 : sGameEventMgr->IsActiveEvent(66) ? 2 : 0;
    }

    // A reason that depends on who holds something: "what*side*holder".
    std::string HeldReason(char const* what, uint8 side, uint8 holder)
    {
        return std::string(what) + "*" + std::to_string(uint32(side)) + "*" + std::to_string(uint32(holder));
    }

    // What an absent spot waits for.
    std::string EventReason(int32 event)
    {
        uint32 const id = uint32(std::abs(event));
        if (event > 0 && (id == 65 || id == 66))
            return HeldReason("vb", id == 65 ? 1 : 2, VentureBayHolder());
        if (event > 0 && (id == 107 || id == 109 || id == 114))
            return "sun*" + std::to_string(id);
        GameEventMgr::GameEventDataMap const& events = sGameEventMgr->GetEventMap();
        std::string const name = id < events.size() ? events[id].Description : std::string();
        return std::string(event > 0 ? "on*" : "off*") + Escape(name, 40);
    }

    // The core's own game events of the arena seasons.
    std::map<uint32, uint32> const& SeasonEvents()
    {
        static std::map<uint32, uint32> const events = []
        {
            std::map<uint32, uint32> out;
            if (QueryResult result = WorldDatabase.Query("SELECT `eventEntry`, `season` FROM `game_event_arena_seasons`"))
                do
                {
                    Field* fields = result->Fetch();
                    out[fields[0].Get<uint8>()] = fields[1].Get<uint8>();
                } while (result->NextRow());
            return out;
        }();
        return events;
    }

    // The arena season a spot is for, by its event or its spawn's script, and the live one; 0 and 0 for every other spot.
    std::pair<uint32, uint32> SeasonOf(Vendors::Spot const& s)
    {
        if (s.event > 0)
            if (auto const itr = SeasonEvents().find(uint32(s.event)); itr != SeasonEvents().end())
                return { itr->second, sArenaSeasonMgr->GetCurrentSeason() };
        std::string const& name = sObjectMgr->GetScriptName(s.script);
        for (auto const& [prefix, key, standard] : { std::tuple{ "npc_ipp_tbc_S", "IndividualProgression.TBC.ArenaSeason", 1u }, std::tuple{ "npc_ipp_wotlk_S", "IndividualProgression.WotLK.ArenaSeason", 5u } })
            if (name.starts_with(prefix))
                if (uint32 season = 0; ParseUInt(std::string_view(name).substr(std::string_view(prefix).size()), season))
                    return { season, sConfigMgr->GetOption<uint32>(key, standard, false) };
        return { 0, 0 };
    }

    // The progression stages of a spot, whether or not it is there now.
    Vendors::Stages StagesOfSpot(Player* player, Spot const& s)
    {
        auto const [scriptFrom, scriptUntil] = Quests::SpawnEras(s.script);
        auto const [phaseFrom, phaseUntil] = Quests::PhaseEras(s.phaseMask, s.zone);
        Vendors::Stages out{ std::max({ Era::Zone(s.map, s.zone), scriptFrom, phaseFrom }), std::min(scriptUntil, phaseUntil) };
        if (uint32 const own = player->GetPhaseMask() & ERA_BITS; own && s.phaseMask && !(s.phaseMask & ~ERA_BITS))
        {
            // of some eras only
            if (!(s.phaseMask & ERA_BIT_VANILLA))
                out.from = std::max(out.from, s.phaseMask & ERA_BIT_TBC ? Era::TBC : Era::WOTLK);
            if (!(s.phaseMask & ERA_BIT_WRATH))
                out.until = std::min(out.until, s.phaseMask & ERA_BIT_TBC ? Era::WOTLK : Era::TBC);
        }
        return out;
    }

    // The arena season a spot belongs to is the live one; true for every other spot.
    bool InSeason(Vendors::Spot const& s)
    {
        auto const [season, live] = SeasonOf(s);
        return season == live;
    }

    // The conditions that a vendor's own number brings, on top of its spot's.
    void ApplyCondition(Vendors::Place& p)
    {
        auto held = [&p](char const* what, uint8 side, uint8 holder)
        {
            p.reason = HeldReason(what, side, holder);
            if (side != holder && p.why == Vendors::Why::Here)
                p.why = Vendors::Why::Absent;
        };
        switch (p.spot.entry)
        {
            case 32294: case 39172: held("wg", 1, WintergraspHolder()); break;
            case 32296: case 39173: held("wg", 2, WintergraspHolder()); break;
            case 30489: held("wg", Vendors::SideOf(p.spot.entry), WintergraspHolder()); break; // seen only in the phase of Wintergrasp's holder
            case 18822: case 21485: held("halaa", 1, Journal::PvpSpend::HalaaHolder()); break;
            case 18821: case 21474: held("halaa", 2, Journal::PvpSpend::HalaaHolder()); break;
            case 31051: case 31101:
            {
                // in the keep while its side holds Wintergrasp, else at its camp
                uint8 const side = p.spot.entry == 31051 ? 1 : 2;
                p.reason = HeldReason("wgk", side, WintergraspHolder());
                if (WintergraspHolder() != side)
                {
                    p.spot.x = side == 1 ? 5081.70f : 5020.71f;
                    p.spot.y = side == 1 ? 2173.73f : 3626.19f;
                }
                break;
            }
            case 37991: case 37992: case 37993: case 38181: case 38284: case 38841: p.reason = "icc*2"; break;
            case 37997: case 37998: case 37999: case 38182: case 38283: case 38840: p.reason = "icc*1"; break;
            case 12096: case 13216: case 13218: p.reason = "av"; break;
            default: break;
        }
    }

    // Whether a spot is there now and its vendor deals with the character. Vendors that belong to the other side turn it away even where they don't attack.
    bool Open(Player* player, Spot const& s, bool bothSides)
    {
        if (s.event && sGameEventMgr->IsActiveEvent(uint16(std::abs(s.event))) != (s.event > 0))
            return false;
        uint8 const side = Vendors::SideOf(s.entry);
        if (side && side != (player->GetTeamId(true) == TEAM_HORDE ? 2 : 1))
            return bothSides;
        CreatureTemplate const* t = sObjectMgr->GetCreatureTemplate(s.entry);
        FactionTemplateEntry const* faction = t ? sFactionTemplateStore.LookupEntry(t->faction) : nullptr;
        FactionTemplateEntry const* own = player->GetFactionTemplateEntry();
        return t && !(faction && own && faction->IsHostileTo(*own));
    }

    // The stages a vendor sells an item at, by the hidden progression quests (66001 to 66018) its conditions ask for: from the first until the second, FOR_GOOD when it stays. Several alternatives: the widest.
    std::pair<uint8, uint8> StagesOf(uint32 vendor, uint32 item)
    {
        constexpr uint32 STAGE_QUEST = 66000;
        if (!Era::On())
            return { 0, FOR_GOOD };
        std::map<uint32, std::pair<uint8, uint8>> groups;
        for (Condition const* c : sConditionMgr->GetConditionsForNpcVendorEvent(vendor, item))
        {
            auto& [from, until] = groups.try_emplace(c->ElseGroup, uint8(0), FOR_GOOD).first->second;
            if (c->ConditionType != CONDITION_QUESTREWARDED || c->ConditionValue1 <= STAGE_QUEST || c->ConditionValue1 > STAGE_QUEST + Era::MAX)
                continue;
            uint8 const stage = uint8(c->ConditionValue1 - STAGE_QUEST);
            if (c->NegativeCondition)
                until = std::min(until, stage);
            else
                from = std::max(from, stage);
        }
        if (groups.empty())
            return { 0, FOR_GOOD };
        std::pair<uint8, uint8> out{ FOR_GOOD, 0 };
        for (auto const& [group, stages] : groups)
            out = { std::min(out.first, stages.first), std::max(out.second, stages.second) };
        return out;
    }

    using Vendors::Need;

    // The least standing a reputation condition asks for, REP_NEUTRAL when it asks for none: one that a stranger meets too only tells two versions of an item apart.
    uint8 RankOf(Condition const* c)
    {
        if (c->ConditionType != CONDITION_REPUTATION_RANK || c->NegativeCondition || !c->ConditionValue2)
            return REP_NEUTRAL;
        return uint8(std::max<int>(REP_NEUTRAL, std::countr_zero(c->ConditionValue2)));
    }

    void AddNeed(std::vector<Need>& needs, uint32 faction, uint8 rank, uint32 freeRaces)
    {
        for (Need& n : needs)
            if (n.faction == faction)
            {
                n.rank = std::max(n.rank, rank);
                n.freeRaces &= freeRaces;
                return;
            }
        needs.push_back({ faction, rank, freeRaces });
    }

    // What the dialogue option that opens a vendor's goods asks for. Empty when it is open to all. Its conditions are alternatives, each of which may ask for several standings at once: those go into together when there is a single such alternative.
    std::vector<Need> OptionNeeds(uint32 vendor, std::vector<Need>* together = nullptr)
    {
        CreatureTemplate const* t = sObjectMgr->GetCreatureTemplate(vendor);
        std::vector<Need> out;
        if (!t || !t->GossipMenuId)
            return out;
        uint32 freeRaces = 0;
        std::vector<std::vector<Condition const*>> asked;
        auto const bounds = sObjectMgr->GetGossipMenuItemsMapBounds(t->GossipMenuId);
        for (auto itr = bounds.first; itr != bounds.second; ++itr)
        {
            if (itr->second.OptionType != GOSSIP_OPTION_VENDOR)
                continue;
            if (itr->second.Conditions.empty())
                return {};
            std::map<uint32, std::pair<std::vector<Condition const*>, uint32>> groups; // by alternative: its standings, and the races it is for
            for (Condition const* c : itr->second.Conditions)
            {
                auto& [standings, races] = groups[c->ElseGroup];
                if (RankOf(c) > REP_NEUTRAL)
                    standings.push_back(c);
                else if (c->ConditionType == CONDITION_RACE && !c->NegativeCondition)
                    races |= c->ConditionValue1;
            }
            for (auto const& [group, needs] : groups)
                if (needs.first.empty())
                    freeRaces |= needs.second;
                else
                    asked.push_back(needs.first);
        }
        for (std::vector<Condition const*> const& standings : asked)
            for (Condition const* c : standings)
                AddNeed(out, c->ConditionValue1, RankOf(c), ~0u);
        for (Need& n : out)
            n.freeRaces = freeRaces;
        if (together && asked.size() == 1 && asked.front().size() > 1)
            *together = out;
        return out;
    }

    // What a vendor sells for the coin of a faction belongs to that faction, whether or not it asks for a standing.
    constexpr std::pair<uint32, uint32> COINS[] = { { 24245, 970 }, { 32569, 1038 }, { 32572, 1038 } }; // Glowcap: Sporeggar; Apexis Shard and Crystal: Ogri'la
    // The cities' tabards at the Argent Tournament ask for a champion of the city, not for a standing.
    constexpr std::pair<uint32, uint32> CITY_TABARDS[] = { { 45574, 72 }, { 45577, 47 }, { 45578, 54 }, { 45579, 69 }, { 45580, 930 }, { 45581, 76 }, { 45582, 530 }, { 45583, 68 }, { 45584, 81 }, { 45585, 911 } };

    // The standings a faction's goods are asked for by: NeedsOf, and the goods that belong to it without one (rank 0).
    std::vector<Need> StandingsOf(uint32 vendor, ItemTemplate const& proto, ItemExtendedCostEntry const* cost)
    {
        std::vector<Need> out = Vendors::NeedsOf(vendor, proto.ItemId);
        auto belongs = [&](uint32 faction)
        {
            if (std::none_of(out.begin(), out.end(), [&](Need const& n) { return n.faction == faction; }))
                out.push_back({ faction, 0, 0 });
        };
        for (auto const& [coin, faction] : COINS)
            if (cost && std::find(std::begin(cost->reqitem), std::end(cost->reqitem), coin) != std::end(cost->reqitem))
                belongs(faction);
        for (auto const& [tabard, faction] : CITY_TABARDS)
            if (proto.ItemId == tabard)
                belongs(faction);
        return out;
    }

    // What is asked for: the kind and its ids.
    struct Ask
    {
        char kind = '\0';
        std::set<uint32> ids;

        // The ids a vendor's item answers to; events are asked of the vendor, not of the item.
        std::vector<uint32> Matches(uint32 vendor, ItemTemplate const& proto, ItemExtendedCostEntry const* cost) const
        {
            std::vector<uint32> out;
            if (kind == 'T' && cost)
                for (uint32 i = 0; i < MAX_ITEM_EXTENDED_COST_REQUIREMENTS; ++i)
                    if (cost->reqitem[i] && ids.count(cost->reqitem[i]))
                        out.push_back(cost->reqitem[i]);
            if (kind == 'F')
                for (Need const& n : StandingsOf(vendor, proto, cost))
                    if (ids.count(n.faction))
                        out.push_back(n.faction);
            return out;
        }

        // The standing to show for a good: the asked faction's, else the first one it needs.
        Need NeedFor(uint32 vendor, ItemTemplate const& proto, ItemExtendedCostEntry const* cost, uint32 id) const
        {
            std::vector<Need> const needs = StandingsOf(vendor, proto, cost);
            for (Need const& n : needs)
                if (kind != 'F' ? n.rank > 0 : n.faction == id)
                    return n;
            return {};
        }

        // The asked event a spot belongs to, 0 for none.
        uint32 EventOf(Spot const& s) const { return kind == 'E' && s.event > 0 && ids.count(uint32(s.event)) ? uint32(s.event) : 0; }
    };

    bool ReadAsk(std::vector<std::string_view> const& args, Ask& out)
    {
        if (args.size() < 4 || args[2].size() != 1 || std::string_view("TFE").find(args[2][0]) == std::string_view::npos)
            return false;
        out.kind = args[2][0];
        std::string_view rest = args[3];
        while (!rest.empty() && out.ids.size() < MAX_ASKED)
        {
            std::size_t const dot = rest.find('.');
            uint32 id = 0;
            if (!ParseUInt(rest.substr(0, dot), id) || !id)
                return false;
            out.ids.insert(id);
            rest = dot == std::string_view::npos ? std::string_view() : rest.substr(dot + 1);
        }
        return !out.ids.empty();
    }

    // Whether a vendor sells anything asked for.
    bool Sells(uint32 entry, Ask const& ask)
    {
        VendorItemData const* goods = sObjectMgr->GetNpcVendorItemList(entry);
        if (!goods || goods->Empty())
            return false;
        if (ask.kind == 'E')
        {
            auto const spawns = Spawns().find(entry);
            return spawns != Spawns().end() && std::any_of(spawns->second.begin(), spawns->second.end(), [&](uint32 spawn)
            {
                auto const event = SpawnEvents().find(spawn);
                return event != SpawnEvents().end() && event->second > 0 && ask.ids.count(uint32(event->second));
            });
        }
        for (VendorItem const* v : goods->m_items)
            if (ItemTemplate const* proto = v ? sObjectMgr->GetItemTemplate(v->item) : nullptr)
                if (!ask.Matches(entry, *proto, v->ExtendedCost ? sItemExtendedCostStore.LookupEntry(v->ExtendedCost) : nullptr).empty())
                    return true;
        return false;
    }

    struct VendorRow { std::size_t index = 0; uint32 entry = 0; uint8 stage = 0; uint8 until = 0; uint8 side = 0; Vendors::Why why = Vendors::Why::Here; bool talk = false; std::string reason; };
    struct Good { uint8 stage = FOR_GOOD; uint8 until = 0; uint8 sides = 0; std::set<std::size_t> vendors; std::optional<Need> need; };
    constexpr uint8 BOTH_SIDES = 3;

    uint32 UntilField(uint8 until) { return until == FOR_GOOD ? 0 : until; }

    std::string TogetherField(uint32 vendor)
    {
        std::string out;
        for (Need const& n : Vendors::TogetherAt(vendor))
            out += (out.empty() ? "" : "/") + std::to_string(n.faction) + "*" + std::to_string(uint32(n.rank));
        return out.empty() ? "-" : out;
    }

    void HandleGoods(Player* player, std::string const& req, Ask const& ask)
    {
        std::vector<uint32> sellers;
        for (auto const& [entry, t] : *sObjectMgr->GetCreatureTemplates())
            if (Sells(entry, ask))
                sellers.push_back(entry);
        std::sort(sellers.begin(), sellers.end());

        uint8 const own = Era::State(player);
        bool const past = ask.kind == 'F'; // Reputations also lists what an earlier stage sold (Chris, 2026-12-30)
        std::map<std::tuple<std::string, std::string, std::string, Vendors::Why>, VendorRow> vendors;
        std::map<std::tuple<uint32, uint32, uint32>, Good> goods; // the id asked for, the item, its extended cost
        std::vector<std::pair<std::tuple<uint32, uint32, uint32>, std::size_t>> others; // goods of vendors that can't be reached, and who they are
        auto running = [&ask](int32 event) { return ask.kind == 'E' && event > 0 && ask.ids.count(uint32(event)) > 0; };
        for (uint32 entry : sellers)
        {
            CreatureTemplate const* t = sObjectMgr->GetCreatureTemplate(entry);
            uint8 const side = Vendors::SideOf(entry);
            bool const talk = Vendors::TalksTo(player, entry);
            for (Vendors::Place const& p : Vendors::PlacesOf(player, entry, running))
            {
                uint32 const event = ask.EventOf(p.spot);
                if (ask.kind == 'E' && !event)
                    continue;
                // what can still be bought: there now or for a while, and for Reputations what an earlier stage sold
                bool const usable = p.why == Vendors::Why::Here || p.why == Vendors::Why::Absent || (past && p.why == Vendors::Why::Gone && p.byStage);
                auto const [itr, added] = vendors.try_emplace({ p.why == Vendors::Why::Unreachable ? std::string() : Vendors::PlaceName(p.spot), t->Name, t->SubName, p.why }, VendorRow{ vendors.size(), entry, p.stages.from, p.stages.until, side, p.why, talk, p.reason });
                VendorRow& row = itr->second;
                // the row is open as soon as one of its vendors is, and is the one the character can talk to
                if (p.stages.from < row.stage || (talk && !row.talk))
                {
                    row.entry = entry;
                    row.stage = std::min(row.stage, p.stages.from);
                    row.reason = p.reason;
                }
                row.talk = row.talk || talk;
                row.until = std::max(row.until, p.stages.until);
                if (row.side != side)
                    row.side = 0;
                for (VendorItem const* v : sObjectMgr->GetNpcVendorItemList(entry)->m_items)
                {
                    ItemTemplate const* proto = v ? sObjectMgr->GetItemTemplate(v->item) : nullptr;
                    if (!proto)
                        continue;
                    ItemExtendedCostEntry const* cost = v->ExtendedCost ? sItemExtendedCostStore.LookupEntry(v->ExtendedCost) : nullptr;
                    std::vector<uint32> const matches = event ? std::vector<uint32>{ event } : ask.Matches(entry, *proto, cost);
                    if (matches.empty())
                        continue;
                    auto const [from, until] = StagesOf(entry, v->item);
                    for (uint32 id : matches)
                    {
                        if (!usable)
                        {
                            others.push_back({ { id, v->item, v->ExtendedCost }, row.index });
                            continue;
                        }
                        if (!past && own >= until)
                            continue;
                        Good& g = goods[{ id, v->item, v->ExtendedCost }];
                        g.stage = std::min(g.stage, std::max(p.stages.from, from));
                        g.until = std::max(g.until, std::min(p.stages.until, until));
                        g.sides |= side ? side : BOTH_SIDES;
                        g.vendors.insert(row.index);
                        // several vendors: the one that asks for the least
                        if (Need const need = ask.NeedFor(entry, *proto, cost, id); !g.need || need.rank < g.need->rank)
                            g.need = need;
                    }
                }
            }
        }
        // They are named with what is listed anyway, and bring nothing into the list.
        for (auto const& [key, index] : others)
            if (auto const g = goods.find(key); g != goods.end())
                g->second.vendors.insert(index);

        std::set<std::size_t> used;
        for (auto const& [key, g] : goods)
            used.insert(g.vendors.begin(), g.vendors.end());
        std::vector<std::string> rows;
        for (auto const& [key, row] : vendors)
        {
            auto const& [zone, name, title, why] = key;
            if (used.count(row.index) || why != Vendors::Why::Here)
                rows.push_back("V," + std::to_string(row.index) + "," + std::to_string(row.entry) + "," + std::to_string(row.stage) + "," + std::to_string(row.side) + "," + Escape(zone, 40) + "," + Escape(name, 40) + "," + Escape(title, 40) + "," + std::to_string(UntilField(row.until)) + "," + TogetherField(row.entry)
                    + "," + std::to_string(uint32(why)) + "," + (row.talk ? "1" : "0") + "," + row.reason);
        }
        for (auto const& [key, g] : goods)
        {
            auto const& [id, item, extended] = key;
            ItemTemplate const* proto = sObjectMgr->GetItemTemplate(item);
            ItemExtendedCostEntry const* cost = extended ? sItemExtendedCostStore.LookupEntry(extended) : nullptr;
            constexpr uint32 BOTH_RACES = 1791; // the ten playable races
            uint32 const races = proto->AllowableRace & BOTH_RACES;
            uint8 const side = proto->HasFlag2(ITEM_FLAG2_FACTION_ALLIANCE) ? 1 : proto->HasFlag2(ITEM_FLAG2_FACTION_HORDE) ? 2 : g.sides == BOTH_SIDES ? 0 : g.sides;
            uint32 const copper = !extended || proto->HasFlag2(ITEM_FLAG2_DONT_IGNORE_BUY_PRICE) ? uint32(std::max<int32>(0, proto->BuyPrice)) : 0;
            std::string sellersOf;
            for (std::size_t index : g.vendors) // not a dot between them: the addon would read 1.10 as a number
                sellersOf += (sellersOf.empty() ? "" : "/") + std::to_string(index);
            std::string row = "G";
            for (uint32 value : { item, id, uint32(proto->Quality), uint32(proto->Class), uint32(proto->SubClass), uint32(proto->InventoryType), uint32(proto->ItemLevel), uint32(proto->RequiredLevel), Journal::Loot::ClassesOf(item, false), races == BOTH_RACES ? 0u : races, uint32(side), uint32(g.stage) })
                row += "," + std::to_string(value);
            row += "," + (cost ? Index::ItemList(cost->reqitem, cost->reqitemcount, MAX_ITEM_EXTENDED_COST_REQUIREMENTS) : std::string("-"));
            for (uint32 value : { cost ? cost->reqhonorpoints : 0u, cost ? cost->reqarenapoints : 0u, copper, g.need ? g.need->faction : 0u, g.need ? uint32(g.need->rank) : 0u })
                row += "," + std::to_string(value);
            auto const [skill, spell] = Vendors::RecipeOf(*proto);
            rows.push_back(row + "," + sellersOf + "," + std::to_string(g.need ? g.need->freeRaces & BOTH_RACES : 0) + "," + Escape(proto->Name1, 60) + "," + std::to_string(UntilField(g.until)) + "," + std::to_string(skill) + "," + std::to_string(spell));
        }
        Send(player, "VNDR:" + req + ":" + std::to_string(rows.size()));
        SendRows(player, "VNDD:" + req, rows);
        Send(player, "VNDE:" + req);
    }

    // Vendors::Flag, with the events that running() says are on.
    std::string FlagAs(Player* player, uint32 entry, std::function<bool(uint32)> const& counts, std::string_view place, std::function<bool(int32)> const& running);

    void Handle(Player* player, std::string_view command, std::string const& req, std::vector<std::string_view> const& args)
    {
        Ask ask;
        if (!ReadAsk(args, ask))
        {
            SendError(player, req, "asked");
            return;
        }
        if (command == "VND")
        {
            HandleGoods(player, req, ask);
            return;
        }
        uint32 vendor = 0;
        if (command != "VNDM" || args.size() < 5 || !ParseUInt(args[4], vendor))
        {
            SendError(player, req, "unknown");
            return;
        }
        std::string_view const place = args.size() > 5 ? args[5] : std::string_view();
        Send(player, "VNDMR:" + req + ":" + FlagAs(player, vendor, [&](uint32 entry) { return Sells(entry, ask); }, place, [&ask](int32 event) { return ask.kind == 'E' && event > 0 && ask.ids.count(uint32(event)) > 0; }));
        Send(player, "VNDME:" + req);
    }
}

namespace Journal::Vendors
{
    std::vector<Need> const& NeedsOf(uint32 vendor, uint32 item)
    {
        static std::unordered_map<uint64, std::vector<Need>> known;
        auto const [itr, added] = known.try_emplace((uint64(vendor) << 32) | item);
        std::vector<Need>& out = itr->second;
        ItemTemplate const* proto = added ? sObjectMgr->GetItemTemplate(item) : nullptr;
        if (!proto)
            return out;
        for (Need const& n : OptionNeeds(vendor))
            AddNeed(out, n.faction, n.rank, n.freeRaces);
        for (Condition const* c : sConditionMgr->GetConditionsForNpcVendorEvent(vendor, item))
            if (uint8 const rank = RankOf(c); rank > REP_NEUTRAL)
                AddNeed(out, c->ConditionValue1, rank, 0);
        if (proto->RequiredReputationFaction)
            AddNeed(out, proto->RequiredReputationFaction, uint8(proto->RequiredReputationRank), 0);
        return out;
    }

    FactionGoods const& GoodsByFaction()
    {
        static FactionGoods const goods = []()
        {
            FactionGoods out;
            for (auto const& [entry, t] : *sObjectMgr->GetCreatureTemplates())
            {
                VendorItemData const* list = Spawns().count(entry) || SummonedHomeOf(entry) ? sObjectMgr->GetNpcVendorItemList(entry) : nullptr;
                if (!list)
                    continue;
                for (VendorItem const* v : list->m_items)
                    if (ItemTemplate const* proto = v ? sObjectMgr->GetItemTemplate(v->item) : nullptr)
                        for (Need const& n : StandingsOf(entry, *proto, v->ExtendedCost ? sItemExtendedCostStore.LookupEntry(v->ExtendedCost) : nullptr))
                        {
                            out[n.faction].vendors.insert(entry);
                            out[n.faction].items.insert(v->item);
                        }
            }
            return out;
        }();
        return goods;
    }

    namespace
    {
        std::optional<Spot> ReadSpot(CreatureTemplate const* t, uint32 spawn)
        {
            CreatureData const* data = sObjectMgr->GetCreatureData(spawn);
            if (!data)
                return std::nullopt;
            MapEntry const* map = sMapStore.LookupEntry(data->mapid);
            uint32 const zone = map && !map->Instanceable() ? sMapMgr->GetZoneId(data->phaseMask, data->mapid, data->posX, data->posY, data->posZ) : 0;
            auto const event = SpawnEvents().find(spawn);
            return Spot{ t->Entry, data->mapid, data->phaseMask, zone, data->posX, data->posY, data->ScriptId ? data->ScriptId : t->ScriptID, event == SpawnEvents().end() ? 0 : event->second };
        }
    }

    std::vector<Spot> SomeSpotsOf(uint32 entry, std::size_t most)
    {
        std::vector<Spot> out;
        CreatureTemplate const* t = sObjectMgr->GetCreatureTemplate(entry);
        auto const spawns = Spawns().find(entry);
        if (!t || spawns == Spawns().end())
            return out;
        std::size_t const count = spawns->second.size(), taken = std::min(count, most);
        for (std::size_t i = 0; i < taken; ++i)
            if (std::optional<Spot> const s = ReadSpot(t, spawns->second[i * count / taken]))
                out.push_back(*s);
        return out;
    }

    std::vector<Spot> const& SpotsOf(uint32 entry)
    {
        static std::unordered_map<uint32, std::vector<Spot>> known;
        auto const [itr, added] = known.try_emplace(entry);
        if (!added)
            return itr->second;
        itr->second = SomeSpotsOf(entry, std::numeric_limits<std::size_t>::max());
        return itr->second;
    }

    std::vector<Spot> const& HomesOf(uint32 entry)
    {
        std::vector<Spot> const& spawns = SpotsOf(entry);
        if (spawns.empty())
            for (ScriptPlaced const& placed : SCRIPT_PLACED)
                if (placed.entry == entry)
                {
                    static std::unordered_map<uint32, std::vector<Spot>> scripted;
                    auto const [itr, added] = scripted.try_emplace(entry);
                    CreatureTemplate const* t = added ? sObjectMgr->GetCreatureTemplate(entry) : nullptr;
                    if (!t)
                        return itr->second;
                    if (placed.like)
                        for (Spot s : SpotsOf(placed.like))
                        {
                            s.entry = entry;
                            itr->second.push_back(s);
                        }
                    else
                    {
                        MapEntry const* map = sMapStore.LookupEntry(placed.map);
                        uint32 const zone = map && !map->Instanceable() ? sMapMgr->GetZoneId(PHASEMASK_NORMAL, placed.map, placed.x, placed.y, placed.z) : 0;
                        itr->second.push_back({ entry, placed.map, PHASEMASK_NORMAL, zone, placed.x, placed.y, t->ScriptID, 0 });
                    }
                    return itr->second;
                }
        SummonedHome const* home = spawns.empty() ? SummonedHomeOf(entry) : nullptr;
        if (!home)
            return spawns;
        static std::unordered_map<uint32, std::vector<Spot>> known;
        auto const [itr, added] = known.try_emplace(entry);
        if (!added)
            return itr->second;
        CreatureTemplate const* t = sObjectMgr->GetCreatureTemplate(entry);
        if (!t)
            return itr->second;
        if (home->creature)
        {
            for (Spot s : SpotsOf(home->creature))
            {
                s.entry = entry;
                itr->second.push_back(s);
            }
        }
        else if (home->object)
        {
            auto const objects = CallingObjects().find(home->object);
            if (objects != CallingObjects().end())
                for (GameObjectData const* data : objects->second)
                {
                    MapEntry const* map = sMapStore.LookupEntry(data->mapid);
                    uint32 const zone = map && !map->Instanceable() ? sMapMgr->GetZoneId(data->phaseMask, data->mapid, data->posX, data->posY, data->posZ) : 0;
                    itr->second.push_back({ entry, data->mapid, data->phaseMask, zone, data->posX, data->posY, t->ScriptID, 0 });
                }
        }
        else
            itr->second.push_back({ entry, home->map, PHASEMASK_NORMAL, 0, 0.0f, 0.0f, t->ScriptID, 0 });
        return itr->second;
    }

    std::vector<Need> const& TogetherAt(uint32 vendor)
    {
        static std::unordered_map<uint32, std::vector<Need>> known;
        auto const [itr, added] = known.try_emplace(vendor);
        if (added)
            OptionNeeds(vendor, &itr->second);
        return itr->second;
    }

    std::pair<uint32, uint32> RecipeOf(ItemTemplate const& proto)
    {
        if (proto.Class == ITEM_CLASS_RECIPE)
            for (auto const& s : proto.Spells)
                if (s.SpellId > 0)
                {
                    std::vector<uint32> spells{ uint32(s.SpellId) };
                    if (SpellInfo const* info = sSpellMgr->GetSpellInfo(uint32(s.SpellId)))
                        for (SpellEffectInfo const& effect : info->Effects)
                            if (effect.Effect == SPELL_EFFECT_LEARN_SPELL && effect.TriggerSpell)
                                spells.push_back(effect.TriggerSpell);
                    for (uint32 spell : spells)
                        if (uint32 const skill = Recipes::SkillOf(spell))
                            return { skill, spell };
                }
        return { 0, 0 };
    }

    uint8 SideOf(uint32 entry)
    {
        CreatureTemplate const* t = sObjectMgr->GetCreatureTemplate(entry);
        FactionTemplateEntry const* faction = t ? sFactionTemplateStore.LookupEntry(t->faction) : nullptr;
        uint32 const sides = faction ? faction->ourMask & (FACTION_MASK_ALLIANCE | FACTION_MASK_HORDE) : 0;
        return sides == FACTION_MASK_ALLIANCE ? 1 : sides == FACTION_MASK_HORDE ? 2 : 0;
    }

    std::optional<Stages> StagesAt(Player* player, Spot const& s, bool bothSides)
    {
        if (!Open(player, s, bothSides) || !InSeason(s))
            return std::nullopt;
        return StagesOfSpot(player, s);
    }

    bool TalksTo(Player* player, uint32 entry)
    {
        uint8 const side = SideOf(entry);
        if (side && side != (player->GetTeamId(true) == TEAM_HORDE ? 2 : 1))
            return false;
        CreatureTemplate const* t = sObjectMgr->GetCreatureTemplate(entry);
        FactionTemplateEntry const* faction = t ? sFactionTemplateStore.LookupEntry(t->faction) : nullptr;
        FactionTemplateEntry const* own = player->GetFactionTemplateEntry();
        return t && !(faction && own && faction->IsHostileTo(*own));
    }

    std::vector<Place> PlacesOf(Player* player, uint32 entry, std::function<bool(int32)> const& running)
    {
        std::vector<Spot> const& spots = HomesOf(entry);
        if (spots.empty())
        {
            Place none;
            none.spot.entry = entry;
            none.why = Why::Unreachable;
            none.reason = "never";
            return { none };
        }
        std::map<std::string, Place> places; // by place name, the best state of its spots
        for (Spot const& s : spots)
        {
            Place p;
            p.spot = s;
            p.stages = StagesOfSpot(player, s);
            if (s.event && !(running && running(s.event)) && sGameEventMgr->IsActiveEvent(uint16(std::abs(s.event))) != (s.event > 0))
            {
                p.why = Why::Absent;
                p.reason = EventReason(s.event);
            }
            else if (s.event > 0 && (s.event == 65 || s.event == 66 || s.event == 107 || s.event == 109 || s.event == 114))
                p.reason = EventReason(s.event); // a condition that holds now
            ApplyCondition(p);
            if (auto const [season, live] = SeasonOf(s); season != live)
            {
                p.why = season < live ? Why::Gone : Why::Absent;
                p.reason = "season*" + std::to_string(season) + "*" + std::to_string(live);
            }
            if (p.stages.until != FOR_GOOD && Era::State(player) >= p.stages.until)
            {
                p.why = Why::Gone;
                p.byStage = true;
                p.reason = "-";
            }
            auto const [itr, added] = places.try_emplace(PlaceName(p.spot), p);
            // Among equals: a spot of an asked event, then the earlier stage, then the nearer one.
            auto const rank = [&](Place const& place)
            {
                Spot const& at = place.spot;
                bool const asked = at.event && running && running(at.event);
                return std::tuple<uint8, bool, uint8, float>{ uint8(place.why), !asked, place.stages.from, at.map == player->GetMapId() ? player->GetExactDist2d(at.x, at.y) : 1000000.0f };
            };
            if (!added && rank(p) < rank(itr->second))
                itr->second = p;
        }
        std::vector<Place> out;
        for (auto const& [name, p] : places)
            out.push_back(p);
        return out;
    }

    std::optional<uint8> StageOf(Player* player, Spot const& s, bool bothSides)
    {
        std::optional<Stages> const stages = StagesAt(player, s, bothSides);
        if (!stages || (stages->until != FOR_GOOD && Era::State(player) >= stages->until))
            return std::nullopt;
        return stages->from;
    }

    std::string PlaceName(Spot const& s)
    {
        return s.zone ? Index::AreaName(s.zone) : Index::MapName(s.map);
    }

    std::string Flag(Player* player, uint32 entry, std::function<bool(uint32)> const& counts, std::string_view place)
    {
        return FlagAs(player, entry, counts, place, {});
    }
}

namespace
{
    std::string FlagAs(Player* player, uint32 entry, std::function<bool(uint32)> const& counts, std::string_view place, std::function<bool(int32)> const& running)
    {
        std::string const NOWHERE = "none:-:0:0:0";
        CreatureTemplate const* asked = sObjectMgr->GetCreatureTemplate(entry);
        if (!asked || !counts(entry))
            return NOWHERE;
        auto reachable = [](Vendors::Place const& p) { return p.why != Vendors::Why::Unreachable && (p.spot.x != 0.0f || p.spot.y != 0.0f); };
        std::set<std::string> places;
        for (Vendors::Place const& p : Vendors::PlacesOf(player, entry, running))
            if (reachable(p))
                places.insert(Vendors::PlaceName(p.spot));
        if (std::string const only(place); places.count(only))
            places = { only };
        // One that is there now comes before an absent or gone one, one the character can see before a locked one, then one on its own map before any other.
        std::optional<Spot> best;
        std::tuple<uint8, bool, float> bestRank;
        for (auto const& [other, t] : *sObjectMgr->GetCreatureTemplates())
        {
            if (t.Name != asked->Name || t.SubName != asked->SubName || (other != entry && !counts(other)))
                continue;
            for (Vendors::Place const& p : Vendors::PlacesOf(player, other, running))
            {
                if (!reachable(p) || !places.count(Vendors::PlaceName(p.spot)))
                    continue;
                Spot const& s = p.spot;
                float const distance = s.map == player->GetMapId() ? player->GetExactDist2d(s.x, s.y) : 1000000.0f;
                std::tuple<uint8, bool, float> const rank{ uint8(p.why), Era::Locked(player, p.stages.from), distance };
                if (!best || rank < bestRank)
                {
                    best = s;
                    bestRank = rank;
                }
            }
        }
        if (!best)
            return NOWHERE;
        Index::SendPoi(player, best->map, best->x, best->y, asked->Name);
        float x = 0.0f, y = 0.0f;
        bool const mapped = Journal::Shared::ZonePercent(best->zone, best->x, best->y, x, y) && x >= 0.0f && x <= 100.0f && y >= 0.0f && y <= 100.0f;
        return "ok:" + Escape(Index::WhereText(player, best->map, best->x, best->y, best->zone), 120) + ":" + std::to_string(mapped ? best->zone : 0u) + ":" + std::to_string(mapped ? std::lround(x * 10.0f) : 0l) + ":" + std::to_string(mapped ? std::lround(y * 10.0f) : 0l);
    }
}

void AddJournalTofuVendorGoods()
{
    // The three groups of a page's goods are long answers, asked once a session.
    Journal::RegisterCommand("VND", Handle, 4.0f);
}

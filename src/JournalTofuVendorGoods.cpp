/*
 * mod-forever-journal, Tofu Worldview fork: what vendors sell, and where they stand (JournalTofuVendorGoods.h). Not a tab. Addon side: CoreVendorGoods.lua, for every page that lists goods.
 *
 *   VND:<req>:<kind>:<id>[.<id>...]  -> VNDR:<req>:<rows>, VNDD rows, VNDE
 *       kind T: what costs one of these items (a badge, an emblem); F: what asks for a standing with one of these factions; E: what the vendors of one of these game events sell, while it runs
 *       G,<item>,<asked id>,<quality>,<class>,<subclass>,<inventory type>,<item level>,<level>,<classes>,<races>,<side 0 both, 1 Alliance, 2 Horde>,<stage>,<price "item*count/...", or ->,<honor>,<arena points>,<copper>,<faction>,<standing>,<vendors "n/n/n">,<name>
 *       V,<n>,<vendor>,<stage>,<side>,<zone>,<name>,<title>       one row for vendors of one zone with the same name and title, before the goods that name it
 *   VNDM:<req>:<kind>:<id>:<vendor>  -> VNDMR:<req>:<ok|none>:<where>, VNDME: flags the vendor on the world map
 *
 * The core's vendor lists are read, so the database decides, not this file. Listed: vendors spawned in the world (an event's only while it runs, but for kind E), of both factions, each with its side. A spawn or an item that mod-individual-progression has taken away by the character's stage is left out; one still to come has its stage. An item that costs several of the asked ones stands under each.
 * Not read: lists that only a dialogue option opens.
 *
 * Released under the MIT License.
 */

#include "JournalTofuVendorGoods.h"

#include "ConditionMgr.h"
#include "Config.h"
#include "Creature.h"
#include "DBCStores.h"
#include "DatabaseEnv.h"
#include "GameEventMgr.h"
#include "Journal.h"
#include "JournalSources.h"
#include "JournalTofu.h"
#include "JournalTofuSpawnEras.h"
#include "MapMgr.h"
#include "ObjectMgr.h"
#include "Player.h"
#include <algorithm>
#include <cmath>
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

    // mod-individual-progression's era phases (IndividualProgressionEras.cpp): one bit each for vanilla, TBC, and Wrath. A spawn of some eras only has just their bits, and every player has one.
    constexpr uint32 ERA_BIT_TBC = 1u << 23;
    constexpr uint32 ERA_BIT_WRATH = 1u << 24;
    constexpr uint32 ERA_BITS = (1u << 22) | ERA_BIT_TBC | ERA_BIT_WRATH;

    // The arena season a spawn's script belongs to is the live one; true for every other script.
    bool InSeason(uint32 script)
    {
        std::string const& name = sObjectMgr->GetScriptName(script);
        for (auto const& [prefix, key, standard] : { std::tuple{ "npc_ipp_tbc_S", "IndividualProgression.TBC.ArenaSeason", 1u }, std::tuple{ "npc_ipp_wotlk_S", "IndividualProgression.WotLK.ArenaSeason", 5u } })
            if (name.starts_with(prefix))
                return name == prefix + std::to_string(sConfigMgr->GetOption<uint32>(key, standard, false));
        return true;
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

    // What is asked for: the kind and its ids.
    struct Ask
    {
        char kind = '\0';
        std::set<uint32> ids;

        // The ids a vendor's item answers to; events are asked of the vendor, not of the item.
        std::vector<uint32> Matches(ItemTemplate const& proto, ItemExtendedCostEntry const* cost) const
        {
            std::vector<uint32> out;
            if (kind == 'T' && cost)
                for (uint32 i = 0; i < MAX_ITEM_EXTENDED_COST_REQUIREMENTS; ++i)
                    if (cost->reqitem[i] && ids.count(cost->reqitem[i]))
                        out.push_back(cost->reqitem[i]);
            if (kind == 'F' && proto.RequiredReputationFaction && ids.count(proto.RequiredReputationFaction))
                out.push_back(proto.RequiredReputationFaction);
            return out;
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
                if (!ask.Matches(*proto, v->ExtendedCost ? sItemExtendedCostStore.LookupEntry(v->ExtendedCost) : nullptr).empty())
                    return true;
        return false;
    }

    struct VendorRow { std::size_t index = 0; uint32 entry = 0; uint8 stage = 0; uint8 side = 0; };
    struct Good { uint8 stage = FOR_GOOD; uint8 sides = 0; std::set<std::size_t> vendors; };
    constexpr uint8 BOTH_SIDES = 3;

    void HandleGoods(Player* player, std::string const& req, Ask const& ask)
    {
        std::vector<uint32> sellers;
        for (auto const& [entry, t] : *sObjectMgr->GetCreatureTemplates())
            if (Sells(entry, ask))
                sellers.push_back(entry);
        std::sort(sellers.begin(), sellers.end());

        uint8 const own = Era::State(player);
        std::map<std::tuple<std::string, std::string, std::string>, VendorRow> vendors;
        std::map<std::tuple<uint32, uint32, uint32>, Good> goods; // the id asked for, the item, its extended cost
        for (uint32 entry : sellers)
        {
            CreatureTemplate const* t = sObjectMgr->GetCreatureTemplate(entry);
            uint8 const side = Vendors::SideOf(entry);
            for (Spot const& s : Vendors::SpotsOf(entry))
            {
                uint32 const event = ask.EventOf(s);
                if (ask.kind == 'E' && !event)
                    continue;
                std::optional<uint8> const seen = Vendors::StageOf(player, s, true);
                if (!seen)
                    continue;
                auto const [itr, added] = vendors.try_emplace({ Vendors::PlaceName(s), t->Name, t->SubName }, VendorRow{ vendors.size(), entry, *seen, side });
                VendorRow& row = itr->second;
                // the row is open as soon as one of its vendors is
                if (*seen < row.stage)
                {
                    row.entry = entry;
                    row.stage = *seen;
                }
                if (row.side != side)
                    row.side = 0;
                for (VendorItem const* v : sObjectMgr->GetNpcVendorItemList(entry)->m_items)
                {
                    ItemTemplate const* proto = v ? sObjectMgr->GetItemTemplate(v->item) : nullptr;
                    if (!proto)
                        continue;
                    std::vector<uint32> const matches = event ? std::vector<uint32>{ event } : ask.Matches(*proto, v->ExtendedCost ? sItemExtendedCostStore.LookupEntry(v->ExtendedCost) : nullptr);
                    if (matches.empty())
                        continue;
                    auto const [from, until] = StagesOf(entry, v->item);
                    if (until != FOR_GOOD && own >= until)
                        continue;
                    for (uint32 id : matches)
                    {
                        Good& g = goods[{ id, v->item, v->ExtendedCost }];
                        g.stage = std::min(g.stage, std::max(*seen, from));
                        g.sides |= side ? side : BOTH_SIDES;
                        g.vendors.insert(row.index);
                    }
                }
            }
        }

        std::set<std::size_t> used;
        for (auto const& [key, g] : goods)
            used.insert(g.vendors.begin(), g.vendors.end());
        std::vector<std::string> rows;
        for (auto const& [key, row] : vendors)
        {
            auto const& [zone, name, title] = key;
            if (used.count(row.index))
                rows.push_back("V," + std::to_string(row.index) + "," + std::to_string(row.entry) + "," + std::to_string(row.stage) + "," + std::to_string(row.side) + "," + Escape(zone, 40) + "," + Escape(name, 40) + "," + Escape(title, 40));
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
            for (uint32 value : { item, id, uint32(proto->Quality), uint32(proto->Class), uint32(proto->SubClass), uint32(proto->InventoryType), uint32(proto->ItemLevel), uint32(proto->RequiredLevel), Loot::ClassesOf(item, false), races == BOTH_RACES ? 0u : races, uint32(side), uint32(g.stage) })
                row += "," + std::to_string(value);
            row += "," + (cost ? Index::ItemList(cost->reqitem, cost->reqitemcount, MAX_ITEM_EXTENDED_COST_REQUIREMENTS) : std::string("-"));
            for (uint32 value : { cost ? cost->reqhonorpoints : 0u, cost ? cost->reqarenapoints : 0u, copper, uint32(proto->RequiredReputationFaction), uint32(proto->RequiredReputationRank) })
                row += "," + std::to_string(value);
            rows.push_back(row + "," + sellersOf + "," + Escape(proto->Name1, 60));
        }
        Send(player, "VNDR:" + req + ":" + std::to_string(rows.size()));
        SendRows(player, "VNDD:" + req, rows);
        Send(player, "VNDE:" + req);
    }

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
        std::string const where = Vendors::Flag(player, vendor, [&](uint32 entry) { return Sells(entry, ask); }, true);
        Send(player, "VNDMR:" + req + ":" + (where.empty() ? "none" : "ok") + ":" + Escape(where, 120));
        Send(player, "VNDME:" + req);
    }
}

namespace Journal::Vendors
{
    std::vector<Spot> const& SpotsOf(uint32 entry)
    {
        static std::unordered_map<uint32, std::vector<Spot>> known;
        auto const [itr, added] = known.try_emplace(entry);
        if (!added)
            return itr->second;
        CreatureTemplate const* t = sObjectMgr->GetCreatureTemplate(entry);
        auto const spawns = Spawns().find(entry);
        if (!t || spawns == Spawns().end())
            return itr->second;
        for (uint32 spawn : spawns->second)
        {
            CreatureData const* data = sObjectMgr->GetCreatureData(spawn);
            if (!data)
                continue;
            MapEntry const* map = sMapStore.LookupEntry(data->mapid);
            uint32 const zone = map && !map->Instanceable() ? sMapMgr->GetZoneId(data->phaseMask, data->mapid, data->posX, data->posY, data->posZ) : 0;
            auto const event = SpawnEvents().find(spawn);
            itr->second.push_back({ entry, data->mapid, data->phaseMask, zone, data->posX, data->posY, data->ScriptId ? data->ScriptId : t->ScriptID, event == SpawnEvents().end() ? 0 : event->second });
        }
        return itr->second;
    }

    uint8 SideOf(uint32 entry)
    {
        CreatureTemplate const* t = sObjectMgr->GetCreatureTemplate(entry);
        FactionTemplateEntry const* faction = t ? sFactionTemplateStore.LookupEntry(t->faction) : nullptr;
        uint32 const sides = faction ? faction->ourMask & (FACTION_MASK_ALLIANCE | FACTION_MASK_HORDE) : 0;
        return sides == FACTION_MASK_ALLIANCE ? 1 : sides == FACTION_MASK_HORDE ? 2 : 0;
    }

    std::optional<uint8> StageOf(Player* player, Spot const& s, bool bothSides)
    {
        if (!Open(player, s, bothSides) || !InSeason(s.script))
            return std::nullopt;
        auto const [scriptFrom, scriptUntil] = Quests::SpawnEras(s.script);
        auto const [phaseFrom, phaseUntil] = Quests::PhaseEras(s.phaseMask, s.zone);
        uint8 const until = std::min(scriptUntil, phaseUntil);
        if (until != FOR_GOOD && Era::State(player) >= until)
            return std::nullopt;
        uint8 stage = std::max({ Era::Zone(s.map, s.zone), scriptFrom, phaseFrom });
        uint32 const own = player->GetPhaseMask() & ERA_BITS;
        if (own && !(s.phaseMask & ~ERA_BITS) && !(s.phaseMask & own))
        {
            // of other eras only: gone when they are all before the character's
            if (s.phaseMask < own)
                return std::nullopt;
            stage = std::max(stage, own < ERA_BIT_TBC && (s.phaseMask & ERA_BIT_TBC) ? Era::TBC : Era::WOTLK);
        }
        return stage;
    }

    std::string PlaceName(Spot const& s)
    {
        return s.zone ? Index::AreaName(s.zone) : Index::MapName(s.map);
    }

    std::string Flag(Player* player, uint32 entry, std::function<bool(uint32)> const& counts, bool bothSides)
    {
        CreatureTemplate const* asked = sObjectMgr->GetCreatureTemplate(entry);
        if (!asked || !counts(entry))
            return {};
        std::set<std::string> places;
        for (Spot const& s : SpotsOf(entry))
            if (StageOf(player, s, bothSides))
                places.insert(PlaceName(s));
        // One the character can see now comes before a locked one, then one on its own map before any other.
        Spot const* best = nullptr;
        float bestDistance = 0.0f;
        for (auto const& [other, t] : *sObjectMgr->GetCreatureTemplates())
        {
            if (t.Name != asked->Name || t.SubName != asked->SubName || (other != entry && !counts(other)))
                continue;
            for (Spot const& s : SpotsOf(other))
            {
                std::optional<uint8> const stage = places.count(PlaceName(s)) ? StageOf(player, s, bothSides) : std::nullopt;
                if (!stage)
                    continue;
                float const distance = (s.map == player->GetMapId() ? player->GetExactDist2d(s.x, s.y) : 1000000.0f) + (Era::Locked(player, *stage) ? 10000000.0f : 0.0f);
                if (!best || distance < bestDistance)
                {
                    best = &s;
                    bestDistance = distance;
                }
            }
        }
        if (!best)
            return {};
        Index::SendPoi(player, best->map, best->x, best->y, asked->Name);
        return Index::WhereText(player, best->map, best->x, best->y, best->zone);
    }
}

void AddJournalTofuVendorGoods()
{
    // The three groups of a page's goods are long answers, asked once a session.
    Journal::RegisterCommand("VND", Handle, 4.0f);
}

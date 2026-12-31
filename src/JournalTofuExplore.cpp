/*
 * mod-forever-journal, Tofu Worldview fork: World's Exploration tab (key explore), server side. Addon side: addon/Journal/TofuExplore.lua and its map data, WorldMapData.lua.
 *
 * The places of each zone (table mod_forever_journal_tofu_place, made by tools/build_world_map.py) and which of them the characters have explored, by the core's own explored bits: characters.exploredZones, and the live character's from memory.
 *
 * In step with the stock exploration achievements: a zone is explored once ONE character has every place of the zone and every point its achievement asks for, by the core's own test (a point names a WorldMapOverlay row with up to four areas; any one of them before the first gap completes it). So a zone shown as explored never leaves its achievement open. Characters that only have it all between them leave it in progress (Chris, 2026-12-26).
 *
 *   EXP:<req>:<view>          -> EXPR:<req>:<zones>:<zones explored>:<the zone the player is in>, EXPD rows, EXPE
 *       <zone>,<places>,<most one character has>,<all the view's characters have together>,<points>,<most points one character has>,<achievement, 0 for none>,<state 0 unexplored, 1 in progress, 2 explored>,<era>,<that character>
 *   EXPZ:<req>:<zone>:<view>  -> EXPZR:<req>:<zone>:<rows>, EXPZD rows, EXPZE
 *       P,<area>,<1 the view found it>,<1 this character found it>,<1 the achievement asks for it>,<name>
 *       N,<Q quest giver, I inn, F flight master>,<entry>,<x x10>,<y x10>,<quests left>,<quests>,<name>        x, y: on the zone's map
 *   EXPT:<req>                -> EXPTR:<req>:<rows>, EXPTD rows, EXPTE: how to get about, the same for everyone; the addon asks once a session
 *       I,<journal instance>,<D dungeon, R raid>,<map>,<x>,<y>,<zone>,<era>,<name>                              an instance's way in
 *       T,<B boat, Z zeppelin, T tram, P portal>,<A, H, or N for both factions>,<1 it goes both ways>,<era>,<map>,<x>,<y>,<zone>,<map>,<x>,<y>,<zone>,<name>,<place>,<place>,<there>,<back>,<round>
 *       map, x, y: in the world, whole yards; the second map is -1 when only the zone it leads to is known. era: the later of its two ends'. there, back, round: a boat's or zeppelin's ride from the first place to the second, the one back, and the time until it leaves the same place again, in seconds; 0 for the rest
 *   view: C the character, A and H the account's characters of that faction, E the whole account
 *
 * Released under the MIT License.
 */

#include "Journal.h"
#include "JournalAccount.h"
#include "JournalShared.h"
#include "JournalSources.h"
#include "JournalTofu.h"
#include "JournalTofuSpawnEras.h"
#include "JournalTofuWorld.h"
#include "AchievementMgr.h"
#include "CreatureData.h"
#include "DBCStores.h"
#include "DatabaseEnv.h"
#include "Log.h"
#include "MapMgr.h"
#include "ObjectAccessor.h"
#include "ObjectMgr.h"
#include "Player.h"
#include "QueryCallback.h"
#include "QueryResult.h"
#include "ScriptMgr.h"
#include "SpellMgr.h"
#include "StringConvert.h"
#include "StringFormat.h"
#include "Tokenize.h"
#include "TransportMgr.h"
#include "WorldSession.h"
#include <algorithm>
#include <array>
#include <cmath>
#include <functional>
#include <map>
#include <memory>
#include <unordered_map>
#include <unordered_set>
#include <vector>

namespace
{
    using namespace Journal;

    using Bits = std::array<uint32, PLAYER_EXPLORED_ZONES_SIZE>;

    struct Pin
    {
        char kind = 'I';
        uint32 entry = 0;
        uint32 faction = 0;
        float x = 0.0f;
        float y = 0.0f;
        std::string name;
    };

    struct Zone
    {
        uint32 id = 0;
        uint8 era = 0;
        uint32 achievement = 0;
        std::vector<AreaTableEntry const*> places;
        std::vector<AreaTableEntry const*> all;                 // every area of the zone the game can mark explored, for Sync
        std::vector<std::vector<AreaTableEntry const*>> points; // each point's areas: any one completes it
        std::unordered_set<uint32> asked;                       // the areas in points
        std::vector<Pin> pins;                                  // inns and flight masters
    };

    // Written at startup, read on the world thread and in session callbacks.
    std::vector<Zone> sZones;
    std::unordered_map<uint32, std::size_t> sZoneOf;

    // A flight path that a side can use, and the stage its zone opens at.
    struct Stop
    {
        uint32 id = 0;
        uint8 era = 0;
        bool alliance = false;
        bool horde = false;
    };
    std::vector<Stop> sStops;
    std::unordered_set<uint32> sAchievements; // the exploration achievements, and those made of them alone

    // The test of AchievementMgr and Player::CheckAreaExploreAndOutdoor.
    bool Explored(Bits const& bits, AreaTableEntry const* area)
    {
        uint32 const at = area->exploreFlag / 32;
        return at < bits.size() && (bits[at] & (1u << (area->exploreFlag % 32)));
    }

    void LoadPoints()
    {
        std::map<uint32, std::vector<std::vector<AreaTableEntry const*>>> byAchievement;
        for (uint32 i = 0; i < sAchievementCriteriaStore.GetNumRows(); ++i)
        {
            AchievementCriteriaEntry const* c = sAchievementCriteriaStore.LookupEntry(i);
            if (!c || c->requiredType != ACHIEVEMENT_CRITERIA_TYPE_EXPLORE_AREA)
                continue;
            WorldMapOverlayEntry const* overlay = sWorldMapOverlayStore.LookupEntry(c->explore_area.areaReference);
            if (!overlay)
                continue;
            std::vector<AreaTableEntry const*> areas;
            for (uint32 areaId : overlay->areatableID)
            {
                AreaTableEntry const* area = sAreaTableStore.LookupEntry(areaId);
                if (!area) // as AchievementMgr: what follows a gap doesn't count
                    break;
                areas.push_back(area);
            }
            if (!areas.empty())
                byAchievement[c->referredAchievement].push_back(std::move(areas));
        }
        // Each achievement belongs to the zone most of its areas are in.
        for (auto& [achievement, points] : byAchievement)
        {
            std::map<uint32, uint32> count;
            for (auto const& areas : points)
                for (AreaTableEntry const* area : areas)
                    ++count[Shared::TopZone(area->ID)];
            auto most = std::max_element(count.begin(), count.end(), [](auto const& a, auto const& b) { return a.second < b.second; });
            auto zone = sZoneOf.find(most->first);
            if (zone == sZoneOf.end())
            {
                LOG_ERROR("module", "mod-forever-journal: Exploration: achievement {} is for zone {}, which has no places", achievement, most->first);
                continue;
            }
            Zone& z = sZones[zone->second];
            if (z.achievement)
            {
                LOG_ERROR("module", "mod-forever-journal: Exploration: zone {} has two exploration achievements, {} and {}", z.id, z.achievement, achievement);
                continue;
            }
            z.achievement = achievement;
            for (auto const& areas : points)
                for (AreaTableEntry const* area : areas)
                    z.asked.insert(area->ID);
            z.points = std::move(points);
        }
    }

    // For Sync: every area of the zones, the flight paths, and the exploration achievements. Reads terrain: only at startup.
    void LoadSync()
    {
        sStops.clear();
        sAchievements.clear();
        std::unordered_set<uint32> taken;
        for (Zone& z : sZones)
        {
            z.all = z.places;
            for (auto const& areas : z.points)
                z.all.insert(z.all.end(), areas.begin(), areas.end());
            for (AreaTableEntry const* area : z.all)
                taken.insert(area->ID);
        }
        for (AreaTableEntry const* area : sAreaTableStore)
            if (area->exploreFlag && !taken.count(area->ID))
                if (auto zone = sZoneOf.find(Shared::TopZone(area->ID)); zone != sZoneOf.end())
                    sZones[zone->second].all.push_back(area);
        for (TaxiNodesEntry const* node : sTaxiNodesStore)
        {
            uint32 const at = (node->ID - 1) / 32;
            uint32 const bit = 1u << ((node->ID - 1) % 32);
            if (at >= TaxiMaskSize || !(sTaxiNodesMask[at] & bit) || !Shared::IsOpenMap(node->map_id))
                continue;
            Stop stop;
            stop.id = node->ID;
            stop.alliance = (sAllianceTaxiNodesMask[at] & bit) != 0;
            stop.horde = (sHordeTaxiNodesMask[at] & bit) != 0;
            if (!stop.alliance && !stop.horde) // the Death Knights' own
                continue;
            stop.era = Era::Zone(node->map_id, Shared::ZoneAt(node->map_id, node->x, node->y, node->z));
            sStops.push_back(stop);
        }
        for (Zone const& z : sZones)
            if (z.achievement)
                sAchievements.insert(z.achievement);
        for (bool more = true; more;)
        {
            more = false;
            for (AchievementEntry const* ach : sAchievementStore)
            {
                if (sAchievements.count(ach->ID))
                    continue;
                AchievementCriteriaEntryList const* criteria = sAchievementMgr->GetAchievementCriteriaByAchievement(ach->ID);
                if (!criteria || criteria->empty() || !std::all_of(criteria->begin(), criteria->end(), [](AchievementCriteriaEntry const* c)
                    { return c->requiredType == ACHIEVEMENT_CRITERIA_TYPE_COMPLETE_ACHIEVEMENT && sAchievements.count(c->complete_achievement.linkedAchievement); }))
                    continue;
                sAchievements.insert(ach->ID);
                more = true;
            }
        }
        LOG_INFO("server.loading", ">> mod-forever-journal: {} flight paths and {} exploration achievements that Sync can copy", sStops.size(), sAchievements.size());
    }

    // Reads terrain for the zones of innkeepers and flight masters: only at startup.
    void LoadPins()
    {
        for (auto const& [spawnId, data] : sObjectMgr->GetAllCreatureData())
        {
            CreatureTemplate const* t = sObjectMgr->GetCreatureTemplate(data.id);
            if (!t || !(t->npcflag & (UNIT_NPC_FLAG_INNKEEPER | UNIT_NPC_FLAG_FLIGHTMASTER)) || !data.spawnMask || !(data.phaseMask & PHASEMASK_NORMAL))
                continue;
            if (data.mapid != 0 && data.mapid != 1 && data.mapid != 530 && data.mapid != 571)
                continue;
            auto zone = sZoneOf.find(Shared::TopZone(sMapMgr->GetZoneId(PHASEMASK_NORMAL, data.mapid, data.posX, data.posY, data.posZ)));
            if (zone == sZoneOf.end())
                continue;
            Pin pin;
            pin.kind = t->npcflag & UNIT_NPC_FLAG_FLIGHTMASTER ? 'F' : 'I';
            pin.entry = data.id;
            pin.faction = t->faction;
            pin.x = data.posX;
            pin.y = data.posY;
            pin.name = t->Name;
            std::vector<Pin>& pins = sZones[zone->second].pins;
            if (std::none_of(pins.begin(), pins.end(), [&pin](Pin const& p) { return p.entry == pin.entry; }))
                pins.push_back(std::move(pin));
        }
    }

    // ---- how to get about: instances, boats, zeppelins, the tram, and portals ----------------

    struct End
    {
        int32 map = -1; // -1: only the zone is known
        float x = 0.0f;
        float y = 0.0f;
        uint32 zone = 0;
        std::string place;
    };

    // EXPT's rows, made once at startup.
    std::vector<std::string> sTravel;

    std::string EndText(End const& e)
    {
        return Acore::StringFormat("{},{},{},{}", e.map, std::lround(e.x), std::lround(e.y), e.zone);
    }

    uint8 EraOf(End const& e)
    {
        AreaTableEntry const* zone = sAreaTableStore.LookupEntry(e.zone);
        return zone ? Era::Zone(zone->mapid, e.zone) : 0;
    }

    struct Ride
    {
        uint32 there = 0;
        uint32 back = 0;
        uint32 round = 0;
    };

    // The sailing times between a transport's two stops, by the timetable the core moves it on; all 0 when it has none.
    Ride RideOf(uint32 entry, std::array<TaxiPathNodeEntry const*, 2> const& stops)
    {
        TransportTemplate const* transport = sTransportMgr->GetTransportTemplate(entry);
        if (!transport || !transport->pathTime)
            return {};
        std::array<KeyFrame const*, 2> at{};
        for (KeyFrame const& frame : transport->keyFrames)
            for (std::size_t i = 0; i < 2; ++i)
                if (frame.Node == stops[i])
                    at[i] = &frame;
        if (!at[0] || !at[1])
            return {};
        uint32 const round = transport->pathTime;
        auto sail = [round](KeyFrame const* from, KeyFrame const* to) { return (to->ArriveTime + round - from->DepartureTime % round) % round / IN_MILLISECONDS; };
        return { sail(at[0], at[1]), sail(at[1], at[0]), round / IN_MILLISECONDS };
    }

    void AddRoute(char kind, char team, bool both, uint8 era, End const& from, End const& to, std::string const& name, Ride const& ride = {})
    {
        sTravel.push_back(Acore::StringFormat("T,{},{},{},{},{},{},{},{},{},{},{},{}", kind, team, both ? 1 : 0, uint32(std::max({ era, EraOf(from), EraOf(to) })), EndText(from), EndText(to),
            Escape(name, 40), Escape(from.place, 45), Escape(to.place, 45), ride.there, ride.back, ride.round));
    }

    // Reads terrain: only at startup.
    End EndAt(uint32 map, float x, float y, float z)
    {
        End e;
        e.map = int32(map);
        e.x = x;
        e.y = y;
        e.zone = Shared::TopZone(Shared::ZoneAt(map, x, y, z));
        return e;
    }

    // Where each instance is entered: the first area trigger on an open map that leads into it, else Map.dbc's spot, as the dungeon pages have it (PlaceEntrances in JournalIndex.cpp).
    uint32 LoadInstances()
    {
        std::map<uint32, End> doors;
        for (uint32 id = 1; id < 20000; ++id)
        {
            AreaTriggerTeleport const* leads = sObjectMgr->GetAreaTriggerTeleport(id);
            AreaTrigger const* at = leads ? sObjectMgr->GetAreaTrigger(id) : nullptr;
            if (at && Shared::IsOpenMap(at->map) && !doors.count(leads->target_mapId))
                doors.emplace(leads->target_mapId, EndAt(at->map, at->x, at->y, at->z));
        }
        uint32 count = 0;
        for (MapEntry const* map : sMapStore)
        {
            Index::Place place;
            if (!map->IsDungeon() || !Index::FindInstanceOnMap(map->MapID, place))
                continue;
            auto door = doors.find(map->MapID);
            if (door == doors.end())
            {
                int32 outside = -1;
                float x = 0.0f, y = 0.0f;
                if (!map->GetEntrancePos(outside, x, y) || outside < 0 || (x == 0.0f && y == 0.0f))
                    continue;
                door = doors.emplace(map->MapID, EndAt(uint32(outside), x, y, 0.0f)).first;
            }
            sTravel.push_back(Acore::StringFormat("I,{},{},{},{},{}", place.instance, map->IsRaid() ? 'R' : 'D', EndText(door->second),
                uint32(std::max(Index::MapEra(map->MapID), EraOf(door->second))), Escape(place.name, 60)));
            ++count;
        }
        return count;
    }

    // The zone a stop of the transports table is in by its text ("Booty Bay, Stranglethorn Vale", "Stormwind Harbor"), 0 when no zone of the map is named there.
    uint32 ZoneNamed(std::string const& place)
    {
        std::size_t const comma = place.rfind(", ");
        std::string const zone = comma == std::string::npos ? "" : place.substr(comma + 2);
        std::string const first = place.substr(0, place.find(' ')) + " ";
        for (Zone const& z : sZones)
        {
            std::string const name = Index::AreaName(z.id);
            if (zone.empty() ? name.compare(0, first.size(), first) == 0 : name == zone)
                return z.id;
        }
        return 0;
    }

    bool InZone(End const& e, uint32 zone)
    {
        AreaTableEntry const* area = sAreaTableStore.LookupEntry(zone);
        if (!area || int32(area->mapid) != e.map)
            return false;
        float x = e.x, y = e.y;
        Map2ZoneCoordinates(x, y, zone);
        return x >= 0.0f && x <= 100.0f && y >= 0.0f && y <= 100.0f;
    }

    // Boats and zeppelins with two places to get on and off. Their names in the transports table read "<place> and <place> (Boat, Alliance ("<name>"))"; the ones that only sail a circle, and the gunships, stop nowhere for long.
    uint32 LoadTransports()
    {
        uint32 count = 0;
        QueryResult result = WorldDatabase.Query("SELECT `entry`, `name` FROM `transports` ORDER BY `entry`");
        if (!result)
            return 0;
        do
        {
            Field* f = result->Fetch();
            GameObjectTemplate const* go = sObjectMgr->GetGameObjectTemplate(f[0].Get<uint32>());
            std::string const text = f[1].Get<std::string>();
            std::size_t const middle = text.find(" and "), bracket = text.find(" (");
            if (!go || go->type != GAMEOBJECT_TYPE_MO_TRANSPORT || go->moTransport.taxiPathId >= sTaxiPathNodesByPath.size() || middle == std::string::npos || bracket == std::string::npos || middle > bracket)
                continue;
            std::vector<End> stops;
            std::vector<TaxiPathNodeEntry const*> nodes;
            for (TaxiPathNodeEntry const* node : sTaxiPathNodesByPath[go->moTransport.taxiPathId])
                if (node && node->actionFlag == 2 && node->delay >= 30)
                {
                    stops.push_back(EndAt(node->mapid, node->x, node->y, node->z));
                    nodes.push_back(node);
                }
            if (stops.size() != 2 || (stops[0].map == stops[1].map && std::hypot(stops[0].x - stops[1].x, stops[0].y - stops[1].y) < 100.0f))
                continue;
            std::string const places[2] = { text.substr(0, middle), text.substr(middle + 5, bracket - middle - 5) };
            uint32 const zones[2] = { ZoneNamed(places[0]), ZoneNamed(places[1]) };
            // The text and the path don't always start at the same end.
            int const straight = int(InZone(stops[0], zones[0])) + int(InZone(stops[1], zones[1]));
            int const turned = int(InZone(stops[0], zones[1])) + int(InZone(stops[1], zones[0]));
            for (std::size_t i = 0; i < 2; ++i)
            {
                std::size_t const at = turned > straight ? 1 - i : i;
                stops[i].place = places[at];
                if (zones[at])
                    stops[i].zone = zones[at];
            }
            std::string const about = text.substr(bracket);
            std::size_t const quote = about.find('"'), end = about.rfind('"');
            char const team = about.find("Alliance") != std::string::npos ? 'A' : about.find("Horde") != std::string::npos ? 'H' : 'N';
            AddRoute(about.find("Zeppelin") != std::string::npos ? 'Z' : 'B', team, true, 0, stops[0], stops[1], quote < end ? about.substr(quote + 1, end - quote - 1) : go->name, RideOf(go->entry, { nodes[0], nodes[1] }));
            ++count;
        } while (result->NextRow());
        return count;
    }

    // The portals that stand in the world for good, by their object: whose they are, the zone they lead to, and its place when the zone's name says too little. Others of the game (a quest's, one inside a city, one of a phase) are left out.
    struct Portal
    {
        uint32 entry;
        char team;
        uint32 zone;
        char const* place = "";
    };
    constexpr Portal PORTALS[] =
    {
        // Dalaran
        { 190960, 'A', 1519 }, { 191008, 'A', 1537 }, { 191006, 'A', 1657 }, { 191007, 'A', 3557 }, { 191013, 'A', 3703 },
        { 191009, 'H', 1637 }, { 191011, 'H', 1638 }, { 191012, 'H', 1497 }, { 191010, 'H', 3487 }, { 191014, 'H', 3703 },
        { 193604, 'N', 440, "Caverns of Time" }, { 193772, 'N', 4197 },
        // Shattrath
        { 183325, 'A', 1519 }, { 183322, 'A', 1537 }, { 183317, 'A', 1657 }, { 183321, 'A', 3557 },
        { 183323, 'H', 1637 }, { 183326, 'H', 1638 }, { 183327, 'H', 1497 }, { 183324, 'H', 3487 },
        { 187056, 'N', 4080 },
        // the Stair of Destiny, and the capitals' to the Blasted Lands
        { 195139, 'A', 1519 }, { 195140, 'H', 1637 }, { 195141, 'A', 4 }, { 195142, 'H', 4 },
        // the Orbs of Translocation of Silvermoon and the Ruins of Lordaeron
        { 184502, 'H', 1497 }, { 184503, 'H', 3487 },
    };

    // Two area triggers, each of which leads to the other's side.
    struct Passage
    {
        char kind;
        char team;
        uint32 first;
        uint32 second;
        char const* name;
    };
    constexpr Passage PASSAGES[] =
    {
        { 'P', 'N', 4354, 4352, "The Dark Portal" },
        { 'P', 'A', 527, 542, "Darnassus and Rut'theran Village" },
        { 'T', 'A', 2173, 2175, "Deeprun Tram" },
    };

    uint32 LoadPortals()
    {
        uint32 count = 0;
        std::unordered_set<uint32> found;
        for (auto const& [spawnId, data] : sObjectMgr->GetAllGOData())
        {
            auto portal = std::find_if(std::begin(PORTALS), std::end(PORTALS), [&data = data](Portal const& p) { return p.entry == data.id; });
            GameObjectTemplate const* go = portal != std::end(PORTALS) ? sObjectMgr->GetGameObjectTemplate(data.id) : nullptr;
            if (!go || !data.spawnMask || !(data.phaseMask & PHASEMASK_NORMAL) || !Shared::IsOpenMap(data.mapid))
                continue;
            End const from = EndAt(data.mapid, data.posX, data.posY, data.posZ);
            End to;
            to.zone = portal->zone;
            to.place = portal->place;
            uint32 const spell = go->type == GAMEOBJECT_TYPE_SPELLCASTER ? go->spellcaster.spellId : go->type == GAMEOBJECT_TYPE_GOOBER ? go->goober.spellId : 0;
            for (uint8 i = 0; i < MAX_SPELL_EFFECTS && to.map < 0; ++i)
                if (SpellTargetPosition const* at = sSpellMgr->GetSpellTargetPosition(spell, SpellEffIndex(i)))
                {
                    to.map = int32(at->target_mapId);
                    to.x = at->target_X;
                    to.y = at->target_Y;
                }
            AddRoute('P', portal->team, false, Quests::SpawnEras(data.ScriptId ? data.ScriptId : go->ScriptId).first, from, to, "");
            found.insert(data.id);
            ++count;
        }
        for (Portal const& p : PORTALS)
            if (!found.count(p.entry))
                LOG_WARN("module", "mod-forever-journal: Exploration: portal {} has no spawn", p.entry);
        for (Passage const& p : PASSAGES)
        {
            AreaTrigger const* first = sObjectMgr->GetAreaTrigger(p.first);
            AreaTrigger const* second = sObjectMgr->GetAreaTrigger(p.second);
            if (!first || !second)
            {
                LOG_WARN("module", "mod-forever-journal: Exploration: area trigger {} or {} is missing", p.first, p.second);
                continue;
            }
            AddRoute(p.kind, p.team, true, 0, EndAt(first->map, first->x, first->y, first->z), EndAt(second->map, second->x, second->y, second->z), p.name);
            ++count;
        }
        return count;
    }

    // After the zones: it looks their names up.
    void LoadTravel()
    {
        sTravel.clear();
        uint32 const instances = LoadInstances(), transports = LoadTransports(), portals = LoadPortals();
        LOG_INFO("server.loading", ">> mod-forever-journal: {} instances, {} boats and zeppelins, and {} portals on the Exploration map", instances, transports, portals);
    }

    void Build()
    {
        sZones.clear();
        sZoneOf.clear();
        std::size_t places = 0;
        if (QueryResult result = WorldDatabase.Query("SELECT `Area`, `Zone` FROM `mod_forever_journal_tofu_place` ORDER BY `Zone`, `Area`"))
        {
            do
            {
                Field* f = result->Fetch();
                uint32 const areaId = f[0].Get<uint32>();
                uint32 const zoneId = f[1].Get<uint32>();
                AreaTableEntry const* area = sAreaTableStore.LookupEntry(areaId);
                AreaTableEntry const* home = sAreaTableStore.LookupEntry(zoneId);
                if (!area || !home)
                {
                    LOG_ERROR("sql.sql", "mod-forever-journal: Exploration: place {} of zone {} is not in AreaTable.dbc", areaId, zoneId);
                    continue;
                }
                auto [itr, inserted] = sZoneOf.emplace(zoneId, sZones.size());
                if (inserted)
                {
                    Zone z;
                    z.id = zoneId;
                    z.era = Era::Zone(home->mapid, zoneId);
                    sZones.push_back(std::move(z));
                }
                sZones[itr->second].places.push_back(area);
                ++places;
            } while (result->NextRow());
        }
        LoadPoints();
        LoadPins();
        LoadSync();
        LOG_INFO("server.loading", ">> mod-forever-journal: {} places in {} zones on the Exploration map", places, sZones.size());
        LoadTravel();
    }

    // ---- what the characters explored ----------------------------------------------------------

    struct Explorer
    {
        std::string name;
        bool viewer = false;
        Bits bits{};
    };

    struct Look
    {
        Player* player = nullptr;
        Account::View view = Account::View::CHARACTER;
        Account::Snapshot snapshot; // the roster, and the quests when they were asked for
        std::vector<Explorer> explorers;
    };

    Bits BitsOf(Player* player)
    {
        Bits bits{};
        for (std::size_t i = 0; i < bits.size(); ++i)
            bits[i] = player->GetUInt32Value(PLAYER_EXPLORED_ZONES_1 + i);
        return bits;
    }

    Bits BitsFrom(std::string const& text)
    {
        Bits bits{};
        std::size_t i = 0;
        for (std::string_view token : Acore::Tokenize(text, ' ', false))
        {
            if (i >= bits.size())
                break;
            bits[i++] = Acore::StringTo<uint32>(token).value_or(0);
        }
        return bits;
    }

    // Reads who the view is and what each of them explored, then calls answer on the viewer's session.
    void WithLook(Player* player, char letter, bool quests, std::function<void(Look const&)> answer)
    {
        Account::View const view = Account::ViewFromLetter(letter, Account::View::CHARACTER);
        Account::Request request;
        if (quests)
            request.emplace_back(Account::KIND_QUEST, std::vector<uint32>());
        Account::Load(player, std::move(request), [view, answer = std::move(answer)](Player* viewer, Account::Snapshot const& snapshot)
        {
            if (!viewer)
                return;
            auto look = std::make_shared<Look>();
            look->player = viewer;
            look->view = view;
            look->snapshot = snapshot;
            uint32 const me = viewer->GetGUID().GetCounter();
            std::string others;
            for (Account::Character const& c : snapshot.characters)
            {
                if (!snapshot.InView(c.guid, view))
                    continue;
                // Whoever is in the world knows more than the database does; their fields are only read on their own thread, so an online altbot is read from the database as of its last save.
                if (c.guid == me)
                    look->explorers.push_back({ c.name, true, BitsOf(viewer) });
                else
                    others += (others.empty() ? "" : ",") + std::to_string(c.guid);
            }
            if (others.empty())
            {
                answer(*look);
                return;
            }
            WorldSession* session = viewer->GetSession();
            ObjectGuid const guid = viewer->GetGUID();
            session->GetQueryProcessor().AddCallback(CharacterDatabase.AsyncQuery("SELECT `name`, `exploredZones` FROM `characters` WHERE `guid` IN (" + others + ")")
                .WithCallback([session, guid, look, answer](QueryResult result)
                {
                    Player* still = session->GetPlayer();
                    if (!still || still->GetGUID() != guid)
                        return;
                    look->player = still;
                    if (result)
                    {
                        do
                        {
                            Field* f = result->Fetch();
                            look->explorers.push_back({ f[0].Get<std::string>(), false, BitsFrom(f[1].Get<std::string>()) });
                        } while (result->NextRow());
                    }
                    answer(*look);
                }));
        });
    }

    struct Standing
    {
        uint32 best = 0;       // the most places one character has
        uint32 together = 0;   // that the view's characters have between them
        uint32 bestPoints = 0; // the points of that character
        uint8 state = 0;
        std::string who;
    };

    // How much of a zone somebody explored: the places, and the points of its achievement.
    std::pair<uint32, uint32> ExploredOf(Bits const& bits, Zone const& z)
    {
        uint32 places = 0, points = 0;
        for (AreaTableEntry const* area : z.places)
            places += Explored(bits, area) ? 1 : 0;
        for (auto const& areas : z.points)
            points += std::any_of(areas.begin(), areas.end(), [&bits](AreaTableEntry const* area) { return Explored(bits, area); }) ? 1 : 0;
        return { places, points };
    }

    Standing StandingOf(Look const& look, Zone const& z)
    {
        Standing s;
        for (AreaTableEntry const* area : z.places)
            if (std::any_of(look.explorers.begin(), look.explorers.end(), [area](Explorer const& e) { return Explored(e.bits, area); }))
                ++s.together;
        uint32 most = 0;
        for (Explorer const& e : look.explorers)
        {
            auto const [places, points] = ExploredOf(e.bits, z);
            if (places + points > most)
            {
                most = places + points;
                s.best = places;
                s.bestPoints = points;
                s.who = e.name;
            }
        }
        if (most && s.best == z.places.size() && s.bestPoints == z.points.size())
            s.state = 2;
        else if (most || s.together)
            s.state = 1;
        return s;
    }

    // ---- requests --------------------------------------------------------------------------------

    char LetterAt(std::vector<std::string_view> const& args, std::size_t at)
    {
        return args.size() > at && !args[at].empty() ? args[at].front() : 'C';
    }

    void HandleWorld(Player* player, std::string const& req, std::vector<std::string_view> const& args)
    {
        WithLook(player, LetterAt(args, 2), false, [req](Look const& look)
        {
            std::vector<std::string> rows;
            uint32 explored = 0;
            for (Zone const& z : sZones)
            {
                Standing s = StandingOf(look, z);
                explored += s.state == 2 ? 1 : 0;
                rows.push_back(Acore::StringFormat("{},{},{},{},{},{},{},{},{},{}", z.id, z.places.size(), s.best, s.together, z.points.size(), s.bestPoints,
                    z.achievement, uint32(s.state), uint32(z.era), s.who.empty() ? std::string("-") : Escape(s.who, 20)));
            }
            Send(look.player, Acore::StringFormat("EXPR:{}:{}:{}:{}", req, sZones.size(), explored, Shared::TopZone(look.player->GetZoneId())));
            SendRows(look.player, "EXPD:" + req, rows);
            Send(look.player, "EXPE:" + req);
        });
    }

    std::string PinRow(char kind, uint32 entry, uint32 zone, float x, float y, uint32 left, uint32 total, std::string const& name)
    {
        float zx = x, zy = y;
        if (zone == 4395) // Dalaran has no box in WorldMapArea.dbc: its streets' is DungeonMap.dbc 27's
        {
            zx = (1052.51f - y) / (1052.51f - 222.495f) * 100.0f;
            zy = (6066.67f - x) / (6066.67f - 5513.33f) * 100.0f;
        }
        else
            Map2ZoneCoordinates(zx, zy, zone);
        if (!(zx >= 0.0f && zx <= 100.0f && zy >= 0.0f && zy <= 100.0f))
            return "";
        return Acore::StringFormat("N,{},{},{},{},{},{},{}", kind, entry, std::lround(zx * 10.0f), std::lround(zy * 10.0f), left, total, Escape(name, 40));
    }

    // Whether an innkeeper or flight master serves someone of the view: not hostile to its faction.
    bool Serves(Look const& look, uint32 factionTemplate)
    {
        FactionTemplateEntry const* ft = sFactionTemplateStore.LookupEntry(factionTemplate);
        if (!ft || look.view == Account::View::ACCOUNT)
            return true;
        bool const horde = look.view == Account::View::HORDE || (look.view == Account::View::CHARACTER && look.player->GetTeamId(true) == TEAM_HORDE);
        return !(horde ? ft->IsHostileToHordePlayers() : ft->IsHostileToAlliancePlayers());
    }

    void HandleZone(Player* player, std::string const& req, std::vector<std::string_view> const& args)
    {
        uint32 zoneId = 0;
        auto itr = args.size() > 2 && ParseUInt(args[2], zoneId) ? sZoneOf.find(zoneId) : sZoneOf.end();
        if (itr == sZoneOf.end())
        {
            SendError(player, req, "bad");
            return;
        }
        std::size_t const index = itr->second;
        WithLook(player, LetterAt(args, 3), true, [req, index](Look const& look)
        {
            Zone const& z = sZones[index];
            std::vector<std::string> rows;
            for (AreaTableEntry const* area : z.places)
            {
                bool found = false, mine = Explored(BitsOf(look.player), area);
                for (Explorer const& e : look.explorers)
                    found = found || Explored(e.bits, area);
                rows.push_back(Acore::StringFormat("P,{},{},{},{},{}", area->ID, found ? 1 : 0, mine ? 1 : 0, z.asked.count(area->ID) ? 1 : 0,
                    Escape(Index::AreaName(area->ID), 60)));
            }
            for (Quests::GiverPin const& g : Quests::GiversIn(look.player, look.view, look.snapshot, z.id))
                if (std::string row = PinRow('Q', g.entry, z.id, g.x, g.y, g.left, g.total, g.name); !row.empty())
                    rows.push_back(std::move(row));
            for (Pin const& p : z.pins)
                if (Serves(look, p.faction))
                    if (std::string row = PinRow(p.kind, p.entry, z.id, p.x, p.y, 0, 0, p.name); !row.empty())
                        rows.push_back(std::move(row));
            Send(look.player, Acore::StringFormat("EXPZR:{}:{}:{}", req, z.id, rows.size()));
            SendRows(look.player, "EXPZD:" + req, rows);
            Send(look.player, "EXPZE:" + req);
        });
    }

    void HandleTravel(Player* player, std::string const& req)
    {
        Send(player, Acore::StringFormat("EXPTR:{}:{}", req, sTravel.size()));
        SendRows(player, "EXPTD:" + req, sTravel);
        Send(player, "EXPTE:" + req);
    }

    void HandleCommand(Player* player, std::string_view command, std::string const& req, std::vector<std::string_view> const& args)
    {
        if (!GetConfig().enabled || sZones.empty())
        {
            SendError(player, req, "unknown");
            return;
        }
        if (command == "EXP")
            HandleWorld(player, req, args);
        else if (command == "EXPZ")
            HandleZone(player, req, args);
        else if (command == "EXPT")
            HandleTravel(player, req);
        else
            SendError(player, req, "unknown");
    }

    class JournalTofuExploreWorld : public WorldScript
    {
    public:
        JournalTofuExploreWorld() : WorldScript("JournalTofuExploreWorld", { WORLDHOOK_ON_STARTUP }) { }

        void OnStartup() override
        {
            if (GetConfig().enabled)
                Build();
        }
    };

    // Somebody of the account, for Sync.
    struct Traveler
    {
        Bits bits{};
        TaxiMask taxi{};
        bool sameSide = false;
    };

    Explore::Known KnownFrom(Player* player, std::vector<Traveler> const& others)
    {
        Explore::Known out;
        Bits const mine = BitsOf(player);
        for (Zone const& z : sZones)
        {
            // Whoever has the most of it; the character itself when nobody has more.
            auto const own = ExploredOf(mine, z);
            uint32 most = own.first + own.second;
            Traveler const* best = nullptr;
            for (Traveler const& t : others)
                if (auto const has = ExploredOf(t.bits, z); has.first + has.second > most)
                {
                    most = has.first + has.second;
                    best = &t;
                }
            if (!best)
                continue;
            uint32 places = 0;
            for (AreaTableEntry const* area : z.places)
                places += Explored(best->bits, area) && !Explored(mine, area) ? 1 : 0;
            if (Era::On() && Era::Locked(player, z.era))
            {
                out.heldPlaces += places;
                continue;
            }
            out.places += places;
            for (AreaTableEntry const* area : z.all)
                if (Explored(best->bits, area) && !Explored(mine, area))
                    out.areas.push_back(area->ID);
        }
        bool const horde = player->GetTeamId(true) == TEAM_HORDE;
        for (Stop const& s : sStops)
        {
            uint32 const at = (s.id - 1) / 32;
            uint32 const bit = 1u << ((s.id - 1) % 32);
            if (!(horde ? s.horde : s.alliance) || player->m_taxi.IsTaximaskNodeKnown(s.id))
                continue;
            if (std::none_of(others.begin(), others.end(), [at, bit](Traveler const& t) { return t.sameSide && (t.taxi[at] & bit); }))
                continue;
            if (Era::On() && Era::Locked(player, s.era))
                ++out.heldStops;
            else
                out.stops.push_back(s.id);
        }
        return out;
    }
}

void Journal::Explore::Load(Player* player, Account::Snapshot const& snapshot, std::function<void(Player*, Known const&)> answer)
{
    uint32 const me = player->GetGUID().GetCounter();
    uint8 const side = player->GetTeamId(true);
    std::string others;
    auto sideOf = std::make_shared<std::unordered_map<uint32, bool>>();
    for (Account::Character const& c : snapshot.characters)
    {
        if (c.guid == me)
            continue;
        others += (others.empty() ? "" : ",") + std::to_string(c.guid);
        sideOf->emplace(c.guid, c.team == side);
    }
    if (others.empty())
    {
        answer(player, {});
        return;
    }
    WorldSession* session = player->GetSession();
    session->GetQueryProcessor().AddCallback(CharacterDatabase.AsyncQuery("SELECT `guid`, `exploredZones`, `taximask` FROM `characters` WHERE `guid` IN (" + others + ")")
        .WithCallback([session, guid = player->GetGUID(), sideOf, answer = std::move(answer)](QueryResult result)
        {
            Player* still = session->GetPlayer();
            if (!still || still->GetGUID() != guid)
                return;
            std::vector<Traveler> travelers;
            if (result)
            {
                do
                {
                    Field* f = result->Fetch();
                    Traveler t;
                    t.bits = BitsFrom(f[1].Get<std::string>());
                    std::string const mask = f[2].Get<std::string>();
                    std::size_t i = 0;
                    for (std::string_view token : Acore::Tokenize(mask, ' ', false))
                    {
                        if (i >= t.taxi.size())
                            break;
                        t.taxi[i++] = Acore::StringTo<uint32>(token).value_or(0);
                    }
                    t.sameSide = (*sideOf)[f[0].Get<uint32>()];
                    travelers.push_back(std::move(t));
                } while (result->NextRow());
            }
            answer(still, KnownFrom(still, travelers));
        }));
}

void Journal::Explore::Give(Player* player, Known const& known)
{
    for (uint32 id : known.areas)
        if (AreaTableEntry const* area = sAreaTableStore.LookupEntry(id); area && area->exploreFlag / 32 < PLAYER_EXPLORED_ZONES_SIZE)
            player->SetFlag(PLAYER_EXPLORED_ZONES_1 + area->exploreFlag / 32, 1u << (area->exploreFlag % 32));
    // The core looks at these criteria only when it marks an area itself, so without this a zone finished later would never complete its achievement.
    for (uint32 id : known.areas)
        player->UpdateAchievementCriteria(ACHIEVEMENT_CRITERIA_TYPE_EXPLORE_AREA, id);
    for (uint32 id : known.stops)
        player->m_taxi.SetTaximaskNode(id);
}

bool Journal::Explore::IsAchievement(uint32 achievement)
{
    return sAchievements.count(achievement) != 0;
}

void AddJournalTofuExplore()
{
    Journal::RegisterCommand("EXP", HandleCommand, 2.0f);
    new JournalTofuExploreWorld();
}

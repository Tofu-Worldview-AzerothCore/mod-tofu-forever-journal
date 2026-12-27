/*
 * Tofu Worldview fork: where a quest is done and who takes it back, for the map on the Quests page (addon/Journal/TofuQuestMap.lua). Registered command QAR, cost 1:
 *
 *   QAR:<req>:<quest>          -> QARR:<req>:<quest>:<rows>, QARD rows, QARE
 *       E,<index>,<kind C/G>,<entry>,<map>,<zone>,<area>,<x>,<y>,<here 0/1>,<name>,<subzone>,<place>   who takes it back; x and y in tenths of a percent of the zone's map, -1 off it; here: on the player's map
 *       A,<what>,<map>,<zone>,<here 0/1>,<x_y_x_y...>   an area where an objective is done, by its corners in tenths of a percent of the zone's map; one corner is a spot
 *       S,<the fields of A>      a spawn of what to kill or use, for an objective the data has no area of
 *       N,<what>,<name>          the objective is done inside this instance
 *   QARM:<req>:<quest>:<which> -> QARMR:<req>:<ok, far, or none>:<where>, QARME   a map flag on E<index>, or on the nearest area of a <what>; far: it is on another map, which a flag can't show
 *
 * what: K<creature, or -object>, I<item>, or O for anything else (a place to reach).
 *
 * The areas are the client's own quest data (quest_poi and quest_poi_points), which the stock map draws for quests in the log. Everything else is worked out once at startup, while the map files may be read for zones.
 */

#include "Journal.h"
#include "JournalTofu.h"
#include "JournalTofuWorld.h"
#include "CreatureData.h"
#include "DBCFileLoader.h"
#include "DBCStores.h"
#include "GameObject.h"
#include "Log.h"
#include "MapMgr.h"
#include "ObjectMgr.h"
#include "Player.h"
#include "QuestDef.h"
#include "ScriptMgr.h"
#include "StringFormat.h"
#include "Timer.h"
#include "World.h"
#include <algorithm>
#include <cmath>
#include <string>
#include <unordered_map>
#include <unordered_set>
#include <utility>
#include <vector>

namespace
{
    using namespace Journal;

    constexpr std::size_t MAX_ENDERS = 4;
    constexpr std::size_t MAX_SPAWNS = 25; // of one target
    constexpr uint32 DALARAN = 4395;

    struct Spot
    {
        uint32 map = 0;
        float x = 0.0f;
        float y = 0.0f;
        uint32 zone = 0; // 0 in instances
        uint32 area = 0;
        bool placed = false;
    };

    struct Ender
    {
        char kind = 'C';
        uint32 entry = 0;
        std::string name;
        Spot spot;
    };

    // An area of the client's quest data, or a spawn of a target.
    struct Work
    {
        std::string what;
        uint32 map = 0;
        uint32 zone = 0;
        std::vector<std::pair<float, float>> corners;
        bool spawn = false;

        std::pair<float, float> Middle() const
        {
            float x = 0.0f, y = 0.0f;
            for (auto const& [cx, cy] : corners)
            {
                x += cx;
                y += cy;
            }
            return { x / corners.size(), y / corners.size() };
        }
    };

    std::unordered_map<uint32, std::vector<Ender>> sEnders;  // quest -> who takes it back
    std::unordered_map<int32, std::vector<Spot>> sTargets;   // creature, or -object, of an objective without an area -> its spawns
    std::unordered_map<uint32, uint32> sMapAreas;            // WorldMapArea.dbc ID -> its zone

    uint32 TopZone(uint32 areaId)
    {
        AreaTableEntry const* area = areaId ? sAreaTableStore.LookupEntry(areaId) : nullptr;
        for (uint8 i = 0; area && area->zone && i < 4; ++i)
            if (AreaTableEntry const* parent = sAreaTableStore.LookupEntry(area->zone))
                area = parent;
            else
                break;
        return area ? area->ID : 0;
    }

    // Startup only: it reads the map files.
    void FindZone(Spot& spot, float z)
    {
        static uint32 read = 0;
        MapEntry const* entry = sMapStore.LookupEntry(spot.map);
        if (!entry || entry->Instanceable())
            return;
        uint32 zone = 0;
        sMapMgr->GetZoneAndAreaId(PHASEMASK_NORMAL, zone, spot.area, spot.map, spot.x, spot.y, z);
        spot.zone = TopZone(zone);
        if (++read % 50 == 0)
            ++World::m_worldLoopCounter; // the freeze detector watches this
    }

    // Which objective an area is of. The index is the client's: 0 to 3 creatures and objects, then the items.
    std::string WhatOf(Quest const* q, int32 objective)
    {
        if (objective >= 0 && objective < QUEST_OBJECTIVES_COUNT && q->RequiredNpcOrGo[objective])
            return "K" + std::to_string(q->RequiredNpcOrGo[objective]);
        int32 const item = objective - QUEST_OBJECTIVES_COUNT;
        if (item >= 0 && item < QUEST_ITEM_OBJECTIVES_COUNT && q->RequiredItemId[item])
            return "I" + std::to_string(q->RequiredItemId[item]);
        return "O";
    }

    void LoadMapAreas()
    {
        // The core keeps WorldMapArea.dbc by zone, without the IDs quest_poi names.
        constexpr uint32 COLUMNS = 11, ID = 0, AREA = 2;
        std::string const path = sWorld->GetDataPath() + "dbc/WorldMapArea.dbc";
        std::string const format(COLUMNS, 'i');
        DBCFileLoader file;
        if (!file.Load(path.c_str(), format.c_str()) || file.GetCols() != COLUMNS)
        {
            LOG_ERROR("module", "mod-forever-journal: can't read {}; the Quests page shows no quest areas", path);
            return;
        }
        for (uint32 i = 0; i < file.GetNumRows(); ++i)
            sMapAreas[file.getRecord(i).getUInt(ID)] = TopZone(file.getRecord(i).getUInt(AREA));
    }

    void LoadEnders()
    {
        std::unordered_map<uint32, Spot> creatures, objects;
        for (auto const& [entry, quest] : *sObjectMgr->GetCreatureQuestInvolvedRelationMap())
            if (CreatureTemplate const* t = sObjectMgr->GetCreatureTemplate(entry))
            {
                creatures.emplace(entry, Spot());
                sEnders[quest].push_back({ 'C', entry, t->Name, Spot() });
            }
        for (auto const& [entry, quest] : *sObjectMgr->GetGOQuestInvolvedRelationMap())
            if (GameObjectTemplate const* t = sObjectMgr->GetGameObjectTemplate(entry))
            {
                objects.emplace(entry, Spot());
                sEnders[quest].push_back({ 'G', entry, t->name, Spot() });
            }

        // Of several spawns: one in the normal phase on an open map, of the earliest era.
        auto choose = [](auto const& spawns, std::unordered_map<uint32, Spot>& wanted)
        {
            std::unordered_map<uint32, std::pair<uint32, float>> best; // entry -> score, height
            for (auto const& [spawnId, data] : spawns)
            {
                auto itr = wanted.find(data.id);
                if (itr == wanted.end())
                    continue;
                MapEntry const* map = sMapStore.LookupEntry(data.mapid);
                uint32 const score = ((data.phaseMask & PHASEMASK_NORMAL) ? 0u : 1000u) + (map && !map->Instanceable() ? 0u : 100u) + Index::MapEra(data.mapid);
                auto [b, isNew] = best.emplace(data.id, std::make_pair(score, data.posZ));
                if (!isNew && score >= b->second.first)
                    continue;
                b->second = { score, data.posZ };
                Spot& spot = itr->second;
                spot.map = data.mapid;
                spot.x = data.posX;
                spot.y = data.posY;
                spot.placed = true;
            }
            for (auto& [entry, spot] : wanted)
                if (spot.placed)
                    FindZone(spot, best[entry].second);
        };
        choose(sObjectMgr->GetAllCreatureData(), creatures);
        choose(sObjectMgr->GetAllGOData(), objects);

        for (auto& [quest, enders] : sEnders)
        {
            for (Ender& e : enders)
                e.spot = e.kind == 'C' ? creatures[e.entry] : objects[e.entry];
            std::stable_sort(enders.begin(), enders.end(), [](Ender const& a, Ender const& b) { return a.spot.placed && !b.spot.placed; });
            if (enders.size() > MAX_ENDERS)
                enders.resize(MAX_ENDERS);
            // Without a spawn: the spot the client's quest data has for the turn-in.
            if (enders.front().spot.placed)
                continue;
            if (QuestPOIVector const* areas = sObjectMgr->GetQuestPOIVector(quest))
                for (QuestPOI const& poi : *areas)
                    if (poi.ObjectiveIndex == -1 && !poi.points.empty())
                    {
                        Spot& spot = enders.front().spot;
                        spot.map = poi.MapId;
                        spot.x = float(poi.points.front().x);
                        spot.y = float(poi.points.front().y);
                        if (auto itr = sMapAreas.find(poi.AreaId); itr != sMapAreas.end())
                            spot.zone = spot.area = itr->second;
                        spot.placed = true;
                        break;
                    }
        }
    }

    void LoadTargets()
    {
        for (auto const& [questId, q] : sObjectMgr->GetQuestTemplates())
        {
            std::unordered_set<std::string> known;
            if (QuestPOIVector const* areas = sObjectMgr->GetQuestPOIVector(questId))
                for (QuestPOI const& poi : *areas)
                    if (poi.ObjectiveIndex >= 0)
                        known.insert(WhatOf(q, poi.ObjectiveIndex));
            for (uint8 i = 0; i < QUEST_OBJECTIVES_COUNT; ++i)
                if (q->RequiredNpcOrGo[i] && !known.count(WhatOf(q, i)))
                    sTargets.emplace(q->RequiredNpcOrGo[i], std::vector<Spot>());
        }
        auto collect = [](auto const& spawns, int32 sign)
        {
            for (auto const& [spawnId, data] : spawns)
            {
                auto itr = sTargets.find(int32(data.id) * sign);
                if (itr == sTargets.end() || itr->second.size() >= MAX_SPAWNS || !(data.phaseMask & PHASEMASK_NORMAL))
                    continue;
                Spot spot;
                spot.map = data.mapid;
                spot.x = data.posX;
                spot.y = data.posY;
                spot.placed = true;
                FindZone(spot, data.posZ);
                itr->second.push_back(spot);
            }
        };
        collect(sObjectMgr->GetAllCreatureData(), 1);
        collect(sObjectMgr->GetAllGOData(), -1);
    }

    // A spot in percent of its zone's map, which it may lie off; false for a zone without a map.
    bool ZonePercent(uint32 zone, float x, float y, float& zx, float& zy)
    {
        zx = x;
        zy = y;
        if (zone == DALARAN) // no box in WorldMapArea.dbc: its streets' is DungeonMap.dbc 27's
        {
            zx = (1052.51f - y) / (1052.51f - 222.495f) * 100.0f;
            zy = (6066.67f - x) / (6066.67f - 5513.33f) * 100.0f;
            return true;
        }
        if (!zone)
            return false;
        Map2ZoneCoordinates(zx, zy, zone);
        return zx != x || zy != y; // unchanged: the zone has no map
    }

    std::vector<Work> WorkOf(Quest const* q)
    {
        std::vector<Work> out;
        std::unordered_set<std::string> known;
        if (QuestPOIVector const* areas = sObjectMgr->GetQuestPOIVector(q->GetQuestId()))
            for (QuestPOI const& poi : *areas)
            {
                if (poi.ObjectiveIndex < 0 || poi.points.empty())
                    continue;
                Work w;
                w.what = WhatOf(q, poi.ObjectiveIndex);
                w.map = poi.MapId;
                if (auto itr = sMapAreas.find(poi.AreaId); itr != sMapAreas.end())
                    w.zone = itr->second;
                for (QuestPOIPoint const& p : poi.points)
                    w.corners.emplace_back(float(p.x), float(p.y));
                known.insert(w.what);
                out.push_back(std::move(w));
            }
        for (uint8 i = 0; i < QUEST_OBJECTIVES_COUNT; ++i)
        {
            int32 const target = q->RequiredNpcOrGo[i];
            if (!target || !known.insert(WhatOf(q, i)).second)
                continue;
            auto itr = sTargets.find(target);
            if (itr == sTargets.end())
                continue;
            for (Spot const& spot : itr->second)
            {
                Work w;
                w.what = WhatOf(q, i);
                w.map = spot.map;
                w.zone = spot.zone;
                w.corners.emplace_back(spot.x, spot.y);
                w.spawn = true;
                out.push_back(std::move(w));
            }
        }
        return out;
    }

    // The zone, or the instance.
    std::string PlaceName(uint32 map, uint32 zone)
    {
        if (zone)
            return Index::AreaName(zone);
        Index::Place place;
        return Index::FindInstanceOnMap(map, place) ? place.name : Index::MapName(map);
    }

    void HandleFlag(Player* player, std::string const& req, Quest const* q, std::string_view which)
    {
        Spot spot;
        std::string name = q->GetTitle();
        uint32 index = 0;
        if (which.size() > 1 && which[0] == 'E' && ParseUInt(which.substr(1), index))
        {
            if (auto itr = sEnders.find(q->GetQuestId()); itr != sEnders.end() && index < itr->second.size())
            {
                spot = itr->second[index].spot;
                name = itr->second[index].name;
            }
        }
        else
        {
            float nearest = 0.0f;
            for (Work const& w : WorkOf(q))
            {
                if (w.what != which)
                    continue;
                auto [x, y] = w.Middle();
                float const distance = w.map == player->GetMapId() ? player->GetExactDist2d(x, y) : 1000000.0f;
                if (spot.placed && distance >= nearest)
                    continue;
                nearest = distance;
                spot.map = w.map;
                spot.x = x;
                spot.y = y;
                spot.zone = w.zone;
                spot.placed = true;
            }
        }
        std::string answer = "none:-";
        if (spot.placed)
        {
            bool const here = spot.map == player->GetMapId();
            if (here)
                Index::SendPoi(player, spot.map, spot.x, spot.y, name);
            answer = std::string(here ? "ok:" : "far:") + Escape(Index::WhereText(player, spot.map, spot.x, spot.y, spot.zone), 120);
        }
        Send(player, "QARMR:" + req + ":" + answer);
        Send(player, "QARME:" + req);
    }

    void HandlePlaces(Player* player, std::string_view command, std::string const& req, std::vector<std::string_view> const& args)
    {
        uint32 questId = 0;
        Quest const* q = args.size() > 2 && ParseUInt(args[2], questId) ? sObjectMgr->GetQuestTemplate(questId) : nullptr;
        if (!q)
        {
            SendError(player, req, "bad");
            return;
        }
        if (command == "QARM")
        {
            HandleFlag(player, req, q, args.size() > 3 ? args[3] : std::string_view());
            return;
        }
        if (command != "QAR")
        {
            SendError(player, req, "unknown");
            return;
        }

        auto tenths = [](float percent) { return int32(std::lround(percent * 10.0f)); };
        std::vector<std::string> rows;
        if (auto itr = sEnders.find(questId); itr != sEnders.end())
            for (std::size_t i = 0; i < itr->second.size(); ++i)
            {
                Ender const& e = itr->second[i];
                float zx = 0.0f, zy = 0.0f;
                bool const on = e.spot.placed && ZonePercent(e.spot.zone, e.spot.x, e.spot.y, zx, zy) && zx >= 0.0f && zx <= 100.0f && zy >= 0.0f && zy <= 100.0f;
                rows.push_back(Acore::StringFormat("E,{},{},{},{},{},{},{},{},{},{},{},{}", i, e.kind, e.entry, e.spot.map, e.spot.zone, e.spot.area, on ? tenths(zx) : -1, on ? tenths(zy) : -1,
                    e.spot.placed && e.spot.map == player->GetMapId() ? 1 : 0, Escape(e.name, 40),
                    Escape(e.spot.area && e.spot.area != e.spot.zone ? Index::AreaName(e.spot.area) : std::string(), 40), Escape(e.spot.placed ? PlaceName(e.spot.map, e.spot.zone) : std::string(), 40)));
            }
        std::unordered_set<std::string> inside;
        for (Work const& w : WorkOf(q))
        {
            MapEntry const* map = sMapStore.LookupEntry(w.map);
            if (!map)
                continue;
            if (map->Instanceable())
            {
                std::string row = "N," + w.what + "," + Escape(PlaceName(w.map, 0), 60);
                if (inside.insert(row).second)
                    rows.push_back(std::move(row));
                continue;
            }
            std::string corners;
            for (auto const& [cx, cy] : w.corners)
            {
                float zx = 0.0f, zy = 0.0f;
                if (!ZonePercent(w.zone, cx, cy, zx, zy))
                    break;
                corners += Acore::StringFormat("{}{}_{}", corners.empty() ? "" : "_", tenths(std::clamp(zx, 0.0f, 100.0f)), tenths(std::clamp(zy, 0.0f, 100.0f)));
            }
            if (!corners.empty())
                rows.push_back(Acore::StringFormat("{},{},{},{},{},{}", w.spawn ? 'S' : 'A', w.what, w.map, w.zone, w.map == player->GetMapId() ? 1 : 0, corners));
        }
        Send(player, Acore::StringFormat("QARR:{}:{}:{}", req, questId, rows.size()));
        SendRows(player, "QARD:" + req, rows);
        Send(player, "QARE:" + req);
    }

    class JournalTofuQuestPlacesWorld : public WorldScript
    {
    public:
        JournalTofuQuestPlacesWorld() : WorldScript("JournalTofuQuestPlacesWorld", { WORLDHOOK_ON_STARTUP }) { }

        void OnStartup() override
        {
            if (!GetConfig().enabled)
                return;
            uint32 const start = getMSTime();
            LoadMapAreas();
            LoadEnders();
            LoadTargets();
            LOG_INFO("module", ">> mod-forever-journal: who takes back {} quests, and the spawns of {} targets without an area, in {} ms", sEnders.size(), sTargets.size(), GetMSTimeDiffToNow(start));
        }
    };
}

void AddJournalTofuQuestPlaces()
{
    Journal::RegisterCommand("QAR", HandlePlaces, 1.0f);
    new JournalTofuQuestPlacesWorld();
}

/*
 * mod-forever-journal, Tofu Worldview fork: World Events (PvE: World), server side: when each holiday and fair is on, its bosses with their loot, and its quests. What its vendors sell is core's (JournalTofuVendorGoods.cpp, kind E). Addon side: TofuWorldEvents.lua, which has the list of events; <events> is one or more of their game_event IDs with a dot between them.
 *
 *   WEV:<req>:<events>             -> WEVR:<req>:<rows>:<now>, WEVD rows, WEVE
 *       <event>,<1 it is on>,<1 until further notice>,<period>,<until>,<start>,<end>,...       when it is on; all times are unix time. With a period, in seconds, there is one start and end, and it comes back every period until <until>. With the period 0 it is on at the times listed and no others; an event with many has several rows
 *   WEVI:<req>:<events>            -> WEVIR:<req>:<rows>, WEVID rows, WEVIE
 *       P,<event>,<zone>,<x x10>,<y x10>       where the event stands, for one that travels; x, y in percent of the zone's map, -1 when unknown
 *       B,<n>,<creature, 0 for a chest alone>,<event>,<least level>,<highest>,<stage>,<Dungeon Finder ID, or 0>,<journal instance>,<zone>,<x x10>,<y x10>,<where>,<name>,<boss key in that journal instance>
 *       L,<n of the boss>,<1 from the box of the day's first run>,<item>,<chance x100>,<quality>,<1 only with its quest>,<name>       only of a boss without a journal instance, whose page lists it
 *       Q,<quest>,<side 0 both, 1 Alliance, 2 Horde>,<stage>,<D daily, W weekly, M monthly, R repeatable, N once, Y once a year>,<done by an Alliance character>,<by a Horde one>,<by the viewer>,<1 the viewer is shown it>,<level>,<name>
 *       X,<quest>,<item handed in>,<how many>,<T prize tickets, D a card deck>,<stage>,<reward>,<its quality>,<1 a choice>,<reward's name>,<item's name>       a hand-in, a row for each reward; such a quest has no Q row
 *   WEVF:<req>:<text>              -> WEVFR:<req>:<rows>, WEVFD rows, WEVFE: <event>       whose vendors, bosses, or quests give an item with this in its name
 *
 * The times are the core's own schedule (GameEventMgr), read at each request, so mod-holiday-control's changes show; the other years of a holiday are its dates in Holidays.dbc as the core set them at startup, the last year's to the one after next.
 *
 * Released under the MIT License.
 */

#include "Creature.h"
#include "DBCStores.h"
#include "DatabaseEnv.h"
#include "GameEventMgr.h"
#include "GameTime.h"
#include "HolidayDateCalculator.h"
#include "Journal.h"
#include "JournalAccount.h"
#include "JournalSources.h"
#include "JournalTofu.h"
#include "JournalTofuQuestEnds.h"
#include "JournalTofuVendorGoods.h"
#include "JournalTofuWorld.h"
#include "ObjectMgr.h"
#include "Player.h"
#include "QuestDef.h"
#include "StringFormat.h"
#include "Timer.h"
#include "World.h"
#include <algorithm>
#include <cmath>
#include <ctime>
#include <map>
#include <set>
#include <unordered_map>
#include <utility>

namespace
{
    using namespace Journal;

    constexpr std::size_t MAX_EVENTS = 48;
    constexpr std::size_t ROW_WINDOWS = 8;
    constexpr uint32 PRIZE_TICKET = 19182;
    constexpr uint32 FAIRE_HOST = 14828; // Gelvas Grimegate, who stands at the Darkmoon Faire wherever it is
    constexpr uint32 FAIRES[] = { 3, 4, 5 };

    bool ReadEvents(std::vector<std::string_view> const& args, std::vector<uint32>& out)
    {
        std::string_view rest = args.size() > 2 ? args[2] : std::string_view();
        while (!rest.empty() && out.size() < MAX_EVENTS)
        {
            std::size_t const dot = rest.find('.');
            uint32 id = 0;
            if (!ParseUInt(rest.substr(0, dot), id) || !id)
                return false;
            out.push_back(id);
            rest = dot == std::string_view::npos ? std::string_view() : rest.substr(dot + 1);
        }
        return !out.empty();
    }

    // ---- when -----------------------------------------------------------------------------------

    struct Window { time_t start = 0; time_t end = 0; };

    // The starts a holiday has in Holidays.dbc for the event's stage of it. One without a year in its date is on every year: the last, this, and the next two, as many as the core works out for the others.
    std::vector<time_t> HolidayStarts(GameEventData const& event, time_t now)
    {
        std::vector<time_t> out;
        HolidaysEntry const* holiday = event.HolidayStage && event.HolidayStage <= MAX_HOLIDAY_DURATIONS ? sHolidaysStore.LookupEntry(event.HolidayId) : nullptr;
        if (!holiday || holiday->Looping)
            return out;
        time_t offset = 0;
        for (uint8 stage = 1; stage < event.HolidayStage; ++stage)
            offset += time_t(holiday->Duration[stage - 1]) * HOUR;
        for (uint32 date : holiday->Date)
        {
            constexpr uint32 EVERY_YEAR = 31;
            if (!date)
                continue;
            if (((date >> 24) & 0x1F) != EVERY_YEAR)
            {
                out.push_back(HolidayDateCalculator::FindStartTimeForStage(&date, 1, offset, event.Length, 0)); // the core's own reading of a date, to the second
                continue;
            }
            for (int year = -1; year <= 2; ++year)
            {
                // As GameEventMgr::SetHolidayEventTime reads it.
                tm at = Acore::Time::TimeBreakdown(now);
                at.tm_year += year;
                at.tm_mon = (date >> 20) & 0xF;
                at.tm_mday = ((date >> 14) & 0x3F) + 1;
                at.tm_hour = (date >> 6) & 0x1F;
                at.tm_min = date & 0x3F;
                at.tm_sec = 0;
                at.tm_isdst = -1;
                out.push_back(mktime(&at) + offset);
            }
        }
        std::sort(out.begin(), out.end());
        return out;
    }

    // An event of the core's own dates follows them, because a year of 365 days misses most holidays; one that mod-holiday-control moved starts elsewhere, and repeats as it says.
    void AddTimes(std::vector<std::string>& rows, uint32 id, GameEventData const& event, bool on, time_t now)
    {
        time_t const length = time_t(event.Length) * MINUTE, period = time_t(event.Occurence) * MINUTE;
        bool const endless = on && length >= YEAR;
        std::string const head = Acore::StringFormat("{},{},{}", id, on ? 1 : 0, endless ? 1 : 0);
        if (endless || !length || period < length || event.State != GAMEEVENT_NORMAL)
        {
            rows.push_back(head + ",0,0");
            return;
        }
        std::vector<time_t> const starts = HolidayStarts(event, now);
        if (event.End <= now || std::find(starts.begin(), starts.end(), event.Start) == starts.end())
        {
            rows.push_back(head + Acore::StringFormat(",{},{},{},{}", int64(period), int64(event.End), int64(event.Start), int64(event.Start + length)));
            return;
        }
        for (std::size_t i = 0; i < starts.size(); i += ROW_WINDOWS)
        {
            std::string row = head + ",0,0";
            for (std::size_t n = i; n < std::min(i + ROW_WINDOWS, starts.size()); ++n)
                row += Acore::StringFormat(",{},{}", int64(starts[n]), int64(starts[n] + length));
            rows.push_back(row);
        }
    }

    void HandleDates(Player* player, std::string const& req, std::vector<uint32> const& events, std::vector<std::string> gates)
    {
        time_t const now = GameTime::GetGameTime().count();
        GameEventMgr::GameEventDataMap const& all = sGameEventMgr->GetEventMap();
        std::vector<std::string> rows;
        for (uint32 id : events)
            if (id < all.size() && all[id].isValid())
                AddTimes(rows, id, all[id], sGameEventMgr->IsActiveEvent(uint16(id)), now);
        for (std::string& row : gates)
            rows.push_back(std::move(row));
        Send(player, Acore::StringFormat("WEVR:{}:{}:{}", req, rows.size(), int64(now)));
        SendRows(player, "WEVD:" + req, rows);
        Send(player, "WEVE:" + req);
    }

    // ---- bosses and their loot -------------------------------------------------------------------

    struct Boss
    {
        uint32 event;
        uint32 creature;  // 0: a chest alone
        uint32 chest;     // the object its loot is in, 0 for its corpse
        uint32 box;       // what the Dungeon Finder gives for the day's first run
        uint32 finder;    // its LFGDungeons.dbc ID, 0 for one that is met in the world
        uint32 map;
        uint32 zone;      // for one without a spawn: where it appears
        float x;
        float y;
    };

    constexpr uint32 ZUL_GURUB = 309, MOONGLADE = 493, STRANGLETHORN = 33;
    constexpr Boss BOSSES[] = {
        { 12, 23682, 0, 54516, 285, 189, 0, 0.0f, 0.0f },                  // Hallow's End: the Headless Horseman
        { 24, 23872, 0, 54535, 287, 230, 0, 0.0f, 0.0f },                  // Brewfest: Coren Direbrew
        { 1, 25740, 187892, 54536, 286, 547, 0, 0.0f, 0.0f },              // Midsummer: Ahune
        { 8, 36296, 0, 54537, 288, 33, 0, 0.0f, 0.0f },                    // Love is in the Air: the Crown Chemical Co., whose loot is Hummel's
        { 7, 15467, 0, 0, 0, 1, MOONGLADE, 7558.993f, -2839.999f },        // Lunar Festival: Omen (omenSummonPos in npcs_special.cpp)
        { 2, 13602, 0, 0, 0, 0, 0, 0.0f, 0.0f },                           // Winter Veil: the Abominable Greench
        { 27, 15082, 0, 0, 0, ZUL_GURUB, 0, 0.0f, 0.0f },                  // the Edge of Madness: Gri'lek, Hazza'rah, Renataki, and Wushoolay
        { 28, 15083, 0, 0, 0, ZUL_GURUB, 0, 0.0f, 0.0f },
        { 29, 15084, 0, 0, 0, ZUL_GURUB, 0, 0.0f, 0.0f },
        { 30, 15085, 0, 0, 0, ZUL_GURUB, 0, 0.0f, 0.0f },
        { 16, 0, 179697, 0, 0, 0, STRANGLETHORN, -13202.9f, 276.757f },     // the Gurubashi Arena's chest
    };

    struct Drop { double missed = 1.0; bool quest = false; };
    using Drops = std::map<uint32, Drop>;

    // The chances of a loot table as the core rolls it. Not Journal::Loot, which reads its tables once, at startup, for the instances alone.
    void AddDrops(Drops& out, char const* table, uint32 entry, double factor, uint32 depth = 0)
    {
        constexpr uint32 DEEPEST = 4;
        QueryResult result = entry && depth < DEEPEST ? WorldDatabase.Query("SELECT CAST(`Item` AS UNSIGNED), CAST(ABS(`Reference`) AS UNSIGNED), CAST(`Chance` AS DOUBLE), CAST(`QuestRequired` AS UNSIGNED), CAST(`GroupId` AS UNSIGNED), CAST(`MaxCount` AS UNSIGNED) FROM `{}` WHERE `Entry` = {}", table, entry) : nullptr;
        if (!result)
            return;
        struct Row { uint32 item, reference; double chance; bool quest; uint32 group, most; };
        std::vector<Row> rows;
        std::map<uint32, std::pair<double, uint32>> groups; // what is said of a group, and how many share the rest of it
        do
        {
            Field* f = result->Fetch();
            Row const r{ uint32(f[0].Get<uint64>()), uint32(f[1].Get<uint64>()), f[2].Get<double>(), f[3].Get<uint64>() != 0, uint32(f[4].Get<uint64>()), uint32(f[5].Get<uint64>()) };
            rows.push_back(r);
            if (r.chance > 0.0)
                groups[r.group].first += r.chance;
            else
                ++groups[r.group].second;
        } while (result->NextRow());
        for (Row const& r : rows)
        {
            double chance = r.chance;
            if (r.group && chance <= 0.0)
                chance = std::max(0.0, 100.0 - groups[r.group].first) / groups[r.group].second;
            ItemTemplate const* proto = r.reference ? nullptr : sObjectMgr->GetItemTemplate(r.item);
            if (!r.group && proto && !depth && proto->Quality <= ITEM_QUALITY_ARTIFACT)
                chance *= sWorld->getRate(ServerConfigs(RATE_DROP_ITEM_POOR + proto->Quality));
            double const share = factor * std::clamp(chance / 100.0, 0.0, 1.0);
            if (r.reference)
            {
                if (!Journal::Loot::IsWorldDropTable(r.reference))
                    for (uint32 i = 0; i < std::max<uint32>(1, r.most); ++i)
                        AddDrops(out, "reference_loot_template", r.reference, share, depth + 1);
            }
            else if (proto)
            {
                Drop& d = out[r.item];
                d.missed *= 1.0 - share;
                d.quest |= r.quest;
            }
        }
    }

    struct BossLoot { Drops own; Drops box; };

    // By the place in BOSSES. Read at the first request, as loot changes only with a restart.
    BossLoot const& LootOf(std::size_t index)
    {
        static std::map<std::size_t, BossLoot> known;
        auto const [itr, added] = known.try_emplace(index);
        if (added)
        {
            Boss const& b = BOSSES[index];
            CreatureTemplate const* t = b.creature ? sObjectMgr->GetCreatureTemplate(b.creature) : nullptr;
            GameObjectTemplate const* chest = b.chest ? sObjectMgr->GetGameObjectTemplate(b.chest) : nullptr;
            if (chest)
                AddDrops(itr->second.own, "gameobject_loot_template", chest->GetLootId(), 1.0);
            else if (t)
                AddDrops(itr->second.own, "creature_loot_template", t->lootid, 1.0);
            AddDrops(itr->second.box, "item_loot_template", b.box, 1.0);
        }
        return itr->second;
    }

    // x and y of a zone's map, in percent x10.
    std::pair<int32, int32> OnMap(uint32 zone, float x, float y)
    {
        if (zone)
            Map2ZoneCoordinates(x, y, zone);
        if (!zone || x < 0.0f || x > 100.0f || y < 0.0f || y > 100.0f)
            return { -1, -1 };
        return { int32(std::lround(x * 10.0f)), int32(std::lround(y * 10.0f)) };
    }

    // few: without the greens rarer than 2%, for the arena's chest, which has a hundred of them.
    void AddLoot(std::vector<std::string>& rows, std::size_t index, bool box, Drops const& drops, bool few)
    {
        constexpr double LIKELY = 0.02;
        for (auto const& [item, d] : drops)
        {
            ItemTemplate const* proto = sObjectMgr->GetItemTemplate(item);
            double const chance = 1.0 - d.missed;
            if (proto && chance > 0.0 && (!few || chance >= LIKELY || proto->Quality >= ITEM_QUALITY_RARE))
                rows.push_back(Acore::StringFormat("L,{},{},{},{},{},{},{}", index, box ? 1 : 0, item, std::max(1, int32(std::lround(chance * 10000.0))), uint32(proto->Quality), d.quest ? 1 : 0, Escape(proto->Name1, 60)));
        }
    }

    // The Dungeon Finder's holiday bosses are fought at the end of Northrend, whatever the age of their dungeon.
    uint32 BossStage(Boss const& b, uint32 map, uint32 zone)
    {
        if (!Era::On())
            return 0;
        if (b.finder)
            return Era::WOTLK;
        MapEntry const* entry = sMapStore.LookupEntry(map);
        return entry && entry->Instanceable() ? Index::MapEra(map) : Era::Zone(map, zone);
    }

    void AddBosses(std::vector<std::string>& rows, std::vector<uint32> const& events)
    {
        for (std::size_t i = 0; i < std::size(BOSSES); ++i)
        {
            Boss const& b = BOSSES[i];
            if (std::find(events.begin(), events.end(), b.event) == events.end())
                continue;
            CreatureTemplate const* t = b.creature ? sObjectMgr->GetCreatureTemplate(b.creature) : nullptr;
            GameObjectTemplate const* chest = b.chest ? sObjectMgr->GetGameObjectTemplate(b.chest) : nullptr;
            if (b.creature ? !t : !chest)
                continue;
            uint32 map = b.map, zone = b.zone;
            float x = b.x, y = b.y;
            MapEntry const* entry = sMapStore.LookupEntry(map);
            bool const inside = entry && entry->Instanceable();
            if (!inside && !zone)
                if (std::vector<Vendors::Spot> const spots = Vendors::SomeSpotsOf(b.creature, 1); !spots.empty())
                {
                    map = spots.front().map;
                    zone = spots.front().zone;
                    x = spots.front().x;
                    y = spots.front().y;
                }
            Index::Place place;
            bool const known = inside && Index::FindBossOf(b.creature, place);
            uint32 const stage = BossStage(b, map, zone);
            auto const [px, py] = OnMap(inside ? 0 : zone, x, y);
            rows.push_back(Acore::StringFormat("B,{},{},{},{},{},{},{},{},{},{},{},{},{},{}", i, b.creature, b.event, t ? uint32(t->minlevel) : 0, t ? uint32(t->maxlevel) : 0, stage, b.finder, known ? place.instance : 0, zone, px, py, Escape(inside ? Index::MapName(map) : Index::AreaName(zone), 40), Escape(t ? t->Name : chest->name, 60), known ? place.boss : 0));
            if (known)
                continue;
            BossLoot const& loot = LootOf(i);
            AddLoot(rows, i, false, loot.own, !b.creature);
            AddLoot(rows, i, true, loot.box, false);
        }
    }

    // ---- quests ----------------------------------------------------------------------------------

    // The quests of each event: the ones the core gives out or resets with it, and the ones only people of an event give.
    std::map<uint32, std::set<uint32>> const& EventQuests()
    {
        static std::map<uint32, std::set<uint32>> const quests = []()
        {
            std::map<uint32, std::set<uint32>> out;
            for (char const* query : {
                "SELECT CAST(`eventEntry` AS UNSIGNED), CAST(`quest` AS UNSIGNED) FROM `game_event_creature_quest`",
                "SELECT CAST(`eventEntry` AS UNSIGNED), CAST(`quest` AS UNSIGNED) FROM `game_event_gameobject_quest`",
                "SELECT CAST(`eventEntry` AS UNSIGNED), CAST(`questId` AS UNSIGNED) FROM `game_event_seasonal_questrelation`",
                "SELECT DISTINCT CAST(e.`eventEntry` AS UNSIGNED), CAST(s.`quest` AS UNSIGNED) FROM `game_event_creature` e JOIN `creature` c ON c.`guid` = e.`guid` JOIN `creature_queststarter` s ON s.`id` = c.`id` WHERE e.`eventEntry` > 0 AND NOT EXISTS (SELECT 1 FROM `creature_queststarter` o JOIN `creature` x ON x.`id` = o.`id` LEFT JOIN `game_event_creature` g ON g.`guid` = x.`guid` AND g.`eventEntry` > 0 WHERE o.`quest` = s.`quest` AND g.`guid` IS NULL)" })
                if (QueryResult result = WorldDatabase.Query(query))
                    do
                    {
                        Field* f = result->Fetch();
                        out[uint32(f[0].Get<uint64>())].insert(uint32(f[1].Get<uint64>()));
                    } while (result->NextRow());
            return out;
        }();
        return quests;
    }

    // T: prize tickets for a prize; D: a full card deck for its trinket; 0 for any other quest.
    char HandInOf(Quest const* quest)
    {
        ItemTemplate const* asked = quest->RequiredItemId[0] ? sObjectMgr->GetItemTemplate(quest->RequiredItemId[0]) : nullptr;
        if (!asked || (!quest->GetRewItemsCount() && !quest->GetRewChoiceItemsCount()))
            return 0;
        return asked->ItemId == PRIZE_TICKET ? 'T' : asked->Name1.ends_with(" Deck") ? 'D' : 0;
    }

    // The decks' quests start from the decks themselves, so no event has them.
    std::vector<uint32> const& DeckQuests()
    {
        static std::vector<uint32> const quests = []()
        {
            std::vector<uint32> out;
            for (auto const& [id, quest] : sObjectMgr->GetQuestTemplates())
                if (HandInOf(quest) == 'D')
                    out.push_back(id);
            return out;
        }();
        return quests;
    }

    bool HasFaire(std::vector<uint32> const& events)
    {
        return std::any_of(std::begin(FAIRES), std::end(FAIRES), [&](uint32 id) { return std::find(events.begin(), events.end(), id) != events.end(); });
    }

    std::set<uint32> QuestsOf(std::vector<uint32> const& events)
    {
        std::set<uint32> out;
        for (uint32 event : events)
            if (auto const quests = EventQuests().find(event); quests != EventQuests().end())
                out.insert(quests->second.begin(), quests->second.end());
        if (HasFaire(events))
            out.insert(DeckQuests().begin(), DeckQuests().end());
        return out;
    }

    char RepeatOf(Quest const* quest)
    {
        if (quest->IsSeasonal())
            return quest->IsDaily() ? 'D' : 'Y';
        return quest->IsDaily() ? 'D' : quest->IsWeekly() ? 'W' : quest->IsMonthly() ? 'M' : quest->IsRepeatable() ? 'R' : 'N';
    }

    // The stage a quest of an event opens at: its own, or its zone's when that is later.
    uint32 QuestStage(uint32 id, uint32 zone)
    {
        if (!Era::On())
            return 0;
        AreaTableEntry const* area = zone ? sAreaTableStore.LookupEntry(zone) : nullptr;
        return std::max<uint32>(Quests::StageOf(id), area ? Era::Zone(area->mapid, zone) : 0);
    }

    // G,event,stage: a progression stage that something of an event opens at, once for each.
    std::vector<std::string> GateRows(std::vector<uint32> const& events)
    {
        static std::map<uint32, std::set<uint32>> kept;
        std::vector<std::string> rows;
        for (uint32 event : events)
        {
            auto [itr, fresh] = kept.try_emplace(event);
            std::set<uint32>& stages = itr->second;
            if (fresh)
            {
                for (uint32 id : QuestsOf({ event }))
                {
                    uint32 zone = 0;
                    int8 team = Account::TEAM_BOTH;
                    if (sObjectMgr->GetQuestTemplate(id) && Quests::PlaceOf(id, zone, team))
                        stages.insert(QuestStage(id, zone));
                }
                for (Boss const& b : BOSSES)
                    if (b.event == event)
                    {
                        uint32 map = b.map, zone = b.zone;
                        MapEntry const* entry = sMapStore.LookupEntry(map);
                        if (!(entry && entry->Instanceable()) && !zone)
                            if (std::vector<Vendors::Spot> const spots = Vendors::SomeSpotsOf(b.creature, 1); !spots.empty())
                            {
                                map = spots.front().map;
                                zone = spots.front().zone;
                            }
                        stages.insert(BossStage(b, map, zone));
                    }
                stages.erase(0);
            }
            for (uint32 stage : stages)
                rows.push_back(Acore::StringFormat("G,{},{}", event, stage));
        }
        return rows;
    }

    void AddQuests(std::vector<std::string>& rows, Player* player, Account::Snapshot const& snap, std::set<uint32> const& quests)
    {
        for (uint32 id : quests)
        {
            Quest const* quest = sObjectMgr->GetQuestTemplate(id);
            uint32 zone = 0;
            int8 team = Account::TEAM_BOTH;
            if (!quest || !Quests::PlaceOf(id, zone, team))
                continue;
            uint32 const stage = QuestStage(id, zone);
            if (char const kind = HandInOf(quest))
            {
                auto add = [&](uint32 item, bool choice)
                {
                    if (ItemTemplate const* proto = item ? sObjectMgr->GetItemTemplate(item) : nullptr)
                        rows.push_back(Acore::StringFormat("X,{},{},{},{},{},{},{},{},{},{}", id, quest->RequiredItemId[0], quest->RequiredItemCount[0], kind, stage, item, uint32(proto->Quality), choice ? 1 : 0, Escape(proto->Name1, 60), Escape(sObjectMgr->GetItemTemplate(quest->RequiredItemId[0])->Name1, 60)));
                };
                for (uint32 item : quest->RewardItemId)
                    add(item, false);
                for (uint32 item : quest->RewardChoiceItemId)
                    add(item, true);
                continue;
            }
            auto done = [&](Account::View view) { return snap.Has(Account::KIND_QUEST, id, view) ? 1 : 0; };
            rows.push_back(Acore::StringFormat("Q,{},{},{},{},{},{},{},{},{},{},{}", id, team == TEAM_ALLIANCE ? 1 : team == TEAM_HORDE ? 2 : 0, stage, RepeatOf(quest), done(Account::View::ALLIANCE), done(Account::View::HORDE), snap.ViewerHas(Account::KIND_QUEST, id) ? 1 : 0, Quests::Visible(player, quest) ? 1 : 0, std::max<int32>(0, quest->GetQuestLevel()), Escape(quest->GetTitle(), 80), Quests::FindEnds(quest).empty() ? 0 : 1)); // the last: something besides a stage ends it
        }
    }

    void HandleEvent(Player* player, std::string const& req, std::vector<uint32> const& events)
    {
        std::set<uint32> const quests = QuestsOf(events);
        Account::Request ask;
        if (!quests.empty())
            ask.push_back({ Account::KIND_QUEST, { quests.begin(), quests.end() } });
        // The loot is read here, on the world thread, and never in the answer's own.
        std::vector<std::string> rows;
        if (HasFaire(events))
            for (Vendors::Spot const& s : Vendors::SpotsOf(FAIRE_HOST))
                if (s.event > 0 && std::find(events.begin(), events.end(), uint32(s.event)) != events.end())
                {
                    auto const [x, y] = OnMap(s.zone, s.x, s.y);
                    rows.push_back(Acore::StringFormat("P,{},{},{},{}", s.event, s.zone, x, y));
                }
        AddBosses(rows, events);
        Account::Load(player, ask, [req, quests, rows = std::move(rows)](Player* viewer, Account::Snapshot const& snap) mutable
        {
            if (!viewer)
                return;
            AddQuests(rows, viewer, snap, quests);
            Send(viewer, "WEVIR:" + req + ":" + std::to_string(rows.size()));
            SendRows(viewer, "WEVID:" + req, rows);
            Send(viewer, "WEVIE:" + req);
        });
    }

    // ---- the search ------------------------------------------------------------------------------

    void HandleSearch(Player* player, std::string const& req, std::vector<std::string_view> const& args)
    {
        static std::vector<std::pair<uint32, std::string>> const names = []()
        {
            std::set<std::pair<uint32, uint32>> items;
            if (QueryResult result = WorldDatabase.Query("SELECT DISTINCT CAST(e.`eventEntry` AS UNSIGNED), CAST(v.`item` AS SIGNED) FROM `game_event_creature` e JOIN `creature` c ON c.`guid` = e.`guid` JOIN `npc_vendor` v ON v.`entry` = c.`id` WHERE e.`eventEntry` > 0"))
                do
                {
                    Field* f = result->Fetch();
                    if (int64 const item = f[1].Get<int64>(); item > 0)
                        items.emplace(uint32(f[0].Get<uint64>()), uint32(item));
                } while (result->NextRow());
            for (std::size_t i = 0; i < std::size(BOSSES); ++i)
                for (Drops const* drops : { &LootOf(i).own, &LootOf(i).box })
                    for (auto const& [item, d] : *drops)
                        items.emplace(BOSSES[i].event, item);
            auto addRewards = [&](uint32 event, uint32 id)
            {
                Quest const* quest = sObjectMgr->GetQuestTemplate(id);
                if (!quest)
                    return;
                for (uint32 item : quest->RewardItemId)
                    items.emplace(event, item);
                for (uint32 item : quest->RewardChoiceItemId)
                    items.emplace(event, item);
            };
            for (auto const& [event, quests] : EventQuests())
                for (uint32 id : quests)
                    addRewards(event, id);
            for (uint32 id : DeckQuests())
                addRewards(FAIRES[0], id);
            std::vector<std::pair<uint32, std::string>> out;
            for (auto const& [event, item] : items)
                if (ItemTemplate const* proto = item ? sObjectMgr->GetItemTemplate(item) : nullptr)
                    out.emplace_back(event, Lower(proto->Name1));
            return out;
        }();
        std::string const text = Lower(args.size() > 2 ? args[2] : std::string_view());
        std::set<std::string> found;
        if (text.size() > 1)
            for (auto const& [event, name] : names)
                if (name.find(text) != std::string::npos)
                    found.insert(std::to_string(event));
        std::vector<std::string> const rows(found.begin(), found.end());
        Send(player, "WEVFR:" + req + ":" + std::to_string(rows.size()));
        SendRows(player, "WEVFD:" + req, rows);
        Send(player, "WEVFE:" + req);
    }

    void Handle(Player* player, std::string_view command, std::string const& req, std::vector<std::string_view> const& args)
    {
        std::vector<uint32> events;
        if (command == "WEVF")
            HandleSearch(player, req, args);
        else if (command != "WEV" && command != "WEVI")
            SendError(player, req, "unknown");
        else if (!ReadEvents(args, events))
            SendError(player, req, "events");
        else if (command == "WEV")
            HandleDates(player, req, events, GateRows(events));
        else
            HandleEvent(player, req, events);
    }
}

void AddJournalTofuWorldEvents()
{
    Journal::RegisterCommand("WEV", Handle, 2.0f);
}

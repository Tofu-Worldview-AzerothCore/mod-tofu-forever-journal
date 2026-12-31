/*
 * mod-forever-journal, Tofu Worldview fork: Badges and Emblems (PvE), server side: where a currency comes from. What it buys is core's (JournalTofuVendorGoods.cpp). Addon side: TofuEmblems.lua.
 *
 *   EMB:<req>:<item>[.<item>...] -> EMBR:<req>:<rows>, EMBD rows, EMBE
 *       I,<item>,<instance>,<variant, 255 any>,<bosses>,<fewest>,<most>,<stage from>,<stage until, 255 for good>,<its difficulties, or ->,<name>      what the bosses of an instance and their chests drop, one kill each: a drop that changes with the stage is a row for each part
 *       Q,<item>,<quest>,<count>,<D daily, W weekly, M monthly, R repeatable, N once>,<stage>,<name>,<who it is for: Quests::WhoFields>
 *
 * Quests: the ones Quests lists and the character can see; the Dungeon Finder's random dungeons are quests too.
 *
 * Released under the MIT License.
 */

#include "DBCStores.h"
#include "Journal.h"
#include "JournalAccount.h"
#include "JournalSources.h"
#include "JournalTofu.h"
#include "JournalTofuWorld.h"
#include "ObjectMgr.h"
#include "Player.h"
#include "QuestDef.h"
#include "StringFormat.h"
#include <algorithm>
#include <map>
#include <set>
#include <tuple>
#include <utility>

namespace
{
    using namespace Journal;

    constexpr uint8 FOR_GOOD = 255;
    constexpr std::size_t MAX_ASKED = 12;

    struct Window
    {
        uint8 from = 0;
        uint8 until = FOR_GOOD;
        bool operator<(Window const& o) const { return std::tie(from, until) < std::tie(o.from, o.until); }
    };

    struct Amount { uint32 fewest = 0; uint32 most = 0; };
    // An instance, the difficulties a drop is on, and the stages: what each of its bosses gives.
    struct DropPlace
    {
        uint32 instance;
        uint8 variant;
        std::string label;
        Window window;
        bool operator<(DropPlace const& o) const { return std::tie(instance, variant, label, window) < std::tie(o.instance, o.variant, o.label, o.window); }
    };
    struct Drops { std::string name; std::map<uint32, Amount> bosses; };
    using DropsOf = std::map<DropPlace, Drops>;

    // Kept: loot changes only with the database. A boss of several creatures counts once, with the most any of them gives.
    DropsOf const& DropsFor(uint32 token)
    {
        static std::map<uint32, DropsOf> known;
        auto const [itr, added] = known.try_emplace(token);
        DropsOf& out = itr->second;
        if (!added)
            return out;

        auto add = [&](Journal::Loot::Store store, uint32 table, auto&& find)
        {
            for (Journal::Loot::Drop const& d : Journal::Loot::For(store, table))
            {
                Index::Place place;
                if (d.item != token || !find(place) || !place.boss)
                    continue;
                Window const window{ std::max(d.fromStage, place.reqState), d.untilStage };
                Drops& drops = out[{ place.instance, place.variant, place.label, window }];
                drops.name = place.name;
                Amount& a = drops.bosses[place.boss];
                a.fewest = std::max<uint32>(a.fewest, d.chance >= 100.0f ? d.minCount : 0);
                a.most = std::max<uint32>(a.most, d.maxCount);
            }
        };
        for (auto const& [entry, t] : *sObjectMgr->GetCreatureTemplates())
            if (t.lootid)
                add(Journal::Loot::Store::Creature, t.lootid, [&, id = entry](Index::Place& place) { return Index::FindBossOf(id, place); });
        for (auto const& [entry, t] : *sObjectMgr->GetGameObjectTemplates())
            if (uint32 const table = t.GetLootId())
                add(Journal::Loot::Store::GameObject, table, [&, id = entry](Index::Place& place) { return Index::FindBossOfChest(id, place); });
        return out;
    }

    uint32 RewardOf(Quest const* quest, uint32 item)
    {
        uint32 count = 0;
        for (uint32 i = 0; i < QUEST_REWARDS_COUNT; ++i)
            if (quest->RewardItemId[i] == item)
                count += quest->RewardItemIdCount[i];
        for (uint32 i = 0; i < QUEST_REWARD_CHOICES_COUNT; ++i)
            if (quest->RewardChoiceItemId[i] == item)
                count += quest->RewardChoiceItemCount[i];
        return count;
    }

    char RepeatOf(Quest const* quest)
    {
        return quest->IsDaily() ? 'D' : quest->IsWeekly() ? 'W' : quest->IsMonthly() ? 'M' : quest->IsRepeatable() ? 'R' : 'N';
    }

    void Handle(Player* player, std::string_view command, std::string const& req, std::vector<std::string_view> const& args)
    {
        std::set<uint32> tokens;
        std::string_view rest = args.size() > 2 ? args[2] : std::string_view();
        while (command == "EMB" && !rest.empty() && tokens.size() < MAX_ASKED)
        {
            std::size_t const dot = rest.find('.');
            uint32 id = 0;
            // only what the game keeps as a currency, so that no other item's drops are worked out here
            ItemTemplate const* proto = ParseUInt(rest.substr(0, dot), id) ? sObjectMgr->GetItemTemplate(id) : nullptr;
            if (proto && proto->Class == ITEM_CLASS_MONEY)
                tokens.insert(id);
            rest = dot == std::string_view::npos ? std::string_view() : rest.substr(dot + 1);
        }
        if (tokens.empty())
        {
            SendError(player, req, "asked");
            return;
        }

        std::vector<std::string> rows;
        for (uint32 token : tokens)
            for (auto const& [place, drops] : DropsFor(token))
            {
                Amount all;
                for (auto const& [boss, a] : drops.bosses)
                {
                    all.fewest += a.fewest;
                    all.most += a.most;
                }
                std::string row = "I";
                for (uint32 value : { token, place.instance, uint32(place.variant), uint32(drops.bosses.size()), all.fewest, all.most, uint32(place.window.from), uint32(place.window.until) })
                    row += "," + std::to_string(value);
                rows.push_back(row + "," + Escape(place.label, 40) + "," + Escape(drops.name, 60));
            }
        for (auto const& [id, quest] : sObjectMgr->GetQuestTemplates())
            for (uint32 token : tokens)
                if (uint32 const count = RewardOf(quest, token))
                {
                    uint32 zone = 0;
                    int8 team = -1;
                    if (!Quests::PlaceOf(id, zone, team) || !Quests::Visible(player, quest))
                        continue;
                    AreaTableEntry const* area = zone ? sAreaTableStore.LookupEntry(zone) : nullptr;
                    uint8 const stage = area ? Era::Zone(area->mapid, zone) : 0;
                    rows.push_back("Q," + std::to_string(token) + "," + std::to_string(id) + "," + std::to_string(count) + "," + RepeatOf(quest) + "," + std::to_string(stage) + "," + Escape(quest->GetTitle(), 80) + "," + Quests::WhoFields(id));
                }
        Send(player, "EMBR:" + req + ":" + std::to_string(rows.size()));
        SendRows(player, "EMBD:" + req, rows);
        Send(player, "EMBE:" + req);
    }
}

void AddJournalTofuEmblems()
{
    Journal::RegisterCommand("EMB", Handle, 3.0f);
}

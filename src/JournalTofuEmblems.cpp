/*
 * mod-forever-journal, Tofu Worldview fork: Badges and Emblems (PvE), server side: where a currency comes from. What it buys is core's (JournalTofuVendorGoods.cpp). Addon side: TofuEmblems.lua.
 *
 *   EMB:<req>:<item>[.<item>...] -> EMBR:<req>:<rows>, EMBD rows, EMBE
 *       I,<item>,<instance>,<variant, 255 any>,<bosses>,<fewest>,<most>,<stage from>,<stage until, 255 for good>,<its difficulties, or ->,<name>      what the bosses of an instance and their chests drop, one kill each: a drop that changes with the stage is a row for each part
 *       Q,<item>,<quest>,<count>,<D daily, W weekly, M monthly, R repeatable, N once>,<stage>,<name>,<who it is for: Quests::WhoFields>
 *   EMBL:<req> -> EMBLR:<req>:<rows>, EMBLD rows <item>,<unix time>, EMBLE      when the asking character last got each currency; one never seen coming in has no row
 *
 * Last got (KIND_CURRENCY, from 2026-12-31): every item of the class money and the five tokens of Outland's objectives, however it came, the mail included. Honor has HONOR_EARNED's row (JournalTofuPvpFigures.h). The core has no hook for arena points, which are also paid while a character is offline, so what it holds is compared with what it held at login, at each save, after a purchase, and when it is asked.
 *
 * Quests: the ones Quests lists and the character can see; the Dungeon Finder's random dungeons are quests too.
 *
 * Released under the MIT License.
 */

#include "DatabaseEnv.h"
#include "DBCStores.h"
#include "GameTime.h"
#include "Item.h"
#include "Journal.h"
#include "JournalAccount.h"
#include "JournalSources.h"
#include "JournalTofu.h"
#include "JournalTofuPvpFigures.h"
#include "JournalTofuWorld.h"
#include "ObjectMgr.h"
#include "Player.h"
#include "QuestDef.h"
#include "ScriptMgr.h"
#include "StringFormat.h"
#include "WorldSession.h"
#include <algorithm>
#include <map>
#include <memory>
#include <mutex>
#include <set>
#include <tuple>
#include <unordered_map>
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

    // ---- when each was last got ----

    constexpr uint32 HONOR_POINTS = 43308;
    constexpr uint32 ARENA_POINTS = 43307;

    // Mark of Honor Hold, Mark of Thrallmar, the two tokens of Halaa, and Spirit Shard: currencies the game keeps as plain items. The same five are "plain" in TofuCurrencies.lua.
    bool IsCurrency(ItemTemplate const* proto)
    {
        if (!proto)
            return false;
        switch (proto->ItemId)
        {
            case 24579: case 24581: case 26044: case 26045: case 28558: return true;
            default: return proto->Class == ITEM_CLASS_MONEY;
        }
    }

    std::mutex sArenaLock;
    std::unordered_map<uint32, uint32> sArenaSeen; // by online character: the arena points it held when last looked at

    // Notes a rise of the arena points; true when there was one. login: compares with what the database has, whatever was seen before.
    bool LookAtArena(Player* player, bool login)
    {
        uint32 const guid = player->GetGUID().GetCounter();
        uint32 const held = player->GetArenaPoints();
        bool rose = false;
        {
            std::lock_guard<std::mutex> guard(sArenaLock);
            auto itr = sArenaSeen.find(guid);
            if (login)
                sArenaSeen[guid] = held;
            else if (itr == sArenaSeen.end() || itr->second == held)
                return false;
            else
            {
                rose = held > itr->second;
                itr->second = held;
            }
        }
        // `last` is set before `count`: the assignments run in order, and it compares with the old value. The first row says nothing about when.
        CharacterDatabase.Execute("INSERT INTO `mod_forever_journal_tofu_account_record` (`guid`, `kind`, `id`, `count`, `first`, `last`) VALUES ({}, {}, {}, {}, {}, 0) "
            "ON DUPLICATE KEY UPDATE `last` = IF(VALUES(`count`) > `count`, VALUES(`first`), `last`), `count` = VALUES(`count`)",
            guid, uint32(Account::KIND_CURRENCY), ARENA_POINTS, held, uint32(GameTime::GetGameTime().count()));
        return rose;
    }

    class JournalTofuCurrencyPlayer : public PlayerScript
    {
    public:
        JournalTofuCurrencyPlayer() : PlayerScript("JournalTofuCurrencyPlayer", { PLAYERHOOK_ON_LOGIN, PLAYERHOOK_ON_LOGOUT, PLAYERHOOK_ON_SAVE, PLAYERHOOK_ON_STORE_NEW_ITEM, PLAYERHOOK_ON_AFTER_STORE_OR_EQUIP_NEW_ITEM, PLAYERHOOK_ON_AFTER_TAKE_ITEM_FROM_MAIL }) { }

        void OnPlayerLogin(Player* player) override
        {
            if (GetConfig().enabled && Account::Tracked(player))
                LookAtArena(player, true);
        }

        // Only a character seen logging in is looked at, so no bot is.
        void OnPlayerSave(Player* player) override { LookAtArena(player, false); }

        // Points spent, so that a rise after it is seen.
        void OnPlayerAfterStoreOrEquipNewItem(Player* player, uint32 /*vendorslot*/, Item* /*item*/, uint8 /*count*/, uint8 /*bag*/, uint8 /*slot*/, ItemTemplate const* /*proto*/, Creature* /*vendor*/, VendorItem const* /*vendorItem*/, bool /*store*/) override
        {
            LookAtArena(player, false);
        }

        void OnPlayerLogout(Player* player) override
        {
            std::lock_guard<std::mutex> guard(sArenaLock);
            sArenaSeen.erase(player->GetGUID().GetCounter());
        }

        void OnPlayerStoreNewItem(Player* player, Item* item, uint32 count) override { Got(player, item, count); }
        void OnPlayerAfterTakeItemFromMail(Player* player, Item* item, uint32 count) override { Got(player, item, count); }

    private:
        static void Got(Player* player, Item* item, uint32 count)
        {
            if (player && item && IsCurrency(item->GetTemplate()))
                Account::Record(player, Account::KIND_CURRENCY, item->GetEntry(), count);
        }
    };

    void HandleLast(Player* player, std::string const& req)
    {
        uint32 const now = uint32(GameTime::GetGameTime().count());
        // What isn't in the database yet.
        auto fresh = std::make_shared<std::map<uint32, uint32>>();
        if (LookAtArena(player, false))
            (*fresh)[ARENA_POINTS] = now;
        if (PvpFigures::HasNewHonor(player))
            (*fresh)[HONOR_POINTS] = now;
        // This callback runs on the same session, so the session outlives it; the character may have changed.
        WorldSession* session = player->GetSession();
        uint32 const guid = player->GetGUID().GetCounter();
        session->GetQueryProcessor().AddCallback(CharacterDatabase.AsyncQuery(Acore::StringFormat("SELECT CAST(IF(`kind` = {}, `id`, {}) AS UNSIGNED), CAST(`last` AS UNSIGNED) FROM `mod_forever_journal_tofu_account_record` WHERE `guid` = {} AND `last` > 0 AND (`kind` = {} OR (`kind` = {} AND `id` = {}))",
            uint32(Account::KIND_CURRENCY), HONOR_POINTS, guid, uint32(Account::KIND_CURRENCY), uint32(Account::KIND_PVP_FIGURE), uint32(PvpFigures::HONOR_EARNED))).WithCallback([session, guid, req, fresh](QueryResult result)
        {
            Player* asker = session->GetPlayer();
            if (!asker || asker->GetGUID().GetCounter() != guid)
                return;
            if (result)
                do
                {
                    Field* f = result->Fetch();
                    uint32& last = (*fresh)[uint32(f[0].Get<uint64>())];
                    last = std::max(last, uint32(f[1].Get<uint64>()));
                } while (result->NextRow());
            std::vector<std::string> rows;
            for (auto const& [item, last] : *fresh)
                rows.push_back(std::to_string(item) + "," + std::to_string(last));
            Send(asker, "EMBLR:" + req + ":" + std::to_string(rows.size()));
            SendRows(asker, "EMBLD:" + req, rows);
            Send(asker, "EMBLE:" + req);
        }));
    }

    void Handle(Player* player, std::string_view command, std::string const& req, std::vector<std::string_view> const& args)
    {
        if (command == "EMBL")
        {
            HandleLast(player, req);
            return;
        }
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
    new JournalTofuCurrencyPlayer();
}

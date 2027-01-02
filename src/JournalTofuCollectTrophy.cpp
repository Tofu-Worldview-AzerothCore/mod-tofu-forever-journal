/*
 * mod-forever-journal, Tofu Worldview fork: trophy slots (Collections silo, C8).
 *
 * Each item of Toys, Curiosities, Wardrobe, and Treasures (JournalCollections.cpp, TROPHY_KINDS) has one slot per
 * account. Putting the item in the slot takes it out of the character, the way the core hands an
 * item to the mail: its item_instance row stays as it is (enchantments, charges, the creator) and
 * gets owner_guid 0, so deleting the character that put it in doesn't delete it. Any of the
 * account's characters can take it back out if the item's class, race and faction allow it, with
 * room in its bags. The item is collected while it is in its slot. A timed item keeps its remaining time there:
 * the core counts it down only in a character's inventory (Player::UpdateItemDuration).
 *
 * The item moves are shared with the Compendium's slots (JournalTofuSlots.h, JournalTofuCompendium.cpp), which have a table of their own.
 *
 * Not allowed: bots of any kind (random, addclass, altbots, self-bots). Challenges don't matter: what is
 * in the slots is the account's. Items come from the bags, the bank, or worn slots; items in a trade window,
 * being looted, or that are bags with something in them are refused, and worn armor follows the
 * core's combat rule (CanUnequipItem). The guild bank is handled by the addon: it withdraws the
 * item into the bags with the stock guild bank call first.
 *
 * Messages (Tofu list answers, src/JournalTofu.h):
 *   TRPL                               -> TRPLR:<req>:<rows>, TRPLD rows, TRPLE
 *       <item>,<depositor guid>,<depositor name>,<unix time put in>,<put in by this character 0/1>,<the only map or zone it can be taken out in, or ->,<the letter of the page it left, or - while it has a slot>
 *   TRPD:<item>:<where>:<bag>:<slot>   -> TRPDR:<req>:0:<result>:<message>, TRPDE    put an item in
 *       where: P the backpack and bags (client bag 0 to 4), K the bank's own slots (client bag -1,
 *       sent as 0), N the bank bags (client bag 5 to 11), E worn (bag 0, slot the client's inventory
 *       slot 1 to 19); slot is the client's (1-based)
 *   TRPW:<item>                        -> TRPWR:<req>:0:<result>:<message>, TRPWE    take it out
 *       result: ok, or err with the message to show
 *
 * Table (characters): mod_forever_journal_tofu_collections_trophy, one row per account and item.
 * Read per account at its first request, kept in memory; rows whose item_instance is gone or owned
 * by a character again are dropped at startup.
 *
 * At startup, after every list of items is built and before any account's slots are read, the rows follow their items (Settle): what has a trophy slot now comes in from the Gear Vault's and the Library's tables, and what has none any more goes to the one of them that takes it. A row stays where it is when the slot it would go to is full.
 * A row whose item no page has any more stays too, and is listed on the page it left as Removed (mod_forever_journal_tofu_collections_removed, world database; Treasures when that table doesn't know it): it comes out, and nothing goes in. A soulbound one of that table goes back by mail to the character that put it in, when that is still on the account (MailBack), except one the core would destroy once it is carried (Perishable). One of a holiday only comes out while the holiday runs.
 */

#include "Journal.h"
#include "JournalShared.h"
#include "JournalTofu.h"
#include "JournalTofuSlots.h"
#include "Bag.h"
#include "DBCStores.h"
#include "DatabaseEnv.h"
#include "GameEventMgr.h"
#include "Item.h"
#include "ItemTemplate.h"
#include "Log.h"
#include "Mail.h"
#include "ObjectMgr.h"
#include "Player.h"
#include "QueryResult.h"
#include "ScriptMgr.h"
#include "StringFormat.h"
#include "WorldSession.h"
#include <algorithm>
#include <ctime>
#include <map>
#include <mutex>
#include <string>
#include <unordered_map>
#include <vector>

namespace Journal::Collections
{
    // JournalCollections.cpp
    bool TofuIsTrophyItem(uint32 item);
    char TofuRemovedFrom(uint32 item);
    bool TofuPagesRead();
}

namespace
{
    using namespace Journal;
    using namespace Journal::Slots;

    Store sTrophies{ "mod_forever_journal_tofu_collections_trophy", Collections::TofuIsTrophyItem, "trophy slot" };

    // The stores of ShareWithTrophies.
    struct Sharer
    {
        Store* store;
        bool (*ready)();
    };
    std::vector<Sharer> sSharers;

    constexpr char PAGE_UNKNOWN = 'F';              // Treasures lists what left without a page being known
    constexpr uint32 MAIL_SENDER = 34337;           // The Postmaster, who sends the core's own returned items
    constexpr uint32 MAIL_DAYS = 3650;              // the core deletes a creature's letter with its items when it expires; ten years fit the 32 bits of mail.expire_time
    constexpr char const* COLUMNS = "account, item, item_guid, depositor, depositor_name, deposited";

    // The account's slots, read from the table the first time (under the store's lock).
    std::map<uint32, Kept>& AccountSlots(Store& store, uint32 account)
    {
        auto itr = store.accounts.find(account);
        if (itr != store.accounts.end())
            return itr->second;
        std::map<uint32, Kept>& list = store.accounts[account];
        if (QueryResult result = CharacterDatabase.Query("SELECT item, item_guid, depositor, depositor_name, deposited FROM {} WHERE account = {}", store.table, account))
            do
            {
                Field* f = result->Fetch();
                Kept k;
                k.itemGuid = f[1].Get<uint32>();
                k.depositor = f[2].Get<uint32>();
                k.name = f[3].Get<std::string>();
                k.at = f[4].Get<uint32>();
                list[f[0].Get<uint32>()] = std::move(k);
            } while (result->NextRow());
        return list;
    }

    // Not in a trade window, being looted, or a bag with something in it.
    bool CanMove(Item* item)
    {
        return !item->IsInTrade() && !item->m_lootGenerated && !item->IsNotEmptyBag();
    }

    // Puts one of the item in its slot, under the store's lock, as part of the transaction; false when it can't be. The caller saves the inventory and commits.
    bool Keep(Player* player, Store& store, std::map<uint32, Kept>& list, Place const& place, CharacterDatabaseTransaction trans)
    {
        Item* item = place.item;
        uint32 const entry = item->GetEntry();
        uint32 const account = player->GetSession()->GetAccountId();
        Item* stored = nullptr;
        if (item->GetCount() > 1)
        {
            // One off a stack: a new item, and the stack goes down by one.
            stored = item->CloneItem(1, player);
            if (!stored)
                return false;
            stored->RemoveFromUpdateQueueOf(player); // it is saved here, never with the character
            uint32 one = 1;
            player->DestroyItemCount(item, one, true);
        }
        else
        {
            if (item->IsBOPTradable())
                item->ClearSoulboundTradeable(player);
            item->SetNotRefundable(player);
            player->MoveItemFromInventory(place.bag, place.slot, true);
            item->DeleteFromInventoryDB(trans);
            stored = item;
        }
        if (stored->GetState() == ITEM_UNCHANGED)
            stored->FSetState(ITEM_CHANGED);
        stored->SetOwnerGUID(ObjectGuid::Empty);
        stored->SaveToDB(trans); // not in an inventory, saved on its own (as the mail does)

        Kept k;
        k.itemGuid = stored->GetGUID().GetCounter();
        k.depositor = player->GetGUID().GetCounter();
        k.name = player->GetName();
        k.at = uint32(std::time(nullptr));
        trans->Append(Acore::StringFormat("INSERT INTO {} (account, item, item_guid, depositor, depositor_name, deposited) VALUES ({}, {}, {}, {}, '{}', {})",
            store.table, account, entry, k.itemGuid, k.depositor, k.name, k.at));
        delete stored;
        LOG_INFO("module", "mod-forever-journal: {} (account {}) put item {} (guid {}) in its {}", player->GetName(), account, entry, k.itemGuid, store.slotName);
        list[entry] = std::move(k);
        return true;
    }

    // Whether no page lists an item of the trophy slots any more.
    bool IsRemoved(uint32 item)
    {
        return Collections::TofuPagesRead() && !Collections::TofuIsTrophyItem(item);
    }

    void HandleList(Player* player, std::string const& req)
    {
        uint32 const account = player->GetSession()->GetAccountId();
        uint32 const me = player->GetGUID().GetCounter();
        std::vector<std::string> rows;
        {
            std::lock_guard<std::mutex> guard(sTrophies.lock);
            for (auto const& [item, t] : AccountSlots(sTrophies, account))
            {
                ItemTemplate const* proto = sObjectMgr->GetItemTemplate(item);
                std::string const inside = proto ? OnlyInside(*proto) : "";
                char left = '-';
                if (IsRemoved(item))
                    left = Collections::TofuRemovedFrom(item) ? Collections::TofuRemovedFrom(item) : PAGE_UNKNOWN;
                rows.push_back(Acore::StringFormat("{},{},{},{},{},{},{}", item, t.depositor, Escape(t.name, 24), t.at, t.depositor == me ? 1 : 0, inside.empty() ? "-" : Escape(inside, 40), left));
            }
        }
        Send(player, "TRPLR:" + req + ":" + std::to_string(rows.size()));
        if (!rows.empty())
            SendRows(player, "TRPLD:" + req, rows);
        Send(player, "TRPLE:" + req);
    }

    // The client's bag and slot as the core's: false when they name no place an item can be put in from.
    bool ServerPosition(char where, uint32 bag, uint32 slot, uint8& outBag, uint8& outSlot)
    {
        if (!slot)
            return false;
        switch (where)
        {
            case 'P': // backpack (0) and bags (1 to 4)
                if (bag == 0 && slot <= INVENTORY_SLOT_ITEM_END - INVENTORY_SLOT_ITEM_START)
                {
                    outBag = INVENTORY_SLOT_BAG_0;
                    outSlot = uint8(INVENTORY_SLOT_ITEM_START + slot - 1);
                    return true;
                }
                if (bag >= 1 && bag <= INVENTORY_SLOT_BAG_END - INVENTORY_SLOT_BAG_START && slot <= MAX_BAG_SIZE)
                {
                    outBag = uint8(INVENTORY_SLOT_BAG_START + bag - 1);
                    outSlot = uint8(slot - 1);
                    return true;
                }
                return false;
            case 'K': // the bank's own slots
                if (slot > BANK_SLOT_ITEM_END - BANK_SLOT_ITEM_START)
                    return false;
                outBag = INVENTORY_SLOT_BAG_0;
                outSlot = uint8(BANK_SLOT_ITEM_START + slot - 1);
                return true;
            case 'N': // bank bags (client 5 to 11)
                if (bag < 5 || bag > 4 + (BANK_SLOT_BAG_END - BANK_SLOT_BAG_START) || slot > MAX_BAG_SIZE)
                    return false;
                outBag = uint8(BANK_SLOT_BAG_START + bag - 5);
                outSlot = uint8(slot - 1);
                return true;
            case 'E': // worn (client inventory slot 1 to 19)
                if (slot > EQUIPMENT_SLOT_END)
                    return false;
                outBag = INVENTORY_SLOT_BAG_0;
                outSlot = uint8(slot - 1);
                return true;
            default:
                return false;
        }
    }

    void HandleDeposit(Player* player, std::string_view command, std::string const& req, std::vector<std::string_view> const& args)
    {
        uint32 entry = 0, bag = 0, slot = 0;
        if (args.size() < 6 || !ParseUInt(args[2], entry) || args[3].size() != 1 || !ParseUInt(args[4], bag) || !ParseUInt(args[5], slot))
        {
            SendError(player, req, "bad");
            return;
        }
        PutInFrom(player, sTrophies, command, req, entry, args[3][0], bag, slot);
    }

    void HandleWithdraw(Player* player, std::string_view command, std::string const& req, std::vector<std::string_view> const& args)
    {
        uint32 entry = 0;
        if (args.size() < 3 || !ParseUInt(args[2], entry))
            SendError(player, req, "bad");
        else
            TakeOut(player, sTrophies, command, req, entry);
    }

    void HandleTrophy(Player* player, std::string_view command, std::string const& req, std::vector<std::string_view> const& args)
    {
        if (command == "TRPL")
            HandleList(player, req);
        else if (command == "TRPD")
            HandleDeposit(player, command, req, args);
        else if (command == "TRPW")
            HandleWithdraw(player, command, req, args);
        else
            SendError(player, req, "unknown");
    }

    // The item in a slot, as the player's (an empty owner leaves it nobody's). nullptr when it can't be read; missing says that it is gone or a character's again.
    Item* LoadKept(ItemTemplate const* proto, uint32 itemGuid, ObjectGuid owner, bool& missing)
    {
        QueryResult result = CharacterDatabase.Query("SELECT creatorGuid, giftCreatorGuid, count, duration, charges, flags, enchantments, "
            "randomPropertyId, durability, playedTime, text, owner_guid FROM item_instance WHERE guid = {}", itemGuid);
        missing = !result || result->Fetch()[11].Get<uint32>() != 0;
        if (missing)
            return nullptr;
        Item* item = NewItemOrBag(proto);
        if (item->LoadFromDB(itemGuid, owner, result->Fetch(), proto->ItemId))
            return item;
        delete item;
        return nullptr;
    }

    // The items of a table that the test lets through, as an SQL list; "" for none.
    template<typename Test>
    std::string ItemsOf(Store const& store, Test&& test)
    {
        std::string list;
        if (QueryResult result = CharacterDatabase.Query("SELECT DISTINCT item FROM {}", store.table))
            do
                if (uint32 const item = result->Fetch()[0].Get<uint32>(); test(item))
                    list += (list.empty() ? "" : ",") + std::to_string(item);
            while (result->NextRow());
        return list;
    }

    // Moves the rows of these items to another table. One whose slot is full there stays: only a row that arrived is deleted.
    void Move(Store const& from, Store const& to, std::string const& items)
    {
        if (items.empty())
            return;
        CharacterDatabaseTransaction trans = CharacterDatabase.BeginTransaction();
        trans->Append(Acore::StringFormat("INSERT IGNORE INTO {} ({}) SELECT {} FROM {} WHERE item IN ({})", to.table, COLUMNS, COLUMNS, from.table, items));
        trans->Append(Acore::StringFormat("DELETE f FROM {} f JOIN {} t ON t.item_guid = f.item_guid AND t.account = f.account AND t.item = f.item", from.table, to.table));
        CharacterDatabase.DirectCommitTransaction(trans);
        LOG_INFO("module", "mod-forever-journal: slots of the items {} went from {} to {}", items, from.table, to.table);
    }

    // What Player::_LoadItem can destroy at a login: an item bound to a map or zone, a conjured one, and one of a holiday that isn't running.
    bool Perishable(ItemTemplate const& proto)
    {
        return proto.Map || proto.Area || proto.HolidayId || proto.HasFlag(ITEM_FLAG_CONJURED);
    }

    // The holiday an item has to wait for, "" when it is of none or its holiday runs. Any stage of it will do, as in Player::_LoadItem.
    std::string HolidayToWaitFor(ItemTemplate const& proto)
    {
        if (!proto.HolidayId)
            return "";
        GameEventMgr::GameEventDataMap const& events = sGameEventMgr->GetEventMap();
        for (uint16 id : sGameEventMgr->GetActiveEventList())
            if (uint32(events[id].HolidayId) == proto.HolidayId)
                return "";
        for (GameEventData const& event : events)
            if (uint32(event.HolidayId) == proto.HolidayId && !event.Description.empty())
                return event.Description;
        return "its holiday";
    }

    // Sends the soulbound items of the removed list back to the characters that put them in. An item leaves its slot in the same transaction that brings its letter, and only when the letter is there. What is Perishable stays in its slot.
    void MailBack(std::string const& items)
    {
        if (items.empty())
            return;
        struct Row { uint32 account; uint32 item; uint32 guid; };
        std::map<uint32, std::vector<Row>> letters;     // character -> its items
        if (QueryResult result = CharacterDatabase.Query("SELECT t.depositor, t.account, t.item, t.item_guid FROM {} t JOIN item_instance ii ON ii.guid = t.item_guid JOIN characters c ON c.guid = t.depositor AND c.account = t.account "
            "WHERE t.item IN ({}) AND ii.owner_guid = 0 AND (ii.flags & {}) <> 0", sTrophies.table, items, uint32(ITEM_FIELD_FLAG_SOULBOUND)))
            do
            {
                Field* f = result->Fetch();
                letters[f[0].Get<uint32>()].push_back({ f[1].Get<uint32>(), f[2].Get<uint32>(), f[3].Get<uint32>() });
            } while (result->NextRow());
        for (auto const& [character, rows] : letters)
            for (std::size_t from = 0; from < rows.size(); from += MAX_MAIL_ITEMS)
            {
                MailDraft draft("Back from your Collections", "What is in this letter is no longer on a page of the Journal's Collections. It is bound to you, so you get it back. Take it out before you delete this letter.");
                std::string what;
                CharacterDatabaseTransaction after = CharacterDatabase.BeginTransaction();
                std::vector<std::string> moves;
                for (std::size_t i = from; i < std::min(rows.size(), from + MAX_MAIL_ITEMS); ++i)
                {
                    Row const& row = rows[i];
                    bool missing = false;
                    Item* item = LoadKept(sObjectMgr->GetItemTemplate(row.item), row.guid, ObjectGuid::Empty, missing);
                    if (!item)
                        continue;
                    draft.AddItem(item);
                    what += (what.empty() ? "" : ", ") + std::to_string(row.item);
                    std::string const mailed = Acore::StringFormat("EXISTS (SELECT 1 FROM mail_items WHERE item_guid = {} AND receiver = {})", row.guid, character);
                    moves.push_back(Acore::StringFormat("UPDATE item_instance SET owner_guid = {} WHERE guid = {} AND {}", character, row.guid, mailed));
                    moves.push_back(Acore::StringFormat("DELETE FROM {} WHERE account = {} AND item = {} AND item_guid = {} AND {}", sTrophies.table, row.account, row.item, row.guid, mailed));
                }
                if (moves.empty())
                    continue;
                draft.SendMailTo(after, MailReceiver(character), MailSender(MAIL_CREATURE, MAIL_SENDER), MAIL_CHECK_MASK_COPIED, 0, MAIL_DAYS);
                for (std::string const& sql : moves)
                    after->Append(sql);
                // Waited for, so that the slots are read after it.
                if (CharacterDatabase.AsyncCommitTransaction(after).m_future.get())
                    LOG_INFO("module", "mod-forever-journal: the items {} are on no page any more and went from their slots to character {} by mail", what, character);
                else
                    LOG_ERROR("module", "mod-forever-journal: the items {} could not be mailed to character {}; they stay in their slots", what, character);
            }
    }

    // Brings every filled slot to where its item has one now. What a list that wasn't read in whole lacks is not taken for gone: nothing leaves the trophy slots then, and nothing is mailed.
    void Settle()
    {
        auto const trophy = [](uint32 item) { return sTrophies.accepts(item); };
        for (Sharer const& s : sSharers)
            Move(*s.store, sTrophies, ItemsOf(*s.store, trophy));
        if (!Collections::TofuPagesRead())
            return;
        bool ready = true;
        for (Sharer const& s : sSharers)
            if (s.ready())
                Move(sTrophies, *s.store, ItemsOf(sTrophies, [&](uint32 item) { return !trophy(item) && s.store->accepts(item); }));
            else
                ready = false;
        if (!ready)
            return;
        MailBack(ItemsOf(sTrophies, [&](uint32 item)
        {
            ItemTemplate const* proto = sObjectMgr->GetItemTemplate(item);
            return proto && !trophy(item) && Collections::TofuRemovedFrom(item) && !Perishable(*proto)
                && std::none_of(sSharers.begin(), sSharers.end(), [item](Sharer const& s) { return s.store->accepts(item); });
        }));
    }

    uint64 Count(Store const& store)
    {
        QueryResult result = CharacterDatabase.Query("SELECT COUNT(*) FROM {}", store.table);
        return result ? result->Fetch()[0].Get<uint64>() : 0;
    }

    class JournalTofuCollectTrophyWorld : public WorldScript
    {
    public:
        JournalTofuCollectTrophyWorld() : WorldScript("JournalTofuCollectTrophyWorld", { WORLDHOOK_ON_STARTUP }) { }

        // Slots whose item is gone or owned by a character again are dropped first, so that none of them keeps another out. This script is added after the Gear Vault's and the Library's (mod_forever_journal_loader.cpp), and the core runs the startup of scripts in that order, so every list of items is there.
        void OnStartup() override
        {
            Purge(sTrophies);
            for (Sharer const& s : sSharers)
                Purge(*s.store);
            Settle();
            LOG_INFO("server.loading", ">> mod-forever-journal: {} items in trophy slots", Count(sTrophies));
            for (Sharer const& s : sSharers)
                LOG_INFO("server.loading", ">> mod-forever-journal: {} items in {}s", Count(*s.store), s.store->slotName);
        }
    };
}

namespace Journal::Slots
{
    void Reply(Player* player, std::string_view command, std::string const& req, bool ok, std::string const& message)
    {
        std::string const cmd(command);
        Send(player, cmd + "R:" + req + ":0:" + (ok ? "ok" : "err") + ":" + Escape(message, 160));
        Send(player, cmd + "E:" + req);
    }

    std::map<uint32, Kept> Filled(Store& store, uint32 account)
    {
        std::lock_guard<std::mutex> guard(store.lock);
        return AccountSlots(store, account);
    }

    std::map<uint32, Place> Missing(Player* player, Store& store)
    {
        std::map<uint32, Kept> const filled = Filled(store, player->GetSession()->GetAccountId());
        std::map<uint32, Place> out;
        std::map<uint32, uint32> size;      // the stack picked so far
        auto look = [&](uint8 bag, uint8 slot)
        {
            Item* item = player->GetItemByPos(bag, slot);
            if (!item || !store.accepts(item->GetEntry()) || filled.count(item->GetEntry()) || !CanMove(item))
                return;
            auto const [itr, added] = size.try_emplace(item->GetEntry(), item->GetCount());
            if (!added && item->GetCount() >= itr->second)
                return;
            itr->second = item->GetCount();
            out[item->GetEntry()] = { bag, slot, item };
        };
        auto lookIn = [&](uint8 from, uint8 to, uint8 bagFrom, uint8 bagTo)
        {
            std::map<uint32, Place> const before = out;
            for (uint8 slot = from; slot < to; ++slot)
                look(INVENTORY_SLOT_BAG_0, slot);
            for (uint8 bag = bagFrom; bag < bagTo; ++bag)
                if (Bag* container = player->GetBagByPos(bag))
                    for (uint32 slot = 0; slot < container->GetBagSize(); ++slot)
                        look(bag, uint8(slot));
            for (auto const& [entry, place] : before)   // what the bags have stays theirs
                out[entry] = place;
        };
        lookIn(INVENTORY_SLOT_ITEM_START, INVENTORY_SLOT_ITEM_END, INVENTORY_SLOT_BAG_START, INVENTORY_SLOT_BAG_END);
        lookIn(BANK_SLOT_ITEM_START, BANK_SLOT_ITEM_END, BANK_SLOT_BAG_START, BANK_SLOT_BAG_END);
        return out;
    }

    void PutInFrom(Player* player, Store& store, std::string_view command, std::string const& req, uint32 entry, char where, uint32 bag, uint32 slot)
    {
        if (Shared::PlayedByBot(player))
        {
            Reply(player, command, req, false, "Bots can't use these slots.");
            return;
        }
        if (!store.accepts(entry))
        {
            Reply(player, command, req, false, "That item has no slot here.");
            return;
        }
        uint8 b = 0, s = 0;
        Item* item = ServerPosition(where, bag, slot, b, s) ? player->GetItemByPos(b, s) : nullptr;
        if (!item || item->GetEntry() != entry)
        {
            Reply(player, command, req, false, "That item isn't where it was picked up from. Try again.");
            return;
        }
        if (!CanMove(item))
        {
            Reply(player, command, req, false, "That item can't be put in right now.");
            return;
        }
        uint16 const pos = uint16(b) << 8 | s;
        if (Player::IsEquipmentPos(b, s))
        {
            InventoryResult msg = player->CanUnequipItem(pos, false);
            if (msg != EQUIP_ERR_OK)
            {
                player->SendEquipError(msg, item);
                Reply(player, command, req, false, "You can't take that off right now.");
                return;
            }
        }

        std::lock_guard<std::mutex> guard(store.lock);
        std::map<uint32, Kept>& list = AccountSlots(store, player->GetSession()->GetAccountId());
        if (list.count(entry))
        {
            Reply(player, command, req, false, "Its slot already holds one.");
            return;
        }
        CharacterDatabaseTransaction trans = CharacterDatabase.BeginTransaction();
        if (!Keep(player, store, list, { b, s, item }, trans))
        {
            Reply(player, command, req, false, "That item can't be put in right now.");
            return;
        }
        player->SaveInventoryAndGoldToDB(trans);
        CharacterDatabase.CommitTransaction(trans);
        Reply(player, command, req, true, "");
    }

    Store& Trophies()
    {
        return sTrophies;
    }

    void ShareWithTrophies(Store& own, bool (*ready)())
    {
        sSharers.push_back({ &own, ready });
    }

    Store& HomeOf(Store& own, uint32 item)
    {
        return sTrophies.accepts(item) ? sTrophies : own;
    }

    Store& HolderOf(Store& own, uint32 account, uint32 item)
    {
        return !Filled(own, account).count(item) && Filled(sTrophies, account).count(item) ? sTrophies : own;
    }

    std::map<uint32, Kept> FilledIn(Store& own, uint32 account)
    {
        std::map<uint32, Kept> out = Filled(own, account);
        for (auto const& [item, kept] : Filled(sTrophies, account))
            if (own.accepts(item))
                out.emplace(item, kept);
        return out;
    }

    std::string OnlyInside(ItemTemplate const& proto)
    {
        if (!proto.Area && !proto.Map)
            return "";
        std::string const name = proto.Area ? Index::AreaName(proto.Area) : Index::MapName(proto.Map);
        return name.empty() ? "the place it belongs to" : name;
    }

    std::vector<uint32> PutIn(Player* player, Store& store, std::vector<uint32> const& items)
    {
        std::vector<uint32> done;
        if (Shared::PlayedByBot(player))
            return done;
        std::map<uint32, Place> const places = Missing(player, store);
        std::lock_guard<std::mutex> guard(store.lock);
        std::map<uint32, Kept>& list = AccountSlots(store, player->GetSession()->GetAccountId());
        CharacterDatabaseTransaction trans = CharacterDatabase.BeginTransaction();
        for (uint32 entry : items)
            if (auto const itr = places.find(entry); itr != places.end() && !list.count(entry) && Keep(player, store, list, itr->second, trans))
                done.push_back(entry);
        if (done.empty())
            return done;
        player->SaveInventoryAndGoldToDB(trans);
        CharacterDatabase.CommitTransaction(trans);
        return done;
    }

    void TakeOut(Player* player, Store& store, std::string_view command, std::string const& req, uint32 entry)
    {
        if (Shared::PlayedByBot(player))
        {
            Reply(player, command, req, false, "Bots can't use these slots.");
            return;
        }
        ItemTemplate const* proto = sObjectMgr->GetItemTemplate(entry);
        if (!proto)
        {
            Reply(player, command, req, false, "That item no longer exists.");
            return;
        }
        if ((proto->AllowableClass & player->getClassMask()) == 0)
        {
            Reply(player, command, req, false, "Your class can't take this one out.");
            return;
        }
        if ((proto->AllowableRace & player->getRaceMask()) == 0
            || (proto->HasFlag2(ITEM_FLAG2_FACTION_HORDE) && player->GetTeamId() != TEAM_HORDE)
            || (proto->HasFlag2(ITEM_FLAG2_FACTION_ALLIANCE) && player->GetTeamId() != TEAM_ALLIANCE))
        {
            Reply(player, command, req, false, "Your race or faction can't take this one out.");
            return;
        }

        uint32 const account = player->GetSession()->GetAccountId();
        std::lock_guard<std::mutex> guard(store.lock);
        std::map<uint32, Kept>& list = AccountSlots(store, account);
        auto itr = list.find(entry);
        if (itr == list.end())
        {
            Reply(player, command, req, false, "Its slot is empty.");
            return;
        }
        Kept const t = itr->second;

        bool missing = false;
        Item* item = LoadKept(proto, t.itemGuid, player->GetGUID(), missing);
        if (missing)
        {
            // Not readable as the slot's: gone, a character's again, a query that failed, or a put-in that is not committed yet. The row and the cache stay, and Purge drops what is stale at startup.
            LOG_ERROR("module", "mod-forever-journal: {} of item {} on account {} pointed at item guid {}, which is missing or owned; nothing changed", store.slotName, entry, account, t.itemGuid);
            Reply(player, command, req, false, "That item can't be read yet. Try again in a moment.");
            return;
        }
        if (!item)
        {
            Reply(player, command, req, false, "That item couldn't be loaded.");
            return;
        }
        if (item->IsLimitedToAnotherMapOrZone(player->GetMapId(), player->GetZoneId()))
        {
            delete item;
            Reply(player, command, req, false, "Only inside " + OnlyInside(*proto) + " can this be taken out.");
            return;
        }
        if (std::string const holiday = &store == &sTrophies && IsRemoved(entry) ? HolidayToWaitFor(*proto) : ""; !holiday.empty())
        {
            delete item;
            Reply(player, command, req, false, "Only during " + holiday + " can this be taken out.");
            return;
        }
        ItemPosCountVec dest;
        InventoryResult msg = player->CanStoreItem(NULL_BAG, NULL_SLOT, dest, item, false);
        if (msg != EQUIP_ERR_OK)
        {
            player->SendEquipError(msg, item);
            delete item;
            Reply(player, command, req, false, msg == EQUIP_ERR_INVENTORY_FULL ? "Your bags are full." : "You can't carry that right now.");
            return;
        }

        CharacterDatabaseTransaction trans = CharacterDatabase.BeginTransaction();
        item->SetState(ITEM_UNCHANGED);
        player->MoveItemToInventory(dest, item, true);
        trans->Append(Acore::StringFormat("DELETE FROM {} WHERE account = {} AND item = {}", store.table, account, entry));
        player->SaveInventoryAndGoldToDB(trans);
        CharacterDatabase.CommitTransaction(trans);
        list.erase(itr);
        LOG_INFO("module", "mod-forever-journal: {} (account {}) took item {} (guid {}) out of its {}", player->GetName(), account, entry, t.itemGuid, store.slotName);
        Reply(player, command, req, true, "");
    }

    uint64 Purge(Store const& store)
    {
        CharacterDatabase.DirectExecute("DELETE t FROM {} t LEFT JOIN item_instance ii ON ii.guid = t.item_guid WHERE ii.guid IS NULL OR ii.owner_guid <> 0", store.table);
        return Count(store);
    }
}

void AddJournalTofuCollectTrophy()
{
    Journal::RegisterCommand("TRP", HandleTrophy, 2.0f);
    new JournalTofuCollectTrophyWorld();
}

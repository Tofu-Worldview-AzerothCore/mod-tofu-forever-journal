/*
 * mod-forever-journal, Tofu Worldview fork: World's Library tab (key library), server side. Addon side: addon/Journal/TofuLibrary.lua.
 *
 * Two lists (Chris, 2026-12-30). The Archive: what is read where it stands, objects that show a page (books, plaques, gravestones, scrolls on a wall) with a spawn players can reach. The Loose Leaf: letters, notes, and books that are items. Whatever opens a page at a right-click is in, papers or not (Chris, 2026-12-31); an item that starts a quest opens the quest instead, so it is out. One that a quest only hands out stays in the bags, so it has a slot, with that quest as its source.
 *
 * A text is its first page: the same one in several places is one book. The texts and what a character has read are Lore's (JournalLore.cpp: commands P and J, table mod_forever_journal_book_read). A book counts once for the account, whoever reads it. One that only the quests of one faction give counts for that faction alone (Chris, 2026-12-26).
 *
 * A Loose Leaf item that can be kept has a slot that holds it for the whole account, by the rules of the trophy slots (JournalTofuSlots.h; table mod_forever_journal_tofu_library_letter, named after the twelve letters that were the only ones until 2026-12-30). One that is on a Collections page too has one slot for both, the trophy slot; what was in the Library's own slot is moved there at startup.
 *
 * One that a turn-in destroys (Player::RewardQuest: what the quest asks for, and its listed side drops) can't be kept, so it is a record: it counts once it was read, as a book does. The Library keeps a copy of one that was handed in unread, also long ago: LIBH reads it.
 *
 * The Library's progress is the Archive's books and the records read, and the slots filled.
 *
 * Built at startup, while the map files may be read for zones; what is left out, and why, is in journal_library_audit.tsv in the server's logs folder.
 *
 *   LIB:<req>                -> LIBR:<req>:<rows>, LIBD rows, LIBE        both lists: the same for everyone, so the addon asks once
 *       Z,<place>,<group>,<name>,<era>      a place they are in: a zone, or 200000 + the map of an instance; group as Quests::GroupOfZone
 *       B,<book>,O,0,<pages>,<team 0 both, 1 Alliance, 2 Horde>,<era>,<title>,<p and its places, by dots, or ->,<look: LookOf>
 *       L,<item>,<book>,<pages>,<team>,<era>,<quality>,<how it is had: Q quest, V vendor, D drop, C anything else>,<title>,<p and its places, or ->,<1 a record, 2 its slot is the trophy slot, 0 else>
 *   LIBS:<req>:<view>        -> LIBSR:<req>:<rows>, LIBSD rows, LIBSE     the books of both lists a view has read (view: C, A, H, or E)
 *       <book>,<when>,<who read it first>
 *       H,<item>,<who handed it in>      a record nobody of the view has read, whose quest one has turned in
 *   LIBH:<req>:<item>        -> LIBHR:<req>:0:<ok or err>:<message>, LIBHE        reads a record that a character of the account handed in
 *   LIBW:<req>:O:<book>      -> LIBWR:<req>:<rows>, LIBWD rows, LIBWE     where an object stands, the nearest place first
 *       P,<place>,<copies there>,<yards to the nearest, -1 on another map>,<the instance's journal ID, 0 for a zone>
 *       S,<place>,<x>,<y>    a copy, in tenths of a percent of its zone's map
 *   LIBW:<req>:I:<item>      -> the same with rows Q: the quests that hand an item out when they are taken, which the source lookup doesn't tell of one that is no collectible
 *       Q,<quest>,<level>,<team>,<races>,<classes>,<zone it is listed under, 0 for none>,<name>
 *   LIBM:<req>:<book>        -> LIBMR:<req>:<ok or none>:<where>, LIBME   flags the nearest copy of an object on the map
 *   LIBL:<req>               -> LIBLR:<req>:<rows>, LIBLD rows, LIBLE        the slots
 *       <item>,<book>,<filled 0/1>,<the character carries or banks one 0/1>,<who put it in>,<unix time>
 *   LIBP:<req>:<item>        -> LIBPR:<req>:0:<ok or err>:<message>, LIBPE        puts one in its slot, from the bags or the bank
 *   LIBT:<req>:<item>        -> LIBTR:<req>:0:<ok or err>:<message>, LIBTE        takes it out
 *
 * Released under the MIT License.
 */

#include "Journal.h"
#include "JournalAccount.h"
#include "JournalShared.h"
#include "JournalSources.h"
#include "JournalTofu.h"
#include "JournalTofuSlots.h"
#include "JournalTofuWorld.h"
#include "DatabaseEnv.h"
#include "DBCStores.h"
#include "GameObject.h"
#include "ItemTemplate.h"
#include "Log.h"
#include "MapMgr.h"
#include "ObjectMgr.h"
#include "Player.h"
#include "QuestDef.h"
#include "ScriptMgr.h"
#include "StringFormat.h"
#include "Timer.h"
#include "World.h"
#include "WorldSession.h"
#include <algorithm>
#include <fstream>
#include <iterator>
#include <map>
#include <unordered_map>
#include <unordered_set>
#include <vector>

namespace
{
    using namespace Journal;

    constexpr uint32 MAX_PAGES = 100;             // more is a loop in page_text
    constexpr std::size_t MAX_PLACES = 8;         // a book's places sent
    constexpr std::size_t MAX_COPIES = 40;        // an object's spawns kept for the map
    constexpr uint32 ALLIANCE_RACES = 1101;
    constexpr uint32 HORDE_RACES = 690;
    constexpr uint32 ALL_CLASSES = 0x5FF;

    // The twelve that had a slot before every Loose Leaf item got one (Chris, 2026-12-26): they keep it, whatever the rules say, so that nothing is shut in.
    constexpr uint32 LETTERS[] = { 4100, 4101, 4102, 6304, 6305, 6306, 3711, 5839, 34838, 39204, 44468, 36877 };

    bool IsLetter(uint32 item)
    {
        return std::find(std::begin(LETTERS), std::end(LETTERS), item) != std::end(LETTERS);
    }

    bool HasSlot(uint32 item);

    Slots::Store sLetters{ "mod_forever_journal_tofu_library_letter", HasSlot, "Loose Leaf slot" };

    struct Copy
    {
        uint32 map = 0;
        uint32 zone = 0;
        float x = 0.0f;
        float y = 0.0f;
    };

    struct Book
    {
        uint32 page = 0;
        uint32 item = 0;                          // the item it is, 0 for an object
        uint32 pages = 0;
        uint32 quality = 0;
        uint8 team = 0;
        uint8 era = 0;
        char how = 'C';
        bool record = false;                      // a quest takes it: it counts by being read, and has no slot
        std::string look = "c";
        std::string title;
        std::vector<uint32> places;
        std::vector<Copy> copies;
    };

    // Written at startup, read on the world thread.
    std::vector<Book> sBooks;                                       // the Archive
    std::unordered_map<uint32, std::size_t> sBookOf;                // first page -> index into sBooks
    std::vector<Book> sLeaves;                                      // the Loose Leaf
    std::unordered_map<uint32, std::size_t> sLeafOf;                // item -> index into sLeaves
    std::unordered_map<uint32, std::vector<uint32>> sHandedOut;     // item -> the listed quests that hand it out when they are taken

    std::unordered_map<uint32, std::vector<uint32>> sTakenBy;       // first page -> the quests whose turn-in destroys an item with this text
    std::vector<uint32> sTakers;                                    // all of them

    Book const* LeafOf(uint32 item)
    {
        auto const itr = sLeafOf.find(item);
        return itr == sLeafOf.end() ? nullptr : &sLeaves[itr->second];
    }

    bool HasSlot(uint32 item)
    {
        Book const* leaf = LeafOf(item);
        return leaf && !leaf->record;
    }

    // Where an item's slot is: with the trophy slots when a Collections page has it too.
    Slots::Store& StoreOf(uint32 item)
    {
        return Slots::Trophies().accepts(item) ? Slots::Trophies() : sLetters;
    }

    // The account's filled slots of the Loose Leaf, in either store.
    std::map<uint32, Slots::Kept> InSlots(Player* player)
    {
        uint32 const account = player->GetSession()->GetAccountId();
        std::map<uint32, Slots::Kept> out = Slots::Filled(sLetters, account);
        for (auto const& [item, kept] : Slots::Filled(Slots::Trophies(), account))
            if (HasSlot(item))
                out.emplace(item, kept);
        return out;
    }

    // What an object looks like, by the name of its model: b a book (bg green, bn brown, bu blue, bk black, br red, b any other), s a scroll, p a plaque (pb bronze, pv silver, ps stone), g a gravestone, w a poster, c a curio.
    std::string LookOf(GameObjectTemplate const& info)
    {
        GameObjectDisplayInfoEntry const* display = sGameObjectDisplayInfoStore.LookupEntry(info.displayId);
        std::string model = display && display->filename ? display->filename : "";
        std::size_t const slash = model.find_last_of("\\/");
        if (slash != std::string::npos)
            model.erase(0, slash + 1);
        model = Lower(model);
        auto has = [&model](std::string_view word) { return model.find(word) != std::string::npos; };
        if (has("poster"))
            return "w";
        if (has("tombstone") || has("gravestone"))
            return "g";
        if (has("plaque") || has("tablet") || has("statue") || has("monument") || has("pedestal") || has("plate"))
            return has("bronze") ? "pb" : has("silver") || has("steel") || has("dalaran") ? "pv" : "ps";
        if (has("scroll"))
            return "s";
        if (has("book"))
            return has("green") ? "bg" : has("brown") ? "bn" : has("blue") ? "bu" : has("black") || has("trap") ? "bk" : has("red") ? "br" : "b";
        return "c";
    }

    // Books of the database that nobody is meant to see.
    bool Unlisted(std::string const& name)
    {
        return Shared::IsMarked(name, { "unused", "deprecated", "[ph]", "(ph)", "(dnd)", "[dnd]", " test ", "(test)", "[test]", "(old)" }, { "test ", "zz" });
    }

    uint32 PagesOf(uint32 page)
    {
        uint32 count = 0;
        std::unordered_set<uint32> seen;
        for (uint32 id = page; id && count < MAX_PAGES && seen.insert(id).second; ++count)
        {
            PageText const* text = sObjectMgr->GetPageText(id);
            if (!text)
                break;
            id = text->NextPage;
        }
        return count;
    }

    std::string PlaceName(uint32 place)
    {
        if (place < Sources::INSTANCE_PLACE)
            return Index::AreaName(place);
        Index::Place instance;
        if (Index::FindInstanceOnMap(place - Sources::INSTANCE_PLACE, instance))
            return instance.name;
        return Index::MapName(place - Sources::INSTANCE_PLACE);
    }

    char PlaceGroup(uint32 place)
    {
        if (place < Sources::INSTANCE_PLACE)
            return Quests::GroupOfZone(place);
        MapEntry const* map = sMapStore.LookupEntry(place - Sources::INSTANCE_PLACE);
        return map && map->IsRaid() ? 'R' : map && map->IsBattlegroundOrArena() ? 'B' : 'D';
    }

    uint8 PlaceEra(uint32 place)
    {
        if (place >= Sources::INSTANCE_PLACE)
            return Era::Map(place - Sources::INSTANCE_PLACE);
        AreaTableEntry const* zone = sAreaTableStore.LookupEntry(place);
        return zone ? Era::Zone(zone->mapid, place) : 0;
    }

    // Every spawn players can reach of the objects that show a page, by first page. Reads terrain: only at startup.
    std::unordered_map<uint32, std::vector<Copy>> CopiesByPage()
    {
        std::unordered_map<uint32, std::vector<Copy>> out;
        for (auto const& [spawnId, data] : sObjectMgr->GetAllGOData())
        {
            uint32 page = Lore::PageOf(sObjectMgr->GetGameObjectTemplate(data.id));
            if (!page || !data.spawnMask)
                continue;
            Copy copy;
            copy.map = data.mapid;
            copy.x = data.posX;
            copy.y = data.posY;
            if (Shared::IsOpenMapOrEnclave(data.mapid))
                copy.zone = Shared::TopZone(sMapMgr->GetZoneId(PHASEMASK_NORMAL, data.mapid, data.posX, data.posY, data.posZ));
            else
            {
                Index::Place instance;
                if (!Index::FindInstanceOnMap(data.mapid, instance))
                    continue;
            }
            out[page].push_back(copy);
            if (out[page].size() % 50 == 0)
                ++World::m_worldLoopCounter;
        }
        return out;
    }

    void Build()
    {
        uint32 const start = getMSTime();
        sBooks.clear();
        sBookOf.clear();
        sLeaves.clear();
        sLeafOf.clear();
        sHandedOut.clear();
        sTakenBy.clear();
        sTakers.clear();
        std::map<uint32, std::string> leftOut;

        std::unordered_map<uint32, std::vector<Copy>> copies = CopiesByPage();
        std::map<uint32, GameObjectTemplate const*> objects; // first page -> the object with the lowest entry that shows it
        for (auto const& [entry, info] : *sObjectMgr->GetGameObjectTemplates())
            if (uint32 page = Lore::PageOf(&info); page && sObjectMgr->GetPageText(page))
            {
                if (Unlisted(info.name))
                    leftOut.emplace(page, "test object: " + info.name);
                else if (!copies.count(page))
                    leftOut.emplace(page, "object nobody can reach: " + info.name);
                else if (auto [itr, inserted] = objects.emplace(page, &info); !inserted && info.entry < itr->second->entry)
                    itr->second = &info;
            }
        for (auto const& [page, info] : objects)
        {
            Book b;
            b.page = page;
            b.pages = PagesOf(page);
            b.title = info->name;
            b.look = LookOf(*info);
            std::map<uint32, uint32> count; // place -> copies
            for (Copy const& c : copies[page])
                ++count[Shared::IsOpenMapOrEnclave(c.map) ? c.zone : Sources::INSTANCE_PLACE + c.map];
            count.erase(0);
            for (auto const& [place, n] : count)
                b.places.push_back(place);
            std::stable_sort(b.places.begin(), b.places.end(), [&count](uint32 x, uint32 y) { return count[x] > count[y]; });
            b.copies = std::move(copies[page]);
            if (b.copies.size() > MAX_COPIES)
                b.copies.resize(MAX_COPIES);
            sBookOf[page] = sBooks.size();
            sBooks.push_back(std::move(b));
        }

        // What quests do with an item: hand it out when they are taken (the source lookup knows only what they reward), or destroy it at the turn-in.
        std::unordered_set<uint32> destroyed;
        auto takes = [&destroyed](uint32 questId, uint32 item)
        {
            ItemTemplate const* info = item ? sObjectMgr->GetItemTemplate(item) : nullptr;
            if (!info)
                return;
            destroyed.insert(item);
            if (!info->PageText)
                return;
            std::vector<uint32>& quests = sTakenBy[info->PageText];
            if (std::find(quests.begin(), quests.end(), questId) == quests.end())
                quests.push_back(questId);
        };
        for (auto const& [questId, quest] : sObjectMgr->GetQuestTemplates())
        {
            uint32 zone = 0;
            int8 side = -1;
            if (uint32 item = quest->GetSrcItemId(); item && Quests::PlaceOf(questId, zone, side))
                sHandedOut[item].push_back(questId);
            for (uint32 item : quest->RequiredItemId)
                takes(questId, item);
            for (uint8 i = 0; i < QUEST_SOURCE_ITEM_IDS_COUNT; ++i)
                if (quest->ItemDropQuantity[i])
                    takes(questId, quest->ItemDrop[i]);
        }
        for (auto& [item, quests] : sHandedOut)
            std::sort(quests.begin(), quests.end());

        std::vector<ItemTemplate const*> items;
        for (auto const& [entry, item] : *sObjectMgr->GetItemTemplateStore())
            if (item.PageText && sObjectMgr->GetPageText(item.PageText))
                items.push_back(&item);
        std::sort(items.begin(), items.end(), [](ItemTemplate const* a, ItemTemplate const* b) { return a->ItemId < b->ItemId; });
        std::unordered_set<uint32> texts; // a text that two items have is one leaf, the first's
        std::map<uint32, std::string> noLeaf;
        for (ItemTemplate const* item : items)
        {
            std::string why;
            auto handed = sHandedOut.find(item->ItemId);
            uint32 const bits = Sources::SourceBits(Sources::KIND_ITEM, item->ItemId);
            if (Unlisted(item->Name1))
                why = "test item: ";
            else if (!bits && handed == sHandedOut.end() && !IsLetter(item->ItemId))
                why = "nothing gives the item: ";
            else if (item->StartQuest && !IsLetter(item->ItemId))
                why = "it starts a quest, which uses it up: ";
            else if (!texts.insert(item->PageText).second)
                why = "the same text as another item: ";
            if (!why.empty())
            {
                noLeaf.emplace(item->ItemId, why + item->Name1);
                continue;
            }
            Book b;
            b.page = item->PageText;
            b.item = item->ItemId;
            b.record = destroyed.count(item->ItemId) && !IsLetter(item->ItemId);
            b.pages = PagesOf(item->PageText);
            b.quality = item->Quality;
            b.title = item->Name1;
            b.places = Sources::Places(Sources::KIND_ITEM, item->ItemId);
            // The bits: 1 vendor, 2 drop, 4 quest (Source bits in src/JournalCollections.cpp).
            b.how = bits & 0x1 ? 'V' : (bits & 0x4) || handed != sHandedOut.end() ? 'Q' : bits & 0x2 ? 'D' : 'C';
            bool first = !bits;
            b.team = first ? 0 : Sources::TeamOf(Sources::KIND_ITEM, item->ItemId);
            if (handed != sHandedOut.end())
                for (uint32 questId : handed->second)
                {
                    uint32 zone = 0;
                    int8 side = -1;
                    Quests::PlaceOf(questId, zone, side);
                    uint8 const wire = side == TEAM_ALLIANCE ? 1 : side == TEAM_HORDE ? 2 : 0;
                    b.team = first || b.team == wire ? wire : 0;
                    first = false;
                    if (zone && std::find(b.places.begin(), b.places.end(), zone) == b.places.end())
                        b.places.push_back(zone);
                }
            if (b.record)
            {
                std::vector<uint32> const& quests = sTakenBy[b.page];
                sTakers.insert(sTakers.end(), quests.begin(), quests.end());
            }
            sLeafOf[b.item] = sLeaves.size();
            sLeaves.push_back(std::move(b));
        }
        std::sort(sTakers.begin(), sTakers.end());
        sTakers.erase(std::unique(sTakers.begin(), sTakers.end()), sTakers.end());
        std::size_t const records = std::count_if(sLeaves.begin(), sLeaves.end(), [](Book const& b) { return b.record; });

        for (std::vector<Book>* list : { &sBooks, &sLeaves })
            for (Book& b : *list)
            {
                uint8 era = b.places.empty() ? 0 : Era::MAX;
                for (uint32 place : b.places)
                    era = std::min(era, PlaceEra(place));
                b.era = era;
                if (b.places.size() > MAX_PLACES)
                    b.places.resize(MAX_PLACES);
            }

        std::ofstream audit(sLog->GetLogsDir() + "journal_library_audit.tsv", std::ios::trunc);
        audit << "page\tkind\titem\tpages\tteam\tera\ttitle\tplaces\tlook or how\n";
        for (std::vector<Book> const* list : { &sBooks, &sLeaves })
            for (Book const& b : *list)
            {
                audit << b.page << '\t' << (b.item ? "item" : "object") << '\t' << b.item << '\t' << b.pages << '\t' << uint32(b.team) << '\t' << uint32(b.era) << '\t' << b.title << '\t';
                for (std::size_t i = 0; i < b.places.size(); ++i)
                    audit << (i ? ", " : "") << PlaceName(b.places[i]);
                audit << '\t' << (b.item ? std::string(1, b.how) + (b.record ? " record" : Slots::Trophies().accepts(b.item) ? " trophy slot" : "") : b.look) << '\n';
            }
        for (auto const& [page, why] : leftOut)
            audit << page << "\tleft out\t\t\t\t\t" << why << "\t\t\n";
        for (auto const& [item, why] : noLeaf)
            audit << "\tleft out\t" << item << "\t\t\t\t" << why << "\t\t\n";

        LOG_INFO("server.loading", ">> mod-forever-journal: {} books in the Library's Archive and {} papers in its Loose Leaf ({} of them taken by a quest, {} left out, see journal_library_audit.tsv) in {} ms", sBooks.size(), sLeaves.size(), records, leftOut.size() + noLeaf.size(), GetMSTimeDiffToNow(start));
    }

    // ---- requests --------------------------------------------------------------------------------

    std::string PlacesText(Book const& b)
    {
        std::string at;
        for (std::size_t i = 0; i < b.places.size(); ++i)
            at += (i ? "." : "p") + std::to_string(b.places[i]);
        return at.empty() ? "-" : at;
    }

    void Answer(Player* player, std::string_view command, std::string const& req, std::vector<std::string> const& rows)
    {
        Send(player, Acore::StringFormat("{}R:{}:{}", command, req, rows.size()));
        SendRows(player, Acore::StringFormat("{}D:{}", command, req), rows);
        Send(player, Acore::StringFormat("{}E:{}", command, req));
    }

    void HandleShelves(Player* player, std::string const& req)
    {
        std::vector<std::string> rows;
        std::unordered_set<uint32> places;
        for (std::vector<Book> const* list : { &sBooks, &sLeaves })
            for (Book const& b : *list)
                for (uint32 place : b.places)
                    if (places.insert(place).second)
                        rows.push_back(Acore::StringFormat("Z,{},{},{},{}", place, PlaceGroup(place), Escape(PlaceName(place), 48), uint32(PlaceEra(place))));
        for (Book const& b : sBooks)
            rows.push_back(Acore::StringFormat("B,{},O,0,{},{},{},{},{},{}", b.page, b.pages, uint32(b.team), uint32(b.era), Escape(b.title, 60), PlacesText(b), b.look));
        for (Book const& b : sLeaves)
            rows.push_back(Acore::StringFormat("L,{},{},{},{},{},{},{},{},{},{}", b.item, b.page, b.pages, uint32(b.team), uint32(b.era), b.quality, b.how, Escape(b.title, 60), PlacesText(b), b.record ? 1 : Slots::Trophies().accepts(b.item) ? 2 : 0));
        Answer(player, "LIB", req, rows);
    }

    // Where an object stands, or which quests hand an item out.
    void HandleWhere(Player* player, std::string const& req, std::vector<std::string_view> const& args)
    {
        uint32 id = 0;
        if (args.size() < 4 || !ParseUInt(args[3], id) || (args[2] != "O" && args[2] != "I"))
        {
            SendError(player, req, "bad");
            return;
        }
        std::vector<std::string> rows;
        if (args[2] == "I")
        {
            if (auto itr = sHandedOut.find(id); itr != sHandedOut.end())
                for (uint32 questId : itr->second)
                {
                    Quest const* quest = sObjectMgr->GetQuestTemplate(questId);
                    uint32 zone = 0;
                    int8 side = -1;
                    if (!quest || !Quests::PlaceOf(questId, zone, side))
                        continue;
                    uint32 races = quest->GetAllowableRaces() & (ALLIANCE_RACES | HORDE_RACES);
                    if (races == ALLIANCE_RACES || races == HORDE_RACES || races == (ALLIANCE_RACES | HORDE_RACES))
                        races = 0;
                    uint32 classes = quest->GetRequiredClasses() & ALL_CLASSES;
                    if (classes == ALL_CLASSES)
                        classes = 0;
                    rows.push_back(Acore::StringFormat("Q,{},{},{},{},{},{},{}", questId, quest->GetQuestLevel(), side == TEAM_ALLIANCE ? 1 : side == TEAM_HORDE ? 2 : 0, races, classes, zone, Escape(quest->GetTitle(), 80)));
                }
            Answer(player, "LIBW", req, rows);
            return;
        }
        auto itr = sBookOf.find(id);
        if (itr == sBookOf.end())
        {
            Answer(player, "LIBW", req, rows);
            return;
        }
        struct Here { uint32 place = 0; uint32 copies = 0; int32 yards = -1; uint32 instance = 0; };
        std::vector<Here> here;
        std::vector<std::string> spots;
        for (Copy const& c : sBooks[itr->second].copies)
        {
            uint32 const place = Shared::IsOpenMapOrEnclave(c.map) ? c.zone : Sources::INSTANCE_PLACE + c.map;
            if (!place)
                continue;
            auto known = std::find_if(here.begin(), here.end(), [place](Here const& h) { return h.place == place; });
            if (known == here.end())
            {
                Here h;
                h.place = place;
                if (place >= Sources::INSTANCE_PLACE)
                    if (Index::Place instance; Index::FindInstanceOnMap(c.map, instance))
                        h.instance = instance.instance;
                here.push_back(h);
                known = std::prev(here.end());
            }
            ++known->copies;
            if (c.map == player->GetMapId())
                if (int32 const yards = int32(player->GetDistance2d(c.x, c.y)); known->yards < 0 || yards < known->yards)
                    known->yards = yards;
            float x = 0.0f, y = 0.0f;
            if (!known->instance && Shared::ZonePercent(place, c.x, c.y, x, y) && x >= 0.0f && x <= 100.0f && y >= 0.0f && y <= 100.0f)
                spots.push_back(Acore::StringFormat("S,{},{},{}", place, uint32(x * 10.0f + 0.5f), uint32(y * 10.0f + 0.5f)));
        }
        std::stable_sort(here.begin(), here.end(), [](Here const& a, Here const& b)
        {
            if ((a.yards < 0) != (b.yards < 0))
                return b.yards < 0;
            return a.yards != b.yards ? a.yards < b.yards : a.copies > b.copies;
        });
        for (Here const& h : here)
            rows.push_back(Acore::StringFormat("P,{},{},{},{}", h.place, h.copies, h.yards, h.instance));
        rows.insert(rows.end(), spots.begin(), spots.end());
        Answer(player, "LIBW", req, rows);
    }

    void HandleRead(Player* player, std::string const& req, std::vector<std::string_view> const& args)
    {
        Account::View view = args.size() > 2 && !args[2].empty() ? Account::ViewFromLetter(args[2].front(), Account::View::CHARACTER) : Account::View::CHARACTER;
        Account::Load(player, { { Account::KIND_BOOK, {} }, { Account::KIND_QUEST, sTakers } }, [req, view](Player* viewer, Account::Snapshot const& snapshot)
        {
            if (!viewer)
                return;
            std::vector<std::string> rows;
            std::unordered_set<uint32> pages; // an object and an item can have the same text
            for (std::vector<Book> const* list : { &sBooks, &sLeaves })
                for (Book const& b : *list)
                    pages.insert(b.page);
            for (uint32 page : pages)
            {
                std::vector<Account::Done> who = snapshot.Who(Account::KIND_BOOK, page, view);
                if (who.empty())
                    continue;
                Account::Character const* c = snapshot.Find(who.front().guid);
                rows.push_back(Acore::StringFormat("{},{},{}", page, who.front().date, c ? Escape(c->name, 20) : std::string("-")));
            }
            for (Book const& b : sLeaves)
            {
                if (!b.record || !snapshot.Who(Account::KIND_BOOK, b.page, view).empty())
                    continue;
                for (uint32 questId : sTakenBy[b.page])
                    if (std::vector<Account::Done> const who = snapshot.Who(Account::KIND_QUEST, questId, view); !who.empty())
                    {
                        Account::Character const* c = snapshot.Find(who.front().guid);
                        rows.push_back(Acore::StringFormat("H,{},{}", b.item, c ? Escape(c->name, 20) : std::string("-")));
                        break;
                    }
            }
            Answer(viewer, "LIBS", req, rows);
        });
    }

    // A record handed in before anybody read it: the Library's copy is read now, by the character that asks.
    void HandleHandedIn(Player* player, std::string const& req, uint32 item)
    {
        Book const* leaf = LeafOf(item);
        if (!leaf || !leaf->record)
        {
            Slots::Reply(player, "LIBH", req, false, "The Library has no copy of that.");
            return;
        }
        uint32 const page = leaf->page;
        std::vector<uint32> const& quests = sTakenBy[page];
        Account::Load(player, { { Account::KIND_QUEST, quests } }, [req, page, quests](Player* viewer, Account::Snapshot const& snapshot)
        {
            if (!viewer)
                return;
            bool const handed = std::any_of(quests.begin(), quests.end(), [&snapshot](uint32 questId) { return snapshot.Has(Account::KIND_QUEST, questId); });
            if (handed)
                Lore::Read(viewer, page);
            Slots::Reply(viewer, "LIBH", req, handed, handed ? "" : "Nobody of your account has handed it in yet.");
        });
    }

    void HandleMap(Player* player, std::string const& req, std::vector<std::string_view> const& args)
    {
        uint32 page = 0;
        auto itr = args.size() > 2 && ParseUInt(args[2], page) ? sBookOf.find(page) : sBookOf.end();
        Copy const* nearest = nullptr;
        if (itr != sBookOf.end())
            for (Copy const& c : sBooks[itr->second].copies)
                if (c.map == player->GetMapId() && (!nearest || player->GetDistance2d(c.x, c.y) < player->GetDistance2d(nearest->x, nearest->y)))
                    nearest = &c;
        if (!nearest)
            Send(player, "LIBMR:" + req + ":none:-");
        else
        {
            Index::SendPoi(player, nearest->map, nearest->x, nearest->y, sBooks[itr->second].title);
            Send(player, "LIBMR:" + req + ":ok:" + Escape(Index::WhereText(player, nearest->map, nearest->x, nearest->y, nearest->zone), 120));
        }
        Send(player, "LIBME:" + req);
    }

    void HandleLetters(Player* player, std::string const& req)
    {
        std::map<uint32, Slots::Kept> const filled = InSlots(player);
        std::map<uint32, Slots::Place> const carried = Slots::Missing(player, sLetters);
        std::vector<std::string> rows;
        for (Book const& b : sLeaves)
        {
            uint32 const item = b.item;
            auto const kept = filled.find(item);
            bool const in = kept != filled.end();
            rows.push_back(Acore::StringFormat("{},{},{},{},{},{}", item, b.page, in ? 1 : 0, (b.record ? player->HasItemCount(item, 1, true) : carried.count(item) != 0) ? 1 : 0, in ? Escape(kept->second.name, 24) : std::string("-"), in ? kept->second.at : 0));
        }
        Answer(player, "LIBL", req, rows);
    }

    void HandlePutIn(Player* player, std::string_view command, std::string const& req, uint32 item)
    {
        if (!HasSlot(item))
            Slots::Reply(player, command, req, false, "That item has no slot in the Library.");
        else if (InSlots(player).count(item))
            Slots::Reply(player, command, req, false, "Its slot already holds one.");
        else if (Slots::PutIn(player, StoreOf(item), { item }).empty())
            Slots::Reply(player, command, req, false, "You don't have one that can be put in right now.");
        else
            Slots::Reply(player, command, req, true, "");
    }

    void HandleCommand(Player* player, std::string_view command, std::string const& req, std::vector<std::string_view> const& args)
    {
        if (!GetConfig().enabled || !Lore::Ready())
        {
            SendError(player, req, "unknown");
            return;
        }
        if (command == "LIB")
            HandleShelves(player, req);
        else if (command == "LIBS")
            HandleRead(player, req, args);
        else if (command == "LIBW")
            HandleWhere(player, req, args);
        else if (command == "LIBM")
            HandleMap(player, req, args);
        else if (command == "LIBL")
            HandleLetters(player, req);
        else if (command == "LIBP" || command == "LIBT" || command == "LIBH")
        {
            uint32 item = 0;
            if (args.size() < 3 || !ParseUInt(args[2], item))
                SendError(player, req, "bad");
            else if (command == "LIBP")
                HandlePutIn(player, command, req, item);
            else if (command == "LIBH")
                HandleHandedIn(player, req, item);
            else
                Slots::TakeOut(player, Slots::Filled(sLetters, player->GetSession()->GetAccountId()).count(item) ? sLetters : StoreOf(item), command, req, item);
        }
        else
            SendError(player, req, "unknown");
    }

    class JournalTofuLibraryWorld : public WorldScript
    {
    public:
        JournalTofuLibraryWorld() : WorldScript("JournalTofuLibraryWorld", { WORLDHOOK_ON_STARTUP }) { }

        // After the module's own startup (registered first), which builds the index, the source lookup, and the quests.
        void OnStartup() override
        {
            if (GetConfig().enabled && Lore::Ready())
                Build();
            Share();
            LOG_INFO("server.loading", ">> mod-forever-journal: {} papers in their slots in the Library", Slots::Purge(sLetters));
        }

        // What the Library's own slots hold of items whose slot is the trophy slot goes there, before any account's slots are read. One whose trophy slot is full too stays, and can be taken out as before.
        static void Share()
        {
            std::string shared;
            for (Book const& b : sLeaves)
                if (!b.record && Slots::Trophies().accepts(b.item))
                    shared += (shared.empty() ? "" : ",") + std::to_string(b.item);
            if (shared.empty())
                return;
            char const* const columns = "`account`, `item`, `item_guid`, `depositor`, `depositor_name`, `deposited`";
            CharacterDatabase.DirectExecute("INSERT IGNORE INTO `{}` ({}) SELECT {} FROM `{}` WHERE `item` IN ({})", Slots::Trophies().table, columns, columns, sLetters.table, shared);
            CharacterDatabase.DirectExecute("DELETE l FROM `{}` l JOIN `{}` t ON t.`item_guid` = l.`item_guid`", sLetters.table, Slots::Trophies().table);
        }
    };
}

void AddJournalTofuLibrary()
{
    Journal::RegisterCommand("LIB", HandleCommand, 2.0f);
    Journal::Sources::AddProvider([](std::vector<uint32>& items, std::vector<uint32>& /*spells*/)
    {
        for (auto const& [entry, item] : *sObjectMgr->GetItemTemplateStore())
            if (item.PageText)
                items.push_back(entry);
    });
    new JournalTofuLibraryWorld();
}

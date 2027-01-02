/*
 * mod-forever-journal, Tofu Worldview fork: the Gear Vault tab (Gear, then Armory, until 2026-12-30), server side (batch dec18-journal, T4). Addon side: addon/Journal/TofuGear.lua.
 *
 * Fourteen groups of cards, each card a set (or a weapon, or an heirloom) with its pieces, where each piece comes from, and which ones the character has collected:
 *
 *   D  Dungeon sets 1 to 3                     from mod_forever_journal_tofu_gear_set (world database; tools/build_gear_sets.py)
 *   R  Raid tiers 1 to 10 (and 2.5), Zul'Gurub, and Ruins of Ahn'Qiraj   the same table; a set with split = 1 has one variant per item level (10 player, 25 player, heroic)
 *   C  Crafted sets, by expansion and armor type   the same table; no class of their own
 *   J  Jewelry sets: necks, rings, and trinkets that belong together; the same table
 *   P  PvP: vanilla ranks, Burning Crusade honor, arena seasons 1 to 8 and their honor sets; one card per set and season, the season read from each piece's name (SEASONS below). Chancellor's sets, a season nothing gives, are sets of our own
 *   L  Legendary weapons: every quality 5 weapon that can be kept and has a source on this realm, one card per name (Atiesh's class versions are one card), with the quest chain that rewards it. Their parts, and legendary mounts and other items, are not gear (Chris, 2026-12-27). One with a time limit is a boss fight's tool and left out, except the weapons of Kael'thas (KAEL_THAS)
 *   A  Legendary Armor: LEGENDARY_ARMOR, picked by hand, each with the reason it is collected
 *   B  Final Boss Weapons: every epic for the main hand, the off hand, or the ranged slot from the last boss of a raid; F  Famous Weapons: picked by hand; W  PvP Weapons: everything held of the ranks and the arena seasons, relics aside. All three from mod_forever_journal_tofu_gear_card and _gear_weapon (world database; tools/build_armory_weapons.py), each card with the reason it is collected
 *   S  Set Weapons: the weapons, shields, and off-hands that belong to a listed set (Ruins of Ahn'Qiraj), a card each. They are taken out of the set's own card, which is about the armor (Chris, 2026-12-30)
 *   H  Heirlooms
 *
 * Pieces are every item_template row whose itemset is a listed set, read at startup; those of a set that ItemSet.dbc lacks (IDs from 100000) are in mod_forever_journal_tofu_gear_set_item. Within a variant, pieces are grouped by equipment slot; a slot counts as collected when any of its items is. A variant with no piece that has a source on this realm is left out, unless the card has no other: then nobody can get it, and it is listed as unobtainable (Chris, 2026-12-30), or left out with Journal.Collections.ShowUnobtainable off.
 *
 * Sources come from the shared lookup (JournalSources.h): the provider adds every piece, every legendary candidate, the tokens a piece is bought or turned in with (vendor extended costs and quest required items; currencies left out), and the items the legendary quest chains ask for. The addon asks for an item's sources with the upstream W command (kind I) and flags one on the map with M.
 *
 * Collected: the piece is in its slot (Chris, 2026-12-27), a real item kept for the whole account by the rules of the trophy slots (JournalTofuSlots.h; table mod_forever_journal_tofu_gear_slot, or the trophy slots' own for an item that has its slot on another page, so one copy fills both). Each version of a card has slots of its own, and one item fills a slot: a second one that fits it (another class's or faction's make of the piece) is refused.
 * "Had before" is only shown: mod_forever_journal_tofu_gear_seen (characters database), written when a listed item is stored, bought, equipped, or taken from the mail, and by a scan of the character's items at login, at logout, and at every GEAR request. Random and addclass bots are never recorded.
 *
 *   GEAR:<req>              -> GEARR:<req>:<cards>:<complete>, GEARD rows, GEARE
 *       row  C,<card>,<group>,<sort>,<faction>,<class mask>,<era>,<slots>,<have>,<variants>,<tier>,<name>,<slots>,<have>,<slots>,<have>,<slots>,<have>,<quality>,<kinds>,<item>,<end>,<stage>,<lost>
 *            group D, R, C, J, P, N, E, L, A, B, F, W, S, H; quality the best of its pieces; kinds: what it is, KIND_ bits below; sort orders tiers (and seasons) within the group; faction 0 both, 1 Alliance, 2 Horde; class mask 0 all classes;
 *            era the most open era of its pieces with a source; slots and have: of the variant with the most filled slots, the same for every view (sent for each, as older addons read them); item: its first piece, for an icon; end: the progression stage from which it can not be completed any more, and of a piece from which nothing gives it, 0 for never; stage: the progression stage it belongs to, that of its raid (RAID_MAPS) or else era; lost: 1 when nothing on this realm gives any of it
 *       row  S,<card>,<variant>,<item.item...>   the items in the slots of that variant, only when there are some
 *       row  N,E,<card>,<item>,<date>            the piece of a card that was put in last, and when (Unix time)
 *   GEARC:<req>:<card[.card...]> -> GEARCR:<req>:<card[.card...]>:<rows>, GEARCD rows, GEARCE      up to 16 cards, for the sets that stand in one room
 *       row  C,<card>                            the rows after it are this card's
 *       row  V,<variant>,<item level>,<quality>,<label>
 *       row  P,<variant>,<slot>,<item>,<in its slot>,<era>,<source bits>,<class mask>,<tokens>,<who>,<place>,<end>,<only>       tokens: "id/id" or "-"; who has had it: 1 the viewer, 2 a Horde character, 4 an Alliance character, added up; place: where the viewer has one now, B bags, K bank, E worn, or "-"; only: the map or zone it can only be taken out in (Slots::OnlyInside), or "-"
 *       row  K,<item>,<name>,<date>                                                    who put it in its slot, and when
 *       row  W,<reason>                                                               why it is collected (groups B, F, W, and S; the addon has the words of the others)
 *       row  Q,<step>,<quest>,<level>,<items>,<title>,<who it is for: Quests::WhoFields>                                         legendaries: the chain, first step first; items: "id*count/id*count" or "-"
 *   GEARP:<req>:<item>[:<where>:<bag>:<slot>]   -> GEARPR:<req>:0:<ok|err>:<message>, GEARPE      puts one in its slot, from the place named (as TRPD), else from the bags, the bank, or off the character
 *   GEARA:<req>:<card>:<variant>                -> the same; puts in everything of that variant that the character carries or has in its bank, and answers how many
 *   GEART:<req>:<item>                          -> the same; takes it out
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
#include "Bag.h"
#include "DBCStores.h"
#include "DatabaseEnv.h"
#include "GameTime.h"
#include "Item.h"
#include "Log.h"
#include "ObjectMgr.h"
#include "Player.h"
#include "QuestDef.h"
#include "ScriptMgr.h"
#include "StringFormat.h"
#include "Tokenize.h"
#include "WorldSession.h"
#include <algorithm>
#include <array>
#include <iterator>
#include <map>
#include <mutex>
#include <set>
#include <string>
#include <unordered_map>
#include <unordered_set>
#include <vector>

namespace
{
    using namespace Journal;

    constexpr char GROUP_DUNGEON = 'D';
    constexpr char GROUP_RAID = 'R';
    constexpr char GROUP_CRAFTED = 'C';
    constexpr char GROUP_JEWELRY = 'J';
    constexpr char GROUP_PVP = 'P';
    constexpr char GROUP_LEGENDARY = 'L';
    constexpr char GROUP_LEGENDARY_ARMOR = 'A';
    constexpr char GROUP_FINAL_BOSS = 'B';
    constexpr char GROUP_FAMOUS = 'F';
    constexpr char GROUP_PVP_WEAPON = 'W';
    constexpr char GROUP_SET_WEAPON = 'S';
    constexpr char GROUP_HEIRLOOM = 'H';
    constexpr char GROUP_FINAL_JEWEL = 'E';
    constexpr char GROUP_PVP_JEWEL = 'N';

    // Slots of a card beyond InventoryType: the second ring and trinket of a jewelry set.
    constexpr uint8 SLOT_SECOND_FINGER = 41;
    constexpr uint8 SLOT_SECOND_TRINKET = 42;

    constexpr uint32 CLASSMASK_ALL = 0x5FF;
    constexpr uint32 ITEM_QUALITY_LEGEND = 5;
    constexpr uint32 ITEM_CLASS_CURRENCY = 10;
    constexpr uint32 OWN_SETS = 100000; // set IDs from here on are not in ItemSet.dbc (tools/build_gear_sets.py, OWN)
    constexpr std::size_t MAX_TOKENS = 4;
    constexpr std::size_t MAX_CHAIN = 25;
    constexpr std::size_t MAX_REASON = 200;

    // What a card holds, for the addon's Kind filter (TofuGear.lua, KINDS).
    enum Kinds : uint32
    {
        KIND_SET      = 0x001,
        KIND_SWORD    = 0x002,
        KIND_AXE      = 0x004,
        KIND_MACE     = 0x008,
        KIND_DAGGER   = 0x010,
        KIND_FIST     = 0x020,
        KIND_POLEARM  = 0x040,
        KIND_STAFF    = 0x080,
        KIND_RANGED   = 0x100,
        KIND_WAND     = 0x200,
        KIND_SHIELD   = 0x400,
        KIND_OFF_HAND = 0x800,
        KIND_OTHER    = 0x1000,
    };

    uint32 KindOf(ItemTemplate const* proto)
    {
        if (proto->Class == ITEM_CLASS_WEAPON)
            switch (proto->SubClass)
            {
                case ITEM_SUBCLASS_WEAPON_SWORD: case ITEM_SUBCLASS_WEAPON_SWORD2: return KIND_SWORD;
                case ITEM_SUBCLASS_WEAPON_AXE: case ITEM_SUBCLASS_WEAPON_AXE2: return KIND_AXE;
                case ITEM_SUBCLASS_WEAPON_MACE: case ITEM_SUBCLASS_WEAPON_MACE2: return KIND_MACE;
                case ITEM_SUBCLASS_WEAPON_DAGGER: return KIND_DAGGER;
                case ITEM_SUBCLASS_WEAPON_FIST: return KIND_FIST;
                case ITEM_SUBCLASS_WEAPON_POLEARM: return KIND_POLEARM;
                case ITEM_SUBCLASS_WEAPON_STAFF: return KIND_STAFF;
                case ITEM_SUBCLASS_WEAPON_BOW: case ITEM_SUBCLASS_WEAPON_GUN: case ITEM_SUBCLASS_WEAPON_CROSSBOW: case ITEM_SUBCLASS_WEAPON_THROWN: return KIND_RANGED;
                case ITEM_SUBCLASS_WEAPON_WAND: return KIND_WAND;
                default: return KIND_OTHER;
            }
        switch (proto->InventoryType)
        {
            case INVTYPE_SHIELD: return KIND_SHIELD;
            case INVTYPE_HOLDABLE: case INVTYPE_RELIC: return KIND_OFF_HAND;
            default: return KIND_OTHER;
        }
    }

    // PvP seasons by the start of a piece's name, longest first where one name starts another.
    struct Season
    {
        char const* prefix;
        char const* label;
        uint16 sort;
    };

    constexpr Season SEASONS[] = {
        { "Knight-Lieutenant's", "Officer, Rare (Rank 7 to 10)", 50 },
        { "Blood Guard's", "Officer, Rare (Rank 7 to 10)", 50 },
        { "Knight-Captain's", "Officer, Rare (Rank 7 to 10)", 50 },
        { "Legionnaire's", "Officer, Rare (Rank 7 to 10)", 50 },
        { "Lieutenant Commander's", "Officer, Rare (Rank 7 to 10)", 50 },
        { "Champion's", "Officer, Rare (Rank 7 to 10)", 50 },
        { "Grand Marshal's", "Burning Crusade Honor", 52 },
        { "High Warlord's", "Burning Crusade Honor", 52 },
        { "Field Marshal's", "Officer, Epic (Rank 12 and 13)", 51 },
        { "Warlord's", "Officer, Epic (Rank 12 and 13)", 51 },
        { "Marshal's", "Officer, Epic (Rank 12 and 13)", 51 },
        { "General's", "Officer, Epic (Rank 12 and 13)", 51 },
        { "Merciless Gladiator's", "Merciless (S2)", 54 },
        { "Vengeful Gladiator's", "Vengeful (S3)", 55 },
        { "Brutal Gladiator's", "Brutal (S4)", 56 },
        { "Savage Gladiator's", "Savage Honor (S5)", 57 },
        { "Hateful Gladiator's", "Hateful Honor (S5)", 58 },
        { "Deadly Gladiator's", "Deadly (S5)", 59 },
        { "Furious Gladiator's", "Furious (S6)", 60 },
        { "Relentless Gladiator's", "Relentless (S7)", 61 },
        { "Wrathful Gladiator's", "Wrathful (S8)", 62 },
        { "Gladiator's", "Gladiator (S1)", 53 },
    };
    // Burning Crusade's level 70 rare PvP sets (Dreadweave, Satin, ...) carry no rank in their names.
    constexpr uint32 TBC_HONOR_ITEM_LEVEL = 115;
    constexpr char const* TBC_HONOR_LABEL = "Burning Crusade Honor";
    constexpr uint16 TBC_HONOR_SORT = 52;

    // Variant labels of the tiers that come in several item levels (split = 1).
    char const* VariantLabel(uint32 itemLevel)
    {
        switch (itemLevel)
        {
            case 200: case 219: case 232: case 251: return "10 player";
            case 213: case 226: return "25 player";
            case 245: case 264: return "25 player or 10 heroic";
            case 258: case 277: return "25 heroic";
            default: return nullptr;
        }
    }

    uint8 SlotOf(uint32 inventoryType)
    {
        return inventoryType == INVTYPE_ROBE ? uint8(INVTYPE_CHEST) : uint8(inventoryType);
    }

    uint32 ClassesOf(ItemTemplate const* proto)
    {
        uint32 mask = proto->AllowableClass & CLASSMASK_ALL;
        return mask == CLASSMASK_ALL ? 0 : mask;
    }

    // Items of the database that nobody is meant to see.
    bool Unlisted(std::string const& name)
    {
        return Shared::IsMarked(name, { "unused", "[ph]", "(ph)", "zzold", "(dnd)", "[dnd]", "test", "deprecated", "monster -", "qa " }, { "zz", "old ", "[" });
    }

    // Legendaries that were only ever developers' items, whose names don't say so: Crafty's Pole, and Ashbringer with "Extra Effects".
    bool IsDevelopers(uint32 item)
    {
        return item == 43651 || item == 50442;
    }

    // The weapons the raid takes from Kael'thas and turns on him: they last 15 minutes, and only in Tempest Keep.
    constexpr std::array<uint32, 6> KAEL_THAS = { 30311, 30312, 30313, 30316, 30317, 30318 }; // Warp Slicer, Infinity Blade, Staff of Disintegration, Devastation, Cosmic Infuser, Netherstrand Longbow

    // The Gear Vault's Legendary Armor.
    struct ArmorCard
    {
        uint32 item;
        char const* reason;
    };
    constexpr std::array<ArmorCard, 3> LEGENDARY_ARMOR =
    { {
        { 30314, "The shield among the weapons of Kael'thas. It lasts 15 minutes, and only in Tempest Keep." }, // Phaseshift Bulwark
        { 17782, "One of the two legendary necklaces in the game's data." }, // Talisman of Binding Shard
        { 17783, "One of the two legendary necklaces in the game's data." }  // Talisman of Binding Fragment
    } };

    // ---- filled at startup by the provider (never changed after, so map threads may read them) ------

    struct SetRow
    {
        char group = GROUP_RAID;
        std::string tier;
        uint16 sort = 0;
        bool split = false;
        uint8 faction = 0;
        uint32 classMask = 0;
        std::string name;              // of a set of our own
    };

    struct OwnPiece
    {
        uint32 item = 0;
        uint32 version = 0;
        std::string label;
    };

    struct ChainStep
    {
        uint32 quest = 0;
        std::vector<std::pair<uint32, uint32>> items; // required item, count
    };

    struct Candidate // one card before the sources are known
    {
        char group = GROUP_RAID;
        std::string tier;
        uint16 sort = 0;
        uint32 set = 0;
        uint8 faction = 0;
        uint32 classMask = 0;          // the seed's override, 0: from the pieces
        std::string name;
        std::map<uint32, std::vector<uint32>> variants; // variant key -> items
        std::map<uint32, std::string> labels;           // variant key -> label
        std::vector<ChainStep> chain;  // legendaries
        std::string reason;            // why it is collected (weapon cards)
    };

    std::vector<Candidate> sCandidates;
    bool sListsRead = false;                                      // whether every table of the lists was there
    std::unordered_set<uint32> sTracked;                          // items a character's "seen" record keeps
    std::unordered_map<uint32, std::vector<uint32>> sTokens;      // piece -> tokens it is bought or turned in with

    // ---- built on the first request (the source lookup is ready then) -------------------------------

    struct Piece
    {
        uint32 item = 0;
        uint8 slot = 0;
        uint8 era = 0;
        uint8 until = 0;           // the stage from which nothing gives it; 0 for never
        uint32 bits = 0;
        uint32 classMask = 0;
    };

    struct Variant
    {
        uint32 key = 0;
        uint32 itemLevel = 0;
        uint32 quality = 0;
        std::string label;
        std::vector<Piece> pieces;
        std::vector<uint8> slots;  // distinct slots, in piece order
    };

    struct Card
    {
        uint32 id = 0;
        char group = GROUP_RAID;
        std::string tier;
        uint16 sort = 0;
        uint8 faction = 0;
        uint32 classMask = 0;
        uint8 era = 0;
        uint8 until = 0;           // the stage from which it can't be completed any more; 0 for never
        std::string name;
        std::vector<Variant> variants;
        std::vector<ChainStep> chain;
        std::string reason;
        uint32 quality = 0;
        uint32 kinds = 0;
        bool lost = false;         // nothing on this realm gives any of it
    };

    // The raid of a row of Raid Tiers, Final Boss Weapons, and Set Weapons, by its place in the row's order (tools/build_gear_sets.py, tools/build_armory_weapons.py): a card belongs to the stage of its raid even when a piece of it can be had sooner. The level 60 Naxxramas has none, because its map is that of the level 80 one.
    struct RaidMap
    {
        bool sets;    // Raid Tiers and Set Weapons, else Final Boss Weapons
        uint16 sort;
        uint32 map;
    };

    constexpr RaidMap RAID_MAPS[] = {
        { true, 30, 469 }, { true, 32, 309 }, { true, 33, 509 }, { true, 35, 531 }, { true, 50, 532 }, { true, 60, 548 }, { true, 70, 534 }, { true, 80, 533 }, { true, 90, 603 }, { true, 100, 649 }, { true, 110, 631 },
        { false, 3, 469 }, { false, 4, 309 }, { false, 5, 509 }, { false, 6, 531 }, { false, 8, 532 }, { false, 9, 565 }, { false, 10, 544 }, { false, 11, 548 }, { false, 12, 550 }, { false, 13, 534 }, { false, 14, 564 },
        { false, 15, 568 }, { false, 16, 580 }, { false, 17, 533 }, { false, 18, 615 }, { false, 19, 616 }, { false, 20, 603 }, { false, 21, 649 }, { false, 22, 649 }, { false, 23, 631 },
    };

    uint8 StageOf(Card const& c)
    {
        bool const sets = c.group == GROUP_RAID || c.group == GROUP_SET_WEAPON;
        if (sets || c.group == GROUP_FINAL_BOSS || c.group == GROUP_FINAL_JEWEL)
            for (RaidMap const& r : RAID_MAPS)
                if (r.sets == sets && r.sort == c.sort)
                    return std::max(c.era, Index::MapEra(r.map));
        return c.era;
    }

    std::vector<Card> sCards;
    std::unordered_map<uint32, std::vector<uint32>> sSharing; // item -> every item that fits its slot, itself too
    bool sBuilt = false;

    // ---- per character: items seen since install -----------------------------------------------------

    std::mutex sSeenLock;
    std::unordered_map<uint32, std::unordered_set<uint32>> sSeen; // character guid -> items

    // ---- startup ------------------------------------------------------------------------------------

    std::map<uint32, SetRow> LoadSetRows()
    {
        std::map<uint32, SetRow> rows;
        QueryResult result = WorldDatabase.Query("SELECT `set_id`, `group`, `tier`, `sort`, `split`, `faction`, `class_mask`, `name` FROM `mod_forever_journal_tofu_gear_set`");
        if (!result)
        {
            LOG_ERROR("module", "mod-forever-journal: Gear tab: mod_forever_journal_tofu_gear_set is empty or missing; only legendaries are listed");
            sListsRead = false;
            return rows;
        }
        do
        {
            Field* f = result->Fetch();
            SetRow& r = rows[f[0].Get<uint32>()];
            std::string group = f[1].Get<std::string>();
            r.group = group.empty() ? GROUP_RAID : group[0];
            r.tier = f[2].Get<std::string>();
            r.sort = f[3].Get<uint16>();
            r.split = f[4].Get<uint8>() != 0;
            r.faction = f[5].Get<uint8>();
            r.classMask = f[6].Get<uint32>();
            r.name = f[7].Get<std::string>();
        } while (result->NextRow());
        return rows;
    }

    // The pieces of the sets of our own.
    std::map<uint32, std::vector<OwnPiece>> LoadOwnPieces()
    {
        std::map<uint32, std::vector<OwnPiece>> out;
        if (QueryResult result = WorldDatabase.Query("SELECT `set_id`, `item`, `version`, `label` FROM `mod_forever_journal_tofu_gear_set_item` ORDER BY `item`"))
        {
            do
            {
                Field* f = result->Fetch();
                if (sObjectMgr->GetItemTemplate(f[1].Get<uint32>()))
                    out[f[0].Get<uint32>()].push_back({ f[1].Get<uint32>(), f[2].Get<uint8>(), f[3].Get<std::string>() });
            } while (result->NextRow());
        }
        else
        {
            sListsRead = false;
            LOG_ERROR("module", "mod-forever-journal: Gear tab: mod_forever_journal_tofu_gear_set_item is empty or missing; Shard of the Gods and the Chancellor's sets are not listed");
        }
        return out;
    }

    std::string SetName(uint32 set)
    {
        if (ItemSetEntry const* entry = sItemSetStore.LookupEntry(set))
            return DbcString(entry->name);
        return Acore::StringFormat("Set {}", set);
    }

    Season const* SeasonOf(std::string const& itemName)
    {
        for (Season const& s : SEASONS)
            if (itemName.rfind(s.prefix, 0) == 0)
                return &s;
        return nullptr;
    }

    // "Gladiator's Regalia" for a Deadly piece is "Deadly Gladiator's Regalia".
    std::string SeasonCardName(std::string const& setName, Season const* season)
    {
        static std::string const base = "Gladiator's";
        std::string prefix = season ? season->prefix : "";
        if (setName.rfind(base, 0) == 0 && prefix.size() > base.size() && prefix.compare(prefix.size() - base.size(), base.size(), base) == 0)
            return prefix + setName.substr(base.size());
        return setName;
    }

    void AddSetCandidates(std::map<uint32, SetRow> const& rows)
    {
        // set -> its items, from item_template (the DBC lists only one version of each piece)
        std::map<uint32, std::vector<ItemTemplate const*>> bySet;
        for (auto const& [entry, proto] : *sObjectMgr->GetItemTemplateStore())
            if (proto.ItemSet && rows.count(proto.ItemSet))
                bySet[proto.ItemSet].push_back(&proto);

        for (auto const& [set, items] : bySet)
        {
            SetRow const& row = rows.at(set);
            std::string setName = SetName(set);
            if (row.group != GROUP_PVP)
            {
                Candidate c;
                c.group = row.group;
                c.tier = row.tier;
                c.sort = row.sort;
                c.set = set;
                c.faction = row.faction;
                c.classMask = row.classMask;
                c.name = setName;
                for (ItemTemplate const* proto : items)
                {
                    uint32 key = row.split ? proto->ItemLevel * 10 + proto->Quality : 0;
                    c.variants[key].push_back(proto->ItemId);
                    if (row.split && !c.labels.count(key))
                    {
                        char const* label = VariantLabel(proto->ItemLevel);
                        c.labels[key] = label ? label : Acore::StringFormat("Item level {}", proto->ItemLevel);
                    }
                }
                sCandidates.push_back(std::move(c));
                continue;
            }
            // PvP: one card per season the set's pieces belong to.
            std::map<uint16, Candidate> bySeason;
            for (ItemTemplate const* proto : items)
            {
                Season const* season = SeasonOf(proto->Name1);
                std::string label = season ? season->label : "";
                uint16 sort = season ? season->sort : 0;
                if (!season)
                {
                    if (proto->ItemLevel != TBC_HONOR_ITEM_LEVEL)
                        continue; // stock test pieces ("LK Arena 6 ...")
                    label = TBC_HONOR_LABEL;
                    sort = TBC_HONOR_SORT;
                }
                Candidate& c = bySeason[sort];
                if (c.name.empty())
                {
                    c.group = GROUP_PVP;
                    c.tier = label;
                    c.sort = sort;
                    c.set = set;
                    c.faction = row.faction;
                    c.classMask = row.classMask;
                    c.name = SeasonCardName(setName, season);
                }
                uint32 key = proto->ItemLevel * 10 + proto->Quality;
                c.variants[key].push_back(proto->ItemId);
                if (!c.labels.count(key))
                {
                    std::string prefix = season ? season->prefix : "";
                    c.labels[key] = prefix.empty() ? Acore::StringFormat("Item level {}", proto->ItemLevel) : prefix;
                }
            }
            for (auto& [sort, c] : bySeason)
                sCandidates.push_back(std::move(c));
        }

        for (auto const& [set, pieces] : LoadOwnPieces())
        {
            auto const itr = rows.find(set);
            if (set < OWN_SETS || itr == rows.end())
                continue;
            SetRow const& row = itr->second;
            Candidate c;
            c.group = row.group;
            c.tier = row.tier;
            c.sort = row.sort;
            c.set = set;
            c.faction = row.faction;
            c.classMask = row.classMask;
            c.name = row.name;
            for (OwnPiece const& p : pieces)
            {
                c.variants[p.version].push_back(p.item);
                c.labels[p.version] = p.label;
            }
            sCandidates.push_back(std::move(c));
        }
    }

    bool IsHeld(ItemTemplate const* proto)
    {
        return proto->Class == ITEM_CLASS_WEAPON || proto->InventoryType == INVTYPE_SHIELD || proto->InventoryType == INVTYPE_HOLDABLE || proto->InventoryType == INVTYPE_RELIC;
    }

    // Takes what is held out of the sets among the candidates and gives it cards of its own, one for each name. A set of nothing else stays as it is.
    void SplitSetWeapons()
    {
        std::vector<Candidate> weapons;
        for (Candidate& c : sCandidates)
        {
            bool armor = false;
            for (auto const& [key, items] : c.variants)
                for (uint32 item : items)
                    armor |= !IsHeld(sObjectMgr->GetItemTemplate(item));
            if (!armor)
                continue;
            std::map<std::string, Candidate> byName;
            for (auto itr = c.variants.begin(); itr != c.variants.end();)
            {
                std::vector<uint32>& items = itr->second;
                for (uint32 item : items)
                {
                    ItemTemplate const* proto = sObjectMgr->GetItemTemplate(item);
                    // A relic is held by nobody's hand, so it gets no card.
                    if (!IsHeld(proto) || proto->InventoryType == INVTYPE_RELIC)
                        continue;
                    Candidate& w = byName[proto->Name1];
                    if (w.name.empty())
                    {
                        w.group = GROUP_SET_WEAPON;
                        w.tier = c.tier;
                        w.sort = c.sort;
                        w.faction = c.faction;
                        w.classMask = c.classMask;
                        w.name = proto->Name1;
                        w.reason = Acore::StringFormat("Belongs to the set {}, whose armor is in Armory.", c.name);
                    }
                    w.variants[itr->first].push_back(item);
                    if (auto label = c.labels.find(itr->first); label != c.labels.end())
                        w.labels[itr->first] = label->second;
                }
                items.erase(std::remove_if(items.begin(), items.end(), [](uint32 item) { return IsHeld(sObjectMgr->GetItemTemplate(item)); }), items.end());
                itr = items.empty() ? c.variants.erase(itr) : std::next(itr);
            }
            for (auto& [name, w] : byName)
                weapons.push_back(std::move(w));
        }
        std::move(weapons.begin(), weapons.end(), std::back_inserter(sCandidates));
    }

    // Classic, The Burning Crusade, and Wrath of the Lich King, by item level.
    void FileByExpansion(Candidate& c, ItemTemplate const& proto)
    {
        c.tier = proto.ItemLevel <= 92 ? "Classic" : proto.ItemLevel <= 164 ? "The Burning Crusade" : "Wrath of the Lich King";
        c.sort = proto.ItemLevel <= 92 ? 1 : proto.ItemLevel <= 164 ? 2 : 3;
    }

    void AddLegendaryArmor()
    {
        for (ArmorCard const& a : LEGENDARY_ARMOR)
        {
            ItemTemplate const* proto = sObjectMgr->GetItemTemplate(a.item);
            if (!proto)
                continue;
            Candidate c;
            c.group = GROUP_LEGENDARY_ARMOR;
            c.name = proto->Name1;
            c.reason = a.reason;
            FileByExpansion(c, *proto);
            c.variants[0].push_back(a.item);
            sCandidates.push_back(std::move(c));
        }
    }

    // Every quality 5 item worth a look, one card per name, with the quest chain that rewards it.
    void AddLegendaryCandidates()
    {
        // quest -> the quest before it in its chain
        std::unordered_map<uint32, uint32> before;
        std::unordered_map<uint32, std::vector<uint32>> rewardedBy; // item -> quests
        for (auto const& [id, quest] : sObjectMgr->GetQuestTemplates())
        {
            if (quest->GetPrevQuestId() > 0)
                before.emplace(id, uint32(quest->GetPrevQuestId()));
            for (uint32 next : { quest->GetNextQuestInChain(), quest->GetNextQuestId() })
                if (next)
                    before.emplace(next, id);
            for (uint32 i = 0; i < QUEST_REWARDS_COUNT; ++i)
                if (quest->RewardItemId[i])
                    rewardedBy[quest->RewardItemId[i]].push_back(id);
            for (uint32 i = 0; i < QUEST_REWARD_CHOICES_COUNT; ++i)
                if (quest->RewardChoiceItemId[i])
                    rewardedBy[quest->RewardChoiceItemId[i]].push_back(id);
        }

        std::map<std::string, Candidate> byName;
        for (auto const& [entry, proto] : *sObjectMgr->GetItemTemplateStore())
        {
            // One that is gone after some minutes is a boss fight's tool (Andonisus).
            bool const tool = proto.Duration && std::find(KAEL_THAS.begin(), KAEL_THAS.end(), entry) == KAEL_THAS.end();
            if (proto.Quality != ITEM_QUALITY_LEGEND || proto.Class != ITEM_CLASS_WEAPON || tool || Unlisted(proto.Name1) || IsDevelopers(entry))
                continue;
            Candidate& c = byName[proto.Name1];
            if (c.name.empty())
            {
                c.group = GROUP_LEGENDARY;
                c.name = proto.Name1;
                FileByExpansion(c, proto);
            }
            c.variants[0].push_back(proto.ItemId);
            if (!c.chain.empty())
                continue;
            auto rewards = rewardedBy.find(proto.ItemId);
            if (rewards == rewardedBy.end())
                continue;
            // The chain of the first quest that rewards it, walked back to its start.
            std::vector<uint32> quests;
            std::unordered_set<uint32> walked;
            uint32 start = *std::min_element(rewards->second.begin(), rewards->second.end());
            for (uint32 q = start; q && quests.size() < MAX_CHAIN && walked.insert(q).second;)
            {
                quests.push_back(q);
                auto prev = before.find(q);
                q = prev == before.end() ? 0 : prev->second;
            }
            std::reverse(quests.begin(), quests.end());
            for (uint32 q : quests)
            {
                Quest const* quest = sObjectMgr->GetQuestTemplate(q);
                if (!quest)
                    continue;
                ChainStep step;
                step.quest = q;
                for (uint32 i = 0; i < QUEST_ITEM_OBJECTIVES_COUNT; ++i)
                    if (quest->RequiredItemId[i])
                        step.items.emplace_back(quest->RequiredItemId[i], quest->RequiredItemCount[i]);
                c.chain.push_back(std::move(step));
            }
        }
        for (auto& [name, c] : byName)
            sCandidates.push_back(std::move(c));
    }

    // Heirlooms that only a fighter wants: their stats grow with resilience.
    bool IsPvpHeirloom(ItemTemplate const& proto)
    {
        ScalingStatDistributionEntry const* scaling = proto.ScalingStatDistribution ? sScalingStatDistributionStore.LookupEntry(proto.ScalingStatDistribution) : nullptr;
        if (scaling)
            for (int32 stat : scaling->StatMod)
                if (stat == ITEM_MOD_RESILIENCE_RATING)
                    return true;
        return false;
    }

    // Heirlooms, one card each: PvP before PvE, the armor by its type at level 80 and jewelry apart.
    void AddHeirloomCandidates()
    {
        std::map<std::string, Candidate> byName;
        for (auto const& [entry, proto] : *sObjectMgr->GetItemTemplateStore())
        {
            if (proto.Quality != ITEM_QUALITY_HEIRLOOM || (proto.Class != ITEM_CLASS_WEAPON && proto.Class != ITEM_CLASS_ARMOR) || Unlisted(proto.Name1))
                continue;
            Candidate& c = byName[proto.Name1];
            c.group = GROUP_HEIRLOOM;
            c.name = proto.Name1;
            bool const jewelry = proto.InventoryType == INVTYPE_TRINKET || proto.InventoryType == INVTYPE_FINGER || proto.InventoryType == INVTYPE_NECK;
            bool const pvp = IsPvpHeirloom(proto);
            std::string const side = pvp ? "PvP" : "PvE";
            char const* armor = jewelry ? "Jewelry" : proto.SubClass == ITEM_SUBCLASS_ARMOR_PLATE ? "Plate" : proto.SubClass == ITEM_SUBCLASS_ARMOR_MAIL ? "Mail" : proto.SubClass == ITEM_SUBCLASS_ARMOR_LEATHER ? "Leather" : "Cloth";
            c.tier = proto.Class == ITEM_CLASS_WEAPON ? side + " Weapons" : side + ": " + armor;
            c.sort = pvp ? 1 : 2;
            c.variants[0].push_back(proto.ItemId);
        }
        for (auto& [name, c] : byName)
            sCandidates.push_back(std::move(c));
    }

    // Final Boss Weapons (B), Famous Weapons (F), PvP Weapons (W), and the jewelry of final bosses (E) and of PvP (N): the cards of mod_forever_journal_tofu_gear_card with the items of mod_forever_journal_tofu_gear_weapon (tools/build_armory_weapons.py).
    void AddWeaponCandidates()
    {
        QueryResult cards = WorldDatabase.Query("SELECT `Card`, `Group`, `Tier`, `Sort`, `Name`, `Reason` FROM `mod_forever_journal_tofu_gear_card`");
        QueryResult items = WorldDatabase.Query("SELECT `Card`, `ItemID`, `Version`, `Label`, `MadeFrom` FROM `mod_forever_journal_tofu_gear_weapon` ORDER BY `ItemID`");
        if (!cards || !items)
        {
            LOG_ERROR("module", "mod-forever-journal: mod_forever_journal_tofu_gear_card or mod_forever_journal_tofu_gear_weapon is empty or missing; the Gear Vault has no Final Boss Weapons, Famous Weapons, or PvP Weapons");
            sListsRead = false;
            return;
        }
        std::map<uint32, Candidate> byCard;
        do
        {
            Field* f = cards->Fetch();
            std::string const group = f[1].Get<std::string>();
            Candidate& c = byCard[f[0].Get<uint32>()];
            c.group = group == "B" ? GROUP_FINAL_BOSS : group == "W" ? GROUP_PVP_WEAPON : group == "E" ? GROUP_FINAL_JEWEL : group == "N" ? GROUP_PVP_JEWEL : GROUP_FAMOUS;
            c.tier = f[2].Get<std::string>();
            c.sort = f[3].Get<uint16>();
            c.name = f[4].Get<std::string>();
            c.reason = f[5].Get<std::string>();
        } while (cards->NextRow());
        do
        {
            Field* f = items->Fetch();
            auto card = byCard.find(f[0].Get<uint32>());
            ItemTemplate const* proto = sObjectMgr->GetItemTemplate(f[1].Get<uint32>());
            if (card == byCard.end() || !proto)
                continue;
            Candidate& c = card->second;
            uint32 const version = f[2].Get<uint8>();
            c.variants[version].push_back(proto->ItemId);
            c.labels[version] = f[3].Get<std::string>();
            // A weapon only one side can take, as the versions of the Trial of the Crusader.
            c.faction = proto->HasFlag2(ITEM_FLAG2_FACTION_ALLIANCE) ? 1 : proto->HasFlag2(ITEM_FLAG2_FACTION_HORDE) ? 2 : 0;
            // What it is made from by use, which the source lookup does not know.
            std::string const madeFrom = f[4].Get<std::string>();
            for (std::string_view part : Acore::Tokenize(madeFrom, ' ', false))
                if (uint32 id = 0; ParseUInt(part, id) && sObjectMgr->GetItemTemplate(id))
                    sTokens[proto->ItemId].push_back(id);
        } while (items->NextRow());
        for (auto& [id, c] : byCard)
            if (!c.variants.empty())
                sCandidates.push_back(std::move(c));
    }

    // The tokens each piece is bought or turned in with: vendor extended cost items and quest required items, currencies left out.
    void FindTokens()
    {
        auto add = [](uint32 piece, uint32 token)
        {
            ItemTemplate const* proto = sObjectMgr->GetItemTemplate(token);
            if (!proto || proto->Class == ITEM_CLASS_CURRENCY || token == piece)
                return;
            std::vector<uint32>& list = sTokens[piece];
            if (list.size() < MAX_TOKENS && std::find(list.begin(), list.end(), token) == list.end())
                list.push_back(token);
        };
        for (auto const& [entry, cinfo] : *sObjectMgr->GetCreatureTemplates())
        {
            VendorItemData const* vendor = sObjectMgr->GetNpcVendorItemList(entry);
            if (!vendor)
                continue;
            for (VendorItem const* v : vendor->m_items)
            {
                if (!v || !v->ExtendedCost || !sTracked.count(v->item))
                    continue;
                if (ItemExtendedCostEntry const* cost = sItemExtendedCostStore.LookupEntry(v->ExtendedCost))
                    for (uint32 i = 0; i < MAX_ITEM_EXTENDED_COST_REQUIREMENTS; ++i)
                        if (cost->reqitem[i])
                            add(v->item, cost->reqitem[i]);
            }
        }
        for (auto const& [id, quest] : sObjectMgr->GetQuestTemplates())
        {
            std::vector<uint32> pieces;
            for (uint32 i = 0; i < QUEST_REWARDS_COUNT; ++i)
                if (quest->RewardItemId[i] && sTracked.count(quest->RewardItemId[i]))
                    pieces.push_back(quest->RewardItemId[i]);
            for (uint32 i = 0; i < QUEST_REWARD_CHOICES_COUNT; ++i)
                if (quest->RewardChoiceItemId[i] && sTracked.count(quest->RewardChoiceItemId[i]))
                    pieces.push_back(quest->RewardChoiceItemId[i]);
            for (uint32 piece : pieces)
                for (uint32 i = 0; i < QUEST_ITEM_OBJECTIVES_COUNT; ++i)
                    if (quest->RequiredItemId[i])
                        add(piece, quest->RequiredItemId[i]);
        }
    }

    // Runs once at startup, from the source lookup (JournalSources.h).
    void Provide(std::vector<uint32>& items, std::vector<uint32>& /*spells*/)
    {
        sCandidates.clear();
        sTracked.clear();
        sTokens.clear();
        sListsRead = true;
        AddSetCandidates(LoadSetRows());
        SplitSetWeapons(); // before the others, which are weapons themselves
        AddLegendaryCandidates();
        AddLegendaryArmor();
        AddWeaponCandidates();
        AddHeirloomCandidates();
        for (Candidate const& c : sCandidates)
            for (auto const& [key, list] : c.variants)
                sTracked.insert(list.begin(), list.end());
        FindTokens();

        std::unordered_set<uint32> wanted(sTracked.begin(), sTracked.end());
        for (auto const& [piece, tokens] : sTokens)
            wanted.insert(tokens.begin(), tokens.end());
        for (Candidate const& c : sCandidates)
            for (ChainStep const& step : c.chain)
                for (auto const& [item, count] : step.items)
                    wanted.insert(item);
        items.insert(items.end(), wanted.begin(), wanted.end());
        LOG_INFO("module", "mod-forever-journal: Gear tab: {} candidates, {} pieces, {} items looked up", sCandidates.size(), sTracked.size(), wanted.size());
    }

    // Of two stages at which something ends, the first; 0 is never.
    uint8 Sooner(uint8 a, uint8 b)
    {
        return a && b ? std::min(a, b) : std::max(a, b);
    }

    // A slot ends when the last make of its piece does, a version with its first slot, and a card with its last version.
    uint8 EndOfCard(Card const& c)
    {
        uint8 last = 0;
        for (Variant const& v : c.variants)
        {
            std::map<uint8, std::pair<uint8, bool>> slots; // slot -> its end, and whether a make stays
            for (Piece const& p : v.pieces)
            {
                if (!p.bits && !p.until)
                    continue; // no source: says nothing
                auto& [end, stays] = slots[p.slot];
                end = std::max(end, p.until);
                stays |= !p.until;
            }
            uint8 first = 0;
            for (auto const& [slot, state] : slots)
                if (!state.second)
                    first = Sooner(first, state.first);
            if (!first)
                return 0;
            last = std::max(last, first);
        }
        return last;
    }

    // The stage of what nothing gives: the first of the expansion it was made for.
    uint8 StageOfLost(ItemTemplate const* proto)
    {
        return proto->Quality == ITEM_QUALITY_HEIRLOOM || proto->RequiredLevel > 70 ? 13 : proto->RequiredLevel > 60 ? 8 : 0;
    }

    // After startup: keep what has a source on this realm, and mark what has none.
    void Ensure()
    {
        if (sBuilt || !Sources::Ready())
            return;
        sBuilt = true;
        sCards.clear();
        sSharing.clear();
        for (Candidate const& c : sCandidates)
        {
            Card card;
            card.group = c.group;
            card.tier = c.tier;
            card.sort = c.sort;
            card.faction = c.faction;
            card.name = c.name;
            card.chain = c.chain;
            card.reason = c.reason;
            bool const isSet = c.group == GROUP_DUNGEON || c.group == GROUP_RAID || c.group == GROUP_CRAFTED || c.group == GROUP_JEWELRY || c.group == GROUP_PVP;
            if (isSet)
                card.kinds = KIND_SET;
            uint32 classes = 0;
            bool anyEra = false;
            std::vector<Variant> lost; // the versions that nothing gives
            for (auto const& [key, list] : c.variants)
            {
                Variant v;
                v.key = key;
                auto label = c.labels.find(key);
                v.label = label != c.labels.end() ? label->second : "";
                bool sourced = false;
                for (uint32 item : list)
                {
                    ItemTemplate const* proto = sObjectMgr->GetItemTemplate(item);
                    if (!proto)
                        continue;
                    Piece p;
                    p.item = item;
                    p.slot = SlotOf(proto->InventoryType);
                    p.bits = Sources::SourceBits(Sources::KIND_ITEM, item);
                    p.era = Era::Of(Sources::KIND_ITEM, item);
                    p.until = Era::EndOf(Sources::KIND_ITEM, item);
                    p.classMask = ClassesOf(proto);
                    v.itemLevel = std::max(v.itemLevel, proto->ItemLevel);
                    v.quality = std::max(v.quality, proto->Quality);
                    // Made by using other items: open once they all are.
                    auto const parts = sTokens.find(item);
                    bool const made = !p.bits && !c.reason.empty() && parts != sTokens.end();
                    if (made)
                    {
                        for (uint32 part : parts->second)
                        {
                            p.era = std::max(p.era, Era::Of(Sources::KIND_ITEM, part));
                            p.until = Sooner(p.until, Era::EndOf(Sources::KIND_ITEM, part));
                        }
                        classes |= p.classMask;
                    }
                    if (!isSet)
                        card.kinds |= KindOf(proto);
                    if (p.bits || made)
                    {
                        sourced = true;
                        if (!anyEra || p.era < card.era)
                            card.era = p.era;
                        anyEra = true;
                    }
                    v.pieces.push_back(p);
                }
                // The second of a pair of one-hand weapons has a slot of its own.
                if (!isSet)
                {
                    ItemTemplate const* first = nullptr;
                    for (Piece& p : v.pieces)
                    {
                        if (p.slot != INVTYPE_WEAPON)
                            continue;
                        ItemTemplate const* proto = sObjectMgr->GetItemTemplate(p.item);
                        if (!first)
                            first = proto;
                        else if (proto->Name1 != first->Name1)
                            p.slot = INVTYPE_WEAPONOFFHAND;
                    }
                }
                // A jewelry set asks for both of its rings and both of its trinkets, so the second has a slot of its own.
                if (c.group == GROUP_JEWELRY)
                {
                    std::map<uint8, std::string> first;
                    for (Piece& p : v.pieces)
                    {
                        if (p.slot != INVTYPE_FINGER && p.slot != INVTYPE_TRINKET)
                            continue;
                        std::string const& name = sObjectMgr->GetItemTemplate(p.item)->Name1;
                        auto const [itr, added] = first.emplace(p.slot, name);
                        if (!added && itr->second != name)
                            p.slot = p.slot == INVTYPE_FINGER ? SLOT_SECOND_FINGER : SLOT_SECOND_TRINKET;
                    }
                }
                // Slot order: the item's slot; within a slot the sourced items first.
                std::stable_sort(v.pieces.begin(), v.pieces.end(), [](Piece const& a, Piece const& b)
                {
                    if (a.slot != b.slot)
                        return a.slot < b.slot;
                    return (a.bits != 0) > (b.bits != 0);
                });
                for (Piece const& p : v.pieces)
                {
                    if (v.slots.empty() || v.slots.back() != p.slot)
                        v.slots.push_back(p.slot);
                    if (p.bits)
                        classes |= p.classMask;
                }
                if (!sourced)
                {
                    lost.push_back(std::move(v));
                    continue;
                }
                card.variants.push_back(std::move(v));
            }
            // A card of which nothing on this realm gives anything is listed as it is.
            card.lost = card.variants.empty() && !lost.empty() && GetConfig().showUnobtainable;
            if (card.lost)
            {
                card.variants = std::move(lost);
                card.era = StageOfLost(sObjectMgr->GetItemTemplate(card.variants[0].pieces[0].item));
                for (Variant const& v : card.variants)
                    for (Piece const& p : v.pieces)
                        classes |= p.classMask;
            }
            for (Variant const& v : card.variants)
            {
                for (Piece const& p : v.pieces)
                    for (Piece const& other : v.pieces)
                        if (other.slot == p.slot)
                            sSharing[p.item].push_back(other.item);
                card.quality = std::max(card.quality, v.quality);
            }
            if (card.variants.empty())
            {
                if (!c.reason.empty())
                    LOG_WARN("module", "mod-forever-journal: Gear Vault: no source found for {}, so its card is hidden", c.name);
                continue;
            }
            std::sort(card.variants.begin(), card.variants.end(), [](Variant const& a, Variant const& b) { return a.key < b.key; });
            card.classMask = c.classMask ? c.classMask : classes;
            card.until = EndOfCard(card);
            card.id = uint32(sCards.size()) + 1;
            sCards.push_back(std::move(card));
        }
        LOG_INFO("module", "mod-forever-journal: Gear tab: {} cards, {} of them unobtainable", sCards.size(), std::count_if(sCards.begin(), sCards.end(), [](Card const& c) { return c.lost; }));
    }

    // ---- what the character has ---------------------------------------------------------------------

    template<typename Fn>
    void ForEachItem(Player* player, Fn&& fn)
    {
        auto bagContents = [&](uint8 bagSlot)
        {
            if (Bag* bag = player->GetBagByPos(bagSlot))
                for (uint32 j = 0; j < bag->GetBagSize(); ++j)
                    if (Item* item = bag->GetItemByPos(uint8(j)))
                        fn(item->GetEntry());
        };
        for (uint8 slot = EQUIPMENT_SLOT_START; slot < INVENTORY_SLOT_ITEM_END; ++slot)
            if (Item* item = player->GetItemByPos(INVENTORY_SLOT_BAG_0, slot))
                fn(item->GetEntry());
        for (uint8 slot = INVENTORY_SLOT_BAG_START; slot < INVENTORY_SLOT_BAG_END; ++slot)
            bagContents(slot);
        for (uint8 slot = BANK_SLOT_ITEM_START; slot < BANK_SLOT_ITEM_END; ++slot)
            if (Item* item = player->GetItemByPos(INVENTORY_SLOT_BAG_0, slot))
                fn(item->GetEntry());
        for (uint8 slot = BANK_SLOT_BAG_START; slot < BANK_SLOT_BAG_END; ++slot)
            bagContents(slot);
    }

    void Record(Player* player, uint32 entry)
    {
        if (!sTracked.count(entry) || !Account::Tracked(player))
            return;
        uint32 guid = player->GetGUID().GetCounter();
        {
            std::lock_guard<std::mutex> lock(sSeenLock);
            if (!sSeen[guid].insert(entry).second)
                return;
        }
        CharacterDatabase.Execute("INSERT IGNORE INTO `mod_forever_journal_tofu_gear_seen` (`guid`, `item`, `first_seen`) VALUES ({}, {}, {})",
            guid, entry, uint32(GameTime::GetGameTime().count()));
    }

    // Everything listed the character has now, recorded as seen; returns it with everything seen before.
    std::unordered_set<uint32> Collected(Player* player)
    {
        std::unordered_set<uint32> have;
        ForEachItem(player, [&](uint32 entry)
        {
            if (sTracked.count(entry))
                have.insert(entry);
        });
        for (uint32 entry : have)
            Record(player, entry);
        std::lock_guard<std::mutex> lock(sSeenLock);
        auto itr = sSeen.find(player->GetGUID().GetCounter());
        if (itr != sSeen.end())
            have.insert(itr->second.begin(), itr->second.end());
        return have;
    }

    void LoadSeen(Player* player)
    {
        uint32 guid = player->GetGUID().GetCounter();
        std::unordered_set<uint32> seen;
        if (QueryResult result = CharacterDatabase.Query("SELECT `item` FROM `mod_forever_journal_tofu_gear_seen` WHERE `guid` = {}", guid))
        {
            do
                seen.insert(result->Fetch()[0].Get<uint32>());
            while (result->NextRow());
        }
        std::lock_guard<std::mutex> lock(sSeenLock);
        sSeen[guid] = std::move(seen);
    }

    // Filled slots of a variant.
    uint32 HaveSlots(Variant const& v, std::unordered_set<uint32> const& have)
    {
        uint32 count = 0;
        uint8 last = 0;
        bool first = true;
        bool counted = false;
        for (Piece const& p : v.pieces)
        {
            if (first || p.slot != last)
            {
                first = false;
                last = p.slot;
                counted = false;
            }
            if (!counted && have.count(p.item))
            {
                ++count;
                counted = true;
            }
        }
        return count;
    }

    // ---- commands -----------------------------------------------------------------------------------

    using Items = std::unordered_set<uint32>;
    using Keeps = std::map<uint32, Slots::Kept>;

    bool HasSlot(uint32 item)
    {
        return sSharing.count(item) != 0;
    }

    Slots::Store sSlots{ "mod_forever_journal_tofu_gear_slot", HasSlot, "Gear Vault slot" };

    // Where an item's slot is: with the trophy slots when it has one there.
    Slots::Store& StoreOf(uint32 item)
    {
        return Slots::HomeOf(sSlots, item);
    }

    // Every piece in a slot of the account.
    Keeps InSlots(Player* player)
    {
        return Slots::FilledIn(sSlots, player->GetSession()->GetAccountId());
    }

    Items Entries(Keeps const& keeps)
    {
        Items out;
        for (auto const& [item, kept] : keeps)
            out.insert(item);
        return out;
    }

    // The item that fills the slot this one fits, or 0.
    uint32 Occupant(Keeps const& keeps, uint32 item)
    {
        if (auto const itr = sSharing.find(item); itr != sSharing.end())
            for (uint32 other : itr->second)
                if (keeps.count(other))
                    return other;
        return 0;
    }

    // Where the character has each piece now: worn, or what can be put in from the bags and the bank.
    std::map<uint32, char> Carried(Player* player)
    {
        std::map<uint32, char> out;
        for (uint8 slot = EQUIPMENT_SLOT_START; slot < EQUIPMENT_SLOT_END; ++slot)
            if (Item* item = player->GetItemByPos(INVENTORY_SLOT_BAG_0, slot); item && HasSlot(item->GetEntry()))
                out[item->GetEntry()] = 'E';
        for (Slots::Store* store : { &sSlots, &Slots::Trophies() })
            for (auto const& [item, place] : Slots::Missing(player, *store))
                if (HasSlot(item))
                    out[item] = Player::IsBankPos(place.bag, place.slot) ? 'K' : 'B';
        return out;
    }

    // The variant with the most filled slots.
    std::size_t Best(Card const& c, Items const& have)
    {
        std::size_t best = 0;
        uint32 bestHave = 0;
        for (std::size_t i = 0; i < c.variants.size(); ++i)
        {
            Variant const& v = c.variants[i];
            uint32 const got = HaveSlots(v, have);
            if (i == 0 || got > bestHave || (got == bestHave && got == v.slots.size() && v.slots.size() > c.variants[best].slots.size()))
            {
                best = i;
                bestHave = got;
            }
        }
        return best;
    }

    void HandleCatalog(Player* player, std::string const& req)
    {
        Collected(player); // for "had before"
        Keeps const keeps = InSlots(player);
        Items const have = Entries(keeps);
        std::vector<std::string> rows;
        std::vector<std::string> more;
        uint32 complete = 0;
        rows.reserve(sCards.size());
        for (Card const& c : sCards)
        {
            std::size_t const best = Best(c, have);
            Variant const& shown = c.variants[best];
            uint32 const slots = uint32(shown.slots.size());
            uint32 const got = HaveSlots(shown, have);
            if (slots && got == slots)
                ++complete;
            rows.push_back(Acore::StringFormat("C,{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{}", c.id, c.group, c.sort, c.faction, c.classMask, c.era,
                slots, got, c.variants.size(), Escape(c.tier, 40), Escape(c.name, 48), slots, got, slots, got, slots, got, c.quality, c.kinds, c.variants[0].pieces[0].item, uint32(c.until), uint32(StageOf(c)), c.lost ? 1 : 0));
            std::string in;
            for (Piece const& p : shown.pieces)
                if (have.count(p.item))
                    in += (in.empty() ? "" : ".") + std::to_string(p.item);
            if (!in.empty())
                more.push_back(Acore::StringFormat("S,{},{},{}", c.id, best, in));
            uint32 newest = 0;
            uint32 at = 0;
            for (Variant const& v : c.variants)
                for (Piece const& p : v.pieces)
                    if (auto const itr = keeps.find(p.item); itr != keeps.end() && itr->second.at > at)
                    {
                        newest = p.item;
                        at = itr->second.at;
                    }
            if (newest)
                more.push_back(Acore::StringFormat("N,E,{},{},{}", c.id, newest, at));
        }
        rows.insert(rows.end(), more.begin(), more.end());
        Send(player, Acore::StringFormat("GEARR:{}:{}:{}", req, rows.size(), complete));
        SendRows(player, "GEARD:" + req, rows);
        Send(player, "GEARE:" + req);
    }

    void HandleCard(Player* player, std::string const& req, std::vector<std::string_view> const& args)
    {
        constexpr std::size_t MAX_CARDS = 16;
        std::vector<uint32> ids;
        std::string const asked = args.size() < 3 ? "" : std::string(args[2]);
        for (std::string_view part : Acore::Tokenize(asked, '.', true))
        {
            uint32 id = 0;
            if (!ParseUInt(part, id) || id == 0 || id > sCards.size() || ids.size() == MAX_CARDS)
            {
                ids.clear();
                break;
            }
            ids.push_back(id);
        }
        if (ids.empty())
        {
            SendError(player, req, "card");
            return;
        }
        Account::Load(player, { { Account::KIND_GEAR, {} } }, [req, ids, asked](Player* viewer, Account::Snapshot const& snap)
        {
            // Who has had each piece.
            Items const mine = Collected(viewer);
            uint32 const side = viewer->GetTeamId(true) == TEAM_HORDE ? 2 : 4;
            std::unordered_map<uint32, uint32> had;
            for (uint32 item : mine)
                had[item] |= 1 | side;
            for (auto const& [item, who] : snap.done[Account::KIND_GEAR])
                for (Account::Done const& d : who)
                    had[item] |= snap.InView(d.guid, Account::View::HORDE) ? 2 : 4;

            Keeps const keeps = InSlots(viewer);
            std::map<uint32, char> const carried = Carried(viewer);
            std::vector<std::string> rows;
            for (uint32 id : ids)
            {
                Card const& c = sCards[id - 1];
                rows.push_back("C," + std::to_string(id));
                for (std::size_t vi = 0; vi < c.variants.size(); ++vi)
                {
                    Variant const& v = c.variants[vi];
                    rows.push_back(Acore::StringFormat("V,{},{},{},{}", vi, v.itemLevel, v.quality, Escape(v.label, 40)));
                    for (Piece const& p : v.pieces)
                    {
                        std::string tokens;
                        auto t = sTokens.find(p.item);
                        if (t != sTokens.end())
                            for (uint32 token : t->second)
                                tokens += (tokens.empty() ? "" : "/") + std::to_string(token);
                        auto const place = carried.find(p.item);
                        auto const kept = keeps.find(p.item);
                        std::string const only = Slots::OnlyInside(*sObjectMgr->GetItemTemplate(p.item));
                        rows.push_back(Acore::StringFormat("P,{},{},{},{},{},{},{},{},{},{},{},{}", vi, p.slot, p.item, kept != keeps.end() ? 1 : 0, p.era, p.bits,
                            p.classMask, tokens.empty() ? "-" : tokens, had[p.item], place != carried.end() ? place->second : '-', uint32(p.until), only.empty() ? "-" : Escape(only, 40)));
                        if (kept != keeps.end())
                            rows.push_back(Acore::StringFormat("K,{},{},{}", p.item, Escape(kept->second.name, 24), kept->second.at));
                    }
                }
                if (!c.reason.empty())
                    rows.push_back("W," + Escape(c.reason, MAX_REASON));
                for (std::size_t si = 0; si < c.chain.size(); ++si)
                {
                    ChainStep const& step = c.chain[si];
                    Quest const* quest = sObjectMgr->GetQuestTemplate(step.quest);
                    if (!quest)
                        continue;
                    std::string items;
                    for (auto const& [item, count] : step.items)
                        items += (items.empty() ? "" : "/") + Acore::StringFormat("{}*{}", item, count);
                    rows.push_back(Acore::StringFormat("Q,{},{},{},{},{},{}", si, step.quest, quest->GetQuestLevel() > 0 ? quest->GetQuestLevel() : 0,
                        items.empty() ? "-" : items, Escape(quest->GetTitle(), 60), Quests::WhoFields(step.quest)));
                }
            }
            Send(viewer, Acore::StringFormat("GEARCR:{}:{}:{}", req, asked, rows.size()));
            SendRows(viewer, "GEARCD:" + req, rows);
            Send(viewer, "GEARCE:" + req);
        });
    }

    void HandlePutIn(Player* player, std::string_view command, std::string const& req, std::vector<std::string_view> const& args)
    {
        uint32 item = 0;
        uint32 bag = 0;
        uint32 slot = 0;
        bool const placed = args.size() >= 6;
        if (args.size() < 3 || !ParseUInt(args[2], item) || (placed && (args[3].size() != 1 || !ParseUInt(args[4], bag) || !ParseUInt(args[5], slot))))
        {
            SendError(player, req, "bad");
            return;
        }
        if (!HasSlot(item))
        {
            Slots::Reply(player, command, req, false, "That item has no slot in the Gear Vault.");
            return;
        }
        if (uint32 const other = Occupant(InSlots(player), item))
        {
            ItemTemplate const* proto = sObjectMgr->GetItemTemplate(other);
            Slots::Reply(player, command, req, false, other == item || !proto ? std::string("Its slot already holds one.") : "Its slot already holds " + proto->Name1 + ".");
            return;
        }
        Slots::Store& store = StoreOf(item);
        if (placed)
        {
            Slots::PutInFrom(player, store, command, req, item, args[3][0], bag, slot);
            return;
        }
        if (!Slots::PutIn(player, store, { item }).empty())
        {
            Slots::Reply(player, command, req, true, "");
            return;
        }
        for (uint8 worn = EQUIPMENT_SLOT_START; worn < EQUIPMENT_SLOT_END; ++worn)
            if (Item* found = player->GetItemByPos(INVENTORY_SLOT_BAG_0, worn); found && found->GetEntry() == item)
            {
                Slots::PutInFrom(player, store, command, req, item, 'E', 0, uint32(worn) + 1);
                return;
            }
        Slots::Reply(player, command, req, false, "You don't have one that can be put in right now.");
    }

    void HandlePutInAll(Player* player, std::string_view command, std::string const& req, std::vector<std::string_view> const& args)
    {
        uint32 id = 0;
        uint32 variant = 0;
        if (args.size() < 4 || !ParseUInt(args[2], id) || !ParseUInt(args[3], variant) || id == 0 || id > sCards.size() || variant >= sCards[id - 1].variants.size())
        {
            SendError(player, req, "bad");
            return;
        }
        Keeps const keeps = InSlots(player);
        std::map<uint32, char> const carried = Carried(player);
        // One piece for each empty slot, one the character's class can use before another.
        std::map<uint8, Piece const*> picked;
        for (Piece const& p : sCards[id - 1].variants[variant].pieces)
        {
            auto const place = carried.find(p.item);
            if (place == carried.end() || place->second == 'E' || Occupant(keeps, p.item))
                continue;
            Piece const*& best = picked[p.slot];
            bool const fits = !p.classMask || (p.classMask & player->getClassMask());
            if (!best || (fits && best->classMask && !(best->classMask & player->getClassMask())))
                best = &p;
        }
        std::vector<uint32> armory;
        std::vector<uint32> trophies;
        for (auto const& [slot, p] : picked)
            (&StoreOf(p->item) == &sSlots ? armory : trophies).push_back(p->item);
        std::size_t done = 0;
        if (!armory.empty())
            done += Slots::PutIn(player, sSlots, armory).size();
        if (!trophies.empty())
            done += Slots::PutIn(player, Slots::Trophies(), trophies).size();
        Slots::Reply(player, command, req, done != 0, done ? std::to_string(done) : "You have nothing for the empty slots in your bags or bank.");
    }

    void HandleTakeOut(Player* player, std::string_view command, std::string const& req, std::vector<std::string_view> const& args)
    {
        uint32 item = 0;
        if (args.size() < 3 || !ParseUInt(args[2], item))
            SendError(player, req, "bad");
        else
            Slots::TakeOut(player, Slots::HolderOf(sSlots, player->GetSession()->GetAccountId(), item), command, req, item);
    }

    void HandleCommand(Player* player, std::string_view command, std::string const& req, std::vector<std::string_view> const& args)
    {
        if (!GetConfig().collections || !Sources::Ready())
        {
            SendError(player, req, "unknown");
            return;
        }
        Ensure();
        if (command == "GEAR")
            HandleCatalog(player, req);
        else if (command == "GEARC")
            HandleCard(player, req, args);
        else if (command == "GEARP")
            HandlePutIn(player, command, req, args);
        else if (command == "GEARA")
            HandlePutInAll(player, command, req, args);
        else if (command == "GEART")
            HandleTakeOut(player, command, req, args);
        else
            SendError(player, req, "unknown");
    }

    // ---- hooks --------------------------------------------------------------------------------------

    class JournalTofuGearPlayer : public PlayerScript
    {
    public:
        JournalTofuGearPlayer() : PlayerScript("JournalTofuGearPlayer",
            {
                PLAYERHOOK_ON_LOGIN,
                PLAYERHOOK_ON_LOGOUT,
                PLAYERHOOK_ON_STORE_NEW_ITEM,
                PLAYERHOOK_ON_AFTER_STORE_OR_EQUIP_NEW_ITEM,
                PLAYERHOOK_ON_EQUIP,
                PLAYERHOOK_ON_AFTER_TAKE_ITEM_FROM_MAIL,
                PLAYERHOOK_ON_DELETE_FROM_DB,
            }) { }

        void OnPlayerLogin(Player* player) override
        {
            if (sTracked.empty() || !Account::Tracked(player))
                return;
            LoadSeen(player);
            ForEachItem(player, [&](uint32 entry) { Record(player, entry); });
        }

        void OnPlayerLogout(Player* player) override
        {
            if (!sTracked.empty() && Account::Tracked(player))
                ForEachItem(player, [&](uint32 entry) { Record(player, entry); });
            std::lock_guard<std::mutex> lock(sSeenLock);
            sSeen.erase(player->GetGUID().GetCounter());
        }

        void OnPlayerStoreNewItem(Player* player, Item* item, uint32 /*count*/) override
        {
            if (item)
                Record(player, item->GetEntry());
        }

        // Vendor purchases, including ones equipped straight away.
        void OnPlayerAfterStoreOrEquipNewItem(Player* player, uint32 /*vendorslot*/, Item* item, uint8 /*count*/, uint8 /*bag*/, uint8 /*slot*/,
            ItemTemplate const* /*pProto*/, Creature* /*pVendor*/, VendorItem const* /*crItem*/, bool /*bStore*/) override
        {
            if (item)
                Record(player, item->GetEntry());
        }

        void OnPlayerEquip(Player* player, Item* item, uint8 /*bag*/, uint8 /*slot*/, bool /*update*/) override
        {
            if (item)
                Record(player, item->GetEntry());
        }

        void OnPlayerAfterTakeItemFromMail(Player* player, Item* item, uint32 /*count*/) override
        {
            if (item)
                Record(player, item->GetEntry());
        }

        void OnPlayerDeleteFromDB(CharacterDatabaseTransaction trans, uint32 guid) override
        {
            trans->Append("DELETE FROM `mod_forever_journal_tofu_gear_seen` WHERE `guid` = {}", guid);
        }
    };

    class JournalTofuGearWorld : public WorldScript
    {
    public:
        JournalTofuGearWorld() : WorldScript("JournalTofuGearWorld", { WORLDHOOK_ON_STARTUP }) { }

        void OnStartup() override
        {
            // Rows of characters deleted with plain SQL (random bot accounts), before their GUIDs are reused.
            CharacterDatabase.Execute("DELETE g FROM `mod_forever_journal_tofu_gear_seen` g LEFT JOIN `characters` c ON c.`guid` = g.`guid` WHERE c.`guid` IS NULL");
        }
    };
}

void AddJournalTofuGear()
{
    // GEAR walks every card for the character; GEARC is one card.
    Journal::RegisterCommand("GEAR", HandleCommand, 3.0f);
    Journal::Sources::AddProvider(Provide);
    Journal::Slots::ShareWithTrophies(sSlots, []
    {
        Ensure();
        return sBuilt && sListsRead;
    });
    new JournalTofuGearPlayer();
    new JournalTofuGearWorld();
}

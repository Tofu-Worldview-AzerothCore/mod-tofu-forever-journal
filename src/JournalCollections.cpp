/*
 * mod-forever-journal: the Mounts, Pets and Toys tabs.
 *
 * The catalog, built once at startup:
 *   mounts  spells of the Mounts skill line (777), and any other mount spell an item, a trainer
 *           or a quest teaches (class mounts, custom mounts without a skill line row)
 *   pets    spells of the Companion Pets skill line (778), and any other companion an item teaches
 *   toys    the items in mod_forever_journal_toy (retail's toy box, as far as 3.3.5 has them)
 *   consumables (Tofu, letter K) the items in mod_forever_journal_tofu_collections_consumable: food,
 *           drink, fireworks, and oddities
 *   appearance (Tofu, letter A) every tabard and shirt item_template has
 *           (test, deprecated, placeholder, and developers' items left out)
 *   Toys and appearance items are collected by putting them in their trophy slot
 *   (JournalTofuCollectTrophy.cpp).
 *
 * Where each entry comes from:
 *   V  vendors (npc_vendor and the vendor lists it references; price, honor, arena points and
 *      items, gold only when the core asks for it; vendors only spawned by a world event say so)
 *   D  creature drops, G chests, P pickpocketing, F fishing, I containers, with the chance per
 *      kill, chest, pocket, cast or container worked out like the dungeon journal's loot. Drops of
 *      a dungeon journal boss link to it. R: creatures summed up as a world drop, or mod-companion-auras'
 *      world drops (companions nothing else gives, from any creature, 1 in <chance> kills).
 *   Q  quest rewards (items, choices, reward spells), with who starts the quest
 *   A  achievement rewards (achievement_reward)
 *   C  crafted: a profession spell creates the item
 *   T  trainers (class mounts)
 *   S  mod-boss-coins' coin shop in the launcher (mod_boss_coins_shop), price in coins
 *   B  mod-black-market's broker (mod_black_market_template): up for bid some days
 *   U  mod-guild-levels' guild vendors (mod_guild_levels_reward): guild level, guild reputation
 *   N  notes from mod_forever_journal_collection_note and SCRIPTED_WAYS below, for what the data can't tell
 *      Tofu: also "You start with it: given to <who>", read from what the server gives a new character (playercreateinfo_item, CharStartOutfit.dbc) and from mod-tofu-starting-setup's conf, for every item of the lookup
 *   H  (Tofu) the auction house: the seller of mod-ah-bot-plus lists the item. Only for the catalogs and their containers.
 * Tofu: a container, or an item that makes another, of a catalog's thing joins the lookup as an item of its own (sBoxes), so the addon can say where it comes from (W with kind I). An item makes another by its use spell or through what that spell puts down (a cake's slices); a class's trained spell gives a note, "Conjured by mages". Each entry also has one home, the theme it is listed under by source (JournalTofuHomes.h).
 * The S, B and U tables are read when those modules are installed (the journal doesn't need them).
 * Sources nobody can reach are left out: vendors and creatures with no spawn that nothing
 * summons, quests no one hands out or the realm has disabled. Entries with no source at all
 * (promotions, things taken out of the game) are left out unless Journal.Collections.ShowUnobtainable is on.
 * Tofu: quests nobody can do are taken out in BuildEnds, once Quests knows them.
 *
 * With mod-individual-progression each source carries the era state that opens it: Outland and
 * Northrend spots (of a creature's spawns, the most open one), the dungeon journal's tabs the
 * boss drops it on, vendor and quest conditions on mod-individual-progression's state quests,
 * and what an achievement asks for. An entry is locked while every source is; a flying mount
 * (one that only flies) is never open before Burning Crusade.
 *
 * The client knows which mounts and pets a character has (GetCompanionInfo); for toys the
 * server says which ones are in the character's bags or bank.
 *
 * Messages (see Journal.cpp for the wire format):
 *   C:<req>:<M|P|T|K|A|U|F>[:2] -> CR:<req>:<kind>:<entries>, CD rows, CE
 *       <id>,<creature>,<item>,<quality>,<flags>,<class mask>,<source bits>,<era state>,<category>[,<theme>-<sub>,<end>[,<ride>]]
 *       ride (Tofu), of mounts: <ground>-<flight>-<swim>-<abilities>-<scales>: the most it adds to each speed in percent (0 for none), a bit for each ability it has (1 << (ID - 1) of mod_forever_journal_tofu_mount_ability), and RideScale added up. With the theme also a row N,ability-<ID>,<icon>,<name> for each ability, in the order they are listed. An addon that doesn't know them passes them over.
 *       end (Tofu): the era state from which nothing gives it any more, 0 for never. With the theme (Tofu) come the theme the entry is listed under and, before the entries, a row N,<theme>-<sub>,<group>,<name> for each one used, in the order they are listed; group is the expansion's first stage for a reputation, else 0. An addon that doesn't ask for it gets neither, nor the source bits above 0x1000.
 *       id = the spell for mounts and pets, the item for toys; category (Tofu): a key of
 *       addon/Journal/CollectionTree.lua, "-" for none (mod_forever_journal_tofu_collections_category)
 *   W:<req>:<kind>:<id>   -> WR:<req>:<kind>:<id>:<sources>, WD rows (below), WE
 *   O:<req>               -> OR:<req>:<rows>, OD rows, OE              toys the account has, consumables used
 *       <item>,<state>[,<character>]   (states at HandleOwnedToys: 0 bank, 1 bags, 2 another
 *       character's, 3 used before, 4 a consumable this character used, 5 a key one of the account's characters has had)
 *   M:<req>:S:<kind>:<id>:<source> -> M:<req>:ok:<where>               a map flag on a source
 *   T:<req>:<kind>:<id>   -> T:<req>:<coins>:<coins in bags>:<bid>:<bids>:<seconds left>
 *       coins: the account's coin wallet (-1 without a coin shop); bid: the entry's Black Market
 *       auction's current bid (its starting bid while <bids> is 0), 0 when it isn't up for bid
 *
 *   NEAR:<req>:<kind>:<id> -> NEARR:<req>:<rows>, NEARD rows, NEARE    (Tofu) every source, and where each stands: the WD rows without the + ones, whose index M takes too, and
 *       Z,<i>,<zone>,<map>,<places there>,<yards to the nearest, -1 on another map>,<zones in all>    where a source on open maps is, the nearest zone first; every zone of an object, the three nearest of a creature
 *       X,<i>    everyone who gives it there is hostile to this character
 *   NEARP:<req>:<kind>:<id>:<zone>:<i>[.<i>...] -> NEARPR:<req>:<rows>, NEARPD rows, NEARPE    <x x10>,<y x10> in percent of the zone's map: where these sources stand in it, at most 150
 *
 * WD rows, each with the source's index <i> second (for M):
 *   V,<i>,<npc>,<copper>,<honor>,<arena>,<items>,<era>,<placed>,<name>,<where>,<event>
 *   D,<i>,<creature>,<chance x100>,<instance>,<boss>,<era>,<placed>,<rare>,<name>,<where>,<variant>,<tabs>,<base>
 *   G,<i>,<object>,<chance x100>,<instance>,<boss>,<era>,<placed>,<name>,<where>,<variant>,<tabs>
 *       variant: the dungeon journal tab to open (255 = any); tabs: the difficulties it drops on
 *       ("Heroic", "25 Player"), "-" when it drops on all of them; base: the creature as spawned
 *       (a heroic or 25 player template's normal entry, which is what its kills show)
 *   P,<i>,<creature>,<chance x100>,<era>,<placed>,<name>,<where>,<base>
 *   K,<i>,<creature>,<chance x100>,<era>,<placed>,<name>,<where>,<base>,<ppm>,<until>,<holiday>,<skill>,<inside>    Tofu: gathered from its corpse with that profession (skill line)
 *   F,<i>,<area>,<chance x100>,<era>,<zone>
 *   I,<i>,<container item>,<chance x100>,...,<its name>,<1 something gives it, 0 nothing, 2 not looked up>
 *   R,<i>,<1 in this many kills: mod-companion-auras' world drop, else 0>,<creatures that drop it too seldom to be named (JournalTofuDrops.h)>,<their lowest level>,<highest level>,<1 no other creature drops it>
 *   Q,<i>,<quest>,<level>,<era>,<placed>,<faction 0/1 Alliance/2 Horde>,<title>,<giver>,<where>
 *   A,<i>,<achievement>
 *   C,<i>,<spell>,<skill>,<rank>,<profession>,<recipe item>,<specialisation spell>,<era>
 *   T,<i>,<class>,<level>,<copper>,<era>,<placed>,<trainers>,<name>,<where>
 *   S,<i>,<offer>,<coins>,<era>
 *   B,<i>,<template>,<starting bid copper>,<era>,<placed>,<broker>,<where>,<seller>
 *   U,<i>,<guild level>,<guild reputation rank>,<copper>,<faction 0/1/2>,<era>,<placed>,<vendors>,<name>,<where>
 *   N,<i>,<text>
 *   H,<i>
 *   +,<i>,<row kind>,<more>      more sources of that kind than were sent
 * Tofu: more fields at the end of these rows (an addon that doesn't know them passes them over). ppm: the chance in millionths; hard: 1 only on the hard version of the fight, 2 only while on its quest, added up; until: closed from this era state on, 0 never; holiday: its name, "-" for none; faction and rank: the standing it asks for:
 *   V  ,<faction>,<rank>,<PvP rank>,<arena rating>,<until>,<team 0/1 Alliance/2 Horde>
 *   D  ,<ppm>,<hard>,<until>,<holiday>      G  the same, then ,<1 a school of fish>
 *   P  ,<ppm>,<until>,<holiday>             F  ,<ppm>,<holiday>
 *       D, G, and P end with <inside>: the dungeon journal's instance it stands in, whatever it is there; 0 outside
 *   I  ,<ppm>,<0 opened, 1 made with it, 2 becomes it when its time runs out>,<holiday>
 *   Q  ,<0 reward, 1 mailed after it, 2 a Dungeon Finder reward, 3 given at its start>,<ppm>,<faction>,<rank>,<until>,<holiday>,<0/1 daily/2 weekly>,<race mask, 0 its whole faction or all>,<class mask, 0 all>
 */

#include "Journal.h"
#include "JournalTofuCounts.h"
#include "JournalSources.h"
#include "JournalTofuDrops.h"
#include "JournalAccount.h"
#include "JournalShared.h"
#include "JournalTofu.h"
#include "JournalTofuWorld.h"
#include "JournalTofuGoalsProfessions.h"
#include "JournalTofuGoalsQuests.h"
#include "JournalTofuGoals.h"
#include "JournalTofuPaths.h"
#include "JournalTofuWorldBossGoals.h"
#include "JournalTofuHomes.h"
#include "JournalTofuStarts.h"
#include "JournalTofuProfessions.h"
#include "JournalTofuSpawnEras.h"
#include "JournalTofuCriteria.h"
#include "AchievementMgr.h"
#include "Config.h"
#include "CreatureData.h"
#include "DBCStores.h"
#include "DisableMgr.h"
#include "DatabaseEnv.h"
#include "GameObject.h"
#include "Item.h"
#include "ItemTemplate.h"
#include "Log.h"
#include "MapMgr.h"
#include "ObjectMgr.h"
#include "Player.h"
#include "QueryResult.h"
#include "QuestDef.h"
#include "RaceMgr.h"
#include "ScriptMgr.h"
#include "Spell.h"
#include "SpellInfo.h"
#include "SpellMgr.h"
#include "StringConvert.h"
#include "StringFormat.h"
#include "Timer.h"
#include "Tokenize.h"
#include "World.h"
#include "WorldSession.h"
#include <algorithm>
#include <bit>
#include <array>
#include <cctype>
#include <cmath>
#include <map>
#include <mutex>
#include <optional>
#include <set>
#include <tuple>
#include <unordered_map>
#include <unordered_set>

// Tofu: random and addclass bots are not recorded (T2).

namespace Journal::Collections
{
    namespace
    {
        enum Kind : uint8
        {
            KIND_MOUNT = 0,
            KIND_PET   = 1,
            KIND_TOY   = 2,
            // Tofu: items and spells the Tofu tabs' providers add (JournalSources.h); looked up
            // like the others, never in a catalog.
            KIND_ITEM  = 3,
            KIND_SPELL = 4,
            // Tofu: the Consumables tab (mod_forever_journal_tofu_collections_consumable).
            KIND_CONSUMABLE = 5,
            // Tofu: the Wardrobe page (C8), built from item_template at startup.
            KIND_APPEARANCE = 6,
            // Tofu (C15): the Curiosities and Treasures pages (mod_forever_journal_tofu_collections_curiosity).
            KIND_CURIOSITY = 7,
            KIND_FISH = 8,
            KIND_COUNT = 9,
        };

        // The kinds the C command sends (mounts, pets and toys, and Tofu's consumables, wardrobe, curiosities, and treasures).
        constexpr uint8 CATALOG_KINDS = 3;
        bool IsCatalogKind(uint8 kind)
        {
            return kind < CATALOG_KINDS || kind >= KIND_CONSUMABLE;
        }

        // Tofu (C8, C15): the kinds collected in trophy slots. An item is of one catalog kind at most, except what is worn or held and has a use: it is a toy and of the wardrobe, with one trophy slot for both.
        constexpr std::array<uint8, 4> TROPHY_KINDS = { KIND_TOY, KIND_APPEARANCE, KIND_CURIOSITY, KIND_FISH };

        // Tofu: the category of the keys, collected once a character of the account has had one; a key keeps out of trophy slots, so that it still opens its door.
        constexpr char const* CATEGORY_HAD = "key";

        // Tofu: the same for the books that raise the fishing rank, which are used up when they are read: Expert Fishing - The Bass and You, Artisan Fishing - The Way of the Lure, and Master Fishing - The Art of Angling.
        constexpr std::array<uint32, 3> BOOKS_HAD = { 16083, 16082, 27532 };

        constexpr char KIND_LETTERS[KIND_COUNT] = { 'M', 'P', 'T', 'I', 'S', 'K', 'A', 'U', 'F' };

        static_assert(uint8(KIND_MOUNT) == uint8(Sources::KIND_MOUNT) && uint8(KIND_PET) == uint8(Sources::KIND_PET)
            && uint8(KIND_TOY) == uint8(Sources::KIND_TOY) && uint8(KIND_ITEM) == uint8(Sources::KIND_ITEM)
            && uint8(KIND_SPELL) == uint8(Sources::KIND_SPELL), "JournalSources.h kinds");

        // Tofu: the providers (JournalSources.h), and whether Build has run.
        std::vector<Sources::Provider>& Providers()
        {
            static std::vector<Sources::Provider> providers;
            return providers;
        }
        bool sBuilt = false;

        // The <flags> field of a catalog row.
        enum EntryFlags : uint32
        {
            ENTRY_ALLIANCE     = 0x01, // only Alliance characters can use or buy it
            ENTRY_HORDE        = 0x02,
            ENTRY_FLYING       = 0x04,
            ENTRY_CLASS        = 0x08, // a class's own (the class mask says which)
            ENTRY_UNOBTAINABLE = 0x10, // no source found (only with ShowUnobtainable)
            ENTRY_SCALING      = 0x20, // a ground mount that flies where you can fly (with ENTRY_FLYING)
            ENTRY_HAD          = 0x80, // Tofu: collected once a character of the account has had it (CATEGORY_HAD, BOOKS_HAD); no trophy slot (0x40 was a used-up curiosity's until 2026-12-26)
            ENTRY_TEMPORARY    = 0x100, // Tofu: a mount that is an item with a time limit (TEMPORARY_MOUNTS), never a spell the character learns: collected once a character of the account has ridden it
            ENTRY_PART_ENDS    = 0x200, // Tofu: only one part of its achievement must be done before the stage it ends at (Criteria::OnlyPartEnds)
            ENTRY_SHAPESHIFT   = 0x400, // Tofu: the player turns into it: a mount with the script RETAIL_SHAPESHIFT, or a form
            ENTRY_FORM         = 0x800, // Tofu: a class's shapeshift (CLASS_FORMS): the entry is the spell itself, no mount and no item
        };

        // Tofu: how a mount's speed goes by its rider, the last part of its <ride>.
        enum RideScale : uint32
        {
            RIDE_SCALES_GROUND = 0x1, // no speed before riding 75, +60% before 150
            RIDE_SCALES_FLIGHT = 0x2, // flies from riding 225, at +150% before 300
            RIDE_NEEDS_310     = 0x4, // its +310% only for who knows another +310% mount, else +280% (Player::Has310Flyer)
            RIDE_NEEDS_NO_SKILL = 0x8, // an item teaches it to a character with no riding skill
        };

        // The <source bits> field: which kinds of source an entry has, for the addon's filters.
        enum SourceBits : uint32
        {
            SRC_VENDOR      = 0x001,
            SRC_DROP        = 0x002, // creatures, chests, pickpocketing, world drops
            SRC_QUEST       = 0x004,
            SRC_ACHIEVEMENT = 0x008,
            SRC_CRAFTED     = 0x010,
            SRC_TRAINER     = 0x020,
            SRC_CONTAINER   = 0x040,
            SRC_FISHING     = 0x080,
            SRC_EVENT       = 0x100, // a world event's vendor
            SRC_NOTE        = 0x200,
            SRC_SHOP        = 0x400, // the coin shop
            SRC_BLACK_MARKET = 0x800,
            SRC_GUILD       = 0x1000, // guild vendors
            // Tofu: never in Sources::SourceBits, whose readers know the ones above.
            SRC_REPUTATION  = 0x2000, // a vendor or quest that asks for a standing
            SRC_PVP         = 0x4000, // paid in honor, arena points, or what PvP gives, or asks for a battleground faction's standing
            SRC_AUCTION     = 0x8000, // the auction house
            SRC_SHARED      = 0x1FFF,
        };

        // mod-individual-progression states (IndividualProgression.h)
        constexpr uint8 IP_TBC = 8;
        constexpr uint8 IP_SUNWELL = 12;
        constexpr uint8 IP_WOTLK = 13;
        constexpr uint32 IP_QUEST_BASE = 66000;
        constexpr uint32 IP_STATE_MAX = 18;

        constexpr uint32 RACEMASK_ALLIANCE = 1101; // Human, Dwarf, Night Elf, Gnome, Draenei
        constexpr uint32 RACEMASK_HORDE = 690;     // Orc, Undead, Tauren, Troll, Blood Elf
        constexpr uint32 CLASSMASK_ALL = 0x5FF;

        // conditions
        constexpr uint32 COND_SOURCE_QUEST_AVAILABLE = 19;
        constexpr uint32 COND_SOURCE_NPC_VENDOR = 23;
        constexpr uint32 COND_QUESTREWARDED = 8;

        // mod-boss-coins' coin (Tarnished Undermine Real), counted in the bags next to the wallet.
        constexpr uint32 ITEM_BOSS_COIN = 90410;

        // Sources of one kind sent per entry; the rest are counted in a '+' row.
        constexpr std::size_t MAX_PER_KIND = 8;
        constexpr std::size_t MAX_NEAR_DROPS = 40;
        constexpr std::size_t MAX_NEAR_CORPSES = 150; // many give the same with the same chance, and the nearest of them should be among these
        constexpr std::size_t MAX_NEAR_ZONES = 3;    // of a creature
        constexpr std::size_t MAX_NEAR_SPOTS = 150;

        // Tofu: part of the hash, so that clients drop the catalogs they keep when the rows change shape.
        constexpr uint32 CATALOG_FORMAT = 5;

        // Tofu: vendor lists a script opens, and who opens them: Kreemo's ammunition, Gizzlo's doubloons, and Asmongold's licenses.
        constexpr std::array<std::pair<uint32, uint32>, 3> SCRIPTED_LISTS = { { { 900043, 900003 }, { 900087, 900080 }, { 900105, 601020 } } };

        // Tofu: creatures only a C++ script brings, and the map: Knight Dameron and Stone Guard Mukar (Wintergrasp), the Infinite Corruptor, The Crone, Zul'Aman's Gunter and Kyren, and the seven weapons that fight for Kael'thas in Tempest Keep, each of which drops the item of its name.
        constexpr std::array<std::pair<uint32, uint32>, 13> SCRIPTED_CREATURES = { { { 32294, 571 }, { 32296, 571 }, { 32273, 595 }, { 18168, 532 }, { 24408, 568 }, { 24409, 568 },
            { 21268, 550 }, { 21269, 550 }, { 21270, 550 }, { 21271, 550 }, { 21272, 550 }, { 21273, 550 }, { 21274, 550 } } };

        // Tofu: what an item turns into when its time runs out (the core's item_scripts.cpp, and the Unhatched Jubling Egg): the new item, the old one.
        constexpr std::array<std::pair<uint32, uint32>, 3> BECOMES = { { { 39883, 39878 }, { 44718, 44717 }, { 19450, 19462 } } };

        // Tofu: placeholder tabards whose names don't say so; on no page. Real things nobody can get stay listed as unobtainable (Chris, 2026-12-30), and the developers' jokes are on Treasures (Chris, 2026-12-31).
        constexpr std::array<uint32, 2> PLACEHOLDER_CLOTHES = { 23710, 34158 };

        // Tofu: a mount spell Blizzard never finished, the first Swift Zhevra (its item is named OLD); on no page while nothing gives them.
        constexpr std::array<uint32, 1> UNFINISHED_MOUNTS = { 48954 };

        // Tofu: mounts that are an item for a time, 14 days for each: the item is used each time and mounts the rider itself, and nothing is learned. The item, the mount spell it casts. Collected once ridden (Chris, 2026-12-31).
        constexpr std::array<std::pair<uint32, uint32>, 5> TEMPORARY_MOUNTS = { { { 33176, 42667 }, { 33189, 42692 }, { 33182, 42668 }, { 33183, 42680 }, { 33184, 42683 } } }; // Flying Broom, Rickety Magic Broom, and three that never came out: Swift Flying Broom, Old Magic Broom, Swift Magic Broom

        // Tofu: retail mounts and pets of one faction, by item (mod-retail-collection's IDs), where this core's teaching items have no race limit. From retail's ItemSparse race masks (12.1.7). A label only: nothing stops the other faction from using them.
        constexpr std::array<uint32, 48> ALLIANCE_COLLECTIBLES = { 400032, 400405, 400422, 400435, 400436, 400545, 400554, 400617, 400618, 400639, 400640, 400755, 400775, 400841, 400844, 400873, 400876, 400900, 400935, 400945, 401010, 401015, 401016, 401027, 401048, 401050, 401174, 401194, 401195, 401198, 401214, 401246, 401255, 401292, 401351, 401452, 401460, 401465, 401688, 401740, 410296, 410331, 410341, 411918, 411978, 412404, 412443, 412688 };
        constexpr std::array<uint32, 44> HORDE_COLLECTIBLES = { 400388, 400389, 400406, 400423, 400546, 400555, 400638, 400641, 400645, 400648, 400756, 400784, 400842, 400843, 400874, 400882, 400901, 400926, 400936, 400946, 401026, 401038, 401045, 401173, 401196, 401197, 401215, 401245, 401256, 401285, 401352, 401451, 401459, 401466, 401689, 401741, 401776, 410332, 410342, 411919, 411979, 412415, 412444, 412687 };

        // Tofu: the forms of druids and shamans that are for travel, on the Mounts page as they are: the spell, and a creature that looks like it (Chris, 2026-12-31).
        constexpr std::array<std::pair<uint32, uint32>, 5> CLASS_FORMS =
        { {
            { 783, 6573 },    // Travel Form: Travel Form (Druid)
            { 1066, 4408 },   // Aquatic Form: Aquatic Form (Night Elf Druid)
            { 33943, 24172 }, // Flight Form: Daggercap Hawk
            { 40120, 25838 }, // Swift Flight Form: Hierophant Liandra
            { 2645, 28267 }   // Ghost Wolf: Coyote Spirit
        } };

        // Tofu: copies of retail mounts nobody can get any more; on no page.
        constexpr uint32 RETIRED_FIRST = 90600;
        constexpr uint32 RETIRED_LAST = 90678;

        // Tofu: the Dungeon Finder's holiday quests, their holiday, and the map of its boss. LFGMgr pays them out whatever `disables` says.
        struct FinderHoliday { uint32 quest; std::string_view holiday; uint32 map; };
        constexpr std::array<FinderHoliday, 4> FINDER_HOLIDAYS = { { { 25482, "Hallow's End", 189 }, { 25483, "Brewfest", 230 }, { 25484, "Midsummer Fire Festival", 547 }, { 25485, "Love is in the Air", 33 } } };

        // Tofu: what only a script does, by item, with where it belongs, and the map where it happens when that isn't open from the start (its era counts as a vendor's place does). The proof of each is in the internal repo's tools/mount-origins/here_notes.tsv.
        struct ScriptedWay { uint32 item; uint32 theme; uint32 sub; char const* holiday; char const* text; uint32 map = 0; };
        constexpr std::array<ScriptedWay, 25> SCRIPTED_WAYS =
        { {
            { 6948, Homes::NOTE, Homes::OTHER_WAYS, "", "Any innkeeper gives you one when you make the inn your home" },
            { 20393, Homes::EVENT, 0, "Hallow's End", "Trick or treat with an innkeeper (50%), during Hallow's End" },
            { 21746, Homes::EVENT, 0, "Lunar Festival", "Mailed after honoring an elder, during the Lunar Festival" },
            { 27445, Homes::FISHING, 0, "", "One of Mr. Pinchy's wishes (20% each); he is in a Highland Mixed School (0.5%)", 530 },
            { 33096, Homes::EVENT, 0, "Brewfest", "Wave at a Brewfest Reveler, during Brewfest" },
            { 33993, Homes::DROP, Homes::DUNGEONS, "", "Free a Forest Frog in Zul'Aman with an Amani Hex Stick (2%)", 568 },
            { 37925, Homes::NOTE, Homes::OTHER_WAYS, "", "Junior Apothecary Lawrence in Dragonblight gives it", 571 },
            { 44738, Homes::NOTE, Homes::OTHER_WAYS, "", "Archmage Vargoth in Dalaran gives it, after the achievement Higher Learning", 571 },
            { 44817, Homes::NOTE, Homes::OTHER_WAYS, "", "Mailed by Minigob Manabonk, who picks random players in Dalaran", 571 },
            { 45061, Homes::CONTAINER, 54218, "", "One of five colors from a Foam Sword Rack, itself in Landro's Old or New Gift Box" },
            { 45176, Homes::CONTAINER, 54218, "", "One of five colors from a Foam Sword Rack, itself in Landro's Old or New Gift Box" },
            { 45177, Homes::CONTAINER, 54218, "", "One of five colors from a Foam Sword Rack, itself in Landro's Old or New Gift Box" },
            { 45178, Homes::CONTAINER, 54218, "", "One of five colors from a Foam Sword Rack, itself in Landro's Old or New Gift Box" },
            { 45179, Homes::CONTAINER, 54218, "", "One of five colors from a Foam Sword Rack, itself in Landro's Old or New Gift Box" },
            { 46735, Homes::EVENT, 0, "Brewfest", "Goldark Snipehunter in Dun Morogh and Glodrak Huntsniper in Durotar give it, during Brewfest" },
            { 46783, Homes::CONTAINER, 54218, "", "In the Pile of Candy an Ogre Pinata leaves; the pinata is in Landro's Old or New Gift Box" },
            { 46767, Homes::NOTE, Homes::CHALLENGES, "", "A code for finishing the Threadbare challenge at level 80" },
            { 49278, Homes::DROP, Homes::RAIDS, "", "Zafod Boombox lends it during the Gunship Battle in Icecrown Citadel", 631 },
            { 49343, Homes::NOTE, Homes::CHALLENGES, "", "A code for finishing the Long Road challenge at level 80" },
            { 49662, Homes::NOTE, Homes::CHALLENGES, "", "A code for finishing the Wayfarer challenge at level 80" },
            { 49663, Homes::NOTE, Homes::CHALLENGES, "", "A code for finishing the Exiled challenge at level 80" },
            { 49693, Homes::NOTE, Homes::CHALLENGES, "", "A code for finishing the Hardcore challenge at level 80" },
            { 54847, Homes::NOTE, Homes::CHALLENGES, "", "A code for finishing the Self-Made challenge at level 80" },
            { 401039, Homes::VENDOR, Homes::SPECIAL_CURRENCY, "", "Meezlo Coinwhistle on GM Island sells it for 5,000,000 gold in Steamwheedle Doubloons; ask her for rumors" },
            { 402265, Homes::VENDOR, Homes::SPECIAL_CURRENCY, "", "Meezlo Coinwhistle on GM Island sells it for 25,000,000 gold in Steamwheedle Doubloons, to a character that has bought the Mighty Caravan Brutosaur from her; ask her for rumors" },
        } };

        // Tofu: the containers with a heading of their own: Landro's six boxes and crates, then Meezlo Coinwhistle's.
        constexpr uint32 LANDRO_GIFT_BOX = 54218;
        constexpr uint32 LANDRO_PET_BOX = 50301;
        bool IsLandroBox(uint32 item)
        {
            return item == LANDRO_GIFT_BOX || item == LANDRO_PET_BOX || item == 900297 || (item >= 900345 && item <= 900347);
        }

        bool IsSoldBox(uint32 item)
        {
            return IsLandroBox(item) || (item >= 900082 && item <= 900091) || (item >= 900298 && item <= 900299);
        }

        // Spawns looked at per creature on Outland's map, where the zone decides the era.
        constexpr std::size_t MAX_ZONE_LOOKUPS = 4;

        // Mounts the core's spell_gen_mount script turns into their flying version in flying
        // zones (their own spell only has the ground aura), by spell_script_names' script name:
        // these run on the ground elsewhere...
        constexpr std::array<char const*, 6> SCALING_FLYERS = { "spell_magic_broom", "spell_headless_horseman_mount",
            "spell_big_love_rocket", "spell_invincible", "spell_celestial_steed", "spell_retail_pets_flyer" };
        // ...and these only fly (the script has no ground version for them).
        constexpr std::array<char const*, 3> SCRIPTED_FLYERS = { "spell_winged_steed_of_the_ebon_blade",
            "spell_blazing_hippogryph", "spell_x53_touring_rocket" };

        // Tofu: the spells those mounts cast in place of their own, which has no speed: the fastest each can be is read from them (spell_gen_mount's registrations, read at core 020e207).
        struct ScriptedRide { char const* script; std::array<uint32, 2> spells; uint32 scales; };
        constexpr std::array<ScriptedRide, 10> SCRIPTED_RIDES =
        { {
            { "spell_big_blizzard_bear", { 58999, 0 }, RIDE_SCALES_GROUND },
            { "spell_magic_broom", { 42683, 42668 }, RIDE_SCALES_GROUND | RIDE_SCALES_FLIGHT },
            { "spell_headless_horseman_mount", { 48024, 48023 }, RIDE_SCALES_GROUND | RIDE_SCALES_FLIGHT },
            { "spell_winged_steed_of_the_ebon_blade", { 54727, 0 }, RIDE_SCALES_FLIGHT },
            { "spell_big_love_rocket", { 71345, 71347 }, RIDE_SCALES_GROUND | RIDE_SCALES_FLIGHT },
            { "spell_invincible", { 72282, 72284 }, RIDE_SCALES_GROUND | RIDE_SCALES_FLIGHT },
            { "spell_blazing_hippogryph", { 74855, 0 }, RIDE_SCALES_FLIGHT },
            { "spell_celestial_steed", { 75620, 76153 }, RIDE_SCALES_GROUND | RIDE_SCALES_FLIGHT | RIDE_NEEDS_310 },
            { "spell_x53_touring_rocket", { 76154, 0 }, RIDE_SCALES_FLIGHT | RIDE_NEEDS_310 },
            { "spell_retail_pets_flyer", { 90231, 0 }, RIDE_SCALES_FLIGHT }, // mod-retail-pets' flyers, whose own spell only has the ground speed
        } };
        // The scripts of mod-retail-collection's mounts (its src/RetailMountsRide.cpp) that change a speed: the swim speed is the number at the end.
        constexpr std::string_view RETAIL_SWIM = "spell_retail_mounts_swim_";
        constexpr std::string_view RETAIL_SCALING = "spell_retail_mounts_scaling";
        constexpr std::string_view RETAIL_SHAPESHIFT = "spell_retail_mounts_shapeshift";

        // Tofu: a special ability of mounts, a row of mod_forever_journal_tofu_mount_ability.
        struct MountAbility
        {
            uint32 id = 0;
            std::string name;
            std::string icon;
            std::set<std::string> scripts;
            std::set<uint32> auras;
            std::set<uint32> spells;
            bool vehicle = false;
        };
        std::vector<MountAbility> sMountAbilities;

        // Achievement criteria the era reads (AchievementCriteriaTypes).
        constexpr uint32 CRITERIA_KILL_CREATURE = 0;
        constexpr uint32 CRITERIA_WIN_BG = 1;
        constexpr uint32 CRITERIA_REACH_LEVEL = 5;
        constexpr uint32 CRITERIA_REACH_SKILL_LEVEL = 7;
        constexpr uint32 CRITERIA_COMPLETE_ACHIEVEMENT = 8;
        constexpr uint32 CRITERIA_COMPLETE_QUESTS_IN_ZONE = 11;
        constexpr uint32 CRITERIA_DEATH_AT_MAP = 16;
        constexpr uint32 CRITERIA_COMPLETE_QUEST = 27;
        constexpr uint32 CRITERIA_LEARN_SKILL_LEVEL = 40;
        constexpr uint32 CRITERIA_WIN_ARENA = 32;
        constexpr uint32 CRITERIA_PLAY_ARENA = 33;
        constexpr uint32 CRITERIA_LEARN_SPELL = 34;
        constexpr uint32 CRITERIA_OWN_ITEM = 36;
        constexpr uint32 CRITERIA_WIN_RATED_ARENA = 37;
        constexpr uint32 CRITERIA_HIGHEST_TEAM_RATING = 38;
        constexpr uint32 CRITERIA_HIGHEST_PERSONAL_RATING = 39;
        constexpr uint32 CRITERIA_LOOT_ITEM = 42;
        constexpr uint32 CRITERIA_EXPLORE_AREA = 43;
        constexpr uint32 CRITERIA_GAIN_REPUTATION = 46;
        constexpr uint32 CRITERIA_EQUIP_ITEM = 57;

        struct Spot
        {
            bool placed = false;
            uint32 map = 0;
            float x = 0.0f;
            float y = 0.0f;
            float z = 0.0f;
            uint32 zone = 0;
        };

        struct Spawn
        {
            uint32 map = 0;
            float x = 0.0f;
            float y = 0.0f;
            float z = 0.0f;
            uint32 zone = 0; // Tofu: of what a source names, on open maps (ReadZones)
        };

        struct Source
        {
            char kind = 'N';
            uint32 id = 0;
            uint32 a = 0;          // V copper, D/G/P/F/I chance x100, Q level, C skill, T class, S coins,
                                   // B starting bid, U guild level, R 1 in this many kills (0 a loot table)
            uint32 b = 0;          // V honor, D/G instance, C rank, T level, Q faction, U reputation rank
            uint32 c = 0;          // V arena, D/G boss, T/U copper, D rare
            uint32 d = 0;          // T trainer count, U vendor count
            uint8 reqState = 0;
            uint8 variant = 255;   // D/G: the dungeon journal tab it drops on (255 = any)
            uint32 recipe = 0;     // C: the recipe item that teaches the craft
            uint32 reqSpell = 0;   // C: the specialisation the recipe asks for
            std::string items;     // V: extended cost items
            std::string name;
            std::string where;
            std::string extra;     // V: event, Q: who starts it, D/G: the tabs it drops on
            uint32 at = 0;         // T/U: the trainer or vendor whose spot is shown, Q: who starts it
            bool atObject = false; // Q: started by an object
            uint8 team = 0;        // U: 1 Alliance, 2 Horde, 0 both
            std::vector<uint32> trainers; // T/U: every trainer or vendor creature, for the nearest map flag
            Spot spot;
            float sort = 0.0f;     // higher first within a kind

            // Tofu: what else the row says and what its theme is read from.
            float chance = 100.0f; // the exact chance, 0 to 100
            uint8 only = 0;        // D/G/P: 1 the hard version of the fight, 2 on its quest
            uint8 until = 0;       // closed from this era state on; 0 never
            uint32 holiday = 0;    // Homes::HOLIDAYS
            uint32 faction = 0;    // V/Q: the standing it asks for
            uint8 rank = 0;
            uint8 honorRank = 0;   // V
            uint32 rating = 0;     // V
            uint8 how = 0;         // I/Q
            uint8 repeats = 0;     // Q: 1 daily, 2 weekly
            bool school = false;   // G: a school of fish
            uint8 gather = 0;      // G: 2 a vein, 3 a herb
            uint32 map = 0;        // D/G: the instance's, when the spot can't tell
            uint32 inside = 0;     // D/G/P/K: the dungeon journal's instance it stands in
            uint32 skill = 0;      // K: the profession
            uint32 theme = 0;      // V: set while its price is known. N: where it belongs
            uint32 sub = 0;
        };

        struct Entry
        {
            uint8 kind = KIND_MOUNT;
            uint32 id = 0;         // the spell for mounts and pets, the item for toys
            uint32 spell = 0;
            uint32 creature = 0;
            std::vector<uint32> items; // items that teach it (mounts, pets) or the toy itself
            uint8 quality = 1;
            uint32 flags = 0;
            uint32 classMask = 0;
            uint32 sources = 0;
            uint8 reqState = 0;
            uint8 until = 0;       // Tofu: from this era state on nothing gives it; 0 while a source stays (BuildEnds)
            bool stays = false;    // Tofu: a source that was left out of the list stays
            std::string category;  // Tofu: its type, for the page's Filter; empty for Miscellaneous
            uint32 theme = 0;      // Tofu: where it is listed by source (JournalTofuHomes.h)
            uint32 sub = 0;
            uint16 ground = 0;     // Tofu: of a mount, the most it adds to each speed in percent (ReadRides)
            uint16 flight = 0;
            uint16 swim = 0;
            uint32 abilities = 0;  // a bit for each MountAbility
            uint32 scales = 0;     // RideScale
            std::vector<Source> list;
            std::map<char, uint32> more; // kind -> sources left out
            std::vector<Source> rest;    // Tofu: those sources, for NEAR; of drops the MAX_NEAR_DROPS likeliest. Their indexes go on after the list's.
        };

        struct Ref
        {
            uint8 kind = 0;
            std::size_t index = 0;
        };

        struct Data
        {
            std::array<std::vector<Entry>, KIND_COUNT> entries;
            std::array<std::unordered_map<uint32, std::size_t>, KIND_COUNT> byId;
            std::unordered_map<uint32, std::vector<Ref>> byItem;   // teaching item or toy -> entries
            std::unordered_map<uint32, std::vector<Ref>> bySpell;  // mount or pet spell -> entries
            // loot id -> catalog items its table can give, per loot store
            std::array<std::unordered_map<uint32, std::unordered_set<uint32>>, Loot::STORE_COUNT> lootItems;
            std::unordered_map<uint32, std::vector<std::pair<uint32, uint32>>> trainers; // spell -> (trainer id, row)
            // Every spawn of the creatures and objects a source names, for the nearest map flag.
            std::unordered_map<uint32, std::vector<Spawn>> creatureSpawns;
            std::unordered_map<uint32, std::vector<Spawn>> objectSpawns;
            // The characters tables HandleLive reads, when their modules are installed.
            bool coinWallet = false;
            bool blackMarket = false;
            uint32 hash = 0;
            std::unordered_map<uint32, char> removed;   // Tofu: what left every item page -> the letter of the page it was on
            bool pagesRead = false;                     // Tofu: whether the lists of all item pages were read
        };

        Data sData;
        uint32 sEnds = 0; // Tofu: BuildEnds

        struct TrainerRow
        {
            uint32 trainer = 0;
            uint32 cls = 0;     // class id for class trainers, 0 otherwise
            uint32 cost = 0;
            uint8 level = 0;
        };

        std::unordered_map<uint32, std::vector<TrainerRow>> sTrainerRows; // learned spell -> rows
        std::unordered_map<uint32, std::vector<uint32>> sQuestsBySpell;   // learned spell -> quests
        std::unordered_map<uint32, std::vector<uint32>> sQuestsByItem;    // item -> quests
        std::unordered_set<uint32> sQuestTaught;                          // spells a quest teaches (not just casts)
        std::unordered_map<uint32, uint32> sBaseOf;                       // difficulty entry -> base creature

        // Tofu: read in Prepare and Build, empty after.
        struct Mailed { uint32 id = 0; float chance = 0.0f; };            // a quest or an achievement, and the chance of the item in its letter
        std::unordered_map<uint32, std::vector<Mailed>> sQuestMail, sAchievementMail; // by item
        std::unordered_map<uint32, std::vector<uint32>> sGivenWith;       // item -> quests that hand it out at their start
        struct Maker { uint32 item = 0; float chance = 100.0f; };             // an item whose use makes another
        std::unordered_map<uint32, std::vector<Maker>> sMadeBy;           // by the item made
        std::unordered_map<uint32, std::set<uint8>> sConjuredBy;          // item -> the classes with a trained spell that makes it
        std::unordered_map<uint32, std::unordered_map<uint32, float>> sSpellLoot; // spell -> the items it makes one of, such as a random Darkmoon card, and their chances
        std::unordered_set<uint32> sBoxes;                                // containers and makers of what the catalogs list, themselves in the lookup
        std::unordered_map<uint32, std::unordered_set<uint32>> sRefsOf;   // item -> the reference loot tables it stands in

        // The creature a difficulty entry (a heroic or 25 player boss) is a version of; only the
        // base creature has spawns.
        void ReadZones();   // Tofu: below, with NEAR
        void PlaceGivers(); // the same

        // Tofu: 2 a vein, 3 a herb, 0 anything else, by what its lock asks for.
        uint8 GatherOf(uint32 lockId)
        {
            if (LockEntry const* lock = lockId ? sLockStore.LookupEntry(lockId) : nullptr)
                for (uint8 i = 0; i < MAX_LOCK_CASE; ++i)
                    if (lock->Type[i] == LOCK_KEY_SKILL)
                    {
                        if (lock->Index[i] == LOCKTYPE_MINING)
                            return 2;
                        if (lock->Index[i] == LOCKTYPE_HERBALISM)
                            return 3;
                    }
            return 0;
        }

        uint32 BaseOf(uint32 entry)
        {
            auto itr = sBaseOf.find(entry);
            return itr != sBaseOf.end() ? itr->second : entry;
        }

        // ---- helpers ----------------------------------------------------------------------------

        uint32 Fnv(uint32 h, uint32 v)
        {
            for (int i = 0; i < 4; ++i)
            {
                h ^= (v >> (i * 8)) & 0xFF;
                h *= 16777619u;
            }
            return h;
        }

        // Tofu: whether another module's table is there: the journal runs without those modules.
        template <class Database>
        bool HasTable(Database& db, std::string_view table)
        {
            return bool(db.Query(Acore::StringFormat("SELECT 1 FROM information_schema.tables "
                "WHERE table_schema = DATABASE() AND table_name = '{}'", table)));
        }

        bool IsCatalogItem(uint32 item);

        std::string IdList(std::vector<uint32> const& ids, std::size_t from, std::size_t count)
        {
            std::string list;
            for (std::size_t i = from; i < std::min(ids.size(), from + count); ++i)
            {
                if (!list.empty())
                    list += ',';
                list += std::to_string(ids[i]);
            }
            return list;
        }

        // Runs a query once per 500 ids: "{}" in the text takes the id list.
        template <class Fn>
        void QueryIn(std::string_view text, std::vector<uint32> const& ids, Fn&& onRow)
        {
            for (std::size_t i = 0; i < ids.size(); i += 500)
            {
                std::string query = Acore::StringFormat(text, IdList(ids, i, 500));
                if (QueryResult result = WorldDatabase.Query(query))
                    do
                    {
                        onRow(result->Fetch());
                    } while (result->NextRow());
            }
        }

        template <class Set>
        std::vector<uint32> Sorted(Set const& set)
        {
            std::vector<uint32> out(set.begin(), set.end());
            std::sort(out.begin(), out.end());
            return out;
        }

        // The spell a spell teaches when cast (the "learn" spells items and trainers use), or 0.
        uint32 LearnedBy(SpellInfo const* spell)
        {
            if (!spell)
                return 0;
            for (SpellEffectInfo const& eff : spell->Effects)
                if (eff.Effect == SPELL_EFFECT_LEARN_SPELL && eff.TriggerSpell)
                    return eff.TriggerSpell;
            return 0;
        }

        // A spell that puts you on a mount: the creature it shows, flying or not.
        bool IsMountSpell(SpellInfo const* spell, uint32& creature, bool& flying)
        {
            if (!spell)
                return false;
            bool mount = false;
            for (SpellEffectInfo const& eff : spell->Effects)
            {
                // Tofu: the core empties the effects of Magic Broom and Magic Rooster at startup and lets a script mount the rider, but leaves the aura and the creature in the record.
                if (eff.Effect != SPELL_EFFECT_APPLY_AURA && !(eff.Effect == 0 && eff.ApplyAuraName == SPELL_AURA_MOUNTED))
                    continue;
                if (eff.ApplyAuraName == SPELL_AURA_MOUNTED)
                {
                    mount = true;
                    if (eff.MiscValue > 0)
                        creature = uint32(eff.MiscValue);
                }
                else if (eff.ApplyAuraName == SPELL_AURA_MOD_INCREASE_MOUNTED_FLIGHT_SPEED || eff.ApplyAuraName == SPELL_AURA_FLY)
                    flying = true;
            }
            return mount;
        }

        // A spell that summons a companion (a mini pet): the creature.
        bool IsCompanionSpell(SpellInfo const* spell, uint32& creature)
        {
            if (!spell)
                return false;
            for (SpellEffectInfo const& eff : spell->Effects)
            {
                if (eff.Effect != SPELL_EFFECT_SUMMON || eff.MiscValue <= 0)
                    continue;
                SummonPropertiesEntry const* props = sSummonPropertiesStore.LookupEntry(uint32(eff.MiscValueB));
                if (props && props->Type == SUMMON_TYPE_MINIPET)
                {
                    creature = uint32(eff.MiscValue);
                    return true;
                }
            }
            return false;
        }

        Entry* Find(uint8 kind, uint32 id)
        {
            auto itr = sData.byId[kind].find(id);
            return itr != sData.byId[kind].end() ? &sData.entries[kind][itr->second] : nullptr;
        }

        Entry* Get(Ref const& ref)
        {
            return &sData.entries[ref.kind][ref.index];
        }

        // Adds a mount or pet for a spell, or finds the one there is.
        Entry* AddSpellEntry(uint32 spellId)
        {
            SpellInfo const* spell = sSpellMgr->GetSpellInfo(spellId);
            if (!spell)
                return nullptr;
            uint32 creature = 0;
            bool flying = false;
            uint8 kind;
            if (IsMountSpell(spell, creature, flying))
                kind = KIND_MOUNT;
            else if (IsCompanionSpell(spell, creature))
                kind = KIND_PET;
            else
                return nullptr;

            if (Entry* existing = Find(kind, spellId))
                return existing;

            Entry e;
            e.kind = kind;
            e.id = spellId;
            e.spell = spellId;
            e.creature = creature;
            if (flying)
                e.flags |= ENTRY_FLYING;
            sData.byId[kind][spellId] = sData.entries[kind].size();
            sData.bySpell[spellId].push_back({ kind, sData.entries[kind].size() });
            sData.entries[kind].push_back(std::move(e));
            return &sData.entries[kind].back();
        }

        // Tofu: "a,b , c" of a table's column, without spaces and empty parts.
        std::set<std::string> ListOf(std::string const& text)
        {
            std::set<std::string> out;
            for (std::string_view part : Acore::Tokenize(text, ',', false))
            {
                std::size_t const first = part.find_first_not_of(" \r\n\t");
                if (first != std::string_view::npos)
                    out.emplace(part.substr(first, part.find_last_not_of(" \r\n\t") - first + 1));
            }
            return out;
        }

        std::set<uint32> NumbersOf(std::string const& text)
        {
            std::set<uint32> out;
            for (std::string const& part : ListOf(text))
                if (Optional<uint32> number = Acore::StringTo<uint32>(part))
                    out.insert(*number);
            return out;
        }

        // Tofu: the abilities Organize, By best lists, in their order.
        void ReadMountAbilities()
        {
            sMountAbilities.clear();
            QueryResult result = WorldDatabase.Query("SELECT ID, Name, Icon, Scripts, Auras, Vehicle, Spells FROM mod_forever_journal_tofu_mount_ability WHERE ID BETWEEN 1 AND 31 ORDER BY Sort, ID");
            if (!result)
            {
                LOG_ERROR("server.loading", "mod-forever-journal: mod_forever_journal_tofu_mount_ability is empty or missing; By best lists no special abilities");
                return;
            }
            do
            {
                Field* f = result->Fetch();
                MountAbility a;
                a.id = f[0].Get<uint8>();
                a.name = f[1].Get<std::string>();
                a.icon = f[2].Get<std::string>();
                a.scripts = ListOf(f[3].Get<std::string>());
                a.auras = NumbersOf(f[4].Get<std::string>());
                a.vehicle = f[5].Get<uint8>() != 0;
                a.spells = NumbersOf(f[6].Get<std::string>());
                sMountAbilities.push_back(std::move(a));
            } while (result->NextRow());
        }

        // Tofu: takes the speeds a spell gives a rider, where they are higher than the entry's.
        void TakeSpeeds(Entry& e, uint32 spellId)
        {
            SpellInfo const* spell = spellId ? sSpellMgr->GetSpellInfo(spellId) : nullptr;
            if (!spell)
                return;
            for (SpellEffectInfo const& eff : spell->Effects)
            {
                if (eff.Effect != SPELL_EFFECT_APPLY_AURA)
                    continue;
                uint16 const speed = uint16(std::clamp(eff.CalcValue(), 0, 1000));
                if (eff.ApplyAuraName == SPELL_AURA_MOD_INCREASE_MOUNTED_SPEED)
                    e.ground = std::max(e.ground, speed);
                else if (eff.ApplyAuraName == SPELL_AURA_MOD_INCREASE_MOUNTED_FLIGHT_SPEED)
                    e.flight = std::max(e.flight, speed);
                else if (eff.ApplyAuraName == SPELL_AURA_MOD_INCREASE_SWIM_SPEED)
                    e.swim = std::max(e.swim, speed);
            }
        }

        // Tofu: the speeds and abilities of every mount, from what the server has loaded: its spell, the spells cast in its place, its scripts, and its creature.
        void ReadRides()
        {
            ReadMountAbilities();
            std::unordered_map<uint32, std::set<std::string>> scripts; // spell -> its scripts
            if (QueryResult result = WorldDatabase.Query("SELECT CAST(spell_id AS SIGNED), ScriptName FROM spell_script_names WHERE spell_id > 0"))
                do
                    scripts[uint32(result->Fetch()[0].Get<int64>())].insert(result->Fetch()[1].Get<std::string>());
                while (result->NextRow());
            for (Entry& e : sData.entries[KIND_MOUNT])
            {
                SpellInfo const* spell = sSpellMgr->GetSpellInfo(e.spell);
                if (!spell)
                    continue;
                TakeSpeeds(e, e.spell);
                // Magic Rooster's comes with it.
                if (std::vector<int32> const* linked = sSpellMgr->GetSpellLinked(int32(e.spell)))
                    for (int32 other : *linked)
                        if (other > 0)
                            TakeSpeeds(e, uint32(other));
                std::set<std::string> const& mine = scripts[e.spell];
                for (ScriptedRide const& r : SCRIPTED_RIDES)
                    if (mine.count(r.script))
                    {
                        for (uint32 other : r.spells)
                            TakeSpeeds(e, other);
                        e.scales |= r.scales;
                    }
                for (std::string const& script : mine)
                    if (script.starts_with(RETAIL_SWIM))
                        e.swim = uint16(Acore::StringTo<uint32>(std::string_view(script).substr(RETAIL_SWIM.size())).value_or(0));
                    else if (script == RETAIL_SCALING)
                        e.scales |= RIDE_SCALES_GROUND;
                    else if (script == RETAIL_SHAPESHIFT)
                        e.flags |= ENTRY_SHAPESHIFT;
                // Older stock items ask for a riding spell in place of the skill.
                for (uint32 item : e.items)
                    if (ItemTemplate const* proto = sObjectMgr->GetItemTemplate(item))
                        if (!proto->RequiredSkill && !proto->RequiredSpell)
                            e.scales |= RIDE_NEEDS_NO_SKILL;
                CreatureTemplate const* creature = sObjectMgr->GetCreatureTemplate(e.creature);
                for (MountAbility const& a : sMountAbilities)
                {
                    bool has = a.spells.count(e.spell) || (a.vehicle && creature && creature->VehicleId);
                    for (std::string const& script : mine)
                        has = has || a.scripts.count(script);
                    for (SpellEffectInfo const& eff : spell->Effects)
                        has = has || (eff.Effect == SPELL_EFFECT_APPLY_AURA && a.auras.count(uint32(eff.ApplyAuraName)));
                    if (has)
                        e.abilities |= 1u << (a.id - 1);
                }
            }
        }

        void LinkItem(Entry& e, uint8 kind, std::size_t index, uint32 item)
        {
            if (std::find(e.items.begin(), e.items.end(), item) != e.items.end())
                return;
            e.items.push_back(item);
            sData.byItem[item].push_back({ kind, index });
        }

        // Lists an entry that is an item, with the spell it is used for.
        void AddItemEntry(Entry e, ItemTemplate const* proto)
        {
            for (auto const& s : proto->Spells)
                if (s.SpellId > 0 && s.SpellTrigger == ITEM_SPELLTRIGGER_ON_USE)
                {
                    e.spell = uint32(s.SpellId);
                    break;
                }
            uint8 const kind = e.kind;
            uint32 const item = e.id;
            std::size_t const index = sData.entries[kind].size();
            sData.byId[kind][item] = index;
            sData.entries[kind].push_back(std::move(e));
            LinkItem(sData.entries[kind][index], kind, index, item);
        }

        // Tofu: an item of a catalog, or one that teaches a mount or pet, or a container or maker of one: what gets the sources only the Collections pages show.
        bool IsCatalogItem(uint32 item)
        {
            if (sBoxes.count(item))
                return true;
            auto itr = sData.byItem.find(item);
            return itr != sData.byItem.end() && std::any_of(itr->second.begin(), itr->second.end(), [](Ref const& ref) { return IsCatalogKind(ref.kind); });
        }

        // ---- the catalog ------------------------------------------------------------------------

        void ReadTrainers()
        {
            std::unordered_map<uint32, uint32> trainerClass;
            if (QueryResult result = WorldDatabase.Query("SELECT CAST(Id AS UNSIGNED), CAST(Type AS UNSIGNED), "
                "CAST(Requirement AS UNSIGNED) FROM trainer"))
                do
                {
                    Field* f = result->Fetch();
                    // Type 0 = class trainer, its requirement the class.
                    trainerClass[uint32(f[0].Get<uint64>())] = f[1].Get<uint64>() == 0 ? uint32(f[2].Get<uint64>()) : 0;
                } while (result->NextRow());

            if (QueryResult result = WorldDatabase.Query("SELECT CAST(TrainerId AS UNSIGNED), CAST(SpellId AS UNSIGNED), "
                "CAST(MoneyCost AS UNSIGNED), CAST(ReqLevel AS UNSIGNED) FROM trainer_spell"))
                do
                {
                    Field* f = result->Fetch();
                    uint32 spellId = uint32(f[1].Get<uint64>());
                    SpellInfo const* spell = sSpellMgr->GetSpellInfo(spellId);
                    if (!spell)
                        continue;
                    TrainerRow row;
                    row.trainer = uint32(f[0].Get<uint64>());
                    row.cls = trainerClass.count(row.trainer) ? trainerClass[row.trainer] : 0;
                    row.cost = uint32(f[2].Get<uint64>());
                    row.level = uint8(f[3].Get<uint64>());
                    uint32 learned = LearnedBy(spell);
                    sTrainerRows[learned ? learned : spellId].push_back(row);
                } while (result->NextRow());
        }

        void ReadQuestRewards()
        {
            for (auto const& [id, quest] : sObjectMgr->GetQuestTemplates())
            {
                for (uint32 spellId : { quest->GetRewSpell(), uint32(std::max<int32>(0, quest->GetRewSpellCast())) })
                {
                    if (!spellId)
                        continue;
                    uint32 learned = LearnedBy(sSpellMgr->GetSpellInfo(spellId));
                    sQuestsBySpell[learned ? learned : spellId].push_back(id);
                    if (learned)
                        sQuestTaught.insert(learned);
                }
                for (uint32 item : quest->RewardItemId)
                    if (item)
                        sQuestsByItem[item].push_back(id);
                for (uint32 item : quest->RewardChoiceItemId)
                    if (item)
                        sQuestsByItem[item].push_back(id);
                if (quest->GetSrcItemId())
                    sGivenWith[quest->GetSrcItemId()].push_back(id);
            }
        }

        // Tofu: the chance of one row (item, chance, group) of a small loot table without references. In a group, the rows without a chance share what the others leave.
        template <class Row>
        float ShareOf(std::vector<Row> const& rows, Row const& row)
        {
            float chance = row.chance;
            if (row.group && chance <= 0.0f)
            {
                float left = 100.0f;
                uint32 equal = 0;
                for (Row const& other : rows)
                    if (other.group == row.group)
                    {
                        left -= other.chance;
                        equal += other.chance <= 0.0f;
                    }
                chance = std::max(0.0f, left) / float(equal);
            }
            return std::min(100.0f, chance);
        }

        // Tofu: what comes by mail after a quest or an achievement, and what the letters of the server's own achievements carry besides.
        void ReadMail()
        {
            struct Row { uint32 item; float chance; uint32 group; };
            std::unordered_map<uint32, std::vector<Row>> letters;
            if (QueryResult result = WorldDatabase.Query("SELECT CAST(Entry AS UNSIGNED), CAST(Item AS UNSIGNED), ABS(Chance), CAST(GroupId AS UNSIGNED) FROM mail_loot_template WHERE Reference = 0"))
                do
                {
                    Field* f = result->Fetch();
                    letters[uint32(f[0].Get<uint64>())].push_back({ uint32(f[1].Get<uint64>()), float(f[2].Get<double>()), uint32(f[3].Get<uint64>()) });
                } while (result->NextRow());
            auto add = [&](std::unordered_map<uint32, std::vector<Mailed>>& into, uint32 letter, uint32 id)
            {
                auto itr = letters.find(letter);
                if (!letter || itr == letters.end())
                    return;
                for (Row const& row : itr->second)
                    if (float const chance = ShareOf(itr->second, row); chance > 0.0f)
                        into[row.item].push_back({ id, chance });
            };
            for (auto const& [id, quest] : sObjectMgr->GetQuestTemplates())
                add(sQuestMail, quest->GetRewMailTemplateId(), id);
            if (QueryResult result = WorldDatabase.Query("SELECT CAST(ID AS UNSIGNED), CAST(MailTemplateID AS UNSIGNED) FROM achievement_reward WHERE MailTemplateID > 0"))
                do
                {
                    Field* f = result->Fetch();
                    add(sAchievementMail, uint32(f[1].Get<uint64>()), uint32(f[0].Get<uint64>()));
                } while (result->NextRow());
            if (HasTable(WorldDatabase, "tofu_achievement_letter_items"))
                if (QueryResult result = WorldDatabase.Query("SELECT CAST(achievement AS UNSIGNED), CAST(item AS UNSIGNED) FROM tofu_achievement_letter_items"))
                    do
                    {
                        Field* f = result->Fetch();
                        sAchievementMail[uint32(f[1].Get<uint64>())].push_back({ uint32(f[0].Get<uint64>()), 100.0f });
                    } while (result->NextRow());
        }

        // Tofu: calls fn(item, chance) for everything casting a spell makes: by itself, from its loot table, or through an object it puts down whose click casts another (a cake's slices, a Refreshment Table).
        template <class Fn>
        void ForEachMade(SpellInfo const* spell, Fn const& fn, uint32 depth = 0)
        {
            if (!spell)
                return;
            for (SpellEffectInfo const& eff : spell->Effects)
            {
                if (eff.Effect == SPELL_EFFECT_CREATE_ITEM && eff.ItemType)
                    fn(eff.ItemType, 100.0f);
                if (depth >= 4 || (eff.Effect != SPELL_EFFECT_TRANS_DOOR && eff.Effect != SPELL_EFFECT_SUMMON_OBJECT_WILD && eff.Effect != SPELL_EFFECT_SUMMON_OBJECT_SLOT1))
                    continue;
                GameObjectTemplate const* object = sObjectMgr->GetGameObjectTemplate(uint32(eff.MiscValue));
                if (!object)
                    continue;
                uint32 const click = object->type == GAMEOBJECT_TYPE_GOOBER ? object->goober.spellId : object->type == GAMEOBJECT_TYPE_SPELLCASTER ? object->spellcaster.spellId
                    : object->type == GAMEOBJECT_TYPE_SUMMONING_RITUAL ? object->summoningRitual.spellId : 0;
                if (click)
                    ForEachMade(sSpellMgr->GetSpellInfo(click), fn, depth + 1);
            }
            if (auto loot = sSpellLoot.find(spell->Id); loot != sSpellLoot.end() && spell->IsLootCrafting())
                for (auto const& [made, chance] : loot->second)
                    fn(made, chance);
        }

        // Tofu: the items whose use makes another item, and the classes whose trained spells make one.
        void ReadMakers()
        {
            struct Row { uint32 item; float chance; uint32 group; };
            std::unordered_map<uint32, std::vector<Row>> rows;
            if (QueryResult result = WorldDatabase.Query("SELECT CAST(Entry AS UNSIGNED), CAST(Item AS UNSIGNED), ABS(Chance), CAST(GroupId AS UNSIGNED) FROM spell_loot_template WHERE Reference = 0"))
                do
                {
                    Field* f = result->Fetch();
                    rows[uint32(f[0].Get<uint64>())].push_back({ uint32(f[1].Get<uint64>()), float(f[2].Get<double>()), uint32(f[3].Get<uint64>()) });
                } while (result->NextRow());
            for (auto const& [spell, list] : rows)
                for (Row const& row : list)
                    if (float const chance = ShareOf(list, row); chance > 0.0f)
                        sSpellLoot[spell][row.item] = chance;
            auto add = [](uint32 made, uint32 maker, float chance)
            {
                std::vector<Maker>& makers = sMadeBy[made];
                if (made != maker && std::none_of(makers.begin(), makers.end(), [maker](Maker const& m) { return m.item == maker; }))
                    makers.push_back({ maker, chance });
            };
            for (auto const& [itemId, proto] : *sObjectMgr->GetItemTemplateStore())
                for (auto const& s : proto.Spells)
                {
                    if (s.SpellId > 0 && s.SpellTrigger == ITEM_SPELLTRIGGER_ON_USE)
                        ForEachMade(sSpellMgr->GetSpellInfo(uint32(s.SpellId)), [&](uint32 made, float chance) { add(made, itemId, chance); });
                }
            for (uint32 i = 0; i < sSkillLineAbilityStore.GetNumRows(); ++i)
            {
                SkillLineAbilityEntry const* sla = sSkillLineAbilityStore.LookupEntry(i);
                SkillLineEntry const* skill = sla ? sSkillLineStore.LookupEntry(sla->SkillLine) : nullptr;
                auto const trained = sla ? sTrainerRows.find(sla->Spell) : sTrainerRows.end();
                if (!skill || skill->categoryId != SKILL_CATEGORY_CLASS || trained == sTrainerRows.end())
                    continue;
                ForEachMade(sSpellMgr->GetSpellInfo(sla->Spell), [&](uint32 made, float)
                {
                    for (TrainerRow const& row : trained->second)
                        if (row.cls)
                            sConjuredBy[made].insert(uint8(row.cls));
                });
            }
        }

        // Tofu: the items and spells the providers add (JournalSources.h). A spell that is a mount
        // or a companion joins the mounts or pets instead.
        void AddProvided(std::vector<uint32> const& items, std::vector<uint32> const& spells)
        {
            for (uint32 itemId : items)
            {
                if (!sObjectMgr->GetItemTemplate(itemId) || Find(KIND_ITEM, itemId))
                    continue;
                Entry e;
                e.kind = KIND_ITEM;
                e.id = itemId;
                std::size_t index = sData.entries[KIND_ITEM].size();
                sData.byId[KIND_ITEM][itemId] = index;
                sData.entries[KIND_ITEM].push_back(std::move(e));
                LinkItem(sData.entries[KIND_ITEM][index], KIND_ITEM, index, itemId);
            }
            for (uint32 spellId : spells)
            {
                if (!sSpellMgr->GetSpellInfo(spellId) || AddSpellEntry(spellId) || Find(KIND_SPELL, spellId))
                    continue;
                Entry e;
                e.kind = KIND_SPELL;
                e.id = spellId;
                e.spell = spellId;
                sData.byId[KIND_SPELL][spellId] = sData.entries[KIND_SPELL].size();
                sData.bySpell[spellId].push_back({ KIND_SPELL, sData.entries[KIND_SPELL].size() });
                sData.entries[KIND_SPELL].push_back(std::move(e));
            }
        }

        void BuildCatalog(std::vector<uint32> const& providedItems, std::vector<uint32> const& providedSpells)
        {
            AddProvided(providedItems, providedSpells);

            // The skill lines first: their spells are the mounts and pets, whatever teaches them.
            for (uint32 i = 0; i < sSkillLineAbilityStore.GetNumRows(); ++i)
            {
                SkillLineAbilityEntry const* sla = sSkillLineAbilityStore.LookupEntry(i);
                if (!sla || (sla->SkillLine != SKILL_MOUNTS && sla->SkillLine != SKILL_COMPANIONS))
                    continue;
                AddSpellEntry(sla->Spell);
            }

            // Items that teach a mount or a pet: the spell_2 "learn" trigger, or a use spell that
            // teaches one. Custom mounts and pets without a skill line row join here.
            for (auto const& [itemId, proto] : *sObjectMgr->GetItemTemplateStore())
            {
                for (auto const& s : proto.Spells)
                {
                    if (s.SpellId <= 0)
                        continue;
                    uint32 taught = 0;
                    if (s.SpellTrigger == ITEM_SPELLTRIGGER_LEARN_SPELL_ID)
                        taught = uint32(s.SpellId);
                    else if (s.SpellTrigger == ITEM_SPELLTRIGGER_ON_USE)
                        taught = LearnedBy(sSpellMgr->GetSpellInfo(uint32(s.SpellId)));
                    if (!taught)
                        continue;
                    Entry* e = AddSpellEntry(taught);
                    if (!e)
                        e = Find(KIND_SPELL, taught); // Tofu: a provided spell (a recipe's)
                    if (!e)
                        continue;
                    LinkItem(*e, e->kind, sData.byId[e->kind][e->id], itemId);
                }
            }

            // Tofu: the ones an item is for a time.
            for (auto const& [itemId, spellId] : TEMPORARY_MOUNTS)
                if (sObjectMgr->GetItemTemplate(itemId))
                    if (Entry* e = AddSpellEntry(spellId))
                    {
                        e->flags |= ENTRY_TEMPORARY;
                        LinkItem(*e, e->kind, sData.byId[e->kind][e->id], itemId);
                    }

            // Mounts trainers teach (paladins', warlocks') and quests give (death knights').
            for (auto const& [spellId, rows] : sTrainerRows)
            {
                uint32 creature = 0;
                bool flying = false;
                if (IsMountSpell(sSpellMgr->GetSpellInfo(spellId), creature, flying))
                    AddSpellEntry(spellId);
            }
            // Only mounts a quest teaches: a quest that casts a summon (Nether Ray Desummoner) or
            // a mount aura on you gives no companion of its own, and pets come from their skill
            // line or an item.
            for (uint32 spellId : sQuestTaught)
            {
                uint32 creature = 0;
                bool flying = false;
                if (IsMountSpell(sSpellMgr->GetSpellInfo(spellId), creature, flying))
                    AddSpellEntry(spellId);
            }

            // Mounts the core's spell_gen_mount script turns into flying mounts where you can fly.
            auto markScripted = [](auto const& scripts, uint32 flags)
            {
                std::string names;
                for (char const* name : scripts)
                    names += std::string(names.empty() ? "'" : ",'") + name + "'";
                if (QueryResult result = WorldDatabase.Query("SELECT CAST(spell_id AS SIGNED) FROM spell_script_names "
                    "WHERE ScriptName IN ({})", names))
                    do
                    {
                        int64 spellId = result->Fetch()[0].Get<int64>();
                        if (spellId > 0)
                            if (Entry* e = Find(KIND_MOUNT, uint32(spellId)))
                                e->flags |= flags;
                    } while (result->NextRow());
            };
            markScripted(SCALING_FLYERS, ENTRY_FLYING | ENTRY_SCALING);
            markScripted(SCRIPTED_FLYERS, ENTRY_FLYING);
            ReadRides();

            // Tofu: the forms, after the speeds: theirs are not a mount's. Their trainers say whose they are.
            for (auto const& [spellId, creature] : CLASS_FORMS)
            {
                SpellInfo const* spell = sSpellMgr->GetSpellInfo(spellId);
                if (!spell || Find(KIND_MOUNT, spellId))
                    continue;
                Entry e;
                e.kind = KIND_MOUNT;
                e.id = spellId;
                e.spell = spellId;
                e.creature = creature;
                e.flags = ENTRY_SHAPESHIFT | ENTRY_FORM | (spell->HasAura(SPELL_AURA_FLY) ? ENTRY_FLYING : 0);
                sData.byId[KIND_MOUNT][spellId] = sData.entries[KIND_MOUNT].size();
                sData.bySpell[spellId].push_back({ KIND_MOUNT, sData.entries[KIND_MOUNT].size() });
                sData.entries[KIND_MOUNT].push_back(std::move(e));
            }

            // Race and class limits of the skill line, for mounts and pets no item teaches
            // (paladins' Thalassian Charger is for blood elves only).
            // A spell with several rows is open to every row's races and classes; a row without
            // a mask opens it to all.
            std::unordered_map<uint32, std::pair<uint32, uint32>> lineLimits; // spell -> (races, classes)
            for (uint32 i = 0; i < sSkillLineAbilityStore.GetNumRows(); ++i)
                if (SkillLineAbilityEntry const* sla = sSkillLineAbilityStore.LookupEntry(i))
                {
                    if (sla->SkillLine != SKILL_MOUNTS && sla->SkillLine != SKILL_COMPANIONS)
                        continue;
                    auto [itr, added] = lineLimits.try_emplace(sla->Spell, sla->RaceMask, sla->ClassMask);
                    if (added)
                        continue;
                    auto& [races, classes] = itr->second;
                    races = (races && sla->RaceMask) ? (races | sla->RaceMask) : 0;
                    classes = (classes && sla->ClassMask) ? (classes | sla->ClassMask) : 0;
                }

            if (QueryResult result = WorldDatabase.Query("SELECT ItemID, Page FROM mod_forever_journal_tofu_collections_removed"))
                do
                    if (std::string const page = result->Fetch()[1].Get<std::string>(); !page.empty())
                        sData.removed[result->Fetch()[0].Get<uint32>()] = page[0];
                while (result->NextRow());

            // Tofu (C15): what is on the Curiosities, Treasures, and Wardrobe pages, read first: the other lists leave these items out.
            if (QueryResult result = WorldDatabase.Query("SELECT ItemID, Page, Category FROM mod_forever_journal_tofu_collections_curiosity ORDER BY ItemID"))
                do
                {
                    Field* f = result->Fetch();
                    uint32 const itemId = f[0].Get<uint32>();
                    std::string const page = f[1].Get<std::string>();
                    uint8 const kind = page == "F" ? KIND_FISH : page == "A" ? KIND_APPEARANCE : KIND_CURIOSITY;
                    ItemTemplate const* proto = sObjectMgr->GetItemTemplate(itemId);
                    if (!proto || Find(kind, itemId))
                        continue;
                    Entry e;
                    e.kind = kind;
                    e.id = itemId;
                    e.category = f[2].Get<std::string>();
                    if (e.category == CATEGORY_HAD || std::find(BOOKS_HAD.begin(), BOOKS_HAD.end(), itemId) != BOOKS_HAD.end())
                        e.flags |= ENTRY_HAD;
                    AddItemEntry(std::move(e), proto);
                    sData.pagesRead = true;
                } while (result->NextRow());
            else
                LOG_ERROR("server.loading", "mod-forever-journal: mod_forever_journal_tofu_collections_curiosity is empty or missing; the Curiosities and Treasures pages are empty");
            auto listed = [](uint32 itemId) { return Find(KIND_CURIOSITY, itemId) || Find(KIND_FISH, itemId) || Find(KIND_APPEARANCE, itemId); };

            // Toys, and (Tofu) the consumables: one item each, read from their table. A toy can be of the wardrobe too.
            auto loadItems = [&listed](char const* query, uint8 kind)
            {
                QueryResult result = WorldDatabase.Query(query);
                if (!result)
                {
                    sData.pagesRead = false;
                    return;
                }
                do
                {
                    uint32 itemId = result->Fetch()[0].Get<uint32>();
                    ItemTemplate const* proto = sObjectMgr->GetItemTemplate(itemId);
                    if (!proto || Find(kind, itemId) || (listed(itemId) && !(kind == KIND_TOY && Find(KIND_APPEARANCE, itemId))))
                        continue;
                    Entry e;
                    e.kind = kind;
                    e.id = itemId;
                    AddItemEntry(std::move(e), proto);
                } while (result->NextRow());
            };
            loadItems("SELECT ItemID FROM mod_forever_journal_toy ORDER BY ItemID", KIND_TOY);
            loadItems("SELECT ItemID FROM mod_forever_journal_tofu_collections_consumable ORDER BY ItemID", KIND_CONSUMABLE);

            // Tofu (C8): every tabard and shirt, except test, deprecated, placeholder, and developers' items, the ones on another page, and the removed.
            for (auto const& [itemId, proto] : *sObjectMgr->GetItemTemplateStore())
            {
                if (proto.InventoryType != INVTYPE_TABARD && proto.InventoryType != INVTYPE_BODY)
                    continue;
                if (proto.HasFlag(ITEM_FLAG_DEPRECATED) || Find(KIND_TOY, itemId) || Find(KIND_CONSUMABLE, itemId) || listed(itemId) || sData.removed.count(itemId))
                    continue;
                if (proto.Name1.empty() || std::find(PLACEHOLDER_CLOTHES.begin(), PLACEHOLDER_CLOTHES.end(), itemId) != PLACEHOLDER_CLOTHES.end()
                    || Shared::IsMarked(proto.Name1, { " test", "(test", "deprecated", "unused", "[ph]", "dnd", "qa ", "(old)", "npc equip" }, { "test", "zz", "old ", "monster -" }))
                    continue;
                Entry e;
                e.kind = KIND_APPEARANCE;
                e.id = itemId;
                std::size_t index = sData.entries[KIND_APPEARANCE].size();
                sData.byId[KIND_APPEARANCE][itemId] = index;
                sData.entries[KIND_APPEARANCE].push_back(std::move(e));
                LinkItem(sData.entries[KIND_APPEARANCE][index], KIND_APPEARANCE, index, itemId);
            }

            // Item details: quality, faction and class.
            for (uint8 kind = 0; kind < KIND_COUNT; ++kind)
                for (Entry& e : sData.entries[kind])
                {
                    uint32 races = 0;
                    uint32 classes = 0;
                    bool anyRace = e.items.empty();
                    bool anyClass = e.items.empty();
                    uint8 quality = 0;
                    for (uint32 itemId : e.items)
                    {
                        ItemTemplate const* proto = sObjectMgr->GetItemTemplate(itemId);
                        if (!proto)
                            continue;
                        quality = std::max<uint8>(quality, uint8(proto->Quality));
                        uint32 r = proto->AllowableRace & (RACEMASK_ALLIANCE | RACEMASK_HORDE);
                        if (proto->HasFlag2(ITEM_FLAG2_FACTION_ALLIANCE))
                            r &= RACEMASK_ALLIANCE;
                        else if (proto->HasFlag2(ITEM_FLAG2_FACTION_HORDE))
                            r &= RACEMASK_HORDE;
                        if (!r || r == (RACEMASK_ALLIANCE | RACEMASK_HORDE))
                            anyRace = true;
                        races |= r;
                        uint32 c = proto->AllowableClass & CLASSMASK_ALL;
                        if (!c || c == CLASSMASK_ALL)
                            anyClass = true;
                        classes |= c;
                    }
                    if (e.items.empty())
                        if (auto limits = lineLimits.find(e.spell); limits != lineLimits.end())
                        {
                            uint32 r = limits->second.first & (RACEMASK_ALLIANCE | RACEMASK_HORDE);
                            if (r && r != (RACEMASK_ALLIANCE | RACEMASK_HORDE))
                            {
                                anyRace = false;
                                races = r;
                            }
                            uint32 c = limits->second.second & CLASSMASK_ALL;
                            if (c && c != CLASSMASK_ALL)
                            {
                                anyClass = false;
                                classes = c;
                            }
                        }
                    e.quality = std::max<uint8>(1, quality);
                    for (uint32 itemId : e.items)
                    {
                        if (std::find(ALLIANCE_COLLECTIBLES.begin(), ALLIANCE_COLLECTIBLES.end(), itemId) != ALLIANCE_COLLECTIBLES.end())
                            e.flags |= ENTRY_ALLIANCE;
                        else if (std::find(HORDE_COLLECTIBLES.begin(), HORDE_COLLECTIBLES.end(), itemId) != HORDE_COLLECTIBLES.end())
                            e.flags |= ENTRY_HORDE;
                    }
                    if (!anyRace)
                    {
                        if (!(races & RACEMASK_HORDE))
                            e.flags |= ENTRY_ALLIANCE;
                        else if (!(races & RACEMASK_ALLIANCE))
                            e.flags |= ENTRY_HORDE;
                    }
                    if (!anyClass && classes)
                    {
                        e.flags |= ENTRY_CLASS;
                        e.classMask = classes;
                    }
                }
        }

        // Tofu: the category of each entry, for the page's sidebar.
        void ReadCategories()
        {
            QueryResult result = WorldDatabase.Query("SELECT Kind, ID, Category FROM mod_forever_journal_tofu_collections_category");
            if (!result)
            {
                LOG_ERROR("server.loading", "mod-forever-journal: mod_forever_journal_tofu_collections_category is empty or missing; the Collections pages list everything under Miscellaneous");
                return;
            }
            do
            {
                Field* f = result->Fetch();
                std::string const letter = f[0].Get<std::string>();
                for (uint8 kind = 0; kind < KIND_COUNT; ++kind)
                    if (IsCatalogKind(kind) && letter.size() == 1 && letter[0] == KIND_LETTERS[kind])
                        if (Entry* e = Find(kind, f[1].Get<uint32>()))
                            e->category = f[2].Get<std::string>();
            } while (result->NextRow());
        }

        // ---- loot ids that can give catalog items -----------------------------------------------

        using Links = std::unordered_map<uint32, std::vector<uint32>>; // referenced table -> tables using it

        // Tofu: links keeps each table's reference links between calls; with containersOnly nothing but the containers is looked through.
        void FindLoot(Loot::LootIds& lootIds, std::map<std::string, Links>& linksOf, bool containersOnly)
        {
            std::vector<uint32> items;
            for (auto const& [item, refs] : sData.byItem)
                items.push_back(item);
            std::sort(items.begin(), items.end());
            if (items.empty())
                return;

            // References that reach a catalog item, and which items, all the way up.
            std::unordered_map<uint32, std::unordered_set<uint32>> refItems;
            QueryIn("SELECT CAST(Entry AS UNSIGNED), CAST(Item AS UNSIGNED) FROM reference_loot_template "
                "WHERE Reference = 0 AND Item IN ({})", items, [&](Field* f)
            {
                refItems[uint32(f[0].Get<uint64>())].insert(uint32(f[1].Get<uint64>()));
                sRefsOf[uint32(f[1].Get<uint64>())].insert(uint32(f[0].Get<uint64>()));
            });
            std::vector<uint32> frontier = Sorted(std::unordered_set<uint32>([&]
            {
                std::unordered_set<uint32> s;
                for (auto const& [ref, set] : refItems)
                    s.insert(ref);
                return s;
            }()));
            // The reference links of every table, read once each: an IN list on Reference can't
            // use an index, so asking per chunk of ids would scan the table again every time.
            auto readLinks = [&linksOf](char const* table) -> Links const&
            {
                auto [itr, fresh] = linksOf.try_emplace(table);
                Links& parents = itr->second;
                if (!fresh)
                    return parents;
                if (QueryResult result = WorldDatabase.Query("SELECT CAST(Entry AS UNSIGNED), CAST(ABS(Reference) AS UNSIGNED) "
                    "FROM {} WHERE Reference <> 0", table))
                    do
                    {
                        Field* f = result->Fetch();
                        parents[uint32(f[1].Get<uint64>())].push_back(uint32(f[0].Get<uint64>()));
                    } while (result->NextRow());
                return parents;
            };
            Links const& refParents = readLinks("reference_loot_template");
            for (uint32 depth = 0; depth < 6 && !frontier.empty(); ++depth)
            {
                std::unordered_set<uint32> next;
                for (uint32 child : frontier)
                {
                    auto users = refParents.find(child);
                    if (users == refParents.end())
                        continue;
                    for (uint32 parent : users->second)
                    {
                        if (parent == child)
                            continue;
                        auto& set = refItems[parent];
                        std::size_t before = set.size();
                        set.insert(refItems[child].begin(), refItems[child].end());
                        if (set.size() != before)
                            next.insert(parent);
                    }
                }
                frontier = Sorted(next);
            }
            static char const* const TABLES[Loot::STORE_COUNT] = { "creature_loot_template", "gameobject_loot_template",
                "item_loot_template", "fishing_loot_template", "pickpocketing_loot_template", "skinning_loot_template" };
            for (std::size_t store = 0; store < Loot::STORE_COUNT; ++store)
            {
                if (containersOnly && store != std::size_t(Loot::Store::Item))
                    continue;
                auto& found = sData.lootItems[store];
                QueryIn(Acore::StringFormat("SELECT CAST(Entry AS UNSIGNED), CAST(Item AS UNSIGNED) FROM {} "
                    "WHERE Reference = 0 AND Item IN ({{}})", TABLES[store]), items, [&](Field* f)
                {
                    found[uint32(f[0].Get<uint64>())].insert(uint32(f[1].Get<uint64>()));
                });
                for (auto const& [ref, users] : readLinks(TABLES[store]))
                {
                    auto set = refItems.find(ref);
                    if (set == refItems.end())
                        continue;
                    for (uint32 loot : users)
                        found[loot].insert(set->second.begin(), set->second.end());
                }
                std::unordered_set<uint32> have(lootIds[store].begin(), lootIds[store].end());
                for (auto const& [loot, set] : found)
                    if (have.insert(loot).second)
                        lootIds[store].push_back(loot);
            }
        }

        // Tofu: the containers and makers of what the catalogs list, and theirs in turn, join the lookup as items (kind I).
        void AddBoxes(Loot::LootIds& lootIds, std::map<std::string, Links>& linksOf)
        {
            for (int depth = 0; depth < 4; ++depth)
            {
                FindLoot(lootIds, linksOf, true);
                std::unordered_set<uint32> more;
                std::unordered_set<uint32> others; // of what the other tabs list: looked up alike, but not given the sources only a catalog's things get
                auto want = [&more](uint32 item)
                {
                    if (!sBoxes.count(item) && sObjectMgr->GetItemTemplate(item))
                        more.insert(item);
                };
                auto known = [](uint32 item) { return sData.byItem.count(item) != 0; };
                for (auto const& [box, items] : sData.lootItems[std::size_t(Loot::Store::Item)])
                    if (!known(box) && sObjectMgr->GetItemTemplate(box) && std::any_of(items.begin(), items.end(), known))
                        others.insert(box);
                for (auto const& [made, makers] : sMadeBy)
                    if (known(made))
                        for (Maker const& maker : makers)
                            if (!known(maker.item) && sObjectMgr->GetItemTemplate(maker.item))
                                others.insert(maker.item);
                for (auto const& [box, items] : sData.lootItems[std::size_t(Loot::Store::Item)])
                    if (std::any_of(items.begin(), items.end(), IsCatalogItem))
                        want(box);
                for (auto const& [made, makers] : sMadeBy)
                    if (IsCatalogItem(made))
                        for (Maker const& maker : makers)
                            want(maker.item);
                for (auto const& [now, before] : BECOMES)
                    if (IsCatalogItem(now))
                        want(before);
                if (more.empty() && others.empty())
                    return;
                AddProvided(Sorted(others), {});
                std::vector<uint32> const items = Sorted(more);
                AddProvided(items, {});
                sBoxes.insert(items.begin(), items.end());
            }
        }

        // ---- places and eras --------------------------------------------------------------------

        uint8 WorldEra(uint32 map, uint32 zone)
        {
            Config const& config = GetConfig();
            if (!config.progressionEnabled || !config.eraLocks)
                return 0;
            if (map == 530)
            {
                switch (zone)
                {
                    case 3430: case 3433: case 3487:  // Eversong Woods, Ghostlands, Silvermoon
                    case 3524: case 3525: case 3557:  // Azuremyst Isle, Bloodmyst Isle, the Exodar
                        return 0;
                    case 4080:                        // Isle of Quel'Danas
                        return IP_SUNWELL;
                    default:
                        return IP_TBC;
                }
            }
            if (map == 571 || map == 609)             // Northrend, Ebon Hold
                return IP_WOTLK;
            Index::Place place;
            if (Index::FindInstanceOnMap(map, place))
                return place.reqState;
            return 0;
        }

        // Where each wanted creature or object stands: of all its spawns, the one in the most
        // open era (a Darkmoon Faire vendor in Elwynn rather than Terokkar), placed in its zone.
        // Every spawn is kept for the map flag, which picks the nearest.
        class Spots
        {
        public:
            void WantCreature(uint32 entry) { _creatures.emplace(entry, Spot()); }
            void WantObject(uint32 entry) { _objects.emplace(entry, Spot()); }

            void Resolve()
            {
                for (auto const& [spawnId, data] : sObjectMgr->GetAllCreatureData())
                    if (_creatures.count(data.id))
                        sData.creatureSpawns[data.id].push_back({ data.mapid, data.posX, data.posY, data.posZ });
                // Tofu: a spawn that is one of several creatures.
                if (QueryResult result = WorldDatabase.Query("SELECT CAST(spawnId AS UNSIGNED), CAST(entry AS UNSIGNED) FROM creature_multispawn"))
                    do
                    {
                        Field* f = result->Fetch();
                        uint32 const entry = uint32(f[1].Get<uint64>());
                        if (_creatures.count(entry))
                            if (CreatureData const* data = sObjectMgr->GetCreatureData(uint32(f[0].Get<uint64>())); data && data->id != entry)
                                sData.creatureSpawns[entry].push_back({ data->mapid, data->posX, data->posY, data->posZ });
                    } while (result->NextRow());
                // Tofu: one that never stands anywhere by itself is where what summons it stands.
                for (auto const& [entry, spot] : _creatures)
                    if (!sData.creatureSpawns.count(entry))
                        for (Index::SummonPlace const& p : Index::SummonedAt(entry))
                            sData.creatureSpawns[entry].push_back({ p.map, p.x, p.y, p.z });
                for (auto const& [spawnId, data] : sObjectMgr->GetAllGOData())
                    if (_objects.count(data.id))
                        sData.objectSpawns[data.id].push_back({ data.mapid, data.posX, data.posY, data.posZ });
                Choose(_creatures, sData.creatureSpawns);
                Choose(_objects, sData.objectSpawns);
            }

            Spot const& Creature(uint32 entry) const { return Lookup(_creatures, entry); }
            Spot const& Object(uint32 entry) const { return Lookup(_objects, entry); }

        private:
            static void Choose(std::unordered_map<uint32, Spot>& wanted, std::unordered_map<uint32, std::vector<Spawn>> const& spawns)
            {
                for (auto& [entry, spot] : wanted)
                {
                    auto itr = spawns.find(entry);
                    if (itr == spawns.end() || itr->second.empty())
                        continue;
                    uint8 bestEra = 255;
                    std::size_t lookups = 0;
                    for (Spawn const& s : itr->second)
                    {
                        // Only Outland needs the zone to tell the era; elsewhere the map does.
                        uint32 zone = 0;
                        if (s.map == 530)
                        {
                            if (lookups >= MAX_ZONE_LOOKUPS)
                                continue;
                            ++lookups;
                            zone = Shared::ZoneAt(s.map, s.x, s.y, s.z);
                        }
                        uint8 era = WorldEra(s.map, zone);
                        if (era < bestEra)
                        {
                            bestEra = era;
                            spot = { true, s.map, s.x, s.y, s.z, zone };
                        }
                        if (era == 0)
                            break;
                    }
                    if (spot.placed && !spot.zone && spot.map != 530)
                        spot.zone = Shared::ZoneAt(spot.map, spot.x, spot.y, spot.z);
                }
            }

            static Spot const& Lookup(std::unordered_map<uint32, Spot> const& set, uint32 entry)
            {
                static Spot const none;
                auto itr = set.find(entry);
                return itr != set.end() ? itr->second : none;
            }

            std::unordered_map<uint32, Spot> _creatures;
            std::unordered_map<uint32, Spot> _objects;
        };

        // A spot's zone name, or its instance's, or its map's.
        std::string PlaceName(Spot const& spot)
        {
            if (!spot.placed)
                return "";
            if (spot.zone)
                return Index::AreaName(spot.zone);
            Index::Place place;
            if (Index::FindInstanceOnMap(spot.map, place))
                return place.name;
            return Index::MapName(spot.map);
        }

        uint8 SpotEra(Spot const& spot)
        {
            return spot.placed ? WorldEra(spot.map, spot.zone) : 0;
        }

        // Highest mod-individual-progression state quest a condition group asks for, per
        // (source group, source entry).
        std::map<std::pair<uint32, uint32>, uint8> ReadEraConditions(uint32 sourceType)
        {
            std::map<std::pair<uint32, uint32>, uint8> out;
            if (!GetConfig().progressionEnabled || !GetConfig().eraLocks)
                return out;
            if (QueryResult result = WorldDatabase.Query("SELECT CAST(SourceGroup AS UNSIGNED), CAST(SourceEntry AS SIGNED), "
                "CAST(ConditionValue1 AS UNSIGNED) FROM conditions "
                "WHERE SourceTypeOrReferenceId = {} AND ConditionTypeOrReference = {} AND NegativeCondition = 0 "
                "AND ConditionValue1 BETWEEN {} AND {}", sourceType, COND_QUESTREWARDED, IP_QUEST_BASE + 1, IP_QUEST_BASE + IP_STATE_MAX))
                do
                {
                    Field* f = result->Fetch();
                    auto key = std::make_pair(uint32(f[0].Get<uint64>()), uint32(f[1].Get<int64>()));
                    uint8 state = uint8(f[2].Get<uint64>() - IP_QUEST_BASE);
                    out[key] = std::max(out[key], state);
                } while (result->NextRow());
            return out;
        }

        // Tofu: what the conditions of a vendor row or a drop ask for beyond an era. Rows of several alternatives count only where they all say so.
        struct Needs
        {
            uint8 until = 0;
            uint32 event = 0;
            uint32 faction = 0;
            uint8 rank = 0;
            uint8 team = 0; // 1 Alliance, 2 Horde
        };
        using NeedsMap = std::map<std::tuple<uint32, uint32, uint32>, Needs>; // source type, group, entry

        // conditions.SourceTypeOrReferenceId of the loot stores, in the order of Loot::Store, then of the references.
        constexpr std::array<uint32, Loot::STORE_COUNT> COND_LOOT = { 1, 4, 5, 3, 8, 11 };
        constexpr uint32 COND_REFERENCE = 10;

        NeedsMap ReadNeeds()
        {
            constexpr uint32 COND_REPUTATION = 5, COND_TEAM = 6, COND_EVENT = 12, TEAM_ID_ALLIANCE = 469;
            std::map<std::tuple<uint32, uint32, uint32>, std::map<uint32, Needs>> all;
            if (QueryResult result = WorldDatabase.Query("SELECT CAST(SourceTypeOrReferenceId AS SIGNED), CAST(SourceGroup AS UNSIGNED), CAST(SourceEntry AS SIGNED), CAST(ElseGroup AS UNSIGNED), "
                "CAST(ConditionTypeOrReference AS SIGNED), CAST(ConditionValue1 AS UNSIGNED), CAST(ConditionValue2 AS UNSIGNED), CAST(NegativeCondition AS UNSIGNED) FROM conditions "
                "WHERE SourceTypeOrReferenceId IN (1, 3, 4, 5, 8, 10, 23)"))
                do
                {
                    Field* f = result->Fetch();
                    Needs& n = all[{ uint32(f[0].Get<int64>()), uint32(f[1].Get<uint64>()), uint32(f[2].Get<int64>()) }][uint32(f[3].Get<uint64>())];
                    int64 const type = f[4].Get<int64>();
                    uint32 const value = uint32(f[5].Get<uint64>());
                    uint32 const mask = uint32(f[6].Get<uint64>());
                    bool const negative = f[7].Get<uint64>() != 0;
                    if (type == COND_QUESTREWARDED && negative && value > IP_QUEST_BASE && value <= IP_QUEST_BASE + IP_STATE_MAX)
                    {
                        if (GetConfig().progressionEnabled && GetConfig().eraLocks)
                            n.until = uint8(value - IP_QUEST_BASE);
                    }
                    else if (negative)
                        continue;
                    else if (type == COND_EVENT)
                        n.event = value;
                    else if (type == COND_TEAM)
                        n.team = value == TEAM_ID_ALLIANCE ? 1 : 2;
                    else if (type == COND_REPUTATION && mask)
                    {
                        n.faction = value;
                        n.rank = decltype(n.rank)(std::countr_zero(mask));
                    }
                } while (result->NextRow());
            NeedsMap out;
            for (auto const& [key, groups] : all)
            {
                Needs n = groups.begin()->second;
                for (auto const& [group, other] : groups)
                {
                    n.until = n.until && other.until ? std::max(n.until, other.until) : uint8(0);
                    if (n.event != other.event)
                        n.event = 0;
                    if (n.team != other.team)
                        n.team = 0;
                    if (n.faction != other.faction)
                        n.faction = 0;
                }
                out.emplace(key, n);
            }
            return out;
        }

        // Tofu: the world events things are bound to.
        class Events
        {
        public:
            // What a creature or object needs to be there: a holiday, or nothing; dead when it only comes with events that never run.
            struct Bound { uint32 holiday = 0; bool dead = false; };

            void Read()
            {
                if (QueryResult result = WorldDatabase.Query("SELECT CAST(eventEntry AS UNSIGNED), description, CAST(world_event = 0 AND (start_time = end_time OR end_time < NOW()) AS UNSIGNED) FROM game_event"))
                    do
                    {
                        Field* f = result->Fetch();
                        std::string const name = f[1].Get<std::string>();
                        // The Scourge Invasion is a world state of the core that nothing on this server starts.
                        _events[uint32(f[0].Get<uint64>())] = { Homes::HolidayOf(name), f[2].Get<uint64>() != 0 || name.rfind("Scourge Invasion", 0) == 0 };
                    } while (result->NextRow());
                Bind("SELECT CAST(c.id AS UNSIGNED), CAST(e.eventEntry AS SIGNED) FROM game_event_creature e JOIN creature c ON c.guid = e.guid WHERE e.eventEntry > 0 GROUP BY c.id, e.eventEntry",
                    "SELECT DISTINCT CAST(c.id AS UNSIGNED) FROM creature c LEFT JOIN game_event_creature e ON e.guid = c.guid AND e.eventEntry > 0 WHERE e.guid IS NULL", _creatures);
                Bind("SELECT CAST(c.id AS UNSIGNED), CAST(e.eventEntry AS SIGNED) FROM game_event_gameobject e JOIN gameobject c ON c.guid = e.guid WHERE e.eventEntry > 0 GROUP BY c.id, e.eventEntry",
                    "SELECT DISTINCT CAST(c.id AS UNSIGNED) FROM gameobject c LEFT JOIN game_event_gameobject e ON e.guid = c.guid AND e.eventEntry > 0 WHERE e.guid IS NULL", _objects);
                // A quest is a holiday's when only its event has someone to give it, or the core counts it as seasonal.
                std::unordered_set<uint32> always;
                for (char const* table : { "creature_queststarter", "gameobject_queststarter" })
                    if (QueryResult result = WorldDatabase.Query("SELECT DISTINCT CAST(quest AS UNSIGNED) FROM {}", table))
                        do
                        {
                            always.insert(uint32(result->Fetch()[0].Get<uint64>()));
                        } while (result->NextRow());
                std::unordered_map<uint32, std::vector<uint32>> of;
                for (char const* query : { "SELECT CAST(quest AS UNSIGNED), CAST(eventEntry AS UNSIGNED) FROM game_event_creature_quest", "SELECT CAST(quest AS UNSIGNED), CAST(eventEntry AS UNSIGNED) FROM game_event_gameobject_quest",
                    "SELECT CAST(questId AS UNSIGNED), CAST(eventEntry AS UNSIGNED) FROM game_event_seasonal_questrelation" })
                {
                    bool const seasonal = std::string_view(query).find("seasonal") != std::string_view::npos;
                    if (QueryResult result = WorldDatabase.Query(query))
                        do
                        {
                            Field* f = result->Fetch();
                            uint32 const quest = uint32(f[0].Get<uint64>());
                            if (seasonal || !always.count(quest))
                                of[quest].push_back(uint32(f[1].Get<uint64>()));
                        } while (result->NextRow());
                }
                for (auto const& [quest, events] : of)
                    _quests[quest] = Together(events);
            }

            Bound Creature(uint32 entry) const { return Lookup(_creatures, entry); }
            Bound Object(uint32 entry) const { return Lookup(_objects, entry); }
            Bound Quest(uint32 quest) const { return Lookup(_quests, quest); }
            Bound Event(uint32 event) const { return event ? Lookup(_events, event) : Bound(); }

        private:
            using Map = std::unordered_map<uint32, Bound>;

            static Bound Lookup(Map const& map, uint32 id)
            {
                auto itr = map.find(id);
                return itr != map.end() ? itr->second : Bound();
            }

            Bound Together(std::vector<uint32> const& events) const
            {
                Bound out{ 0, true };
                bool always = false;
                for (uint32 event : events)
                    if (Bound const b = Event(event); !b.dead)
                    {
                        out.dead = false;
                        always |= !b.holiday;
                        if (!out.holiday)
                            out.holiday = b.holiday;
                    }
                if (always)
                    out.holiday = 0;
                return out;
            }

            void Bind(char const* onEvents, char const* alwaysThere, Map& into) const
            {
                std::unordered_map<uint32, std::vector<uint32>> bound;
                if (QueryResult result = WorldDatabase.Query(onEvents))
                    do
                    {
                        Field* f = result->Fetch();
                        bound[uint32(f[0].Get<uint64>())].push_back(uint32(f[1].Get<int64>()));
                    } while (result->NextRow());
                if (QueryResult result = WorldDatabase.Query(alwaysThere))
                    do
                    {
                        bound.erase(uint32(result->Fetch()[0].Get<uint64>()));
                    } while (result->NextRow());
                for (auto const& [id, events] : bound)
                    into[id] = Together(events);
            }

            Map _events, _creatures, _objects, _quests;
        };

        constexpr uint32 MAP_ONYXIA = 249, MAP_NAXXRAMAS = 533;
        constexpr uint8 LEVEL_60_RAIDS_SHUT = 13; // mod-individual-progression's OnPlayerBeforeTeleport

        // Tofu: the stage a creature is gone from again (mod-individual-progression's npc_ipp_* scripts), 0 for one that stays; and the one it comes with.
        // Two more things say so beside the script: a spawn in nothing but the phases of the eras (IndividualProgressionEras.cpp), and one of the level 60 Onyxia's Lair or Naxxramas, whose doors close at stage 13.
        std::unordered_map<uint32, std::pair<uint8, uint8>> ReadSpawnEras()
        {
            constexpr uint32 PHASE_VANILLA = 4194304, PHASE_TBC = 8388608, PHASE_WOTLK = 16777216, PHASE_ERAS = PHASE_VANILLA | PHASE_TBC | PHASE_WOTLK;
            constexpr uint8 LEVEL_60_RAID = 1 << RAID_DIFFICULTY_10MAN_HEROIC; // the difficulty mod-individual-progression keeps them on
            bool const locks = GetConfig().progressionEnabled && GetConfig().eraLocks;
            std::unordered_map<uint32, std::pair<uint8, uint8>> out;
            for (auto const& [spawnId, data] : sObjectMgr->GetAllCreatureData())
            {
                CreatureTemplate const* t = sObjectMgr->GetCreatureTemplate(data.id);
                auto [from, end] = Journal::Quests::SpawnEras(data.ScriptId ? data.ScriptId : t ? t->ScriptID : 0);
                if (locks && data.phaseMask && !(data.phaseMask & ~PHASE_ERAS))
                {
                    from = std::max(from, data.phaseMask & PHASE_VANILLA ? uint8(0) : data.phaseMask & PHASE_TBC ? IP_TBC : IP_WOTLK);
                    end = std::min(end, data.phaseMask & PHASE_WOTLK ? uint8(255) : data.phaseMask & PHASE_TBC ? IP_WOTLK : IP_TBC);
                }
                if (locks && (data.mapid == MAP_ONYXIA || data.mapid == MAP_NAXXRAMAS) && data.spawnMask == LEVEL_60_RAID)
                    end = std::min(end, LEVEL_60_RAIDS_SHUT);
                auto [itr, fresh] = out.try_emplace(data.id, from, end);
                if (fresh)
                    continue;
                itr->second.first = std::min(itr->second.first, from);
                itr->second.second = std::max(itr->second.second, end);
            }
            for (auto itr = out.begin(); itr != out.end();)
                if (itr->second.first == 0 && itr->second.second == 255)
                    itr = out.erase(itr);
                else
                {
                    if (itr->second.second == 255)
                        itr->second.second = 0;
                    ++itr;
                }
            return out;
        }

        // Tofu: what Build reads once for every kind of source.
        struct Context
        {
            NeedsMap needs;
            Events events;
            std::unordered_map<uint32, std::pair<uint8, uint8>> spawnEras; // creature -> from, until
            std::unordered_map<uint32, uint32> instanceMap;                // the dungeon journal's instance -> map

            void Read()
            {
                needs = ReadNeeds();
                events.Read();
                spawnEras = ReadSpawnEras();
                for (Index::BossRef const& boss : Index::Bosses())
                    instanceMap[boss.instance] = boss.map;
            }

            // Fills in where a boss, or a boss's chest, drops something.
            void PlaceIn(Source& src, Index::Place const& place) const
            {
                src.b = place.instance;
                src.c = place.boss;
                src.where = place.name;
                src.reqState = place.reqState;
                src.variant = place.variant;
                src.extra = place.label;
                // Only on the 40 player tab: its door closes.
                if ((place.map == MAP_ONYXIA || place.map == MAP_NAXXRAMAS) && place.variant >= 100 && !place.label.empty() && place.label.find(',') == std::string::npos && GetConfig().progressionEnabled && GetConfig().eraLocks)
                    src.until = LEVEL_60_RAIDS_SHUT;
                if (auto map = instanceMap.find(place.instance); map != instanceMap.end())
                    src.map = map->second;
            }

            Needs const* Find(uint32 type, uint32 group, uint32 entry) const
            {
                auto itr = needs.find({ type, group, entry });
                return itr != needs.end() ? &itr->second : nullptr;
            }

            // The conditions of an item in a loot table; of its references when they all ask for the same.
            Needs Drop(Loot::Store store, uint32 loot, uint32 item) const
            {
                if (Needs const* n = Find(COND_LOOT[std::size_t(store)], loot, item))
                    return *n;
                Needs out;
                auto refs = sRefsOf.find(item);
                if (refs == sRefsOf.end())
                    return out;
                bool first = true;
                for (uint32 ref : refs->second)
                {
                    Needs const* n = Find(COND_REFERENCE, ref, item);
                    if (!n || (!first && (n->event != out.event || n->until != out.until)))
                        return Needs();
                    out = *n;
                    first = false;
                }
                return out;
            }

            // Applies a creature's own limits; false when it never appears.
            bool Creature(uint32 entry, Source& src) const
            {
                uint32 const base = BaseOf(entry);
                Events::Bound const bound = events.Creature(base);
                if (bound.dead)
                    return false;
                if (bound.holiday)
                    src.holiday = bound.holiday;
                if (auto itr = spawnEras.find(base); itr != spawnEras.end())
                {
                    src.reqState = std::max(src.reqState, itr->second.first);
                    src.until = itr->second.second;
                }
                return true;
            }

            // Applies what conditions ask for; false when that never comes.
            bool Apply(Needs const& n, Source& src) const
            {
                Events::Bound const bound = events.Event(n.event);
                if (bound.dead)
                    return false;
                if (bound.holiday)
                    src.holiday = bound.holiday;
                if (n.until)
                    src.until = src.until ? std::min(src.until, n.until) : n.until;
                if (n.team)
                    src.team = n.team;
                if (n.faction)
                {
                    src.faction = n.faction;
                    src.rank = n.rank;
                }
                return true;
            }
        };

        // ---- sources ----------------------------------------------------------------------------

        std::string CreatureName(uint32 entry)
        {
            CreatureTemplate const* t = sObjectMgr->GetCreatureTemplate(entry);
            return t ? t->Name : std::string();
        }

        void AddSource(Ref const& ref, Source source)
        {
            Get(ref)->list.push_back(std::move(source));
        }

        void AddSourceForItem(uint32 item, Source const& source)
        {
            auto itr = sData.byItem.find(item);
            if (itr == sData.byItem.end())
                return;
            for (Ref const& ref : itr->second)
                AddSource(ref, source);
        }

        // Tofu: where what a vendor sells belongs (JournalTofuHomes.h), by what he asks for it.
        void SetVendorTheme(ItemTemplate const& proto, ItemExtendedCostEntry const* cost, Source& src)
        {
            constexpr uint32 CHAMPIONS_SEAL = 44990;
            uint32 token = 0;
            bool seal = false, items = false;
            for (uint32 i = 0; cost && i < MAX_ITEM_EXTENDED_COST_REQUIREMENTS; ++i)
                if (uint32 const item = cost->reqitem[i])
                {
                    items = true;
                    seal |= item == CHAMPIONS_SEAL;
                    if (!token)
                        token = Homes::PvpToken(item);
                }
            Homes::Theme const standing = src.faction ? Homes::ThemeOfFaction(src.faction) : Homes::NONE;
            if (standing == Homes::PVP)
                src.theme = Homes::PVP, src.sub = Homes::BATTLEGROUNDS;
            else if (token)
                src.theme = Homes::PVP, src.sub = token;
            else if (src.c || src.rating)
                src.theme = Homes::PVP, src.sub = Homes::ARENA;
            else if (src.b || src.honorRank)
                src.theme = Homes::PVP, src.sub = Homes::HONOR;
            else if (seal)
                src.theme = Homes::VENDOR, src.sub = Homes::ARGENT_TOURNAMENT;
            else if (standing == Homes::DROP)
                src.theme = Homes::DROP, src.sub = Homes::RAIDS;
            else if (standing)
                src.theme = Homes::REPUTATION, src.sub = src.faction;
            else if (items)
                src.theme = Homes::VENDOR, src.sub = Homes::SPECIAL_CURRENCY;
            else
            {
                // A city's mounts are for its side's races; the flying ones and Dalaran's are for the faction as a whole.
                uint32 const races = proto.AllowableRace & (RACEMASK_ALLIANCE | RACEMASK_HORDE);
                bool const oneSide = races && (!(races & RACEMASK_ALLIANCE) || !(races & RACEMASK_HORDE)) && !proto.HasFlag2(ITEM_FLAG2_FACTION_ALLIANCE) && !proto.HasFlag2(ITEM_FLAG2_FACTION_HORDE);
                auto itr = sData.byItem.find(proto.ItemId);
                bool const mount = itr != sData.byItem.end() && std::any_of(itr->second.begin(), itr->second.end(), [](Ref const& ref) { return ref.kind == KIND_MOUNT; });
                src.theme = Homes::VENDOR;
                src.sub = mount && oneSide ? Homes::CITY_MOUNTS : Homes::OTHER_VENDORS;
            }
        }

        void BuildVendors(Spots& spots, Context const& ctx, std::vector<std::pair<uint32, Source>>& pending)
        {
            std::vector<uint32> items;
            for (auto const& [item, refs] : sData.byItem)
                items.push_back(item);
            std::sort(items.begin(), items.end());

            // Vendor lists other vendors reference (npc_vendor rows with a negative item).
            std::unordered_map<uint32, std::vector<uint32>> users;
            if (QueryResult result = WorldDatabase.Query("SELECT CAST(entry AS UNSIGNED), CAST(-item AS UNSIGNED) FROM npc_vendor WHERE item < 0"))
                do
                {
                    Field* f = result->Fetch();
                    users[uint32(f[1].Get<uint64>())].push_back(uint32(f[0].Get<uint64>()));
                } while (result->NextRow());
            // Tofu: lists behind a dialogue option (gossip_menu_option.OptionType 3, ActionMenuID the list), at whoever's menus lead there.
            {
                std::unordered_map<uint32, std::unordered_set<uint32>> menuOf; // menu -> creatures
                for (auto const& [entry, t] : *sObjectMgr->GetCreatureTemplates())
                    if (t.GossipMenuId)
                        menuOf[t.GossipMenuId].insert(entry);
                std::vector<std::array<uint32, 3>> options;
                if (QueryResult result = WorldDatabase.Query("SELECT CAST(MenuID AS UNSIGNED), CAST(OptionType AS UNSIGNED), CAST(ActionMenuID AS UNSIGNED) FROM gossip_menu_option WHERE ActionMenuID > 0"))
                    do
                    {
                        Field* f = result->Fetch();
                        options.push_back({ uint32(f[0].Get<uint64>()), uint32(f[1].Get<uint64>()), uint32(f[2].Get<uint64>()) });
                    } while (result->NextRow());
                constexpr uint32 OPTION_VENDOR = 3;
                for (int depth = 0; depth < 4; ++depth)
                    for (auto const& [menu, type, to] : options)
                        if (auto itr = menuOf.find(menu); type != OPTION_VENDOR && menu != to && itr != menuOf.end())
                        {
                            std::unordered_set<uint32> const who = itr->second;
                            menuOf[to].insert(who.begin(), who.end());
                        }
                for (auto const& [menu, type, to] : options)
                    if (auto itr = menuOf.find(menu); type == OPTION_VENDOR && itr != menuOf.end() && !sObjectMgr->GetCreatureTemplate(to))
                        for (uint32 who : Sorted(itr->second))
                            users[to].push_back(who);
                for (auto const& [list, who] : SCRIPTED_LISTS)
                    users[list].push_back(who);
            }

            // Tofu: placed creatures with a list of wares but no vendor flag, on the template, the spawn, or an event, and no script that could give it (npc_ipp_* only hides a spawn): nobody can buy from them (the arena vendors' unused twins).
            std::unordered_set<uint32> notVendors;
            if (QueryResult result = WorldDatabase.Query("SELECT DISTINCT CAST(t.entry AS UNSIGNED) FROM creature_template t JOIN npc_vendor v ON v.entry = t.entry WHERE (t.npcflag & {}) = 0 AND t.ScriptName = '' AND t.AIName = '' "
                "AND EXISTS (SELECT 1 FROM creature c WHERE c.id = t.entry) AND NOT EXISTS (SELECT 1 FROM creature c WHERE c.id = t.entry AND ((c.npcflag & {}) <> 0 OR (c.ScriptName <> '' AND LEFT(c.ScriptName, 8) <> 'npc_ipp_'))) "
                "AND NOT EXISTS (SELECT 1 FROM creature c JOIN game_event_npcflag e ON e.guid = c.guid WHERE c.id = t.entry AND (e.npcflag & {}) <> 0)", uint32(UNIT_NPC_FLAG_VENDOR), uint32(UNIT_NPC_FLAG_VENDOR), uint32(UNIT_NPC_FLAG_VENDOR)))
                do
                    notVendors.insert(uint32(result->Fetch()[0].Get<uint64>()));
                while (result->NextRow());

            auto eras = ReadEraConditions(COND_SOURCE_NPC_VENDOR);

            struct Sale { uint32 vendor; uint32 list; uint32 item; uint32 extendedCost; };
            std::vector<Sale> sales;
            QueryIn("SELECT CAST(entry AS UNSIGNED), CAST(item AS UNSIGNED), CAST(ExtendedCost AS UNSIGNED) FROM npc_vendor "
                "WHERE item IN ({})", items, [&](Field* f)
            {
                uint32 list = uint32(f[0].Get<uint64>());
                uint32 item = uint32(f[1].Get<uint64>());
                uint32 cost = uint32(f[2].Get<uint64>());
                std::vector<uint32> vendors = { list };
                std::unordered_set<uint32> seen = { list };
                for (std::size_t i = 0; i < vendors.size() && i < 64; ++i)
                    if (auto itr = users.find(vendors[i]); itr != users.end())
                        for (uint32 v : itr->second)
                            if (seen.insert(v).second)
                                vendors.push_back(v);
                for (uint32 v : vendors)
                    if (sObjectMgr->GetCreatureTemplate(v))
                        sales.push_back({ v, list, item, cost });
            });

            for (Sale const& s : sales)
            {
                spots.WantCreature(s.vendor);
                Source src;
                src.kind = 'V';
                src.id = s.vendor;
                // Gold only when the core asks for it (VendorItem::IsGoldRequired): an item with an
                // extended cost is bought with that alone unless it is flagged to take gold too.
                ItemTemplate const* proto = sObjectMgr->GetItemTemplate(s.item);
                if (!proto || notVendors.count(s.vendor) || !ctx.Creature(s.vendor, src))
                    continue;
                if (!s.extendedCost || proto->HasFlag2(ITEM_FLAG2_DONT_IGNORE_BUY_PRICE))
                    src.a = uint32(std::max<int32>(0, proto->BuyPrice));
                ItemExtendedCostEntry const* cost = s.extendedCost ? sItemExtendedCostStore.LookupEntry(s.extendedCost) : nullptr;
                if (cost)
                {
                    src.rating = cost->reqpersonalarenarating;
                    src.b = cost->reqhonorpoints;
                    src.c = cost->reqarenapoints;
                    src.items = Index::ItemList(cost->reqitem, cost->reqitemcount, MAX_ITEM_EXTENDED_COST_REQUIREMENTS);
                }
                src.name = CreatureName(s.vendor);
                src.faction = proto->RequiredReputationFaction;
                src.rank = src.faction ? uint8(proto->RequiredReputationRank) : 0;
                src.honorRank = proto->RequiredHonorRank > 4 ? uint8(proto->RequiredHonorRank - 4) : 0; // 1 to 14, as the game shows them
                // The core asks for the conditions of whoever sells; those of a list count when a dialogue option opens it.
                bool closed = false;
                for (uint32 group : { s.vendor, s.list })
                {
                    if (Needs const* n = ctx.Find(COND_SOURCE_NPC_VENDOR, group, s.item); n && !ctx.Apply(*n, src))
                        closed = true;
                    if (auto itr = eras.find({ group, s.item }); itr != eras.end())
                        src.reqState = std::max(src.reqState, itr->second);
                }
                if (closed)
                    continue;
                if (src.holiday)
                    src.extra = Homes::HOLIDAYS[src.holiday - 1].name;
                SetVendorTheme(*proto, cost, src);
                src.sort = -float(src.a);
                pending.emplace_back(s.item, std::move(src));
            }
        }

        // Every catalog item a loot id's table gives, with its chance. Tofu: of a creature with the world drop tables counted; elsewhere what only they give has the chance -1.
        template <class Fn>
        void ForEachDrop(Loot::Store store, uint32 lootId, Fn&& fn)
        {
            auto const& wanted = sData.lootItems[std::size_t(store)];
            auto itr = wanted.find(lootId);
            if (itr == wanted.end())
                return;
            std::unordered_set<uint32> left = itr->second;
            for (Loot::Drop const& d : store == Loot::Store::Creature ? Loot::WithWorldDrops(lootId) : Loot::For(store, lootId))
                if (left.erase(d.item))
                    fn(d.item, d.chance, uint8((d.flags & LOOT_HARD_MODE ? 1 : 0) | (d.flags & LOOT_QUEST ? 2 : 0)));
            // Reached only through a world drop table, which the loot leaves out.
            for (uint32 item : left)
                fn(item, -1.0f, uint8(0));
        }

        // Tofu: whether a creature can be met at all, and from which stage on, before the places of what the sources name are known (Spots).
        class Standing
        {
        public:
            Standing()
            {
                for (auto const& [spawnId, data] : sObjectMgr->GetAllCreatureData())
                    Add(data.id, data);
                if (QueryResult result = WorldDatabase.Query("SELECT CAST(spawnId AS UNSIGNED), CAST(entry AS UNSIGNED) FROM creature_multispawn"))
                    do
                    {
                        Field* f = result->Fetch();
                        if (CreatureData const* data = sObjectMgr->GetCreatureData(uint32(f[0].Get<uint64>())))
                            Add(uint32(f[1].Get<uint64>()), *data);
                    } while (result->NextRow());
            }

            // The same test as for the sources themselves (Build).
            bool Met(uint32 entry) const
            {
                uint32 const base = BaseOf(entry);
                return _first.count(entry) || _first.count(base) || Index::IsSummonable(entry)
                    || std::any_of(SCRIPTED_CREATURES.begin(), SCRIPTED_CREATURES.end(), [base](auto const& c) { return c.first == base; });
            }

            uint8 EraOf(uint32 entry) const
            {
                auto itr = _first.find(entry);
                if (itr == _first.end())
                    itr = _first.find(BaseOf(entry));
                if (itr == _first.end())
                    return 0;
                Spawn const& s = itr->second;
                if (s.map != 530)
                    return WorldEra(s.map, 0);
                auto const [era, added] = _outland.try_emplace(itr->first, uint8(0)); // finding the zone takes the map files
                if (added)
                    era->second = WorldEra(s.map, Shared::ZoneAt(s.map, s.x, s.y, s.z));
                return era->second;
            }

        private:
            void Add(uint32 entry, CreatureData const& data) { _first.try_emplace(entry, Spawn{ data.mapid, data.posX, data.posY, data.posZ }); }

            std::unordered_map<uint32, Spawn> _first; // one spawn of each
            mutable std::unordered_map<uint32, uint8> _outland;
        };

        void BuildDrops(Spots& spots, Context const& ctx, std::vector<std::pair<uint32, Source>>& pending)
        {
            auto chanceOf = [](float chance) { return uint32(std::lround(std::max(0.0f, chance) * 100.0f)); };

            // Creatures and pickpocketing, by loot id.
            std::unordered_map<uint32, std::vector<uint32>> byLoot, byPocket, byCorpse;
            for (auto const& [entry, t] : *sObjectMgr->GetCreatureTemplates())
            {
                if (t.lootid && sData.lootItems[std::size_t(Loot::Store::Creature)].count(t.lootid))
                    byLoot[t.lootid].push_back(entry);
                if (t.pickpocketLootId && sData.lootItems[std::size_t(Loot::Store::Pickpocket)].count(t.pickpocketLootId))
                    byPocket[t.pickpocketLootId].push_back(entry);
                if (t.SkinLootId && sData.lootItems[std::size_t(Loot::Store::Skinning)].count(t.SkinLootId))
                    byCorpse[t.SkinLootId].push_back(entry);
            }
            // Tofu: who drops an item, first in short, because a world drop has hundreds: those the list names get a row, the others one together (JournalTofuDrops.h).
            struct Dropped { uint32 entry; uint32 loot; float chance; uint8 only; };
            std::unordered_map<uint32, std::vector<Dropped>> byItem;
            for (auto const& [loot, entries] : byLoot)
                ForEachDrop(Loot::Store::Creature, loot, [&](uint32 item, float chance, uint8 only)
                {
                    if (chance >= 0.0f)
                        for (uint32 entry : entries)
                            byItem[item].push_back({ entry, loot, chance, only });
                });
            Standing const standing;
            for (auto& [item, dropped] : byItem)
            {
                std::vector<Drops::Dropper> all;
                std::vector<Source> bound; // what its events, stages, and conditions say
                std::erase_if(dropped, [&](Dropped const& d)
                {
                    Source src;
                    if (!ctx.Creature(d.entry, src) || !ctx.Apply(ctx.Drop(Loot::Store::Creature, d.loot, item), src) || !standing.Met(d.entry))
                        return true;
                    Index::Place place;
                    all.push_back({ BaseOf(d.entry), d.chance, sObjectMgr->GetCreatureTemplate(d.entry)->maxlevel, src.holiday || Index::FindBossOf(d.entry, place) });
                    bound.push_back(std::move(src));
                    return false;
                });
                Drops::World const world = Drops::SumUp(all);
                if (world.count)
                {
                    Source sum;
                    sum.kind = 'R';
                    sum.b = world.count;
                    sum.c = world.low;
                    sum.d = world.high;
                    sum.how = world.alone ? 1 : 0;
                    sum.reqState = 255;
                    for (std::size_t i : world.which)
                        if (sum.reqState > bound[i].reqState)
                            sum.reqState = std::min(sum.reqState, std::max(bound[i].reqState, standing.EraOf(dropped[i].entry)));
                    pending.emplace_back(item, std::move(sum));
                }
                std::size_t next = 0;
                for (std::size_t i = 0; i < dropped.size(); ++i)
                {
                    if (next < world.which.size() && world.which[next] == i)
                    {
                        ++next;
                        continue;
                    }
                    auto const [entry, loot, chance, only] = dropped[i];
                    {
                        CreatureTemplate const* t = sObjectMgr->GetCreatureTemplate(entry);
                        Source src = std::move(bound[i]);
                        src.kind = 'D';
                        src.id = entry;
                        src.a = chanceOf(chance);
                        src.chance = chance;
                        src.only = only;
                        src.name = t->Name;
                        src.c = 0;
                        src.d = (t->rank == CREATURE_ELITE_RARE || t->rank == CREATURE_ELITE_RAREELITE) ? 1 : 0;
                        Index::Place place;
                        if (Index::FindBossOf(entry, place))
                            ctx.PlaceIn(src, place);
                        spots.WantCreature(entry);
                        spots.WantCreature(BaseOf(entry));
                        src.sort = chance;
                        pending.emplace_back(item, std::move(src));
                    }
                }
            }
            // Pockets, and what a skinner, herbalist, miner, or engineer gets from the corpse.
            auto const taken = [&](char kind, Loot::Store store, uint32 loot, std::vector<uint32> const& entries)
            {
                ForEachDrop(store, loot, [&](uint32 item, float chance, uint8 only)
                {
                    if (chance < 0.0f)
                        return;
                    for (uint32 entry : entries)
                    {
                        Source src;
                        src.kind = kind;
                        src.id = entry;
                        if (!ctx.Creature(entry, src) || !ctx.Apply(ctx.Drop(store, loot, item), src))
                            continue;
                        if (kind == 'K')
                            src.skill = uint32(sObjectMgr->GetCreatureTemplate(entry)->GetRequiredLootSkill());
                        src.a = chanceOf(chance);
                        src.chance = chance;
                        src.only = only;
                        src.name = CreatureName(entry);
                        spots.WantCreature(entry);
                        spots.WantCreature(BaseOf(entry));
                        src.sort = chance;
                        pending.emplace_back(item, std::move(src));
                    }
                });
            };
            for (auto const& [loot, entries] : byPocket)
                taken('P', Loot::Store::Pickpocket, loot, entries);
            for (auto const& [loot, entries] : byCorpse)
                taken('K', Loot::Store::Skinning, loot, entries);

            // Chests and other objects.
            std::unordered_map<uint32, std::vector<uint32>> byObjectLoot;
            for (auto const& [entry, t] : *sObjectMgr->GetGameObjectTemplates())
                if (uint32 loot = t.GetLootId(); loot && sData.lootItems[std::size_t(Loot::Store::GameObject)].count(loot))
                    byObjectLoot[loot].push_back(entry);
            for (auto const& [loot, entries] : byObjectLoot)
                ForEachDrop(Loot::Store::GameObject, loot, [&](uint32 item, float chance, uint8 only)
                {
                    if (chance < 0.0f)
                        return;
                    for (uint32 entry : entries)
                    {
                        GameObjectTemplate const* t = sObjectMgr->GetGameObjectTemplate(entry);
                        Source src;
                        src.kind = 'G';
                        src.id = entry;
                        Events::Bound const bound = ctx.events.Object(entry);
                        if (bound.dead || !ctx.Apply(ctx.Drop(Loot::Store::GameObject, loot, item), src))
                            continue;
                        if (bound.holiday)
                            src.holiday = bound.holiday;
                        src.a = chanceOf(chance);
                        src.chance = chance;
                        src.only = only;
                        src.school = t->type == GAMEOBJECT_TYPE_FISHINGHOLE;
                        src.gather = GatherOf(t->GetLockId());
                        src.name = t->name;
                        Index::Place place;
                        if (Index::FindBossOfChest(entry, place))
                            ctx.PlaceIn(src, place);
                        spots.WantObject(entry);
                        src.sort = chance;
                        pending.emplace_back(item, std::move(src));
                    }
                });

            // Containers (the loot id is the container item) and fishing (the loot id is the zone).
            for (auto const& [loot, set] : sData.lootItems[std::size_t(Loot::Store::Item)])
                ForEachDrop(Loot::Store::Item, loot, [&](uint32 item, float chance, uint8 only)
                {
                    if (chance < 0.0f || !sObjectMgr->GetItemTemplate(loot))
                        return;
                    Source src;
                    src.kind = 'I';
                    src.id = loot;
                    if (!ctx.Apply(ctx.Drop(Loot::Store::Item, loot, item), src))
                        return;
                    src.a = chanceOf(chance);
                    src.chance = chance;
                    src.only = only;
                    src.sort = chance;
                    pending.emplace_back(item, std::move(src));
                });
            for (auto const& [loot, set] : sData.lootItems[std::size_t(Loot::Store::Fishing)])
                ForEachDrop(Loot::Store::Fishing, loot, [&](uint32 item, float chance, uint8 only)
                {
                    if (chance < 0.0f)
                        return;
                    AreaTableEntry const* area = sAreaTableStore.LookupEntry(loot);
                    Source src;
                    src.kind = 'F';
                    src.id = loot;
                    if (!ctx.Apply(ctx.Drop(Loot::Store::Fishing, loot, item), src))
                        return;
                    src.a = chanceOf(chance);
                    src.chance = chance;
                    src.only = only;
                    src.name = Index::AreaName(loot);
                    if (area)
                        src.reqState = WorldEra(area->mapid, area->zone ? area->zone : area->ID);
                    src.sort = chance;
                    pending.emplace_back(item, std::move(src));
                });
        }

        // Tofu: items another item makes or turns into, and what only a script gives.
        void BuildMade(std::vector<std::pair<uint32, Source>>& pending)
        {
            for (auto const& [made, makers] : sMadeBy)
                if (IsCatalogItem(made))
                    for (Maker const& maker : makers)
                    {
                        Source src;
                        src.kind = 'I';
                        src.id = maker.item;
                        src.a = uint32(std::lround(maker.chance * 100.0f));
                        src.chance = maker.chance;
                        src.how = 1;
                        src.sort = maker.chance;
                        pending.emplace_back(made, std::move(src));
                    }
            for (auto const& [now, before] : BECOMES)
                if (IsCatalogItem(now))
                {
                    Source src;
                    src.kind = 'I';
                    src.id = before;
                    src.a = 10000;
                    src.how = 2;
                    src.sort = 100.0f;
                    pending.emplace_back(now, std::move(src));
                }
            for (auto const& [made, classes] : sConjuredBy)
                if (IsCatalogItem(made))
                {
                    std::string who;
                    for (std::string const& name : Starts::NamesOf({ classes.begin(), classes.end() }, Starts::CLASSES))
                        who += (who.empty() ? "" : " and ") + Lower(name) + "s";
                    ItemTemplate const* proto = sObjectMgr->GetItemTemplate(made);
                    Source src;
                    src.kind = 'N';
                    src.name = (proto && proto->HasFlag(ITEM_FLAG_CONJURED) ? "Conjured by " : "Made by ") + who;
                    src.theme = Homes::NOTE;
                    src.sub = Homes::OTHER_WAYS;
                    pending.emplace_back(made, std::move(src));
                }
            for (ScriptedWay const& way : SCRIPTED_WAYS)
                if (IsCatalogItem(way.item))
                {
                    Source src;
                    src.kind = 'N';
                    src.name = way.text;
                    src.theme = way.theme;
                    src.sub = way.sub;
                    if (*way.holiday)
                        src.holiday = src.sub = Homes::HolidayOf(way.holiday);
                    if (way.map)
                        src.reqState = WorldEra(way.map, 0);
                    pending.emplace_back(way.item, std::move(src));
                }
        }

        // Tofu: what a new character starts with, from the server's own tables and mod-tofu-starting-setup's kit.
        void BuildStarts(std::vector<std::pair<uint32, Source>>& pending)
        {
            Starts::Kinds all;
            std::map<uint32, Starts::Kinds> given; // item -> the races and classes that start with it
            for (uint8 race = 1; race < sRaceMgr->GetMaxRaces(); ++race)
                for (uint8 cls = 1; cls < MAX_CLASSES; ++cls)
                {
                    PlayerInfo const* info = sObjectMgr->GetPlayerInfo(race, cls);
                    if (!info || !info->displayId_m)
                        continue;
                    all.insert({ race, cls });
                    for (PlayerCreateInfoItem const& i : info->item)
                        given[i.item_id].insert({ race, cls });
                    for (uint8 gender : { GENDER_MALE, GENDER_FEMALE })
                        if (CharStartOutfitEntry const* outfit = GetCharStartOutfitEntry(race, cls, gender))
                            for (int32 item : outfit->ItemId)
                                if (item > 0)
                                    given[uint32(item)].insert({ race, cls });
                }

            std::map<uint32, std::string> text;
            for (auto const& [item, kinds] : given)
                text[item] = "given to " + Starts::Who(kinds, all);

            if (sConfigMgr->GetOption<bool>("StartingSetup.Enable", false, false))
            {
                // "id:count,id:count" or "id,id"
                auto kit = [&](std::string const& key, std::string const& who)
                {
                    std::string const list = sConfigMgr->GetOption<std::string>(key, "", false);
                    for (std::string_view part : Acore::Tokenize(list, ',', false))
                    {
                        while (!part.empty() && (part.front() == ' ' || part.front() == '"'))
                            part.remove_prefix(1);
                        uint32 item = 0;
                        if (ParseUInt(part.substr(0, part.find_first_of(": \"")), item))
                            text[item] = who;
                    }
                };
                kit("StartingSetup.Items", "in every new character's starting kit");
                for (uint8 cls = 1; cls < MAX_CLASSES; ++cls)
                    if (*Starts::CLASSES[cls])
                        kit(Acore::StringFormat("StartingSetup.Items.Class.{}", cls), Acore::StringFormat("in every new {}'s starting kit", Starts::CLASSES[cls]));
                if (sConfigMgr->GetOption<uint32>("StartingSetup.Bags.Count", 0, false))
                    kit("StartingSetup.Bags.Ids", "one of the bags a new character can get");
            }

            for (auto const& [item, who] : text)
                if (sData.byItem.count(item) || sBoxes.count(item))
                {
                    Source src;
                    src.kind = 'N';
                    src.name = "You start with it: " + who;
                    src.theme = Homes::NOTE;
                    src.sub = Homes::OTHER_WAYS;
                    pending.emplace_back(item, std::move(src));
                }
        }

        void BuildQuests(Spots& spots, Context const& ctx)
        {
            std::unordered_set<uint32> questSet;
            for (auto const& [item, quests] : sQuestsByItem)
                if (sData.byItem.count(item))
                    questSet.insert(quests.begin(), quests.end());
            for (auto const& [spell, quests] : sQuestsBySpell)
                if (sData.bySpell.count(spell))
                    questSet.insert(quests.begin(), quests.end());
            for (auto const& [item, letters] : sQuestMail)
                if (sData.byItem.count(item))
                    for (Mailed const& letter : letters)
                        questSet.insert(letter.id);
            for (auto const& [item, quests] : sGivenWith)
                if (IsCatalogItem(item))
                    questSet.insert(quests.begin(), quests.end());
            std::vector<uint32> quests = Sorted(questSet);

            // Who starts each quest: a creature or an object, the first found that is ever there.
            std::unordered_map<uint32, std::pair<char, uint32>> giver;
            auto gives = [&](Field* f, char type)
            {
                auto dead = [&ctx](std::pair<char, uint32> const& g) { return g.first == 'C' ? ctx.events.Creature(BaseOf(g.second)).dead : ctx.events.Object(g.second).dead; };
                std::pair<char, uint32> const next{ type, uint32(f[1].Get<uint64>()) };
                auto [itr, first] = giver.emplace(uint32(f[0].Get<uint64>()), next);
                if (!first && dead(itr->second) && !dead(next))
                    itr->second = next;
            };
            QueryIn("SELECT CAST(quest AS UNSIGNED), CAST(id AS UNSIGNED) FROM creature_queststarter WHERE quest IN ({})", quests,
                [&](Field* f) { gives(f, 'C'); });
            QueryIn("SELECT CAST(quest AS UNSIGNED), CAST(id AS UNSIGNED) FROM gameobject_queststarter WHERE quest IN ({})", quests,
                [&](Field* f) { gives(f, 'G'); });
            // Holiday quests (Children's Week's orphans) are handed out only while their event runs.
            QueryIn("SELECT CAST(quest AS UNSIGNED), CAST(id AS UNSIGNED) FROM game_event_creature_quest WHERE quest IN ({})", quests,
                [&](Field* f) { gives(f, 'C'); });
            QueryIn("SELECT CAST(quest AS UNSIGNED), CAST(id AS UNSIGNED) FROM game_event_gameobject_quest WHERE quest IN ({})", quests,
                [&](Field* f) { gives(f, 'G'); });
            // Tofu: who takes each back. A giver that stands nowhere (an orphan its whistle calls) or an item that starts the quest has no place, so the quest opens with theirs.
            std::unordered_map<uint32, std::vector<std::pair<char, uint32>>> takers;
            for (auto const& [table, type] : { std::pair{ "creature_questender", 'C' }, std::pair{ "gameobject_questender", 'G' } })
                QueryIn("SELECT CAST(quest AS UNSIGNED), CAST(id AS UNSIGNED) FROM " + std::string(table) + " WHERE quest IN ({})", quests,
                    [&, type = type](Field* f)
                    {
                        uint32 const id = uint32(f[1].Get<uint64>());
                        takers[uint32(f[0].Get<uint64>())].emplace_back(type, id);
                        if (type == 'C')
                            spots.WantCreature(id);
                        else
                            spots.WantObject(id);
                    });
            auto takerEra = [&](uint32 questId)
            {
                uint8 era = 255;
                if (auto itr = takers.find(questId); itr != takers.end())
                    for (auto const& [type, id] : itr->second)
                        if (Spot const spot = type == 'C' ? spots.Creature(id) : spots.Object(id); spot.placed)
                            era = std::min(era, SpotEra(spot));
                return era == 255 ? uint8(0) : era;
            };
            for (auto const& [quest, g] : giver)
            {
                if (g.first == 'C')
                    spots.WantCreature(g.second);
                else
                    spots.WantObject(g.second);
            }

            // Quests something else hands out: an item that starts them, a spell, a SmartAI
            // script, the Dungeon Finder's reward quests, or the quest before them in a chain.
            std::unordered_set<uint32> started;
            std::unordered_set<uint32> finder; // Tofu: the ones the Dungeon Finder pays out by itself
            for (auto const& [itemId, proto] : *sObjectMgr->GetItemTemplateStore())
                if (proto.StartQuest)
                    started.insert(proto.StartQuest);
            Shared::AddOfferedQuests(started);
            if (QueryResult result = WorldDatabase.Query("SELECT CAST(firstQuestId AS UNSIGNED), CAST(otherQuestId AS UNSIGNED) FROM lfg_dungeon_rewards"))
                do
                {
                    Field* f = result->Fetch();
                    started.insert(uint32(f[0].Get<uint64>()));
                    started.insert(uint32(f[1].Get<uint64>()));
                    finder.insert(uint32(f[0].Get<uint64>()));
                    finder.insert(uint32(f[1].Get<uint64>()));
                } while (result->NextRow());
            for (auto const& [id, quest] : sObjectMgr->GetQuestTemplates())
                if (quest->GetNextQuestInChain())
                    started.insert(quest->GetNextQuestInChain());

            spots.Resolve(); // everything wanted so far: vendors, drops, trainers, quest givers

            auto eras = ReadEraConditions(COND_SOURCE_QUEST_AVAILABLE);

            // Tofu: a quest of a chain follows one or leads to one.
            std::unordered_set<uint32> chained;
            for (auto const& [id, quest] : sObjectMgr->GetQuestTemplates())
            {
                if (quest->GetPrevQuestId())
                {
                    chained.insert(id);
                    chained.insert(uint32(std::abs(quest->GetPrevQuestId())));
                }
                for (uint32 next : { quest->GetNextQuestId(), quest->GetNextQuestInChain() })
                    if (next)
                    {
                        chained.insert(id);
                        chained.insert(next);
                    }
            }

            auto make = [&](uint32 questId) -> std::optional<Source>
            {
                Quest const* q = sObjectMgr->GetQuestTemplate(questId);
                if (!q)
                    return std::nullopt;
                // Nobody can take a quest with no one to give it (Kanrethad's Quest), or one the
                // realm has disabled.
                if (!giver.count(questId) && !started.count(questId))
                    return std::nullopt;
                if (!finder.count(questId) && DisableMgr::IsDisabledFor(DISABLE_TYPE_QUEST, questId, nullptr))
                    return std::nullopt;
                Source src;
                Events::Bound const bound = ctx.events.Quest(questId);
                if (bound.dead)
                    return std::nullopt;
                src.holiday = bound.holiday;
                src.kind = 'Q';
                src.id = questId;
                src.a = uint32(std::max<int32>(0, q->GetQuestLevel()));
                uint32 races = q->GetAllowableRaces() & (RACEMASK_ALLIANCE | RACEMASK_HORDE);
                if (races && !(races & RACEMASK_HORDE))
                    src.b = 1;
                else if (races && !(races & RACEMASK_ALLIANCE))
                    src.b = 2;
                src.name = q->GetTitle();
                if (auto itr = giver.find(questId); itr != giver.end())
                {
                    if (itr->second.first == 'C' ? !ctx.Creature(itr->second.second, src) : ctx.events.Object(itr->second.second).dead)
                        return std::nullopt;
                    if (itr->second.first == 'G' && !src.holiday)
                        src.holiday = ctx.events.Object(itr->second.second).holiday;
                    src.at = itr->second.second;
                    if (itr->second.first == 'C')
                    {
                        src.extra = CreatureName(itr->second.second);
                        src.spot = spots.Creature(itr->second.second);
                    }
                    else if (GameObjectTemplate const* t = sObjectMgr->GetGameObjectTemplate(itr->second.second))
                    {
                        src.atObject = true;
                        src.extra = t->name;
                        src.spot = spots.Object(itr->second.second);
                    }
                }
                src.where = PlaceName(src.spot);
                src.reqState = std::max(src.reqState, src.spot.placed ? SpotEra(src.spot) : takerEra(questId));
                if (auto itr = eras.find({ 0u, questId }); itr != eras.end())
                    src.reqState = std::max(src.reqState, itr->second);
                src.repeats = q->IsDaily() ? 1 : q->IsWeekly() ? 2 : 0;
                constexpr int32 FRIENDLY = 3000;
                if (q->GetRequiredMinRepFaction() && q->GetRequiredMinRepValue() >= FRIENDLY)
                {
                    int32 const v = q->GetRequiredMinRepValue();
                    src.faction = q->GetRequiredMinRepFaction();
                    src.rank = v >= 42000 ? 7 : v >= 21000 ? 6 : v >= 9000 ? 5 : 4;
                }
                if (finder.count(questId))
                {
                    src.how = 2;
                    for (FinderHoliday const& h : FINDER_HOLIDAYS)
                        if (h.quest == questId)
                        {
                            src.holiday = Homes::HolidayOf(h.holiday);
                            src.reqState = std::max(src.reqState, WorldEra(h.map, 0));
                        }
                }
                Homes::Theme const standing = src.faction ? Homes::ThemeOfFaction(src.faction) : Homes::NONE;
                if (standing == Homes::PVP)
                    src.theme = Homes::PVP, src.sub = Homes::BATTLEGROUNDS;
                else if (standing == Homes::DROP)
                    src.theme = Homes::DROP, src.sub = Homes::RAIDS;
                else if (standing)
                    src.theme = Homes::REPUTATION, src.sub = src.faction;
                else
                {
                    uint32 const classes = q->GetRequiredClasses() & CLASSMASK_ALL;
                    src.theme = Homes::QUEST;
                    src.sub = classes && classes != CLASSMASK_ALL ? Homes::CLASS_QUESTS : chained.count(questId) ? Homes::QUEST_CHAINS : Homes::SINGLE_QUESTS;
                }
                return src;
            };

            for (auto const& [item, qs] : sQuestsByItem)
                if (sData.byItem.count(item))
                    for (uint32 questId : qs)
                        if (auto src = make(questId))
                            AddSourceForItem(item, *src);
            for (auto const& [item, letters] : sQuestMail)
                if (sData.byItem.count(item))
                    for (Mailed const& letter : letters)
                        if (auto src = make(letter.id))
                        {
                            src->how = 1;
                            src->chance = letter.chance;
                            AddSourceForItem(item, *src);
                        }
            for (auto const& [item, qs] : sGivenWith)
                if (IsCatalogItem(item))
                    for (uint32 questId : qs)
                        if (auto src = make(questId))
                        {
                            src->how = 3;
                            AddSourceForItem(item, *src);
                        }
            for (auto const& [spell, qs] : sQuestsBySpell)
                if (auto itr = sData.bySpell.find(spell); itr != sData.bySpell.end())
                    for (uint32 questId : qs)
                        if (auto src = make(questId))
                            for (Ref const& ref : itr->second)
                                AddSource(ref, *src);
        }

        uint8 SkillEra(uint32 skill)
        {
            return skill > 375 ? IP_WOTLK : skill > 300 ? IP_TBC : 0;
        }

        constexpr uint32 MAP_ZUL_GURUB = 309;
        constexpr uint32 MAP_HYJAL = 534;
        constexpr uint32 MAP_KARAZHAN = 532;
        constexpr uint32 MAP_SERPENTSHRINE = 548;
        constexpr uint32 MAP_NAGRAND_ARENA = 559;
        constexpr uint32 MAP_BLACK_TEMPLE = 564;
        constexpr uint32 MAP_ICECROWN_CITADEL = 631;
        constexpr uint32 MAP_TRIAL_OF_THE_CRUSADER = 649;

        // The era of the expansion a category (Achievement_Category.dbc) belongs to; 0 for the others.
        uint8 AchievementCategoryEra(uint32 category)
        {
            switch (category)
            {
                case 14779: case 14862: case 14865: case 14805: case 14803: // Outland; The Burning Crusade's quests, reputation, and dungeons; Eye of the Storm
                    return IP_TBC;
                case 165: // Arena
                    return Index::MapEra(MAP_NAGRAND_ARENA);
                case 14780: case 14863: case 14866: case 14806: case 14921: case 14922: case 14923: // Northrend; Wrath's quests, reputation, dungeons, and raids
                case 14961: case 14962: case 15001: case 15002: case 15041: case 15042:             // Ulduar, the Crusade, Icecrown
                case 14881: case 14901: case 15003: case 14941:                                     // Strand of the Ancients, Wintergrasp, Isle of Conquest, Argent Tournament
                    return IP_WOTLK;
                default:
                    return 0;
            }
        }

        // The era of the stock achievements whose data names no place, level, or skill, read from their texts and criteria (Achievement.dbc, Achievement_Criteria.dbc); 0 for the others.
        uint8 AchievementListedEra(uint32 id)
        {
            if (Journal::Paths::IsPersonal(id)) // Path of the <class>, and all ten: the Lich King
                return Index::MapEra(Journal::Paths::LICH_KING_MAP);
            switch (id)
            {
                case 62002: // Herald of the Portal: Highlord Kruul comes at stage 7
                    return 7;
                case Journal::WorldBossGoals::AZEROTH: // the Emerald Dragons come at stage 2
                    return 2;
                case Journal::WorldBossGoals::OUTLAND:
                    return IP_TBC;
                case 416: // Scarab Lord: the war effort and the gong come once Blackwing Lair is done
                    return 3;
                case 560: // Deadliest Catch: Gahz'ranka
                    return Index::MapEra(MAP_ZUL_GURUB);
                case 144: // The Lurker Above
                    return Index::MapEra(MAP_SERPENTSHRINE);
                case 4079: case 4156: // A Tribute to Immortality
                    return Index::MapEra(MAP_TRIAL_OF_THE_CRUSADER);
                case 275:                                                       // Veteran Nanny: the three Outland orphans' pets
                case 726: case 905: case 1243: case 1257:                       // Mr. Pinchy, Old Man Barlowned, Fish Don't Leave Footprints, The Scavenger (Zangarmarsh)
                case 877: case 906: case 1800: case 1801:                       // The Cake Is Not A Lie, Kickin' It Up a Notch, The Outland Gourmet, Captain Rumsey's Lager
                case 890: case 892:                                             // flying: Into The Wild Blue Yonder, The Right Stuff
                case 968: case 969: case 1030: case 1033: case 1282:            // holidays in Outland
                case 1165:                                                      // My Sack is "Gigantique"
                case 1786:                                                      // School of Hard Knocks, Eye of the Storm included
                case 418: case 419: case 420: case 886: case 887: case 888: case 2316: // The Burning Crusade's gladiators and their mounts
                case 4476: case 4477: case 4478:                                // Looking For More, Many, Multitudes: random heroics
                    return IP_TBC;
                case 137: case 141:                                             // Stocking Up, Ultimate Triage: frostweave
                case 245:                                                       // That Takes Class: death knights
                case 556: case 557: case 558: case 559:                         // Epic, Superior, Greedy, Needy: item levels
                case 1187: case 1206: case 2556: case 2557:                     // The Keymaster (Violet Hold), the squirrels (Borean Frog), Pest Control
                case 910:                                                       // Elders of the Dungeons, Northrend's included
                case 1291: case 1690: case 1788:                                // Lonely?, A Frosty Shake, Bad Example: Dalaran
                case 1687: case 1699:                                           // Let It Snow, Fistful of Love: death knights
                case 1704:                                                      // I Pitied The Fool: Wintergrasp, Naxxramas
                case 3096: case 3336: case 3436: case 3756: case 3757: case 3758: case 4599: case 4600: // Wrath's gladiators and their mounts
                case 1777: case 1778: case 1779: case 1780: case 1781: case 1782: case 1783: case 1785: // Northrend cooking
                case 1998: case 1999: case 2000: case 2001: case 2002: case 3296:                       // Dalaran cooking
                case 1958: case 3217: case 3218:                                // Dalaran fishing and turtles
                case 2016: case 2017:                                           // Grizzled Veteran
                case 699:                                                       // World Wide Winner: level 80, Dalaran Sewers, and The Ring of Valor
                case 908: case 909:                                             // Call to Arms!: its quests ask for level 71
                case Journal::Goals::EVERY_BANNER_A: case Journal::Goals::EVERY_BANNER_H: // Every Banner on the Map: Venture Bay
                case 2018: case 2019: case 4784: case 4785:                     // Timear Foresees, Proof of Demise, Emblematic
                case 3838: case 3839: case 3840: case 3841: case 3842: case 3843: case 3844: case 3876: case 4316: // Dungeon and raid emblems
                    return IP_WOTLK;
                default:
                    break;
            }
            // Outland Reclaimed and Northrend Reclaimed open with the first stage of their expansion.
            Journal::Goals::Goal const goal = Journal::Goals::PlaceOf(id).goal;
            return goal == Journal::Goals::GOAL_OUTLAND ? IP_TBC : goal == Journal::Goals::GOAL_NORTHREND ? IP_WOTLK : uint8(0);
        }

        // Tofu: the first stage of the expansion whose heading a faction stands under in the reputation list.
        uint8 ExpansionOf(uint32 factionId)
        {
            if (factionId == 1077) // Shattered Sun Offensive, under Shattrath City
                return IP_TBC;
            for (uint8 depth = 0; factionId && depth < 4; ++depth)
            {
                if (factionId == 980)  // The Burning Crusade
                    return IP_TBC;
                if (factionId == 1097) // Wrath of the Lich King
                    return IP_WOTLK;
                FactionEntry const* faction = sFactionStore.LookupEntry(factionId);
                factionId = faction ? faction->team : 0;
            }
            return 0;
        }

        // The era a reputation can be raised to its end at: its raid's, else its expansion's (the group it stands under in the reputation list).
        uint8 ReputationEra(uint32 factionId)
        {
            switch (factionId)
            {
                case 270:  return Index::MapEra(MAP_ZUL_GURUB);       // Zandalar Tribe
                case 967:  return Index::MapEra(MAP_KARAZHAN);        // The Violet Eye
                case 990:  return Index::MapEra(MAP_HYJAL);           // The Scale of the Sands
                case 1012: return Index::MapEra(MAP_BLACK_TEMPLE);    // Ashtongue Deathsworn
                case 1077: return IP_SUNWELL;                         // Shattered Sun Offensive
                case 1156: return Index::MapEra(MAP_ICECROWN_CITADEL); // The Ashen Verdict
                default:   break;
            }
            return ExpansionOf(factionId);
        }

        // The era state an achievement can be earned at: the most closed of its map, its category's expansion, the achievements it is made of, and what its criteria ask for (a boss's instance, a quest's zone, a level or skill past classic's, the arena, a reputation, a mount's or item's sources). One that needs only some of its criteria opens with that many of them. Glory of the Raider is Wrath's; Leading the Cavalry (count mounts) has no era.
        // sources: the source lookup is built, so items and mounts have their eras; without it they say nothing.
        uint8 AchievementEra(uint32 id, std::unordered_map<uint32, uint8>& memo, bool sources, uint32 depth = 0)
        {
            if (auto itr = memo.find(id); itr != memo.end())
                return itr->second;
            AchievementEntry const* ach = sAchievementStore.LookupEntry(id);
            if (!ach || depth > 4 || !GetConfig().progressionEnabled || !GetConfig().eraLocks)
                return 0; // not remembered: asked again nearer the top, it is worked out then
            memo[id] = 0; // a loop in the data ends here
            uint8 era = std::max({ AchievementCategoryEra(ach->categoryId), AchievementListedEra(id), ZoneQuests::EraOf(id), ProfessionGoals::EraOf(id) });
            AchievementEntry const* ref = ach->refAchievement ? sAchievementStore.LookupEntry(ach->refAchievement) : nullptr;
            for (AchievementEntry const* a : { ach, ref })
                // Killed in Quel'Thalas and Putting Out the Light: Silvermoon and the Exodar are on Outland's map and open from the start (WorldEra).
                if (a && a->mapID >= 0 && a->ID != 613 && a->ID != 618)
                    era = std::max(era, Index::MapEra(uint32(a->mapID)));

            auto questEra = [&](uint32 questId) -> uint8
            {
                uint8 e = 0;
                Quest const* q = sObjectMgr->GetQuestTemplate(questId);
                if (q && q->GetZoneOrSort() > 0)
                    if (AreaTableEntry const* area = sAreaTableStore.LookupEntry(uint32(q->GetZoneOrSort())))
                        e = WorldEra(area->mapid, area->zone ? area->zone : area->ID);
                // A quest that names no zone may still belong to an instance. Holiday, profession, and daily quests of the open world say nothing: AchievementListedEra has theirs.
                if (sources && !e)
                    if (uint32 map = Index::QuestMap(questId))
                        e = Index::MapEra(map);
                return e;
            };
            // Nothing when the lookup does not know where it comes from.
            auto sourceEra = [&](std::initializer_list<uint8> kinds, uint32 entry) -> std::optional<uint8>
            {
                if (sources)
                    for (uint8 kind : kinds)
                        if (Entry const* e = Find(kind, entry); e && !e->list.empty())
                            return e->reqState;
                return std::nullopt;
            };
            std::optional<uint8> bossEra; // the earliest boss among the criteria
            auto criterionEra = [&](AchievementCriteriaEntry const* c) -> std::optional<uint8>
            {
                switch (c->requiredType)
                {
                    case CRITERIA_KILL_CREATURE:
                    {
                        Index::Place place;
                        if (!Index::FindBossOf(c->kill_creature.creatureID, place))
                            return uint8(0);
                        bossEra = std::min(bossEra.value_or(place.reqState), place.reqState);
                        return place.reqState;
                    }
                    case CRITERIA_WIN_BG:
                        return Index::MapEra(c->win_bg.bgMapID);
                    case CRITERIA_DEATH_AT_MAP:
                        return Index::MapEra(c->death_at_map.mapID);
                    case CRITERIA_WIN_ARENA:
                    case CRITERIA_PLAY_ARENA:
                    case CRITERIA_WIN_RATED_ARENA:
                    case CRITERIA_HIGHEST_TEAM_RATING:
                    case CRITERIA_HIGHEST_PERSONAL_RATING:
                        return Index::MapEra(MAP_NAGRAND_ARENA);
                    case CRITERIA_REACH_LEVEL:
                        return c->reach_level.level > 70 ? IP_WOTLK : c->reach_level.level > 60 ? IP_TBC : uint8(0);
                    case CRITERIA_REACH_SKILL_LEVEL:
                        return SkillEra(c->reach_skill_level.skillLevel);
                    case CRITERIA_LEARN_SKILL_LEVEL:
                        // apprentice 1 ... master 5 (TBC), grand master 6 (Wrath)
                        return c->learn_skill_level.skillLevel >= 6 ? IP_WOTLK : c->learn_skill_level.skillLevel == 5 ? IP_TBC : uint8(0);
                    case CRITERIA_COMPLETE_ACHIEVEMENT:
                        return AchievementEra(c->complete_achievement.linkedAchievement, memo, sources, depth + 1);
                    case CRITERIA_COMPLETE_QUEST:
                        return questEra(c->complete_quest.questID);
                    case CRITERIA_COMPLETE_QUESTS_IN_ZONE:
                        if (AreaTableEntry const* area = sAreaTableStore.LookupEntry(c->complete_quests_in_zone.zoneID))
                            return WorldEra(area->mapid, area->zone ? area->zone : area->ID);
                        return uint8(0);
                    case CRITERIA_EXPLORE_AREA:
                        if (WorldMapOverlayEntry const* overlay = sWorldMapOverlayStore.LookupEntry(c->explore_area.areaReference))
                            if (AreaTableEntry const* area = sAreaTableStore.LookupEntry(overlay->areatableID[0]))
                                return WorldEra(area->mapid, area->zone ? area->zone : area->ID);
                        return uint8(0);
                    case CRITERIA_GAIN_REPUTATION:
                        return ReputationEra(c->gain_reputation.factionID);
                    case CRITERIA_LEARN_SPELL:
                        return sourceEra({ KIND_MOUNT, KIND_PET, KIND_SPELL }, c->learn_spell.spellID);
                    case CRITERIA_OWN_ITEM:
                        return sourceEra({ KIND_ITEM, KIND_TOY, KIND_CURIOSITY, KIND_FISH }, c->own_item.itemID);
                    case CRITERIA_LOOT_ITEM:
                        return sourceEra({ KIND_ITEM, KIND_TOY, KIND_CURIOSITY, KIND_FISH }, c->loot_item.itemID);
                    case CRITERIA_EQUIP_ITEM:
                        return sourceEra({ KIND_ITEM, KIND_TOY, KIND_CURIOSITY, KIND_FISH }, c->equip_item.itemID);
                    default:
                        return uint8(0);
                }
            };
            if (AchievementCriteriaEntryList const* criteria = sAchievementMgr->GetAchievementCriteriaByAchievement(ach->refAchievement ? ach->refAchievement : id))
            {
                std::vector<uint8> eras;
                for (AchievementCriteriaEntry const* c : *criteria)
                    if (std::optional<uint8> e = criterionEra(c))
                        eras.push_back(*e);
                if (!eras.empty())
                {
                    std::sort(eras.begin(), eras.end());
                    // As AchievementMgr::IsCompletedAchievement: a sum fills from any criterion, a count needs that many, else all.
                    std::size_t const need = ach->flags & ACHIEVEMENT_FLAG_SUMM ? 1 : ach->count ? std::min<std::size_t>(ach->count, eras.size()) : eras.size();
                    // A raid's "kill the boss, or own what it drops" opens with the boss, whatever is known of the drops.
                    era = std::max({ era, eras[need - 1], bossEra.value_or(0) });
                }
            }
            memo[id] = era;
            return era;
        }

        void BuildAchievements()
        {
            std::vector<uint32> items;
            for (auto const& [item, refs] : sData.byItem)
                items.push_back(item);
            std::sort(items.begin(), items.end());
            std::unordered_map<uint32, uint8> memo;
            QueryIn("SELECT CAST(ID AS UNSIGNED), CAST(ItemID AS UNSIGNED) FROM achievement_reward WHERE ItemID IN ({})", items,
                [&](Field* f)
            {
                Source src;
                src.kind = 'A';
                src.id = uint32(f[0].Get<uint64>());
                src.reqState = AchievementEra(src.id, memo, false);
                AddSourceForItem(uint32(f[1].Get<uint64>()), src);
            });
            for (auto const& [item, letters] : sAchievementMail)
                if (sData.byItem.count(item))
                    for (Mailed const& letter : letters)
                        if (sAchievementStore.LookupEntry(letter.id))
                        {
                            Source src;
                            src.kind = 'A';
                            src.id = letter.id;
                            src.reqState = AchievementEra(src.id, memo, false);
                            AddSourceForItem(item, src);
                        }
        }

        // Tofu: a craft that no recipe or trainer teaches, only quests, one of them of level 60 or less.
        bool OldQuestCraft(uint32 spell, bool hasRecipe)
        {
            constexpr int32 OLD_WORLD_LEVEL = 60;
            auto const itr = sQuestsBySpell.find(spell);
            if (hasRecipe || !sQuestTaught.count(spell) || sTrainerRows.count(spell) || itr == sQuestsBySpell.end())
                return false;
            return std::any_of(itr->second.begin(), itr->second.end(), [](uint32 id)
            {
                Quest const* quest = sObjectMgr->GetQuestTemplate(id);
                return quest && quest->GetQuestLevel() > 0 && quest->GetQuestLevel() <= OLD_WORLD_LEVEL;
            });
        }

        void BuildCrafted()
        {
            // Craft spell -> the recipe item that teaches it (its RequiredSpell is the
            // specialisation, such as Gnomish Engineer).
            std::unordered_map<uint32, ItemTemplate const*> recipes;
            for (auto const& [itemId, proto] : *sObjectMgr->GetItemTemplateStore())
            {
                if (proto.Class != ITEM_CLASS_RECIPE)
                    continue;
                for (auto const& s : proto.Spells)
                    if (s.SpellId > 0 && s.SpellTrigger == ITEM_SPELLTRIGGER_LEARN_SPELL_ID)
                        recipes.emplace(uint32(s.SpellId), &proto);
            }

            for (uint32 i = 0; i < sSkillLineAbilityStore.GetNumRows(); ++i)
            {
                SkillLineAbilityEntry const* sla = sSkillLineAbilityStore.LookupEntry(i);
                if (!sla)
                    continue;
                SkillLineEntry const* skill = sSkillLineStore.LookupEntry(sla->SkillLine);
                if (!skill || (skill->categoryId != SKILL_CATEGORY_PROFESSION && skill->categoryId != SKILL_CATEGORY_SECONDARY))
                    continue;
                SpellInfo const* spell = sSpellMgr->GetSpellInfo(sla->Spell);
                if (!spell)
                    continue;
                std::unordered_map<uint32, float> outputs;
                if (auto loot = sSpellLoot.find(sla->Spell); loot != sSpellLoot.end() && spell->IsLootCrafting())
                    outputs = loot->second;
                for (SpellEffectInfo const& eff : spell->Effects)
                    if ((eff.Effect == SPELL_EFFECT_CREATE_ITEM || eff.Effect == SPELL_EFFECT_CREATE_ITEM_2) && eff.ItemType)
                        outputs[eff.ItemType] = 100.0f;
                bool const untaught = Recipes::ListedMissing(sla->Spell);
                for (auto const& [output, chance] : outputs)
                {
                    if (!sData.byItem.count(output))
                        continue;
                    // Tofu: a craft nobody can learn is no source.
                    if (untaught)
                        continue;
                    Source src;
                    src.chance = chance;
                    src.kind = 'C';
                    src.id = sla->Spell;
                    src.a = sla->SkillLine;
                    src.b = std::max(sla->MinSkillLineRank, sla->TrivialSkillLineRankLow);
                    char const* name = skill->name[sWorld->GetDefaultDbcLocale()];
                    src.name = name && *name ? name : skill->name[LOCALE_enUS];
                    // A recipe past 300 skill is Burning Crusade's, past 375 Wrath's. Recipes at
                    // exactly 300 are both eras'; flying mounts made at 300 (the Flying Machine)
                    // still come out as Burning Crusade's, since every flying mount is (Finish).
                    // Tofu: what only a quest of the old world teaches is the old world's, whatever skill it needs.
                    if (GetConfig().progressionEnabled && GetConfig().eraLocks && !OldQuestCraft(sla->Spell, recipes.count(sla->Spell) != 0))
                        src.reqState = SkillEra(src.b);
                    if (auto recipe = recipes.find(sla->Spell); recipe != recipes.end())
                    {
                        src.recipe = recipe->second->ItemId;
                        src.reqSpell = recipe->second->RequiredSpell;
                    }
                    AddSourceForItem(output, src);
                }
            }
        }

        // Trainer sources, before the spots are resolved; FinishTrainers places them after.
        void BuildTrainers(Spots& spots, std::vector<std::pair<Ref, Source>>& found)
        {
            // Trainer id -> its creatures.
            std::unordered_map<uint32, std::vector<uint32>> creatures;
            if (QueryResult result = WorldDatabase.Query("SELECT CAST(CreatureId AS UNSIGNED), CAST(TrainerId AS UNSIGNED) "
                "FROM creature_default_trainer"))
                do
                {
                    Field* f = result->Fetch();
                    creatures[uint32(f[1].Get<uint64>())].push_back(uint32(f[0].Get<uint64>()));
                } while (result->NextRow());

            for (auto const& [spell, refs] : sData.bySpell)
            {
                auto itr = sTrainerRows.find(spell);
                if (itr == sTrainerRows.end())
                    continue;
                // One source per class: the cheapest row, the first trainer that teaches it.
                std::map<uint32, std::pair<TrainerRow, std::vector<uint32>>> byClass;
                for (TrainerRow const& row : itr->second)
                {
                    auto who = creatures.find(row.trainer);
                    if (who == creatures.end())
                        continue;
                    auto [slot, inserted] = byClass.try_emplace(row.cls, row, std::vector<uint32>());
                    if (!inserted && row.cost < slot->second.first.cost)
                        slot->second.first = row;
                    slot->second.second.insert(slot->second.second.end(), who->second.begin(), who->second.end());
                }
                for (auto const& [cls, rowAndTrainers] : byClass)
                {
                    auto const& [row, trainers] = rowAndTrainers;
                    Source src;
                    src.kind = 'T';
                    src.id = row.trainer;
                    src.a = cls;
                    src.b = row.level;
                    src.c = row.cost;
                    src.d = uint32(trainers.size());
                    src.trainers = trainers;
                    for (uint32 t : trainers)
                        spots.WantCreature(t);
                    for (Ref const& ref : refs)
                    {
                        Entry* e = Get(ref);
                        if (cls)
                        {
                            e->flags |= ENTRY_CLASS;
                            e->classMask |= 1u << (cls - 1);
                        }
                        found.emplace_back(ref, src);
                    }
                }
            }
        }

        // The trainer (or guild vendor, or Black Market broker) shown is the one in the most open
        // era (a class trainer in a capital rather than Shattrath); the map flag picks the nearest
        // one that isn't hostile.
        void FinishTrainers(Spots const& spots, std::vector<std::pair<Ref, Source>>& found)
        {
            for (auto& [ref, src] : found)
            {
                uint8 best = 255;
                for (uint32 t : src.trainers)
                {
                    Spot const& spot = spots.Creature(t);
                    if (!spot.placed)
                        continue;
                    uint8 era = SpotEra(spot);
                    if (era < best)
                    {
                        best = era;
                        src.at = t;
                        src.spot = spot;
                    }
                }
                if (!src.at && !src.trainers.empty())
                    src.at = src.trainers.front();
                // A broker or vendor nobody can meet sells nothing.
                if (src.kind != 'T' && !src.spot.placed)
                    continue;
                src.name = CreatureName(src.at);
                // Guild vendors stand in every capital: the one picked is only one of them (the map
                // flag finds the player's own), so no place is named.
                src.where = src.kind == 'U' && src.trainers.size() > 1 ? std::string() : PlaceName(src.spot);
                src.reqState = std::max(src.reqState, SpotEra(src.spot));
                AddSource(ref, src);
            }
        }

        // A source for every catalog entry an item teaches, to be finished once the spots are known.
        void AddFound(uint32 item, Source const& src, std::vector<std::pair<Ref, Source>>& found)
        {
            auto itr = sData.byItem.find(item);
            if (itr == sData.byItem.end())
                return;
            for (Ref const& ref : itr->second)
                found.emplace_back(ref, src);
        }

        // Creatures by script name: the brokers and vendors of the modules below.
        std::vector<uint32> CreaturesWithScript(std::string_view script)
        {
            std::vector<uint32> out;
            if (QueryResult result = WorldDatabase.Query(Acore::StringFormat(
                "SELECT CAST(entry AS UNSIGNED) FROM creature_template WHERE ScriptName = '{}' ORDER BY entry", script)))
                do
                {
                    out.push_back(uint32(result->Fetch()[0].Get<uint64>()));
                } while (result->NextRow());
            return out;
        }

        // mod-boss-coins' coin shop: bought in the launcher with the account's coins, from the
        // offer's progression phase on.
        void BuildCoinShop()
        {
            if (!HasTable(WorldDatabase, "mod_boss_coins_shop"))
                return;
            sData.coinWallet = HasTable(CharacterDatabase, "mod_boss_coins_wallet");
            if (QueryResult result = WorldDatabase.Query("SELECT CAST(id AS UNSIGNED), CAST(item AS UNSIGNED), "
                "CAST(price AS UNSIGNED), CAST(phase AS UNSIGNED) FROM mod_boss_coins_shop WHERE enabled = 1 AND item > 0"))
                do
                {
                    Field* f = result->Fetch();
                    Source src;
                    src.kind = 'S';
                    src.id = uint32(f[0].Get<uint64>());
                    src.a = uint32(f[2].Get<uint64>());
                    src.reqState = uint8(std::min<uint64>(f[3].Get<uint64>(), IP_STATE_MAX));
                    src.sort = -float(src.a);
                    AddSourceForItem(uint32(f[1].Get<uint64>()), src);
                } while (result->NextRow());
        }

        // mod-black-market: its broker puts a few items up for bid each day, picked at random.
        void BuildBlackMarket(Spots& spots, std::vector<std::pair<Ref, Source>>& found)
        {
            if (!HasTable(WorldDatabase, "mod_black_market_template"))
                return;
            sData.blackMarket = HasTable(CharacterDatabase, "mod_black_market_auction");
            std::vector<uint32> brokers = CreaturesWithScript("npc_black_market_broker");
            for (uint32 broker : brokers)
                spots.WantCreature(broker);
            if (QueryResult result = WorldDatabase.Query("SELECT CAST(id AS UNSIGNED), CAST(item AS UNSIGNED), "
                "CAST(min_bid AS UNSIGNED), CAST(ip_state AS UNSIGNED), seller FROM mod_black_market_template "
                "WHERE enabled = 1 AND weight > 0"))
                do
                {
                    Field* f = result->Fetch();
                    Source src;
                    src.kind = 'B';
                    src.id = uint32(f[0].Get<uint64>());
                    // The table's opening bid is in gold.
                    src.a = uint32(std::min<uint64>(f[2].Get<uint64>() * GOLD, MAX_MONEY_AMOUNT));
                    src.reqState = uint8(std::min<uint64>(f[3].Get<uint64>(), IP_STATE_MAX));
                    src.extra = f[4].Get<std::string>();
                    src.trainers = brokers;
                    src.sort = -float(src.a);
                    AddFound(uint32(f[1].Get<uint64>()), src, found);
                } while (result->NextRow());
        }

        // mod-guild-levels' guild vendors in the capitals: a guild level and the character's
        // reputation with the guild, then gold.
        void BuildGuildRewards(Spots& spots, std::vector<std::pair<Ref, Source>>& found)
        {
            if (!HasTable(WorldDatabase, "mod_guild_levels_reward"))
                return;
            // Which side each vendor serves, from its faction (one friendly to both serves both).
            std::array<std::vector<uint32>, 3> byTeam; // 0 every vendor, 1 Alliance, 2 Horde
            for (uint32 vendor : CreaturesWithScript("npc_guild_levels_vendor"))
            {
                CreatureTemplate const* t = sObjectMgr->GetCreatureTemplate(vendor);
                FactionTemplateEntry const* faction = t ? sFactionTemplateStore.LookupEntry(t->faction) : nullptr;
                bool alliance = !faction || (faction->ourMask & FACTION_MASK_ALLIANCE) || !(faction->ourMask & FACTION_MASK_HORDE);
                bool horde = !faction || (faction->ourMask & FACTION_MASK_HORDE) || !(faction->ourMask & FACTION_MASK_ALLIANCE);
                byTeam[0].push_back(vendor);
                if (alliance)
                    byTeam[1].push_back(vendor);
                if (horde)
                    byTeam[2].push_back(vendor);
                spots.WantCreature(vendor);
            }
            if (byTeam[0].empty())
                return;
            if (QueryResult result = WorldDatabase.Query("SELECT CAST(item AS UNSIGNED), CAST(team AS UNSIGNED), "
                "CAST(guild_level AS UNSIGNED), CAST(rep_rank AS UNSIGNED), CAST(price AS UNSIGNED) FROM mod_guild_levels_reward"))
                do
                {
                    Field* f = result->Fetch();
                    Source src;
                    src.kind = 'U';
                    src.id = uint32(f[0].Get<uint64>());
                    src.team = uint8(std::min<uint64>(f[1].Get<uint64>(), 2));
                    src.a = uint32(f[2].Get<uint64>());
                    src.b = uint32(f[3].Get<uint64>());
                    src.c = uint32(f[4].Get<uint64>());
                    src.trainers = byTeam[src.team];
                    src.d = uint32(src.trainers.size());
                    if (src.trainers.empty())
                        continue;
                    AddFound(src.id, src, found);
                } while (result->NextRow());
        }

        // Tofu: whether the seller of mod-ah-bot-plus lists an item: its conf (module confs share the config manager) and the filters of its AuctionHouseBot::PopulateItemCandidatesAndProportions.
        class Seller
        {
        public:
            Seller()
            {
                _on = sConfigMgr->GetOption<bool>("AuctionHouseBot.EnableSeller", false, false);
                if (!_on)
                    return;
                _names = sConfigMgr->GetOption<bool>("AuctionHouseBot.DisabledItemTextFilter", true, false);
                for (char const* key : { "AuctionHouseBot.DisabledInvalidItemIDs", "AuctionHouseBot.DisabledCustomItemIDs" })
                    Read(sConfigMgr->GetOption<std::string>(key, "", false));
                static char const* const QUALITIES[7] = { "Poor", "Normal", "Uncommon", "Rare", "Epic", "Legendary", "Artifact" };
                static std::pair<uint32, char const*> const CLASSES[] = { { ITEM_CLASS_CONSUMABLE, "Consumable" }, { ITEM_CLASS_CONTAINER, "Container" }, { ITEM_CLASS_WEAPON, "Weapon" }, { ITEM_CLASS_GEM, "Gem" }, { ITEM_CLASS_ARMOR, "Armor" },
                    { ITEM_CLASS_REAGENT, "Reagent" }, { ITEM_CLASS_PROJECTILE, "Projectile" }, { ITEM_CLASS_TRADE_GOODS, "TradeGood" }, { ITEM_CLASS_RECIPE, "Recipe" }, { ITEM_CLASS_QUIVER, "Quiver" }, { ITEM_CLASS_QUEST, "Quest" },
                    { ITEM_CLASS_KEY, "Key" }, { ITEM_CLASS_MISC, "Misc" }, { ITEM_CLASS_GLYPH, "Glyph" } };
                for (auto const& [cls, name] : CLASSES)
                    for (uint32 quality = 0; quality < 7; ++quality)
                        if (sConfigMgr->GetOption<uint32>(Acore::StringFormat("AuctionHouseBot.ListProportion.Category{}.Quality{}", name, QUALITIES[quality]), 0, false))
                            _listed.insert(cls * 8 + quality);
            }

            bool Lists(ItemTemplate const& proto) const
            {
                if (!_on || proto.Quality == 0 || proto.Quality > 6 || !_listed.count(proto.Class * 8 + proto.Quality))
                    return false;
                if (proto.Bonding == BIND_WHEN_PICKED_UP || proto.Bonding == BIND_QUEST_ITEM || proto.IsConjuredConsumable() || proto.Class == ITEM_CLASS_MONEY || proto.MinMoneyLoot || proto.Duration)
                    return false;
                if (!proto.SellPrice && !proto.BuyPrice && !(proto.Class == ITEM_CLASS_CONSUMABLE && proto.SubClass == ITEM_SUBCLASS_ITEM_ENHANCEMENT))
                    return false;
                if (std::any_of(_off.begin(), _off.end(), [&](auto const& range) { return proto.ItemId >= range.first && proto.ItemId <= range.second; }))
                    return false;
                if (_names)
                    for (char const* word : { "Test ", "TEST", "Deprecated", "Depricated", " Epic ", "]", "D'Sak", "(", "OLD", "PVP" })
                        if (proto.Name1.find(word) != std::string::npos)
                            return false;
                return true;
            }

        private:
            // "1,5-9,12"
            void Read(std::string const& text)
            {
                for (std::size_t at = 0; at < text.size();)
                {
                    std::size_t const end = std::min(text.find(',', at), text.size());
                    uint32 from = 0, to = 0;
                    bool range = false, digits = false;
                    for (std::size_t i = at; i < end; ++i)
                        if (text[i] == '-')
                            range = true;
                        else if (text[i] >= '0' && text[i] <= '9')
                        {
                            digits = true;
                            uint32& n = range ? to : from;
                            n = n * 10 + uint32(text[i] - '0');
                        }
                    if (digits)
                        _off.emplace_back(from, range ? to : from);
                    at = end + 1;
                }
            }

            bool _on = false;
            bool _names = true;
            std::vector<std::pair<uint32, uint32>> _off;
            std::unordered_set<uint32> _listed; // class * 8 + quality
        };

        void BuildAuctions()
        {
            Seller const seller;
            for (auto const& [item, refs] : sData.byItem)
            {
                ItemTemplate const* proto = sObjectMgr->GetItemTemplate(item);
                if (!proto || !seller.Lists(*proto))
                    continue;
                Source src;
                src.kind = 'H';
                for (Ref const& ref : refs)
                    if (IsCatalogKind(ref.kind) || sBoxes.count(item))
                        AddSource(ref, src);
            }
        }

        void BuildNotes()
        {
            if (QueryResult result = WorldDatabase.Query("SELECT Kind, ID, Note FROM mod_forever_journal_collection_note ORDER BY Kind, ID, Sort"))
                do
                {
                    Field* f = result->Fetch();
                    std::string kindText = f[0].Get<std::string>();
                    uint8 kind = kindText == "P" ? KIND_PET : kindText == "T" ? KIND_TOY : KIND_MOUNT;
                    uint32 const id = f[1].Get<uint32>();
                    Entry* e = Find(kind, id);
                    // Tofu (C15): a toy's note goes with it to the page it is on.
                    if (!e && kind == KIND_TOY)
                        for (uint8 other : { KIND_CURIOSITY, KIND_FISH, KIND_APPEARANCE })
                            if (!e)
                                e = Find(other, id);
                    if (e)
                    {
                        Source src;
                        src.kind = 'N';
                        src.name = f[2].Get<std::string>();
                        e->list.push_back(std::move(src));
                    }
                } while (result->NextRow());
        }

        // mod-companion-auras: companions nothing else gives (obtainable = 0) drop from any creature,
        // 1 in CompanionAuras.WorldDrop.Chance kills (its default 20000, 0 = off). Read when the
        // module is installed (its table is there); module confs share the config manager.
        void BuildCompanionWorldDrops()
        {
            if (!HasTable(WorldDatabase, "mod_companion_auras"))
                return;
            uint32 chance = sConfigMgr->GetOption<uint32>("CompanionAuras.WorldDrop.Chance", 20000, false);
            if (!chance)
                return;
            if (QueryResult result = WorldDatabase.Query("SELECT item_entry FROM mod_companion_auras WHERE obtainable = 0"))
                do
                {
                    Source src;
                    src.kind = 'R';
                    src.a = chance;
                    AddSourceForItem(result->Fetch()[0].Get<uint32>(), src);
                } while (result->NextRow());
        }

        uint32 BitOf(char kind)
        {
            switch (kind)
            {
                case 'V': return SRC_VENDOR;
                case 'D': case 'G': case 'P': case 'K': case 'R': return SRC_DROP;
                case 'Q': return SRC_QUEST;
                case 'A': return SRC_ACHIEVEMENT;
                case 'C': return SRC_CRAFTED;
                case 'T': return SRC_TRAINER;
                case 'I': return SRC_CONTAINER;
                case 'F': return SRC_FISHING;
                case 'N': return SRC_NOTE;
                case 'S': return SRC_SHOP;
                case 'B': return SRC_BLACK_MARKET;
                case 'U': return SRC_GUILD;
                case 'H': return SRC_AUCTION;
                default: return 0;
            }
        }

        // ---- Tofu: where an entry is listed by source (JournalTofuHomes.h) ----------------------

        Homes::Way WayOf(Source const& s, int depth);

        // The theme of a container or maker, by its own sources.
        Homes::Way HomeOfItem(uint32 item, int depth)
        {
            Entry const* e = depth < 4 ? Find(KIND_ITEM, item) : nullptr;
            std::vector<Homes::Way> ways;
            if (e)
                for (Source const& s : e->list)
                    ways.push_back(WayOf(s, depth + 1));
            return Homes::Pick('I', ways);
        }

        Homes::Way WayOf(Source const& s, int depth)
        {
            if (s.holiday)
                return { Homes::EVENT, s.holiday, s.chance };
            auto instance = [&s]() -> uint32
            {
                MapEntry const* map = sMapStore.LookupEntry(s.map ? s.map : s.spot.placed ? s.spot.map : 0);
                if (!map || !map->IsDungeon()) // raids are dungeons too
                    return 0;
                return map->IsRaid() ? Homes::RAIDS : Homes::DUNGEONS;
            };
            switch (s.kind)
            {
                case 'V': case 'Q':
                    return { s.theme, s.sub, 100.0f };
                case 'D':
                    if (uint32 const sub = instance())
                        return { Homes::DROP, sub, s.chance };
                    return { Homes::DROP, s.d ? Homes::RARES : Homes::CREATURES, s.chance };
                case 'G':
                    if (s.school)
                        return { Homes::FISHING, 0, s.chance };
                    if (uint32 const sub = instance())
                        return { Homes::DROP, sub, s.chance };
                    return { Homes::DROP, Homes::CHESTS, s.chance };
                case 'P':
                    return { Homes::DROP, Homes::CHESTS, s.chance };
                case 'K':
                    return { Homes::DROP, Homes::CREATURES, s.chance };
                case 'R':
                    return { Homes::DROP, Homes::WORLD_DROPS, 0.0f };
                case 'F':
                    return { Homes::FISHING, 0, s.chance };
                case 'I':
                {
                    if (IsSoldBox(s.id))
                        return { Homes::CONTAINER, s.id, s.chance };
                    Homes::Way const from = HomeOfItem(s.id, depth);
                    // What a holiday or PvP hands out in a bag is still theirs; so is all that another item makes.
                    if (from.theme == Homes::EVENT || from.theme == Homes::PVP || (s.how && from.theme != Homes::NONE && from.theme != Homes::AUCTION))
                        return { from.theme, from.sub, from.chance * s.chance / 100.0f };
                    return { Homes::CONTAINER, Homes::WORLD_CONTAINERS, s.chance };
                }
                case 'A':
                {
                    AchievementEntry const* achievement = sAchievementStore.LookupEntry(s.id);
                    uint32 const category = achievement ? uint32(achievement->categoryId) : 0;
                    if (uint32 const holiday = Homes::HolidayOfCategory(category))
                        return { Homes::EVENT, holiday, 100.0f };
                    return { Homes::ACHIEVEMENT, category, 100.0f };
                }
                case 'C':
                    return { Homes::CRAFTED, s.a, 100.0f };
                case 'T':
                    return { Homes::QUEST, Homes::CLASS_QUESTS, 100.0f };
                case 'S':
                    return { Homes::SHOP, 0, 100.0f };
                case 'B':
                    return { Homes::BLACK_MARKET, 0, 100.0f };
                case 'U':
                    return { Homes::GUILD, 0, 100.0f };
                case 'H':
                    return { Homes::AUCTION, 0, 100.0f };
                case 'N':
                    return s.theme ? Homes::Way{ s.theme, s.sub, 100.0f } : Homes::Way{ Homes::NOTE, Homes::OTHER_WAYS, 100.0f };
                default:
                    return {};
            }
        }

        // The heading of a home, and the expansion's first stage a reputation stands under.
        std::pair<std::string, uint8> HomeName(uint8 kind, uint32 theme, uint32 sub)
        {
            auto pick = [sub](std::initializer_list<char const*> names) { return sub >= 1 && sub <= names.size() ? std::string(*(names.begin() + (sub - 1))) : std::string("Other"); };
            LocaleConstant const locale = sWorld->GetDefaultDbcLocale();
            auto text = [locale](auto const& names) { char const* name = names[locale]; return std::string(name && *name ? name : names[LOCALE_enUS]); };
            switch (theme)
            {
                case Homes::VENDOR:
                    return { pick({ "City Mounts", "Argent Tournament", "Special Currency", "Other Vendors" }), 0 };
                case Homes::DROP:
                    return { pick({ "Raids", "Dungeons", "Rares", "Other Creatures", "Chests and Pockets", "World Drops" }), 0 };
                case Homes::QUEST:
                    return { pick({ "Single Quests", "Quest Chains", kind == KIND_MOUNT ? "Class Mounts" : "Class Quests" }), 0 };
                case Homes::PVP:
                    return { pick({ "Honor", "Arena", "Battlegrounds", "Wintergrasp", "World PvP" }), 0 };
                case Homes::NOTE:
                    return { pick({ "Challenge Rewards", "Other Ways" }), 0 };
                case Homes::EVENT:
                    return { sub >= 1 && sub <= Homes::HOLIDAY_COUNT ? Homes::HOLIDAYS[sub - 1].name : "Other", 0 };
                case Homes::CONTAINER:
                    if (ItemTemplate const* proto = sub != Homes::WORLD_CONTAINERS ? sObjectMgr->GetItemTemplate(sub) : nullptr)
                        return { proto->Name1, 0 };
                    return { "World Containers", 0 };
                case Homes::REPUTATION:
                    if (FactionEntry const* faction = sFactionStore.LookupEntry(sub))
                        return { text(faction->name), ExpansionOf(sub) };
                    return { "Other", 0 };
                case Homes::CRAFTED:
                    if (SkillLineEntry const* skill = sSkillLineStore.LookupEntry(sub))
                        return { text(skill->name), 0 };
                    return { "Other", 0 };
                default:
                    return { "-", 0 }; // an achievement's category is named by the client; the rest has no subcategories
            }
        }

        // Open ones first, then by kind and chance or price.
        void SortSources(std::vector<Source>& list)
        {
            static std::string const ORDER = "NVUQATCDGPKIFSBRH";
            std::stable_sort(list.begin(), list.end(), [](Source const& a, Source const& b)
            {
                std::size_t ka = ORDER.find(a.kind);
                std::size_t kb = ORDER.find(b.kind);
                if (ka != kb)
                    return ka < kb;
                if ((a.until != 0) != (b.until != 0)) // Tofu: one that closes again comes last
                    return !a.until;
                if (a.reqState != b.reqState)
                    return a.reqState < b.reqState;
                return a.sort > b.sort;
            });
        }

        // What an entry's list says about it: the filters its sources belong to, the stage it opens at, and whether nothing gives it.
        void Summarize(Entry& e)
        {
            // Containers and world drops only open an entry when it has no other source to go by;
            // a container's era is that of its own sources (DateContainers). (Achievements carry theirs: AchievementEra.)
            // Tofu: a world drop that stands for known creatures (b) has theirs.
            auto eraless = [](Source const& s) { return (s.kind == 'N' && !s.reqState) || s.kind == 'I' || (s.kind == 'R' && !s.b) || s.kind == 'H' || s.kind == '+'; };
            bool anyDated = std::any_of(e.list.begin(), e.list.end(), [&](Source const& s) { return !eraless(s); });
            e.sources = 0;
            uint8 era = 255;
            for (Source const& s : e.list)
            {
                e.sources |= BitOf(s.kind);
                if (s.kind == 'V' && !s.extra.empty())
                    e.sources |= SRC_EVENT;
                if (IsCatalogKind(e.kind))
                {
                    if (s.holiday)
                        e.sources |= SRC_EVENT;
                    if (s.faction)
                        e.sources |= SRC_REPUTATION;
                    if ((s.kind == 'V' || s.kind == 'Q') && s.theme == Homes::PVP)
                        e.sources |= SRC_PVP;
                }
                if ((s.kind != 'N' || s.reqState) && (!anyDated || !eraless(s)))
                    era = std::min(era, s.reqState);
            }
            if (!anyDated) // Tofu: the containers there was no room for
                for (Source const& s : e.rest)
                    if (s.kind == 'I')
                        era = std::min(era, s.reqState);
            e.reqState = era == 255 ? 0 : era;
            // There is nowhere to fly before Outland, wherever the mount comes from. (Mounts that
            // scale run on the ground too.)
            if (e.kind == KIND_MOUNT && (e.flags & ENTRY_FLYING) && !(e.flags & ENTRY_SCALING)
                && GetConfig().progressionEnabled && GetConfig().eraLocks)
                e.reqState = std::max(e.reqState, IP_TBC);
            if (e.list.empty())
                e.flags |= ENTRY_UNOBTAINABLE;
        }

        // Sorts an entry's sources, keeps MAX_PER_KIND of each kind, and works out its source bits and era.
        void Finish(Entry& e)
        {
            SortSources(e.list);
            // The same creature or vendor can come twice (two teaching items): keep the first.
            std::set<std::pair<char, uint32>> seen;
            std::erase_if(e.list, [&seen](Source const& s) { return s.kind != 'N' && s.kind != 'R' && !seen.insert({ s.kind, s.id }).second; });
            std::vector<Source> kept;
            std::map<char, uint32> perKind;
            // Tofu: of a kind with more drops than are sent, the likeliest are kept, and the first, which opens the entry earliest.
            std::map<char, std::vector<float>> chances;
            for (Source const& s : e.list)
                if (s.kind == 'D' || s.kind == 'G' || s.kind == 'P' || s.kind == 'K' || s.kind == 'F' || s.kind == 'I')
                    chances[s.kind].push_back(s.chance);
            for (auto& [kind, list] : chances)
                std::sort(list.begin(), list.end(), std::greater<float>());
            for (Source& s : e.list)
            {
                if (auto itr = chances.find(s.kind); perKind[s.kind] && itr != chances.end() && itr->second.size() > MAX_PER_KIND && s.chance < itr->second[MAX_PER_KIND - 1])
                {
                    ++e.more[s.kind];
                    e.stays |= !s.until;
                    e.rest.push_back(std::move(s));
                    continue;
                }
                if (++perKind[s.kind] > MAX_PER_KIND)
                {
                    ++e.more[s.kind];
                    e.stays |= !s.until;
                    e.rest.push_back(std::move(s));
                    continue;
                }
                kept.push_back(std::move(s));
            }
            e.list = std::move(kept);
            std::stable_sort(e.rest.begin(), e.rest.end(), [](Source const& a, Source const& b) { return a.chance > b.chance; });
            std::map<char, std::size_t> drops;
            std::erase_if(e.rest, [&drops](Source const& s) { return ((s.kind == 'D' || s.kind == 'P') && ++drops[s.kind] > MAX_NEAR_DROPS) || (s.kind == 'K' && ++drops[s.kind] > MAX_NEAR_CORPSES); });
            e.rest.shrink_to_fit();

            Summarize(e);
        }

        // Tofu: a container opens when its own first source does, and what only containers give opens with the first of them. In rounds, because a container can be in another, up to four deep (AddBoxes).
        void DateContainers()
        {
            for (int round = 0; round < 6; ++round)
            {
                bool changed = false;
                for (auto& list : sData.entries)
                    for (Entry& e : list)
                    {
                        bool moved = false;
                        for (std::vector<Source>* sources : { &e.list, &e.rest })
                            for (Source& s : *sources)
                                if (s.kind == 'I')
                                    if (Entry const* box = Find(KIND_ITEM, s.id); box && !box->list.empty() && s.reqState != box->reqState)
                                    {
                                        s.reqState = box->reqState;
                                        moved = true;
                                    }
                        if (!moved)
                            continue;
                        SortSources(e.list);
                        Summarize(e);
                        changed = true;
                    }
                if (!changed)
                    break;
            }
        }

        // Tofu: where each thing is listed by source. After every Finish, because a thing's theme can be its container's.
        void PickHomes()
        {
            for (uint8 kind = 0; kind < KIND_COUNT; ++kind)
                if (IsCatalogKind(kind))
                    for (Entry& e : sData.entries[kind])
                    {
                        std::vector<Homes::Way> ways;
                        for (Source const& s : e.list)
                            ways.push_back(WayOf(s, 0));
                        Homes::Way const home = Homes::Pick(KIND_LETTERS[kind], ways);
                        e.theme = home.theme;
                        e.sub = home.sub;
                    }
        }

        // Tofu: what nothing gives stays listed on every page, marked unobtainable (Chris, 2026-12-30), unless ShowUnobtainable is off. Then the page's index is made.
        void DropSourceless(uint8 kind)
        {
            auto& list = sData.entries[kind];
            if (!GetConfig().showUnobtainable && IsCatalogKind(kind))
                std::erase_if(list, [](Entry const& e) { return e.list.empty(); });
            // A mount or pet no item teaches and nothing else gives is an unused version, UNFINISHED_MOUNTS never came out, and a retired one is a copy: whoever has one still sees it (the addon lists what the client has).
            if (kind == KIND_MOUNT || kind == KIND_PET)
                std::erase_if(list, [](Entry const& e)
                {
                    return e.list.empty() && (std::find(UNFINISHED_MOUNTS.begin(), UNFINISHED_MOUNTS.end(), e.id) != UNFINISHED_MOUNTS.end()
                        || std::all_of(e.items.begin(), e.items.end(), [](uint32 item) { return item >= RETIRED_FIRST && item <= RETIRED_LAST; }));
                });
            std::sort(list.begin(), list.end(), [](Entry const& a, Entry const& b) { return a.id < b.id; });
            sData.byId[kind].clear();
            for (std::size_t i = 0; i < list.size(); ++i)
                sData.byId[kind][list[i].id] = i;
        }

        // Tofu: takes out the quests nobody can do, which only Quests knows, and then the containers nothing gives. Returns how many entries lost a source.
        std::size_t DropImpossible()
        {
            auto const never = [](Source const& s)
            {
                if (s.kind == 'Q')
                    return GetConfig().quests && Quests::NobodyCanDo(s.id);
                Entry const* box = s.kind == 'I' ? Find(KIND_ITEM, s.id) : nullptr;
                return box && box->list.empty();
            };
            std::size_t changed = 0;
            for (std::size_t before = SIZE_MAX; before != changed;) // a container can be in another
            {
                before = changed;
                for (auto& list : sData.entries)
                    for (Entry& e : list)
                    {
                        std::size_t const gone = std::erase_if(e.list, never);
                        std::map<char, uint32> hidden;
                        for (Source const& s : e.rest)
                            if (never(s))
                                ++hidden[s.kind];
                        if (!gone && hidden.empty())
                            continue;
                        ++changed;
                        std::erase_if(e.rest, never);
                        for (auto const& [kind, count] : hidden)
                            if ((e.more[kind] -= std::min(count, e.more[kind])) == 0)
                                e.more.erase(kind);
                        // Those left out for want of room move up.
                        for (char kind : { 'Q', 'I' })
                        {
                            auto listed = uint32(std::count_if(e.list.begin(), e.list.end(), [kind](Source const& s) { return s.kind == kind; }));
                            for (auto itr = e.rest.begin(); itr != e.rest.end() && listed < MAX_PER_KIND;)
                                if (itr->kind == kind)
                                {
                                    e.list.push_back(std::move(*itr));
                                    itr = e.rest.erase(itr);
                                    ++listed;
                                    if (--e.more[kind] == 0)
                                        e.more.erase(kind);
                                }
                                else
                                    ++itr;
                        }
                        SortSources(e.list);
                        e.stays = e.stays && !e.more.empty();
                        Summarize(e);
                        sEnds = Fnv(Fnv(Fnv(sEnds, e.id), e.sources), e.reqState);
                    }
            }
            if (changed)
                DateContainers();
            return changed;
        }
    }

    // ---- build ----------------------------------------------------------------------------------

    void Prepare(Loot::LootIds& lootIds)
    {
        sData = Data();
        sTrainerRows.clear();
        sQuestsBySpell.clear();
        sQuestsByItem.clear();
        sQuestTaught.clear();
        sBaseOf.clear();
        for (auto const& [entry, cinfo] : *sObjectMgr->GetCreatureTemplates())
            for (uint32 diff : cinfo.DifficultyEntry)
                if (diff)
                    sBaseOf.emplace(diff, entry);

        sGivenWith.clear();
        sQuestMail.clear();
        sAchievementMail.clear();
        sMadeBy.clear();
        sConjuredBy.clear();
        sSpellLoot.clear();
        sBoxes.clear();
        sRefsOf.clear();

        ReadTrainers();
        ReadQuestRewards();
        ReadMail();
        ReadMakers();
        sBuilt = false;
        std::vector<uint32> providedItems;
        std::vector<uint32> providedSpells;
        for (Sources::Provider const& provider : Providers())
            provider(providedItems, providedSpells);
        BuildCatalog(providedItems, providedSpells);
        ReadCategories();
        std::map<std::string, Links> links;
        AddBoxes(lootIds, links);
        FindLoot(lootIds, links, false);
    }

    void Build()
    {
        uint32 start = getMSTime();
        Spots spots;
        std::vector<std::pair<uint32, Source>> pending;
        std::vector<std::pair<Ref, Source>> trainers;
        Context ctx;
        ctx.Read();
        BuildVendors(spots, ctx, pending);
        BuildDrops(spots, ctx, pending);
        BuildMade(pending);
        BuildStarts(pending);
        BuildTrainers(spots, trainers);
        BuildBlackMarket(spots, trainers);
        BuildGuildRewards(spots, trainers);
        BuildQuests(spots, ctx); // resolves the spots of everything wanted so far
        FinishTrainers(spots, trainers);

        std::map<uint32, uint32> instanceOn; // map -> the dungeon journal's instance on it
        for (auto const& [instance, map] : ctx.instanceMap)
            if (auto const [itr, added] = instanceOn.try_emplace(map, instance); !added)
                itr->second = std::min(itr->second, instance);
        for (auto& [item, src] : pending)
        {
            if (src.kind == 'V' || src.kind == 'D' || src.kind == 'P' || src.kind == 'K' || src.kind == 'G')
            {
                src.spot = src.kind == 'G' ? spots.Object(src.id) : spots.Creature(src.id);
                if (src.kind != 'G' && !src.spot.placed)
                    src.spot = spots.Creature(BaseOf(src.id)); // a heroic version stands where its base does
                // A vendor or creature with no spawn that nothing summons (an unused template)
                // can't be met: it gives nothing.
                if (src.kind != 'G' && !src.spot.placed)
                {
                    auto scripted = std::find_if(SCRIPTED_CREATURES.begin(), SCRIPTED_CREATURES.end(), [&src](auto const& c) { return c.first == BaseOf(src.id); }); // the loot can be its heroic version's
                    if (scripted != SCRIPTED_CREATURES.end())
                    {
                        MapEntry const* map = sMapStore.LookupEntry(scripted->second);
                        src.map = scripted->second;
                        if (src.where.empty())
                            src.where = map && map->Instanceable() ? Index::MapName(scripted->second) : Index::AreaName(4197); // Wintergrasp
                        src.reqState = std::max(src.reqState, WorldEra(scripted->second, 0));
                    }
                    else if (!Index::IsSummonable(src.id))
                        continue;
                    else if (src.where.empty())
                        src.where = "Summoned"; // Tofu: by what, or where, isn't known
                }
                if (src.where.empty())
                    src.where = PlaceName(src.spot);
                // A journal boss's era is its instance's; otherwise the spot's (and the vendor's own).
                // (b is the instance only on D and G rows; on V rows it's the honor price.)
                if ((src.kind != 'D' && src.kind != 'G') || !src.b)
                    src.reqState = std::max(src.reqState, SpotEra(src.spot));
                if (src.kind != 'V')
                    if (auto const itr = instanceOn.find(src.spot.placed ? src.spot.map : src.map); itr != instanceOn.end())
                        src.inside = itr->second;
            }
            AddSourceForItem(item, src);
        }
        BuildAchievements();
        BuildCrafted();
        BuildCoinShop();
        BuildNotes();
        BuildCompanionWorldDrops();
        BuildAuctions();

        uint32 h = 2166136261u;
        std::array<std::size_t, KIND_COUNT> shown = {};
        for (uint8 kind = 0; kind < KIND_COUNT; ++kind)
        {
            auto& list = sData.entries[kind];
            for (Entry& e : list)
                Finish(e);
        }
        DateContainers();
        PickHomes();
        for (MountAbility const& a : sMountAbilities) // Tofu: a renamed one reaches the addons too
        {
            h = Fnv(h, a.id);
            for (char c : a.name + "/" + a.icon)
                h = Fnv(h, uint8(c));
        }
        for (uint8 kind = 0; kind < KIND_COUNT; ++kind)
        {
            auto& list = sData.entries[kind];
            DropSourceless(kind);
            for (Entry const& e : list)
            {
                h = Fnv(Fnv(Fnv(Fnv(Fnv(h, e.id), e.creature), e.flags), e.sources), e.reqState);
                h = Fnv(Fnv(Fnv(h, e.quality), e.classMask), e.items.empty() ? 0 : e.items.front());
                h = Fnv(Fnv(h, e.theme), e.sub);
                h = Fnv(Fnv(Fnv(Fnv(Fnv(h, e.ground), e.flight), e.swim), e.abilities), e.scales);
                for (char c : e.category)
                    h = Fnv(h, uint8(c));
                for (Source const& s : e.list)
                    h = Fnv(Fnv(Fnv(h, uint32(s.kind)), s.id), s.a);
            }
            shown[kind] = list.size();
        }
        sData.byItem.clear();
        sData.bySpell.clear();
        sData.lootItems = {};
        sTrainerRows.clear();
        sQuestsBySpell.clear();
        sQuestsByItem.clear();
        sQuestTaught.clear();
        sGivenWith.clear();
        sQuestMail.clear();
        sAchievementMail.clear();
        sMadeBy.clear();
        sConjuredBy.clear();
        sSpellLoot.clear();
        sRefsOf.clear();
        sData.hash = Fnv(Fnv(h, uint32(GetConfig().showUnobtainable)), CATALOG_FORMAT);

        ReadZones();
        sBuilt = true;

        LOG_INFO("server.loading", ">> mod-forever-journal: {} mounts, {} pets, {} toys, {} consumables, {} of the wardrobe, {} curiosities and {} treasures, and sources of {} items and {} spells for the Tofu tabs, in {} ms",
            shown[KIND_MOUNT], shown[KIND_PET], shown[KIND_TOY], shown[KIND_CONSUMABLE], shown[KIND_APPEARANCE], shown[KIND_CURIOSITY], shown[KIND_FISH], shown[KIND_ITEM], shown[KIND_SPELL], GetMSTimeDiffToNow(start));
    }

    uint32 Hash(uint32 seed)
    {
        return Fnv(seed, sData.hash);
    }

    // Tofu: an entry ends when its last source does. Quests, achievements, and the containers of other things say here when they end; whatever says nothing (crafts, trainers, notes, world drops, the auction house) stays.
    void BuildEnds()
    {
        sEnds = 2166136261u;
        if (std::size_t const changed = DropImpossible())
        {
            PickHomes();
            for (uint8 kind = 0; kind < KIND_COUNT; ++kind)
                DropSourceless(kind);
            LOG_INFO("server.loading", ">> mod-forever-journal: {} things had a quest nobody can do, or a container nothing gives, for a source", changed);
        }
        // Tofu: a quest that names no races can still be one faction's, by who gives it or by the quests before it, which Quests has worked out by now.
        if (GetConfig().quests)
            for (auto& list : sData.entries)
                for (Entry& e : list)
                    for (Source& s : e.list)
                        if (uint32 zone = 0; s.kind == 'Q' && !s.b)
                            if (int8 team = -1; Quests::PlaceOf(s.id, zone, team) && team != -1)
                                s.b = team == TEAM_ALLIANCE ? 1 : 2;
        PlaceGivers();
        if (!GetConfig().progressionEnabled || !GetConfig().eraLocks)
            return;
        for (auto& list : sData.entries)
            for (Entry& e : list)
                for (Source& s : e.list)
                    if (s.kind == 'Q' && GetConfig().quests)
                        s.until = Quests::EndOf(s.id);
                    else if (s.kind == 'A')
                        s.until = Criteria::GoneAt(s.id);
        auto const work = [](Entry& e)
        {
            uint8 last = 0;
            for (Source& s : e.list)
            {
                if (s.kind == 'I' && !s.until)
                    if (Entry const* box = Find(KIND_ITEM, s.id))
                        s.until = box->until;
                if (!s.until)
                    return false;
                last = std::max(last, s.until);
            }
            bool const changed = e.until != last;
            e.until = last;
            return changed;
        };
        // A container's end is known before that of what is in it, up to four deep (AddBoxes).
        for (int round = 0; round < 6; ++round)
        {
            bool changed = false;
            for (auto& list : sData.entries)
                for (Entry& e : list)
                    if (!e.stays && !e.list.empty())
                        changed |= work(e);
            if (!changed)
                break;
        }
        std::size_t ending = 0;
        for (uint8 kind = 0; kind < KIND_COUNT; ++kind)
            for (Entry& e : sData.entries[kind])
                if (e.until)
                {
                    // The last source to go is an achievement that can still be finished after that stage.
                    if (IsCatalogKind(kind) && std::any_of(e.list.begin(), e.list.end(), [&e](Source const& s) { return s.kind == 'A' && s.until == e.until && Criteria::OnlyPartEnds(s.id); }))
                        e.flags |= ENTRY_PART_ENDS;
                    sEnds = Fnv(Fnv(Fnv(Fnv(sEnds, kind), e.id), e.until), e.flags & ENTRY_PART_ENDS);
                    ending += IsCatalogKind(kind) ? 1 : 0;
                }
        LOG_INFO("server.loading", ">> mod-forever-journal: {} things of the Collections pages leave at a progression stage", ending);
    }

    uint32 EndsHash()
    {
        return sEnds;
    }

    // Tofu (JournalTofuCounts.h).
    std::vector<uint32> CatalogIds(char letter)
    {
        std::vector<uint32> ids;
        for (uint8 kind = 0; kind < KIND_COUNT; ++kind)
            if (KIND_LETTERS[kind] == letter && IsCatalogKind(kind))
                for (Entry const& e : sData.entries[kind])
                    ids.push_back(e.id);
        return ids;
    }

    std::vector<std::pair<uint32, uint32>> TemporaryMounts()
    {
        std::vector<std::pair<uint32, uint32>> out;
        for (auto const& [itemId, spellId] : TEMPORARY_MOUNTS)
            if (Entry const* e = Find(KIND_MOUNT, spellId); e && (e->flags & ENTRY_TEMPORARY))
                out.emplace_back(itemId, spellId);
        return out;
    }

    uint8 ZoneEra(uint32 map, uint32 zone)
    {
        return WorldEra(map, zone);
    }

    // ---- requests -------------------------------------------------------------------------------

    namespace
    {
        bool ParseKind(std::string_view text, uint8& kind, uint8 kinds = KIND_COUNT)
        {
            for (uint8 k = 0; k < kinds; ++k)
                if (text.size() == 1 && text[0] == KIND_LETTERS[k])
                {
                    kind = k;
                    return true;
                }
            return false;
        }

        Entry const* FindEntry(std::vector<std::string_view> const& args, std::size_t at, uint8& kind)
        {
            uint32 id = 0;
            if (args.size() <= at + 1 || !ParseKind(args[at], kind) || !ParseUInt(args[at + 1], id))
                return nullptr;
            return Find(kind, id);
        }

        uint32 Ppm(Source const& s) { return uint32(std::lround(std::clamp(s.chance, 0.0f, 100.0f) * 10000.0f)); }

        std::string HolidayText(Source const& s) { return s.holiday ? Escape(Homes::HOLIDAYS[s.holiday - 1].name, 30) : "-"; }

        std::string FactionText(Source const& s)
        {
            FactionEntry const* faction = s.faction ? sFactionStore.LookupEntry(s.faction) : nullptr;
            char const* name = faction ? faction->name[sWorld->GetDefaultDbcLocale()] : nullptr;
            return faction ? Escape(name && *name ? name : faction->name[LOCALE_enUS], 30) : "-";
        }

        // The races and classes a quest is for; 0 when it is its whole faction's, or everyone's.
        std::pair<uint32, uint32> LimitsOf(uint32 questId)
        {
            Quest const* q = sObjectMgr->GetQuestTemplate(questId);
            if (!q)
                return {};
            uint32 races = q->GetAllowableRaces() & (RACEMASK_ALLIANCE | RACEMASK_HORDE);
            uint32 classes = q->GetRequiredClasses() & CLASSMASK_ALL;
            if (races == RACEMASK_ALLIANCE || races == RACEMASK_HORDE || races == (RACEMASK_ALLIANCE | RACEMASK_HORDE))
                races = 0;
            if (classes == CLASSMASK_ALL)
                classes = 0;
            return { races, classes };
        }

        std::string Row(Source const& s, std::size_t i)
        {
            uint32 placed = s.spot.placed ? 1 : 0;
            switch (s.kind)
            {
                case 'V':
                    return Acore::StringFormat("V,{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{}", i, s.id, s.a, s.b, s.c, s.items.empty() ? "-" : s.items,
                        s.reqState, placed, Escape(s.name, 40), Escape(s.where, 40), Escape(s.extra, 30),
                        FactionText(s), uint32(s.rank), uint32(s.honorRank), s.rating, uint32(s.until), uint32(s.team));
                case 'D':
                    return Acore::StringFormat("D,{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{}", i, s.id, s.a, s.b, s.c, s.reqState, placed, s.d,
                        Escape(s.name, 40), Escape(s.where, 40), s.variant, Escape(s.extra, 40), BaseOf(s.id),
                        Ppm(s), uint32(s.only), uint32(s.until), HolidayText(s), s.inside);
                case 'G':
                    return Acore::StringFormat("G,{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{}", i, s.id, s.a, s.b, s.c, s.reqState, placed,
                        Escape(s.name, 40), Escape(s.where, 40), s.variant, Escape(s.extra, 40),
                        Ppm(s), uint32(s.only), uint32(s.until), HolidayText(s), s.school ? 1 : uint32(s.gather), s.inside);
                case 'P':
                    return Acore::StringFormat("P,{},{},{},{},{},{},{},{},{},{},{},{}", i, s.id, s.a, s.reqState, placed, Escape(s.name, 40),
                        Escape(s.where, 40), BaseOf(s.id),
                        Ppm(s), uint32(s.until), HolidayText(s), s.inside);
                case 'K':
                    return Acore::StringFormat("K,{},{},{},{},{},{},{},{},{},{},{},{},{}", i, s.id, s.a, s.reqState, placed, Escape(s.name, 40),
                        Escape(s.where, 40), BaseOf(s.id), Ppm(s), uint32(s.until), HolidayText(s), s.skill, s.inside);
                case 'F':
                    return Acore::StringFormat("F,{},{},{},{},{},{},{}", i, s.id, s.a, s.reqState, Escape(s.name, 40),
                        Ppm(s), HolidayText(s));
                case 'I':
                {
                    ItemTemplate const* box = sObjectMgr->GetItemTemplate(s.id);
                    Entry const* from = Find(KIND_ITEM, s.id);
                    return Acore::StringFormat("I,{},{},{},{},{},{},{},{}", i, s.id, s.a,
                        Ppm(s), uint32(s.how), HolidayText(s), box ? Escape(box->Name1, 48) : "-", !from ? 2 : from->list.empty() ? 0 : 1);
                }
                case 'R':
                    return Acore::StringFormat("R,{},{},{},{},{},{}", i, s.a, s.b, s.c, s.d, uint32(s.how)); // Tofu: b creatures of the levels c to d, how 1: nothing else drops it
                case 'Q':
                {
                    auto const [races, classes] = LimitsOf(s.id);
                    return Acore::StringFormat("Q,{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{}", i, s.id, s.a, s.reqState, placed, s.b,
                        Escape(s.name, 48), Escape(s.extra, 30), Escape(s.where, 30),
                        uint32(s.how), Ppm(s), FactionText(s), uint32(s.rank), uint32(s.until), HolidayText(s), uint32(s.repeats), races, classes);
                }
                case 'A':
                    return Acore::StringFormat("A,{},{}", i, s.id);
                case 'C':
                    return Acore::StringFormat("C,{},{},{},{},{},{},{},{}", i, s.id, s.a, s.b, Escape(s.name, 30), s.recipe,
                        s.reqSpell, s.reqState);
                case 'T':
                    return Acore::StringFormat("T,{},{},{},{},{},{},{},{},{}", i, s.a, s.b, s.c, s.reqState, placed, s.d,
                        Escape(s.name, 40), Escape(s.where, 40));
                case 'S':
                    return Acore::StringFormat("S,{},{},{},{}", i, s.id, s.a, s.reqState);
                case 'B':
                    return Acore::StringFormat("B,{},{},{},{},{},{},{},{}", i, s.id, s.a, s.reqState, placed,
                        Escape(s.name, 40), Escape(s.where, 40), Escape(s.extra, 40));
                case 'U':
                    return Acore::StringFormat("U,{},{},{},{},{},{},{},{},{},{}", i, s.a, s.b, s.c, s.team, s.reqState, placed,
                        s.d, Escape(s.name, 40), Escape(s.where, 40));
                case 'H':
                    return Acore::StringFormat("H,{}", i);
                case 'N':
                default:
                    return Acore::StringFormat("N,{},{}", i, Shared::Fit(s.name, 200));
            }
        }
    }

    namespace
    {
        // An entry's WD rows (W and JournalSources.h's Sources::Rows).
        std::vector<std::string> EntryRows(Entry const& e)
        {
            std::vector<std::string> rows;
            for (std::size_t i = 0; i < e.list.size(); ++i)
                rows.push_back(Row(e.list[i], i));
            std::size_t i = e.list.size();
            for (auto const& [letter, more] : e.more)
                rows.push_back(Acore::StringFormat("+,{},{},{}", i++, letter, more));
            return rows;
        }
    }

    void HandleCatalog(Player* player, std::string const& req, std::vector<std::string_view> const& args)
    {
        uint8 kind = 0;
        if (args.size() < 3 || !ParseKind(args[2], kind) || !IsCatalogKind(kind))
        {
            SendError(player, req, "bad");
            return;
        }
        bool const homes = args.size() > 3 && args[3] == "2";
        std::vector<std::string> rows;
        rows.reserve(sData.entries[kind].size() + 64);
        if (homes)
        {
            // The headings: themes by number, their fixed subcategories in order, boxes with Landro's first and the world's last, the rest by name.
            struct Heading { uint32 theme; uint32 place; std::string name; uint32 sub; uint8 group; };
            std::set<std::pair<uint32, uint32>> used;
            for (Entry const& e : sData.entries[kind])
                if (e.theme)
                    used.emplace(e.theme, e.sub);
            std::vector<Heading> headings;
            for (auto const& [theme, sub] : used)
            {
                auto [name, group] = HomeName(kind, theme, sub);
                uint32 place = 0;
                if (theme == Homes::VENDOR || theme == Homes::DROP || theme == Homes::QUEST || theme == Homes::PVP || theme == Homes::NOTE)
                    place = sub;
                else if (theme == Homes::CONTAINER)
                    place = IsLandroBox(sub) ? 0 : sub == Homes::WORLD_CONTAINERS ? 2 : 1;
                headings.push_back({ theme, place, std::move(name), sub, group });
            }
            std::sort(headings.begin(), headings.end(), [](Heading const& a, Heading const& b) { return std::tie(a.theme, a.group, a.place, a.name, a.sub) < std::tie(b.theme, b.group, b.place, b.name, b.sub); });
            for (Heading const& h : headings)
                rows.push_back(Acore::StringFormat("N,{}-{},{},{}", h.theme, h.sub, uint32(h.group), h.name == "-" ? "-" : Escape(h.name, 40)));
            // The other items that teach the same mount or pet, such as the other side's: N, item-<item>, <entry>. An older addon skips them.
            if (kind == KIND_MOUNT || kind == KIND_PET)
                for (Entry const& e : sData.entries[kind])
                    for (std::size_t i = 1; i < e.items.size(); ++i)
                        rows.push_back(Acore::StringFormat("N,item-{},{}", e.items[i], e.id));
            if (kind == KIND_MOUNT)
                for (MountAbility const& a : sMountAbilities)
                    rows.push_back(Acore::StringFormat("N,ability-{},{},{}", a.id, Escape(a.icon, 60), Escape(a.name, 40)));
        }
        for (Entry const& e : sData.entries[kind])
        {
            rows.push_back(Acore::StringFormat("{},{},{},{},{},{},{},{},{}", e.id, e.creature, e.items.empty() ? 0 : e.items.front(),
                e.quality, e.flags, e.classMask, homes ? e.sources : e.sources & uint32(SRC_SHARED), e.reqState, e.category.empty() ? "-" : e.category));
            if (homes)
                rows.back() += Acore::StringFormat(",{}-{},{}", e.theme, e.sub, uint32(e.until));
            if (homes && kind == KIND_MOUNT)
                rows.back() += Acore::StringFormat(",{}-{}-{}-{}-{}", e.ground, e.flight, e.swim, e.abilities, e.scales);
        }
        std::string const letter(1, KIND_LETTERS[kind]);
        Send(player, "CR:" + req + ":" + letter + ":" + std::to_string(sData.entries[kind].size()));
        SendRows(player, "CD:" + req, rows);
        Send(player, "CE:" + req);
    }

    void HandleSources(Player* player, std::string const& req, std::vector<std::string_view> const& args)
    {
        uint8 kind = 0;
        Entry const* e = FindEntry(args, 2, kind);
        if (!e)
        {
            SendError(player, req, "none");
            return;
        }
        std::vector<std::string> rows = EntryRows(*e);
        Send(player, "WR:" + req + ":" + std::string(1, KIND_LETTERS[kind]) + ":" + std::to_string(e->id) + ":" + std::to_string(rows.size()));
        SendRows(player, "WD:" + req, rows);
        Send(player, "WE:" + req);
    }

    // ---- Tofu: toys and consumables used (T2) ------------------------------------------------

    namespace
    {
        // Tofu (C15): the kinds the O command sends as held, used before, or on another character.
        constexpr std::array<uint8, 3> HELD_KINDS = { KIND_TOY, KIND_CURIOSITY, KIND_FISH };

        // Items each character used this run, so an answer shows a use before its row is written.
        // OnPlayerSpellCast runs on the map threads.
        std::mutex sUsedLock;
        std::unordered_map<uint32, std::unordered_set<uint32>> sUsedRun;

        std::vector<uint32> UsedThisRun(uint32 guid)
        {
            std::lock_guard<std::mutex> guard(sUsedLock);
            auto itr = sUsedRun.find(guid);
            return itr == sUsedRun.end() ? std::vector<uint32>() : std::vector<uint32>(itr->second.begin(), itr->second.end());
        }
    }

    // What is used from its page (a toy, a consumable, a curiosity, a fishing prize), and the temporary mounts: used ones are recorded.
    bool TofuTracksUse(uint32 item)
    {
        return sBuilt && (Find(KIND_TOY, item) || Find(KIND_CONSUMABLE, item) || Find(KIND_CURIOSITY, item) || Find(KIND_FISH, item)
            || std::any_of(TEMPORARY_MOUNTS.begin(), TEMPORARY_MOUNTS.end(), [item](auto const& m) { return m.first == item; }));
    }

    // Tofu: an item of the Toys page. Statistics asks.
    bool TofuIsToy(uint32 item)
    {
        return sBuilt && Find(KIND_TOY, item);
    }

    // Tofu (C8): an item that has a trophy slot (TROPHY_KINDS, less the keys, and the consumables, which are collected once one is in the slot and one was used). JournalTofuCollectTrophy.cpp asks; false until the catalog is built.
    bool TofuIsTrophyItem(uint32 item)
    {
        if (!sBuilt)
            return false;
        for (uint8 kind : TROPHY_KINDS)
            if (Entry const* e = Find(kind, item))
                return !(e->flags & ENTRY_HAD);
        return Find(KIND_CONSUMABLE, item) != nullptr;
    }

    // Tofu: the letter of the item page a thing was on before it left them all, 0 for one that is on a page or never was.
    char TofuRemovedFrom(uint32 item)
    {
        auto const itr = sData.removed.find(item);
        return itr == sData.removed.end() ? 0 : itr->second;
    }

    // Tofu: whether the catalog is built and the list of every item page was there, so that what it lacks is on none.
    bool TofuPagesRead()
    {
        return sBuilt && sData.pagesRead;
    }

    // Tofu: a key or a fishing book, collected once a character of the account has had one; it is recorded with the used ones.
    bool TofuTracksHaving(uint32 item)
    {
        if (!sBuilt)
            return false;
        for (uint8 kind : HELD_KINDS)
            if (Entry const* e = Find(kind, item))
                return (e->flags & ENTRY_HAD) != 0;
        return false;
    }

    // True the first time this run the character uses the item.
    bool TofuMarkUsed(uint32 guid, uint32 item)
    {
        std::lock_guard<std::mutex> guard(sUsedLock);
        return sUsedRun[guid].insert(item).second;
    }

    void TofuForgetCharacter(uint32 guid)
    {
        std::lock_guard<std::mutex> guard(sUsedLock);
        sUsedRun.erase(guid);
    }

    // Tofu: toys are the account's and count once used, consumables count once eaten or drunk
    // (JournalCollections.cpp, end of file). The rows are "<item>,<state>[,<character>]":
    //   1  in this character's bags (or worn): it can be used
    //   0  only in this character's bank: collected, but it can't be used from there
    //   2  in the bags or bank of another of the account's characters (named)
    //   3  used before by one of the account's characters, held by none now (a used-up toy)
    //   4  a consumable this character has used
    //   5  a key one of the account's characters has had
    // Curiosities and treasures are sent like toys.
    // 0 and 1 are upstream's; an old addon reads 2 and 3 as collected, and lists no consumables.
    void HandleOwnedToys(Player* player, std::string const& req)
    {
        std::map<uint32, std::string> rows;
        for (uint8 kind : HELD_KINDS)
            for (Entry const& e : sData.entries[kind])
                if ((e.flags & ENTRY_HAD) && player->HasItemCount(e.id, 1, true))
                {
                    // One from before the Journal kept count: from now on it stays collected when it is gone.
                    if (Account::Tracked(player) && TofuMarkUsed(player->GetGUID().GetCounter(), e.id))
                        CharacterDatabase.Execute("INSERT IGNORE INTO mod_forever_journal_tofu_collections_used (guid, item, first_used) VALUES ({}, {}, UNIX_TIMESTAMP())", player->GetGUID().GetCounter(), e.id);
                    rows[e.id] = Acore::StringFormat("{},5", e.id);
                }
                else if (!(e.flags & ENTRY_HAD) && player->HasItemCount(e.id, 1, true))
                    rows[e.id] = Acore::StringFormat("{},{}", e.id, player->HasItemCount(e.id, 1, false) ? 1 : 0);
        auto send = [](Player* player, std::string const& req, std::map<uint32, std::string> const& rows)
        {
            std::vector<std::string> list;
            list.reserve(rows.size());
            for (auto const& [item, row] : rows)
                list.push_back(row);
            Send(player, "OR:" + req + ":" + std::to_string(list.size()));
            SendRows(player, "OD:" + req, list);
            Send(player, "OE:" + req);
        };
        if (sData.entries[KIND_TOY].empty() && sData.entries[KIND_CONSUMABLE].empty() && sData.entries[KIND_CURIOSITY].empty() && sData.entries[KIND_FISH].empty())
        {
            send(player, req, rows);
            return;
        }

        // One round trip: the toys the account's other characters hold, and everything the
        // account's characters have used. Items used this run are added from memory, so a use
        // shows before its row is written.
        static std::string const toyList = []
        {
            std::vector<uint32> ids;
            for (uint8 kind : HELD_KINDS)
                for (Entry const& e : sData.entries[kind])
                    ids.push_back(e.id);
            return ids.empty() ? std::string("0") : IdList(ids, 0, ids.size());
        }();
        WorldSession* session = player->GetSession();
        ObjectGuid const guid = player->GetGUID();
        uint32 const account = session->GetAccountId();
        uint32 const me = guid.GetCounter();
        std::string query = Acore::StringFormat(
            "SELECT CAST(0 AS UNSIGNED), CAST(c.guid AS UNSIGNED), c.name, CAST(ii.itemEntry AS UNSIGNED) FROM characters c "
            "JOIN character_inventory ci ON ci.guid = c.guid JOIN item_instance ii ON ii.guid = ci.item "
            "WHERE c.account = {} AND c.guid <> {} AND ii.itemEntry IN ({}) "
            "UNION ALL SELECT CAST(1 AS UNSIGNED), CAST(u.guid AS UNSIGNED), c.name, CAST(u.item AS UNSIGNED) "
            "FROM mod_forever_journal_tofu_collections_used u JOIN characters c ON c.guid = u.guid WHERE c.account = {}",
            account, me, toyList, account);
        session->GetQueryProcessor().AddCallback(CharacterDatabase.AsyncQuery(query)
            .WithCallback([session, guid, req, rows, send, me](QueryResult result) mutable
            {
                Player* player = session->GetPlayer();
                if (!player || player->GetGUID() != guid)
                    return;
                std::map<uint32, std::pair<uint32, std::string>> elsewhere; // toy -> (guid, name)
                std::set<uint32> usedToys;
                std::set<uint32> consumed;
                std::set<uint32> usedUp;
                auto noteUse = [&](uint32 item, bool mine)
                {
                    for (uint8 kind : HELD_KINDS)
                        if (Entry const* e = Find(kind, item))
                        {
                            (e->flags & ENTRY_HAD ? usedUp : usedToys).insert(item);
                            return;
                        }
                    if (mine && Find(KIND_CONSUMABLE, item))
                        consumed.insert(item);
                };
                if (result)
                    do
                    {
                        Field* f = result->Fetch();
                        uint32 kind = uint32(f[0].Get<uint64>());
                        uint32 owner = uint32(f[1].Get<uint64>());
                        std::string name = f[2].Get<std::string>();
                        uint32 item = uint32(f[3].Get<uint64>());
                        if (kind == 0)
                            elsewhere.try_emplace(item, owner, name);
                        else
                            noteUse(item, owner == me);
                    } while (result->NextRow());
                for (uint32 item : UsedThisRun(me))
                    noteUse(item, true);
                for (auto const& [item, who] : elsewhere)
                    if (TofuTracksHaving(item))
                        usedUp.insert(item);
                    else if (!rows.count(item))
                        rows[item] = Acore::StringFormat("{},2,{}", item, Escape(who.second, 24));
                for (uint32 item : usedToys)
                    if (!rows.count(item))
                        rows[item] = Acore::StringFormat("{},3", item);
                for (uint32 item : consumed)
                    rows[item] = Acore::StringFormat("{},4", item);
                for (uint32 item : usedUp)
                    rows[item] = Acore::StringFormat("{},5", item);
                send(player, req, rows);
            }));
    }

    namespace
    {
        // Tofu: a source by the index of its row: the list's, then the rest's.
        Source const* SourceAt(Entry const& e, std::size_t index)
        {
            if (index < e.list.size())
                return &e.list[index];
            index -= e.list.size();
            return index < e.rest.size() ? &e.rest[index] : nullptr;
        }
    }

    void HandleMapPin(Player* player, std::string const& req, std::vector<std::string_view> const& args)
    {
        uint8 kind = 0;
        uint32 index = 0;
        Entry const* e = FindEntry(args, 3, kind);
        if (!e || args.size() < 6 || !ParseUInt(args[5], index) || !SourceAt(*e, index))
        {
            SendError(player, req, "none");
            return;
        }
        Source const& s = *SourceAt(*e, index);
        if (!s.spot.placed)
        {
            SendError(player, req, "none");
            return;
        }

        // The nearest spawn on the player's map of whoever the source names (any of a class's
        // trainers), leaving out creatures hostile to the player; else the spot the row shows.
        std::vector<uint32> creatures;
        std::vector<uint32> objects;
        switch (s.kind)
        {
            case 'V': case 'D': case 'P': case 'K': creatures = { s.id, BaseOf(s.id) }; break;
            case 'G': objects = { s.id }; break;
            case 'T': case 'U': case 'B': creatures = s.trainers; break;
            case 'Q':
                if (s.at)
                    (s.atObject ? objects : creatures).push_back(s.at);
                break;
            default: break;
        }
        FactionTemplateEntry const* mine = player->GetFactionTemplateEntry();
        Spot spot = s.spot;
        std::string name = s.kind == 'Q' && !s.extra.empty() ? s.extra : s.name;
        float best = -1.0f;
        auto consider = [&](std::vector<Spawn> const& spawns, std::string const& who)
        {
            for (Spawn const& sp : spawns)
            {
                if (sp.map != player->GetMapId())
                    continue;
                float dist = player->GetExactDist2d(sp.x, sp.y);
                if (best >= 0.0f && dist >= best)
                    continue;
                best = dist;
                spot = { true, sp.map, sp.x, sp.y, sp.z, 0 };
                name = who;
            }
        };
        for (uint32 c : creatures)
        {
            CreatureTemplate const* t = sObjectMgr->GetCreatureTemplate(c);
            if (!t)
                continue;
            // The other faction's vendors, trainers and quest givers are no use; drops and
            // pockets come from creatures you fight anyway.
            FactionTemplateEntry const* theirs = sFactionTemplateStore.LookupEntry(t->faction);
            if ((s.kind == 'V' || s.kind == 'T' || s.kind == 'Q' || s.kind == 'U' || s.kind == 'B') && mine && theirs
                && theirs->IsHostileTo(*mine))
                continue;
            if (auto itr = sData.creatureSpawns.find(c); itr != sData.creatureSpawns.end())
                consider(itr->second, s.kind == 'Q' && !s.extra.empty() ? s.extra : t->Name);
        }
        for (uint32 o : objects)
            if (auto itr = sData.objectSpawns.find(o); itr != sData.objectSpawns.end())
                consider(itr->second, name);
        if (best >= 0.0f)
            spot.zone = Shared::ZoneAt(spot.map, spot.x, spot.y, spot.z);

        Index::SendPoi(player, spot.map, spot.x, spot.y, name);
        Send(player, "M:" + req + ":ok:" + Escape(Index::WhereText(player, spot.map, spot.x, spot.y, spot.zone), 120));
    }

    // ---- Tofu: every source and where it stands (NEAR) --------------------------------------------

    namespace
    {
        // Calls fn(spawn) for each place of whoever a source names.
        template <typename Fn>
        void ForEachSpawn(Source const& s, Fn const& fn)
        {
            auto const all = [&fn](std::unordered_map<uint32, std::vector<Spawn>> const& from, uint32 entry)
            {
                if (auto const itr = from.find(entry); itr != from.end())
                    for (Spawn const& sp : itr->second)
                        fn(sp);
            };
            switch (s.kind)
            {
                case 'V': case 'D': case 'P': case 'K':
                    all(sData.creatureSpawns, s.id);
                    if (uint32 const base = BaseOf(s.id); base != s.id)
                        all(sData.creatureSpawns, base);
                    break;
                case 'G': all(sData.objectSpawns, s.id); break;
                case 'T': case 'U': case 'B':
                    for (uint32 creature : s.trainers)
                        all(sData.creatureSpawns, creature);
                    break;
                case 'Q':
                    if (s.at)
                        all(s.atObject ? sData.objectSpawns : sData.creatureSpawns, s.at);
                    break;
                default: break;
            }
        }

        // Whether nobody of a source deals with the player: vendors, trainers, and quest givers of the other side.
        bool IsHostile(Source const& s, Player* player)
        {
            std::vector<uint32> creatures;
            if (s.kind == 'V')
                creatures = { s.id };
            else if (s.kind == 'T' || s.kind == 'U' || s.kind == 'B')
                creatures = s.trainers;
            else if (s.kind == 'Q' && s.at && !s.atObject)
                creatures = { s.at };
            FactionTemplateEntry const* mine = player->GetFactionTemplateEntry();
            return mine && !creatures.empty() && std::all_of(creatures.begin(), creatures.end(), [mine](uint32 entry)
            {
                CreatureTemplate const* t = sObjectMgr->GetCreatureTemplate(entry);
                FactionTemplateEntry const* theirs = t ? sFactionTemplateStore.LookupEntry(t->faction) : nullptr;
                return theirs && theirs->IsHostileTo(*mine);
            });
        }

        // The zone of every place a source names. The map files tell areas in squares of a 16th of a grid, so each square is asked once, by its height too: Dalaran and the Undercity share theirs with the land under and over them.
        void ReadZones()
        {
            constexpr float SQUARE = SIZE_OF_GRIDS / 16.0f;
            constexpr float FLOOR = 20.0f;
            uint32 const start = getMSTime();
            std::map<std::tuple<uint32, int32, int32, int32>, uint32> known;
            std::size_t places = 0;
            auto const read = [&](Spawn const& spawn)
            {
                Spawn& sp = const_cast<Spawn&>(spawn); // ours: sData's
                if (sp.zone || !Shared::IsOpenMap(sp.map))
                    return;
                ++places;
                auto const [itr, added] = known.try_emplace({ sp.map, int32(std::floor(sp.x / SQUARE)), int32(std::floor(sp.y / SQUARE)), int32(std::floor(sp.z / FLOOR)) }, 0);
                if (added)
                    itr->second = Shared::TopZone(Shared::ZoneAt(sp.map, sp.x, sp.y, sp.z));
                sp.zone = itr->second;
            };
            for (auto const& entries : sData.entries)
                for (Entry const& e : entries)
                    for (auto const* list : { &e.list, &e.rest })
                        for (Source const& s : *list)
                            ForEachSpawn(s, read);
            LOG_INFO("server.loading", ">> mod-forever-journal: {} places of sources put in their zones in {} ms", places, GetMSTimeDiffToNow(start));
        }

        // Whether a zone is the land of the side a quest is not for.
        bool IsEnemyLand(Source const& s, uint32 zone)
        {
            constexpr uint32 TEAM_A = 2, TEAM_H = 4; // AreaTableEntry::team
            AreaTableEntry const* area = s.kind == 'Q' && s.b ? sAreaTableStore.LookupEntry(zone) : nullptr;
            return area && area->team == (s.b == 1 ? TEAM_H : TEAM_A);
        }

        // Who gives one side's quest can stand in both sides' cities (Testing Equipment, in Ironforge and the Undercity): the source is the one on its own side's land.
        void PlaceGivers()
        {
            auto const place = [](Source& s)
            {
                if (s.kind != 'Q' || !s.b || !s.at || !s.spot.placed)
                    return;
                Spawn const* own = nullptr;
                bool wrong = false;
                ForEachSpawn(s, [&](Spawn const& sp)
                {
                    if (!sp.zone)
                        return;
                    if (!IsEnemyLand(s, sp.zone))
                        own = own ? own : &sp;
                    else if (sp.map == s.spot.map && std::abs(sp.x - s.spot.x) < 1.0f && std::abs(sp.y - s.spot.y) < 1.0f)
                        wrong = true;
                });
                if (!wrong || !own)
                    return;
                s.spot.map = own->map;
                s.spot.x = own->x;
                s.spot.y = own->y;
                s.spot.z = own->z;
                s.spot.zone = own->zone;
                s.where = PlaceName(s.spot);
            };
            for (auto& list : sData.entries)
                for (Entry& e : list)
                    for (auto* sources : { &e.list, &e.rest })
                        for (Source& s : *sources)
                            place(s);
        }

        void HandleNear(Player* player, std::string const& req, Entry const& e)
        {
            std::vector<std::string> rows;
            std::size_t const count = e.list.size() + e.rest.size();
            for (std::size_t i = 0; i < count; ++i)
            {
                Source const& s = *SourceAt(e, i);
                rows.push_back(Row(s, i));
                struct Place { uint32 map = 0; uint32 count = 0; float yards = -1.0f; };
                std::map<uint32, Place> zones;
                bool own = false; // a quest's giver somewhere else than on the other side's land
                ForEachSpawn(s, [&](Spawn const& sp) { own |= sp.zone && !IsEnemyLand(s, sp.zone); });
                ForEachSpawn(s, [&](Spawn const& sp)
                {
                    if (!sp.zone || (own && IsEnemyLand(s, sp.zone)))
                        return;
                    Place& p = zones[sp.zone];
                    p.map = sp.map;
                    ++p.count;
                    if (sp.map == player->GetMapId())
                        if (float const yards = player->GetExactDist2d(sp.x, sp.y); p.yards < 0.0f || yards < p.yards)
                            p.yards = yards;
                });
                std::vector<std::pair<uint32, Place>> order(zones.begin(), zones.end());
                std::stable_sort(order.begin(), order.end(), [](auto const& a, auto const& b)
                {
                    if ((a.second.yards < 0.0f) != (b.second.yards < 0.0f))
                        return b.second.yards < 0.0f;
                    return a.second.yards >= 0.0f ? a.second.yards < b.second.yards : a.second.count > b.second.count;
                });
                for (std::size_t z = 0; z < order.size() && (s.kind == 'G' || z < MAX_NEAR_ZONES); ++z)
                    rows.push_back(Acore::StringFormat("Z,{},{},{},{},{},{}", i, order[z].first, order[z].second.map, order[z].second.count, std::lround(order[z].second.yards), order.size()));
                if (IsHostile(s, player))
                    rows.push_back(Acore::StringFormat("X,{}", i));
            }
            Send(player, "NEARR:" + req + ":" + std::to_string(rows.size()));
            if (!rows.empty())
                SendRows(player, "NEARD:" + req, rows);
            Send(player, "NEARE:" + req);
        }

        void HandleNearSpots(Player* player, std::string const& req, Entry const& e, uint32 zone, std::string_view indexes)
        {
            std::set<std::pair<long, long>> spots;
            for (std::string_view text : Acore::Tokenize(indexes, '.', false))
                if (uint32 index = 0; ParseUInt(text, index))
                    if (Source const* s = SourceAt(e, index))
                        ForEachSpawn(*s, [&](Spawn const& sp)
                        {
                            float x = 0.0f, y = 0.0f;
                            if (sp.zone == zone && spots.size() < MAX_NEAR_SPOTS && Shared::ZonePercent(zone, sp.x, sp.y, x, y))
                                spots.emplace(std::lround(x * 10.0f), std::lround(y * 10.0f));
                        });
            std::vector<std::string> rows;
            for (auto const& [x, y] : spots)
                rows.push_back(Acore::StringFormat("{},{}", x, y));
            Send(player, "NEARPR:" + req + ":" + std::to_string(rows.size()));
            if (!rows.empty())
                SendRows(player, "NEARPD:" + req, rows);
            Send(player, "NEARPE:" + req);
        }

        void HandleNearCommand(Player* player, std::string_view command, std::string const& req, std::vector<std::string_view> const& args)
        {
            uint8 kind = 0;
            uint32 zone = 0;
            Entry const* e = sBuilt && GetConfig().enabled ? FindEntry(args, 2, kind) : nullptr;
            if (!e)
                SendError(player, req, "none");
            else if (command == "NEAR")
                HandleNear(player, req, *e);
            else if (command == "NEARP" && args.size() > 5 && ParseUInt(args[4], zone))
                HandleNearSpots(player, req, *e, zone, args[5]);
            else
                SendError(player, req, "bad");
        }
    }

    void AddNearCommand() { RegisterCommand("NEAR", HandleNearCommand, 2.0f); }

    void HandleLive(Player* player, std::string const& req, std::vector<std::string_view> const& args)
    {
        uint8 kind = 0;
        Entry const* e = FindEntry(args, 2, kind);
        if (!e)
        {
            SendError(player, req, "none");
            return;
        }
        auto has = [e](char k) { return std::any_of(e->list.begin(), e->list.end(), [k](Source const& s) { return s.kind == k; }); };
        bool shop = sData.coinWallet && has('S');
        bool auction = sData.blackMarket && has('B') && !e->items.empty();
        uint32 bags = shop ? player->GetItemCount(ITEM_BOSS_COIN, false) : 0;
        if (!shop && !auction)
        {
            Send(player, "T:" + req + ":-1:0:0:0:0");
            return;
        }

        // One round trip for both: the wallet (no row = no coins) and the auction ending first.
        std::string wallet = shop ? Acore::StringFormat("(SELECT coins FROM mod_boss_coins_wallet WHERE account = {})",
            player->GetSession()->GetAccountId()) : "NULL";
        std::string bid = auction ? Acore::StringFormat("(SELECT CONCAT(IF(num_bids > 0, current_bid, min_bid), ',', num_bids, ',', "
            "CAST(end_time AS SIGNED) - UNIX_TIMESTAMP()) FROM mod_black_market_auction WHERE item IN ({}) "
            "AND end_time > UNIX_TIMESTAMP() ORDER BY end_time LIMIT 1)", IdList(e->items, 0, e->items.size())) : "NULL";
        WorldSession* session = player->GetSession();
        ObjectGuid const guid = player->GetGUID();
        session->GetQueryProcessor().AddCallback(CharacterDatabase.AsyncQuery(Acore::StringFormat("SELECT {}, {}", wallet, bid))
            .WithCallback([session, guid, req, shop, bags](QueryResult result)
            {
                Player* player = session->GetPlayer();
                if (!player || player->GetGUID() != guid)
                    return;
                int64 coins = shop ? 0 : -1;
                std::string auctionText = "0:0:0";
                if (result)
                {
                    Field* f = result->Fetch();
                    if (shop && !f[0].IsNull())
                        coins = f[0].Get<int64>();
                    // "<bid>,<bids>,<seconds left>", all numbers
                    if (!f[1].IsNull())
                    {
                        std::string text = f[1].Get<std::string>();
                        if (std::count(text.begin(), text.end(), ',') == 2
                            && text.find_first_not_of("0123456789,") == std::string::npos)
                        {
                            std::replace(text.begin(), text.end(), ',', ':');
                            auctionText = text;
                        }
                    }
                }
                Send(player, Acore::StringFormat("T:{}:{}:{}:{}", req, coins, bags, auctionText));
            }));
    }
}

// ---- Tofu: JournalSources.h ---------------------------------------------------------------------

namespace Journal::Sources
{
    using namespace Journal::Collections;

    void AddProvider(Provider provider)
    {
        if (provider)
            Providers().push_back(std::move(provider));
    }

    bool Ready()
    {
        return sBuilt;
    }

    bool Has(Kind kind, uint32 id)
    {
        return uint8(kind) < uint8(KIND_COUNT) && Find(kind, id);
    }

    uint32 SourceBits(Kind kind, uint32 id)
    {
        Entry const* e = uint8(kind) < uint8(KIND_COUNT) ? Find(kind, id) : nullptr;
        return e ? e->sources & uint32(SRC_SHARED) : 0;
    }

    std::vector<std::string> Rows(Kind kind, uint32 id)
    {
        Entry const* e = uint8(kind) < uint8(KIND_COUNT) ? Find(kind, id) : nullptr;
        return e ? EntryRows(*e) : std::vector<std::string>();
    }

    Home HomeOf(Kind kind, uint32 id)
    {
        Entry const* e = uint8(kind) < uint8(KIND_COUNT) ? Find(kind, id) : nullptr;
        if (!e)
            return {};
        std::vector<Homes::Way> ways;
        for (Source const& s : e->list)
        {
            if (s.kind == 'T')
                return { SRC_TRAINER, 0, 0, "-" };
            ways.push_back(WayOf(s, 0));
        }
        Homes::Way const home = Homes::Pick('I', ways);
        if (home.theme == Homes::NONE || home.theme == Homes::AUCTION)
            return {};
        auto [name, group] = HomeName(uint8(kind), home.theme, home.sub);
        return { home.theme, home.sub, group, std::move(name) };
    }

    std::vector<uint32> Places(Kind kind, uint32 id)
    {
        std::vector<uint32> out;
        Entry const* e = uint8(kind) < uint8(KIND_COUNT) ? Find(kind, id) : nullptr;
        if (!e)
            return out;
        for (Source const& s : e->list)
        {
            uint32 place = 0;
            if (s.kind == 'F')
                place = s.id;
            else if (s.spot.placed)
            {
                MapEntry const* map = sMapStore.LookupEntry(s.spot.map);
                place = map && map->Instanceable() ? INSTANCE_PLACE + s.spot.map : s.spot.zone;
            }
            if (place && std::find(out.begin(), out.end(), place) == out.end())
                out.push_back(place);
        }
        return out;
    }

    std::vector<SourceSpot> Spots(Kind kind, uint32 id)
    {
        std::vector<SourceSpot> out;
        Entry const* e = uint8(kind) < uint8(KIND_COUNT) ? Find(kind, id) : nullptr;
        if (!e)
            return out;
        for (std::size_t i = 0; i < e->list.size(); ++i)
            if (Spot const& spot = e->list[i].spot; spot.placed && spot.zone)
                out.push_back({ uint32(i), spot.map, spot.zone, spot.x, spot.y });
        return out;
    }

    uint8 TeamOf(Kind kind, uint32 id)
    {
        Entry const* e = uint8(kind) < uint8(KIND_COUNT) ? Find(kind, id) : nullptr;
        if (!e || e->list.empty())
            return 0;
        uint8 team = 0;
        for (Source const& s : e->list)
        {
            if (s.kind != 'Q' || !s.b || (team && team != s.b))
                return 0;
            team = uint8(s.b);
        }
        return team;
    }
}

namespace Journal::Era
{
    using namespace Journal::Collections;

    bool On()
    {
        return GetConfig().progressionEnabled && GetConfig().eraLocks;
    }

    uint8 State(Player* player)
    {
        return ProgressionState(player);
    }

    bool Locked(Player* player, uint8 era)
    {
        return State(player) < era;
    }

    uint8 Map(uint32 map)
    {
        return Index::MapEra(map);
    }

    uint8 Zone(uint32 map, uint32 zone)
    {
        return Collections::ZoneEra(map, zone);
    }

    uint8 Skill(uint32 skillLevel)
    {
        return On() ? SkillEra(skillLevel) : 0;
    }

    uint8 Achievement(uint32 achievementId)
    {
        // Worked out once per achievement; asked from the world thread and from map threads alike.
        static std::mutex lock;
        static std::unordered_map<uint32, uint8> memo;
        std::lock_guard<std::mutex> guard(lock);
        return AchievementEra(achievementId, memo, true);
    }

    uint8 Of(Sources::Kind kind, uint32 id)
    {
        Entry const* e = uint8(kind) < uint8(KIND_COUNT) ? Find(kind, id) : nullptr;
        return e ? e->reqState : 0;
    }

    uint8 EndOf(Sources::Kind kind, uint32 id)
    {
        Entry const* e = uint8(kind) < uint8(KIND_COUNT) ? Find(kind, id) : nullptr;
        return e ? e->until : 0;
    }

    uint8 Mount(uint32 spell)
    {
        return Of(Sources::KIND_MOUNT, spell);
    }

    uint8 Pet(uint32 spell)
    {
        return Of(Sources::KIND_PET, spell);
    }

    uint8 Toy(uint32 item)
    {
        return Of(Sources::KIND_TOY, item);
    }
}

// ---- Tofu: recording toy and consumable use (T2) --------------------------------------------------

class JournalTofuCollectionsPlayerScript : public PlayerScript
{
public:
    JournalTofuCollectionsPlayerScript() : PlayerScript("JournalTofuCollectionsPlayerScript",
        {
            PLAYERHOOK_ON_SPELL_CAST,
            PLAYERHOOK_ON_STORE_NEW_ITEM,
            PLAYERHOOK_ON_DELETE_FROM_DB
        }) { }

    // A spell cast from an item (eating, drinking, a toy's use, a trinket put on and used): the
    // first use of a toy or consumable is written, once per character and item. Random and
    // addclass bots are never recorded; the account's own altbots are.
    void OnPlayerSpellCast(Player* player, Spell* spell, bool /*skipCheck*/) override
    {
        Item* item = spell ? spell->m_CastItem : nullptr;
        if (!item || !player)
            return;
        uint32 const entry = item->GetEntry();
        if (!Journal::Collections::TofuTracksUse(entry))
            return;
        if (!Journal::Account::Tracked(player))
            return;
        uint32 const guid = player->GetGUID().GetCounter();
        if (!Journal::Collections::TofuMarkUsed(guid, entry))
            return;
        CharacterDatabase.Execute("INSERT IGNORE INTO mod_forever_journal_tofu_collections_used (guid, item, first_used) "
            "VALUES ({}, {}, UNIX_TIMESTAMP())", guid, entry);
    }

    // Tofu: the first key of its kind a character gets.
    void OnPlayerStoreNewItem(Player* player, Item* item, uint32 /*count*/) override
    {
        if (!player || !item || !Journal::Collections::TofuTracksHaving(item->GetEntry()) || !Journal::Account::Tracked(player))
            return;
        uint32 const guid = player->GetGUID().GetCounter();
        if (Journal::Collections::TofuMarkUsed(guid, item->GetEntry()))
            CharacterDatabase.Execute("INSERT IGNORE INTO mod_forever_journal_tofu_collections_used (guid, item, first_used) VALUES ({}, {}, UNIX_TIMESTAMP())", guid, item->GetEntry());
    }

    // Only when the character is really removed: one that is kept to be restored (CharDelete.Method = 1) keeps its record.
    void OnPlayerDeleteFromDB(CharacterDatabaseTransaction trans, uint32 guid) override
    {
        trans->Append("DELETE FROM mod_forever_journal_tofu_collections_used WHERE guid = {}", guid);
        Journal::Collections::TofuForgetCharacter(guid);
    }
};

void AddJournalTofuCollectTrophy(); // JournalTofuCollectTrophy.cpp (C8)

void AddJournalTofuCollections()
{
    new JournalTofuCollectionsPlayerScript();
    Journal::Collections::AddNearCommand();
    AddJournalTofuCollectTrophy();
}

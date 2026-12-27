/*
 * mod-forever-journal, Tofu Worldview fork: the one place a collected thing is listed under when a Collections page is organized by source: its main theme (Chris, 2026-12-26). A mount of a Christmas box is Christmas, whatever hands out the box; one bought with honor is PvP, whatever reputation it asks for; one whose reputation comes from raiding is a raid's. JournalCollections.cpp works out where each single source belongs (a Way); Pick chooses among them. Rules: claude/cj/collections.md, Categories. Test: tools/homes_test.cpp.
 *
 * Released under the MIT License.
 */

#ifndef MOD_JOURNAL_TOFU_HOMES_H
#define MOD_JOURNAL_TOFU_HOMES_H

#include <cstdint>
#include <string_view>
#include <vector>

namespace Journal::Homes
{
    // The theme is a source bit (SourceBits in JournalCollections.cpp, J.SOURCE in CollectionData.lua).
    enum Theme : uint32_t
    {
        NONE        = 0,
        VENDOR      = 0x1,
        DROP        = 0x2,
        QUEST       = 0x4,
        ACHIEVEMENT = 0x8,
        CRAFTED     = 0x10,
        CONTAINER   = 0x40,
        FISHING     = 0x80,
        EVENT       = 0x100,
        NOTE        = 0x200,
        SHOP        = 0x400,
        BLACK_MARKET = 0x800,
        GUILD       = 0x1000,
        REPUTATION  = 0x2000,
        PVP         = 0x4000,
        AUCTION     = 0x8000,
    };

    // Subcategories, in the order they are listed. Those of the other themes are ids: a faction, a container item (WORLD_CONTAINERS for the rest), an achievement category, a skill, a holiday.
    enum VendorSub : uint32_t { CITY_MOUNTS = 1, ARGENT_TOURNAMENT, SPECIAL_CURRENCY, OTHER_VENDORS };
    enum DropSub : uint32_t { RAIDS = 1, DUNGEONS, RARES, CREATURES, CHESTS, WORLD_DROPS };
    enum QuestSub : uint32_t { SINGLE_QUESTS = 1, QUEST_CHAINS, CLASS_QUESTS };
    enum PvpSub : uint32_t { HONOR = 1, ARENA, BATTLEGROUNDS, WINTERGRASP, WORLD_PVP };
    enum NoteSub : uint32_t { CHALLENGES = 1, OTHER_WAYS };
    constexpr uint32_t WORLD_CONTAINERS = 1;

    // The holidays, with how the descriptions of their rows in game_event start and their achievement category (0: none). A holiday's id is its place here, from 1.
    struct Holiday { char const* name; char const* starts; uint32_t category; };
    constexpr Holiday HOLIDAYS[] =
    {
        { "Brew of the Month", "Brew of the Month", 0 },
        { "Brewfest", "Brewfest", 162 },
        { "Children's Week", "Children's Week", 163 },
        { "Darkmoon Faire", "Darkmoon Faire", 0 },
        { "Day of the Dead", "Day of the Dead", 0 },
        { "Fireworks Spectacular", "Fireworks Spectacular", 0 },
        { "Fishing Contests", "Stranglethorn Fishing", 0 },
        { "Fishing Contests", "Kalu'ak Fishing", 0 },
        { "Hallow's End", "Hallow's End", 158 },
        { "Harvest Festival", "Harvest Festival", 0 },
        { "Love is in the Air", "Love is in the Air", 187 },
        { "Lunar Festival", "Lunar Festival", 160 },
        { "Midsummer Fire Festival", "Midsummer Fire Festival", 161 },
        { "Noblegarden", "Noblegarden", 159 },
        { "Pilgrim's Bounty", "Pilgrim's Bounty", 14981 },
        { "Pirates' Day", "Pirates' Day", 0 },
        { "Winter Veil", "Winter Veil", 156 },
        { "Several Holidays", "\n", 155 },
    };
    constexpr uint32_t HOLIDAY_COUNT = sizeof(HOLIDAYS) / sizeof(HOLIDAYS[0]);

    // The first of the holidays with the same name.
    constexpr uint32_t FirstNamed(uint32_t i)
    {
        while (i > 0 && std::string_view(HOLIDAYS[i - 1].name) == HOLIDAYS[i].name)
            --i;
        return i + 1;
    }

    // The holiday an event belongs to, by its description; 0 for any other event (a creature's patrol, a season of fish).
    constexpr uint32_t HolidayOf(std::string_view description)
    {
        for (uint32_t i = 0; i < HOLIDAY_COUNT; ++i)
            if (description.substr(0, std::string_view(HOLIDAYS[i].starts).size()) == HOLIDAYS[i].starts)
                return FirstNamed(i);
        return 0;
    }

    constexpr uint32_t HolidayOfCategory(uint32_t category)
    {
        for (uint32_t i = 0; category && i < HOLIDAY_COUNT; ++i)
            if (HOLIDAYS[i].category == category)
                return FirstNamed(i);
        return 0;
    }

    // Where a reputation comes from decides the theme of what it unlocks: PvP for the battlegrounds' factions, a raid for the ones earned by raiding, else reputation itself.
    constexpr Theme ThemeOfFaction(uint32_t faction)
    {
        switch (faction)
        {
            case 509: case 510: case 729: case 730: case 889: case 890: // Arathor, Defilers, Frostwolf, Stormpike, Warsong Outriders, Silverwing
                return PVP;
            case 270: case 749: case 910: case 967: case 990: case 1012: case 1156: // Zandalar, Hydraxian Waterlords, Brood of Nozdormu, Violet Eye, Scale of the Sands, Ashtongue, Ashen Verdict
                return DROP;
            default:
                return REPUTATION;
        }
    }

    // Money that is won in PvP: its subcategory, 0 for any other item.
    constexpr uint32_t PvpToken(uint32_t item)
    {
        switch (item)
        {
            case 20558: case 20559: case 20560: case 29024: case 42425: case 47395: // Marks of Honor
                return BATTLEGROUNDS;
            case 43228: case 43589: // Stone Keeper's Shard, Wintergrasp Mark of Honor
                return WINTERGRASP;
            case 24579: case 24581: case 26044: case 26045: case 28558: case 37836: // Marks of Honor Hold and Thrallmar, Halaa tokens, Spirit Shard, Venture Coin
                return WORLD_PVP;
            default:
                return 0;
        }
    }

    struct Way
    {
        uint32_t theme = NONE;
        uint32_t sub = 0;
        float chance = 100.0f; // of a drop, 0 to 100
    };

    // How close a way is to what the thing is about; lower is closer. page: the catalog's letter.
    constexpr int Rank(char page, Way const& w)
    {
        bool const boss = w.theme == DROP && (w.sub == RAIDS || w.sub == DUNGEONS) && w.chance >= 1.0f;
        // Food and the like is ordinary goods: how it is made or bought says more than who drops one.
        if (page == 'K')
            switch (w.theme)
            {
                case CRAFTED:     return 1;
                case VENDOR:      return 2;
                case REPUTATION:  return 3;
                case PVP:         return 4;
                case EVENT:       return 5;
                case QUEST:       return 6;
                case ACHIEVEMENT: return 7;
                case FISHING:     return 8;
                case DROP:        return boss ? 9 : w.sub == WORLD_DROPS ? 12 : 10;
                case NOTE:        return 11;
                case CONTAINER:   return 13;
                case AUCTION:     return 20;
                default:          return 14;
            }
        switch (w.theme)
        {
            case FISHING:     return page == 'F' ? 0 : 10;
            case PVP:         return 1;
            case ACHIEVEMENT: return 2;
            case CRAFTED:     return 3;
            case QUEST:       return w.sub == CLASS_QUESTS ? 4 : 6;
            case DROP:        return boss ? 5 : w.sub == WORLD_DROPS ? 15 : w.sub == RARES && w.chance >= 1.0f ? 9 : 11;
            case REPUTATION:  return 7;
            case VENDOR:      return w.sub == CITY_MOUNTS ? 4 : 8; // before the quest that swaps an old one for it
            case CONTAINER:   return 13;
            case NOTE:        return 14;
            case EVENT:       return 16; // Pick puts it first unless something surer gives the thing all year
            case AUCTION:     return 20;
            default:          return 12;
        }
    }

    // The way the thing is listed under. A holiday comes first, unless the thing can be had at any time by more than luck.
    inline Way Pick(char page, std::vector<Way> const& ways)
    {
        Way best;
        Way const* holiday = nullptr;
        bool sure = false;
        for (Way const& w : ways)
        {
            if (w.theme == NONE)
                continue;
            if (w.theme == EVENT && !holiday)
                holiday = &w;
            if (w.theme == PVP || w.theme == ACHIEVEMENT || w.theme == CRAFTED || w.theme == QUEST || w.theme == REPUTATION || w.theme == VENDOR)
                sure = true;
            int const a = Rank(page, w), b = best.theme == NONE ? 99 : Rank(page, best);
            if (a < b || (a == b && w.theme == best.theme && w.chance > best.chance))
                best = w;
        }
        return page != 'K' && holiday && !sure ? *holiday : best;
    }
}

#endif

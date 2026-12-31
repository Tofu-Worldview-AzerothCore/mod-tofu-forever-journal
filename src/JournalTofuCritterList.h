/*
 * mod-forever-journal, Tofu Worldview fork: what World's Critters page lists beside the critters that the data tells by itself (JournalTofuBounty.cpp). By hand, because the data can't tell it: which creatures of another type are critters all the same, where the critters without a spawn come from, and which ones nobody can meet (Chris, 2026-12-31). Docs: claude/cj/world.md, Rares, Critters, and World Bosses, Lists.
 *
 * Only JournalTofuBounty.cpp includes this file.
 *
 * Released under the MIT License.
 */

#ifndef MOD_JOURNAL_TOFU_CRITTER_LIST_H
#define MOD_JOURNAL_TOFU_CRITTER_LIST_H

#include "Define.h"
#include <algorithm>
#include <iterator>

namespace Journal::CritterList
{
    // Creatures that the game gives another type, yet that are critters: they die in one hit, or are small animals that hurt nobody.
    inline constexpr uint32 OTHER_TYPES[] =
    {
        // 1 to 9 health
        1419, 2462, 2540, 3680, 4196, 5409, 5779, 7768, 7769, 10925, 14884, 17887, 22379, 23060, 24017, 24338, 27866, 27867, 32653, 32820, 32956, 34116,
        // little health for their level
        14370, 19833, 19921, 23787, 24396, 24757, 29444, 29637,
        // small animals of level 1
        2230, 4781, 6626, 6728, 7732, 14869, 17230, 17250, 17251, 17262, 18762, 20206, 21376, 22419, 23487, 24515, 24767, 25111, 25652, 29151, 29630,
        // small animals of level 5
        14866, 14867, 15520, 24196, 26614, 28127, 28346,
    };

    // Nothing that gives them was found: no spawn, and no creature, spell, item, object, or script that is in use summons them. Listed, and in no total.
    inline constexpr uint32 NO_SOURCE[] =
    {
        1932, 5740, 5779, 10510, 13338, 14370, 15010, 16859, 17559, 18078, 20725, 21034, 21247, 21922, 22152, 22816, 23060, 23787, 24017, 24757, 25886, 26571, 27352, 27485, 27522, 27798, 27845, 27855, 28100, 29017, 29223, 32905, 34116, 34360, 38370, 40188,
    };

    enum class From : uint8
    {
        CREATURE,   // where a creature stands
        OBJECT,     // where a game object stands
        INSTANCE,   // the instance of a map
        ZONE,       // a zone
        ANYWHERE,   // wherever the player is
    };

    // Where a critter without a spawn comes from. how: at most 48 letters; null for "Summoned by <the creature or object>".
    struct Source
    {
        uint32 critter;
        From from;
        uint32 id;
        char const* how;
    };

    inline constexpr Source SOURCES[] =
    {
        { 2462, From::CREATURE, 948, "From Rotted One when it dies" },
        { 2540, From::CREATURE, 1912, nullptr },                            // Dalaran Protector
        { 2540, From::CREATURE, 1913, nullptr },                            // Dalaran Warder
        { 3680, From::OBJECT, 13891, "Pick Serpentbloom" },
        { 4196, From::CREATURE, 3252, nullptr },                            // Silithid Swarmer
        { 4196, From::CREATURE, 5451, nullptr },                            // Hazzali Swarmer
        { 4196, From::CREATURE, 5457, nullptr },                            // Centipaar Swarmer
        { 4781, From::INSTANCE, 47, "Use Crate With Holes" },               // Razorfen Kraul
        { 5409, From::CREATURE, 3253, nullptr },                            // Silithid Harvester
        { 5739, From::CREATURE, 5736, "What Caged Human Male turns into" },
        { 5741, From::CREATURE, 5736, "What Caged Human Male turns into" },
        { 5742, From::CREATURE, 5736, "What Caged Human Male turns into" },
        { 5743, From::CREATURE, 5736, "What Caged Human Male turns into" },
        { 7732, From::CREATURE, 6231, nullptr },                            // Techbot
        { 7768, From::CREATURE, 2686, "From Witherbark Broodguard when it dies" },
        { 7768, From::CREATURE, 17236, "From Witherbark Broodguard when it dies" }, // Tcha'kaz
        { 7769, From::CREATURE, 5450, "From Hazzali silithid when they die" },
        { 7769, From::CREATURE, 5451, "From Hazzali silithid when they die" },
        { 10441, From::INSTANCE, 329, "From the traps at the gates" },      // Stratholme
        { 10461, From::INSTANCE, 329, "From the traps at the gates" },
        { 10536, From::INSTANCE, 329, "From the traps at the gates" },
        { 10925, From::CREATURE, 4474, "From Rotting Cadaver when it dies" },
        { 12297, From::CREATURE, 12296, "Cure a Sickly Gazelle" },
        { 12299, From::CREATURE, 12298, "Cure a Sickly Deer" },
        { 14884, From::INSTANCE, 309, "Summoned by High Priest Venoxis" },
        { 15923, From::ANYWHERE, 0, "Use Figurine - Golden Hare" },
        { 19833, From::ANYWHERE, 0, "From a hunter's Snake Trap" },
        { 19921, From::ANYWHERE, 0, "From a hunter's Snake Trap" },
        { 22189, From::ZONE, 3522, "Use Kodohide Drum" },                   // Blade's Edge Mountains, quest 10720
        { 22379, From::INSTANCE, 548, "From Serpentshrine Cavern's creatures" },
        { 22419, From::CREATURE, 22095, "From Infested Root-Walker when it dies" },
        { 22419, From::CREATURE, 22307, "From Infested Root-Walker when it dies" }, // Rotting Forest-Rager
        { 24338, From::INSTANCE, 568, "Summoned by Hex Lord Malacrass" },
        { 27866, From::ANYWHERE, 0, "Drink Aromatic Honey Brew" },
        { 27867, From::ANYWHERE, 0, "Drink Autumnal Acorn Ale" },
        { 28017, From::ANYWHERE, 0, "From a death knight's Bloodworms" },
        { 28371, From::CREATURE, 28362, "Dug up from Glinting Dirt" },
        { 29134, From::ANYWHERE, 0, "Use Explosive Decoy" },
        { 29594, From::CREATURE, 23801, "Kill 15 turkeys quickly" },
        { 29594, From::CREATURE, 24746, "Kill 15 turkeys quickly" },        // Fjord Turkey
        { 30110, From::ZONE, 66, "Summoned by Orinoko Tuskbreaker" },       // Zul'Drak, the Amphitheater of Anguish
        { 32793, From::CREATURE, 32791, "When two Spring Rabbits meet" },
        { 32956, From::ANYWHERE, 0, "Use Turkey Caller" },
        { 34279, From::ANYWHERE, 0, "Use Figurine - Ruby Hare" },
        { 40188, From::ZONE, 14, "From the quest Da Perfect Spies" },       // Durotar
    };

    // Places critters live in that are neither open world nor an instance the journal lists.
    struct Elsewhere
    {
        uint32 map;
        char const* name;
    };

    inline constexpr Elsewhere ELSEWHERE[] =
    {
        { 369, "Deeprun Tram" },
        { 529, "Arathi Basin" },
        { 593, "Boat, Booty Bay to Ratchet" },
    };

    // The game event of a critter whose spawns don't tell: Zalazane's Fall.
    inline constexpr uint32 ATTUNED_FROG = 40188;
    inline constexpr uint32 ATTUNED_FROG_EVENT = 61;

    template <std::size_t N>
    constexpr bool In(uint32 const (&list)[N], uint32 entry)
    {
        return std::find(std::begin(list), std::end(list), entry) != std::end(list);
    }

    inline char const* PlaceName(uint32 map)
    {
        for (Elsewhere const& e : ELSEWHERE)
            if (e.map == map)
                return e.name;
        return nullptr;
    }
}

#endif

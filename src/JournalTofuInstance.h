/*
 * mod-forever-journal, Tofu Worldview fork: what the server tells about a fight of the dungeon journal, or a world boss, beside its abilities and loot (JournalTofuInstance.cpp), what an instance holds besides its bosses (JournalTofuInstancePlaces.cpp), and what those files ask of the index and the abilities.
 *
 * Released under the MIT License.
 */

#ifndef MOD_JOURNAL_TOFU_INSTANCE_H
#define MOD_JOURNAL_TOFU_INSTANCE_H

#include "Define.h"
#include "Journal.h"
#include <string>
#include <string_view>
#include <vector>

struct CreatureTemplate;
class SpellEffectInfo;

namespace Journal
{
    namespace Index
    {
        // A creature of a fight.
        struct Fighter
        {
            uint32 base = 0;                    // the entry its abilities are kept under
            CreatureTemplate const* creature = nullptr; // the one the difficulty puts there
            bool add = false;                   // something the boss summons
        };

        // A difficulty tab of an instance.
        struct Mode
        {
            uint32 map = 0;
            uint8 difficulty = 0;
            uint8 players = 0;                  // how many it lets in
            bool raid = false;
        };

        struct ModeRef
        {
            uint32 instance = 0;
            uint32 variant = 0;                 // the tab's id
            Mode mode;
        };

        // Every tab of every instance.
        std::vector<ModeRef> Modes();

        // The number of players a mode is as strong as the game made it for: with mod-dynamic-scaling the one whose multiplier is nearest to 1, else how many it lets in (JournalTofuInstance.cpp).
        uint32 MadeFor(Mode const& mode);

        // The mode the fields name: args[at] the instance, args[variantAt] its tab.
        bool FindMode(std::vector<std::string_view> const& args, std::size_t at, std::size_t variantAt, Mode& out);

        // Who is fought: args[at] the instance, then the boss and the tab. The boss's own creatures first, then what they summon (at most 8, only what has abilities).
        bool FindFight(std::vector<std::string_view> const& args, std::size_t at, Mode& mode, std::vector<Fighter>& out);

        // The same for one creature by itself: a world boss (any of that rank that has a spawn on an open map) or a rare, inside an instance or not.
        bool FindLoneFight(uint32 entry, std::vector<Fighter>& out);

        // The rows of A (abilities) and L (loot) for the same creatures; the fields are at HandleAbilities and HandleLoot.
        std::vector<std::string> AbilityRows(std::vector<Fighter> const& fighters, uint8 difficulty);
        std::vector<std::string> LootRows(CreatureTemplate const* creature);
        std::string LootRowOf(Loot::Drop const& drop, uint32 source);

        // Who an instance's boss list has, on any tab: base entries, and the ones a tab puts in their place.
        struct Roster
        {
            struct Member
            {
                uint32 key = 0;
                bool rare = false;              // on the list of rares, or an encounter that is a rare by rank
                std::vector<uint32> creatures;
            };

            uint32 instance = 0;
            uint32 map = 0;
            bool raid = false;
            std::vector<Member> bosses;
            std::vector<uint32> chests;         // their objects
        };

        // Once the index has its bosses and rares, so also from the calls in namespace Places.
        std::vector<Roster> Rosters();

        // The creature a map difficulty puts in the place of a base entry.
        CreatureTemplate const* CreatureOn(uint32 base, uint8 difficulty, bool raid);

        // A saved run of a map, as one instance has it: the lowest tab of its difficulty, the bosses that are down by boss key, and how many of how many that a lockout knows.
        struct SavedRun
        {
            uint32 instance = 0;
            uint32 variant = 0;
            uint32 killed = 0;
            uint32 down = 0;
            uint32 bosses = 0;
        };

        // Of every instance on the map (Blackrock Spire is two); mask: the core's completed encounters.
        std::vector<SavedRun> SavedRuns(uint32 map, uint8 difficulty, uint32 mask);

        // An instance's map, 0 for none.
        uint32 MapOf(uint32 instance);
    }

    namespace Abilities
    {
        // Harm a spell does to its own caster alone, such as a scripted kill between phases.
        bool HarmsOnlyCaster(SpellEffectInfo const& effect);

        // How often a creature uses its spells, what it does at a mark of its health, and its phases. The spells are those For lists for it on that difficulty.
        struct Timer
        {
            uint32 spell = 0;
            // In ms, from the pull and until the next use; UNKNOWN when the script doesn't say it plainly, 0 again for a spell used once.
            uint32 firstMin = 0;
            uint32 firstMax = 0;
            uint32 againMin = 0;
            uint32 againMax = 0;
        };

        constexpr uint32 UNKNOWN = 0xFFFFFFFF;

        struct Mark
        {
            uint8 health = 0;               // percent
            std::vector<uint32> spells;     // cast or started then
        };

        struct Phase
        {
            uint8 number = 0;
            uint8 health = 0;               // the percentage it starts at, 0 when something else starts it
            std::string name;
            std::string note;
            std::vector<uint32> spells;
        };

        struct Timing
        {
            std::vector<Timer> timers;
            std::vector<Mark> marks;        // from high to low
            std::vector<Phase> phases;
        };

        Timing TimingOf(uint32 baseEntry, uint8 difficulty);
    }

    // JournalTofuInstancePlaces.cpp.
    namespace Places
    {
        // Index::Build calls both: before the loot is read, the tables of an instance's other creatures and of its chests; after it, everything else.
        void AddLoot(Loot::LootIds& ids);
        void Build();

        // INSP and INST; false for any other command.
        bool Handle(Player* player, std::string_view command, std::string const& req, std::vector<std::string_view> const& args);
    }
}

// Registers INS; the loader calls it.
void AddJournalTofuInstance();

#endif

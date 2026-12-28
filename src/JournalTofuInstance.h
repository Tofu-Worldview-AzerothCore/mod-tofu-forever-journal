/*
 * mod-forever-journal, Tofu Worldview fork: what the server tells about a fight of the dungeon journal, or a world boss, beside its abilities and loot (JournalTofuInstance.cpp), and what that file asks of the index and the abilities.
 *
 * Released under the MIT License.
 */

#ifndef MOD_JOURNAL_TOFU_INSTANCE_H
#define MOD_JOURNAL_TOFU_INSTANCE_H

#include "Define.h"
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

        // The mode the fields name: args[at] the instance, args[variantAt] its tab.
        bool FindMode(std::vector<std::string_view> const& args, std::size_t at, std::size_t variantAt, Mode& out);

        // Who is fought: args[at] the instance, then the boss and the tab. The boss's own creatures first, then what they summon (at most 8, only what has abilities).
        bool FindFight(std::vector<std::string_view> const& args, std::size_t at, Mode& mode, std::vector<Fighter>& out);

        // The same for a world boss: any creature of that rank that has a spawn on an open map.
        bool FindWorldBoss(uint32 entry, std::vector<Fighter>& out);

        // The rows of A (abilities) and L (loot) for the same creatures; the fields are at HandleAbilities and HandleLoot.
        std::vector<std::string> AbilityRows(std::vector<Fighter> const& fighters, uint8 difficulty);
        std::vector<std::string> LootRows(CreatureTemplate const* creature);
    }

    namespace Abilities
    {
        // Harm a spell does to its own caster alone, such as a scripted kill between phases.
        bool HarmsOnlyCaster(SpellEffectInfo const& effect);
    }
}

// Registers INS; the loader calls it.
void AddJournalTofuInstance();

#endif

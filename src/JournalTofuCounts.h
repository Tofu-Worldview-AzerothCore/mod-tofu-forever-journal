/*
 * mod-forever-journal, Tofu Worldview fork: what the counts of Dungeons, Raids, and the Collections by account and faction are worked out from (JournalTofuCounts.cpp).
 *
 * Released under the MIT License.
 */

#ifndef MOD_JOURNAL_TOFU_COUNTS_H
#define MOD_JOURNAL_TOFU_COUNTS_H

#include "Define.h"
#include <vector>

namespace Journal
{
    namespace Index
    {
        // One boss of the dungeon journal, the rares it adds (keys from 100) left out.
        struct BossRef
        {
            uint32 instance = 0;
            uint32 map = 0;
            uint32 key = 0;                // encounter bit
            bool rare = false;             // an encounter that is a rare by rank, such as Lorgus Jett: a rare, not a boss
            std::vector<uint32> creatures; // base entries
        };

        std::vector<BossRef> Bosses();
    }

    namespace Collections
    {
        // The ids of a catalog kind (its wire letter): spells for M and P, items for the others.
        std::vector<uint32> CatalogIds(char letter);
    }

    namespace Counts
    {
        // Account::KIND_BOSS's id. Bits are unique on a map, also where it holds two instances (Blackrock Spire).
        constexpr uint32 BossId(uint32 map, uint32 key) { return map * 100 + key; }
    }
}

// Registers DNG and OWN, and records defeated bosses; the loader calls it.
void AddJournalTofuCounts();

#endif

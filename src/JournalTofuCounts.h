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
            uint32 key = 0;                // Index::KeyOf
            bool rare = false;             // an encounter that is a rare by rank, such as Lorgus Jett: a rare, not a boss
            std::vector<uint32> creatures; // base entries
            std::vector<uint32> uncredited; // those of them whose death is the kill, because the core credits nobody for this boss
        };

        std::vector<BossRef> Bosses();

        // The journal's number of an encounter: its bit on heroic. Six dungeons have a heroic boss in the middle of the list (the Nexus, the Shattered Halls, Sethekk Halls, Mana-Tombs, Gundrak, Ahn'kahet), so the same boss has another bit on normal.
        uint32 KeyOf(uint32 map, uint8 difficulty, uint32 bit);

        // A number that also was another boss's bit on normal.
        bool IsSharedKey(uint32 map, uint32 key);
    }

    namespace Collections
    {
        // The ids of a catalog kind (its wire letter): spells for M and P, items for the others.
        std::vector<uint32> CatalogIds(char letter);
        // The mounts that are an item for a time: the item, the spell its entry goes by. Had once the item was used (Account::KIND_USED), never as a known spell.
        std::vector<std::pair<uint32, uint32>> TemporaryMounts();
    }

    namespace Counts
    {
        // Account::KIND_BOSS's id. Numbers are unique on a map, also where it holds two instances (Blackrock Spire). Until 2026-12-28 the kills of two bosses with one bit were kept under one id, so those bosses have ids of their own, 50 up, and the old records count for nobody.
        inline uint32 BossId(uint32 map, uint32 key) { return map * 100 + key + (Index::IsSharedKey(map, key) ? 50 : 0); }
    }
}

// Registers DNG and OWN, and records defeated bosses; the loader calls it.
void AddJournalTofuCounts();

#endif

/*
 * mod-forever-journal, Tofu Worldview fork: what a creature drops with the world drop tables counted (JournalLoot.cpp), what summons a creature that has no spawn of its own (JournalIndex.cpp), and the rule for which creatures a list of sources names and which it sums up as a world drop (Chris, 2026-12-31).
 *
 * The rule has no server in it, so tools/drops_rules_test.cpp can run it.
 *
 * Released under the MIT License.
 */

#ifndef MOD_JOURNAL_TOFU_DROPS_H
#define MOD_JOURNAL_TOFU_DROPS_H

#include <algorithm>
#include <cstddef>
#include <cstdint>
#include <set>
#include <vector>

namespace Journal::Drops
{
    constexpr float WORLD_BELOW = 2.0f;      // percent: a creature that drops it less often is part of the world drop
    constexpr std::size_t NAME_ALL_UP_TO = 10; // an item that no more creatures than this drop has them all named

    // One creature that drops an item.
    struct Dropper
    {
        uint32_t who = 0;    // the creature, its normal version for a heroic one: two versions count once
        float chance = 0.0f; // percent
        uint8_t level = 0;
        bool named = false;  // a boss, or there only during a holiday: always in the list
    };

    // The creatures that are summed up: how many, and the levels most of them have (the middle 80%).
    struct World
    {
        std::vector<std::size_t> which; // their places in the list
        uint32_t count = 0;
        bool alone = false; // no other creature drops it
        uint8_t low = 0;
        uint8_t high = 0;
    };

    inline World SumUp(std::vector<Dropper> const& all)
    {
        World out;
        std::set<uint32_t> everyone, few;
        for (Dropper const& d : all)
            everyone.insert(d.who);
        if (everyone.size() <= NAME_ALL_UP_TO)
            return out;
        std::vector<uint8_t> levels;
        for (std::size_t i = 0; i < all.size(); ++i)
            if (!all[i].named && all[i].chance < WORLD_BELOW)
            {
                out.which.push_back(i);
                few.insert(all[i].who);
                levels.push_back(all[i].level);
            }
        if (levels.empty())
            return out;
        out.count = uint32_t(few.size());
        out.alone = out.which.size() == all.size();
        std::sort(levels.begin(), levels.end());
        std::size_t const last = levels.size() - 1;
        out.low = levels[last / 10];
        out.high = levels[last - last / 10];
        return out;
    }
}

#ifndef JOURNAL_RULES_ONLY

#include "Journal.h"

namespace Journal::Loot
{
    // What one kill of a creature's loot id drops, the world drop tables included, whatever Journal.Loot.ShowWorldDrops says. Worked out at each call: for startup only.
    std::vector<Drop> WithWorldDrops(uint32 lootId);
}

namespace Journal::Index
{
    struct SummonPlace
    {
        uint32 map = 0;
        float x = 0.0f;
        float y = 0.0f;
        float z = 0.0f;
    };

    // Where what summons a creature stands: the creature or object whose script or summon group does it, or a boss whose script does. Empty when that isn't known, or stands nowhere either. For startup only.
    std::vector<SummonPlace> SummonedAt(uint32 creatureEntry);
}

#endif

#endif

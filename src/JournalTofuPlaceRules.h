/*
 * mod-forever-journal, Tofu Worldview fork: the arithmetic behind the places of an instance (JournalTofuInstancePlaces.cpp), apart from the core so that tools/place_rules_test.cpp can run it.
 *
 * Released under the MIT License.
 */

#ifndef MOD_JOURNAL_TOFU_PLACE_RULES_H
#define MOD_JOURNAL_TOFU_PLACE_RULES_H

#include <algorithm>
#include <cstddef>
#include <cstdint>
#include <limits>
#include <set>
#include <vector>

namespace Journal::Places
{
    // A spawn of a pool, or a pool of a pool of pools.
    struct Member
    {
        uint32_t id = 0;
        float chance = 0.0f;    // in percent, 0 for an even share
        bool here = true;       // whether the difficulty asked about has it
    };

    // How likely a pool has this member up when the instance is made, 0 to 1, as PoolGroup::SpawnObject and AddEntry roll it. In a pool of one, one roll goes through the members with a chance of their own, in order, and one the difficulty doesn't have leaves its part of the roll to the next; what is left of the roll goes to the others in even shares. A larger pool gives everyone an even share.
    inline float PoolChance(std::vector<Member> const& members, uint32_t limit, uint32_t id)
    {
        float rolled = 0.0f;
        float carry = 0.0f;
        std::size_t even = 0;
        bool isEven = false;
        for (Member const& m : members)
        {
            if (m.chance > 0.0f && limit == 1)
            {
                float const part = std::min(m.chance, std::max(0.0f, 100.0f - rolled));
                rolled += part;
                if (!m.here)
                {
                    carry += part;
                    continue;
                }
                if (m.id == id)
                    return (part + carry) / 100.0f;
                carry = 0.0f;
            }
            else if (m.here)
            {
                ++even;
                isEven = isEven || m.id == id;
            }
        }
        if (!isEven)
            return 0.0f;
        float const left = (100.0f - rolled + carry) / 100.0f;
        return left * std::min(1.0f, float(limit) / float(even));
    }

    struct Point
    {
        float x = 0.0f;
        float y = 0.0f;
        float z = 0.0f;
    };

    inline float Distance2(Point const& a, Point const& b)
    {
        return (a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y) + (a.z - b.z) * (a.z - b.z);
    }

    // Which of the places is the nearest; the number of places when there is none.
    inline std::size_t Nearest(std::vector<Point> const& places, Point const& to)
    {
        std::size_t best = places.size();
        float least = std::numeric_limits<float>::max();
        for (std::size_t i = 0; i < places.size(); ++i)
            if (float const d = Distance2(places[i], to); d < least)
            {
                least = d;
                best = i;
            }
        return best;
    }

    // Whether an item that creatures on these maps drop belongs to a few instances: on 3 at most, and nowhere in the open world (Chris, 2026-12-28).
    inline bool OfFewInstances(std::set<uint32_t> const& maps)
    {
        for (uint32_t open : { 0u, 1u, 530u, 571u, 609u })
            if (maps.count(open))
                return false;
        return !maps.empty() && maps.size() <= 3;
    }
}

#endif

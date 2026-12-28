/*
 * mod-forever-journal, Tofu Worldview fork: the rules of the shared PvP achievements that need no server (JournalTofuWarEffort.cpp uses them, tools/war_effort_test.cpp checks them).
 *
 * Released under the MIT License.
 */

#ifndef MOD_JOURNAL_TOFU_WAR_EFFORT_RULES_H
#define MOD_JOURNAL_TOFU_WAR_EFFORT_RULES_H

#include <algorithm>
#include <cstddef>
#include <cstdint>
#include <vector>

namespace Journal::WarEffort::Rules
{
    // What one criterion asks for. deed: something done that can be added up (a kill, a win, a flag), not a rating, a reputation, or a thing owned. resets: only within one battle, one life, one streak, or a time limit.
    struct Asked
    {
        bool deed = false;
        bool resets = false;
        std::uint32_t number = 1;
    };

    // Whether several characters can work on an achievement together: every criterion is a deed that keeps adding up, and there is more than one thing to do. count: how many of the criteria are enough, 0 for all.
    inline bool Pools(std::vector<Asked> const& criteria, std::uint32_t count)
    {
        if (criteria.empty() || !std::all_of(criteria.begin(), criteria.end(), [](Asked const& c) { return c.deed && !c.resets; }))
            return false;
        return (criteria.size() > 1 && count != 1) || std::any_of(criteria.begin(), criteria.end(), [](Asked const& c) { return c.number > 1; });
    }

    // One criterion's number, all of a side's characters together, and what it asks for.
    struct Part
    {
        std::uint64_t value = 0;
        std::uint32_t need = 1;
    };

    // How far a side is: as one number.
    struct State
    {
        std::uint64_t have = 0;
        std::uint32_t need = 0;
        bool Done() const { return need && have >= need; }
    };

    // By the core's test (AchievementMgr::IsCompletedAchievement): the criteria of a SUMM achievement add up to the number each names, one criterion is its own number, and of several each done one counts.
    inline State StateOf(std::vector<Part> const& parts, std::uint32_t count, bool summ)
    {
        State out;
        if (parts.empty())
            return out;
        if (summ || parts.size() == 1)
        {
            for (Part const& p : parts)
                out.have += p.value;
            out.need = parts.front().need;
            return out;
        }
        out.need = std::uint32_t(count ? std::min<std::size_t>(count, parts.size()) : parts.size());
        for (Part const& p : parts)
            out.have += p.value >= p.need ? 1 : 0;
        return out;
    }
}

#endif

/*
 * mod-forever-journal, Tofu Worldview fork: the achievements 60503 to 60513: how many characters an account has, Character Services, Character Stats, the Hearthstone, and the first challenge. This header holds their IDs and what the module's other files report; the rules are in JournalTofuServiceGoals.cpp.
 *
 * Criteria: one each, all made-up kill criteria (JournalTofuGoals.h), but CRUNCHING has two. The internal repo's tools/tofu-achievements holds the same table; tools/goals_test.cpp compares.
 *
 * Released under the MIT License.
 */

#ifndef MOD_JOURNAL_TOFU_SERVICE_GOALS_H
#define MOD_JOURNAL_TOFU_SERVICE_GOALS_H

#include "Define.h"

class Player;

namespace Journal::ServiceGoals
{
    enum Achievement : uint32
    {
        TEN_CHARACTERS    = 60503,
        TWENTY_CHARACTERS = 60504,
        MULTI_TRACKING    = 60505,
        PAUSED            = 60506,
        RATE_CHANGED      = 60507,
        SWAPPED           = 60508,
        TALENTS_LOADED    = 60509,
        CRUNCHING         = 60510,   // an ability picked, and a stat pinned
        HEARTHSTONES      = 60511,
        NEW_HOME          = 60512,
        SO_IT_BEGINS      = 60513,
    };

    constexpr uint32 FIRST = TEN_CHARACTERS;
    constexpr uint32 LAST = SO_IT_BEGINS;
    constexpr bool Is(uint32 achievement) { return achievement >= FIRST && achievement <= LAST; }

    constexpr uint32 FIRST_CRITERION = 61050;
    constexpr uint32 STAT_PINNED_CRITERION = 61058;     // CRUNCHING's second
    // The criterion of an achievement; of CRUNCHING the first, the ability.
    constexpr uint32 CriterionOf(uint32 achievement) { return Is(achievement) ? FIRST_CRITERION + (achievement - FIRST) + (achievement > CRUNCHING ? 1 : 0) : 0; }

    // The character did what an achievement with one criterion, or CRUNCHING's first, asks for. World thread.
    void Did(Player* player, Achievement achievement);
    // The character has a stat pinned in Character Stats.
    void OnStatPinned(Player* player);
}

// Registers the checks; the loader calls it.
void AddJournalTofuServiceGoals();

#endif

// The rules of the shared PvP achievements (src/JournalTofuWarEffortRules.h). Run: g++ -std=c++20 -Wall -Wextra -Isrc tools/war_effort_test.cpp -o /tmp/war_effort_test && /tmp/war_effort_test
#include "JournalTofuWarEffortRules.h"
#include <cstdio>

using namespace Journal::WarEffort::Rules;

static int failed = 0;
#define CHECK(x) do { if (!(x)) { std::printf("FAILED line %d: %s\n", __LINE__, #x); ++failed; } } while (0)

int main()
{
    // Which achievements are shared.
    Asked const kills{ true, false, 100 }, once{ true, false, 1 }, inOneBattle{ true, true, 30 }, rating{ false, false, 1550 };
    CHECK(Pools({ kills }, 0));                       // 100 victories
    CHECK(!Pools({ once }, 0));                       // win one: nothing to share
    CHECK(Pools({ once, once, once }, 0));            // one of each class
    CHECK(!Pools({ once, once, once }, 1));           // any one of them
    CHECK(!Pools({ inOneBattle }, 0));                // 30 kills in a single battle
    CHECK(!Pools({ kills, inOneBattle }, 0));
    CHECK(!Pools({ rating }, 0));
    CHECK(!Pools({}, 0));

    // How far a side is.
    State s = StateOf({ { 6200, 10000 } }, 0, false);
    CHECK(s.have == 6200 && s.need == 10000 && !s.Done());
    CHECK(StateOf({ { 10000, 10000 } }, 0, false).Done());
    s = StateOf({ { 5, 5 }, { 4, 5 }, { 9, 5 } }, 0, false);          // 5 kills in each city
    CHECK(s.have == 2 && s.need == 3 && !s.Done());
    CHECK(StateOf({ { 1, 1 }, { 0, 1 }, { 1, 1 } }, 2, false).Done()); // any two of three
    s = StateOf({ { 20, 50 }, { 0, 50 }, { 30, 50 } }, 0, true);       // City Defender: every city's kills together
    CHECK(s.have == 50 && s.need == 50 && s.Done());
    CHECK(!StateOf({}, 0, false).Done());

    if (!failed)
        std::printf("war effort test OK\n");
    return failed != 0;
}

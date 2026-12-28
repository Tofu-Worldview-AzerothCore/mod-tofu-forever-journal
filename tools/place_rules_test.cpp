// The chance of a pooled spawn and the rule for trash drops (src/JournalTofuPlaceRules.h). Build and run: g++ -std=c++20 -Isrc tools/place_rules_test.cpp -o /tmp/place_rules_test && /tmp/place_rules_test. Expected: place rules test OK.
#include "JournalTofuPlaceRules.h"
#include <cmath>
#include <cstdio>

using namespace Journal::Places;

static int errors = 0;
static void Near(char const* what, float got, float want)
{
    if (std::fabs(got - want) > 0.0005f)
    {
        ++errors;
        std::printf("ERROR %s: %.4f, not %.4f\n", what, got, want);
    }
}

int main()
{
    std::vector<Member> const ghok{ { 1, 75.0f }, { 2, 25.0f } };
    Near("Ghok Bashguud", PoolChance(ghok, 1, 1), 0.75f);
    Near("the raider in his place", PoolChance(ghok, 1, 2), 0.25f);
    std::vector<Member> const lorgus{ { 1 }, { 2 }, { 3 } };
    Near("one of three spots", PoolChance(lorgus, 1, 2), 1.0f / 3.0f);
    Near("two of three spots", PoolChance(lorgus, 2, 2), 2.0f / 3.0f);
    Near("more room than spots", PoolChance(lorgus, 9, 2), 1.0f);
    Near("not a member", PoolChance(lorgus, 1, 7), 0.0f);
    std::vector<Member> const mixed{ { 1, 20.0f }, { 2 }, { 3 } };
    Near("a rare with a chance of its own", PoolChance(mixed, 1, 1), 0.2f);
    Near("even shares of what is left", PoolChance(mixed, 1, 2), 0.4f);
    Near("a larger pool has no chances", PoolChance(mixed, 2, 1), 2.0f / 3.0f);
    std::vector<Member> const heroic{ { 1, 30.0f, false }, { 2, 30.0f }, { 3 } };
    Near("the next one takes over the roll of one that isn't there", PoolChance(heroic, 1, 2), 0.6f);
    Near("and the even ones get the rest", PoolChance(heroic, 1, 3), 0.4f);
    Near("one that isn't there", PoolChance(heroic, 1, 1), 0.0f);

    std::vector<Point> const places{ { 0, 0, 0 }, { 10, 0, 0 }, { 10, 0, 50 } };
    Near("nearest", float(Nearest(places, { 9, 0, 40 })), 2.0f);
    Near("nearest of none", float(Nearest({}, { 9, 0, 40 })), 0.0f);

    Near("one raid", OfFewInstances({ 409 }), 1.0f);
    Near("three dungeons", OfFewInstances({ 632, 658, 668 }), 1.0f);
    Near("four", OfFewInstances({ 600, 632, 658, 668 }), 0.0f);
    Near("the open world too", OfFewInstances({ 1, 409 }), 0.0f);
    Near("nobody", OfFewInstances({}), 0.0f);

    std::printf(errors ? "place rules test: %d errors\n" : "place rules test OK\n", errors);
    return errors ? 1 : 0;
}

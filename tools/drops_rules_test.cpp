// Which creatures a list of sources names and which it sums up as a world drop (src/JournalTofuDrops.h). Build and run: g++ -std=c++20 -DJOURNAL_RULES_ONLY -Isrc tools/drops_rules_test.cpp -o /tmp/drops_rules_test && /tmp/drops_rules_test. Expected: drops rules test OK.
#include "JournalTofuDrops.h"
#include <cstdio>

using namespace Journal::Drops;

static int errors = 0;
static void Is(char const* what, std::size_t got, std::size_t want)
{
    if (got != want)
    {
        std::printf("%s: %zu, expected %zu\n", what, got, want);
        ++errors;
    }
}

int main()
{
    std::vector<Dropper> ten;
    for (uint32_t who = 1; who <= 10; ++who)
        ten.push_back({ who, 0.1f, 50, false });
    Is("ten creatures are all named", SumUp(ten).which.size(), 0);
    ten.push_back({ 10, 0.1f, 80, false });
    Is("a heroic version is no eleventh", SumUp(ten).which.size(), 0);
    ten.push_back({ 11, 0.1f, 50, false });
    Is("eleven are summed up", SumUp(ten).which.size(), 12);
    Is("and counted once each", SumUp(ten).count, 11);
    Is("nothing else drops it", SumUp(ten).alone, 1);

    std::vector<Dropper> mixed;
    for (uint8_t level = 1; level <= 21; ++level)
        mixed.push_back({ level, 0.5f, level, false });
    mixed.push_back({ 101, 2.0f, 60, false });  // exactly the cutoff
    mixed.push_back({ 102, 1.99f, 11, false });
    mixed.push_back({ 103, 0.1f, 63, true });   // a boss
    World const world = SumUp(mixed);
    Is("those under the cutoff", world.which.size(), 22);
    Is("the last of them", world.which.back(), 22);
    Is("the lowest level", world.low, 3);
    Is("the highest level", world.high, 19);

    Is("others drop it too", world.alone, 0);

    std::vector<Dropper> often;
    for (uint32_t who = 1; who <= 30; ++who)
        often.push_back({ who, 40.0f, 20, false });
    Is("none under the cutoff", SumUp(often).which.size(), 0);
    Is("nothing at all", SumUp({}).which.size(), 0);
    if (!errors)
        std::puts("drops rules test OK");
    return errors ? 1 : 0;
}

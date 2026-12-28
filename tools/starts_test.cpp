// Who starts with an item, in words (src/JournalTofuStarts.h). g++ -std=gnu++20 -Isrc tools/starts_test.cpp -o /tmp/starts_test && /tmp/starts_test
#include "JournalTofuStarts.h"
#include <cstdio>
#include <cstdlib>
using namespace Journal::Starts;
static void Is(Kinds const& some, Kinds const& all, char const* want)
{
    std::string const got = Who(some, all);
    if (got != want) { std::printf("got \"%s\", want \"%s\"\n", got.c_str(), want); std::exit(1); }
}
int main()
{
    Kinds all;
    for (uint8_t r : { 1, 2, 3, 4, 5, 6, 7, 8, 10, 11 })
        for (uint8_t c : { 1, 2, 3, 4, 5, 6, 7, 8, 9, 11 })
            if (c != 11 || r == 4 || r == 6)
                all.insert({ r, c });
    auto pick = [&](auto&& f) { Kinds out; for (Kind const& k : all) if (f(k.first, k.second)) out.insert(k); return out; };
    Is(all, all, "every new character");
    Is(pick([](int, int c) { return c != 6; }), all, "every new character but Death Knights");
    Is(pick([](int r, int) { return r == 1; }), all, "every new Human");
    Is(pick([](int r, int c) { return r == 1 && c != 6; }), all, "every new Human but Death Knights");
    Is(pick([](int r, int) { return r == 2 || r == 8; }), all, "every new Orc or Troll");
    Is(pick([](int, int c) { return c == 11; }), all, "every new Druid");
    Is(pick([](int, int c) { return c == 1 || c == 2 || c == 6; }), all, "every new Warrior, Paladin, or Death Knight");
    Is(pick([](int r, int c) { return r == 6 && c == 11; }), all, "every new Tauren Druid");
    Is(pick([](int r, int) { return r == 2 || r == 5 || r == 6 || r == 8 || r == 10; }), all, "every new Horde character");
    Is({ { 1, 1 }, { 2, 3 } }, all, "some new characters: Warrior or Hunter");
    std::puts("starts test OK");
}

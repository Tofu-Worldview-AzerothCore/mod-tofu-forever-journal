// The server's GearScore and item level (src/JournalTofuGearScoreRules.h) against the addon's (addon/Journal/TofuGearScore.lua), on the gear of tools/gear_score_cases.lua.
// Run, from the repo: g++ -std=c++20 -Wall -Wextra -Isrc tools/gear_score_test.cpp -o /tmp/gear_score_test && lua5.1 tools/gear_score_cases.lua | /tmp/gear_score_test
// Expected: "gear score test OK (5000 characters)".
#include "JournalTofuGearScoreRules.h"
#include <cstdio>
#include <iostream>

using namespace Journal::GearScore;

int main()
{
    int cases = 0;
    int failed = 0;
    int hunter = 0;
    std::uint32_t score = 0;
    double level = 0;
    std::size_t count = 0;
    while (std::cin >> hunter >> score >> level >> count)
    {
        std::vector<Worn> items(count);
        for (Worn& item : items)
            std::cin >> item.slot >> item.type >> item.quality >> item.level >> item.enchanted;
        Result const result = Of(items, hunter != 0);
        ++cases;
        if (result.score != score || std::abs(result.level - level) > 0.00001)
        {
            ++failed;
            std::printf("FAILED character %d: the addon says %u and %.2f, the server %u and %.2f\n", cases, score, level, result.score, result.level);
        }
    }
    if (failed || !cases)
    {
        std::printf("gear score test FAILED: %d of %d\n", failed, cases);
        return 1;
    }
    std::printf("gear score test OK (%d characters)\n", cases);
    return 0;
}

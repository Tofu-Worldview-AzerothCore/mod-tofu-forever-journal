/*
 * mod-forever-journal, Tofu Worldview fork: the levels each dungeon is for, as the Pocket Portal (A.R.T.H.A.S's menu) has them. Quests and the instance list both read them.
 *
 * Released under the MIT License.
 */

#ifndef MOD_JOURNAL_TOFU_DUNGEON_LEVELS_H
#define MOD_JOURNAL_TOFU_DUNGEON_LEVELS_H

#include "Define.h"

namespace Journal
{
    // A zone's or a map's.
    struct LevelRange
    {
        uint32 id;
        uint8 low;
        uint8 high;
    };

    // By map. A dungeon of several wings: all of them. Raids aren't in it.
    inline constexpr LevelRange DUNGEON_LEVELS[] =
    {
        { 389, 12, 18 }, { 36, 16, 22 }, { 43, 16, 22 }, { 33, 17, 23 }, { 48, 20, 26 }, { 34, 21, 27 }, { 47, 23, 29 }, { 90, 24, 30 },
        { 189, 29, 42 }, { 129, 33, 39 }, { 70, 36, 42 }, { 349, 42, 50 }, { 209, 42, 48 }, { 109, 46, 52 }, { 230, 46, 58 }, { 429, 54, 60 },
        { 229, 56, 60 }, { 289, 57, 60 }, { 329, 58, 60 }, { 543, 60, 62 }, { 542, 61, 63 }, { 547, 62, 64 }, { 546, 63, 65 }, { 557, 64, 66 },
        { 558, 65, 67 }, { 560, 66, 68 }, { 556, 67, 69 }, { 545, 68, 70 }, { 555, 69, 70 }, { 540, 69, 70 }, { 554, 70, 70 }, { 553, 70, 70 },
        { 552, 70, 70 }, { 269, 70, 70 }, { 574, 70, 72 }, { 576, 71, 73 }, { 601, 72, 74 }, { 619, 73, 75 }, { 600, 74, 76 }, { 608, 75, 77 },
        { 604, 76, 78 }, { 599, 77, 79 }, { 602, 79, 80 }, { 578, 79, 80 }, { 575, 79, 80 }, { 595, 79, 80 },
    };

    inline LevelRange const* DungeonLevels(uint32 map)
    {
        for (LevelRange const& r : DUNGEON_LEVELS)
            if (r.id == map)
                return &r;
        return nullptr;
    }
}

#endif

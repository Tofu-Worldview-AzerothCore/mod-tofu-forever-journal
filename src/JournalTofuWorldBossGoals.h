/*
 * mod-forever-journal, Tofu Worldview fork: the achievements for world bosses killed at the level of their time (claude/cj/achievements/dungeons.md, World bosses).
 *
 * IDs: 61910 Azeroth's five that everyone can meet, 61911 Outland's two, and 61912 all eight, Lord Kazzak included, whom only a Progression character before stage 8 can see. They are in the block of JournalTofuDungeons.h, whose guard keeps random and addclass bots out. Rows and texts: the internal repo's tools/tofu-achievements/ (dungeons.tsv).
 *
 * A kill counts when nobody was more than BELOW levels under the boss: no player who fought it (pets, healers, and bots included), and no online member of their groups, wherever that member is. The highest level seen between the pull and the kill decides. Game masters are left out.
 * Every criterion is a kill of a creature that does not exist (Goals::MadeUpAsset), which JournalTofuWorldBossGoals.cpp advances. A boss counts for its set and for all eight.
 *
 * Released under the MIT License.
 */

#ifndef MOD_JOURNAL_TOFU_WORLD_BOSS_GOALS_H
#define MOD_JOURNAL_TOFU_WORLD_BOSS_GOALS_H

#include "Define.h"

namespace Journal::WorldBossGoals
{
    constexpr uint32 AZEROTH = 61910;
    constexpr uint32 OUTLAND = 61911;
    constexpr uint32 ALL = 61912;

    constexpr uint8 BELOW = 3; // the boss's level less this is the highest a player may have: 60 for a level 63 boss, 70 for a level 73 one

    struct Boss
    {
        uint32 creature = 0;
        uint32 set = 0; // its criterion of AZEROTH or OUTLAND, 0 for none
        uint32 all = 0; // its criterion of ALL
    };

    constexpr Boss BOSSES[] =
    {
        { 6109, 64733, 64740 },  // Azuregos
        { 14887, 64734, 64741 }, // Ysondre
        { 14888, 64735, 64742 }, // Lethon
        { 14889, 64736, 64743 }, // Emeriss
        { 14890, 64737, 64744 }, // Taerar
        { 17711, 64738, 64745 }, // Doomwalker
        { 18728, 64739, 64746 }, // Doom Lord Kazzak
        { 12397, 0, 64747 },     // Lord Kazzak
    };

    constexpr Boss const* Find(uint32 creature)
    {
        for (Boss const& b : BOSSES)
            if (b.creature == creature)
                return &b;
        return nullptr;
    }

    constexpr bool Allows(uint8 bossLevel, uint8 highest) { return highest + BELOW <= bossLevel; }
}

void AddJournalTofuWorldBossGoals();

#endif

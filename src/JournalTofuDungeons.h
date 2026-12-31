/*
 * mod-forever-journal, Tofu Worldview fork: the dungeon and raid achievements (claude/cj/achievements/dungeons.md).
 *
 * IDs: 61610 to 61999. Every boss (Clean Sweep) 61610 to 61659, every rare creature (Rare Sighting) 61670 to 61686, a meta for each expansion 61690 to 61692, every boss of an Outland dungeon on heroic 61693 to 61708, and the final bosses killed with no deaths (Deathless) or in time (Quick Work) 61709 to 61909, and the world bosses 61910 to 61912 (JournalTofuWorldBossGoals.h); the rest is free. Their rows and names come from the internal repo (tools/tofu-achievements/achievements/dungeons.tsv). The core completes the first four sets: one stock kill criterion a boss or rare creature, counted for good over any number of visits. 9390 (Molten Core) and 9423 (The Escape From Durnholde), of mod-retail-achievements, are timed kills too (tools/tofu-achievements/retail_kills.tsv).
 *
 * Deathless and Quick Work: FINALS below, a row for each final boss and difficulty. Both ask that nobody on the map was of a higher level than the boss as fought, bots included and game masters left out.
 *   Deathless: nobody died and nobody too high came in since the instance began. A dungeon takes 2 to 10 players, a raid 2 or more. mod_forever_journal_tofu_dungeon_visit (acore_characters) keeps an instance's deaths and highest level over a restart.
 *   Quick Work: the clock starts when the boss or one of its PARTS enters combat, and runs while at least one of them can be attacked and at least one living player has control. It starts over once nobody has fought for 5 seconds, or none of these creatures for 15.
 *
 * An encounter without an ordinary kill of one creature has a criterion on a creature that does not exist (Goals::MadeUpAsset), which JournalTofuDungeons.cpp advances for everyone in the instance:
 *   from the credit the instance's own script gives: Majordomo Executus (surrenders), the Illidari Council, the Chess and Opera events of Karazhan, and the Ring of Law of Blackrock Depths
 *   from the death of any one of several creatures: the Edge of Madness of Zul'Gurub, where one of four bosses comes
 *
 * Released under the MIT License.
 */

#ifndef MOD_JOURNAL_TOFU_DUNGEONS_H
#define MOD_JOURNAL_TOFU_DUNGEONS_H

#include "Define.h"

namespace Journal::Dungeons
{
    constexpr uint32 FIRST = 61610;
    constexpr uint32 LAST = 61999;

    // Of mod-retail-achievements: Boldly, You Sought the Power of Ragnaros, and Timeline Preserved.
    constexpr uint32 TIMED_RAGNAROS = 9390;
    constexpr uint32 TIMED_EPOCH_HUNTER = 9423;

    constexpr bool Is(uint32 achievement) { return (achievement >= FIRST && achievement <= LAST) || achievement == TIMED_RAGNAROS || achievement == TIMED_EPOCH_HUNTER; }

    // Every boss of an Outland dungeon: the core credits a heroic kill with the normal creature, so the map tells the two apart.
    constexpr bool IsNormalSweep(uint32 achievement) { return achievement >= 61635 && achievement <= 61650; }
    constexpr bool IsHeroicSweep(uint32 achievement) { return achievement >= 61693 && achievement <= 61708; }

    struct Encounter
    {
        uint32 creature = 0;   // the entry the core credits (instance_encounters.creditEntry), or the one that dies
        uint32 map = 0;
        uint32 criterion = 0;
    };

    // Credited by the instance's script.
    constexpr Encounter SCRIPTED[] =
    {
        { 10096, 230, 64114 }, // Ring of Law (High Justice Grimstone)
        { 12018, 409, 64207 }, // Majordomo Executus
        { 16812, 532, 64284 }, // Opera Event (Barnes), whichever play it was
        { 22520, 532, 64289 }, // Chess Event (the status bar)
        { 23426, 564, 64316 }, // The Illidari Council
    };

    // Any one of these.
    constexpr Encounter EITHER[] =
    {
        { 15082, 309, 64187 }, // Edge of Madness: Gri'lek, Hazza'rah, Renataki, and Wushoolay
        { 15083, 309, 64187 },
        { 15084, 309, 64187 },
        { 15085, 309, 64187 },
    };

    // A final boss. The time limits are here to tune; the achievement's texts name them too (internal repo).
    struct Final
    {
        uint32 creature = 0;
        uint32 map = 0;
        int8 mode = -1;        // Map::GetSpawnMode: 0 normal or 10 player, 1 heroic or 25 player, 2 and 3 heroic with 10 and 25; -1 any
        uint32 deathless = 0;  // criterion, 0 none
        uint32 timed = 0;      // criterion, 0 none
        uint32 seconds = 0;
    };

    constexpr Final FINALS[] =
    {
        { 11520, 389, -1, 64532, 64533, 45 }, // Ragefire Chasm
        { 639, 36, -1, 64534, 64535, 45 }, // Deadmines
        { 3654, 43, -1, 64536, 64537, 45 }, // Wailing Caverns
        { 4275, 33, -1, 64538, 64539, 45 }, // Shadowfang Keep
        { 4829, 48, -1, 64540, 64541, 45 }, // Blackfathom Deeps
        { 1716, 34, -1, 64542, 64543, 45 }, // The Stockade
        { 7800, 90, -1, 64544, 64545, 45 }, // Gnomeregan
        { 4421, 47, -1, 64546, 64547, 45 }, // Razorfen Kraul
        { 4543, 189, -1, 64548, 64549, 60 }, // Scarlet Monastery (Graveyard)
        { 6487, 189, -1, 64550, 64551, 60 }, // Scarlet Monastery (Library)
        { 3975, 189, -1, 64552, 64553, 60 }, // Scarlet Monastery (Armory)
        { 3977, 189, -1, 64554, 64555, 60 }, // Scarlet Monastery (Cathedral)
        { 7358, 129, -1, 64556, 64557, 60 }, // Razorfen Downs
        { 2748, 70, -1, 64558, 64559, 60 }, // Uldaman
        { 7267, 209, -1, 64560, 64561, 60 }, // Zul'Farrak
        { 12258, 349, -1, 64562, 64563, 60 }, // Maraudon (Orange Crystals)
        { 12236, 349, -1, 64564, 64565, 60 }, // Maraudon (Purple Crystals)
        { 12201, 349, -1, 64566, 64567, 60 }, // Maraudon (Pristine Waters)
        { 5709, 109, -1, 64568, 64569, 60 }, // Sunken Temple
        { 9019, 230, -1, 64570, 64571, 90 }, // Blackrock Depths
        { 9568, 229, -1, 64572, 64573, 90 }, // Lower Blackrock Spire
        { 10363, 229, -1, 64574, 64575, 90 }, // Upper Blackrock Spire
        { 11492, 429, -1, 64576, 64577, 90 }, // Dire Maul (East)
        { 11486, 429, -1, 64578, 64579, 90 }, // Dire Maul (West)
        { 11501, 429, -1, 64580, 64581, 90 }, // Dire Maul (North)
        { 1853, 289, -1, 64582, 64583, 90 }, // Scholomance
        { 10813, 329, -1, 64584, 64585, 90 }, // Stratholme (Main Gate)
        { 10440, 329, -1, 64586, 64587, 90 }, // Stratholme (Service Entrance)
        { 17536, 543, 0, 64588, 64589, 120 }, // Hellfire Ramparts
        { 17536, 543, 1, 64590, 64591, 120 }, // Heroic Hellfire Ramparts
        { 17377, 542, 0, 64592, 64593, 120 }, // The Blood Furnace
        { 17377, 542, 1, 64594, 64595, 120 }, // Heroic The Blood Furnace
        { 17942, 547, 0, 64596, 64597, 120 }, // The Slave Pens
        { 17942, 547, 1, 64598, 64599, 120 }, // Heroic The Slave Pens
        { 17882, 546, 0, 64600, 64601, 120 }, // The Underbog
        { 17882, 546, 1, 64602, 64603, 120 }, // Heroic The Underbog
        { 18344, 557, 0, 64604, 64605, 120 }, // Mana-Tombs
        { 18344, 557, 1, 64606, 64607, 120 }, // Heroic Mana-Tombs
        { 18373, 558, 0, 64608, 64609, 120 }, // Auchenai Crypts
        { 18373, 558, 1, 64610, 64611, 120 }, // Heroic Auchenai Crypts
        { 18096, 560, 0, 64612, 64613, 120 }, // The Escape From Durnholde
        { 18096, 560, 1, 64614, 20183, 30 }, // Heroic The Escape From Durnholde
        { 18473, 556, 0, 64615, 64616, 120 }, // Sethekk Halls
        { 18473, 556, 1, 64617, 64618, 120 }, // Heroic Sethekk Halls
        { 17798, 545, 0, 64619, 64620, 120 }, // The Steamvault
        { 17798, 545, 1, 64621, 64622, 120 }, // Heroic The Steamvault
        { 18708, 555, 0, 64623, 64624, 120 }, // Shadow Labyrinth
        { 18708, 555, 1, 64625, 64626, 120 }, // Heroic Shadow Labyrinth
        { 16808, 540, 0, 64627, 64628, 120 }, // The Shattered Halls
        { 16808, 540, 1, 64629, 64630, 120 }, // Heroic The Shattered Halls
        { 17881, 269, 0, 64631, 64632, 120 }, // Opening of the Dark Portal
        { 17881, 269, 1, 64633, 64634, 120 }, // Heroic Opening of the Dark Portal
        { 19220, 554, 0, 64635, 64636, 120 }, // The Mechanar
        { 19220, 554, 1, 64637, 64638, 120 }, // Heroic The Mechanar
        { 17977, 553, 0, 64639, 64640, 120 }, // The Botanica
        { 17977, 553, 1, 64641, 64642, 120 }, // Heroic The Botanica
        { 20912, 552, 0, 64643, 64644, 120 }, // The Arcatraz
        { 20912, 552, 1, 64645, 64646, 120 }, // Heroic The Arcatraz
        { 24664, 585, 0, 64647, 64648, 120 }, // Magisters' Terrace
        { 24664, 585, 1, 64649, 64650, 120 }, // Heroic Magisters' Terrace
        { 14834, 309, -1, 64651, 64652, 240 }, // Zul'Gurub
        { 15339, 509, -1, 64653, 64654, 180 }, // Ruins of Ahn'Qiraj
        { 11502, 409, -1, 64655, 20134, 180 }, // Molten Core
        { 11583, 469, -1, 64656, 64657, 360 }, // Blackwing Lair
        { 15727, 531, -1, 64658, 64659, 360 }, // Temple of Ahn'Qiraj
        { 15690, 532, -1, 64660, 64661, 240 }, // Karazhan
        { 19044, 565, -1, 64662, 64663, 240 }, // Gruul's Lair
        { 17257, 544, -1, 64664, 64665, 360 }, // Magtheridon's Lair
        { 21212, 548, -1, 64666, 64667, 480 }, // Serpentshrine Cavern
        { 19622, 550, -1, 64668, 64669, 900 }, // Tempest Keep
        { 17968, 534, -1, 64670, 64671, 300 }, // Hyjal Summit
        { 22917, 564, -1, 64672, 64673, 720 }, // The Black Temple
        { 23863, 568, -1, 64674, 64675, 300 }, // Zul'Aman
        { 25315, 580, -1, 64676, 64677, 600 }, // Sunwell Plateau
        { 301000, 249, -1, 64678, 0, 0 }, // Onyxia's Lair (Level 60)
        { 351019, 533, -1, 64679, 0, 0 }, // Naxxramas (Level 60)
        { 28860, 615, 0, 64680, 0, 0 }, // The Obsidian Sanctum 10
        { 28860, 615, 1, 64681, 0, 0 }, // The Obsidian Sanctum 25
        { 28859, 616, 0, 64682, 0, 0 }, // The Eye of Eternity 10
        { 28859, 616, 1, 64683, 0, 0 }, // The Eye of Eternity 25
        { 38433, 624, 0, 64684, 0, 0 }, // Vault of Archavon 10
        { 38433, 624, 1, 64685, 0, 0 }, // Vault of Archavon 25
        { 33288, 603, 0, 64686, 0, 0 }, // Ulduar 10
        { 33288, 603, 1, 64687, 0, 0 }, // Ulduar 25
        { 34564, 649, 0, 64688, 0, 0 }, // Trial of the Crusader 10
        { 34564, 649, 1, 64689, 0, 0 }, // Trial of the Crusader 25
        { 34564, 649, 2, 64690, 0, 0 }, // Trial of the Grand Crusader 10
        { 10184, 249, 0, 64691, 0, 0 }, // Onyxia's Lair 10
        { 10184, 249, 1, 64692, 0, 0 }, // Onyxia's Lair 25
        { 36597, 631, 0, 64693, 0, 0 }, // Icecrown Citadel 10
        { 36597, 631, 1, 64694, 0, 0 }, // Icecrown Citadel 25
        { 36597, 631, 2, 64695, 0, 0 }, // Heroic Icecrown Citadel 10
        { 36597, 631, 3, 64696, 0, 0 }, // Heroic Icecrown Citadel 25
        { 39863, 724, 0, 64697, 0, 0 }, // The Ruby Sanctum 10
        { 40142, 724, 0, 64697, 0, 0 }, // The Ruby Sanctum 10, the twilight side
        { 39863, 724, 1, 64698, 0, 0 }, // The Ruby Sanctum 25
        { 40142, 724, 1, 64698, 0, 0 }, // The Ruby Sanctum 25, the twilight side
        { 39863, 724, 2, 64699, 0, 0 }, // Heroic The Ruby Sanctum 10
        { 40142, 724, 2, 64699, 0, 0 }, // Heroic The Ruby Sanctum 10, the twilight side
        { 39863, 724, 3, 64700, 0, 0 }, // Heroic The Ruby Sanctum 25
        { 40142, 724, 3, 64700, 0, 0 }, // Heroic The Ruby Sanctum 25, the twilight side
        { 23954, 574, 0, 64701, 0, 0 }, // Utgarde Keep
        { 23954, 574, 1, 64702, 0, 0 }, // Heroic Utgarde Keep
        { 26723, 576, 0, 64703, 0, 0 }, // The Nexus
        { 26723, 576, 1, 64704, 0, 0 }, // Heroic The Nexus
        { 29120, 601, 0, 64705, 0, 0 }, // Azjol-Nerub
        { 29120, 601, 1, 64706, 0, 0 }, // Heroic Azjol-Nerub
        { 29311, 619, 0, 64707, 0, 0 }, // Ahn'kahet: The Old Kingdom
        { 29311, 619, 1, 64708, 0, 0 }, // Heroic Ahn'kahet: The Old Kingdom
        { 26632, 600, 0, 64709, 0, 0 }, // Drak'Tharon Keep
        { 26632, 600, 1, 64710, 0, 0 }, // Heroic Drak'Tharon Keep
        { 31134, 608, 0, 64711, 0, 0 }, // The Violet Hold
        { 31134, 608, 1, 64712, 0, 0 }, // Heroic The Violet Hold
        { 29306, 604, 0, 64713, 0, 0 }, // Gundrak
        { 29306, 604, 1, 64714, 0, 0 }, // Heroic Gundrak
        { 27978, 599, 0, 64715, 0, 0 }, // Halls of Stone
        { 27978, 599, 1, 64716, 0, 0 }, // Heroic Halls of Stone
        { 28923, 602, 0, 64717, 0, 0 }, // Halls of Lightning
        { 28923, 602, 1, 64718, 0, 0 }, // Heroic Halls of Lightning
        { 27656, 578, 0, 64719, 0, 0 }, // The Oculus
        { 27656, 578, 1, 64720, 0, 0 }, // Heroic The Oculus
        { 26861, 575, 0, 64721, 0, 0 }, // Utgarde Pinnacle
        { 26861, 575, 1, 64722, 0, 0 }, // Heroic Utgarde Pinnacle
        { 26533, 595, 0, 64723, 0, 0 }, // The Culling of Stratholme
        { 26533, 595, 1, 64724, 0, 0 }, // Heroic The Culling of Stratholme
        { 35451, 650, 0, 64725, 0, 0 }, // Trial of the Champion
        { 35451, 650, 1, 64726, 0, 0 }, // Heroic Trial of the Champion
        { 36502, 632, 0, 64727, 0, 0 }, // The Forge of Souls
        { 36502, 632, 1, 64728, 0, 0 }, // Heroic The Forge of Souls
        { 36658, 658, 0, 64729, 0, 0 }, // Pit of Saron
        { 36658, 658, 1, 64730, 0, 0 }, // Heroic Pit of Saron
        { 36954, 668, 0, 64731, 0, 0 }, // Halls of Reflection
        { 36954, 668, 1, 64732, 0, 0 }, // Heroic Halls of Reflection
    };

    // Fought before or beside the final boss: they start its clock and keep it running.
    struct Part
    {
        uint32 creature = 0;
        uint32 final = 0;
    };

    constexpr Part PARTS[] =
    {
        { 17537, 17536 }, // Hellfire Ramparts: Vazruden, and Nazan. Both have to die.
        { 10812, 10813 }, // Stratholme: Grand Crusader Dathrohan turns into Balnazzar
        { 12143, 11502 }, // Ragnaros: his Sons of Flame, while he is under the lava
        { 10162, 11583 }, // Nefarian: Lord Victor Nefarius and his drakonids
        { 14261, 11583 }, { 14262, 11583 }, { 14263, 11583 }, { 14264, 11583 }, { 14265, 11583 }, { 14302, 11583 },
        { 15589, 15727 }, // C'Thun: his eye
        { 17256, 17257 }, // Magtheridon: the Hellfire Channelers
        { 20060, 19622 }, { 20062, 19622 }, { 20063, 19622 }, { 20064, 19622 }, // Kael'thas: his advisors
        { 21268, 19622 }, { 21269, 19622 }, { 21270, 19622 }, { 21271, 19622 }, { 21272, 19622 }, { 21273, 19622 }, { 21274, 19622 }, // and his weapons
        { 22997, 22917 }, // Illidan: the Flames of Azzinoth
    };

    // Final bosses that do not die: a spell of the instance's script says that they are beaten.
    struct Beaten
    {
        uint32 spell = 0;   // instance_encounters.creditEntry
        uint32 final = 0;
        uint8 level = 0;    // 0: that of the creature that casts it
    };

    constexpr Beaten BEATEN[] =
    {
        { 58630, 26533, 0 },  // The Culling of Stratholme: Mal'Ganis gives up
        { 72830, 36954, 83 }, // Halls of Reflection: Jaina or Sylvanas casts it once the group has escaped the Lich King
    };

    constexpr uint32 NAZAN = 17536;
    constexpr uint32 VAZRUDEN = 17537;

    // The final boss a creature belongs to, 0 for none.
    constexpr uint32 FinalOf(uint32 creature)
    {
        for (Part const& p : PARTS)
            if (p.creature == creature)
                return p.final;
        for (Final const& f : FINALS)
            if (f.creature == creature)
                return creature;
        return 0;
    }

    constexpr bool HasFinal(uint32 map)
    {
        for (Final const& f : FINALS)
            if (f.map == map)
                return true;
        return false;
    }
}

void AddJournalTofuDungeons();

#endif

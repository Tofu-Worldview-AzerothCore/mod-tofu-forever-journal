/*
 * mod-forever-journal, Tofu Worldview fork: what the Stable's Bestiary (JournalTofuCollectStable.cpp) can't tell from the spawns: the tameable beasts that something calls, and the looks nobody can get. By hand (Chris, 2026-12-31).
 *
 * Only JournalTofuCollectStable.cpp includes this file.
 *
 * Released under the MIT License.
 */

#ifndef MOD_JOURNAL_TOFU_BEAST_LIST_H
#define MOD_JOURNAL_TOFU_BEAST_LIST_H

#include "Define.h"

namespace Journal::BeastList
{
    // One place where a tameable beast appears that has no spawn. Inside an instance the place is not told, so it may be 0. how: at most 40 letters; "Quest: " and its title for a quest. The pets of other creatures are not in it, because they have an owner.
    struct Called
    {
        uint32 creature;
        uint16 map;
        float x;
        float y;
        float z;
        char const* how;
    };

    inline constexpr Called CALLED[] =
    {
        { 1511, 0, -13738.5f, -29.7f, 44.6f, "Quest: Stranglethorn Fever" }, // Enraged Silverback Gorilla
        { 1516, 0, -13738.5f, -29.7f, 44.6f, "Quest: Stranglethorn Fever" }, // Konda
        { 2707, 0, -407.0f, -2862.0f, 77.3f, "Quest: Summoning Shadra" }, // Shadra
        { 3257, 1, -435.0f, -3428.0f, 91.8f, "Quest: Ishamuhale" }, // Ishamuhale
        { 3475, 1, 453.9f, -3039.8f, 91.8f, "Quest: Echeyakee" }, // Echeyakee
        { 3619, 1, 7395.5f, -782.9f, 7.9f, "Use a Cat Figurine" }, // Ghost Saber
        { 4377, 1, -2747.3f, -2610.4f, 28.2f, "Called by Darkmist Widow" }, // Darkmist Hatchling
        { 5762, 43, -135.0f, 125.4f, -78.1f, "Called by Disciple of Naralex" }, // Deviate Moccasin
        { 7803, 1, -8851.9f, -4374.9f, 44.6f, "Quest: Rescue OOX-17/TN!" }, // Scorpid Duneburrower
        { 9684, 1, -7196.4f, -2405.6f, -217.3f, "Quest: The Bait for Lar'korwi" }, // Lar'korwi
        { 10040, 1, -7968.5f, -1097.0f, -327.1f, "Quest: Pawn Captures Queen" }, // Gorishi Hive Guard
        { 10737, 1, 8072.4f, -3833.8f, 690.0f, "Quest: Shy-Rotam" }, // Shy-Rotam
        { 10741, 1, 8072.4f, -3833.8f, 690.0f, "Called by Shy-Rotam" }, // Sian-Rotam
        { 10882, 1, -5008.3f, -2118.9f, 83.7f, "Quest: Arikara" }, // Arikara
        { 14965, 309, 0.0f, 0.0f, 0.0f, "Called by High Priestess Jeklik" }, // Frenzied Bloodseeker Bat
        { 15041, 309, 0.0f, 0.0f, 0.0f, "Called by High Priestess Mar'li" }, // Spawn of Mar'li
        { 15622, 531, -8578.0f, 1940.5f, -0.1f, "Called by Vekniss Warrior" }, // Vekniss Borer
        { 17034, 530, -1332.3f, 4061.7f, 116.8f, "From a Kaliri Nest" }, // Female Kaliri Hatchling
        { 17034, 530, -1324.8f, 4040.6f, 116.8f, "From a Kaliri Nest" }, // Female Kaliri Hatchling
        { 17034, 530, -1167.7f, 4214.6f, 50.0f, "From a Kaliri Nest" }, // Female Kaliri Hatchling
        { 17034, 530, -1200.2f, 4116.7f, 61.3f, "From a Kaliri Nest" }, // Female Kaliri Hatchling
        { 17034, 530, -1109.0f, 4175.8f, 40.9f, "From a Kaliri Nest" }, // Female Kaliri Hatchling
        { 17034, 530, -1114.9f, 4184.8f, 17.8f, "From a Kaliri Nest" }, // Female Kaliri Hatchling
        { 17034, 530, -1102.9f, 4210.7f, 55.6f, "From a Kaliri Nest" }, // Female Kaliri Hatchling
        { 17034, 530, -1099.3f, 4252.8f, 16.6f, "From a Kaliri Nest" }, // Female Kaliri Hatchling
        { 17034, 530, -1076.1f, 4176.8f, 38.1f, "From a Kaliri Nest" }, // Female Kaliri Hatchling
        { 17034, 530, -983.0f, 4230.9f, 42.1f, "From a Kaliri Nest" }, // Female Kaliri Hatchling
        { 17548, 532, 0.0f, 0.0f, 0.0f, "Called by Dorothee, at the opera" }, // Tito
        { 19055, 530, -2413.4f, 6914.5f, 25.0f, "Quest: Bring Me The Egg!" }, // Windroc Matriarch
        { 21373, 530, 1869.1f, 4950.6f, 148.9f, "What a Silkwing Larva turns into" }, // Silkwing
        { 21373, 530, 1656.3f, 4838.9f, 147.3f, "What a Silkwing Larva turns into" }, // Silkwing
        { 21373, 530, 1705.6f, 4803.2f, 145.0f, "What a Silkwing Larva turns into" }, // Silkwing
        { 21373, 530, 1629.5f, 4812.0f, 142.1f, "What a Silkwing Larva turns into" }, // Silkwing
        { 21373, 530, 1779.0f, 4787.4f, 145.4f, "What a Silkwing Larva turns into" }, // Silkwing
        { 21373, 530, 1825.8f, 4807.2f, 147.5f, "What a Silkwing Larva turns into" }, // Silkwing
        { 21373, 530, 1856.8f, 4787.4f, 147.8f, "What a Silkwing Larva turns into" }, // Silkwing
        { 21373, 530, 1861.3f, 4864.7f, 143.9f, "What a Silkwing Larva turns into" }, // Silkwing
        { 21373, 530, 1893.4f, 4865.1f, 145.4f, "What a Silkwing Larva turns into" }, // Silkwing
        { 21373, 530, 1904.8f, 4923.1f, 147.4f, "What a Silkwing Larva turns into" }, // Silkwing
        { 21373, 530, 1985.2f, 4932.3f, 141.1f, "What a Silkwing Larva turns into" }, // Silkwing
        { 21373, 530, 1974.8f, 4821.9f, 143.5f, "What a Silkwing Larva turns into" }, // Silkwing
        { 21373, 530, 2047.2f, 4915.6f, 145.5f, "What a Silkwing Larva turns into" }, // Silkwing
        { 21373, 530, 2049.0f, 4851.0f, 147.4f, "What a Silkwing Larva turns into" }, // Silkwing
        { 21373, 530, 2050.1f, 4871.1f, 146.0f, "What a Silkwing Larva turns into" }, // Silkwing
        { 21373, 530, 2090.5f, 4883.4f, 150.6f, "What a Silkwing Larva turns into" }, // Silkwing
        { 21373, 530, 2118.8f, 4909.5f, 149.5f, "What a Silkwing Larva turns into" }, // Silkwing
        { 21373, 530, 2012.0f, 4805.8f, 144.0f, "What a Silkwing Larva turns into" }, // Silkwing
        { 21373, 530, 1944.0f, 4738.6f, 143.4f, "What a Silkwing Larva turns into" }, // Silkwing
        { 21373, 530, 1925.4f, 4776.7f, 144.4f, "What a Silkwing Larva turns into" }, // Silkwing
        { 21373, 530, 1980.3f, 4800.9f, 146.6f, "What a Silkwing Larva turns into" }, // Silkwing
        { 21373, 530, 1825.4f, 4731.9f, 144.9f, "What a Silkwing Larva turns into" }, // Silkwing
        { 21373, 530, 1877.1f, 4764.1f, 145.2f, "What a Silkwing Larva turns into" }, // Silkwing
        { 21373, 530, 1869.9f, 4702.8f, 140.0f, "What a Silkwing Larva turns into" }, // Silkwing
        { 21373, 530, 1652.0f, 4711.2f, 143.5f, "What a Silkwing Larva turns into" }, // Silkwing
        { 21373, 530, 1618.4f, 4730.0f, 140.0f, "What a Silkwing Larva turns into" }, // Silkwing
        { 21373, 530, 1622.0f, 4748.3f, 142.3f, "What a Silkwing Larva turns into" }, // Silkwing
        { 21373, 530, 1651.8f, 4718.3f, 142.0f, "What a Silkwing Larva turns into" }, // Silkwing
        { 21373, 530, 1617.1f, 4814.8f, 141.0f, "What a Silkwing Larva turns into" }, // Silkwing
        { 21373, 530, 1622.5f, 4749.7f, 142.0f, "What a Silkwing Larva turns into" }, // Silkwing
        { 21373, 530, 1643.5f, 4712.3f, 143.1f, "What a Silkwing Larva turns into" }, // Silkwing
        { 21373, 530, 1613.6f, 4811.6f, 140.3f, "What a Silkwing Larva turns into" }, // Silkwing
        { 21470, 530, 1575.6f, 6920.1f, 158.4f, "Called by Lashh'an Wing Guard" }, // Angered Arakkoa Protector
        { 21470, 530, 1591.4f, 6952.0f, 156.7f, "Called by Lashh'an Wing Guard" }, // Angered Arakkoa Protector
        { 21470, 530, 1570.0f, 6976.9f, 156.3f, "Called by Lashh'an Wing Guard" }, // Angered Arakkoa Protector
        { 21470, 530, 1568.1f, 6942.6f, 156.9f, "Called by Lashh'an Wing Guard" }, // Angered Arakkoa Protector
        { 21470, 530, 1615.2f, 6980.6f, 160.0f, "Called by Lashh'an Wing Guard" }, // Angered Arakkoa Protector
        { 21470, 530, 1648.7f, 6917.4f, 158.5f, "Called by Lashh'an Wing Guard" }, // Angered Arakkoa Protector
        { 21470, 530, 1671.3f, 6989.1f, 156.9f, "Called by Lashh'an Wing Guard" }, // Angered Arakkoa Protector
        { 21470, 530, 1653.1f, 6940.8f, 169.6f, "Called by Lashh'an Wing Guard" }, // Angered Arakkoa Protector
        { 21470, 530, 1655.5f, 6877.6f, 145.3f, "Called by Lashh'an Wing Guard" }, // Angered Arakkoa Protector
        { 21470, 530, 1697.6f, 6903.2f, 163.0f, "Called by Lashh'an Wing Guard" }, // Angered Arakkoa Protector
        { 21470, 530, 1735.3f, 6910.0f, 142.7f, "Called by Lashh'an Wing Guard" }, // Angered Arakkoa Protector
        { 21470, 530, 1721.1f, 6943.4f, 147.5f, "Called by Lashh'an Wing Guard" }, // Angered Arakkoa Protector
        { 23163, 530, -3860.1f, 3299.9f, 274.4f, "Called at a Skull Pile" }, // Gezzarak the Huntress
        { 23163, 530, -4000.7f, 3290.9f, 284.1f, "Called at a Skull Pile" }, // Gezzarak the Huntress
        { 23163, 530, -4150.5f, 3044.7f, 315.3f, "Called at a Skull Pile" }, // Gezzarak the Huntress
        { 23163, 530, -3923.3f, 3020.4f, 356.7f, "Called at a Skull Pile" }, // Gezzarak the Huntress
        { 23163, 530, -3905.1f, 3114.5f, 328.4f, "Called at a Skull Pile" }, // Gezzarak the Huntress
        { 23163, 530, -4174.4f, 3182.3f, 316.4f, "Called at a Skull Pile" }, // Gezzarak the Huntress
        { 23163, 530, -3689.8f, 3321.3f, 282.9f, "Called at a Skull Pile" }, // Gezzarak the Huntress
        { 23206, 530, -3860.1f, 3299.9f, 274.4f, "Called by Darkscreecher Akkarai" }, // Akkarai Hatchling
        { 23206, 530, -4000.7f, 3290.9f, 284.1f, "Called by Darkscreecher Akkarai" }, // Akkarai Hatchling
        { 23206, 530, -4150.5f, 3044.7f, 315.3f, "Called by Darkscreecher Akkarai" }, // Akkarai Hatchling
        { 23206, 530, -3923.3f, 3020.4f, 356.7f, "Called by Darkscreecher Akkarai" }, // Akkarai Hatchling
        { 23206, 530, -3905.1f, 3114.5f, 328.4f, "Called by Darkscreecher Akkarai" }, // Akkarai Hatchling
        { 23206, 530, -4174.4f, 3182.3f, 316.4f, "Called by Darkscreecher Akkarai" }, // Akkarai Hatchling
        { 23206, 530, -3689.8f, 3321.3f, 282.9f, "Called by Darkscreecher Akkarai" }, // Akkarai Hatchling
        { 24287, 571, 2341.0f, -5488.2f, 241.6f, "From a Water Plant" }, // Caldemere Snapper
        { 24287, 571, 2291.8f, -5263.2f, 222.1f, "From a Water Plant" }, // Caldemere Snapper
        { 24287, 571, 2300.0f, -5367.0f, 222.6f, "From a Water Plant" }, // Caldemere Snapper
        { 24287, 571, 2336.3f, -5251.7f, 216.6f, "From a Water Plant" }, // Caldemere Snapper
        { 24287, 571, 2296.2f, -5292.1f, 216.4f, "From a Water Plant" }, // Caldemere Snapper
        { 26586, 571, 4322.9f, -3693.6f, 263.9f, "Quest: Mr. Floppy's Perilous Adventure" }, // Hungry Worg
        { 30093, 571, 5762.1f, -2954.4f, 273.8f, "From Yggdras when it dies" }, // Yggdras Worm
        { 31636, 0, -12682.2f, -217.2f, 37.6f, "Called by King Bangalash" }, // Jungle Panther
    };

    // Looks that nobody can get, with the reason, at most 48 letters: listed, and in no total. One that a tameable beast stands in the world with counts all the same, whatever is said here.
    struct Gone
    {
        uint32 look;    // mod_forever_journal_tofu_stable_look
        char const* why;
    };

    inline constexpr Gone GONE[] =
    {
        { 1006288, "Only test creatures have it" }, // Whelp: black
        { 1014335, "Not tameable: Bor'gorok Wolf" }, // Warhound: burgundy
        { 1014336, "Not tameable: Kor'kron Riding Wolf" }, // Warhound: white
        { 1014573, "Not tameable: Swift Brown Wolf" }, // Warhound: brown
        { 1014574, "Not tameable: Kor'kron Riding Wolf" }, // Warhound: gray
        { 1014575, "Not tameable: Kor'kron Riding Wolf" }, // Warhound: light gray
        { 1014776, "Not tameable: Frostwolf Howler" }, // Warhound: Frostwolf
        { 1017283, "Never released" }, // Ghost wolf
        { 1029260, "Not tameable: Stabled Orgrimmar Wolf" }, // Warhound: gray, tournament
        { 1029283, "Not tameable: Swift Horde Wolf" }, // Warhound: dark, tournament
        { 2006080, "Not tameable: Riding Tiger" }, // Riding saber: white
        { 2009230, "Never released" }, // Tiger: green
        { 2009956, "Not tameable: Frostsaber Companion" }, // Saber: white, riding
        { 2014331, "Not tameable: Swift Frostsaber" }, // Armored saber: white
        { 2019607, "Only test creatures have it" }, // Spirit tiger: gem
        { 2025501, "Not tameable: Sanctum Sentry" }, // Spirit tiger: black
        { 2029041, "Not tameable: Sanctum Sentry" }, // Spirit tiger: dark
        { 3026198, "Not tameable: Crystalweb Weaver" }, // Spiked spider: crystal
        { 3026273, "Not tameable: Icetip Crawler" }, // Spiked spider: violet
        { 3026775, "Not tameable: Deep Crawler" }, // Bone spider: ochre
        { 3026776, "Not tameable: Hadronox" }, // Bone spider: slate
        { 3027976, "Not tameable: Bone Spider" }, // Bone spider: brown
        { 4022467, "Not tameable: Amani Bear" }, // War bear: black
        { 4023964, "Not tameable: Ursoc" }, // Bear: brown, diseased
        { 4026358, "Not tameable: Brunnhildar Warbear" }, // Armored bear: white
        { 4030059, "Not tameable: Thistle Cub" }, // Bear cub: brown
        { 4030060, "Not tameable: Thistle Cub" }, // Bear cub: blue
        { 7016882, "Not tameable: Torgos" }, // Outland buzzard: green
        { 7016884, "Never released" }, // Outland buzzard: yellow
        { 11015271, "Not tameable: Ohgan" }, // Armored raptor: orange
        { 26005207, "Not tameable: Molly" }, // Parrot: red
        { 26005505, "Not tameable: Opus" }, // Parrot: crimson
        { 26005865, "Not tameable: Polly" }, // Parrot: green
        { 26006298, "Not tameable: Jia" }, // Owl: blue
        { 26009555, "Not tameable: Opus" }, // Parrot: white
        { 26009557, "Not tameable: Opus" }, // Parrot: orange
        { 26016428, "Not tameable: Eye of Honor Hold" }, // Owl: spirit
        { 26020998, "Not tameable: Skywing" }, // Parrot: lavender
        { 27016898, "Never released" }, // Outland wind serpent: fifth pattern
        { 27016899, "Never released" }, // Outland wind serpent: sixth pattern
        { 30019663, "Not tameable: Sunblade Dragonhawk" }, // Dragonhawk: fourth pattern
        { 30021831, "Not tameable: Jan'alai" }, // Dragonhawk: sixth pattern
        { 30022860, "Not tameable: Silver Riding Dragonhawk" }, // Dragonhawk: fifth pattern
        { 30029695, "Not tameable: Sunreaver Dragonhawk" }, // Riding dragonhawk: Sunreaver
        { 31019839, "Never released" }, // Ravager: sixth pattern
        { 31019848, "Never released" }, // Ravager: ninth pattern
        { 31020066, "Never released" }, // Ravager: seventh pattern
        { 31020067, "Never released" }, // Ravager: fifth pattern
        { 31020068, "Never released" }, // Ravager: eighth pattern
        { 32018719, "Never released" }, // Warp stalker: blue
        { 32019997, "Never released" }, // Warp stalker: red
        { 34021423, "Not tameable: Wrangled Aether Ray" }, // Riding nether ray: purple
        { 35014557, "Not tameable: Spitting Cobra" }, // Serpent: olive
        { 35026420, "Not tameable: Slad'ran Viper" }, // Serpent: violet
        { 38017093, "Never released" }, // Outland chimaera: white
        { 38017094, "Never released" }, // Outland chimaera: yellow
        { 42026935, "Not tameable: Tamed Jormungar" }, // Giant jormungar: blue
        { 42026968, "Not tameable: Jormuttar" }, // Giant jormungar: pale
        { 42029816, "Not tameable: Hungry Jormungar" }, // Jormungar: green
        { 44006633, "No beast has it" }, // Silithid: blue
        { 44007350, "No beast has it" }, // Wasp: purple
        { 44011090, "Never released" }, // Wasp: yellow
        { 44011091, "No beast has it" }, // Silithid: copper
        { 44019401, "No beast has it" }, // Nether ray: wyrm-colored
        { 44026359, "Not tameable: Sapphire Hive Queen" }, // Great wasp: crystal
    };
}

#endif

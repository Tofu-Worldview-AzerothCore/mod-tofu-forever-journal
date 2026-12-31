/*
 * mod-forever-journal, Tofu Worldview fork: what World's Rares and Elite & World Bosses list beside what the data tells by itself (JournalTofuBounty.cpp). By hand, because the data can't tell it: which elites are bosses, where one stands that a quest, an object, or a script calls, and which rares nobody can meet.
 *
 * An elite is a boss here when it is outdoors, a player can kill it, it stands alone or comes when it is called, and it has at least 12 times the health of its level or a group quest asks for it (Chris, 2026-12-31). Checked against the scripts at core 020e207: one that turns friendly, can't be attacked, or dies by somebody else's hand is not in it.
 *
 * JournalTofuBounty.cpp includes this file, and JournalIndex.cpp for the abilities and loot of the bosses.
 *
 * Released under the MIT License.
 */

#ifndef MOD_JOURNAL_TOFU_BOUNTY_LIST_H
#define MOD_JOURNAL_TOFU_BOUNTY_LIST_H

#include "Define.h"

namespace Journal::BountyList
{
    // A boss with a spawn of its own. how: what the player needs for it, at most 48 letters; null when it is simply there. "Quest: " and the quest's title is shown as a quest.
    struct Boss
    {
        uint32 creature;
        char const* how;
    };

    inline constexpr Boss BOSSES[] =
    {
        { 334, nullptr }, // Gath'Ilzogg
        { 412, nullptr }, // Stitches
        { 448, nullptr }, // Hogger
        { 486, nullptr }, // Tharil'zun
        { 522, nullptr }, // Mor'Ladim
        { 731, nullptr }, // King Bangalash
        { 1060, nullptr }, // Mogh the Undying
        { 1210, nullptr }, // Chok'sul
        { 1492, nullptr }, // Gorlash
        { 2417, nullptr }, // Grel'borg the Miser
        { 2745, nullptr }, // Ambassador Infernus
        { 3984, nullptr }, // Nancy Vishas
        { 5312, nullptr }, // Lethlas
        { 5314, nullptr }, // Phantim
        { 5718, nullptr }, // Rothos
        { 5760, nullptr }, // Lord Azrethoc
        { 7288, nullptr }, // Grand Foreman Puzik Gallywix
        { 7665, "Quest: Uniting the Shattered Amulet" }, // Grol the Destroyer
        { 7666, "Quest: Uniting the Shattered Amulet" }, // Archmage Allistarj
        { 7667, "Quest: Uniting the Shattered Amulet" }, // Lady Sevine
        { 7846, nullptr }, // Teremus the Devourer
        { 8197, nullptr }, // Chronalis
        { 9376, nullptr }, // Blazerunner
        { 10664, nullptr }, // Scryer
        { 10992, nullptr }, // Enraged Panther
        { 12337, nullptr }, // Crimson Courier
        { 12339, "Quest: The Scarlet Oracle, Demetria" }, // Demetria
        { 12496, nullptr }, // Dreamtracker
        { 12497, nullptr }, // Dreamroarer
        { 12498, nullptr }, // Dreamstalker
        { 12803, nullptr }, // Lord Lakmaeran
        { 12899, nullptr }, // Axtroz
        { 12900, nullptr }, // Somnus
        { 13602, nullptr }, // The Abominable Greench
        { 14454, nullptr }, // The Windreaver
        { 14457, nullptr }, // Princess Tempestria
        { 14461, nullptr }, // Baron Charr
        { 14464, nullptr }, // Avalanchion
        { 15196, nullptr }, // Deathclasp
        { 15541, nullptr }, // Twilight Marauder Morna
        { 16245, nullptr }, // Luzran
        { 16246, nullptr }, // Knucklerot
        { 16329, nullptr }, // Dar'Khan Drathir
        { 16357, nullptr }, // Anok'suten
        { 16358, nullptr }, // Kel'gash the Wicked
        { 16394, nullptr }, // Pallid Horror
        { 17057, nullptr }, // Blacktalon the Savage
        { 18044, nullptr }, // Rajis Fyashe
        { 18046, nullptr }, // Rajah Haghazed
        { 18069, "Quest: The Ring of Blood: The Final Challenge" }, // Mogor
        { 18257, nullptr }, // Gutripper
        { 18258, nullptr }, // Bach'lor
        { 18259, nullptr }, // Banthar
        { 18281, nullptr }, // Boglash
        { 18290, nullptr }, // Tusker
        { 18338, nullptr }, // Highlord Kruul
        { 18411, nullptr }, // Durn the Hungerer
        { 18423, nullptr }, // Cho'war the Pillager
        { 18535, nullptr }, // Demos, Overseer of Hate
        { 18536, nullptr }, // Xirkos, Overseer of Fear
        { 18567, nullptr }, // Mo'arg Master Planner
        { 18648, nullptr }, // Stonegazer
        { 18707, nullptr }, // Torgos
        { 18733, nullptr }, // Fel Reaver
        { 18945, nullptr }, // Pit Commander
        { 19191, nullptr }, // Arazzius the Cruel
        { 19264, nullptr }, // Force-Commander Gorax
        { 19312, nullptr }, // Drillmaster Zurok
        { 19554, "Quest: Dimensius the All-Devouring" }, // Dimensius the All-Devouring
        { 19847, nullptr }, // Levixus
        { 19940, nullptr }, // Apex
        { 20132, nullptr }, // Socrethar
        { 20138, nullptr }, // Culuthas
        { 20202, nullptr }, // Cragskaar
        { 20216, nullptr }, // Grulloc
        { 20243, nullptr }, // Scrapped Fel Reaver
        { 20454, "Quest: Nexus-King Salhadaar" }, // Nexus-King Salhadaar
        { 20483, nullptr }, // Naberius
        { 20600, nullptr }, // Maggoc
        { 20682, nullptr }, // Terokkarantula
        { 20757, nullptr }, // Fingrom
        { 20772, nullptr }, // Netherock
        { 20800, nullptr }, // Forgemaster Morug
        { 20801, nullptr }, // Silroth
        { 21164, nullptr }, // Netharel
        { 21168, nullptr }, // Theras
        { 21171, nullptr }, // Alandien
        { 21178, nullptr }, // Varedis
        { 21315, nullptr }, // Ruul the Darkener
        { 21500, nullptr }, // Morgroron
        { 21501, nullptr }, // Makazradon
        { 21979, nullptr }, // Val'zareq the Conqueror
        { 22006, nullptr }, // Shadowlord Deathwail
        { 22011, nullptr }, // Corok the Mighty
        { 22012, nullptr }, // Chancellor Bloodleaf
        { 22199, nullptr }, // Slaag
        { 22357, nullptr }, // Reth'hedron the Subduer
        { 22441, "Quest: Evil Draws Near" }, // Teribus the Cursed
        { 22911, nullptr }, // Vim'gol the Vile
        { 23267, nullptr }, // Arvoar the Rapacious
        { 23269, nullptr }, // Barash the Den Mother
        { 23283, nullptr }, // Lady Sinestra
        { 24019, nullptr }, // Glacion
        { 24371, nullptr }, // Megalith
        { 24547, nullptr }, // Hozzer
        { 25601, nullptr }, // Prince Valanar
        { 25618, "Quest: Foolish Endeavors" }, // Varidus the Flenser
        { 25804, nullptr }, // Harold Lane
        { 26360, nullptr }, // Rattlebore
        { 26828, nullptr }, // Magister Keldonus
        { 26836, nullptr }, // Gigantaur
        { 26838, nullptr }, // Dreadtalon
        { 26858, nullptr }, // Sarathstra
        { 27006, nullptr }, // Bonesunder
        { 27007, nullptr }, // Iceshatter
        { 27008, nullptr }, // Bloodfeast
        { 27009, nullptr }, // Drakegore
        { 27018, nullptr }, // Shade of Arugal
        { 27105, nullptr }, // Kreug Oathbreaker
        { 27210, nullptr }, // High General Abbendis
        { 27249, "Quest: The Plume of Alystros" }, // Alystros the Verdant Keeper
        { 27334, nullptr }, // Onslaught Commander Iustus
        { 27509, nullptr }, // Captain Brightwater
        { 27511, nullptr }, // Captain Zorna
        { 27578, nullptr }, // Goremaw
        { 27579, nullptr }, // Varlam
        { 27580, nullptr }, // Selas
        { 27693, nullptr }, // Reconstructed Wyrm
        { 27762, nullptr }, // High Shaman Bloodpaw
        { 27859, nullptr }, // Vanthryn the Merciless
        { 27860, nullptr }, // Luthion the Vile
        { 28103, "Quest: Reclamation" }, // Urgreth of the Thousand Tombs
        { 28208, "Quest: Reclamation" }, // Hailscorn
        { 28212, "Quest: Reclamation" }, // Bythius the Flesh-Shaper
        { 28243, nullptr }, // Thrym
        { 28255, nullptr }, // Malas the Corrupter
        { 28659, nullptr }, // Artruis the Heartless
        { 28683, nullptr }, // Stable Master Kitrik
        { 29542, nullptr }, // Archbishop Landgren
        { 29664, nullptr }, // Ragemane
        { 29794, nullptr }, // Sirana Iceshriek
        { 29872, "Quest: The Storm King's Vengeance" }, // Algar the Chosen
        { 30300, "Quest: The Iron Colossus" }, // Iron Colossus
        { 30378, nullptr }, // Iydallus
        { 30698, "Quest: The Flesh Giant Champion" }, // Morbidus
        { 30829, "Quest: The Air Stands Still" }, // Salranax the Flesh Render
        { 30830, "Quest: The Air Stands Still" }, // Underking Talonox
        { 30831, "Quest: The Air Stands Still" }, // High Priest Yath'amon
        { 31099, "Quest: The Battle For The Ebon Hold" }, // Patchwerk
        { 31159, "Quest: The Rider of Blood" }, // Baelok
        { 31160, "Quest: The Rider of the Unholy" }, // Rokir
        { 31161, "Quest: The Rider of Frost" }, // Sapph
        { 31198, nullptr }, // Coprous the Defiled
        { 31283, nullptr }, // Orbaz Bloodbane
        { 31399, nullptr }, // Foreman Thaldrin
        { 33687, nullptr }, // Chillmaw
    };

    // One place where a boss or a rare appears that has no spawn: a creature called at several places has a row for each. from, until: the stages it comes at, 0 for its zone's own and for good. event: the holiday it belongs to (game_event), 0 for none.
    struct Called
    {
        uint32 creature;
        uint16 map;
        float x;
        float y;
        float z;
        uint8 from;
        uint8 until;
        uint16 event;
        char const* how;
    };

    inline constexpr Called CALLED[] =
    {
        { 1494, 0, -14598.6f, 76.1f, -11.2f, 0, 0, 0, "Quest: Facing Negolash" }, // Negolash
        { 1840, 0, 2683.6f, -1926.7f, 72.1f, 0, 0, 0, "Quest: In Dreams" }, // Grand Inquisitor Isillien
        { 2707, 0, -407.0f, -2862.0f, 77.3f, 0, 0, 0, "Quest: Summoning Shadra" }, // Shadra
        { 2755, 0, -931.7f, -3111.8f, 48.5f, 0, 0, 0, "Quest: Summoning the Princess" }, // Myzrael
        { 2937, 1, -2360.6f, -4102.4f, 6.9f, 0, 0, 0, "Quest: The Star, the Hand and the Heart" }, // Dagun the Ravenous
        { 6239, 0, 332.8f, -1473.0f, 42.3f, 0, 0, 0, "Quest: The Summoning" }, // Cyclonian
        { 6549, 1, -4031.6f, -3393.0f, 39.0f, 0, 0, 0, "Quest: The Exorcism" }, // Demon of the Orb
        { 7664, 0, -11234.4f, -2842.7f, 157.9f, 0, 0, 0, "Quest: You Are Rakh'likh, Demon" }, // Razelikh the Defiler
        { 11980, 530, -4204.9f, 316.4f, 122.5f, 0, 0, 0, "Quest: Zuluhed the Whacked" }, // Zuluhed the Whacked
        { 14435, 1, -6241.8f, 1717.1f, 4.3f, 0, 0, 0, "Quest: Thunderaan the Windseeker" }, // Prince Thunderaan
        { 14530, 1, -7724.2f, 1676.4f, 7.1f, 0, 0, 0, "Hunter quest: Stave of the Ancients" }, // Solenor the Slayer
        { 14533, 1, -7134.8f, -630.7f, -267.8f, 0, 0, 0, "Hunter quest: Stave of the Ancients" }, // Simone the Seductress
        { 14534, 0, -8317.0f, -1006.6f, 177.7f, 0, 0, 0, "Hunter quest: Stave of the Ancients" }, // Klinfran the Crazed
        { 14535, 1, 7909.7f, -4598.7f, 710.3f, 0, 0, 0, "Hunter quest: Stave of the Ancients" }, // Artorius the Doombringer
        { 14688, 571, 8182.5f, 3489.8f, 625.5f, 0, 0, 0, "Quests of the Battle at Valhalas" }, // Prince Sandoval
        { 14862, 1, -7276.4f, 852.3f, 3.6f, 0, 0, 0, "Quest: The Calling" }, // Emissary Roman'khan
        { 15203, 1, -7898.4f, 1891.3f, 9.2f, 0, 0, 0, "Called at a Greater Wind Stone" }, // Prince Skaldrenox
        { 15203, 1, -7005.5f, 1158.2f, 10.9f, 0, 0, 0, "Called at a Greater Wind Stone" }, // Prince Skaldrenox
        { 15203, 1, -6749.1f, 1647.1f, 8.1f, 0, 0, 0, "Called at a Greater Wind Stone" }, // Prince Skaldrenox
        { 15204, 1, -7898.4f, 1891.3f, 9.2f, 0, 0, 0, "Called at a Greater Wind Stone" }, // High Marshal Whirlaxis
        { 15204, 1, -7005.5f, 1158.2f, 10.9f, 0, 0, 0, "Called at a Greater Wind Stone" }, // High Marshal Whirlaxis
        { 15204, 1, -6749.1f, 1647.1f, 8.1f, 0, 0, 0, "Called at a Greater Wind Stone" }, // High Marshal Whirlaxis
        { 15205, 1, -7898.4f, 1891.3f, 9.2f, 0, 0, 0, "Called at a Greater Wind Stone" }, // Baron Kazum
        { 15205, 1, -7005.5f, 1158.2f, 10.9f, 0, 0, 0, "Called at a Greater Wind Stone" }, // Baron Kazum
        { 15205, 1, -6749.1f, 1647.1f, 8.1f, 0, 0, 0, "Called at a Greater Wind Stone" }, // Baron Kazum
        { 15206, 1, -7928.5f, 1938.1f, 5.8f, 0, 0, 0, "Called at a Wind Stone" }, // The Duke of Cynders
        { 15206, 1, -6999.0f, 1226.7f, 9.2f, 0, 0, 0, "Called at a Wind Stone" }, // The Duke of Cynders
        { 15206, 1, -6716.9f, 1677.3f, 8.4f, 0, 0, 0, "Called at a Wind Stone" }, // The Duke of Cynders
        { 15207, 1, -7928.5f, 1938.1f, 5.8f, 0, 0, 0, "Called at a Wind Stone" }, // The Duke of Fathoms
        { 15207, 1, -6999.0f, 1226.7f, 9.2f, 0, 0, 0, "Called at a Wind Stone" }, // The Duke of Fathoms
        { 15207, 1, -6716.9f, 1677.3f, 8.4f, 0, 0, 0, "Called at a Wind Stone" }, // The Duke of Fathoms
        { 15208, 1, -7928.5f, 1938.1f, 5.8f, 0, 0, 0, "Called at a Wind Stone" }, // The Duke of Shards
        { 15208, 1, -6999.0f, 1226.7f, 9.2f, 0, 0, 0, "Called at a Wind Stone" }, // The Duke of Shards
        { 15208, 1, -6716.9f, 1677.3f, 8.4f, 0, 0, 0, "Called at a Wind Stone" }, // The Duke of Shards
        { 15220, 1, -7928.5f, 1938.1f, 5.8f, 0, 0, 0, "Called at a Wind Stone" }, // The Duke of Zephyrs
        { 15220, 1, -6999.0f, 1226.7f, 9.2f, 0, 0, 0, "Called at a Wind Stone" }, // The Duke of Zephyrs
        { 15220, 1, -6716.9f, 1677.3f, 8.4f, 0, 0, 0, "Called at a Wind Stone" }, // The Duke of Zephyrs
        { 15305, 1, -7898.4f, 1891.3f, 9.2f, 0, 0, 0, "Called at a Greater Wind Stone" }, // Lord Skwol
        { 15305, 1, -7005.5f, 1158.2f, 10.9f, 0, 0, 0, "Called at a Greater Wind Stone" }, // Lord Skwol
        { 15305, 1, -6749.1f, 1647.1f, 8.1f, 0, 0, 0, "Called at a Greater Wind Stone" }, // Lord Skwol
        { 15467, 1, 7559.0f, -2840.0f, 450.0f, 0, 0, 7, "Fireworks at Lake Elune'ara" }, // Omen
        { 15554, 1, -5101.0f, -5085.6f, 926.2f, 0, 0, 0, "Quest: Decoy!" }, // Number Two
        { 15571, 1, 3483.0f, -6692.8f, -2.4f, 0, 0, 0, "Quest: The Wrath of Neptulon" }, // Maws
        { 16179, 532, -10961.0f, -1940.1f, 46.2f, 0, 0, 0, "One of three, after the Servants' Quarters" }, // Hyakiss the Lurker
        { 16180, 532, -10945.8f, -2040.2f, 49.5f, 0, 0, 0, "One of three, after the Servants' Quarters" }, // Shadikith the Glider
        { 16181, 532, -10899.9f, -2085.6f, 49.5f, 0, 0, 0, "One of three, after the Servants' Quarters" }, // Rokad the Ravager
        { 17592, 530, -1121.5f, -12600.8f, 134.0f, 0, 0, 0, "Quest: Razormaw" }, // Razormaw
        { 18182, 530, -879.8f, 8691.0f, 252.5f, 0, 0, 0, "Quest: Gurok the Usurper" }, // Gurok the Usurper
        { 18398, 530, -709.0f, 7882.4f, 46.1f, 0, 0, 0, "Quests of the Ring of Blood" }, // Brokentoe
        { 18399, 530, -718.0f, 7871.6f, 45.3f, 0, 0, 0, "Quests of the Ring of Blood" }, // Murkblood Twin
        { 18400, 530, -709.6f, 7882.9f, 46.1f, 0, 0, 0, "Quests of the Ring of Blood" }, // Rokdar the Sundered Lord
        { 18401, 530, -708.9f, 7883.3f, 46.2f, 0, 0, 0, "Quests of the Ring of Blood" }, // Skra'gath
        { 18402, 530, -706.0f, 7866.7f, 45.1f, 0, 0, 0, "Quests of the Ring of Blood" }, // Warmaul Champion
        { 18533, 530, -3506.6f, 4079.8f, 92.9f, 0, 0, 0, "Quest: Skywing" }, // Luanga the Imprisoner
        { 18544, 530, 3780.2f, 1458.3f, -150.0f, 0, 0, 0, "Quest: Securing the Celestial Ridge" }, // Veraku
        { 19055, 530, -2413.4f, 6914.5f, 25.0f, 0, 0, 0, "Quest: Bring Me The Egg!" }, // Windroc Matriarch
        { 19305, 530, 114.3f, 4841.9f, 76.2f, 0, 0, 0, "Quest: Natural Remedies" }, // Goliathon
        { 19851, 530, 3148.7f, 3233.9f, 97.7f, 0, 0, 0, "Quest: You, Robot" }, // Negatron
        { 19963, 530, 2870.6f, 4814.2f, 283.7f, 0, 0, 0, "Quest: You're Fired!" }, // Doomcryer
        { 20555, 530, 3703.5f, 5387.7f, -4.4f, 0, 0, 0, "Quest: Showdown" }, // Goc
        { 21181, 530, -3802.9f, 2594.5f, 92.7f, 0, 0, 0, "Quest: The Cipher of Damnation" }, // Cyrukh the Firelord
        { 21410, 530, -4057.3f, 1511.8f, 90.9f, 0, 0, 0, "Quest: The Bundle of Bloodthistle" }, // Blood Lord Zarath
        { 21838, 530, -3788.9f, 3507.5f, 286.9f, 0, 0, 0, "Called at the Ancient Skull Pile" }, // Terokk
        { 22275, 530, 2101.0f, 7122.9f, 365.1f, 0, 0, 0, "Called at an Apexis Monument" }, // Apexis Guardian
        { 22275, 530, 2533.5f, 7033.1f, 368.2f, 0, 0, 0, "Called at an Apexis Monument" }, // Apexis Guardian
        { 22275, 530, 1928.8f, 7359.5f, 364.8f, 0, 0, 0, "Called at an Apexis Monument" }, // Apexis Guardian
        { 22275, 530, 2726.4f, 7283.4f, 368.8f, 0, 0, 0, "Called at an Apexis Monument" }, // Apexis Guardian
        { 22275, 530, 4014.6f, 5337.5f, 270.0f, 0, 0, 0, "Called at an Apexis Monument" }, // Apexis Guardian
        { 22275, 530, 3906.1f, 5102.0f, 270.4f, 0, 0, 0, "Called at an Apexis Monument" }, // Apexis Guardian
        { 22275, 530, 4064.6f, 5589.6f, 267.4f, 0, 0, 0, "Called at an Apexis Monument" }, // Apexis Guardian
        { 22281, 530, 2909.9f, 6797.2f, 365.7f, 0, 0, 0, "Called at a Fel Crystal Prism" }, // Galvanoth
        { 22281, 530, 2988.6f, 7130.0f, 369.0f, 0, 0, 0, "Called at a Fel Crystal Prism" }, // Galvanoth
        { 22281, 530, 3080.9f, 6914.9f, 369.3f, 0, 0, 0, "Called at a Fel Crystal Prism" }, // Galvanoth
        { 22281, 530, 2810.3f, 7006.1f, 376.1f, 0, 0, 0, "Called at a Fel Crystal Prism" }, // Galvanoth
        { 22281, 530, 1385.9f, 7392.3f, 371.1f, 0, 0, 0, "Called at a Fel Crystal Prism" }, // Galvanoth
        { 22281, 530, 1280.6f, 7164.5f, 377.2f, 0, 0, 0, "Called at a Fel Crystal Prism" }, // Galvanoth
        { 22281, 530, 1616.6f, 7207.1f, 375.5f, 0, 0, 0, "Called at a Fel Crystal Prism" }, // Galvanoth
        { 22281, 530, 1673.5f, 7377.4f, 375.6f, 0, 0, 0, "Called at a Fel Crystal Prism" }, // Galvanoth
        { 22374, 530, -248.4f, 3032.9f, -65.6f, 0, 0, 0, "Quest: The Foot of the Citadel" }, // Hand of Kargath
        { 22910, 530, 3478.6f, 5550.7f, 7.8f, 0, 0, 0, "Quest: Into the Soulgrinder" }, // Skulloc Soulgrinder
        { 23061, 530, 2060.6f, 7418.5f, 391.1f, 0, 0, 0, "Called at Rivendark's Egg" }, // Rivendark
        { 23152, 530, -3571.6f, 480.7f, 22.7f, 0, 0, 0, "In the battle by Xi'ri" }, // Vagath
        { 23161, 530, -3860.1f, 3299.9f, 274.4f, 0, 0, 0, "Called at a Skull Pile" }, // Darkscreecher Akkarai
        { 23161, 530, -4000.7f, 3290.9f, 284.1f, 0, 0, 0, "Called at a Skull Pile" }, // Darkscreecher Akkarai
        { 23161, 530, -4150.5f, 3044.7f, 315.3f, 0, 0, 0, "Called at a Skull Pile" }, // Darkscreecher Akkarai
        { 23161, 530, -3923.3f, 3020.4f, 356.7f, 0, 0, 0, "Called at a Skull Pile" }, // Darkscreecher Akkarai
        { 23161, 530, -3905.1f, 3114.5f, 328.4f, 0, 0, 0, "Called at a Skull Pile" }, // Darkscreecher Akkarai
        { 23161, 530, -4174.4f, 3182.3f, 316.4f, 0, 0, 0, "Called at a Skull Pile" }, // Darkscreecher Akkarai
        { 23161, 530, -3689.8f, 3321.3f, 282.9f, 0, 0, 0, "Called at a Skull Pile" }, // Darkscreecher Akkarai
        { 23162, 530, -3860.1f, 3299.9f, 274.4f, 0, 0, 0, "Called at a Skull Pile" }, // Vakkiz the Windrager
        { 23162, 530, -4000.7f, 3290.9f, 284.1f, 0, 0, 0, "Called at a Skull Pile" }, // Vakkiz the Windrager
        { 23162, 530, -4150.5f, 3044.7f, 315.3f, 0, 0, 0, "Called at a Skull Pile" }, // Vakkiz the Windrager
        { 23162, 530, -3923.3f, 3020.4f, 356.7f, 0, 0, 0, "Called at a Skull Pile" }, // Vakkiz the Windrager
        { 23162, 530, -3905.1f, 3114.5f, 328.4f, 0, 0, 0, "Called at a Skull Pile" }, // Vakkiz the Windrager
        { 23162, 530, -4174.4f, 3182.3f, 316.4f, 0, 0, 0, "Called at a Skull Pile" }, // Vakkiz the Windrager
        { 23162, 530, -3689.8f, 3321.3f, 282.9f, 0, 0, 0, "Called at a Skull Pile" }, // Vakkiz the Windrager
        { 23163, 530, -3860.1f, 3299.9f, 274.4f, 0, 0, 0, "Called at a Skull Pile" }, // Gezzarak the Huntress
        { 23163, 530, -4000.7f, 3290.9f, 284.1f, 0, 0, 0, "Called at a Skull Pile" }, // Gezzarak the Huntress
        { 23163, 530, -4150.5f, 3044.7f, 315.3f, 0, 0, 0, "Called at a Skull Pile" }, // Gezzarak the Huntress
        { 23163, 530, -3923.3f, 3020.4f, 356.7f, 0, 0, 0, "Called at a Skull Pile" }, // Gezzarak the Huntress
        { 23163, 530, -3905.1f, 3114.5f, 328.4f, 0, 0, 0, "Called at a Skull Pile" }, // Gezzarak the Huntress
        { 23163, 530, -4174.4f, 3182.3f, 316.4f, 0, 0, 0, "Called at a Skull Pile" }, // Gezzarak the Huntress
        { 23163, 530, -3689.8f, 3321.3f, 282.9f, 0, 0, 0, "Called at a Skull Pile" }, // Gezzarak the Huntress
        { 23165, 530, -3860.1f, 3299.9f, 274.4f, 0, 0, 0, "Called at a Skull Pile" }, // Karrog
        { 23165, 530, -4000.7f, 3290.9f, 284.1f, 0, 0, 0, "Called at a Skull Pile" }, // Karrog
        { 23165, 530, -4150.5f, 3044.7f, 315.3f, 0, 0, 0, "Called at a Skull Pile" }, // Karrog
        { 23165, 530, -3923.3f, 3020.4f, 356.7f, 0, 0, 0, "Called at a Skull Pile" }, // Karrog
        { 23165, 530, -3905.1f, 3114.5f, 328.4f, 0, 0, 0, "Called at a Skull Pile" }, // Karrog
        { 23165, 530, -4174.4f, 3182.3f, 316.4f, 0, 0, 0, "Called at a Skull Pile" }, // Karrog
        { 23165, 530, -3689.8f, 3321.3f, 282.9f, 0, 0, 0, "Called at a Skull Pile" }, // Karrog
        { 23261, 530, 3845.3f, 5220.0f, 295.4f, 0, 0, 0, "Called at Furywing's Egg" }, // Furywing
        { 23281, 530, 4176.5f, 5452.2f, 291.9f, 0, 0, 0, "Called at Insidion's Egg" }, // Insidion
        { 23282, 530, 2425.0f, 6933.4f, 409.6f, 0, 0, 0, "Called at Obsidia's Egg" }, // Obsidia
        { 23353, 530, 2909.9f, 6797.2f, 365.7f, 0, 0, 0, "Called at a Fel Crystal Prism" }, // Braxxus
        { 23353, 530, 2988.6f, 7130.0f, 369.0f, 0, 0, 0, "Called at a Fel Crystal Prism" }, // Braxxus
        { 23353, 530, 3080.9f, 6914.9f, 369.3f, 0, 0, 0, "Called at a Fel Crystal Prism" }, // Braxxus
        { 23353, 530, 2810.3f, 7006.1f, 376.1f, 0, 0, 0, "Called at a Fel Crystal Prism" }, // Braxxus
        { 23353, 530, 1385.9f, 7392.3f, 371.1f, 0, 0, 0, "Called at a Fel Crystal Prism" }, // Braxxus
        { 23353, 530, 1280.6f, 7164.5f, 377.2f, 0, 0, 0, "Called at a Fel Crystal Prism" }, // Braxxus
        { 23353, 530, 1616.6f, 7207.1f, 375.5f, 0, 0, 0, "Called at a Fel Crystal Prism" }, // Braxxus
        { 23353, 530, 1673.5f, 7377.4f, 375.6f, 0, 0, 0, "Called at a Fel Crystal Prism" }, // Braxxus
        { 23354, 530, 2909.9f, 6797.2f, 365.7f, 0, 0, 0, "Called at a Fel Crystal Prism" }, // Mo'arg Incinerator
        { 23354, 530, 2988.6f, 7130.0f, 369.0f, 0, 0, 0, "Called at a Fel Crystal Prism" }, // Mo'arg Incinerator
        { 23354, 530, 3080.9f, 6914.9f, 369.3f, 0, 0, 0, "Called at a Fel Crystal Prism" }, // Mo'arg Incinerator
        { 23354, 530, 2810.3f, 7006.1f, 376.1f, 0, 0, 0, "Called at a Fel Crystal Prism" }, // Mo'arg Incinerator
        { 23354, 530, 1385.9f, 7392.3f, 371.1f, 0, 0, 0, "Called at a Fel Crystal Prism" }, // Mo'arg Incinerator
        { 23354, 530, 1280.6f, 7164.5f, 377.2f, 0, 0, 0, "Called at a Fel Crystal Prism" }, // Mo'arg Incinerator
        { 23354, 530, 1616.6f, 7207.1f, 375.5f, 0, 0, 0, "Called at a Fel Crystal Prism" }, // Mo'arg Incinerator
        { 23354, 530, 1673.5f, 7377.4f, 375.6f, 0, 0, 0, "Called at a Fel Crystal Prism" }, // Mo'arg Incinerator
        { 23355, 530, 2909.9f, 6797.2f, 365.7f, 0, 0, 0, "Called at a Fel Crystal Prism" }, // Zarcsin
        { 23355, 530, 2988.6f, 7130.0f, 369.0f, 0, 0, 0, "Called at a Fel Crystal Prism" }, // Zarcsin
        { 23355, 530, 3080.9f, 6914.9f, 369.3f, 0, 0, 0, "Called at a Fel Crystal Prism" }, // Zarcsin
        { 23355, 530, 2810.3f, 7006.1f, 376.1f, 0, 0, 0, "Called at a Fel Crystal Prism" }, // Zarcsin
        { 23355, 530, 1385.9f, 7392.3f, 371.1f, 0, 0, 0, "Called at a Fel Crystal Prism" }, // Zarcsin
        { 23355, 530, 1280.6f, 7164.5f, 377.2f, 0, 0, 0, "Called at a Fel Crystal Prism" }, // Zarcsin
        { 23355, 530, 1616.6f, 7207.1f, 375.5f, 0, 0, 0, "Called at a Fel Crystal Prism" }, // Zarcsin
        { 23355, 530, 1673.5f, 7377.4f, 375.6f, 0, 0, 0, "Called at a Fel Crystal Prism" }, // Zarcsin
        { 23899, 1, -3897.4f, -4750.6f, -1.7f, 0, 0, 0, "Quest: Take Down Tethyr!" }, // Tethyr
        { 25801, 571, 2730.8f, 5273.4f, 71.6f, 0, 0, 0, "Quest: Ned, Lord of Rhinos..." }, // Nedar, Lord of Rhinos
        { 26633, 571, 4891.9f, -3843.9f, 337.6f, 0, 0, 0, "Quest: Ursoc, the Bear God" }, // Ursoc
        { 27002, 571, 2791.5f, 381.7f, 77.2f, 0, 0, 0, "Quest: Wanton Warlord" }, // Grom'thar the Thunderbringer
        { 27383, 571, 3678.8f, -875.4f, 77.4f, 0, 0, 0, "Quest: An End And A Beginning" }, // Thel'zan the Duskbringer
        { 27715, 571, 3242.8f, -2341.0f, 92.3f, 0, 0, 0, "Quests of the Conquest Pit" }, // Ironhide
        { 27716, 571, 3242.8f, -2341.0f, 92.3f, 0, 0, 0, "Quests of the Conquest Pit" }, // Torgg Thundertotem
        { 27717, 571, 3242.8f, -2341.0f, 92.3f, 0, 0, 0, "Quests of the Conquest Pit" }, // Rustblood
        { 27718, 571, 3242.8f, -2341.0f, 92.3f, 0, 0, 0, "Quests of the Conquest Pit" }, // Horgrenn Hellcleave
        { 27727, 571, 3251.9f, -2340.6f, 91.9f, 0, 0, 0, "Quests of the Conquest Pit" }, // Conqueror Krenna
        { 29028, 571, 6830.0f, -4526.0f, 442.0f, 0, 0, 0, "Quest: Convocation at Zol'Heb" }, // Prophet of Akali
        { 29895, 571, 5611.7f, -2302.8f, 289.5f, 0, 0, 0, "Quest: The Storm King's Vengeance" }, // Thrym
        { 30014, 571, 5762.1f, -2954.4f, 273.8f, 0, 0, 0, "Quests of the Amphitheater of Anguish" }, // Yggdras
        { 30017, 571, 5754.7f, -2939.5f, 286.3f, 0, 0, 0, "Quests of the Amphitheater of Anguish" }, // Stinkbeard
        { 30019, 571, 5776.9f, -2989.8f, 273.0f, 0, 0, 0, "Quests of the Amphitheater of Anguish" }, // Duke Singen
        { 30020, 571, 5754.7f, -2939.5f, 286.3f, 0, 0, 0, "Quests of the Amphitheater of Anguish" }, // Orinoko Tuskbreaker
        { 30022, 571, 5754.7f, -2939.5f, 286.3f, 0, 0, 0, "Quests of the Amphitheater of Anguish" }, // Vladof the Butcher
        { 30023, 571, 5754.7f, -2939.5f, 286.3f, 0, 0, 0, "Quests of the Amphitheater of Anguish" }, // Korrak the Bloodrager
        { 30024, 571, 5776.9f, -2989.8f, 273.0f, 0, 0, 0, "Quests of the Amphitheater of Anguish" }, // Gargoral the Water Lord
        { 30025, 571, 5776.9f, -2989.8f, 273.0f, 0, 0, 0, "Quests of the Amphitheater of Anguish" }, // Erathius, King of Dirt
        { 30026, 571, 5776.9f, -2989.8f, 273.0f, 0, 0, 0, "Quests of the Amphitheater of Anguish" }, // Az'Barin, Prince of the Gust
        { 30924, 571, 7229.4f, 3642.3f, 809.0f, 0, 0, 0, "Quest: Not-So-Honorable Combat" }, // Possessed Iskalder
        { 31016, 571, 7088.2f, 4380.1f, 872.3f, 0, 0, 0, "Quest: Banshee's Revenge" }, // Overthane Balargarde
        { 31222, 571, 8165.0f, 3451.0f, 627.2f, 0, 0, 0, "Quests of the Battle at Valhalas" }, // Khit'rix the Dark Master
        { 31242, 571, 8258.8f, 3599.1f, 677.6f, 0, 0, 0, "Quests of the Battle at Valhalas" }, // Sigrid Iceborn
        { 31271, 571, 8141.5f, 3488.1f, 627.0f, 0, 0, 0, "Quests of the Battle at Valhalas" }, // Carnage
        { 31277, 571, 8151.2f, 3462.9f, 672.1f, 0, 0, 0, "Quests of the Battle at Valhalas" }, // Thane Banahogg
        { 31565, 0, 1290.3f, 316.0f, -57.3f, 13, 0, 0, "Quest: The Battle For The Undercity" }, // Varimathras
        { 31844, 0, 1805.8f, 285.5f, 70.4f, 13, 0, 0, "Quest: The Battle For The Undercity" }, // Blight Aberration
        { 32162, 571, 7508.2f, 2601.4f, 534.7f, 0, 0, 0, "Quest: The Ironwall Rampart" }, // Grimkor the Wicked
        { 32300, 571, 8219.0f, 2187.1f, 499.8f, 0, 0, 0, "Quest: No Rest For The Wicked" }, // Alumeth the Ascended
        { 32483, 0, 1676.4f, 558.3f, -18.5f, 13, 0, 0, "Quest: The Battle For The Undercity" }, // Engorged Blight Worm
        { 32511, 0, 1573.4f, 398.5f, -65.9f, 13, 0, 0, "Quest: The Battle For The Undercity" }, // Khanok the Impassable
        { 32588, 571, 6342.6f, 2399.0f, 478.5f, 0, 0, 0, "Quest: The Hunter and the Prince" }, // Illidan Stormrage
        { 37976, 571, 4812.0f, -586.2f, 162.6f, 0, 0, 0, "Quest: The Sacred and the Corrupt" }, // Vegard the Unforgiven
        { 616143, 0, -7721.8f, -2227.8f, 135.4f, 6, 7, 0, "Called at a Necrotic Shard" }, // Shadow of Doom
        { 616143, 0, -7983.5f, -2427.3f, 129.1f, 6, 7, 0, "Called at a Necrotic Shard" }, // Shadow of Doom
        { 616143, 1, 3515.8f, -4156.1f, 106.5f, 6, 7, 0, "Called at a Necrotic Shard" }, // Shadow of Doom
        { 616143, 1, 3089.3f, -4221.5f, 97.2f, 6, 7, 0, "Called at a Necrotic Shard" }, // Shadow of Doom
        { 616143, 1, 3664.0f, -5546.1f, 18.7f, 6, 7, 0, "Called at a Necrotic Shard" }, // Shadow of Doom
        { 616143, 1, 7943.6f, -3868.4f, 695.3f, 6, 7, 0, "Called at a Necrotic Shard" }, // Shadow of Doom
        { 616143, 1, 7697.5f, -3868.1f, 687.1f, 6, 7, 0, "Called at a Necrotic Shard" }, // Shadow of Doom
        { 616143, 1, 7830.2f, -4214.0f, 675.2f, 6, 7, 0, "Called at a Necrotic Shard" }, // Shadow of Doom
        { 616143, 1, 6096.2f, -5050.7f, 794.5f, 6, 7, 0, "Called at a Necrotic Shard" }, // Shadow of Doom
        { 616143, 1, -7245.7f, -3552.0f, 13.2f, 6, 7, 0, "Called at a Necrotic Shard" }, // Shadow of Doom
        { 616143, 1, -8334.8f, -4207.6f, 12.8f, 6, 7, 0, "Called at a Necrotic Shard" }, // Shadow of Doom
        { 616143, 1, -8503.9f, -3834.4f, 23.5f, 6, 7, 0, "Called at a Necrotic Shard" }, // Shadow of Doom
        { 616143, 1, -8535.9f, -2713.1f, 18.9f, 6, 7, 0, "Called at a Necrotic Shard" }, // Shadow of Doom
        { 616143, 1, 6537.3f, -3487.3f, 642.0f, 6, 7, 0, "Called at a Necrotic Shard" }, // Shadow of Doom
        { 616143, 0, -11183.1f, -2992.2f, 8.4f, 6, 7, 0, "Called at a Necrotic Shard" }, // Shadow of Doom
        { 616143, 0, -11429.3f, -2810.6f, -0.4f, 6, 7, 0, "Called at a Necrotic Shard" }, // Shadow of Doom
        { 616143, 0, -11336.0f, -3145.9f, 6.2f, 6, 7, 0, "Called at a Necrotic Shard" }, // Shadow of Doom
        { 616143, 0, -11529.6f, -3285.6f, 9.0f, 6, 7, 0, "Called at a Necrotic Shard" }, // Shadow of Doom
        { 616143, 0, -8355.6f, -975.6f, 186.5f, 6, 7, 0, "Called at a Necrotic Shard" }, // Shadow of Doom
        { 616143, 0, 1926.7f, -3099.7f, 86.2f, 6, 7, 0, "Called at a Necrotic Shard" }, // Shadow of Doom
        { 616143, 0, 1613.0f, -3037.4f, 77.4f, 6, 7, 0, "Called at a Necrotic Shard" }, // Shadow of Doom
        { 616143, 0, 1785.1f, -2854.3f, 69.5f, 6, 7, 0, "Called at a Necrotic Shard" }, // Shadow of Doom
        { 616143, 0, 2341.8f, -4973.6f, 70.6f, 6, 7, 0, "Called at a Necrotic Shard" }, // Shadow of Doom
        { 9503000, 0, 2672.0f, -2478.3f, 72.7f, 0, 0, 0, "Quest: What the Blade Remembers" }, // Shade of Highlord Mograine
    };

    // Bosses whose quest only one faction has.
    struct Side
    {
        uint32 creature;
        bool alliance;  // else the Horde's
    };

    inline constexpr Side ONE_SIDE[] =
    {
        { 2707, false }, // Shadra
        { 17592, true }, // Razormaw
        { 22374, false }, // Hand of Kargath
        { 23899, true }, // Tethyr
        { 25618, false }, // Varidus the Flenser
        { 27383, true }, // Thel'zan the Duskbringer
        { 31565, false }, // Varimathras
        { 31844, false }, // Blight Aberration
        { 32483, true }, // Engorged Blight Worm
    };

    // Rares that nobody can meet, with the reason, at most 48 letters. Listed, and in no total.
    struct Gone
    {
        uint32 creature;
        char const* why;
    };

    inline constexpr Gone GONE[] =
    {
        { 601, "Never released" }, // Capo the Mean
        { 1849, "Never released" }, // Dreadwhisper
        { 5348, "Never released" }, // Dreamwatcher Forktongue
        { 5367, "Never released" }, // Scillia Daggerquil
        { 5789, "Never released" }, // Serra Mountainhome
        { 5790, "Never released" }, // Lizzle Sprysprocket
        { 5793, "Never released" }, // Captain Armistice
        { 5794, "Never released" }, // Thurmonde the Devout
        { 5795, "Never released" }, // Grash Thunderbrew
        { 5796, "Never released" }, // Ben
        { 8206, "Never released" }, // Soul of Tanaris
        { 9417, "Never released" }, // Sleeping Dragon
        { 10203, "Never released" }, // Berylgos
        { 10236, "Never released" }, // Wep
        { 10238, "Never released" }, // Staggon
        { 10239, "Never released" }, // Tepolar
        { 10818, "Never released" }, // Death Knight Soulbearer
        { 10820, "Never released" }, // Duke Ragereaver
        { 11580, "Never released" }, // Kelemis the Lifeless
        { 11676, "Never released" }, // Fjordune the Greater
        { 13977, "Never released" }, // Gash'nak the Cannibal
        { 14016, "Never released" }, // Ushalac the Gloomdweller
        { 14018, "Never released" }, // Rezrelek
        { 14019, "Never released" }, // Tatterhide
        { 14341, "Never released" }, // Felendor the Accuser
        { 14346, "Never released" }, // Captain Greshkil
        { 14697, "Scourge Invasion, not running here" }, // Lumbering Horror
        { 15796, "Never released" }, // Christmas Goraluk Anvilcrack
        { 16379, "Scourge Invasion, not running here" }, // Spirit of the Damned
        { 16380, "Scourge Invasion, not running here" }, // Bone Witch
        { 17075, "Never released" }, // Sandworm
    };

    // Rares of GM Island, whose other creatures are no part of the lists.
    inline constexpr uint32 ON_GM_ISLAND[] = { 900069 }; // Present Thief
}

#endif

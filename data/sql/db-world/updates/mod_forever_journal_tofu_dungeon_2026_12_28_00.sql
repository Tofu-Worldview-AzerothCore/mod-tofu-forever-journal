-- mod-forever-journal, Tofu Worldview fork: the phases of bosses whose health marks alone don't tell them (src/JournalAbilities.cpp, TimingOf). By hand, each read in its boss script at core 020e207. A new row needs the script read first; a boss with no row here has its marks from mod_forever_journal_tofu_dungeon_mark.
-- Health: the percentage it starts at, NULL when something else starts it (Note says what). Spells: what it uses then, with / between; the page shows those that the boss's list of abilities has, by name.

DROP TABLE IF EXISTS `mod_forever_journal_tofu_dungeon_phase`;
CREATE TABLE `mod_forever_journal_tofu_dungeon_phase` (
  `Entry` INT UNSIGNED NOT NULL COMMENT 'base creature entry',
  `Phase` TINYINT UNSIGNED NOT NULL,
  `Health` TINYINT UNSIGNED NULL,
  `Name` VARCHAR(40) NOT NULL,
  `Spells` VARCHAR(160) NOT NULL DEFAULT '',
  `Note` VARCHAR(120) NOT NULL DEFAULT '',
  PRIMARY KEY (`Entry`, `Phase`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='mod-forever-journal: boss phases, by hand';

INSERT INTO `mod_forever_journal_tofu_dungeon_phase` (`Entry`, `Phase`, `Health`, `Name`, `Spells`, `Note`) VALUES
-- Onyxia (boss_onyxia)
(10184, 1, 100, 'On the Ground', '18500/18435/68867/68868', ''),
(10184, 2, 65, 'In the Air', '18392/17086/68968', 'Whelps hatch and lair guards come'),
(10184, 3, 40, 'Back on the Ground', '18431/18435/68867/68868', ''),
-- Prince Malchezaar (boss_malchezaar)
(15690, 1, 100, 'Unarmed', '30843/30852/30854', 'Infernals fall in every phase'),
(15690, 2, 60, 'Axes in Hand', '12787/30901/30843/30852', ''),
(15690, 3, 30, 'Flying Axes', '30891/39095/30854/30843/30852', 'Infernals fall three times as often'),
-- Kel'Thuzad (boss_kelthuzad)
(15990, 1, NULL, 'His Minions', '', 'He joins the fight 3 min 48 sec after the pull'),
(15990, 2, 100, 'Kel''Thuzad', '28478/28479/27819/27810/27808/28410', ''),
(15990, 3, 45, 'Guardians of Icecrown', '28478/28479/27819/27810/27808/28410', 'Guardians join him'),
-- Kael'thas Sunstrider (boss_kaelthas)
(19622, 1, NULL, 'The Advisors', '', 'His four advisors, one after the other'),
(19622, 2, NULL, 'The Weapons', '36976', 'Seven weapons come to life'),
(19622, 3, NULL, 'All the Advisors', '36450', 'All four advisors again, at once'),
(19622, 4, 100, 'Kael''thas', '36805/36735/36723/36797/36834/36815/36819', ''),
(19622, 5, 50, 'Gravity Lapse', '35941/35869/36815/36805/36735/36723', ''),
-- Lady Vashj (boss_lady_vashj)
(21212, 1, 100, 'Lady Vashj', '38509/38280/38316/37770/38310', ''),
(21212, 2, 70, 'Behind the Barrier', '38112/38145', 'Ends when her four shield generators are down'),
(21212, 3, NULL, 'The Barrier Is Down', '38509/38280/38316/37770/38310', 'Sporebats come faster and faster'),
-- Illidan Stormrage (boss_illidan_stormrage)
(22917, 1, 100, 'On the Ground', '40832/40904/41917', ''),
(22917, 2, 65, 'In the Air', '40598/40585/39908', 'Ends when both Flames of Azzinoth are dead'),
(22917, 3, NULL, 'Back on the Ground', '40832/40904/41917/40932', 'He turns into a demon after a minute'),
(22917, 4, NULL, 'Demon Form', '41078/41126/41117', 'For a minute, then back on the ground'),
(22917, 5, 30, 'Maiev', '40832/40904/41917/40932/40683/40693', 'Maiev joins the fight; he still turns into a demon'),
-- Malygos (boss_malygos)
(28859, 1, 100, 'On the Platform', '56272/61693/56105', 'Power Sparks fly to him'),
(28859, 2, 50, 'Out of Reach', '61693/56430/56505', 'Ends when the Nexus Lords and Scions of Eternity are dead'),
(28859, 3, NULL, 'On Red Dragons', '57432/57430/57407/61693', 'The platform breaks'),
-- Algalon the Observer (boss_algalon_the_observer)
(32871, 1, 100, 'Collapsing Stars', '64395/64412/62301/64443', 'Collapsing Stars and Living Constellations come'),
(32871, 2, 20, 'Worm Holes', '64395/64412/62301/64443', 'Stars and constellations are gone; Worm Holes open'),
-- Yogg-Saron (boss_yoggsaron_sara and boss_yoggsaron)
(33288, 1, NULL, 'Sara', '63138/63134/63147', 'Ends when Sara falls'),
(33288, 2, NULL, 'Tentacles', '63830/63795/63891/63802/64132', 'Portals lead to his brain'),
(33288, 3, 30, 'Yogg-Saron', '64163/64465/64189', 'Starts when his brain is down to 30 percent, and he with it'),
-- The Lich King (boss_the_lich_king)
(36597, 1, 100, 'The Lich King', '70372/70358/70541/70337/73539', ''),
(36597, 2, 70, 'First Winter', '68981/72133/69104/69200', 'About a minute'),
(36597, 3, NULL, 'Val''kyr', '70541/69409/72762/69037', ''),
(36597, 4, 40, 'Second Winter', '72259/72133/69104/69200', 'About a minute'),
(36597, 5, NULL, 'Vile Spirits', '69409/72762/70498/68980', ''),
(36597, 6, 10, 'Fury of Frostmourne', '72350', 'The fight is won'),
-- Professor Putricide (boss_professor_putricide)
(36678, 1, 100, 'First Mixture', '70341/70351/70911', ''),
(36678, 2, 80, 'Second Mixture', '70341/70351/70911/70852/71255', ''),
(36678, 3, 35, 'Last Mixture', '70341/70911/70852/71255/72451', '');

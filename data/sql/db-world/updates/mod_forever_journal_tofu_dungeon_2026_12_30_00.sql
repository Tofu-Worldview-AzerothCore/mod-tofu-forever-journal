-- Tofu Worldview: what sets a boss apart from the others of its dungeon or raid, shown as a tag beside its name (claude/cj/pve.md, The index), and the loot of the holidays' boxes. Read once at startup by src/JournalIndex.cpp.
-- Kind: 1 a quest brings it, 2 the group summons it, 3 limited time (Event: the game event it comes with), 4 only some progression stages meet it. StageFrom: the first stage that can; StageUntil: the first that never meets it again (255: for good). How: how to bring it, shown on its page (at most 110 letters).
DROP TABLE IF EXISTS `mod_forever_journal_tofu_dungeon_tag`;
CREATE TABLE `mod_forever_journal_tofu_dungeon_tag` (
  `MapID` smallint unsigned NOT NULL,
  `Boss` tinyint unsigned NOT NULL,
  `Kind` tinyint unsigned NOT NULL,
  `Event` smallint unsigned NOT NULL DEFAULT 0,
  `StageFrom` tinyint unsigned NOT NULL DEFAULT 0,
  `StageUntil` tinyint unsigned NOT NULL DEFAULT 255,
  `How` varchar(110) NOT NULL DEFAULT '',
  PRIMARY KEY (`MapID`, `Boss`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
INSERT INTO `mod_forever_journal_tofu_dungeon_tag` (`MapID`, `Boss`, `Kind`, `Event`, `StageFrom`, `StageUntil`, `How`) VALUES
-- a quest
(109, 7, 1, 0, 0, 255, 'Use the Egg of Hakkar, from the quest The God Hakkar, at the Altar of Hakkar.'),
(229, 14, 1, 0, 0, 255, 'Light the Brazier of Beckoning, from the quests for Lord Valthalak''s Amulet.'),
(229, 15, 1, 0, 0, 255, 'Light the Brazier of Beckoning of the quest Mea Culpa, Lord Valthalak.'),
(230, 19, 1, 0, 0, 255, 'Set up the Banner of Provocation, from the quest The Challenge, before the Ring of Law starts.'),
(289, 13, 1, 0, 0, 255, 'Light the Brazier of Beckoning, from the quests for Lord Valthalak''s Amulet.'),
(289, 14, 1, 0, 0, 255, 'Use the Divination Scryer, from the paladin quest The Darkreaver Menace.'),
(329, 13, 1, 0, 0, 255, 'Light the Brazier of Beckoning, from the quests for Lord Valthalak''s Amulet.'),
(429, 16, 1, 0, 0, 255, 'Light the Brazier of Beckoning, from the quests for Lord Valthalak''s Amulet.'),
(429, 17, 1, 0, 0, 255, 'Comes for his steed during the warlock quest Dreadsteed of Xoroth.'),
(532, 10, 1, 0, 0, 255, 'Use the Blackened Urn, from the quest Nightbane, on the Master''s Terrace.'),
(557, 2, 1, 0, 0, 255, 'Open the stasis chamber with the key from the quest Stasis Chambers of the Mana-Tombs.'),
-- summoned
(209, 1, 2, 0, 0, 255, 'Strike the Gong of Zul''Farrak with the Mallet of Zul''Farrak.'),
(229, 4, 2, 0, 0, 255, 'Bring Omokk''s Head on a Roughshod Pike to Urok''s Tribute Pile.'),
(289, 0, 2, 0, 0, 255, 'Use the Blood of Innocents at the Brazier of the Herald.'),
(309, 6, 2, 0, 0, 255, 'Use a Mudskunk Lure at Pagle''s Pointe.'),
(329, 14, 2, 0, 0, 255, 'Open the postboxes of the city.'),
(556, 1, 2, 0, 0, 255, 'Use the Essence-Infused Moonstone at the Raven''s Claw.'),
-- limited time
(33, 9, 3, 8, 13, 255, 'Comes with Love is in the Air, by the Dungeon Finder.'),
(189, 8, 3, 12, 13, 255, 'Comes with Hallow''s End, by the Dungeon Finder.'),
(230, 20, 3, 24, 13, 255, 'Comes with Brewfest, by the Dungeon Finder.'),
(547, 3, 3, 1, 13, 255, 'Comes with the Midsummer Fire Festival, by the Dungeon Finder.'),
(309, 4, 3, 28, 0, 255, 'One of four that the Brazier of Madness calls. They change every two weeks.'),
(309, 10, 3, 27, 0, 255, 'One of four that the Brazier of Madness calls. They change every two weeks.'),
(309, 11, 3, 29, 0, 255, 'One of four that the Brazier of Madness calls. They change every two weeks.'),
(309, 12, 3, 30, 0, 255, 'One of four that the Brazier of Madness calls. They change every two weeks.'),
-- progression
(33, 8, 4, 0, 6, 7, 'Part of the Scourge Invasion.'),
(129, 4, 4, 0, 6, 7, 'Part of the Scourge Invasion.'),
(189, 7, 4, 0, 6, 7, 'Part of the Scourge Invasion.'),
(289, 15, 4, 0, 6, 7, 'Part of the Scourge Invasion.'),
(329, 15, 4, 0, 6, 7, 'Part of the Scourge Invasion.'),
(429, 18, 4, 0, 6, 7, 'Part of the Scourge Invasion.'),
(532, 11, 4, 0, 0, 13, 'Behind the Blood Drenched Door.');

-- Each of the four of the Edge of Madness is a boss of its own.
DELETE FROM `mod_forever_journal_boss_extra` WHERE `MapID` = 309 AND `Bit` = 4;
-- Chests, and kind 3: items that hold a holiday boss's loot of the day's first run.
DELETE FROM `mod_forever_journal_boss_extra` WHERE (`MapID`, `Bit`) IN ((33, 9), (189, 8), (230, 19), (230, 20), (547, 3));
INSERT INTO `mod_forever_journal_boss_extra` (`MapID`, `Bit`, `Kind`, `Difficulty`, `Entry`, `Flags`, `Comment`) VALUES
(33, 9, 3, 255, 54537, 0, 'Crown Chemical Co.: Heart-Shaped Box'),
(189, 8, 3, 255, 54516, 0, 'Headless Horseman: Loot-Filled Pumpkin'),
(230, 19, 1, 255, 181074, 0, 'BRD, Theldren: Arena Spoils'),
(230, 20, 3, 255, 54535, 0, 'Coren Direbrew: Keg-Shaped Treasure Chest'),
(547, 3, 1, 255, 187892, 0, 'Ahune: Ice Chest'),
(547, 3, 3, 255, 54536, 0, 'Ahune: Satchel of Chilled Goods');
DELETE FROM `mod_forever_journal_boss_reward` WHERE (`MapID`, `Bit`) IN ((33, 9), (189, 8), (230, 20), (547, 3));
INSERT INTO `mod_forever_journal_boss_reward` (`MapID`, `Bit`, `Entry`, `Difficulty`, `Sort`, `Text`) VALUES
(33, 9, 0, 255, 0, 'The day''s first run by the Dungeon Finder gives a Heart-Shaped Box. What it holds is in Loot, marked Chest.'),
(189, 8, 0, 255, 0, 'The day''s first run by the Dungeon Finder gives a Loot-Filled Pumpkin. What it holds is in Loot, marked Chest.'),
(230, 20, 0, 255, 0, 'The day''s first run by the Dungeon Finder gives a Keg-Shaped Treasure Chest. What it holds is in Loot, marked Chest.'),
(547, 3, 0, 255, 0, 'The day''s first run by the Dungeon Finder gives a Satchel of Chilled Goods. What it holds is in Loot, marked Chest.');

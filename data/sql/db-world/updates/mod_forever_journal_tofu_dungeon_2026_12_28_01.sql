-- Tofu Worldview: bosses that the core's encounter list lacks (claude/cj/pve.md, The index). Read once at startup by src/JournalIndex.cpp.
-- Boss: the boss's key. One the list has: Entry joins that encounter, and Name (when not NULL) replaces its name. Any other, below 32: a boss of its own, named after Entry when Name is NULL, listed before the boss with the key Before (NULL: last). The core credits nobody for such a boss, so its kill is recorded when it dies.
DROP TABLE IF EXISTS `mod_forever_journal_tofu_dungeon_boss`;
CREATE TABLE `mod_forever_journal_tofu_dungeon_boss` (
  `MapID` smallint unsigned NOT NULL,
  `Boss` tinyint unsigned NOT NULL,
  `Entry` int unsigned NOT NULL,
  `Before` tinyint unsigned DEFAULT NULL,
  `Name` varchar(60) DEFAULT NULL,
  `Comment` varchar(120) NOT NULL DEFAULT '',
  PRIMARY KEY (`MapID`, `Boss`, `Entry`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
INSERT INTO `mod_forever_journal_tofu_dungeon_boss` (`MapID`, `Boss`, `Entry`, `Before`, `Name`, `Comment`) VALUES
(36, 1, 642, NULL, NULL, 'The Deadmines: Sneed''s Shredder, which Sneed climbs out of'),
(189, 6, 3976, NULL, NULL, 'Scarlet Monastery: Scarlet Commander Mograine, fought with High Inquisitor Whitemane'),
(608, 0, 29315, NULL, 'Erekem', 'The Violet Hold: called First Prisoner, but the core credits it for Erekem alone'),
(608, 1, 29316, NULL, 'Moragg', 'The Violet Hold: called Second Prisoner, but the core credits it for Moragg alone'),
(608, 3, 29313, 2, NULL, 'The Violet Hold: Ichoron'),
(608, 4, 29266, 2, NULL, 'The Violet Hold: Xevozz'),
(608, 5, 29312, 2, NULL, 'The Violet Hold: Lavanthor'),
(608, 6, 29314, 2, NULL, 'The Violet Hold: Zuramat the Obliterator'),
(631, 12, 37126, 9, NULL, 'Icecrown Citadel: Sister Svalna, on the way to Valithria Dreamwalker');

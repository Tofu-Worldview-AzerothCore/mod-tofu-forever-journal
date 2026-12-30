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
(631, 12, 37126, 9, NULL, 'Icecrown Citadel: Sister Svalna, on the way to Valithria Dreamwalker'),
-- Brought by a quest or an item, or there only for a holiday or some progression stages (their tags: mod_forever_journal_tofu_dungeon_2026_12_30_00.sql).
(33, 8, 614682, 3, NULL, 'Shadowfang Keep: Sever, of the Scourge Invasion'),
(33, 9, 36296, NULL, 'The Crown Chemical Co.', 'Shadowfang Keep: Apothecary Hummel stands for the three'),
(129, 4, 614686, 3, NULL, 'Razorfen Downs: Lady Falther''ess, of the Scourge Invasion'),
(189, 7, 614693, 1, NULL, 'Scarlet Monastery, Graveyard: Scorn, of the Scourge Invasion'),
(189, 8, 23682, NULL, NULL, 'Scarlet Monastery, Graveyard: the Headless Horseman'),
(229, 14, 16080, 8, NULL, 'Lower Blackrock Spire: Mor Grayhoof'),
(229, 15, 16042, 13, NULL, 'Upper Blackrock Spire: Lord Valthalak'),
(230, 19, 16059, 4, NULL, 'Blackrock Depths: Theldren, in the Ring of Law'),
(230, 20, 23872, NULL, NULL, 'Blackrock Depths: Coren Direbrew'),
(289, 13, 16118, 12, NULL, 'Scholomance: Kormok'),
(289, 14, 14516, 12, NULL, 'Scholomance: Death Knight Darkreaver'),
(289, 15, 614695, 12, NULL, 'Scholomance: Lord Blackwood, of the Scourge Invasion'),
(309, 4, 15083, NULL, 'Hazza''rah', 'Zul''Gurub: the Edge of Madness, which the core credits for Hazza''rah alone'),
(309, 10, 15082, NULL, NULL, 'Zul''Gurub, Edge of Madness: Gri''lek'),
(309, 11, 15084, NULL, NULL, 'Zul''Gurub, Edge of Madness: Renataki'),
(309, 12, 15085, NULL, NULL, 'Zul''Gurub, Edge of Madness: Wushoolay'),
(329, 13, 16101, 6, 'Jarien and Sothos', 'Stratholme: Jarien'),
(329, 13, 16102, 6, 'Jarien and Sothos', 'Stratholme: Sothos'),
(329, 14, 11143, 3, NULL, 'Stratholme: Postmaster Malown'),
(329, 15, 614684, 1, NULL, 'Stratholme: Balzaphon, of the Scourge Invasion'),
(429, 16, 16097, 3, NULL, 'Dire Maul East: Isalien'),
(429, 17, 14506, 8, NULL, 'Dire Maul West: Lord Hel''nurath'),
(429, 18, 614690, 8, NULL, 'Dire Maul West: Revanchion, of the Scourge Invasion'),
(532, 11, 28194, NULL, NULL, 'Karazhan: Prince Tenris Mirkblood'),
(547, 3, 25740, NULL, NULL, 'The Slave Pens: Ahune'),
(560, 3, 28132, NULL, NULL, 'The Escape From Durnholde: Don Carlos');

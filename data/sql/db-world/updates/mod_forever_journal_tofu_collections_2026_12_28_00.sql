-- mod-forever-journal, Tofu Worldview: the special abilities of mounts that Best Mounts lists, one section for each row (acore_world).
-- Edited by hand. A new ability is one more row; nothing in the module or the addon changes. A mount has the ability when any of these is true: one of its spell scripts (spell_script_names) is in Scripts, its spell applies an aura type of Auras, Vehicle is 1 and its creature is a vehicle, or its spell is in Spells. Lists are separated by commas.
-- Check (SQL, acore_world): SELECT ID, Name, Sort FROM mod_forever_journal_tofu_mount_ability ORDER BY Sort;  -- 4 rows: Water Walking, Parachute, Slow Fall, Passengers and Vendors

DROP TABLE IF EXISTS `mod_forever_journal_tofu_mount_ability`;
CREATE TABLE `mod_forever_journal_tofu_mount_ability` (
  `ID` TINYINT UNSIGNED NOT NULL COMMENT '1 to 31',
  `Name` VARCHAR(40) NOT NULL COMMENT 'what players see',
  `Icon` VARCHAR(60) NOT NULL COMMENT 'a file of Interface\\Icons, without the path',
  `Sort` TINYINT UNSIGNED NOT NULL DEFAULT 0,
  `Scripts` VARCHAR(255) NOT NULL DEFAULT '',
  `Auras` VARCHAR(60) NOT NULL DEFAULT '',
  `Vehicle` TINYINT UNSIGNED NOT NULL DEFAULT 0,
  `Spells` TEXT NOT NULL,
  PRIMARY KEY (`ID`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='mod-forever-journal (Tofu): special abilities of mounts';

INSERT INTO `mod_forever_journal_tofu_mount_ability` (`ID`, `Name`, `Icon`, `Sort`, `Scripts`, `Auras`, `Vehicle`, `Spells`) VALUES
(1, 'Water Walking', 'Spell_Frost_WindWalkOn', 1, 'spell_retail_mounts_water_walk', '104', 0, ''),
(2, 'Parachute', 'Ability_Mount_RocketMount', 2, 'spell_retail_mounts_parachute', '', 0, ''),
(3, 'Slow Fall', 'Spell_Magic_FeatherFall', 3, 'spell_retail_mounts_slow_fall', '105', 0, ''),
(4, 'Passengers and Vendors', 'Ability_Mount_Mammoth_Brown', 4, '', '', 1, '');

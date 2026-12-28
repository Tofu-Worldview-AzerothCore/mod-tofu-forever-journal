-- mod-forever-journal, Tofu Worldview fork: the Armory's slots (src/JournalTofuGear.cpp). One row per account and piece put in its slot. The item keeps its item_instance row with owner_guid 0 (src/JournalTofuCollectTrophy.cpp).
CREATE TABLE IF NOT EXISTS `mod_forever_journal_tofu_gear_slot` (
  `account` INT UNSIGNED NOT NULL,
  `item` INT UNSIGNED NOT NULL COMMENT 'item_template entry',
  `item_guid` INT UNSIGNED NOT NULL COMMENT 'item_instance.guid',
  `depositor` INT UNSIGNED NOT NULL COMMENT 'characters.guid of the character that put it in',
  `depositor_name` VARCHAR(12) NOT NULL DEFAULT '',
  `deposited` INT UNSIGNED NOT NULL DEFAULT 0,
  PRIMARY KEY (`account`, `item`),
  UNIQUE KEY `item_guid` (`item_guid`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
-- Weapons that moved here from Curiosities and Treasures: one already in its trophy slot moves along.
INSERT IGNORE INTO `mod_forever_journal_tofu_gear_slot` (`account`, `item`, `item_guid`, `depositor`, `depositor_name`, `deposited`) SELECT `account`, `item`, `item_guid`, `depositor`, `depositor_name`, `deposited` FROM `mod_forever_journal_tofu_collections_trophy` WHERE `item` IN (17067, 19323, 21134, 22589, 28441, 28442, 28767, 32471, 34334, 46024, 47521, 49302, 49308, 49490, 49496);
DELETE t FROM `mod_forever_journal_tofu_collections_trophy` t JOIN `mod_forever_journal_tofu_gear_slot` g ON g.`item_guid` = t.`item_guid`;

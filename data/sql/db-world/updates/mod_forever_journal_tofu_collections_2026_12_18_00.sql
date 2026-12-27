-- mod-forever-journal, Tofu Worldview: the table of the Consumables page (acore_world). Its rows, and those of the Toys page (upstream's mod_forever_journal_toy), are in mod_forever_journal_tofu_collections_2026_12_26_01.sql, written by tools/build_item_pages.py.

CREATE TABLE IF NOT EXISTS `mod_forever_journal_tofu_collections_consumable` (
  `ItemID` INT UNSIGNED NOT NULL,
  `Comment` VARCHAR(100) NOT NULL DEFAULT '',
  PRIMARY KEY (`ItemID`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='mod-forever-journal (Tofu): items in the Consumables tab';

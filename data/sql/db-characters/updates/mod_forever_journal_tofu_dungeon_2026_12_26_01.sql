-- mod-forever-journal, Tofu Worldview fork: what the no-death dungeon and raid achievements ask about an instance (JournalTofuDungeons.cpp). A row goes with its instance.
CREATE TABLE IF NOT EXISTS `mod_forever_journal_tofu_dungeon_visit` (
  `instance` INT UNSIGNED NOT NULL COMMENT 'instance.id',
  `highest` TINYINT UNSIGNED NOT NULL DEFAULT 0 COMMENT 'the highest level that came in',
  `died` TINYINT UNSIGNED NOT NULL DEFAULT 0 COMMENT '1 once a player or bot died in it',
  PRIMARY KEY (`instance`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='mod-forever-journal (Tofu): deaths and levels of an instance';

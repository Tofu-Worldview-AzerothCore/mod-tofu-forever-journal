-- mod-forever-journal, Tofu Worldview fork: the role set by hand for a member of a party or raid on the Journal's Group page (src/JournalTofuGroup.cpp). A label only. One row per character, until it leaves its group.

CREATE TABLE IF NOT EXISTS `mod_forever_journal_tofu_group_role` (
  `guid` INT UNSIGNED NOT NULL COMMENT 'character',
  `role` TINYINT UNSIGNED NOT NULL COMMENT '1 tank, 2 healer, 3 damage',
  PRIMARY KEY (`guid`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='mod-forever-journal: roles set by hand on the Group page';

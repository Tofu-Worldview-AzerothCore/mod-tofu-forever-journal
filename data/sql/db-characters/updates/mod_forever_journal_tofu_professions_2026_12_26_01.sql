-- mod-forever-journal, Tofu Worldview fork (Professions R11): when each character learned each recipe, since this table exists, so that a craft with a borrowed recipe counts for the one that learned it first; and the credit that waits for a character's next login.
CREATE TABLE IF NOT EXISTS `mod_forever_journal_tofu_professions_learned` (
  `guid` INT UNSIGNED NOT NULL COMMENT 'characters.guid',
  `spell` INT UNSIGNED NOT NULL COMMENT 'recipe spell',
  `learned` INT UNSIGNED NOT NULL DEFAULT 0 COMMENT 'unix time',
  PRIMARY KEY (`guid`, `spell`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
CREATE TABLE IF NOT EXISTS `mod_forever_journal_tofu_professions_credit` (
  `guid` INT UNSIGNED NOT NULL COMMENT 'characters.guid of the character that knows the recipe',
  `spell` INT UNSIGNED NOT NULL COMMENT 'recipe spell',
  `count` INT UNSIGNED NOT NULL DEFAULT 0 COMMENT 'crafts other characters made with it',
  PRIMARY KEY (`guid`, `spell`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

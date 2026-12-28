-- mod-forever-journal, Tofu Worldview fork (Professions R13): the skill points characters won from crafts made with their recipes while they were offline. They are rolled when the craft is made and given at the character's next login.
CREATE TABLE IF NOT EXISTS `mod_forever_journal_tofu_professions_points` (
  `guid` INT UNSIGNED NOT NULL COMMENT 'characters.guid of the character that knows the recipe',
  `skill` SMALLINT UNSIGNED NOT NULL COMMENT 'SkillLine.dbc id of the profession',
  `points` INT UNSIGNED NOT NULL DEFAULT 0 COMMENT 'skill-ups won and not given yet',
  PRIMARY KEY (`guid`, `skill`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

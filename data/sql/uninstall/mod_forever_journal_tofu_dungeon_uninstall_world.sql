-- mod-forever-journal, Tofu Worldview fork: removes the timers, health marks, and phases of bosses, the bosses that the encounter list lacks, and the bosses' tags (acore_world). Run by hand after taking the module out of the build.
DROP TABLE IF EXISTS `mod_forever_journal_tofu_dungeon_timer`;
DROP TABLE IF EXISTS `mod_forever_journal_tofu_dungeon_mark`;
DROP TABLE IF EXISTS `mod_forever_journal_tofu_dungeon_phase`;
DROP TABLE IF EXISTS `mod_forever_journal_tofu_dungeon_boss`;
DROP TABLE IF EXISTS `mod_forever_journal_tofu_dungeon_tag`;

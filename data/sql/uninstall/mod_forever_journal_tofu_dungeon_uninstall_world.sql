-- mod-forever-journal, Tofu Worldview fork: removes the timers, health marks, and phases of bosses, and the bosses that the encounter list lacks (acore_world). Run by hand after taking the module out of the build.
DROP TABLE IF EXISTS `mod_forever_journal_tofu_dungeon_timer`;
DROP TABLE IF EXISTS `mod_forever_journal_tofu_dungeon_mark`;
DROP TABLE IF EXISTS `mod_forever_journal_tofu_dungeon_phase`;
DROP TABLE IF EXISTS `mod_forever_journal_tofu_dungeon_boss`;

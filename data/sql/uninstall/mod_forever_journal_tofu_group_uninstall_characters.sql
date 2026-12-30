-- mod-forever-journal, Tofu Worldview fork: removes the Group page's table from acore_characters. Run by hand after taking the module out of the build; every role set by hand is then forgotten.
DROP TABLE IF EXISTS `mod_forever_journal_tofu_group_role`;

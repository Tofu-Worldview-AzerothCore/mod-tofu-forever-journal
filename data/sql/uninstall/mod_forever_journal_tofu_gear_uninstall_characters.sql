-- mod-forever-journal, Tofu Worldview fork: removes the Armory's slots and its record of items each character has had (acore_characters). Run by hand after taking the module out of the build.
-- Pieces still in the slots are lost with it: take them out in game first. To see which are left: SELECT account, item, depositor_name FROM mod_forever_journal_tofu_gear_slot;
DELETE ii FROM `item_instance` ii JOIN `mod_forever_journal_tofu_gear_slot` t ON t.item_guid = ii.guid WHERE ii.owner_guid = 0;
DROP TABLE IF EXISTS `mod_forever_journal_tofu_gear_slot`;
DROP TABLE IF EXISTS `mod_forever_journal_tofu_gear_seen`;

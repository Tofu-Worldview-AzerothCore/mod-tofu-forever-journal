-- mod-forever-journal, Tofu Worldview fork: removes the lists of Consumables, Curiosities, Trophy Fish, and Showpiece Weapons, and the Tofu toys (acore_world). Run by hand after taking the module out of the build; the upstream uninstall drops mod_forever_journal_toy itself.
DROP TABLE IF EXISTS `mod_forever_journal_tofu_collections_consumable`;
DROP TABLE IF EXISTS `mod_forever_journal_tofu_collections_category`;
DROP TABLE IF EXISTS `mod_forever_journal_tofu_collections_curiosity`;
DROP TABLE IF EXISTS `mod_forever_journal_tofu_gear_item`;
DROP TABLE IF EXISTS `mod_forever_journal_tofu_mount_ability`;
DELETE FROM `mod_forever_journal_toy` WHERE `Comment` LIKE 'Tofu:%';

-- The Tauren Flight Form the Mounts page previews (mod_forever_journal_tofu_form_previews.sql).
DELETE FROM `creature_template_model` WHERE `CreatureID` = 900202;
DELETE FROM `creature_template` WHERE `entry` = 900202;

-- mod-forever-journal, Tofu Worldview (acore_characters): Demonic Rune, Dark Rune, and Frozen Rune are on Collections' Consumables, no longer in the Compendium. One that lies in a Compendium slot moves to the account's slot there, as the same item.
-- Check (SQL, acore_characters): SELECT COUNT(*) FROM mod_forever_journal_tofu_professions_compendium WHERE item IN (12662, 20520, 22682);  -- 0
INSERT IGNORE INTO `mod_forever_journal_tofu_collections_trophy` (`account`, `item`, `item_guid`, `depositor`, `depositor_name`, `deposited`)
SELECT `account`, `item`, `item_guid`, `depositor`, `depositor_name`, `deposited` FROM `mod_forever_journal_tofu_professions_compendium` WHERE `item` IN (12662, 20520, 22682);
DELETE c FROM `mod_forever_journal_tofu_professions_compendium` c JOIN `mod_forever_journal_tofu_collections_trophy` t ON t.`item_guid` = c.`item_guid` WHERE c.`item` IN (12662, 20520, 22682);

-- Tofu: a creature that is never spawned, so the Mounts page can show a Tauren's Flight Form: no stock creature has display 20872 alone. Copies stock Daggercap Hawk 24172.
DELETE FROM `creature_template_model` WHERE `CreatureID` = 900202;
DELETE FROM `creature_template` WHERE `entry` = 900202;
DROP TEMPORARY TABLE IF EXISTS `tofu_form_preview`;
CREATE TEMPORARY TABLE `tofu_form_preview` AS SELECT * FROM `creature_template` WHERE `entry` = 24172;
UPDATE `tofu_form_preview` SET `entry` = 900202, `name` = 'Flight Form', `lootid` = 0, `pickpocketloot` = 0, `skinloot` = 0, `AIName` = '', `ScriptName` = '';
INSERT INTO `creature_template` SELECT * FROM `tofu_form_preview`;
DROP TEMPORARY TABLE `tofu_form_preview`;
INSERT INTO `creature_template_model` (`CreatureID`, `Idx`, `CreatureDisplayID`, `DisplayScale`, `Probability`, `VerifiedBuild`) VALUES (900202, 0, 20872, 1, 1, 0);

-- Tofu Worldview fork: random gear with the score and item level that addon/Journal/TofuGearScore.lua gives it, for tools/gear_score_test.cpp, which holds the server to the same numbers. How to run both: that file's header.
--
-- A line per character: <hunter 0/1> <score> <item level> <items>, then <slot from 0> <inventory type> <quality> <item level> <enchanted 0/1> for each item.

local TYPES = { [1] = "HEAD", [2] = "NECK", [3] = "SHOULDER", [4] = "BODY", [5] = "CHEST", [6] = "WAIST", [7] = "LEGS", [8] = "FEET", [9] = "WRIST", [10] = "HAND", [11] = "FINGER", [12] = "TRINKET", [13] = "WEAPON", [14] = "SHIELD", [15] = "RANGED", [16] = "CLOAK", [17] = "2HWEAPON", [19] = "TABARD", [20] = "ROBE", [21] = "WEAPONMAINHAND", [22] = "WEAPONOFFHAND", [23] = "HOLDABLE", [25] = "THROWN", [26] = "RANGEDRIGHT", [28] = "RELIC" }
-- What each worn slot can hold.
local SLOTS = { { 1 }, { 2 }, { 3 }, { 4 }, { 5, 20 }, { 6 }, { 7 }, { 8 }, { 9 }, { 10 }, { 11 }, { 11 }, { 12 }, { 12 }, { 16 }, { 13, 17, 21 }, { 13, 14, 17, 22, 23 }, { 15, 25, 26, 28 }, { 19 } }

local worn, class = {}, "MAGE"
Journal = { SetTooltip = function () end, On = function () end, Debounce = function () end, QueryItem = function () end, Number = tostring }
GameTooltip = { HookScript = function () end }
function UnitClass() return class, class end
function GetInventoryItemLink(_, slot) return worn[slot] and worn[slot].link end
function GetItemInfo(link)
	for _, item in pairs(worn) do
		if item.link == link then return "Item", link, item.quality, item.level, 1, "", "", 1, "INVTYPE_" .. TYPES[item.type] end
	end
end
dofile("addon/Journal/TofuGearScore.lua")

math.randomseed(12340)
for i = 1, 5000 do
	worn, class = {}, math.random(3) == 1 and "HUNTER" or "WARRIOR"
	local full = math.random(100)
	local items = {}
	for slot, types in ipairs(SLOTS) do
		if math.random(100) <= full then
			local item = { type = types[math.random(#types)], quality = math.random(0, 7), level = math.random(1, 284), enchanted = math.random(2) == 1 }
			item.link = "|Hitem:" .. slot .. ":" .. (item.enchanted and 3817 or 0) .. ":0|h"
			worn[slot] = item
			table.insert(items, string.format("%d %d %d %d %d", slot - 1, item.type, item.quality, item.level, item.enchanted and 1 or 0))
		end
	end
	local score, level = Journal.GearScore("player")
	print(string.format("%d %d %.6f %d %s", class == "HUNTER" and 1 or 0, score, level, #items, table.concat(items, " ")))
end

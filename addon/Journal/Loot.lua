-- The Loot tab of an instance, and the loot list of any page with a boss (J.CreateLootPane): what the boss (or, with no boss picked, every boss, or with Trash drops picked the instance's other creatures) drops on the chosen difficulty, with the chance one kill drops it.
-- Three menus narrow it down: Class, Slot, and Type (armor by its material, each kind of weapon), each choice with how many items it leaves. Items for some classes only (tier tokens and pieces) follow the class menu. The list is in sections that fold: by boss or by slot when every boss is listed, and always, at the end and closed at first: quest items, recipes, materials, and other things.
-- A piece of a set of the Armory says so, and a click opens the set there. Hover for the item's tooltip (Shift compares with what you wear) and, for a token, what it turns into for the class; Shift-click to link it, Ctrl-click to try it on.
--
-- J.lootFilter: what the menus are set to: class, slot, type (nil: all). It lasts while the Journal is open and starts over when it closes; nothing of it is saved. JournalCharDB: lootGroup = "slot" while the player prefers it.
-- J.LootTip(items): what an instance's loot is made of, in a few words, for the card under its map.

local J = Journal
local setShown = J.SetShown
local LOOT = J.LOOT

local ROW_HEIGHT, HEAD_HEIGHT = 40, 24

-----------------------------------------
-- who can use what

local CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "DEATHKNIGHT", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }

-- Armor (class 4) subclasses: 1 cloth, 2 leather, 3 mail, 4 plate, 6 shield, 7 libram, 8 idol,
-- 9 totem, 10 sigil. The type each class wants, before and from level 40.
local ARMOR = {
	WARRIOR = { early = 3, late = 4, shield = true }, PALADIN = { early = 3, late = 4, shield = true, relic = 7 },
	HUNTER = { early = 2, late = 3 }, ROGUE = { early = 2, late = 2 }, PRIEST = { early = 1, late = 1 },
	DEATHKNIGHT = { early = 4, late = 4, relic = 10 }, SHAMAN = { early = 2, late = 3, shield = true, relic = 9 },
	MAGE = { early = 1, late = 1 }, WARLOCK = { early = 1, late = 1 }, DRUID = { early = 2, late = 2, relic = 8 },
}

-- Weapon (class 2) subclasses each class can use.
local WEAPONS = {
	WARRIOR = { 0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 13, 15, 16, 18 },
	PALADIN = { 0, 1, 4, 5, 6, 7, 8 },
	HUNTER = { 0, 1, 2, 3, 6, 7, 8, 10, 13, 15, 16, 18 },
	ROGUE = { 0, 2, 3, 4, 7, 13, 15, 16, 18 },
	PRIEST = { 4, 10, 15, 19 },
	DEATHKNIGHT = { 0, 1, 4, 5, 6, 7, 8 },
	SHAMAN = { 0, 1, 4, 5, 10, 13, 15 },
	MAGE = { 7, 10, 15, 19 },
	WARLOCK = { 7, 10, 15, 19 },
	DRUID = { 4, 5, 6, 10, 13, 15 },
}
local weaponSets = {}
for class, list in pairs(WEAPONS) do
	weaponSets[class] = {}
	for _, s in ipairs(list) do weaponSets[class][s] = true end
end

local CLOAK = 16 -- an inventory type

local function usableBy(item, class)
	if not class then return true end
	-- Only for some classes (the item's own list, or for a token what it turns into).
	if item.classes and item.classes > 0 and bit.band(item.classes, J.CLASS_BITS[class] or 0) == 0 then return false end
	if item.class == 2 then
		return weaponSets[class][item.subclass] or false
	elseif item.class == 4 then
		local a = ARMOR[class]
		local sub = item.subclass
		if sub == 0 or item.invType == CLOAK then return true end
		if sub >= 1 and sub <= 4 then
			local want = (item.reqLevel or 0) >= 40 and a.late or a.early
			return sub == want
		end
		if sub == 6 then return a.shield or false end
		if sub >= 7 and sub <= 10 then return a.relic == sub end
		return true
	end
	return true
end

J.UsableBy = usableBy -- for every page that lists goods (CoreVendorGoods.lua): an item's class, subclass, invType, reqLevel, and classes

-- Slot groups for the slot menu, by inventory type.
local SLOTS = {
	{ key = "head", text = INVTYPE_HEAD or "Head", types = { 1 } },
	{ key = "neck", text = INVTYPE_NECK or "Neck", types = { 2 } },
	{ key = "shoulder", text = INVTYPE_SHOULDER or "Shoulder", types = { 3 } },
	{ key = "back", text = INVTYPE_CLOAK or "Back", types = { 16 } },
	{ key = "chest", text = INVTYPE_CHEST or "Chest", types = { 5, 20 } },
	{ key = "wrist", text = INVTYPE_WRIST or "Wrist", types = { 9 } },
	{ key = "hands", text = INVTYPE_HAND or "Hands", types = { 10 } },
	{ key = "waist", text = INVTYPE_WAIST or "Waist", types = { 6 } },
	{ key = "legs", text = INVTYPE_LEGS or "Legs", types = { 7 } },
	{ key = "feet", text = INVTYPE_FEET or "Feet", types = { 8 } },
	{ key = "finger", text = INVTYPE_FINGER or "Finger", types = { 11 } },
	{ key = "trinket", text = INVTYPE_TRINKET or "Trinket", types = { 12 } },
	{ key = "weapon", text = "Weapons", types = { 13, 17, 21 } },
	{ key = "offhand", text = "Off Hand", types = { 14, 22, 23 } },
	{ key = "ranged", text = "Ranged", types = { 15, 25, 26, 28 } },
	{ key = "other", text = "Other", types = { 0, 4, 18, 19, 24, 27 } },
}
local slotOf = {}
for _, s in ipairs(SLOTS) do
	for _, t in ipairs(s.types) do slotOf[t] = s.key end
end

local INVTYPE_NAMES = {
	[1] = INVTYPE_HEAD, [2] = INVTYPE_NECK, [3] = INVTYPE_SHOULDER, [4] = INVTYPE_BODY, [5] = INVTYPE_CHEST,
	[6] = INVTYPE_WAIST, [7] = INVTYPE_LEGS, [8] = INVTYPE_FEET, [9] = INVTYPE_WRIST, [10] = INVTYPE_HAND,
	[11] = INVTYPE_FINGER, [12] = INVTYPE_TRINKET, [13] = INVTYPE_WEAPON, [14] = INVTYPE_SHIELD, [15] = INVTYPE_RANGED,
	[16] = INVTYPE_CLOAK, [17] = INVTYPE_2HWEAPON, [18] = INVTYPE_BAG, [19] = INVTYPE_TABARD, [20] = INVTYPE_ROBE,
	[21] = INVTYPE_WEAPONMAINHAND, [22] = INVTYPE_WEAPONOFFHAND, [23] = INVTYPE_HOLDABLE, [24] = INVTYPE_AMMO,
	[25] = INVTYPE_THROWN, [26] = INVTYPE_RANGEDRIGHT, [27] = INVTYPE_QUIVER, [28] = INVTYPE_RELIC,
}
local ARMOR_NAMES = { [1] = "Cloth", [2] = "Leather", [3] = "Mail", [4] = "Plate", [6] = "Shield", [7] = "Libram",
	[8] = "Idol", [9] = "Totem", [10] = "Sigil" }
local WEAPON_NAMES = { [0] = "Axe", [1] = "Axe", [2] = "Bow", [3] = "Gun", [4] = "Mace", [5] = "Mace", [6] = "Polearm",
	[7] = "Sword", [8] = "Sword", [10] = "Staff", [13] = "Fist Weapon", [14] = "Miscellaneous", [15] = "Dagger",
	[16] = "Thrown", [18] = "Crossbow", [19] = "Wand", [20] = "Fishing Pole" }
-- The Type menu, in its order: { key, text }, or { title } for a heading. The weapons' keys are "w" and their subclass.
local TYPES = {
	{ title = "Armor" }, { key = "cloth", text = "Cloth" }, { key = "leather", text = "Leather" }, { key = "mail", text = "Mail" }, { key = "plate", text = "Plate" }, { key = "cloak", text = "Cloaks" }, { key = "shield", text = "Shields" }, { key = "jewelry", text = "Jewelry" }, { key = "relic", text = "Relics" },
	{ title = "Weapons" }, { key = "w0", text = "1H Axes" }, { key = "w1", text = "2H Axes" }, { key = "w4", text = "1H Maces" }, { key = "w5", text = "2H Maces" }, { key = "w7", text = "1H Swords" }, { key = "w8", text = "2H Swords" }, { key = "w15", text = "Daggers" }, { key = "w13", text = "Fist Weapons" }, { key = "w6", text = "Polearms" }, { key = "w10", text = "Staves" }, { key = "w2", text = "Bows" }, { key = "w3", text = "Guns" }, { key = "w18", text = "Crossbows" }, { key = "w16", text = "Thrown" }, { key = "w19", text = "Wands" },
}
local MATERIALS = { "cloth", "leather", "mail", "plate", nil, "shield", "relic", "relic", "relic", "relic" }
local JEWELRY = { [2] = true, [11] = true, [12] = true } -- neck, finger, trinket
local function typeOf(item)
	if item.class == 2 then return "w" .. item.subclass end
	if item.class ~= 4 then return nil end
	return item.invType == CLOAK and "cloak" or JEWELRY[item.invType] and "jewelry" or MATERIALS[item.subclass]
end
local CLASS_NAMES = { [0] = "Consumable", [1] = "Container", [3] = "Gem", [5] = "Reagent", [6] = "Projectile",
	[7] = "Trade Goods", [9] = "Recipe", [10] = "Currency", [11] = "Quiver", [12] = "Quest Item", [13] = "Key", [15] = "Miscellaneous", [16] = "Glyph" }

local function typeText(item)
	local slot = INVTYPE_NAMES[item.invType]
	local _, _, _, _, _, _, subType = GetItemInfo(item.item)
	subType = J.ItemKindText(item.item, subType)
	if item.class == 4 then
		local kind = subType or ARMOR_NAMES[item.subclass]
		if item.subclass == 0 or item.invType == CLOAK or not kind or kind == "Miscellaneous" then return slot or "" end
		if item.subclass == 6 or item.subclass >= 7 then return kind end
		return (slot and (slot .. ", ") or "") .. kind
	elseif item.class == 2 then
		return (slot and (slot .. ", ") or "") .. (subType or WEAPON_NAMES[item.subclass] or "")
	end
	return subType or CLASS_NAMES[item.class] or ""
end

local function isToken(item)
	return bit.band(item.flags or 0, LOOT.TOKEN) ~= 0 and not J.CurrencyOf(item.item)
end

-- The sections at the end of the list, in their order, for what isn't a boss's gear.
local ASIDES = { quest = { "Quest items", 1000 }, recipe = { "Recipes", 1001 }, material = { "Materials", 1002 }, other = { "Other", 1003 } }
local ASIDE_OF = { [0] = "other", [3] = "material", [5] = "material", [6] = "other", [7] = "material", [9] = "recipe", [11] = "other", [12] = "quest", [13] = "other", [15] = "other", [16] = "other" } -- by item class
local REAGENT, PET, MOUNT = 1, 2, 5 -- subclasses of Miscellaneous
-- Which of them an item belongs in; nil: with the gear, as tokens, currencies, mounts, pets, and bags are.
local function asideOf(item)
	if isToken(item) or J.CurrencyOf(item.item) then return nil end
	if bit.band(item.flags or 0, LOOT.QUEST) ~= 0 then return "quest" end
	if item.class == 15 then
		if item.subclass == PET or item.subclass == MOUNT then return nil end
		if item.subclass == REAGENT then return "material" end
	end
	return ASIDE_OF[item.class]
end

function J.LootTip(items)
	local gear, weapons, kinds = 0, 0, {}
	for _, item in ipairs(items or {}) do
		if item.class == 2 or item.class == 4 then
			gear = gear + 1
			if item.class == 2 then weapons = weapons + 1 end
			local kind = item.class == 4 and typeOf(item)
			if kind then kinds[kind] = (kinds[kind] or 0) + 1 end
		end
	end
	if gear == 0 then return nil end
	local armor, order = 0, {}
	for i = 1, 4 do
		local n = kinds[MATERIALS[i]] or 0
		armor = armor + n
		if n > 0 then table.insert(order, { MATERIALS[i], n }) end
	end
	table.sort(order, function (a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
	local text
	if weapons * 2 >= gear then text = "mostly weapons, " .. weapons .. " of " .. gear .. "."
	elseif armor * 2 >= gear then text = "mostly armor, " .. armor .. " of " .. gear .. "."
	else text = gear .. " pieces of gear, " .. weapons .. (weapons == 1 and " of them a weapon." or " of them weapons.") end
	if order[1] then text = text .. " Armor is " .. (order[2] and order[2][2] * 2 >= order[1][2] and order[1][1] .. " and " .. order[2][1] or "mostly " .. order[1][1]) .. "." end
	return text
end

-----------------------------------------
-- filters

local MAX_TOKEN_LINES = 10

-- The tooltip lines for what a token turns into: for the class picked in the menu, or for every
-- class with All classes.
local function addTokenLines(results, class)
	local bitOf = class and J.CLASS_BITS[class] or nil
	local shown, more = 0, 0
	for _, r in ipairs(results) do
		if not bitOf or r.classes == 0 or bit.band(r.classes, bitOf) ~= 0 then
			if shown < MAX_TOKEN_LINES then
				if shown == 0 then GameTooltip:AddLine(" ") ; GameTooltip:AddLine("Turns into:", 1, 0.82, 0) end
				local _, _, _, hex = J.QualityColor(r.quality)
				local name = GetItemInfo(r.item) or r.name
				GameTooltip:AddLine("  " .. hex .. name .. "|r" .. (r.kind == "V" and "  |cff9d9d9d(vendor)|r" or "  |cff9d9d9d(quest)|r"))
				shown = shown + 1
			else
				more = more + 1
			end
		end
	end
	if more > 0 then GameTooltip:AddLine("  and " .. more .. " more", 0.8, 0.8, 0.8) end
	if shown == 0 and #results > 0 then GameTooltip:AddLine("Turns into items for other classes.", 0.8, 0.8, 0.8, true) end
end

J.lootFilter = {}
-- The Journal was closed (not hidden with the whole interface, by Alt-Z): every menu shows everything again.
J.frame:HookScript("OnHide", function (self) if not self:IsShown() then wipe(J.lootFilter) end end)

-----------------------------------------
-- sets: which Armory card an item is a piece of

local setOf -- [item] = { name, group, tier }; nil until the Armory's list has come
local setsAsked = false
local function askSets()
	if setsAsked or not J.LoadGearCatalog or not J.Has(J.HELLO_COLLECTIONS) then return end
	setsAsked = true
	J.LoadGearCatalog(function (catalog)
		if not catalog then setsAsked = false return end
		setOf = {}
		for _, card in ipairs(catalog.cards) do
			-- The pieces of the card's fullest version; a weapon or an heirloom is a card of its own.
			if #card.wears > 1 then
				for _, item in ipairs(card.wears) do setOf[item] = setOf[item] or { name = card.name, group = card.group, tier = card.tier } end
			end
		end
		J.Fire("LOOT_SETS")
	end)
end
J.On("CACHE_RESET", function () setOf, setsAsked = nil, false end)

local function tagsText(d)
	local parts = {}
	if bit.band(d.flags, LOOT.HARD_MODE) ~= 0 then table.insert(parts, "|cffff8020Hard mode|r") end
	if bit.band(d.flags, LOOT.QUEST) ~= 0 then table.insert(parts, "|cff80c0ffQuest|r") end
	if bit.band(d.flags, LOOT.CHEST) ~= 0 then table.insert(parts, "|cffccccccChest|r") end
	if J.StageLocked(d.era) then table.insert(parts, "|cffff5555Stage " .. d.era .. "|r") end
	return table.concat(parts, "  ")
end

-----------------------------------------
-- the pane

-- A list of drops with its menus, for any page. source() says what it lists now, or nil: { key (another one starts at the top), load(done(items, from)), nothing (the text when it drops nothing), bosses = the bosses in their order, when the list is of all of them, trash = true for what other creatures drop }. pane:Refresh() draws it.
function J.CreateLootPane(source)
	local pane = CreateFrame("Frame")
	local refresh -- draws the pane again; the menus call it

	-- A choice of one menu, and whether an item fits all of them, or all but one (without).
	local function fits(d, without)
		local f = J.lootFilter
		return (without == "class" or usableBy(d, f.class)) and (without == "slot" or not f.slot or slotOf[d.invType] == f.slot) and (without == "type" or not f.type or typeOf(d) == f.type)
	end
	local listed = {} -- what the menus count
	local function counted(without, test)
		local n = 0
		for _, d in ipairs(listed) do if fits(d, without) and test(d) then n = n + 1 end end
		return n
	end
	local function entry(text, count, checked, choose)
		return { text = text .. "  |cffb0b0b0" .. count .. "|r", checked = checked, func = function () choose() refresh() end }
	end
	local function any() return true end

	local classMenu = J.CreateDropdown(pane, 110, function ()
		local f = J.lootFilter
		local items = { entry("All classes", counted("class", any), not f.class, function () f.class = nil end) }
		for _, class in ipairs(CLASSES) do
			local name = (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class]) or class
			local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
			if color then name = J.Colored(name, color.r, color.g, color.b) end
			table.insert(items, entry(name, counted("class", function (d) return usableBy(d, class) end), f.class == class, function () f.class = class end))
		end
		return items
	end)
	classMenu:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, 0)

	local slotMenu = J.CreateDropdown(pane, 110, function ()
		local f = J.lootFilter
		local items = { entry("All slots", counted("slot", any), not f.slot, function () f.slot = nil end) }
		for _, slot in ipairs(SLOTS) do
			local n = counted("slot", function (d) return slotOf[d.invType] == slot.key end)
			if n > 0 or f.slot == slot.key then table.insert(items, entry(slot.text, n, f.slot == slot.key, function () f.slot = slot.key end)) end
		end
		return items
	end)
	slotMenu:SetPoint("LEFT", classMenu, "RIGHT", 4, 0)

	local typeMenu = J.CreateDropdown(pane, 110, function ()
		local f = J.lootFilter
		local items, title = { entry("All types", counted("type", any), not f.type, function () f.type = nil end) }, nil
		for _, t in ipairs(TYPES) do
			if t.title then title = t.title else
				local n = counted("type", function (d) return typeOf(d) == t.key end)
				if n > 0 or f.type == t.key then
					if title then table.insert(items, { text = title, isTitle = true, notCheckable = true }) end
					title = nil
					table.insert(items, entry(t.text, n, f.type == t.key, function () f.type = t.key end))
				end
			end
		end
		return items
	end)
	typeMenu:SetPoint("LEFT", slotMenu, "RIGHT", 4, 0)

	local countText = pane:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	countText:SetPoint("TOPLEFT", pane, "TOPLEFT", 4, -32)
	countText:SetTextColor(0.73, 0.68, 0.59)
	local showAll = CreateFrame("Button", nil, pane)
	showAll:SetSize(56, 16)
	showAll:SetPoint("LEFT", countText, "RIGHT", 6, 0)
	showAll.text = showAll:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	showAll.text:SetPoint("LEFT", showAll, "LEFT", 2, 0)
	showAll.text:SetText("Show all")
	J.CreateHighlight(showAll, 0.3)
	J.SetTooltip(showAll, "All classes, all slots, and all types.")
	showAll:SetScript("OnClick", function ()
		wipe(J.lootFilter)
		refresh()
	end)
	local groupBy = J.CreateSwitch(pane, function (key)
		JournalCharDB.lootGroup = key == "slot" and "slot" or nil
		refresh()
	end)
	groupBy:SetPoint("TOPRIGHT", pane, "TOPRIGHT", 0, -27)

	local scroll = J.CreateScrollArea(pane)
	scroll:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, -54)
	scroll:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", -22, 0)
	scroll:SetScript("OnMouseWheel", function (self, delta)
		local max = math.max(0, self.content:GetHeight() - self:GetHeight())
		self:SetVerticalScroll(math.max(0, math.min(max, self:GetVerticalScroll() - delta * ROW_HEIGHT * 2)))
	end)
	local c = scroll.content

	local empty = pane:CreateFontString(nil, "OVERLAY", "GameFontDisable")
	empty:SetPoint("TOP", pane, "TOP", 0, -80)
	empty:SetWidth(290)

	-----------------------------------------
	-- rows

	local function makeRow()
		local r = CreateFrame("Button", nil, c)
		r:SetHeight(ROW_HEIGHT)
		r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		r.item = J.CreateItemButton(r, 34)
		r.item:SetPoint("TOPLEFT", r, "TOPLEFT", 3, -3)
		r.item:EnableMouse(false)
		r.name = r:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		r.name:SetPoint("TOPLEFT", r.item, "TOPRIGHT", 8, -2)
		r.name:SetHeight(14)
		r.name:SetJustifyH("LEFT")
		r.type = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		r.type:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -3)
		r.type:SetHeight(12)
		r.type:SetJustifyH("LEFT")
		r.more = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		r.more:SetPoint("TOPLEFT", r.type, "BOTTOMLEFT", 0, -1)
		r.more:SetHeight(12)
		r.more:SetJustifyH("LEFT")
		r.type:SetTextColor(0.75, 0.75, 0.75)
		r.chance = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		r.chance:SetPoint("TOPRIGHT", r, "TOPRIGHT", -6, -5)
		r.chance:SetJustifyH("RIGHT")
		r.tags = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		r.tags:SetPoint("TOPRIGHT", r.chance, "BOTTOMRIGHT", 0, -3)
		r.tags:SetJustifyH("RIGHT")
		J.CreateHighlight(r, 0.2)
		r:SetScript("OnEnter", function (self)
			if not self.data then return end
			J.ShowItemTooltip(self, self.data.item)
			local d = self.data
			GameTooltip:AddLine(" ")
			GameTooltip:AddDoubleLine("Drop chance", J.Chance(d.chance), 1, 0.82, 0, 1, 1, 1)
			if d.maxCount and d.maxCount > 1 then
				GameTooltip:AddDoubleLine("Amount", d.minCount == d.maxCount and d.minCount or (d.minCount .. "-" .. d.maxCount), 1, 0.82, 0, 1, 1, 1)
			end
			if bit.band(d.flags, LOOT.QUEST) ~= 0 then GameTooltip:AddLine("Only drops while you're on the quest that needs it.", 0.6, 0.8, 1, true) end
			if bit.band(d.flags, LOOT.HARD_MODE) ~= 0 then GameTooltip:AddLine("Hard mode only.", 1, 0.5, 0.2) end
			if bit.band(d.flags, LOOT.CHEST) ~= 0 then GameTooltip:AddLine("Found in the encounter's chest.", 0.8, 0.8, 0.8) end
			local staged = J.Has(J.HELLO_PROGRESSION) and ((d.era or 0) > 0 or (d.ends or 0) > 0)
			J.AddLockLine(GameTooltip, d.era)
			if J.LeaveState(d.ends) == "leaves" then GameTooltip:AddLine("Drops only before progression stage " .. d.ends .. "/18.", J.PROGRESSION_COLOR[1], J.PROGRESSION_COLOR[2], J.PROGRESSION_COLOR[3], true) end
			if not staged and bit.band(d.flags, LOOT.CONDITION) ~= 0 then GameTooltip:AddLine("Has extra conditions (a quest, reputation, or event).", 0.8, 0.8, 0.8, true) end
			if bit.band(d.flags, LOOT.SHARED) ~= 0 then GameTooltip:AddLine("A world drop: many creatures can drop it.", 0.8, 0.8, 0.8, true) end
			if self.bossName then GameTooltip:AddLine("Dropped by " .. self.bossName, 0.8, 0.8, 0.8) end
			if self.fromTip then GameTooltip:AddLine(self.fromTip, 0.8, 0.8, 0.8, true) end
			local set = setOf and setOf[d.item]
			if set then
				GameTooltip:AddLine("Part of " .. set.name, 1, 0.82, 0)
				GameTooltip:AddLine("Click to open the set in Armory.", 0.1, 1, 0.1)
			end
			J.AddCurrencyLine(GameTooltip, d.item, true)
			if isToken(d) then
				local results = J.TokenResults(d.item)
				if results then
					addTokenLines(results, J.lootFilter.class)
				else
					GameTooltip:AddLine("Turns into other items...", 0.8, 0.8, 0.8)
					J.LoadTokens(d.item, function (list)
						if list and GameTooltip:IsOwned(self) and self.data == d then self:GetScript("OnEnter")(self) end
					end)
				end
			end
			GameTooltip:Show()
		end)
		r:SetScript("OnLeave", function () GameTooltip:Hide() end)
		r:SetScript("OnClick", function (self)
			if not self.data or J.CurrencyClick(self.data.item, self.data.name, self.data.quality) then return end
			local set = setOf and setOf[self.data.item]
			if set then Journal.OpenGear(set.group, set.tier) end
		end)
		-- Shift pressed or released while hovering, or the gear to compare just got cached:
		-- compare or stop comparing.
		r:SetScript("OnUpdate", function (self)
			if not self.data or not GameTooltip:IsOwned(self) then return end
			local shift = IsShiftKeyDown() and (J.CanCompare(self.data.item) and 2 or 1) or 0
			if shift ~= self.shift then
				self.shift = shift
				self:GetScript("OnEnter")(self)
			end
		end)
		return r
	end

	local rows = J.CreatePool(makeRow)

	-- A section's heading, which folds it. folded[key]: the player's own choice this session; the sections at the end start closed.
	local folded = {}
	local function isClosed(section)
		if folded[section.key] ~= nil then return folded[section.key] end
		return section.aside or false
	end
	local heads = J.CreatePool(function ()
		local h = CreateFrame("Button", nil, c)
		h:SetHeight(HEAD_HEIGHT)
		h:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
		h:SetBackdropColor(0.13, 0.11, 0.07, 1)
		h:SetBackdropBorderColor(0.34, 0.29, 0.18, 1)
		h.caret = h:CreateTexture(nil, "ARTWORK")
		h.caret:SetSize(J.CARET_SIZE, J.CARET_SIZE)
		h.caret:SetPoint("LEFT", h, "LEFT", 5, 0)
		h.count = h:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		h.count:SetPoint("RIGHT", h, "RIGHT", -8, 0)
		h.text = h:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		h.text:SetPoint("LEFT", h.caret, "RIGHT", 6, 0)
		h.text:SetPoint("RIGHT", h.count, "LEFT", -6, 0)
		h.text:SetHeight(14)
		h.text:SetJustifyH("LEFT")
		J.CreateHighlight(h, 0.15)
		h:SetScript("OnClick", function (self)
			PlaySound("igMainMenuOptionCheckBoxOn")
			folded[self.section.key] = not isClosed(self.section)
			refresh()
		end)
		return h
	end)

	local serial = 0

	refresh = function ()
		local s = source()
		if not s then return end
		askSets()
		serial = serial + 1
		local mine = serial
		local f = J.lootFilter
		classMenu:SetText(f.class and (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[f.class] or f.class) or "All classes")
		local slotLabel, typeLabel = "All slots", "All types"
		for _, slot in ipairs(SLOTS) do if slot.key == f.slot then slotLabel = slot.text end end
		for _, t in ipairs(TYPES) do if t.key and t.key == f.type then typeLabel = t.text end end
		slotMenu:SetText(slotLabel)
		typeMenu:SetText(typeLabel)
		local each = math.floor((math.max(300, pane:GetWidth()) - 8) / 3)
		for _, menu in ipairs({ classMenu, slotMenu, typeMenu }) do menu:SetWidth(each) end
		setShown(groupBy, s.bosses ~= nil)
		groupBy:Set({ { "boss", "By boss" }, { "slot", "By slot" } }, JournalCharDB.lootGroup or "boss")

		if pane.lastKey ~= s.key then
			pane.lastKey = s.key
			for key in pairs(folded) do if key:sub(1, 2) == "b:" then folded[key] = nil end end
			scroll:ScrollToTop()
		end

		s.load(function (items, from)
			if mine ~= serial then return end
			rows:Reset()
			heads:Reset()
			-- What no longer drops at the character's stage is left out: another emblem has taken its place.
			listed = {}
			for _, d in ipairs(items or {}) do if J.LeaveState(d.ends) ~= "gone" then table.insert(listed, d) end end
			local every = s.bosses ~= nil
			local bossNames, order = {}, {}
			for i, boss in ipairs(s.bosses or {}) do bossNames[boss.key], order[boss.key] = boss.name, i end

			local shown = {}
			for _, d in ipairs(listed) do if fits(d) then table.insert(shown, d) end end
			-- best first: of trash by quality, of bosses by chance
			table.sort(shown, function (a, b)
				if s.trash and a.quality ~= b.quality then return a.quality > b.quality end
				local x, y = J.StageLocked(a.era), J.StageLocked(b.era)
				if x ~= y then return y end
				if a.chance ~= b.chance then return a.chance > b.chance end
				return a.item < b.item
			end)

			-- sections = { { key, text (nil: no heading), order, aside, items } }
			local sections, byKey = {}, {}
			local function into(key, text, place, aside, d)
				local section = byKey[key]
				if not section then
					section = { key = key, text = text, order = place, aside = aside, items = {} }
					byKey[key] = section
					table.insert(sections, section)
				end
				table.insert(section.items, d)
			end
			local slotAt = {}
			for i, slot in ipairs(SLOTS) do slotAt[slot.key] = i end
			for _, d in ipairs(shown) do
				local aside = asideOf(d)
				if aside then into(aside, ASIDES[aside][1], ASIDES[aside][2], true, d)
				elseif not every then into("gear", nil, 1, false, d)
				elseif JournalCharDB.lootGroup == "slot" then
					local slot = slotOf[d.invType] or "other"
					into("s:" .. slot, slot == "other" and "Tokens, mounts, and more" or SLOTS[slotAt[slot]].text, slotAt[slot], false, d)
				else into("b:" .. d.boss, bossNames[d.boss] or "Other", order[d.boss] or 999, false, d) end
			end
			table.sort(sections, function (a, b) return a.order < b.order end)
			-- alone, a section needs no heading, and what is searched for is shown
			local single = #sections == 1

			local width = math.max(200, scroll:GetWidth() - 8)
			local y = 0
			local function place(d, inBoss)
				local r = rows:Get()
				r.data = d
				r.bossName = every and bossNames[d.boss] or nil
				local who = s.trash and from and from[d.boss]
				r.fromTip = who and "Likeliest from " .. who.name .. " (" .. who.count .. " in here)" .. ((d.kinds or 1) > 1 and ", and from " .. (d.kinds - 1) .. (d.kinds == 2 and " other kind of creature." or " other kinds of creatures.") or ".") or nil
				r:ClearAllPoints()
				r:SetPoint("TOPLEFT", c, "TOPLEFT", 0, -y)
				r:SetWidth(width)
				local name = GetItemInfo(d.item) or d.name
				if not GetItemInfo(d.item) then J.QueryItem(d.item) end
				local cr, cg, cb = J.QualityColor(d.quality)
				r.item:SetItem(J.ItemIcon(d.item), d.quality, d.maxCount and d.maxCount > 1 and d.maxCount or nil)
				r.name:SetText(name)
				r.name:SetTextColor(cr, cg, cb)
				r.name:SetWidth(width - 104)
				local kind = isToken(d) and "Token" or typeText(d)
				if r.bossName and not inBoss then kind = (kind ~= "" and (kind .. "  -  ") or "") .. "|cffffd200" .. r.bossName .. "|r" end
				r.type:SetText(kind)
				local tags = tagsText(d)
				r.type:SetWidth(width - 50 - (tags ~= "" and 60 or 0))
				r.chance:SetText(J.Chance(d.chance))
				r.tags:SetText(tags)
				-- a third line: whose set it is a piece of, or which creature has it
				local set = setOf and setOf[d.item]
				r.more:SetText(set and "|cffffd200Part of " .. set.name .. "|r" or who and "|cffb0b0b0" .. who.name .. "|r" or "")
				r.more:SetWidth(width - 50)
				local height = ROW_HEIGHT + ((set or who) and 12 or 0)
				r:SetHeight(height)
				y = y + height + 2
			end
			for _, section in ipairs(sections) do
				local closed = false
				if section.text and not (single and not every) then
					closed = not single and isClosed(section)
					local h = heads:Get()
					h.section = section
					h:ClearAllPoints()
					h:SetPoint("TOPLEFT", c, "TOPLEFT", 0, -y)
					h:SetWidth(width)
					J.SetCaret(h.caret, not closed)
					h.text:SetText(section.text)
					h.count:SetText(#section.items)
					y = y + HEAD_HEIGHT + 4
				end
				if not closed then for _, d in ipairs(section.items) do place(d, section.key:sub(1, 2) == "b:") end end
			end
			scroll:SetContentHeight(y)

			local total = #listed
			setShown(showAll, total > #shown)
			if total > #shown then
				countText:SetText(#shown .. " of " .. total .. " items")
			else
				countText:SetText(total == 1 and "1 item" or (total .. " items"))
			end
			if not items then
				empty:SetText("The loot couldn't be loaded.")
				empty:Show()
			elseif #shown == 0 then
				if total > 0 then
					empty:SetText("Nothing for this class, slot, and type.")
				else
					empty:SetText(s.nothing)
				end
				empty:Show()
			else
				empty:Hide()
			end
		end)
	end

	function pane:Refresh() refresh() end
	J.On("LOOT_SETS", function () if pane:IsVisible() then refresh() end end)
	return pane
end

-- An instance's.
J.RegisterPane("loot", J.CreateLootPane(function ()
	local ctx = J.ctx
	if not ctx.inst then return nil end
	local boss = ctx.trash and "trash" or ctx.boss and ctx.boss.key or "all"
	return {
		key = ctx.inst.id .. ":" .. boss .. ":" .. ctx.variant.id,
		load = function (done)
			if ctx.trash then J.LoadTrash(ctx.inst, ctx.variant, done) else J.LoadLoot(ctx.inst, boss, ctx.variant, done) end
		end,
		bosses = boss == "all" and (ctx.bosses or {}) or nil, trash = ctx.trash,
		nothing = ctx.trash and "Nothing drops from the other creatures alone." or ctx.boss and "This boss drops nothing the Journal lists." or "Nothing in here drops anything the Journal lists.",
	}
end))

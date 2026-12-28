-- The Loot tab of an instance, and the loot list of any page with a boss (J.CreateLootPane): what the boss (or, with no boss picked, every boss, or with Trash drops picked the instance's other creatures) drops on the chosen
-- difficulty, with the chance one kill drops it. A piece of a set of the Armory says so, and a click opens the set there. A class menu (your class first, as retail does),
-- a slot menu and a Hide Other checkbox narrow it down; items for some classes only (tier tokens
-- and pieces) follow the class menu. Hover for the item's tooltip (Shift compares with what you wear) and, for a
-- token, what it turns into for the class; Shift-click to link it, Ctrl-click to try it on.

local J = Journal
local setShown = J.SetShown
local LOOT = J.LOOT

local ROW_HEIGHT = 40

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

local INVTYPE_CLOAK = 16

local function usableBy(item, class)
	if not class then return true end
	-- Only for some classes (the item's own list, or for a token what it turns into).
	if item.classes and item.classes > 0 and bit.band(item.classes, J.CLASS_BITS[class] or 0) == 0 then return false end
	if item.class == 2 then
		return weaponSets[class][item.subclass] or false
	elseif item.class == 4 then
		local a = ARMOR[class]
		local sub = item.subclass
		if sub == 0 or item.invType == INVTYPE_CLOAK then return true end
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
	{ key = "ranged", text = "Ranged and relics", types = { 15, 25, 26, 28 } },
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
local CLASS_NAMES = { [0] = "Consumable", [1] = "Container", [3] = "Gem", [5] = "Reagent", [6] = "Projectile",
	[7] = "Trade Goods", [9] = "Recipe", [11] = "Quiver", [12] = "Quest Item", [13] = "Key", [15] = "Miscellaneous", [16] = "Glyph" }

local function typeText(item)
	local slot = INVTYPE_NAMES[item.invType]
	local _, _, _, _, _, _, subType = GetItemInfo(item.item)
	if item.class == 4 then
		local kind = subType or ARMOR_NAMES[item.subclass]
		if item.subclass == 0 or item.invType == INVTYPE_CLOAK or not kind or kind == "Miscellaneous" then return slot or "" end
		if item.subclass == 6 or item.subclass >= 7 then return kind end
		return (slot and (slot .. ", ") or "") .. kind
	elseif item.class == 2 then
		return (slot and (slot .. ", ") or "") .. (subType or WEAPON_NAMES[item.subclass] or "")
	end
	return subType or CLASS_NAMES[item.class] or ""
end

local function isToken(item)
	return bit.band(item.flags or 0, LOOT.TOKEN) ~= 0
end

-----------------------------------------
-- filters

local _, playerClass = UnitClass("player")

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

local function filterState()
	local db = JournalCharDB
	if db.lootClass == nil then db.lootClass = playerClass or false end
	return db
end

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
	return table.concat(parts, "  ")
end

-----------------------------------------
-- the pane

-- A list of drops with its menus, for any page. source() says what it lists now, or nil: { key (another one starts at the top), load(done(items, from)), nothing (the text when it drops nothing), bosses = the bosses in their order, when the list is of all of them, trash = true for what other creatures drop }. pane:Refresh() draws it.
function J.CreateLootPane(source)
	local pane = CreateFrame("Frame")
	local refresh -- draws the pane again; the menus call it

	local classMenu = J.CreateDropdown(pane, 158, function ()
		local db = filterState()
		local items = {
			{ text = "All classes", checked = db.lootClass == false, func = function () db.lootClass = false ; refresh() end },
		}
		for _, class in ipairs(CLASSES) do
			local name = (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class]) or class
			local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
			if color then name = J.Colored(name, color.r, color.g, color.b) end
			table.insert(items, { text = name, checked = db.lootClass == class,
				func = function () db.lootClass = class ; refresh() end })
		end
		return items
	end)
	classMenu:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, 0)

	local slotMenu = J.CreateDropdown(pane, 150, function ()
		local db = filterState()
		local items = { { text = "All slots", checked = not db.lootSlot, func = function () db.lootSlot = nil ; refresh() end } }
		for _, s in ipairs(SLOTS) do
			table.insert(items, { text = s.text, checked = db.lootSlot == s.key,
				disabled = db.lootHideOther and s.key == "other" or nil,
				func = function () db.lootSlot = s.key ; refresh() end })
		end
		return items
	end)
	slotMenu:SetPoint("LEFT", classMenu, "RIGHT", 6, 0)

	-- Hide the Other slot group (non-equip, shirt, bags, tabards, ammo, quivers) from the list,
	-- even with All slots picked. Saved per character, like the class and slot menus.
	local hideOtherCheck = J.CreateCheck(pane, "Hide Other")
	hideOtherCheck:SetPoint("TOPLEFT", classMenu, "BOTTOMLEFT", 0, -1)
	hideOtherCheck:SetScript("OnClick", function (self)
		local db = filterState()
		db.lootHideOther = self:GetChecked() and true or nil
		-- The slot menu on Other would show nothing while Other is hidden; fall back to All slots.
		if db.lootHideOther and db.lootSlot == "other" then db.lootSlot = nil end
		refresh()
	end)
	J.SetTooltip(hideOtherCheck, function (tip)
		tip:SetText("Hide Other", 1, 1, 1)
		tip:AddLine("Hides items in the Other slot group (non-equip, shirt, bags, tabards, ammo, and quivers) from the loot list, even with All slots selected.", 1, 0.82, 0, true)
	end, "ANCHOR_TOP")

	local countText = pane:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	countText:SetPoint("TOPRIGHT", pane, "TOPRIGHT", -4, -29)
	countText:SetJustifyH("RIGHT")

	local scroll = J.CreateScrollArea(pane)
	scroll:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, -50)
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
			if bit.band(d.flags, LOOT.CONDITION) ~= 0 then GameTooltip:AddLine("Has extra conditions (a quest, reputation, or event).", 0.8, 0.8, 0.8, true) end
			if bit.band(d.flags, LOOT.SHARED) ~= 0 then GameTooltip:AddLine("A world drop: many creatures can drop it.", 0.8, 0.8, 0.8, true) end
			if self.bossName then GameTooltip:AddLine("Dropped by " .. self.bossName, 0.8, 0.8, 0.8) end
			if self.fromTip then GameTooltip:AddLine(self.fromTip, 0.8, 0.8, 0.8, true) end
			local set = setOf and setOf[d.item]
			if set then
				GameTooltip:AddLine("Part of " .. set.name, 1, 0.82, 0)
				GameTooltip:AddLine("Click to open the set in Armory.", 0.1, 1, 0.1)
			end
			if isToken(d) then
				local results = J.TokenResults(d.item)
				if results then
					addTokenLines(results, filterState().lootClass or nil)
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
			if not self.data or J.HandleItemClick(self.data.item, self.data.name, self.data.quality) then return end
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

	local serial = 0

	refresh = function ()
		local s = source()
		if not s then return end
		askSets()
		serial = serial + 1
		local mine = serial
		local db = filterState()
		local classLabel = "All classes"
		if db.lootClass then classLabel = (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[db.lootClass]) or db.lootClass end
		classMenu:SetText(classLabel)
		local slotLabel = "All slots"
		for _, slot in ipairs(SLOTS) do if slot.key == db.lootSlot then slotLabel = slot.text end end
		slotMenu:SetText(slotLabel)
		hideOtherCheck:SetChecked(db.lootHideOther and true or false)

		if pane.lastKey ~= s.key then
			pane.lastKey = s.key
			scroll:ScrollToTop()
		end

		s.load(function (items, from)
			if mine ~= serial then return end
			rows:Reset()
			local every = s.bosses ~= nil
			local bossNames = {}
			for _, b in ipairs(s.bosses or {}) do bossNames[b.key] = b.name end

			local shown = {}
			for _, d in ipairs(items or {}) do
				local slotOk = not db.lootSlot or slotOf[d.invType] == db.lootSlot
				local otherOk = not (db.lootHideOther and slotOf[d.invType] == "other")
				if slotOk and otherOk and usableBy(d, db.lootClass or nil) then table.insert(shown, d) end
			end
			-- Every boss: in boss order, best chance first within a boss.
			if every then
				local order = {}
				for i, b in ipairs(s.bosses or {}) do order[b.key] = i end
				table.sort(shown, function (a, b)
					local oa, ob = order[a.boss] or 999, order[b.boss] or 999
					if oa ~= ob then return oa < ob end
					if a.chance ~= b.chance then return a.chance > b.chance end
					return a.item < b.item
				end)
			end

			if s.trash then
				table.sort(shown, function (a, b)
					if a.quality ~= b.quality then return a.quality > b.quality end
					if a.chance ~= b.chance then return a.chance > b.chance end
					return a.item < b.item
				end)
			end

			local width = math.max(200, scroll:GetWidth() - 8)
			local y = 0
			for _, d in ipairs(shown) do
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
				if r.bossName then kind = (kind ~= "" and (kind .. "  -  ") or "") .. "|cffffd200" .. r.bossName .. "|r" end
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
			scroll:SetContentHeight(y)

			local total = items and #items or 0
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
					empty:SetText(db.lootHideOther and "Nothing for this class or slot. Untick Hide Other, or pick All classes or All slots to see everything."
						or "Nothing for this class or slot. Pick All classes or All slots to see everything.")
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

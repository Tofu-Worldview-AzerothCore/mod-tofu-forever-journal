-- Tofu Worldview fork: the Armory tab, named Gear until 2026-12-26 (its key, file names, and server prefix still are; batch dec18-journal, T4). Server prefix GEAR (src/JournalTofuGear.cpp).
--
-- Every dungeon set, raid tier set, PvP set by season, legendary, weapon of a raid's last boss, famous weapon, and heirloom, as cards: which pieces the characters of the view shown have collected (have now, or have had since install), where each piece comes from (the shared source lookup, W kind I), the tokens a piece is bought or turned in with, and for a legendary the quest chain that rewards it. A card's pieces can be tried on the model, and each says why it is collected: the final boss and famous weapons with words from the server (tools/build_armory_weapons.py), the others with their group's (why in GROUPS).
--
-- Organize picks what the sidebar goes by: source (the groups below, and their tiers), rarity, or expansion.
--
-- For other tabs: Journal.OpenGear(group, tier) opens the tab on a group ("D", "R", "P", "L", "B", "F", "H") and tier label; J.LoadGearCatalog(done) gives the catalog (the PvP tab's Gear section can list group "P" from it).

local J = Journal
local setShown = J.SetShown
local Unescape = J.Unescape
local band = bit.band

local CARD_ROW = 34
local CARD_WIDTH = 290
local PIECE_ROW = 22

local GROUPS = {
	{ key = "R", name = "Raid Tiers", icon = "Interface\\Icons\\INV_Chest_Plate16", sets = true, why = "The armor each class earned in the raids of its time, one set for each step on the way to the Lich King." },
	{ key = "D", name = "Dungeon Sets", icon = "Interface\\Icons\\Achievement_Boss_EdwinVancleef", sets = true, why = "The sets that dungeons drop or that their tokens buy, worn on the way to the raids." },
	{ key = "P", name = "PvP", icon = "Interface\\Icons\\Achievement_BG_winWSG", sets = true, why = "The armor of the battlegrounds and arenas, one set for each season and rank." },
	{ key = "L", name = "Legendary Weapons", icon = "Interface\\Icons\\INV_Hammer_Unique_Sulfuras", why = "The orange weapons, the rarest in the game. Each has a story, and most a long quest." },
	{ key = "B", name = "Final Boss Weapons", icon = "Interface\\Icons\\Achievement_Boss_LichKing", why = "Every epic weapon, shield, and off-hand that the last boss of a raid drops: proof that the raid was finished." },
	{ key = "F", name = "Famous Weapons", icon = "Interface\\Icons\\INV_Sword_39", why = "A hundred weapons that players remember, for their quest, their maker, their story, or what they do." },
	{ key = "H", name = "Heirlooms", icon = "Interface\\Icons\\INV_Axe_09", why = "Gear that grows with its bearer from level 1 to 80, and that is handed on to the next character." },
}
local GROUP_OF = {}
for i, g in ipairs(GROUPS) do g.order = i GROUP_OF[g.key] = g end

-- For Organize.
local RARITIES = {
	[3] = { quality = 3, order = 1, name = "Rare", icon = "Interface\\Icons\\INV_Misc_Gem_Sapphire_02" },
	[4] = { quality = 4, order = 2, name = "Epic", icon = "Interface\\Icons\\INV_Misc_Gem_Amethyst_02" },
	[5] = { quality = 5, order = 3, name = "Legendary", icon = "Interface\\Icons\\INV_Hammer_Unique_Sulfuras" },
	[7] = { quality = 7, order = 4, name = "Heirloom", icon = "Interface\\Icons\\INV_Axe_09" },
}
local ERAS = {
	["Classic"] = { order = 1, icon = "Interface\\Icons\\INV_Misc_Head_Dragon_01" },
	["The Burning Crusade"] = { order = 2, icon = "Interface\\Icons\\Achievement_Boss_Illidan" },
	["Wrath of the Lich King"] = { order = 3, icon = "Interface\\Icons\\Achievement_Boss_LichKing" },
}

-- What a card holds (KIND_ in src/JournalTofuGear.cpp): the Filter's words, and those of a card.
local KINDS = {
	{ bit = 0x001, many = "Armor sets" },
	{ bit = 0x002, many = "Swords", one = "Sword" },
	{ bit = 0x004, many = "Axes", one = "Axe" },
	{ bit = 0x008, many = "Maces", one = "Mace" },
	{ bit = 0x010, many = "Daggers", one = "Dagger" },
	{ bit = 0x020, many = "Fist weapons", one = "Fist weapon" },
	{ bit = 0x040, many = "Polearms", one = "Polearm" },
	{ bit = 0x080, many = "Staves", one = "Staff" },
	{ bit = 0x100, many = "Bows, guns, crossbows, and thrown", one = "Ranged weapon" },
	{ bit = 0x200, many = "Wands", one = "Wand" },
	{ bit = 0x400, many = "Shields", one = "Shield" },
	{ bit = 0x800, many = "Off-hands and relics", one = "Off-hand" },
	{ bit = 0x1000, many = "Other pieces" },
}

-- InventoryType, in the order the pieces are listed (src/JournalTofuGear.cpp folds robes into chest).
local SLOT_ORDER = { [1] = 1, [3] = 2, [16] = 3, [5] = 4, [9] = 5, [10] = 6, [6] = 7, [7] = 8, [8] = 9, [2] = 10, [11] = 11, [12] = 12,
	[13] = 13, [17] = 14, [21] = 15, [22] = 16, [14] = 17, [23] = 18, [15] = 19, [26] = 20, [25] = 21, [28] = 22 }
local SLOT_NAMES = { [1] = "Head", [2] = "Neck", [3] = "Shoulder", [5] = "Chest", [6] = "Waist", [7] = "Legs", [8] = "Feet", [9] = "Wrist",
	[10] = "Hands", [11] = "Finger", [12] = "Trinket", [13] = "One-Hand", [14] = "Shield", [15] = "Ranged", [16] = "Back", [17] = "Two-Hand",
	[21] = "Main Hand", [22] = "Off Hand", [23] = "Held In Off-hand", [25] = "Thrown", [26] = "Ranged", [28] = "Relic" }

local CLASS_BITS = { WARRIOR = 1, PALADIN = 2, HUNTER = 3, ROGUE = 4, PRIEST = 5, DEATHKNIGHT = 6, SHAMAN = 7, MAGE = 8, WARLOCK = 9, DRUID = 11 }

local function playerClassMask()
	local _, token = UnitClass("player")
	local id = CLASS_BITS[token or ""]
	return id and 2 ^ (id - 1) or 0
end

local function lockedEra(era)
	return (era or 0) > 0 and J.Has(J.HELLO_PROGRESSION) and era > (J.state or 18)
end

-- The views decide whose sets are listed and whose pieces count (claude/cj/core.md, Decisions): on a faction view its characters' pieces together, on the account view everyone's.
local KEY = "gear"
J.RegisterViews(KEY, { E = true, H = true, A = true, C = true })

local function countIn(c, view)
	local n = c.counts and c.counts[view or J.ViewFor(KEY)]
	if n and n.slots then return n.have, n.slots end
	return c.have, c.slots
end
local function complete(c, view)
	local have, slots = countIn(c, view)
	return slots > 0 and have >= slots
end

-- The Filter button's categories (title bar).
local cats = {
	{ key = "complete", section = "Progress", text = "Complete", test = function (c) return complete(c) end },
	{ key = "started", section = "Progress", text = "Started", test = function (c) return countIn(c) > 0 and not complete(c) end },
	{ key = "notStarted", section = "Progress", text = "Not started", test = function (c) return countIn(c) == 0 end },
	{ key = "locked", section = "Progression", text = "Locked by a later stage", when = function () return J.Has(J.HELLO_PROGRESSION) end, test = function (c) return lockedEra(c.era) and not complete(c) end },
}
for _, k in ipairs(KINDS) do
	-- A server older than the kinds sends none: its cards stay whatever is unticked.
	table.insert(cats, { key = "kind" .. k.bit, section = "Kind", any = true, text = k.many, test = function (c) return not c.kinds or band(c.kinds, k.bit) ~= 0 end })
end
J.RegisterFilter(KEY, cats)

-- What the sidebar goes by: "source", "rarity", or "expansion" (only on a realm that tells a card's stage).
local function organizedBy()
	local mode = JournalCharDB.tofuGear and JournalCharDB.tofuGear.organize
	if mode == "expansion" and not J.Has(J.HELLO_PROGRESSION) then mode = nil end
	return mode or "source"
end

local function text(v) return Unescape(tostring(v or "-")) end

local function itemName(id)
	local name, _, quality = GetItemInfo(id)
	if not name then J.QueryItem(id) end
	return name or ("item " .. id), quality
end

local function coloredItem(id)
	local name, quality = itemName(id)
	local _, _, _, hex = J.QualityColor(quality or 1)
	return (hex or "|cffffffff") .. name .. "|r"
end

-----------------------------------------
-- where an item comes from: the W command, kind I (JournalSources.h)

-- The same fields as CollectionData.lua's buildSources, which is local to that file; keep the two in step.
local function parseSources(rows)
	local list = {}
	for _, r in ipairs(rows) do
		local kind = r[1]
		local s = { kind = kind, index = r[2] }
		if kind == "V" then
			s.npc, s.copper, s.honor, s.arena, s.items, s.reqState, s.placed = r[3], r[4], r[5], r[6], r[7], r[8], r[9] == 1
			s.name, s.where, s.event = Unescape(tostring(r[10])), Unescape(tostring(r[11] or "-")), Unescape(tostring(r[12] or "-"))
		elseif kind == "D" then
			s.creature, s.chance, s.instance, s.boss, s.reqState, s.placed, s.rare = r[3], r[4], r[5], r[6], r[7], r[8] == 1, r[9] == 1
			s.name, s.where = Unescape(tostring(r[10])), Unescape(tostring(r[11] or "-"))
			s.variant, s.tabs = r[12] ~= 255 and r[12] or nil, Unescape(tostring(r[13] or "-"))
			s.base = r[14]
		elseif kind == "G" then
			s.object, s.chance, s.instance, s.boss, s.reqState, s.placed = r[3], r[4], r[5], r[6], r[7], r[8] == 1
			s.name, s.where = Unescape(tostring(r[9])), Unescape(tostring(r[10] or "-"))
			s.variant, s.tabs = r[11] ~= 255 and r[11] or nil, Unescape(tostring(r[12] or "-"))
		elseif kind == "P" then
			s.creature, s.chance, s.reqState, s.placed = r[3], r[4], r[5], r[6] == 1
			s.name, s.where, s.base = Unescape(tostring(r[7])), Unescape(tostring(r[8] or "-")), r[9]
		elseif kind == "F" then
			s.area, s.chance, s.reqState, s.name = r[3], r[4], r[5], Unescape(tostring(r[6]))
		elseif kind == "I" then
			s.item, s.chance = r[3], r[4]
		elseif kind == "R" then
			s.oneIn = tonumber(r[3]) or 0
		elseif kind == "Q" then
			s.quest, s.level, s.reqState, s.placed, s.faction = r[3], r[4], r[5], r[6] == 1, r[7]
			s.name, s.giver, s.where = Unescape(tostring(r[8])), Unescape(tostring(r[9] or "-")), Unescape(tostring(r[10] or "-"))
		elseif kind == "A" then
			s.achievement = r[3]
		elseif kind == "C" then
			s.spell, s.skill, s.rank, s.name = r[3], r[4], r[5], Unescape(tostring(r[6]))
			s.recipe, s.reqSpell, s.reqState = r[7] ~= 0 and r[7] or nil, r[8] ~= 0 and r[8] or nil, r[9]
		elseif kind == "T" then
			s.class, s.level, s.copper, s.reqState, s.placed, s.trainers = r[3], r[4], r[5], r[6], r[7] == 1, r[8]
			s.name, s.where = Unescape(tostring(r[9])), Unescape(tostring(r[10] or "-"))
		elseif kind == "S" then
			s.offer, s.coins, s.reqState = r[3], r[4], r[5]
		elseif kind == "B" then
			s.template, s.copper, s.reqState, s.placed = r[3], r[4], r[5], r[6] == 1
			s.name, s.where, s.seller = Unescape(tostring(r[7])), Unescape(tostring(r[8] or "-")), Unescape(tostring(r[9] or "-"))
		elseif kind == "U" then
			s.guildLevel, s.rank, s.copper, s.faction, s.reqState, s.placed, s.vendors = r[3], r[4], r[5], r[6], r[7], r[8] == 1, r[9]
			s.name, s.where = Unescape(tostring(r[10])), Unescape(tostring(r[11] or "-"))
		elseif kind == "N" then
			s.text = Unescape(tostring(r[3]))
		elseif kind == "+" then
			s.of, s.more = r[3], r[4]
		end
		s.reqState = s.reqState or 0
		table.insert(list, s)
	end
	return list
end

local sources = {}

local function loadSources(item, done)
	if sources[item] then done(sources[item]) return end
	J.Request("W", { "I", tostring(item) }, function (result)
		if result then sources[item] = parseSources(result.rows) end
		done(sources[item])
	end)
end

local function flagSource(item, s, done)
	J.Request("M", { "S", "I", tostring(item), tostring(s.index) }, function (result)
		done(result and result[2] and Unescape(result[2]) or nil)
	end)
end

-----------------------------------------
-- talking to the server

local catalog

local function parseCatalog(result)
	local out = { cards = {}, byId = {}, complete = tonumber(result.meta[2]) or 0 }
	for _, r in ipairs(result.rows) do
		if r[1] == "C" then
			local c = {
				id = tonumber(r[2]) or 0, group = tostring(r[3]), sort = tonumber(r[4]) or 0, faction = ({ "A", "H" })[tonumber(r[5]) or 0],
				classMask = tonumber(r[6]) or 0, era = tonumber(r[7]) or 0, slots = tonumber(r[8]) or 0, have = tonumber(r[9]) or 0,
				quality = tonumber(r[19]) or ({ L = 5, H = 7 })[tostring(r[3])] or 4, kinds = tonumber(r[20]),
				variants = tonumber(r[10]) or 0, tier = text(r[11]), name = text(r[12]),
				counts = { E = { slots = tonumber(r[13]), have = tonumber(r[14]) }, H = { slots = tonumber(r[15]), have = tonumber(r[16]) }, A = { slots = tonumber(r[17]), have = tonumber(r[18]) } },
			}
			table.insert(out.cards, c)
			out.byId[c.id] = c
		end
	end
	return out
end

-- A card is also a core entry (Widgets.lua, Account-wide display): faction "A", "H", or nil, classMask, and era.
-- Calls done(catalog) with every card and what this character, each faction, and the account have, asked fresh (collected pieces change all the time).
function J.LoadGearCatalog(done)
	J.Request("GEAR", nil, function (result)
		if result then
			catalog = parseCatalog(result)
			catalog.at = GetTime()
		end
		done(result and catalog or nil)
	end)
end

-- The catalog is asked for again when it is older than FRESH seconds or from before the bags changed.
local FRESH = 30
local bagsAt = 0
J.On("BAGS", function () bagsAt = GetTime() end)
local function outdated() return GetTime() - catalog.at >= FRESH or catalog.at <= bagsAt end

-- The sub-tab's label: the view's sets of every group.
local function report()
	local function count(view)
		local done, total = 0, 0
		for _, c in ipairs(catalog.cards) do
			if J.InView(c, view) then
				total = total + 1
				if complete(c, view) then done = done + 1 end
			end
		end
		return done, total
	end
	local view = J.ViewFor(KEY)
	local done, total = count(view)
	local hd, ht = count("H")
	local ad, at = count("A")
	J.ReportProgress(KEY, view, done, total, "Sets, weapons, and heirlooms with every piece collected, in every group. The characters of the view shown collect together.", { H = { done = hd, total = ht }, A = { done = ad, total = at } })
end

J.ProvideProgress(KEY, function (fresh)
	if catalog and not fresh then report() return end
	J.LoadGearCatalog(function (result) if result then report() end end)
end)

local function loadCard(id, done)
	J.Request("GEARC", { tostring(id) }, function (result)
		if not result then done(nil) return end
		local out = { variants = {}, chain = {} }
		for _, r in ipairs(result.rows) do
			if r[1] == "V" then
				out.variants[(tonumber(r[2]) or 0) + 1] = { itemLevel = tonumber(r[3]) or 0, quality = tonumber(r[4]) or 0, label = text(r[5]), slots = {} }
			elseif r[1] == "P" then
				local v = out.variants[(tonumber(r[2]) or 0) + 1]
				if v then
					local tokens = {}
					for id in tostring(r[9] or "-"):gmatch("%d+") do table.insert(tokens, tonumber(id)) end
					local p = { slot = tonumber(r[3]) or 0, item = tonumber(r[4]) or 0, have = tonumber(r[5]) == 1, era = tonumber(r[6]) or 0,
						bits = tonumber(r[7]) or 0, classMask = tonumber(r[8]) or 0, tokens = tokens, who = tonumber(r[10]) }
					local last = v.slots[#v.slots]
					if not last or last.slot ~= p.slot then
						last = { slot = p.slot, pieces = {} }
						table.insert(v.slots, last)
					end
					table.insert(last.pieces, p)
				end
			elseif r[1] == "W" then
				out.why = text(r[2])
			elseif r[1] == "Q" then
				local items = {}
				for id, count in tostring(r[5] or "-"):gmatch("(%d+)%*(%d+)") do table.insert(items, { item = tonumber(id), count = tonumber(count) }) end
				table.insert(out.chain, { step = tonumber(r[2]) or 0, quest = tonumber(r[3]) or 0, level = tonumber(r[4]) or 0, items = items, title = text(r[6]) })
			end
		end
		for _, v in ipairs(out.variants) do
			table.sort(v.slots, function (a, b) return (SLOT_ORDER[a.slot] or 99) < (SLOT_ORDER[b.slot] or 99) end)
		end
		done(out)
	end)
end

-- Whether the view's characters have a piece.
local WHO = { C = 1, H = 2, A = 4 }
local function pieceHave(p)
	local view = J.ViewFor(KEY)
	if not p.who then return p.have end
	return view == "E" and p.who > 0 or view ~= "E" and band(p.who, WHO[view]) ~= 0
end

-- The piece a slot shows: one the view's characters have, else one with a source that fits the class, else the first.
local function shownPiece(slot, classMask)
	local best
	for _, p in ipairs(slot.pieces) do
		local fits = p.classMask == 0 or band(p.classMask, classMask) ~= 0
		if pieceHave(p) and fits then return p end
		if not best and p.bits ~= 0 and fits then best = p end
	end
	return best or slot.pieces[1]
end

local function slotHave(slot)
	for _, p in ipairs(slot.pieces) do if pieceHave(p) then return true end end
	return false
end

-----------------------------------------
-- the tab

local function build(panel)
	local db = JournalCharDB.tofuGear or {}
	JournalCharDB.tofuGear = db
	if not GROUP_OF[db.group or ""] then db.group = "R" end
	db.tiers = db.tiers or {}
	db.at = db.at or {} -- the row picked when organized by rarity or by expansion
	db.classes, db.faction, db.show = nil, nil, nil -- the choices of the page's old Filter button

	local classMask = playerClassMask()
	local state = { loading = false, cards = {}, selected = nil, detail = nil, variant = 1, item = nil, details = {}, search = nil }

	local status = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	status:SetPoint("CENTER", panel, "CENTER", 0, 20)
	status:SetWidth(520)

	local body = CreateFrame("Frame", nil, panel)
	body:SetAllPoints(panel)
	body:Hide()

	local renderAll, renderTiers, renderCards, renderDetail, selectCard, refresh

	-----------------------------------------
	-- left: the search, and the groups with their tiers (seasons for PvP, expansions for legendaries)

	local left = CreateFrame("Frame", nil, body)
	left:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 0)
	left:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", 0, 0)
	left:SetWidth(J.RAIL_WIDE)

	local searchBox = J.CreateEditBox(left, J.RAIL_WIDE - 114)
	searchBox:SetPoint("TOPLEFT", left, "TOPLEFT", 8, -4)
	searchBox.hint = searchBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	searchBox.hint:SetPoint("LEFT", searchBox, "LEFT", 2, 0)
	searchBox.hint:SetText("Search set name")
	searchBox.hint:SetTextColor(0.6, 0.6, 0.6)

	local rail = J.CreateRail(left, function (id)
		local group, tier = id:match("^(%a):(.*)$")
		if organizedBy() ~= "source" then
			if not id:find(":", 1, true) then return end
			db.at[organizedBy()] = id
		elseif group then
			db.group = group
			db.tiers[group] = tier
		else
			return
		end
		if searchBox:GetText() ~= "" then searchBox:SetText("") searchBox:ClearFocus() end
		state.search = nil
		state.selected, state.detail, state.item = nil, nil, nil
		renderTiers()
		renderCards()
		renderDetail()
	end, { top = 30, width = J.RAIL_WIDE, folders = true })

	local ORGANIZE = {
		{ "source", "By source", "The groups: sets, legendaries, bosses' weapons, and the rest." },
		{ "rarity", "By rarity", "Rare, epic, legendary, and heirloom." },
		{ "expansion", "By expansion", "When each can first be had." },
	}
	local organize = J.CreateDropdown(left, 96, function ()
		local items = {}
		for _, o in ipairs(ORGANIZE) do
			if o[1] ~= "expansion" or J.Has(J.HELLO_PROGRESSION) then
				table.insert(items, { text = o[2], checked = organizedBy() == o[1], tooltipTitle = o[2], tooltipText = o[3],
					func = function ()
						CloseDropDownMenus()
						if organizedBy() == o[1] then return end
						db.organize = o[1] ~= "source" and o[1] or nil
						if searchBox:GetText() ~= "" then searchBox:SetText("") searchBox:ClearFocus() end
						state.search, state.revealed = nil, nil
						panel.PickRowOf(state.selected)
						renderAll()
					end })
			end
		end
		return items
	end)
	organize:SetPoint("TOPRIGHT", left, "TOPRIGHT", 0, -3)
	organize:SetText("Organize")
	J.SetTooltip(organize, function (tip)
		for _, o in ipairs(ORGANIZE) do if o[1] == organizedBy() then tip:SetText("Organize: " .. o[2], 1, 0.82, 0) tip:AddLine(o[3], 1, 1, 1, true) end end
	end)

	local function highlightRow(b)
		b.selectedBg = b:CreateTexture(nil, "BACKGROUND")
		b.selectedBg:SetAllPoints(b)
		b.selectedBg:SetTexture("Interface\\QuestFrame\\UI-QuestLogTitleHighlight")
		b.selectedBg:SetBlendMode("ADD")
		b.selectedBg:SetVertexColor(1, 0.82, 0, 0.5)
		local hl = b:CreateTexture(nil, "HIGHLIGHT")
		hl:SetAllPoints(b)
		hl:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
		hl:SetBlendMode("ADD")
	end

	local function lockIcon(parent)
		local lock = parent:CreateTexture(nil, "OVERLAY")
		lock:SetTexture("Interface\\LFGFrame\\UI-LFG-ICON-LOCK")
		lock:SetTexCoord(0, 0.71875, 0, 0.875)
		lock:SetSize(10, 12)
		return lock
	end

	-----------------------------------------
	-- middle: the cards

	local middle = J.CreateInset(body)
	middle:SetPoint("TOPLEFT", left, "TOPRIGHT", 6, 0)
	middle:SetPoint("BOTTOMLEFT", left, "BOTTOMRIGHT", 6, 0)
	middle:SetWidth(CARD_WIDTH)

	local cardScrollName = J.UniqueName("TofuGearCardScroll")
	local cardScroll = CreateFrame("ScrollFrame", cardScrollName, middle, "FauxScrollFrameTemplate")
	cardScroll:SetPoint("TOPLEFT", middle, "TOPLEFT", 4, -4)
	cardScroll:SetPoint("BOTTOMRIGHT", middle, "BOTTOMRIGHT", -26, 4)
	J.SkinScrollBar(cardScroll, cardScrollName)

	local empty = middle:CreateFontString(nil, "OVERLAY", "GameFontDisable")
	empty:SetPoint("TOP", middle, "TOP", 0, -60)
	empty:SetWidth(250)

	local cardRows = {}
	local function makeCardRow(i)
		local b = CreateFrame("Button", nil, middle)
		b:SetHeight(CARD_ROW)
		b:SetPoint("TOPLEFT", middle, "TOPLEFT", 6, -6 - (i - 1) * CARD_ROW)
		b:SetPoint("RIGHT", cardScroll, "RIGHT", 0, 0)
		b.check = b:CreateTexture(nil, "ARTWORK")
		b.check:SetSize(14, 14)
		b.check:SetPoint("LEFT", b, "LEFT", 2, 0)
		b.count = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		b.count:SetPoint("TOPRIGHT", b, "TOPRIGHT", -4, -4)
		b.name = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		b.name:SetPoint("TOPLEFT", b, "TOPLEFT", 22, -3)
		b.name:SetPoint("RIGHT", b.count, "LEFT", -4, 0)
		b.name:SetJustifyH("LEFT")
		b.lock = lockIcon(b)
		b.lock:SetPoint("RIGHT", b.count, "LEFT", -2, 0)
		b.desc = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		b.desc:SetPoint("TOPLEFT", b.name, "BOTTOMLEFT", 0, -2)
		b.marks = J.CreateMarks(b, 14)
		b.marks:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -2, 2)
		b.desc:SetPoint("RIGHT", b.marks, "LEFT", -4, 0)
		b.desc:SetJustifyH("LEFT")
		b.desc:SetTextColor(0.7, 0.7, 0.7)
		highlightRow(b)
		b:SetScript("OnClick", function (self) if self.card then selectCard(self.card) end end)
		return b
	end

	-----------------------------------------
	-- right: the selected card

	local right = J.CreateInset(body)
	right:SetPoint("TOPLEFT", middle, "TOPRIGHT", 6, 0)
	right:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, 0)

	local model = J.CreateModelView(right)
	model:SetPoint("TOPLEFT", right, "TOPLEFT", 8, -8)
	model:SetPoint("TOPRIGHT", right, "TOPRIGHT", -8, -8)
	model:SetHeight(250)

	local detail = J.CreateScrollArea(right)
	detail:SetPoint("TOPLEFT", model, "BOTTOMLEFT", 0, -6)
	detail:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", -28, 8)
	local dc = detail.content

	-- With nothing picked: what the group is, and why it is here.
	local intro = right:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	intro:SetPoint("TOPLEFT", right, "TOPLEFT", 16, -16)
	intro:SetPoint("RIGHT", right, "RIGHT", -16, 0)
	intro:SetJustifyH("LEFT")
	local introWhy = right:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	introWhy:SetPoint("TOPLEFT", intro, "BOTTOMLEFT", 0, -8)
	introWhy:SetPoint("RIGHT", right, "RIGHT", -16, 0)
	introWhy:SetJustifyH("LEFT")
	introWhy:SetSpacing(3)

	local texts = J.CreatePool(function ()
		local fs = dc:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		fs:SetJustifyH("LEFT")
		return fs
	end)
	local variantButtons = J.CreatePool(function ()
		local b = J.CreateButton(dc, "", 90, 20)
		b:SetScript("OnClick", function (self)
			state.variant = self.index
			state.item = nil
			renderDetail()
		end)
		return b
	end)
	local pieceRows = J.CreatePool(function ()
		local b = CreateFrame("Button", nil, dc)
		b:SetHeight(PIECE_ROW)
		b.icon = b:CreateTexture(nil, "ARTWORK")
		b.icon:SetSize(18, 18)
		b.icon:SetPoint("LEFT", b, "LEFT", 18, 0)
		b.check = b:CreateTexture(nil, "ARTWORK")
		b.check:SetSize(14, 14)
		b.check:SetPoint("LEFT", b, "LEFT", 0, 0)
		b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		b.label:SetPoint("LEFT", b.icon, "RIGHT", 6, 0)
		b.label:SetPoint("RIGHT", b, "RIGHT", -16, 0)
		b.label:SetJustifyH("LEFT")
		b.lock = lockIcon(b)
		b.lock:SetPoint("RIGHT", b, "RIGHT", -2, 0)
		highlightRow(b)
		b:SetScript("OnClick", function (self)
			if not self.item then return end
			if J.HandleItemClick(self.item) then return end
			state.item = self.item
			renderDetail()
		end)
		b:SetScript("OnEnter", function (self) if self.item then J.ShowItemTooltip(self, self.item) end end)
		b:SetScript("OnLeave", function () GameTooltip:Hide() end)
		return b
	end)
	local sourceRows = J.CreatePool(function ()
		local b = CreateFrame("Button", nil, dc)
		b.icon = b:CreateTexture(nil, "ARTWORK")
		b.icon:SetSize(16, 16)
		b.icon:SetPoint("TOPLEFT", b, "TOPLEFT", 0, -1)
		b.title = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		b.title:SetPoint("TOPLEFT", b, "TOPLEFT", 22, 0)
		b.title:SetPoint("RIGHT", b, "RIGHT", 0, 0)
		b.title:SetJustifyH("LEFT")
		b.detail = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		b.detail:SetPoint("TOPLEFT", b.title, "BOTTOMLEFT", 0, -1)
		b.detail:SetPoint("RIGHT", b, "RIGHT", 0, 0)
		b.detail:SetJustifyH("LEFT")
		b.detail:SetTextColor(0.75, 0.75, 0.75)
		local hl = b:CreateTexture(nil, "HIGHLIGHT")
		hl:SetAllPoints(b)
		hl:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
		hl:SetBlendMode("ADD")
		hl:SetVertexColor(1, 1, 1, 0.4)
		b:SetScript("OnClick", function (self)
			local s, item = self.source, self.sourceItem
			if not s then return end
			if s.kind == "I" then
				if J.HandleItemClick(s.item) then return end
				state.item = s.item
				renderDetail()
				return
			elseif (s.kind == "D" or s.kind == "G") and s.instance and s.instance > 0 then
				J.OpenInstance(s.instance, { boss = s.boss and s.boss > 0 and s.boss or nil, tab = "loot", variant = s.variant })
				return
			elseif s.kind == "Q" and s.quest and Journal.OpenQuest then
				Journal.OpenQuest(s.quest)
				return
			end
			if s.placed then
				flagSource(item, s, function (where)
					J.Print(where and ("Flagged on your map: " .. where) or "That spot is not on a map the Journal knows.")
				end)
			end
		end)
		b:SetScript("OnEnter", function (self)
			local s = self.source
			if not s then return end
			if s.kind == "I" then
				J.ShowItemTooltip(self, s.item)
			elseif s.placed or (s.instance and s.instance > 0) or s.kind == "Q" then
				GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
				GameTooltip:SetText(self.title:GetText() or "")
				GameTooltip:AddLine((s.instance and s.instance > 0) and "Click to open it in the dungeon journal."
					or s.kind == "Q" and "Click to open the quest." or "Click to flag it on your map.", 0.8, 0.8, 0.8)
				GameTooltip:Show()
			end
		end)
		b:SetScript("OnLeave", function () GameTooltip:Hide() end)
		return b
	end)
	local questButtons = J.CreatePool(function ()
		local b = J.CreateButton(dc, "Quest", 50, 18)
		b:SetScript("OnClick", function (self) if self.quest and Journal.OpenQuest then Journal.OpenQuest(self.quest) end end)
		return b
	end)

	-----------------------------------------
	-- filtering

	-- In the view. The counts are over these, whatever the filter hides.
	local function inView(c)
		return J.InView(c, J.ViewFor(KEY))
	end

	local function sortCards(list)
		table.sort(list, function (a, b)
			if a.sort ~= b.sort then return a.sort < b.sort end
			if a.name ~= b.name then return a.name < b.name end
			return a.id < b.id
		end)
	end

	-- The rows that lead to a card, from the top: { id, name, order, icon }. The last one is the row that lists it.
	local function pathOf(c)
		local g = GROUP_OF[c.group]
		if not g then return nil end
		local mode = organizedBy()
		if mode == "source" then return { { g.key, g.name, g.order, g.icon }, { g.key .. ":" .. c.tier, c.tier, c.sort } } end
		local top
		if mode == "rarity" then
			local r = RARITIES[c.quality] or RARITIES[4]
			top = { "q" .. r.quality, r.name, r.order, r.icon }
		else
			local name = J.EraName(c.era)
			top = { "e" .. ERAS[name].order, name, ERAS[name].order, ERAS[name].icon }
		end
		local group = top[1] .. "/" .. g.key
		return { top, { group, g.name, g.order, g.icon }, { group .. ":" .. c.tier, c.tier, c.sort } }
	end

	local function rowOf(c)
		local path = pathOf(c)
		return path and path[#path][1]
	end

	-- The sidebar row whose cards are listed, and the group of those cards.
	local function pickedRow()
		if organizedBy() ~= "source" then return db.at[organizedBy()] end
		local tier = db.tiers[db.group]
		return tier and (db.group .. ":" .. tier) or nil
	end
	local function pickedGroup()
		if organizedBy() == "source" then return db.group end
		return (pickedRow() or ""):match("/(%a):")
	end

	-- A search looks through every group.
	local function cardListed(c)
		return (state.search ~= nil or rowOf(c) == pickedRow()) and inView(c)
	end

	-- The sidebar: a row shows while the filter leaves a card of it.
	local tree = {}
	local function buildTiers()
		tree = {}
		if not catalog then return end
		local passes = J.FilterTest(KEY)
		local byId, leaves = {}, {}
		for _, c in ipairs(catalog.cards) do
			local path = inView(c) and pathOf(c)
			local list = tree
			for depth, p in ipairs(path or {}) do
				local row = byId[p[1]]
				if not row then
					local group = GROUP_OF[c.group]
					row = { id = p[1], name = p[2], sort = p[3], icon = p[4], done = 0, total = 0, era = c.era, children = depth < #path and {} or nil }
					local why = p[1]:match("^%a$") or p[1]:match("/%a$")
					row.tip = function (tip)
						tip:AddLine(group.sets and organizedBy() == "source" and "Complete sets" or "Collected", 1, 1, 1)
						if why then tip:AddLine(group.why, 0.8, 0.8, 0.8, true) end
					end
					byId[p[1]] = row
					table.insert(list, row)
				end
				row.total = row.total + 1
				if complete(c) then row.done = row.done + 1 end
				if c.era < row.era then row.era = c.era end
				if passes(c) then row.shown = true end
				list = row.children
			end
		end
		local function tidy(list)
			for i = #list, 1, -1 do if not list[i].shown then table.remove(list, i) end end
			table.sort(list, function (a, b)
				if a.sort ~= b.sort then return a.sort < b.sort end
				return a.name < b.name
			end)
			for _, row in ipairs(list) do
				if row.children then tidy(row.children) else row.locked = lockedEra(row.era) table.insert(leaves, row.id) end
			end
		end
		tidy(tree)
		-- The row picked is gone: the first one, of the same group when that is how they are organized.
		local mode, picked = organizedBy(), pickedRow()
		for _, id in ipairs(leaves) do if id == picked then return end end
		if mode ~= "source" then db.at[mode] = leaves[1] return end
		db.tiers[db.group] = nil
		for _, id in ipairs(leaves) do
			local group, tier = id:match("^(%a):(.*)$")
			if group == db.group then db.tiers[group] = tier return end
		end
	end

	renderTiers = function (reveal)
		rail:Set(tree, not state.search and pickedRow() or nil, reveal)
	end

	renderCards = function ()
		state.cards = {}
		if catalog then
			local passes = J.FilterTest(KEY)
			for _, c in ipairs(catalog.cards) do
				if cardListed(c) and passes(c) and (not state.search or c.name:lower():find(state.search, 1, true)) then
					table.insert(state.cards, c)
				end
			end
		end
		sortCards(state.cards)
		local offset = FauxScrollFrame_GetOffset(cardScroll)
		local count = J.FitRows(cardRows, middle, CARD_ROW, makeCardRow, renderCards)
		for i = 1, count do
			local b = cardRows[i]
			local c = state.cards[offset + i]
			b.card = c
			if not c then
				b:Hide()
			else
				b:Show()
				local full = complete(c)
				b.check:SetTexture(full and "Interface\\RaidFrame\\ReadyCheck-Ready" or "Interface\\RaidFrame\\ReadyCheck-NotReady")
				local have, slots = countIn(c)
				b.check:SetAlpha(full and 1 or (have > 0 and 0.8 or 0.35))
				b.name:SetText(c.name)
				if full then b.name:SetTextColor(0.4, 1, 0.4) else b.name:SetTextColor(1, 0.82, 0) end
				b.count:SetText(have .. "/" .. slots)
				setShown(b.lock, lockedEra(c.era))
				local bits = {}
				if state.search then table.insert(bits, c.tier) end
				for _, k in ipairs(KINDS) do if k.one and c.kinds and band(c.kinds, k.bit) ~= 0 then table.insert(bits, k.one) end end
				if c.variants > 1 then table.insert(bits, c.variants .. " versions") end
				b.marks:SetEntry(c)
				b.desc:SetText(table.concat(bits, "  "))
				setShown(b.selectedBg, state.selected == c)
			end
		end
		FauxScrollFrame_Update(cardScroll, #state.cards, count, CARD_ROW)
		if not catalog then
			empty:SetText("Loading...")
			empty:Show()
		elseif #state.cards == 0 then
			empty:SetText(state.search and "Nothing matches the search." or "Nothing here matches the filter.")
			empty:Show()
		else
			empty:Hide()
		end
	end
	cardScroll:SetScript("OnVerticalScroll", function (self, offset)
		FauxScrollFrame_OnVerticalScroll(self, offset, CARD_ROW, renderCards)
	end)

	-----------------------------------------
	-- detail

	local function wearSet()
		model:Undress()
		local d, v = state.detail, state.detail and state.detail.variants[state.variant]
		if not v then return end
		for _, slot in ipairs(v.slots) do
			local p = shownPiece(slot, classMask)
			if p and slot.slot ~= 2 and slot.slot ~= 11 and slot.slot ~= 12 then model:TryOn("item:" .. p.item) end
		end
		if d then model.dressed = state.selected end
	end

	renderDetail = function ()
		texts:Reset()
		variantButtons:Reset()
		pieceRows:Reset()
		sourceRows:Reset()
		questButtons:Reset()
		local c = state.selected
		local group = GROUP_OF[(c and c.group) or pickedGroup() or ""]
		setShown(intro, not c and group ~= nil and not state.search)
		setShown(introWhy, intro:IsShown())
		if not c then
			intro:SetText(group and group.name or "")
			introWhy:SetText(group and group.why or "")
			model:Hide()
			detail:SetContentHeight(1)
			return
		end
		model:Show()

		local width = math.max(200, dc:GetWidth() - 4)
		local y = 0
		local function line(value, r, g, b, font, indent)
			local fs = texts:Get()
			fs:SetFontObject(_G[font or "GameFontHighlightSmall"])
			fs:SetWidth(width - (indent or 0))
			fs:ClearAllPoints()
			fs:SetPoint("TOPLEFT", dc, "TOPLEFT", indent or 0, -y)
			fs:SetText(value)
			fs:SetTextColor(r or 1, g or 1, b or 1)
			y = y + fs:GetStringHeight() + 4
			return fs
		end

		line(c.name, 1, 0.82, 0, "GameFontNormalLarge")
		local info = { c.tier }
		for _, r in ipairs(J.Restrictions(c)) do if r.text ~= info[#info] then table.insert(info, r.text) end end
		line(table.concat(info, "   "), 0.75, 0.75, 0.75)
		if lockedEra(c.era) then line("Locked: your progression has not reached this yet.", 1, 0.4, 0.3) end

		local d = state.detail
		if not d then
			line("Loading...", 0.6, 0.6, 0.6)
			detail:SetContentHeight(y + 10)
			return
		end
		if not d.variants[state.variant] then state.variant = 1 end
		local v = d.variants[state.variant]
		local why = J.NonEmpty(d.why) or group and group.why
		if why then
			y = y + 2
			line("Why it's collected", 1, 0.82, 0, "GameFontNormal")
			line(why, 1, 1, 1)
			y = y + 2
		end
		if model.dressed ~= c or model.variant ~= state.variant then
			model.variant = state.variant
			J.ShowPlayer(model, "gear", wearSet)
		end

		-- the versions
		if #d.variants > 1 then
			y = y + 2
			local x = 0
			for i, vv in ipairs(d.variants) do
				local b = variantButtons:Get()
				b.index = i
				b:SetText((i == state.variant and "|cffffffff" or "|cffb0b0b0") .. (vv.label ~= "" and vv.label or ("Item level " .. vv.itemLevel)) .. "|r")
				b:SetWidth(math.max(70, b:GetFontString():GetStringWidth() + 20))
				if x + b:GetWidth() > width and x > 0 then x = 0; y = y + 24 end
				b:ClearAllPoints()
				b:SetPoint("TOPLEFT", dc, "TOPLEFT", x, -y)
				x = x + b:GetWidth() + 4
			end
			y = y + 26
		end

		-- the pieces
		if v then
			local have = 0
			for _, slot in ipairs(v.slots) do if slotHave(slot) then have = have + 1 end end
			line(string.format("Collected %d of %d%s%s", have, #v.slots, v.itemLevel > 0 and ("   item level " .. v.itemLevel) or "", #d.variants == 1 and J.NonEmpty(v.label) and ("   " .. v.label) or ""), 0.85, 0.85, 0.85, "GameFontNormal")
			for _, slot in ipairs(v.slots) do
				local p = shownPiece(slot, classMask)
				local b = pieceRows:Get()
				b.item = p.item
				b:ClearAllPoints()
				b:SetPoint("TOPLEFT", dc, "TOPLEFT", 0, -y)
				b:SetWidth(width)
				local got = slotHave(slot)
				b.check:SetTexture(got and "Interface\\RaidFrame\\ReadyCheck-Ready" or "Interface\\RaidFrame\\ReadyCheck-NotReady")
				b.check:SetAlpha(got and 1 or 0.5)
				b.icon:SetTexture(J.ItemIcon(p.item))
				local label = coloredItem(p.item) .. "  |cff808080" .. (SLOT_NAMES[slot.slot] or "") .. "|r"
				if p.bits == 0 and #p.tokens == 0 then label = label .. "  |cff9d9d9d(no source on this realm)|r" end
				if #slot.pieces > 1 then label = label .. "  |cff808080+" .. (#slot.pieces - 1) .. " other " .. (#slot.pieces == 2 and "version" or "versions") .. "|r" end
				b.label:SetText(label)
				setShown(b.lock, lockedEra(p.era))
				setShown(b.selectedBg, state.item == p.item)
				y = y + PIECE_ROW
			end
		end

		-- a legendary's quest chain
		if #d.chain > 0 then
			y = y + 6
			line("Quest chain", 1, 0.82, 0, "GameFontNormal")
			for i, step in ipairs(d.chain) do
				local qb = questButtons:Get()
				qb.quest = step.quest
				qb:ClearAllPoints()
				qb:SetPoint("TOPLEFT", dc, "TOPLEFT", 0, -y)
				setShown(qb, Journal.OpenQuest ~= nil)
				line(string.format("%d. %s%s", i, step.title, step.level > 0 and (" |cff808080(level " .. step.level .. ")|r") or ""), 0.95, 0.95, 0.95, nil, 56)
				for _, it in ipairs(step.items) do
					local b = pieceRows:Get()
					b.item = it.item
					b:ClearAllPoints()
					b:SetPoint("TOPLEFT", dc, "TOPLEFT", 56, -y)
					b:SetWidth(width - 56)
					b.check:SetTexture(nil)
					b.icon:SetTexture(J.ItemIcon(it.item))
					b.label:SetText((it.count > 1 and (it.count .. " x ") or "") .. coloredItem(it.item))
					b.lock:Hide()
					setShown(b.selectedBg, state.item == it.item)
					y = y + PIECE_ROW
				end
			end
		end

		-- where the selected item comes from
		local item = state.item
		if not item and v and v.slots[1] then
			local p = shownPiece(v.slots[1], classMask)
			item = p and p.item
		end
		if item then
			y = y + 8
			line("Where " .. coloredItem(item) .. " comes from", 1, 0.82, 0, "GameFontNormal")
			local piece
			if v then
				for _, slot in ipairs(v.slots) do for _, p in ipairs(slot.pieces) do if p.item == item then piece = p end end end
			end
			local list = sources[item]
			if not list then
				line("Loading...", 0.6, 0.6, 0.6)
				loadSources(item, function () if state.selected == c then renderDetail() end end)
			elseif #list == 0 and piece and #piece.tokens > 0 then
				line("Made by using these (click for where one comes from):", 0.85, 0.85, 0.85)
			elseif #list == 0 then
				line("Nothing on this realm gives it.", 0.6, 0.6, 0.6)
			else
				for _, s in ipairs(list) do
					local title, sub, icon = J.DescribeSource(s)
					local b = sourceRows:Get()
					b.source, b.sourceItem = s, item
					b.icon:SetTexture(icon)
					b.title:SetText(title)
					b.detail:SetText(sub or "")
					b:ClearAllPoints()
					b:SetPoint("TOPLEFT", dc, "TOPLEFT", 0, -y)
					b:SetWidth(width)
					local h = (b.title:GetStringHeight() or 12) + ((sub and sub ~= "") and (b.detail:GetStringHeight() + 2) or 0) + 4
					b:SetHeight(h)
					y = y + h + 2
				end
			end
			if piece and #piece.tokens > 0 then
				y = y + 4
				if not (list and #list == 0) then line("Bought or turned in with (click for where it drops):", 0.85, 0.85, 0.85) end
				for _, token in ipairs(piece.tokens) do
					local b = pieceRows:Get()
					b.item = token
					b:ClearAllPoints()
					b:SetPoint("TOPLEFT", dc, "TOPLEFT", 0, -y)
					b:SetWidth(width)
					b.check:SetTexture(nil)
					b.icon:SetTexture(J.ItemIcon(token))
					b.label:SetText(coloredItem(token))
					b.lock:Hide()
					setShown(b.selectedBg, false)
					y = y + PIECE_ROW
				end
			end
			if state.item == nil then line("Click a piece to see where it comes from.", 0.6, 0.6, 0.6) end
		end
		detail:SetContentHeight(y + 10)
	end

	selectCard = function (c)
		state.selected = c
		state.detail = state.details[c.id]
		state.variant = 1
		state.item = nil
		model.dressed = nil
		renderCards()
		renderDetail()
		detail:ScrollToTop()
		if state.detail then return end
		loadCard(c.id, function (d)
			state.details[c.id] = d or { variants = {}, chain = {} }
			if state.selected ~= c then return end
			state.detail = state.details[c.id]
			-- Start on the version the view's characters have the most of.
			local best, bestHave = 1, -1
			for i, v in ipairs(state.detail.variants) do
				local have = 0
				for _, slot in ipairs(v.slots) do if slotHave(slot) then have = have + 1 end end
				if have > bestHave then best, bestHave = i, have end
			end
			state.variant = best
			renderDetail()
		end)
	end

	local function say(str)
		body:Hide()
		status:SetText(str)
		status:Show()
	end
	local wait = J.CreateWait(function () if panel:IsVisible() then say("Loading the gear lists...") end end)

	-- After a new catalog: the picked set is found again in it, and its pieces are asked for again while the old ones stay on screen. Returns a picked set whose pieces were never loaded.
	local function adopt()
		if state.catalog == catalog then return nil end
		state.catalog, state.details = catalog, {}
		local c = state.selected and catalog.byId[state.selected.id]
		state.selected = c
		if not c then state.detail, state.item = nil, nil return nil end
		if not state.detail then return c end
		loadCard(c.id, function (d)
			if not d or state.catalog ~= catalog then return end
			state.details[c.id] = d
			if state.selected ~= c then return end
			state.detail = d
			renderDetail()
		end)
	end

	renderAll = function ()
		if not J.serverReady then
			wait.Stop()
			say("Waiting for the server...")
			return
		end
		if not catalog then
			wait.Start()
			refresh()
			return
		end
		wait.Stop()
		local again = adopt()
		status:Hide()
		body:Show()
		buildTiers()
		report()
		renderTiers(not state.revealed)
		state.revealed = true
		renderCards()
		renderDetail()
		if again then selectCard(again) end
	end

	refresh = function ()
		if state.loading then return end
		state.loading = true
		J.LoadGearCatalog(function (result)
			state.loading = false
			if not result then
				wait.Stop()
				if not catalog then say("The server did not answer. Open the tab again to retry.") end
				return
			end
			if panel:IsVisible() then renderAll() end
		end)
	end

	searchBox:SetScript("OnEditFocusGained", function (self) self.hint:Hide() end)
	searchBox:SetScript("OnEditFocusLost", function (self) setShown(self.hint, self:GetText() == "") end)
	searchBox:SetScript("OnTextChanged", function (self)
		local value = (self:GetText() or ""):lower()
		state.search = #value >= 2 and value or nil
		renderTiers()
		renderCards()
		if not state.selected then renderDetail() end
	end)

	-- Puts the sidebar on the row that lists a card.
	panel.PickRowOf = function (c)
		local id = c and c.group and rowOf(c)
		if not id then return end
		if organizedBy() ~= "source" then db.at[organizedBy()] = id return end
		db.group = c.group
		db.tiers[c.group] = c.tier
	end

	panel.Render = function ()
		-- Draws what is known, and asks again when that is old: collected pieces change while the tab is closed.
		renderAll()
		if J.serverReady and catalog and outdated() then refresh() end
	end
	panel.Open = function (group, tier)
		if group then db.group, db.organize = GROUP_OF[group] and group or "R", nil end
		if tier then db.tiers[db.group] = tier end
		state.selected, state.detail, state.item, state.search, state.revealed = nil, nil, nil, nil, nil
		searchBox:SetText("")
		if panel:IsVisible() then renderAll() end
	end

	J.On("READY", function () if panel:IsVisible() then panel.Render() end end)
	-- The view or the filter changed: a set it no longer lists is no longer picked.
	local function relist()
		if not panel:IsVisible() or not catalog then return end
		local c = state.selected
		if c and not (cardListed(c) and J.FilterTest(KEY)(c)) then state.selected, state.detail, state.item = nil, nil, nil end
		FauxScrollFrame_SetOffset(cardScroll, 0)
		renderAll()
	end
	J.On("MASTER_VIEW", relist)
	J.On("FILTER_CHANGED", function (scope) if scope == KEY then relist() end end)
	J.On("ITEM_INFO", function () if panel:IsVisible() and catalog then renderCards() renderDetail() end end)
	J.On("CACHE_RESET", function ()
		catalog = nil
		sources = {}
		state.details = {}
	end)

	-- The Back button. adopt finds the picked set again in a new catalog by its id.
	J.RegisterPlace(KEY, {
		get = function () return { organize = db.organize, row = organizedBy() ~= "source" and pickedRow() or nil, group = db.group, tier = db.tiers[db.group], card = state.selected and state.selected.id, name = state.selected and state.selected.name or nil } end,
		set = function (p)
			if db.organize == p.organize and (p.organize and db.at[p.organize] or nil) == p.row and db.group == p.group and db.tiers[p.group] == p.tier and (state.selected and state.selected.id) == p.card then return end
			db.organize, db.group = p.organize, p.group
			if p.row then db.at[p.organize] = p.row end
			db.tiers[p.group] = p.tier
			state.search = nil
			if searchBox:GetText() ~= "" then searchBox:SetText("") searchBox:ClearFocus() end
			state.selected, state.detail, state.item = p.card and { id = p.card } or nil, nil, nil
			if not catalog then return end
			local c = p.card and catalog.byId[p.card]
			state.selected = nil
			renderAll()
			if c then selectCard(c) end
		end,
	})

	renderAll()
end

local gearPanel = Journal.TofuTab("gear", {
	enabled = true,
	icon = "Interface\\Icons\\INV_Chest_Plate16",
	build = function (panel)
		build(panel)
	end,
	onShow = function (p)
		if p.Render then p.Render() end
	end,
})

-- Opens the Armory tab on a group ("D", "R", "P", "L", "B", "F", "H") and, optionally, a tier label.
function Journal.OpenGear(group, tier)
	if not gearPanel then return false end
	J.RememberPlace("gear")
	JournalCharDB.tofuGear = JournalCharDB.tofuGear or {}
	local db = JournalCharDB.tofuGear
	if group then db.group, db.organize = group, nil end
	if tier then
		db.tiers = db.tiers or {}
		db.tiers[group or db.group or "R"] = tier
	end
	if gearPanel.Open then gearPanel.Open(group, tier) end
	return Journal.OpenTab("gear")
end

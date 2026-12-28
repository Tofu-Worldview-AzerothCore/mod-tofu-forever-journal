-- Tofu Worldview fork: the Armory tab, named Gear until 2026-12-26 (its key, file names, and server prefix still are; batch dec18-journal, T4). Server prefix GEAR (src/JournalTofuGear.cpp).
--
-- Every dungeon set, raid tier set, PvP set by season, legendary weapon, weapon of a raid's last boss, famous weapon, and heirloom, as cards, each with a slot for every piece it has. A slot holds the real item for the whole account, by the rules of the trophy slots, and a card is complete when each slot of one version is full (Chris, 2026-12-27). "Had before" is only said.
--
-- Three views on core's catalog page (CorePage.lua): the hall, a tier of sets as armor stands, each the player's character in what is in the set's slots; the stand, one set with its slots around the character; and the rack, the weapons and heirlooms as the page's own list and panel, where the character wears its own gear and the piece picked. A search and Everything use the list. Each card says why it is collected: the final boss and famous weapons with words from the server (tools/build_armory_weapons.py), the others with their group's (why in GROUPS). Organize: source (the groups below, and their tiers), rarity, or expansion.
--
-- For other tabs: Journal.OpenGear(group, tier) opens the tab on a group ("D", "R", "P", "L", "B", "F", "H") and tier label; J.LoadGearCatalog(done) gives the catalog (the PvP tab's Gear section can list group "P" from it).

local J = Journal
local setShown = J.SetShown
local Unescape = J.Unescape
local band = bit.band

local LIST_WIDTH = 290
local PIECE_ROW = 22
local STAND_ROW, STANDS = 200, 5 -- the hall: a row's height, and how many stand in it
local DOLL_WIDTH = 440
local SLOT = 37

local GROUPS = {
	{ key = "R", name = "Raid Tiers", icon = "Interface\\Icons\\INV_Chest_Plate16", sets = true, why = "The armor each class earned in the raids of its time, one set for each step on the way to the Lich King." },
	{ key = "D", name = "Dungeon Sets", icon = "Interface\\Icons\\Achievement_Boss_EdwinVancleef", sets = true, why = "The sets that dungeons drop or that their tokens buy, worn on the way to the raids." },
	{ key = "P", name = "PvP", icon = "Interface\\Icons\\Achievement_BG_winWSG", sets = true, why = "The armor of the battlegrounds and arenas, one set for each season and rank." },
	{ key = "L", name = "Legendary Weapons", icon = "Interface\\Icons\\INV_Hammer_Unique_Sulfuras", why = "The orange weapons, the rarest in the game. Each has a story, and most a long quest." },
	{ key = "B", name = "Final Boss Weapons", icon = "Interface\\Icons\\Achievement_Boss_LichKing", why = "Every epic weapon, shield, and off-hand that the last boss of a raid drops: proof that the raid was finished." },
	{ key = "F", name = "Famous Weapons", icon = "Interface\\Icons\\INV_Sword_39", why = "Weapons that players remember, for their quest, their maker, their story, or what they do." },
	{ key = "H", name = "Heirlooms", icon = "Interface\\Icons\\INV_Axe_09", why = "Gear that grows with its bearer from level 1 to 80, and that is handed on to the next character." },
}
local GROUP_OF = {}
for i, g in ipairs(GROUPS) do g.order = i GROUP_OF[g.key] = g end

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

local function playerClassMask()
	local id = J.PlayerClass()
	return id ~= 0 and 2 ^ (id - 1) or 0
end

-- The views decide whose sets are listed and whose pieces count (claude/cj/core.md, Decisions): on a faction view its characters' pieces together, on the account view everyone's.
local KEY = "gear"
J.RegisterViews(KEY, { E = true, H = true, A = true, C = true })

-- The slots are the account's, so every view has the same ones filled.
local function countIn(c) return c.have, c.slots end
-- The piece that was put in last, { item, at }, or nil.
local function newestOf(c) return c.newest end
local function complete(c)
	local have, slots = countIn(c)
	return slots > 0 and have >= slots
end

-- The Filter's options.
local kinds = {}
for _, k in ipairs(KINDS) do
	-- A server older than the kinds sends none: its cards stay whatever is unticked.
	table.insert(kinds, { "kind" .. k.bit, k.many, function (c) return not c.kinds or band(c.kinds, k.bit) ~= 0 end })
end
J.UseFilter(KEY, {
	J.Filters.Progress(complete, { "complete", "Complete" }, { "notStarted", "Not started" }, { "started", "Started", function (c, view) return countIn(c) > 0 and not complete(c) end }),
	J.Filters.Locked(complete),
	J.Filters.Leaves(complete),
	J.Filters.Choices("Kind", kinds, true),
})

-- The group and the tier of a card, as rows of the sidebar.
local function groupNodes(c)
	local g = GROUP_OF[c.group]
	if not g then return {} end
	return {
		{ id = g.key, name = g.name, order = g.order, icon = g.icon, tip = function (tip)
			tip:AddLine(g.sets and "Complete sets" or "Collected", 1, 1, 1)
			tip:AddLine(g.why, 0.8, 0.8, 0.8, true)
		end },
		{ id = g.key .. ":" .. c.tier, name = c.tier, order = c.sort },
	}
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

-- What says that a card or a piece goes away at a stage; add(text, r, g, b) shows it.
local function leaveLine(add, x)
	local note = J.LeaveNote(x.ends)
	if note then add(note, unpack(J.PROGRESSION_COLOR)) end
end

-----------------------------------------
-- where an item comes from: the W command, kind I (JournalSources.h)

local sources = {}

local function loadSources(item, done)
	if sources[item] then done(sources[item]) return end
	J.Request("W", { "I", tostring(item) }, function (result)
		if result then sources[item] = J.ParseSources(result.rows) end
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
				variants = tonumber(r[10]) or 0, tier = text(r[11]), name = text(r[12]), item = tonumber(r[21]) or 0, ends = tonumber(r[22]), wears = {},
			}
			table.insert(out.cards, c)
			out.byId[c.id] = c
		elseif r[1] == "S" then
			-- What is in the slots of the card's fullest version.
			local c = out.byId[tonumber(r[2]) or 0]
			for id in tostring(r[4] or ""):gmatch("%d+") do if c then table.insert(c.wears, tonumber(id)) end end
		elseif r[1] == "N" then
			local c = out.byId[tonumber(r[3]) or 0]
			if c and r[2] == "E" then c.newest = { item = tonumber(r[4]) or 0, at = tonumber(r[5]) or 0 } end
		end
	end
	return out
end

-- A card is also a core entry (CoreEntries.lua, Account-wide display): faction "A", "H", or nil, classMask, and era.
-- Calls done(catalog) with every card and what is in its slots, asked fresh.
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
				if complete(c) then done = done + 1 end
			end
		end
		return done, total
	end
	local view = J.ViewFor(KEY)
	local done, total = count(view)
	J.ReportProgress(KEY, view, done, total, "Sets, weapons, and heirlooms with every piece in its slot, in every group.")
end

J.ProvideProgress(KEY, function (fresh)
	if catalog and not fresh then report() return end
	J.LoadGearCatalog(function (result) if result then report() end end)
end)

local function loadCard(id, done)
	J.Request("GEARC", { tostring(id) }, function (result)
		if not result then done(nil) return end
		local out = { variants = {}, chain = {}, kept = {} }
		for _, r in ipairs(result.rows) do
			if r[1] == "V" then
				out.variants[(tonumber(r[2]) or 0) + 1] = { itemLevel = tonumber(r[3]) or 0, quality = tonumber(r[4]) or 0, label = text(r[5]), slots = {} }
			elseif r[1] == "P" then
				local v = out.variants[(tonumber(r[2]) or 0) + 1]
				if v then
					local tokens = {}
					for id in tostring(r[9] or "-"):gmatch("%d+") do table.insert(tokens, tonumber(id)) end
					local p = { slot = tonumber(r[3]) or 0, item = tonumber(r[4]) or 0, have = tonumber(r[5]) == 1, era = tonumber(r[6]) or 0,
						bits = tonumber(r[7]) or 0, classMask = tonumber(r[8]) or 0, tokens = tokens, who = tonumber(r[10]) or 0, place = J.NonEmpty(text(r[11])), ends = tonumber(r[12]) }
					local last = v.slots[#v.slots]
					if not last or last.slot ~= p.slot then
						last = { slot = p.slot, pieces = {} }
						table.insert(v.slots, last)
					end
					table.insert(last.pieces, p)
				end
			elseif r[1] == "K" then
				out.kept[tonumber(r[2]) or 0] = { by = J.NonEmpty(text(r[3])), at = tonumber(r[4]) or 0 }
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

-- The piece a slot stands for, and its state: "in" its slot, "have" (this character has one: piece.place), "had" (someone of the account had one), or nil. The one in the slot, else one that can go in, else one with a source; of each kind one that fits the class first.
local function slotPiece(slot)
	local mask = playerClassMask()
	local best, bestRank
	for i, p in ipairs(slot.pieces) do
		local rank = (p.have and 1000 or p.place and 500 or 0) + ((p.classMask == 0 or band(p.classMask, mask) ~= 0) and 100 or 0) + (p.bits ~= 0 and 50 or 0) - i / 100
		if not best or rank > bestRank then best, bestRank = p, rank end
	end
	if best.have then return best, "in" end
	if best.place then return best, "have" end
	for _, p in ipairs(slot.pieces) do if p.who > 0 then return best, "had" end end
	return best, nil
end

local function filled(v)
	local n = 0
	for _, slot in ipairs(v.slots) do if select(2, slotPiece(slot)) == "in" then n = n + 1 end end
	return n
end

local function errorText(message) UIErrorsFrame:AddMessage(message, 1, 0.1, 0.1) end

local armory -- the page (CorePage.lua), once it is built

-- Sends a command that moves items, then asks for everything again.
local function act(command, fields, done)
	J.Request(command, fields, function (result, err)
		local message = result and J.NonEmpty(text(result.meta[3]))
		if result and result.meta[2] == "ok" then
			PlaySound("igBackPackCoinSelect")
			if done then done(message) end
		else
			errorText(message or ("That didn't work" .. (err and (" (" .. err .. ")") or "") .. "."))
		end
		armory.Refresh()
	end)
end

-- Puts the item on the cursor in its slot, wherever on the page it was dropped; false without one.
local function putCursor()
	local item = J.CursorItem()
	if not item then return false end
	J.CursorPlace(item, function (from) act("GEARP", { tostring(item), from[1], tostring(from[2]), tostring(from[3]) }) end)
	return true
end

StaticPopupDialogs["JOURNAL_ARMORY_ALL"] = {
	text = "Put these in their slots?\n\n%s\n\nThey leave your bags and bank until you take them out again.",
	button1 = YES or "Yes",
	button2 = NO or "No",
	OnAccept = function (_, data)
		if data then act("GEARA", { tostring(data.card), tostring(data.variant - 1) }) end
	end,
	timeout = 0,
	whileDead = 1,
	hideOnEscape = 1,
}

local function putAll(c, v, index)
	local names = {}
	for _, slot in ipairs(v.slots) do
		local p, state = slotPiece(slot)
		if state == "have" and p.place ~= "E" then table.insert(names, coloredItem(p.item)) end
	end
	if #names == 0 then errorText("You have nothing for the empty slots in your bags or bank.") return end
	StaticPopup_Show("JOURNAL_ARMORY_ALL", table.concat(names, "\n"), nil, { card = c.id, variant = index })
end

local STATE_TEXT = { ["in"] = "In its slot", had = "Had before", B = "In your bags", K = "In your bank", E = "You wear it" }
local function stateText(p, state) return STATE_TEXT[state] or STATE_TEXT[p.place or ""] or "Not found yet" end

-- A slot for a piece: a click puts it in or takes it out, a right-click shows where it comes from, and an item can be dropped on it.
local function makeSlot(parent, page)
	local b = J.CreateItemSlot(parent, SLOT)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b.name = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	b.name:SetHeight(12)
	b.state = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	b.lock = J.CreateLock(b, 12)
	b.lock:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 2, -2)
	b:SetScript("OnReceiveDrag", putCursor)
	b:SetScript("OnClick", function (self, button)
		local p = self.piece
		if not p or putCursor() or J.HandleItemClick(p.item) then return end
		if button == "RightButton" or not self.full then
			page.item = p.item
			page.DrawDetail()
		end
		if button == "RightButton" then return end
		if self.full then act("GEART", { tostring(p.item) }) elseif p.place then act("GEARP", { tostring(p.item) }) end
	end)
	J.SetTooltip(b, function (tip, self)
		local p, kept = self.piece, self.kept
		if not p then return end
		tip:SetHyperlink("item:" .. p.item)
		if self.full then
			tip:AddLine("Put in" .. (kept and kept.by and (" by " .. kept.by) or "") .. (kept and kept.at > 0 and (" on " .. J.FormatDate(kept.at)) or ""), 0.4, 1, 0.4)
			tip:AddLine("Click to take it out.", 0.6, 0.8, 1)
		elseif p.place then
			tip:AddLine(stateText(p) .. ". Click to put it in its slot.", 1, 0.82, 0, true)
		else
			tip:AddLine(self.state:GetText() or "", 0.7, 0.7, 0.7)
		end
		if self.others > 0 then tip:AddLine("One of " .. (self.others + 1) .. " makes of this piece. Any of them fills the slot.", 0.7, 0.7, 0.7, true) end
		leaveLine(function (t, r, g, bl) tip:AddLine(t, r, g, bl, true) end, self.piece)
		tip:AddLine("Right-click for where it comes from.", 0.6, 0.8, 1)
	end)
	-- side: which side of the slot its words are on.
	function b:Present(slot, x, side, width)
		local p, state = slotPiece(slot)
		self.piece, self.full, self.kept, self.others = p, state == "in", x.kept[p.item], #slot.pieces - 1
		self:Set(J.ItemIcon(p.item), state, J.QualityColor(select(2, itemName(p.item)) or 4))
		local from, to, gap = side == "left" and "TOPRIGHT" or "TOPLEFT", side == "left" and "TOPLEFT" or "TOPRIGHT", side == "left" and -6 or 6
		self.name:ClearAllPoints()
		self.name:SetPoint(from, self, to, gap, -5)
		self.name:SetWidth(width)
		self.name:SetJustifyH(side == "left" and "RIGHT" or "LEFT")
		self.name:SetText(width > 120 and coloredItem(p.item) or SLOT_NAMES[slot.slot] or "")
		self.state:ClearAllPoints()
		self.state:SetPoint(from, self.name, side == "left" and "BOTTOMRIGHT" or "BOTTOMLEFT", 0, -2)
		self.state:SetWidth(width)
		self.state:SetJustifyH(side == "left" and "RIGHT" or "LEFT")
		self.state:SetText(p.bits == 0 and #p.tokens == 0 and state == nil and "No source here" or stateText(p, state))
		if state == "in" then self.state:SetTextColor(0.4, 1, 0.4) elseif state == "have" then self.state:SetTextColor(1, 0.82, 0) else self.state:SetTextColor(0.6, 0.6, 0.6) end
		local leaving = state ~= "in" and state ~= "have" and J.LeaveState(p.ends)
		if leaving then self.state:SetText(leaving == "gone" and "|cffff5555Gone since stage " .. p.ends .. "|r" or "|cffc299ffBefore stage " .. p.ends .. "|r") end
		setShown(self.lock, J.StageLocked(p.era))
	end
	return b
end

-----------------------------------------
-- the page

-- What was open is kept in JournalCharDB.tofuGear, before 2026-12-27 as a group and a tier for each.
local function saved()
	local db = JournalCharDB.tofuGear or {}
	JournalCharDB.tofuGear = db
	db.at = db.at or {}
	if db.tiers then
		local group = db.group or "R"
		db.at.source = db.all and "all" or db.tiers[group] and group .. ":" .. db.tiers[group] or group
	end
	db.tiers, db.group, db.all, db.classes, db.faction, db.show = nil, nil, nil, nil, nil, nil
	return db
end

local function newestAt(c)
	local n = newestOf(c)
	return n and n.at or 0
end

local function sortCards(list)
	local sort = J.CollectionSort(KEY)
	J.SortByDate(list, sort, function (c) return sort == nil or countIn(c) > 0 end, newestAt, function (a, b)
		if a.group ~= b.group then return GROUP_OF[a.group].order < GROUP_OF[b.group].order end
		if a.sort ~= b.sort then return a.sort < b.sort end
		if a.name ~= b.name then return a.name < b.name end
		return a.id < b.id
	end)
end

local function drawRow(b, c, page)
	local full, have, slots = complete(c), countIn(c)
	local bits = {}
	if J.LeaveTag(c.ends, full) then table.insert(bits, J.LeaveTag(c.ends, full)) end
	if page.org.Row() == "all" or page.search:Text() ~= "" then table.insert(bits, c.tier) end
	for _, k in ipairs(KINDS) do if k.one and c.kinds and band(c.kinds, k.bit) ~= 0 then table.insert(bits, k.one) end end
	if c.variants > 1 then table.insert(bits, c.variants .. " versions") end
	b.slot:Set(J.ItemIcon(c.item), full and "in" or nil, J.QualityColor(c.quality))
	b:Fill({ done = full, bright = not full and have > 0 and 0.8 or nil, name = c.name, color = full and { 0.4, 1, 0.4 } or nil, figure = have .. "/" .. slots, locked = J.StageLocked(c.era), desc = table.concat(bits, "  "), marks = c })
end

-- A row of the list: the piece's icon in place of the check mark.
local function makeRow(b)
	b.check:Hide()
	b.slot = J.CreateItemSlot(b, 26)
	b.slot:SetPoint("LEFT", b, "LEFT", 3, 0)
	b.slot:EnableMouse(false)
	b.name:SetPoint("TOPLEFT", b, "TOPLEFT", 38, -3)
	b:SetScript("OnReceiveDrag", putCursor)
end

-- The buttons and rows of a detail panel.
local function buildDetail(d, page)
	d.variantButtons = d.Pool(function ()
		local b = J.CreateButton(d.content, "", 90, 20)
		b:SetScript("OnClick", function (self)
			page.variant, page.item = self.index, nil
			page.DrawDetail()
		end)
		return b
	end)
	d.slots = d.Pool(function () return makeSlot(d.content, page) end)
	d.pieceRows = d.Pool(function ()
		local b = CreateFrame("Button", nil, d.content)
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
		b.lock = J.CreateLock(b, 12)
		b.lock:SetPoint("RIGHT", b, "RIGHT", -2, 0)
		b.selectedBg = J.CreateSelected(b)
		J.CreateHighlight(b)
		b:SetScript("OnClick", function (self)
			if not self.item then return end
			if J.HandleItemClick(self.item) then return end
			page.item = self.item
			page.DrawDetail()
		end)
		b:SetScript("OnEnter", function (self) if self.item then J.ShowItemTooltip(self, self.item) end end)
		b:SetScript("OnLeave", function () GameTooltip:Hide() end)
		return b
	end)
	d.sourceRows = d.Pool(function ()
		local b = CreateFrame("Button", nil, d.content)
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
		J.CreateHighlight(b, 0.4)
		b:SetScript("OnClick", function (self)
			local s, item = self.source, self.sourceItem
			if not s then return end
			if s.kind == "I" then
				if J.HandleItemClick(s.item) then return end
				page.item = s.item
				page.DrawDetail()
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
	d.questButtons = d.Pool(function ()
		local b = J.CreateButton(d.content, "Quest", 50, 18)
		b:SetScript("OnClick", function (self) if self.quest and Journal.OpenQuest then Journal.OpenQuest(self.quest) end end)
		return b
	end)
end

local function drawVersions(d, x, page)
	if #x.variants < 2 then return end
	d.Gap(2)
	local left = 0
	for i, vv in ipairs(x.variants) do
		local b = d.variantButtons:Get()
		b.index = i
		b:SetText((i == page.variant and "|cffffffff" or "|cffb0b0b0") .. (vv.label ~= "" and vv.label or ("Item level " .. vv.itemLevel)) .. "  " .. J.Count(filled(vv), #vv.slots) .. "|r")
		b:SetWidth(math.max(70, b:GetFontString():GetStringWidth() + 20))
		if left + b:GetWidth() > d.width and left > 0 then left = 0 d.Gap(24) end
		d.Put(b, left)
		left = left + b:GetWidth() + 4
	end
	d.Gap(28)
end

local function drawWhy(d, c, x)
	local why = J.NonEmpty(x.why) or GROUP_OF[c.group].why
	d.Heading("Why it's collected")
	d.Line(why, 1, 1, 1)
	d.Gap(4)
end

local function infoText(c)
	local info = { c.tier }
	for _, r in ipairs(J.Restrictions(c)) do if r.text ~= info[#info] then table.insert(info, r.text) end end
	return table.concat(info, "   ")
end

-- A legendary's quest chain, and where a piece comes from.
local function drawOrigin(d, c, x, page)
	local v, width = x.variants[page.variant], d.width
	-- a legendary's quest chain
	if #x.chain > 0 then
		d.Gap(6)
		d.Heading("Quest chain")
		for i, step in ipairs(x.chain) do
			local qb = d.questButtons:Get()
			qb.quest = step.quest
			d.Put(qb, 0)
			setShown(qb, Journal.OpenQuest ~= nil)
			d.Line(string.format("%d. %s%s", i, step.title, step.level > 0 and (" |cff808080(level " .. step.level .. ")|r") or ""), 0.95, 0.95, 0.95, nil, 56)
			for _, it in ipairs(step.items) do
				local b = d.pieceRows:Get()
				b.item = it.item
				d.Put(b, 56)
				b:SetWidth(width - 56)
				b.check:SetTexture(nil)
				b.icon:SetTexture(J.ItemIcon(it.item))
				b.label:SetText((it.count > 1 and (it.count .. " x ") or "") .. coloredItem(it.item))
				b.lock:Hide()
				setShown(b.selectedBg, page.item == it.item)
				d.Gap(PIECE_ROW)
			end
		end
	end

	-- where a piece comes from: the one picked, else the first still to find
	local item = page.item
	for _, slot in ipairs(not item and v and v.slots or {}) do
		local p, state = slotPiece(slot)
		if not item and state ~= "in" then item = p.item end
	end
	if not item and v and v.slots[1] then item = slotPiece(v.slots[1]).item end
	if item then
		d.Gap(8)
		d.Heading("Where " .. coloredItem(item) .. " comes from")
		local piece
		if v then
			for _, slot in ipairs(v.slots) do for _, p in ipairs(slot.pieces) do if p.item == item then piece = p end end end
		end
		local list = sources[item]
		if not list then
			d.Note("Loading...")
			loadSources(item, function () if page.picked == c then page.DrawDetail() end end)
		elseif #list == 0 and piece and #piece.tokens > 0 then
			d.Line("Made by using these (click for where one comes from):", 0.85, 0.85, 0.85)
		elseif #list == 0 then
			d.Note("Nothing on this realm gives it.")
		else
			for _, s in ipairs(list) do
				local title, sub, icon = J.DescribeSource(s)
				local b = d.sourceRows:Get()
				b.source, b.sourceItem = s, item
				b.icon:SetTexture(icon)
				b.title:SetText(title)
				b.detail:SetText(sub or "")
				d.Put(b, 0)
				b:SetWidth(width)
				local h = (b.title:GetStringHeight() or 12) + ((sub and sub ~= "") and (b.detail:GetStringHeight() + 2) or 0) + 4
				b:SetHeight(h)
				d.Gap(h + 2)
			end
		end
		if piece and #piece.tokens > 0 then
			d.Gap(4)
			if not (list and #list == 0) then d.Line("Bought or turned in with (click for where it drops):", 0.85, 0.85, 0.85) end
			for _, token in ipairs(piece.tokens) do
				local b = d.pieceRows:Get()
				b.item = token
				d.Put(b, 0)
				b:SetWidth(width)
				b.check:SetTexture(nil)
				b.icon:SetTexture(J.ItemIcon(token))
				b.label:SetText(coloredItem(token))
				b.lock:Hide()
				setShown(b.selectedBg, false)
				d.Gap(PIECE_ROW)
			end
		end
	end
end

-- The rack's panel: a weapon or an heirloom, over the character's own gear. x: what GEARC answered about the card, nil until it is here.
local function drawDetail(d, c, x, page)
	d.Line(c.name, 1, 0.82, 0, "GameFontNormalLarge")
	d.Line(infoText(c), 0.75, 0.75, 0.75)
	if J.StageLocked(c.era) then d.Line(J.LockLine(c.era), unpack(J.LOCK_LINE_COLOR)) end
	leaveLine(d.Line, c)
	if not x then d.model.Wear(c.id, { c.item }, true) d.Note("Loading...") return end
	local v = x.variants[page.variant]
	if not v then return end
	local worn = {}
	for _, slot in ipairs(v.slots) do table.insert(worn, slotPiece(slot).item) end
	d.model.Wear(c.id, worn, true)
	drawVersions(d, x, page)
	for _, slot in ipairs(v.slots) do
		local b = d.slots:Get()
		d.Put(b, 2, SLOT + 6)
		b:Present(slot, x, "right", d.width - SLOT - 12)
	end
	d.Line((v.itemLevel > 0 and ("Item level " .. v.itemLevel) or "") .. (#x.variants == 1 and J.NonEmpty(v.label) and ("   " .. v.label) or ""), 0.7, 0.7, 0.7)
	drawWhy(d, c, x)
	drawOrigin(d, c, x, page)
end

-----------------------------------------
-- the hall and the stand

local function isSet(c) return c ~= nil and GROUP_OF[c.group].sets == true end

local function makeStand(row, i, page)
	local b = CreateFrame("Button", nil, row)
	b:SetHeight(STAND_ROW - 6)
	b.bg = b:CreateTexture(nil, "BACKGROUND")
	b.bg:SetAllPoints(b)
	b.bg:SetTexture(0, 0, 0, 0.25)
	J.CreateHighlight(b, 0.5)
	b.model = J.CreateStand(b, "stand")
	b.model:SetPoint("TOPLEFT", b, "TOPLEFT", 3, -3)
	b.model:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -3, 44)
	b.name = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	b.name:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 5, 29)
	b.name:SetPoint("RIGHT", b, "RIGHT", -5, 0)
	b.name:SetHeight(12)
	b.pips = {}
	for n = 1, 9 do
		local pip = b:CreateTexture(nil, "ARTWORK")
		pip:SetSize(9, 7)
		pip:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 6 + (n - 1) * 11, 20)
		b.pips[n] = pip
	end
	b.marks = J.CreateMarks(b, 14)
	b.marks:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 5, 3)
	b.figure = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	b.figure:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -5, 5)
	b.lock = J.CreateLock(b, 12)
	b.lock:SetPoint("RIGHT", b.figure, "LEFT", -3, 0)
	b:SetScript("OnReceiveDrag", putCursor)
	b:SetScript("OnClick", function (self) if not putCursor() then page.Select(self.entry) end end)
	J.SetTooltip(b, function (tip, self)
		local c = self.entry
		tip:SetText(c.name, 1, 0.82, 0)
		tip:AddLine(infoText(c), 0.8, 0.8, 0.8, true)
		tip:AddLine(J.Count(c.have, c.slots) .. " in their slots" .. (c.variants > 1 and (", " .. c.variants .. " versions") or ""), 1, 1, 1)
		if J.StageLocked(c.era) then tip:AddLine(J.LockLine(c.era), unpack(J.LOCK_LINE_COLOR)) end
		leaveLine(function (t, r, g, bl) tip:AddLine(t, r, g, bl, true) end, c)
		tip:AddLine("Click to open it.", 0.6, 0.8, 1)
	end)
	function b:Fill(c)
		self.entry = c
		self.model.Wear(c.id, c.wears)
		local full = complete(c)
		self.name:SetText(c.name)
		if full then self.name:SetTextColor(0.4, 1, 0.4) else self.name:SetTextColor(1, 0.82, 0) end
		for n, pip in ipairs(self.pips) do
			setShown(pip, n <= c.slots)
			if n <= c.have then pip:SetTexture(0.64, 0.21, 0.93, 1) else pip:SetTexture(0.35, 0.3, 0.22, 1) end
		end
		self.marks:SetEntry(c)
		local leaving = J.LeaveState(c.ends, full)
		self.figure:SetText((leaving and (leaving == "gone" and "|cffff5555Gone|r  " or leaving == "leaves" and "|cffc299ffProgression|r  " or "|cff808080Progression|r  ") or "") .. J.Count(c.have, c.slots))
		setShown(self.lock, J.StageLocked(c.era))
	end
	return b
end

local function buildScene(frame, page)
	-- the hall: a tier's sets, and beside the list's head what they are
	local hall = CreateFrame("Frame", nil, frame)
	hall:SetAllPoints(frame)
	local about = CreateFrame("Frame", nil, hall)
	about:SetPoint("BOTTOMLEFT", hall, "TOPLEFT", LIST_WIDTH + 14, 4)
	about:SetPoint("BOTTOMRIGHT", hall, "TOPRIGHT", -8, 4)
	about:SetHeight(82)
	hall.title = about:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	hall.title:SetPoint("TOPLEFT", about, "TOPLEFT", 0, 0)
	hall.title:SetPoint("RIGHT", about, "RIGHT", 0, 0)
	hall.title:SetJustifyH("LEFT")
	hall.why = about:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	hall.why:SetPoint("TOPLEFT", hall.title, "BOTTOMLEFT", 0, -6)
	hall.why:SetPoint("RIGHT", about, "RIGHT", 0, 0)
	hall.why:SetJustifyH("LEFT")
	local pane = J.CreateInset(hall)
	pane:SetAllPoints(hall)
	local list
	function hall.Draw()
		if (pane:GetHeight() or 0) < STAND_ROW / 2 then return end -- not laid out yet: it draws when it is
		local entries = page.entries
		local count, offset = list.Begin()
		local wide = math.max(300, list.scroll:GetWidth() or 0) / STANDS
		for i = 1, count do
			local row = list.rows[i]
			local first = (offset + i - 1) * STANDS
			setShown(row, entries[first + 1] ~= nil)
			for n = 1, STANDS do
				local c = entries[first + n]
				local b = row.stands[n]
				if c and not b then
					b = makeStand(row, n, page)
					row.stands[n] = b
				end
				if b then
					-- Placed at every draw: the first one can come before the pane has its width.
					b:SetPoint("TOPLEFT", row, "TOPLEFT", (n - 1) * wide, 0)
					b:SetWidth(wide - 4)
					setShown(b, c ~= nil)
					if c then b:Fill(c) end
				end
			end
		end
		list.Update(math.ceil(#entries / STANDS), #entries == 0 and "Nothing here matches the filter." or nil)
	end
	list = J.CreateList(pane, STAND_ROW, function (row) row.stands = {} end, hall.Draw, { frame = "Frame" })
	hall.list = list
	pane:SetScript("OnSizeChanged", function () if hall:IsVisible() and page.entries then hall.Draw() end end)

	-- the stand: the character between its slots, and what there is to know beside it
	local stand = CreateFrame("Frame", nil, frame)
	stand:SetAllPoints(frame)
	local doll = J.CreateInset(stand)
	doll:SetPoint("TOPLEFT", stand, "TOPLEFT", 0, 0)
	doll:SetPoint("BOTTOMLEFT", stand, "BOTTOMLEFT", 0, 0)
	doll:SetWidth(DOLL_WIDTH)
	local back = J.CreateButton(doll, "All stands", 90, 22)
	back:SetPoint("TOPLEFT", doll, "TOPLEFT", 8, -8)
	back:SetScript("OnClick", function () page.Close() end)
	stand.name = doll:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	stand.name:SetPoint("TOPLEFT", back, "TOPRIGHT", 10, 1)
	stand.name:SetPoint("RIGHT", doll, "RIGHT", -10, 0)
	stand.name:SetHeight(16)
	stand.name:SetJustifyH("LEFT")
	stand.line = doll:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	stand.line:SetPoint("TOPLEFT", stand.name, "BOTTOMLEFT", 0, -3)
	stand.line:SetPoint("RIGHT", doll, "RIGHT", -10, 0)
	stand.line:SetJustifyH("LEFT")
	local side = SLOT + 84
	stand.model = J.CreateStand(doll, "panel")
	stand.model:SetPoint("TOPLEFT", doll, "TOPLEFT", side, -48)
	stand.model:SetPoint("BOTTOMRIGHT", doll, "BOTTOMRIGHT", -side, 40)
	stand.slots = {}
	stand.all = J.CreateButton(doll, "Put in what I carry", 150, 22)
	stand.all:SetPoint("BOTTOMLEFT", doll, "BOTTOMLEFT", 8, 10)
	stand.all:SetScript("OnClick", function ()
		local x = page.extra
		if x and x.variants[page.variant] then putAll(page.picked, x.variants[page.variant], page.variant) end
	end)
	J.SetTooltip(stand.all, "Puts in every piece of this version that is in your bags or your bank. You see the list first. What you wear stays on.")
	stand.whole = J.CreateButton(doll, "Show the full set", 150, 22)
	stand.whole:SetPoint("BOTTOMRIGHT", doll, "BOTTOMRIGHT", -8, 10)
	stand.whole:SetScript("OnClick", function ()
		stand.preview = not stand.preview
		page.DrawDetail()
	end)
	J.SetTooltip(stand.whole, "How the character looks in every piece, or only in those in their slots.")
	local info = J.CreateDetailPanel(stand, { left = doll })
	buildDetail(info, page)
	stand.info = info
	function stand.Draw()
		local c, x = page.picked, page.extra
		if stand.shown ~= c.id then
			stand.shown, stand.preview = c.id, false
			info.area:ScrollToTop()
		end
		back:SetText(isSet((page.all or {})[1]) and page.search:Text() == "" and page.org.Row() ~= "all" and "All stands" or "Back")
		stand.name:SetText(c.name)
		local v = x and x.variants[page.variant]
		stand.line:SetText(infoText(c) .. (v and ("   |cffffffff" .. J.Count(filled(v), #v.slots) .. " in their slots|r") or ""))
		stand.whole:SetText(stand.preview and "Show what is in" or "Show the full set")
		local worn, half = {}, v and math.ceil(#v.slots / 2) or 0
		for i, slot in ipairs(v and v.slots or {}) do
			local b = stand.slots[i]
			if not b then
				b = makeSlot(doll, page)
				stand.slots[i] = b
			end
			b:Show()
			b:ClearAllPoints()
			local right = i > half
			b:SetPoint(right and "TOPRIGHT" or "TOPLEFT", doll, right and "TOPRIGHT" or "TOPLEFT", right and -10 or 10, -64 - ((right and i - half or i) - 1) * 66)
			b:Present(slot, x, right and "left" or "right", 72)
			local p, state = slotPiece(slot)
			-- A neck, a ring, and a trinket have no look.
			if (state == "in" or stand.preview) and slot.slot ~= 2 and slot.slot ~= 11 and slot.slot ~= 12 then table.insert(worn, p.item) end
		end
		for i = (v and #v.slots or 0) + 1, #stand.slots do stand.slots[i]:Hide() end
		stand.model.Wear(c.id, x and worn or c.wears)
		info.Begin()
		if J.StageLocked(c.era) then info.Line(J.LockLine(c.era), unpack(J.LOCK_LINE_COLOR)) end
		leaveLine(info.Line, c)
		if v then
			drawVersions(info, x, page)
			if v.itemLevel > 0 then info.Line("Item level " .. v.itemLevel .. (#x.variants == 1 and J.NonEmpty(v.label) and ("   " .. v.label) or ""), 0.7, 0.7, 0.7) end
			drawWhy(info, c, x)
			drawOrigin(info, c, x, page)
		elseif not x then
			info.Note("Loading...")
		end
		info.End()
	end
	frame.hall, frame.stand = hall, stand
end

local function sceneMode(page)
	if page.picked then return isSet(page.picked) and "full" or nil end
	if page.search:Text() ~= "" or page.org.Row() == "all" then return nil end
	return isSet((page.all or {})[1]) and "under" or nil
end

local function drawScene(mode, page)
	local hall, stand = page.scene.hall, page.scene.stand
	setShown(hall, mode == "under")
	setShown(stand, mode == "full")
	if mode == "full" then stand.Draw() return end
	local c = page.all[1]
	if hall.row ~= page.org.Row() then
		hall.row = page.org.Row()
		hall.list.Top()
	end
	hall.title:SetText(GROUP_OF[c.group].name .. ": " .. c.tier)
	hall.why:SetText(GROUP_OF[c.group].why)
	hall.Draw()
end

-- A card was picked, or its pieces came: starts on the fullest version, of equal ones the one this character has most for.
local function startDetail(x, page)
	page.variant, page.item = 1, nil
	local most = -1
	for i, v in ipairs(x and x.variants or {}) do
		local n = filled(v) * 100
		for _, slot in ipairs(v.slots) do if select(2, slotPiece(slot)) == "have" then n = n + 1 end end
		if n > most then page.variant, most = i, n end
	end
end

local function build(panel)
	armory = J.CreateCatalogPage(panel, {
		key = KEY, saved = saved, loading = "Loading the gear lists...", itemInfo = true,
		data = {
			peek = function () return catalog end,
			load = function (_, done) J.LoadGearCatalog(done) end,
			outdated = outdated,
			items = function (data) return data.cards end,
			report = report,
		},
		organize = {
			orders = {
				{ key = "source", name = "By source", tip = "The groups: sets, legendaries, bosses' weapons, and the rest.", path = function (c) return GROUP_OF[c.group] and groupNodes(c) or nil end },
				J.OrderBy(J.FACETS.rarity, groupNodes),
				J.OrderBy(J.FACETS.expansion, groupNodes),
			},
			all = { name = "Everything", icon = "Interface\\Icons\\INV_Misc_Bag_08", tip = "Every card of every group." },
			keep = function (c) return J.InView(c, J.ViewFor(KEY)) end,
			count = function (c) return complete(c) and 1 or 0, 1 end,
		},
		search = { hint = "Search set name", least = 2, delay = 0, match = function (c, text) return c.name:lower():find(text, 1, true) ~= nil end },
		list = {
			width = LIST_WIDTH, make = makeRow, draw = drawRow, sort = sortCards,
			head = {
				key = KEY, label = "Complete", title = "Recent pieces", tip = "By the piece of a card that was put in its slot last.",
				newest = function (n)
					local list = {}
					for _, c in ipairs(catalog and catalog.cards or {}) do if J.InView(c, J.ViewFor(KEY)) then table.insert(list, c) end end
					return J.Newest(list, n, newestAt)
				end,
				icon = function (c) return J.ItemIcon(newestOf(c).item) end,
				click = function (c)
					J.RememberPlace(KEY)
					panel.Page.ShowEntry(c)
				end,
				tooltip = function (tip, c)
					local n = newestOf(c)
					tip:SetHyperlink("item:" .. n.item)
					tip:AddLine("Put in on " .. J.FormatDate(n.at) .. ", for " .. c.name .. ".", 1, 1, 1)
					tip:AddLine("Click to show it.", 0.6, 0.8, 1)
				end,
			},
		},
		detail = {
			model = 250, build = function (d, page) buildDetail(d, page) J.MakeStand(d.model) end, draw = drawDetail, start = startDetail,
			load = function (c, done) loadCard(c.id, function (x) done(x or { variants = {}, chain = {}, kept = {} }) end) end,
			intro = function (c) return GROUP_OF[c.group].name, GROUP_OF[c.group].why end,
		},
		scene = { build = buildScene, mode = sceneMode, draw = drawScene },
	})
end

-- What the character carries changed: the slots of the card on screen follow.
J.On("BAGS", function ()
	if not armory or not armory.picked or not armory.detail.frame:GetParent():IsVisible() then return end
	J.Debounce("tofu-gear-bags", 0.6, function () armory.Reload() end)
end)

J.On("CACHE_RESET", function () catalog, sources = nil, {} end)

local gearPanel = Journal.TofuTab(KEY, {
	enabled = true,
	icon = "Interface\\Icons\\INV_Chest_Plate16",
	build = build,
	onShow = function (panel) if panel.Page then panel.Page.Open() end end,
})

-- Opens the Armory tab on a group ("D", "R", "P", "L", "B", "F", "H") and, optionally, a tier label.
function Journal.OpenGear(group, tier)
	if not gearPanel then return false end
	J.RememberPlace(KEY)
	local id = (group or "R") .. (tier and ":" .. tier or "")
	local db = saved()
	db.organize, db.at.source = nil, id
	if gearPanel.Page then gearPanel.Page.OpenAt("source", id) end
	return Journal.OpenTab(KEY)
end

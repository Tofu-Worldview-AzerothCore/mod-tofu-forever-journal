-- Tofu Worldview fork: the Armory tab, named Gear until 2026-12-26 (its key, file names, and server prefix still are; batch dec18-journal, T4). Server prefix GEAR (src/JournalTofuGear.cpp).
--
-- Every dungeon set, raid tier set, crafted set, PvP set by season, legendary weapon, weapon of a raid's last boss, famous weapon, and heirloom, as cards, each with a slot for every piece it has. A slot holds the real item for the whole account, by the rules of the trophy slots, and a card is complete when each slot of one version is full (Chris, 2026-12-27). "Had before" is only said.
--
-- Two views on core's catalog page (CorePage.lua), chosen by what the sidebar's row lists. A tier of sets is one armor stand: a row of classes beside the list's head, and under it the character in what is in the slots of the class's set, between them. Weapons and heirlooms are shelves, as the item pages have them (J.CreateShelves in TofuCabinet.lua), with a panel; so are a search and Pinned, where a set opens its stand. The character wears nothing but the pieces (Chris, 2026-12-28).
--
-- For other tabs: Journal.OpenGear(group, tier) opens the tab on a group ("D", "R", "C", "P", "L", "B", "F", "H") and tier label; J.LoadGearCatalog(done) gives the catalog (the PvP tab's Gear section can list group "P" from it).

local J = Journal
local setShown = J.SetShown
local Unescape = J.Unescape
local band = bit.band

local SLOT = 37
local PIECE_ROW = 22
local PICKER = 84 -- the room beside the list's head

local GROUPS = {
	{ key = "R", name = "Raid Tiers", icon = "Interface\\Icons\\INV_Chest_Plate16", sets = true, why = "The armor each class earned in the raids of its time, one set for each step on the way to the Lich King." },
	{ key = "D", name = "Dungeon Sets", icon = "Interface\\Icons\\Achievement_Boss_EdwinVancleef", sets = true, why = "The sets that dungeons drop or that their tokens buy, worn on the way to the raids." },
	{ key = "C", name = "Crafted Sets", icon = "Interface\\Icons\\Trade_BlackSmithing", sets = true, why = "The sets that tailors, leatherworkers, and blacksmiths make, for anyone who can wear the armor." },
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
			c.pin = table.concat({ c.group, c.tier, c.name, c.faction or "-" }, "|") -- its ID can change with the server's lists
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

-- A slot for a piece: a click puts it in or takes it out, a click on a missing one or a right-click picks it (what Source is about), and an item can be dropped on it.
local function makeSlot(parent, page)
	local b = J.CreateItemSlot(parent, SLOT)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b.name = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	b.name:SetHeight(12)
	b.mark = b:CreateTexture(nil, "OVERLAY")
	b.mark:SetTexture("Interface\\Buttons\\CheckButtonHilight")
	b.mark:SetBlendMode("ADD")
	b.mark:SetAllPoints(b)
	b.state = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	b.lock = J.CreateLock(b, 12)
	b.lock:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 2, -2)
	b:SetScript("OnReceiveDrag", putCursor)
	b:SetScript("OnClick", function (self, button)
		local p = self.piece
		if not p or putCursor() or J.HandleItemClick(p.item) then return end
		if button == "RightButton" or not self.full then
			page.item, page.part = p.item, nil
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
		tip:AddLine("Right-click to pick it: Source says where it comes from.", 0.6, 0.8, 1)
	end)
	-- side: which side of the slot its words are on. named: a wide one says the slot too.
	function b:Present(slot, x, side, width, named)
		local p, state = slotPiece(slot)
		self.piece, self.full, self.kept, self.others = p, state == "in", x.kept[p.item], #slot.pieces - 1
		self:Set(J.ItemIcon(p.item), state, J.QualityColor(select(2, itemName(p.item)) or 4))
		local from, to, gap = side == "left" and "TOPRIGHT" or "TOPLEFT", side == "left" and "TOPLEFT" or "TOPRIGHT", side == "left" and -6 or 6
		self.name:ClearAllPoints()
		self.name:SetPoint(from, self, to, gap, -5)
		self.name:SetWidth(width)
		self.name:SetJustifyH(side == "left" and "RIGHT" or "LEFT")
		local wide = width > 120
		self.name:SetText(wide and coloredItem(p.item) or SLOT_NAMES[slot.slot] or "")
		self.state:ClearAllPoints()
		self.state:SetPoint(from, self.name, side == "left" and "BOTTOMRIGHT" or "BOTTOMLEFT", 0, -2)
		self.state:SetWidth(width)
		self.state:SetJustifyH(side == "left" and "RIGHT" or "LEFT")
		self.state:SetText(p.bits == 0 and #p.tokens == 0 and state == nil and "No source here" or stateText(p, state))
		if state == "in" then self.state:SetTextColor(0.4, 1, 0.4) elseif state == "have" then self.state:SetTextColor(1, 0.82, 0) else self.state:SetTextColor(0.6, 0.6, 0.6) end
		local leaving = state ~= "in" and state ~= "have" and J.LeaveState(p.ends)
		if leaving then self.state:SetText(leaving == "gone" and "|cffff5555Gone since stage " .. p.ends .. "|r" or "|cffc299ffBefore stage " .. p.ends .. "|r") end
		if named and wide and SLOT_NAMES[slot.slot] then self.state:SetText(SLOT_NAMES[slot.slot] .. ": " .. self.state:GetText()) end
		setShown(self.lock, J.StageLocked(p.era))
		setShown(self.mark, page.item == p.item)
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
		db.at.source = db.tiers[group] and group .. ":" .. db.tiers[group] or group
	end
	db.tiers, db.group, db.all, db.classes, db.faction, db.show = nil, nil, nil, nil, nil, nil
	return db
end

local function isSet(c) return c ~= nil and GROUP_OF[c.group].sets == true end

local function newestAt(c)
	local n = newestOf(c)
	return n and n.at or 0
end

local function sortCards(list)
	local sort = J.CollectionSort(KEY)
	J.SortByDate(list, sort, function (c) return not J.CollectionDated(KEY) or countIn(c) > 0 end, newestAt, function (a, b)
		if a.group ~= b.group then return GROUP_OF[a.group].order < GROUP_OF[b.group].order end
		if a.sort ~= b.sort then return a.sort < b.sort end
		if a.name ~= b.name then return a.name < b.name end
		return a.id < b.id
	end)
end

-- The piece Source is about: the one picked, else the first still to find, of those the character can put in first.
local function pickPiece(v, page)
	local first, missing, ready
	for _, slot in ipairs(v and v.slots or {}) do
		for _, p in ipairs(slot.pieces) do if p.item == page.item then return p end end
		local p, state = slotPiece(slot)
		first = first or p
		if state == "have" then ready = ready or p elseif state ~= "in" then missing = missing or p end
	end
	local p = ready or missing or first
	page.item = p and p.item
	return p
end

local asked = {} -- [item] = what the Source button is given, one table for each
local function sourceOf(item, piece)
	local e = asked[item]
	if not e then
		e = { id = item }
		asked[item] = e
	end
	e.title = "Where " .. coloredItem(item) .. " comes from"
	e.none = piece and #piece.tokens > 0 and "Made or bought with the items beside this button." or nil
	return e
end

-- The foot of the stand and of the panel: Source, Pin, and what the piece is bought or made with, each a click away from its own sources.
local function buildFoot(host, page)
	local foot = CreateFrame("Frame", nil, host)
	foot:SetHeight(24)
	foot.source = J.CreateSourceButton(foot, "item")
	foot.source:SetSize(70, 24)
	foot.source:SetPoint("LEFT", foot, "LEFT", 0, 0)
	foot.pin = J.CreatePinButton(foot, KEY)
	foot.pin:SetPoint("LEFT", foot.source, "RIGHT", 4, 0)
	foot.tokens = {}
	for i = 1, 4 do
		local b = J.CreateItemSlot(foot, 24)
		b:SetPoint("LEFT", foot.pin, "RIGHT", 8 + (i - 1) * 28, 0)
		b:SetScript("OnClick", function (self)
			if J.HandleItemClick(self.item) then return end
			page.part = page.part ~= self.item and self.item or nil
			page.DrawDetail()
		end)
		J.SetTooltip(b, function (tip, self)
			tip:SetHyperlink("item:" .. self.item)
			tip:AddLine("Needed for " .. coloredItem(page.item) .. ".", 1, 1, 1, true)
			tip:AddLine(page.part == self.item and "Click for the sources of the piece again." or "Click it, and Source says where this comes from.", 0.6, 0.8, 1, true)
		end, "ANCHOR_TOP")
		foot.tokens[i] = b
	end
	function foot.Set(c, piece)
		local self = foot
		setShown(self.source, piece ~= nil)
		self.pin:SetEntry(c.pin)
		for i, b in ipairs(self.tokens) do
			local item = piece and piece.tokens[i]
			setShown(b, item ~= nil)
			b.item = item
			if item then b:Set(J.ItemIcon(item), page.part == item and "have" or "in") end
		end
		if piece then self.source:SetEntry(sourceOf(page.part or piece.item, not page.part and piece or nil)) end
	end
	return foot
end

-- The buttons of a card's versions, from the left of host at y; the height they took.
local function drawVersions(pool, host, x, page, y, width)
	local left, top = 0, y
	for i, v in ipairs(#x.variants > 1 and x.variants or {}) do
		local b = pool:Get()
		b.index = i
		b:SetText((i == page.variant and "|cffffffff" or "|cffb0b0b0") .. (v.label ~= "" and v.label or ("Item level " .. v.itemLevel)) .. "  " .. J.Count(filled(v), #v.slots) .. "|r")
		b:SetWidth(math.max(70, b:GetFontString():GetStringWidth() + 20))
		if left + b:GetWidth() > width and left > 0 then left, y = 0, y + 22 end
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", host, "TOPLEFT", left, -y)
		left = left + b:GetWidth() + 4
	end
	return #x.variants > 1 and y - top + 24 or 0
end

local function versionPool(host, page)
	return J.CreatePool(function ()
		local b = J.CreateButton(host, "", 90, 20)
		b:SetScript("OnClick", function (self)
			page.variant, page.item, page.part = self.index, nil, nil
			page.DrawDetail()
		end)
		return b
	end)
end

local function infoText(c)
	local info = { c.tier }
	for _, r in ipairs(J.Restrictions(c)) do if r.text ~= info[#info] then table.insert(info, r.text) end end
	return table.concat(info, "   ")
end

-- What the card's text says besides why it is collected: a stage that locks it, or one it leaves at.
local function notesOf(c)
	local out = {}
	if J.StageLocked(c.era) then table.insert(out, "|cffff5555" .. J.LockLine(c.era) .. "|r") end
	leaveLine(function (t) table.insert(out, "|cffc299ff" .. t .. "|r") end, c)
	return out
end

-----------------------------------------
-- the shelves: weapons and heirlooms, Pinned, and a search

local function makeCell(row, page)
	local b = J.CreateShelfCell(row)
	b:SetScript("OnReceiveDrag", putCursor)
	b:SetScript("OnClick", function (self)
		local c = self.entry
		if putCursor() or not isSet(c) and J.HandleItemClick(c.item) then return end
		if not isSet(c) then page.Select(c) return end
		J.RememberPlace(KEY)
		page.ShowEntry(c)
	end)
	J.SetTooltip(b, function (tip, self)
		local c = self.entry
		if isSet(c) then tip:SetText(c.name, 1, 0.82, 0) else tip:SetHyperlink("item:" .. c.item) end
		tip:AddLine(infoText(c), 0.8, 0.8, 0.8, true)
		for _, k in ipairs(KINDS) do if k.one and c.kinds and band(c.kinds, k.bit) ~= 0 then tip:AddLine(k.one, 0.8, 0.8, 0.8) end end
		tip:AddLine(J.Count(c.have, c.slots) .. " in their slots" .. (c.variants > 1 and (", " .. c.variants .. " versions") or ""), 1, 1, 1)
		for _, note in ipairs(notesOf(c)) do tip:AddLine(note, 1, 1, 1, true) end
		if isSet(c) then tip:AddLine("Click to open its stand.", 0.6, 0.8, 1) end
	end, "ANCHOR_RIGHT")
	function b:Fill(c)
		self.entry = c
		local full = complete(c)
		self:Look({ icon = J.ItemIcon(c.item), state = full and "in" or nil, started = not full and c.have > 0, name = c.name, quality = c.quality, bright = c.have > 0, locked = J.StageLocked(c.era) and not full, picked = page.picked == c })
		self:Pips(c.slots, function (i) return i <= c.have end)
	end
	return b
end

local function buildPanel(d, page)
	local host = CreateFrame("Frame", nil, d.frame)
	host:SetPoint("TOPLEFT", d.frame, "TOPLEFT", 12, -12)
	host:SetPoint("BOTTOMRIGHT", d.frame, "BOTTOMRIGHT", -12, 10)
	d.host, d.rules = host, J.CreateDividers(host)
	J.MakeStand(d.model)
	d.name = host:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	d.name:SetPoint("TOPLEFT", host, "TOPLEFT", 0, 0)
	d.name:SetPoint("RIGHT", host, "RIGHT", 0, 0)
	d.name:SetJustifyH("LEFT")
	d.sub = host:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	d.sub:SetPoint("TOPLEFT", d.name, "BOTTOMLEFT", 0, -3)
	d.sub:SetPoint("RIGHT", host, "RIGHT", 0, 0)
	d.sub:SetJustifyH("LEFT")
	d.slots = d.Pool(function () return makeSlot(host, page) end)
	d.versions = versionPool(host, page)
	d.foot = buildFoot(host, page)
	d.foot:SetPoint("BOTTOMLEFT", host, "BOTTOMLEFT", 0, 0)
	d.foot:SetPoint("RIGHT", host, "RIGHT", 0, 0)
	d.pieceRows = d.Pool(function ()
		local b = CreateFrame("Button", nil, d.content)
		b:SetHeight(PIECE_ROW)
		b.icon = b:CreateTexture(nil, "ARTWORK")
		b.icon:SetSize(18, 18)
		b.icon:SetPoint("LEFT", b, "LEFT", 0, 0)
		b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		b.label:SetPoint("LEFT", b.icon, "RIGHT", 6, 0)
		b.label:SetPoint("RIGHT", b, "RIGHT", 0, 0)
		b.label:SetJustifyH("LEFT")
		b.selectedBg = J.CreateSelected(b)
		J.CreateHighlight(b)
		b:SetScript("OnClick", function (self)
			if J.HandleItemClick(self.item) then return end
			page.part = page.part ~= self.item and self.item or nil
			page.DrawDetail()
		end)
		J.SetTooltip(b, function (tip, self)
			tip:SetHyperlink("item:" .. self.item)
			tip:AddLine("Click it, and Source says where this comes from.", 0.6, 0.8, 1, true)
		end)
		return b
	end)
	d.questButtons = d.Pool(function ()
		local b = J.CreateButton(d.content, "Quest", 50, 18)
		b:SetScript("OnClick", function (self) if self.quest and Journal.OpenQuest then Journal.OpenQuest(self.quest) end end)
		return b
	end)
end

-- A legendary's quest chain, with what each step asks for.
local function drawChain(d, x, page)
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
			b:SetWidth(d.width - 56)
			b.icon:SetTexture(J.ItemIcon(it.item))
			b.label:SetText((it.count > 1 and (it.count .. " x ") or "") .. coloredItem(it.item))
			setShown(b.selectedBg, page.part == it.item)
			d.Gap(PIECE_ROW)
		end
	end
end

-- x: what GEARC answered about the card, nil until it is here.
local function drawPanel(d, c, x, page)
	local host = d.host
	local width, height = host:GetWidth() or 0, host:GetHeight() or 0
	if width < 100 then width, height = 250, 480 end -- not laid out yet
	d.rules:Reset()
	d.versions:Reset()
	d.name:SetText(c.name)
	d.name:SetTextColor(J.QualityColor(c.quality))
	local v = x and x.variants[page.variant]
	local lines = { infoText(c) }
	if v and v.itemLevel > 0 then table.insert(lines, "Item level " .. v.itemLevel .. (#x.variants == 1 and J.NonEmpty(v.label) and ("   " .. v.label) or "")) end
	for _, note in ipairs(notesOf(c)) do table.insert(lines, note) end
	d.sub:SetText(table.concat(lines, "\n"))
	local y = (d.name:GetStringHeight() or 12) + (d.sub:GetStringHeight() or 12) + 12
	local piece = pickPiece(v, page)
	if v then y = y + drawVersions(d.versions, host, x, page, y, width) end
	local worn = {}
	for _, slot in ipairs(v and v.slots or {}) do
		local b = d.slots:Get()
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", host, "TOPLEFT", 0, -y)
		b:Present(slot, x, "right", width - SLOT - 8)
		y = y + SLOT + 6
		table.insert(worn, slotPiece(slot).item)
	end

	-- how it looks: all the room the rest leaves it
	y = d.rules:Put("Look", y, width)
	local foot, why = 32, x and #x.chain > 0 and 150 or 64
	local tall = math.max(110, height - y - foot - why - 24)
	d.model:ClearAllPoints()
	d.model:SetPoint("TOPLEFT", host, "TOPLEFT", 0, -y)
	d.model:SetPoint("RIGHT", host, "RIGHT", 0, 0)
	d.model:SetHeight(tall)
	-- By itself when the client has a model for that (WeaponModels.lua), else in the hand of the bare character.
	-- Of two weapons that belong together, the one picked.
	local alone = not v and c.item or #worn == 1 and worn[1] or not isSet(c) and piece and piece.item
	if not (alone and J.ShowWeapon(d.model, alone)) then
		d.model.shownWeapon = nil
		d.model.Wear(c.id, v and worn or { c.item })
	end
	y = d.rules:Put("Why it's collected", y + tall, width)
	d.area:ClearAllPoints()
	d.area:SetPoint("TOPLEFT", host, "TOPLEFT", 0, -y)
	d.area:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", -20, foot)
	d.width = width - 28 -- the area is placed only now
	if x then
		d.Line(J.NonEmpty(x.why) or GROUP_OF[c.group].why)
		if #x.chain > 0 then
			d.Gap(4)
			d.Heading("Quest chain")
			drawChain(d, x, page)
		end
	else
		d.Note("Loading...")
	end
	d.foot.Set(c, piece)
end

-----------------------------------------
-- the stand: a tier of sets, one at a time

local wanted -- the class looked at: this character's, until another one is picked

local function hasClass(c, id) return c.classMask == 0 or band(c.classMask, 2 ^ (id - 1)) ~= 0 end

-- The sets of a class among the cards listed; all of them for a tier whose sets are no class's.
local function setsOf(entries, id)
	local out = {}
	for _, c in ipairs(entries) do if not id or hasClass(c, id) then table.insert(out, c) end end
	return out
end

local CLASSES = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 11 }
-- The classes a tier has sets for, none when no set of it is a class's.
local function classesOf(entries)
	local out, any = {}, false
	for _, c in ipairs(entries) do any = any or c.classMask ~= 0 end
	for _, id in ipairs(any and CLASSES or {}) do if #setsOf(entries, id) > 0 then table.insert(out, id) end end
	return out
end

local function classShown(page)
	wanted = wanted or J.PlayerClass()
	local c, classes = page.picked, classesOf(page.entries)
	local first
	for _, id in ipairs(classes) do
		if not c or hasClass(c, id) then
			if id == wanted then return id, classes end
			first = first or id
		end
	end
	return first, classes
end

local function buildPicker(stand, page)
	local host = CreateFrame("Frame", nil, stand)
	host:SetPoint("BOTTOMLEFT", stand, "TOPLEFT", J.SHELF_WIDTH + 12, 4)
	host:SetPoint("BOTTOMRIGHT", stand, "TOPRIGHT", -4, 4)
	host:SetHeight(PICKER)
	local classes = J.CreatePool(function ()
		local b = CreateFrame("Button", nil, host)
		b:SetSize(30, 40)
		b.icon = b:CreateTexture(nil, "ARTWORK")
		b.icon:SetSize(26, 26)
		b.icon:SetPoint("TOP", b, "TOP", 0, -1)
		b.icon:SetTexture("Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes")
		b.count = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		b.count:SetPoint("TOP", b.icon, "BOTTOM", 0, -1)
		b.selectedBg = J.CreateSelected(b)
		J.CreateHighlight(b, 0.5)
		b:SetScript("OnClick", function (self)
			wanted = self.class
			page.Select(setsOf(page.entries, self.class)[1])
		end)
		J.SetTooltip(b, function (tip, self)
			tip:SetText(J.ClassName(self.class), 1, 1, 1)
			for _, c in ipairs(setsOf(page.entries, self.class)) do tip:AddDoubleLine(c.name, J.Count(c.have, c.slots), 1, 0.82, 0, 1, 1, 1) end
		end)
		return b
	end)
	local sets = J.CreatePool(function ()
		local b = J.CreateButton(host, "", 100, 18)
		b:SetScript("OnClick", function (self) page.Select(self.entry) end)
		J.SetTooltip(b, function (tip, self)
			tip:SetText(self.entry.name, 1, 0.82, 0)
			tip:AddLine(infoText(self.entry), 0.8, 0.8, 0.8, true)
		end)
		return b
	end)
	function host.Draw()
		classes:Reset()
		sets:Reset()
		local width = host:GetWidth() or 0
		if width < 100 then width = 340 end -- not laid out yet
		local id, list = classShown(page)
		local step = math.min(40, width / math.max(1, #list))
		for i, class in ipairs(list) do
			local b = classes:Get()
			b.class = class
			local have, slots, done = 0, 0, true
			for _, c in ipairs(setsOf(page.entries, class)) do have, slots, done = have + c.have, slots + c.slots, done and complete(c) end
			b:SetWidth(step - 2)
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", host, "TOPLEFT", (i - 1) * step, 0)
			local coords = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[J.CLASS_FILE[class]] or { 0, 1, 0, 1 }
			b.icon:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
			b.count:SetText((done and "|cff66ff66" or have > 0 and "|cffffffff" or "|cff9d9d9d") .. have .. "/" .. slots .. "|r")
			setShown(b.selectedBg, class == id)
		end
		-- Several sets of one class: its talents' ones, and the other faction's. Sets for no class have the whole picker, as there is no row of classes over them.
		local own = setsOf(page.entries, id)
		if #own < 2 then return end
		local across = math.min(#own, math.max(1, math.floor(width / 130)))
		local top = #list > 0 and 44 or 0
		local rows = math.floor((PICKER - top) / 20)
		if #own / across > rows then across = math.ceil(#own / rows) end
		local wide = math.min(180, width / across)
		for i, c in ipairs(own) do
			local b = sets:Get()
			b.entry = c
			b:SetWidth(wide - 4)
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", host, "TOPLEFT", (i - 1) % across * wide, -top - math.floor((i - 1) / across) * 20)
			b:SetText((c == page.picked and "|cffffffff" or complete(c) and "|cff66ff66" or "|cffb0b0b0") .. c.name .. "|r")
			local words = b:GetFontString()
			if words then
				words:SetWidth(wide - 12)
				words:SetHeight(12)
			end
		end
	end
	return host
end

local function buildStand(frame, page)
	local stand = CreateFrame("Frame", nil, frame)
	stand:SetAllPoints(frame)
	stand.picker = buildPicker(stand, page)
	local doll = J.CreateInset(stand)
	doll:SetAllPoints(stand)
	stand.name = doll:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	stand.name:SetPoint("TOPLEFT", doll, "TOPLEFT", 12, -10)
	stand.name:SetHeight(16)
	stand.name:SetJustifyH("LEFT")
	stand.line = doll:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	stand.line:SetPoint("TOPLEFT", stand.name, "BOTTOMLEFT", 0, -3)
	stand.line:SetPoint("RIGHT", doll, "RIGHT", -12, 0)
	stand.line:SetJustifyH("LEFT")
	-- The versions stand at the top right, in a frame as wide as they are.
	stand.tabs = CreateFrame("Frame", nil, doll)
	stand.tabs:SetHeight(20)
	stand.versions = versionPool(stand.tabs, page)
	stand.message = doll:CreateFontString(nil, "OVERLAY", "GameFontDisable")
	stand.message:SetPoint("CENTER", doll, "CENTER", 0, 0)
	stand.model = J.CreateStand(doll, "panel")
	stand.slots = {}
	stand.all = J.CreateButton(doll, "Put in what I carry", 140, 24)
	stand.all:SetPoint("BOTTOMLEFT", doll, "BOTTOMLEFT", 10, 10)
	stand.all:SetScript("OnClick", function ()
		local x = page.extra
		if x and x.variants[page.variant] then putAll(page.picked, x.variants[page.variant], page.variant) end
	end)
	J.SetTooltip(stand.all, "Puts in every piece of this version that is in your bags or your bank. You see the list first. What you wear stays on.")
	stand.whole = J.CreateButton(doll, "Show the full set", 130, 24)
	stand.whole:SetPoint("LEFT", stand.all, "RIGHT", 4, 0)
	stand.whole:SetScript("OnClick", function ()
		stand.preview = not stand.preview
		page.DrawDetail()
	end)
	J.SetTooltip(stand.whole, "How the character looks in every piece, or only in those in their slots.")
	stand.foot = buildFoot(doll, page)
	stand.foot:SetPoint("BOTTOMRIGHT", doll, "BOTTOMRIGHT", -10, 10)
	stand.foot:SetWidth(70 + 4 + 54 + 8 + 4 * 28)

	function stand.Draw()
		local c, x = page.picked, page.extra
		stand.picker.Draw()
		for _, f in ipairs({ stand.name, stand.line, stand.tabs, stand.model, stand.all, stand.whole, stand.foot }) do setShown(f, c ~= nil) end
		stand.message:SetText(c and "" or page.message or "")
		stand.versions:Reset()
		if not c then
			for _, b in ipairs(stand.slots) do b:Hide() end
			return
		end
		if stand.shown ~= c.id then stand.shown, stand.preview = c.id, false end
		local width, height = doll:GetWidth() or 0, doll:GetHeight() or 0
		if width < 100 then width, height = 900, 420 end -- not laid out yet
		local v = x and x.variants[page.variant]
		local piece = pickPiece(v, page)
		stand.name:SetText(c.name)
		if complete(c) then stand.name:SetTextColor(0.4, 1, 0.4) else stand.name:SetTextColor(1, 0.82, 0) end
		local lines = { infoText(c) .. (v and ("   |cffffffff" .. J.Count(filled(v), #v.slots) .. " in their slots|r" .. (v.itemLevel > 0 and "   Item level " .. v.itemLevel or "")) or "   Loading..."), J.NonEmpty(x and x.why) or GROUP_OF[c.group].why }
		for _, note in ipairs(notesOf(c)) do table.insert(lines, note) end
		stand.line:SetText(table.concat(lines, "\n"))
		if x then
			drawVersions(stand.versions, stand.tabs, x, page, 0, width)
			local wide = 0
			for i = 1, #x.variants > 1 and #x.variants or 0 do wide = wide + 4 + (stand.versions.items and stand.versions.items[i] and stand.versions.items[i]:GetWidth() or 90) end
			stand.tabs:SetWidth(math.max(1, wide))
			stand.tabs:ClearAllPoints()
			stand.tabs:SetPoint("TOPRIGHT", doll, "TOPRIGHT", -8, -8)
		end

		local top = 10 + 16 + 3 + (stand.line:GetStringHeight() or 24) + 10
		local words = math.max(72, math.min(190, (width - 260) / 2 - SLOT - 20))
		stand.model:ClearAllPoints()
		stand.model:SetPoint("TOPLEFT", doll, "TOPLEFT", SLOT + words + 20, -top)
		stand.model:SetPoint("BOTTOMRIGHT", doll, "BOTTOMRIGHT", -(SLOT + words + 20), 42)
		local worn, half = {}, v and math.ceil(#v.slots / 2) or 0
		local step = math.min(66, math.max(SLOT + 4, (height - top - 44) / math.max(1, half)))
		for i, slot in ipairs(v and v.slots or {}) do
			local b = stand.slots[i]
			if not b then
				b = makeSlot(doll, page)
				stand.slots[i] = b
			end
			b:Show()
			b:ClearAllPoints()
			local right = i > half
			b:SetPoint(right and "TOPRIGHT" or "TOPLEFT", doll, right and "TOPRIGHT" or "TOPLEFT", right and -12 or 12, -top - ((right and i - half or i) - 1) * step)
			b:Present(slot, x, right and "left" or "right", words, true)
			local p, state = slotPiece(slot)
			-- A neck, a ring, and a trinket have no look.
			if (state == "in" or stand.preview) and slot.slot ~= 2 and slot.slot ~= 11 and slot.slot ~= 12 then table.insert(worn, p.item) end
		end
		for i = (v and #v.slots or 0) + 1, #stand.slots do stand.slots[i]:Hide() end
		stand.model.Wear(c.id, x and worn or c.wears)
		stand.whole:SetText(stand.preview and "Show what is in" or "Show the full set")
		stand.foot.Set(c, piece)
	end
	return stand
end

local function buildScene(frame, page)
	local shelves = CreateFrame("Frame", nil, frame)
	shelves:SetAllPoints(frame)
	J.CreateShelves(shelves, page, function (row) return makeCell(row, page) end)
	frame.shelves, frame.stand = shelves, buildStand(frame, page)
end

local function sceneMode(page)
	if page.Searching() or page.org.Row() == "pinned" then return "list" end
	return isSet((page.all or {})[1]) and "under" or "list"
end

local function drawScene(mode, page)
	setShown(page.scene.shelves, mode == "list")
	setShown(page.scene.stand, mode == "under")
	setShown(page.detail.host, page.picked ~= nil)
	if mode == "list" then page.scene.shelves.Draw() else page.scene.stand.Draw() end
end

-- What shows while no card is picked: on a tier of sets the set of the class looked at, else the first weapon.
local function firstCard(page)
	if sceneMode(page) == "list" then
		for _, c in ipairs(page.entries) do if not isSet(c) then return c end end
		return nil
	end
	local id = classShown(page)
	return setsOf(page.entries, id)[1]
end

-- A card was picked, or its pieces came: starts on the fullest version, of equal ones the one this character has most for.
local function startDetail(x, page)
	page.variant, page.item, page.part = 1, nil, nil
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
			pinned = J.Derive(J.PINNED, { is = function (c) return J.IsPinned(KEY, c.pin) end }),
			keep = function (c) return J.InView(c, J.ViewFor(KEY)) end,
			count = function (c) return complete(c) and 1 or 0, 1 end,
		},
		search = { hint = "Search set name", least = 2, delay = 0, match = function (c, text) return c.name:lower():find(text, 1, true) ~= nil end },
		list = {
			width = J.SHELF_WIDTH, sort = sortCards,
			head = {
				key = KEY, label = "Complete", name = "Group", had = "Last piece", title = "Recent pieces", tip = "By the piece of a card that was put in its slot last.",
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
			model = 150, build = buildPanel, draw = drawPanel, start = startDetail, default = firstCard,
			load = function (c, done) loadCard(c.id, function (x) done(x or { variants = {}, chain = {}, kept = {} }) end) end,
		},
		scene = { build = buildScene, mode = sceneMode, draw = drawScene },
	})
	J.On("COLLECTION_PINS", function (key) if key == KEY and panel:IsVisible() and armory.data then armory.Draw() end end)
end

-- What the character carries changed: the slots of the card on screen follow.
J.On("BAGS", function ()
	if not armory or not armory.picked or not armory.detail.frame:GetParent():IsVisible() then return end
	J.Debounce("tofu-gear-bags", 0.6, function () armory.Reload() end)
end)

J.On("CACHE_RESET", function () catalog = nil end)

local gearPanel = Journal.TofuTab(KEY, {
	enabled = true,
	icon = "Interface\\Icons\\INV_Chest_Plate16",
	build = build,
	onShow = function (panel) if panel.Page then panel.Page.Open() end end,
})

-- Opens the Armory tab on a group ("D", "R", "C", "P", "L", "B", "F", "H") and, optionally, a tier label.
function Journal.OpenGear(group, tier)
	if not gearPanel then return false end
	J.RememberPlace(KEY)
	local id = (group or "R") .. (tier and ":" .. tier or "")
	local db = saved()
	db.organize, db.at.source = nil, id
	if gearPanel.Page then gearPanel.Page.OpenAt("source", id) end
	return Journal.OpenTab(KEY)
end

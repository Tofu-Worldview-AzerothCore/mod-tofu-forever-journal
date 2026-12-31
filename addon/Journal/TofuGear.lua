-- Tofu Worldview fork: the Gear Vault tab, named Gear until 2026-12-26 and Armory until 2026-12-30 (its key, file names, and server prefix are still gear; batch dec18-journal, T4). Server prefix GEAR (src/JournalTofuGear.cpp).
--
-- Every dungeon set, raid tier set, crafted set, PvP set by season, legendary weapon, weapon of a raid's last boss, famous weapon, and heirloom, as cards, each with a slot for every piece it has. A slot holds the real item for the whole account, by the rules of the trophy slots, and a card is complete when each slot of one version is full (Chris, 2026-12-27). "Had before" is only said.
--
-- Core's catalog page (CorePage.lua) with one layout for every group (Chris, 2026-12-29): the sidebar, a list of 256 pixels, and a panel that has the rest of the window, because the page is about the model. A set's panel is an armor stand: the character in what is in the slots, which are at its sides. A weapon's is the weapon by itself, with its one slot beside its name. A tier's sets stand under a heading for each class when a class has several, crafted ones under their armor type; one heading is open at a time. The character wears nothing but the pieces (Chris, 2026-12-28).
--
-- Two views, by the switch under the search (Chris, 2026-12-30): Armory, what is worn, and Arsenal, what is held (weapons, shields, and off-hands). A weapon that belongs to a set is a card of its own in Arsenal (group "S"; the server takes it out of the set). A search goes through both.
--
-- For other tabs: Journal.OpenGear(group, tier) opens the tab on a group ("D", "R", "C", "P", "L", "B", "F", "S", "H"), in its view, and tier label; J.LoadGearCatalog(done) gives the catalog (the PvP tab's Gear section can list group "P" from it).

local J = Journal
local setShown = J.SetShown
local Unescape = J.Unescape
local band = bit.band

local SLOT = 37
local PIECE_ROW = 22
local LIST_WIDTH = 256 -- as on Mounts and Pets
local MODEL_WIDTH = 300 -- the least the character gets between the slots of a set

local GROUPS = {
	{ key = "R", name = "Raid Tiers", icon = "Interface\\Icons\\INV_Chest_Plate16", sets = true, why = "The armor each class earned in the raids of its time, one set for each step on the way to the Lich King." },
	{ key = "D", name = "Dungeon Sets", icon = "Interface\\Icons\\Achievement_Boss_EdwinVancleef", sets = true, why = "The sets that dungeons drop or that their tokens buy, worn on the way to the raids." },
	{ key = "C", name = "Crafted Sets", icon = "Interface\\Icons\\Trade_BlackSmithing", sets = true, why = "The sets that tailors, leatherworkers, and blacksmiths make, for anyone who can wear the armor." },
	{ key = "P", name = "PvP", icon = "Interface\\Icons\\Achievement_BG_winWSG", sets = true, why = "The armor of the battlegrounds and arenas, one set for each season and rank." },
	{ key = "L", arms = true, name = "Legendary Weapons", icon = "Interface\\Icons\\INV_Hammer_Unique_Sulfuras", why = "The orange weapons, the rarest in the game. Each has a story, and most a long quest." },
	{ key = "B", arms = true, name = "Final Boss Weapons", icon = "Interface\\Icons\\Achievement_Boss_LichKing", why = "Every epic weapon, shield, and off-hand that the last boss of a raid drops: proof that the raid was finished." },
	{ key = "F", arms = true, name = "Famous Weapons", icon = "Interface\\Icons\\INV_Sword_39", why = "Weapons that players remember, for their quest, their maker, their story, or what they do." },
	{ key = "S", arms = true, name = "Set Weapons", icon = "Interface\\Icons\\INV_Sword_27", why = "Weapons that belong to a class's set. The rest of the set is in Armory." },
	{ key = "H", name = "Heirlooms", icon = "Interface\\Icons\\INV_Axe_09", why = "Gear that grows with its bearer from level 1 to 80, and that is handed on to the next character." },
}
local GROUP_OF = {}
for i, g in ipairs(GROUPS) do g.order = i GROUP_OF[g.key] = g end

-- The view a group's cards are in; heirlooms are in both, by their tier.
local HELD_HEIRLOOMS = "Weapons" -- the server's word (src/JournalTofuGear.cpp)
local function partOf(group, tier)
	if group == "H" then return tier == HELD_HEIRLOOMS and "arms" or "armor" end
	return GROUP_OF[group] and GROUP_OF[group].arms and "arms" or "armor"
end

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

-- Where a tier stands: its row of the sidebar, and for crafted sets ("Wrath: Cloth") the heading over it in the list.
local function placeOf(group, tier)
	if group == "C" then
		local place, part = tier:match("^(.-): (.+)$")
		if place then return place, part end
	end
	return tier, nil
end

-- The group and the tier of a card, as rows of the sidebar.
local function groupNodes(c)
	local g = GROUP_OF[c.group]
	if not g then return {} end
	return {
		{ id = g.key, name = g.name, order = g.order, icon = g.icon, tip = function (tip)
			tip:AddLine(g.sets and "Complete sets" or "Collected", 1, 1, 1)
			tip:AddLine(g.why, 0.8, 0.8, 0.8, true)
		end },
		{ id = g.key .. ":" .. c.place, name = c.place, order = c.sort },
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
			c.place, c.part = placeOf(c.group, c.tier)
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
			catalog.at = J.Now()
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
				table.insert(out.chain, J.QuestWho({ step = tonumber(r[2]) or 0, quest = tonumber(r[3]) or 0, level = tonumber(r[4]) or 0, items = items, name = text(r[6]) }, r, 7))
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
local wanted -- the class whose sets are looked at: this character's, until a set of another one is picked
local wantedPart -- the armor type a link asked for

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
	-- side: which side of the slot its words are on, as wide as width; nil: none, the panel says them.
	function b:Present(slot, x, side, width)
		local p, state = slotPiece(slot)
		self.piece, self.full, self.kept, self.others = p, state == "in", x.kept[p.item], #slot.pieces - 1
		self:Set(J.ItemIcon(p.item), state, J.QualityColor(select(2, itemName(p.item)) or 4))
		setShown(self.name, side ~= nil)
		setShown(self.state, side ~= nil)
		local from, to, gap = side == "left" and "TOPRIGHT" or "TOPLEFT", side == "left" and "TOPLEFT" or "TOPRIGHT", side == "left" and -6 or 6
		for _, words in ipairs({ self.name, self.state }) do
			words:ClearAllPoints()
			words:SetWidth(width or 120)
			words:SetJustifyH(side == "left" and "RIGHT" or "LEFT")
		end
		self.name:SetPoint(from, self, to, gap, -3)
		self.name:SetText(coloredItem(p.item))
		self.state:SetPoint(from, self.name, side == "left" and "BOTTOMRIGHT" or "BOTTOMLEFT", 0, -2)
		local words = p.bits == 0 and #p.tokens == 0 and state == nil and "No source here" or stateText(p, state)
		if state == "in" then self.state:SetTextColor(0.4, 1, 0.4) elseif state == "have" then self.state:SetTextColor(1, 0.82, 0) else self.state:SetTextColor(0.6, 0.6, 0.6) end
		local leaving = state ~= "in" and state ~= "have" and J.LeaveState(p.ends)
		if leaving then words = leaving == "gone" and "|cffff5555Gone since stage " .. p.ends .. "|r" or "|cffc299ffBefore stage " .. p.ends .. "|r" end
		self.state:SetText(side and SLOT_NAMES[slot.slot] and SLOT_NAMES[slot.slot] .. ": " .. words or words)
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

local part = "armor" -- the view that is open: "armor" or "arms"
local left = {} -- [view] = the rows it was left on
local function inPart(c) return partOf(c.group, c.tier) == part end
local function setPart(new)
	if new == part then return end
	local db = saved()
	left[part] = db.at
	part, db.at = new, left[new] or {}
	if armory then armory.picked, armory.extra = nil, nil end
end

local function isSet(c) return c ~= nil and GROUP_OF[c.group].sets == true end
-- Whether a card is one of several a tier has, one for each class.
local function isClassed(c) return isSet(c) or c ~= nil and c.group == "S" end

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

-- The foot of the panel: Source, Pin, and what the piece is bought or made with, each a click away from its own sources.
local function buildFoot(host, page)
	local foot = CreateFrame("Frame", nil, host)
	foot:SetHeight(24)
	foot.source = J.CreateSourceButton(foot, "item")
	foot.source:SetSize(70, 24)
	foot.pin = J.CreatePinButton(foot, KEY)
	foot.pin:SetPoint("RIGHT", foot, "RIGHT", 0, 0)
	foot.source:SetPoint("RIGHT", foot.pin, "LEFT", -4, 0)
	foot.tokens = {}
	for i = 1, 4 do
		local b = J.CreateItemSlot(foot, 24)
		b:SetPoint("RIGHT", foot.source, "LEFT", -8 - (i - 1) * 28, 0)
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
-- the list: a tier's sets, a raid's weapons, Pinned, and a search

local CLASSES = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 11 }
local PARTS = { "Cloth", "Leather", "Mail", "Plate" }

local function hasClass(c, id) return c.classMask == 0 or band(c.classMask, 2 ^ (id - 1)) ~= 0 end
local function firstClass(c) for _, id in ipairs(CLASSES) do if hasClass(c, id) then return id end end end

-- A set's name in the color of its class, of several classes or none in the usual gold.
local function setColor(c)
	local first = c.classMask ~= 0 and firstClass(c)
	local rgb = first and c.classMask == 2 ^ (first - 1) and RAID_CLASS_COLORS and RAID_CLASS_COLORS[J.CLASS_FILE[first]]
	if rgb then return rgb.r, rgb.g, rgb.b end
	return 1, 0.82, 0
end

-- What a row says of when a card can be had, or nil.
local function stageOf(c)
	if complete(c) then return nil end
	if J.StageLocked(c.era) then return "Opens at stage " .. c.era end
	local leaving = J.LeaveState(c.ends)
	return leaving and (leaving == "gone" and "|cffff5555gone since stage " or "|cffc299ffbefore stage ") .. c.ends .. "|r" or nil
end

local function makeRow(b)
	b:SetScript("OnReceiveDrag", putCursor)
	J.SetTooltip(b, function (tip, self)
		local c = self.entry
		if not c then return end
		if isSet(c) then tip:SetText(c.name, setColor(c)) else tip:SetHyperlink("item:" .. c.item) end
		tip:AddLine(infoText(c), 0.8, 0.8, 0.8, true)
		for _, k in ipairs(KINDS) do if k.one and c.kinds and band(c.kinds, k.bit) ~= 0 then tip:AddLine(k.one, 0.8, 0.8, 0.8) end end
		tip:AddLine(J.Count(c.have, c.slots) .. " in their slots" .. (c.variants > 1 and (", " .. c.variants .. " versions") or ""), 1, 1, 1)
		if c.newest then tip:AddLine("Last piece put in on " .. J.FormatDate(c.newest.at) .. ".", 0.8, 0.8, 0.8) end
		for _, note in ipairs(notesOf(c)) do tip:AddLine(note, 1, 1, 1, true) end
	end, "ANCHOR_RIGHT")
end

local function drawRow(b, c, page)
	local set, full = isSet(c), complete(c)
	local where = page.Searching() or page.org.Row() == "pinned"
	local r, g, bl = setColor(c)
	if not set then r, g, bl = J.QualityColor(c.quality) end
	local kind
	for _, k in ipairs(KINDS) do kind = kind or k.one and c.kinds and band(c.kinds, k.bit) ~= 0 and k.one end
	local words = {}
	if where then table.insert(words, c.tier) end
	if (set and not page.headed or c.group == "S") and not where and c.classMask ~= 0 then
		for _, id in ipairs(CLASSES) do if hasClass(c, id) then table.insert(words, J.ClassColored(J.ClassName(id), id)) end end
	end
	if not set and not where then table.insert(words, kind) end
	if set or c.slots > 1 then
		table.insert(words, (full and "|cff66ff66" or c.have > 0 and "|cffffffff" or "") .. J.Count(c.have, c.slots) .. ((full or c.have > 0) and "|r" or ""))
	elseif full then
		table.insert(words, "|cff66ff66in its slot|r")
	end
	table.insert(words, stageOf(c))
	b:Fill({ icon = J.ItemIcon(c.item), name = c.name, color = { r, g, bl }, locked = J.StageLocked(c.era) and not full, desc = table.concat(words, ", "), marks = { faction = c.faction } })
	b.check:SetDesaturated(c.have == 0)
	b.check:SetAlpha(c.have > 0 and 1 or 0.6)
end

-- A click on a row: an item on the cursor goes to its slot, a link into the chat, and a set of another class makes that the class looked at.
local function clickRow(c)
	if putCursor() or not isSet(c) and J.HandleItemClick(c.item) then return true end
	if isClassed(c) and c.classMask ~= 0 and not hasClass(c, wanted or J.PlayerClass()) then wanted = firstClass(c) end
	return false
end

-- The headings over the sets of every tier: { key, name, entries }, the armor types of crafted ones and else the classes, also where each has one set; nil for weapons, a search, and Pinned. Sets for several classes stand under each.
local function groupsOf(entries, page)
	if #entries == 0 or page.Searching() or page.org.Row() == "pinned" or not isSet(entries[1]) then return nil end
	local out = {}
	if entries[1].part then
		for _, part in ipairs(PARTS) do
			local g = { key = part, name = part, entries = {} }
			for _, c in ipairs(entries) do if c.part == part then table.insert(g.entries, c) end end
			if #g.entries > 0 then table.insert(out, g) end
		end
		return out
	end
	for _, id in ipairs(CLASSES) do
		local g = { key = id, name = J.ClassColored(J.ClassName(id), id), entries = {} }
		for _, c in ipairs(entries) do if c.classMask ~= 0 and hasClass(c, id) then table.insert(g.entries, c) end end
		if #g.entries > 0 then table.insert(out, g) end
	end
	return #out > 0 and out or nil
end

-- The heading that is open: that of the card picked, of several the one of the class looked at.
local function openGroup(groups, page)
	local first
	for _, g in ipairs(groups) do
		for _, c in ipairs(g.entries) do
			if c == page.picked then
				if g.key == (wanted or J.PlayerClass()) then return g end
				first = first or g
			end
		end
	end
	return first
end

local shut -- the heading that was closed by a click, while the same card is picked: { key, card }

local function headings(entries, page)
	local groups = groupsOf(entries, page)
	page.headed = groups ~= nil
	if not groups then return nil end
	local at = openGroup(groups, page)
	for _, g in ipairs(groups) do
		local done = 0
		for _, c in ipairs(g.entries) do if complete(c) then done = done + 1 end end
		g.figure = (done == #g.entries and "|cff66ff66" or "|cffffffff") .. J.Count(done, #g.entries) .. "|r"
		g.open = g == at and not (shut and shut.key == g.key and shut.card == page.picked.id)
		g.click = function ()
			if g.open then
				shut = { key = g.key, card = page.picked.id }
				page.DrawList()
				return
			end
			shut = nil
			if type(g.key) == "number" then wanted = g.key end
			if g == at then page.DrawList() else page.Select(g.entries[1]) end
		end
	end
	return groups
end

-- What shows while no card is picked: of sets the first of the class looked at, or of the armor type a link asked for.
local function firstCard(page)
	local entries = page.entries
	local armorType = wantedPart
	wantedPart = nil
	if page.Searching() or not isClassed(entries[1]) then return entries[1] end
	for _, c in ipairs(entries) do
		if armorType and c.part == armorType or not armorType and (c.classMask == 0 or hasClass(c, wanted or J.PlayerClass())) then return c end
	end
	return entries[1]
end

-----------------------------------------
-- the panel: the model, and the slots

local function buildPanel(d, page)
	local host = CreateFrame("Frame", nil, d.frame)
	host:SetPoint("TOPLEFT", d.frame, "TOPLEFT", 12, -12)
	host:SetPoint("BOTTOMRIGHT", d.frame, "BOTTOMRIGHT", -12, 10)
	d.host, d.rules = host, J.CreateDividers(host)
	local empty = d.Empty
	function d.Empty(...)
		host:Hide()
		empty(...)
	end
	J.MakeStand(d.model)
	d.name = host:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	d.name:SetHeight(16)
	d.name:SetJustifyH("LEFT")
	d.sub = host:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	d.sub:SetPoint("TOPLEFT", d.name, "BOTTOMLEFT", 0, -3)
	d.sub:SetJustifyH("LEFT")
	d.why = host:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	d.why:SetPoint("TOPLEFT", d.sub, "BOTTOMLEFT", 0, -4)
	d.why:SetJustifyH("LEFT")
	d.why:SetTextColor(0.8, 0.8, 0.8)
	d.slots = d.Pool(function () return makeSlot(host, page) end)
	d.versions = J.CreateSwitch(host, function (i)
		page.variant, page.item, page.part = i, nil, nil
		page.DrawDetail()
	end)
	d.dress = J.CreateSwitch(host, function (key)
		page.whole = key == "whole" and page.picked and page.picked.id or nil
		page.DrawDetail()
	end)
	d.dress:SetPoint("BOTTOMLEFT", host, "BOTTOMLEFT", 0, 1)
	d.all = J.CreateButton(host, "Put in what I carry", 140, 24)
	d.all:SetPoint("LEFT", d.dress, "RIGHT", 6, 0)
	d.all:SetScript("OnClick", function ()
		local x = page.extra
		if x and x.variants[page.variant] then putAll(page.picked, x.variants[page.variant], page.variant) end
	end)
	J.SetTooltip(d.all, "Puts in every piece of this version that is in your bags or your bank. You see the list first. What you wear stays on.")
	d.foot = buildFoot(host, page)
	d.foot:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", 0, 0)
	d.foot:SetWidth(70 + 4 + 54 + 8 + 4 * 28)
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
		local b = CreateFrame("Button", nil, d.content)
		J.CreateHighlight(b, 0.2)
		J.SetTooltip(b, "Click to open this quest.")
		b:SetScript("OnClick", function (self) Journal.OpenQuest(self.quest) end)
		return b
	end)
end

-- A legendary's quest chain, with what each step asks for.
local function drawChain(d, x, page)
	for i, step in ipairs(x.chain) do
		local row, top = d.questButtons:Get(), d.y
		row.quest = step.quest
		d.Line(string.format("%d. %s%s", i, J.QuestText(step), step.level > 0 and (" |cff808080(level " .. step.level .. ")|r") or ""), 0.95, 0.95, 0.95, nil, 2)
		row:SetSize(d.width, math.max(16, d.y - top))
		row:SetPoint("TOPLEFT", d.content, "TOPLEFT", 0, -top)
		for _, it in ipairs(step.items) do
			local b = d.pieceRows:Get()
			b.item = it.item
			d.Put(b, 20)
			b:SetWidth(d.width - 20)
			b.icon:SetTexture(J.ItemIcon(it.item))
			b.label:SetText((it.count > 1 and (it.count .. " x ") or "") .. coloredItem(it.item))
			setShown(b.selectedBg, page.part == it.item)
			d.Gap(PIECE_ROW)
		end
	end
end

-- The versions of a card (10 player, 25 player), each with how much of it is in its slots.
local function drawVersions(d, x, page)
	local list = {}
	for i, v in ipairs(x and #x.variants > 1 and x.variants or {}) do
		local have = filled(v)
		local count = #v.slots > 1 and "  " .. J.Count(have, #v.slots) or ""
		local name = v.label ~= "" and v.label or "Item level " .. v.itemLevel
		table.insert(list, { i, (have == #v.slots and "|cff66ff66" or "") .. name .. count .. (have == #v.slots and "|r" or ""), "Item level " .. v.itemLevel .. ", " .. J.Count(have, #v.slots) .. " in their slots" })
	end
	d.versions:Set(list, page.variant)
	setShown(d.versions, #list > 0)
	return #list > 0
end

-- The slots of a set at both sides of the character; what it wears, and how many pieces the player carries.
local function drawStand(d, v, x, page, y, bottom, width, height)
	local words = math.max(72, math.min(190, (width - MODEL_WIDTH) / 2 - SLOT - 14))
	d.model:ClearAllPoints()
	d.model:SetPoint("TOPLEFT", d.host, "TOPLEFT", SLOT + words + 14, -y)
	d.model:SetPoint("BOTTOMRIGHT", d.host, "BOTTOMRIGHT", -(SLOT + words + 14), bottom)
	local half = math.ceil(#v.slots / 2)
	local step = math.min(84, math.max(SLOT + 4, (height - y - bottom) / math.max(1, half)))
	local worn, carried = {}, 0
	for i, slot in ipairs(v.slots) do
		local b, right = d.slots:Get(), i > half
		b:ClearAllPoints()
		b:SetPoint(right and "TOPRIGHT" or "TOPLEFT", d.host, right and "TOPRIGHT" or "TOPLEFT", 0, -y - ((right and i - half or i) - 1) * step)
		b:Present(slot, x, right and "left" or "right", words)
		local p, state = slotPiece(slot)
		if state == "have" and p.place ~= "E" then carried = carried + 1 end
		-- A neck, a ring, and a trinket have no look.
		if (state == "in" or page.whole) and slot.slot ~= 2 and slot.slot ~= 11 and slot.slot ~= 12 then table.insert(worn, p.item) end
	end
	return worn, carried
end

-- x: what GEARC answered about the card, nil until it is here.
local function drawPanel(d, c, x, page)
	local host = d.host
	host:Show()
	local width, height = host:GetWidth() or 0, host:GetHeight() or 0
	if width < 200 then width, height = 668, 500 end -- not laid out yet
	d.rules:Reset()
	if page.whole ~= c.id then page.whole = nil end
	local v, set = x and x.variants[page.variant], isSet(c)
	local piece = pickPiece(v, page)

	-- its name, beside the slot when it is no set
	local left, lines = 0, { infoText(c) .. (v and v.itemLevel > 0 and "   Item level " .. v.itemLevel or "") .. (v and #x.variants == 1 and J.NonEmpty(v.label) and "   " .. v.label or "") }
	if v and not set then
		for _, slot in ipairs(v.slots) do
			local b = d.slots:Get()
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", host, "TOPLEFT", left, 0)
			b:Present(slot, x)
			if #v.slots == 1 then
				local r, g, bl = b.state:GetTextColor()
				table.insert(lines, string.format("|cff%02x%02x%02x%s|r", (r or 1) * 255, (g or 1) * 255, (bl or 1) * 255, b.state:GetText() or ""))
			end
			left = left + SLOT + 6
		end
	end
	if v and #v.slots > 1 then table.insert(lines, J.Count(filled(v), #v.slots) .. " in their slots") end
	if not x then table.insert(lines, "Loading...") end
	for _, note in ipairs(notesOf(c)) do table.insert(lines, note) end
	d.name:ClearAllPoints()
	d.name:SetPoint("TOPLEFT", host, "TOPLEFT", left, 0)
	d.name:SetWidth(width - left)
	d.name:SetText(c.name)
	if not set then d.name:SetTextColor(J.QualityColor(c.quality)) else d.name:SetTextColor(setColor(c)) end
	d.sub:SetWidth(width - left)
	d.sub:SetText(table.concat(lines, "\n"))
	-- Why it is collected; a set's group says it in the sidebar's hover.
	local why = not set and (x and (J.NonEmpty(x.why) or GROUP_OF[c.group].why) or " ")
	d.why:SetWidth(width - left)
	d.why:SetText(why or "")
	local y = math.max(left > 0 and SLOT or 0, 16 + 3 + (d.sub:GetStringHeight() or 24) + (why and 4 + (d.why:GetStringHeight() or 12) or 0)) + 8
	if drawVersions(d, x, page) then
		d.versions:ClearAllPoints()
		d.versions:SetPoint("TOPLEFT", host, "TOPLEFT", 0, -y)
		y = y + 22 + 8
	end

	local foot, worn, carried = 32, c.wears, 0
	d.area:ClearAllPoints()
	if set then
		d.area:SetPoint("BOTTOMLEFT", host, "BOTTOMLEFT", 0, 0)
		d.area:Hide()
		if v then
			worn, carried = drawStand(d, v, x, page, y, foot, width, height)
		else
			d.model:ClearAllPoints()
			d.model:SetPoint("TOP", host, "TOP", 0, -y)
			d.model:SetSize(MODEL_WIDTH, math.max(110, height - y - foot))
		end
		d.model.Wear(c.id, worn)
	else
		-- All the room for the weapon, and a quest chain in a column of its own beside it.
		local chain = x and #x.chain > 0
		local column = chain and 250 or 0
		d.model:ClearAllPoints()
		d.model:SetPoint("TOPLEFT", host, "TOPLEFT", 0, -y)
		d.model:SetSize(width - (chain and column + 10 or 0), math.max(110, height - y - foot))
		-- By itself when the client has a model for that (WeaponModels.lua), else in the hand of the bare character. Of two weapons that belong together, the one picked.
		local alone = piece and piece.item or c.item
		if not J.ShowWeapon(d.model, alone) then d.model.Wear(c.id, { alone }) end
		setShown(d.area, chain)
		if chain then
			local top = d.rules:Put("Quest chain", y - 6, column, width - column)
			d.area:SetPoint("TOPLEFT", host, "TOPLEFT", width - column, -top)
			d.area:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", -20, foot)
			d.width = column - 28 -- the area is placed only now
			drawChain(d, x, page)
		end
	end
	d.dress:Set({ { "in", "In slots", "The character in what is in the slots." }, { "whole", "Full set", "The character in every piece, also those still to find." } }, page.whole and "whole" or "in")
	setShown(d.dress, set and v ~= nil)
	setShown(d.all, set and carried > 0)
	d.foot.Set(c, piece)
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
	-- An order of Organize, of what the open view has.
	local function ofPart(order)
		return J.Derive(order, { path = function (c) return GROUP_OF[c.group] and inPart(c) and order.path(c) or nil end })
	end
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
				ofPart({ key = "source", name = "By source", tip = "The groups: sets, legendaries, bosses' weapons, and the rest.", path = groupNodes }),
				ofPart(J.OrderBy(J.FACETS.rarity, groupNodes)),
				ofPart(J.OrderBy(J.FACETS.expansion, groupNodes)),
			},
			pinned = J.Derive(J.PINNED, { is = function (c) return inPart(c) and J.IsPinned(KEY, c.pin) end }),
			keep = function (c) return J.InView(c, J.ViewFor(KEY)) end,
			count = function (c) return complete(c) and 1 or 0, 1 end,
		},
		switch = {
			choices = {
				{ "armor", "Armory", "What is worn: armor sets, and heirlooms for the shoulders, the chest, and the fingers." },
				{ "arms", "Arsenal", "What is held: weapons, shields, and off-hands." },
			},
			now = function () return part end,
			pick = function (new)
				if new == part then return end
				J.Step(function ()
					setPart(new)
					armory.OpenAt(armory.org.Order(), armory.org.Row())
				end)
			end,
		},
		place = { get = function () return part end, set = function (p) setPart(p or "armor") end },
		search = { least = 2, delay = 0, match = function (c, text) return c.name:lower():find(text, 1, true) ~= nil end },
		list = {
			width = LIST_WIDTH, sort = sortCards, make = makeRow, draw = drawRow, headings = headings, click = clickRow,
			head = {
				key = KEY, label = "Complete", had = "Last piece", tip = "By the piece of a card that was put in its slot last.",
			},
		},
		detail = {
			model = 150, build = buildPanel, draw = drawPanel, start = startDetail, default = firstCard,
			load = function (c, done) loadCard(c.id, function (x) done(x or { variants = {}, chain = {}, kept = {} }) end) end,
		},
	})
	J.On("START_OVER", function ()
		wanted, wantedPart, shut, armory.whole = nil, nil, nil, nil
		part, left, saved().at = "armor", {}, {}
	end)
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

-- Opens the tab on a group ("D", "R", "C", "P", "L", "B", "F", "S", "H"), in the view it is in, and, optionally, a tier label.
function Journal.OpenGear(group, tier)
	if not gearPanel then return false end
	J.RememberPlace(KEY)
	local place, armorType = placeOf(group or "R", tier or "")
	wantedPart = armorType
	setPart(partOf(group or "R", tier))
	local id = (group or "R") .. (tier and ":" .. place or "")
	local db = saved()
	if gearPanel.Page then gearPanel.Page.OpenAt("source", id) else db.organize, db.at.source = nil, id end
	return Journal.OpenTab(KEY)
end

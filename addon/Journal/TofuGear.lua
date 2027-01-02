-- Tofu Worldview fork: the Gear Vault tab, named Gear until 2026-12-26 and Armory until 2026-12-30 (its key, file names, and server prefix are still gear; batch dec18-journal, T4). Server prefix GEAR (src/JournalTofuGear.cpp).
--
-- Every dungeon set, raid tier set, crafted set, PvP set by season, legendary weapon, weapon of a raid's last boss, famous weapon, and heirloom, as cards, each with a slot for every piece it has. A slot holds the real item for the whole account, by the rules of the trophy slots, and a card is complete when each slot of one version is full (Chris, 2026-12-27). "Had before" is only said.
--
-- Core's catalog page (CorePage.lua) with one layout for every group (Chris, 2026-12-29): the sidebar, a list of 256 pixels, and a panel that has the rest of the window, because the page is about the model. A set's panel is an armory room: the character in what is in the slots, and beside it a rack for each set of the class, with its name, its count, and its slots, whose words are in their hovers (Chris, 2026-12-31). The list has a row for each class, or for each armor type of crafted sets. A weapon's panel is the weapon by itself, with its one slot beside its name. The character wears nothing but the pieces (Chris, 2026-12-28).
--
-- Two views, by the switch under the search (Chris, 2026-12-30): Armory, what is worn, and Arsenal, what is held (weapons, shields, and off-hands). A weapon that belongs to a set is a card of its own in Arsenal (group "S"; the server takes it out of the set). A search goes through both.
--
-- For other tabs: Journal.OpenGear(group, tier) opens the tab on a group ("D", "R", "C", "J", "P", "N", "E", "A", "L", "B", "F", "W", "S", "H"), in its view, and tier label; J.LoadGearCatalog(done) gives the catalog (the PvP tab's Gear section can list group "P" from it).

local J = Journal
local setShown = J.SetShown
local Unescape = J.Unescape
local band = bit.band

local SLOT, RACK_SLOT = 37, 34
local LIST_WIDTH = 256 -- as on Mounts and Pets
local RACK, RACK_GAP = 68, 6 -- a rack's height, and what is between two
local RACKS_LEAST, RACKS_MOST = 270, 360 -- how wide the racks may be; the character has the rest

local GROUPS = {
	{ key = "R", name = "Raid Tiers", icon = "Interface\\Icons\\INV_Chest_Plate16", sets = true, why = "The armor each class earned in the raids of its time, one set for each step on the way to the Lich King." },
	{ key = "D", name = "Dungeon Sets", icon = "Interface\\Icons\\Achievement_Boss_EdwinVancleef", sets = true, why = "The sets that dungeons drop or that their tokens buy, worn on the way to the raids." },
	{ key = "C", name = "Crafted Sets", icon = "Interface\\Icons\\Trade_BlackSmithing", sets = true, why = "The sets that tailors, leatherworkers, and blacksmiths make, for anyone who can wear the armor." },
	{ key = "J", name = "Jewelry Sets", icon = "Interface\\Icons\\INV_Jewelry_Ring_03", sets = true, plain = true, why = "Rings, necks, and trinkets that belong together. They have no look on a character." },
	{ key = "P", name = "PvP", icon = "Interface\\Icons\\Achievement_BG_winWSG", sets = true, why = "The armor of the battlegrounds and arenas, one set for each season and rank." },
	-- Jewelry of PvP; its cards stand under PvP, in a row of their own.
	{ key = "N", name = "PvP Jewelry", icon = "Interface\\Icons\\INV_Jewelry_Necklace_07", plain = true, why = "The necks, rings, and trinkets that fighting other players earns." },
	{ key = "E", name = "Final Boss", icon = "Interface\\Icons\\INV_Jewelry_Ring_53Naxxramas", plain = true, why = "Every neck, ring, and trinket that the last boss of a raid drops, except those of a set." },
	{ key = "A", name = "Legendary Armor", icon = "Interface\\Icons\\INV_Jewelry_Talisman_07", why = "The orange armor: a shield of Kael'thas and two necklaces." },
	{ key = "L", arms = true, name = "Legendary Weapons", icon = "Interface\\Icons\\INV_Hammer_Unique_Sulfuras", why = "The orange weapons, the rarest in the game. Each has a story, and most a long quest." },
	{ key = "B", arms = true, name = "Final Boss Weapons", icon = "Interface\\Icons\\Achievement_Boss_LichKing", why = "Every epic weapon, shield, and off-hand that the last boss of a raid drops: proof that the raid was finished." },
	{ key = "F", arms = true, name = "Famous Weapons", icon = "Interface\\Icons\\INV_Sword_39", why = "Weapons that players remember, for their quest, their maker, their story, or what they do." },
	{ key = "W", arms = true, name = "PvP Weapons", icon = "Interface\\Icons\\Achievement_Arena_2v2_7", why = "What fighters of the battlegrounds and arenas hold, by rank and season." },
	{ key = "S", arms = true, name = "Set Weapons", icon = "Interface\\Icons\\INV_Sword_27", why = "Weapons that belong to a class's set. The rest of the set is in Armory." },
	{ key = "H", name = "Heirlooms", icon = "Interface\\Icons\\INV_Axe_09", why = "Gear that grows with its bearer from level 1 to 80, and that is handed on to the next character." },
}
local GROUP_OF = {}
for i, g in ipairs(GROUPS) do g.order = i GROUP_OF[g.key] = g end

-- The view a group's cards are in; heirlooms are in both, by their tier.
local function partOf(group, tier)
	-- "PvP Weapons" and "PvE Weapons" are the server's words (src/JournalTofuGear.cpp).
	if group == "H" then return (tier or ""):match("Weapons$") and "arms" or "armor" end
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
	{ bit = 0x800, many = "Off-hands", one = "Off-hand" },
	{ bit = 0x1000, many = "Other pieces" },
}

-- InventoryType, in the order the pieces are listed (src/JournalTofuGear.cpp folds robes into chest).
local SLOT_ORDER = { [1] = 1, [3] = 2, [16] = 3, [5] = 4, [9] = 5, [10] = 6, [6] = 7, [7] = 8, [8] = 9, [2] = 10, [11] = 11, [12] = 12,
	[41] = 11.5, [42] = 12.5, [13] = 13, [17] = 14, [21] = 15, [22] = 16, [14] = 17, [23] = 18, [15] = 19, [26] = 20, [25] = 21 }
local SLOT_NAMES = { [1] = "Head", [2] = "Neck", [3] = "Shoulder", [5] = "Chest", [6] = "Waist", [7] = "Legs", [8] = "Feet", [9] = "Wrist",
	[10] = "Hands", [11] = "Finger", [12] = "Trinket", [41] = "Finger", [42] = "Trinket", [13] = "One-Hand", [14] = "Shield", [15] = "Ranged", [16] = "Back", [17] = "Two-Hand",
	[21] = "Main Hand", [22] = "Off Hand", [23] = "Held In Off-hand", [25] = "Thrown", [26] = "Ranged" }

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
-- Nothing on this realm gives any of it: listed, and in no total until it is complete all the same.
local function lost(c) return c.lost == true end
local function counted(c) return complete(c) and 1 or 0, (complete(c) or not lost(c)) and 1 or 0 end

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
	J.Filters.Unobtainable(complete, lost),
	J.Filters.Choices("Kind", kinds, true),
})

-- Where a tier stands: its row of the sidebar, and for crafted sets ("Wrath: Cloth") and heirloom armor ("PvP: Plate") the room it has in the list.
local function placeOf(group, tier)
	if group == "C" or group == "H" then
		local place, part = tier:match("^(.-): (.+)$")
		if place then return place, part end
	end
	return tier, nil
end

-- The groups whose rows stand by the progression stage that opens them. The others are in the order of their time already: a season's pieces may be had at several stages.
local STAGED = { R = true, J = true, B = true, E = true, S = true, L = true, A = true, F = true }

-- The group and the tier of a card, as rows of the sidebar.
local function groupNodes(c)
	local g = GROUP_OF[c.group]
	if not g then return {} end
	-- What nothing gives has a row of its own, last, and is in no other. Under it a season's sets and weapons stand by their season, the rest by their group.
	if c.lost then
		local by = g.key == "N" and "PvP Jewelry" or (g.sets or g.key == "W") and c.place or g.name
		return {
			{ id = "U", name = "Unobtainable", order = #GROUPS + 1, icon = "Interface\\Icons\\INV_Misc_QuestionMark", tip = function (tip)
				tip:AddLine("Nothing on this server gives it. It counts in no total.", 0.8, 0.8, 0.8, true)
			end },
			{ id = "U:" .. g.key .. ":" .. by, name = by, order = g.order * 1000 + c.sort },
		}
	end
	local row = g.key .. ":" .. c.place
	local name, order, staged = c.place, c.sort, STAGED[g.key]
	if g.key == "N" then g, row, name, order = GROUP_OF.P, "P:Jewelry", "Jewelry", 1000 end
	return {
		{ id = g.key, name = g.name, order = g.order, icon = g.icon, tip = function (tip)
			tip:AddLine(g.sets and "Complete sets" or "Collected", 1, 1, 1)
			tip:AddLine(g.why, 0.8, 0.8, 0.8, true)
		end },
		{ id = row, name = name, order = order, staged = staged },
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
local known = {} -- [card's ID] = what GEARC said of it; stale once something moved
local asked = {} -- [card's ID] = true while it is asked about
local function forget() for _, x in pairs(known) do x.stale = true end end

local function parseCatalog(result)
	local out = { cards = {}, byId = {}, complete = tonumber(result.meta[2]) or 0 }
	for _, r in ipairs(result.rows) do
		if r[1] == "C" then
			local c = {
				id = tonumber(r[2]) or 0, group = tostring(r[3]), sort = tonumber(r[4]) or 0, faction = ({ "A", "H" })[tonumber(r[5]) or 0],
				classMask = tonumber(r[6]) or 0, era = tonumber(r[7]) or 0, slots = tonumber(r[8]) or 0, have = tonumber(r[9]) or 0,
				quality = tonumber(r[19]) or ({ L = 5, H = 7 })[tostring(r[3])] or 4, kinds = tonumber(r[20]),
				variants = tonumber(r[10]) or 0, tier = text(r[11]), name = text(r[12]), item = tonumber(r[21]) or 0, ends = tonumber(r[22]), stage = tonumber(r[23]) or tonumber(r[7]) or 0, lost = r[24] == "1" or r[24] == 1, wears = {},
			}
			c.place, c.part = placeOf(c.group, c.tier)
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
			forget()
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
				local have, of = counted(c)
				done, total = done + have, total + of
			end
		end
		return done, total
	end
	local view = J.ViewFor(KEY)
	local done, total = count(view)
	J.ReportProgress(KEY, view, done, total, "Sets, weapons, and heirlooms with every piece in its slot, in every group. What nothing on this server gives isn't counted.")
end

J.ProvideProgress(KEY, function (fresh)
	if catalog and not fresh then report() return end
	J.LoadGearCatalog(function (result) if result then report() end end)
end)

-- The rows of GEARC, for one card or several: [card's ID] = { variants, chain, kept, why }. A server that knows no several names no card.
local function parseCards(rows, id)
	local all, out = {}, nil
	local function open(card)
		out = { variants = {}, chain = {}, kept = {} }
		all[card] = out
	end
	for _, r in ipairs(rows) do
		if r[1] == "C" then open(tonumber(r[2]) or 0) elseif not out then open(id) end
		if r[1] == "V" then
			out.variants[(tonumber(r[2]) or 0) + 1] = { itemLevel = tonumber(r[3]) or 0, quality = tonumber(r[4]) or 0, label = text(r[5]), slots = {} }
		elseif r[1] == "P" then
			local v = out.variants[(tonumber(r[2]) or 0) + 1]
			if v then
				local tokens = {}
				for token in tostring(r[9] or "-"):gmatch("%d+") do table.insert(tokens, tonumber(token)) end
				local p = { slot = tonumber(r[3]) or 0, item = tonumber(r[4]) or 0, have = tonumber(r[5]) == 1, era = tonumber(r[6]) or 0,
					bits = tonumber(r[7]) or 0, classMask = tonumber(r[8]) or 0, tokens = tokens, who = tonumber(r[10]) or 0, place = J.NonEmpty(text(r[11])), ends = tonumber(r[12]), inside = J.NonEmpty(text(r[13])) }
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
			for item, count in tostring(r[5] or "-"):gmatch("(%d+)%*(%d+)") do table.insert(items, { item = tonumber(item), count = tonumber(count) }) end
			table.insert(out.chain, J.QuestWho({ step = tonumber(r[2]) or 0, quest = tonumber(r[3]) or 0, level = tonumber(r[4]) or 0, items = items, name = text(r[6]) }, r, 7))
		end
	end
	for _, x in pairs(all) do
		for _, v in ipairs(x.variants) do
			table.sort(v.slots, function (a, b) return (SLOT_ORDER[a.slot] or 99) < (SLOT_ORDER[b.slot] or 99) end)
		end
	end
	return all
end

local MOST_CARDS = 16 -- in one question (HandleCard)

-- Asks about cards, the first of them for certain, and calls done once it is here.
local function loadCards(ids, done)
	local some = {}
	for i = 1, math.min(#ids, MOST_CARDS) do
		some[i] = tostring(ids[i])
		asked[ids[i]] = true
	end
	J.Request("GEARC", { table.concat(some, ".") }, function (result)
		for i = 1, #some do asked[ids[i]] = nil end
		-- An older server takes one card at a time.
		if not result and #some > 1 then loadCards({ ids[1] }, done) return end
		for id, x in pairs(result and parseCards(result.rows, ids[1]) or {}) do known[id] = x end
		done()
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
local function stateText(p, state) return STATE_TEXT[state] or STATE_TEXT[p.place or ""] end

-- What there is to say about a piece besides its tooltip, and in which color; nil for one that is only missing.
local function wordsOf(p, state)
	if state == "in" then return stateText(p, state), 0.4, 1, 0.4 end
	if state == "have" then return stateText(p, state), 1, 0.82, 0 end
	if J.LeaveState(p.ends) then return nil end -- the hover and the notes say that
	return p.bits == 0 and #p.tokens == 0 and state == nil and "No source here" or stateText(p, state), 0.6, 0.6, 0.6
end

-- A slot for a piece: a click puts it in or takes it out, a click on a missing one or a right-click picks it (what Source is about), and an item can be dropped on it.
local function makeSlot(parent, page, size)
	local b = J.CreateItemSlot(parent, size)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b.mark = b:CreateTexture(nil, "OVERLAY")
	b.mark:SetTexture("Interface\\Buttons\\CheckButtonHilight")
	b.mark:SetBlendMode("ADD")
	b.mark:SetAllPoints(b)
	b.lock = J.CreateLock(b, 12)
	b.lock:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 2, -2)
	b:SetScript("OnReceiveDrag", putCursor)
	b:SetScript("OnClick", function (self, button)
		local p = self.piece
		if not p or putCursor() or J.HandleItemClick(p.item) then return end
		if self.card ~= page.picked then page.Select(self.card) end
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
			tip:AddLine(J.OnlyInside(p.inside) or "Click to take it out.", 0.6, 0.8, 1, true)
		elseif p.place then
			tip:AddLine(stateText(p) .. ". Click to put it in its slot.", 1, 0.82, 0, true)
		else
			local words, r, g, bl = wordsOf(p, self.state)
			if words then tip:AddLine(words, r, g, bl) end
		end
		if self.others > 0 then tip:AddLine("One of " .. (self.others + 1) .. " makes of this piece. Any of them fills the slot.", 0.7, 0.7, 0.7, true) end
		leaveLine(function (t, r, g, bl) tip:AddLine(t, r, g, bl, true) end, self.piece)
		tip:AddLine("Right-click to pick it: Source says where it comes from.", 0.6, 0.8, 1)
	end)
	-- card: whose slot it is; x: what is known of it.
	function b:Present(card, slot, x)
		local p, state = slotPiece(slot)
		self.card, self.piece, self.state, self.full, self.kept, self.others = card, p, state, state == "in", x.kept[p.item], #slot.pieces - 1
		self:Set(J.ItemIcon(p.item), state, J.QualityColor(select(2, itemName(p.item)) or 4))
		setShown(self.lock, J.StageLocked(p.era))
		setShown(self.mark, card == page.picked and page.item == p.item)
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

-- Heirloom armor and jewelry stand in rooms as sets do; heirloom weapons do not.
local function isSet(c) return c ~= nil and (GROUP_OF[c.group].sets == true or c.group == "H" and c.part ~= nil) end
local NECKLACE = 0x1000 -- "Other pieces" (KINDS): of Legendary Armor, all but the shield
local function isPlain(c) return GROUP_OF[c.group].plain == true or c.part == "Jewelry" or c.group == "A" and c.kinds == NECKLACE end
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

local sources = {} -- [item] = what the Source button is given, one table for each
local function sourceOf(item, piece)
	local e = sources[item]
	if not e then
		e = { id = item }
		sources[item] = e
	end
	e.title = "Where " .. coloredItem(item) .. " comes from"
	e.none = piece and #piece.tokens > 0 and "Made or bought with the items beside this button." or nil
	return e
end

-- The foot of the panel: Source, and what the piece is bought or made with, each a click away from its own sources.
local function buildFoot(host, page)
	local foot = CreateFrame("Frame", nil, host)
	foot:SetHeight(24)
	foot.source = J.CreateSourceButton(foot, "item")
	foot.source:SetSize(70, 24)
	foot.source:SetPoint("RIGHT", foot, "RIGHT", 0, 0)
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
	function foot.Set(piece)
		local self = foot
		setShown(self.source, piece ~= nil)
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

local function infoText(c, bare)
	local info = { not bare and c.tier or nil }
	for _, r in ipairs(J.Restrictions(c)) do if r.text ~= info[#info] then table.insert(info, r.text) end end
	return table.concat(info, "   ")
end

-- What the card's text says besides why it is collected: a stage that locks it, or one it leaves at.
local function notesOf(c)
	local out = {}
	if lost(c) then table.insert(out, "|cff9d9d9dUnobtainable: nothing on this server gives it. It counts in no total.|r") end
	if J.StageLocked(c.era) then table.insert(out, "|cffff5555" .. J.LockLine(c.era) .. "|r") end
	leaveLine(function (t) table.insert(out, "|cffc299ff" .. t .. "|r") end, c)
	return out
end

-----------------------------------------
-- the list: a tier's rooms, a raid's weapons, and a search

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
	if lost(c) then return "|cff9d9d9dunobtainable|r" end
	if J.StageLocked(c.era) then return "Opens at stage " .. c.era end
	local leaving = J.LeaveState(c.ends)
	return leaving and (leaving == "gone" and "|cffff5555gone since stage " or "|cffc299ffbefore stage ") .. c.ends .. "|r" or nil
end

local function makeRow(b)
	b:SetScript("OnReceiveDrag", putCursor)
	J.SetTooltip(b, function (tip, self)
		local c = self.entry
		if not c then return end
		if c.holds then
			tip:SetText(c.name, 1, 0.82, 0)
			for _, held in ipairs(c.holds) do
				local r, g, b = setColor(held)
				tip:AddDoubleLine(held.name, J.Count(held.have, held.slots), r, g, b, 1, 1, 1)
			end
			for _, note in ipairs(notesOf(c.holds[1])) do tip:AddLine(note, 1, 1, 1, true) end
			return
		end
		if isSet(c) and c.group ~= "H" then tip:SetText(c.name, setColor(c)) else tip:SetHyperlink("item:" .. c.item) end
		tip:AddLine(infoText(c), 0.8, 0.8, 0.8, true)
		for _, k in ipairs(KINDS) do if k.one and c.kinds and band(c.kinds, k.bit) ~= 0 then tip:AddLine(k.one, 0.8, 0.8, 0.8) end end
		tip:AddLine(J.Count(c.have, c.slots) .. " in their slots" .. (c.variants > 1 and (", " .. c.variants .. " versions") or ""), 1, 1, 1)
		if c.newest then tip:AddLine("Last piece put in on " .. J.FormatDate(c.newest.at) .. ".", 0.8, 0.8, 0.8) end
		for _, note in ipairs(notesOf(c)) do tip:AddLine(note, 1, 1, 1, true) end
	end, "ANCHOR_RIGHT")
end

-- A room: its class or armor type, how many of its sets are complete, and its pieces.
local function drawRoom(b, room)
	local done, of, have, slots = 0, 0, 0, 0
	for _, c in ipairs(room.holds) do
		local one, total = counted(c)
		done, of = done + one, of + total
		if total > 0 or lost(room.holds[1]) then have, slots = have + c.have, slots + c.slots end
	end
	local first, full = room.holds[1], of > 0 and done == of
	for _, c in ipairs(room.holds) do if not lost(c) then first = c break end end
	local words = { (full and "|cff66ff66" or have > 0 and "|cffffffff" or "") .. J.Count(have, slots) .. " pieces" .. ((full or have > 0) and "|r" or ""), stageOf(first) }
	local icon, coords = J.NameIcon(room.word)
	b:Fill({ icon = icon or J.ItemIcon(first.item), name = room.name, figure = of > 1 and (full and "|cff66ff66" or "") .. J.Count(done, of) .. (full and "|r" or "") or nil, locked = J.StageLocked(first.era) and not full, desc = table.concat(words, ", ") })
	b.check:SetTexCoord(unpack(coords or { 0, 1, 0, 1 }))
	b.check:SetDesaturated(false)
	b.check:SetAlpha(1)
end

local function drawRow(b, c, page)
	if c.holds then drawRoom(b, c) return end
	b.check:SetTexCoord(0, 1, 0, 1)
	local set, full = isSet(c), complete(c)
	local where = page.Searching()
	local r, g, bl = setColor(c)
	if not set or c.group == "H" then r, g, bl = J.QualityColor(c.quality) end
	if lost(c) and not full then r, g, bl = 0.62, 0.62, 0.62 end
	local kind
	for _, k in ipairs(KINDS) do kind = kind or k.one and c.kinds and band(c.kinds, k.bit) ~= 0 and k.one end
	local words = {}
	if where then table.insert(words, c.tier) end
	if (set or c.group == "S") and not where and c.classMask ~= 0 then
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

-- The class a set is looked at for: the one that is looked at when the set is its, else its first.
local function classOf(c) return c.classMask ~= 0 and (hasClass(c, wanted or J.PlayerClass()) and (wanted or J.PlayerClass()) or firstClass(c)) or 0 end

-- A click on a row: an item on the cursor goes to its slot, a link into the chat, a room opens on its first set, and a set of another class makes that the class looked at.
local function clickRow(c)
	if putCursor() or not c.holds and (not isSet(c) or c.group == "H") and J.HandleItemClick(c.item) then return true end
	if c.holds then
		if type(c.key) == "number" and c.key ~= 0 then wanted = c.key end
		for _, held in ipairs(c.holds) do if held == armory.picked then armory.DrawList() armory.DrawDetail() return true end end
		armory.Select(c.holds[1])
		return true
	end
	if isClassed(c) and c.classMask ~= 0 then wanted = classOf(c) end
	return false
end

-- The rooms a set stands in, each { key, name, the word it is sorted by }: its armor type's, or those of its classes.
local function placesIn(c)
	if c.part then return { { c.part, c.part, c.part } } end
	if c.classMask == 0 then return { { 0, "Every class", "" } } end
	local out = {}
	for _, id in ipairs(CLASSES) do if hasClass(c, id) then table.insert(out, { id, J.ClassColored(J.ClassName(id), id), J.CLASS_FILE[id] }) end end
	return out
end

-- The rooms of a tier of sets, a row of the list each: one for each class, or for each armor type of crafted sets; nil for weapons and a search. A set for several classes is in each one's.
local function roomsOf(entries, page)
	if page.Searching() then return nil end
	local out, byKey, alone = {}, {}, {}
	for _, c in ipairs(entries) do
		if not isSet(c) then table.insert(alone, c) end
		for _, place in ipairs(isSet(c) and placesIn(c) or {}) do
			local key, name, word = unpack(place)
			byKey[key] = byKey[key] or { key = key, name = name, word = word, holds = {} }
			local room = byKey[key]
			if #room.holds == 0 then
				table.insert(out, room)
				room.order = #out
			end
			table.insert(room.holds, c)
		end
	end
	-- By the column that sorts: the piece put in last, or the name.
	local dated, back = J.CollectionDated(KEY), J.CollectionSort(KEY) == "za"
	if #out == 0 then return nil end
	table.sort(out, function (a, b)
		-- Jewelry stands after the armor types.
		if (a.word == "Jewelry") ~= (b.word == "Jewelry") then return b.word == "Jewelry" end
		if dated or a.word == b.word then return a.order < b.order end
		if back then return a.word > b.word end
		return a.word < b.word
	end)
	for _, c in ipairs(alone) do table.insert(out, c) end
	return out
end

-- The sets that stand in the room of one, by name: those of its tier for the same class or armor type that the view and the Filter have.
local function roommates(c)
	local out, class, passes, view = {}, classOf(c), J.FilterTest(KEY), J.ViewFor(KEY)
	for _, o in ipairs(catalog and catalog.cards or {}) do
		if o == c or o.group == c.group and o.place == c.place and o.part == c.part and o.lost == c.lost and (o.part or (class == 0) == (o.classMask == 0) and hasClass(o, class)) and J.InView(o, view) and passes(o, view) then table.insert(out, o) end
	end
	table.sort(out, function (a, b)
		if a.name ~= b.name then return a.name < b.name end
		return a.id < b.id
	end)
	return out
end

-- What shows while no card is picked: of sets the first of the class looked at, or of the armor type a link asked for.
local function firstCard(page)
	local entries = page.entries
	local armorType = wantedPart
	wantedPart = nil
	-- Heirlooms open on the first room: the armor types, then jewelry.
	if not page.Searching() and entries[1] and entries[1].group == "H" and entries[1].part and not armorType then
		for _, room in ipairs(PARTS) do
			for _, c in ipairs(entries) do if c.part == room then return c end end
		end
	end
	if page.Searching() or not isClassed(entries[1]) and not armorType then return entries[1] end
	for _, c in ipairs(entries) do
		if armorType and c.part == armorType or not armorType and (c.classMask == 0 or hasClass(c, wanted or J.PlayerClass())) then return c end
	end
	return entries[1]
end

-----------------------------------------
-- the panel: the model, and the slots

-- A rack: one set of the room, its name and its count over its slots. A click anywhere on it puts the set on the character.
local function makeRack(d, page)
	local rack = J.SetBox(CreateFrame("Button", nil, d.content), 10, 2, { 0.09, 0.08, 0.06, 0.8 }, { 0.42, 0.36, 0.26, 1 })
	rack:SetHeight(RACK)
	rack.name = rack:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	rack.name:SetPoint("TOPLEFT", rack, "TOPLEFT", 8, -7)
	rack.name:SetHeight(14)
	rack.name:SetJustifyH("LEFT")
	rack.figure = rack:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	rack.figure:SetPoint("TOPRIGHT", rack, "TOPRIGHT", -8, -8)
	rack.marks = J.CreateMarks(rack, 14)
	rack.marks:SetPoint("RIGHT", rack.figure, "LEFT", -4, 0)
	rack.lit = J.CreateSelected(rack)
	J.CreateHighlight(rack, 0.12)
	rack.slots = J.CreatePool(function () return makeSlot(rack, page, RACK_SLOT) end)
	rack:SetScript("OnReceiveDrag", putCursor)
	rack:SetScript("OnClick", function (self)
		if putCursor() or self.card == page.picked then return end
		page.Select(self.card)
	end)
	-- v: its version on show, nil until it is known; step: from one slot to the next.
	function rack:Present(card, v, x, width, step)
		self.card = card
		self:SetWidth(width)
		local have, of = v and filled(v) or card.have, v and #v.slots or card.slots
		self.figure:SetText((have >= of and "|cff66ff66" or "") .. J.Count(have, of) .. (have >= of and "|r" or ""))
		self.marks:SetEntry({ faction = card.faction })
		J.FitLines(self.name, card.name, width - 16 - J.TextWidth(self.figure:GetText()) - (card.faction and 24 or 6), 1, 14, GameFontNormal, GameFontNormalSmall)
		self.name:SetTextColor(setColor(card))
		local picked = card == page.picked
		setShown(self.lit, picked)
		if picked then self:SetBackdropBorderColor(0.85, 0.66, 0.17, 1) else self:SetBackdropBorderColor(0.42, 0.36, 0.26, 1) end
		self.slots:Reset()
		for i, slot in ipairs(v and v.slots or {}) do
			local b = self.slots:Get()
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", self, "TOPLEFT", 8 + (i - 1) * step, -26)
			b:Present(card, slot, x)
		end
	end
	return rack
end

local function buildPanel(d, page)
	local host = CreateFrame("Frame", nil, d.frame)
	host:SetPoint("TOPLEFT", d.frame, "TOPLEFT", 12, -12)
	host:SetPoint("BOTTOMRIGHT", d.frame, "BOTTOMRIGHT", -12, 10)
	d.host = host
	local empty = d.Empty
	function d.Empty(...)
		host:Hide()
		empty(...)
	end
	J.MakeStand(d.model)
	d.count = host:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	d.count:SetPoint("TOPRIGHT", host, "TOPRIGHT", 0, -2)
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
	d.slots = d.Pool(function () return makeSlot(host, page, SLOT) end)
	d.racks = d.Pool(function () return makeRack(d, page) end)
	d.versions = J.CreateSwitch(host, function (i)
		page.variant, page.item, page.part = i, nil, nil
		page.level = page.extra and page.extra.variants[i] and page.extra.variants[i].itemLevel
		page.DrawDetail()
	end)
	d.dress = J.CreateSwitch(host, function (key)
		page.whole = key == "whole" and page.room or nil -- for every set of the room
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
	d.foot:SetWidth(70 + 8 + 4 * 28)
	J.CreatePanelRows(d, { page = KEY, redraw = function () page.DrawDetail() end })
end

-- A legendary's quest chain, with what each step asks for.
local function drawChain(d, x, page)
	if not d.Fold("chain", "Chain", J.Number(#x.chain)) then return end
	for i, step in ipairs(x.chain) do
		d.Row(J.QuestRow(step.quest, i .. ". " .. J.QuestText(step), { name = step.name, figure = step.level > 0 and "|cff808080level " .. step.level .. "|r" or nil }))
		for _, it in ipairs(step.items) do
			d.Row(J.ItemRow(it.item, { indent = 20, figure = it.count > 1 and "x" .. it.count or nil, lit = page.part == it.item, tip = "Click it, and Source says where this comes from.", click = function ()
				page.part = page.part ~= it.item and it.item or nil
				page.DrawDetail()
			end }))
		end
	end
end

-- Every source of the piece picked, or of what it is bought or made with, listed as the Compendium lists them.
local function drawSources(d, piece, page)
	if not piece then return end
	local item = page.part or piece.item
	page.sources = page.sources or {}
	J.SourceSection(d, "I", item, "Sources: " .. coloredItem(item), page.sources, function () if page.sources then page.DrawDetail() end end, sourceOf(item, not page.part and piece or nil).none)
end

-- The versions of a card (10 player, 25 player). A weapon's say how much of each is in its slots; a set's racks do that themselves.
local function drawVersions(d, x, page, set)
	local list = {}
	for i, v in ipairs(x and #x.variants > 1 and x.variants or {}) do
		local have = filled(v)
		local full = not set and have == #v.slots
		local count = not set and #v.slots > 1 and "  " .. J.Count(have, #v.slots) or ""
		local name = v.label ~= "" and v.label or "Item level " .. v.itemLevel
		table.insert(list, { i, (full and "|cff66ff66" or "") .. name .. count .. (full and "|r" or ""), "Item level " .. v.itemLevel .. ", " .. J.Count(have, #v.slots) .. " in their slots" })
	end
	d.versions:Set(list, page.variant)
	setShown(d.versions, #list > 0)
	return #list > 0
end

-- The version of another set of the room that goes with the one on show.
local function sameVersion(x, v)
	for _, o in ipairs(x and x.variants or {}) do if v and o.itemLevel == v.itemLevel then return o end end
	return x and x.variants[1]
end

-- The racks at the right of the character, under a remark on a tier that is locked or leaves. Returns how wide they are.
local function drawRacks(d, c, v, page, y, foot, piece)
	local cards, most, missing = roommates(c), 1, {}
	for _, o in ipairs(cards) do
		local x = known[o.id]
		local version = o == c and v or sameVersion(x, v)
		most = math.max(most, version and #version.slots or o.slots)
		if not x and not asked[o.id] then table.insert(missing, o.id) end
	end
	local column = isPlain(c) and d.host:GetWidth() >= 200 and d.host:GetWidth() or math.min(RACKS_MOST, math.max(RACKS_LEAST, most * (RACK_SLOT + 4) + 12 + 24))
	d.area:ClearAllPoints()
	d.area:SetPoint("TOPRIGHT", d.host, "TOPRIGHT", -20, -y)
	d.area:SetPoint("BOTTOMLEFT", d.host, "BOTTOMRIGHT", -column, foot)
	d.width = column - 24 -- the area is placed only now
	local step = math.min(RACK_SLOT + 4, (d.width - 16 + 4) / most)
	for _, note in ipairs(notesOf(c)) do d.Line(note) end
	for _, o in ipairs(cards) do
		local rack = d.Put(d.racks:Get(), 0, RACK + RACK_GAP)
		rack:Present(o, o == c and v or sameVersion(known[o.id], v), known[o.id], d.width, step)
	end
	drawSources(d, piece, page)
	-- A set the Filter let in since the room was asked about.
	if v and #missing > 0 then loadCards(missing, function () if page.picked == c then page.DrawDetail() end end) end
	return column
end

-- What the character wears of a set, and how many of its pieces the player carries.
local function outfit(v, whole)
	local worn, carried = {}, 0
	for _, slot in ipairs(v.slots) do
		local p, state = slotPiece(slot)
		if state == "have" and p.place ~= "E" then carried = carried + 1 end
		-- A neck, a ring, and a trinket have no look.
		if (state == "in" or whole) and slot.slot ~= 2 and slot.slot ~= 11 and slot.slot ~= 12 and slot.slot ~= 41 and slot.slot ~= 42 then table.insert(worn, p.item) end
	end
	return worn, carried
end

-- The name of a weapon or an heirloom beside its slot, and what there is to say of it; a set's rack says it all. Returns how high it is.
local function drawTitle(d, c, x, v, page, width)
	local left, lines, place = 0, {}, infoText(c, not page.Searching())
	if place ~= "" then table.insert(lines, place) end
	if v and v.itemLevel > 0 then table.insert(lines, "Item level " .. v.itemLevel) end
	if v and #x.variants == 1 and J.NonEmpty(v.label) then table.insert(lines, v.label) end
	for _, slot in ipairs(v and v.slots or {}) do
		local b = d.slots:Get()
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", d.host, "TOPLEFT", left, 0)
		b:Present(c, slot, x)
		local words, r, g, bl = wordsOf(b.piece, b.state)
		if #v.slots == 1 and words then table.insert(lines, string.format("|cff%02x%02x%02x%s|r", r * 255, g * 255, bl * 255, words)) end
		left = left + SLOT + 6
	end
	if not x then table.insert(lines, "Loading...") end
	lines = { table.concat(lines, "   ") }
	for _, note in ipairs(notesOf(c)) do table.insert(lines, note) end
	d.count:SetText(v and #v.slots > 1 and J.Count(filled(v), #v.slots) or "")
	d.name:ClearAllPoints()
	d.name:SetPoint("TOPLEFT", d.host, "TOPLEFT", left, 0)
	d.name:SetWidth(width - left - 50)
	d.name:SetText(c.name)
	d.name:SetTextColor(J.QualityColor(c.quality))
	d.sub:SetWidth(width - left)
	d.sub:SetText(table.concat(lines, "\n"))
	d.why:SetWidth(width - left)
	d.why:SetText(x and (J.NonEmpty(x.why) or GROUP_OF[c.group].why) or " ")
	return math.max(left > 0 and SLOT or 0, 16 + 3 + (d.sub:GetStringHeight() or 24) + 4 + (d.why:GetStringHeight() or 12)) + 8
end

-- x: what GEARC answered about the card, nil until it is here.
local function drawPanel(d, c, x, page)
	local host = d.host
	host:Show()
	local width, height = host:GetWidth() or 0, host:GetHeight() or 0
	if width < 200 then width, height = 668, 500 end -- not laid out yet
	if page.whole ~= page.room then page.whole = nil end
	local v, set = x and x.variants[page.variant], isSet(c)
	local piece = pickPiece(v, page)
	for _, words in ipairs({ d.count, d.name, d.sub, d.why }) do setShown(words, not set) end
	local y = set and 0 or drawTitle(d, c, x, v, page, width)
	if drawVersions(d, x, page, set) then
		d.versions:ClearAllPoints()
		d.versions:SetPoint("TOPLEFT", host, "TOPLEFT", 0, -y)
		y = y + 22 + 8
	end

	local foot, worn, carried = 32, c.wears, 0
	local seen = not isPlain(c) -- whether there is something to show: jewelry has no look
	d.area:ClearAllPoints()
	d.model:ClearAllPoints()
	if set then
		d.area:Show()
		local column = drawRacks(d, c, v, page, y, foot, piece)
		d.model:SetPoint("TOPLEFT", host, "TOPLEFT", 0, -y)
		d.model:SetSize(math.max(1, width - column - 10), math.max(110, height - y - foot))
		if v then worn, carried = outfit(v, page.whole) end
		d.model.Wear(c.id, worn)
	else
		-- The weapon, and beside it a column with its quest chain and its sources.
		local chain = x and #x.chain > 0
		local listed = chain or piece ~= nil
		local column = listed and 250 or 0
		d.model:SetPoint("TOPLEFT", host, "TOPLEFT", 0, -y)
		d.model:SetSize(width - (listed and column + 10 or 0), math.max(110, height - y - foot))
		-- By itself when the client has a model for that (WeaponModels.lua), else in the hand of the bare character. Of two weapons that belong together, the one picked.
		local alone = piece and piece.item or c.item
		if not J.ShowWeapon(d.model, alone) then d.model.Wear(c.id, { alone }) end
		setShown(d.area, listed)
		if listed then
			d.area:SetPoint("TOPLEFT", host, "TOPLEFT", width - column, -(y - 6))
			d.area:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", -20, foot)
			d.width = column - 28 -- the area is placed only now
			if chain then drawChain(d, x, page) end
			drawSources(d, piece, page)
		end
	end
	d.dress:Set({ { "in", "In slots", "The character in what is in the slots." }, { "whole", "Full set", "The character in every piece, also those still to find." } }, page.whole and "whole" or "in")
	setShown(d.model, seen)
	setShown(d.dress, set and seen and v ~= nil)
	setShown(d.all, set and carried > 0)
	d.foot.Set(piece)
end

-- A card was picked, or its pieces came: another set of the room keeps the version on show; else it starts on the fullest one, of equal ones the one this character has most for.
local function startDetail(x, page)
	local c = page.picked
	local room = isSet(c) and table.concat({ c.group, c.place, c.part or classOf(c), c.lost and "U" or "" }, "/") or nil
	page.variant, page.item, page.part, page.sources = 1, nil, nil, nil
	if not x then return end
	if not room or room ~= page.room then page.room, page.level = room, nil end
	local most = -1
	for i, v in ipairs(x.variants) do
		local n = filled(v) * 100 + (v.itemLevel == page.level and 100000 or 0)
		for _, slot in ipairs(v.slots) do if select(2, slotPiece(slot)) == "have" then n = n + 1 end end
		if n > most then page.variant, most = i, n end
	end
	page.level = room and x.variants[page.variant] and x.variants[page.variant].itemLevel
end

-- What is known of a card, and of all that share its room, asked in one go.
local function loadRoom(c, done)
	local ids = {}
	for _, o in ipairs(isSet(c) and roommates(c) or { c }) do
		if not known[o.id] or known[o.id].stale then table.insert(ids, o == c and 1 or #ids + 1, o.id) end
	end
	if #ids == 0 then done(known[c.id]) return end
	loadCards(ids, function () done(known[c.id] or { variants = {}, chain = {}, kept = {} }) end)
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
				ofPart(J.OrderBy(J.FACETS.stage, groupNodes)),
				ofPart(J.OrderBy(J.FACETS.rarity, groupNodes)),
				ofPart(J.OrderBy(J.FACETS.expansion, groupNodes)),
			},
			keep = function (c) return J.InView(c, J.ViewFor(KEY)) end,
			count = counted,
		},
		switch = {
			choices = {
				{ "armor", "Armory", "What is worn: armor sets, jewelry, and heirlooms." },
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
			width = LIST_WIDTH, sort = sortCards, make = makeRow, draw = drawRow, gather = roomsOf, click = clickRow,
			head = {
				key = KEY, label = "Complete", had = "Last piece", tip = "By the piece of a card that was put in its slot last.",
			},
		},
		detail = {
			model = 150, build = buildPanel, draw = drawPanel, start = startDetail, default = firstCard,
			load = loadRoom,
		},
	})
	J.On("START_OVER", function ()
		wanted, wantedPart, armory.whole, armory.room, armory.level = nil, nil, nil, nil, nil
		part, left, saved().at = "armor", {}, {}
	end)
end

-- What the character carries changed: the slots of the card on screen follow.
J.On("BAGS", function ()
	forget()
	if not armory or not armory.picked or not armory.detail.frame:GetParent():IsVisible() then return end
	J.Debounce("tofu-gear-bags", 0.6, function () armory.Reload() end)
end)

J.On("CACHE_RESET", function () catalog, known, asked = nil, {}, {} end)

local gearPanel = Journal.TofuTab(KEY, {
	enabled = true,
	icon = "Interface\\Icons\\INV_Chest_Plate16",
	build = build,
	onShow = function (panel) if panel.Page then panel.Page.Open() end end,
})

-- Opens the tab on a group ("D", "R", "C", "J", "P", "N", "E", "A", "L", "B", "F", "W", "S", "H"), in the view it is in, and, optionally, a tier label.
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

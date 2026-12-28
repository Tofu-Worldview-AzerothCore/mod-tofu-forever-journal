-- Tofu Worldview fork: the Armory tab, named Gear until 2026-12-26 (its key, file names, and server prefix still are; batch dec18-journal, T4). Server prefix GEAR (src/JournalTofuGear.cpp).
--
-- Every dungeon set, raid tier set, PvP set by season, legendary, weapon of a raid's last boss, famous weapon, and heirloom, as cards: which pieces the characters of the view shown have collected (have now, or have had since install), where each piece comes from (the shared source lookup, W kind I), the tokens a piece is bought or turned in with, and for a legendary the quest chain that rewards it. A card's pieces can be tried on the model, and each says why it is collected: the final boss and famous weapons with words from the server (tools/build_armory_weapons.py), the others with their group's (why in GROUPS).
--
-- The page is core's catalog page (CorePage.lua): this file has the cards, their row, and their detail panel. Organize: source (the groups below, and their tiers), rarity, or expansion.
--
-- For other tabs: Journal.OpenGear(group, tier) opens the tab on a group ("D", "R", "P", "L", "B", "F", "H") and tier label; J.LoadGearCatalog(done) gives the catalog (the PvP tab's Gear section can list group "P" from it).

local J = Journal
local setShown = J.SetShown
local Unescape = J.Unescape
local band = bit.band

local LIST_WIDTH = 290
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

local function countIn(c, view)
	local n = c.counts and c.counts[view or J.ViewFor(KEY)]
	if n and n.slots then return n.have, n.slots end
	return c.have, c.slots
end
-- The newest piece the view's characters have of a card, { item, at }, or nil: what they had before the Journal kept count has no date.
local function newestOf(c, view)
	view = view or J.ViewFor(KEY)
	if view ~= "E" then return c.newest[view] end
	local h, a = c.newest.H, c.newest.A
	if h and a then return h.at >= a.at and h or a end
	return h or a
end
local function complete(c, view)
	local have, slots = countIn(c, view)
	return slots > 0 and have >= slots
end

-- The Filter's options.
local kinds = {}
for _, k in ipairs(KINDS) do
	-- A server older than the kinds sends none: its cards stay whatever is unticked.
	table.insert(kinds, { "kind" .. k.bit, k.many, function (c) return not c.kinds or band(c.kinds, k.bit) ~= 0 end })
end
J.UseFilter(KEY, {
	J.Filters.Progress(complete, { "complete", "Complete" }, { "notStarted", "Not started" }, { "started", "Started", function (c, view) return countIn(c, view) > 0 and not complete(c, view) end }),
	J.Filters.Locked(complete),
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
				variants = tonumber(r[10]) or 0, tier = text(r[11]), name = text(r[12]),
				counts = { E = { slots = tonumber(r[13]), have = tonumber(r[14]) }, H = { slots = tonumber(r[15]), have = tonumber(r[16]) }, A = { slots = tonumber(r[17]), have = tonumber(r[18]) } },
			}
			c.newest = {}
			table.insert(out.cards, c)
			out.byId[c.id] = c
		elseif r[1] == "N" then
			-- The newest piece the viewer, the Horde, or the Alliance has of a card, and when it was first had.
			local c, view = out.byId[tonumber(r[3]) or 0], tostring(r[2])
			if c then c.newest[view] = { item = tonumber(r[4]) or 0, at = tonumber(r[5]) or 0 } end
		end
	end
	return out
end

-- A card is also a core entry (CoreEntries.lua, Account-wide display): faction "A", "H", or nil, classMask, and era.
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
	J.ReportProgress(KEY, view, done, total, "Sets, weapons, and heirlooms with every piece collected, in every group. The characters of the view shown collect together.")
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
	if page.org.Row() == "all" or page.search:Text() ~= "" then table.insert(bits, c.tier) end
	for _, k in ipairs(KINDS) do if k.one and c.kinds and band(c.kinds, k.bit) ~= 0 then table.insert(bits, k.one) end end
	if c.variants > 1 then table.insert(bits, c.variants .. " versions") end
	b:Fill({ done = full, bright = not full and have > 0 and 0.8 or nil, name = c.name, color = full and { 0.4, 1, 0.4 } or nil, figure = have .. "/" .. slots, locked = J.StageLocked(c.era), desc = table.concat(bits, "  "), marks = c })
end

-- The buttons and rows of the detail panel.
local function buildDetail(d, page)
	d.variantButtons = d.Pool(function ()
		local b = J.CreateButton(d.content, "", 90, 20)
		b:SetScript("OnClick", function (self)
			page.variant, page.item = self.index, nil
			page.DrawDetail()
		end)
		return b
	end)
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

-- x: what GEARC answered about the card, nil until it is here.
local function drawDetail(d, c, x, page)
	local group = GROUP_OF[c.group]
	d.Line(c.name, 1, 0.82, 0, "GameFontNormalLarge")
	local info = { c.tier }
	for _, r in ipairs(J.Restrictions(c)) do if r.text ~= info[#info] then table.insert(info, r.text) end end
	d.Line(table.concat(info, "   "), 0.75, 0.75, 0.75)
	if J.StageLocked(c.era) then d.Line(J.LockLine(c.era), unpack(J.LOCK_LINE_COLOR)) end
	if not x then d.Note("Loading...") return end

	local width = d.width
	local function wearSet(model)
		model:Undress()
		local v = x.variants[page.variant]
		if not v then return end
		for _, slot in ipairs(v.slots) do
			local p = shownPiece(slot, playerClassMask())
			if p and slot.slot ~= 2 and slot.slot ~= 11 and slot.slot ~= 12 then model:TryOn("item:" .. p.item) end
		end
		model.dressed = c
	end
	if not x.variants[page.variant] then page.variant = 1 end
	local v = x.variants[page.variant]
	local why = J.NonEmpty(x.why) or group and group.why
	if why then
		d.Gap(2)
		d.Heading("Why it's collected")
		d.Line(why, 1, 1, 1)
		d.Gap(2)
	end
	if d.model.dressed ~= c or d.model.variant ~= page.variant then
		d.model.variant = page.variant
		J.ShowPlayer(d.model, "gear", wearSet)
	end

	-- the versions
	if #x.variants > 1 then
		d.Gap(2)
		local left = 0
		for i, vv in ipairs(x.variants) do
			local b = d.variantButtons:Get()
			b.index = i
			b:SetText((i == page.variant and "|cffffffff" or "|cffb0b0b0") .. (vv.label ~= "" and vv.label or ("Item level " .. vv.itemLevel)) .. "|r")
			b:SetWidth(math.max(70, b:GetFontString():GetStringWidth() + 20))
			if left + b:GetWidth() > width and left > 0 then left = 0 d.Gap(24) end
			d.Put(b, left)
			left = left + b:GetWidth() + 4
		end
		d.Gap(26)
	end

	-- the pieces
	if v then
		local have = 0
		for _, slot in ipairs(v.slots) do if slotHave(slot) then have = have + 1 end end
		d.Line(string.format("Collected %d of %d%s%s", have, #v.slots, v.itemLevel > 0 and ("   item level " .. v.itemLevel) or "", #x.variants == 1 and J.NonEmpty(v.label) and ("   " .. v.label) or ""), 0.85, 0.85, 0.85, "GameFontNormal")
		for _, slot in ipairs(v.slots) do
			local p = shownPiece(slot, playerClassMask())
			local b = d.pieceRows:Get()
			b.item = p.item
			d.Put(b, 0)
			b:SetWidth(width)
			local got = slotHave(slot)
			b.check:SetTexture(got and "Interface\\RaidFrame\\ReadyCheck-Ready" or "Interface\\RaidFrame\\ReadyCheck-NotReady")
			b.check:SetAlpha(got and 1 or 0.5)
			b.icon:SetTexture(J.ItemIcon(p.item))
			local label = coloredItem(p.item) .. "  |cff808080" .. (SLOT_NAMES[slot.slot] or "") .. "|r"
			if p.bits == 0 and #p.tokens == 0 then label = label .. "  |cff9d9d9d(no source on this realm)|r" end
			if #slot.pieces > 1 then label = label .. "  |cff808080+" .. (#slot.pieces - 1) .. " other " .. (#slot.pieces == 2 and "version" or "versions") .. "|r" end
			b.label:SetText(label)
			setShown(b.lock, J.StageLocked(p.era))
			setShown(b.selectedBg, page.item == p.item)
			d.Gap(PIECE_ROW)
		end
	end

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

	-- where the selected item comes from
	local item = page.item
	if not item and v and v.slots[1] then
		local p = shownPiece(v.slots[1], playerClassMask())
		item = p and p.item
	end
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
		if page.item == nil then d.Note("Click a piece to see where it comes from.") end
	end
end

-- A card was picked, or its pieces came: starts on the version the view's characters have the most of.
local function startDetail(x, page)
	page.variant, page.item, page.detail.model.dressed = 1, nil, nil
	local most = -1
	for i, v in ipairs(x and x.variants or {}) do
		local have = 0
		for _, slot in ipairs(v.slots) do if slotHave(slot) then have = have + 1 end end
		if have > most then page.variant, most = i, have end
	end
end

local function build(panel)
	J.CreateCatalogPage(panel, {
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
			width = LIST_WIDTH, draw = drawRow, sort = sortCards,
			head = {
				key = KEY, label = "Complete", title = "Recent pieces", tip = "By the newest piece a card has. The Journal starts counting the first time it sees a character: what it had before then is the oldest.",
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
					tip:AddLine("Collected on " .. J.FormatDate(n.at) .. ", for " .. c.name .. ".", 1, 1, 1)
					tip:AddLine("Click to show it.", 0.6, 0.8, 1)
				end,
			},
		},
		detail = {
			model = 250, build = buildDetail, draw = drawDetail, start = startDetail,
			load = function (c, done) loadCard(c.id, function (x) done(x or { variants = {}, chain = {} }) end) end,
			intro = function (c) return GROUP_OF[c.group].name, GROUP_OF[c.group].why end,
		},
	})
end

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

-- Tofu Worldview fork: Professions' Compendium (key profcatalog; Chris, 2026-12-26; claude/cj/professions.md): one of every trade good, each the real item in a slot of its own, on a map of how materials turn into each other. Server prefix CMP (src/JournalTofuCompendium.cpp, whose header has every message); the slots are the account's.
--
-- Left: a search box, Organize, and core's sidebar, by material or by level. Middle: a card per expansion (by level: per material), and one for what was never released, that folds. In it the map, read left to right, from low levels to high: everything that goes in, each in a slot of its own, an arrow, and what it is made into (Chris, 2026-12-29). An arrow shows its recipe and opens it. An item can stand in several places: all its slots are the same one, and it counts once. Items that give the same things, such as the herbs of one pigment, have a faint border around them and one arrow from their middle. What nothing leads to or from stands in rows under it. A search shows the slots it finds on every page. The levels under a name are those of the gear made from it (SetLevels in the rules).
--
-- Right: the item picked, with its slot as on the Collections pages (Chris, 2026-12-28): an item dragged onto it, or anywhere on the page, goes into its own slot, and a click on the filled slot takes it out. Under it, divided as the quest pane is (Chris, 2026-12-29): where to get it (CoreSources.lua), what it is made from, what it turns into (the server's TurnsInto says what does), and what it is a reagent for by profession, with how many of those recipes the account knows. Deposit spares puts in one of everything the page misses and the character has two of.

local J = Journal
local setShown = J.SetShown
local Unescape = J.Unescape

local KEY = "profcatalog"
local ALL = 0 -- every page

-- The pages and headings by the server's numbers (src/JournalTofuCompendiumRules.h).
local PAGES = {
	{ id = 1, name = "Ore and Bars", icon = "Interface\\Icons\\INV_Ingot_02" },
	{ id = 2, name = "Stone", icon = "Interface\\Icons\\INV_Stone_06" },
	{ id = 3, name = "Herbs and Inks", icon = "Interface\\Icons\\INV_Misc_Flower_02" },
	{ id = 4, name = "Cloth", icon = "Interface\\Icons\\INV_Fabric_Linen_01" },
	{ id = 5, name = "Leather", icon = "Interface\\Icons\\INV_Misc_LeatherScrap_03" },
	{ id = 6, name = "Raw Gems", icon = "Interface\\Icons\\INV_Misc_Gem_01" },
	{ id = 7, name = "Fish", icon = "Interface\\Icons\\INV_Misc_Fish_02" },
	{ id = 8, name = "Meat", icon = "Interface\\Icons\\INV_Misc_Food_14" },
	{ id = 9, name = "Elementals", icon = "Interface\\Icons\\Spell_Fire_Fire" },
	{ id = 10, name = "Enchanting", icon = "Interface\\Icons\\Trade_Engraving" },
	{ id = 11, name = "Parts", icon = "Interface\\Icons\\INV_Gizmo_02" },
}
-- By level: a page's id is BAND and the band's number, as the server's CMPA wants it. icon: the item whose icon it has.
local BAND = 100
local BANDS = {
	{ id = 1, name = "Levels 1 to 10", icon = 2840 },
	{ id = 2, name = "Levels 11 to 20", icon = 2841 },
	{ id = 3, name = "Levels 21 to 30", icon = 3575 },
	{ id = 4, name = "Levels 31 to 40", icon = 3859 },
	{ id = 5, name = "Levels 41 to 50", icon = 3860 },
	{ id = 6, name = "Levels 51 to 60", icon = 12359 },
	{ id = 7, name = "Levels 58 to 70", icon = 23445 },
	{ id = 8, name = "Levels 68 to 80", icon = 36916 },
	{ id = 0, name = "Any Level", icon = 814 },
}
-- The last is no expansion: trade goods Blizzard made and never released (NEVER_RELEASED in the rules), a card of their own at the end of a page, outside every count.
local EXPANSIONS = { "Classic", "The Burning Crusade", "Wrath of the Lich King", "|cffc08cffNever Released|r" }
local UNRELEASED = 4
-- The sections of a page's cards, in their order, by the server's group (Group in the rules): 0 is the page's main one. A page that is not here has none. "From vendors" stands only where a vendor sells every one of them.
local VENDORS = "  |cffb0b0b0from vendors|r"
local SECTIONS = {
	[2] = { { 0, "Stones and Grinding Stones" }, { 18, "Fluxes and Powders" } },
	[3] = { { 0, "Herbs, Pigments, and Inks" }, { 22, "Herbs That Can't Be Milled" }, { 10, "Vials" .. VENDORS }, { 11, "Vellum and Parchment" } },
	[4] = { { 0, "Cloth and Bolts" }, { 19, "Spider Silk" }, { 8, "Thread" .. VENDORS }, { 9, "Dyes and Bleach" } },
	[5] = { { 0, "Leather" }, { 5, "Hides" }, { 20, "Salts" }, { 6, "Scales" }, { 7, "Creature Parts" } },
	[6] = { { 0, "Gems" }, { 12, "Pearls" } },
	[7] = { { 0, "Fish" }, { 21, "Fish for Oils" }, { 13, "Clams and Clam Meat" } },
	[8] = { { 0, "Game Meat" }, { 23, "Birds and Bats" }, { 24, "Reptiles" }, { 25, "Murlocs, Crabs, and Turtles" }, { 26, "Spiders, Scorpids, and Worms" }, { 27, "Eggs" }, { 28, "Organs and Oddities" }, { 14, "Spices and Flour" .. VENDORS } },
	[9] = { { 0, "Elementals" }, { 15, "Orbs and Raid Materials" } },
	[10] = { { 1, "Dusts" }, { 2, "Essences" }, { 3, "Shards and Crystals" }, { 4, "Rods" } },
	[11] = { { 0, "Engineering Parts" }, { 16, "Blasting Powder" }, { 17, "Settings and Wire" } },
}
local SKILLS = { [129] = "First Aid", [164] = "Blacksmithing", [165] = "Leatherworking", [171] = "Alchemy", [185] = "Cooking", [186] = "Mining", [197] = "Tailoring", [202] = "Engineering", [333] = "Enchanting", [755] = "Jewelcrafting", [773] = "Inscription", [776] = "Runeforging" }
-- What a corpse is worked with, by skill line, and what that is called.

local SLOT_W, SLOT_H = J.SHELF_CELL_WIDTH, J.SHELF_CELL_HEIGHT -- a place of J.CreateShelfCell
local INSET = 10 -- from a card's side to its slots
local ARROW_W = 40
local CARD_W = 290
local MINI = 16
local GOLD, GREEN = { 1, 0.82, 0 }, { 0.3, 1, 0.3 }

-----------------------------------------
-- data

-- What is in the Compendium, the same for everyone; kept in JournalDB.tofuCompendium until the server's stamp changes.
local D
-- The account's slots, and what this character has for the empty ones.
local S = { filled = {}, held = {}, holders = {}, count = 0, at = nil, holdersAt = nil }

local function parse(rows)
	local d = { list = {}, byId = {}, children = {}, madeBy = {}, into = {}, gives = {}, givenBy = {} }
	local function add(t, key, value)
		t[key] = t[key] or {}
		table.insert(t[key], value)
	end
	for _, row in ipairs(rows) do
		local f = {}
		for part in row:gmatch("[^,]+") do table.insert(f, part) end
		if f[1] == "I" then
			local e = { id = tonumber(f[2]), page = tonumber(f[3]), expansion = tonumber(f[4]), group = tonumber(f[5]), quality = tonumber(f[6]), era = tonumber(f[7]), uses = tonumber(f[8]), parent = tonumber(f[9]), set = tonumber(f[10]), low = tonumber(f[11]) or 0, high = tonumber(f[12]) or 0, band = tonumber(f[13]) or 0, name = Unescape(f[14] or f[11] or "-") }
			table.insert(d.list, e)
			d.byId[e.id] = e
		elseif f[1] == "W" then
			local w = { via = f[2], skill = tonumber(f[3]), out = tonumber(f[4]), count = tonumber(f[5]), spell = tonumber(f[7]) or 0, parts = {}, turns = {} }
			for id, count in f[6]:gmatch("(%d+)%*(%d+)") do table.insert(w.parts, { id = tonumber(id), count = tonumber(count) }) end
			add(d.madeBy, w.out, w)
			-- Which of them turn into it; the others only go along, and list it under Reagent for.
			if f[8] then
				for id in f[8]:gmatch("%d+") do w.turns[tonumber(id)] = true end
			else
				for _, p in ipairs(w.parts) do w.turns[p.id] = true end
			end
			for _, p in ipairs(w.parts) do if w.turns[p.id] then add(d.into, p.id, w) end end
		elseif f[1] == "L" then
			local l = { via = f[2], from = tonumber(f[3]), out = {} }
			for id in f[4]:gmatch("%d+") do
				table.insert(l.out, tonumber(id))
				add(d.givenBy, tonumber(id), l)
			end
			d.gives[l.from] = l
		end
	end
	-- Rows go on through all levels by material. By level each range has a page: what is for other levels starts a row of its own there.
	for _, e in ipairs(d.list) do
		local parent = e.parent > 0 and d.byId[e.parent]
		if parent then
			add(d.children, parent.id, e)
			e.from = parent
		end
	end
	return d
end

-- Whether an item is on a page of the sidebar: a material's, a range of levels, or all.
local function on(e, page)
	if page == ALL then return true end
	if page >= BAND then return e.band == page - BAND end
	return e.page == page
end

local function levelText(e)
	if e.low == 0 then return nil end
	return e.low == e.high and ("level " .. e.low) or ("levels " .. e.low .. " to " .. e.high)
end

local function levelsUnder(e) return e.low > 0 and ("\n|cffb0b0b0(" .. (e.low == e.high and e.low or e.low .. "-" .. e.high) .. ")|r") or "" end

local function count(page)
	local done, total = 0, 0
	for _, e in ipairs(D and D.list or {}) do
		if e.expansion ~= UNRELEASED and on(e, page) then
			total = total + 1
			if S.filled[e.id] then done = done + 1 end
		end
	end
	return done, total
end

local function report()
	if not D then return end
	local done, total = count(ALL)
	Journal.SetTabProgress(KEY, done, total, "Trade goods in their slots. The slots are the account's: a trade good counts while one is in its slot, whoever put it in.")
end

-- What was never released stands under the filter every page has for what nobody can get.
local function neverReleased(e) return e.expansion == UNRELEASED end
J.UseFilter(KEY, { J.Filters.Unobtainable(function (e) return S.filled[e.id] and true or false end, neverReleased) })

local waiters
-- Asks for the account's slots, and for the items when the server's list is another one than the one kept; done(ok). Answers of the last seconds do, unless forced.
local function refresh(done, force)
	done = done or function () end
	if waiters then
		table.insert(waiters, done)
		return
	end
	if D and S.at and not force and GetTime() - S.at < 3 then done(true) return end
	waiters = { done }
	local function finish(ok)
		local list = waiters
		waiters = nil
		if ok then
			S.at = J.Now()
			report()
			J.Fire("TOFU_COMPENDIUM")
		end
		for _, fn in ipairs(list) do fn(ok) end
	end
	J.Request("CMPL", nil, function (result)
		if not result then finish(false) return end
		S.filled, S.held = {}, {}
		local me = UnitName("player")
		for _, r in ipairs(result.rows) do
			local id = tonumber(r[2])
			if r[1] == "F" then
				local by = Unescape(tostring(r[4] or "-"))
				S.filled[id] = { by = by, mine = by == me, at = tonumber(r[5]) or 0 }
			elseif r[1] == "H" then
				S.held[id] = { count = tonumber(r[3]) or 1, bank = r[4] == "K" }
			end
		end
		local stamp = tostring(result.meta[2] or "")
		local kept = JournalDB.tofuCompendium
		if D and D.stamp == stamp then finish(true) return end
		if kept and kept.stamp == stamp and kept.rows and #kept.rows > 0 then
			D = parse(kept.rows)
			D.stamp = stamp
			finish(true)
			return
		end
		J.Request("CMPI", nil, function (items)
			if not items or #items.rows == 0 then finish(false) return end
			local rows = {}
			for _, r in ipairs(items.rows) do table.insert(rows, r[1]) end
			D = parse(rows)
			D.stamp = stamp
			JournalDB.tofuCompendium = { stamp = stamp, rows = rows }
			finish(true)
		end, true)
	end)
end

-- Which other character has what is missing, at most once a minute.
local function refreshHolders()
	if S.holdersAt and GetTime() - S.holdersAt < 60 then return end
	S.holdersAt = GetTime()
	J.Request("CMPH", nil, function (result)
		if J.IsKept() then S.holdersAt = nil end
		if not result then S.holdersAt = nil return end
		S.holders = {}
		for _, r in ipairs(result.rows) do S.holders[tonumber(r[2])] = Unescape(tostring(r[3] or "-")) end
	end)
end

-----------------------------------------
-- putting in and taking out

local function complain(text) UIErrorsFrame:AddMessage(text, 1, 0.1, 0.1) end

-- Sends a command that answers ok or an error message.
local function act(command, fields, done)
	J.Request(command, fields, function (result, err)
		local ok = result and result.meta[2] == "ok"
		local message = result and Unescape(tostring(result.meta[3] or "-")) or ""
		if ok then
			PlaySound("igBackPackCoinSelect")
		else
			complain(message ~= "" and message or ("That didn't work" .. (err and (" (" .. err .. ")") or "") .. "."))
		end
		if done then done(ok, message) end
		refresh(nil, true)
	end)
end

local function putIn(id) act("CMPP", { tostring(id) }) end

-- What Deposit spares takes of a page: one of everything it misses that the character has two of or more, bags and bank together. The last one of anything goes in by hand alone (Chris, 2026-12-28).
local function spares(page)
	local out = {}
	for _, e in ipairs(D and D.list or {}) do
		local held = S.held[e.id]
		if held and held.count > 1 and not S.filled[e.id] and on(e, page) then table.insert(out, e) end
	end
	return out
end

local function deposit(page)
	refresh(function (ok)
		local list = ok and spares(page) or {}
		if #list == 0 then complain("You have no spares this page still needs.") return end
		act("CMPA", { tostring(page), "1" }, function (went)
			if not went then return end
			refresh(function ()
				local names = {}
				for _, e in ipairs(list) do if S.filled[e.id] then table.insert(names, e.name) end end
				if #names == 0 then return end
				local more = #names - 15
				J.Print("put " .. J.Number(#names) .. (#names == 1 and " item" or " items") .. " in the Compendium: " .. table.concat(names, ", ", 1, math.min(#names, 15)) .. (more > 0 and (", and " .. more .. " more") or "") .. ".")
			end, true)
		end)
	end, true)
end

-- The guild bank slot the cursor's item was picked up from, or nil when it came from elsewhere.
local guildFrom
if hooksecurefunc then
	hooksecurefunc("PickupContainerItem", function () guildFrom = nil end)
	hooksecurefunc("PickupInventoryItem", function () guildFrom = nil end)
	if PickupGuildBankItem then hooksecurefunc("PickupGuildBankItem", function (tab, slot) guildFrom = { tab = tab, slot = slot } end) end
end

-- An empty slot of an ordinary bag.
local function emptySlot()
	for bag = 0, NUM_BAG_SLOTS do
		local free, kind = GetContainerNumFreeSlots(bag)
		if (free or 0) > 0 and (kind or 0) == 0 then
			for slot = 1, GetContainerNumSlots(bag) do
				if not GetContainerItemLink(bag, slot) then return bag, slot end
			end
		end
	end
	return nil
end

-- One item out of a guild bank slot into the bags (the guild's permissions and limits apply), then into its slot here.
local function fromGuildBank(id, from)
	if not (GuildBankFrame and GuildBankFrame:IsShown()) then complain("Open the guild bank first.") return end
	local bag, slot = emptySlot()
	if not bag then complain("You need a free bag slot for a moment.") return end
	local before = GetItemCount(id) or 0
	-- The bank slot is locked for a moment after the item left the cursor.
	J.After(0.4, function ()
		local _, stack = GetGuildBankItemInfo(from.tab, from.slot)
		if (stack or 0) > 1 then SplitGuildBankItem(from.tab, from.slot, 1) else PickupGuildBankItem(from.tab, from.slot) end
		PickupContainerItem(bag, slot)
		local tries = 0
		local function look()
			tries = tries + 1
			if (GetItemCount(id) or 0) > before then
				act("CMPP", { tostring(id) })
			elseif tries < 10 then
				J.After(0.5, look)
			else
				ClearCursor()
				complain("It didn't come out of the guild bank (permissions, today's limit, or full bags).")
			end
		end
		J.After(0.5, look)
	end)
end

-- Puts the cursor's item in its slot, wherever on the page it was dropped; false when there is none.
local function drop()
	local id = J.CursorItem()
	if not id then return false end
	local from = guildFrom
	ClearCursor()
	if not D or not D.byId[id] then complain("That item has no slot in the Compendium.") return true end
	if S.filled[id] then complain("Its slot already holds one.") return true end
	if from then fromGuildBank(id, from) else putIn(id) end
	return true
end

-----------------------------------------
-- texts

local function itemName(id)
	local e = D.byId[id]
	return e and e.name or GetItemInfo(id) or ("item " .. id)
end

local function partsText(w)
	local parts = {}
	for _, p in ipairs(w.parts) do table.insert(parts, p.count .. " " .. itemName(p.id)) end
	return table.concat(parts, " + ") .. " = " .. w.count .. " " .. itemName(w.out)
end
local function wayText(w) return (w.via == "U" and "Combine" or w.via == "T" and "Transmute" or SKILLS[w.skill] or "Craft") .. ": " .. partsText(w) end

-- The way from an item to the one behind it, the one with the fewest other parts first.
local function wayBetween(from, to)
	local best
	for _, w in ipairs(D.madeBy[to] or {}) do
		for _, p in ipairs(w.parts) do
			if p.id == from and (not best or #w.parts < #best.parts) then best = w end
		end
	end
	return best
end

-- hint: what a click or a drag does.
local function slotTooltip(owner, e, hint)
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	GameTooltip:SetHyperlink("item:" .. e.id)
	local filled, held = S.filled[e.id], S.held[e.id]
	GameTooltip:AddLine(" ")
	if filled then
		local when = J.FormatDate(filled.at)
		GameTooltip:AddLine("In its slot, put in by " .. filled.by .. (when and (" on " .. when) or "") .. ".", GREEN[1], GREEN[2], GREEN[3], true)
	elseif held then
		GameTooltip:AddLine("Missing. You have " .. held.count .. (held.bank and ", in your bank" or "") .. ".", GOLD[1], GOLD[2], GOLD[3], true)
	else
		GameTooltip:AddLine("Missing." .. (S.holders[e.id] and (" " .. S.holders[e.id] .. " has one.") or ""), GOLD[1], GOLD[2], GOLD[3], true)
	end
	if e.expansion == UNRELEASED then GameTooltip:AddLine("Never released. It doesn't count toward the Compendium's total.", 0.75, 0.55, 1, true) end
	if levelText(e) then GameTooltip:AddLine("Used at " .. levelText(e) .. ".", 1, 1, 1, true) end
	J.AddLockLine(GameTooltip, e.era)
	if hint then GameTooltip:AddLine(hint, 0.6, 0.8, 1, true) end
	GameTooltip:Show()
end

-- Every item tooltip of a trade good says whether the Compendium still needs it.
local function itemTooltip(tip)
	if not D or not tip.GetItem or (tip.GetOwner and tip:GetOwner() and tip:GetOwner().compendium) then return end
	local _, link = tip:GetItem()
	local id = link and tonumber(link:match("item:(%d+)"))
	if not id or not D.byId[id] then return end
	if S.filled[id] then
		tip:AddLine("Compendium: in its slot", GREEN[1], GREEN[2], GREEN[3])
	elseif D.byId[id].expansion == UNRELEASED then
		tip:AddLine("Compendium: never released", 0.75, 0.55, 1)
	else
		tip:AddLine("Compendium: missing", GOLD[1], GOLD[2], GOLD[3])
	end
	local levels = levelText(D.byId[id])
	if levels then tip:AddLine("Used at " .. levels, 0.7, 0.7, 0.7) end
end
for _, tip in ipairs({ GameTooltip, ItemRefTooltip }) do
	if tip and tip.HookScript then tip:HookScript("OnTooltipSetItem", itemTooltip) end
end

-----------------------------------------
-- the page

J.RegisterViews(KEY, { E = true })
J.ProvideProgress(KEY, function (fresh) if fresh or not D then refresh() else report() end end)
-- For the tooltips, once the login's own requests are through.
J.On("READY", function () J.After(15, function () refresh() end) end)

local function build(panel)
	local page, picked, query = 1, nil, ""
	local draw, drawCard
	local body, side

	local shell = J.CreatePageBody(panel, { loading = "Loading the Compendium..." })
	body = shell.body
	local none = body:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	none:SetPoint("CENTER", body, "CENTER", (J.RAIL_WIDTH - CARD_W) / 2, 0) -- the middle of the map

	local left = J.CreateSide(body, J.RAIL_WIDTH)
	local search = J.CreateSearch(left, J.RAIL_WIDTH - 112, { delay = 0.2 })
	search:SetPoint("TOPLEFT", left, "TOPLEFT", 10, -5)
	J.SetTooltip(search, "Search every page by name")
	local area
	local rail = J.CreateRail(left, function (id)
		page, picked, query = id, nil, ""
		JournalCharDB.compendiumPage = id
		search:Clear()
		area:ScrollToTop()
		draw()
	end, { top = 30 })
	local function byLevel() return JournalCharDB.compendiumByLevel == true end
	local ORGANIZE = { { key = "material", name = "By material", tip = "A page for each kind of material." }, { key = "level", name = "By level", tip = "Everything that is used at the same levels, of every material. An item's levels are those of the gear made from it." } }
	local organize = J.CreateOrganize(left, 96, {
		orders = function () return ORGANIZE end,
		current = function () return byLevel() and "level" or "material" end,
		pick = function (key)
			local levels = key == "level"
			JournalCharDB.compendiumByLevel = levels
			-- On to the page of the item picked, or the first.
			page = levels and BAND + (picked and picked.band or 1) or picked and picked.page or 1
			JournalCharDB.compendiumPage = page
			area:ScrollToTop()
			draw()
		end,
	})
	organize:SetPoint("TOPRIGHT", left, "TOPRIGHT", 0, -3)

	local title = body:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	title:SetPoint("TOPLEFT", left, "TOPRIGHT", 12, -8)
	-- Right: the item picked.
	side = J.CreateInset(body)
	side:SetPoint("TOPRIGHT", body, "TOPRIGHT", 0, 0)
	side:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, 0)
	side:SetWidth(CARD_W)

	local all = J.CreateButton(body, "Deposit spares", 150, 22)
	all:SetPoint("TOPRIGHT", side, "TOPLEFT", -8, -5)
	all:SetScript("OnClick", function () deposit(page) end)
	J.SetTooltip(all, function (tip)
		tip:SetText("Deposit spares", 1, 0.82, 0)
		tip:AddLine("Puts in one of everything this page still misses and you have two or more of, bags and bank together, wherever you are. It never takes your last one: drag that in yourself.", 1, 1, 1, true)
		local list = spares(page)
		for i = 1, math.min(#list, 15) do tip:AddLine(list[i].name, J.QualityColor(list[i].quality)) end
		if #list > 15 then tip:AddLine("and " .. (#list - 15) .. " more", 0.7, 0.7, 0.7) end
	end, "ANCHOR_LEFT")

	area = J.CreateScrollArea(body)
	area:SetPoint("TOPLEFT", left, "TOPRIGHT", 10, -34)
	area:SetPoint("BOTTOMRIGHT", side, "BOTTOMLEFT", -28, 6)
	local content = area.content
	area:EnableMouse(true)
	area:SetScript("OnReceiveDrag", drop)
	area:SetScript("OnMouseUp", function () drop() end)

	-- One place: the slot with the item's name under it, as on the Collections pages.
	local slots = J.CreatePool(function ()
		local b = J.CreateShelfCell(content)
		b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		b.compendium = true
		b:SetScript("OnEnter", function (self) if self.entry then slotTooltip(self, self.entry, self.leads and "Click to open its own page." or "Click to show it at the right.") end end)
		b:SetScript("OnLeave", function () GameTooltip:Hide() end)
		b:SetScript("OnReceiveDrag", drop)
		b:SetScript("OnClick", function (self)
			local e = self.entry
			if not e or drop() then return end
			if IsModifiedClick() and J.HandleItemClick(e.id, e.name, e.quality) then return end
			if self.leads then -- an item of another page, at the start of a row
				J.Step(rail.pick, e)
			else
				J.Step(function () picked = e draw() end)
			end
		end)
		return b
	end)
	-- What a section is remembered by when folded: its card's key and its group.
	local function sectionKey(card, group) return card .. ":" .. group end
	rail.pick = function (e)
		page, picked, query = byLevel() and BAND + e.band or e.page, e, ""
		local closed = JournalCharDB.compendiumClosed
		if closed then
			local card = byLevel() and e.expansion ~= UNRELEASED and "page" .. e.page or "expansion" .. e.expansion
			closed[card], closed[sectionKey(card, e.group)] = nil, nil
		end
		JournalCharDB.compendiumPage = page
		search:SetText("")
		area:ScrollToTop()
		draw()
	end

	-- A line with a point: how what is before it becomes what is behind it. A click opens the recipe.
	local arrows = J.CreatePool(function ()
		local f = CreateFrame("Button", nil, content)
		f:SetSize(ARROW_W, 54) -- its middle is that of the slots beside it
		f.line = f:CreateTexture(nil, "ARTWORK")
		f.line:SetTexture(1, 0.82, 0, 0.6)
		f.line:SetHeight(2)
		f.line:SetPoint("LEFT", f, "LEFT", 2, 0)
		f.line:SetPoint("RIGHT", f, "RIGHT", -14, 0)
		f.point = f:CreateTexture(nil, "ARTWORK")
		f.point:SetSize(J.CARET_SIZE, J.CARET_SIZE)
		f.point:SetPoint("RIGHT", f, "RIGHT", -3, 0)
		J.SetCaret(f.point, false)
		J.CreateHighlight(f, 0.3)
		J.SetTooltip(f, function (tip)
			local w = f.way
			if not w or w.spell == 0 then tip:SetText(f.text or "", 1, 1, 1, 1, true) return end
			tip:SetHyperlink("enchant:" .. w.spell)
			tip:AddLine("Click to open the recipe.", 0.6, 0.8, 1)
		end)
		f:SetScript("OnClick", function (self) if self.way and self.way.spell > 0 then Journal.OpenRecipe(self.way.skill, self.way.spell) end end)
		return f
	end)
	-- Between two slots that go in together.
	local pluses = J.CreatePool(function ()
		local f = CreateFrame("Frame", nil, content)
		f:SetSize(12, 14)
		f.plus = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
		f.plus:SetPoint("CENTER", f, "CENTER", 0, 0)
		f.plus:SetText("+")
		return f
	end)

	-- Which cards and sections are folded, by key ("expansion1", "page1", "expansion1:13").
	local function isOpen(key) return not (key and JournalCharDB.compendiumClosed and JournalCharDB.compendiumClosed[key]) end
	local function flip(key)
		local closed = JournalCharDB.compendiumClosed or {}
		JournalCharDB.compendiumClosed = closed
		closed[key] = not closed[key] or nil
		draw()
	end
	local function fold(key)
		PlaySound("igMainMenuOptionCheckBoxOn")
		flip(key)
	end
	local bars = J.CreatePool(function ()
		local b = J.CreateSectionBar(content, function (self) if not drop() then flip(self.key) end end)
		b:SetScript("OnReceiveDrag", drop)
		return b
	end)

	-- Around the items that give the same things.
	local frames = J.CreatePool(function ()
		local f = J.CreateCard(content)
		f:SetBackdropColor(0.5, 0.45, 0.3, 0.06)
		f:SetBackdropBorderColor(0.6, 0.5, 0.3, 0.45)
		return f
	end)

	-- A card: an expansion, or by level a material, with its count; a click on its head folds it.
	local boxes = J.CreatePool(function ()
		local f = CreateFrame("Frame", nil, content)
		J.SetBox(f, 14, 3, { 0.06, 0.05, 0.04, 0.6 }, { 0.6, 0.5, 0.2, 0.9 }, { bgFile = "Interface\\ChatFrame\\ChatFrameBackground", tile = true, tileSize = 16 })
		local head = CreateFrame("Button", nil, f)
		f.head = head
		head:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -4)
		head:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)
		head:SetHeight(22)
		head.caret = head:CreateTexture(nil, "ARTWORK")
		head.caret:SetSize(J.CARET_SIZE, J.CARET_SIZE)
		head.caret:SetPoint("LEFT", head, "LEFT", 5, 0)
		head.text = head:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		head.count = head:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		head.count:SetPoint("RIGHT", head, "RIGHT", -8, 0)
		J.CreateHighlight(head)
		head:SetScript("OnReceiveDrag", drop)
		head:SetScript("OnClick", function (self)
			if drop() or not self.key then return end
			fold(self.key)
		end)
		return f
	end)

	local function filledOf(list)
		local n = 0
		for _, e in ipairs(list) do if S.filled[e.id] then n = n + 1 end end
		return n
	end

	-- Draws a card at y with what fill(y) draws in it (it returns the y under that); key: what it is remembered by when folded, nil for one that doesn't fold. Returns the y for the next one.
	local function box(key, name, list, y, fill)
		local f = boxes:Get()
		f:ClearAllPoints()
		f:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
		f:SetPoint("RIGHT", content, "RIGHT", -2, 0)
		f:SetFrameLevel(content:GetFrameLevel() + 1)
		f.head:SetFrameLevel(content:GetFrameLevel() + 3)
		local open = isOpen(key)
		f.head.key = key
		setShown(f.head.caret, key)
		J.SetCaret(f.head.caret, open)
		f.head.text:ClearAllPoints()
		f.head.text:SetPoint("LEFT", f.head, "LEFT", key and 9 + J.CARET_SIZE or 6, 0)
		f.head.text:SetText(name)
		f.head.count:SetText(key and J.Count(filledOf(list), #list) or tostring(#list))
		local bottom = open and fill(y + 32) + 4 or y + 30
		f:SetHeight(bottom - y)
		return bottom + 8
	end

	local measuring = false -- true: nothing is drawn, only the height is worked out
	-- leads: the item belongs to another page and only starts a row here.
	local function slot(e, x, y, leads)
		if measuring then return end
		local b = slots:Get()
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", content, "TOPLEFT", INSET + x, -y)
		b:SetFrameLevel(content:GetFrameLevel() + 3)
		b.entry, b.leads = e, leads
		local filled, held = S.filled[e.id], S.held[e.id]
		b:Look({ icon = J.ItemIcon(e.id), state = filled and "in" or held and "have" or nil, name = e.name .. levelsUnder(e), quality = e.quality, bright = filled ~= nil, locked = not filled and J.StageLocked(e.era), picked = picked == e and not leads })
	end

	-- way: the recipe it stands for; text: what its hover says when it stands for none.
	local function arrow(x, y, text, way)
		if measuring then return end
		local f = arrows:Get()
		f:ClearAllPoints()
		f:SetPoint("TOPLEFT", content, "TOPLEFT", INSET + x, -y)
		f:SetFrameLevel(content:GetFrameLevel() + 3)
		f.text, f.way = text, way
	end

	-- What goes into an item, each in a slot of its own, from x on: first the one the row comes from, drawn already when there. In several lines where one has no room. Returns the x and y the arrow stands at.
	local left, right = 0, 0 -- where a line starts that has no room in its own, and how far one may go
	local function inputs(from, w, x, y, there)
		local start, at = x, x
		local function put(e)
			if at > start and at + SLOT_W + ARROW_W + SLOT_W > right then at, y = start, y + SLOT_H end
			if e ~= from or not there then slot(e, at, y, not on(e, page)) end
			if e ~= from and not measuring then
				local plus = pluses:Get()
				plus:ClearAllPoints()
				plus:SetPoint("TOPLEFT", content, "TOPLEFT", INSET + at - 8, -(y + 20))
				plus:SetFrameLevel(content:GetFrameLevel() + 5)
			end
			at = at + SLOT_W
		end
		put(from)
		for _, p in ipairs(w and w.parts or {}) do if p.id ~= from.id and D.byId[p.id] then put(D.byId[p.id]) end end
		return at, y
	end

	-- What a row goes on to: by level only what is for the same levels.
	local function behind(e)
		local out = {}
		for _, kid in ipairs(D.children[e.id] or {}) do if not byLevel() or kid.band == e.band then table.insert(out, kid) end end
		return out
	end

	-- An item with everything behind it; returns the y under them. Each thing made from it has a line: all that goes in, an arrow, and what comes out. A line with no room goes on in the next, from the left.
	local function chain(e, x, y)
		slot(e, x, y)
		local kids = behind(e)
		if #kids == 0 then return y + SLOT_H end
		local first = true
		for _, kid in ipairs(kids) do
			local w = wayBetween(e.id, kid.id)
			local from, there = x, first
			if x + (w and #w.parts or 1) * SLOT_W + ARROW_W + SLOT_W > right then
				from, there = left, first and x == left
				if first and x > left then y = y + SLOT_H end
			end
			local ax, ay = inputs(e, w, from, y, there)
			arrow(ax, ay, w and wayText(w) or "", w)
			y = chain(kid, ax + ARROW_W, ay)
			first = false
		end
		return y
	end

	-- Items in lines of n from x on.
	local function grid(list, x, y, n)
		for i, e in ipairs(list) do slot(e, x + ((i - 1) % n) * SLOT_W, y + math.floor((i - 1) / n) * SLOT_H) end
		return y + math.ceil(#list / n) * SLOT_H
	end

	-- What starts rows here, from low levels to high: the ones with something behind them as rows, the others together.
	local function rows(list, column, x, y, n)
		local loose, order = {}, {}
		for i, e in ipairs(list) do order[i] = { e = e, at = i, low = e.low > 0 and e.low or 999 } end
		table.sort(order, function (a, b) if a.low ~= b.low then return a.low < b.low end return a.at < b.at end)
		for _, o in ipairs(order) do
			local e = o.e
			if e.from and column == 1 then
				local w = wayBetween(e.from.id, e.id)
				local ax, ay = inputs(e.from, w, x, y)
				arrow(ax, ay, w and wayText(w) or "", w)
				y = chain(e, ax + ARROW_W, ay)
			elseif #behind(e) > 0 then y = chain(e, x, y) else table.insert(loose, e) end
		end
		return grid(loose, x, y, n)
	end

	-- Several items that give the same things: a faint border around them, one arrow from their middle, and what comes out at the right (after(x, y) draws it and returns the y under it), each half in the middle of the other.
	local PAD = 6
	local function group(list, n, text, after, y, alone, leads)
		local x = n * SLOT_W + PAD + ARROW_W
		local high = math.ceil(#list / n) * SLOT_H
		left = x
		measuring = true
		local out = alone and 0 or after(x, 0)
		measuring = false
		local tall = math.max(high, out)
		local top = y + PAD + math.floor((tall - high) / 2)
		local f = frames:Get()
		f:ClearAllPoints()
		f:SetPoint("TOPLEFT", content, "TOPLEFT", INSET - PAD, PAD - top)
		f:SetSize(math.min(n, #list) * SLOT_W + PAD, high + PAD)
		f:SetFrameLevel(content:GetFrameLevel() + 2)
		for i, e in ipairs(list) do slot(e, ((i - 1) % n) * SLOT_W, top + math.floor((i - 1) / n) * SLOT_H, leads) end
		if not alone then
			arrow(n * SLOT_W + PAD, y + PAD + math.floor((tall - SLOT_H) / 2), text)
			after(x, y + PAD + math.floor((tall - out) / 2))
		end
		left = 0
		return y + tall + 2 * PAD
	end

	-- What milling or prospecting gives: the herbs, or the ore, and behind them their pigments or gems.
	local function yields(set, list, y, wide)
		local from, out = {}, {}
		for _, e in ipairs(list) do table.insert(D.gives[e.id] and D.gives[e.id].via == "M" and from or out, e) end
		if #from == 0 then
			local ore = D.byId[set]
			if not ore or not D.gives[set] then return rows(out, 1, 0, y, wide) end
			return group({ ore }, 1, "Prospecting: 5 " .. ore.name, function (x, top) return rows(out, 2, x, top, wide - 2) end, y, false, true)
		end
		return group(from, 2, "Milling: 5 of any of these herbs", function (x, top) return rows(out, 3, x, top, 1) end, y, #out == 0)
	end

	local function section(list, y, wide)
		right = wide * SLOT_W
		local sets, order, rest = {}, {}, {}
		for _, e in ipairs(list) do
			if e.from and (not byLevel() or e.from.band == e.band) then -- its row draws it
			elseif e.set > 0 then
				if not sets[e.set] then
					sets[e.set] = {}
					table.insert(order, e.set)
				end
				table.insert(sets[e.set], e)
			else
				table.insert(rest, e)
			end
		end
		for _, set in ipairs(order) do y = yields(set, sets[set], y, wide) + 8 end
		return rows(rest, 1, 0, y, wide)
	end

	-- What a card of one material holds: a section for each kind of thing in it, or none when all are of one kind. key: the card's.
	local function sections(key, list, y, wide)
		local names = SECTIONS[list[1].page] or {}
		local of, kinds = {}, 0
		for _, s in ipairs(names) do of[s[1]] = {} end
		for _, e in ipairs(list) do
			local into = of[e.group] or names[1] and of[names[1][1]] -- a group this addon doesn't know yet: the first
			if not into then return section(list, y, wide) end
			if #into == 0 then kinds = kinds + 1 end
			table.insert(into, e)
		end
		if kinds < 2 then return section(list, y, wide) end
		for _, s in ipairs(names) do
			local part = of[s[1]]
			if #part > 0 then
				local b = bars:Get()
				b.key = sectionKey(key, s[1])
				b:ClearAllPoints()
				b:SetPoint("TOPLEFT", content, "TOPLEFT", 6, -y)
				b:SetPoint("RIGHT", content, "RIGHT", -8, 0)
				b:SetFrameLevel(content:GetFrameLevel() + 3)
				b:Set(s[2], J.Count(filledOf(part), #part), isOpen(b.key))
				y = y + J.SECTION_BAR + 6
				if isOpen(b.key) then y = section(part, y, wide) + 4 end
			end
		end
		return y
	end

	-- The item picked: its slot, its name and state, and a list under them.
	local head = CreateFrame("Frame", nil, side)
	head:SetPoint("TOPLEFT", side, "TOPLEFT", 12, -12)
	head:SetPoint("BOTTOMRIGHT", side, "BOTTOMRIGHT", -12, 10)
	local big = J.CreateItemSlot(head, 48)
	big:SetPoint("TOPLEFT", head, "TOPLEFT", 0, 0)
	big.compendium = true
	big:RegisterForDrag("LeftButton")
	big:SetScript("OnDragStart", function ()
		local bag, from = J.FindInBags(picked.id)
		if bag then PickupContainerItem(bag, from) end
	end)
	big:SetScript("OnReceiveDrag", drop)
	big:SetScript("OnClick", function ()
		if drop() or (IsModifiedClick() and J.HandleItemClick(picked.id, picked.name, picked.quality)) then return end
		if S.filled[picked.id] then act("CMPW", { tostring(picked.id) }) end
	end)
	big:SetScript("OnEnter", function (self) slotTooltip(self, picked, S.filled[picked.id] and "Click to take it out into your bags. It stops counting." or "Drag one here from your bags, your bank, or the guild bank. It stays here for the whole account, and any of your characters can take it out.") end)
	big:SetScript("OnLeave", function () GameTooltip:Hide() end)
	local cardName = head:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	cardName:SetPoint("TOPLEFT", big, "TOPRIGHT", 10, -2)
	cardName:SetPoint("RIGHT", head, "RIGHT", 0, 0)
	cardName:SetJustifyH("LEFT")
	local cardState = head:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	cardState:SetPoint("TOPLEFT", cardName, "BOTTOMLEFT", 0, -3)
	cardState:SetPoint("RIGHT", head, "RIGHT", 0, 0)
	cardState:SetJustifyH("LEFT")
	local nothing = side:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	nothing:SetPoint("TOPLEFT", side, "TOPLEFT", 16, -16)
	nothing:SetPoint("RIGHT", side, "RIGHT", -16, 0)
	nothing:SetJustifyH("LEFT")
	nothing:SetSpacing(3)
	nothing:SetText("One of every trade good, each in a slot of its own.\n\nClick an item to see its slot, the recipes it belongs to, and where to get it. Drag an item anywhere onto this page to put it in.")
	local cardArea = J.CreateScrollArea(head)
	local dividers = J.CreateDividers(cardArea.content)
	cardArea:SetPoint("BOTTOMRIGHT", head, "BOTTOMRIGHT", -20, 0)
	local lines = J.CreatePool(function ()
		local f = CreateFrame("Button", nil, cardArea.content)
		f.icon = f:CreateTexture(nil, "ARTWORK")
		f.icon:SetSize(16, 16)
		f.text = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		f.text:SetJustifyH("LEFT")
		f.side = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		f.side:SetPoint("TOPRIGHT", f, "TOPRIGHT", -2, -2)
		f.caret = f:CreateTexture(nil, "ARTWORK")
		f.caret:SetSize(J.CARET_SIZE, J.CARET_SIZE)
		f.caret:SetPoint("TOPLEFT", f, "TOPLEFT", 2, -3)
		J.CreateHighlight(f)
		return f
	end)
	local cardY = 0
	local LINE_W = CARD_W - 52
	-- The heading of a division, as the quest pane has them.
	local function divide(text) cardY = dividers:Put(text, cardY, LINE_W) end
	-- opts: gap, icon, indent, side (at the right), fold (true or false: open or not), link (blue, a click goes somewhere), gray, click, tip (a text, or a function that fills the hover)
	local function line(text, opts)
		opts = opts or {}
		local f = lines:Get()
		f:ClearAllPoints()
		cardY = cardY + (opts.gap or 0)
		f:SetPoint("TOPLEFT", cardArea.content, "TOPLEFT", 0, -cardY)
		local at = opts.indent or 0
		local caret = opts.fold ~= nil and J.CARET_SIZE + 4 or 0
		local x = at + (opts.icon and caret + MINI + 6 or caret > 0 and caret + 2 or 4)
		f.icon:SetTexture(opts.icon)
		f.icon:SetDesaturated(opts.gray or false)
		f.icon:SetPoint("TOPLEFT", f, "TOPLEFT", at + caret + 2, -1)
		setShown(f.icon, opts.icon ~= nil)
		setShown(f.caret, opts.fold ~= nil)
		if opts.fold ~= nil then J.SetCaret(f.caret, opts.fold) end
		f.side:SetText(opts.side or "")
		f.text:ClearAllPoints()
		f.text:SetPoint("TOPLEFT", f, "TOPLEFT", x, -2)
		if opts.gray then f.text:SetTextColor(0.55, 0.55, 0.55) elseif opts.link then f.text:SetTextColor(0.5, 0.75, 1) else f.text:SetTextColor(1, 1, 1) end
		f.side:SetTextColor(opts.gray and 0.55 or 1, opts.gray and 0.55 or 1, opts.gray and 0.55 or 1)
		f.text:SetWidth(LINE_W - x - (opts.side and (f.side:GetStringWidth() or 0) + 6 or 0))
		f.text:SetText(text)
		local h = math.max(opts.icon and 19 or 0, (f.text:GetStringHeight() or 12) + 4)
		f:SetSize(LINE_W, h)
		f:EnableMouse(opts.click ~= nil or opts.tip ~= nil)
		f:SetScript("OnClick", opts.click)
		if opts.tip then
			J.SetTooltip(f, opts.tip, "ANCHOR_LEFT")
		else
			f:SetScript("OnEnter", nil)
			f:SetScript("OnLeave", nil)
		end
		cardY = cardY + h
	end

	-- A link to another item of the Compendium: its page, with it picked.
	local function link(id, text, indent)
		local e = D.byId[id]
		line(text or itemName(id), { indent = indent, icon = J.ItemIcon(id), link = e ~= nil, tip = function (tip) tip:SetHyperlink("item:" .. id) if e then tip:AddLine("Click to open it here.", 0.6, 0.8, 1) end end, click = e and function ()
			J.RememberPlace(KEY)
			rail.pick(e)
		end })
	end

	-- A link to a recipe on its own page of Professions.
	local function recipe(skill, spell, made, opts)
		opts.icon = made and made > 0 and J.ItemIcon(made) or "Interface\\Icons\\INV_Scroll_03"
		opts.link = true
		opts.tip = function (tip)
			tip:SetHyperlink("enchant:" .. spell)
			if opts.known then
				tip:AddLine("Known by " .. opts.known .. ".", GREEN[1], GREEN[2], GREEN[3], true)
			elseif opts.gray then
				tip:AddLine("None of your characters knows it.", 0.7, 0.7, 0.7, true)
			end
			tip:AddLine("Click to open the recipe.", 0.6, 0.8, 1)
		end
		opts.click = function () Journal.OpenRecipe(skill, spell) end
		line(GetSpellInfo(spell) or (made and made > 0 and itemName(made)) or ("Recipe " .. spell), opts)
	end

	-- One way between trade goods: its recipe, and under it what goes in and comes out. of: the item shown, which needs no link to itself.
	local function way(w, of)
		if w.spell > 0 then recipe(w.skill, w.spell, w.out, { side = SKILLS[w.skill] }) else line("Combine", { icon = J.ItemIcon(w.out) }) end
		line(partsText(w), { indent = MINI + 6 })
		for _, p in ipairs(w.parts) do if p.id ~= of then link(p.id, nil, MINI + 6) end end
		if w.out ~= of then link(w.out, nil, MINI + 6) end
	end

	-- What an item is a reagent for, by profession: the one with the most recipes first, with how many of them the account knows. Each opens into its recipes; what is open stays open for the next item.
	local usesOf, openUses = {}, {} -- item -> { at, rows }, the CMPU rows; skill -> true
	local function knownBy(r)
		local names = Unescape(tostring(r[7] or "-"))
		return names ~= "" and (names:gsub("/", ", ")) or nil
	end
	local function reagentFor(e, redraw)
		local list = usesOf[e.id] and usesOf[e.id].rows
		if not list then
			divide("REAGENT FOR")
			line("Loading...")
			return
		end
		local bySkill, order, all = {}, {}, 0
		for _, r in ipairs(list) do
			local skill = tonumber(r[2]) or 0
			if not bySkill[skill] then
				bySkill[skill] = { known = 0 }
				table.insert(order, skill)
			end
			table.insert(bySkill[skill], r)
			if knownBy(r) then
				bySkill[skill].known = bySkill[skill].known + 1
				all = all + 1
			end
		end
		divide("REAGENT FOR   |cffffffff" .. J.Count(all, #list) .. "|r")
		table.sort(order, function (a, b) if #bySkill[a] ~= #bySkill[b] then return #bySkill[a] > #bySkill[b] end return a < b end)
		for _, skill in ipairs(order) do
			line(SKILLS[skill] or "Other", { fold = openUses[skill] == true, side = J.Count(bySkill[skill].known, #bySkill[skill]), tip = "How many of these recipes the characters of your account know, all of them together.", click = function ()
				PlaySound("igMainMenuOptionCheckBoxOn")
				openUses[skill] = not openUses[skill] or nil
				redraw()
			end })
			if openUses[skill] then
				for _, r in ipairs(bySkill[skill]) do
					local known = knownBy(r)
					recipe(skill, tonumber(r[3]) or 0, tonumber(r[4]) or 0, { indent = 14, side = "x" .. (tonumber(r[5]) or 1), known = known, gray = not known })
				end
			end
		end
	end

	local cardFor, cardShows = 0, nil
	local otherSources, nearOf, folds = {}, {}, {} -- item -> the CMPS rows, for the session; item -> its sources as last heard; what is open under Where to get it
	drawCard = function ()
		local e = picked
		setShown(head, e)
		setShown(nothing, not e)
		cardFor = cardFor + 1
		if not e then cardShows = nil return end
		local token = cardFor
		local filled, held = S.filled[e.id], S.held[e.id]
		big:Set(J.ItemIcon(e.id), filled and "in" or held and "have" or nil)
		cardName:SetText(e.name)
		cardName:SetTextColor(J.QualityColor(e.quality))
		local state
		if filled then
			local when = J.FormatDate(filled.at)
			state = "|cff40ff40In its slot.|r Put in by " .. filled.by .. (when and (" on " .. when) or "") .. "."
		elseif held then
			state = "|cffffd200Missing.|r You have " .. held.count .. (held.bank and ", in your bank." or ": drag one here.")
		else
			state = "|cffffd200Missing.|r" .. (S.holders[e.id] and (" " .. S.holders[e.id] .. " has one.") or "")
		end
		if e.expansion == UNRELEASED then state = state .. " |cffc08cffNever released.|r" end
		if levelText(e) then state = state .. " Used at " .. levelText(e) .. "." end
		if J.StageLocked(e.era) then state = state .. " |cffff4040" .. J.EraName(e.era) .. "|r" end
		cardState:SetText(state)
		cardArea:ClearAllPoints()
		cardArea:SetPoint("TOPLEFT", head, "TOPLEFT", 0, -math.max(54, (cardName:GetStringHeight() or 0) + (cardState:GetStringHeight() or 0) + 12))
		cardArea:SetPoint("BOTTOMRIGHT", head, "BOTTOMRIGHT", -20, 0)
		if cardShows ~= e.id then folds.all = nil end

		local sources, extra = nearOf[e.id], otherSources[e.id]
		local made, by, into, gives = D.madeBy[e.id], D.givenBy[e.id], D.into[e.id], D.gives[e.id]
		local redraw
		local function whereFrom()
			divide("WHERE TO GET IT")
			if not sources or not extra then line("Loading...") return end
			local any = false
			for _, r in ipairs(extra) do
				if r[1] == "D" then
					any = true
					local quality = tonumber(r[2]) or 2
					line("Disenchant " .. (_G["ITEM_QUALITY" .. quality .. "_DESC"] or "") .. " armor and weapons, item level " .. (r[3] == r[4] and r[3] or (r[3] .. " to " .. r[4])) .. ".", { icon = "Interface\\Icons\\INV_Enchant_Disenchant" })
				end
			end
			local list = {}
			for _, src in ipairs(sources) do if src.kind ~= "C" then table.insert(list, src) end end -- the recipes are under Made from
			for _, l in ipairs(J.SourceLines(J.GroupSources(list, "I", e.id), folds, redraw)) do
				any = true
				if l.head then
					line(l.text, { icon = l.icon, indent = 14 * l.depth, side = l.side, fold = l.fold, click = l.click })
				elseif l.more then
					line("|cffffd200" .. l.text .. "|r", { indent = 14 * l.depth, click = l.click })
				else
					line(l.text .. (l.detail and ("\n|cffb0b0b0" .. l.detail .. "|r") or ""), { icon = l.loose and l.icon or nil, indent = 14 * l.depth, fold = l.fold, side = l.side, link = l.click ~= nil and l.fold == nil, tip = l.tip, click = l.click })
				end
			end
			if not any then line((made or by) and "Only as below." or e.expansion == UNRELEASED and "Blizzard made it and never released it. No creature, vendor, quest, or recipe gives it." or "No source found.") end
		end
		redraw = function ()
			if token ~= cardFor then return end
			lines:Reset()
			dividers:Reset()
			cardY = 0
			whereFrom()
			if made or by then
				divide("MADE FROM")
				for _, w in ipairs(made or {}) do way(w, e.id) end
				for _, l in ipairs(by or {}) do link(l.from, (l.via == "M" and "Milling: " or "Prospecting: ") .. itemName(l.from)) end
			end
			if into or gives then
				divide("TURNS INTO")
				for _, w in ipairs(into or {}) do way(w, e.id) end
				for _, id in ipairs(gives and gives.out or {}) do link(id, (gives.via == "M" and "Milling: " or "Prospecting: ") .. itemName(id)) end
			end
			if e.uses > 0 then reagentFor(e, function () redraw() end) end
			cardArea:SetContentHeight(cardY)
		end
		redraw()
		if cardShows ~= e.id then cardArea:ScrollToTop() end
		cardShows = e.id

		-- Who knows a recipe changes: asked again after a while, with the last answer shown until then.
		if e.uses > 0 and (not usesOf[e.id] or GetTime() - usesOf[e.id].at > 30) then
			J.Request("CMPU", { tostring(e.id) }, function (result)
				if not result then return end
				usesOf[e.id] = { at = GetTime(), rows = result.rows }
				redraw()
			end)
		end
		J.LoadSourcesNear("I", e.id, function (list)
			sources = list or sources or {}
			nearOf[e.id] = list or nearOf[e.id]
			redraw()
		end)
		if not extra then
			J.Request("CMPS", { tostring(e.id) }, function (result)
				if result then otherSources[e.id] = result.rows end
				extra = result and result.rows or {}
				redraw()
			end)
		end
	end

	local function railTree()
		local tree = {}
		for _, p in ipairs(byLevel() and BANDS or PAGES) do
			local id = byLevel() and BAND + p.id or p.id
			local d, t = count(id)
			if t > 0 then table.insert(tree, { id = id, name = p.name, icon = type(p.icon) == "number" and J.ItemIcon(p.icon) or p.icon, done = d, total = t }) end
		end
		return tree
	end

	draw = function ()
		if not D then return end
		slots:Reset() arrows:Reset() pluses:Reset() boxes:Reset() bars:Reset() frames:Reset()
		local searching = #query >= 2
		local passes = J.FilterTest(KEY)
		rail:Set(railTree(), not searching and page or nil)
		local ready = #spares(page)
		all:SetText(ready > 0 and ("Deposit spares (" .. ready .. ")") or "Deposit spares")
		J.SetEnabled(all, ready > 0)
		setShown(all, not searching)
		local wide = area:GetWidth() or 0
		local width = wide < 2 * SLOT_W and 6 or math.floor((wide - 2 * INSET) / SLOT_W) -- before the first layout: what the window has room for
		local y = 0
		if searching then
			local found = 0
			for _, p in ipairs(PAGES) do
				local list = {}
				for _, e in ipairs(D.list) do
					if e.page == p.id and passes(e) and e.name:lower():find(query, 1, true) then table.insert(list, e) end
				end
				if #list > 0 then
					found = found + #list
					y = box(nil, p.name, list, y, function (top) return grid(list, 0, top, width) end)
				end
			end
			title:SetText("Found: " .. found)
			none:SetText(found == 0 and "Nothing by that name." or "")
		else
			local done, total = count(page)
			for _, p in ipairs(page >= BAND and BANDS or PAGES) do if p.id == page % BAND then title:SetText(p.name .. "  |cffffffff" .. J.Count(done, total) .. "|r") end end
			none:SetText("")
			if page >= BAND then
				for _, p in ipairs(PAGES) do
					local list = {}
					for _, e in ipairs(D.list) do if e.page == p.id and on(e, page) and e.expansion ~= UNRELEASED then table.insert(list, e) end end
					if #list > 0 then y = box("page" .. p.id, p.name, list, y, function (top) return sections("page" .. p.id, list, top, width) end) end
				end
				local list = {}
				for _, e in ipairs(D.list) do if on(e, page) and e.expansion == UNRELEASED and passes(e) then table.insert(list, e) end end
				if #list > 0 then y = box("expansion" .. UNRELEASED, EXPANSIONS[UNRELEASED], list, y, function (top) return grid(list, 0, top, width) end) end
			else
				for expansion, name in ipairs(EXPANSIONS) do
					local list = {}
					for _, e in ipairs(D.list) do if e.page == page and e.expansion == expansion and passes(e) then table.insert(list, e) end end
					if #list > 0 then
						y = box("expansion" .. expansion, name, list, y, function (top)
							if expansion == UNRELEASED then return grid(list, 0, top, width) end
							return sections("expansion" .. expansion, list, top, width)
						end)
					end
				end
			end
		end
		area:SetContentHeight(y + 6)
		drawCard()
	end

	search.onText = function (text)
		query, picked = text:lower():gsub("^%s+", ""):gsub("%s+$", ""), nil
		if panel:IsVisible() then draw() end
	end

	J.RegisterPlace(KEY, {
		get = function () return { page = page, item = picked and picked.id or nil, name = picked and picked.name or nil } end,
		same = function (a, b) return a.item == b.item and (a.page == b.page or (a.page >= BAND) ~= (b.page >= BAND)) end,
		-- By material or by level is the player's choice: an item is shown on its page of the one picked now.
		set = function (pick)
			picked = pick.item and D and D.byId[pick.item] or nil
			if (pick.page >= BAND) == byLevel() then page = pick.page elseif picked then page = byLevel() and BAND + picked.band or picked.page end
			JournalCharDB.compendiumPage = page
			if D and panel:IsVisible() then draw() end
		end,
	})

	panel.Opened = function ()
		local kept = JournalCharDB.compendiumPage
		page = kept and kept > 0 and kept or page -- 0 was a row of its own until 2026-12-28
		if (page >= BAND) ~= byLevel() then page = byLevel() and BAND + 1 or 1 end
		if D then shell.Show() draw() elseif not shell.Ready() then return else shell.Wait() end
		refresh(function (ok)
			if not panel:IsVisible() then return end
			if not D and not ok then shell.Say("The Compendium couldn't be loaded. Try again in a moment.") end
			if ok then refreshHolders() end
		end)
	end

	J.On("START_OVER", function ()
		page, picked, query = 1, nil, ""
		wipe(openUses)
		wipe(folds)
	end)
	J.On("FILTER_CHANGED", function (scope) if scope == KEY and panel:IsVisible() then draw() end end)
	J.On("TOFU_COMPENDIUM", function ()
		if not panel:IsVisible() then return end
		shell.Show()
		draw()
	end)
	-- What the character has changed: ask again, but not for every item of a loot.
	J.On("BAGS", function ()
		if panel:IsVisible() and D then J.Debounce("compendium-bags", 1.5, function () if panel:IsVisible() then refresh(nil, true) end end) end
	end)
	J.On("READY", function () if panel:IsVisible() then panel.Opened() end end)
end

Journal.TofuTab(KEY, {
	enabled = true,
	icon = "Interface\\Icons\\INV_Crate_04",
	build = build,
	onShow = function (panel) if panel.Opened then panel.Opened() end end,
})

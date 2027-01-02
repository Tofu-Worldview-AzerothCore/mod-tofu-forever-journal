-- Tofu Worldview fork: Equipment's Currencies view (Chris, 2026-12-30; a sub-tab of its own before): the game's Currency pane with what it can do (how many, on the backpack, a link in chat), and where each currency comes from and who takes it. This character's alone. Every currency the Journal shows elsewhere leads here (J.OpenCurrency); its home stays where it was (Honor Rank, Arena, Badges & Emblems, ...), one click away.
--
-- One list whose columns sort (CoreColumns.lua) on core's panel (CoreDetail.lua). A click on a currency opens it in place: Sources, with a drop-down for each kind, and Vendors. TofuTryGear.lua has the switch and gives the view its room.
--
-- The list is CurrencyTypes.dbc without its test items, and the tokens of Outland's objectives, which the game keeps in the bags as plain items. The client only knows, and only puts on the backpack, what the character has had (GetCurrencyListInfo); the rest stands here with none. Server: EMBL (when each was last earned), EMB (bosses and quests, J.LoadCurrencySources in TofuEmblems.lua), VND and VNDM (vendors, CoreVendorGoods.lua), and PVPV (vendors for honor and arena points, TofuPvp.lua), asked for one currency when it is opened.
--
--   J.CurrencyOf(item)            the currency an item is, or nil
--   J.OpenCurrency(item)          opens the view with it open, or as it was without one; true when it is open
--   J.ToggleCurrencies()          the same for a key: closes the Journal while the view is shown
--   J.ShowCurrencies(on)          turns Equipment to this view, or back to its numbers (J.ShowEquipmentView, TofuTryGear.lua)
--   J.CurrenciesShown()           whether Equipment is on it
--   J.CreateCurrencyView(parent)  the view, once, for Equipment
--   J.HONOR, J.ARENA              the items that stand for honor and arena points

local J = Journal
local KEY = "trygear" -- the page the view stands on
J.HONOR, J.ARENA = 43308, 43307
local POINTS = { [J.HONOR] = "H", [J.ARENA] = "P" } -- the letter of PVPV
local MOST = 3 -- the game's own limit on the backpack

-- Where a currency comes from, in the order the list opens in.
local SOURCES = { pve = { order = 1, name = "PvE" }, pvp = { order = 2, name = "PvP" }, other = { order = 3, name = "Other" } }

-- stage: from which one there is any. how: what no list of the server says. home: the page of the Journal it belongs to, the name of the row that opens it, and where that page is. plain: the game calls it an item, so it can't go on the backpack and EMB doesn't take it.
local BADGES = { "emblems", "Everything it buys", "Badges & Emblems" }
local BATTLES = { "pvpbg", "Battlegrounds", "PvP" }
local OBJECTIVES = { "pvpworld", "Objectives", "PvP" }
local MARK = "Given at the end of the battleground, more to the winning side."
-- The marks of honor are named the other way around here alone, so that they stand together; hovers and links keep the item's own name (Chris, 2026-12-31).
local CURRENCIES = {
	{ 49426, "Emblem of Frost", "pve", 3, 16, nil, BADGES },
	{ 47241, "Emblem of Triumph", "pve", 3, 15, nil, BADGES },
	{ 45624, "Emblem of Conquest", "pve", 3, 14, nil, BADGES },
	{ 40753, "Emblem of Valor", "pve", 3, 13, nil, BADGES },
	{ 40752, "Emblem of Heroism", "pve", 3, 13, nil, BADGES },
	{ 29434, "Badge of Justice", "pve", 2, 8, nil, BADGES },
	{ J.HONOR, "Honor Points", "pvp", 1, 0, "Honorable kills, battlegrounds, Wintergrasp, and objectives in the open world.", { "pvpcombat", "World", "PvP" } },
	{ J.ARENA, "Arena Points", "pvp", 2, 8, "Rated arena games, paid out once a week by your team's rating.", { "pvparena", "Arena", "PvP" } },
	{ 20558, "Mark of Honor: Warsong Gulch", "pvp", 1, 0, MARK, BATTLES },
	{ 20559, "Mark of Honor: Arathi Basin", "pvp", 1, 0, MARK, BATTLES },
	{ 20560, "Mark of Honor: Alterac Valley", "pvp", 1, 0, MARK, BATTLES },
	{ 29024, "Mark of Honor: Eye of the Storm", "pvp", 2, 8, MARK, BATTLES },
	{ 42425, "Mark of Honor: Strand of the Ancients", "pvp", 3, 13, MARK, BATTLES },
	{ 47395, "Mark of Honor: Isle of Conquest", "pvp", 3, 13, MARK, BATTLES },
	{ 43589, "Mark of Honor: Wintergrasp", "pvp", 3, 13, "Given at the end of a battle for Wintergrasp, more to the winning side.", BATTLES },
	{ 43228, "Stone Keeper's Shard", "pvp", 3, 13, "Bosses in Northrend's dungeons drop them while your side holds Wintergrasp.", BATTLES },
	{ 37836, "Venture Coin", "pvp", 3, 13, "Killing enemy players in Grizzly Hills.", OBJECTIVES },
	{ 24579, "Mark of Honor Hold", "pvp", 2, 8, "The Alliance's quest for the towers of Hellfire Peninsula.", OBJECTIVES, true },
	{ 24581, "Mark of Thrallmar", "pvp", 2, 8, "The Horde's quest for the towers of Hellfire Peninsula.", OBJECTIVES, true },
	{ 26045, "Halaa Battle Token", "pvp", 2, 8, "Killing enemy players around Halaa in Nagrand.", OBJECTIVES, true },
	{ 26044, "Halaa Research Token", "pvp", 2, 8, "Handing in Oshu'gun Crystal Powder in Nagrand.", OBJECTIVES, true },
	{ 28558, "Spirit Shard", "pvp", 2, 8, "Bosses in Auchindoun drop them while your side holds the towers of Terokkar Forest.", OBJECTIVES, true },
	{ 44990, "Champion's Seal", "pve", 3, 15, nil, BADGES },
	{ 41596, "Dalaran Jewelcrafter's Token", "other", 3, 13 },
	{ 43016, "Dalaran Cooking Award", "other", 3, 13 },
}
local byItem = {}
for i, c in ipairs(CURRENCIES) do
	CURRENCIES[i] = { id = c[1], name = c[2], source = SOURCES[c[3]], expansion = c[4], stage = c[5], era = 0, how = c[6], home = c[7], plain = c[8], order = i }
	byItem[c[1]] = CURRENCIES[i]
end

function J.CurrencyOf(item) return byItem[item] end

-----------------------------------------
-- what the client knows

-- Calls fn(currency, index, watched) for each one in the client's own list. What is under a closed heading is not in it, so the headings are opened; not when keep, for the game's own window may show them.
local function eachKnown(fn, keep)
	if not GetCurrencyListSize then return end
	local i = 1
	while i <= (GetCurrencyListSize() or 0) do
		local _, isHeader, isExpanded, _, isWatched, _, points, _, item = GetCurrencyListInfo(i)
		if isHeader then
			if not isExpanded and not keep then ExpandCurrencyList(i, 1) end
		else
			local c = byItem[points == 1 and J.ARENA or points == 2 and J.HONOR or item]
			if c then fn(c, i, isWatched) end
		end
		i = i + 1
	end
end

local function held(c)
	if c.id == J.HONOR then return GetHonorCurrency and GetHonorCurrency() or 0 end
	if c.id == J.ARENA then return GetArenaCurrency and GetArenaCurrency() or 0 end
	return GetItemCount(c.id) or 0
end

local function read()
	-- With the game's own window open its closed headings hide some: what was known of them stands.
	local own = TokenFrame and TokenFrame:IsVisible()
	for _, c in ipairs(CURRENCIES) do
		if not own then c.known, c.watched = false, false end
		c.count = held(c)
		c.era = J.Has(J.HELLO_PROGRESSION) and c.stage or 0
	end
	eachKnown(function (c, _, watched) c.known, c.watched = true, watched and true or false end, own)
end

local function icon(c)
	if c.id == J.ARENA then return "Interface\\PVPFrame\\PVP-ArenaPoints-Icon" end
	if c.id == J.HONOR then return "Interface\\PVPFrame\\PVP-Currency-" .. (J.OwnFaction() == "H" and "Horde" or "Alliance") end
	return J.ItemIcon(c.id)
end

-- The backpack's row, and the game's own window when it is open.
local function redrawStock()
	if BackpackTokenFrame_Update then
		BackpackTokenFrame_Update()
		ManageBackpackTokenFrame()
	end
	if TokenFrame and TokenFrame:IsVisible() and TokenFrame_Update then TokenFrame_Update() end
end

local function watchedCount()
	local n = 0
	for _, c in ipairs(CURRENCIES) do if c.watched then n = n + 1 end end
	return n
end

local view
local opened = {}       -- by item: which of them are open
local turned = {}       -- what a click opened or closed inside them (d.Fold, d.Opens)
local target            -- the currency J.OpenCurrency asked for, until the list is drawn

-- When this character last got each one: asked for when the view opens and when something in the purse changes.
local function loadEarned()
	if not J.serverReady then return end
	J.Request("EMBL", {}, function (result)
		if not result then return end
		for _, c in ipairs(CURRENCIES) do c.earned = nil end
		for _, r in ipairs(result.rows) do
			local c = byItem[r[1]]
			if c and r[2] > 0 then c.earned = r[2] end
		end
		if view and view:IsVisible() then view.Draw() end
	end)
end

local function redraw()
	read()
	if view and view:IsVisible() then view.Draw() end
end

-- The place in the client's list moves with every change, so it is looked up at the click.
local function setWatched(c, on)
	if on and watchedCount() >= MOST then
		UIErrorsFrame:AddMessage(TOO_MANY_WATCHED_TOKENS:format(MOST), 1, 0.1, 0.1, 1)
		redraw()
		return
	end
	local at
	eachKnown(function (x, i) if x == c then at = i end end)
	if at then
		SetCurrencyBackpack(at, on and 1 or 0)
		redrawStock()
	end
	redraw()
end

-----------------------------------------
-- where it comes from and who takes it: asked for when one is opened, and kept until the character's stage changes

local facts, failed, asking = {}, {}, {} -- by item; failed: what did come in of one that is asked for again when it is opened again
local factsFor -- the stage they are for
local function forget() facts, failed, asking = {}, {}, {} end
J.On("CACHE_RESET", forget)

-- One row for each vendor of a list of goods.
local function vendorsOf(goods)
	local out, seen = {}, {}
	for _, g in ipairs(goods) do
		for _, v in ipairs(g.vendors) do
			local id = v.entry .. "/" .. v.zone .. "/" .. v.why
			if not seen[id] then
				seen[id] = true
				table.insert(out, v)
			end
		end
	end
	for _, v in ipairs(goods.vendors or {}) do
		local id = v.entry .. "/" .. v.zone .. "/" .. v.why
		if not seen[id] then
			seen[id] = true
			table.insert(out, v)
		end
	end
	table.sort(out, function (a, b)
		if (a.why == 3) ~= (b.why == 3) then return b.why == 3 end
		if a.zone ~= b.zone then return a.zone < b.zone end
		return a.name < b.name
	end)
	return out
end

local function loadPoints(letter, got)
	local P = J.Pvp
	P.LoadVendors(letter, function (list)
		local out = list and {}
		for _, v in ipairs(list or {}) do table.insert(out, J.Derive(v, { title = J.NonEmpty(v.title), era = v.stage })) end
		got("vendors", out)
	end)
	P.ASK.pvp(nil, function (data) got("cap", data and (letter == "H" and data.honorCap or data.arenaCap)) end)
end

local function loadFacts(c)
	if factsFor ~= J.state then
		forget()
		factsFor = J.state
	end
	if facts[c.id] or failed[c.id] or asking[c.id] then return end
	local f, waiting, missing, mine = {}, 2, false, asking
	asking[c.id] = true
	local function got(key, value)
		f[key] = value or nil
		if value == nil then missing = true end
		waiting = waiting - 1
		if waiting > 0 or mine ~= asking then return end
		asking[c.id] = nil
		if missing then failed[c.id] = f else facts[c.id] = f end
		redraw()
	end
	if POINTS[c.id] then loadPoints(POINTS[c.id], got) return end
	if c.plain then got("sources", {}) else J.LoadCurrencySources({ c.id }, function () return c.era end, function (list)
		-- The instances tell the dungeons from the raids.
		J.LoadInstances(function () got("sources", list) end)
	end) end
	J.LoadGoods("T", { c.id }, function (goods) got("vendors", goods and vendorsOf(goods)) end)
end

-----------------------------------------
-- one that is open

local GRAY = "|cffb0b0b0"
local SKULL = "Interface\\TargetingFrame\\UI-TargetingFrame-Skull"
local IN, DEEP, DEEPER = 24, 38, 56 -- how far a heading, what is in it, and what is in that stand to the right
local function hint(text) return function (tip) tip:AddLine(text, 0.6, 0.8, 1, true) end end

-- The drop-downs under Sources: by how often a quest repeats, or where an instance is.
local GROUPS = { { "D", "Daily Quests" }, { "W", "Weekly Quests" }, { "M", "Monthly Quests" }, { "R", "Repeatable Quests" }, { "N", "Other Quests" }, { "dungeon", "Dungeons" }, { "raid", "Raids" } }
local GROUP_OF = {}
for _, g in ipairs(GROUPS) do GROUP_OF[g[1]] = g[1] end
local function groupOf(e)
	if e.from ~= "I" then return GROUP_OF[e.repeats] or "N" end
	local inst = J.Instance(e.instance)
	return inst and inst.raid and "raid" or "dungeon"
end

-- The page of the Journal a currency belongs to, as a row that opens it.
local function drawHome(d, c)
	local h = c.home
	d.Row({ indent = DEEP, icon = icon(c), name = h[2], figure = GRAY .. h[3] .. "|r", click = function () if h == BADGES then J.OpenBadge(c.id) else J.OpenSection(h[1]) end end, tip = hint("Click to open " .. h[3] .. ".") })
end

local function drawSource(d, e)
	local locked, inside = J.StageLocked(e.era), e.from == "I"
	local about = {}
	table.insert(about, inside and J.NonEmpty(e.label or "") or nil)
	table.insert(about, locked and J.StageTag(e.era) or inside and J.LeaveTag(e.ends, false) or nil)
	d.Row({ indent = DEEPER, icon = inside and SKULL or J.QuestIcon(e.repeats ~= "N"), name = J.CurrencySourceName(e, 12, true), desc = J.NonEmpty(table.concat(about, "  ")), figure = J.CurrencyAmount(e), locked = locked,
		click = function () J.OpenCurrencySource(e) end, tip = hint(inside and "Click to open its page." or "Click to open the quest.") })
end

local function drawSources(d, c, f, loading)
	local list = f and f.sources
	if not d.Fold(c.id .. "/from", "Sources", list and #list > 0 and J.Number(#list) or nil, IN) then return end
	if c.how then d.Line(c.how, 0.9, 0.9, 0.9, nil, DEEP) end
	if c.home and c.home ~= BADGES then drawHome(d, c) end
	if POINTS[c.id] then return end
	if not list then d.Line(loading and J.LoadingText() or "Its sources couldn't be loaded.", 0.6, 0.6, 0.6, nil, DEEP) return end
	local groups = {}
	for _, e in ipairs(list) do
		local g = groupOf(e)
		groups[g] = groups[g] or {}
		table.insert(groups[g], e)
	end
	for _, g in ipairs(GROUPS) do
		local rows = groups[g[1]]
		if rows and d.Opens(c.id .. "/" .. g[1], { indent = DEEP, name = g[2], figure = GRAY .. J.Number(#rows) .. "|r" }) then
			for _, e in ipairs(rows) do drawSource(d, e) end
		end
	end
	if #list == 0 and not c.how then d.Line("Nothing the server lists gives it.", 0.6, 0.6, 0.6, nil, DEEP) end
end

local function onScreen() return J.CurrenciesShown() and Journal.IsTabShown(KEY) end

local function drawVendors(d, c, f, loading)
	local list = f and f.vendors
	if list then
		local shown = {}
		for _, v in ipairs(list) do if J.VendorShown(v, KEY) then table.insert(shown, v) end end
		list = shown
	end
	if not d.Fold(c.id .. "/vendors", "Vendors", list and J.Number(#list) or nil, IN, list and #list) then return end
	if c.home == BADGES then drawHome(d, c) end
	if not list then d.Line(loading and J.LoadingText() or "Its vendors couldn't be loaded.", 0.6, 0.6, 0.6, nil, DEEP) return end
	if #list == 0 then d.Line(#f.vendors == 0 and "No vendor takes it." or "None in this view.", 0.6, 0.6, 0.6, nil, DEEP) end
	for _, v in ipairs(list) do d.Row(J.VendorRow(POINTS[c.id] or "T", not POINTS[c.id] and c.id or nil, v, onScreen, { indent = DEEP })) end
end

local function drawOpened(d, c)
	loadFacts(c)
	local f = facts[c.id] or failed[c.id]
	d.Gap(4)
	if J.StageLocked(c.era) then
		local r, g, b = unpack(J.LOCK_LINE_COLOR)
		d.Line(J.LockLine(c.era), r, g, b, nil, IN)
	end
	if f and f.cap and f.cap > 0 then d.Line("The most you can hold: " .. J.Number(f.cap), 0.8, 0.74, 0.6, nil, IN) end
	drawSources(d, c, f, not failed[c.id])
	drawVendors(d, c, f, not failed[c.id])
	d.Gap(10)
end

-----------------------------------------
-- the list

local ROW = 26
local AMOUNT, SOURCE, EARNED, BACKPACK = 246, 170, 80, 0 -- how far a column's right edge is from the row's
local WIDE = 70 -- of Source and Backpack
local WIDE_DATE = 84

local order = J.CreateOrder({
	{ key = "name", name = "Name", left = 30, width = 120, value = function (c) return c.name end },
	{ key = "amount", name = "Amount", right = AMOUNT, width = 80, first = "down", value = function (c) return c.count end, tip = "How many this character has." },
	{ key = "source", name = "Source", right = SOURCE, width = WIDE, center = true, value = function (c) return c.source.order end, tip = "PvE, PvP, or Other." },
	{ key = "earned", name = "Last Earned", right = EARNED, width = WIDE_DATE, center = true, first = "down", value = function (c) return c.earned end, tip = "The day this character last got some." },
	{ key = "backpack", name = "Backpack", right = BACKPACK, width = WIDE, center = true, value = function (c) return c.watched and 0 or 1 end, tip = function () return "Which ones show under your bags when you open the backpack: " .. watchedCount() .. " of " .. MOST .. " picked." end },
}, { default = "source" })

local function whyNot(c)
	return c.plain and "The game keeps this one in your bags as an item, so it can't show on the backpack." or "The game only puts a currency on the backpack once this character has had some of it."
end

-- Shift does both in the game's own window: a link while a chat line is open, else the backpack.
local function clicked(c)
	if IsModifiedClick("TOKENWATCHTOGGLE") and c.known and not ChatEdit_GetActiveWindow() then setWatched(c, not c.watched) return end
	if IsModifiedClick("CHATLINK") and J.HandleItemClick(c.id, c.name, 1) then return end
	PlaySound("igMainMenuOptionCheckBoxOn")
	opened[c.id] = not opened[c.id] or nil
	failed[c.id] = nil
	redraw()
end

local function makeRow(parent)
	local b = CreateFrame("Button", nil, parent)
	b:SetHeight(ROW)
	b.band = b:CreateTexture(nil, "BACKGROUND")
	b.band:SetAllPoints(b)
	b.band:SetTexture(1, 0.82, 0, 0.16)
	J.CreateEntryRow(b)
	b.figure:SetFontObject(GameFontHighlight)
	b.figure:ClearAllPoints()
	b.figure:SetPoint("RIGHT", b, "RIGHT", -AMOUNT, 0)
	b.from = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	b.from:SetPoint("CENTER", b, "RIGHT", -SOURCE - WIDE / 2, 0)
	b.from:SetTextColor(0.8, 0.74, 0.6)
	b.earned = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	b.earned:SetPoint("CENTER", b, "RIGHT", -EARNED - WIDE_DATE / 2, 0)
	b.watch = J.CreateCheck(b, "")
	b.watch:SetSize(20, 20)
	b.watch:SetPoint("CENTER", b, "RIGHT", -BACKPACK - WIDE / 2, 0)
	b.watch:SetScript("OnClick", function (self) setWatched(b.entry, self:GetChecked() and true or false) end)
	if b.watch.SetMotionScriptsWhileDisabled then b.watch:SetMotionScriptsWhileDisabled(true) end
	J.SetTooltip(b.watch, function (tip)
		tip:AddLine("Show on Backpack")
		tip:AddLine(b.entry.known and "Shows it under your bags when you open the backpack. " .. MOST .. " at most." or whyNot(b.entry), 1, 1, 1, true)
	end)
	J.CreateHighlight(b, 0.2)
	b:SetScript("OnClick", function (self) clicked(self.entry) end)
	b:SetScript("OnEnter", function (self)
		J.ShowItemTooltip(self, self.entry.id)
		GameTooltip:AddLine(opened[self.entry.id] and "Click to close it." or "Click to see where it comes from and who takes it.", 0.6, 0.8, 1, true)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function () GameTooltip:Hide() end)
	return b
end

local function drawRow(d, b, c)
	local some, locked = c.count > 0, J.StageLocked(c.era)
	b.entry = c
	b:SetWidth(d.width)
	b:Fill({ icon = icon(c), name = c.name, color = some and { 1, 1, 1 } or { 0.5, 0.5, 0.5 }, figure = (some and "" or "|cff808080") .. J.Number(c.count) .. (some and "" or "|r"), locked = locked })
	b.check:SetSize(20, 20)
	b.name:SetPoint("TOPLEFT", b, "TOPLEFT", 30, -6)
	b.from:SetText(c.source.name)
	b.earned:SetText(J.FormatDate(c.earned) or "|cff808080-|r")
	J.SetShown(b.band, opened[c.id])
	b.watch:SetChecked(c.watched)
	J.SetEnabled(b.watch, c.known)
	d.Put(b, 0, ROW)
end

-- The view, hidden until its page shows it; it draws itself then.
function J.CreateCurrencyView(parent)
	view = CreateFrame("Frame", nil, parent)
	view:Hide()
	local heads = J.CreateColumnHeads(view, order, redraw)
	heads:SetPoint("TOPLEFT", view, "TOPLEFT", 8, 0)
	heads:SetPoint("TOPRIGHT", view, "TOPRIGHT", -36, 0) -- where the rows end, left of the scroll bar
	local host = CreateFrame("Frame", nil, view)
	host:SetPoint("TOPLEFT", heads, "BOTTOMLEFT", -8, -2)
	host:SetPoint("BOTTOMRIGHT", view, "BOTTOMRIGHT", 0, 0)
	local d = J.CreateDetailPanel(host, { folds = function () return turned end, redraw = redraw })
	J.CreatePanelRows(d, { page = KEY, redraw = redraw })
	local rows = d.Pool(function () return makeRow(d.content) end)
	view.rows = rows

	function view.Draw()
		local list, at = {}, nil
		for i, c in ipairs(CURRENCIES) do list[i] = c end
		order.Sort(list, function (a, b) return a.order < b.order end)
		heads.Draw()
		d.Begin()
		for _, c in ipairs(list) do
			if c == target then at = d.y end
			drawRow(d, rows:Get(), c)
			if opened[c.id] then drawOpened(d, c) end
		end
		d.End()
		if not at then return end
		target = nil
		J.After(0.05, function () if view:IsVisible() then d.area:SetVerticalScroll(math.max(0, math.min(at, d.area:GetVerticalScrollRange() or 0))) end end)
	end
	view:SetScript("OnShow", function () redraw() loadEarned() end)
	J.On("READY", function () if view:IsVisible() then loadEarned() end end)
	d.area:HookScript("OnSizeChanged", function () if view:IsVisible() then view.Draw() end end)
	J.OnPurse(function () if view:IsVisible() then redraw() J.Debounce("tofu-currencies-earned", 1.5, loadEarned) end end)
	J.On("MASTER_VIEW", function () if view:IsVisible() then view.Draw() end end)
	J.On("ITEM_INFO", function () if view:IsVisible() then J.Debounce("tofu-currencies-items", 0.3, redraw) end end)
	return view
end

-----------------------------------------
-- the ways in

function J.CurrenciesShown() return J.EquipmentView() == "currencies" end

function J.ShowCurrencies(on) J.ShowEquipmentView(on and "currencies" or "stats") end

function J.OpenCurrency(item)
	local c = byItem[item]
	J.RememberPlace(KEY)
	if c then target, opened[c.id], failed[c.id] = c, true, nil end
	J.ShowCurrencies(true)
	local done = J.OpenSection(KEY)
	redraw()
	return done
end

-- For the keys: opens the view, or closes the Journal while it is shown.
function J.ToggleCurrencies()
	if onScreen() then J.frame:Hide() return true end
	return J.OpenCurrency()
end

-- The view button picks whose vendors show, only while this view is the one shown: Equipment's numbers are this character's.
local function offerViews()
	J.RegisterViews(KEY, J.CurrenciesShown() and { E = true, A = true, H = true, C = true } or nil)
	J.UpdateViewButton()
end
J.On("EQUIPMENT_VIEW", offerViews)

J.On("START_OVER", function ()
	J.RegisterViews(KEY, nil)
	target = nil
	wipe(opened)
	wipe(turned)
	wipe(failed)
end)

-- A click on a currency under the backpack opens it here; Shift still links it. The game loads that window's code by itself, some time after the login, and looks its functions up by name at each click.
local hooked = false
local function hook()
	if hooked or not BackpackTokenButton_OnClick then return end
	hooked = true
	hooksecurefunc("BackpackTokenButton_OnClick", function (self)
		if not IsModifiedClick("CHATLINK") then J.OpenCurrency(self.extraCurrencyType == 1 and J.ARENA or self.extraCurrencyType == 2 and J.HONOR or self.itemID) end
	end)
end
local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent", hook)
hook()

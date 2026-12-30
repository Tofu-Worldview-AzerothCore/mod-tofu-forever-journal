-- Tofu Worldview fork: the Currencies page (Character tab; Chris, 2026-12-29): the game's Currency pane with what it can do (how many, on the backpack, unused, a link in chat), and where each currency comes from and who takes it. This character's alone. Every currency the Journal shows elsewhere leads here (J.OpenCurrency); its home stays where it was (Honor Rank, Arena, Badges and Emblems, ...), one button away.
--
-- The list is CurrencyTypes.dbc without its test items, and the tokens of Outland's objectives, which the game keeps in the bags as plain items. The client only knows, and only puts on the backpack, what the character has had (GetCurrencyListInfo); the rest stands here with none. Core's catalog page (CorePage.lua). Server: EMB (bosses and quests, J.LoadCurrencySources in TofuEmblems.lua), VND (vendors, CoreVendorGoods.lua), and PVPV (vendors for honor and arena points, TofuPvp.lua), asked for the currency picked alone.
--
--   J.CurrencyOf(item)     the currency an item is, or nil
--   J.OpenCurrency(item)   opens the page on it, or as it was without one; true when it is open
--   J.HONOR, J.ARENA       the items that stand for honor and arena points

local J = Journal
local KEY = "currencies"
local ICONS = "Interface\\Icons\\"
J.HONOR, J.ARENA = 43308, 43307
local POINTS = { [J.HONOR] = "H", [J.ARENA] = "P" } -- the letter of PVPV
local MOST = 3 -- the game's own limit on the backpack

local KINDS = {
	raid = { id = "raid", order = 1, name = "Dungeon and Raid", icon = ICONS .. "INV_Misc_Bone_HumanSkull_01" },
	pvp = { id = "pvp", order = 2, name = "Player vs. Player", icon = ICONS .. "INV_BannerPVP_02" },
	misc = { id = "misc", order = 3, name = "Miscellaneous", icon = ICONS .. "INV_Misc_Bag_08" },
}
local UNUSED = { id = "unused", order = 4, name = "Unused", icon = ICONS .. "INV_Misc_Bag_10", tip = "What you marked as unused, as in the game's own window." }

-- stage: from which one there is any. how: what no list of the server says. home: the page of the Journal it belongs to, and that page's name on the button. plain: the game calls it an item, so it can't go on the backpack and EMB doesn't take it.
local BADGES = { "emblems", "See everything it buys" }
local BATTLES = { "pvpbg", "Open Battlegrounds" }
local OBJECTIVES = { "pvpworld", "Open Objectives" }
local MARK = "Given at the end of the battleground, more to the winning side."
local CURRENCIES = {
	{ 49426, "Emblem of Frost", "raid", 3, 16, nil, BADGES },
	{ 47241, "Emblem of Triumph", "raid", 3, 15, nil, BADGES },
	{ 45624, "Emblem of Conquest", "raid", 3, 14, nil, BADGES },
	{ 40753, "Emblem of Valor", "raid", 3, 13, nil, BADGES },
	{ 40752, "Emblem of Heroism", "raid", 3, 13, nil, BADGES },
	{ 29434, "Badge of Justice", "raid", 2, 8, nil, BADGES },
	{ J.HONOR, "Honor Points", "pvp", 1, 0, "Honorable kills, battlegrounds, Wintergrasp, and objectives in the open world.", { "pvpcombat", "See it in PvP" } },
	{ J.ARENA, "Arena Points", "pvp", 2, 8, "Rated arena games, paid out once a week by your team's rating.", { "pvparena", "See it in PvP" } },
	{ 20558, "Warsong Gulch Mark of Honor", "pvp", 1, 0, MARK, BATTLES },
	{ 20559, "Arathi Basin Mark of Honor", "pvp", 1, 0, MARK, BATTLES },
	{ 20560, "Alterac Valley Mark of Honor", "pvp", 1, 0, MARK, BATTLES },
	{ 29024, "Eye of the Storm Mark of Honor", "pvp", 2, 8, MARK, BATTLES },
	{ 42425, "Strand of the Ancients Mark of Honor", "pvp", 3, 13, MARK, BATTLES },
	{ 47395, "Isle of Conquest Mark of Honor", "pvp", 3, 13, MARK, BATTLES },
	{ 43589, "Wintergrasp Mark of Honor", "pvp", 3, 13, "Given at the end of a battle for Wintergrasp, more to the winning side.", BATTLES },
	{ 43228, "Stone Keeper's Shard", "pvp", 3, 13, "Bosses in Northrend's dungeons drop them while your side holds Wintergrasp.", BATTLES },
	{ 37836, "Venture Coin", "pvp", 3, 13, "Killing enemy players in Grizzly Hills.", OBJECTIVES },
	{ 24579, "Mark of Honor Hold", "pvp", 2, 8, "The Alliance's quest for the towers of Hellfire Peninsula.", OBJECTIVES, true },
	{ 24581, "Mark of Thrallmar", "pvp", 2, 8, "The Horde's quest for the towers of Hellfire Peninsula.", OBJECTIVES, true },
	{ 26045, "Halaa Battle Token", "pvp", 2, 8, "Killing enemy players around Halaa in Nagrand.", OBJECTIVES, true },
	{ 26044, "Halaa Research Token", "pvp", 2, 8, "Handing in Oshu'gun Crystal Powder in Nagrand.", OBJECTIVES, true },
	{ 28558, "Spirit Shard", "pvp", 2, 8, "Bosses in Auchindoun drop them while your side holds the towers of Terokkar Forest.", OBJECTIVES, true },
	{ 44990, "Champion's Seal", "misc", 3, 15, nil, BADGES },
	{ 41596, "Dalaran Jewelcrafter's Token", "misc", 3, 13 },
	{ 43016, "Dalaran Cooking Award", "misc", 3, 13 },
}
local byItem = {}
for i, c in ipairs(CURRENCIES) do
	CURRENCIES[i] = { id = c[1], name = c[2], kind = c[3], expansion = c[4], stage = c[5], era = 0, how = c[6], home = c[7], plain = c[8], order = i }
	byItem[c[1]] = CURRENCIES[i]
end

function J.CurrencyOf(item) return byItem[item] end

-----------------------------------------
-- what the client knows

-- Calls fn(currency, index, watched, unused) for each one in the client's own list. What is under a closed heading is not in it, so the headings are opened; not when keep, for the game's own window may show them.
local function eachKnown(fn, keep)
	if not GetCurrencyListSize then return end
	local i = 1
	while i <= (GetCurrencyListSize() or 0) do
		local _, isHeader, isExpanded, isUnused, isWatched, count, points, _, item = GetCurrencyListInfo(i)
		if isHeader then
			if not isExpanded and not keep then ExpandCurrencyList(i, 1) end
		else
			local c = byItem[points == 1 and J.ARENA or points == 2 and J.HONOR or item]
			if c then fn(c, i, isWatched, isUnused, count) end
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
		if not own then c.known, c.watched, c.unused = false, false, false end
		c.count = held(c)
		c.era = J.Has(J.HELLO_PROGRESSION) and c.stage or 0
	end
	eachKnown(function (c, _, watched, unused) c.known, c.watched, c.unused = true, watched and true or false, unused and true or false end, own)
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

local page, strip

local function redraw()
	read()
	if page and page.data then page.Draw() end
	if strip then strip.Draw() end
end

-- The place in the client's list moves with every change, so it is looked up at the click.
local function change(c, set, on)
	local at
	eachKnown(function (x, i) if x == c then at = i end end)
	if at then
		set(at, on and 1 or 0)
		redrawStock()
	end
	redraw()
end
local function setWatched(c, on)
	if on and watchedCount() >= MOST then
		UIErrorsFrame:AddMessage(TOO_MANY_WATCHED_TOKENS:format(MOST), 1, 0.1, 0.1, 1)
		redraw()
		return
	end
	change(c, SetCurrencyBackpack, on)
end

-----------------------------------------
-- where it comes from and who takes it, asked for the one picked; the page keeps an answer until the stage changes

local failed = {} -- by item: what didn't come in, which the page asks for again at the next click

-- One row for each vendor of a list of goods: { name, zone, title, faction, era, map }.
local function vendorsOf(goods)
	local out, seen = {}, {}
	for _, g in ipairs(goods) do
		for _, v in ipairs(g.vendors) do
			local id = v.entry .. "/" .. v.zone
			if not seen[id] then
				seen[id] = true
				table.insert(out, { name = v.name, zone = v.zone, title = v.title, faction = v.faction, era = v.era, map = function () J.FlagVendor(g, v) end })
			end
		end
	end
	table.sort(out, function (a, b)
		if a.zone ~= b.zone then return a.zone < b.zone end
		return a.name < b.name
	end)
	return out
end

local function loadPoints(c, letter, got)
	local P = J.Pvp
	P.LoadVendors(letter, function (list)
		local out = list and {}
		for _, v in ipairs(list or {}) do
			table.insert(out, { name = v.name, zone = v.zone, title = J.NonEmpty(v.title), era = v.stage, map = function ()
				P.FlagVendor(letter, v.entry, function (found, where)
					J.Print(found and v.name .. ": " .. where .. ". Flagged on your map when you are on the same one." or v.name .. " can't be found right now.")
				end)
			end })
		end
		got("vendors", out)
	end)
	P.ASK.pvp(nil, function (data) got("cap", data and (letter == "H" and data.honorCap or data.arenaCap)) end)
end

local function loadFacts(c, done)
	local f, waiting, missing = {}, 2, false
	failed[c.id] = nil
	local function got(key, value)
		f[key] = value or nil
		if value == nil then missing = true end
		waiting = waiting - 1
		if waiting > 0 then return end
		if missing then failed[c.id] = f end
		done(not missing and f or nil)
	end
	if POINTS[c.id] then loadPoints(c, POINTS[c.id], got) return end
	if c.plain then got("sources", {}) else J.LoadCurrencySources({ c.id }, function () return c.era end, function (list) got("sources", list) end) end
	J.LoadGoods("T", { c.id }, function (goods) got("vendors", goods and vendorsOf(goods)) end)
end

-----------------------------------------
-- drawing

local function amount(c, cap) return J.Number(c.count) .. (cap and cap > 0 and " / " .. J.Number(cap) or "") end

local function whyNot(c)
	return c.plain and "The game keeps this one in your bags as an item, so it can't show on the backpack." or "The game only puts a currency on the backpack once this character has had some of it."
end

-- Shift links it in chat, as in the game's own window.
local function link(c) return IsModifiedClick("CHATLINK") and J.HandleItemClick(c.id, c.name, 1) end

local function makeRow(b) -- core has made the row already
	b.watch = J.CreateCheck(b, "")
	b.watch:SetSize(20, 20)
	b.watch:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -2, 0)
	b.watch:SetScript("OnClick", function (self) setWatched(b.entry, self:GetChecked() and true or false) end)
	if b.watch.SetMotionScriptsWhileDisabled then b.watch:SetMotionScriptsWhileDisabled(true) end
	J.SetTooltip(b.watch, function (tip)
		tip:AddLine("Show on Backpack")
		tip:AddLine(b.entry.known and "Shows it under your bags when you open the backpack. " .. MOST .. " at most." or whyNot(b.entry), 1, 1, 1, true)
	end)
	b:SetScript("OnEnter", function (self) if self.entry then J.ShowItemTooltip(self, self.entry.id) end end)
	b:SetScript("OnLeave", function () GameTooltip:Hide() end)
end

local function drawRow(b, c)
	local some = c.count > 0
	b:Fill({ icon = icon(c), name = c.name, color = some and { 1, 1, 1 } or { 0.5, 0.5, 0.5 }, figure = (some and "" or "|cff808080") .. J.Number(c.count) .. (some and "" or "|r"), locked = J.StageLocked(c.era), desc = J.StageLocked(c.era) and J.StageTag(c.era) or c.unused and UNUSED.name or KINDS[c.kind].name })
	b.watch:SetChecked(c.watched)
	J.SetEnabled(b.watch, c.known)
end

local function buildDetail(d)
	d.icons = d.Pool(function ()
		local b = J.CreateItemButton(d.content, 34)
		b:SetScript("OnEnter", function (self) J.ShowItemTooltip(self, self.currency.id) end)
		b:SetScript("OnLeave", function () GameTooltip:Hide() end)
		b:SetScript("OnClick", function (self) link(self.currency) end)
		return b
	end)
	d.checks = d.Pool(function ()
		local b = J.CreateCheck(d.content, "")
		b:SetScript("OnClick", function (self) self.set(self:GetChecked() and true or false) end)
		return b
	end)
	d.buttons = d.Pool(function ()
		local b = J.CreateButton(d.content, "", 160, 20)
		b:SetScript("OnClick", function (self) self.run() end)
		return b
	end)
	-- A source: its name with the amount at the right; a click opens it.
	d.links = d.Pool(function ()
		local b = CreateFrame("Button", nil, d.content)
		b:SetHeight(16)
		b.figure = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		b.figure:SetPoint("RIGHT", b, "RIGHT", -4, 0)
		b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		b.text:SetPoint("LEFT", b, "LEFT", 2, 0)
		b.text:SetPoint("RIGHT", b.figure, "LEFT", -6, 0)
		b.text:SetHeight(12)
		b.text:SetJustifyH("LEFT")
		J.CreateHighlight(b, 0.2)
		b:SetScript("OnClick", function (self) J.OpenCurrencySource(self.source) end)
		return b
	end)
end

local function button(d, text, width, run, x, height)
	local b = d.buttons:Get()
	b.run = run
	b:SetText(text)
	b:SetWidth(width)
	return d.Put(b, x, height)
end

local function check(d, text, on, enabled, set)
	local b = d.checks:Get()
	b.label:SetText(text)
	b:SetChecked(on)
	J.SetEnabled(b, enabled)
	b.set = set
	d.Put(b, 0, 22)
end

local function drawSources(d, c, f)
	local list = f and f.sources
	if not d.Fold("from", "Where it comes from", list and #list > 0 and J.Number(#list) or nil) then return end
	if c.how then d.Line(c.how) end
	if not f then d.Note(J.LoadingText()) return end
	if POINTS[c.id] then return end
	if not list then d.Note("Its sources couldn't be loaded.") return end
	for _, e in ipairs(list) do
		local b = d.links:Get()
		b.source = e
		b:SetWidth(d.width)
		b.text:SetText(e.name .. (e.label and " (" .. e.label .. ")" or "") .. (e.from == "Q" and "  |cff9d9d9d" .. J.CurrencyRepeat(e) .. "|r" or "") .. (J.StageLocked(e.era) and "  " .. J.StageTag(e.era) or ""))
		b.figure:SetText(J.CurrencyAmount(e))
		d.Put(b, 0, 17)
	end
	if #list == 0 and not c.how then d.Note("Nothing the server lists gives it.") end
end

local function drawVendors(d, f)
	local list = f and f.vendors
	if not d.Fold("vendors", "Where to spend it", list and J.Number(#list) or nil) then return end
	if not f then d.Note(J.LoadingText()) return end
	if not list then d.Note("Its vendors couldn't be loaded.") return end
	if #list == 0 then d.Note("No vendor takes it from this character.") end
	for _, v in ipairs(list) do
		local start = d.y
		button(d, "Map", 44, v.map, 0, 2)
		d.Line(v.faction and J.FactionText(v.faction, v.name) or v.name, 1, 1, 1, nil, 52)
		d.Line((v.title and v.title .. ", " or "") .. v.zone .. (J.StageLocked(v.era) and "  " .. J.StageTag(v.era) or ""), 0.7, 0.7, 0.7, nil, 52)
		d.y = math.max(start + 24, d.y + 2)
	end
end

local function drawDetail(d, c, f)
	f = f or failed[c.id]
	local b, top = d.icons:Get(), d.y
	b.currency = c
	b.icon:SetTexture(icon(c))
	d.Put(b, 2, 2)
	d.Line(c.name, 1, 0.82, 0, "GameFontNormalLarge", 44)
	d.Line("You have " .. amount(c, f and f.cap) .. ".", 1, 1, 1, nil, 44)
	d.y = math.max(d.y, top + 42)
	if J.StageLocked(c.era) then d.Line(J.LockLine(c.era), unpack(J.LOCK_LINE_COLOR)) end
	check(d, "Show on Backpack", c.watched, c.known, function (on) setWatched(c, on) end)
	check(d, "Unused", c.unused, c.known, function (on) change(c, SetCurrencyUnused, on) end)
	if not c.known then d.Note(whyNot(c)) end
	if c.home then
		d.Gap(4)
		button(d, c.home[2], 170, function () if c.home == BADGES then J.OpenBadge(c.id) else J.OpenSection(c.home[1]) end end, 0, 24)
	end
	drawSources(d, c, f)
	drawVendors(d, f)
end

-- Over the page: what is on the backpack now. A click on one picks it.
local function buildStrip(panel)
	local s = J.CreateInset(panel)
	s:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, 0)
	s:SetPoint("TOPRIGHT", panel, "TOPRIGHT", 0, 0)
	s:SetHeight(30)
	local label = s:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	label:SetPoint("LEFT", s, "LEFT", 12, 0)
	local shown = J.CreatePool(function ()
		local b = CreateFrame("Button", nil, s)
		b:SetHeight(20)
		b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		b.text:SetPoint("LEFT", b, "LEFT", 4, 0)
		J.CreateHighlight(b, 0.2)
		b:SetScript("OnClick", function (self) if not link(self.currency) then J.Step(page.ShowEntry, self.currency) end end)
		J.SetTooltip(b, function (tip) tip:AddLine(b.currency.name) tip:AddLine("Click to see it below.", 1, 1, 1) end)
		return b
	end)
	function s.Draw()
		shown:Reset()
		local n = watchedCount()
		label:SetText("On your backpack, " .. n .. " of " .. MOST .. (n == 0 and ":  |cffa0a0a0nothing yet. Tick a currency's box to show it there.|r" or ":"))
		local x = 12 + (label:GetStringWidth() or 0) + 12
		for _, c in ipairs(CURRENCIES) do
			if c.watched then
				local b = shown:Get()
				b.currency = c
				b.text:SetText("|T" .. icon(c) .. ":16:16:0:0|t " .. J.Number(c.count))
				b:SetWidth((b.text:GetStringWidth() or 40) + 8)
				b:ClearAllPoints()
				b:SetPoint("LEFT", s, "LEFT", x, 0)
				x = x + b:GetWidth() + 10
			end
		end
	end
	return s
end

-----------------------------------------
-- the page

J.UseFilter(KEY, { J.Filters.Choices("Availability", {
	{ "some", "Ones I have", function (c) return c.count > 0 end },
	{ "none", "Ones I have none of", function (c) return c.count == 0 end },
}), J.Filters.Locked(function () return false end) })

local function saved()
	JournalCharDB.tofuCurrencies = JournalCharDB.tofuCurrencies or {}
	return JournalCharDB.tofuCurrencies
end

local data = {} -- what the page has: the stage its answers are for
local target -- the currency J.OpenCurrency asked for, until the page is shown

local function build(panel)
	strip = buildStrip(panel)
	local host = CreateFrame("Frame", nil, panel)
	host:SetPoint("TOPLEFT", strip, "BOTTOMLEFT", 0, -4)
	host:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", 0, 0)
	read()
	page = J.CreateCatalogPage(host, {
		key = KEY, saved = saved, loading = "Loading...", itemInfo = true,
		data = {
			peek = function () return data end,
			load = function (_, done)
				data = { stage = J.state }
				done(data)
			end,
			outdated = function () return data.stage ~= J.state end,
			items = function () return CURRENCIES end,
			report = function () end,
		},
		organize = {
			all = { name = "All Currencies", icon = ICONS .. "INV_Misc_Coin_01" },
			orders = {
				{ key = "kind", name = "By kind", tip = "The game's own headings, and what you marked as unused apart.", path = function (c) return { c.unused and UNUSED or KINDS[c.kind] } end },
				{ key = "expansion", name = "By expansion", tip = "The expansion each currency came with.", path = function (c) return { J.EXPANSIONS[c.expansion] } end },
			},
			count = function () return 0, 0 end,
		},
		search = { least = 2, delay = 0.2, match = function (c, words) return c.name:lower():find(words, 1, true) ~= nil end },
		list = { width = 400, make = makeRow, draw = drawRow, sort = function (list) table.sort(list, function (a, b) return a.order < b.order end) end, click = function (c)
			-- Shift does both in the game's own window: a link while a chat line is open, else the backpack.
			if IsModifiedClick("TOKENWATCHTOGGLE") and c.known and not ChatEdit_GetActiveWindow() then
				setWatched(c, not c.watched)
				return true
			end
			return link(c)
		end },
		detail = { build = buildDetail, draw = drawDetail, load = loadFacts, default = function (p) return p.entries[1] end },
	})
	panel.Open = function ()
		redraw()
		page.Open()
		if target then
			local c = target
			target = nil
			page.ShowEntry(c)
		end
	end
	J.OnPurse(function () if panel:IsVisible() then redraw() end end)
	J.On("CURRENCY_TARGET", function () if panel:IsVisible() then panel.Open() end end)
end

function J.OpenCurrency(item)
	target = byItem[item]
	J.RememberPlace(KEY)
	local opened = J.OpenSection(KEY)
	J.Fire("CURRENCY_TARGET")
	return opened
end

Journal.TofuTab(KEY, {
	enabled = true,
	icon = ICONS .. "INV_Misc_Coin_01",
	build = build,
	onShow = function (panel) if panel.Open then panel.Open() end end,
})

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

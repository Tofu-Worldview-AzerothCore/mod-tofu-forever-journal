-- Tofu Worldview fork: World's World Events sub-tab: every holiday and fair with when it is on, its bosses and their loot, its quests, what its vendors sell, and its achievements. Nothing here has a count: Quests and Accomplishments count the same things. Core's catalog page (CorePage.lua) with core's goods (CoreVendorGoods.lua, kind E). Server side: src/JournalTofuWorldEvents.cpp (WEV, WEVI, WEVF).
--
-- An entry is core's (era) with { id, name, group, icon, about, events (its game_event IDs, the ones its dates are read from first), dated (how many of them those are, 1 when nil), labels (what each of them is, by ID), feast (its plain consumables are drinks), category or achievements (the client's category, or IDs), windows = { { start, stop, event } } in the client's clock, on, endless }.

local J = Journal
local KEY = "events"
local ICONS = "Interface\\Icons\\"

local GROUPS = {
	holiday = { id = "holiday", order = 1, name = "Holidays", icon = ICONS .. "INV_Holiday_Christmas_Present_01" },
	faire = { id = "faire", order = 2, name = "Darkmoon Faire", icon = ICONS .. "INV_Misc_Ticket_Tarot_Maelstrom_01" },
	fishing = { id = "fishing", order = 3, name = "Fishing contests", icon = ICONS .. "INV_Fishingpole_02" },
	round = { id = "round", order = 4, name = "Always coming around", icon = ICONS .. "INV_Misc_PocketWatch_01", tip = "What comes back every month, every two weeks, or every few hours." },
}

local TICKET = 19182
local MONTHS = {}
for i, name in ipairs({ "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December" }) do MONTHS[i] = _G["MONTH_" .. name:upper()] or name end

local list = {
	{ id = "newyear", name = "New Year's Eve", group = "holiday", events = { 6 }, icon = "INV_Drink_04", about = "Fireworks and free drinks in the great cities, for the last night of the year." },
	{ id = "lunar", name = "Lunar Festival", group = "holiday", events = { 7 }, category = 160, icon = "Achievement_WorldEvent_Lunar", about = "The druids of Moonglade honor their elders. Each elder in the world gives a Coin of Ancestry." },
	{ id = "love", name = "Love is in the Air", group = "holiday", events = { 8 }, category = 187, icon = "Achievement_WorldEvent_Valentine", about = "Gifts, chocolates, and love tokens, and the Crown Chemical Company with a poison of its own." },
	{ id = "noble", name = "Noblegarden", group = "holiday", events = { 9 }, category = 159, icon = "Achievement_Noblegarden_Chocolate_Egg", about = "The hunt for painted eggs in the starting towns. Each holds chocolate, and sometimes more." },
	{ id = "children", name = "Children's Week", group = "holiday", events = { 10 }, category = 163, icon = "Ability_Hunter_BeastCall", about = "Show an orphan the world, and keep one of the orphan's pets." },
	{ id = "midsummer", name = "Midsummer Fire Festival", group = "holiday", events = { 1 }, category = 161, icon = "INV_SummerFest_Symbol_High", about = "Honor your own side's bonfires, put out the other's, and stop the Frost Lord Ahune." },
	{ id = "fireworks", name = "Fireworks Spectacular", group = "holiday", events = { 72 }, icon = "INV_Misc_MissileSmall_Red", about = "One night of fireworks over the great cities." },
	{ id = "harvest", name = "Harvest Festival", group = "holiday", events = { 11 }, icon = "INV_Misc_Food_12", about = "A feast at the gates of Ironforge and Orgrimmar for the heroes who fell." },
	{ id = "pirates", name = "Pirates' Day", group = "holiday", events = { 50 }, achievements = { 3457 }, icon = "INV_Helmet_66", about = "The Dread Captain DeMeza calls for a crew in Booty Bay." },
	{ id = "brewfest", name = "Brewfest", group = "holiday", events = { 24, 70, 91 }, feast = true, category = 162, icon = "INV_Holiday_BrewfestBuff_01", about = "Ram races, beer, and the Dark Iron dwarves outside Ironforge and Orgrimmar. Its tokens buy the brewers' wares." },
	{ id = "hallow", name = "Hallow's End", group = "holiday", events = { 12 }, category = 158, icon = "INV_Misc_Food_59", about = "Candy at every inn, fires to put out, and the Headless Horseman in his grave." },
	{ id = "dead", name = "Day of the Dead", group = "holiday", events = { 51 }, achievements = { 3456 }, icon = "INV_Misc_Bone_HumanSkull_01", about = "Dance with Catrina and cook for the dead in the graveyards of the great cities." },
	{ id = "pilgrim", name = "Pilgrim's Bounty", group = "holiday", events = { 26 }, category = 14981, icon = "Achievement_WorldEvent_Thanksgiving", about = "Laid tables outside the cities. Its cooks take a beginner to the top of Classic cooking." },
	{ id = "veil", name = "Winter Veil", group = "holiday", events = { 2, 52 }, dated = 2, labels = { [52] = "Presents under the trees" }, category = 156, icon = "Achievement_WorldEvent_Merrymaker", about = "Greatfather Winter's feast in Ironforge and Orgrimmar." },

	{ id = "faire", name = "Darkmoon Faire", group = "faire", events = { 4, 5, 3 }, dated = 3, labels = { [4] = "Elwynn Forest", [5] = "Mulgore", [3] = "Terokkar Forest" }, feast = true, icon = "INV_Misc_Ticket_Tarot_Maelstrom_01", about = "Silas Darkmoon's traveling fair, for a week of every month." },

	{ id = "stranglethorn", name = "Stranglethorn Fishing Extravaganza", group = "fishing", events = { 15, 14, 62, 90 }, achievements = { 306 }, icon = "INV_Fishingpole_02", about = "The first to bring 40 Speckled Tastyfish from the coast of Stranglethorn to Booty Bay wins." },
	{ id = "kaluak", name = "Kalu'ak Fishing Derby", group = "fishing", events = { 64, 63 }, icon = "INV_Misc_Fish_31", about = "The first to bring a Blacktip Shark to Elder Clearwater in Dalaran wins." },

	{ id = "brews", name = "Brew of the Month", group = "round", events = { 37, 38, 39, 40, 41, 42, 43, 44, 45, 34, 35, 36 }, dated = 12, labels = {}, icon = "INV_Drink_05", about = "The Brew of the Month Club's vendors in Ironforge and Orgrimmar have another brew every month." },
	{ id = "booty", name = "Gurubashi Arena Booty Run", group = "round", events = { 16 }, icon = "INV_Box_01", about = "Short John Mithril puts a chest in the middle of the Gurubashi Arena, where everyone may fight everyone for it." },
	{ id = "madness", name = "Edge of Madness", group = "round", events = { 27, 28, 29, 30 }, dated = 4, labels = { [27] = "Gri'lek", [28] = "Hazza'rah", [29] = "Renataki", [30] = "Wushoolay" }, icon = "INV_Misc_Idol_02", about = "The Brazier of Madness in Zul'Gurub calls one of four trolls, another one every two weeks." },
}
local byEvent, asked = {}, {}
for i, e in ipairs(list) do
	e.order, e.era, e.windows, e.icon = i, 0, {}, ICONS .. e.icon
	for _, id in ipairs(e.events) do byEvent[id] = e end
	for n = 1, e.dated or 1 do table.insert(asked, e.events[n]) end
	if e.id == "brews" then for month, id in ipairs(e.events) do e.labels[id] = MONTHS[month] end end
end

local function saved()
	-- Food and drink starts closed: every feast sells the same.
	JournalCharDB.tofuEvents = JournalCharDB.tofuEvents or { folds = { food = true } }
	return JournalCharDB.tofuEvents
end

J.RegisterViews(KEY, { E = true, A = true, H = true, C = true })
J.UseFilter(KEY, { J.Filters.Choices("Availability", {
	{ "running", "On now", function (e) return e.on == true end },
	{ "coming", "Still to come", function (e) return not e.on end },
}) })

-----------------------------------------
-- times, in the player's own

local DAY = 86400

-- "Oct 18", with the year when it is another one; a contest of a few hours has its weekday and hours.
local function dayText(t, now)
	local text = date("%b ", t) .. tonumber(date("%d", t)) -- own: a day to come, as "Oct 18", and no record
	return date("%Y", t) ~= date("%Y", now) and text .. ", " .. date("%Y", t) or text -- own: the same
end
local function windowText(w, now)
	if w.stop - w.start < DAY / 2 then
		return date("%a ", w.start) .. dayText(w.start, now) .. ", " .. date("%H:%M", w.start) .. " to " .. date("%H:%M", w.stop) -- own: the same
	end
	return dayText(w.start, now) .. " to " .. dayText(w.stop, now)
end
local function inText(seconds)
	if seconds >= DAY then
		local days = math.floor(seconds / DAY)
		return days == 1 and "in 1 day" or "in " .. days .. " days"
	end
	return "in " .. J.Duration(math.max(60, seconds))
end
local function leftText(seconds)
	return (inText(seconds):gsub("^in ", "")) .. " left"
end

-- The window that runs, or the next one, by the clock now.
local function current(e)
	local now = time()
	for _, w in ipairs(e.windows) do if w.stop > now then return w, w.start <= now end end
end

-----------------------------------------
-- the data

local known
local FRESH = 60

local function take(result)
	-- The server's clock against this one.
	local ahead = (tonumber(result.meta[2]) or time()) - time()
	for _, e in ipairs(list) do e.windows, e.on, e.endless = {}, false, false end
	for _, r in ipairs(result.rows) do
		local e = byEvent[tonumber(r[1]) or 0]
		if e then
			if tonumber(r[2]) == 1 then e.on = true end
			if tonumber(r[3]) == 1 then e.endless = true end
			for i = 4, #r - 1, 2 do table.insert(e.windows, { start = tonumber(r[i]) - ahead, stop = tonumber(r[i + 1]) - ahead, event = tonumber(r[1]) }) end
		end
	end
	for _, e in ipairs(list) do
		table.sort(e.windows, function (a, b)
			if a.start ~= b.start then return a.start < b.start end
			return a.event < b.event
		end)
	end
	known = { list = list, at = GetTime() }
end

local function load(_, done)
	J.Request("WEV", { table.concat(asked, ".") }, function (result)
		if result then take(result) end
		done(result and known or nil)
	end)
end

local goodsOf = {}
J.On("CACHE_RESET", function () known, goodsOf = nil, {} end)

local SIDES = { "A", "H" }
local function parseEvent(result)
	local out = { places = {}, bosses = {}, quests = {}, decks = {}, tickets = {} }
	local boss, handIn = {}, {}
	for _, r in ipairs(result.rows) do
		local function n(i) return tonumber(r[i]) or 0 end
		local function s(i) return J.Unescape(tostring(r[i])) end
		if r[1] == "P" then
			out.places[n(2)] = { zone = n(3), x = n(4) / 1000, y = n(5) / 1000 }
		elseif r[1] == "B" then
			local b = { creature = n(3), event = n(4), low = n(5), high = n(6), era = n(7), finder = n(8) > 0, instance = n(9), zone = n(10), x = n(11) / 1000, y = n(12) / 1000, where = s(13), name = s(14), loot = {} }
			boss[n(2)] = b
			table.insert(out.bosses, b)
		elseif r[1] == "L" and boss[n(2)] then
			table.insert(boss[n(2)].loot, { box = n(3) == 1, item = n(4), chance = n(5), quality = n(6), quest = n(7) == 1, name = s(8) })
		elseif r[1] == "Q" then
			table.insert(out.quests, { quest = n(2), faction = SIDES[n(3)], era = n(4), repeats = tostring(r[5]), A = n(6) == 1, H = n(7) == 1, C = n(8) == 1, shown = n(9) == 1, level = n(10), name = s(11) })
		elseif r[1] == "X" then
			local x = handIn[n(2)]
			if not x then
				x = { quest = n(2), item = n(3), count = n(4), era = n(6), itemName = s(11), rewards = {} }
				handIn[n(2)] = x
				table.insert(r[5] == "T" and out.tickets or out.decks, x)
			end
			table.insert(x.rewards, { item = n(7), quality = n(8), choice = n(9) == 1, name = s(10) })
		end
	end
	for _, b in ipairs(out.bosses) do
		table.sort(b.loot, function (a, c)
			if a.quality ~= c.quality then return a.quality > c.quality end
			if a.chance ~= c.chance then return a.chance > c.chance end
			return a.name < c.name
		end)
	end
	table.sort(out.tickets, function (a, b)
		if a.count ~= b.count then return a.count > b.count end
		return a.quest < b.quest
	end)
	table.sort(out.decks, function (a, b)
		if a.rewards[1].quality ~= b.rewards[1].quality then return a.rewards[1].quality > b.rewards[1].quality end
		return a.quest > b.quest
	end)
	return out
end

-- The same good of another town's fair, or of another of its vendors, is one, with all the vendors.
local function mergeGoods(e, goods)
	local out, by = {}, {}
	for _, g in ipairs(goods) do
		local id = g.id:gsub("^%d+/", "")
		local same = by[id]
		if same then
			for _, v in ipairs(g.vendors) do table.insert(same.vendors, v) end
			if g.faction ~= same.faction then same.faction = nil end
			same.era = math.min(same.era, g.era)
		else
			by[id] = g
			table.insert(out, g)
		end
	end
	-- Most of the drinks at the feasts are plain consumables, as the candles and recipes of other holidays are.
	for _, g in ipairs(out) do g.food = g.class == 0 and #g.cost == 0 and (g.subclass == 5 or e.feast and g.subclass == 0) end
	table.sort(out, function (a, b)
		if a.quality ~= b.quality then return a.quality > b.quality end
		if a.name ~= b.name then return a.name < b.name end
		return a.id < b.id
	end)
	return out
end

local function loadEvent(e, done)
	local out, waiting = nil, 3
	local function ready()
		waiting = waiting - 1
		if waiting > 0 then return end
		if out then out.goods = goodsOf[e.id] end
		done(out or { failed = true })
	end
	local ids = table.concat(e.events, ".")
	J.Request("WEVI", { ids }, function (result)
		out = result and parseEvent(result)
		ready()
	end)
	J.Accomplish.Load(function () ready() end)
	if goodsOf[e.id] and goodsOf[e.id].stage == J.state then ready() return end
	J.LoadGoods("E", e.events, function (goods)
		if goods then
			goods = mergeGoods(e, goods)
			goods.stage = J.state
			goodsOf[e.id] = goods
		end
		ready()
	end)
end

local function achievementsOf(e)
	local A, out = J.Accomplish, {}
	if e.achievements then
		for _, id in ipairs(e.achievements) do table.insert(out, A.byId and A.byId[id]) end
	elseif e.category then
		for _, a in ipairs(A.entries or {}) do
			if not A.Has(a.flags, A.FLAG_STATISTIC) and A.Info(a.id).category == e.category then table.insert(out, a) end
		end
	end
	return out
end

-----------------------------------------
-- the list's rows

local function drawRow(b, e)
	local w, on = current(e)
	local desc, figure = "The server has no date for it", ""
	if e.endless then
		desc = "|cff66ff66On now, until further notice|r"
	elseif w and on then
		desc = "|cff66ff66On now|r" .. (w.stop - w.start < DAY / 2 and ", until " .. date("%H:%M", w.stop) or ", until " .. dayText(w.stop, time())) -- own: an hour to come
	elseif w then
		desc, figure = windowText(w, time()), inText(w.start - time())
	end
	local label = w and e.labels and e.labels[w.event]
	if label and e.group ~= "holiday" then desc = desc .. ", " .. label end
	b:Fill({ icon = e.icon, name = e.name, figure = figure, desc = desc })
end

-----------------------------------------
-- the card

local ROW = 36
local MOST_ROWS = 40
local bossShown = {} -- [event entry] = the creature last picked for its model
local REPEATS = { D = "Daily", W = "Weekly", M = "Monthly", R = "Repeatable", Y = "Once a year" }

local function buildDetail(d, page)
	local function newRow()
		local b = CreateFrame("Button", nil, d.content)
		b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		J.CreateEntryRow(b)
		J.CreateHighlight(b, 0.2)
		b:SetScript("OnEnter", function (self)
			local o = self.line
			if o.item then
				J.ShowItemTooltip(self, o.item)
			elseif o.tip then
				GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
				GameTooltip:SetText(o.name, 1, 0.82, 0)
			end
			if o.tip then
				o.tip(GameTooltip)
				GameTooltip:Show()
			end
		end)
		b:SetScript("OnLeave", function () GameTooltip:Hide() end)
		b:SetScript("OnClick", function (self)
			local o = self.line
			if o.click then o.click() elseif o.item and not J.HandleItemClick(o.item, o.name, o.quality) then J.OpenItemClick(o.item, o.name, o.quality) end
		end)
		return b
	end
	d.rows = d.Pool(newRow)
	-- A good's row, with a button that flags its nearest vendor.
	d.goods = d.Pool(function ()
		local b = newRow()
		b.map = J.CreateButton(b, "Map", 40, 16)
		b.map:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -2, 2)
		b.map:SetScript("OnClick", function () J.FlagVendor(b.line.good, b.line.good.vendors[1]) end)
		b.marks:ClearAllPoints()
		b.marks:SetPoint("BOTTOMRIGHT", b.map, "BOTTOMLEFT", -4, 0)
		return b
	end)
	local function place(b, o)
		b.line = o
		b:SetSize(d.width, ROW)
		d.Put(b, 0, ROW)
		return b
	end
	-- One line: core's row (Fill's fields) with { item, quality, tip(tooltip), click }.
	function d.Row(o)
		place(d.rows:Get(), o):Fill(o)
	end
	function d.Good(g)
		local o = { good = g, item = g.item, name = g.name, quality = g.quality, tip = function (tip)
			tip:AddLine(" ")
			for i, v in ipairs(g.vendors) do
				if i > 8 then tip:AddLine("And " .. #g.vendors - 8 .. " more vendors", 0.8, 0.8, 0.8) break end
				tip:AddLine("Sold by " .. v.name .. ", " .. v.zone, 0.8, 0.8, 0.8)
			end
		end }
		J.DrawGoodRow(place(d.goods:Get(), o), g)
	end
	d.buttons = d.Pool(function ()
		local b = J.CreateButton(d.content, "", 44, 18)
		b:SetScript("OnClick", function (self) self.click() end)
		return b
	end)
	-- Buttons side by side: { text, width, click }.
	function d.Buttons(all)
		local x = 0
		for _, o in ipairs(all) do
			local b = d.buttons:Get()
			b:SetText(o[1])
			b:SetWidth(o[2])
			b.click = o[3]
			d.Put(b, x, 0)
			x = x + o[2] + 4
		end
		d.y = d.y + 22
	end
	d.boxes = d.Pool(function ()
		return J.CreateAchievementBox(d.content, { onResize = function (box) if not box.drawing then page.DrawDetail() end end })
	end)
	d.page = page
end

local function openSpot(zone, spot, name, icon)
	J.OpenExploreSpot(zone, { x = spot.x, y = spot.y, name = name, place = J.WORLD_ZONES[zone].name, icon = icon })
end
local function hasMap(spot) return spot and J.WORLD_ZONES[spot.zone] and spot.x >= 0 and spot.y >= 0 end

local function drawDates(d, e, x)
	local now = time()
	if e.endless then d.Line("On now, until further notice.", 0.4, 1, 0.4) return end
	if #e.windows == 0 then d.Note("The server has no date for it.") end
	for i, w in ipairs(e.windows) do
		if i > (e.dated and 4 or 3) then break end
		if w.stop > now then
			local label = e.labels and e.labels[w.event]
			local on = w.start <= now
			local text = windowText(w, now) .. (label and ": " .. label or "")
			d.Line(text .. "  |cff" .. (on and "66ff66" .. leftText(w.stop - now) or "b0b0b0" .. inText(w.start - now)) .. "|r")
			local spot = x and x.places and x.places[w.event]
			if hasMap(spot) then d.Buttons({ { "Map", 44, function () openSpot(spot.zone, spot, e.name, e.icon) end } }) end
		end
	end
	d.Note("In your own time zone.")
end

local function bossOf(e, x)
	local w = current(e)
	local first
	for _, b in ipairs(x and x.bosses or {}) do
		if b.creature > 0 then
			if b.creature == bossShown[e.id] then return b end
			-- of the four of Zul'Gurub, the one that is there now
			if not first or #x.bosses > 1 and w and b.event == w.event then first = b end
		end
	end
	return first
end

local function drawBosses(d, e, x, shown)
	for _, b in ipairs(x.bosses) do
		local locked = J.StageLocked(b.era)
		local level = b.creature == 0 and "" or "level " .. (b.low < b.high and b.low .. " to " .. b.high or b.high)
		d.Row({ icon = ICONS .. (b.creature > 0 and "INV_Misc_Bone_HumanSkull_01" or "INV_Box_01"), name = b.name, figure = level, locked = locked, desc = b.where .. (b.finder and ", by the Dungeon Finder" or "") .. (locked and "  " .. J.StageTag(b.era) or ""),
			click = #x.bosses > 1 and function ()
				bossShown[e.id] = b.creature
				d.page.DrawDetail()
			end or nil,
			tip = #x.bosses > 1 and function (tip) tip:AddLine("Click for its model and loot.", 0.1, 1, 0.1) end or nil })
		if #x.bosses == 1 or b == shown then
			local buttons = {}
			if b.finder then table.insert(buttons, { "Dungeon Finder", 110, function () J.OpenSection("lfd") end }) end
			if b.instance > 0 then table.insert(buttons, { "Open dungeon page", 130, function () J.OpenInstance(b.instance) end }) end
			if hasMap(b) then table.insert(buttons, { "Map", 44, function () openSpot(b.zone, b, b.name, ICONS .. "INV_Misc_Bone_HumanSkull_01") end }) end
			if #buttons > 0 then d.Buttons(buttons) end
		end
	end
end

local function drawLoot(d, b)
	local boxed
	for _, l in ipairs(b.loot) do boxed = boxed or l.box end
	if boxed then d.Note("The first run of the day through the Dungeon Finder gives a box with loot of its own.") end
	for _, l in ipairs(b.loot) do
		local red, green, blue = J.QualityColor(l.quality)
		d.Row({ item = l.item, quality = l.quality, icon = J.ItemIcon(l.item), name = GetItemInfo(l.item) or l.name, color = { red, green, blue }, figure = J.Chance(l.chance), desc = l.quest and "Only with its quest" or l.box and "In the box of the first run" or b.creature > 0 and "From the boss" or "In the chest" })
	end
end

local function inView(q, view)
	if view == "C" then return q.shown end
	return view == "E" or not q.faction or q.faction == view
end
local function doneIn(q, view)
	if view == "E" then return q.A or q.H end
	return q[view]
end

-- Quests of the same name (a candy bucket in every inn, the elders of the Lunar Festival) are one row.
local function questRows(x, view)
	local out, by, done, total = {}, {}, 0, 0
	for _, q in ipairs(x.quests) do
		if inView(q, view) then
			total = total + 1
			if doneIn(q, view) then done = done + 1 end
			local name = q.name:match(" the Elder$") and "The elders" or q.name
			local key = name .. "/" .. q.repeats
			local g = by[key]
			if not g then
				g = { name = name, repeats = q.repeats, era = q.era, done = 0, quests = {} }
				by[key] = g
				table.insert(out, g)
			end
			table.insert(g.quests, q)
			if doneIn(q, view) then g.done = g.done + 1 else g.open = g.open or q end
			g.era = math.min(g.era, q.era)
		end
	end
	local ORDER = { D = 1, W = 2, M = 3 }
	table.sort(out, function (a, b)
		local p, q = ORDER[a.repeats] or 4, ORDER[b.repeats] or 4
		if p ~= q then return p < q end
		if #a.quests ~= #b.quests then return #a.quests > #b.quests end
		if a.name ~= b.name then return a.name < b.name end
		return a.repeats < b.repeats
	end)
	return out, done, total
end

local function drawQuests(d, rows)
	if #rows == 0 then d.Note("It has no quests for this view.") end
	for i, g in ipairs(rows) do
		if i > MOST_ROWS then d.Note("And " .. #rows - MOST_ROWS .. " more, on Quests.") break end
		local target, many = g.open or g.quests[1], #g.quests > 1
		local locked = J.StageLocked(g.era)
		local parts = {}
		if REPEATS[g.repeats] then table.insert(parts, REPEATS[g.repeats]) end
		if not many and target.level > 0 then table.insert(parts, "level " .. target.level) end
		if locked then table.insert(parts, J.StageTag(g.era)) end
		d.Row({ done = g.done == #g.quests, bright = g.done > 0 and g.done < #g.quests and 0.7 or nil, name = g.name, figure = many and J.Count(g.done, #g.quests) or "", desc = table.concat(parts, ", "), locked = locked, marks = not many and target or nil,
			click = function () Journal.OpenQuest(target.quest) end,
			tip = function (tip) tip:AddLine(many and "Click to open the first one that is not done." or "Click to open the quest.", 0.1, 1, 0.1) end })
	end
end

-- Hand-ins of the Darkmoon Faire: what comes back, for what.
local function drawHandIns(d, all, tickets)
	for _, h in ipairs(all) do
		local r, carried = h.rewards[1], GetItemCount(h.item) or 0
		local red, green, blue = J.QualityColor(r.quality)
		local locked = J.StageLocked(h.era)
		local name = GetItemInfo(r.item) or r.name
		d.Row({ item = r.item, quality = r.quality, icon = J.ItemIcon(r.item), name = name, color = { red, green, blue }, locked = locked,
			figure = tickets and (carried >= h.count and "|cff66ff66" or "|cffff6666") .. J.Number(h.count) .. "|r |T" .. J.ItemIcon(h.item) .. ":13:13:0:-1|t" or carried > 0 and "|cff66ff66you have it|r" or "",
			desc = (tickets and "Prize tickets" or h.itemName) .. (#h.rewards > 1 and ", " .. #h.rewards .. " to choose from" or "") .. (locked and "  " .. J.StageTag(h.era) or ""),
			tip = #h.rewards > 1 and function (tip)
				tip:AddLine(" ")
				for _, o in ipairs(h.rewards) do tip:AddLine(GetItemInfo(o.item) or o.name, J.QualityColor(o.quality)) end
			end or nil })
	end
end

local function drawGoods(d, goods)
	local food = {}
	local shown = 0
	for _, g in ipairs(goods) do
		if g.food then table.insert(food, g) else
			d.Good(g)
			shown = shown + 1
		end
	end
	if #food == 0 then return end
	if d.Fold("food", "Food and drink", J.Number(#food)) then
		for _, g in ipairs(food) do d.Good(g) end
	end
end

local function drawDetail(d, e, x)
	local view = J.ViewFor(KEY)
	local shown = bossOf(e, x)
	if shown then J.ShowCreature(d.model, shown.creature, J.StageLocked(shown.era)) else d.NoModel() end
	d.Line(e.name, 1, 0.82, 0, "GameFontNormalLarge")
	d.Line(e.about, 0.9, 0.9, 0.9)

	if d.Fold("dates", e.group == "faire" and "Dates and place" or "Dates") then drawDates(d, e, x) end
	if not x or x.failed then
		d.Gap(6)
		d.Note(x and "The server did not answer. Pick the event again to retry." or "Loading...")
		return
	end
	if #x.bosses > 0 then
		local chest = x.bosses[1].creature == 0
		if d.Fold("bosses", chest and "Treasure" or "Bosses", J.Number(#x.bosses)) then drawBosses(d, e, x, shown) end
		local b = shown or x.bosses[1]
		if #b.loot > 0 and d.Fold("loot", #x.bosses > 1 and "Loot of " .. b.name or "Loot", J.Number(#b.loot)) then drawLoot(d, b) end
	end
	if #x.decks > 0 and d.Fold("decks", "Card decks", J.Number(#x.decks)) then drawHandIns(d, x.decks) end
	if #x.tickets > 0 and d.Fold("tickets", "Prize tickets", "you have " .. J.Number(GetItemCount(TICKET) or 0)) then drawHandIns(d, x.tickets, true) end
	if #x.quests > 0 then
		local rows, done, total = questRows(x, view)
		if d.Fold("quests", "Quests", J.Count(done, total)) then drawQuests(d, rows) end
	end
	if not x.goods then
		d.Gap(6)
		d.Note("The server did not say what its vendors sell. Pick the event again to retry.")
	elseif #x.goods > 0 and d.Fold("goods", "Goods", J.Number(#x.goods)) then
		drawGoods(d, x.goods)
	end
	local achievements = achievementsOf(e)
	if #achievements > 0 then
		d.Gap(8)
		local box = d.boxes:Get()
		box.drawing = true
		box:SetWidth(d.width)
		d.Put(box, 0, 0)
		box:SetData("events-" .. e.id, "Achievements", achievements, view)
		box.drawing = false
		d.Gap(box:GetContentHeight() + 4)
	end
end

-----------------------------------------
-- the page

-- What is on first, then what comes next.
local function sort(entries)
	local now, at = time(), {}
	for _, e in ipairs(entries) do
		local w, on = current(e)
		at[e] = (e.endless or on) and 0 or w and w.start or math.huge
		if e.endless then at[e] = -1 end
		if at[e] == 0 then at[e] = (w.stop - now) / 1e10 end
	end
	table.sort(entries, function (a, b)
		if at[a] ~= at[b] then return at[a] < at[b] end
		return a.order < b.order
	end)
end

local NOW = { id = "now", order = 0, name = "On now", icon = ICONS .. "INV_Misc_PocketWatch_01" }
local function monthPath(e)
	local w, on = current(e)
	if e.endless or on then return { NOW } end
	if not w then return { { id = "never", order = 99, name = "No date", icon = ICONS .. "INV_Misc_QuestionMark" } } end
	local month, year = tonumber(date("%m", w.start)), tonumber(date("%Y", w.start)) -- own: the month's number, not a date to read
	local ahead = (year - tonumber(date("%Y", time()))) * 12 + month - tonumber(date("%m", time())) -- own: the same
	return { { id = "month" .. month, order = 1 + ahead, name = MONTHS[month], icon = ICONS .. "INV_Misc_Note_01" } }
end

local function find(text, _, done)
	local words, out, has = text:lower(), {}, {}
	J.Request("WEVF", { (text:gsub("[:;,|%%]", " ")) }, function (result)
		for _, r in ipairs(result and result.rows or {}) do
			local e = byEvent[tonumber(r[1]) or 0]
			if e then has[e] = true end
		end
		for _, e in ipairs(list) do if has[e] or e.name:lower():find(words, 1, true) then table.insert(out, e) end end
		done(out)
	end)
end

local function build(panel)
	J.CreateCatalogPage(panel, {
		key = KEY, saved = saved, loading = "Loading the dates...", itemInfo = true,
		data = {
			peek = function () return known and { list = list } or nil end,
			load = function (view, done) load(view, function (data) done(data and { list = list } or nil) end) end,
			outdated = function () return not known or GetTime() - known.at >= FRESH end,
			items = function (data) return data.list end,
			report = function () end,
		},
		organize = {
			all = { name = "All", icon = ICONS .. "INV_Misc_Ticket_Tarot_Stack_01", tip = "Every event, what is on now first." },
			orders = {
				{ key = "kind", name = "By kind", tip = "Holidays, the Darkmoon Faire, fishing contests, and what always comes around.", path = function (e) return { GROUPS[e.group] } end },
				{ key = "month", name = "By month", tip = "What is on now, then the month each one comes next.", path = monthPath },
			},
			count = function () return 0, 0 end,
		},
		search = { hint = "Search events and items", least = 2, delay = 0.4, ask = find },
		list = { width = 330, draw = drawRow, sort = sort },
		detail = {
			model = 190, kind = "panel", build = buildDetail, draw = drawDetail, load = loadEvent,
			intro = function () return "World Events", "Pick an event to see when it is on, its bosses and their loot, its quests, and what its vendors sell." end,
		},
	})
	J.OnPurse(function () if panel:IsVisible() and panel.Page.picked then panel.Page.DrawDetail() end end)
end

Journal.TofuTab(KEY, {
	enabled = true,
	icon = ICONS .. "INV_Holiday_Christmas_Present_01",
	build = build,
	onShow = function (panel) if panel.Page then panel.Page.Open() end end,
})

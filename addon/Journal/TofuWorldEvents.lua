-- Tofu Worldview fork: World's World Events sub-tab: a calendar in the look of the game's own, with every holiday, fair, contest, and Call to Arms, and what the game's calendar has of this character's (guild events, invitations, raid resets). A click on one gives its card, in the look of the Quests and Reputations panels: when it is on, its bosses, its quests, what its vendors sell, and its achievements. A row that leads somewhere is its own link: a boss opens on its dungeon's page, which has its model and loot; only what stands in the open world has its loot here. The calendar button at the minimap opens it (TofuRedirect.lua). Nothing here has a count: Quests and Accomplishments count the same things. The month is drawn by TofuWorldCalendar.lua, the card by core's detail panel (CoreDetail.lua) with core's goods (CoreVendorGoods.lua, kind E). Server side: src/JournalTofuWorldEvents.cpp (WEV, WEVI, WEVF).
--
-- An entry is core's (era) with { id, name, short (in a day, when the name is too long there), group, icon, about, events (its game_event IDs, the ones its dates are read from first), dated (how many of them those are, 1 when nil), labels (what each of them is, by ID), art (its picture in the game's calendar, by event when there are several), once (true, or by event: only its first day has it), often (it comes every few hours: on no day), plain (no card on the server), feast (its plain consumables are drinks), category or achievements (the client's category, or IDs), windows = { { start, stop, event } } in the client's clock, a year back and ahead, endless }.
-- What the game's calendar has is an entry too, with own = true and { year, month, day, hour, minute, kind (its calendarType), title, status, by }.

local J = Journal
local KEY = "events"
local ICONS = "Interface\\Icons\\"
local HOLIDAYS = "Interface\\Calendar\\Holidays\\Calendar_"

local TICKET = 19182
local DAY = 86400
local MONTHS_AWAY = 12 -- how far the calendar goes, both ways
local FRESH = 60

local list = {
	{ id = "newyear", art = "DefaultHoliday", name = "New Year's Eve", group = "holiday", events = { 6 }, icon = "INV_Drink_04", about = "Fireworks and free drinks in the great cities, for the last night of the year." },
	{ id = "lunar", art = "LunarFestival", name = "Lunar Festival", group = "holiday", events = { 7 }, category = 160, icon = "Achievement_WorldEvent_Lunar", about = "The druids of Moonglade honor their elders. Each elder in the world gives a Coin of Ancestry." },
	{ id = "love", art = "LoveInTheAir", name = "Love is in the Air", group = "holiday", events = { 8 }, category = 187, icon = "Achievement_WorldEvent_Valentine", about = "Gifts, chocolates, and love tokens, and the Crown Chemical Company with a poison of its own." },
	{ id = "noble", art = "Noblegarden", name = "Noblegarden", group = "holiday", events = { 9 }, category = 159, icon = "Achievement_Noblegarden_Chocolate_Egg", about = "The hunt for painted eggs in the starting towns. Each holds chocolate, and sometimes more." },
	{ id = "children", art = "ChildrensWeek", name = "Children's Week", group = "holiday", events = { 10 }, category = 163, icon = "Ability_Hunter_BeastCall", about = "Show an orphan the world, and keep one of the orphan's pets." },
	{ id = "midsummer", art = "Midsummer", name = "Midsummer Fire Festival", group = "holiday", events = { 1 }, category = 161, icon = "INV_SummerFest_Symbol_High", about = "Honor your own side's bonfires, put out the other's, and stop the Frost Lord Ahune." },
	{ id = "fireworks", art = "DefaultHoliday", name = "Fireworks Spectacular", group = "holiday", events = { 72 }, icon = "INV_Misc_MissileSmall_Red", about = "One night of fireworks over the great cities." },
	{ id = "harvest", art = "HarvestFestival", name = "Harvest Festival", group = "holiday", events = { 11 }, icon = "INV_Misc_Food_12", about = "A feast at the gates of Ironforge and Orgrimmar for the heroes who fell." },
	{ id = "pirates", art = "PiratesDay", name = "Pirates' Day", group = "holiday", events = { 50 }, achievements = { 3457 }, icon = "INV_Helmet_66", about = "The Dread Captain DeMeza calls for a crew in Booty Bay." },
	{ id = "brewfest", art = "Brewfest", name = "Brewfest", group = "holiday", events = { 24, 70, 91 }, feast = true, category = 162, icon = "INV_Holiday_BrewfestBuff_01", about = "Ram races, beer, and the Dark Iron dwarves outside Ironforge and Orgrimmar. Its tokens buy the brewers' wares." },
	{ id = "hallow", art = "HallowsEnd", name = "Hallow's End", group = "holiday", events = { 12 }, category = 158, icon = "INV_Misc_Food_59", about = "Candy at every inn, fires to put out, and the Headless Horseman in his grave." },
	{ id = "dead", art = "DayOfTheDead", name = "Day of the Dead", group = "holiday", events = { 51 }, achievements = { 3456 }, icon = "INV_Misc_Bone_HumanSkull_01", about = "Dance with Catrina and cook for the dead in the graveyards of the great cities." },
	{ id = "pilgrim", art = "HarvestFestival", name = "Pilgrim's Bounty", group = "holiday", events = { 26 }, category = 14981, icon = "Achievement_WorldEvent_Thanksgiving", about = "Laid tables outside the cities. Its cooks take a beginner to the top of Classic cooking." },
	{ id = "veil", art = "WinterVeil", name = "Winter Veil", group = "holiday", events = { 2, 52 }, dated = 2, labels = { [52] = "Presents under the trees" }, once = { [52] = true }, category = 156, icon = "Achievement_WorldEvent_Merrymaker", about = "Greatfather Winter's feast in Ironforge and Orgrimmar." },

	{ id = "faire", art = { [4] = "DarkmoonFaireElwynn", [5] = "DarkmoonFaireMulgore", [3] = "DarkmoonFaireTerokkar" }, name = "Darkmoon Faire", group = "faire", events = { 4, 5, 3 }, dated = 3, labels = { [4] = "Elwynn Forest", [5] = "Mulgore", [3] = "Terokkar Forest" }, feast = true, icon = "INV_Misc_Ticket_Tarot_Maelstrom_01", about = "Silas Darkmoon's traveling fair, for a week of every month." },

	{ id = "stranglethorn", short = "Stranglethorn Fishing", art = "FishingExtravaganza", name = "Stranglethorn Fishing Extravaganza", group = "fishing", events = { 15, 14, 62, 90 }, achievements = { 306 }, icon = "Trade_Fishing", about = "The first to bring 40 Speckled Tastyfish from the coast of Stranglethorn to Booty Bay wins." },
	{ id = "kaluak", art = "FishingExtravaganza", name = "Kalu'ak Fishing Derby", group = "fishing", events = { 64, 63 }, icon = "Trade_Fishing", about = "The first to bring a Blacktip Shark to Elder Clearwater in Dalaran wins." },

	{ id = "brews", once = true, name = "Brew of the Month", group = "round", events = { 37, 38, 39, 40, 41, 42, 43, 44, 45, 34, 35, 36 }, dated = 12, labels = {}, icon = "INV_Drink_05", about = "The Brew of the Month Club's vendors in Ironforge and Orgrimmar have another brew every month." },
	{ id = "booty", often = true, name = "Gurubashi Arena Booty Run", group = "round", events = { 16 }, icon = "INV_Box_01", about = "Short John Mithril puts a chest in the middle of the Gurubashi Arena, where everyone may fight everyone for it." },
	{ id = "madness", once = true, name = "Edge of Madness", group = "round", events = { 27, 28, 29, 30 }, dated = 4, labels = { [27] = "Gri'lek", [28] = "Hazza'rah", [29] = "Renataki", [30] = "Wushoolay" }, icon = "INV_Misc_Idol_02", about = "The Brazier of Madness in Zul'Gurub calls one of four trolls, another one every two weeks." },

	{ id = "ctaav", name = "Call to Arms: Alterac Valley", group = "arms", events = { 18 }, plain = true, icon = "Ability_Mount_WhiteDireWolf" },
	{ id = "ctawg", name = "Call to Arms: Warsong Gulch", group = "arms", events = { 19 }, plain = true, icon = "INV_Misc_Rune_07" },
	{ id = "ctaab", name = "Call to Arms: Arathi Basin", group = "arms", events = { 20 }, plain = true, icon = "INV_Jewelry_Amulet_07" },
	{ id = "ctaeye", name = "Call to Arms: Eye of the Storm", group = "arms", events = { 21 }, plain = true, icon = "Spell_Nature_EyeOfTheStorm" },
	{ id = "ctasota", name = "Call to Arms: Strand of the Ancients", group = "arms", events = { 53 }, plain = true, icon = "INV_Jewelry_Amulet_01" },
	{ id = "ctaioc", name = "Call to Arms: Isle of Conquest", group = "arms", events = { 54 }, plain = true, icon = "INV_Jewelry_Necklace_22" },
}
local byEvent, asked = {}, {}
for i, e in ipairs(list) do
	e.order, e.era, e.windows, e.icon = i, 0, {}, ICONS .. e.icon
	if e.group == "arms" then e.short, e.art, e.about = "Call to Arms", "DefaultHoliday", "Winning this battleground pays the Call to Arms bonus while it lasts." end
	for _, id in ipairs(e.events) do byEvent[id] = e end
	for n = 1, e.dated or 1 do table.insert(asked, e.events[n]) end
	if e.id == "brews" then for month, id in ipairs(e.events) do e.labels[id] = J.MONTHS[month] end end
end

local function saved()
	-- Food starts closed: every feast sells the same. ahead: the server's clock against this one.
	JournalCharDB.tofuEvents = JournalCharDB.tofuEvents or { folds = { food = true } }
	return JournalCharDB.tofuEvents
end

J.RegisterViews(KEY, { E = true, A = true, H = true, C = true })
local function kind(group, name, tip) return { group, name, function (e) return e.group == group end, nil, tip } end
J.UseFilter(KEY, { J.Filters.Choices("On the calendar", {
	kind("holiday", "Holidays"), kind("faire", "Darkmoon Faire"), kind("fishing", "Fishing contests"), kind("arms", "Call to Arms"),
	kind("round", "Always coming around", "What comes back every month, every two weeks, or every few hours."),
	kind("raid", "Raid resets"), kind("own", "Guild events and invitations"),
}) })

-----------------------------------------
-- times, in the player's own

local function clock(hour, minute)
	return GameTime_GetFormattedTime and GameTime_GetFormattedTime(hour, minute, true) or ("%d:%02d"):format(hour, minute)
end
local function clockOf(t)
	local at = date("*t", t)
	return clock(at.hour, at.min)
end
-- "Oct 18", with the year when it is another one.
local function dayText(t, now)
	local at = date("*t", t)
	local text = J.MONTHS[at.month]:sub(1, 3) .. " " .. at.day
	return at.year ~= date("*t", now).year and text .. ", " .. at.year or text
end
local function weekday(t) return J.WEEKDAYS[date("*t", t).wday] end
local function isShort(w) return w.stop - w.start < DAY / 2 end
-- A window that ends at midnight ends on the day before.
local function windowText(w, now)
	if isShort(w) then return weekday(w.start):sub(1, 3) .. " " .. dayText(w.start, now) .. ", " .. clockOf(w.start) .. " to " .. clockOf(w.stop) end
	local first, last = dayText(w.start, now), dayText(w.stop - 1, now)
	return first == last and first or first .. " to " .. last
end
local function inText(seconds)
	if seconds >= DAY then
		local days = math.floor(seconds / DAY)
		return days == 1 and "in 1 day" or "in " .. days .. " days"
	end
	return "in " .. J.Duration(math.max(60, seconds))
end
local function leftText(seconds) return (inText(seconds):gsub("^in ", "")) .. " left" end

-- The window that runs, or the next one, by the clock now.
local function current(e)
	local now = time()
	for _, w in ipairs(e.windows) do if w.stop > now then return w, w.start <= now end end
end

-----------------------------------------
-- the data

local known

local function take(result)
	local now, db = time(), saved()
	-- An answer kept from before says what time it was then.
	if not J.IsKept() then db.ahead = (tonumber(result.meta[2]) or now) - now end
	local ahead = db.ahead or 0
	local first, last = now - (MONTHS_AWAY + 2) * 31 * DAY, now + (MONTHS_AWAY + 2) * 31 * DAY
	for _, e in ipairs(list) do e.windows, e.endless, e.gated = {}, false, false end
	for _, r in ipairs(result.rows) do
		local gate = r[1] == "G" and byEvent[tonumber(r[2]) or 0]
		if gate then gate.gated = true end
		local event = tonumber(r[1]) or 0
		local e, period, last_ = byEvent[event], tonumber(r[4]) or 0, tonumber(r[5]) or 0
		if e then
			if tonumber(r[3]) == 1 then e.endless = true end
			local function add(start, stop) if stop > first and start < last then table.insert(e.windows, { start = start, stop = stop, event = event }) end end
			local start, stop = (tonumber(r[6]) or 0) - ahead, (tonumber(r[7]) or 0) - ahead
			if period > 0 and r[7] then
				local from, till = e.often and now - DAY or first, math.min(e.often and now + DAY or last, last_ - ahead)
				local n = math.max(0, math.floor((from - start) / period))
				while start + n * period < till do
					add(start + n * period, math.min(stop + n * period, last_ - ahead))
					n = n + 1
				end
			else
				for i = 6, #r - 1, 2 do add(tonumber(r[i]) - ahead, tonumber(r[i + 1]) - ahead) end
			end
		end
	end
	for _, e in ipairs(list) do
		table.sort(e.windows, function (a, b)
			if a.start ~= b.start then return a.start < b.start end
			return a.event < b.event
		end)
	end
	known = { at = J.Now() }
end

-- Asks when everything is on, unless that was asked a minute ago. done(asked)
local function loadDates(done)
	if known and J.Now() - known.at < FRESH then done(false) return end
	J.Request("WEV", { table.concat(asked, ".") }, function (result)
		if result then take(result) end
		done(true)
	end)
end

local goodsOf, cards = {}, {}
J.On("CACHE_RESET", function () known, goodsOf, cards = nil, {}, {} end)

-- When a game event is on, for a boss's tag on a dungeon's page: done("in 27 days", or "3d 4h left" with true while it is on), or done(nil) when the server has no date for it.
function J.WhenEvent(event, done)
	loadDates(function ()
		local e, now = byEvent[event], time()
		if e and e.endless then done("until further notice", true) return end
		for _, w in ipairs(e and e.windows or {}) do
			if w.event == event and w.stop > now then
				if w.start <= now then done(leftText(w.stop - now), true) else done(inText(w.start - now), false) end
				return
			end
		end
		done(nil)
	end)
end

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
			local b = { creature = n(3), event = n(4), low = n(5), high = n(6), era = n(7), finder = n(8) > 0, instance = n(9), zone = n(10), x = n(11) / 1000, y = n(12) / 1000, where = s(13), name = s(14), key = n(15), loot = {} }
			boss[n(2)] = b
			table.insert(out.bosses, b)
		elseif r[1] == "L" and boss[n(2)] then
			table.insert(boss[n(2)].loot, { box = n(3) == 1, item = n(4), chance = n(5), quality = n(6), quest = n(7) == 1, name = s(8) })
		elseif r[1] == "Q" then
			table.insert(out.quests, { quest = n(2), faction = SIDES[n(3)], era = n(4), repeats = tostring(r[5]), A = n(6) == 1, H = n(7) == 1, C = n(8) == 1, shown = n(9) == 1, level = n(10), name = s(11), limited = n(12) == 1 })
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
	if e.plain then done({ plain = true }) return end
	J.LoadWithGoods(goodsOf, e.id, "E", e.events, {
		function (got) J.Request("WEVI", { table.concat(e.events, ".") }, function (result) got(result and parseEvent(result)) end) end,
		function (got) J.Accomplish.Load(function () got() end) end,
	}, done, function (goods) return mergeGoods(e, goods) end)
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
-- what the game's own calendar has: guild events, invitations, raid resets

-- By day (year * 10000 + month * 100 + day), for the month shown and its two neighbors. The client answers for one month at a time, the same one its own window shows.
local ownDays = {}
local STATUS = {}
for _, name in ipairs({ "INVITED", "ACCEPTED", "DECLINED", "CONFIRMED", "OUT", "STANDBY", "SIGNEDUP", "NOT_SIGNEDUP", "TENTATIVE" }) do
	local id = _G["CALENDAR_INVITESTATUS_" .. name]
	if id then STATUS[id] = _G["CALENDAR_STATUS_" .. name] or name:sub(1, 1) .. name:sub(2):lower() end
end
local RAID = { RAID_LOCKOUT = CALENDAR_EVENTNAME_FORMAT_RAID_LOCKOUT or "%s Unlocks", RAID_RESET = CALENDAR_EVENTNAME_FORMAT_RAID_RESET or "%s Resets" }

local function ownEvent(offset, year, month, day, index)
	local title, hour, minute, what, _, _, _, _, status, by, _, _, _, _, mode = CalendarGetDayEvent(offset, day, index)
	if not title or what == "HOLIDAY" then return nil end
	local raid = RAID[what]
	local name = raid and raid:format(GetDungeonNameWithDifficulty and GetDungeonNameWithDifficulty(title, mode) or title) or title
	return {
		id = table.concat({ what, year, month, day, hour, minute, name }, "/"), own = true, name = name, group = raid and "raid" or "own", era = 0, windows = {},
		year = year, month = month, day = day, hour = hour, minute = minute, kind = what, title = title, status = STATUS[status or 0], invited = status ~= nil and status == CALENDAR_INVITESTATUS_INVITED, by = by ~= "" and by or nil,
		icon = ICONS .. (raid and "INV_Misc_PocketWatch_01" or "INV_Misc_Note_01"),
	}
end

local function readOwn(year, month)
	ownDays = {}
	if not CalendarGetNumDayEvents then return end
	local m, y = CalendarGetMonth()
	-- Only when it is another month: the client may say the list changed, and this would be asked again.
	if m ~= month or y ~= year then CalendarSetAbsMonth(month, year) end
	for offset = -1, 1 do
		local of, at, days = CalendarGetMonth(offset)
		for day = 1, days or 0 do
			for i = 1, CalendarGetNumDayEvents(offset, day) or 0 do
				local e = ownEvent(offset, at, of, day, i)
				if e then
					local key = at * 10000 + of * 100 + day
					ownDays[key] = ownDays[key] or {}
					table.insert(ownDays[key], e)
				end
			end
		end
	end
end
local function ownOn(cell) return ownDays[cell.year * 10000 + cell.month * 100 + cell.day] or {} end
local function ownTime(e) return J.DayStart(e.year, e.month, e.day) + (e.hour or 0) * 3600 + (e.minute or 0) * 60 end

-- Opens the game's calendar on one of its events.
local function openInGame(e)
	if not Journal.TofuStockWindow("calendar") or not (e and CalendarFrame and CalendarOpenEvent) then return end
	CalendarSetAbsMonth(e.month, e.year)
	CalendarFrame_Update()
	for i = 1, CalendarGetNumDayEvents(0, e.day) or 0 do
		local there = ownEvent(0, e.year, e.month, e.day, i)
		if there and there.id == e.id then CalendarOpenEvent(0, e.day, i) return end
	end
end

-----------------------------------------
-- the lists at the right

-- A row's fields for one time an event is on; without one, for its next.
local function rowFields(e, w)
	if e.own then
		local t = ownTime(e)
		return { icon = e.icon, name = e.name, figure = t > time() and inText(t - time()) or "", desc = dayText(t, time()) .. ", " .. clock(e.hour, e.minute) .. (e.status and ", " .. e.status or "") }
	end
	local now = time()
	w = w or current(e)
	local desc, figure = "The server has no date for it", ""
	if e.endless then
		desc = "|cff66ff66On now, until further notice|r"
	elseif w and w.start <= now and w.stop > now then
		desc, figure = "Until " .. (isShort(w) and clockOf(w.stop) or dayText(w.stop - 1, now)), "|cff66ff66" .. leftText(w.stop - now) .. "|r"
	elseif w then
		desc, figure = windowText(w, now), w.start > now and inText(w.start - now) or ""
	end
	local label = w and e.labels and e.labels[w.event]
	return { icon = e.icon, name = label and e.name .. ": " .. label or e.name, figure = figure, desc = desc, tags = e.gated and { J.PROGRESSION_TAG } or nil }
end

-----------------------------------------
-- the card

local MOST_ROWS = 40
local REPEATS = { D = "Daily", W = "Weekly", M = "Monthly", R = "Repeatable", Y = "Once a year" }
local GROUPS = { holiday = "Holiday", faire = "Traveling fair", fishing = "Fishing contest", arms = "Battleground bonus", round = "Always coming around" }
local WATCH, SKULL = ICONS .. "INV_Misc_PocketWatch_01", "Interface\\TargetingFrame\\UI-TargetingFrame-Skull"
local QUEST, DAILY = "Interface\\GossipFrame\\AvailableQuestIcon", "Interface\\GossipFrame\\DailyQuestIcon"
local CALENDAR = ICONS .. "INV_Misc_Note_01"

local function buildDetail(d, page)
	J.CreatePanelRows(d, { page = KEY, redraw = function () page.DrawDetail() end })
	function d.Good(g)
		d.Row(J.GoodRow(g, { tip = function (tip)
			tip:AddLine(" ")
			for i, v in ipairs(g.vendors) do
				if i > 8 then tip:AddLine("And " .. #g.vendors - 8 .. " more vendors", 0.8, 0.8, 0.8) break end
				tip:AddLine("Sold by " .. v.name .. ", " .. v.zone, 0.8, 0.8, 0.8)
			end
		end }))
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
local function hint(text) return function (tip) tip:AddLine(text, 0.6, 0.8, 1, true) end end

local function drawDates(d, e, x, picked)
	local now, shown = time(), 0
	if e.endless then d.Row({ icon = WATCH, name = "Until further notice", figure = "|cff66ff66on now|r" }) return end
	local function line(w)
		local label, over, on = e.labels and e.labels[w.event], w.stop <= now, w.start <= now
		local spot = x and x.places and x.places[w.event]
		d.Row({ icon = WATCH, name = label or windowText(w, now), desc = label and windowText(w, now) or nil, color = over and J.LOCKED_TEXT_COLOR or nil,
			figure = over and "|cffb0b0b0over|r" or on and "|cff66ff66" .. leftText(w.stop - now) .. "|r" or "|cffb0b0b0" .. inText(w.start - now) .. "|r",
			click = hasMap(spot) and function () openSpot(spot.zone, spot, e.name, e.icon) end or nil, tip = hasMap(spot) and hint("Click to see where it stands on Exploration.") or nil })
	end
	-- The time that was clicked, when it isn't one of the next.
	if picked and picked.stop <= now then line(picked) end
	for _, w in ipairs(e.windows) do
		if w.stop > now and shown < (e.dated and 4 or 3) then
			line(w)
			shown = shown + 1
			if picked == w then picked = nil end
		end
	end
	if picked and picked.stop > now then line(picked) end
	if #e.windows == 0 then d.Note("The server has no date for it.") end
end

local function inView(q, view)
	if view == "C" then return q.shown end
	return view == "E" or not q.faction or q.faction == view
end
local function stagesIn(set)
	local out = {}
	for stage in pairs(set) do table.insert(out, stage) end
	table.sort(out)
	return out
end
local function addOpens(tip, set)
	local c = J.PROGRESSION_COLOR
	for _, stage in ipairs(stagesIn(set)) do
		if stage > 0 then tip:AddLine("Progression: opens at stage " .. stage .. "/18.", c[1], c[2], c[3], true) end
	end
end

-- What of the card waits for a progression stage: "Progression: 23 quests open at stage 8, 37 at stage 13.", or nil.
local function progressionText(x, view)
	local out = {}
	local function add(list, one, many, counts)
		local per, stages = {}, {}
		for _, o in ipairs(list) do
			if o.era > 0 and counts(o) then
				per[o.era] = (per[o.era] or 0) + 1
				stages[o.era] = true
			end
		end
		local parts = {}
		for i, stage in ipairs(stagesIn(stages)) do
			local n = per[stage]
			local what = i == 1 and " " .. (n == 1 and one or many) .. (n == 1 and " opens" or " open") or ""
			table.insert(parts, J.Number(n) .. what .. " at stage " .. stage)
		end
		if #parts > 0 then table.insert(out, table.concat(parts, ", ") .. ".") end
	end
	add(x.quests, "quest", "quests", function (q) return inView(q, view) end)
	add(x.bosses, "boss", "bosses", function () return true end)
	add(x.decks, "deck", "decks", function () return true end)
	if #out > 0 then return "Progression: " .. table.concat(out, " ") end
end

local function drawBosses(d, e, x)
	local w = current(e)
	for _, b in ipairs(x.bosses) do
		local locked, inside = J.StageLocked(b.era), b.instance > 0
		local tags = {}
		if b.finder then table.insert(tags, "Dungeon Finder") end
		if J.IsProgression(b.era, nil, true) then table.insert(tags, J.PROGRESSION_TAG) end
		-- of the four of Zul'Gurub, the one that is there now
		if #x.bosses > 1 and w and w.event == b.event and w.start <= time() then table.insert(tags, "|cff66ff66On now|r") end
		local click, tip
		if inside then
			click, tip = function () J.OpenInstance(b.instance, { boss = b.key }) end, "Click for its model, abilities, and loot on the page of its dungeon."
		elseif hasMap(b) then
			click, tip = function () openSpot(b.zone, b, b.name, SKULL) end, "Click to see where it is on Exploration."
		end
		d.Row({ icon = b.creature > 0 and SKULL or ICONS .. "INV_Box_01", name = b.name, tags = tags, desc = b.where, locked = locked, click = click, tip = function (t)
			if b.creature > 0 then t:AddLine("Level " .. (b.low < b.high and b.low .. " to " .. b.high or b.high), 1, 1, 1) end
			addOpens(t, { [b.era] = true })
			J.AddLockLine(t, b.era)
			if tip then hint(tip)(t) end
		end })
	end
end

local function drawLoot(d, b)
	for _, l in ipairs(b.loot) do
		local red, green, blue = J.QualityColor(l.quality)
		d.Row({ item = l.item, quality = l.quality, icon = J.ItemIcon(l.item), name = GetItemInfo(l.item) or l.name, color = { red, green, blue }, figure = J.Chance(l.chance), tags = l.quest and { "Quest" } or nil })
	end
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
				g = { name = name, repeats = q.repeats, era = q.era, done = 0, quests = {}, opens = {} }
				by[key] = g
				table.insert(out, g)
			end
			table.insert(g.quests, q)
			if doneIn(q, view) then g.done = g.done + 1 else g.open = g.open or q end
			g.era = math.min(g.era, q.era)
			if q.era > 0 then g.opens[q.era] = true end
			g.limited = g.limited or q.limited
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
		local locked, done = J.StageLocked(g.era), g.done == #g.quests
		local faction = not many and target.faction
		local tags = { REPEATS[g.repeats] }
		if next(g.opens) then table.insert(tags, J.PROGRESSION_TAG) end
		if g.limited then table.insert(tags, "|cffc299ffLimited|r") end
		d.Row({ icon = not done and (g.repeats ~= "N" and g.repeats ~= "Y" and DAILY or QUEST) or nil, done = done, name = faction and J.QuestText({ name = g.name, team = faction, plain = locked, bare = true }) or g.name, tags = tags, locked = locked,
			figure = many and J.Count(g.done, #g.quests) or "",
			click = function () Journal.OpenQuest(target.quest) end,
			tip = function (tip)
				if not many and target.level > 0 then tip:AddLine("Level " .. target.level, 1, 1, 1) end
				if faction then tip:AddLine(J.FactionText(faction, J.FACTION_NAME[faction] .. " only")) end
				addOpens(tip, g.opens)
				if g.limited then tip:AddLine("Limited time: something you do ends it. The quest's page says what.", J.PROGRESSION_COLOR[1], J.PROGRESSION_COLOR[2], J.PROGRESSION_COLOR[3], true) end
				J.AddLockLine(tip, g.era)
				hint(many and "Click to open the first one that is not done." or "Click to open the quest.")(tip)
			end })
	end
end

-- Hand-ins of the Darkmoon Faire: what comes back, for what.
local function drawHandIns(d, all, tickets)
	for _, h in ipairs(all) do
		local first, carried = h.rewards[1], GetItemCount(h.item) or 0
		local red, green, blue = J.QualityColor(first.quality)
		local locked = J.StageLocked(h.era)
		d.Row({ item = first.item, quality = first.quality, icon = J.ItemIcon(first.item), name = GetItemInfo(first.item) or first.name, color = { red, green, blue }, locked = locked,
			figure = tickets and (carried >= h.count and "|cff66ff66" or "|cffff6666") .. J.Number(h.count) .. "|r |T" .. J.ItemIcon(h.item) .. ":13:13:0:-1|t" or carried > 0 and "|cff66ff66you have it|r" or "",
			desc = (tickets and "Prize tickets" or h.itemName) .. (#h.rewards > 1 and ", " .. #h.rewards .. " to choose from" or "") .. (locked and "  " .. J.StageTag(h.era) or ""),
			tip = #h.rewards > 1 and function (tip)
				tip:AddLine(" ")
				for _, o in ipairs(h.rewards) do tip:AddLine(GetItemInfo(o.item) or o.name, J.QualityColor(o.quality)) end
			end or nil })
	end
end

local function onScreen() return Journal.IsTabShown(KEY) end

-- What is sold, plain food and drink apart, then who sells it.
local function drawGoods(d, goods)
	local plain, food, vendors, seen = {}, {}, {}, {}
	for _, g in ipairs(goods) do
		table.insert(g.food and food or plain, g)
		for _, v in ipairs(g.vendors) do
			local key = v.name .. "/" .. v.zone
			if not seen[key] then
				seen[key] = true
				table.insert(vendors, { vendor = v, good = g })
			end
		end
	end
	table.sort(vendors, function (a, b)
		if a.vendor.zone ~= b.vendor.zone then return a.vendor.zone < b.vendor.zone end
		return a.vendor.name < b.vendor.name
	end)
	if #plain > 0 and d.Fold("goods", "Goods", J.Number(#plain), nil, #plain) then for _, g in ipairs(plain) do d.Good(g) end end
	if #food > 0 and d.Fold("food", "Food", J.Number(#food)) then for _, g in ipairs(food) do d.Good(g) end end
	if #vendors > 0 and d.Fold("vendors", "Vendors", J.Number(#vendors), nil, #vendors) then
		for i, v in ipairs(vendors) do
			if i > MOST_ROWS then d.Note("And " .. #vendors - MOST_ROWS .. " more.") break end
			local side = v.vendor.faction
			d.Row(J.VendorRow(v.good.kind, v.good.asked, v.vendor, onScreen))
		end
	end
end

local function drawOwn(d, e)
	d.Head(e.icon, e.name, e.group == "raid" and "Raid lockout" or "From the game's calendar")
	if d.Fold("dates", "Dates", "realm time") then d.Row({ icon = WATCH, name = weekday(ownTime(e)) .. ", " .. dayText(ownTime(e), time()) .. ", " .. clock(e.hour, e.minute) }) end
	if d.Fold("own", "Details") then
		if e.kind == "RAID_RESET" or e.kind == "RAID_LOCKOUT" then
			d.Line("From then on you can enter it anew.")
		else
			if e.by then d.Line("Invited by " .. e.by) end
			if e.status then d.Line("Your answer: " .. e.status) end
		end
		d.Row({ icon = CALENDAR, name = "Open in the game's calendar", click = function () openInGame(e) end, tip = hint("Who comes, your answer, and changes are there.") })
	end
end

local function drawDetail(d, e, x, window)
	local view = J.ViewFor(KEY)
	local w, runs = current(e)
	d.Head(e.icon, e.name, GROUPS[e.group] .. ((e.endless or runs) and ", |cff66ff66on now|r" or w and ", " .. inText(w.start - time()) or ""))
	d.Line(e.about, 0.9, 0.9, 0.9)

	if d.Fold("dates", e.group == "faire" and "Schedule" or "Dates", "your time") then drawDates(d, e, x, window) end
	if e.plain then
		if d.Fold("where", "Location") then d.Row({ icon = e.icon, name = e.name:match(": (.+)$") or e.name, figure = "|cffb0b0b0Battlegrounds|r", click = function () J.OpenSection("pvpbg") end, tip = hint("Click to open Battlegrounds.") }) end
		return
	end
	if not x or x.failed then
		d.Gap(6)
		d.Note(x and "The server did not answer. Pick the event again to retry." or "Loading...")
		return
	end
	local progression = progressionText(x, view)
	if progression then d.Line(progression, unpack(J.PROGRESSION_COLOR)) end
	if #x.bosses > 0 then
		if d.Fold("bosses", x.bosses[1].creature == 0 and "Treasure" or "Bosses", J.Number(#x.bosses)) then drawBosses(d, e, x) end
		local b = x.bosses[1]
		if #b.loot > 0 and d.Fold("loot", "Loot", J.Number(#b.loot), nil, #b.loot) then drawLoot(d, b) end
	end
	if #x.decks > 0 and d.Fold("decks", "Decks", J.Number(#x.decks), nil, #x.decks) then drawHandIns(d, x.decks) end
	if #x.tickets > 0 and d.Fold("tickets", "Tickets", "you have " .. J.Number(GetItemCount(TICKET) or 0), nil, #x.tickets) then drawHandIns(d, x.tickets, true) end
	if #x.quests > 0 then
		local rows, done, total = questRows(x, view)
		if d.Fold("quests", "Quests", J.Count(done, total), nil, #rows) then drawQuests(d, rows) end
	end
	if not x.goods then
		d.Gap(6)
		d.Note("The server did not say what its vendors sell. Pick the event again to retry.")
	elseif #x.goods > 0 then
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
-- a day of the calendar

local BEGINS, ENDS = CALENDAR_EVENTNAME_FORMAT_START or "%s Begins", CALENDAR_EVENTNAME_FORMAT_END or "%s Ends"
local COLORS = { holiday = { 1, 1, 1 }, faire = { 1, 1, 1 }, fishing = { 1, 1, 1 }, arms = { 1, 0.82, 0 }, round = { 0.75, 0.75, 0.75 }, raid = { 0.75, 0.75, 0.75 }, own = { 0.54, 0.75, 1 } }

local function isOnce(e, w) return e.once == true or type(e.once) == "table" and e.once[w.event] or false end
local function artOf(e, w)
	if isOnce(e, w) then return nil end
	return type(e.art) == "table" and e.art[w.event] or type(e.art) == "string" and e.art or nil
end

-- The client has a picture for the first day and one for the last, and one with neither name for what is over in a day: Calendar_FishingExtravaganza is the hook, Calendar_FishingExtravaganzaStart a sketch the game never shows.
local function pictureOf(art, w, cell)
	local starts, ends = w.start >= cell.from, w.stop <= cell.to
	return HOLIDAYS .. art .. (art ~= "DefaultHoliday" and starts ~= ends and (starts and "Start" or "End") or "")
end

-- Every time an event of ours is on during a day: { e, w }.
local function during(cell, passes, view)
	local out = {}
	for _, e in ipairs(list) do
		if not e.often and passes(e, view) then
			for _, w in ipairs(e.windows) do
				if w.start >= cell.to then break end
				if w.stop > cell.from then table.insert(out, { e = e, w = w }) end
			end
		end
	end
	return out
end

-- What stands on the day, or nil on the days between its first and last, as in the game's calendar.
local function labelText(e, w, cell)
	local starts, ends = w.start >= cell.from, w.stop <= cell.to
	local name = e.short or e.name
	if isOnce(e, w) then return starts and (type(e.once) == "table" and e.labels[w.event] or name) or nil end
	if starts and ends then return name end
	return starts and BEGINS:format(name) or ends and ENDS:format(name) or nil
end

-----------------------------------------
-- the page

local GRID_WIDTH = 672

local function build(panel)
	local body = J.CreatePageBody(panel, { loading = "Loading the dates..." })
	local page = { key = KEY }
	panel.Page = page
	local today = date("*t", time())
	local year, month = today.year, today.month
	local here = year * 12 + month
	local extra, words, found, turn, asks = nil, nil, nil, 0, 0
	local grid, d, search

	local function away() return year * 12 + month - here end
	local function showMonth(t)
		local at = date("*t", t)
		local n = math.max(-MONTHS_AWAY, math.min(MONTHS_AWAY, at.year * 12 + at.month - here))
		year, month = math.floor((here + n - 1) / 12), (here + n - 1) % 12 + 1
	end
	local function tests() return J.FilterTest(KEY), J.ViewFor(KEY) end

	local function fill(cell)
		local passes, view = tests()
		local out = { labels = {}, picked = page.day ~= nil and page.day.from == cell.from }
		local all = during(cell, passes, view)
		local function label(text, e, w)
			local c = COLORS[e.group]
			table.insert(out.labels, { text = text, r = c[1], g = c[2], b = c[3], picked = page.picked ~= nil and page.picked.id == e.id, e = e, w = w })
		end
		for _, o in ipairs(all) do
			local text, art = labelText(o.e, o.w, cell), artOf(o.e, o.w)
			if text then
				label(text, o.e, o.w)
				if art and not out.art then out.art = pictureOf(art, o.w, cell) end
			end
			-- The game's calendar runs a ribbon through what lasts longer than two days.
			if art and art ~= "DefaultHoliday" and not out.overlay and o.w.stop - o.w.start > 2 * DAY then out.overlay = HOLIDAYS .. art .. "Ongoing" end
		end
		for _, e in ipairs(ownOn(cell)) do
			if passes(e, view) then
				table.insert(all, { e = e })
				label(e.invited and "|cff40ff40" .. e.name .. "|r" or e.name, e)
			end
		end
		if #all > 0 then
			out.tip = function (tip)
				tip:AddLine(weekday(cell.from) .. ", " .. J.MONTHS[cell.month] .. " " .. cell.day, 1, 0.82, 0)
				for _, o in ipairs(all) do
					local w = o.w
					tip:AddDoubleLine(o.e.gated and o.e.name .. " " .. J.PROGRESSION_TAG or o.e.name, o.e.own and clock(o.e.hour, o.e.minute) or isShort(w) and clockOf(w.start) or windowText(w, time()), 1, 1, 1, 0.7, 0.7, 0.7)
				end
			end
		end
		return out
	end

	-----------------------------------------
	-- the right side

	local function row(e, w)
		local o = rowFields(e, w)
		o.click = function () page.Select(e, w, true) end
		o.tip = function (tip) tip:AddLine("Click for its dates, and what there is to do and get.", 0.1, 1, 0.1) end
		d.Row(o)
	end
	local function drawOverview(passes, view)
		local on, coming, never, own = {}, {}, {}, {}
		for _, e in ipairs(list) do
			if passes(e, view) then
				local w, runs = current(e)
				table.insert((e.endless or runs) and on or w and coming or never, { e = e, w = w, at = w and (runs and w.stop or w.start) or 0 })
			end
		end
		for _, day in pairs(ownDays) do
			for _, e in ipairs(day) do if passes(e, view) and ownTime(e) >= time() then table.insert(own, { e = e, at = ownTime(e) }) end end
		end
		local function section(key, name, all, more)
			if #all == 0 then return end
			table.sort(all, function (a, b)
				if a.at ~= b.at then return a.at < b.at end
				return (a.e.order or 0) < (b.e.order or 0) or a.e.order == b.e.order and a.e.id < b.e.id
			end)
			if d.Fold(key, name, J.Number(#all) .. (more or "")) then for _, o in ipairs(all) do row(o.e, o.w) end end
		end
		section("on", "Active", on)
		section("own", "Personal", own, ", around " .. J.MONTHS[month])
		section("coming", "Upcoming", coming)
		section("never", "Undated", never)
		if d.y == 0 then d.Note("Nothing here matches the filter.") end
	end

	function page.DrawDetail()
		local passes, view = tests()
		d.Begin()
		if page.picked then
			if page.picked.own then drawOwn(d, page.picked) else drawDetail(d, page.picked, extra, page.window) end
			d.End()
			return
		end
		if page.day then
			d.Head(WATCH, J.MONTHS[page.day.month] .. " " .. page.day.day, weekday(page.day.from) .. ", " .. page.day.year)
			local all = during(page.day, passes, view)
			for _, o in ipairs(all) do row(o.e, o.w) end
			for _, e in ipairs(ownOn(page.day)) do if passes(e, view) then row(e) table.insert(all, e) end end
			if #all == 0 then d.Note("Nothing on this day.") end
		elseif words then
			d.Line("Search: " .. words, 1, 0.82, 0, "GameFontNormalLarge")
			local shown = 0
			for _, e in ipairs(found or {}) do
				if passes(e, view) then
					row(e)
					shown = shown + 1
				end
			end
			if not found then d.Note("Loading...") elseif shown == 0 then d.Note("Nothing matches the search.") end
		else
			drawOverview(passes, view)
		end
		d.End()
	end

	function page.Draw()
		if not known then return end
		body.Show()
		readOwn(year, month)
		-- One of the game's own may have gone or changed.
		if page.picked and page.picked.own then
			local now
			for _, e in ipairs(ownDays[page.picked.year * 10000 + page.picked.month * 100 + page.picked.day] or {}) do if e.id == page.picked.id then now = e end end
			page.picked = now
		end
		grid:Draw(year, month)
		page.DrawDetail()
	end

	-----------------------------------------
	-- picking

	-- e, and the time meant. go: the calendar turns to it.
	function page.Select(e, w, go)
		page.picked, page.window, page.day = e, w, nil
		if go and not e.own then
			local at = w or current(e)
			if at then showMonth(math.max(at.start, at.stop > time() and time() or at.start)) end
		end
		extra = not e.own and cards[e.id] or nil
		turn = turn + 1
		local mine = turn
		page.Draw()
		d.area:ScrollToTop()
		if e.own then return end
		loadEvent(e, function (x)
			if x.failed and cards[e.id] then return end
			if not x.failed then cards[e.id] = x end
			if mine ~= turn then return end
			extra = x
			if panel:IsVisible() then page.DrawDetail() end
		end)
	end
	function page.Close()
		page.picked, page.window, page.day = nil, nil, nil
		turn = turn + 1
		page.Draw()
		d.area:ScrollToTop()
	end
	function page.PickDay(cell)
		page.picked, page.window = nil, nil
		page.day = not (page.day and page.day.from == cell.from) and cell or nil
		turn = turn + 1
		page.Draw()
		d.area:ScrollToTop()
	end
	function page.Go(y, m)
		year, month = y, m
		page.Draw()
	end
	function page.Month() return year, month end

	-----------------------------------------
	-- the frame

	local left = CreateFrame("Frame", nil, body.body)
	left:SetPoint("TOPLEFT", body.body, "TOPLEFT", 0, 0)
	left:SetPoint("BOTTOMLEFT", body.body, "BOTTOMLEFT", 0, 0)
	left:SetWidth(GRID_WIDTH)
	grid = J.CreateMonthGrid(left, GRID_WIDTH, math.max(480, J.content:GetHeight() or 0), {
		fill = fill, pickDay = function (cell) J.Step(page.PickDay, cell) end,
		pickLabel = function (label) J.Step(page.Select, label.e, label.w) end,
		step = function (n)
			year, month = math.floor((year * 12 + month + n - 1) / 12), (month + n - 1) % 12 + 1
			page.Draw()
		end,
		limits = function () return away() > -MONTHS_AWAY, away() < MONTHS_AWAY end,
	})
	grid:SetPoint("TOPLEFT", left, "TOPLEFT", 0, 0)
	page.grid = grid

	search = J.CreateSearch(left, 170, { least = 2, delay = 0.4 })
	search:SetPoint("TOPLEFT", left, "TOPLEFT", 8, -7)
	page.search = search
	search.onText = function (text)
		page.picked, page.window, page.day = nil, nil, nil
		words, found = text ~= "" and text or nil, nil
		turn, asks = turn + 1, asks + 1
		local mine = asks
		page.Draw()
		if not words then return end
		J.Request("WEVF", { (text:gsub("[:;,|%%]", " ")) }, function (result)
			if mine ~= asks then return end
			local has = {}
			for _, r in ipairs(result and result.rows or {}) do has[byEvent[tonumber(r[1]) or 0] or false] = true end
			found = {}
			for _, e in ipairs(list) do if has[e] or e.name:lower():find(text:lower(), 1, true) then table.insert(found, e) end end
			if panel:IsVisible() then page.DrawDetail() end
		end)
	end

	-- Making guild events here is still to be built (Chris, 2026-12-29); the game's own calendar does it.
	local make = J.CreateButton(left, "New Guild Event", 118, 20)
	make:SetPoint("TOPRIGHT", grid, "TOPRIGHT", -4, -7)
	J.SetTooltip(make, function (tip)
		tip:AddLine("New Guild Event")
		tip:AddLine("Work in progress. For now, press Stock and make it in the game's own calendar.", 1, 1, 1, true)
	end)
	local notice
	make:SetScript("OnClick", function ()
		notice = notice or J.CreateWorkNotice(body.body, "Making guild events in the Journal is still being built. For now, press Stock and make them in the game's own calendar. They show up here.")
		notice:Show()
	end)
	local now = J.CreateButton(left, "Today", 60, 20)
	now:SetPoint("RIGHT", make, "LEFT", -4, 0)
	now:SetScript("OnClick", function ()
		J.Step(function ()
			showMonth(time())
			page.Close()
		end)
	end)

	d = J.CreateDetailPanel(body.body, { left = left, folds = function ()
		local db = saved()
		db.folds = db.folds or {}
		return db.folds
	end, redraw = function () page.DrawDetail() end })
	page.detail = d
	buildDetail(d, page)

	-----------------------------------------
	-- opening it

	function page.Open()
		if notice then notice:Hide() end
		if not body.Ready() then return end
		-- Another day since: a year and month from now are other ones.
		local at = date("*t", time())
		here = at.year * 12 + at.month
		if CalendarFrame and CalendarFrame:IsShown() then HideUIPanel(CalendarFrame) end
		if OpenCalendar then OpenCalendar() end
		if known then page.Draw() end
		if known and J.Now() - known.at < FRESH then return end
		if not known then body.Wait() end
		loadDates(function ()
			if not panel:IsVisible() then return end
			if known then
				-- The time picked is one of the new ones now.
				if page.window then
					local old = page.window
					for _, w in ipairs(page.picked.windows) do if w.event == old.event and math.abs(w.start - old.start) < 3600 then page.window = w end end
				end
				page.Draw()
			else
				body.Say("The server did not answer.", "Open another page and come back to try again.")
			end
		end)
	end

	local function redraw() if panel:IsVisible() then page.Draw() end end
	J.On("MASTER_VIEW", redraw)
	J.On("FILTER_CHANGED", function (scope) if scope == KEY then redraw() end end)
	J.On("SECTION_SERVER", function () if panel:IsVisible() then page.Open() end end)
	J.On("ITEM_INFO", function () if panel:IsVisible() and known then page.DrawDetail() end end)
	J.OnPurse(function () if panel:IsVisible() and page.picked then page.DrawDetail() end end)
	local listener = CreateFrame("Frame")
	listener:RegisterEvent("CALENDAR_UPDATE_EVENT_LIST")
	listener:SetScript("OnEvent", function () J.Debounce("tofuEventsOwn", 0.2, redraw) end)

	-- The calendar opens on this month again, with nothing picked.
	J.On("START_OVER", function ()
		local at = date("*t", time())
		year, month = at.year, at.month
		page.picked, page.window, page.day, extra, words, found = nil, nil, nil, nil, nil, nil
		turn, asks = turn + 1, asks + 1
	end)
	J.RegisterPlace(KEY, {
		get = function ()
			local p, w, day = page.picked, page.window, page.day
			return { year = year, month = month, id = p and p.id or nil, own = p and p.own and p or nil, start = w and w.start or nil, day = day, name = p and p.name or day and J.MONTHS[day.month] .. " " .. day.day or nil }
		end,
		-- Turning the calendar's pages is no step.
		same = function (a, b) return a.id == b.id and a.start == b.start and (a.day and a.day.from) == (b.day and b.day.from) end,
		set = function (p)
			year, month = p.year, p.month
			if p.own then page.Select(p.own) return end
			if p.day then
				page.day = nil
				page.PickDay(p.day)
				return
			end
			for _, e in ipairs(list) do
				if e.id == p.id then
					local window
					for _, w in ipairs(e.windows) do if w.start == p.start then window = w end end
					page.Select(e, window)
					return
				end
			end
			page.Close()
		end,
	})
	page.Open()
end

Journal.TofuTab(KEY, {
	enabled = true,
	icon = ICONS .. "INV_Holiday_Christmas_Present_01",
	build = build,
	onShow = function (panel) if panel.Page then panel.Page.Open() end end,
})

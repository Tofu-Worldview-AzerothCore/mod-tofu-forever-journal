-- World Events (TofuWorldEvents.lua, TofuWorldCalendar.lua) on the smoke test's stand-in for the game: the month with its names and pictures, what the game's own calendar has, the list, the arrows, a day, the card with its bosses, loot, quests, hand-ins, goods, and achievements, the views, the Filter, the search by an item, stages, the ways in and out, and no answer. Run: lua tools/world_events_test.lua addon/Journal (Lua 5.3 or later); expected: world events test OK.
local dir = arg and arg[1] or "addon/Journal"
arg = { dir }
local function read(path) local f = assert(io.open(path)) local s = f:read("*a") f:close() return s end
local source = read("tools/addon_smoke_test.lua")
local at = assert(source:find('\telseif cmd == "GEAR" then', 1, true), "addon_smoke_test.lua no longer has its GEAR answer")
source = source:sub(1, at - 1) .. '\telseif cmd:find("^WEV") or cmd == "VND" or cmd == "VNDM" then\n\t\tEVENTS(cmd, req, args, list)\n' .. source:sub(at)
local first = assert(source:find('\nstep("raids tab', 1, true), "addon_smoke_test.lua no longer has its raids step")
source = source:sub(1, first) .. "\nCHECK({ step = step, tick = tick, find = find, textShown = textShown, buttonShown = buttonShown, errors = function () return errors end })\n"
date = date or os.date

local DAY = 86400
local NOW = os.time({ year = 2026, month = 12, day = 28, hour = 12 })
local function at_(y, m, d, h) return os.time({ year = y, month = m, day = d, hour = h or 0 }) end
-- One that is on at these times and no others, and one that comes back every period.
local function row(id, on, ...) return table.concat({ id, on, 0, 0, 0, ... }, ",") end
local function comes(id, period, start, stop) return table.concat({ id, 0, 0, period, at_(2030, 12, 31), start, stop }, ",") end
-- As src/JournalTofuWorldEvents.cpp sends them.
local DATES = {
	row(2, 1, at_(2025, 12, 16), at_(2026, 1, 3), at_(2026, 12, 15), at_(2027, 1, 2, 6)), row(2, 1, at_(2027, 12, 16), at_(2028, 1, 3)),
	row(52, 1, at_(2026, 12, 25), at_(2027, 1, 2)),
	row(12, 0, at_(2026, 10, 18), at_(2026, 11, 1), at_(2027, 10, 18), at_(2027, 11, 1)),
	row(4, 0, at_(2027, 3, 7), at_(2027, 3, 14)), row(5, 0, at_(2027, 1, 3), at_(2027, 1, 10)), row(3, 0, at_(2027, 2, 7), at_(2027, 2, 14)),
	comes(15, 7 * DAY, at_(2026, 11, 1, 14), at_(2026, 11, 1, 16)),
	comes(16, 3 * 3600, at_(2020, 1, 1, 14), at_(2020, 1, 1, 16)),
	comes(20, 42 * DAY, at_(2026, 12, 18, 17), at_(2026, 12, 22, 17)),
	comes(28, 60 * DAY, at_(2026, 12, 20), at_(2027, 1, 4)), comes(29, 60 * DAY, at_(2027, 1, 4), at_(2027, 1, 19)),
	"7,1,1,0,0",
	"G,12,8", "G,12,13",
}
local CARDS = {
	["12"] = { "B,0,23682,12,80,80,13,285,189,0,-1,-1,Scarlet Monastery,Headless Horseman,8",
		"Q,12133,1,0,D,1,0,0,0,0,Smash the Pumpkin", "Q,12155,2,0,D,0,1,1,1,0,Smash the Pumpkin", "Q,12332,1,0,Y,1,0,0,0,1,Candy Bucket", "Q,12361,2,0,Y,0,1,1,1,1,Candy Bucket", "Q,12362,2,0,Y,0,0,0,1,1,Candy Bucket", "Q,8311,1,0,Y,0,0,0,0,10,Hallow's End Treats for Jesper!" },
	["4.5.3"] = { "P,4,12,415,689", "P,5,215,373,377", "P,3,3519,347,344",
		"Q,7905,1,0,N,0,0,0,0,6,The Darkmoon Faire", "X,7981,19182,1200,T,0,19491,4,0,Amulet of the Darkmoon,Darkmoon Faire Prize Ticket", "X,7930,19182,5,T,0,19295,1,0,Darkmoon Flower,Darkmoon Faire Prize Ticket",
		"X,13326,44326,1,D,13,42987,4,1,Darkmoon Card: Greatness,Nobles Deck", "X,13326,44326,1,D,13,44253,4,1,Darkmoon Card: Greatness,Nobles Deck", "X,12517,37163,1,D,0,38318,2,1,Darkmoon Robe,Rogues Deck" },
	["27.28.29.30"] = { "B,6,15082,27,60,60,4,0,309,0,-1,-1,Zul'Gurub,Gri'lek,10", "B,7,15083,28,60,60,4,0,309,0,-1,-1,Zul'Gurub,Hazza'rah,4" },
	["2.52"] = { "B,5,13602,2,36,36,0,0,0,36,430,390,Alterac Mountains,The Abominable Greench,0", "L,5,0,17662,10000,1,1,Stolen Treats" },
}
local GOODS = {
	["12"] = { "V,0,15353,0,1,Ironforge,Katrina Shimmerstar,Hallow's End Treats", "G,20557,12,1,0,0,0,1,1,0,0,1,0,-,0,0,1000,0,0,0,0,Hallow's End Pumpkin Treat" },
	["4.5.3"] = { "V,0,14846,0,0,Elwynn Forest,Lhara,Darkmoon Faire Exotic Goods", "V,1,14846,0,0,Mulgore,Lhara,Darkmoon Faire Exotic Goods",
		"G,19222,4,1,0,5,0,1,1,0,0,0,0,-,0,0,10,0,0,0,0,Cheap Beer", "G,19222,5,1,0,5,0,1,1,0,0,0,0,-,0,0,10,0,0,1,0,Cheap Beer", "G,19291,4,1,1,0,18,55,0,0,0,0,0,-,0,0,1000000,0,0,0,0,Darkmoon Storage Box" },
}
local asked = {}
function EVENTS(cmd, req, args, list)
	asked[cmd] = table.concat(args, ":", 3)
	if REFUSE then return end
	if cmd == "WEV" then list(cmd, req, #DATES .. ":" .. NOW, DATES)
	elseif cmd == "WEVF" then list(cmd, req, "1", args[3]:lower() == "reins" and { "12" } or {})
	elseif cmd == "WEVI" then local c = CARDS[args[3]] or {} list(cmd, req, #c, c)
	elseif cmd == "VNDM" then list(cmd, req, "ok:Mulgore", {})
	else local g = GOODS[args[4]] or {} list(cmd, req, #g, g) end
end

-- The game's own calendar: one month at a time, with a holiday, which is not ours to show, a guild event, an invitation, and a raid reset.
CALENDAR_INVITESTATUS_INVITED, CALENDAR_INVITESTATUS_ACCEPTED = 1, 2
local OWN = {
	["2026/12/30"] = { { "Winter Veil", 0, 0, "HOLIDAY" }, { "Naxxramas with everyone who has the evening free", 19, 30, "GUILD_EVENT", status = 2, by = "Grimtusk" } },
	["2027/1/2"] = { { "Dinner", 20, 0, "PLAYER", status = 1, by = "Zhaal" } },
	["2027/1/5"] = { { "Icecrown Citadel", 4, 0, "RAID_RESET" } },
}
local shownMonth, sets, opened, stock = { 5, 2020 }, 0, nil, 0
local function monthAt(offset) local at = os.date("*t", os.time({ year = shownMonth[2], month = shownMonth[1] + (offset or 0), day = 1, hour = 12 })) return at.month, at.year end
function CalendarGetMonth(offset) local m, y = monthAt(offset) return m, y, os.date("*t", os.time({ year = y, month = m + 1, day = 0, hour = 12 })).day, 1 end
function CalendarSetAbsMonth(m, y) sets, shownMonth = sets + 1, { m, y } end
local function dayOf(offset, day) local m, y = monthAt(offset) return OWN[y .. "/" .. m .. "/" .. day] or {} end
function CalendarGetNumDayEvents(offset, day) return #dayOf(offset, day) end
function CalendarGetDayEvent(offset, day, i) local e = dayOf(offset, day)[i] return e[1], e[2], e[3], e[4], "", 0, "", "", e.status, e.by end
function CalendarOpenEvent(offset, day, i) opened = table.concat({ shownMonth[2], shownMonth[1], day, i }, "/") end
function OpenCalendar() end

function CHECK(t)
	time = function (when) return when and os.time(when) or NOW end
	UnitRace = function () return "Orc", "Orc" end
	UnitFactionGroup = function () return "Horde", "Horde" end
	local category = { [6] = 158, [610] = 158, [611] = 158, [328] = 158 }
	GetAchievementCategory = function (id) return category[id] or 92 end
	local J, tick, find, textShown = Journal, t.tick, t.find, t.textShown
	local function page() return find(function (f) return type(rawget(f, "Page")) == "table" and f.Page.key == "events" end).Page end
	local function eq(got, want) assert(got == want, "got: " .. tostring(got) .. "\nwant: " .. tostring(want)) end
	local function strip(s) return (tostring(s):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
	local function line(text) return find(function (f) return rawget(f, "line") and f:IsVisible() and tostring(f.name:GetText()):find(text, 1, true) end) end
	local function names() local out = {} local rows = page().detail.rows for i = 1, rows.used do out[i] = rows.items[i].line.name end return table.concat(out, "; ") end
	local function click(text) local b = assert(line(text), "no row " .. text) b.__scripts.OnClick(b) tick(1) end
	local function fold(key) local b = find(function (f) return rawget(f, "fold") == key and f:IsVisible() end) assert(b, "no section " .. key) b.__scripts.OnClick(b) tick(1) end
	local function figure(key) return find(function (f) return rawget(f, "fold") == key and f:IsVisible() end).figure:GetText() end
	local function day(m, d) for _, c in ipairs(page().grid.cells) do if c.cell.month == m and c.cell.day == d then return c end end error("no day " .. m .. "/" .. d) end
	local function labels(m, d) local c, out = day(m, d), {} for i = 1, c.shown do out[i] = strip(c.labels[i].text:GetText()) end return table.concat(out, "; ") end
	local function pickLabel(m, d, i) local b = day(m, d).labels[i] b.__scripts.OnClick(b) tick(1) end
	local function button(text) local b = find(function (f) return f.__kind == "Button" and f.__text == text and f:IsVisible() end) assert(b, "no button " .. text) b.__scripts.OnClick(b) tick(1) end
	local function back() for _ = 1, 9 do if page().picked or page().day then Journal.Back() tick(1) end end assert(not page().picked and not page().day, "Back doesn't come back to the list") end
	-- Where a click leads: the arguments of J[name] when it is called.
	local function led(name, act)
		local was, got = J[name], nil
		J[name] = function (...) got = { ... } end
		act()
		J[name] = was
		return assert(got, name .. " isn't called")
	end
	local function tags(text) local b, out = assert(find(function (f) return rawget(f, "line") and f:IsVisible() and rawget(f, "tags") and tostring(f.name:GetText()) == text and f.line.tags end), "no row " .. text), {} for i = 1, b.tags.used do out[i] = strip(b.tags.items[i].text:GetText()) end return table.concat(out, "; ") end
	local function plain() for _, text in ipairs({ "Back to the list", "Map", "Open dungeon page" }) do assert(not t.buttonShown(text), "a button " .. text) end end

	t.step("the month: names on the first and last day, pictures, and what the game's calendar has", function ()
		J.state = 18
		J.SetMasterView("E")
		J.OpenSection("events", true)
		tick(1)
		eq(page().grid.title:GetText(), "December 2026")
		eq(asked.WEV:match("%.18%.") and asked.WEV:match("%.54$") and "asked", "asked")
		eq(labels(12, 15), "Winter Veil Begins")
		eq(day(12, 15).art.__texture, "Interface\\Calendar\\Holidays\\Calendar_WinterVeilStart")
		eq(labels(12, 16), "")
		eq(day(12, 16).overlay.__texture, "Interface\\Calendar\\Holidays\\Calendar_WinterVeilOngoing")
		assert(not day(12, 16).art:IsShown() and day(12, 16).overlay:IsShown() and not day(12, 9).overlay:IsShown(), "the pictures of a day between")
		eq(labels(1, 2), "Winter Veil Ends; Dinner")
		eq(day(1, 2).art.__texture, "Interface\\Calendar\\Holidays\\Calendar_WinterVeilEnd")
		eq(labels(12, 25), "Presents under the trees")
		eq(labels(12, 27), "Stranglethorn Fishing")
		-- What is over in a day has the picture without Start or End, as in the game's calendar.
		eq(day(12, 27).art.__texture, "Interface\\Calendar\\Holidays\\Calendar_FishingExtravaganza")
		eq(labels(12, 20), "Stranglethorn Fishing; Edge of Madness")
		eq(labels(12, 18), "Call to Arms Begins")
		eq(labels(12, 30), "Naxxramas with everyone who has the evening free")
		eq(labels(1, 5), "Icecrown Citadel Resets")
		assert(day(1, 2).dark:IsShown() and not day(12, 2).dark:IsShown(), "the next month isn't dark")
		assert(page().grid.ring:IsShown(), "no ring around today")
		eq(sets, 1)
		local tip = {}
		local add, double = rawget(GameTooltip, "AddLine"), rawget(GameTooltip, "AddDoubleLine")
		GameTooltip.AddLine = function (_, s) table.insert(tip, s) end
		GameTooltip.AddDoubleLine = function (_, a, b) table.insert(tip, a .. " " .. b) end
		day(12, 20).__scripts.OnEnter(day(12, 20))
		GameTooltip.AddLine, GameTooltip.AddDoubleLine = add, double
		local all = table.concat(tip, "\n")
		assert(all:find("Sunday, December 20", 1, true) and all:find("Winter Veil Dec 15 to Jan 2, 2027", 1, true) and all:find("Arathi Basin", 1, true) and not all:find("Gurubashi", 1, true), all)
	end)
	t.step("the list: on now, then what comes next", function ()
		assert(names():find("^Gurubashi Arena Booty Run; ") or names():find("^Lunar Festival; "), names())
		assert(strip(line("Lunar Festival").desc:GetText()) == "On now, until further notice", "Lunar Festival")
		assert(strip(line("Winter Veil").desc:GetText()):find("^Until Jan 2, 2027"), line("Winter Veil").desc:GetText())
		eq(line("Darkmoon Faire: Mulgore").desc:GetText(), "Jan 3, 2027 to Jan 9, 2027")
		eq(line("Darkmoon Faire").figure:GetText(), "in 5 days")
		assert(line("Edge of Madness: Hazza'rah"), "who it is this time")
		eq(line("Stranglethorn Fishing").desc:GetText(), "Sun Jan 3, 2027, 14:00 to 16:00")
		eq(line("Kalu'ak").desc:GetText(), "The server has no date for it")
		eq(figure("own"), "3, around December")
		assert(line("Dinner").desc:GetText():find("20:00", 1, true), line("Dinner").desc:GetText())
	end)
	t.step("the arrows, a year each way, and Today", function ()
		for _ = 1, 20 do if page().grid.after:IsEnabled() then page().grid.after.__scripts.OnClick(page().grid.after) end end
		eq(page().grid.title:GetText(), "December 2027")
		eq(labels(12, 16), "Winter Veil Begins")
		for _ = 1, 40 do if page().grid.before:IsEnabled() then page().grid.before.__scripts.OnClick(page().grid.before) end end
		eq(page().grid.title:GetText(), "December 2025")
		eq(labels(12, 16), "Winter Veil Begins")
		button("Today")
		eq(page().grid.title:GetText(), "December 2026")
	end)
	t.step("a click on a day", function ()
		day(12, 20).__scripts.OnClick(day(12, 20))
		tick(1)
		assert(textShown("December 20") and textShown("Sunday, 2026") and day(12, 20).on:IsShown(), "the day")
		eq(names(), "Winter Veil; Stranglethorn Fishing Extravaganza; Edge of Madness: Hazza'rah; Call to Arms: Arathi Basin")
		click("Call to Arms: Arathi Basin")
		assert(textShown("pays the Call to Arms bonus") and textShown("over"), "the Call to Arms card")
		asked.WEVI = nil
		click("Arathi Basin")
		eq(J.view.section, "pvpbg")
		eq(asked.WEVI, nil)
		J.OpenSection("events", true)
		tick(1)
		back()
	end)
	t.step("a holiday with a boss of the Dungeon Finder, from the list: the calendar turns to it", function ()
		click("Hallow's End")
		eq(page().grid.title:GetText(), "October 2027")
		assert(day(10, 18).labels[1].on:IsShown(), "its name isn't lit")
		assert(labels(10, 31):find("Hallow's End Ends", 1, true), labels(10, 31))
		eq(asked.WEVI, "12")
		eq(asked.VND, "E:12")
		plain()
		eq(page().detail.badges.items[1].icon.__texture, page().picked.icon)
		assert(line("Headless Horseman").desc:GetText() == "Scarlet Monastery" and tags("Headless Horseman") == "Dungeon Finder; Progression", "the boss")
		local to = led("OpenInstance", function () click("Headless Horseman") end)
		assert(to[1] == 189 and to[2].boss == 8, "the boss's row leads elsewhere")
		assert(not find(function (f) return rawget(f, "fold") == "loot" and f:IsVisible() end), "loot of a boss that has a page")
		eq(figure("quests"), "4 / 6")
		eq(line("Candy Bucket").figure:GetText(), "2 / 3")
		assert(line("Hallow's End Pumpkin Treat") and line("Katrina Shimmerstar"), "the goods and who sells them")
		eq(led("OpenQuest", function () click("Candy Bucket") end)[1], 12362)
		local box = find(function (f) return rawget(f, "GetCounts") and f:IsVisible() end)
		assert(select(2, box:GetCounts()) == 4, "the achievements: " .. select(2, box:GetCounts()))
	end)
	t.step("the views count that side's quests", function ()
		J.SetMasterView("A") tick(1)
		eq(figure("quests"), "2 / 3")
		J.SetMasterView("C") tick(1)
		eq(figure("quests"), "2 / 3")
		assert(not line("Hallow's End Treats for Jesper!"), "the other side's quest")
		J.SetMasterView("E") tick(1)
	end)
	t.step("the Darkmoon Faire: places, decks, tickets, and one row for a good of every town", function ()
		back()
		click("Darkmoon Faire")
		eq(page().grid.title:GetText(), "January 2027")
		eq(day(1, 3).art.__texture, "Interface\\Calendar\\Holidays\\Calendar_DarkmoonFaireMulgoreStart")
		eq(labels(1, 9), "Darkmoon Faire Ends")
		assert(textShown("Mulgore") and textShown("Terokkar Forest") and textShown("Elwynn Forest"), "the places")
		assert(line("Darkmoon Card: Greatness").desc:GetText() == "Nobles Deck, 2 to choose from", line("Darkmoon Card: Greatness").desc:GetText())
		assert(line("Amulet of the Darkmoon").figure:GetText():find("1,200"), "the tickets")
		assert(line("Darkmoon Storage Box") and not line("Cheap Beer"), "food starts closed")
		fold("food")
		assert(line("Cheap Beer"), "food doesn't open")
		click("Lhara")
		eq(asked.VNDM, "E:4:14846:Elwynn Forest")
		plain()
		click("Mulgore")
		eq(J.view.section, "explore")
		Journal.Back()
		tick(1)
		assert(J.view.section == "events" and page().picked and page().picked.id == "faire", "Back doesn't come back to the fair")
	end)
	t.step("what waits for a progression stage is labeled, whether or not it is open", function ()
		button("Today")
		local hallow = assert(line("Hallow's End"), "no Hallow's End: " .. names())
		eq(tags("Hallow's End"), "Progression")
		click("Hallow's End")
		assert(textShown("^Progression: 1 boss opens at stage 13%.$"), "the card doesn't say what waits")
	end)
	t.step("several bosses: the one that is there now is marked, and each leads to its own page", function ()
		button("Today")
		pickLabel(12, 20, 2)
		eq(tags("Hazza'rah"), "Progression; On now")
		eq(tags("Gri'lek"), "Progression")
		local to = led("OpenInstance", function () click("Gri'lek") end)
		assert(to[1] == 309 and to[2].boss == 10, "Gri'lek leads elsewhere")
	end)
	t.step("a boss of the open world leads to Exploration, and has its loot here", function ()
		pickLabel(12, 15, 1)
		assert(textShown("Presents under the trees") and tags("Stolen Treats") == "Quest", "Winter Veil")
		local to = led("OpenExploreSpot", function () click("The Abominable Greench") end)
		assert(to[1] == 36 and to[2].x == 0.43, "the spot")
	end)
	t.step("when an event is, for a boss's tag", function ()
		local got
		J.WhenEvent(28, function (when, on) got = { when, on } end) tick(1)
		assert(got[2] == true and got[1]:find("left"), "Hazza'rah")
		J.WhenEvent(12, function (when, on) got = { when, on } end) tick(1)
		assert(got[2] == false and got[1] == "in 293 days", tostring(got[1]))
		J.WhenEvent(9999, function (when) got = { when } end) tick(1)
		eq(got[1], nil)
	end)
	t.step("a guild event opens in the game's calendar, and New Guild Event says it is still being built", function ()
		pickLabel(12, 30, 1)
		assert(textShown("Invited by Grimtusk") and textShown("Your answer: Accepted"), "the guild event")
		CalendarFrame = CreateFrame("Frame")
		CalendarFrame:Hide()
		Calendar_LoadUI, CalendarFrame_Update = function () end, function () end
		Calendar_Show = function () stock, shownMonth = stock + 1, { 1, 2027 } end
		click("Open in the game's calendar")
		assert(stock == 1 and not J.frame:IsShown() and opened == "2026/12/30/2", "opened " .. tostring(opened))
		J.OpenSection("events", true)
		tick(1)
		button("New Guild Event")
		assert(textShown("Work in Progress") and textShown("still being built"), "no notice")
		button("Okay")
		assert(not textShown("still being built"), "the notice stays")
		J.stockButton.__scripts.OnClick(J.stockButton)
		assert(stock == 2 and not J.frame:IsShown(), "Stock")
	end)
	t.step("the calendar button at the minimap and /calendar", function ()
		GameTimeFrame.flashInvite = true
		J.OpenSection("mounts", true) J.frame:Hide()
		GameTimeFrame.__scripts.OnClick(GameTimeFrame)
		tick(1)
		assert(J.frame:IsShown() and J.view.section == "events" and not GameTimeFrame.flashInvite, "the button")
		GameTimeFrame.__scripts.OnClick(GameTimeFrame)
		assert(not J.frame:IsShown(), "the button again")
		SlashCmdList.CALENDAR("")
		tick(1)
		assert(J.frame:IsShown() and J.view.section == "events", "/calendar")
	end)
	t.step("the search finds an event by an item, and by its name", function ()
		page().search:Fill("reins")
		page().search.onText("reins")
		tick(1)
		eq(names(), "Hallow's End")
		page().search:Fill("brew")
		page().search.onText("brew")
		tick(1)
		eq(names(), "Brewfest; Brew of the Month")
		page().search.onText("")
		page().search:Clear()
	end)
	t.step("the Filter, and stages", function ()
		J.SetFilterShown("events", "holiday", false)
		J.SetFilterShown("events", "own", false)
		tick(1)
		eq(labels(12, 15), "")
		eq(labels(12, 30), "")
		eq(labels(1, 5), "Icecrown Citadel Resets")
		assert(not line("Winter Veil"), names())
		J.ResetFilters("events")
		local has = J.Has
		J.Has = function (flag) return flag == J.HELLO_PROGRESSION or has(flag) end
		J.state = 0
		click("Hallow's End")
		assert(line("Headless Horseman").lock:IsShown(), "no padlock")
		J.Has, J.state = has, 18
	end)
	t.step("an answer that doesn't come", function ()
		REFUSE = true
		back()
		click("Noblegarden")
		tick(40)
		assert(textShown("did not answer"), "no word of it")
		REFUSE = nil
	end)
	print(t.errors() == 0 and "world events test OK" or "world events test FAILED")
end
GAMETIME = [[GameTimeFrame = newObject("Button", "GameTimeFrame") GameTimeFrame.__scripts.OnClick = function () end GameTimeCalendarInvitesTexture, GameTimeCalendarInvitesGlow = newObject("Texture"), newObject("Texture")]]
source = source:gsub('\nCharacterMicroButton = newObject', function (s) return "\n" .. GAMETIME .. s end, 1)
assert(load(source, "addon_smoke_test.lua"))()

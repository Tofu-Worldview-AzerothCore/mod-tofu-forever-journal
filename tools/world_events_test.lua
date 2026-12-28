-- World Events (TofuWorldEvents.lua) on the smoke test's stand-in for the game: the dates and their order, the two ways to sort, the card with its bosses, loot, quests, hand-ins, goods, and achievements, the views, the Filter, the search by an item, stages, and no answer. Run: lua tools/world_events_test.lua addon/Journal (Lua 5.3 or later); expected: world events test OK.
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
local function row(id, on, ...) return table.concat({ id, on, 0, ... }, ",") end
-- As src/JournalTofuWorldEvents.cpp sends them.
local DATES = {
	row(2, 1, at_(2026, 12, 15), at_(2027, 1, 2), at_(2027, 12, 16), at_(2028, 1, 3)),
	row(52, 1, at_(2026, 12, 25), at_(2027, 1, 2)),
	row(12, 0, at_(2027, 10, 18), at_(2027, 10, 31, 23)),
	row(4, 0, at_(2027, 3, 7), at_(2027, 3, 14)), row(5, 0, at_(2027, 1, 3), at_(2027, 1, 10)), row(3, 0, at_(2027, 2, 7), at_(2027, 2, 14)),
	row(15, 0, at_(2027, 1, 3, 14), at_(2027, 1, 3, 16)),
	row(28, 1, at_(2026, 12, 20), at_(2027, 1, 4)), row(29, 0, at_(2027, 1, 4), at_(2027, 1, 19)),
	"7,1,1",
}
local CARDS = {
	["12"] = { "B,0,23682,12,80,80,13,285,189,0,-1,-1,Scarlet Monastery,Headless Horseman", "L,0,0,49121,3333,4,0,Ring of Ghoulish Glee", "L,0,1,37012,100,4,0,The Horseman's Reins", "L,0,1,33292,800,3,0,Hallowed Helm",
		"Q,12133,1,0,D,1,0,0,0,0,Smash the Pumpkin", "Q,12155,2,0,D,0,1,1,1,0,Smash the Pumpkin", "Q,12332,1,0,Y,1,0,0,0,1,Candy Bucket", "Q,12361,2,0,Y,0,1,1,1,1,Candy Bucket", "Q,12362,2,0,Y,0,0,0,1,1,Candy Bucket", "Q,8311,1,0,Y,0,0,0,0,10,Hallow's End Treats for Jesper!" },
	["4.5.3"] = { "P,4,12,415,689", "P,5,215,373,377", "P,3,3519,347,344",
		"Q,7905,1,0,N,0,0,0,0,6,The Darkmoon Faire", "X,7981,19182,1200,T,0,19491,4,0,Amulet of the Darkmoon,Darkmoon Faire Prize Ticket", "X,7930,19182,5,T,0,19295,1,0,Darkmoon Flower,Darkmoon Faire Prize Ticket",
		"X,13326,44326,1,D,13,42987,4,1,Darkmoon Card: Greatness,Nobles Deck", "X,13326,44326,1,D,13,44253,4,1,Darkmoon Card: Greatness,Nobles Deck", "X,12517,37163,1,D,0,38318,2,1,Darkmoon Robe,Rogues Deck" },
	["27.28.29.30"] = { "B,6,15082,27,60,60,4,0,309,0,-1,-1,Zul'Gurub,Gri'lek", "L,6,0,19939,10000,1,0,Gri'lek's Blood", "B,7,15083,28,60,60,4,0,309,0,-1,-1,Zul'Gurub,Hazza'rah", "L,7,0,19967,5000,4,0,Thoughtblighter" },
	["2.52"] = { "B,5,13602,2,36,36,0,0,0,36,430,390,Alterac Mountains,The Abominable Greench", "L,5,0,17662,10000,1,1,Stolen Treats" },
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

function CHECK(t)
	time = function (when) return when and os.time(when) or NOW end
	UnitRace = function () return "Orc", "Orc" end
	UnitFactionGroup = function () return "Horde", "Horde" end
	local category = { [6] = 158, [610] = 158, [611] = 158, [328] = 158 }
	GetAchievementCategory = function (id) return category[id] or 92 end
	local J, tick, find, textShown = Journal, t.tick, t.find, t.textShown
	local function page() return find(function (f) return type(rawget(f, "Page")) == "table" and f.Page.key == "events" end).Page end
	local function names() local out = {} for _, e in ipairs(page().entries) do table.insert(out, e.name) end return table.concat(out, "; ") end
	local function open(id) for _, e in ipairs(page().entries) do if e.id == id then page().Select(e) tick(1) return e end end error("no event " .. id .. " in " .. names()) end
	local function eq(got, want) assert(got == want, "got: " .. tostring(got) .. "\nwant: " .. tostring(want)) end
	local function rowOf(id) return find(function (f) return rawget(f, "entry") and f.entry.id == id and rawget(f, "figure") and f:IsVisible() end) end
	local function line(text) return find(function (f) return rawget(f, "line") and f:IsVisible() and tostring(f.name:GetText()):find(text, 1, true) end) end
	local function fold(key) local b = find(function (f) return rawget(f, "fold") == key and f:IsVisible() end) assert(b, "no section " .. key) b.__scripts.OnClick(b) tick(1) end
	local function figure(key) return find(function (f) return rawget(f, "fold") == key and f:IsVisible() end).figure:GetText() end

	t.step("the dates: what is on first, then what comes next", function ()
		J.state = 18
		J.SetMasterView("E")
		J.OpenSection("events", true)
		tick(1)
		page().OpenRow("all")
		tick(1)
		eq(#page().entries, 20)
		assert(names():find("^Lunar Festival; Winter Veil; Edge of Madness; Darkmoon Faire; Stranglethorn Fishing Extravaganza; Hallow's End; "), names())
		assert(rowOf("lunar").desc:GetText():find("until further notice"), rowOf("lunar").desc:GetText())
		assert(rowOf("veil").desc:GetText():find("until Jan 2, 2027"), rowOf("veil").desc:GetText())
		eq(rowOf("faire").desc:GetText(), "Jan 3, 2027 to Jan 10, 2027, Mulgore")
		eq(rowOf("faire").figure:GetText(), "in 5 days")
		eq(rowOf("stranglethorn").desc:GetText(), "Sun Jan 3, 2027, 14:00 to 16:00")
		assert(rowOf("madness").desc:GetText():find("Hazza'rah"), "which of the four")
	end)
	t.step("by month", function ()
		page().OpenAt("month", "now")
		tick(1)
		eq(names(), "Lunar Festival; Winter Veil; Edge of Madness")
		page().OpenRow("month10")
		eq(names(), "Hallow's End")
		page().OpenAt("kind", "fishing")
		tick(1)
		eq(#page().entries, 2)
		eq(rowOf("kaluak").desc:GetText(), "The server has no date for it")
		page().OpenRow("holiday")
		eq(#page().entries, 14)
	end)
	t.step("a holiday with a boss of the Dungeon Finder", function ()
		open("hallow")
		eq(asked.WEVI, "12")
		eq(asked.VND, "E:12")
		assert(line("Headless Horseman").figure:GetText() == "level 80" and t.buttonShown("Dungeon Finder") and t.buttonShown("Open dungeon page"), "the boss")
		eq(page().detail.model.shownEntry, 23682)
		assert(line("The Horseman's Reins").figure:GetText() == "1%" and line("The Horseman's Reins").desc:GetText():find("In the box"), "the box")
		assert(line("Ring of Ghoulish Glee").figure:GetText() == "33%" and line("Ring of Ghoulish Glee").desc:GetText() == "From the boss", "the corpse")
		eq(figure("quests"), "4 / 6")
		eq(line("Candy Bucket").figure:GetText(), "2 / 3")
		assert(line("Hallow's End Pumpkin Treat").map:IsVisible(), "no Map button")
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
		page().OpenRow("faire")
		open("faire")
		assert(textShown("Mulgore") and textShown("Terokkar Forest") and textShown("Elwynn Forest"), "the places")
		eq(#page().extra.goods, 2)
		eq(#page().extra.goods[1].vendors + #page().extra.goods[2].vendors, 3)
		assert(line("Darkmoon Card: Greatness").desc:GetText() == "Nobles Deck, 2 to choose from", line("Darkmoon Card: Greatness").desc:GetText())
		assert(line("Amulet of the Darkmoon").figure:GetText():find("1,200"), "the tickets")
		assert(line("Darkmoon Storage Box") and not line("Cheap Beer"), "food starts closed")
		fold("food")
		assert(line("Cheap Beer"), "food doesn't open")
		line("Darkmoon Storage Box").map.__scripts.OnClick(line("Darkmoon Storage Box").map)
		tick(1)
		eq(asked.VNDM, "E:4:14846")
		assert(not page().detail.model:IsShown(), "a model without a boss")
		local map = find(function (f) return f.__kind == "Button" and f.__text == "Map" and f:IsVisible() and not rawget(f:GetParent(), "line") end)
		map.__scripts.OnClick(map)
		tick(1)
		eq(J.view.section, "explore")
		J.OpenSection("events", true)
		tick(1)
	end)
	t.step("several bosses: the one that is there now, and another at a click", function ()
		page().OpenRow("round")
		open("madness")
		eq(page().detail.model.shownEntry, 15083)
		assert(line("Thoughtblighter") and not line("Gri'lek's Blood"), "the loot")
		line("Gri'lek").__scripts.OnClick(line("Gri'lek"))
		tick(1)
		eq(page().detail.model.shownEntry, 15082)
		assert(line("Gri'lek's Blood"), "the other's loot")
	end)
	t.step("a boss of the open world", function ()
		page().OpenRow("holiday")
		open("veil")
		assert(textShown("Presents under the trees") and line("Stolen Treats").desc:GetText() == "Only with its quest", "Winter Veil")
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
		page().OpenRow("all")
		J.SetFilterShown("events", "coming", false)
		tick(1)
		eq(names(), "Lunar Festival; Winter Veil; Edge of Madness")
		J.ResetFilters("events")
		local has = J.Has
		J.Has = function (flag) return flag == J.HELLO_PROGRESSION or has(flag) end
		J.state = 0
		page().OpenRow("holiday")
		open("hallow")
		assert(line("Headless Horseman").lock:IsShown(), "no padlock")
		J.Has, J.state = has, 18
	end)
	t.step("an answer that doesn't come", function ()
		REFUSE = true
		open("noble")
		tick(40)
		assert(textShown("did not answer"), "no word of it")
		REFUSE = nil
	end)
	print(t.errors() == 0 and "world events test OK" or "world events test FAILED")
end
assert(load(source, "addon_smoke_test.lua"))()

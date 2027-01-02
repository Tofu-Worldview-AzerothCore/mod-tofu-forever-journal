-- Critters (TofuCritters.lua, and CoreOpeningList.lua, which it shares with the Stable) on the smoke test's stand-in for the game: what counts, the three orders, the rows with their places, the pane, the search, the Filter, the date column and the recent ones, pins, a link to a zone, the ground on Exploration, and Back. The rows are as src/JournalTofuBounty.cpp sends them. Run: lua tools/critters_test.lua addon/Journal (Lua 5.3 or later); expected: critters test OK.
local dir = arg and arg[1] or "addon/Journal"
arg = { dir }
local file = assert(io.open("tools/addon_smoke_test.lua"))
local source = file:read("*a")
file:close()
local function put(old, new)
	local a, b = source:find(old, 1, true)
	assert(a, "addon_smoke_test.lua no longer has: " .. old)
	source = source:sub(1, a - 1) .. new .. source:sub(b + 1)
end
put('\telseif cmd == "BTY" then', '\telseif cmd == "BTYC" or cmd == "BTYP" then\n\t\tCRITTERS(cmd, req, args, list)\n\telseif cmd == "BTY" then')
local first = assert(source:find('\nstep("raids tab', 1, true), "addon_smoke_test.lua no longer has its raids step")
source = source:sub(1, first) .. [==[
CHECK({ step = step, tick = tick, find = find, findAll = findAll, textShown = textShown, buttonShown = buttonShown, sent = sent, tip = function () return tipLines end, errors = function () return errors end })
]==]
date = date or os.date

function CRITTERS(cmd, req, args, list)
	if cmd == "BTYP" then list(cmd, req, args[3], { "500_200_520_210", "900_800" }) return end
	list(cmd, req, "11", {
		-- loved alone, killed alone, both, neither, an achievement's, one only of Northrend, and a summoned one
		"C,721,1,1,4,0,0,Rabbit,-,0,Altchar,1766100000,-", "P,721,2,O,12,0,12,Elwynn Forest,Eastern Kingdoms,Goldshire", "P,721,3,O,14,0,9,Durotar,Kalimdor,Razor Hill",
		"C,4075,1,1,1,3,1766200000,Rat,Tester,1766200000,-,0,-", "P,4075,2,O,12,0,1,Elwynn Forest,Eastern Kingdoms,-", "P,4075,9,I,34,0,6,The Stockade,Dungeons and raids,-",
		"C,883,5,5,5,1,1766300000,Deer,Tester,1766300000,Altchar,1766250000,-", "P,883,2,O,12,0,4,Elwynn Forest,Eastern Kingdoms,-",
		"C,2110,1,1,0,0,0,Black Rat,-,0,-,0,-", "P,2110,3,O,14,0,2,Durotar,Kalimdor,-",
		"C,1412,1,1,8,0,0,Squirrel,-,0,-,0,-", "P,1412,2,O,12,0,3,Elwynn Forest,Eastern Kingdoms,-",
		"C,28407,1,1,0,0,0,Fjord Penguin,-,0,-,0,-", "P,28407,5,O,495,13,7,Howling Fjord,Northrend,-",
		"C,99999,1,3,0,0,0,Zorp,-,0,-,0,Summoned by a Mage", "P,99999,8,S,0,0,0,Summoned%2C place unknown,Summoned,Summoned by a Mage",
		-- an event's, one of an event that is over, one that nothing gives, and one on the tram
		"C,32820,1,1,0,0,0,Wild Turkey,-,0,-,0,-,0,Pilgrim's Bounty", "P,32820,10,O,85,0,900,Tirisfal Glades,Eastern Kingdoms,Brill",
		"C,40176,1,1,0,0,0,Sen'jin Frog,-,0,-,0,-,1,Zalazane's Fall", "P,40176,3,O,14,0,18,Durotar,Kalimdor,Echo Isles",
		"C,1932,1,1,0,0,0,Black Sheep,-,0,-,0,-,1,-",
		"C,13016,1,1,0,0,0,Deeprun Rat,-,0,-,0,-,0,-", "P,13016,11,E,369,0,13,Deeprun Tram,Elsewhere,-",
	})
end

function CHECK(t)
	local J, tick, find, findAll, textShown = Journal, t.tick, t.find, t.findAll, t.textShown
	local function rail(id) return find(function (f) return f.__kind == "Button" and rawget(f, "category") and f.category.id == id and f:IsVisible() end) end
	local function press(b, ...) assert(b, "nothing to press").__scripts.OnClick(b, ...) tick(1) end
	local function row(name, place) return find(function (f) local r = rawget(f, "row") return type(r) == "table" and r.entry and r.entry.name == name and (place == nil and r.place == nil or r.place ~= nil and r.place.label == place) and f:IsVisible() end) end
	local function rows() return #findAll(function (f) local r = rawget(f, "row") return type(r) == "table" and r.entry and not r.place and not r.nowhere and f:IsVisible() end) end
	local function page() return find(function (f) return rawget(f, "Page") and f.Page.key == "critters" end).Page end
	local function searchFor(text) page().search:SetText(text) tick(1) end

	t.step("by kind: what counts, the rows, and the pane", function ()
		J.state = 0
		J.SetMasterView("E")
		J.OpenSection("critters", true) tick(2)
		assert(rail("small") and rail("rats") and rail("small").category.done == 3 and rail("small").category.total == 5, "loved, killed, and an achievement's count, the untouched one not")
		press(rail("rats"))
		assert(rows() == 3 and row("Rat") and row("Black Rat") and row("Deeprun Rat"), "the family's critters")
		assert(row("Rat").fill:IsShown() and row("Rat").mark:IsShown() and not row("Black Rat").fill:IsShown() and not row("Black Rat").mark:IsShown(), "green and the star")
		assert(page().picked.name == "Black Rat" and textShown("Not yet: kill it"), "the first is shown: " .. tostring(page().picked.name))
		press(row("Rat"))
		assert(row("Rat", "Elwynn Forest") and row("Rat", "The Stockade") and textShown("^1 spot$") and textShown("^6 spots$"), "its places")
		assert(textShown("^Rats and Mice.*level 1.*Collected by Tester on"), "the line of facts")
		press(row("Rat"))
		assert(not row("Rat", "The Stockade") and page().picked.name == "Rat", "the second click puts them away")
		press(rail("rabbits"))
		assert(row("Rabbit").fill:IsShown() and row("Rabbit").mark:IsShown() and textShown("Collected by Altchar") and not textShown("[Ll]oved by") and not textShown("[Kk]illed by"), "loved alone looks as killed does")
	end)

	t.step("a locked one, and one no family names", function ()
		press(rail("birds")) press(rail("penguins"))
		assert(row("Fjord Penguin").tofuLock:IsShown() and textShown("stage 13"), "the padlock and the line")
		press(rail("odd")) press(rail("others"))
		press(row("Zorp"))
		assert(row("Zorp", "Summoned, place unknown") and textShown("^Summoned$"), "a summoned one's place")
		local before = J.view.section
		press(row("Zorp", "Summoned, place unknown"))
		assert(J.view.section == before, "a place nowhere opens something")
	end)

	t.step("an event's, what nobody can meet, and the tram", function ()
		press(rail("birds")) press(rail("turkeys"))
		press(row("Wild Turkey"))
		assert(textShown("Limited time: Pilgrim's Bounty") and textShown("Not yet: kill it"), "the event's name")
		assert(rail("gone") and (rail("gone").category.total or 0) == 0, "Unobtainable is there and counts nothing")
		press(rail("gone"))
		assert(rows() == 2 and row("Sen'jin Frog") and row("Black Sheep"), "both under Unobtainable: " .. rows())
		press(row("Black Sheep"))
		assert(textShown("^Nowhere$") and textShown("Nothing on this server brings it") and textShown("Unobtainable") and not textShown("Not yet: kill it"), "why it is there")
		press(row("Sen'jin Frog"))
		assert(row("Sen'jin Frog", "Durotar") and textShown("Limited time: Zalazane's Fall"), "its place and its event")
		J.SetFilterShown("critters", "unobtainable", false) tick(1)
		assert(not rail("gone"), "unticked, the row goes")
		J.ResetFilters("critters") tick(1)
		for _, order in ipairs({ "place", "expansion" }) do
			page().OpenAt(order, "gone") tick(1)
			assert(rows() == 2 and row("Black Sheep"), "in the order " .. order .. ": " .. rows())
		end
		page().OpenAt("place", "e369") tick(1)
		assert(rail("C:Elsewhere") and rows() == 1, "the tram")
		press(row("Deeprun Rat"))
		local before = J.view.section
		press(row("Deeprun Rat", "Deeprun Tram"))
		assert(J.view.section == before, "the tram has no page")
		searchFor("frog")
		assert(rows() == 1 and row("Sen'jin Frog"), "the search finds it")
		searchFor("")
	end)

	t.step("the search lists each once, in every order", function ()
		for _, order in ipairs({ "kind", "place", "expansion" }) do
			page().OpenAt(order, nil) tick(1)
			searchFor("rabbit")
			assert(rows() == 1 and row("Rabbit"), order .. ": by name: " .. rows())
			searchFor("durotar")
			assert(rows() == 3 and row("Rabbit") and row("Black Rat") and row("Sen'jin Frog"), order .. ": by zone")
			searchFor("883")
			assert(rows() == 1 and row("Deer"), order .. ": by ID")
			searchFor("")
		end
	end)

	t.step("by place and by expansion", function ()
		page().OpenAt("place", "o12") tick(1)
		assert(rail("o12").category.done == 4 and rail("o12").category.total == 4 and rows() == 4, "Elwynn Forest")
		assert(rail("C:Eastern Kingdoms"), "its continent")
		page().OpenAt("expansion", nil) tick(1)
		assert(rail("e1").category.total == 8 and rail("e3").category.total == 1, "the expansions")
	end)

	t.step("a link from Exploration", function ()
		page().OpenAt("kind", "rats") tick(1)
		J.OpenBounty("C", 14) tick(1)
		assert(page().org.Order() == "place" and rows() == 2 and row("Rabbit") and row("Black Rat"), "Durotar, with the page open")
		J.OpenSection("rares", true) tick(1)
		J.OpenBounty("C", 12) tick(1)
		assert(J.view.section == "critters" and rows() == 4, "Elwynn Forest, from another page")
	end)

	t.step("the Filter, the dates, and the recent ones", function ()
		page().OpenAt("place", "o12") tick(1)
		J.SetFilterShown("critters", "collected", false) tick(1)
		for _, e in ipairs(page().entries) do assert(e.state == 0, "Collected unticked: " .. e.name) end
		J.ResetFilters("critters") page().OpenAt("place", "o12") J.SetFilterShown("critters", "notCollected", false) tick(1)
		assert(rows() == 4, "Not collected unticked")
		J.ResetFilters("critters") tick(1)
		J.SetCollectionSort("critters", "newest") tick(1)
		local names = {}
		for _, e in ipairs(page().entries) do table.insert(names, e.name) end
		assert(table.concat(names, ",") == "Deer,Rat,Rabbit,Squirrel", "by date: " .. table.concat(names, ","))
		J.SetCollectionSort("critters", nil) tick(1)
		local recent = findAll(function (f) return rawget(f, "recent") and f:IsVisible() end)
		assert(#recent == 3 and recent[1].recent.name == "Deer", "the recent critters: " .. #recent)
		press(recent[3])
		assert(page().picked.name == "Rabbit", "a recent one opens")
	end)

	t.step("favorites", function ()
		page().OpenAt("kind", "rats") tick(1)
		press(row("Rat"))
		press(t.buttonShown("Favorite"))
		assert(rail("pinned") and rail("pinned").category.total == 1 and rail("pinned").category.name == "Favorites", "Favorites is there")
		page().OpenAt("place", "o14") tick(1)
		assert(rail("pinned").category.total == 1, "and counts it once by place")
		press(rail("pinned"))
		assert(rows() == 1 and row("Rat"), "with the critter")
		press(t.buttonShown("Unfavorite"))
		assert(not rail("pinned"), "and goes with it")
	end)

	t.step("a place opens Exploration or the dungeon, and Back returns", function ()
		page().OpenAt("kind", "rats") tick(1)
		if not row("Rat", "Elwynn Forest") then press(row("Rat")) end
		if not row("Rat", "Elwynn Forest") then press(row("Rat")) end
		press(row("Rat", "Elwynn Forest"))
		assert(J.view.section == "explore", "not on Exploration")
		local asked
		for _, s in ipairs(t.sent) do asked = s:match("^BTYP:.*") or asked end
		assert(asked and asked:find(":4075:2$"), "the ground asked for: " .. tostring(asked))
		Journal.Back() tick(1)
		assert(J.view.section == "critters" and page().picked.name == "Rat" and row("Rat", "Elwynn Forest"), "Back: " .. J.view.section .. " " .. tostring(page().picked and page().picked.name) .. " " .. page().org.Order() .. " " .. tostring(page().org.Row()))
	end)

	t.step("starting over", function ()
		J.StartOver() tick(1)
		J.OpenSection("critters", true) tick(1)
		assert(page().org.Order() == "kind" and not next(findAll(function (f) local r = rawget(f, "row") return type(r) == "table" and r.place and f:IsVisible() end)), "the order and the open rows")
	end)
	print(t.errors() == 0 and "critters test OK" or "critters test: " .. t.errors() .. " error(s)")
end
assert(load(source, "@tools/addon_smoke_test.lua"))()

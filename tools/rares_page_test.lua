-- Rares (TofuBounty.lua, the page it shares with World Bosses) on the smoke test's stand-in for the game: the sidebar in each order, a rare of two zones, the facts, every place on the map, the lore card, dungeon and summoned rares, the loot, the search, and the Filter. Run: lua tools/rares_page_test.lua addon/Journal (Lua 5.3 or later); expected: rares page test OK.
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
put('\telseif cmd == "BTY" then', [==[
	elseif cmd == "BTY" or cmd:match("^BTY[BW]$") or cmd:match("^INS[CAWL]$") then
		RARES(cmd, req, args, list)
	elseif cmd == "BTY" then]==])
local first = assert(source:find('\nstep("raids tab', 1, true), "addon_smoke_test.lua no longer has its raids step")
source = source:sub(1, first) .. [==[
CHECK({ step = step, tick = tick, find = find, textShown = textShown, buttonShown = buttonShown, sent = sent, tip = function () return tipLines end, menu = function () return lastMenu end, errors = function () return errors end })
]==]
date = date or os.date

-- group,entry,rank,min,max,era,state,kills,last,love,here,all,summoned,name,areas,by,at,lovedBy,lovedAt,from,until,gone,brought by,holiday; the last three are missing from an older server
local ROWS = {
	"1,519,4,15,15,0,1,3,1766200000,0,1,1,0,Slark,Longshore,Altchar,1766100000,-,0,0,0",
	"1,520,2,19,20,0,0,0,0,0,3,4,0,Brack,Longshore,-,0,-,0,0,0",
	"4,520,2,19,20,0,0,0,0,0,1,4,0,Brack,Raven Hill,-,0,-,0,0,0",
	"5,18679,2,60,63,8,0,0,0,0,1,1,0,Vorakem Doomspeaker,-,-,0,-,0,8,0",
	"6,3872,2,25,25,0,0,0,0,0,1,1,0,Deathsworn Captain,-,-,0,-,0,0,0",
	"7,14506,4,62,62,0,0,0,0,0,0,0,1,Lord Hel'nurath,Summoned by Warlock,-,0,-,0,0,0",
	"4,999999,4,30,30,0,0,0,0,0,1,1,0,Someone New,Darkshire,-,0,-,0,0,5,0,-,-",
	"4,13602,4,30,30,0,0,0,0,0,1,1,0,Greench,-,-,0,-,0,0,0,0,-,Winter Veil",
	"0,601,4,30,30,0,0,0,0,0,0,0,1,Capo the Mean,Never released,-,0,-,0,0,0,1,-,-",
}
local PLACES = {
	["519"] = { "-", { "0,0,300,400,Westfall,Longshore,86400,-" } },
	["520"] = { "-", { "0,0,300,400,Westfall,Longshore,3600,-", "1,0,310,500,Westfall,-,7200,-", "2,0,-1,-1,Westfall,-,7200,-" } },
	["3872"] = { "-", { "0,33,-1,-1,Shadowfang Keep,-" } },
	["14506"] = { "Summoned by Warlock", {} },
	["601"] = { "Never released", {} },
}
local ANSWERS = {
	BTY = function () return "5:7:1:0:0:0:0:0:0:0", { "G,1,R,O,40,0,2,1,0,Westfall,Eastern Kingdoms", "G,4,R,O,10,0,3,0,0,Duskwood,Eastern Kingdoms", "G,5,R,O,3483,8,1,0,0,Hellfire Peninsula,Outland", "G,6,R,I,33,0,1,0,0,Shadowfang Keep,Dungeons and raids", "G,7,R,S,0,0,1,0,0,Summoned%2C place unknown,Summoned" } end,
	BTYB = function (args) assert(args[4] == "R", "the rares aren't asked for as rares") return nil, ROWS end,
	BTYW = function (args) local p = PLACES[args[3]] or { "-", { "0,0,500,500,Duskwood,Darkshire,300,-" } } return args[3] .. ":1:" .. p[1], p[2] end,
	INSC = function (args) return "1", { "C," .. args[3] .. ",15,15,1234,0,456,20,30,2000,1,0,0,Slark" } end,
	INSA = function (args) return "0", { "U," .. args[3] .. ",15,4,1234,0,Slark" } end,
	INSW = function () return "0", {} end,
	INSL = function (args) return "0", args[3] == "519" and { "19130,2500,18,1,1,4,2,10,17,60,0,519,Cold Snap,0" } or {} end,
}
function RARES(cmd, req, args, list)
	local meta, rows = ANSWERS[cmd](args)
	list(cmd, req, meta, rows)
end

function CHECK(t)
	local J, tick, find, textShown, buttonShown = Journal, t.tick, t.find, t.textShown, t.buttonShown
	local function id(group, entry) return (group + 1) * 10000000 + entry end
	local function row(key) return find(function (f) return f.__kind == "Button" and rawget(f, "category") and f.category.id == key and f:IsVisible() end) end
	local function press(b, ...) assert(b, "nothing to press").__scripts.OnClick(b, ...) tick(1) end
	-- Opens the rows over one that aren't open, then picks it.
	local function pick(key, ...)
		local chain = { ... }
		table.insert(chain, key)
		for i = 1, #chain - 1 do if not row(chain[i + 1]) then press(row(chain[i])) end end
		press(row(key))
	end
	local function page() return find(function (f) return rawget(f, "Page") and f.Page.key == "rares" end).Page end
	local EK = "R:Eastern Kingdoms"
	local function fact(name) return find(function (f) return f.__kind == "Button" and f:IsVisible() and rawget(f, "go") and type(f.go) == "function" and rawget(f, "name") and f.name.__text == name end) end

	t.step("the sidebar, and what the page says", function ()
		JournalCharDB.tofuCreatures = { rares = { at = { place = 4 } } } -- a zone, as saved before
		J.state = 18
		J.SetMasterView("E")
		J.OpenSection("rares", true) tick(2)
		assert(row(EK) and row("R:Outland") and row("R:Dungeons and raids") and row("R:Summoned"), "the top rows")
		assert(row(EK).category.total == 4 and row(EK).category.done == 1, "a rare of two zones counts twice: " .. row(EK).category.total)
		pick(id(1, 519), EK, "g1")
		assert(row(id(1, 519)).category.note == "Lv 15" and row(id(1, 520)).category.note == "Lv 19-20", "the levels")
		assert(textShown("^By Altchar") and textShown("^At every stage$") and textShown("^Longshore, Westfall$") and textShown("^1d.* after a kill$"), "the facts")
		assert(not textShown("^Right now$") and not textShown("Nobody can tell"), "whether it is up is told")
		assert(textShown("1,234") and textShown("^Rare, level 15, ID 519$"), "the fight and the card's line")
		assert(J.RARE_LORE[519] and textShown(J.RARE_LORE[519][1]:sub(1, 30):gsub("%p", "%%%0")), "the lore")
	end)

	t.step("every place on the map", function ()
		local p = page()
		assert(p.map:IsVisible() and #p.map.spots == 1, "one place")
		pick(id(1, 520), EK, "g1")
		assert(#p.map.spots == 2 and textShown("^3 places in Westfall$") and textShown("^1h.* to 2h.* after a kill$"), "several places: " .. #p.map.spots)
		local pins = 0
		find(function (f) if f:IsVisible() and type(rawget(f, "spot")) == "table" and rawget(f, "skull") then pins = pins + 1 end return false end)
		assert(pins == 2, "a pin for each: " .. pins)
		press(buttonShown("Enlarge"))
		assert(buttonShown("Map") and not p.map:IsVisible(), "Enlarge")
		press(buttonShown("Map"))
	end)

	t.step("a dungeon's rare, a summoned one, and one without a text", function ()
		pick(id(6, 3872), "R:Dungeons and raids", "g6")
		assert(textShown("^Shadowfang Keep$") and not page().map:IsVisible() and not buttonShown("Enlarge") and not textShown("after a kill"), "a dungeon's rare")
		pick(id(7, 14506), "R:Summoned", "g7")
		assert(textShown("^By Warlock$"), "how it is summoned")
		pick(id(4, 999999), EK, "g4")
		assert(textShown("^A rare creature seen around Darkshire, in Duskwood%.$"), "the plain sentence")
		assert(textShown("^Only before stage 5"), "its stages")
	end)

	t.step("a holiday's rare, and one that nobody can meet", function ()
		pick(id(4, 13602), EK, "g4")
		assert(textShown("^Holiday$") and textShown("^Winter Veil$"), "the holiday")
		assert(row("gone") and row("gone").category.total == 0, "Unobtainable counts: " .. tostring(row("gone") and row("gone").category.total))
		pick(id(0, 601), "gone")
		assert(textShown("^Unobtainable$") and textShown("^Never released$") and not textShown("^Killed$") and not textShown("^Location$"), "the reason")
		J.SetFilterShown("rares", "unobtainable", false)
		assert(not row("gone"), "the Filter's Unobtainable")
		J.ResetFilters("rares")
		for _, order in ipairs({ "expansion", "stage", "place" }) do
			page().org.SetOrder(order) page().Draw() tick(1)
			assert(row("gone"), "Unobtainable is missing in the order " .. order)
		end
	end)

	t.step("Loot, the orders, the Filter, and the search", function ()
		pick(id(1, 519), EK, "g1")
		press(buttonShown("Loot"))
		assert(textShown("Cold Snap"), "the loot")
		pick(id(1, 520), EK, "g1")
		assert(textShown("It drops nothing the Journal lists"), "one without loot")
		press(buttonShown("Overview"))
		local p = page()
		for _, order in ipairs({ "expansion", "stage" }) do
			p.org.SetOrder(order) p.Draw() tick(1)
			assert(order == "expansion" and row("e1") and row("e2") or order == "stage" and row("stage0") and row("stage8"), "Organize: " .. order)
			assert(p.picked, "nothing is open in the order " .. order)
		end
		p.org.SetOrder("place") p.Draw() tick(1)
		J.SetFilterShown("rares", "passed", false)
		if not row("g4") then press(row(EK)) end
		if not row(id(4, 520)) then press(row("g4")) end
		assert(row(id(4, 520)) and not row(id(4, 999999)), "the Filter's Gone")
		J.ResetFilters("rares")
		J.state = 0
		J.Fire("MASTER_VIEW") tick(1)
		pick(id(5, 18679), "R:Outland", "g5")
		assert(row(id(5, 18679)).category.locked, "a rare of a later stage has no padlock")
		J.SetFilterShown("rares", "locked", false)
		assert(not row("R:Outland"), "Locked")
		J.ResetFilters("rares")
		J.state = 18
		p.search:SetText("raven hill") tick(1)
		assert(#p.entries == 1 and p.entries[1].group == 4 and not buttonShown("Overview"), "a subzone finds its rare, in a list")
		p.search:SetText("") tick(1)
		J.OpenSection("explore") tick(1)
		J.OpenBounty("R", 10) tick(1)
		assert(p.picked.zone == 10, "Exploration's way to a zone's rares")
	end)

	assert(t.errors() == 0, "errors in the steps above")
	print("rares page test OK")
end

assert(load(source, "@tools/addon_smoke_test.lua"))()

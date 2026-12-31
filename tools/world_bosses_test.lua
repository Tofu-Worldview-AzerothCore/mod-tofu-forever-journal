-- Elite & World Bosses (TofuBounty.lua, and the parts of CoreBossView.lua and Loot.lua it shares with an instance's page) on the smoke test's stand-in for the game: the list, the facts, the fight, progression, the loot, whether a boss is up, the stage and its map, the search, and the Filter. Run: lua tools/world_bosses_test.lua addon/Journal (Lua 5.3 or later); expected: world bosses test OK.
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
		BOSSES(cmd, req, args, list)
	elseif cmd == "BTY" then]==])
local first = assert(source:find('\nstep("raids tab', 1, true), "addon_smoke_test.lua no longer has its raids step")
source = source:sub(1, first) .. [==[
CHECK({ step = step, tick = tick, find = find, textShown = textShown, buttonShown = buttonShown, sent = sent, errors = function () return errors end })
]==]
date = date or os.date

local BACK = { ["6109"] = "0", ["12397"] = "183600", ["18728"] = "-" }
local ANSWERS = {
	BTY = function (args) return "5:3:1:0:0:2:1:1:5:1", { "G,1,W,O,16,0,2,1,0,Azshara,Kalimdor", "G,4,W,O,3537,0,1,0,0,Borean Tundra,Northrend", "G,2,W,O,4,0,1,0,0,Blasted Lands,Eastern Kingdoms", "G,3,W,O,3483,8,1,0,0,Hellfire Peninsula,Outland" } end,
	BTYB = function () return nil, { "1,6109,3,60,60,0,1,2,1766200000,0,1,1,0,Azuregos,-,Altchar,1766100000,-,0,0,0", "2,12397,3,60,60,0,0,0,0,0,1,1,0,Lord Kazzak,-,-,0,-,0,0,8", "3,18728,3,70,70,8,0,0,0,0,1,1,0,Doom Lord Kazzak,-,-,0,-,0,8,0,0,-,-", "1,15571,3,63,63,0,0,0,0,0,0,0,1,Maws,Quest%3A The Wrath of Neptulon,-,0,-,0,0,0,0,Q,-", "4,25601,1,72,72,13,0,0,0,0,1,1,0,Prince Valanar,-,-,0,-,0,13,0,0,-,-" } end,
	BTYW = function (args) if args[3] == "15571" then return "15571:1:Quest%3A The Wrath of Neptulon", { "0,1,700,500,Azshara,Bay of Storms" } end return args[3] .. ":1:-", { "0,1,560,810,Azshara,Lake Mennar,868400," .. (BACK[args[3]] or "0") } end,
	INSC = function (args) return "3", { "C," .. args[3] .. ",60,60,916025,0,6033,900,1200,2000,1,0,0,Azuregos" } end,
	INSA = function (args) return "0", { "U," .. args[3] .. ",63,3,916025,0,Azuregos", "S," .. args[3] .. ",5145,0,1500" } end,
	INSW = function (args) return "9", args[3] == "12397" and {} or { "T," .. args[3] .. ",5145,10000,12000,15000,20000", "M," .. args[3] .. ",50,5145" } end,
	INSL = function (args) return "0", args[3] == "6109" and { "19130,2500,18,1,1,4,2,10,17,60,0,6109,Cold Snap,0" } or {} end,
}
function BOSSES(cmd, req, args, list)
	local meta, rows = ANSWERS[cmd](args)
	list(cmd, req, meta, rows)
end

function CHECK(t)
	local J, tick, find, textShown, buttonShown = Journal, t.tick, t.find, t.textShown, t.buttonShown
	local function row(id) return find(function (f) return f.__kind == "Button" and rawget(f, "category") and f.category.id == id and f:IsVisible() end) end
	local function press(b, ...) assert(b, "nothing to press").__scripts.OnClick(b, ...) tick(1) end
	local GROUPS = { [6109] = 1, [15571] = 1, [12397] = 2, [18728] = 3, [25601] = 4 }
	local function id(entry) return GROUPS[entry] and (GROUPS[entry] + 1) * 10000000 + entry or entry end
	local function boss(entry) return row(id(entry)) end
	-- Opens the rows over one that aren't open, then picks it.
	local function pick(entry, ...)
		local chain = { ... }
		table.insert(chain, id(entry))
		for i = 1, #chain - 1 do if not row(chain[i + 1]) then press(row(chain[i])) end end
		press(boss(entry))
	end
	local function page() return find(function (f) return rawget(f, "Page") and f.Page.key == "bosses" end).Page end
	local function asked(cmd) local n = 0 for _, s in ipairs(t.sent) do if s:find("^" .. cmd .. ":") then n = n + 1 end end return n end

	t.step("the list, the facts, and the fight", function ()
		J.state = 18
		J.SetMasterView("E")
		J.OpenSection("bosses", true) tick(2)
		assert(row("kindworld") and row("kindelite") and row("kindworld").category.total == 4 and row("kindelite").category.total == 1, "by kind first")
		pick(6109, "kindworld")
		assert(boss(6109).category.done == 1 and boss(6109).category.total == 1, "the count of a boss")
		assert(buttonShown("Overview") and buttonShown("Loot") and not buttonShown("Where"), "the tabs")
		assert(textShown("916,025") and textShown("6,033") and textShown("^Arcane Explosion$") and textShown("First after 10 to 12 sec"), "the fight")
		assert(textShown("^By Altchar") and textShown("^At every stage$") and textShown("^Lake Mennar, Azshara$") and textShown("^Up$") and textShown("^10d 1h after a kill$"), "the facts")
		assert(textShown("^At 50%% health$") and not textShown("along its health"), "the mark, with what it does then")
		assert(textShown("blue flight") and textShown("|r a magic dispel for Chill") and buttonShown("Read its lore"), "the card")
	end)

	t.step("progression", function ()
		assert(boss(12397).category.note:find("ff5555before stage 8") and boss(6109).category.note == "Lv 60", "the sidebar's notes: " .. tostring(boss(12397).category.note) .. ", " .. tostring(J.Has(J.HELLO_PROGRESSION)))
		pick(12397, "kindworld")
		assert(textShown("^Only before stage 8: gone for this character$") and textShown("^Killed. Back in 2d %dh$") and textShown("^Not yet$"), "one that is gone")
		J.SetFilterShown("bosses", "passed", false)
		assert(not boss(12397) and boss(6109), "the Filter's Gone")
		J.ResetFilters("bosses")
		J.state = 5
		J.Fire("MASTER_VIEW") tick(1)
		pick(12397, "kindworld")
		assert(boss(12397).category.note:find("c299ffbefore stage 8") and textShown("^Only before stage 8$"), "one that will leave")
		pick(18728, "kindworld")
		assert(boss(18728).category.locked and boss(18728).category.note == "stage 8+" and textShown("^From stage 8 on .*: complete the quest Into the Breach$"), "one that isn't there yet")
		assert(textShown("^Nobody can tell$"), "whether it is up, unknown")
		J.state = 18
	end)

	t.step("the stage", function ()
		pick(6109, "kindworld")
		assert(buttonShown("Enlarge") and page().map:IsVisible(), "the map isn't in the middle at first")
		local spot = page().map.spots[1]
		assert(spot and math.abs(spot[1] - 561.12) < 0.01 and math.abs(spot[2] - 541.08) < 0.01, "the boss's place on it")
		press(buttonShown("Enlarge"))
		assert(buttonShown("Map") and not page().map:IsVisible(), "the model isn't in the middle")
		pick(12397, "kindworld")
		assert(buttonShown("Map") and not textShown("^At 50%% health$"), "the choice went with the boss, or the mark stayed")
		press(buttonShown("Map"))
		assert(page().map:IsVisible(), "the map doesn't come back")
	end)

	t.step("whether it is up is asked again", function ()
		pick(6109, "kindworld")
		BACK["6109"] = "3600"
		local before = asked("BTYW")
		tick(25)
		page().DrawDetail() tick(1)
		assert(asked("BTYW") == before + 1 and textShown("^Killed. Back in "), "it isn't asked again after a while")
		BACK["6109"] = "0"
	end)

	t.step("the loot", function ()
		press(buttonShown("Loot"))
		assert(textShown("Cold Snap") and not textShown("916,025"), "the loot")
		pick(12397, "kindworld")
		assert(textShown("This boss drops nothing the Journal lists."), "a boss without loot, on the same tab")
		assert(JournalCharDB.tofuCreatures.bosses.tab == "loot", "the tab isn't kept")
	end)

	t.step("one that a quest brings, and an elite", function ()
		press(buttonShown("Overview"))
		pick(15571, "kindworld")
		assert(textShown("^Brought by$") and textShown("^Quest: The Wrath of Neptulon$") and textShown("^Bay of Storms, Azshara$") and not textShown("^Right now$"), "what brings it, and where")
		pick(25601, "kindelite", "elite/g4")
		assert(textShown("^Elite, level 72, ID 25601$") and textShown("^An elite boss of Borean Tundra%.$"), "the card of an elite")
		J.SetFilterShown("bosses", "elite", false)
		assert(not row("kindelite") and row("kindworld"), "the Filter's Elite bosses")
		J.ResetFilters("bosses")
		J.OpenWorldBoss(25601) tick(1)
		assert(page().picked.entry == 25601, "a link to an elite boss")
	end)

	t.step("the search, the Filter, and Exploration's way", function ()
		local p = page()
		p.search:SetText("hellfire")
		tick(1)
		local found = find(function (f) return f.__kind == "Button" and type(rawget(f, "entry")) == "table" and f.entry.name == "Doom Lord Kazzak" and f:IsVisible() end)
		assert(found and not buttonShown("Overview") and #p.entries == 1, "a zone's name finds its boss, in a list")
		press(found)
		assert(buttonShown("Overview") and p.picked.entry == 18728, "a boss found doesn't open")
		p.search:SetText("")
		tick(1)
		J.SetFilterShown("bosses", "killed", false)
		assert(not boss(6109) and row("kindelite"), "the Filter's Killed")
		J.ResetFilters("bosses")
		for _, order in ipairs({ "expansion", "stage", "place" }) do
			p.org.SetOrder(order) p.Draw() tick(1)
			assert(order == "expansion" and row("e1") and row("e3") or order == "stage" and row("stage0") and row("stage8") or order == "place" and row("W:Kalimdor") and row("W:Outland"), "Organize: " .. order)
		end
		pick(6109, "W:Kalimdor", "g1")
		J.OpenSection("rares") tick(1)
		J.OpenBounty("W", 4) tick(1)
		assert(p.picked.entry == 12397, "Exploration's way to a zone's boss")
	end)

	assert(t.errors() == 0, "errors in the steps above")
	print("world bosses test OK")
end

assert(load(source, "@tools/addon_smoke_test.lua"))()

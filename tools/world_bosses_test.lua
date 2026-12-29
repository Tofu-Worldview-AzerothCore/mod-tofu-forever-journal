-- World Bosses (TofuBounty.lua, and the parts of CoreBossView.lua and Loot.lua it shares with an instance's page) on the smoke test's stand-in for the game: the list, the fight, the loot with its menus, whether a boss is up, the stage and its map, the search, and Back. Run: lua tools/world_bosses_test.lua addon/Journal (Lua 5.3 or later); expected: world bosses test OK.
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
	BTY = function (args) return "5:3:1:0:0:2:1:1:3:1", { "G,1,W,O,16,0,1,1,0,Azshara,Kalimdor", "G,2,W,O,4,0,1,0,0,Blasted Lands,Eastern Kingdoms", "G,3,W,O,3483,8,1,0,0,Hellfire Peninsula,Outland" } end,
	BTYB = function () return nil, { "1,6109,3,60,60,0,1,2,1766200000,0,1,1,0,Azuregos,-,Altchar,1766100000,-,0", "2,12397,3,60,60,0,0,0,0,0,1,1,0,Lord Kazzak,-,-,0,-,0", "3,18728,3,70,70,8,0,0,0,0,1,1,0,Doom Lord Kazzak,-,-,0,-,0" } end,
	BTYW = function (args) return args[3] .. ":1:-", { "0,1,560,810,Azshara,Lake Mennar,868400," .. BACK[args[3]] } end,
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
	local function pick(id, continent) if not row(id) then press(row("W:" .. continent)) end press(row(id)) end
	local function page() return find(function (f) return rawget(f, "Page") and f.Page.key == "bosses" end).Page end
	local function asked(cmd) local n = 0 for _, s in ipairs(t.sent) do if s:find("^" .. cmd .. ":") then n = n + 1 end end return n end

	t.step("the list and the fight", function ()
		J.state = 18
		J.SetMasterView("E")
		J.OpenSection("bosses", true) tick(2)
		assert(row("W:Eastern Kingdoms") and row("W:Kalimdor") and row("W:Outland"), "the continents")
		assert(row(12397), "the first boss isn't open")
		pick(6109, "Kalimdor")
		assert(row(6109).category.done == 1 and row(6109).category.total == 1, "the count of a boss")
		assert(buttonShown("Fight") and buttonShown("Loot") and buttonShown("Where"), "the tabs")
		assert(textShown("916,025") and textShown("6,033") and textShown("^Arcane Explosion$") and textShown("First after 10 to 12 sec"), "the fight")
		assert(textShown("Killed|r by Altchar") and textShown("This character: 2 kills"), "who killed it")
		assert(textShown("^The fight, along its health$") and textShown("^50%%$"), "the strip")
	end)

	t.step("the stage", function ()
		local maps = page().maps
		assert(buttonShown("Show the map") and maps.small:IsVisible() and not maps.large:IsVisible() and textShown("^Azuregos$"), "the model isn't large at first")
		press(buttonShown("Show the map"))
		assert(buttonShown("Show the model") and maps.large:IsVisible() and not maps.small:IsVisible(), "the map isn't in the middle")
		assert(maps.large.spot and math.abs(maps.large.spot[1] - 561.12) < 0.01 and math.abs(maps.large.spot[2] - 541.08) < 0.01, "the boss's place on it")
		pick(12397, "Eastern Kingdoms")
		assert(maps.large:IsVisible() and not textShown("^The fight, along its health$"), "the choice went with the boss, or the strip stayed")
		press(buttonShown("Show the model"))
		maps.small.click()
		assert(maps.large:IsVisible(), "a click on the small map")
		press(buttonShown("Show the model"))
	end)

	t.step("whether it is up", function ()
		pick(6109, "Kalimdor")
		press(buttonShown("Where"))
		assert(textShown("^Lake Mennar, Azshara$") and textShown("^56.0, 81.0$") and buttonShown("Map"), "the place")
		assert(textShown("Yes, it is up.") and textShown("After a kill it takes 10d 1h to come back."), "up")
		pick(12397, "Eastern Kingdoms")
		assert(textShown("It is back in 2d 2h"), "not up")
		pick(18728, "Outland")
		assert(textShown("Nobody can tell now") and not textShown("is up"), "unknown")
		pick(6109, "Kalimdor")
		BACK["6109"] = "3600"
		local before = asked("BTYW")
		tick(25)
		page().DrawDetail() tick(1)
		assert(asked("BTYW") == before + 1 and textShown("It is back in "), "it isn't asked again after a while")
		J.state = 3
		page().DrawDetail() tick(1)
		BACK["6109"] = "0"
	end)

	t.step("the loot", function ()
		J.state = 18
		press(buttonShown("Loot"))
		assert(textShown("Cold Snap") and not textShown("916,025"), "the loot")
		pick(12397, "Eastern Kingdoms")
		assert(textShown("This boss drops nothing the Journal lists."), "a boss without loot, on the same tab")
		assert(JournalCharDB.tofuCreatures.bosses.tab == "loot", "the tab isn't kept")
	end)

	t.step("the search, the Filter, and Back", function ()
		local p = page()
		p.search:SetText("hellfire")
		tick(1)
		local found = find(function (f) return f.__kind == "Button" and type(rawget(f, "entry")) == "table" and f.entry.name == "Doom Lord Kazzak" and f:IsVisible() end)
		assert(found and not buttonShown("Fight") and #p.entries == 1, "a zone's name finds its boss, in a list")
		press(found)
		assert(buttonShown("Fight") and p.picked.entry == 18728, "a boss found doesn't open")
		p.search:SetText("")
		tick(1)
		J.SetFilterShown("bosses", "killed", false)
		assert(not row("W:Kalimdor") and row("W:Outland"), "the Filter's Killed")
		J.ResetFilters("bosses")
		pick(6109, "Kalimdor")
		J.OpenSection("rares") tick(1)
		J.OpenWorldBoss(6109) tick(1)
		assert(J.view.section == "bosses" and textShown("Azuregos"), "a link to one boss")
		J.OpenBounty("W", 4) tick(1)
		assert(p.picked.entry == 12397, "Exploration's way to a zone's boss")
	end)

	assert(t.errors() == 0, "errors in the steps above")
	print("world bosses test OK")
end

assert(load(source, "@tools/addon_smoke_test.lua"))()

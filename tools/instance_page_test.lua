-- An instance's page (Instance.lua, InstanceScaling.lua, Overview.lua, Loot.lua, CoreBossView.lua) on the smoke test's stand-in for the game: the mode button and the pop-up, a fight's numbers for the group, the stage, a rare's places, Trash drops, sets linked from loot, and Back. Run: lua tools/instance_page_test.lua addon/Journal (Lua 5.3 or later); expected: instance page test OK. It cuts the smoke test at its step "the Map tab": keep it.
local dir = arg and arg[1] or "addon/Journal"
arg = { dir }
local function read(path) local f = assert(io.open(path)) local s = f:read("*a") f:close() return s end
local source = read("tools/addon_smoke_test.lua")
local function put(old, new)
	local a, b = source:find(old, 1, true)
	assert(a, "addon_smoke_test.lua no longer has: " .. old)
	source = source:sub(1, a - 1) .. new .. source:sub(b + 1)
end
put('\telseif cmd == "L" then', [==[
	elseif cmd == "INSN" and not NO_NUMBERS then
		list("INSN", req, "9", { "C,639,20,20,3500,900,700,56,74,2000,1,1,0,Edwin VanCleef", "R,639,2,186", "I,639,2147487360,1,4", "D,639,5145,d,79,88,4,0,0,10,1", "D,639,5145,p,50,50,4,0,0,0,0", "C,646,19,19,2000,0,0,10,12,1500,1,0,1,Defias Companion", "C,596,19,19,1500,0,300,20,30,2000,1,0,0,Miner Johnson" })
	elseif cmd == "INSG" and not NO_NUMBERS then
		if args[3] == "159" then list("INSG", req, "1:0:25:25:0", {}) else
			local rows = {}
			for n = 1, 10 do rows[n] = n .. "," .. n * 200 .. "," .. n * 200 .. "," .. n * 200 end
			list("INSG", req, PLAYERS .. ":0:5:10:1", rows)
		end
	elseif cmd == "INSF" and not NO_NUMBERS then
		list("INSF", req, "9", args[4] == "3" and { "M,639,66,-", "M,639,33,5145" } or args[4] ~= "6" and {} or { "T,639,5145,10000,12000,15000,20000", "T,639,7777,0,0,0,0", "M,639,50,7777", "H,639,1,100,The Deck,5145,-", "H,639,2,50,Allies%20Arrive,7777,Two guards join him" })
	elseif cmd:match("^INS[NGF]$") then
		reply("ERR:" .. req .. ":unknown")
	elseif cmd == "INSP" then
		list("INSP", req, "36:3", { "S,100,596,1,-100,-200,50,150,0,255,622,Goblin Engineer", "S,100,596,1,-110,-210,50,850,0,255,0,-", "S,100,596,2,-120,-220,50,1000,0,255,0,-", "S,100,596,1,-130,-230,50,1000,13,255,0,-" })
	elseif cmd == "INST" then
		list("INST", req, "4", args[3] ~= "6" and {} or { "I,5191,120,16,1,1,3,2,7,13,24,19,622,Cruel Barb,0,3", "I,50001,40,16,1,1,4,2,7,13,70,0,1731,Mage Blade,0,1", "C,622,12,Goblin Engineer", "C,1731,4,Goblin Craftsman" })
	elseif cmd == "L" then]==])
local first = assert(source:find('\nstep("the Map tab', 1, true), "addon_smoke_test.lua no longer has its Map tab step")
-- the steps before it that open the instance page have texts of their own; this test brings its own
local before = assert(source:find('\nstep("raids tab', 1, true), "addon_smoke_test.lua no longer has its raids step")
source = source:sub(1, math.min(first, before)) .. [==[
CHECK({ step = step, tick = tick, find = find, textShown = textShown, buttonShown = buttonShown, sent = sent, menu = function () return lastMenu end, tip = function () return table.concat(tipLines, "\n") end, errors = function () return errors end })
]==]
date = date or os.date
PLAYERS = 1

function CHECK(t)
	local J, tick, textShown, buttonShown = Journal, t.tick, t.textShown, t.buttonShown
	local function press(text) local b = assert(buttonShown(text), "no button " .. text) b.__scripts.OnClick(b) tick(1) return b end
	local function row(name) return t.find(function (f) return f.__kind == "Button" and rawget(f, "badge") and f:IsVisible() and (f.text.__text or ""):find(name) end) end
	local function pick(name) local b = assert(row(name), "no row " .. name) b.__scripts.OnClick(b) tick(1) end
	local function model() return t.find(function (f) return f.__kind == "DressUpModel" and f:IsVisible() and not rawget(f, "ShowMap") end) end
	local function hover(f) f.__scripts.OnEnter(f) return t.tip() end
	local function stat(name) return t.find(function (f) return rawget(f, "label") and rawget(f, "value") and f:IsVisible() and f.label.__text == name end) end
	local function plain(text) return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
	local function newScale() tick(5) J.Fire("GROUP_SIZE") tick(1) end

	t.step("About", function ()
		J.OpenInstance(6)
		tick(1)
		J.Instance(6).variants[1].players = 10 -- as on this server
		J.RefreshPage()
		tick(1)
		assert(textShown("^About the dungeon$") and textShown("^Bosses$") and textShown("^Rares$") and row("Trash drops"), "a row is missing")
		assert(textShown("^Difficulty$") and textShown("saved, 1/2 defeated") and textShown("^To enter$") and textShown("^Entrance$") and textShown("1 to pick up"), "a part of About is missing")
		assert(buttonShown("About") and buttonShown("Loot") and buttonShown("Quests") and not buttonShown("Fight"), "the tabs of About")
		assert(not model(), "a model with nothing picked")
	end)

	t.step("the fight, scaled to the group", function ()
		pick("Edwin VanCleef")
		assert(buttonShown("Fight") and not buttonShown("About"), "the tabs of a boss")
		assert(stat("Health").value.__text == "|cff40ff40700|r", stat("Health").value.__text)
		assert(hover(stat("Health")):find("Made for 5 players: 3,500", 1, true), t.tip())
		assert(stat("Mana").value.__text == "|cff40ff40180|r" and stat("Armor").value.__text == "700" and hover(stat("Armor")):find("%d+%% less damage"), "mana or armor")
		assert(stat("Resistance").value.__text == "Fire 186", stat("Resistance").value.__text)
		assert(stat("Immune to").value.__text == "Fire damage, taunt, interrupts" or stat("Immune to").value.__text:find("^Fire damage, taunt"), stat("Immune to").value.__text)
		assert(textShown("^Auto Attack$") and textShown("11 to 15|r physical damage every 2 sec, and more with the off hand"), "the melee hit")
		assert(textShown("16 to 18") and textShown("Fire damage, within 10 yards") and textShown("50%% of maximum health"), "an ability's numbers")
		assert(textShown("Enrage timer: 10 min") and textShown("^Hard Enrage$") and textShown("Cast 5 min into the fight"), "the enrage timers")
		assert(textShown("^Add: Defias Companion") and textShown("Gives a Defias Coin") and textShown("Green numbers are for 1 player."), "adds, rewards, or the note")
		PLAYERS = 5
		newScale()
		assert(stat("Health").value.__text == "3,500" and not textShown("Green numbers"), "five players: " .. stat("Health").value.__text)
	end)

	t.step("the stage", function ()
		assert(model() and buttonShown("Show the model"), "no small model over the map")
		press("Show the model")
		assert(model() and buttonShown("Show the map") and textShown("^Edwin VanCleef$"), "the model isn't on the stage")
		pick("Mr. Smite")
		assert(buttonShown("Show the map"), "the stage changed with the boss")
		J.Show({ boss = 6, tab = "map" })
		tick(1)
		assert(buttonShown("Show the model") and buttonShown("Fight"), "a link to the map didn't bring it")
		local add = t.find(function (f) return rawget(f, "showModel") and f:IsVisible() and f.name == "Defias Companion" end)
		add.__scripts.OnClick(add)
		tick(1)
		assert(rawget(model(), "shownEntry") == 646, "a click on an add didn't show its model")
	end)

	t.step("timers, phases, and marks", function ()
		J.OpenInstance(6, { boss = 6 })
		tick(1)
		assert(textShown("First after 10 to 12 sec, then every 15 to 20 sec") and textShown("At the start, only once") and textShown("At 50%% health"), "the timers")
		assert(textShown("^1. The Deck$") and textShown("^2. Allies Arrive$") and textShown("^from 50%%$"), "the strip")
		local p = t.find(function (f) return rawget(f, "phase") and f:IsVisible() and f.phase.number == 2 end)
		assert(hover(p):find("Two guards join him", 1, true), t.tip())
		p.__scripts.OnClick(p)
		tick(1)
		assert(textShown("^Phase 2: Allies Arrive$") and textShown("^Berserk$") and not textShown("^Arcane Explosion$") and textShown("^Add: Defias Companion"), "the picked phase")
		p.__scripts.OnClick(p)
		tick(1)
		assert(textShown("^Arcane Explosion$") and not textShown("^Phase 2"), "the whole fight")
		pick("Mr. Smite")
		assert(textShown("^The fight, along its health$") and textShown("^66%%$") and textShown("^33%%$") and not textShown("^1. The Deck$"), "the marks of a boss without phases")
		pick("About the dungeon")
		assert(not textShown("^The fight, along its health$"), "the strip stays without a boss")
	end)

	t.step("the mode button and the pop-up", function ()
		PLAYERS = 2
		pick("Edwin VanCleef")
		newScale()
		press("5-10M")
		assert(textShown("^Made for$") and textShown("^5 players$") and textShown("^1 to 10 players$") and textShown("^2 players$") and textShown("40%%|r"), "the pop-up's lines")
		local bar = t.find(function (f) return rawget(f, "players") == 10 and rawget(f, "fill") and f:IsVisible() end)
		assert(plain(hover(bar)):find("7,000 health", 1, true) and t.tip():find("112 to 148", 1, true), t.tip())
		press("5-10M")
		assert(not textShown("^Made for$"), "a second click didn't close it")
		J.OpenInstance(159)
		tick(1)
		local b = assert(t.find(function (f) return f.__kind == "Button" and f:IsVisible() and ((rawget(f, "__fs") and f.__fs.__text or f.__text or "")):find("^1%-%d+M") end), "no mode button on a raid")
		b.__scripts.OnClick(b)
		if not textShown("Your group now") then t.menu()[#t.menu()].func() end
		tick(1)
		assert(textShown("Your group now") and textShown("always the same"), "a raid's pop-up")
		press("All dungeons and raids")
		assert(J.view.page == "home" and not textShown("Your group now"), "the way back to the list")
	end)

	t.step("a rare's places", function ()
		J.OpenInstance(6)
		tick(1)
		pick("Miner Johnson")
		assert(buttonShown("Where") and textShown("^Where it can stand$"), "no Where tab")
		assert(textShown("Place 1|r  85%% of the time") and textShown("Place 2|r  15%% of the time") and textShown("^otherwise Goblin Engineer$"), "the places")
		assert(not textShown("Place 3"), "a place of another mode or stage")
	end)

	t.step("Trash drops, and Back", function ()
		pick("Trash drops")
		assert(J.view.trash and not J.view.boss and buttonShown("Loot") and not buttonShown("Quests"), "the tabs of Trash drops")
		JournalCharDB.lootClass = false
		J.RefreshPage()
		tick(1)
		assert(textShown("^Mage Blade$") and textShown("Goblin Craftsman"), "a trash drop")
		local r = t.find(function (f) return rawget(f, "data") and f:IsVisible() and f.data.item == 5191 end)
		assert(hover(r):find("Likeliest from Goblin Engineer (12 in here), and from 2 other kinds", 1, true), t.tip())
		Journal.Back()
		tick(1)
		assert(not J.view.trash and J.view.boss == 100, "Back from Trash drops")
		Journal.Back()
	end)

	t.step("a set linked from its loot", function ()
		local opened
		J.LoadGearCatalog = function (done) done({ cards = { { name = "Defias Leather", group = "D", tier = "Sets", wears = { 5191, 5193 } }, { name = "A weapon", group = "F", tier = "F", wears = { 2874 } } } }) end
		Journal.OpenGear = function (group, tier) opened = group .. ":" .. tier return true end
		J.Fire("CACHE_RESET")
		J.OpenInstance(6, { boss = 6, tab = "loot" })
		tick(1)
		assert(textShown("Part of Defias Leather") and not textShown("Part of A weapon"), "the row doesn't name the set")
		local r = t.find(function (f) return rawget(f, "data") and f:IsVisible() and f.data.item == 5193 end)
		r.__scripts.OnClick(r)
		assert(opened == "D:Sets", tostring(opened))
	end)

	t.step("a server without the numbers", function ()
		NO_NUMBERS = true
		J.Fire("CACHE_RESET")
		J.OpenInstance(6, { boss = 6 })
		tick(1)
		assert(textShown("^Arcane Explosion$") and stat("Health").value.__text == "3,500", "nothing without them")
	end)

	assert(t.errors() == 0, t.errors() .. " error(s)")
	print("instance page test OK")
end

assert(load(source, "@tools/addon_smoke_test.lua"))()

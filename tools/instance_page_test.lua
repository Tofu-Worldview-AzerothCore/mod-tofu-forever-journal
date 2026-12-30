-- An instance's page (Instance.lua, InstanceScaling.lua, Overview.lua, Loot.lua, CoreBossView.lua) on the smoke test's stand-in for the game: the card, the line with the mode, the slider, Overview's parts and links, the lore and tips, a fight's numbers for the group, the stage, Loot's menus and sections, a rare's places, Generic Drops, sets linked from loot, and Back. Run: lua tools/instance_page_test.lua addon/Journal (Lua 5.3 or later); expected: instance page test OK. It cuts the smoke test at its step "the Map tab": keep it.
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
		list("INSP", req, "36:3", args[3] == "10008" and { "M,626,1,Foreman Thistlenettle,167", "N,167,Oh Brother", "W,626,1,-11327.6,1539.1,28.5,1000,0,255", "M,824,0,Defias Digger,214", "W,824,1,-11300,1540,28,1000,0,255", "P,q,C,5,1,-11300,1540,28,1000,0,255,0,Somebody Outside", "Q,C,5,167,-" } or { "M,634,1,Defias Overseer,9999", "N,9999,A Quest Inside", "W,634,1,-192.4,-448.9,54.4,500,0,255", "S,100,596,1,-100,-200,50,150,0,255,622,Goblin Engineer", "S,100,596,1,-110,-210,50,850,0,255,0,-", "S,100,596,2,-120,-220,50,1000,0,255,0,-", "S,100,596,1,-130,-230,50,1000,13,255,0,-" })
	elseif cmd == "INST" then
		list("INST", req, "4", args[3] ~= "6" and {} or { "I,5191,120,16,1,1,3,2,7,13,24,19,622,Cruel Barb,0,0,255,3", "I,50001,40,16,1,1,4,2,7,13,70,0,1731,Mage Blade,0,0,255,1", "C,622,12,Goblin Engineer", "C,1731,4,Goblin Craftsman" })
	elseif cmd == "L" then]==])
put('"2,1,3974,0,1,Houndmaster Loksey"', '"2,1,3974,0,1,Houndmaster Loksey", "9,0,0,4,1,A boss of a quest,1,0,0,255,Take the quest at the door.", "7,0,14693,4,1,Scorn,4,0,6,7,-", "100,255,6490,1,1,Azshir", "8,0,23682,4,1,Headless Horseman,3,12,0,255,-", "10,0,15082,4,1,One that is there,3,2,0,255,-"')
put("The Four Horsemen\" })", "The Four Horsemen\", \"11,0,639,0,7,Two at Once,0,0,0,255,-,639/Edwin VanCleef/596/Miner Johnson\" })")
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

	local function tabsThere() return buttonShown("Overview") and buttonShown("Loot") and buttonShown("Quests") and not buttonShown("Fight") and not buttonShown("Where") and not buttonShown("About") end
	local function noQuests() return buttonShown("Overview") and buttonShown("Loot") and not buttonShown("Quests") end

	t.step("the card, and Overview", function ()
		J.OpenInstance(6)
		tick(1)
		J.Instance(6).variants[1].players = 10 -- as on this server
		J.RefreshPage()
		tick(1)
		assert(not textShown("^About the dungeon$") and textShown("^Bosses$") and textShown("^Rares$") and row("Generic Drops"), "the rows at the left")
		assert(textShown("^Dungeons & Raids$") and textShown("^Classic$"), "the way back")
		assert(textShown("^Deadmines$") and textShown("^Dungeon, level %d+%-%d+$") and textShown("%d ?/ ?%d bosses"), "the card's name, levels, or count")
		assert(textShown("^Scaling$") and textShown("^1 player$") and not textShown("[Dd]efault"), "the scaling")
		assert(textShown("^Open from$") and textShown("^Location$") and textShown("saved, 1/2 defeated") and textShown("^To enter$") and textShown("^Your progress$"), "a part of Overview is missing")
		assert(tabsThere(), "the tabs")
		assert(J.INSTANCE_NOTES[36].lore and textShown(J.INSTANCE_NOTES[36].lore:sub(1, 30)) and textShown("^Watch$"), "the lore and tips")
		assert(buttonShown("Enlarge") and rawget(model(), "shownEntry") == 639, "the last boss's model isn't on the card")
	end)

	t.step("the slider, and the way to the entrance", function ()
		local slider = t.find(function (f) return f.__kind == "Slider" and f:IsVisible() and rawget(f:GetParent(), "slider") == f end)
		assert(slider, "no slider")
		slider.__scripts.OnValueChanged(slider, 4)
		tick(1)
		assert(J.ctx.players == 4 and textShown("^4 players$") and textShown("^40%%$") == nil and textShown("^80%%$") and textShown("^1%-10M |cffffd200%(4 players%)|r$"), "four players looked at")
		slider.__scripts.OnValueChanged(slider, 1)
		tick(1)
		assert(J.ctx.players == nil and textShown("^20%%$") and textShown("^1%-10M |cff40ff40%(1 player%)|r$"), "back to the group's own")
		local link = t.find(function (f) return rawget(f, "go") and rawget(f, "name") and f:IsVisible() and f.name.__text == "Location" end)
		local asked
		local open = J.OpenEntrance
		J.OpenEntrance = function (inst) asked = inst.id end
		link.__scripts.OnClick(link)
		J.OpenEntrance = open
		assert(asked == 6, "the Location link")
	end)

	t.step("the fight, scaled to the group", function ()
		pick("Edwin VanCleef")
		assert(tabsThere() and J.view.tab == "overview", "the tabs changed with the pick")
		assert(stat("Health").value.__text == "|cff40ff40700|r", stat("Health").value.__text)
		assert(hover(stat("Health")):find("700 for 1 player |cffb0b0b0(3,500 default)", 1, true), t.tip())
		assert(stat("Mana").value.__text == "|cff40ff40180|r" and stat("Armor").value.__text == "700" and hover(stat("Armor")):find("%d+%% less damage"), "mana or armor")
		assert(stat("Resistance").value.__text == "Fire 186", stat("Resistance").value.__text)
		assert(stat("Immune to").value.__text == "Fire damage, taunt, interrupts" or stat("Immune to").value.__text:find("^Fire damage, taunt"), stat("Immune to").value.__text)
		assert(textShown("^Auto Attack$") and textShown("11 to 15|r physical damage every 2 sec, and more with the off hand"), "the melee hit")
		assert(textShown("16 to 18") and textShown("Fire damage, within 10 yards") and textShown("50%% of maximum health"), "an ability's numbers")
		assert(textShown("Enrage timer: 10 min") and textShown("^Hard Enrage$") and textShown("Cast 5 min into the fight"), "the enrage timers")
		assert(textShown("^Add: Defias Companion") and textShown("Gives a Defias Coin") and not textShown("Green numbers"), "adds or rewards")
		PLAYERS = 5
		newScale()
		assert(stat("Health").value.__text == "3,500" , "five players: " .. stat("Health").value.__text)
		J.LookAtPlayers(2)
		tick(1)
		assert(stat("Health").value.__text == "|cffffd2001,400|r", "two players looked at, yellow: " .. stat("Health").value.__text)
		J.LookAtPlayers(nil)
		tick(1)
	end)

	t.step("the stage", function ()
		assert(model() and buttonShown("Enlarge"), "no model on the card")
		press("Enlarge")
		assert(model() and buttonShown("Map") and JournalCharDB.instanceStage == "model", "the model isn't on the stage")
		pick("Mr. Smite")
		assert(buttonShown("Map") and not buttonShown("Enlarge"), "the stage changed with the boss")
		J.Show({ boss = 6, tab = "map" })
		tick(1)
		assert(buttonShown("Enlarge") and J.view.tab == "overview", "a link to the map didn't bring it")
		local add = t.find(function (f) return rawget(f, "showModel") and f:IsVisible() and f.name == "Defias Companion" end)
		add.__scripts.OnClick(add)
		tick(1)
		assert(rawget(model(), "shownEntry") == 646, "a click on an add didn't show its model")
	end)

	t.step("timers, phases, and marks", function ()
		J.OpenInstance(6, { boss = 6 })
		tick(1)
		assert(textShown("First after 10 to 12 sec, then every 15 to 20 sec") and textShown("At the start, only once") and textShown("At 50%% health"), "the timers")
		-- each phase with what it does then under it, in one list
		local function stage(name) return t.find(function (f) return rawget(f, "stage") and f:IsVisible() and f.name.__text == name end) end
		assert(textShown("^Phase 1: The Deck$") and textShown("^Phase 2: Allies Arrive$") and textShown("^from 50%%$") and textShown("^Two guards join him%.$"), "the phases")
		assert(textShown("^Berserk$") and textShown("^Arcane Explosion$") and textShown("^Add: Defias Companion"), "the abilities of all phases")
		assert(not textShown("along its health") and not textShown("phase by phase"), "the strip under the map is still there")
		local p = stage("Phase 2: Allies Arrive")
		-- another creature's model is shown: the first click brings the phase's own
		assert(hover(p):find("show the model", 1, true), t.tip())
		p.__scripts.OnClick(p)
		tick(1)
		p = stage("Phase 2: Allies Arrive")
		assert(textShown("^Berserk$") and hover(p):find("fold", 1, true), t.tip())
		p.__scripts.OnClick(p)
		tick(1)
		assert(stage("Phase 2: Allies Arrive") and textShown("^Arcane Explosion$") and not textShown("^Berserk$"), "a folded phase")
		p = stage("Phase 2: Allies Arrive")
		p.__scripts.OnClick(p)
		tick(1)
		assert(textShown("^Berserk$"), "the phase doesn't open again")
		pick("Mr. Smite")
		assert((textShown("^At 66%% and 33%% health$") or textShown("^At 66%% health$") and textShown("^At 33%% health$")) and not textShown("^Phase 1"), "the marks of a boss without phases")
		J.Show({ boss = false })
		tick(1)
		assert(not textShown("^At 66%%"), "the marks stay without a boss")
	end)

	t.step("the line over the name", function ()
		PLAYERS = 2
		pick("Edwin VanCleef")
		newScale()
		assert(textShown("^1%-10M |cff40ff40%(2 players%)|r$") and not buttonShown("1-10M"), "the group's own number, with a boss picked")
		J.Show({ boss = false })
		tick(1)
		local ten = t.find(function (f) return rawget(f, "players") == 10 and f.__kind == "Button" and f:IsVisible() end)
		ten.__scripts.OnClick(ten)
		tick(1)
		assert(J.ctx.players == 10 and textShown("^200%%$") and textShown("^1%-10M |cffffd200%(10 players%)|r$"), "a number under the ramp")
		J.LookAtPlayers(nil)
		tick(1)
		J.OpenInstance(159, { variant = 0 })
		tick(1)
		local b = assert(t.find(function (f) return f.__kind == "Button" and f:IsVisible() and (f.__text or ""):find("^1%-%d+M") end), "no menu on a raid with several modes")
		assert(not b.__text:find("player"), "a raid with a number of players")
		b.__scripts.OnClick(b)
		for _, e in ipairs(t.menu()) do assert(e.text:find("^1%-%d+M") and e.text ~= "Scaling", "the menu: " .. e.text) end
		t.menu()[2].func()
		tick(1)
		assert(J.view.variant == J.VariantsFor(J.Instance(159), J.view.tier)[2].id, "the menu doesn't change the mode")
		assert(textShown("Raids are always at full strength"), "a raid's Overview")
		local back = t.find(function (f) return f.__kind == "Button" and f:IsVisible() and rawget(f, "Set") and rawget(f, "text") and f.text.__text == "Dungeons & Raids" end)
		back.__scripts.OnClick(back)
		tick(1)
		assert(J.view.page == "home" and not textShown("always at full strength"), "the way back to the list")
	end)

	t.step("a rare's places", function ()
		J.OpenInstance(6)
		tick(1)
		pick("Miner Johnson")
		assert(noQuests() and textShown("^Where it can stand$"), "no places, or a Quests tab without a quest")
		assert(textShown("Place 1|r  85%% of the time") and textShown("Place 2|r  15%% of the time") and textShown("^otherwise Goblin Engineer$"), "the places")
		assert(not textShown("Place 3"), "a place of another mode or stage")
	end)

	t.step("Generic Drops, and Back", function ()
		pick("Generic Drops")
		assert(J.view.trash and not J.view.boss and tabsThere() and J.view.tab == "loot", "Generic Drops didn't open its loot")
		J.RefreshPage()
		tick(1)
		assert(textShown("^Mage Blade$") and textShown("Goblin Craftsman"), "a trash drop")
		local r = t.find(function (f) return rawget(f, "data") and f:IsVisible() and f.data.item == 5191 end)
		assert(hover(r):find("Likeliest from Goblin Engineer (12 in here), and from 2 other kinds", 1, true), t.tip())
		Journal.Back()
		tick(1)
		assert(not J.view.trash and J.view.boss == 100, "Back from Generic Drops")
		Journal.Back()
	end)

	t.step("Loot: currencies, and what drops at another stage", function ()
		local info, has, load, state = GetItemInfo, J.Has, J.LoadLoot, J.state
		function GetItemInfo(id) if id == 47241 or id == 45624 or id == 40753 then return "Emblem " .. id, "link", 4, 80, 0, "Money(OBSOLETE)", "Money(OBSOLETE)", 1, "", "Interface\\Icons\\X", 0 end return info(id) end
		function J.Has(flag) return flag == J.HELLO_PROGRESSION or has(flag) end
		function J.LoadLoot(_, _, _, done)
			local function emblem(item, era, ends) return { item = item, chance = 10000, flags = 4, minCount = 2, maxCount = 2, quality = 4, class = 10, subclass = 0, invType = 0, ilvl = 80, reqLevel = 0, boss = 6, name = "Emblem " .. item, classes = 0, era = era, ends = ends } end
			local shard = emblem(28558, 0, 0)
			shard.class, shard.name = 12, "Spirit Shard"
			done({ emblem(40753, 14, 15), emblem(47241, 16, 0), emblem(45624, 15, 16), shard })
		end
		J.state = 15
		J.OpenInstance(6)
		J.Show({ boss = 6, tab = "loot" })
		J.RefreshPage()
		tick(1)
		assert(textShown("^Currency$") and not textShown("OBSOLETE") and not textShown("^Token$"), "a currency's kind")
		assert(textShown("^Emblem 45624$") and textShown("^Emblem 47241$") and textShown("Stage 16") and textShown("^3 items$"), "this stage's emblem and the next")
		assert(not textShown("^Emblem 40753$"), "an emblem that no longer drops")
		assert(textShown("^Spirit Shard$"), "a currency the game calls a quest item is folded away")
		local r = t.find(function (f) return rawget(f, "data") and f:IsVisible() and f.data.item == 45624 end)
		assert(hover(r):find("Drops only before progression stage 16/18", 1, true) and not t.tip():find("extra conditions", 1, true), t.tip())
		r = t.find(function (f) return rawget(f, "data") and f:IsVisible() and f.data.item == 47241 end)
		assert(hover(r):find("progression stage 16/18", 1, true), t.tip())
		r = t.find(function (f) return rawget(f, "data") and f:IsVisible() and f.data.item == 28558 end)
		assert(hover(r):find("while your side holds", 1, true), t.tip())
		GetItemInfo, J.Has, J.LoadLoot, J.state = info, has, load, state
		J.RefreshPage()
		tick(1)
	end)

	t.step("Loot: recipes, materials, and other things each have a section", function ()
		local load = J.LoadLoot
		function J.LoadLoot(_, _, _, done)
			local list = {}
			for i, k in ipairs({ { 9, 0, "Plan" }, { 3, 0, "Gem" }, { 7, 7, "Ore" }, { 15, 1, "Dust" }, { 15, 3, "Snowball" }, { 0, 0, "Potion" }, { 15, 5, "Reins" }, { 15, 2, "Whelp" }, { 1, 0, "Bag" }, { 12, 0, "Head" } }) do list[i] = { item = 990000 + i, chance = 100, flags = 0, minCount = 1, maxCount = 1, quality = 1, class = k[1], subclass = k[2], invType = 0, ilvl = 1, reqLevel = 0, boss = 6, name = k[3], classes = 0 } end
			done(list)
		end
		J.Show({ boss = false, tab = "loot" })
		J.RefreshPage()
		tick(1)
		local heads, at = {}, {}
		t.find(function (f) if rawget(f, "caret") and rawget(f, "section") and f:IsVisible() then heads[f.section.text], at[f.section.text] = #f.section.items, f.section.order end end)
		assert(heads["Quest items"] == 1 and heads.Recipes == 1 and heads.Materials == 3 and heads.Other == 2 and heads["Edwin VanCleef"] == 3, "what each section holds")
		assert(at.Recipes < at.Materials and at.Materials < at.Other, "their order")
		assert(textShown("^Reins$") and textShown("^Whelp$") and textShown("^Bag$") and not textShown("^Snowball$"), "a mount, a pet, or a bag isn't with its boss, or Other is open")
		J.LoadLoot = load
		J.RefreshPage()
		tick(1)
	end)

	t.step("Loot: three menus that count, folding sections, by boss or by slot", function ()
		local function section(name) return t.find(function (f) return rawget(f, "caret") and rawget(f, "section") and f:IsVisible() and f.text.__text == name end) end
		local function entryOf(menu, name)
			menu.__scripts.OnClick(menu)
			for _, e in ipairs(t.menu()) do if plain(e.text):find("^" .. name .. "  %d+$") then return e, tonumber(plain(e.text):match("%d+$")) end end
			error("no choice " .. name)
		end
		local function menuShown(text) return assert(buttonShown(text), "no menu " .. text) end
		J.Show({ boss = 6, tab = "loot" })
		J.RefreshPage()
		tick(1)
		assert(not textShown("Hide") and textShown("^6 items$") and not textShown("^Show all$"), "the count, or the old check box")
		assert(textShown("^Cruel Barb$") and textShown("^Mage Blade$"), "the gear")
		local all, count = entryOf(menuShown("All types"), "All types")
		assert(count > 1 and all.checked, "the Type menu's count")
		local cloaks, one = entryOf(menuShown("All types"), "Cloaks")
		assert(one == 1, "one cloak")
		cloaks.func()
		tick(1)
		assert(textShown("^Cape of the Brotherhood$") and not textShown("^Cruel Barb$") and textShown("1 of 6 items") and buttonShown("Cloaks"), "only the cloak")
		local _, back = entryOf(menuShown("All slots"), "Back")
		assert(back == 1 and not pcall(entryOf, menuShown("All slots"), "Weapons"), "the Slot menu counts what the type leaves")
		local allOf = t.find(function (f) return f.__kind == "Button" and f:IsVisible() and rawget(f, "text") and f.text.__text == "Show all" end)
		allOf.__scripts.OnClick(allOf)
		tick(1)
		assert(textShown("^6 items$") and not next(J.lootFilter), "Show all")
		cloaks.func()
		J.lootFilter.class = "MAGE"
		J.frame:Hide()
		assert(not next(J.lootFilter), "the menus outlive the Journal's closing")
		J.frame:Show()
		J.OpenInstance(6)
		tick(1)
		J.Show({ boss = false, tab = "loot" })
		tick(1)
		assert(textShown("^6 items$"), "not everything after it was opened again")
		local van = assert(section("Edwin VanCleef"), "no section for the boss")
		van.__scripts.OnClick(van)
		tick(1)
		assert(not textShown("^Cruel Barb$"), "the section doesn't fold")
		van = section("Edwin VanCleef")
		van.__scripts.OnClick(van)
		tick(1)
		local slots = t.find(function (f) return rawget(f, "key") == "slot" and f:IsVisible() and rawget(f, "text") and f.text.__text == "By slot" end)
		slots.__scripts.OnClick(slots)
		tick(1)
		assert(section("Weapons") and not section("Edwin VanCleef") and textShown("Edwin VanCleef|r"), "by slot")
		JournalCharDB.lootGroup = nil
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

	t.step("tags, and what comes for a limited time", function ()
		J.OpenInstance(18)
		tick(1)
		local function tag(name) local b = assert(row(name), "no row " .. name) return b.tag:IsShown() and plain(b.tag.text:GetText()) or nil end
		assert(tag("A boss of a quest") == "Quest" and tag("Scorn") == "Progression" and tag("Houndmaster") == nil and tag("Azshir") == nil, "the tags")
		assert((tag("Headless Horseman") or ""):find("^in %d+ days$") and tag("One that is there") == "On now", tostring(tag("Headless Horseman")))
		local function heading(text) return assert(t.find(function (f) return f.__kind == "FontString" and f.__text == text and f:IsVisible() end), "no heading " .. text) end
		heading("Rares") heading("Limited Time")
		assert(hover(row("A boss of a quest")):find("Take the quest at the door", 1, true), t.tip())
		pick("Headless Horseman")
		assert(textShown("It comes in %d+ days%."), "when it comes")
		pick("A boss of a quest")
		assert(textShown("Take the quest at the door%."), "how it comes")
	end)

	t.step("the blue bars and the quest mobs", function ()
		J.OpenInstance(6, {})
		tick(1)
		local function bar(name) return assert(t.find(function (f) return rawget(f, "caret") and rawget(f, "figure") and rawget(f, "key") and f:IsVisible() and f.text.__text == name end), "no bar " .. name) end
		local function click(f) f.__scripts.OnClick(f) tick(1) end
		assert(bar("Quests").figure.__text == "2" and row("Foreman Thistlenettle") and row("Defias Overseer"), "the quest mobs")
		assert(not row("Defias Digger") and not row("Somebody Outside"), "a common mob or a quest giver is in the list")
		assert(row("Foreman Thistlenettle").tag:IsShown() and not row("Defias Overseer").tag:IsShown(), "which is outside")
		local killed, total = J.ctx.killed, J.ctx.total
		click(bar("Bosses"))
		assert(not row("Mr. Smite") and row("Foreman Thistlenettle") and J.ctx.total == total and J.ctx.killed == killed, "closing the bosses")
		J.Show({ boss = 6 })
		tick(1)
		assert(row("Edwin VanCleef") or row("Mr. Smite"), "a pick didn't open its section")
		click(row("Foreman Thistlenettle"))
		assert(J.ctx.target and J.ctx.target.creature == 626 and not J.ctx.boss and J.view.tab == "overview", "the pick")
		assert(textShown("^Outside, The Deadmines$") and textShown("Oh Brother") and not buttonShown("^Loot$"), "what is said about it")
		assert(rawget(model(), "shownEntry") == 626, "its model")
		local opened
		local open = Journal.OpenQuest
		Journal.OpenQuest = function (id) opened = id end
		local link = t.find(function (f) return rawget(f, "go") and rawget(f, "name") and type(f.name) == "table" and f:IsVisible() and f.name.__text == "Quest" end)
		link.__scripts.OnClick(link)
		Journal.OpenQuest = open
		assert(opened == 167, "the quest's link")
		-- the map: outside with it ringed, the giver, and the common one only once it is asked for
		local function pin(name) return t.find(function (f) return f:IsVisible() and rawget(f, "point") and f.point.name == name end) end
		J.Show({ tab = "map" })
		tick(1)
		assert(pin("Foreman Thistlenettle") and pin("Somebody Outside") and not pin("Defias Digger"), "the pins outside")
		assert(hover(pin("Foreman Thistlenettle")):find("Oh Brother", 1, true), t.tip())
		JournalDB.mapHidden = { mob = false, quest = true, target = true }
		J.Show({ tab = "map" })
		tick(1)
		assert(pin("Defias Digger") and not pin("Somebody Outside") and pin("Foreman Thistlenettle"), "the legend's choices")
		JournalDB.mapHidden = nil
		click(row("Defias Overseer"))
		J.Show({ tab = "map" })
		tick(1)
		assert(pin("Defias Overseer") and not pin("Foreman Thistlenettle"), "one inside is on the map inside")
		J.Show({ boss = 6 })
		tick(1)
		assert(not pin("Foreman Thistlenettle"), "a boss after a quest mob outside")
		click(row("Defias Overseer"))
		assert(textShown("^Inside$") and textShown("There 50%% of the time"), "one inside")
		pick("Mr. Smite")
		assert(not J.view.target and not J.ctx.target and noQuests(), "a boss after a quest mob")
	end)

	t.step("no Quests tab without a quest", function ()
		pick("Edwin VanCleef")
		press("Quests")
		assert(J.view.tab == "quests" and textShown("^1 quests, %d done$"), "the quest about the boss")
		pick("Mr. Smite")
		assert(noQuests() and J.view.tab == "overview", "a boss without one keeps the tab")
		local header = t.find(function (f) return f.__kind == "Button" and rawget(f, "crest") and rawget(f, "modeLine") == nil and f:IsVisible() and rawget(f, "kind") end)
		header.__scripts.OnClick(header)
		tick(1)
		assert(tabsThere(), "the whole dungeon has quests")
		local load = J.LoadQuestsAbout
		J.LoadQuestsAbout = function (_, _, _, done) done({}) end
		J.Fire("CACHE_RESET") J.RefreshPage() tick(1)
		assert(noQuests(), "a dungeon without any keeps the tab")
		J.LoadQuestsAbout = load
		J.Fire("CACHE_RESET") J.RefreshPage() tick(1)
	end)

	t.step("a fight with several bosses", function ()
		J.OpenInstance(159)
		J.Show({ variant = 0 })
		tick(1)
		assert(row("Two at Once") and not row("^Miner Johnson$"), "open from the start")
		pick("Two at Once")
		local function member(name) return t.find(function (f) return f.__kind == "Button" and rawget(f, "badge") and f:IsVisible() and f.text.__text == name and not f.boss end) end
		assert(member("Edwin VanCleef") and member("Miner Johnson") and row("Two at Once").fold:IsVisible() and not row("Anub'Rekhan").fold:IsVisible(), "its bosses")
		assert(textShown("^Edwin VanCleef  ") and textShown("^Add: Defias Companion"), "the whole fight in Overview")
		local b = member("Edwin VanCleef")
		b.__scripts.OnClick(b) tick(1)
		assert(J.view.boss == 11 and J.ctx.member == 639 and rawget(model(), "shownEntry") == 639, "one of them")
		assert(textShown("^Edwin VanCleef  ") and not textShown("^Add: Defias Companion"), "it alone in Overview")
		pick("Two at Once")
		assert(not J.ctx.member and member("Miner Johnson") and textShown("^Add: Defias Companion"), "back to the fight")
		pick("Two at Once")
		assert(not member("Miner Johnson"), "a second click doesn't close it")
		local fold = row("Two at Once").fold
		fold.__scripts.OnClick(fold) tick(1)
		assert(member("Miner Johnson"), "the arrow doesn't open it")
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

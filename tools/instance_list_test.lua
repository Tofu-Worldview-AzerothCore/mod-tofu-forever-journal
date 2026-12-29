-- The list of Dungeons & Raids (InstanceList.lua) on the smoke test's stand-in for the game, with a realm's worth of instances: the raid tiers of a character that is progressing, every order of Organize, acronyms, the server's search, the Filter, and Back. Run: lua tools/instance_list_test.lua addon/Journal (Lua 5.3 or later); expected: instance list test OK.
local dir = arg and arg[1] or "addon/Journal"
arg = { dir }
local function read(path) local f = assert(io.open(path)) local s = f:read("*a") f:close() return s end
local source = read("tools/addon_smoke_test.lua")
local function put(old, new)
	local a, b = source:find(old, 1, true)
	assert(a, "addon_smoke_test.lua no longer has: " .. old)
	source = source:sub(1, a - 1) .. new .. source:sub(b + 1)
end
put('\telseif cmd == "D" then', '\telseif cmd == "D" then\n\t\tlist("D", req, "9", INSTANCES)\n\telseif cmd == "D-" then')
put('\telseif cmd == "DNG" then', '\telseif cmd == "DNG" then\n\t\tlist("DNG", req, "9", KILLS)\n\telseif cmd == "DNG-" then')
put('and not textShown("^Naxxramas$"), "a raid', ', "a raid') -- the raid tiers over the tiles name it here
local first = assert(source:find('\nstep("raids tab', 1, true), "addon_smoke_test.lua no longer has its raids step")
source = source:sub(1, first) .. [==[
CHECK({ step = step, tick = tick, find = find, textShown = textShown, buttonShown = buttonShown, railRow = railRow, clickRail = clickRail, menu = function () return lastMenu end, tip = function () return table.concat(tipLines, "\n") end, errors = function () return errors end })
]==]
date = date or os.date

INSTANCES, KILLS = {}, {}
-- id, map, raid, expansion, low, high, best, stage, name, zone, bosses, defeated
for _, r in ipairs({
	{ 4, 389, 0, 0, 13, 19, 16, 0, "Ragefire Chasm", "Orgrimmar", 4, 4 }, { 6, 36, 0, 0, 15, 25, 19, 0, "Deadmines", "Westfall", 7, 2 }, { 18, 189, 0, 0, 27, 45, 38, 0, "Scarlet Monastery", "Tirisfal Glades", 7, 0 }, { 34, 429, 0, 0, 53, 63, 57, 0, "Dire Maul", "Feralas", 16, 0 },
	{ 32, 229, 0, 0, 55, 63, 58, 0, "Lower Blackrock Spire", "Burning Steppes", 7, 0 }, { 44, 229, 1, 0, 60, 60, 0, 0, "Upper Blackrock Spire", "Burning Steppes", 7, 0 },
	{ 48, 409, 1, 0, 60, 60, 0, 0, "Molten Core", "Searing Gorge", 10, 10 }, { 50, 469, 1, 0, 60, 60, 0, 1, "Blackwing Lair", "Burning Steppes", 8, 8 },
	{ 136, 543, 0, 1, 59, 67, 60, 8, "Hellfire Ramparts", "Hellfire Peninsula", 3, 0 }, { 198, 585, 0, 1, 68, 75, 70, 12, "Magisters' Terrace", "Isle of Quel'Danas", 4, 0 },
	{ 195, 534, 1, 1, 70, 70, 0, 10, "Hyjal Summit", "Tanaris", 5, 1 }, { 196, 564, 1, 1, 70, 70, 0, 10, "Black Temple", "Shadowmoon Valley", 9, 0 },
	{ 197, 568, 1, 1, 70, 70, 0, 12, "Zul'Aman", "Ghostlands", 6, 0 }, { 199, 580, 1, 1, 70, 70, 0, 12, "Sunwell Plateau", "Isle of Quel'Danas", 6, 0 },
	{ 202, 574, 0, 2, 68, 80, 70, 13, "Utgarde Keep", "Howling Fjord", 3, 0 }, { 159, 533, 1, 2, 80, 80, 0, 13, "Naxxramas", "Dragonblight", 15, 0 }, { 238, 616, 1, 2, 80, 80, 0, 13, "The Eye of Eternity", "Borean Tundra", 1, 0 }, { 224, 615, 1, 2, 80, 80, 0, 13, "The Obsidian Sanctum", "Dragonblight", 1, 0 },
	{ 243, 603, 1, 2, 80, 80, 0, 14, "Ulduar", "The Storm Peaks", 14, 0 }, { 279, 631, 1, 2, 80, 80, 0, 16, "Icecrown Citadel", "Icecrown", 12, 0 }, { 293, 724, 1, 2, 80, 80, 0, 17, "The Ruby Sanctum", "Dragonblight", 4, 0 },
}) do
	table.insert(INSTANCES, table.concat({ "I", r[1], r[2], r[3], r[4], r[5], r[6], r[7], r[1], r[9], r[10] }, ","))
	table.insert(INSTANCES, table.concat({ "V", r[1], 0, 0, r[4], r[3] == 1 and 25 or 10, r[5], r[8], "Normal" }, ","))
	local done = r[1] == 6 and 9 or 2 ^ r[12] - 1 | 0 -- Mr. Smite is boss 3 of the Deadmines
	table.insert(KILLS, table.concat({ r[1], 2 ^ r[11] - 1 | 0, done, done, 0, 0, r[1] == 6 and "1,1,1,0,0" or "0,0,0,0,0" }, ","))
	if r[3] == 0 then table.insert(KILLS, "S," .. r[1] .. ",0,5") end
end
table.insert(INSTANCES, "V,159,101,0,0,40,60,6,40 Player")

function CHECK(t)
	local J, tick, textShown, clickRail, railRow = Journal, t.tick, t.textShown, t.clickRail, t.railRow
	local function page() return t.find(function (f) return type(rawget(f, "Page")) == "table" and f.Page.key == "dungeons" end).Page end
	local function names() local out = {} for _, e in ipairs(page().entries) do table.insert(out, e.name) end return table.concat(out, "; ") end
	local function eq(got, want) assert(got == want, "got: " .. tostring(got) .. "\nwant: " .. want) end
	local function stage(n) J.state = n J.OpenSection("dungeons", true) page().Draw() tick(0.5) end
	local function organize(name)
		local b = t.buttonShown("Organize")
		b.__scripts.OnClick(b)
		for _, item in ipairs(t.menu()) do if item.text == name then item.func() tick(0.5) return end end
		error("no order " .. name)
	end
	local function type_(text) J.searchBox:SetText(text) J.searchBox.__scripts.OnTextChanged(J.searchBox) tick(1) end

	t.step("the raid tiers", function ()
		stage(10)
		assert(textShown("^Your raid tier, stage 10$") and textShown("^Hyjal Summit and Black Temple$") and textShown("^1 / 14 bosses defeated by this character$"), "the open tier")
		assert(textShown("^Next, stage 12$") and textShown("^Defeat Illidan Stormrage in Black Temple$"), "the next one")
		assert(textShown("^After that, stage 13$") and textShown("^Naxxramas, The Eye of Eternity, and The Obsidian Sanctum$") or textShown("^Naxxramas, The Obsidian Sanctum, and The Eye of Eternity$"), "the one after")
		local cell = textShown("^Next, stage 12$").__parent
		cell.__scripts.OnEnter(cell)
		assert(t.tip():find("Dungeons of this stage: Magisters' Terrace.", 1, true), t.tip())
		cell.__scripts.OnClick(cell)
		tick(0.5)
		eq(names(), "Magisters' Terrace; Zul'Aman; Sunwell Plateau")
		stage(0)
		assert(textShown("^Molten Core$") and textShown("^Defeat Ragnaros in Molten Core$"), "a character at the start")
		stage(17)
		assert(textShown("^Your raid tier, stage 17$") and not textShown("^Next, stage"), "the last tier")
		stage(18)
		assert(not textShown("^Your raid tier"), "the bar shows for one that has finished")
		stage(10)
	end)

	t.step("every order", function ()
		J.SetMasterView("C") tick(0.5)
		organize("By expansion")
		clickRail("e2")
		eq(names(), "Hellfire Ramparts; Hyjal Summit; Black Temple; Magisters' Terrace; Zul'Aman; Sunwell Plateau")
		assert(textShown("^Your tier$") and textShown("Opens at progression stage 12"), "the tags on the tiles")
		clickRail("e2/R")
		eq(names(), "Hyjal Summit; Black Temple; Zul'Aman; Sunwell Plateau")
		clickRail("e1") clickRail("e1/R")
		eq(names(), "Upper Blackrock Spire; Molten Core; Blackwing Lair; Naxxramas")
		organize("By type")
		clickRail("D/e1")
		eq(names(), "Ragefire Chasm; Deadmines; Scarlet Monastery; Dire Maul; Lower Blackrock Spire")
		organize("By zone")
		clickRail("ek/Burning Steppes")
		eq(names(), "Lower Blackrock Spire; Upper Blackrock Spire; Blackwing Lair")
		assert(railRow("kal") and railRow("out") and railRow("nor") and not railRow("elsewhere"), "the continents")
		organize("By level")
		clickRail("l1")
		eq(names(), "Ragefire Chasm; Deadmines")
		organize("By progression stage")
		clickRail("s10")
		eq(names(), "Hyjal Summit; Black Temple")
		organize("By expansion")
	end)

	t.step("how far each is: the border, and gray for what is locked, on the Character view alone", function ()
		local function borders()
			local out = {}
			t.find(function (f)
				if f.__kind == "Button" and rawget(f, "entry") and rawget(f, "border") then f.border.SetBackdropBorderColor = function (_, red, green, blue) f.border.rgb = red .. " " .. green .. " " .. blue end end
			end)
			page().Draw() tick(0.2)
			t.find(function (f) if f.__kind == "Button" and rawget(f, "entry") and rawget(f, "border") and f:IsVisible() then out[f.entry.id] = rawget(f.border, "rgb") end end)
			return out
		end
		local GREEN, YELLOW, WHITE, GRAY = "0.25 1 0.25", "1 0.82 0", "1 1 1", "0.4 0.4 0.4"
		clickRail("e1")
		local b = borders()
		assert(b[40] == GREEN and b[60] == YELLOW and b[180] == WHITE, "cleared, in progress, not started")
		clickRail("e2")
		b = borders()
		assert(b[1951] == YELLOW and b[1991] == GRAY, "locked for the character")
		J.SetMasterView("E") tick(0.5)
		b = borders()
		assert(b[1951] == YELLOW and b[1991] == WHITE and not textShown("Opens at progression stage"), "nothing is locked for the account")
		assert(textShown("^Your raid tier, stage 10$") and textShown("^Your tier$"), "the raid tiers on the account's view")
		J.SetMasterView("C") tick(0.5)
	end)

	t.step("search", function ()
		type_("ubrs") eq(names(), "Upper Blackrock Spire")
		type_("dm") eq(names(), "Deadmines; Dire Maul")
		type_("vc") eq(names(), "Deadmines")
		type_("naxx") eq(names(), "Naxxramas; Naxxramas")
		type_("black") eq(names(), "Lower Blackrock Spire; Upper Blackrock Spire; Blackwing Lair; Black Temple")
		assert(textShown("^Bosses$") and textShown("^Loot$") and textShown("^Cruel Barb$"), "what the server found")
		type_("qqq")
		type_("") assert(not textShown("^Loot$"), "the server's finds stay")
	end)

	t.step("the Filter, and Back", function ()
		clickRail("e1")
		J.SetFilterShown("dungeons", "cleared", false) tick(0.2)
		eq(names(), "Deadmines; Scarlet Monastery; Dire Maul; Lower Blackrock Spire; Upper Blackrock Spire; Naxxramas")
		J.SetFilterShown("dungeons", "untouched", false) tick(0.2)
		eq(names(), "Deadmines")
		J.ResetFilters("dungeons") tick(0.2)
		clickRail("e1/D")
		local tile = t.find(function (f) return f.__kind == "Button" and rawget(f, "entry") and f.entry.name == "Deadmines" and f:IsVisible() end)
		tile.__scripts.OnEnter(tile)
		for _, want in ipairs({ "Dungeon, 1-10M (5M stock)", "Bosses and rares defeated | |cffffffff3/8|r", "Mr. Smite | |T", "Edwin VanCleef |  ", "Miner Johnson (rare) | |T" }) do assert(t.tip():find(want, 1, true), want .. " in\n" .. t.tip()) end
		for _, gone in ipairs({ "Also called", "Normal", "Entrance", "best" }) do assert(not t.tip():find(gone, 1, true), gone) end
		tile.__scripts.OnClick(tile) tick(1)
		assert(J.view.page == "instance" and J.view.instance == 6 and J.view.tier == 0, "the tile's page")
		Journal.Back() tick(1)
		assert(J.view.page == "home", "Back from an instance")
		eq(names(), "Ragefire Chasm; Deadmines; Scarlet Monastery; Dire Maul; Lower Blackrock Spire")
	end)
	print(t.errors() == 0 and "instance list test OK" or t.errors() .. " error(s)")
end
assert(load(source, "=smoke"))(dir)

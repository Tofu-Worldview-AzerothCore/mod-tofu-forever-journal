-- Reputations (TofuReputations.lua) on the smoke test's stand-in for the game: the categories, the rows and their tags, the count and rivals, the search by an item, the card with its sections that fold, vendors and the map, rewards by standing, how to raise it, the views, the Filter, and no answer. Run: lua tools/reputations_test.lua addon/Journal (Lua 5.3 or later); expected: reputations test OK.
local dir = arg and arg[1] or "addon/Journal"
arg = { dir }
local function read(path) local f = assert(io.open(path)) local s = f:read("*a") f:close() return s end
local source = read("tools/addon_smoke_test.lua")
local function put(old, new)
	local a, b = source:find(old, 1, true)
	assert(a, "addon_smoke_test.lua no longer has: " .. old)
	source = source:sub(1, a - 1) .. new .. source:sub(b + 1)
end
put('\telseif cmd == "GEAR" then', '\telseif cmd == "REP" or cmd == "REPI" or cmd == "REPF" or cmd == "VND" or cmd == "VNDM" then\n\t\tREPUTATIONS(cmd, req, args, list)\n\telseif cmd == "GEAR" then')
local first = assert(source:find('\nstep("raids tab', 1, true), "addon_smoke_test.lua no longer has its raids step")
source = source:sub(1, first) .. [==[
CHECK({ step = step, tick = tick, find = find, findAll = findAll, textShown = textShown, buttonShown = buttonShown, fire = fire, errors = function () return errors end })
]==]
date = date or os.date
for i, name in ipairs({ "Hated", "Hostile", "Unfriendly", "Neutral", "Friendly", "Honored", "Revered", "Exalted" }) do _G["FACTION_STANDING_LABEL" .. i] = name end

-- As src/JournalTofuReputations.cpp and src/JournalTofuVendorGoods.cpp send them. The viewer is Horde.
local STANDINGS = {
	"E,942,8", "E,1156,16", "E,932,8", "E,934,8",
	"C,0,1,H,1,2,1,Grom", "C,1,2,A,8,1,0,Jaina", "C,2,3,H,5,5,0,Bone",
	"S,0,76*12200/68*3100/942*4500/932*-500/934*42000/729*900", "S,1,72*42999/942*42500/932*42000", "S,2,76*42100/1098*3200",
}
local CARDS = {
	["76"] = { "3:10", {
		"V,3362,0,2,1637,690,125,0,Orgrimmar,Ogunaro Wolfrunner,Kennel Master", "V,33553,15,2,210,759,238,0,Icecrown,Freka Bloodaxe,Orgrimmar Quartermaster",
		"N,120,40,30000,18500", "Q,7833,75,R,0,0,255,2,A Donation of Mageweave", "I,45714,250,Orgrimmar Commendation Badge", "S,68,25,7", "S,81,25,7",
	} },
	["942"] = { "2:5", {
		"V,17904,8,0,3521,790,638,0,Zangarmarsh,Fedryen Swiftspear,Cenarion Expedition Quartermaster", "V,20916,8,0,3483,-1,-1,0,Hellfire Peninsula,Mortog Steamhead,-", "V,5191,0,1,1657,500,500,1,Darnassus,Shalumon,Tabard Vendor",
		"K,1,250,7,12,8,Heroic,The Steamvault", "K,5,75,3,8,8,-,The Slave Pens", "Q,9802,250,R,8,0,4,0,Plants of Zangarmarsh", "R,28000,9999,7,3,8,0,1,Reed Staff,Preparing for War",
	} },
	["21"] = { "1:0", { "H,2496,0,0,33,272,770,0,Stranglethorn Vale,Baron Revilgaz,-" } },
}
local GOODS = {
	["76"] = { "V,0,3362,0,2,Orgrimmar,Ogunaro Wolfrunner,Kennel Master", "V,1,33553,15,2,Icecrown,Freka Bloodaxe,Orgrimmar Quartermaster",
		"G,1132,76,3,15,5,0,40,20,0,0,2,0,-,0,0,10000,76,7,0,2,Horn of the Timber Wolf", "G,45581,76,1,4,0,19,1,0,0,0,2,15,44990*50,0,0,0,76,0,1,0,Orgrimmar Tabard" },
	["942"] = { "V,0,17904,8,0,Zangarmarsh,Fedryen Swiftspear,Cenarion Expedition Quartermaster", "V,1,5191,0,1,Darnassus,Shalumon,Tabard Vendor",
		"G,33999,942,4,15,5,0,70,70,0,0,0,8,-,0,0,20000000,942,7,0,0,Cenarion War Hippogryph", "G,25526,942,2,9,4,0,60,0,0,0,0,8,-,0,0,50000,942,5,0,0,Plans: Greater Rune of Warding", "G,31804,942,1,4,0,19,20,0,0,0,0,0,-,0,0,10000,942,7,0/1,0,Cenarion Expedition Tabard" },
	["21"] = {},
}
local asked = {}
function REPUTATIONS(cmd, req, args, list)
	asked[cmd] = table.concat(args, ":", 3)
	if REFUSE then return end
	if cmd == "REP" then list(cmd, req, #STANDINGS, STANDINGS)
	elseif cmd == "REPF" then list(cmd, req, "1", args[3]:lower() == "hippogryph" and { "942" } or {})
	elseif cmd == "REPI" then local c = CARDS[args[3]] or { "0:0", {} } list(cmd, req, c[1], c[2])
	elseif cmd == "VNDM" then list(cmd, req, "ok:Zangarmarsh", {})
	else list(cmd, req, "1", GOODS[args[4]] or {}) end
end

function CHECK(t)
	UnitRace = function () return "Orc", "Orc" end
	UnitFactionGroup = function () return "Horde", "Horde" end
	local J, tick, find, textShown = Journal, t.tick, t.find, t.textShown
	local function page() return find(function (f) return type(rawget(f, "Page")) == "table" and f.Page.key == "reputations" end).Page end
	local function pick(id) page().OpenRow(id) tick(1) end
	local function names() local out = {} for _, e in ipairs(page().entries) do table.insert(out, e.name) end return table.concat(out, "; ") end
	local function open(id) for _, e in ipairs(page().entries) do if e.id == id then page().Select(e) tick(1) return e end end error("no faction " .. id .. " in " .. names()) end
	local function eq(got, want) assert(got == want, "got: " .. tostring(got) .. "\nwant: " .. tostring(want)) end
	local function rowOf(id) return find(function (f) return rawget(f, "entry") and f.entry.id == id and rawget(f, "figure") and f:IsVisible() end) end
	local function line(text) return find(function (f) return rawget(f, "line") and f:IsVisible() and tostring(f.text:GetText()):find(text, 1, true) end) end
	local function fold(key) local b = find(function (f) return rawget(f, "fold") == key and f:IsVisible() end) b.__scripts.OnClick(b) tick(1) end

	t.step("the categories", function ()
		J.state = 18
		J.SetMasterView("E")
		J.OpenSection("reputations", true)
		tick(1)
		pick("all")
		eq(#page().entries, 74)
		pick("cities/G")
		eq(names(), "Booty Bay; Everlook; Gadgetzan; Ratchet")
		pick("raids")
		eq(#page().entries, 7)
		assert(rowOf(1156).tags.used == 1 and rowOf(1156).tags.items[1].text:GetText() == "Raid", "no tag")
		pick("pvp")
		eq(#page().entries, 6)
		page().OpenAt("expansion", "e2/world")
		tick(1)
		eq(#page().entries, 16)
		page().OpenAt("kind", "cities/H")
		tick(1)
	end)
	t.step("a row: this character's standing, the best one's, and a side this character is not on", function ()
		local b = rowOf(76)
		assert(b.figure:GetText():find("Honored"), b.figure:GetText())
		assert(b.desc:GetText():find("Bone") and b.desc:GetText():find("Exalted"), b.desc:GetText())
		pick("cities/A")
		assert(rowOf(72).figure:GetText():find("Exalted") and rowOf(72).desc:GetText():find("Jaina"), "the other side's row")
		J.SetMasterView("C")
		tick(1)
		assert(not names():find("Stormwind"), "the other side on the character's view")
		pick("cities/H")
		assert(rowOf(76).desc:GetText() == "3,200 / 12,000", rowOf(76).desc:GetText())
	end)
	t.step("the count, and rivals as one on the character's view", function ()
		local got = {}
		local real = J.ReportProgress
		J.ReportProgress = function (key, view, done, total) if key == "reputations" then got[view] = done .. "/" .. total end return real(key, view, done, total) end
		for _, v in ipairs({ "E", "A", "H", "C" }) do J.SetMasterView(v) tick(1) end
		J.ReportProgress = real
		eq(got.E, "5/70") -- Stormwind, Orgrimmar, Expedition, Aldor, Scryers
		eq(got.A, "3/54")
		eq(got.H, "2/54")
		eq(got.C, "1/52")
		J.SetMasterView("E")
		tick(1)
	end)
	t.step("a city's card", function ()
		pick("cities/H")
		open(76)
		eq(asked.REPI, "76:0")
		eq(asked.VND, "F:76")
		assert(textShown("10%% less"), "no discount")
		assert(textShown("Ogunaro Wolfrunner") and textShown("Freka Bloodaxe") and t.buttonShown("Champion's Seals"), "the vendors")
		assert(textShown("8,800 more to") and textShown("29,800 more to"), "how much more")
		assert(line("Bone") and line("Grom"), "the characters")
		assert(line("Horn of the Timber Wolf") and line("Without a standing"), "the rewards")
		assert(textShown("your race needs none"), "a city's own race")
		assert(textShown("25%% of what is gained with Undercity, Thunder Bluff counts here too."), "what the others give")
		assert(line("Quests done once: 40 / 120") and line("Orgrimmar Commendation Badge"), "how to raise it")
	end)
	t.step("the map: a button for each zone, numbered pins", function ()
		local map = find(function (f) return rawget(f, "people") and f:IsVisible() end)
		eq(map.zone, 1637)
		eq(map.pins.used, 1)
		eq(tostring(map.pins.items[1].text:GetText()), "1")
		local b = find(function (f) return f.__kind == "Button" and tostring(f.__text):find("Icecrown") and f:IsVisible() end)
		b.__scripts.OnClick(b)
		tick(1)
		eq(map.zone, 210)
		eq(tostring(map.pins.items[1].text:GetText()), "2")
		local go = find(function (f) return f.__kind == "Button" and f.__text == "Map" and f:IsVisible() end)
		go.__scripts.OnClick(go)
		tick(1)
		eq(asked.VNDM, "F:76:3362")
	end)
	t.step("sections fold, and stay folded", function ()
		fold("rewards")
		assert(not line("Horn of the Timber Wolf"), "still open")
		page().OpenRow("cities/H")
		open(76)
		assert(not line("Horn of the Timber Wolf"), "open again")
		fold("rewards")
		assert(line("Horn of the Timber Wolf"), "not open")
	end)
	t.step("kills, quests, and rewards of a neutral faction", function ()
		pick("world/e2")
		open(942)
		assert(line("The Steamvault, Heroic").figure:GetText():find("to Exalted"), "a kill to Exalted")
		assert(line("The Slave Pens").figure:GetText():find("until the end of Neutral"), "a kill that stops")
		eq(line("The Slave Pens").line.dim, true)
		assert(line("Reed Staff").figure:GetText() == "quest", "a quest's reward")
		assert(line("Cenarion Expedition Tabard") and textShown("traders who deal for many factions"), "the tabard vendors")
		eq(#page().extra.own, 2)
	end)
	t.step("a faction without a vendor", function ()
		pick("cities/G")
		open(21)
		eq(asked.REPI, "21:2496")
		assert(textShown("Baron Revilgaz") and textShown("It has no vendor. This is where it is at home:") and textShown("buys nothing"), "its home")
	end)
	t.step("the search finds a faction by an item, and by its name", function ()
		page().search:Fill("hippogryph")
		page().search.onText("hippogryph")
		tick(1)
		eq(names(), "Cenarion Expedition")
		page().search:Fill("darn")
		page().search.onText("darn")
		tick(1)
		eq(names(), "Darnassus")
		page().search.onText("")
		page().search:Clear()
	end)
	t.step("the Filter, and stages", function ()
		pick("cities/H")
		J.SetFilterShown("reputations", "exalted", false)
		tick(1)
		assert(not names():find("Orgrimmar"), names())
		J.ResetFilters("reputations")
		local has = J.Has
		J.Has = function (flag) return flag == J.HELLO_PROGRESSION or has(flag) end
		J.state = 0
		pick("raids")
		assert(rowOf(1156).lock:IsShown(), "no padlock")
		J.Has, J.state = has, 18
	end)
	t.step("a link from another page opens a faction, past the search and the Filter", function ()
		J.OpenSection("emblems", true)
		tick(1)
		J.SetFilterShown("reputations", "exalted", false)
		assert(J.IsReputation(76) and not J.IsReputation(99999) and Journal.OpenReputation(99999) == false, "which factions the page has")
		assert(Journal.OpenReputation(1156), "it didn't open")
		tick(1)
		eq(J.view.section, "reputations")
		eq(page().picked and page().picked.id, 1156)
		J.ResetFilters("reputations")
	end)
	t.step("Champion's Seals opens Badges and Emblems", function ()
		J.OpenBadge(44990)
		tick(1)
		eq(J.view.section, "emblems")
	end)
	print(t.errors() == 0 and "reputations test OK" or "reputations test FAILED")
end
assert(load(source, "addon_smoke_test.lua"))()

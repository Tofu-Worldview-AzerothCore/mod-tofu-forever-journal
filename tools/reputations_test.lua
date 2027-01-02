-- Reputations (TofuReputations.lua) on the smoke test's stand-in for the game: the categories, the rows and their tags, the count and rivals, the search by an item, the card with its sections that start closed, the map with the people, with a creature, and large, rewards by standing, kills and quests with where they stop, their creatures, and what a quest asks for, a city's leader on Cities, the faction on the game's own bar, the views, the Filter, and no answer. Run: lua tools/reputations_test.lua addon/Journal (Lua 5.3 or later); expected: reputations test OK.
local dir = arg and arg[1] or "addon/Journal"
arg = { dir }
local function read(path) local f = assert(io.open(path)) local s = f:read("*a") f:close() return s end
local source = read("tools/addon_smoke_test.lua")
local function put(old, new)
	local a, b = source:find(old, 1, true)
	assert(a, "addon_smoke_test.lua no longer has: " .. old)
	source = source:sub(1, a - 1) .. new .. source:sub(b + 1)
end
put('\telseif cmd == "NEAR" then', '\telseif cmd == "NEARP" or cmd == "NEAR" and args[4] == "3637" then\n\t\tREPUTATIONS(cmd, req, args, list)\n\telseif cmd == "NEAR" then')
put('\telseif cmd == "GEAR" then', '\telseif cmd == "REP" or cmd == "REPI" or cmd == "REPS" or cmd == "REPF" or cmd == "VND" or cmd == "VNDM" then\n\t\tREPUTATIONS(cmd, req, args, list)\n\telseif cmd == "GEAR" then')
local first = assert(source:find('\nstep("raids tab', 1, true), "addon_smoke_test.lua no longer has its raids step")
source = source:sub(1, first) .. [==[
CHECK({ step = step, tick = tick, find = find, findAll = findAll, textShown = textShown, buttonShown = buttonShown, fire = fire, errors = function () return errors end })
]==]
date = date or os.date
for i, name in ipairs({ "Hated", "Hostile", "Unfriendly", "Neutral", "Friendly", "Honored", "Revered", "Exalted" }) do _G["FACTION_STANDING_LABEL" .. i] = name end

-- The game's own list: a closed heading, a faction under it, and a heading with a standing of its own. Like the client's, it has no Undercity: not met.
local GAME = { { "Classic", header = true, closed = true, under = { { "Orgrimmar" }, { "Horde Forces", header = true, under = { { "Warsong Outriders" } } } } }, { "Outland", header = true, under = { { "Cenarion Expedition" } } } }
local watched, drawn = nil, 0
local function visible()
	local out = {}
	local function add(l) for _, g in ipairs(l) do table.insert(out, g) if g.under and not g.closed then add(g.under) end end end
	add(GAME)
	return out
end
function GetNumFactions() return #visible() end
function GetFactionInfo(i) local g = visible()[i] return g[1], "", 5, 0, 1, 0, nil, nil, g.header, g.closed, not g.header, g[1] == watched, nil end
function GetFactionInfoByID() return nil end
function ExpandFactionHeader(i) visible()[i].closed = nil end
function CollapseFactionHeader(i) visible()[i].closed = true end
function SetWatchedFactionIndex(i) watched = i > 0 and visible()[i][1] or nil end
function GetWatchedFactionInfo() return watched end
function ReputationWatchBar_Update() drawn = drawn + 1 end

-- As src/JournalTofuReputations.cpp and src/JournalTofuVendorGoods.cpp send them. The viewer is Horde.
local STANDINGS = {
	"E,942,8", "E,1156,16", "E,932,8", "E,934,8",
	"C,0,1,H,1,2,1,Grom", "C,1,2,A,8,1,0,Jaina", "C,2,3,H,5,5,0,Bone",
	"S,0,76*12200/68*3100/942*4500/932*-500/934*42000/729*900", "S,1,72*42999/942*42500/932*42000", "S,2,76*42100/1098*3200",
}
local CARDS = {
	["76"] = { "3:10", {
		"V,3362,0,2,1637,690,125,0,Orgrimmar,Ogunaro Wolfrunner,Kennel Master", "V,33553,15,2,210,759,238,0,Icecrown,Freka Bloodaxe,Orgrimmar Quartermaster",
		"N,120,40,30000,18500", "Q,7833,75,R,0,0,-,2,A Donation of Mageweave", "I,45714,250,Orgrimmar Commendation Badge", "S,68,25,7", "S,81,25,7",
	} },
	["942"] = { "2:5", {
		"V,17904,8,0,3521,790,638,0,Zangarmarsh,Fedryen Swiftspear,Cenarion Expedition Quartermaster", "V,20916,8,0,3483,-1,-1,0,Hellfire Peninsula,Mortog Steamhead,-", "V,5191,0,1,1657,500,500,1,Darnassus,Shalumon,Tabard Vendor",
		"K,0,8,0,41,Heroic,The Steamvault", "M,0,17798,250,7,41,3,2,0,Warlord Kalithresh", "M,0,17803,15,7,41,0,0,0,Coilfang Oracle", "K,1,8,3521,0,-,Zangarmarsh", "M,1,18088,15,4,0,0,0,0,Bloodscale Enchantress", "M,1,18089,15,4,0,0,0,0,Bloodscale Slavedriver", "M,1,18087,15,4,0,0,0,0,Bloodscale Enchantress", "M,1,18340,5,3,0,0,0,0,Steam Pump Overseer",
		"Q,167,250,R,8,0,9000,0,Plants of Zangarmarsh", "Q,9784,75,R,8,5,-,0,Identify Plant Parts", "Q,9999,75,R,8,0,3500,0,Early Work", "R,28000,9999,7,3,8,0,1,Reed Staff,Preparing for War,0,0,0",
	} },
	["1073"] = { "2:0", { "V,31916,13,0,495,250,600,0,Howling Fjord,Tanaika,Kalu'ak Quartermaster", "V,32763,13,0,65,480,750,0,Dragonblight,Sairuk,Kalu'ak Quartermaster" } },
	["21"] = { "1:0", { "H,2496,0,0,33,272,770,0,Stranglethorn Vale,Baron Revilgaz,-" } },
}
local GOODS = {
	["76"] = { "V,0,3362,0,2,Orgrimmar,Ogunaro Wolfrunner,Kennel Master", "V,1,33553,15,2,Icecrown,Freka Bloodaxe,Orgrimmar Quartermaster,0,-",
		"G,12330,76,4,15,5,0,60,60,0,0,2,0,-,0,0,10000000,76,7,0,2,Horn of the Red Wolf,2,0,0",
		"G,1132,76,3,15,5,0,40,20,0,0,2,0,-,0,0,10000,76,7,0,2,Horn of the Timber Wolf", "G,45581,76,1,4,0,19,1,0,0,0,2,15,44990*50,0,0,0,76,0,1,0,Orgrimmar Tabard" },
	["942"] = { "V,0,17904,8,0,Zangarmarsh,Fedryen Swiftspear,Cenarion Expedition Quartermaster,0,-", "V,1,5191,0,1,Darnassus,Shalumon,Tabard Vendor,0,-", "V,2,23484,8,0,Shattrath City,Haldor the Compulsive,Aldor Apothecary,0,932*7/935*7/942*7",
		"G,32898,942,1,0,2,0,70,65,0,0,0,8,24245*2,0,0,0,942,7,2,0,Shattrath Flask of Fortification,0,0,0", "G,25527,942,2,9,4,0,60,0,0,0,0,8,-,0,0,50000,942,7,0,0,Plans: Test Rune,0,333,42613",
		"G,33999,942,4,15,5,0,70,70,0,0,0,8,-,0,0,20000000,942,7,0,0,Cenarion War Hippogryph", "G,25526,942,2,9,4,0,60,0,0,0,0,8,-,0,0,50000,942,5,0,0,Plans: Greater Rune of Warding", "G,31804,942,1,4,0,19,20,0,0,0,0,0,-,0,0,10000,942,7,0/1,0,Cenarion Expedition Tabard" },
	-- Two items alike in everything, the pair the other way around, and two that differ in the side alone.
	["1073"] = { "V,0,31916,13,0,Howling Fjord,Tanaika,Kalu'ak Quartermaster,0,-", "V,1,32763,13,0,Dragonblight,Sairuk,Kalu'ak Quartermaster,0,-",
		"G,50369,1073,7,12,0,0,80,80,0,0,0,13,-,0,0,1500000,1073,6,0/1,0,Arcanum of Tests,0,0,0", "G,44150,1073,7,12,0,0,80,80,0,0,0,13,-,0,0,1500000,1073,6,0/1,0,Arcanum of Tests,0,0,0",
		"G,43958,1073,4,15,5,0,40,40,0,1101,1,13,-,0,0,10000000,1073,6,0/1,0,Mammoth of Tests,0,0,0", "G,44080,1073,4,15,5,0,40,40,0,690,2,13,-,0,0,10000000,1073,6,0/1,0,Mammoth of Tests,0,0,0" },
	["21"] = {},
}
local asked = {}
function REPUTATIONS(cmd, req, args, list)
	asked[cmd] = table.concat(args, ":", 3)
	if REFUSE then return end
	if cmd == "REP" then list(cmd, req, #STANDINGS, STANDINGS)
	elseif cmd == "REPF" then list(cmd, req, "1", args[3]:lower() == "hippogryph" and { "942" } or {})
	elseif cmd == "REPI" then local c = CARDS[args[3]] or { "0:0", {} } list(cmd, req, c[1], c[2])
	elseif cmd == "REPS" then local rows = args[4] == "18089" and {} or { "250,300", "255,305", "700,600" } list(cmd, req, #rows, rows)
	elseif cmd == "NEAR" then list(cmd, req, "1", { "D,0,450,10000,0,0,0,1,0,Defias Pillager,Westfall,255,-,450,1000000,0,0,-", "Z,0,40,0,12,300,1" })
	elseif cmd == "NEARP" then list(cmd, req, "1", { "400,400" })
	elseif cmd == "VNDM" then list(cmd, req, "ok:Zangarmarsh", {})
	else list(cmd, req, "1", GOODS[args[4]] or {}) end
end

function CHECK(t)
	UnitRace = function () return "Orc", "Orc" end
	UnitFactionGroup = function () return "Horde", "Horde" end
	local J, tick, find, textShown = Journal, t.tick, t.find, t.textShown
	HAS = J.Has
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
		assert(page().org.Row() ~= "all", "the row All")
		pick("cities/A")
		eq(#page().entries, 5)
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
	local function click(b) assert(b, "nothing to click") b.__scripts.OnClick(b) tick(1) end
	local function map() return page().detail.map end
	local function head() local out = {} for i = 1, page().detail.texts.used do table.insert(out, tostring(page().detail.texts.items[i]:GetText())) end return table.concat(out, "\n") end
	t.step("a city's card: the standing and the map on top, the sections closed", function ()
		pick("cities/H")
		open(76)
		eq(asked.REPI, "76:0")
		eq(asked.VND, "F:76")
		assert(head():find("8,800 to") and head():find("29,800 to"), head())
		assert(not line("Ogunaro Wolfrunner") and not line("Bone") and not line("Horn of the Timber Wolf") and not line("Quests done once"), "a section is open")
		for _, key in ipairs({ "quests", "items", "spill", "vendors", "rewards" }) do fold(key) end
		assert(textShown("10%% less") and line("Ogunaro Wolfrunner") and line("Freka Bloodaxe") and line("Champion's Seals"), "the vendors")
		assert(not line("Bone") and not textShown("OTHER CHARACTERS") and textShown("^Quests$") and textShown("^Spillover$") and not textShown("^Kills$"), "the sections")
		assert(line("Without a standing") and not line("Horn of the Timber Wolf"), "the standings under Rewards")
		assert(line("Exalted").figure:GetText():find("2 items") and not line("Exalted").figure:GetText():find("reached"), line("Exalted").figure:GetText())
		click(line("Exalted"))
		assert(line("Horn of the Timber Wolf"), "a standing's rewards")
		J.Has = function (flag) return flag == J.HELLO_PROGRESSION or HAS(flag) end
		page().DrawDetail()
		assert(line("Horn of the Red Wolf").desc:GetText():find("Gone since stage 2") and line("Horn of the Red Wolf").line.dim and not line("Horn of the Timber Wolf").line.dim, "what an earlier stage sold")
		J.Has = HAS
		page().DrawDetail()
		assert(textShown("25%% of what is gained with Undercity, Thunder Bluff counts here too."), "what the others give")
		assert(line("Quests done once: 40 / 120") and line("Orgrimmar Commendation Badge") and textShown("^Quests count through Exalted%."), "what raises it")
	end)
	t.step("twins are one row, and a row names its vendors", function ()
		pick("world/e3")
		open(1073)
		if not line("Revered") then fold("rewards") end
		assert(line("Revered").figure:GetText():find("3 items"), line("Revered").figure:GetText())
		if not line("Arcanum of Tests") then click(line("Revered")) end
		local b = line("Arcanum of Tests")
		assert(b.desc:GetText() == "Sairuk, Tanaika", tostring(b.desc:GetText()))
		local got
		J.LoadGoods("F", { 1073 }, function (goods) got = goods end)
		tick(1)
		assert(#got == 3 and got[1].item == 44150, "the one with the lower number")
		pick("cities/H")
		open(76)
	end)
	t.step("the map: numbered people, a click on a vendor, and large with a button for each zone", function ()
		local m = map()
		eq(m.spec.zone, 1637)
		eq(m.people.used, 1)
		eq(tostring(m.people.items[1].text:GetText()), "1")
		assert(head():find("and 1 more zone"), head())
		click(m.size)
		assert(not m.spec.small and m.zones.used == 2, "not large")
		click(m.zones.items[2])
		eq(m.spec.zone, 210)
		eq(tostring(m.people.items[1].text:GetText()), "2")
		click(m.size)
		assert(m.spec.small, "still large")
		local real, spot = J.OpenExploreSpot, nil
		J.OpenExploreSpot = function (zone, what) spot = zone .. " " .. what.name end
		click(line("Ogunaro Wolfrunner"))
		J.OpenExploreSpot = real
		eq(spot, "1637 Ogunaro Wolfrunner")
	end)
	t.step("sections fold, and stay folded", function ()
		fold("rewards")
		assert(not line("Exalted"), "still open")
		page().OpenRow("cities/H")
		open(76)
		assert(not line("Exalted"), "open again")
		fold("rewards")
		assert(line("Exalted"), "not open")
	end)
	t.step("kills by place and creature, and where they stop", function ()
		pick("world/e2")
		open(942)
		fold("kills")
		assert(textShown("unless the line says where it stops"), "no word on stops")
		local steam, marsh = line("The Steamvault, Heroic"), line("Zangarmarsh  ")
		assert(not steam.figure:GetText():find("until") and steam.figure:GetText():find("%+15.* to .*%+250"), steam.figure:GetText())
		assert(marsh.figure:GetText():find("some stop earlier"), marsh.figure:GetText())
		assert(not line("Warlord Kalithresh"), "a place is open")
		click(marsh)
		click(line("The Steamvault, Heroic"))
		assert(line("Bloodscale Enchantress").figure:GetText():find("until Honored") and not line("Bloodscale Enchantress").line.dim, line("Bloodscale Enchantress").figure:GetText())
		assert(line("Steam Pump Overseer").figure:GetText():find("until Friendly") and line("Steam Pump Overseer").figure:GetText():find("over"), "a kill that stopped")
		eq(line("Steam Pump Overseer").line.dim, true)
		assert(not line("Warlord Kalithresh").figure:GetText():find("until"), "a kill that never stops")
		for i = 1, page().detail.rows.used do local o = page().detail.rows.items[i].line if o.tip then o.tip(GameTooltip) end end
	end)
	t.step("a creature on the map, off it, one without a place, and one in a dungeon", function ()
		local m = map()
		click(line("Bloodscale Enchantress"))
		eq(asked.REPS, "3521:18088.18087")
		eq(#m.spec.areas, 3)
		eq(#m.spec.pins, 0)
		eq(m.people.used, 0)
		assert(m.marks.used > 0 and line("Bloodscale Enchantress").line.lit and head():find("Bloodscale Enchantress"), "not on the map")
		click(line("Bloodscale Slavedriver"))
		assert(#m.spec.areas == 0 and m.people.used > 0, "the people are not back")
		click(line("Bloodscale Enchantress"))
		click(line("Bloodscale Enchantress"))
		assert(#m.spec.areas == 0 and not line("Bloodscale Enchantress").line.lit, "still on the map")
		local real, load, went = J.OpenInstance, J.LoadInstances, nil
		J.LoadInstances = function (done) done({ [41] = { id = 41, map = 545, name = "The Steamvault" } }, {}) end
		J.OpenInstance = function (id, extra) went = id .. " " .. tostring(extra.tab) .. " " .. tostring(extra.boss) end
		click(line("Warlord Kalithresh"))
		eq(went, "41 map 2")
		click(line("Coilfang Oracle"))
		eq(went, "41 map false")
		J.OpenInstance, J.LoadInstances = real, load
	end)
	t.step("a repeatable quest: where it stops, what it asks for, and what gives that", function ()
		assert(line("Plants of Zangarmarsh").figure:GetText():find("until Honored"), line("Plants of Zangarmarsh").figure:GetText())
		assert(line("Identify Plant Parts").figure:GetText():find("from Honored") and line("Identify Plant Parts").line.dim, "a quest still to come")
		assert(line("Early Work").figure:GetText():find("until 500 into Friendly") and line("Early Work").figure:GetText():find("over"), line("Early Work").figure:GetText())
		click(line("Plants of Zangarmarsh").arrow)
		click(line("Edwin VanCleef"))
		local m = map()
		eq(m.spec.zone, 40)
		eq(#m.spec.areas, 2)
		click(line("Head of VanCleef"))
		eq(#J.QuestMapZones(m.spec), 2)
		click(line("Head of VanCleef").arrow)
		assert(line("Drops") and line("Defias Pillager"), "what gives it")
		click(line("Defias Pillager"))
		eq(asked.NEARP, "I:3637:40:0")
		eq(#m.spec.areas, 1)
		assert(m.shapes.spots[1].click == false, "a skull")
		for i = 1, page().detail.rows.used do local o = page().detail.rows.items[i].line if o.tip then o.tip(GameTooltip) end end
		local real, went = Journal.OpenQuest, nil
		Journal.OpenQuest = function (id) went = id end
		click(line("Plants of Zangarmarsh"))
		Journal.OpenQuest = real
		eq(went, 167)
	end)
	t.step("the rewards of a neutral faction", function ()
		click(line("Exalted"))
		assert(line("Reed Staff").figure:GetText() == "quest", "a quest's reward")
		assert(line("Cenarion Expedition Tabard") and not line("Plans: Greater Rune of Warding"), "a standing that is closed")
		eq(#page().extra.own, 2)
	end)
	t.step("a vendor that wants several standings at once, a recipe, and a mount the account has", function ()
		assert(line("Shattrath Flask of Fortification").desc:GetText():find("also Exalted with The Aldor and The Sha'tar", 1, true), line("Shattrath Flask of Fortification").desc:GetText())
		local real, went = Journal.OpenRecipe, nil
		Journal.OpenRecipe = function (skill, spell) went = skill .. ":" .. spell end
		click(line("Plans: Test Rune"))
		Journal.OpenRecipe = real
		eq(went, "333:42613")
		-- the item the catalog names, and another that teaches the same
		local link, show, has = nil, Journal.ShowCollection, J.OwnedIn
		Journal.ShowCollection = function (kind, id) went = kind .. " " .. id end
		J.Has = function (flag) return flag == J.HELLO_COLLECTIONS or HAS(flag) end
		J.Fire("CACHE_RESET")
		J.Cache().collections = nil
		local request = J.Request
		J.Request = function (cmd, a, done)
			if cmd ~= "C" then return request(cmd, a, done) end
			J.After(0.2, function () done({ meta = {}, rows = a[1] == "M" and { { "N", "item-33999", 43927 }, { 43927, 1, 5, 4, 3, 0, 1, 8, "-", "1-1", 0 } } or {} }) end)
		end
		J.OpenItemClick(33999, "Cenarion War Hippogryph", 4)
		eq(went, "333:42613")
		tick(1)
		eq(went, "mounts 43927")
		eq(J.CollectionLink(33999).id, J.CollectionLink(5).id)
		J.OwnedIn = function (kind, e, view) return kind == "mounts" and e.id == 43927 and view == "E" end
		page().DrawDetail()
		assert(line("Cenarion War Hippogryph").text:GetText():find("ReadyCheck%-Ready") and not line("Shattrath Flask of Fortification").text:GetText():find("ReadyCheck"), "the check")
		local b = line("Cenarion War Hippogryph")
		b.__scripts.OnEnter(b)
		J.Request, J.OwnedIn, Journal.ShowCollection, J.Has = request, has, show, HAS
		page().Refresh()
		tick(1)
	end)
	t.step("a faction without a vendor", function ()
		pick("cities/G")
		open(21)
		eq(asked.REPI, "21:2496")
		assert(line("Baron Revilgaz") and textShown("It has no vendor. This is who is at its home.") and textShown("buys nothing"), "its home")
		eq(map().people.used, 1)
		eq(#map().spec.areas, 0)
		page().Close()
		assert(not page().detail.head:IsShown(), "the head of a faction no longer picked")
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
	t.step("tracking: the button, the tag in the list, a right-click, a closed heading, and a faction not met", function ()
		J.SetMasterView("E")
		pick("cities/H")
		open(76)
		local b = page().detail.track
		eq(b:GetText(), "Track")
		assert(b:IsShown() and b.met, "the button of a faction a closed heading hides")
		click(b)
		eq(watched, "Orgrimmar")
		eq(GAME[1].closed, true)
		tick(1)
		assert(drawn >= 2, "the bar wasn't drawn")
		eq(b:GetText(), "Stop Tracking")
		eq(rowOf(76).tags.items[1].text:GetText(), "Tracked")
		b.__scripts.OnEnter(b)
		click(b)
		eq(watched, nil)
		eq(rowOf(76).tags.used, 0)
		local row = rowOf(76)
		row.IsMouseOver = function () return true end
		row.__scripts.OnMouseUp(row, "LeftButton")
		eq(watched, nil)
		row.__scripts.OnMouseUp(row, "RightButton")
		tick(2)
		eq(watched, "Orgrimmar")
		GAME[1].closed = nil
		open(68)
		assert(not b.met, "a faction not met can be tracked")
		b.__scripts.OnEnter(b)
		-- in a fight the bar waits
		local fight, before = InCombatLockdown, drawn
		InCombatLockdown = function () return true end
		open(76)
		click(b)
		eq(drawn, before)
		InCombatLockdown = fight
		t.fire("PLAYER_REGEN_ENABLED")
		assert(drawn > before, "the bar didn't follow after the fight")
	end)
	t.step("a city's leader opens on Cities, past the view and a closed card, and Back returns", function ()
		J.SetMasterView("H")
		tick(1)
		pick("cities/H")
		open(76)
		local b = page().detail.leader
		assert(b:IsShown() and b.text:GetText():find("Thrall"), "no leader")
		JournalCharDB.pvpClosed = { ["bosses-A"] = true }
		b.__scripts.OnEnter(b)
		click(b)
		eq(J.view.section, "pvpbosses")
		eq(J.MasterView(), "E")
		assert(textShown("^Thrall$"), "the leader isn't there")
		Journal.Back()
		tick(1)
		eq(J.view.section, "reputations")
		eq(page().picked and page().picked.id, 76)
		pick("cities/G")
		open(21)
		assert(not b:IsShown(), "a leader of a town")
		J.SetMasterView("E")
	end)
	t.step("sources that ask for a standing link to the faction, once each, and an item card's faction does too", function ()
		eq(J.ReputationLink("No Such Faction"), nil)
		eq(J.ReputationLink(76).text, "Reputation: Orgrimmar")
		eq(J.HomeFaction({ home = "8192-1073" }), 1073)
		eq(J.HomeFaction({ home = "1-1073" }), nil)
		local function row(standing, rank) return { text = "x", source = { standing = standing, standingRank = rank } } end
		local lines = J.SourceLines({ { key = "V", name = "Vendors", rows = { row("The Kalu'ak", 6), row("The Kalu'ak", 6), row("No Such Faction", 6), row(nil, nil) } } }, {}, function () end)
		eq(lines[1].text, "Reputation: Revered with The Kalu'ak")
		assert(lines[2].head, "one link, then the groups")
		lines[1].click()
		tick(1)
		eq(J.view.section, "reputations")
		eq(page().picked and page().picked.id, 1073)
	end)
	t.step("Champion's Seals opens Badges & Emblems", function ()
		J.OpenBadge(44990)
		tick(1)
		eq(J.view.section, "emblems")
	end)
	print(t.errors() == 0 and "reputations test OK" or "reputations test FAILED")
end
assert(load(source, "addon_smoke_test.lua"))()

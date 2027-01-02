-- The grouped sources (CoreSources.lua) on the smoke test's stand-in for the game, with a server that knows NEAR: how big a zone is, veins by zone with their density, the nearest vendor first, drops by their chance, Show all, what a click opens, a recipe's Learned from, and the hover of a Source button. Runs addon_smoke_test.lua up to its raids step. Run from the module's folder: lua tools/sources_test.lua [addon/Journal]
local dir = arg and arg[1] or "addon/Journal"
arg = { dir }
local function read(path) local f = assert(io.open(path)) local s = f:read("*a") f:close() return s end
local source = read("tools/addon_smoke_test.lua")
local b = assert(source:find('\n\telseif cmd == "NEAR" then', 1, true), "addon_smoke_test.lua no longer has its NEAR branch")
source = source:sub(1, b) .. [==[
	elseif cmd == "NEARP" then
		SPOTS(req, args, list)
	elseif cmd == "NEAR" and args[4] == "2770" then
		list(cmd, req, "1", NEAR_ROWS)
	elseif cmd == "NEAR" and args[4] == "9363" then
		list(cmd, req, "1", BOX_ROWS)]==] .. source:sub(b)
local first = assert(source:find('\nstep("raids tab', 1, true), "addon_smoke_test.lua no longer has its raids step")
source = source:sub(1, first) .. "CHECK({ step = step, tick = tick, errors = function () return errors end })\n"

NEAR_ROWS = {
	"G,0,1731,10000,0,0,0,1,Copper Vein,Durotar,255,-,1000000,0,0,-,2", "Z,0,12,0,60,250,3", "Z,0,14,1,90,-1,3", "Z,0,40,0,20,4000,3",
	"G,1,2055,10000,0,0,0,1,Copper Vein,Elwynn Forest,255,-,1000000,0,0,-,2", "Z,1,12,0,40,120,1",
	"G,2,1732,300,0,0,0,1,Tin Vein,Westfall,255,-,30000,0,0,-,2", "Z,2,40,0,30,3000,1",
	"G,3,500,300,0,0,0,1,Battered Chest,Westfall,255,-,30000,0,0,-,0", "Z,3,40,0,5,3000,1",
	"V,4,10,500,0,0,-,0,1,Far Vendor,Durotar,-,-,0,0,0,0,0", "Z,4,14,1,1,-1,1",
	"V,5,11,400,0,0,-,0,1,Near Vendor,Elwynn Forest,-,-,0,0,0,0,0", "Z,5,12,0,1,90,1",
	"V,6,12,400,0,0,-,0,1,Hostile Vendor,Elwynn Forest,-,-,0,0,0,0,0", "Z,6,12,0,1,10,1", "X,6",
	"D,7,20,100,0,0,0,1,0,Rare Dropper,Elwynn Forest,255,-,20,10000,0,0,-", "Z,7,12,0,3,50,1",
	"D,8,21,2000,0,0,0,1,0,Good Dropper,Durotar,255,-,21,200000,0,0,-", "Z,8,14,1,3,-1,1",
	"D,9,639,150,6,6,0,1,0,Edwin VanCleef,The Deadmines,0,-,639,15000,0,0,-",
	"I,10,9363,100,10000,0,-,Sparklematic%2DWrapped Box,1",
}
for i = 1, 12 do table.insert(NEAR_ROWS, "P," .. 10 + i .. "," .. 100 + i .. ",100,0,1,Pocket " .. i .. ",Westfall," .. 100 + i .. ",10000,0,-") end

for _, row in ipairs({
	"D,23,22,300,0,0,0,1,0,Canal Frenzy,Ruins of Ahn'Qiraj,255,-,22,30000,0,0,-,509",
	"G,24,501,560,0,0,0,1,Large Iron Bound Chest,Razorfen Kraul,255,-,56000,0,0,-,0,47",
	"K,25,30,5000,0,1,Rock Elemental,Badlands,30,500000,0,-,186,0", "Z,25,40,0,9,700,1",
	"K,26,31,5000,0,1,Bog Beast,Zangarmarsh,31,500000,0,-,182,0",
	"I,27,777,50,5000,0,-,Lost Box,0",
	"Q,28,4661,52,0,1,2,Testing for Corruption,Testing Equipment,Undercity,0,1000000,-,0,0,-,0,0,0", "Z,28,1497,0,1,900,1",
	"Q,29,99,5,0,1,1,A Mage's Errand,Somebody,Stormwind City,0,1000000,-,0,0,-,1,0,128",
}) do table.insert(NEAR_ROWS, row) end
-- What the box comes from: two kinds, one of them a box again.
BOX_ROWS = { "Q,0,4661,52,0,1,2,Testing for Corruption,Testing Equipment,Undercity,0,1000000,-,0,0,-,0,0,0", "D,1,20,1100,0,0,0,1,1,The Ongar,Felwood,255,-,20,110000,0,0,-,0" }

local asked
function SPOTS(req, args, list)
	asked = table.concat(args, ":", 3)
	list("NEARP", req, "1", args[5] == "12" and args[6] == "5" and { "420,650" } or { "100,200", "300,400" })
end

function CHECK(t)
	local J = Journal
	t.step("grouped sources", function ()
		local size = J.ZoneArea(12)
		assert(size > 3.2 and size < 3.6 and J.ZoneArea(17) > 10 and not J.ZoneArea(9999), "how big Elwynn Forest is: " .. tostring(size))
		local got
		J.LoadSourcesNear("I", 2770, function (list) got = list end)
		t.tick(1)
		assert(got and #got == 30 and got[1].zoneCount == 3, "the sources: " .. tostring(got and #got) .. ", " .. tostring(got and got[1] and got[1].zoneCount))
		local groups = J.GroupSources(got, "I", 2770)
		local names = {}
		for _, g in ipairs(groups) do table.insert(names, g.key) end
		assert(table.concat(names, "|") == "Mining: Copper Vein|Mining: Tin Vein|V|Q|G|D|K186|K182|P|I", "the groups: " .. table.concat(names, "|"))
		local G = {}
		for _, g in ipairs(groups) do G[g.key] = g end
		-- Both kinds of Copper Vein as one, the nearest zone first, another continent last.
		local veins = groups[1].rows
		assert(#veins == 3 and veins[1].text == "Elwynn Forest" and veins[1].count == 100 and veins[1].yards == 120 and veins[2].text == "Westfall" and veins[3].text == "Durotar", "its zones")
		assert(veins[1].side == J.Number(math.floor(100 / size + 0.5)) .. " per sq km", "its density: " .. veins[1].side)
		assert(groups[2].name:find("Mining: Tin Vein", 1, true) and groups[2].name:find("3%%"), "the chance in the heading")
		local said = {}
		veins[1].tip({ SetText = function (_, text) table.insert(said, text) end, AddLine = function (_, text) table.insert(said, text) end, AddDoubleLine = function (_, a, c) table.insert(said, a .. ": " .. c) end })
		said = table.concat(said, "\n")
		for _, text in ipairs({ "Copper Vein, Elwynn Forest", "Size of the zone: about 3%.%d sq km", "Copper Vein there: 100", "Density: %d+ per sq km", "about 120 yards from you", "Click to see them on Exploration" }) do assert(said:find(text), text .. " is not in:\n" .. said) end
		local function texts(g) local out = {} for _, r in ipairs(g.rows) do table.insert(out, r.text) end return table.concat(out, "|") end
		assert(texts(groups[3]) == "Near Vendor|Far Vendor|Hostile Vendor" and groups[3].rows[3].detail:find("won't deal with you"), "vendors by distance: " .. texts(groups[3]))
		assert(texts(G.D) == "Good Dropper|Canal Frenzy|Edwin VanCleef|Rare Dropper" and G.D.rows[1].side == "20%" and not G.D.rows[1].detail:find("%%"), "drops by chance: " .. texts(G.D) .. " " .. tostring(G.D.rows[1].side))
		assert(texts(G.I) == "Sparklematic-Wrapped Box|Lost Box", "a container's name: " .. texts(G.I))
		-- Seldom droppers as one row, the last of Drops, which Show all never hides.
		local many = {}
		for i = 1, 14 do table.insert(many, { kind = "D", index = i, creature = i, name = "Dropper " .. i, where = "Durotar", ppm = 30000 - i, chance = 300 }) end
		local world = { kind = "R", index = 15, others = 510, low = 6, high = 14 }
		table.insert(many, world)
		local drops = J.GroupSources(many, "I", 774)
		assert(#drops == 1 and drops[1].key == "D" and #drops[1].rows == 14 and drops[1].last and drops[1].last.text == "World drop", "the world drop isn't in Drops")
		local shown = J.SourceLines(drops, {}, function () end)
		assert(#shown == 13 and shown[1].side == "14" and shown[12].more and shown[13].text == "World drop" and shown[13].detail:find("510 other creatures, mostly levels 6 to 14, each under 2%%"), "how it is drawn: " .. #shown .. " " .. tostring(shown[#shown].detail))
		drops = J.GroupSources({ { kind = "R", index = 0, others = 571, low = 6, high = 6, alone = true } }, "I", 774)
		shown = J.SourceLines(drops, {}, function () end)
		assert(#shown == 2 and shown[1].side == "" and shown[2].detail == "571 creatures, mostly level 6, each under 2%", "alone: " .. tostring(shown[2] and shown[2].detail))
		assert(J.GroupSources({ { kind = "R", index = 0, oneIn = 20000 } }, "I", 1)[1].loose, "a drop of every creature stays a line of its own")
		-- What is drawn: closed at first, ten and a Show all.
		local state, drawn = {}, 0
		local function lines() return J.SourceLines(groups, state, function () drawn = drawn + 1 end) end
		local function line(text) for i, l in ipairs(lines()) do if l.text == text then return l, i end end end
		assert(#lines() == 10 and lines()[1].fold == false and lines()[1].side == "3 zones", "all closed: " .. #lines())
		line("Pickpocketing").click()
		assert(drawn == 1 and #lines() == 10 + 11 and line("Show all 12").more, "ten, and Show all")
		line("Show all 12").click()
		assert(#lines() == 10 + 12, "all of them")
		-- A container opens into what gives it, a group for each kind, and one that nothing gives doesn't open.
		line("Containers").click()
		local box, lost = line("Sparklematic-Wrapped Box"), line("Lost Box")
		assert(box.fold == false and box.depth == 1 and not (box.detail or ""):find("To get that") and lost.fold == nil and not lost.click and lost.detail:find("No known source"), "containers")
		local before = #lines()
		box.click()
		t.tick(1)
		assert(line("Sparklematic-Wrapped Box").fold and #lines() == before + 2, "what gives the box: " .. #lines() - before)
		local _, at = line("Sparklematic-Wrapped Box")
		local quests = lines()[at + 1]
		assert(quests.head and quests.text == "Quests" and quests.depth == 2 and quests.fold == false, "its quests")
		quests.click()
		local quest = lines()[at + 2]
		assert(quest.depth == 3 and quest.text:find("Testing for Corruption", 1, true) and quest.text:find("UI%-PVP%-Horde") and not quest.detail:find("Horde"), "a quest has its side's icon, not its name: " .. quest.text .. " / " .. quest.detail)
		-- One kind alone needs no heading.
		table.remove(BOX_ROWS, 1)
		BOX_ROWS[1] = BOX_ROWS[1]:gsub("^D,1", "D,0")
		-- A quest row opens the quest; a mage's has the class's icon.
		local openQuest, opened = Journal.OpenQuest, nil
		Journal.OpenQuest = function (id) opened = id return true end
		quest.click()
		assert(opened == 4661, "a quest's click")
		Journal.OpenQuest = openQuest
		assert(texts(G.Q):find("UI%-PVP%-Alliance") and texts(G.Q):find("DailyQuestIcon"), "a daily of the Alliance: " .. texts(G.Q))
		-- A creature in a dungeon opens it, a chest its map with the chests shown.
		local wanted, extra
		local openInstance0 = J.OpenInstance
		J.OpenInstance = function (id, x) wanted, extra = id, x end
		G.D.rows[2].click()
		assert(wanted == 509 and extra.trash and extra.tab == "loot", "a dungeon's creature")
		G.G.rows[1].click()
		assert(G.G.rows[1].text == "Large Iron Bound Chest", "chests by chance: " .. texts(G.G))
		assert(wanted == 47 and extra.tab == "map" and JournalDB.mapHidden.chest == false, "a dungeon's chest")
		J.OpenInstance = openInstance0
		assert(texts(G.K186) == "Rock Elemental" and G.K186.rows[1].side == "50%" or error("mined: " .. texts(G.K186) .. " " .. tostring(G.K186.rows[1].side)))
		assert(#J.SourceLines({ groups[1] }, {}, function () end) == 4, "one alone stands open")
		-- Clicks: a place in the ring, several circled, a boss's page.
		local spot, zone
		local open = J.OpenExploreSpot
		J.OpenExploreSpot = function (z, s) zone, spot = z, s end
		groups[3].rows[1].click()
		t.tick(1)
		assert(asked == "I:2770:12:5" and zone == 12 and spot.x == 0.42 and spot.y == 0.65 and spot.name == "Near Vendor" and spot.icon:find("RaidTargetingIcon_2"), "a vendor's spot: " .. tostring(asked))
		veins[1].click()
		t.tick(1)
		assert(asked == "I:2770:12:0.1" and #spot.ground == 2 and spot.ground[2][1] == 0.3 and spot.name == "Copper Vein", "a zone's veins: " .. tostring(asked))
		J.OpenExploreSpot = open
		local instance
		local openInstance = J.OpenInstance
		J.OpenInstance = function (id) instance = id end
		G.D.rows[3].click()
		J.OpenInstance = openInstance
		assert(instance == 6, "a boss's page")
	end)
	t.step("a source whose nearest zone has no map opens the nearest that has one", function ()
		local row = J.GroupSources({ { kind = "G", index = 0, object = 1, name = "Giant Clam", where = "Nowhere", chance = 0.5, ppm = 5000, zones = { { zone = 99999, count = 1, yards = 10 }, { zone = 12, count = 2, yards = 900 } }, zoneCount = 2, instance = 0, inside = 0, gather = 0 } }, "I", 5500)[1].rows[1]
		assert(row.click and row.detail:find("Elwynn Forest", 1, true) and not row.detail:find("Nowhere", 1, true), "the clam's row: " .. tostring(row.click) .. " " .. tostring(row.detail))
	end)

	t.step("the Source button opens Exploration on the nearer of two vendors, and never flags the game's map", function ()
		for i = #NEAR_ROWS, 1, -1 do if not NEAR_ROWS[i]:find("^V") and not NEAR_ROWS[i]:find("^[ZX],[456],?") then table.remove(NEAR_ROWS, i) end end -- the vendors alone
		J.Fire("CACHE_RESET")
		local b = J.CreateSourceButton(UIParent, "item")
		b:Show()
		local spot
		local open = J.OpenExploreSpot
		J.OpenExploreSpot = function (_, s) spot = s end
		b:SetEntry({ id = 2770 })
		b.__scripts.OnClick(b) -- before the places are known: it waits for them
		assert(not spot, "it didn't wait")
		t.tick(3)
		assert(spot and spot.name == "Near Vendor", "the waiting click: " .. tostring(spot and spot.name))
		spot = nil
		b.__scripts.OnClick(b)
		t.tick(1)
		J.OpenExploreSpot = open
		assert(spot and spot.name == "Near Vendor" and spot.x == 0.42, "its place")
		-- A place no map of ours has: the hover names it, a click does nothing.
		assert(J.SourceClick({ kind = "V", placed = true, name = "Nowhere", index = 0 }, "I", 1, "Nowhere") == nil, "a flag")
	end)
	if t.errors() == 0 then print("sources test OK") end
end

local run = assert(load(source, "smoke"))
run()

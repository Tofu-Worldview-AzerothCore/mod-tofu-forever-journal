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
		list(cmd, req, "1", NEAR_ROWS)]==] .. source:sub(b)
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
	"I,10,9363,100,10000,0,-,Sparklematic%2DWrapped Box",
}
for i = 1, 12 do table.insert(NEAR_ROWS, "P," .. 10 + i .. "," .. 100 + i .. ",100,0,1,Pocket " .. i .. ",Westfall," .. 100 + i .. ",10000,0,-") end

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
		assert(got and #got == 23 and got[1].zoneCount == 3, "the sources: " .. tostring(got and #got) .. ", " .. tostring(got and got[1] and got[1].zoneCount))
		local groups = J.GroupSources(got, "I", 2770)
		local names = {}
		for _, g in ipairs(groups) do table.insert(names, g.key) end
		assert(table.concat(names, "|") == "Mining: Copper Vein|Mining: Tin Vein|V|G|D|P|I|DI", "the groups: " .. table.concat(names, "|"))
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
		assert(texts(groups[5]) == "Good Dropper|Rare Dropper" and groups[5].rows[1].side == "20%" and not groups[5].rows[1].detail:find("%%"), "drops by chance: " .. texts(groups[5]) .. " " .. tostring(groups[5].rows[1].side))
		assert(texts(groups[7]) == "Sparklematic-Wrapped Box", "a container's name: " .. texts(groups[7]))
		-- What is drawn: closed at first, ten and a Show all.
		local state, drawn = {}, 0
		local function lines() return J.SourceLines(groups, state, function () drawn = drawn + 1 end) end
		assert(#lines() == 8 and lines()[1].fold == false and lines()[1].side == "3 zones", "all closed")
		lines()[6].click()
		assert(drawn == 1 and #lines() == 8 + 11 and lines()[17].more and lines()[17].text == "Show all 12", "ten, and Show all")
		lines()[17].click()
		assert(#lines() == 8 + 12, "all of them")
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
		groups[8].rows[1].click()
		J.OpenInstance = openInstance
		assert(instance == 6, "a boss's page")
	end)
	if t.errors() == 0 then print("sources test OK") end
end

local run = assert(load(source, "smoke"))
run()

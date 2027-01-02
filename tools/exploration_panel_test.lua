-- Exploration's two panels (addon/Journal/TofuExplore.lua): the zones closest to explored on Azeroth, each on one line, and a zone's panel on core's detail panel with headings that fold, Transit, and one row for a portal that stands twice. On the smoke test's stand-in for the game with the real places of tools/layout_geometry.lua, which says a text a little narrower than it draws it. Run: lua tools/exploration_panel_test.lua addon/Journal (Lua 5.3 or later); expected: exploration panel test OK.
local dir = arg and arg[1] or "addon/Journal"
arg = { dir }
local function read(path) local f = assert(io.open(path)) local s = f:read("*a") f:close() return s end
local source = read("tools/addon_smoke_test.lua")
local function put(old, new)
	local a, b = source:find(old, 1, true)
	assert(a, "addon_smoke_test.lua no longer has: " .. old)
	source = source:sub(1, a - 1) .. new .. source:sub(b + 1)
end
-- (tools/layout_test.py has added the geometry already)
if not source:find("From where to where a line's letters reach", 1, true) then put("math.atan2 = math.atan2 or math.atan", read("tools/layout_geometry.lua") .. "\nmath.atan2 = math.atan2 or math.atan") end
-- places, best, together by zone name, as Chris's account had them on 2026-12-30
local PLACES = { ["The Storm Peaks"] = { 42, 39 }, ["Thousand Needles"] = { 15, 13 }, ["Crystalsong Forest"] = { 10, 7 }, Tanaris = { 23, 16 }, ["Grizzly Hills"] = { 47, 32 }, ["Zul'Drak"] = { 37, 25 }, ["The Barrens"] = { 32, 21 }, ["Sholazar Basin"] = { 39, 23 }, ["Howling Fjord"] = { 51, 27 }, Moonglade = { 4, 2 }, ["Thunder Bluff"] = { 4, 2 }, ["Dustwallow Marsh"] = { 26, 10 } }
function WORLD_ROWS()
	local rows = {}
	for id, z in pairs(Journal.WORLD_ZONES) do
		local p = PLACES[z.name]
		table.insert(rows, p and id .. "," .. p[1] .. "," .. p[2] .. "," .. p[2] + 1 .. ",0,0,0,1,0,Lightspeed" or id == 4395 and "4395,1,1,1,0,0,0,2,0,Lightspeed" or id .. ",4,0,0,0,0,0,0,0,-")
	end
	return rows
end
put('\telseif cmd == "EXP" then', '\telseif cmd == "EXP" then\n\t\tlocal rows = WORLD_ROWS()\n\t\tlist("EXP", req, #rows .. ":1:4395", rows)\n\telseif cmd == "EXP " then')
put('\telseif cmd == "EXPZ" then', '\telseif cmd == "EXPZ" and args[3] == "4395" then\n\t\tlist("EXPZ", req, "4395:1", { "P,4395,1,1,1,Dalaran" })\n\telseif cmd == "EXPZ" then')
TRAVEL = {
	"I,608,D,571,5690,498,4395,0,The Violet Hold", "T,P,A,0,13,571,5810,588,4395,-1,0,0,1657,-,-,-", "T,P,H,0,13,571,5810,588,4395,-1,0,0,1637,-,-,-",
	"T,P,N,0,13,571,5686,731,4395,-1,0,0,4197,-,-,-", "T,P,N,0,13,571,5930,549,4395,-1,0,0,4197,-,-,-", "T,P,A,0,13,571,5718,719,4395,-1,0,0,3703,-,-,-", "T,P,H,0,13,571,5925,593,4395,-1,0,0,3703,-,-,-",
	"T,P,N,0,0,1,7900,-2500,493,1,16244,16303,876,-,-,-", -- no such portal: GM Island's place in the world
}
local first = assert(source:find('\nstep("raids tab', 1, true), "addon_smoke_test.lua no longer has its raids step")
source = source:sub(1, first) .. "CHECK({ step = step, tick = tick, find = find, findAll = findAll, errors = function () return errors end })\n"
date = os.date

function CHECK(t)
	local J = Journal
	local x
	local function text(s) return t.find(function (f) return f.__kind == "FontString" and f.__text == s and f:IsVisible() end) end
	local function row(s) return t.find(function (f) local o = rawget(f, "line") return type(o) == "table" and o.name == s and f:IsVisible() end) end
	local function fold(key) return t.find(function (f) return rawget(f, "fold") == key and f:IsVisible() end) end
	t.step("Azeroth: every zone and its count stand on one line of their own", function ()
		J.SetMasterView("E")
		J.OpenSection("explore", true)
		t.tick(2)
		x = t.find(function (f) return type(rawget(f, "Explore")) == "table" end).Explore
		local seen = {}
		for name, p in pairs(PLACES) do
			local fs = nil
			for _, f in ipairs(t.findAll(function (f) return f.__kind == "FontString" and f.__text == name and f:IsVisible() end)) do if select(2, f:GetPoint()) and f.__sh == 12 then fs = f end end
			assert(fs, name .. " isn't on one line")
			local _, _, _, _, y = fs:GetPoint()
			assert(not seen[y], name .. " shares its line with " .. tostring(seen[y]))
			seen[y] = name
			assert(fs.__lines == nil or fs.__lines == 1, name .. " needs " .. tostring(fs.__lines) .. " lines")
			assert(text(J.Count(p[2], p[1])), "no count of " .. name)
		end
		local last
		for y in pairs(seen) do last = math.min(last or 0, y) end
		assert(last, "no zones")
	end)
	t.step("a zone's panel: core's headings, Transit, and one row for two portals to one place", function ()
		x.open(4395)
		t.tick(1)
		assert(fold("progress") and fold("instances") and fold("places"), "a heading is missing")
		assert(fold("transit").text.__text == "Transit" and fold("transit").figure.__text == "5", "Transit: " .. tostring(fold("transit").figure.__text))
		assert(not text("Ways in and out"), "the old heading")
		assert(row("The Violet Hold").figure.__text:find("Dungeon") and row("Portal to Wintergrasp") and row("Portal to Orgrimmar"), "a row is missing")
		assert(#t.findAll(function (f) local o = rawget(f, "line") return type(o) == "table" and o.name == "Portal to Shattrath City" and f:IsVisible() end) == 2, "each side's portal is a row of its own")
		assert(row("Places explored").bar:IsShown() and not row("Portal to Wintergrasp").bar:IsShown(), "the bars")
	end)
	t.step("a click folds a heading, on every zone, and a place lights up on the map", function ()
		local b = fold("transit")
		b.__scripts.OnClick(b)
		t.tick(0.5)
		assert(not row("Portal to Wintergrasp") and row("The Violet Hold") and fold("transit"), "Transit didn't fold")
		b = fold("transit")
		b.__scripts.OnClick(b)
		t.tick(0.5)
		assert(row("Portal to Wintergrasp"), "Transit didn't open")
		local lit
		local light = x.map.lightPlace
		x.map.lightPlace = function (a) lit = a end
		local p = t.find(function (f) local o = rawget(f, "line") return type(o) == "table" and o.name == "Dalaran" and o.enter and f:IsVisible() end)
		p.__scripts.OnEnter(p)
		assert(lit == 4395, "the place isn't lit")
		p.__scripts.OnLeave(p)
		x.map.lightPlace = light
		p.__scripts.OnClick(p)
		t.tick(0.5)
		p = t.find(function (f) local o = rawget(f, "line") return type(o) == "table" and o.name == "Dalaran" and o.enter and f:IsVisible() end)
		assert(p.band:IsShown(), "the picked place isn't marked")
	end)
	t.step("GM Island, drawn larger and apart from its place: its panel, its places in the world, its size, and its squares of Kalimdor", function ()
		local z = J.WORLD_ZONES[876]
		x.open(876)
		t.tick(1)
		assert(text("Sanctuary") and row("Pocket Portal, to GM Island") and row("A.R.T.H.A.S, to every destination"), "its panel")
		x.open(493)
		t.tick(1)
		local open, to = J.OpenExploreSpot
		J.OpenExploreSpot = function (zone, spot) to = { zone, spot.x, spot.y } end
		local r = row("Portal to GM Island")
		r.__scripts.OnClick(r)
		J.OpenExploreSpot = open
		-- by the box of its zone map: (16633 - 16303) / 600 and (16450 - 16244) / 400
		assert(to and to[1] == 876 and math.abs(to[2] - 0.55) < 0.001 and math.abs(to[3] - 0.515) < 0.001, "its place: " .. tostring(to and to[2]) .. ", " .. tostring(to and to[3]))
		assert(J.WorldCell(z.look, to[2] * 1002, to[3] * 668) == 876, "the manor isn't on the island")
		local size = J.ZoneArea(876) -- km2; the island is about 370 by 260 yards
		assert(size > 0.03 and size < 0.08, "its size: " .. tostring(size))
		local kal = J.WORLD_CONTINENTS[1]
		assert(J.WorldCell(kal.look, z.at[1], z.at[2]) == 876, "it can't be pointed at on Kalimdor")
		assert(J.WorldCell(kal.look, J.WORLD_ZONES[141].at[1], J.WORLD_ZONES[141].at[2]) == 141, "Teldrassil's squares")
	end)
	t.step("GM Island's own row, its one place that is the zone, its lore's places, and the title card", function ()
		x.open(876)
		t.tick(2)
		assert(t.find(function (f) return rawget(f, "__text") == "Back to Azeroth" end), "the back button")
		local function place(name) return t.find(function (f) local o = rawget(f, "line") return type(o) == "table" and o.name == name and o.click and f:IsVisible() end) end
		local function title() local b = t.find(function (f) return type(rawget(f, "tipText")) == "string" and f.tipText:find("own story") and f:IsVisible() end) assert(b, "no title card button") return b end
		local p = t.find(function (f) local o = rawget(f, "line") return type(o) == "table" and o.area == 876 and f:IsVisible() end)
		assert(p, "no place row")
		p.__scripts.OnClick(p)
		t.tick(1)
		assert(not text("Nothing is written about this place."), "the zone-named place has nothing")
		title().__scripts.OnClick(title())
		t.tick(1)
		p = t.find(function (f) local o = rawget(f, "line") return type(o) == "table" and o.area == 876 and f:IsVisible() end)
		assert(not p.band:IsShown(), "the place is still picked")
	end)
	t.step("the Sync row: what is missing, the warning below level 80, and Auto-sync off until it is turned on", function ()
		local sync = x.sync
		x.open("world")
		t.tick(1)
		assert(sync.text:GetText():find("out of sync", 1, true), "no notice: " .. tostring(sync.text:GetText()))
		assert(not sync.auto:GetChecked(), "Auto-sync is on from the start")
		local asked
		local confirm = J.Confirm
		J.Confirm = function (words, _, run) asked = words run() end
		sync.button.__scripts.OnClick(sync.button)
		J.Confirm = confirm
		assert(asked and asked:find("no discovery experience", 1, true) and asked:find("231 places, 3 achievements, and 1 flight path", 1, true), "the warning: " .. tostring(asked))
		t.tick(2)
		assert(sync.text:GetText() == "", "still out of sync: " .. sync.text:GetText())
		J.Confirm = function () error("asked although no place is missing") end
		sync.button.__scripts.OnClick(sync.button)
		J.Confirm = confirm
		sync.auto:SetChecked(true)
		sync.auto.__scripts.OnClick(sync.auto)
		t.tick(1)
		assert(sync.auto:GetChecked(), "Auto-sync didn't stay on")
	end)
	assert(t.errors() == 0, "errors")
	print("exploration panel test OK")
end
assert(load(source, "=smoke"))()

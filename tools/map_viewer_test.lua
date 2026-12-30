-- Exploration's maps on core's viewer (addon/Journal/CoreMapViewer.lua, TofuExplore.lua): what stands on them from the server's EXPT rows, zooming, dragging, the legend, the lines between stops, the panel beside the maps, whose boats a view shows, what a click opens, and a searched quest's button to its zone. On the smoke test's stand-in for the game with the real places of tools/layout_geometry.lua. Run: lua tools/map_viewer_test.lua addon/Journal (Lua 5.3 or later); expected: map viewer test OK.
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
-- as src/JournalTofuExplore.cpp sends them
if not source:find('cmd == "EXPT"', 1, true) then put('\telseif cmd == "EXPZ" then', '\telseif cmd == "EXPT" then\n\t\tlist("EXPT", req, "9", TRAVEL)\n\telseif cmd == "EXPZ" then') end
TRAVEL = {
	"I,6,D,0,-11209,1685,40,0,The Deadmines",
	"I,18,D,0,-7180,-928,51,0,Blackrock Depths", "I,159,R,0,-7511,-1036,51,0,Molten Core",
	"T,B,N,1,0,1,-1006,-3842,17,0,-14278,583,33,The Maiden's Fancy,Ratchet%2C The Barrens,Booty Bay%2C Stranglethorn Vale,75,120,315",
	"T,B,A,1,0,1,8534,1018,141,1,6595,770,148,The Moonspray,Rut'theran Village%2C Teldrassil,Auberdine%2C Darkshore",
	"T,Z,H,1,0,0,-12464,232,33,1,1361,-4631,14,The Iron Eagle,Grom'gol Base Camp%2C Stranglethorn Vale,Orgrimmar%2C Durotar",
	"T,B,A,1,13,0,-8289,1425,1519,571,2218,5120,3537,The Kraken,Stormwind Harbor,Valiance Keep%2C Borean Tundra",
	"T,T,A,1,0,0,-8346,514,1519,0,-4840,-1330,1537,Deeprun Tram,-,-",
	"T,P,H,0,0,530,9984,-7108,3487,0,-11900,-3200,4,-,-,-",
	"T,P,A,0,8,530,-1791,5414,3703,-1,0,0,1657,-,-,-", "T,P,A,0,8,530,-1793,5407,3703,-1,0,0,1519,-,-,-",
}
local first = assert(source:find('\nstep("raids tab', 1, true), "addon_smoke_test.lua no longer has its raids step")
source = source:sub(1, first) .. "CHECK({ step = step, tick = tick, find = find, findAll = findAll, sent = sent, methods = methods, menu = function () return lastMenu end, press = function (on) buttonsDown.LeftButton = on end, errors = function () return errors end })\n"
date = os.date

function CHECK(t)
	local J = Journal
	local x
	local function near(a, b, by, what) assert(math.abs(a - b) <= (by or 1), (what or "place") .. ": " .. a .. ", not " .. b) end
	-- the icons shown of a map by name
	local function trips(v)
		local out, count = {}, 0
		for i = 1, v.trips.used do
			local b = v.trips.items[i]
			for _, s in ipairs(b.list) do out[s.t.name or "Portal"] = b count = count + 1 end
		end
		return out, count
	end
	local function middle(b) local _, _, _, px, py = b:GetPoint() return px, -py end

	t.step("what stands on the four maps", function ()
		J.SetMasterView("E")
		J.OpenSection("explore", true)
		t.tick(2)
		x = t.find(function (f) return type(rawget(f, "Explore")) == "table" end).Explore
		local ek, kal, nor, out = trips(x.maps.ek), trips(x.maps.kal), trips(x.maps.nor), trips(x.maps.out)
		assert(ek["The Deadmines"] and ek["The Maiden's Fancy"] and ek["The Iron Eagle"] and ek["Deeprun Tram"] and kal["The Maiden's Fancy"] and kal["The Moonspray"] and nor["The Kraken"], "something is missing")
		assert(ek["Blackrock Depths"] == ek["Molten Core"] and ek["Molten Core"].count:GetText() == "2", "two instances in one place don't share an icon")
		assert(out.Portal and #out.Portal.list == 2, "two portals side by side")
		assert(ek.Portal, "Silvermoon's portal isn't on the Eastern Kingdoms, where Silvermoon is painted")
		-- the Deadmines lie in Westfall's cell
		local m = x.maps.ek
		local px, py = middle(ek["The Deadmines"])
		assert(J.WorldCell(m.continent.look, m.map.x + px / m.scale, m.map.y + py / m.scale) == 40, "the Deadmines aren't in Westfall")
		-- nothing stands on a capital's icon
		for _, v in pairs(x.maps) do
			for i = 1, v.trips.used do
				local bx, by = middle(v.trips.items[i])
				for _, c in ipairs(v.covers) do
					local cx, cy = v:Spot(c[1], c[2])
					assert(math.sqrt((bx - cx) ^ 2 + (by - cy) ^ 2) > 10, "an icon on a capital's")
				end
			end
		end
	end)
	t.step("the lines: only of what is pointed at, off with their kind, whose with the view", function ()
		assert(x.lines.used == 0 and x.maps.ek.hot.used == 0, "lines without a hover")
		local function chip(kind) return t.find(function (f) return rawget(f, "pinKind") == kind and f:IsVisible() end) end
		local function all(kind)
			local b = chip(kind)
			b.__scripts.OnEnter(b)
			local dots, rings = x.lines.used, x.lines.rings.used
			b.__scripts.OnLeave(b)
			assert(x.lines.used == 0 and x.lines.rings.used == 0, "lines stay after the legend")
			return dots, rings
		end
		local boats, rings = all("B")
		assert(boats > 50 and rings == 3, "Boats: " .. boats .. " dots, " .. rings .. " rings")
		assert(all("Z") > 0 and all("T") > 0 and all("C") == 0, "the legend's lines")
		J.SetFilterShown("explore", "boats", false)
		assert(all("B") == 0 and not trips(x.maps.ek)["The Maiden's Fancy"], "Boats unticked keeps boats or lines")
		J.ResetFilters("explore")
		assert(all("B") == boats, "the lines don't come back")
		J.SetMasterView("A") t.tick(1)
		local ek = trips(x.maps.ek)
		assert(not ek["The Iron Eagle"] and ek["The Maiden's Fancy"] and ek["Deeprun Tram"], "Alliance shows the Horde's zeppelin")
		J.SetMasterView("H") t.tick(1)
		ek = trips(x.maps.ek)
		assert(ek["The Iron Eagle"] and ek["The Maiden's Fancy"] and not ek["Deeprun Tram"], "Horde shows the tram")
		J.SetMasterView("E") t.tick(1)
	end)
	t.step("the panel: beside the maps, about what the mouse is over", function ()
		local function said(str) return t.find(function (f) return f.__kind == "FontString" and f.__text == str and f:IsVisible() end) ~= nil end
		assert(x.idle:IsShown() and not x.card():IsShown() and said("Point at the map to read more.") and said("Closest to explored"), "the panel while nothing is pointed at")
		for _, m in pairs(x.maps) do assert(m.left + m.width <= x.idle:GetParent():GetWidth() - x.idle.w, "a map under the panel") end
		local function over(b) b.__scripts.OnEnter(b) t.tick(0.5) end
		local b = trips(x.maps.ek)["The Maiden's Fancy"]
		over(b)
		assert(not x.idle:IsShown() and said("The Maiden's Fancy") and said("Boat, both factions") and said("Ratchet, The Barrens"), "the boat's ends")
		assert(said("2 min") and said("5 min 15 s"), "its ride from Booty Bay and how often it leaves")
		assert(x.maps.ek.hot.used > 0 and x.maps.ek.hot.rings.used == 1, "its line and the ring at its other end")
		b.__scripts.OnLeave(b)
		assert(x.idle:IsShown() and not x.card():IsShown() and x.maps.ek.hot.used == 0 and x.maps.ek.hot.rings.used == 0, "the boat stays")
		b = trips(x.maps.kal)["The Maiden's Fancy"]
		over(b)
		assert(said("1 min 15 s"), "its ride from Ratchet")
		b.__scripts.OnLeave(b)
		b = trips(x.maps.ek).Portal
		over(b)
		assert(said("Way back") and said("No portal"), "the way back from a portal")
		b.__scripts.OnLeave(b)
		b = trips(x.maps.ek)["Molten Core"]
		over(b)
		assert(said("2 instances") and said("Molten Core") and said("Blackrock Depths") and said("Click to pick one."), "two in one place")
		b.__scripts.OnLeave(b)
		b = trips(x.maps.ek)["The Deadmines"]
		over(b)
		assert(said("The Deadmines") and said("Dungeon") and said("Level") and said("Players") and said("Click to open its page."), "a dungeon")
		b.__scripts.OnLeave(b)
	end)
	t.step("the magnifying glass opens a continent", function ()
		local open = x.maps.ek.buttons.open
		assert(open:IsShown() and not x.maps.ek.up:IsShown(), "no magnifying glass, or a way back on the world")
		open.__scripts.OnClick(open)
		t.tick(1)
		assert(x.state.page == "ek" and not open:IsShown() and x.maps.ek.up:IsShown() and not x.idle:IsShown(), "the Eastern Kingdoms' page")
		x.maps.ek.up.__scripts.OnClick(x.maps.ek.up)
		t.tick(1)
		assert(x.state.page == "world" and open:IsShown() and x.idle:IsShown(), "back to Azeroth")
	end)
	t.step("painted beside its place: the icons go along", function ()
		local z = J.WORLD_ZONES[4080]
		assert(z.moved_by and z.moved_by[2] > 0, "Quel'Danas isn't moved")
		local e, c = trips(x.maps.ek).Portal.list[1].e, J.WORLD_ZONES[3487].cell
		assert(e.cx > c[1] and e.cx < c[1] + c[3] and e.cy > c[2] and e.cy < c[2] + c[4], "Silvermoon's portal isn't in Silvermoon")
	end)
	t.step("the legend", function ()
		local chip = t.find(function (f) return rawget(f, "pinKind") == "B" and f:IsVisible() end)
		assert(chip and chip.text:IsShown() and chip.text:GetText() == "Boats", "no Boats in the legend")
		assert(not t.find(function (f) return rawget(f, "pinKind") == "Q" and f:IsVisible() end), "quest givers in the legend of a map without them")
		chip.__scripts.OnClick(chip)
		assert(not J.FilterShown("explore", "boats"), "the legend and the Filter disagree")
		chip.__scripts.OnClick(chip)
		assert(J.FilterShown("explore", "boats"), "Boats stays off")
	end)
	t.step("a continent: whole, zoomed toward the mouse, dragged, and up again", function ()
		x.open("ek") t.tick(1)
		local m = x.maps.ek
		near(m.map.w, 1002, 15, "the whole map's width") near(m.map.h, 668, 15, "the whole map's height") near(m.map.w / m.map.h, m.width / m.height, 0.01, "the map's shape")
		local mx, my = 440, 560
		m.Mouse = function () return mx, my end
		local bx, by = m:Spot(mx, my)
		for _ = 1, 3 do m.__scripts.OnMouseWheel(m, 1) end
		assert(m.view.zoom > 2 and m.map.w < 500, "not zoomed")
		local ax, ay = m:Spot(mx, my)
		near(ax, bx, 0.5, "the place under the mouse") near(ay, by, 0.5, "the place under the mouse")
		for i = 1, m.trips.used do local px, py = middle(m.trips.items[i]) assert(px >= -20 and py >= -20 and px <= m.width + 20 and py <= m.height + 20, "an icon outside the map") end
		local boats = t.find(function (f) return rawget(f, "pinKind") == "B" and f:IsVisible() end)
		boats.__scripts.OnEnter(boats)
		assert(x.lines.used > 0, "no lines on a zoomed map")
		for i = 1, x.lines.used do local _, _, _, px, py = x.lines.items[i]:GetPoint() assert(px > m.left and px < m.left + m.width and -py > m.under and -py < m.under + m.height, "a dot outside the map") end
		boats.__scripts.OnLeave(boats)
		-- a drag moves the map and opens nothing
		local was, scale = m.view.x, m.scale
		m.Mouse = nil
		local at = { 300, 300 }
		function m:Mouse() return self.map.x + at[1] / self.scale, self.map.y + at[2] / self.scale end
		m.__scripts.OnMouseDown(m, "LeftButton")
		t.press(true)
		at = { 220, 300 }
		m.__scripts.OnUpdate(m, 0.02)
		near(m.view.x, was + 80 / scale, 0.5, "the drag")
		t.press(nil)
		m.__scripts.OnMouseUp(m, "LeftButton")
		m.__scripts.OnClick(m, "LeftButton")
		assert(x.state.page == "ek", "a drag opened a zone")
		m.__scripts.OnClick(m, "RightButton")
		assert(m.view.zoom == 1 and x.state.page == "ek", "a right click doesn't show it whole")
		m.__scripts.OnClick(m, "RightButton")
		assert(x.state.page == "world", "a right click on a whole map doesn't go up")
		x.open("ek") t.tick(1)
		assert(m.view.zoom == 1 and m.map.w > 980, "another page doesn't start whole")
		m.Mouse = nil
	end)
	t.step("a click: the menu of several, the other end of a way", function ()
		local b = trips(x.maps.ek)["Molten Core"]
		b.__scripts.OnEnter(b)
		b.__scripts.OnLeave(b)
		b.__scripts.OnClick(b)
		assert(#t.menu() == 3 and t.menu()[1].text == "Blackrock Depths (dungeon)", "no menu for two instances")
		b = trips(x.maps.ek)["The Maiden's Fancy"]
		b.__scripts.OnEnter(b)
		assert(x.maps.ek.hot.used > 0, "its line isn't lit")
		b.__scripts.OnLeave(b)
		assert(x.maps.ek.hot.used == 0, "its line stays lit")
		b.__scripts.OnClick(b)
		t.tick(1)
		assert(x.state.page == 17 and x.spotMark:IsVisible() and x.spotMark.name:GetText() == "The Maiden's Fancy", "the boat's other end isn't in the Barrens")
		near(x.state.spot.x, 0.636, 0.01, "Ratchet's dock")
		assert(trips(x.map)["The Maiden's Fancy"], "no boat on the Barrens' map")
		Journal.Back() t.tick(1)
		assert(x.state.page == "ek", "Back doesn't return")
	end)
	t.step("a zone: the text keeps its room, and the ways are listed", function ()
		x.open(33) t.tick(1)
		assert(x.map.height > 350 and x.map.height < 420, "the map's height: " .. x.map.height)
		near(x.map.width / x.map.height, 1.5, 0.01, "the map's shape")
		assert(t.find(function (f) return rawget(f, "name") and type(f.name) == "table" and f.name.__text == "The Iron Eagle, to Orgrimmar" and f:IsVisible() end), "the ways aren't listed")
		x.map.__scripts.OnClick(x.map, "RightButton")
		assert(x.state.page == "ek", "a right click on a zone doesn't open its continent")
	end)
	t.step("the player's mark: on the zone's map, its continent's, and Azeroth's, live, and nowhere without a place", function ()
		local place, page, turned = { "Westfall", 0.5, 0.25 }, nil, 0
		-- the client's map stays where it was until it is turned to the player's zone
		function SetMapToCurrentZone() turned, page = turned + 1, place[1] end
		function GetMapInfo() return page end
		function GetPlayerMapPosition() return place[2], place[3] end
		function GetCurrentMapDungeonLevel() return place[4] or 0 end
		local function zoneChanged()
			for _, f in ipairs(t.findAll(function (f) local s = rawget(f, "__scripts") return s and s.OnEvent and s.OnUpdate and f:IsVisible() end)) do f.__scripts.OnEvent(f, "ZONE_CHANGED_NEW_AREA") end
			t.tick(0.3)
		end
		local function at(v, x, y, what)
			assert(v.player:IsShown(), what .. ": no mark")
			local fx, fy = v:Spot(x, y)
			local px, py = middle(v.player)
			near(px, fx, 1, what) near(py, fy, 1, what)
		end
		local z = J.WORLD_ZONES[40]
		x.open(40)
		t.tick(1)
		zoneChanged()
		at(x.map, 501, 167, "Westfall")
		-- it moves with the player, and with the map
		place[2] = 0.6
		t.tick(0.3)
		at(x.map, 601.2, 167, "Westfall, a step on")
		x.map:Zoom(2, 601, 167)
		at(x.map, 601.2, 167, "Westfall, larger")
		x.map:Zoom(4, 100, 600)
		assert(not x.map.player:IsShown(), "a mark outside of the view")
		x.map:Zoom(1)
		assert(turned < 6, "the client's map is turned all the time: " .. turned)
		-- the world map open: the mark stays, and nothing turns the page there
		WorldMapFrame = { IsShown = function () return true end }
		local was = turned
		page = "Elwynn"
		t.tick(3)
		assert(turned == was, "the world map jumps")
		at(x.map, 601.2, 167, "Westfall with the world map open")
		WorldMapFrame = nil
		t.tick(0.3)
		at(x.map, 601.2, 167, "Westfall after the world map")
		x.open("ek")
		t.tick(1)
		at(x.maps.ek, z.on[1] + 0.6 * z.on[3], z.on[2] + 0.25 * z.on[4], "Eastern Kingdoms")
		x.open("world")
		t.tick(1)
		at(x.maps.ek, z.on[1] + 0.6 * z.on[3], z.on[2] + 0.25 * z.on[4], "Azeroth")
		assert(not x.maps.kal.player:IsShown() and not x.maps.out.player:IsShown(), "a mark on another continent")
		-- Dalaran's sewers: on Northrend, not on the streets' map
		place = { "Dalaran", 0.3, 0.3, 2 }
		zoneChanged()
		assert(x.maps.nor.player:IsShown() and not x.maps.ek.player:IsShown(), "Dalaran's sewers on Northrend")
		x.open(4395)
		t.tick(1)
		assert(not x.map.player:IsShown(), "the sewers on the streets' map")
		place[4] = 1
		t.tick(0.3)
		at(x.map, 300.6, 200.4, "Dalaran")
		-- an instance
		local inside = IsInInstance
		IsInInstance = function () return true, "party" end
		t.tick(0.3)
		assert(not x.map.player:IsShown(), "a mark from inside an instance")
		IsInInstance = inside
		place = { "Westfall", 0, 0 }
		zoneChanged()
		assert(not x.map.player:IsShown(), "a mark without a place")
		x.open("world")
		t.tick(1)
	end)
	t.step("an instance opens its page", function ()
		local b = trips(x.maps.ek)["The Deadmines"]
		b.__scripts.OnClick(b)
		t.tick(1)
		assert(J.view.section == "dungeons" and J.view.instance == 6, "the Deadmines didn't open")
	end)
	t.step("a searched quest opens in its own zone's list", function ()
		J.OpenSection("quests", true)
		t.tick(1)
		local box = t.find(function (f) return f.__kind == "EditBox" and rawget(f, "hint") and f.hint.__text == "Search" and f:IsVisible() end)
		box:SetText("defias")
		box.__scripts.OnTextChanged(box)
		t.tick(1)
		local row = t.find(function (f) return f.__kind == "Button" and type(rawget(f, "quest")) == "table" and f.quest.note and f:IsVisible() end)
		local id = row.quest.id
		row.__scripts.OnClick(row)
		t.tick(1)
		local b = t.find(function (f) return f.__kind == "Button" and f.__text == "Show in quest list" and f:IsVisible() end)
		assert(b, "no button to the quest's zone")
		b.__scripts.OnClick(b)
		t.tick(1)
		-- what Journal.OpenQuest does with it is the smoke test's
		local asked
		for _, m in ipairs(t.sent) do asked = asked or m:match("^I:%d+:" .. id .. ":") end
		assert(asked, "the button doesn't ask for the quest")
	end)
	assert(t.errors() == 0, t.errors() .. " error(s)")
	print("map viewer test OK")
end
assert(load(source, "@addon_smoke_test.lua"))()

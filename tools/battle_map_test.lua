-- The maps of the battlegrounds (addon/Journal/TofuPvpMap.lua, PvpMapData.lua), opened from the cards of Battlegrounds: every place lies on its map, and zoom, drag, the legend, the list, Join, and Back work. On the smoke test's stand-in for the game with the real places of tools/layout_geometry.lua. Run: lua tools/battle_map_test.lua addon/Journal (Lua 5.3 or later); expected: battle map test OK.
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
local first = assert(source:find('\nstep("raids tab', 1, true), "addon_smoke_test.lua no longer has its raids step")
source = source:sub(1, first) .. "CHECK({ step = step, tick = tick, find = find, press = function (on) buttonsDown.LeftButton = on end, errors = function () return errors end })\n"
date = os.date

function CHECK(t)
	local J = Journal
	local P, m = J.Pvp, nil
	local function near(a, b, by, what) assert(math.abs(a - b) <= (by or 1), (what or "place") .. ": " .. tostring(a) .. ", not " .. b) end
	local function click(b, ...) b.__scripts.OnClick(b, ...) end
	local function shown(list, name)
		for i = 1, list.used do
			local s = list.items[i].spot
			if s and s[2] == name then return list.items[i] end
		end
	end
	local function head(key) -- the row that opens a group
		for i = 1, m.rows.used do if m.rows.items[i].key == key then return m.rows.items[i] end end
	end
	local function says(pattern) return t.find(function (f) return tostring(rawget(f, "__text")):find(pattern) and f:IsVisible() end) end
	local function lit()
		local n = 0
		for i = 1, m.pins.used do if m.pins.items[i].ring:IsShown() then n = n + 1 end end
		return n
	end
	local function buttonWith(text) return t.find(function (f) return rawget(f, "__text") == text and f.__scripts and f.__scripts.OnClick and f:IsVisible() end) end

	t.step("every place is on its map, with a kind and an icon", function ()
		local kinds = {}
		for _, k in ipairs(J.BATTLE_MAP_KINDS) do kinds[k.key] = k end
		local maps = 0
		for key, map in pairs(J.BATTLE_MAPS) do
			maps = maps + 1
			for _, s in ipairs(map.spots) do
				assert(kinds[s[1]] and s[3] and #s[4] > 10 and #s >= 5, map.name .. ": " .. s[2])
				for i = 5, #s do
					local x, y = P.BattleMapSpot(map, s[i][1], s[i][2])
					assert(x > 100 and x < 900 and y > 20 and y < 660, map.name .. ": " .. s[2] .. " at " .. x .. ", " .. y)
				end
			end
			assert(#map.objective > 0 and #map.details > 0 and #map.features > 1, map.name .. ": no objective, details, or features")
			local small = { ["and"] = true, at = true, the = true, of = true, ["for"] = true, a = true, to = true, ["in"] = true }
			local function titled(name) for word in name:gmatch("%S+") do assert(small[word] or not word:find("^%l"), map.name .. ": not in Title Case: " .. name) end end
			for _, f in ipairs(map.features) do titled(f[1]) end
			for _, s in ipairs(map.spots) do titled(s[2]) end
			local groups, before = {}, nil
			for _, s in ipairs(map.spots) do
				if s.group then
					assert(s.group == before or not groups[s.group], map.name .. ": " .. s.group .. " is in two parts")
					groups[s.group] = (groups[s.group] or 0) + 1
				end
				before = s.group
			end
			for name, n in pairs(groups) do assert(n > 1, map.name .. ": " .. name .. " has one spot") end
			for name in pairs(map.shared or {}) do assert(groups[name], map.name .. ": no group " .. name) end
			for _, row in ipairs(map.figures or {}) do assert(#row == #map.figures[1], map.name .. ": a short row of figures") end
		end
		assert(maps == 7, maps .. " maps")
		-- the blacksmith is painted in the middle of Arathi Basin
		local x, y = P.BattleMapSpot(J.BATTLE_MAPS[3], 977, 1046.6)
		near(x, 463, 3, "the blacksmith") near(y, 303, 3, "the blacksmith")
	end)
	t.step("Map on a card opens it in place of the cards", function ()
		J.OpenSection("pvpbg", true)
		t.tick(2)
		local panel = t.find(function (f) return type(rawget(f, "BattleMap")) == "table" end)
		m = panel.BattleMap
		m.panel = panel
		assert(not m.IsOpen() and panel.pg.area:IsShown(), "it starts on a map")
		local b = assert(buttonWith("Map"), "no Map button on the cards")
		click(b)
		t.tick(1)
		assert(m.IsOpen() and m.root:IsVisible() and not panel.pg.area:IsShown(), "the cards stay")
		m.Open(1) t.tick(1)
		near(m.map.width / m.map.height, 1.5, 0.01, "the map's shape")
		assert(m.map.width > 650, "a small map: " .. m.map.width)
		assert(shown(m.pins, "Vanndar Stormpike") and shown(m.pins, "Drek'Thar") and head("Mines") and not shown(m.rows, "Irondeep Mine"), "something is missing")
		-- the page's own data coming in again leaves the map open
		panel.Render() t.tick(1)
		assert(m.root:IsVisible() and not panel.pg.area:IsShown(), "a refresh brings the cards back")
	end)
	t.step("zoomed toward the mouse, dragged, and whole again", function ()
		local v = m.map
		local pins = m.pins.used
		local mx, my = 500, 120
		v.Mouse = function () return mx, my end
		local bx, by = v:Spot(mx, my)
		for _ = 1, 4 do v.__scripts.OnMouseWheel(v, 1) end
		assert(v.view.zoom > 2.5, "not zoomed")
		local ax, ay = v:Spot(mx, my)
		near(ax, bx, 0.5, "the place under the mouse") near(ay, by, 0.5, "the place under the mouse")
		assert(m.pins.used < pins and m.pins.used > 0, "icons outside the view stay")
		v.Mouse = nil
		local at = { 300, 200 }
		function v:Mouse() return self.map.x + at[1] / self.scale, self.map.y + at[2] / self.scale end
		local was, scale = v.view.x, v.scale
		v.__scripts.OnMouseDown(v, "LeftButton")
		t.press(true)
		at = { 240, 200 }
		v.__scripts.OnUpdate(v, 0.02)
		near(v.view.x, was + 60 / scale, 0.5, "the drag")
		t.press(nil)
		v.__scripts.OnUpdate(v, 0.02)
		click(v, "RightButton")
		assert(v.view.zoom == 1 and m.pins.used == pins, "a right click doesn't show it whole")
		v.Mouse = nil
	end)
	t.step("the legend hides a kind on the map and in the list, and keeps it", function ()
		local chip = t.find(function (f) return rawget(f, "pinKind") == "tower" and f:IsVisible() end)
		click(chip)
		assert(not shown(m.pins, "Tower Point") and not head("Horde Towers") and head("Graveyards") and shown(m.pins, "Snowfall Graveyard"), "Towers stay")
		m.Open(7)
		assert(not shown(m.pins, "Mage Tower"), "another map forgets it")
		click(t.find(function (f) return rawget(f, "pinKind") == "tower" and f:IsVisible() end))
		assert(shown(m.pins, "Mage Tower"), "Towers don't come back")
	end)
	t.step("the headings have no arrow and take no click", function ()
		m.Open(1)
		for _, name in ipairs({ "Objective", "Features", "Places" }) do
			local h = assert(t.find(function (f) return rawget(f, "rule") and rawget(f, "text") and f.text.__text == name and f:IsVisible() end), "no heading " .. name)
			assert(not h.caret:IsShown() and not h:IsMouseEnabled(), name .. " folds")
			assert(name ~= "Places" or tonumber(h.figure.__text) > 0, "Places has no count")
		end
		assert(head("Graveyards") and head("details"), "the groups or Details are gone")
	end)
	t.step("the list: a row lights its icon, a click opens its text and goes there", function ()
		m.Open(1)
		assert(says("^Kill the enemy general") and says("^Armor Scraps$") and not says("^Each side starts with 600"), "the objective or the features are missing, or the details open by themselves")
		click(head("details"))
		assert(says("^Each side starts with 600") and says("^Reinforcements$"), "Details doesn't open")
		click(head("details"))
		assert(not says("^Each side starts with 600"), "Details doesn't close")
		local group = head("Horde Towers")
		group.__scripts.OnEnter(group)
		assert(lit() == 4, lit() .. " towers lit by their group")
		group.__scripts.OnLeave(group)
		click(group)
		local row = assert(shown(m.rows, "Tower Point"), "the group doesn't open")
		assert(says("^Burns down 4 minutes"), "the group doesn't say what its towers do")
		row.__scripts.OnEnter(row)
		local pin = shown(m.pins, "Tower Point")
		assert(pin.ring:IsShown() and not shown(m.pins, "Iceblood Tower").ring:IsShown(), "the wrong icon is lit")
		row.__scripts.OnLeave(row)
		assert(not pin.ring:IsShown(), "it stays lit")
		click(row)
		local x, y = m.map:Spot(P.BattleMapSpot(J.BATTLE_MAPS[1], -768.9, -363.7))
		assert(m.map.view.zoom == 2, "no closer look")
		near(x, m.map.width / 2, 2, "the middle") near(y, m.map.height / 2, 2, "the middle")
		assert(shown(m.pins, "Tower Point").ring:IsShown(), "the picked one isn't marked")
		click(shown(m.rows, "Tower Point"))
		assert(not shown(m.pins, "Tower Point").ring:IsShown(), "it can't be dropped")
		click(head("Horde Towers"))
		assert(not shown(m.rows, "Tower Point"), "the group doesn't close")
		click(head("Graveyards"))
		click(shown(m.rows, "Snowfall Graveyard"))
		assert(says("^Nobody's at first"), "no text")
		-- one with several places shows them all
		m.Open(9)
		click(shown(m.rows, "Cannons"))
		assert(lit() == 10 and m.map.view.zoom == 1, lit() .. " cannons lit")
		local gate = shown(m.pins, "Gate of the Red Sun")
		gate.__scripts.OnEnter(gate) gate.__scripts.OnLeave(gate)
		click(gate)
		assert(shown(m.pins, "Gate of the Red Sun").ring:IsShown(), "a click on an icon does nothing")
		assert(shown(m.rows, "Gate of the Red Sun"), "a click on an icon doesn't open its group")
	end)
	t.step("every map draws", function ()
		for _, key in ipairs({ 2, 3, 1, 7, 9, 30, "WG" }) do
			m.Open(key) t.tick(1)
			local places, rows, groups = 0, 1, {} -- 1: Details
			for _, s in ipairs(J.BATTLE_MAPS[key].spots) do
				places = places + #s - 4
				if not s.group or not groups[s.group] then rows = rows + 1 end
				if s.group then groups[s.group] = true end
			end
			assert(m.pins.used == places and m.rows.used == rows, J.BATTLE_MAPS[key].name .. ": " .. m.pins.used .. " of " .. places .. ", " .. m.rows.used .. " rows of " .. rows)
			local content, room = m.area.content:GetHeight(), m.area:GetHeight()
			print(("%s: %d of %d high"):format(J.BATTLE_MAPS[key].name, content, room))
			for name in pairs(groups) do click(head(name)) end
			assert(m.rows.used == 1 + #J.BATTLE_MAPS[key].spots + (function () local n = 0 for _ in pairs(groups) do n = n + 1 end return n end)(), "not every group opens")
		end
	end)
	t.step("Back, the page's and the Journal's", function ()
		Journal.Back() t.tick(1)
		assert(m.key == 30, "the Journal's Back doesn't show the last map")
		click(m.back) t.tick(1)
		assert(not m.IsOpen() and not m.root:IsShown() and m.panel.pg.area:IsShown() and buttonWith("Map"), "no way back to the cards")
		Journal.Back() t.tick(1)
		assert(m.key == 30 and m.root:IsVisible(), "the map isn't in the history")
		m.Close() t.tick(1)
		m.Open(2) t.tick(1)
		Journal.Back() t.tick(1)
		assert(not m.IsOpen() and m.panel.pg.area:IsShown(), "the cards aren't in the history")
	end)
	assert(t.errors() == 0, t.errors() .. " error(s)")
	print("battle map test OK")
end
assert(load(source, "@addon_smoke_test.lua"))()

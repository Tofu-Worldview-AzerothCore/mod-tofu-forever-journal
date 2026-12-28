-- The 3D maps of instances (CoreMapModel.lua, InstanceModelData.lua, and the 3D view, the legend, the arrow, and the page Outside of the Map tab in TofuInstanceMap.lua), on the smoke test's stand-in for the game: every map's data, pins on their places, pins that would cover each other, kinds hidden, floors apart, the player, and a client without the files.
-- Run like the smoke test (claude/cj/core.md, Testing). Expected: map model test OK. It cuts the smoke test at its step "the Map tab": keep it.
local dir = arg and arg[1] or "addon/Journal"
arg = { dir }
local file = assert(io.open("tools/addon_smoke_test.lua"))
local source = file:read("*a")
file:close()
local first = assert(source:find('\nstep("the Map tab', 1, true), "addon_smoke_test.lua no longer has its Map tab step")
source = source:sub(1, first) .. [==[
CHECK({ step = step, tick = tick, methods = methods, find = find, errors = function () return errors end })
]==]
date = os.date

function CHECK(t)
	local J = Journal
	local missing = false
	function t.methods:SetModel(name) if missing then error("Invalid model file: " .. name) end self.__model = name end
	local getModel = t.methods.GetModel
	function t.methods:GetModel() return rawget(self, "__model") or getModel(self) end
	function t.methods:GetLeft() return 100 end
	function t.methods:GetBottom() return 50 end
	function t.methods:GetRight() return 580 end
	function t.methods:GetTop() return 360 end
	local function button(text)
		return t.find(function (f) return f.__kind == "Button" and f:IsVisible() and (f.__text == text or (rawget(f, "__fs") and f.__fs.__text == text)) end)
	end
	local function pin(text)
		return t.find(function (f) return f.__kind == "Button" and rawget(f, "tip") and rawget(f, "ring") and f:IsVisible() and f.text.__text == text end)
	end
	-- The stand-in's Deadmines (instance 6, map 36) have the bosses 3 and 6.
	local models = J.INSTANCE_MODELS
	local function press(text) local b = assert(button(text), "no button " .. text) b.__scripts.OnClick(b) t.tick(1) end
	local function theModel() return t.find(function (f) return f.__kind == "DressUpModel" and f:IsVisible() and rawget(f, "ShowMap") end) end
	local function chip(text) return t.find(function (f) return f.__kind == "Button" and rawget(f, "pinKind") and f:IsVisible() and f.text.__text == text end) end
	local at = {}
	local function watch(text)
		local b = assert(pin(text), "no pin " .. text)
		local setPoint = b.SetPoint
		rawset(b, "SetPoint", function (self, point, to, corner, x, y) at[text] = { x, y } setPoint(self, point, to, corner, x, y) end)
	end

	t.step("every instance has a model, and everything in it is inside it", function ()
		for map, flat in pairs(J.INSTANCE_MAPS) do
			local m = assert(models[map], "no model of map " .. map)
			assert(m.facing and m.zoom > 0.4, "no view of map " .. map)
			for _, list in ipairs({ m.bosses, m.rares or {}, m.ways }) do
				for id, p in pairs(list) do assert(p[1] ^ 2 + p[2] ^ 2 + p[3] ^ 2 < 1.05, "map " .. map .. ", " .. id .. " is outside of it") end
			end
			for id in pairs(flat.bosses) do assert(m.bosses[id], "map " .. map .. " has boss " .. id .. " on the flat map alone") end
			for id in pairs(flat.rares or {}) do assert(m.rares and m.rares[id], "map " .. map .. " has rare " .. id .. " on the flat map alone") end
		end
	end)

	t.step("a place of the world in a model, also past an empty stretch", function ()
		local m = models[36]
		-- Rhahk'Zor, where the smoke test has him
		local p, ahead = J.PlaceInMapModel(36, -192.4, -448.9, 54.4, 0)
		for i = 1, 3 do assert(math.abs(p[i] - m.bosses[0][i]) < 0.03, "Rhahk'Zor's place, axis " .. i .. ": " .. p[i] .. " for " .. m.bosses[0][i]) end
		assert(ahead[1] > p[1] and ahead[2] == p[2], "north isn't ahead")
		-- The Frozen Throne is thousands of yards from Lord Marrowgar
		local throne = J.PlaceInMapModel(631, 503.6, -2124.7, 840.9)
		assert(throne[1] ^ 2 + throne[2] ^ 2 + throne[3] ^ 2 < 1, "The Frozen Throne isn't in Icecrown Citadel's model")
		local citadel = J.PlaceInMapModel(631, 4356.8, 2769.4, 355.9)
		assert(citadel[1] ^ 2 + citadel[2] ^ 2 + citadel[3] ^ 2 < 1, "the upper spire isn't in Icecrown Citadel's model")
	end)

	t.step("the 3D map: pins on their places, a picked boss, and back", function ()
		J.OpenInstance(6)
		J.Show({ boss = false, tab = "map" })
		t.tick(1)
		assert(button("3D") and pin("1"), "no 3D button, or no pins on the flat map")
		press("3D")
		local model = theModel()
		assert(model and model.__model == "Interface\\TofuMaps\\Map36.m2" and JournalDB.mapSolid, "the model isn't shown, or the choice isn't kept")
		for _, text in ipairs({ "1", "2", "E" }) do assert(pin(text), "no pin " .. text) end
		assert(math.abs(model.mvView.facing - models[36].facing) < 1e-6 and model.mvView.zoom == models[36].zoom, "not the map's own first view")
		-- drawn from the trial's model file with the client's own steps (scale, turn, tilt, move, camera)
		local view = model.mvView
		view.zoom, view.tilt, view.facing, view.x, view.y = 1, 85, 0.55, 0, 0
		local x, y = ModelViewLib.Place(model, 0, 0, 0, models.camera)
		assert(math.abs(x) < 1e-9 and math.abs(y) < 1e-9, "the middle isn't in the middle")
		x, y = ModelViewLib.Place(model, -0.6593, 0.4723, 0.0100, models.camera)
		assert(math.abs(x - 7.478) < 0.03 and math.abs(y - 79.150) < 0.03, "a place isn't where the model file has it: " .. x .. ", " .. y)
		watch("1")
		watch("2")
		view.zoom, view.facing = 1.4, 2.1
		t.tick(0.1)
		local p = models[36].bosses[3]
		x, y = ModelViewLib.Place(model, p[1], p[2], p[3], models.camera)
		local q = models[36].bosses[6]
		local x2, y2 = ModelViewLib.Place(model, q[1], q[2], q[3], models.camera)
		if math.sqrt((x - x2) ^ 2 + (y - y2) ^ 2) > 60 then assert(at["1"][1] == x and at["1"][2] == y, "the pin didn't turn with the map") end
		pin("2").__scripts.OnClick(pin("2"))
		t.tick(1)
		assert(J.view.boss and J.view.tab == "map" and pin("2").ring:IsShown() and view.facing == 2.1, "a click on a pin didn't pick the boss, or turned the map")
	end)

	t.step("pins that would cover each other", function ()
		local model = theModel()
		local a, b, c = {}, {}, {}
		local spots = {}
		local function frame(i)
			local f = CreateFrame("Frame", nil, model.over)
			rawset(f, "SetPoint", function (_, _, _, _, x, y) spots[i] = { x, y } end)
			return f
		end
		model.ShowMap(36, { { frame(1), { 0, 0, 0 } }, { frame(2), { 0, 0, 0 } }, { frame(3), { 0.01, 0, 0 } } })
		for i = 1, 3 do
			for k = i + 1, 3 do
				local far = math.sqrt((spots[i][1] - spots[k][1]) ^ 2 + (spots[i][2] - spots[k][2]) ^ 2)
				assert(far > 14, "pins " .. i .. " and " .. k .. " are " .. far .. " apart")
				assert(math.abs(spots[i][1]) < 40 and math.abs(spots[i][2]) < 40, "a pin went far from its spot")
			end
		end
	end)

	t.step("the legend hides a kind, and never the picked boss", function ()
		J.Show({ boss = false, tab = "map" })
		t.tick(1)
		assert(chip("Bosses") and chip("Entrances"), "no legend")
		chip("Bosses").__scripts.OnClick(chip("Bosses"))
		assert(not pin("1") and not pin("2") and pin("E") and JournalDB.mapHidden.boss, "bosses still have pins, or the choice isn't kept")
		J.Show({ boss = 6, tab = "map" })
		t.tick(1)
		assert(pin("2") and not pin("1"), "the picked boss has no pin")
		press("Flat")
		assert(pin("2") and not pin("1") and not theModel(), "the flat map doesn't follow the legend")
		chip("Bosses").__scripts.OnClick(chip("Bosses"))
		assert(pin("1") and not JournalDB.mapHidden.boss, "the kind didn't come back")
	end)

	t.step("floors apart, where there is such a model, with the same view", function ()
		press("3D")
		assert(not button("Floors apart"), "a button for a model that isn't there")
		models[36].apart = "Interface\\TofuMaps\\Map36a.m2"
		models[36].bosses[6][4] = 0.2
		J.Show({ boss = false, tab = "map" })
		t.tick(1)
		local model = theModel()
		model.mvView.facing = 1.25
		watch("2")
		press("Floors apart")
		t.tick(0.1)
		assert(model.__model:find("Map36a") and model.mvView.facing == 1.25, "another model or another view: " .. model.__model .. ", " .. model.mvView.facing)
		press("Floors together")
		assert(model.__model:find("Map36%.m2") and model.mvView.facing == 1.25, "not put back")
		models[36].apart, models[36].bosses[6][4] = nil, nil
	end)

	t.step("the player's arrow in 3D, only inside", function ()
		local function arrow() return t.find(function (f) return f.__kind == "Texture" and f:IsVisible() and f.__texture == "Interface\\AddOns\\Journal\\Art\\Instances\\arrow" end) end
		J.Show({ boss = false, tab = "map" })
		t.tick(3)
		assert(not arrow(), "an arrow outside of the instance")
		IsInInstance = function () return true end
		t.tick(3)
		t.tick(1)
		assert(arrow(), "no arrow inside")
		IsInInstance = function () return false end
		t.tick(3)
		assert(not arrow(), "the arrow stays")
	end)

	t.step("the places outside: doors, rares, and ways in their models, for the instances that have one", function ()
		local count = 0
		for map, id in pairs(J.INSTANCE_OUTSIDE) do
			count = count + 1
			assert(J.INSTANCE_MAPS[map], "map " .. map .. " is no instance")
			local m, own = assert(models[id], "no model " .. id), false
			assert(m.name and #m.ways > 0 and #m.boxes > 0, m.name .. " lacks something")
			for _, list in ipairs({ m.doors, m.rares or {}, m.ways }) do
				for _, p in pairs(list) do assert(p[1] ^ 2 + p[2] ^ 2 + p[3] ^ 2 < 1.05, m.name .. " has a pin outside of it") end
			end
			for _, door in ipairs(m.doors) do own = own or door.map == map end
			assert(own or map == 469, "map " .. map .. " has no door in " .. m.name)
			for entry in pairs(m.rares or {}) do assert(m.names[entry], "a rare without a name") end
		end
		assert(count == 30, count .. " instances have a place outside")
	end)

	t.step("the page Outside: its pins, its legend, the arrow, and back inside", function ()
		press("Flat")
		local inst = J.ctx.inst
		assert(inst.map == 36 and J.InstanceOutside(inst) == "The Deadmines" and not button("Floors apart"), "not the Deadmines")
		press(">")
		local model = theModel()
		assert(model and model.__model == "Interface\\TofuMaps\\Map10008.m2" and not JournalDB.mapSolid, "the place outside isn't shown")
		assert(button("Outside: The Deadmines") and not button("3D") and not button("Flat") and pin("D") and pin("W") and not pin("1"), "the wrong page name, buttons, or pins")
		assert(chip("Dungeons and Raids") and chip("Ways In") and chip("Rares") and not chip("Bosses"), "the wrong legend")
		chip("Ways In").__scripts.OnClick(chip("Ways In"))
		assert(not pin("W") and pin("D"), "the ways in aren't hidden")
		chip("Ways In").__scripts.OnClick(chip("Ways In"))
		for _, text in ipairs({ "D", "W" }) do pin(text).__scripts.OnEnter(pin(text)) end
		local function arrow() return t.find(function (f) return f.__kind == "Texture" and f:IsVisible() and f.__texture == "Interface\\AddOns\\Journal\\Art\\Instances\\arrow" end) end
		-- the fake server has the player inside of the Deadmines
		t.tick(3)
		t.tick(1)
		assert(not arrow(), "an arrow outside for a player on another map")
		local world = models[10008].world
		local wx, wy, wz = models[10008].x, models[10008].y, models[10008].z
		models[10008].x, models[10008].y, models[10008].z = -192.4, -448.9, 54.4 -- where that player stands
		models[10008].world, models[10008].boxes[2] = 36, { -9999, 9999, -9999, 9999, -9999, 9999 }
		t.tick(3)
		t.tick(1)
		assert(arrow(), "no arrow outside")
		models[10008].boxes[2] = { 0, 1, 0, 1, 9000, 9001 }
		t.tick(3)
		t.tick(1)
		assert(not arrow(), "an arrow for a player beside the place")
		models[10008].world, models[10008].boxes[2] = world, nil
		models[10008].x, models[10008].y, models[10008].z = wx, wy, wz
		pin("D").__scripts.OnClick(pin("D"))
		t.tick(1)
		assert(not theModel() and pin("1") and button("3D"), "the own door didn't lead inside")
		J.OpenInstanceOutside(inst)
		t.tick(1)
		assert(theModel() and theModel().__model:find("Map10008"), "the link didn't open the page")
		J.Show({ boss = 6, tab = "map" })
		t.tick(1)
		assert(not theModel() and pin("2"), "a picked boss didn't lead inside")
		J.Show({ boss = false, tab = "map" })
		t.tick(1)
	end)

	t.step("a client without the file", function ()
		press("3D")
		press("Flat")
		missing = true
		press("3D")
		assert(t.find(function (f) return f.__kind == "FontString" and f:IsVisible() and (f.__text or ""):find("3D map isn't installed") end), "no line that says so")
		assert(not pin("1"), "pins with no map under them")
	end)

	assert(t.errors() == 0, t.errors() .. " error(s)")
	print("map model test OK")
end

assert(load(source, "@tools/addon_smoke_test.lua"))()

-- The 3D maps of instances (CoreMapModel.lua, InstanceModelData.lua, and the 3D view, the legend, the arrow, and the place outside, flat and in 3D, in TofuInstanceMap.lua), on the smoke test's stand-in for the game: every map's data, pins on their places, pins that would cover each other, kinds hidden, floors apart, the player, the points from the server (TofuInstancePoints.lua) and a rare's places, flat and in 3D, and a client without the files.
-- Run like the smoke test (claude/cj/core.md, Testing). Expected: map model test OK. It cuts the smoke test at its step "the Map tab": keep it.
local dir = arg and arg[1] or "addon/Journal"
arg = { dir }
local file = assert(io.open("tools/addon_smoke_test.lua"))
local source = file:read("*a")
file:close()
-- points in the Deadmines, by Rhahk'Zor and by Captain Greenskin; what isn't for this difficulty or stage, and a door, aren't shown
local none = '\telseif cmd == "INSP" or cmd == "INST" then\n\t\tlist(cmd, req, "0", {})'
local from, to = source:find(none, 1, true)
assert(from, "addon_smoke_test.lua no longer has: " .. none)
source = source:sub(1, from - 1) .. [==[
	elseif cmd == "INSP" then
		list("INSP", req, "36:14", args[3] == "10008" and { "P,q,C,5,1,-11300,1540,28,1000,0,255,0,Somebody", "Q,C,5,166,-", "M,626,1,Foreman Thistlenettle,166", "W,626,1,-11327.6,1539.1,28.5,1000,0,255" } or { "P,q,C,234,1,-192.4,-448.9,54.4,1000,0,255,0,Old Miner", "Q,C,234,166/9999,166", "P,v,C,777,1,-192.4,-448.9,54.4,1000,0,255,1,Peddler",
			"P,c,G,10,1,-192.4,-448.9,54.4,250,0,255,0,Iron Chest", "P,c,G,10,1,-192.8,-448.9,54.4,250,0,255,0,Iron Chest", "P,c,G,11,1,-59.6,-820.1,41.9,1000,0,255,1,Big%2C Chest", "L,10,5519,100,Big Key",
			"P,c,G,12,2,-192.4,-448.9,54.4,1000,0,255,0,Heroic Chest", "P,c,G,13,1,-192.4,-448.9,54.4,1000,200,255,0,Late Chest", "P,d,G,14,1,-192.4,-448.9,54.4,1000,0,255,0,Door", "L,14,5519,0,Big Key",
			"S,100,596,1,-192.4,-448.9,54.4,150,0,255,622,Goblin Engineer", "S,100,596,1,-59.6,-820.1,41.9,850,0,255,0,-", "S,100,596,2,-240.0,-500.0,49.4,1000,0,255,0,-" })
	elseif cmd == "INST" then
		list(cmd, req, "0", {})]==] .. source:sub(to + 1)
local first = assert(source:find('\nstep("the Map tab', 1, true), "addon_smoke_test.lua no longer has its Map tab step")
source = source:sub(1, first) .. [==[
CHECK({ step = step, tick = tick, methods = methods, find = find, tip = function () return table.concat(tipLines, "\n") end, errors = function () return errors end })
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
		return t.find(function (f) return f.__kind == "Button" and f:IsVisible() and (f.__text == text or (rawget(f, "__fs") and f.__fs.__text == text) or (rawget(f, "key") and rawget(f, "text") and f.text.__text == text)) end)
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
		if math.sqrt((x - x2) ^ 2 + (y - y2) ^ 2) > 60 then assert(at["1"][1] == x and at["1"][2] > y + 10 and at["1"][2] < y + 40, "the pin isn't straight over its spot") end
		pin("2").__scripts.OnClick(pin("2"))
		t.tick(1)
		assert(J.view.boss and pin("2").ring:IsShown() and view.facing == 2.1, "a click on a pin didn't pick the boss, or turned the map")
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
		-- each straight over its own spot, one over the other
		local view = model.mvView
		for i, p in ipairs({ { 0, 0, 0 }, { 0, 0, 0 }, { 0.01, 0, 0 } }) do
			local x, y = ModelViewLib.Place(model, p[1], p[2], p[3], models.camera)
			assert(math.abs(spots[i][1] - x) < 1e-6 and spots[i][2] >= y, "pin " .. i .. " left its spot")
		end
		for i = 1, 3 do
			for k = i + 1, 3 do
				local far = math.sqrt((spots[i][1] - spots[k][1]) ^ 2 + (spots[i][2] - spots[k][2]) ^ 2)
				assert(far > 14, "pins " .. i .. " and " .. k .. " are " .. far .. " apart")
				assert(math.abs(spots[i][2]) < 70, "a pin went far from its spot")
			end
		end
	end)

	t.step("poles: tall from the side, none from above, and a dot under every pin", function ()
		local model = theModel()
		local f, y = CreateFrame("Frame", nil, model.over), nil
		rawset(f, "SetPoint", function (_, _, _, _, _, to) y = to end)
		local function dots() local n = 0 t.find(function (p) if rawget(p, "lines") and p:IsVisible() then n = n + 1 end end) return n end
		local function rise(tilt)
			model.mvView.tilt = tilt
			model.ShowMap(36, { { f, { 0, 0, 0 } } })
			local _, spot = ModelViewLib.Place(model, 0, 0, 0, models.camera)
			return y - spot
		end
		assert(math.abs(rise(0) - 24) < 0.1 and dots() == 1, "from the side: " .. rise(0) .. ", " .. dots() .. " dots")
		assert(rise(157) == 0 and dots() == 0, "from above")
		model.mvView.tilt = 85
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
		assert(button("Reset") and button("+") and button("-"), "no zoom buttons on the map")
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
		-- one question without an answer doesn't end it
		local request, lost = J.Request, 0
		J.Request = function (cmd, fields, done, ...) if cmd == "DMP" and lost < 2 then lost = lost + 1 return done(nil, "timeout") end return request(cmd, fields, done, ...) end
		t.tick(3) t.tick(3) t.tick(3)
		J.Request = request
		assert(lost == 2 and arrow(), "the arrow is gone after a lost answer")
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
			-- its flat map has the same pins, on the picture, and places the player as the pins are placed
			local flat = assert(J.OUTSIDE_MAPS[id], "no flat map of " .. m.name)
			assert(#flat.doors == #m.doors and #flat.ways == #m.ways, m.name .. ": the flat map has other doors or ways")
			for name, list in pairs({ doors = m.doors, ways = m.ways, rares = m.rares or {} }) do
				for key, there in pairs(list) do
					local on, w = assert(flat[name][key], m.name .. ": no spot for " .. name .. " " .. key), flat.whole
					assert(on[1] == 1 and on[2] > 10 and on[2] < 992 and on[3] > 10 and on[3] < 658, m.name .. ": a pin off its picture")
					local x, y = w.ox + w.ux * there[1] + w.uy * there[2], w.oy + w.vx * there[1] + w.vy * there[2] - w.vz * there[3]
					assert(math.abs(x - on[2]) < 1.5 and math.abs(y - on[3]) < 1.5, m.name .. ": the player's place and the pins disagree")
				end
			end
			local picture = assert(io.open(dir .. "/Art/Instances/" .. id .. "_1.blp", "rb"), "no picture of " .. m.name)
			picture:close()
		end
		assert(count == 30, count .. " instances have a place outside")
	end)

	t.step("the place outside, flat and in 3D: its pins, its legend, the arrow, and back inside", function ()
		press("Flat")
		local inst = J.ctx.inst
		assert(inst.map == 36 and not button("Floors apart"), "not the Deadmines")
		press(button("Outside") and "Outside" or "Dungeon")
		local function picture() return t.find(function (f) return f.__kind == "Texture" and f:IsVisible() and type(f.__texture) == "string" and f.__texture:find("Instances\\10008_1$") end) end
		assert(picture() and not theModel(), "the flat place outside isn't shown")
		assert(button("3D") and button("Flat") and not button(">") and pin("D") and pin("W") and not pin("1"), "the wrong buttons or pins")
		press("3D")
		local model = theModel()
		assert(model and model.__model == "Interface\\TofuMaps\\Map10008.m2" and not picture(), "the place outside isn't shown in 3D")
		press("Flat")
		assert(picture(), "back to flat, still outside")
		press(button("Outside") and "Outside" or "Dungeon")
		assert(not picture() and pin("1"), "Map again didn't lead inside")
		press(button("Outside") and "Outside" or "Dungeon")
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
		assert(arrow(), "no arrow outside on the flat map")
		press("3D")
		t.tick(3)
		t.tick(1)
		assert(arrow() and theModel(), "no arrow outside in 3D")
		models[10008].boxes[2] = { 0, 1, 0, 1, 9000, 9001 }
		t.tick(3)
		t.tick(1)
		assert(not arrow(), "an arrow for a player beside the place")
		models[10008].world, models[10008].boxes[2] = world, nil
		models[10008].x, models[10008].y, models[10008].z = wx, wy, wz
		pin("D").__scripts.OnClick(pin("D"))
		t.tick(1)
		assert(theModel().__model:find("Map36") and pin("1"), "the own door didn't lead inside")
		press(button("Outside") and "Outside" or "Dungeon")
		assert(theModel().__model:find("Map10008"), "outside in 3D, as the inside was")
		J.Show({ boss = 6, tab = "map" })
		t.tick(1)
		assert(theModel().__model:find("Map36") and pin("2"), "a picked boss didn't lead inside")
		press("Flat")
		J.Show({ boss = false, tab = "map" })
		t.tick(1)
	end)

	local function icons(what)
		local list = {}
		while true do
			local b = t.find(function (f)
				for _, seen in ipairs(list) do if seen == f then return false end end
				return f.__kind == "Button" and rawget(f, "tip") and rawget(f, "ring") and f:IsVisible() and f.icon:IsShown() and f.icon.__texture:find(what, 1, true)
			end)
			if not b then return list end
			table.insert(list, b)
		end
	end
	local function hover(b) b.__scripts.OnEnter(b) return t.tip() end

	t.step("quest givers and quest mobs outside, flat and in 3D", function ()
		for _, way in ipairs({ "Flat", "3D" }) do
			J.Show({ boss = false, tab = "map" })
			t.tick(1)
			press(way)
			press("Outside")
			assert(#icons("AvailableQuestIcon") == 1 and chip("Quest Givers") and chip("Quest Mobs") and not chip("Vendors"), way .. ": the kinds outside")
			assert(#icons("Ability_DualWield") == 1 and hover(icons("Ability_DualWield")[1]):find("The Defias Brotherhood", 1, true), way .. ": the quest mob outside")
			press("Dungeon")
			assert(#icons("Ability_DualWield") == 0, way .. ": what is outside is on the map inside")
		end
		press("Flat")
	end)

	t.step("quest givers, vendors, and chests, flat and in 3D", function ()
		JournalDB.mapHidden = nil
		for _, way in ipairs({ "flat", "3D" }) do
			if way == "3D" then press("3D") else J.Show({ boss = false, tab = "map" }) t.tick(1) end
			assert((theModel() ~= nil) == (way == "3D"), "not " .. way)
			assert(chip("Quest Givers") and chip("Vendors") and chip("Chests"), way .. ": kinds are missing in the legend")
			assert(#icons("AvailableQuestIcon") == 1 and #icons("VendorGossipIcon") == 0 and #icons("INV_Box_02") == 0, way .. ": not quest givers alone at first")
			local said = hover(icons("AvailableQuestIcon")[1])
			assert(said:find("The Defias Brotherhood", 1, true) and said:find("1 more quest not", 1, true), way .. ": the giver says " .. said)
			for _, k in ipairs({ "Vendors", "Chests" }) do chip(k).__scripts.OnClick(chip(k)) end
			t.tick(0.1)
			local vendors, chests = icons("VendorGossipIcon"), icons("INV_Box_02")
			assert(#vendors == 1 and hover(vendors[1]):find("repairs"), way .. ": the vendor")
			assert(#chests == 2, way .. ": " .. #chests .. " pins for three chests, two of them together")
			local stack, alone = chests[1], chests[2]
			if not stack.others then stack, alone = alone, stack end
			assert(#stack.others == 1 and tostring(stack.count.__text) == "2" and hover(stack):find("Iron Chest x2", 1, true), way .. ": the pin for two says " .. hover(stack))
			assert(not alone.others and hover(alone):find("Holds a boss's loot", 1, true), way .. ": the boss's chest says " .. hover(alone))
			for _, k in ipairs({ "Vendors", "Chests" }) do chip(k).__scripts.OnClick(chip(k)) end
			assert(#icons("INV_Box_02") == 0 and JournalDB.mapHidden.chest, way .. ": not hidden again")
		end
		local b = icons("AvailableQuestIcon")[1]
		b.__scripts.OnClick(b)
		t.tick(1)
		assert(J.view.tab == "quests", "a click on a quest giver didn't open the quests")
		J.Show({ boss = false, tab = "overview" })
		t.tick(1)
	end)

	t.step("every place of a picked rare", function ()
		for _, way in ipairs({ "3D", "flat" }) do
			if way == "flat" then press("Flat") end
			J.Show({ boss = 100, tab = "map" })
			t.tick(1)
			local skulls = icons("Skull")
			assert(#skulls == 2 and skulls[1].ring:IsShown() and skulls[2].ring:IsShown(), way .. ": " .. #skulls .. " pins for two places")
			local said = hover(skulls[1]) .. hover(skulls[2])
			assert(said:find("In this place 15% of the time", 1, true) and said:find("In this place 85% of the time", 1, true) and said:find("Otherwise Goblin Engineer", 1, true), way .. ": the places say " .. said)
			J.Show({ boss = false, tab = "map" })
			t.tick(1)
			assert(#icons("Skull") == 0, way .. ": a rare the map's own data doesn't know keeps its pins")
		end
	end)

	-- The client multiplies a model's scale and its own camera by the frame's scale and the screen's shape, but a position by the frame's scale alone (0x95FBA0). Every spot has to lie under its pin whatever the screen, the zoom, the tilt, and the move.
	t.step("the model lies under its pins on every screen, at every zoom", function ()
		local width, height, L = UIParent.GetWidth, UIParent.GetHeight, ModelViewLib
		local fit, away = J.INSTANCE_MODELS.fit, J.INSTANCE_MODELS.camera
		for _, screen in ipairs({ { 1024, 768 }, { 1366, 768 }, { 1229, 768 }, { 1829, 768 } }) do
			UIParent.GetWidth, UIParent.GetHeight = function () return screen[1] end, function () return screen[2] end
			local m = CreateFrame("DressUpModel", nil, UIParent)
			for k, v in pairs({ GetLeft = 100, GetRight = 740, GetBottom = 100, GetTop = 520, GetEffectiveScale = 0.8 }) do m[k] = function () return v end end
			L.Wire(m)
			local scale, facing, at
			function m:SetModelScale(v) scale = v end
			function m:SetPosition(...) at = { ... } end
			function m:SetFacing(v) facing = v end
			L.Frame(m, "test", 0.262, { fit = fit, tilt = 85, zoom = 1.78 })
			local shape = screen[1] / screen[2]
			local frame, seen = 0.8, 0.8 / (0.6 * math.sqrt(1 + shape * shape))
			for _, view in ipairs({ { 1.78, 85, 0, 0 }, { 4.23, -5, -0.43, 0.02 }, { 6, 30, 1, -1 }, { 0.5, 120, 0.2, 0.3 } }) do
				m.mvView.zoom, m.mvView.tilt, m.mvView.x, m.mvView.y = unpack(view)
				L.Turn(m, 0.3)
				for _, p in ipairs({ { 0.07, 0.41, -0.011 }, { -0.61, -0.71, 0.021 }, { 0, 0, 0 } }) do
					local turns = math.floor(facing / (2 * math.pi) + 0.5)
					local turn, tilt = facing - turns * 2 * math.pi, turns * 0.01
					local x, y, z = p[1], p[2], p[3] + fit[1]
					x, y = x * math.cos(turn) - y * math.sin(turn), x * math.sin(turn) + y * math.cos(turn)
					x, z = x * math.cos(tilt) + z * math.sin(tilt), z * math.cos(tilt) - x * math.sin(tilt)
					local far = seen * away - (seen * scale * x + frame * at[1])
					local px, py, pinned = L.Place(m, p[1], p[2], p[3], away)
					if pinned then
						local f = 210 / math.tan(0.4 / math.sqrt(1 + (640 / 420) ^ 2)) / far
						local sx, sy = (seen * scale * y + frame * at[2]) * f, (seen * scale * z + frame * at[3] - seen * fit[2]) * f
						assert(math.abs(sx - px) < 0.5 and math.abs(sy - py) < 0.5, ("screen %dx%d, zoom %.2f: the spot is at %.1f, %.1f and its pin at %.1f, %.1f"):format(screen[1], screen[2], view[1], sx, sy, px, py))
					end
				end
			end
		end
		UIParent.GetWidth, UIParent.GetHeight = width, height
	end)

	t.step("floors: a place of a level's lift, and on the client's own maps the floor of the nearest boss", function ()
		assert(J.LiftInMapModel(230, 0, 0, 9999) == 0 and models[230].levels, "Blackrock Depths' levels")
		local m = models[230]
		for _, key in ipairs({ 0, 3, 4 }) do
			local p = m.bosses[key]
			assert(math.abs(J.LiftInMapModel(230, p[1] / m.scale + m.x, p[2] / m.scale + m.y, p[3] / m.scale + m.z) - (p[4] or 0)) < 1e-6, "boss " .. key .. " isn't lifted as in the data")
		end
		assert(J.PlaceOnFlatMap(631, -490, 2172, 539) == 3, "Deathbringer's Cache isn't on Deathbringer's Rise")
		assert(J.PlaceOnFlatMap(631, -57, 2195, 28) == 1, "Ormus isn't in the Lower Citadel")
		assert(J.PlaceOnFlatMap(595, 9999, 9999, 0) == nil, "a place off the picture")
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

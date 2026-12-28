-- The 3D map of an instance (CoreMapModel.lua, InstanceModelData.lua, and the button on the Map tab in TofuInstanceMap.lua), on the smoke test's stand-in for the game: the button only where there is a model, the pins on their places, and what shows when the client has no such file. Runs addon_smoke_test.lua with its own steps in place of the others. Run: lua tools/map_model_test.lua addon/Journal (Lua 5.3 or later); expected: map model test OK.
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
	function t.methods:GetRight() return 1060 end
	function t.methods:GetTop() return 670 end
	local function button(text)
		return t.find(function (f) return f.__kind == "Button" and f:IsVisible() and (f.__text == text or (rawget(f, "__fs") and f.__fs.__text == text)) end)
	end
	local function pin(text)
		return t.find(function (f) return f.__kind == "Button" and rawget(f, "tip") and rawget(f, "ring") and f:IsVisible() and f.text.__text == text end)
	end
	-- The stand-in's server knows no Ragefire Chasm, so its Deadmines (instance 6, map 36) borrow the model.
	local models = J.INSTANCE_MODELS

	t.step("a 3D button only where there is a model", function ()
		J.OpenInstance(6)
		J.Show({ boss = false, tab = "map" })
		t.tick(1)
		assert(not button("3D"), "a 3D button on the Deadmines")
		local own = models[389]
		models[36] = { file = own.file, ways = own.ways, bosses = { [3] = own.bosses[0], [6] = own.bosses[2] } } -- the stand-in's two bosses
		J.OpenInstance(18)
		t.tick(1)
		J.OpenInstance(6)
		J.Show({ boss = false, tab = "map" })
		t.tick(1)
		assert(button("3D") and pin("1"), "no 3D button, or no pins on the flat map")
	end)

	t.step("the 3D map: pins on their places, a picked boss, and back", function ()
		button("3D").__scripts.OnClick(button("3D"))
		t.tick(1)
		local model = t.find(function (f) return f.__kind == "DressUpModel" and f:IsVisible() and rawget(f, "ShowMap") end)
		assert(model and model.__model == "Interface\\TofuMaps\\Map389.m2", "the model isn't shown")
		for _, text in ipairs({ "1", "2", "E" }) do assert(pin(text), "no pin " .. text) end
		-- drawn from the model file with the client's own steps (scale, turn, tilt, move, camera)
		local view = model.mvView
		view.zoom, view.tilt, view.facing, view.x, view.y = 1, 85, 0.55, 0, 0
		local x, y = ModelViewLib.Place(model, 0, 0, 0, J.INSTANCE_MODELS.camera)
		assert(math.abs(x) < 1e-9 and math.abs(y) < 1e-9, "the middle isn't in the middle")
		x, y = ModelViewLib.Place(model, -0.6593, 0.4723, 0.0100, J.INSTANCE_MODELS.camera)
		assert(math.abs(x - 14.955) < 0.05 and math.abs(y - 158.300) < 0.05, "Jergosh's place isn't where the model file has it: " .. x .. ", " .. y)
		local at = J.INSTANCE_MODELS[389].bosses[0]
		local px, py
		local setPoint = pin("1").SetPoint
		rawset(pin("1"), "SetPoint", function (self, point, to, corner, ox, oy) px, py = ox, oy setPoint(self, point, to, corner, ox, oy) end)
		view.facing = 2.1
		t.tick(0.1)
		x, y = ModelViewLib.Place(model, at[1], at[2], at[3], J.INSTANCE_MODELS.camera)
		assert(px == x and py == y, "the pin didn't turn with the map")
		pin("2").__scripts.OnClick(pin("2"))
		t.tick(1)
		assert(J.view.boss and J.view.tab == "map" and pin("2").ring:IsShown() and view.facing == 2.1, "a click on a pin didn't pick the boss, or turned the map")
		button("Flat").__scripts.OnClick(button("Flat"))
		assert(not model:IsVisible() and pin("1") and button("3D"), "no way back to the flat map")
	end)

	t.step("a client without the file", function ()
		missing = true
		button("3D").__scripts.OnClick(button("3D"))
		t.tick(1)
		assert(t.find(function (f) return f.__kind == "FontString" and f:IsVisible() and (f.__text or ""):find("3D map isn't installed") end), "no line that says so")
		assert(not pin("1"), "pins with no map under them")
	end)

	assert(t.errors() == 0, t.errors() .. " error(s)")
	print("map model test OK")
end

assert(load(source, "@tools/addon_smoke_test.lua"))()

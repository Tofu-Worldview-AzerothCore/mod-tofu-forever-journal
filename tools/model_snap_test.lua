-- No visible snap in the Journal's model viewer (CoreModelViewer.lua): a creature is framed in the call that gets its file, and a model with a camera of its own stays unseen until the client has copied it. Runs addon_smoke_test.lua with its own steps in place of the others. Run: lua tools/model_snap_test.lua addon/Journal (Lua 5.3 or later); expected: model snap test OK.
local dir = arg and arg[1] or "addon/Journal"
arg = { dir }
local file = assert(io.open("tools/addon_smoke_test.lua"))
local source = file:read("*a")
file:close()
local first = assert(source:find('\nstep("raids tab', 1, true), "addon_smoke_test.lua no longer has its raids step")
source = source:sub(1, first) .. [==[
CHECK({ step = step, tick = tick, methods = methods, errors = function () return errors end })
]==]

date = os.date

function CHECK(t)
	local J = Journal
	local known, loads = {}, 0
	-- As the client: no model file until it has the creature's record.
	function t.methods:GetModel() local c = rawget(self, "__creature") return c and known[c] and "x.m2" or "" end
	local setCreature = t.methods.SetCreature
	function t.methods:SetCreature(entry) loads = loads + 1 return setCreature(self, entry) end
	function t.methods:SetAlpha(alpha) self.__alpha = alpha end
	function t.methods:GetFacing() return self.__facing or 0 end
	function t.methods:GetLeft() return 100 end
	function t.methods:GetBottom() return 50 end
	function t.methods:GetRight() return 400 end
	function t.methods:GetTop() return 350 end
	function UIParent:GetWidth() return 1024 end
	function UIParent:GetHeight() return 768 end
	-- 100 has the fixed camera, 200 a camera of its own.
	ModelViewLib.LoadFits({ { 1, 1, 2, 2, "100", true }, { 1, 1, 2, 2, "200", false, 5, 1, 2 } }, {})
	local host = CreateFrame("Frame", nil, UIParent)
	local function model() local m = J.CreateModelView(host) m:SetWidth(300) m:SetHeight(300) return m end
	local function alpha(m) return m.__alpha or 1 end
	-- The client's copy: facing 0, then the script.
	local function copy(m) local facing = m.__facing m.__facing = 0 m.__scripts.OnUpdateModel(m) return facing end

	t.step("a record the client lacks: framed by the retry that gets it", function ()
		local m = model()
		J.ShowCreature(m, 100)
		assert(m.status:GetText() == "Loading..." and not m.mvEntry, "framed with nothing there")
		known[100] = true
		local before = loads
		t.tick(0.1)
		assert(m.mvEntry == 100 and m.status:GetText() == "", "the model waits for another tick after it loaded")
		assert(loads == before or loads == before + 1, "loaded again and again")
		assert(alpha(m) == 1, "a fixed camera needs no holding")
	end)

	t.step("a camera of its own, copied later: unseen until the view is back", function ()
		local m = model()
		known[200] = true
		J.ShowCreature(m, 200)
		assert(alpha(m) == 0, "the neutral view would show")
		m:SetAlpha(0.6)
		assert(alpha(m) == 0, "a page's alpha shows it early")
		t.tick(0.5)
		assert(alpha(m) == 0, "shown before the copy")
		copy(m)
		assert(alpha(m) == 0, "shown while the camera is copied")
		t.tick(0.1)
		assert(alpha(m) == 0.6 and m.mvView and m.__facing ~= 0, "not shown with its view after the copy")
	end)

	t.step("a camera of its own, copied inside SetCreature: never held", function ()
		local m = model()
		local plain = t.methods.SetCreature
		function m:SetCreature(entry) plain(self, entry) copy(self) end
		J.ShowCreature(m, 200)
		assert(alpha(m) == 1 and m.mvEntry == 200, "held with nothing left to copy")
	end)

	t.step("a late copy the fit knows nothing of: the player, a weapon, an unlisted creature", function ()
		local m = model()
		J.ShowPlayer(m, "gear")
		assert(alpha(m) == 1, "the player is held with no copy")
		copy(m)
		assert(alpha(m) == 0, "the neutral view would show")
		t.tick(0.1)
		assert(alpha(m) == 1 and m.mvView and m.__facing ~= 0, "not shown with its view after the copy")
	end)

	t.step("a camera that is never reported holds a model once", function ()
		local m = model()
		J.ShowCreature(m, 200)
		t.tick(2)
		assert(alpha(m) == 1, "unseen for too long")
		J.ShowCreature(m, 200, true)
		assert(alpha(m) == 1, "a padlock hid it again")
	end)

	t.step("never left unseen", function ()
		local m = model()
		J.ShowCreature(m, 200)
		t.tick(2)
		assert(alpha(m) == 1, "no copy call: unseen for good")
		J.ShowCreature(m, 100)
		J.ShowCreature(m, 200)
		J.ShowCreature(m, 100)
		assert(alpha(m) == 1, "the next creature stays unseen")
		J.ShowCreature(m, 200)
		J.ShowCreature(m, nil)
		assert(alpha(m) == 1, "a cleared viewer stays unseen")
		J.ShowCreature(m, 200)
		m.__scripts.OnHide(m)
		assert(alpha(m) == 1, "a hidden viewer stays unseen")
		J.ShowCreature(m, 200)
		J.ShowPlayer(m, "gear")
		assert(alpha(m) == 1, "the player is unseen")
	end)

	t.step("a creature that never comes", function ()
		local m = model()
		J.ShowCreature(m, 999999)
		for _ = 1, 100 do t.tick(0.1) end
		assert(m.status:GetText() == "Loading...", "given up before 12 seconds")
		for _ = 1, 30 do t.tick(0.1) end
		assert(m.status:GetText() == "No preview available", "no line for a creature that never came")
	end)

	assert(t.errors() == 0, "errors above")
	print("model snap test OK")
end

assert(load(source, "addon_smoke_test"))()

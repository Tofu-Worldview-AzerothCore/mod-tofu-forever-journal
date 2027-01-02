-- The Journal's one model viewer (J.CreateModelView, J.ShowCreature, and J.ShowPlayer in CoreModelViewer.lua, ModelView.lua), on the smoke test's stand-in for the game: the frame type, the buttons and when they show, the "Loading..." and "No preview available" lines, the fit to the frame, the view that starts over with every model, the player's character, and the options. Runs addon_smoke_test.lua with its own steps in place of the others. Run: lua tools/model_view_test.lua addon/Journal (Lua 5.3 or later); expected: model view test OK.
local dir = arg and arg[1] or "addon/Journal"
arg = { dir }
local file = assert(io.open("tools/addon_smoke_test.lua"))
local source = file:read("*a")
file:close()
local first = assert(source:find('\nstep("raids tab', 1, true), "addon_smoke_test.lua no longer has its raids step")
source = source:sub(1, first) .. [==[
CHECK({ step = step, tick = tick, methods = methods, down = buttonsDown, errors = function () return errors end })
]==]

date = os.date

function CHECK(t)
	local J = Journal
	local over = true
	local focus
	function GetMouseFocus() return focus end
	function t.methods:IsMouseOver() return over end
	local getModel = t.methods.GetModel
	function t.methods:GetModel() return rawget(self, "__creature") == 999999 and "" or getModel(self) end
	local units, worn = 0, 0
	function t.methods:SetUnit(unit) assert(unit == "player") units = units + 1 self.__scaleAtLoad = self.__scale end
	-- As the client: a model frame's GetWidth is the loaded model's, its edges are the frame's.
	local realWidth, realHeight = t.methods.GetWidth, t.methods.GetHeight
	function t.methods:GetLeft() return 100 end
	function t.methods:GetBottom() return 50 end
	function t.methods:GetRight() return 100 + (realWidth(self) or 0) end
	function t.methods:GetTop() return 50 + (realHeight(self) or 0) end
	function t.methods:GetWidth() return self.__kind == "DressUpModel" and 12850 or realWidth(self) end
	function t.methods:GetFacing() return self.__facing or 0 end
	function UIParent:GetWidth() return 1024 end
	function UIParent:GetHeight() return 768 end
	local host = CreateFrame("Frame", nil, UIParent)
	local function run(b, script, ...) b.__scripts[script](b, ...) end
	-- With no list, a square frame shows a creature at scale 1.
	local file = ModelViewLib.LoadFits
	file({}, {})
	local create = J.CreateModelView
	local function CreateModelView(...)
		local m = create(...)
		m:SetWidth(300) m:SetHeight(300)
		return m
	end

	t.step("a creature: loading, buttons, and a view that starts over", function ()
		local m = CreateModelView(host)
		assert(m.__kind == "DressUpModel", "a PlayerModel draws race-built creatures white")
		focus = m
		J.SetTooltip(m, "a page's own hover")
		J.ShowCreature(m, 999999)
		assert(m.status:GetText() == "Loading...", "no loading line")
		run(m.over, "OnUpdate", 0.1)
		assert(not m.bar:IsShown(), "buttons with nothing to turn")
		for _ = 1, 40 do t.tick(0.4) end
		assert(m.status:GetText() == "No preview available", "no line for a creature that never came: " .. tostring(m.status:GetText()))
		J.ShowCreature(m, 308)
		t.tick(1)
		assert(m.status:GetText() == "", "the line stayed over a drawn creature")
		run(m.over, "OnUpdate", 0.1)
		assert(m.bar:IsShown(), "no buttons under the mouse")
		assert(m.over:GetFrameLevel() > m:GetFrameLevel(), "buttons under the model")
		local b = m.bar.buttons
		local facing = m.__facing
		t.down.LeftButton = true
		run(b[2], "OnMouseDown")
		run(m.bar, "OnUpdate", 0.1)
		assert(m.__facing > facing, "Turn right doesn't turn")
		t.down.LeftButton = nil
		facing = m.__facing
		run(m.bar, "OnUpdate", 0.1)
		assert(m.__facing == facing and not m.bar.turning, "it turns on after the button is let go")
		run(b[3], "OnClick")
		assert(m.__scale < 1, "Zoom out")
		local zoomed = m.__scale
		J.ShowCreature(m, 7385)
		t.tick(1)
		assert(m.__scale == 1 and m.__scaleAtLoad == 1, "the next creature took the zoom over")
		J.ShowCreature(m, 308)
		t.tick(1)
		assert(m.__scale == 1, "it kept the zoom of the last time")
		run(b[4], "OnClick")
		assert(m.__scale > 1 and zoomed < 1, "Zoom in")
		J.ShowCreature(m, 308, true)
		assert(m.__scale > 1, "a padlock on the same creature reset its view")
		run(b[5], "OnClick")
		assert(m.__scale == 1, "Reset")
		over = false
		run(m.bar, "OnUpdate", 0.1)
		assert(not m.bar:IsShown(), "the buttons stay when the mouse leaves")
		over = true
	end)

	t.step("the player's character", function ()
		local m = CreateModelView(host, { backdrop = false })
		assert(not m.backdrop, "a backdrop where the page has its own")
		local l, r, t, b = CreateModelView(host, "panel").backdrop:GetTexCoord()
		if l then assert(l >= 0.03 and r <= 0.6 and t >= 0.05 and b <= 0.95, "the paper's dark border shows") end
		J.ShowPlayer(m, "gear", function () worn = worn + 1 end)
		assert(units == 1 and worn == 1, "not loaded once: " .. units .. ", " .. worn)
		run(m, "OnMouseWheel", 1)
		assert(m.__scale > 1, "no zoom on it")
		run(m, "OnHide")
		run(m, "OnShow")
		assert(units == 2 and worn == 2 and m.__scaleAtLoad == 1 and m.__scale == 1, "shown again, it isn't loaded, dressed, and framed")
		J.ShowPlayer(m, "item:1", nil, 3)
		run(m, "OnMouseWheel", 1)
		run(m, "OnMouseDown", "MiddleButton")
		assert(m.__facing == 3, "its own start angle is lost")
		J.ShowCreature(m, 308)
		run(m, "OnShow")
		assert(m.__creature == 308 and not m.playerKey and units == 3, "the character comes back over a creature")
	end)

	t.step("a stand holds a weapon in each hand, whatever the client's next hand is", function ()
		-- TryOn as the client has it (Wow.exe 0x5980D0): kinds by their inventory type, two lanes, and one "next hand" for all frames. grip: Titan's Grip.
		local info, next, grip = GetItemInfo, "main", false
		local kinds = { [1] = "INVTYPE_WEAPON", [2] = "INVTYPE_WEAPON", [3] = "INVTYPE_WEAPONMAINHAND", [4] = "INVTYPE_WEAPONOFFHAND", [5] = "INVTYPE_2HWEAPON", [6] = "INVTYPE_2HWEAPON", [7] = "INVTYPE_HOLDABLE", [2362] = "INVTYPE_SHIELD", [9] = "INVTYPE_HEAD" }
		local unknown
		GetItemInfo = function (id) id = tonumber(id) or tonumber(tostring(id):match("item:(%d+)")) if kinds[id] and id ~= unknown then return "Item", "item:" .. id, 1, 1, 1, "", "", 1, kinds[id] end end
		local m = J.CreateStand(host, "scene")
		local hands, head
		function m:Undress() hands, head = {}, nil end
		function m:TryOn(link)
			local id = tonumber(link:match("item:(%d+)"))
			local kind = kinds[id]
			if kind == "INVTYPE_HEAD" then head = id return end
			local lane
			local held = hands.main and kinds[hands.main]
			if kind == "INVTYPE_WEAPON" and not (held and held ~= "INVTYPE_SHIELD") then lane = "main"
			elseif kind == "INVTYPE_WEAPON" or kind == "INVTYPE_2HWEAPON" and grip then lane, next = next, next == "main" and "off" or "main"
			else lane, next = (kind == "INVTYPE_2HWEAPON" or kind == "INVTYPE_WEAPONMAINHAND") and "main" or "off", "main" end
			hands[lane] = id
		end
		hands = {}
		for _, pair in ipairs({ { 1, 2 }, { 3, 1 }, { 1, 4 }, { 1, 2362 }, { 3, 7 }, { 5, 6, true }, { 5, 1, true }, { 1, 5, true }, { 3, 5, true }, { 5, 2362, true } }) do
			grip = pair[3]
			for _, start in ipairs({ "main", "off" }) do
				next = start
				for try = 1, 3 do
					m.Wear("hands" .. try, { 9 }, nil, pair[1], pair[2])
					assert(hands.main == pair[1] and hands.off == pair[2] and head == 9, ("%d and %d, next %s, try %d: %s and %s"):format(pair[1], pair[2], start, try, tostring(hands.main), tostring(hands.off)))
				end
			end
		end
		grip, unknown = false, 2362
		m.Wear("wait", {}, nil, 1, 2)
		assert(hands.main == 1 and not hands.off, "the off hand doesn't wait for what the client doesn't know")
		unknown = nil
		m.Wear("wait", {}, nil, 1, 2)
		assert(hands.main == 1 and hands.off == 2, "the off hand doesn't come once it is known")
		GetItemInfo = info
	end)

	t.step("the camera's copy: neutral for it, whenever it comes, and the view back after", function ()
		local m = CreateModelView(host)
		J.ShowCreature(m, 308)
		run(m, "OnMouseWheel", 1)
		local scale, y, facing = m.__scale, m.__y, m.__facing
		run(m, "OnUpdateModel")
		assert(m.__scale == scale, "an ordinary draw resets the view")
		t.tick(3)
		m.__facing = 0
		run(m, "OnUpdateModel")
		assert(m.__scale == 1 and m.__y == 0, "the camera is copied with the view on")
		m.__facing = facing
		t.tick(0.1)
		assert(m.__scale == scale and m.__y == y and m.__facing == facing, "the view didn't come back")
		m.mvView.facing = 0
		ModelViewLib.Zoom(m, 1)
		assert(m.__facing ~= 0, "a view faces exactly 0, which stands for the copy")
	end)

	t.step("a left drag turns and tilts, about the middle", function ()
		local m = CreateModelView(host)
		J.ShowCreature(m, 308)
		t.tick(2)
		local x, y, depth = 0, 0, 0
		local cursor, place = GetCursorPosition, m.SetPosition
		function GetCursorPosition() return x, y end
		function m:SetPosition(d, ...) depth = d return place(self, d, ...) end
		local function drag(dx, dy)
			run(m, "OnMouseDown", "LeftButton")
			t.down.LeftButton = true
			x, y = x + dx, y + dy
			t.tick(0.1)
			t.down.LeftButton = nil
			run(m, "OnMouseUp", "LeftButton")
		end
		local upright, turn = m.__y, 2 * math.pi
		local function tilt() return math.floor(m.__facing / turn + 0.5) end
		assert(tilt() == 0 and depth == 0, "a model starts tilted")
		drag(600, 0)
		assert(tilt() == 0 and math.abs(m.__facing) <= math.pi, "turning around tilts it: " .. m.__facing)
		drag(0, -50)
		assert(tilt() == 60 and depth < 0 and m.__y > upright, "a drag down doesn't bring the top to the viewer: " .. tilt())
		drag(0, 5000)
		assert(tilt() == -157 and depth > 0, "tilted past straight up: " .. tilt())
		run(m, "OnMouseDown", "MiddleButton")
		assert(tilt() == 0 and math.abs(depth) < 1e-9 and math.abs(m.__y - upright) < 1e-9, "a middle click leaves it tilted")
		GetCursorPosition = cursor
	end)

	t.step("the fit", function ()
		local m = CreateModelView(host)
		local function near(a, b) return math.abs(a - b) < 0.01 end
		local rows = { { 2, 1.5, 0.5, 1, "11 12" }, { 4, nil, nil, nil, "13" }, { 2, 1.5, 0.5, 1, "14", true } }
		ModelViewLib.LoadFits(rows, {})
		local function show(entry, w, h)
			m:SetWidth(w) m:SetHeight(h)
			ModelViewLib.BeforeLoad(m)
			ModelViewLib.Frame(m, entry)
			return m.__scale, m.__y
		end
		-- As wide as a square frame shows: the width decides, and its middle comes to where the camera looks.
		local s, y = show(12, 300, 300)
		assert(near(s, 0.92) and near(y, 1.5 - s * 2), "square: " .. s .. ", " .. y)
		-- Twice as wide a frame shows less from top to bottom, and the model still takes no more than the frame.
		s = show(12, 600, 300)
		local tall = math.tan(0.4 / math.sqrt(5)) / math.tan(0.4 / math.sqrt(2))
		assert(near(s, 0.92 * math.min(tall / 0.5, 2 * tall / 1)), "wide: " .. s)
		-- An unknown camera: the square its maker framed stays in view, in a wide and in a narrow frame.
		s, y = show(13, 600, 300)
		assert(near(s, tall) and near(y, 4 - s * 4), "unknown, wide: " .. s .. ", " .. y)
		assert(show(13, 150, 300) < 1, "unknown, narrow")
		assert(near(show(99, 300, 300), 1), "one not listed")
		-- The fixed camera: 0.9 of a yard on a 4:3 screen at that effective scale.
		function m:GetEffectiveScale() return 0.9 end
		s, y = show(14, 300, 300)
		assert(near(s, 0.92 / 0.9) and near(y, (1.5 - 0.92 * 2) / 0.9), "fixed camera: " .. s .. ", " .. y)
		m.GetEffectiveScale = nil
		show(99, 300, 300)
		for _ = 1, 60 do run(m, "OnMouseWheel", 1) end
		assert(near(m.__scale, 6), "no end to zooming in: " .. m.__scale)
		for _ = 1, 60 do run(m, "OnMouseWheel", -1) end
		assert(near(m.__scale, 0.2), "no end to zooming out: " .. m.__scale)
		-- The file's own list: a small pet's middle is low, a tall one's high, and the character has its race's.
		ModelViewLib.version = 0
		dofile(dir .. "/ModelView.lua")
		local function middle(entry) show(entry, 300, 300) return m.mvFit[1] end
		assert(middle(2442) > 0 and middle(12435) > middle(4075), "the list doesn't load: " .. middle(12435) .. ", " .. middle(4075))
		-- No size in the client's table: the Swift Spectral Gryphon and Mal'Ganis have one all the same.
		for _, entry in ipairs({ 29767, 26533 }) do assert(middle(entry) > 1.5 and m.mvFit[3], "no size for " .. entry) end
		function UnitRace() return "Tauren", "Tauren" end
		function UnitSex() return 3 end
		assert(middle("gear") == 1.11 and m.mvFit[3], "the character's own height: " .. middle("gear"))
	end)

	t.step("a fixed camera that looks up steeply, and one that looks under the ground", function ()
		local m = CreateModelView(host)
		ModelViewLib.LoadFits({ { 3, 12, 1.5, 1.5, "21", true }, { 0.4, -0.5, 0.4, 0.6, "22", true } }, {})
		local function tilt(entry)
			ModelViewLib.BeforeLoad(m)
			ModelViewLib.Frame(m, entry)
			return math.floor(m.__facing / (2 * math.pi) + 0.5) * 0.01
		end
		assert(math.abs(tilt(21) - math.atan((12 - 2.4167) / 5.5556)) < 0.01, "it is seen from below: " .. tilt(21))
		assert(tilt(22) == 0 and m.__y < -0.5, "a small one is leaned, or not brought down to where the camera looks: " .. m.__y)
	end)

	t.step("a fixed camera that looks to one side, and a middle that isn't over the feet: in the middle of the frame, turned too", function ()
		-- The Ram's row: its middle 0.343 yards before its feet, and the camera looks 0.822 to its right.
		local fit = { 1.26, 1.851, 1.469, 1.714, "2098", true, x = 0.343, y = 0.1, side = -0.822 }
		ModelViewLib.LoadFits({ fit }, {})
		local m = CreateModelView(host)
		function m:GetEffectiveScale() return 0.9 end
		local yard = 0.9 / (0.6 * math.sqrt(1 + (1024 / 768) ^ 2))
		local forward, right, up
		function m:SetPosition(d, x, y) forward, right, up = d * yard, x * yard, y * yard self.__y = y end
		ModelViewLib.BeforeLoad(m)
		ModelViewLib.Frame(m, 2098)
		-- How far off the camera's line of sight, from (5.5556, 0) through (0, -0.822), its middle is.
		local function off()
			local turn = (m.__facing + math.pi) % (2 * math.pi) - math.pi
			local tilt = math.floor(m.__facing / (2 * math.pi) + 0.5) * 0.01
			local s = m.__scale * yard
			local x, y = s * (fit.x * math.cos(turn) - fit.y * math.sin(turn)), s * (fit.x * math.sin(turn) + fit.y * math.cos(turn))
			local high = s * fit[1]
			return right + y - fit.side * (1 - (forward + x) / 5.5556), up + high * math.cos(tilt) - x * math.sin(tilt)
		end
		local side, height = off()
		assert(math.abs(side) < 0.06 and math.abs(height - 1.851) < 1e-6, "it starts off to the side: " .. side .. ", " .. height)
		for _ = 1, 4 do
			ModelViewLib.Turn(m, 1.3)
			side = off()
			assert(math.abs(side) < 0.06, "turned, it swings out: " .. side)
		end
		m.mvView.tilt = 60
		ModelViewLib.Turn(m, 0)
		side, height = off()
		assert(math.abs(side) < 0.12 and math.abs(height - 1.851) < 1e-6, "tilted, its middle moves: " .. side .. ", " .. height)
	end)

	t.step("the light of a locked one, and of a locked ghost", function ()
		local m = CreateModelView(host)
		local function light(entry, locked)
			J.ShowCreature(m, entry, locked)
			t.tick(1)
			return m.__ambient
		end
		assert(light(308, false) == 0.7 and light(308, true) == 0.3, "a locked creature isn't dimmed")
		assert(light(29767, true) == 0.7 and m.lockLayer:IsShown(), "the Swift Spectral Gryphon is dimmed, or has no padlock")
		assert(light(308, true) == 0.3, "the full light stays for the next one")
	end)

	t.step("a giant seen from the fixed camera: set back, not made small, and upright", function ()
		local m = CreateModelView(host)
		ModelViewLib.LoadFits({ { 5.871, 4.661, 5.871, 10.868, "18728", true } }, {})
		function m:GetEffectiveScale() return 0.9 end
		local yard = 0.9 / (0.6 * math.sqrt(1 + (1024 / 768) ^ 2))
		local forward, right, up
		function m:SetPosition(d, x, y) forward, right, up = d * yard, x * yard, y * yard self.__y = y end
		-- Where a height of the model is in the frame, in pixels from its middle to the right and up, through the client's own camera: at (5.5556, 0, 2.4167), looking at (0, 0, 4.661), with half an angle of 0.25 / sqrt(2) in a square frame.
		local function seen(height)
			local scale, tilt = m.__scale * yard, math.floor(m.__facing / (2 * math.pi) + 0.5) * 0.01
			local x, z = forward + scale * height * math.sin(tilt) - 5.5556, up + scale * height * math.cos(tilt) - 2.4167
			local angle = math.atan((4.661 - 2.4167) / 5.5556)
			local away = -x * math.cos(angle) + z * math.sin(angle)
			local pixels = 150 / math.tan(0.25 / math.sqrt(2)) / away
			return right * pixels, (x * math.sin(angle) + z * math.cos(angle)) * pixels, away
		end
		m:SetWidth(300) m:SetHeight(300)
		ModelViewLib.BeforeLoad(m)
		ModelViewLib.Frame(m, 18728)
		local x, y, away = seen(5.871)
		assert(math.abs(m.__scale * yard - 1) < 1e-6, "it is made smaller: " .. m.__scale * yard)
		assert(math.abs(x) < 0.01 and math.abs(y) < 0.6 and away > 60 and away < 80, "its middle isn't in the middle: " .. x .. ", " .. y .. ", " .. away)
		local _, top = seen(11.742)
		local _, feet = seen(0)
		assert(top > 50 and top < 150 and feet < -50 and feet > -150 and math.abs(top + feet) < 3, "head and feet: " .. top .. ", " .. feet)
		for _ = 1, 5 do run(m, "OnMouseWheel", 1) end
		local _, closer = seen(11.742)
		assert(math.abs(closer / top - 1.15 ^ 5) < 0.05, "the wheel: " .. closer / top)
		for _ = 1, 40 do run(m, "OnMouseWheel", 1) end
		assert(m.__scale * yard < 1.0001 and select(3, seen(5.871)) > 6, "zoomed in, the camera is in it")
		run(m, "OnMouseDown", "MiddleButton")
		-- A right drag moves it about as far as the mouse goes.
		local cx, cy = 0, 0
		local cursor = GetCursorPosition
		function GetCursorPosition() return cx, cy end
		run(m, "OnMouseDown", "RightButton")
		t.down.RightButton = true
		cx, cy = 36, 27 -- pixels of the screen, 40 and 30 of the frame
		t.tick(0.1)
		t.down.RightButton = nil
		GetCursorPosition = cursor
		x, y = seen(5.871)
		assert(x > 32 and x < 48 and y > 24 and y < 37, "a right drag of 40, 30 moves it by " .. x .. ", " .. y)
	end)

	t.step("a camera far off: the model comes closer, and looks as when it is enlarged where it is", function ()
		-- Hakkar the Soulflayer's: 38.4 yards before the feet and 1.94 up, looking at 4.661 over them.
		local function place(near)
			ModelViewLib.LoadFits({ { 1.26, 4.661, 0.146, 0.215, "308", false, near and 38.4 or nil, near and 1.94 or nil, near and 1.5 or nil } }, {})
			local m = CreateModelView(host)
			local depth
			local set = m.SetPosition
			function m:SetPosition(d, ...) depth = d return set(self, d, ...) end
			J.ShowCreature(m, 308)
			t.tick(2)
			ModelViewLib.Zoom(m, 2)
			m.mvView.x, m.mvView.y = 1.5, -0.7
			ModelViewLib.Turn(m, 0.1)
			-- a point 3 yards over the feet and 1 to the side: how far to the side and up it is seen, and how far off
			local x, y, z = depth, m.__x + m.__scale, m.__y + 3 * m.__scale
			return y / (38.4 - x), (z - 1.94) / (38.4 - x), 38.4 - x, m.__scale
		end
		local side, up, off, scale = place(false)
		local side2, up2, off2, scale2 = place(true)
		assert(math.abs(side - side2) < 1e-6 and math.abs(up - up2) < 1e-6, "it is seen elsewhere: " .. side .. ", " .. up .. " and " .. side2 .. ", " .. up2)
		assert(scale > 4 and scale2 <= 1 and scale2 > 0.5 and off == 38.4 and off2 > 4 and off2 < 9, "it isn't closer at its own size: " .. scale2 .. ", " .. off2)
		ModelViewLib.LoadFits({}, {})
	end)

	t.step("a file's own camera beside its model: the model stays on its line of sight, closer too", function ()
		-- Hakkar's: 5.07 yards to its right. camy: one that also looks across, at an angle.
		for _, camy in ipairs({ false, -6 }) do
			ModelViewLib.LoadFits({ { 1.26, 4.661, 0.146, 0.215, "308", false, 38.4, 1.94, 2.518, side = -5.07, camy = camy or nil } }, {})
			local m = CreateModelView(host)
			local depth, across
			local set = m.SetPosition
			function m:SetPosition(d, r, u) depth, across = d, r return set(self, d, r, u) end
			J.ShowCreature(m, 308)
			t.tick(2)
			local eye = camy or -5.07
			-- Seen from the camera, the model is where -5.07 over the feet was: the same share sideways per yard of distance.
			local shape = UIParent:GetWidth() / UIParent:GetHeight()
			local move = 1 / (0.6 * math.sqrt(1 + shape * shape))
			local got = (across / move - eye) / (38.4 - depth / move)
			assert(math.abs(got - (-5.07 - eye) / 38.4) < 1e-6, "beside the line of sight: " .. got)
		end
		ModelViewLib.LoadFits({}, {})
	end)

	t.step("no model reaches past the far end of its file's own camera", function ()
		local shape = UIParent:GetWidth() / UIParent:GetHeight()
		-- Great wasp: blue, a far one that fills its frame at about its own size; a near one; and Mounts' widest wings.
		for _, fit in ipairs({ { 7.396, 3.996, 0.681, 0.794, "28086", false, 38.1, 2.9, 8.64 }, { 1.36, 1.166, 0.857, 0.463, "28086", false, 7, 1.5, 2 }, { 3.2, 2.9, 0.3, 0.4, "28086", false, 28.3, 3.1, 12 } }) do
			ModelViewLib.LoadFits({ fit }, {})
			local m = CreateModelView(host)
			local depth
			local set = m.SetPosition
			function m:SetPosition(d, ...) depth = d return set(self, d, ...) end
			J.ShowCreature(m, 28086)
			t.tick(2)
			local yard = m:GetEffectiveScale() / (0.6 * math.sqrt(1 + shape * shape))
			for step = -4, 12 do
				local back = (fit[7] - depth + m.__scale * fit[9]) * yard
				assert(back < 27.78, "its back is " .. back .. " yards off, zoomed " .. step)
				ModelViewLib.Zoom(m, 1)
			end
		end
		ModelViewLib.LoadFits({}, {})
	end)

	t.step("the options", function ()
		local m = CreateModelView(host, { wheel = false, raise = 20 })
		assert(m:GetFrameLevel() == host:GetFrameLevel() + 21 and m.backdrop:GetFrameLevel() == host:GetFrameLevel() + 20, "raise")
		run(m, "OnHide")
		assert(not m.backdrop:IsShown() and not m.over:IsShown(), "its backdrop or buttons stay when it hides")
	end)

	t.step("no page makes a model frame of its own", function ()
		for line in io.lines(dir .. "/Journal.toc") do
			local name = line:match("^(%S+%.lua)")
			if name then
				local f = assert(io.open(dir .. "/" .. name))
				local text = f:read("*a")
				f:close()
				assert(not text:find('CreateFrame("PlayerModel"', 1, true), name .. " makes a PlayerModel")
				assert(name == "CoreModelViewer.lua" or not text:find('CreateFrame("DressUpModel"', 1, true), name .. " makes a model frame without J.CreateModelView")
			end
		end
	end)

	assert(t.errors() == 0, t.errors() .. " error(s)")
	print("model view test OK")
end

local chunk = assert(load(source, "@tools/addon_smoke_test.lua"))
chunk()

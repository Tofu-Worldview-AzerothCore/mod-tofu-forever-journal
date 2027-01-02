-- The Journal's core: the pin of every map with numbers or letters on it, and an instance, or a place of the world that leads to some, as a 3D model with pins, in the viewer every page uses (CoreModelViewer.lua). The models are ours, made by tools/build_map_model.py and shipped in patch-j by the client patches (Interface\TofuMaps); that tool also writes InstanceModelData.lua, which says where everything is in them.

local J = Journal

local TILT = 85   -- the view it starts from, in ModelView's steps; the facing and the zoom are the map's own
local LOADS = { 0.1, 0.4, 1.2 } -- seconds after a map was set until it is set again (J.CreateMapModel)
local SPREAD = 19 -- two pins are at least this far apart
local POLE, POLE_MOST = 24, 130 -- how high a pin stands over its spot, seen from the side, and how high others can push it

-- Where a place of the world is in a model (by the instance's map, or from 10001 on a place outside): { x, y, z }, and with facing (0 north, a quarter turn west) a second place, a step ahead.
function J.PlaceInMapModel(id, x, y, z, facing)
	local map = J.INSTANCE_MODELS[id]
	if not map then return end
	local at = { x, y, z }
	for axis, cuts in ipairs(map.cuts or {}) do
		local moved = 0
		for _, cut in ipairs(cuts) do
			if at[axis] > cut[1] then moved = cut[2] end
		end
		at[axis] = at[axis] + moved
	end
	at = { (at[1] - map.x) * map.scale, (at[2] - map.y) * map.scale, (at[3] - map.z) * map.scale }
	return at, facing and { at[1] + 0.02 * math.cos(facing), at[2] + 0.02 * math.sin(facing), at[3] }
end

-----------------------------------------
-- which level a place is on. A level's floor (tools/build_instance_maps.py, grid): its height in cells of 8 yards from gx, gy, w a row, west to east and south to north; "." no floor, else low + step * the place in ABC; "~" and two letters a run of ".".

local CELL = 8
local ABC = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"
local VALUE = {}
for i = 1, #ABC do VALUE[ABC:byte(i)] = i - 1 end

local function unpackFloor(level)
	local out, i, text = {}, 1, level.floor
	while i <= #text do
		local c = text:byte(i)
		if c == 126 then
			for _ = 1, VALUE[text:byte(i + 1)] * 62 + VALUE[text:byte(i + 2)] do table.insert(out, false) end
			i = i + 3
		else
			table.insert(out, VALUE[c] and level.low + level.step * VALUE[c] or false)
			i = i + 1
		end
	end
	level.cells = out
end

-- The one of levels with a floor nearest to x, y, z in the world; nil where none has one near.
function J.LevelAt(levels, x, y, z)
	local best, gap
	for _, level in ipairs(levels or {}) do
		if not level.cells then unpackFloor(level) end
		local gx, gy = math.floor(x / CELL) - level.gx, math.floor(y / CELL) - level.gy
		for dy = -1, 1 do
			for dx = -1, 1 do
				local cx = gx + dx
				local floor = cx >= 0 and cx < level.w and gy + dy >= 0 and level.cells[(gy + dy) * level.w + cx + 1]
				if floor then
					local far = math.abs(floor - z) + (math.abs(dx) + math.abs(dy)) * 3
					if not gap or far < gap then best, gap = level, far end
				end
			end
		end
	end
	if best and gap <= 30 then return best end
end

-- How far a place of the world is lifted in an instance's model with floors apart: the lift of J.CreateMapModel's pins.
function J.LiftInMapModel(id, x, y, z)
	local map = J.INSTANCE_MODELS[id]
	local level = map and J.LevelAt(map.levels, x, y, z)
	return level and level.lift or 0
end

-- How high each pin stands over its spot: rise, and more where it would cover one that has its place already. Never to the side, so a pin is always straight over its own spot. The player's comes first, then from the lowest up.
local function raise(spots, rise)
	table.sort(spots, function (a, b)
		if (a.first or false) ~= (b.first or false) then return a.first or false end
		if a.y ~= b.y then return a.y < b.y end
		return a.i < b.i
	end)
	for i, s in ipairs(spots) do
		s.up = rise
		local moved = true
		while moved and s.up < POLE_MOST do
			moved = false
			for k = 1, i - 1 do
				local o = spots[k]
				local dx = o.x - s.x
				if math.abs(dx) < SPREAD - 0.5 then
					local clear = math.sqrt(SPREAD ^ 2 - dx ^ 2)
					local gap = s.y + s.up - o.y - o.up
					if math.abs(gap) < clear - 0.5 then s.up, moved = s.up + clear - gap, true end
				end
			end
		end
		s.up = math.min(s.up, math.max(POLE_MOST, rise))
	end
end

local PINS, RING = "Interface\\AddOns\\Journal\\Art\\Instances\\pins", 6 -- 8 in a row; the last but one is a ring

-- J.CreateMapPin(parent, wheel, size): a pin of a map: a button with a letter, a number, or an icon. pin.Look(kind, text, icon, picked) sets which of pins.tga it is, what is on it (icon: a texture, or true for a skull), and whether it has a ring ("red": a red one, for what a link asked for); pin.Stack(others) makes it stand for other pins too, whose number it shows and which pin.others holds (nil: for itself alone); pin.tip() fills GameTooltip, pin.click() is optional. wheel(delta): what the mouse wheel does over it; without one the map under it gets the wheel.
function J.CreateMapPin(parent, wheel, size)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(size or 22, size or 22)
	local function put(layer, i)
		local t = b:CreateTexture(nil, layer)
		t:SetTexture(PINS)
		t:SetTexCoord(i / 8, (i + 1) / 8, 0, 1)
		return t
	end
	b.back = put("ARTWORK", 0)
	b.back:SetAllPoints(b)
	b.ring = put("BORDER", RING)
	b.ring:SetPoint("TOPLEFT", b, "TOPLEFT", -7, 7)
	b.ring:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 7, -7)
	b.icon = b:CreateTexture(nil, "OVERLAY")
	local SKULL = "Interface\\TargetingFrame\\UI-TargetingFrame-Skull"
	b.icon:SetPoint("TOPLEFT", b, "TOPLEFT", 4, -4)
	b.icon:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -4, 4)
	b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	b.text:SetPoint("CENTER", b, "CENTER", 0, 0)
	b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
	b.count:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 5, -4)
	local hl = put("HIGHLIGHT", RING)
	hl:SetBlendMode("ADD")
	hl:SetAllPoints(b)
	function b.Stack(others)
		b.others = others
		b.count:SetText(others and #others + 1 or "")
	end
	function b.Look(kind, text, icon, picked)
		b.Stack(nil)
		b.back:SetTexCoord(kind / 8, (kind + 1) / 8, 0, 1)
		J.SetShown(b.icon, icon)
		if icon then
			local crop = icon ~= true and icon:find("\\Icons\\", 1, true) and 0.08 or 0 -- the border of an item's icon
			b.icon:SetTexture(icon == true and SKULL or icon)
			b.icon:SetTexCoord(crop, 1 - crop, crop, 1 - crop)
		end
		J.SetShown(b.ring, picked)
		if picked == "red" then b.ring:SetVertexColor(1, 0.1, 0.1) else b.ring:SetVertexColor(1, 1, 1) end
		b.text:SetText(text or "")
		b.click = nil
	end
	b.Look(0)
	b:SetScript("OnEnter", function (self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		self.tip()
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function () GameTooltip:Hide() end)
	b:SetScript("OnClick", function (self) if self.click then GameTooltip:Hide() self.click() end end)
	if wheel then
		b:EnableMouseWheel(true)
		b:SetScript("OnMouseWheel", function (_, delta) wheel(delta) end)
	end
	return b
end

-- J.CreateMapModel(parent): a viewer for these models.
--   model.ShowMap(id, pins, apart)   pins: { frame, { x, y, z, lift }, true to lie over the others, group }. Pins of J.CreateMapPin with the same group that would cover each other become one, with their number on it (pin.Stack). A dot lies on that point of the model, and the frame stands on a pole over it, also while the model is turned, tilted, moved, and zoomed; seen from above the pole is short, and where pins would cover each other one stands higher. apart: the model with its floors apart, where every point is higher by its lift. Changing apart keeps the view.
--   model.ShowPlayer(frame, place, ahead, turn)   the player's own mark, on a pole like the pins and over them, with the two places of J.PlaceInMapModel; turn(angle) points it, a quarter turn is to the left. No place: none.
-- Parent the frames to the viewer's over.
-- The client loads a model file behind the page's back, and copies its camera when that is done, with whatever scale and place the model has then. So a map is set again a few times shortly after the first: by then the file is there, the copy happens at once, and the model is at rest for it (LOADS). Creatures don't need it: they are framed only once they have loaded.
function J.CreateMapModel(parent)
	local model = J.CreateModelView(parent, "map")
	local pins, seen, lifted, player = {}, {}, false, nil
	local again -- { file, how long ago it was set, the next of LOADS }

	-- A dot on a spot and the pole up from it, each with a dark edge.
	local poles = J.CreatePool(function ()
		local pole = CreateFrame("Frame", nil, model.over)
		pole:SetSize(9, 9)
		local function part(layer, texture, size, r, g, b)
			local t = pole:CreateTexture(nil, layer)
			t:SetTexture(texture)
			t:SetVertexColor(r, g, b)
			t:SetSize(size, size)
			t:SetPoint("CENTER", pole, "CENTER", 0, 0)
			return t
		end
		local dot, flat = "Interface\\AddOns\\Journal\\Art\\World\\dot", "Interface\\Buttons\\WHITE8X8"
		part("ARTWORK", dot, 11, 0.05, 0.03, 0)
		part("OVERLAY", dot, 7, 1, 0.84, 0.35)
		pole.lines = { part("BACKGROUND", flat, 4, 0.05, 0.03, 0), part("BORDER", flat, 2, 1, 0.84, 0.35) }
		for _, line in ipairs(pole.lines) do
			line:ClearAllPoints()
			line:SetPoint("BOTTOM", pole, "CENTER", 0, 0)
		end
		return pole
	end)

	local function spotOf(p)
		return ModelViewLib.Place(model, p[1], p[2], p[3] + (lifted and p[4] or 0), J.INSTANCE_MODELS.camera)
	end

	local function place()
		local view = model.mvView
		local width, height = (model:GetRight() or 0) - (model:GetLeft() or 0), (model:GetTop() or 0) - (model:GetBottom() or 0)
		if not view or not model.shownMap or width < 1 or height < 1 then return end
		local now = { view.zoom, view.x, view.y, view.tilt, view.facing, width, height, model.over:GetFrameLevel() }
		local same = true
		for i, value in ipairs(now) do same = same and seen[i] == value end
		if same then return end
		seen = now
		local function inside(x, y) return x and math.abs(x) < width / 2 - 8 and math.abs(y) < height / 2 - 8 end
		local spots = {}
		for _, pin in ipairs(pins) do
			local x, y, away = spotOf(pin[2])
			local shown, group = inside(x, y), pin[4]
			if group then pin[1].Stack(nil) end
			if shown and group then
				for _, s in ipairs(spots) do
					if s.pin[4] == group and (s.x - x) ^ 2 + (s.y - y) ^ 2 < SPREAD ^ 2 then
						local others = s.pin[1].others or {}
						table.insert(others, pin[1])
						s.pin[1].Stack(others)
						shown = false
						break
					end
				end
			end
			J.SetShown(pin[1], shown)
			if shown then table.insert(spots, { x = x, y = y, away = away, pin = pin, frame = pin[1], i = #spots + 1 }) end
		end
		if player then
			local x, y = spotOf(player.place)
			local shown = inside(x, y)
			J.SetShown(player.frame, shown)
			if shown then
				local ax, ay = spotOf(player.ahead)
				table.insert(spots, { x = x, y = y, first = true, frame = player.frame, i = 0 })
				if ax then player.turn(math.atan2(x - ax, ay - y)) end
			end
		end
		-- a pole stands upright in the world, so its height is the tilt's; too short to be seen, it is left out
		local rise = POLE * math.abs(math.cos(view.tilt * 0.01))
		raise(spots, rise < 5 and 0 or rise)
		poles:Reset()
		for _, s in ipairs(spots) do
			-- the nearer one lies over the farther one
			local level = now[8] + (s.first and 10 or s.pin[3] and 9 or math.max(2, math.min(8, math.floor(10 - s.away))))
			local up = math.max(0, math.min(s.up, height / 2 - 12 - s.y)) -- not out of the frame
			s.frame:ClearAllPoints()
			s.frame:SetPoint("CENTER", model.over, "CENTER", s.x, s.y + up)
			s.frame:SetFrameLevel(level)
			local pole = poles:Get()
			pole:ClearAllPoints()
			pole:SetPoint("CENTER", model.over, "CENTER", s.x, s.y)
			pole:SetFrameLevel(now[8] + 1)
			for _, line in ipairs(pole.lines) do line:SetHeight(math.max(1, up)) end
			J.SetShown(pole, up > 0)
		end
	end

	-- Frames the map that is loaded: from its own start, or as it was.
	local function frame(was)
		local map = J.INSTANCE_MODELS[model.shownId]
		ModelViewLib.Frame(model, "map:" .. model.shownId, map.facing, { fit = J.INSTANCE_MODELS.fit, tilt = TILT, zoom = map.zoom })
		if was then
			for key, value in pairs(was) do model.mvView[key] = value end
			ModelViewLib.Turn(model, 0)
		end
	end

	function model.ShowPlayer(frame, at, ahead, turn)
		player = at and { frame = frame, place = at, ahead = ahead, turn = turn } or nil
		if not at then frame:Hide() end
		seen = {}
	end

	function model.ShowMap(id, list, apart)
		pins, seen = list, {}
		local map = J.INSTANCE_MODELS[id]
		if not model:IsVisible() then return end
		lifted = apart and map.apart ~= nil
		local file = lifted and map.apart or map.file
		if model.shownMap ~= file then
			local was = model.shownId == id and model.shownMap and model.mvView
			model.shownMap, model.shownId = file, id
			ModelViewLib.BeforeLoad(model)
			-- an error, or no file name after it: the client has no such file
			local loaded = pcall(model.SetModel, model, file)
			if not loaded or (model:GetModel() or "") == "" then
				model.status:SetText("The 3D map isn't installed. Start WoW through the launcher.")
				for _, pin in ipairs(pins) do pin[1]:Hide() end
				poles:Reset()
				if player then player.frame:Hide() end
				model.shownMap = nil
				return
			end
			model.status:SetText("")
			frame(was)
			again = { file = file, since = 0, next = 1 }
		end
		place()
	end

	model:HookScript("OnHide", function () model.shownMap, again = nil, nil end)
	model.over:HookScript("OnUpdate", function (_, elapsed)
		if again and model.shownMap == again.file then
			again.since = again.since + (elapsed or 0)
			if again.since >= LOADS[again.next] and not IsMouseButtonDown("LeftButton") and not IsMouseButtonDown("RightButton") then
				local view = model.mvView
				again.next = again.next + 1
				if not LOADS[again.next] then again = nil end
				ModelViewLib.BeforeLoad(model)
				pcall(model.SetModel, model, model.shownMap)
				frame(view)
			end
		end
		place()
	end)
	return model
end

-- The Journal's core: the pin of every map with numbers or letters on it, and an instance, or a place of the world that leads to some, as a 3D model with pins, in the viewer every page uses (CoreModelViewer.lua). The models are ours, made by tools/build_map_model.py and shipped in patch-j by the client patches (Interface\TofuMaps); that tool also writes InstanceModelData.lua, which says where everything is in them.

local J = Journal

local TILT = 85   -- the view it starts from, in ModelView's steps; the facing and the zoom are the map's own
local SPREAD = 19 -- two pins are at least this far apart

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

-- Moves pins that would cover each other apart, each by half of what is missing. Two on the same spot go left and right.
local function spread(spots)
	for _ = 1, 6 do
		local moved = false
		for i = 1, #spots do
			for k = i + 1, #spots do
				local a, b = spots[i], spots[k]
				local dx, dy = b.x - a.x, b.y - a.y
				local far = math.sqrt(dx * dx + dy * dy)
				if far < SPREAD - 0.5 then
					if far < 0.5 then dx, dy, far = 1, 0, 1 end
					local by = (SPREAD - (far > 1 and far or 0)) / 2 / far
					a.x, a.y, b.x, b.y = a.x - dx * by, a.y - dy * by, b.x + dx * by, b.y + dy * by
					moved = true
				end
			end
		end
		if not moved then return end
	end
end

local PINS, RING = "Interface\\AddOns\\Journal\\Art\\Instances\\pins", 6 -- 8 in a row; the last but one is a ring

-- J.CreateMapPin(parent, wheel, size): a pin of a map: a button with a letter or a number. pin.Look(kind, text, skull, picked) sets which of pins.tga it is, what is on it, and whether it has a ring; pin.tip() fills GameTooltip, pin.click() is optional. wheel(delta): what the mouse wheel does over it; without one the map under it gets the wheel.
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
	b.icon:SetTexture("Interface\\TargetingFrame\\UI-TargetingFrame-Skull")
	b.icon:SetPoint("TOPLEFT", b, "TOPLEFT", 4, -4)
	b.icon:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -4, 4)
	b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	b.text:SetPoint("CENTER", b, "CENTER", 0, 0)
	local hl = put("HIGHLIGHT", RING)
	hl:SetBlendMode("ADD")
	hl:SetAllPoints(b)
	function b.Look(kind, text, skull, picked)
		b.back:SetTexCoord(kind / 8, (kind + 1) / 8, 0, 1)
		J.SetShown(b.icon, skull)
		J.SetShown(b.ring, picked)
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
--   model.ShowMap(id, pins, apart)   pins: { frame, { x, y, z, lift }, true to lie over the others }. A frame is put where that point of the model is and stays there while the model is turned, tilted, moved, and zoomed. apart: the model with its floors apart, where every point is higher by its lift. Changing apart keeps the view.
--   model.ShowPlayer(frame, place, ahead, turn)   the player's own mark, with the two places of J.PlaceInMapModel; turn(angle) points it, a quarter turn is to the left. No place: none.
-- Parent the frames to the viewer's over.
function J.CreateMapModel(parent)
	local model = J.CreateModelView(parent)
	local pins, seen, lifted, player = {}, {}, false, nil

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
			J.SetShown(pin[1], inside(x, y))
			if inside(x, y) then table.insert(spots, { x = x, y = y, away = away, pin = pin }) end
		end
		spread(spots)
		for _, s in ipairs(spots) do
			s.pin[1]:ClearAllPoints()
			s.pin[1]:SetPoint("CENTER", model.over, "CENTER", s.x, s.y)
			-- the nearer one lies over the farther one
			s.pin[1]:SetFrameLevel(now[8] + (s.pin[3] and 8 or math.max(1, math.min(7, math.floor(9 - s.away)))))
		end
		if player then
			local x, y = spotOf(player.place)
			local shown = inside(x, y)
			J.SetShown(player.frame, shown)
			if shown then
				local ax, ay = spotOf(player.ahead)
				player.frame:ClearAllPoints()
				player.frame:SetPoint("CENTER", model.over, "CENTER", x, y)
				player.frame:SetFrameLevel(now[8] + 9)
				if ax then player.turn(math.atan2(x - ax, ay - y)) end
			end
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
				if player then player.frame:Hide() end
				model.shownMap = nil
				return
			end
			model.status:SetText("")
			ModelViewLib.Frame(model, "map:" .. id, map.facing, { fit = J.INSTANCE_MODELS.fit, tilt = TILT, zoom = map.zoom })
			if was then
				for key, value in pairs(was) do model.mvView[key] = value end
				ModelViewLib.Turn(model, 0)
			end
		end
		place()
	end

	model:HookScript("OnHide", function () model.shownMap = nil end)
	model.over:HookScript("OnUpdate", place)
	return model
end

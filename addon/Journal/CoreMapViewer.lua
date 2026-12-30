-- Tofu Worldview fork: the one map viewer of the Journal (claude/cj/core/map-viewer.md): the game's own painted maps with a page's cells, areas, and icons on them, zoomed, dragged, and with a legend whose kinds are clicked on and off. Users: World's Exploration (TofuExplore.lua) and the map in the pane of World's Quests (TofuQuestMap.lua); the band of Quests has the canvas alone.
--
-- J.CreateMapCanvas(parent)      a part of a painted map to draw on, which never moves
-- J.CreateMapViewer(parent)      a canvas that zooms and moves
-- J.CreateMapLegend(parent, o)   the row of kinds over a map
-- J.CreateDottedLines(parent)    lines of dots, from one place to another
--
-- 3.3.5a can't cut what a frame draws to its edge, so everything on a map is cut or left out here by what is in view.

local J = Journal

J.MAP_WIDTH, J.MAP_HEIGHT = 1002, 668 -- a painted map in its own pixels: a page's places are in them
local MAP_WIDTH, MAP_HEIGHT, TILE = J.MAP_WIDTH, J.MAP_HEIGHT, 256
local MAX_ZOOM = 4 -- past about 3 the painted maps get soft
local DRAG = 4 -- a press that moves this far is a drag, no click

-- A frame that shows a part of a painted map with cells and marks on it. canvas:Begin(map) clears it and sets what it shows: map = { folder, tile, x, y, w = the part shown in map pixels (its height follows the frame's shape), muted }. canvas.width and canvas.height are set by the caller, since a frame has no size before it is laid out.
function J.CreateMapCanvas(parent)
	local f = CreateFrame("Button", nil, parent)
	f.pieces = J.CreatePool(function () return f:CreateTexture(nil, "BACKGROUND") end)
	f.cells = J.CreatePool(function () return f:CreateTexture(nil, "ARTWORK") end)
	f.glow = f:CreateTexture(nil, "OVERLAY")
	f.glow:Hide()
	f.top = CreateFrame("Frame", nil, f) -- names and marks, over the cells
	f.top:SetAllPoints(f)
	f.labels = J.CreatePool(function ()
		local fs = f.top:CreateFontString(nil, "OVERLAY")
		fs:SetShadowOffset(0, 0)
		return fs
	end)
	local edge = CreateFrame("Frame", nil, f)
	edge:SetAllPoints(f)
	edge:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14 })
	edge:SetBackdropBorderColor(0.62, 0.5, 0.3, 1)

	-- Puts a texture over x, y, w, h of the map (map pixels), cut to the part shown. u1, u2, v1, v2: the texture's own part.
	function f:Cut(t, x, y, w, h, u1, u2, v1, v2)
		local m, s = self.map, self.scale
		local x1, y1, x2, y2 = math.max(x, m.x), math.max(y, m.y), math.min(x + w, m.x + m.w), math.min(y + h, m.y + m.h)
		if x2 - x1 < 0.01 or y2 - y1 < 0.01 then t:Hide() return false end
		t:ClearAllPoints()
		t:SetPoint("TOPLEFT", self, "TOPLEFT", (x1 - m.x) * s, -(y1 - m.y) * s)
		t:SetSize((x2 - x1) * s, (y2 - y1) * s)
		local du, dv = (u2 - u1) / w, (v2 - v1) / h
		t:SetTexCoord(u1 + (x1 - x) * du, u1 + (x2 - x) * du, v1 + (y1 - y) * dv, v1 + (y2 - y) * dv)
		return true
	end

	function f:Begin(m)
		self:SetSize(self.width, self.height)
		self.map, self.scale = m, self.width / m.w
		m.h = self.height / self.scale
		self.pieces:Reset()
		self.cells:Reset()
		self.labels:Reset()
		self.named = {}
		self.glow:Hide()
		self.lit = nil
		-- the smallest texture file side that holds this many pixels (WorldMapFrame.lua: 16 doubled until it fits)
		local function side(pixels)
			local s = 16
			while s < pixels do s = s * 2 end
			return s
		end
		local function piece(path, x, y, w, h, fw, fh, layer)
			local t = self.pieces:Get()
			t:SetDrawLayer(layer)
			if not self:Cut(t, x, y, w, h, 0, w / fw, 0, h / fh) then return end
			t:SetTexture(path)
			-- desaturated first: a card that can't do that still gets the warm tint
			t:SetDesaturated(m.muted and true or false)
			if m.muted then t:SetVertexColor(0.88, 0.8, 0.67) else t:SetVertexColor(1, 1, 1) end
		end
		local folder = "Interface\\WorldMap\\" .. m.folder .. "\\"
		for i = 0, 11 do
			local x, y = (i % 4) * TILE, math.floor(i / 4) * TILE
			piece(folder .. (m.tile or m.folder) .. (i + 1), x, y, math.min(TILE, MAP_WIDTH - x), math.min(TILE, MAP_HEIGHT - y), TILE, TILE, "BACKGROUND")
		end
		-- the explored land, all of it: the painted map is the same for everyone, the cells tell what is found
		for _, o in ipairs(m.overlays or {}) do
			local wide = math.ceil(o[2] / TILE)
			for row = 0, math.ceil(o[3] / TILE) - 1 do
				for col = 0, wide - 1 do
					local w, h = math.min(TILE, o[2] - col * TILE), math.min(TILE, o[3] - row * TILE)
					piece(folder .. o[1] .. (row * wide + col + 1), o[4] + col * TILE, o[5] + row * TILE, w, h, side(w), side(h), "BORDER")
				end
			end
		end
	end

	function f:Cell(path, color, alpha, x, y, w, h, u1, u2, v1, v2)
		local t = self.cells:Get()
		if self:Cut(t, x, y, w, h, u1, u2, v1, v2) then
			t:SetTexture(path)
			t:SetVertexColor(color[1], color[2], color[3], alpha)
		end
	end

	-- Lights the cell under the mouse; the same arguments as Cell's.
	function f:Light(path, x, y, w, h, u1, u2, v1, v2)
		self.glow:Show()
		if self:Cut(self.glow, x, y, w, h, u1, u2, v1, v2) then
			self.glow:SetTexture(path)
			self.glow:SetBlendMode("ADD")
			self.glow:SetVertexColor(1, 0.95, 0.7, 0.55)
		end
	end

	-- A name on a cell, on one line or a line a word, if it fits the room (map pixels) around x, y; slack: how far it may reach past the cell. A capital's icon in the way moves it down, or leaves it out where slack is small.
	function f:Label(str, x, y, room, size, slack)
		local fs = self.labels:Get()
		fs:SetFont(STANDARD_TEXT_FONT, size, "OUTLINE")
		fs:SetTextColor(1, 0.95, 0.8)
		local space, best = room * 2 * self.scale, nil
		for _, try in ipairs({ str, (str:gsub("^The ", "")), (str:gsub("^The ", ""):gsub(" ", "\n")) }) do
			fs:SetText(try)
			if fs:GetStringWidth() <= space * slack and fs:GetStringHeight() <= space * 1.1 then best = try break end
		end
		local m = self.map
		for _, c in ipairs(self.covers or {}) do
			if best and math.abs(c[1] - x) * self.scale < (c[3] + fs:GetStringWidth()) / 2 and math.abs(c[2] - y) * self.scale < (c[3] + fs:GetStringHeight()) / 2 then
				y = c[2] + (c[3] / 2 + 8) / self.scale
				if slack < 1.4 then best = nil end
			end
		end
		-- Two names never share a place: the later one moves down or up a little, or is left out.
		if best then
			fs:SetText(best)
			local w, h, free = fs:GetStringWidth() / 2 / self.scale, fs:GetStringHeight() / 2 / self.scale, nil
			for _, step in ipairs({ 0, 1, -1 }) do
				local at, clear = y + step * h, true
				for _, o in ipairs(self.named) do clear = clear and (math.abs(o[1] - x) >= o[3] + w or math.abs(o[2] - at) >= o[4] + h) end
				if clear then free = at break end
			end
			if free then y = free table.insert(self.named, { x, y, w, h }) else best = nil end
		end
		if not best or x < m.x or x > m.x + m.w or y < m.y or y > m.y + m.h then fs:Hide() return end
		fs:SetText(best)
		fs:ClearAllPoints()
		fs:SetPoint("CENTER", self, "TOPLEFT", (x - m.x) * self.scale, -(y - m.y) * self.scale)
	end

	-- Where the mouse is, in map pixels.
	function f:Mouse()
		local x, y = GetCursorPosition()
		local s, left, up = self:GetEffectiveScale(), self:GetLeft(), self:GetTop()
		if not left or not up or not self.map then return nil end
		return self.map.x + (x / s - left) / self.scale, self.map.y + (up - y / s) / self.scale
	end

	-- over(x, y): called with the mouse's place while it is over the map, and with nil when it leaves. click(x, y).
	f:SetScript("OnUpdate", function (self)
		if self.isOver then
			local x, y = self:Mouse()
			if x and self.over then self.over(x, y) end
		end
	end)
	f:SetScript("OnEnter", function (self) self.isOver = true end)
	f:SetScript("OnLeave", function (self) self.isOver = nil if self.over then self.over(nil) end end)
	f:SetScript("OnClick", function (self)
		local x, y = self:Mouse()
		if x and self.click then self.click(x, y) end
	end)
	return f
end

-- A canvas that zooms and moves: the mouse wheel or the buttons at its bottom left (v:PlaceButtons(corner) moves them; shown while the mouse is over it, as the model viewer's are) zoom, a drag moves it, and a right click shows it whole again; on a map that is whole a right click runs v.onUp(); the wheel does nothing past either end.
-- v.width and v.height are the caller's, as a canvas's. v:SetMap(map, key): map is Begin's, with the part that is the whole view; another key starts it whole. v.paint(v) draws the page's own things after each change of the view, by v:Spot(x, y). v:Redraw() after the page's data changed. v:AddButton(key, icon, tip, click) puts a button of the page's own beside those, as v.buttons[key].
local VIEW_BUTTON = 20
local VIEW_BUTTONS = {
	{ key = "less", tip = "Zoom out", art = "Interface\\Buttons\\UI-MinusButton-" },
	{ key = "more", tip = "Zoom in", art = "Interface\\Buttons\\UI-PlusButton-" },
	{ key = "whole", tip = "Show all of it\nDrag the map to move it. The mouse wheel zooms, and a right click shows it whole.", icon = "Interface\\PaperDollInfoFrame\\UI-GearManager-Undo" },
}

function J.CreateMapViewer(parent)
	local v = J.CreateMapCanvas(parent)
	local view = { x = 0, y = 0, zoom = 1 } -- the top left corner shown, in map pixels
	v.view = view

	-- Where a place of the map is, in pixels from the frame's top left, and whether it is in view.
	function v:Spot(x, y)
		local fx, fy = (x - self.map.x) * self.scale, (y - self.map.y) * self.scale
		return fx, fy, fx >= 0 and fy >= 0 and fx <= self.width and fy <= self.height
	end

	function v:Redraw()
		local home = self.home
		if not home then return end
		local w = home.w / view.zoom
		local h = w * self.height / self.width
		if view.zoom == 1 then
			view.x, view.y = home.x, home.y
		else
			view.x, view.y = math.max(0, math.min(MAP_WIDTH - w, view.x)), math.max(0, math.min(MAP_HEIGHT - h, view.y))
		end
		self:Begin({ folder = home.folder, tile = home.tile, overlays = home.overlays, muted = home.muted, x = view.x, y = view.y, w = w })
		J.SetEnabled(self.buttons.less, view.zoom > 1)
		J.SetEnabled(self.buttons.more, view.zoom < MAX_ZOOM)
		J.SetEnabled(self.buttons.whole, view.zoom > 1)
		if self.paint then self:paint() end
	end

	function v:SetMap(map, key)
		if self.key ~= key then view.zoom = 1 end
		self.home, self.key = map, key
		self:Redraw()
	end

	J.On("START_OVER", function () view.zoom, v.key = 1, nil end)

	-- Zooms so that the place x, y (map pixels; the middle of the view when left out) stays where it is.
	function v:Zoom(zoom, x, y)
		zoom = math.max(1, math.min(MAX_ZOOM, zoom))
		if zoom < 1.05 then zoom = 1 end
		if zoom == view.zoom or not self.map then return end
		if not x then x, y = self.map.x + self.map.w / 2, self.map.y + self.map.h / 2 end
		local keep = view.zoom / zoom
		view.x, view.y, view.zoom = x - (x - view.x) * keep, y - (y - view.y) * keep, zoom
		self:Redraw()
		if self.onMove then self:onMove() end
	end

	-- A viewer that stands still: the wheel goes to what is behind it, no buttons, and a click is v.click's. For a small picture of a map that a click opens.
	function v:SetStill(still)
		self.still = still and true or nil
		self:EnableMouseWheel(not still)
		if still then view.zoom = 1 end
	end

	v:EnableMouseWheel(true)
	v:SetScript("OnMouseWheel", function (self, delta)
		if delta < 0 and view.zoom == 1 then return end
		local x, y = self:Mouse()
		if x then self:Zoom(view.zoom * (delta > 0 and 1.3 or 1 / 1.3), x, y) end
	end)
	v:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	v:SetScript("OnMouseDown", function (self, button)
		self.dragged = nil
		local x, y = self:Mouse()
		self.drag = button == "LeftButton" and x and view.zoom > 1 and { x, y } or nil
	end)
	v:SetScript("OnMouseUp", function (self) self.drag = nil end)
	v:SetScript("OnHide", function (self) self.drag = nil end)
	v:SetScript("OnClick", function (self, button)
		if button == "RightButton" then
			if view.zoom > 1 then self:Zoom(1) elseif self.onUp then self.onUp() end
			return
		end
		local x, y = self:Mouse()
		if x and self.click and not self.dragged then self.click(x, y) end
	end)
	v:SetScript("OnUpdate", function (self)
		local x, y = self:Mouse()
		if not x then return end
		local drag = self.drag
		if not drag then
			if self.isOver and self.over then self.over(x, y) end
		elseif not IsMouseButtonDown("LeftButton") then
			self.drag = nil
		elseif math.max(math.abs(x - drag[1]), math.abs(y - drag[2])) * self.scale > (self.dragged and 0.5 or DRAG) then
			if not self.dragged and self.over then self.over(nil) end
			self.dragged = true
			view.x, view.y = view.x + drag[1] - x, view.y + drag[2] - y
			self:Redraw()
			-- the view may have stopped at the map's edge
			drag[1], drag[2] = self:Mouse()
			if self.onMove then self:onMove() end
		end
	end)

	local bar = CreateFrame("Frame", nil, v.top)
	bar:SetSize(1, VIEW_BUTTON)
	v.bar, v.buttons = bar, {}
	function v:PlaceButtons(corner)
		bar:ClearAllPoints()
		bar:SetPoint(corner, v, corner, corner:find("LEFT") and 6 or -6, corner:find("TOP") and -6 or 6)
	end
	v:PlaceButtons("BOTTOMLEFT")
	local count = 0
	local function add(key, tip, click)
		local b = CreateFrame("Button", nil, bar)
		b:SetSize(VIEW_BUTTON, VIEW_BUTTON)
		b:SetPoint("LEFT", bar, "LEFT", count * (VIEW_BUTTON + 2), 0)
		b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
		J.SetTooltip(b, tip, "ANCHOR_TOP")
		b:SetScript("OnClick", click)
		count = count + 1
		bar:SetWidth(count * (VIEW_BUTTON + 2))
		v.buttons[key] = b
		return b
	end
	for _, spec in ipairs(VIEW_BUTTONS) do
		local b = add(spec.key, spec.tip, function ()
			v:Zoom(spec.key == "whole" and 1 or view.zoom * (spec.key == "more" and 1.5 or 1 / 1.5))
		end)
		b:SetNormalTexture(spec.icon or spec.art .. "Up")
		b:SetPushedTexture(spec.icon or spec.art .. "Down")
		b:SetDisabledTexture(spec.icon or spec.art .. "Disabled")
		if spec.icon and b:GetDisabledTexture() then b:GetDisabledTexture():SetDesaturated(true) end
	end
	function v:AddButton(key, icon, tip, click)
		local b = add(key, tip, click)
		b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 8, insets = { left = 2, right = 2, top = 2, bottom = 2 } })
		b:SetBackdropColor(0.3, 0.05, 0.03, 0.95)
		b:SetBackdropBorderColor(1, 0.82, 0.3, 1)
		b.icon = b:CreateTexture(nil, "ARTWORK")
		b.icon:SetTexture(icon)
		b.icon:SetPoint("TOPLEFT", b, "TOPLEFT", 4, -4)
		b.icon:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -3, 3)
		return b
	end
	bar:Hide()
	-- Asked every frame, because the icons and the buttons lie over the map and take its OnLeave.
	v.top:SetScript("OnUpdate", function (self)
		local over = not v.still and v:IsMouseOver() and true or false
		if over ~= (bar:IsShown() and true or false) then
			J.SetShown(bar, over)
			bar:SetFrameLevel(self:GetFrameLevel() + 7) -- over the icons
			for _, b in pairs(v.buttons) do b:SetFrameLevel(self:GetFrameLevel() + 8) end
		end
	end)
	return v
end

-- The player's own mark on a map: an arrow in a white ring over a dark disc, so that it stands out on every color. mark.Point(turn) turns the arrow, a quarter turn is to the left (as GetPlayerFacing has it). It takes no mouse, so that what lies under it still does: mark.Hover() is called while the map shows and gives "You are here." while the mouse is over it.
function J.CreatePlayerMark(parent)
	local a = CreateFrame("Frame", nil, parent)
	a:SetSize(26, 26)
	a.disc = a:CreateTexture(nil, "BACKGROUND")
	a.disc:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
	a.disc:SetVertexColor(0, 0, 0, 0.65)
	a.disc:SetPoint("TOPLEFT", a, "TOPLEFT", -3, 3)
	a.disc:SetPoint("BOTTOMRIGHT", a, "BOTTOMRIGHT", 3, -3)
	a.ring = a:CreateTexture(nil, "ARTWORK")
	a.ring:SetTexture("Interface\\AddOns\\Journal\\Art\\World\\icons")
	a.ring:SetTexCoord(0.5, 0.75, 0.5, 0.75)
	a.ring:SetPoint("TOPLEFT", a, "TOPLEFT", -5, 5)
	a.ring:SetPoint("BOTTOMRIGHT", a, "BOTTOMRIGHT", 5, -5)
	a.t = a:CreateTexture(nil, "OVERLAY")
	a.t:SetTexture("Interface\\AddOns\\Journal\\Art\\Instances\\arrow")
	a.t:SetAllPoints(a)
	function a.Point(turn)
		local c, s = math.cos(turn) / 2, math.sin(turn) / 2
		local function corner(x, y) return 0.5 + x * c - y * s, 0.5 + x * s + y * c end
		local ulx, uly = corner(-1, -1)
		local llx, lly = corner(-1, 1)
		local urx, ury = corner(1, -1)
		local lrx, lry = corner(1, 1)
		a.t:SetTexCoord(ulx, uly, llx, lly, urx, ury, lrx, lry)
	end
	function a.Hover()
		local over = a:IsVisible() and a:IsMouseOver() and true or false
		if over == (a.told or false) then return end
		a.told = over
		if over then
			GameTooltip:SetOwner(a, "ANCHOR_RIGHT")
			GameTooltip:SetText("You are here.")
			GameTooltip:Show()
		elseif GameTooltip:IsOwned(a) then
			GameTooltip:Hide()
		end
	end
	a:SetScript("OnHide", function ()
		if a.told and GameTooltip:IsOwned(a) then GameTooltip:Hide() end
		a.told = nil
	end)
	a:Hide()
	return a
end

-- The legend: a row of the kinds of things on a map, each a button that shows or hides it. o = { isOn = fn(key), toggle = fn(key), enter = fn(key), leave = fn() }: the last two, when given, as the mouse goes over a button and off it. legend:Set(kinds, room, right) lays out kinds = { { key, text, icon, coords = { left, right, top, bottom } } } in room pixels from the frame's left (or up to its right end) and returns the width used; where the names don't fit, the icons stand alone. legend:Refresh() after a choice changed elsewhere.
J.MAP_LEGEND_HEIGHT = 22
function J.CreateMapLegend(parent, o)
	local legend = CreateFrame("Frame", nil, parent)
	legend:SetHeight(J.MAP_LEGEND_HEIGHT)
	local function tip(b)
		GameTooltip:SetOwner(b, "ANCHOR_TOP") -- off the map
		GameTooltip:SetText(b.kind.text, 1, 0.82, 0)
		GameTooltip:AddLine(o.isOn(b.kind.key) and "Click to hide them on the map." or "Click to show them on the map.", 1, 1, 1)
		GameTooltip:Show()
	end
	local chips = J.CreatePool(function ()
		local b = CreateFrame("Button", nil, legend)
		b:SetHeight(J.MAP_LEGEND_HEIGHT)
		b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10, insets = { left = 2, right = 2, top = 2, bottom = 2 } })
		b:SetBackdropColor(0.05, 0.04, 0.03, 0.85)
		b.icon = b:CreateTexture(nil, "ARTWORK")
		b.icon:SetSize(15, 15)
		b.icon:SetPoint("LEFT", b, "LEFT", 5, 0)
		b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		b.text:SetPoint("LEFT", b.icon, "RIGHT", 4, 0)
		b:SetScript("OnEnter", function (self)
			tip(self)
			if o.enter then o.enter(self.kind.key) end
		end)
		b:SetScript("OnLeave", function ()
			GameTooltip:Hide()
			if o.leave then o.leave() end
		end)
		b:SetScript("OnClick", function (self)
			PlaySound("igMainMenuOptionCheckBoxOn")
			o.toggle(self.kind.key)
			legend:Refresh()
			tip(self)
		end)
		return b
	end)
	legend.chips = chips

	function legend:Refresh()
		for i = 1, chips.used do
			local b = chips.items[i]
			local on = o.isOn(b.kind.key)
			b.icon:SetDesaturated(not on)
			b.icon:SetAlpha(on and 1 or 0.35)
			if on then b:SetBackdropBorderColor(1, 0.82, 0, 1) b.text:SetTextColor(1, 0.95, 0.8) else b:SetBackdropBorderColor(0.4, 0.4, 0.4, 1) b.text:SetTextColor(0.5, 0.5, 0.5) end
		end
	end

	function legend:Set(kinds, room, right)
		chips:Reset()
		local wide = -4
		for _, k in ipairs(kinds) do
			local b = chips:Get()
			b.kind = k
			b.pinKind = k.key
			b.icon:SetTexture(k.icon)
			b.icon:SetTexCoord(unpack(k.coords or { 0, 1, 0, 1 }))
			b.text:SetText(k.text)
			wide = wide + b.text:GetStringWidth() + 32 + 4
		end
		local names = wide <= room
		if not names then wide = #kinds * 29 - 4 end
		local x = right and room - wide or 0
		for i = 1, chips.used do
			local b = chips.items[i]
			J.SetShown(b.text, names)
			local w = names and b.text:GetStringWidth() + 32 or 25
			b:SetWidth(w)
			b:ClearAllPoints()
			b:SetPoint("LEFT", legend, "LEFT", x, 0)
			x = x + w + 4
		end
		self:SetWidth(room)
		self:Refresh()
		return wide
	end
	return legend
end

-- Dotted lines on parent, in pixels from its top left. lines:Reset(), then lines:Draw(x1, y1, x2, y2, color, alpha, area): a line slightly bent, so that two between the same places don't hide each other's way, of which the dots inside area = { left, top, right, bottom } are drawn. Its ends stay clear of what stands there.
local DOT = "Interface\\AddOns\\Journal\\Art\\World\\dot"
local DOT_SIZE, DOT_STEP, DOT_CLEAR, BEND = 5, 9, 9, 0.07
function J.CreateDottedLines(parent)
	local lines = J.CreatePool(function ()
		local t = parent:CreateTexture(nil, "ARTWORK")
		t:SetTexture(DOT)
		t:SetSize(DOT_SIZE, DOT_SIZE)
		return t
	end)
	function lines:Draw(x1, y1, x2, y2, color, alpha, area)
		local dx, dy = x2 - x1, y2 - y1
		local long = math.sqrt(dx * dx + dy * dy)
		if long < 2 * DOT_CLEAR then return end
		local bx, by = -dy * BEND, dx * BEND
		for at = DOT_CLEAR, long - DOT_CLEAR, DOT_STEP do
			local u = at / long
			local out = 4 * u * (1 - u)
			local x, y = x1 + dx * u + bx * out, y1 + dy * u + by * out
			if x > area[1] and x < area[3] and y > area[2] and y < area[4] then
				local t = self:Get()
				t:SetVertexColor(color[1], color[2], color[3], alpha)
				t:ClearAllPoints()
				t:SetPoint("CENTER", parent, "TOPLEFT", x, -y)
			end
		end
	end
	return lines
end

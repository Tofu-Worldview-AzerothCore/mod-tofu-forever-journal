-- Tofu Worldview fork: the map page of a battleground or Wintergrasp, opened by Map on its card on PvP's Battlegrounds (TofuPvpBattlegrounds.lua). What is on the maps: PvpMapData.lua. The map is core's viewer (CoreMapViewer.lua), so it zooms and moves as Exploration's do.
--
-- On top Back and every map's name; at the left the legend over the map; at the right Join, how to win, and everything on the map as a list. The mouse on an icon or a row lights the other; a click opens the row's text and goes to its place.

local J = Journal
local P = J.Pvp

local POI, POI_ROW, POI_CELL, POI_SHEET = "Interface\\Minimap\\POIIcons", 14, 18, 256 -- each cell has a clear edge of 1 pixel
local RING = "Interface\\AddOns\\Journal\\Art\\World\\icons" -- 4 by 4 cells, the 11th
local SIZE, SMALL, LIT = 20, 14, 1.5
local GAP, TOP, SIDE = 10, 30, 360
local CLOSE_UP = 2 -- how far a click on a row zooms in

local KIND = {}
for _, k in ipairs(J.BATTLE_MAP_KINDS) do KIND[k.key] = k end
local ORDER = { 2, 3, 1, 7, 9, 30, "WG" }

-- An icon's texture coordinates: a cell of the game's sheet, or a whole texture without its border.
local function coordsOf(icon)
	if type(icon) == "string" then return 0.07, 0.93, 0.07, 0.93 end
	local x, y = icon % POI_ROW * POI_CELL, math.floor(icon / POI_ROW) * POI_CELL
	return (x + 1) / POI_SHEET, (x + POI_CELL - 1) / POI_SHEET, (y + 1) / POI_SHEET, (y + POI_CELL - 1) / POI_SHEET
end
local function setIcon(t, icon)
	t:SetTexture(type(icon) == "string" and icon or POI)
	t:SetTexCoord(coordsOf(icon))
end

-- A place of the world in pixels of its painted map.
function P.BattleMapSpot(map, x, y)
	local b = map.box
	return (b[1] - y) / (b[1] - b[2]) * J.MAP_WIDTH, (b[3] - x) / (b[3] - b[4]) * J.MAP_HEIGHT
end

-- The map page over panel. o = { key = the sub-tab, joins = fn(map key) -> the buttons { text, width, click, tip, enabled }, onChange = fn(open) }. m.Open(map key), m.Close(), m.IsOpen(), and m.Refresh() after what joins gives changed.
function P.CreateBattleMap(panel, o)
	local m, current, pick = {}, nil, nil
	local root = CreateFrame("Frame", nil, panel)
	root:SetAllPoints(panel)
	root:Hide()

	local back = J.CreateButton(root, "Back", 60, 22)
	back:SetPoint("TOPLEFT", root, "TOPLEFT", 8, -5)
	J.SetTooltip(back, "Back to the battlegrounds.")
	local names, last = {}, back
	for _, key in ipairs(ORDER) do
		local tab = J.CreateTab(root, J.BATTLE_MAPS[key].name, function () m.Open(key) end)
		tab:SetPoint("BOTTOMLEFT", last, "BOTTOMRIGHT", last == back and 10 or 2, last == back and -2 or 0)
		names[key], last = tab, tab
	end

	local function off() JournalCharDB.battleMapOff = JournalCharDB.battleMapOff or {} return JournalCharDB.battleMapOff end
	local render
	local legend = J.CreateMapLegend(root, {
		isOn = function (key) return not off()[key] end,
		toggle = function (key) off()[key] = not off()[key] or nil render() end,
	})
	legend:SetPoint("TOPLEFT", root, "TOPLEFT", 8, -TOP - 2)
	local map = J.CreateMapViewer(root)
	map:SetPoint("TOPLEFT", legend, "BOTTOMLEFT", 0, -4)

	local side = J.CreateInset(root)
	side:SetPoint("TOPRIGHT", root, "TOPRIGHT", -6, -TOP - 2)
	side:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT", -6, 6)
	local title = side:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	title:SetPoint("TOPLEFT", side, "TOPLEFT", 12, -10)
	title:SetPoint("RIGHT", side, "RIGHT", -178, 0)
	title:SetHeight(16)
	title:SetJustifyH("LEFT")
	local size = side:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	size:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -3)
	local buttons = J.CreatePool(function () return J.CreateButton(side, "", 60, 20) end)
	local area = J.CreateScrollArea(side)
	area:SetPoint("TOPLEFT", side, "TOPLEFT", 12, -44)
	area:SetPoint("BOTTOMRIGHT", side, "BOTTOMRIGHT", -28, 8)
	local content = area.content
	local heads = J.CreateDividers(content)
	local texts = J.CreatePool(function ()
		local fs = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		fs:SetJustifyV("TOP")
		return fs
	end)

	local rows, pins
	-- Lights a thing's row and every place of it on the map; nil lights none.
	local function light(spot)
		for i = 1, rows.used do
			local r = rows.items[i]
			if spot and r.spot == spot then r:LockHighlight() else r:UnlockHighlight() end
		end
		for i = 1, pins.used do
			local b = pins.items[i]
			local on = (spot or pick) == b.spot
			b:SetSize(b.size * (on and LIT or 1), b.size * (on and LIT or 1))
			J.SetShown(b.ring, on)
		end
	end
	-- Opens a thing's text, or closes it when it is open; with go the map goes to its place, or shows all of them.
	local function choose(spot, go)
		pick = pick ~= spot and spot or nil
		PlaySound("igMainMenuOptionCheckBoxOn")
		if pick and go then
			local view = map.view
			if #spot == 5 then
				local x, y = P.BattleMapSpot(current, spot[5][1], spot[5][2])
				view.zoom = math.max(view.zoom, CLOSE_UP)
				view.x, view.y = x - J.MAP_WIDTH / view.zoom / 2, y - J.MAP_HEIGHT / view.zoom / 2
			else
				view.zoom = 1
			end
		end
		render(pick)
	end

	rows = J.CreatePool(function ()
		local b = CreateFrame("Button", nil, content)
		b:SetHeight(20)
		b.icon = b:CreateTexture(nil, "ARTWORK")
		b.icon:SetSize(16, 16)
		b.icon:SetPoint("LEFT", b, "LEFT", 3, 0)
		b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		b.text:SetPoint("LEFT", b.icon, "RIGHT", 7, 0)
		b.text:SetPoint("RIGHT", b, "RIGHT", -2, 0)
		b.text:SetHeight(12)
		b.text:SetJustifyH("LEFT")
		J.CreateHighlight(b)
		b:SetScript("OnEnter", function (self) light(self.spot) end)
		b:SetScript("OnLeave", function () light(nil) end)
		b:SetScript("OnClick", function (self) choose(self.spot, true) end)
		return b
	end)
	pins = J.CreatePool(function ()
		local b = CreateFrame("Button", nil, map.top)
		b.icon = b:CreateTexture(nil, "ARTWORK")
		b.icon:SetAllPoints(b)
		b.ring = b:CreateTexture(nil, "OVERLAY")
		b.ring:SetTexture(RING)
		b.ring:SetTexCoord(0.5, 0.75, 0.5, 0.75)
		b.ring:SetVertexColor(1, 0.85, 0.3)
		b.ring:SetPoint("TOPLEFT", b, "TOPLEFT", -6, 6)
		b.ring:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 6, -6)
		b:SetScript("OnEnter", function (self)
			light(self.spot)
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(self.spot[2], 1, 0.82, 0)
			GameTooltip:AddLine(self.spot[4], 1, 1, 1, true)
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", function () GameTooltip:Hide() light(nil) end)
		b:SetScript("OnClick", function (self) choose(self.spot) end)
		return b
	end)

	function map.paint(v)
		pins:Reset()
		for _, spot in ipairs(current.spots) do
			local kind = KIND[spot[1]]
			if not off()[kind.key] then
				for i = 5, #spot do
					local x, y, seen = v:Spot(P.BattleMapSpot(current, spot[i][1], spot[i][2]))
					if seen then
						local b = pins:Get()
						b.spot, b.size = spot, kind.small and SMALL or SIZE
						b:SetFrameLevel(v.top:GetFrameLevel() + kind.top)
						b:ClearAllPoints()
						b:SetPoint("CENTER", v, "TOPLEFT", x, -y)
						setIcon(b.icon, spot[3])
					end
				end
			end
		end
		light(nil)
	end

	local function text(str, x, y, w, r, g, b, align)
		local fs = texts:Get()
		fs:ClearAllPoints()
		fs:SetPoint("TOPLEFT", content, "TOPLEFT", x, -y)
		fs:SetWidth(w)
		fs:SetJustifyH(align or "LEFT")
		fs:SetTextColor(r, g, b)
		fs:SetText(str)
		return y + (fs:GetStringHeight() or 12)
	end

	function m.Refresh()
		if not current then return end
		buttons:Reset()
		local right, list = -10, o.joins(m.key)
		for i = #list, 1, -1 do
			local spec, b = list[i], buttons:Get()
			b:SetSize(spec[2], 20)
			b:SetText(spec[1])
			b:ClearAllPoints()
			b:SetPoint("TOPRIGHT", side, "TOPRIGHT", right, -10)
			b:SetScript("OnClick", spec[3])
			J.SetTooltip(b, spec[4])
			J.SetEnabled(b, spec[5])
			-- the hover of a gray button says why it is off
			if b.SetMotionScriptsWhileDisabled then b:SetMotionScriptsWhileDisabled(true) end
			right = right - spec[2] - 6
		end
	end

	-- show: a thing whose row has to be in sight afterwards.
	function render(show)
		if not current or not root:IsShown() then return end
		local w, h = panel:GetWidth() or 0, panel:GetHeight() or 0
		if w < 100 or h < 100 then return end
		-- the largest map with the painted map's shape that leaves the side its room
		local high = h - TOP - J.MAP_LEGEND_HEIGHT - 14
		local wide = math.floor(math.min(w - SIDE - GAP - 14, high * J.MAP_WIDTH / J.MAP_HEIGHT))
		map.width, map.height = wide, math.floor(wide * J.MAP_HEIGHT / J.MAP_WIDTH)
		side:SetPoint("LEFT", root, "LEFT", 8 + wide + GAP, 0)
		for key, tab in pairs(names) do tab:SetSelected(key == m.key) end

		local has, kinds = {}, {}
		for _, s in ipairs(current.spots) do has[s[1]] = true end
		for _, k in ipairs(J.BATTLE_MAP_KINDS) do
			if has[k.key] then table.insert(kinds, { key = k.key, text = k.text, icon = type(k.icon) == "string" and k.icon or POI, coords = { coordsOf(k.icon) } }) end
		end
		legend:Set(kinds, wide)

		title:SetText(current.name)
		size:SetText(current.side)
		m.Refresh()

		local cw = w - wide - GAP - 14 - 44
		heads:Reset() texts:Reset() rows:Reset()
		local y = heads:Put("HOW TO WIN", -4, cw)
		for _, line in ipairs(current.win) do y = text(line, 0, y, cw, 1, 1, 1) + 4 end
		for _, row in ipairs(current.figures or {}) do
			local first, low = 92, y
			local each = math.floor((cw - first) / (#row - 1))
			for i, cell in ipairs(row) do
				local under = text(cell, i == 1 and 0 or first + (i - 2) * each, y + 2, i == 1 and first or each - 4, i == 1 and 1 or 0.95, i == 1 and 0.82 or 0.95, i == 1 and 0 or 0.95, i > 1 and "CENTER" or nil)
				low = math.max(low, under)
			end
			y = low + 2
		end
		y = heads:Put("ON THE MAP", y + 4, cw)
		local from, to
		for _, spot in ipairs(current.spots) do
			if not off()[spot[1]] then
				local r = rows:Get()
				r.spot = spot
				r:SetWidth(cw)
				r:ClearAllPoints()
				r:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
				setIcon(r.icon, spot[3])
				r.text:SetText(#spot > 5 and spot[2] .. " (" .. #spot - 4 .. ")" or spot[2])
				if spot == pick then r.text:SetTextColor(1, 0.82, 0) else r.text:SetTextColor(1, 1, 1) end
				if spot == show then from = y end
				y = y + 20
				if spot == pick then y = text(spot[4], 26, y + 1, cw - 28, 0.8, 0.78, 0.7) + 6 end
				if spot == show then to = y end
			end
		end
		area:SetContentHeight(y + 6)
		if from then
			local at, room = area:GetVerticalScroll() or 0, area:GetHeight() or 0
			if from < at or to > at + room then area:SetVerticalScroll(math.max(0, math.min(from - 20, y + 6 - room))) end
		end

		map:SetMap({ folder = current.folder, overlays = current.overlays, x = 0, y = 0, w = J.MAP_WIDTH }, m.key)
	end

	function m.IsOpen() return current ~= nil end
	function m.Open(key)
		if not J.BATTLE_MAPS[key] or key == m.key then return end
		J.RememberPlace(o.key)
		local was = current
		current, m.key, pick = J.BATTLE_MAPS[key], key, nil
		root:Show()
		area:ScrollToTop()
		if not was then o.onChange(true) end
		render()
	end
	function m.Close()
		if not current then return end
		J.RememberPlace(o.key)
		current, m.key, pick = nil, nil, nil
		root:Hide()
		o.onChange(false)
	end
	back:SetScript("OnClick", function () PlaySound("igMainMenuOptionCheckBoxOn") m.Close() end)
	-- shown again, or the first time laid out
	root:SetScript("OnShow", function () render() end)
	root:SetScript("OnSizeChanged", function () render() end)

	-- The Journal's Back button.
	J.RegisterPlace(o.key, {
		get = function () return { map = m.key, name = current and current.name .. ", map" or nil } end,
		set = function (p) if p.map then m.Open(p.map) else m.Close() end end,
	})

	-- for tools/battle_map_test.lua
	panel.BattleMap = m
	m.map, m.rows, m.pins, m.legend, m.root, m.back, m.area = map, rows, pins, legend, root, back, area
	return m
end

-- Tofu Worldview fork: the map in the pane of World's Quests page: where a quest is done. Who starts it and who takes it back are shown on Exploration. The page is TofuQuestLog.lua; the server's part is src/JournalTofuQuestPlaces.cpp (command QAR).
--
-- The areas are the client's own quest data, which it draws only for quests in the log. 3.3.5a has no way to draw a polygon, so an area is filled with thin horizontal strips.

local J = Journal
local Q = J.QUEST
local Unescape = J.Unescape

local MAP_WIDTH, MAP_HEIGHT = 1002, 668
local ICONS = "Interface\\Icons\\"
-- A spot of the work: a skull for what is killed, the purple diamond for what is clicked or reached; the red circle around it is Exploration's (icons.tga, 4 by 4, the 11th).
local SKULL, DIAMOND = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8", "Interface\\TargetingFrame\\UI-RaidTargetingIcon_3"
local RING = "Interface\\AddOns\\Journal\\Art\\World\\icons"
local BIG, RING_SIZE, TINY = 17, 32, 9
local FEW = 3 -- of more spots of one target none gets a circle
local CHECK = "Interface\\RaidFrame\\ReadyCheck-Ready"
local START, FINISH = "Interface\\GossipFrame\\AvailableQuestIcon", "Interface\\GossipFrame\\ActiveQuestIcon"
local SMALL = 6 -- an area lower or narrower than this many pixels is a spot
local CLOSE, NEAR, MANY, PAD = 9, 26, 5, 9 -- spawns closer than CLOSE pixels are one spot; a group of MANY or more, each within NEAR of another, is a region, drawn PAD wider

-----------------------------------------
-- asking the server

local places, placesAt = {}, {}

local function cornersOf(text)
	local out, x = {}, nil
	for v in tostring(text):gmatch("%d+") do
		if x then table.insert(out, { x, tonumber(v) / 1000 }) x = nil else x = tonumber(v) / 1000 end
	end
	return out
end

-- { enders = { { index, kind, entry, zone, area, x, y (0 to 1, nil off the map), here, name, place, where } }, areas = { { what, zone, here, corners = { { x, y } }, spawn } }, inside = { [what] = the instance's name }, clicked = { [an item's what] = true: it is picked up, nothing killed drops it } }, or nil from a server without it. what: K<creature, or -object>, I<item>, or O.
function J.LoadQuestPlaces(id, done)
	if places[id] and GetTime() - placesAt[id] < 60 then done(places[id]) return end
	J.Fetch("QAR" .. id, "QAR", { tostring(id) }, function (result)
		local out = { enders = {}, areas = {}, inside = {}, clicked = {} }
		local function at(v) v = tonumber(v) or -1 return v >= 0 and v / 1000 or nil end
		for _, r in ipairs(result.rows) do
			if r[1] == "E" then
				table.insert(out.enders, { index = r[2], kind = r[3], entry = r[4], zone = r[6], area = r[7], x = at(r[8]), y = at(r[9]), here = r[10] == 1,
					name = Unescape(tostring(r[11] or "-")), place = Unescape(tostring(r[12] or "-")), where = Unescape(tostring(r[13] or "-")) })
			elseif r[1] == "A" or r[1] == "S" then
				local corners = cornersOf(r[6])
				if #corners > 0 then table.insert(out.areas, { what = tostring(r[2]), zone = r[4], here = r[5] == 1, corners = corners, spawn = r[1] == "S" }) end
			elseif r[1] == "C" then
				out.clicked[tostring(r[2])] = true
			elseif r[1] == "N" then
				out.inside[tostring(r[2])] = Unescape(tostring(r[3]))
			end
		end
		return out
	end, function (out)
		if out then places[id], placesAt[id] = out, GetTime() end
		done(out)
	end)
end
J.On("CACHE_RESET", function () places = {} end)
J.On("ZONE", function () places = {} end) -- what is on the player's own map

-----------------------------------------
-- what a quest asks for

-- Whether an objective is clicked or reached, not killed.
function J.QuestWorkIsClicked(what, clicked)
	return what == "O" or what:sub(1, 2) == "K-" or clicked ~= nil and clicked[what] == true
end

-- How far the objectives of a quest in the log are: { K = { { text = "3/8", done } }, I = { ... } } in the order the quest has them; empty for a quest that isn't in it.
local function progressOf(id)
	local out = { K = {}, I = {} }
	for i = 1, GetNumQuestLogEntries and GetNumQuestLogEntries() or 0 do
		local link = GetQuestLink and GetQuestLink(i)
		if link and tonumber(link:match("quest:(%d+)")) == id then
			for n = 1, GetNumQuestLeaderBoards(i) or 0 do
				local text, kind, done = GetQuestLogLeaderBoard(n, i)
				local list = kind == "item" and out.I or (kind == "monster" or kind == "object") and out.K
				if list then table.insert(list, { text = text and text:match("%d+%s*/%s*%d+"), done = done and true or false }) end
			end
			break
		end
	end
	return out
end

-- What is to do and who takes it back, as rows of the pane: { icon, title, detail, item, group = "do" or "end", what, zone, area, x, y, here, placed, done, name }. detail is J.LoadQuestDetail's.
function J.QuestSteps(q, detail, found)
	local out = {}
	local progress = progressOf(q.id)
	local function step(what, icon, title, item, state)
		local s = { group = "do", what = what, icon = icon, title = title, item = item, done = state and state.done or q.state == Q.COMPLETE or q.state == Q.DONE, name = title }
		if state and state.text then s.title = title .. "  |cffc8c8c8" .. state.text .. "|r" end
		if s.done then s.icon = CHECK end
		for _, a in ipairs(found and found.areas or {}) do
			if a.what == what then
				s.placed = true
				if not s.zone or (a.here and not s.here) then
					s.zone, s.here, s.x, s.y = a.zone, a.here, 0, 0
					for _, c in ipairs(a.corners) do s.x, s.y = s.x + c[1] / #a.corners, s.y + c[2] / #a.corners end
				end
			end
		end
		local inside = found and found.inside[what]
		if inside then s.inside, s.detail = inside, "Inside " .. inside end
		table.insert(out, s)
	end
	for i, k in ipairs(detail and detail.kills or {}) do
		local use = k.target < 0
		step("K" .. k.target, use and DIAMOND or SKULL, (use and "Use " or "Slay ") .. k.name .. (k.count and k.count > 1 and (" x" .. k.count) or ""), nil, progress.K[i])
	end
	for i, it in ipairs(detail and detail.items or {}) do
		step("I" .. it.item, J.ItemIcon(it.item), (GetItemInfo(it.item) or it.name) .. (it.count > 1 and (" x" .. it.count) or ""), it.item, progress.I[i])
	end
	local other = found and found.inside.O ~= nil
	for _, a in ipairs(found and found.areas or {}) do if a.what == "O" then other = true end end
	if other then step("O", ICONS .. "INV_Misc_Map_01", #out > 0 and "Other places to go" or "Where to go") end
	for _, e in ipairs(found and found.enders or {}) do
		local where = e.place ~= "" and e.place or nil
		if e.where ~= "" and e.where ~= where then where = where and (where .. ", " .. e.where) or e.where end
		table.insert(out, { group = "end", what = "E" .. e.index, icon = e.kind == "G" and ICONS .. "INV_Misc_Note_01" or "Interface\\GossipFrame\\GossipGossipIcon", title = e.name, name = e.name,
			detail = where or "It has no fixed place: it appears during play.", zone = e.zone ~= 0 and e.zone or nil, area = e.area, x = e.x, y = e.y, here = e.here, placed = e.where ~= "" })
	end
	return out
end

-- What is left to do of a quest in the log, the first with a place; else nil.
function J.QuestNextStep(q, steps)
	for _, s in ipairs(steps) do if q.state == Q.ACTIVE and s.group == "do" and s.placed and not s.done then return s end end
end

-----------------------------------------
-- the map

local function inside(corners, x, y)
	local odd, n = false, #corners
	local j = n
	for i = 1, n do
		local a, b = corners[i], corners[j]
		if (a[2] > y) ~= (b[2] > y) and x < (b[1] - a[1]) * (y - a[2]) / (b[2] - a[2]) + a[1] then odd = not odd end
		j = i
	end
	return odd
end

-- Points { x, y } in pixels, with those closer than CLOSE to an earlier one taken into it (n: how many).
local function mergeClose(points)
	local out = {}
	for _, p in ipairs(points) do
		local at
		for _, o in ipairs(out) do if not at and (o[1] - p[1]) ^ 2 + (o[2] - p[2]) ^ 2 < CLOSE * CLOSE then at = o end end
		if at then at.n = at.n + 1 else table.insert(out, { p[1], p[2], n = 1 }) end
	end
	return out
end

-- The points in groups: each within NEAR of another of its group.
local function groupsOf(points)
	local groups, taken = {}, {}
	for i, p in ipairs(points) do
		if not taken[i] then
			taken[i] = true
			local group, at = { p }, 1
			while group[at] do
				for k, o in ipairs(points) do
					if not taken[k] and (o[1] - group[at][1]) ^ 2 + (o[2] - group[at][2]) ^ 2 <= NEAR * NEAR then
						taken[k] = true
						table.insert(group, o)
					end
				end
				at = at + 1
			end
			table.insert(groups, group)
		end
	end
	return groups
end

-- The corners of a region around a group, PAD wider than it, or nil when it is few or spread too thin (a path, a ring) to be one.
local function regionAround(group)
	local count, dots = 0, {}
	for _, p in ipairs(group) do
		count = count + p.n
		for k = 0, 7 do table.insert(dots, { p[1] + PAD * math.cos(k * math.pi / 4), p[2] + PAD * math.sin(k * math.pi / 4) }) end
	end
	if count < MANY or #group < 3 then return nil end
	table.sort(dots, function (a, b) if a[1] ~= b[1] then return a[1] < b[1] end return a[2] < b[2] end)
	local hull = {}
	local function side(from, to, by)
		local base = #hull
		for i = from, to, by do
			local p = dots[i]
			while #hull >= base + 2 do
				local a, b = hull[#hull - 1], hull[#hull]
				if (b[1] - a[1]) * (p[2] - a[2]) - (b[2] - a[2]) * (p[1] - a[1]) > 0 then break end
				table.remove(hull)
			end
			table.insert(hull, p)
		end
		table.remove(hull)
	end
	side(1, #dots, 1)
	side(#dots, 1, -1)
	local size = 0
	for i, a in ipairs(hull) do
		local b = hull[i % #hull + 1]
		size = size + a[1] * b[2] - b[1] * a[2]
	end
	if math.abs(size) / 2 > #group * NEAR * NEAR * 0.9 then return nil end
	return hull
end

-- J.CreateQuestMap(parent): qm:Draw(spec, width, y) draws under y and returns the new y; qm:Light(what) lights one step's areas alone, nil all; qm:Hide(). spec = { zone, steps = J.QuestSteps', areas, clicked, pins = rows of the pane to show in place of areas, for a quest without any, onPin = fn(row), onZone = fn(zone) }. The zones with something in them get a button each when there are several.
function J.CreateQuestMap(parent)
	local qm = {}
	local map = J.CreateMapCanvas(parent)
	qm.map = map
	-- The strips lie on the frame over the painted map, below the pins, which are frames on it.
	local strips = J.CreatePool(function () local t = map.top:CreateTexture(nil, "BACKGROUND") return t end)
	local marks = J.CreatePool(function ()
		local m = CreateFrame("Frame", nil, map.top)
		m.ring = m:CreateTexture(nil, "BORDER")
		m.ring:SetTexture(RING)
		m.ring:SetTexCoord(0.5, 0.75, 0.5, 0.75)
		m.ring:SetVertexColor(1, 0.15, 0.1)
		m.ring:SetAllPoints(m)
		m.icon = m:CreateTexture(nil, "ARTWORK")
		m.icon:SetPoint("CENTER", m, "CENTER", 0, 0)
		return m
	end)
	qm.strips, qm.marks = strips, marks
	local pins = J.CreatePool(function ()
		local b = CreateFrame("Button", nil, map.top)
		b.icon = b:CreateTexture(nil, "OVERLAY")
		b.icon:SetAllPoints(b)
		b:SetScript("OnEnter", function (self)
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(self.row.name or self.row.title, 1, 0.82, 0)
			GameTooltip:AddLine(self.row.group == "end" and "Takes it back" or "Starts it", 1, 1, 1)
			if self.row.detail then GameTooltip:AddLine(self.row.detail, 0.75, 0.75, 0.75, true) end
			GameTooltip:AddLine("Click to see it on Exploration.", 0.5, 0.8, 0.5)
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", function () GameTooltip:Hide() end)
		b:SetScript("OnClick", function (self) qm.spec.onPin(self.row) end)
		return b
	end)
	qm.pins = pins
	local zones = J.CreatePool(function ()
		local b = J.CreateButton(parent, "", 100, 18)
		b:SetScript("OnClick", function (self) PlaySound("igMainMenuOptionCheckBoxOn") qm.spec.onZone(self.zone) end)
		return b
	end)
	qm.zones = zones

	local function rowOf(what)
		for _, s in ipairs(qm.spec.steps) do if s.what == what then return s end end
	end

	-- What the map shows of the spec's zone: regions { what, corners } and spots { what, x, y, big, click, one }. The game's own areas are regions; one too small to see is a spot. Of the server's spawns, those close together are one spot, many near each other are a region around them, and the rest are a spot each. Up to FEW spots of a target are large, in a red circle; more are small ones without it.
	local function layout(spec, w, h)
		local out, byWhat, order = { regions = {}, spots = {} }, {}, {}
		for _, a in ipairs(spec.areas) do
			if a.zone == spec.zone then
				local x1, x2, y1, y2 = 1, 0, 1, 0
				for _, c in ipairs(a.corners) do x1, x2, y1, y2 = math.min(x1, c[1]), math.max(x2, c[1]), math.min(y1, c[2]), math.max(y2, c[2]) end
				if #a.corners < 3 or (x2 - x1) * w < SMALL or (y2 - y1) * h < SMALL then
					if not byWhat[a.what] then
						byWhat[a.what] = {}
						table.insert(order, a.what)
					end
					table.insert(byWhat[a.what], { (x1 + x2) / 2 * w, (y1 + y2) / 2 * h })
				else
					table.insert(out.regions, { what = a.what, corners = a.corners })
				end
			end
		end
		for _, what in ipairs(order) do
			local spots = {}
			for _, group in ipairs(groupsOf(mergeClose(byWhat[what]))) do
				local corners = regionAround(group)
				if corners then
					for _, c in ipairs(corners) do c[1], c[2] = math.max(0, math.min(1, c[1] / w)), math.max(0, math.min(1, c[2] / h)) end
					table.insert(out.regions, { what = what, corners = corners, made = true })
				else
					for _, p in ipairs(group) do table.insert(spots, p) end
				end
			end
			for _, p in ipairs(spots) do table.insert(out.spots, { what = what, x = p[1], y = p[2], big = #spots <= FEW, one = #spots == 1, click = J.QuestWorkIsClicked(what, spec.clicked) }) end
		end
		return out
	end

	local function paint()
		strips:Reset()
		marks:Reset()
		local w, h, shapes, lit = map.width, map.height, qm.shapes, qm.lit
		local seen = {}
		-- the lit ones first: an area or spot of two objectives is drawn once
		local function each(list, keyOf, draw)
			for pass = 1, 2 do
				for _, s in ipairs(list) do
					if (s.what == lit) == (pass == 1) then
						local key = keyOf(s)
						if not seen[key] then
							seen[key] = true
							draw(s, not lit or s.what == lit)
						end
					end
				end
			end
		end
		-- strips of one pixel, or thicker where a quest has so many areas that there would be over about 600
		local tall = 0
		for _, a in ipairs(shapes.regions) do
			a.low, a.high = 1, 0
			for _, c in ipairs(a.corners) do a.low, a.high = math.min(a.low, c[2]), math.max(a.high, c[2]) end
			tall = tall + math.max(0, a.high - a.low) * h
		end
		local step = math.max(1, math.ceil(tall / 600))
		each(shapes.regions, function (a)
			local key = {}
			for _, c in ipairs(a.corners) do table.insert(key, c[1] .. "," .. c[2]) end
			return table.concat(key, ";")
		end, function (a, on)
			for top = math.floor(a.low * h), math.ceil(a.high * h) - 1, step do
				local y = math.max(a.low + 0.0001, math.min(a.high - 0.0001, (top + step / 2) / h))
				local cross, j = {}, #a.corners
				for n = 1, #a.corners do
					local p, q = a.corners[n], a.corners[j]
					if (p[2] > y) ~= (q[2] > y) then table.insert(cross, (q[1] - p[1]) * (y - p[2]) / (q[2] - p[2]) + p[1]) end
					j = n
				end
				table.sort(cross)
				for n = 1, #cross - 1, 2 do
					local t = strips:Get()
					t:SetTexture(1, 0.8, 0.15, on and 0.5 or 0.18)
					t:ClearAllPoints()
					t:SetPoint("TOPLEFT", map, "TOPLEFT", cross[n] * w, -top)
					t:SetSize(math.max(1, (cross[n + 1] - cross[n]) * w), math.min(step, h - top))
				end
			end
		end)
		each(shapes.spots, function (s) return math.floor(s.x / 4) .. ":" .. math.floor(s.y / 4) end, function (s, on)
			local m = marks:Get()
			m:SetSize(s.big and RING_SIZE or TINY, s.big and RING_SIZE or TINY)
			m.icon:SetTexture(s.click and DIAMOND or SKULL)
			m.icon:SetSize(s.big and BIG or TINY, s.big and BIG or TINY)
			J.SetShown(m.ring, s.big)
			m:SetAlpha(on and 1 or 0.4)
			m:ClearAllPoints()
			m:SetPoint("CENTER", map, "TOPLEFT", s.x, -s.y)
		end)
	end

	function qm:Light(what)
		if self.lit == what or not self.spec then return end
		self.lit = what
		paint()
	end

	-- The mouse over an area names what is done there.
	local function areaAt(x, y)
		x, y = x / MAP_WIDTH, y / MAP_HEIGHT
		local px, py = x * map.width, y * map.height
		for _, s in ipairs(qm.shapes.spots) do
			local reach = s.big and RING_SIZE / 2 or 6
			if math.abs(s.x - px) < reach and math.abs(s.y - py) < reach then return s end
		end
		for _, a in ipairs(qm.shapes.regions) do if inside(a.corners, x, y) then return a end end
	end
	map.over = function (x, y)
		local a = x and areaAt(x, y)
		if a == qm.over then return end
		qm.over = a
		local row = a and rowOf(a.what)
		qm:Light(row and a.what or nil)
		if not row then GameTooltip:Hide() return end
		GameTooltip:SetOwner(map, "ANCHOR_CURSOR")
		GameTooltip:SetText(row.name, 1, 0.82, 0)
		if a.x and not a.one then GameTooltip:AddLine("One of its places", 0.75, 0.75, 0.75) end
		GameTooltip:Show()
	end
	-- The zones with an area, or with a pin where there is none.
	function qm.ZonesOf(spec)
		local list, has = {}, {}
		local function add(zone) if zone and not has[zone] and J.WORLD_ZONES[zone] then has[zone] = true table.insert(list, zone) end end
		for _, a in ipairs(spec.areas) do add(a.zone) end
		for _, s in ipairs(spec.pins) do add(s.zone) end
		return list
	end

	function qm:Hide()
		map:Hide()
		zones:Reset()
	end

	function qm:Draw(spec, width, y)
		self.spec, self.lit, self.over = spec, nil, nil
		zones:Reset()
		local look = spec.zone and J.WORLD_ZONES[spec.zone]
		if not look then map:Hide() return y end
		local list = qm.ZonesOf(spec)
		if #list > 1 then
			local x = 0
			for i = 1, math.min(#list, 12) do
				local b = zones:Get()
				b.zone = list[i]
				b:SetText((list[i] == spec.zone and "|cffffd200" or "|cffb0b0b0") .. J.WORLD_ZONES[list[i]].name .. "|r")
				local w = math.min(width, (b:GetFontString() and b:GetFontString():GetStringWidth() or 80) + 18)
				if x > 0 and x + w > width then x, y = 0, y + 20 end
				b:SetWidth(w)
				b:ClearAllPoints()
				b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
				x = x + w + 3
			end
			y = y + 21
		end
		local h = math.floor(width * MAP_HEIGHT / MAP_WIDTH)
		map:ClearAllPoints()
		map:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -y)
		map:Show()
		if map.zone ~= spec.zone or map.width ~= width then
			map.zone, map.width, map.height = spec.zone, width, h
			map:Begin({ folder = look.map, tile = look.tile, x = 0, y = 0, w = MAP_WIDTH, overlays = look.overlays })
		end
		self.shapes = layout(spec, width, h)
		paint()
		pins:Reset()
		local taken = {}
		local function pin(row, icon)
			if row.zone ~= spec.zone then return end
			local b = pins:Get()
			b.row = row
			b:SetSize(22, 22)
			b.icon:SetTexture(icon)
			b:SetFrameLevel(map.top:GetFrameLevel() + 2)
			b:ClearAllPoints()
			-- two in one spot: side by side
			local key = math.floor(row.x * 60) .. ":" .. math.floor(row.y * 60)
			b:SetPoint("CENTER", map, "TOPLEFT", row.x * width + (taken[key] or 0), -row.y * h)
			taken[key] = (taken[key] or 0) + 12
		end
		for _, s in ipairs(spec.pins) do pin(s, s.group == "end" and FINISH or s.drop and s.icon or START) end
		return y + h + 8
	end

	return qm
end

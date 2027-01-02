-- Tofu Worldview fork: the map in the pane of World's Quests page: where a quest is done. Reputations (TofuReputations.lua) uses it too, for the creatures and the people of a faction. Who starts it and who takes it back are shown on Exploration. The page is TofuQuestLog.lua; the server's part is src/JournalTofuQuestPlaces.cpp (command QAR).
--
-- The areas are the client's own quest data, which it draws only for quests in the log. 3.3.5a has no way to draw a polygon, so an area is filled with thin horizontal strips, and its outline is a picture of a line turned with texture coordinates.

local J = Journal
local Q = J.QUEST
local Unescape = J.Unescape

local MAP_WIDTH, MAP_HEIGHT = J.MAP_WIDTH, J.MAP_HEIGHT
local ICONS = "Interface\\Icons\\"
-- A spot of the work: a skull for what is killed, the purple diamond for what is clicked or reached; the red circle around it is Exploration's (icons.tga, 4 by 4, the 11th).
local SKULL, DIAMOND = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8", "Interface\\TargetingFrame\\UI-RaidTargetingIcon_3"
local RING = "Interface\\AddOns\\Journal\\Art\\World\\icons"
local LINE = "Interface\\AddOns\\Journal\\Art\\QuestLine" -- a white line with a clear edge, by tools/build_quest_icons.py
local RED, DARK = { 1, 0.2, 0.12 }, { 0.08, 0.02, 0 }
local BIG, RING_SIZE, TINY = 17, 32, 9
local PERSON = 20 -- a pin with a number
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

-- { enders = { { index, kind, entry, map, zone, area, x, y (0 to 1, nil off the map), here, name, place, where } }, areas = { { what, zone, here, corners = { { x, y } }, spawn } }, inside = { [what] = the instance's name }, clicked = { [an item's what] = true: it is picked up, nothing killed drops it } }, or nil from a server without it. what: K<creature, or -object>, I<item>, or O.
function J.LoadQuestPlaces(id, done)
	if places[id] and GetTime() - placesAt[id] < 60 then done(places[id]) return end
	J.Fetch("QAR" .. id, "QAR", { tostring(id) }, function (result)
		local out = { enders = {}, areas = {}, inside = {}, clicked = {} }
		local function at(v) v = tonumber(v) or -1 return v >= 0 and v / 1000 or nil end
		for _, r in ipairs(result.rows) do
			if r[1] == "E" then
				table.insert(out.enders, { index = r[2], kind = r[3], entry = r[4], map = r[5], zone = r[6], area = r[7], x = at(r[8]), y = at(r[9]), here = r[10] == 1,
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

-- What is to do and who takes it back, as rows of the pane: { icon, title, detail, item, group = "do" or "end", what, npc, zone, area, x, y, here, placed, done, name }. detail is J.LoadQuestDetail's.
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
			detail = where or "It has no fixed place: it appears during play.", map = e.map, npc = e.kind .. e.entry, zone = e.zone ~= 0 and e.zone or nil, area = e.area, x = e.x, y = e.y, here = e.here, placed = e.where ~= "" })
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

-- The part of a line from x1, y1 to x2, y2 inside 0, 0, w, h, or nil.
local function clip(x1, y1, x2, y2, w, h)
	local dx, dy, from, to = x2 - x1, y2 - y1, 0, 1
	for _, e in ipairs({ { -dx, x1 }, { dx, w - x1 }, { -dy, y1 }, { dy, h - y1 } }) do
		if e[1] == 0 then
			if e[2] < 0 then return nil end
		elseif e[1] < 0 then
			from = math.max(from, e[2] / e[1])
		else
			to = math.min(to, e[2] / e[1])
		end
	end
	if from >= to then return nil end
	return x1 + from * dx, y1 + from * dy, x1 + to * dx, y1 + to * dy
end

-- Lays the picture of a line on a texture, from x1, y1 to x2, y2 (pixels from the frame's top left), thick pixels wide. The texture is the upright box around the line; its corners get the places of the picture that fall there, and past the picture's edge the client repeats its rim, which is clear above and below the line.
local function drawLine(t, frame, x1, y1, x2, y2, thick)
	local dx, dy = x2 - x1, y2 - y1
	local long = math.sqrt(dx * dx + dy * dy)
	local c, s = 1, 0
	if long > 0 then c, s = dx / long, dy / long end
	-- a little longer than the edge, so that the corners close; the picture's line is 26 of its 32 pixels thick
	long, thick = long + thick * 0.5, thick * 32 / 26
	local bw, bh = (math.abs(c) * long + math.abs(s) * thick) / 2, (math.abs(s) * long + math.abs(c) * thick) / 2
	local function at(x, y) return (x * c + y * s) / long + 0.5, (y * c - x * s) / thick + 0.5 end
	local ulx, uly = at(-bw, -bh)
	local llx, lly = at(-bw, bh)
	local urx, ury = at(bw, -bh)
	local lrx, lry = at(bw, bh)
	t:SetTexCoord(ulx, uly, llx, lly, urx, ury, lrx, lry)
	t:ClearAllPoints()
	t:SetPoint("TOPLEFT", frame, "TOPLEFT", (x1 + x2) / 2 - bw, -((y1 + y2) / 2 - bh))
	t:SetSize(bw * 2, bh * 2)
end

-- The zones a map's spec (J.CreateQuestMap) has something in: an area, or a pin where there is none.
function J.QuestMapZones(spec)
	local list, has = {}, {}
	local function add(zone) if zone and not has[zone] and J.WORLD_ZONES[zone] then has[zone] = true table.insert(list, zone) end end
	for _, a in ipairs(spec.areas) do add(a.zone) end
	for _, s in ipairs(spec.pins) do add(s.zone) end
	return list
end

-- J.CreateQuestMap(parent): qm:Draw(spec, width, y) draws under y and returns the new y; qm:Light(what) lights one step's areas alone, nil all; qm:Hide(). The map is core's viewer (CoreMapViewer.lua); a button turns it gray (JournalCharDB.questTab.grayMap, until the Journal closes), and a quest with both what is killed and what is clicked or reached has a legend that hides either. spec = { quest, zone, steps = J.QuestSteps', areas, clicked, pins = rows of the pane to show in place of areas, for a quest without any (one with person = true is a numbered pin: { zone, x, y, number, name, title, place }), onPin = fn(row), onZone = fn(zone), small = true for the picture beside a quest's title, which stands still and has no buttons but Expand, left = where it starts, full = the width of the whole map, whose spots and regions the small one shows too, onSize = fn(), Expand, Shrink, a click on the small one, and a right click on the whole zone }. The zones with something in them get a button each when there are several.
function J.CreateQuestMap(parent)
	local qm = {}
	local map = J.CreateMapViewer(parent)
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
	local function pen(layer) return J.CreatePool(function () local t = map.top:CreateTexture(nil, layer) t:SetTexture(LINE) return t end) end
	local under, lines = pen("BORDER"), pen("ARTWORK") -- the outline's dark rim, and the outline
	qm.strips, qm.marks, qm.under, qm.lines = strips, marks, under, lines
	local view = map.view
	qm.view = view
	-- the kinds of work the player hid, of the quest shown
	local hidden = {}
	J.On("START_OVER", function () wipe(hidden) end)
	local function kindOf(what) return J.QuestWorkIsClicked(what, qm.spec.clicked) and "use" or "kill" end
	local KINDS = { { key = "kill", text = "To kill", icon = SKULL }, { key = "use", text = "To use or reach", icon = DIAMOND } }
	local legend = J.CreateMapLegend(parent, { isOn = function (key) return not hidden[key] end, toggle = function (key) hidden[key] = not hidden[key] or nil map:Redraw() end })
	qm.legend = legend
	-- a place of the zone's map (0 to 1) in pixels of the frame
	local function px(u) return (u * MAP_WIDTH - view.x) * view.zoom * map.width / MAP_WIDTH end
	local function py(v) return (v * MAP_HEIGHT - view.y) * view.zoom * map.width / MAP_WIDTH end
	local pins = J.CreatePool(function ()
		local b = CreateFrame("Button", nil, map.top)
		b.icon = b:CreateTexture(nil, "OVERLAY")
		b.icon:SetAllPoints(b)
		b:SetScript("OnEnter", function (self)
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(self.row.name or self.row.title, 1, 0.82, 0)
			GameTooltip:AddLine(self.row.group == "end" and "Takes it back" or "Starts it", 1, 1, 1)
			if self.row.detail then GameTooltip:AddLine(self.row.detail, 0.75, 0.75, 0.75, true) end
			if not qm.spec.small then GameTooltip:AddLine("Click to see it on Exploration.", 0.5, 0.8, 0.5) end
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", function () GameTooltip:Hide() end)
		b:SetScript("OnClick", function (self) if qm.spec.small then qm.spec.onSize() else qm.spec.onPin(self.row) end end)
		return b
	end)
	qm.pins = pins
	-- People, numbered as the page's list has them; those who stand together share a pin.
	local people = J.CreatePool(function ()
		local p = J.CreateMapPin(map.top, nil, PERSON)
		p.tip = function ()
			for _, v in ipairs(p.here) do
				GameTooltip:AddLine((v.number and v.number .. ". " or "") .. v.name, 1, 0.82, 0)
				if v.title then GameTooltip:AddLine(v.title, 0.8, 0.8, 0.8) end
				if v.place and v.place ~= J.WORLD_ZONES[v.zone].name then GameTooltip:AddLine("Inside " .. v.place, 0.8, 0.8, 0.8) end
			end
			if not qm.spec.small then GameTooltip:AddLine("Click to see it on Exploration.", 0.5, 0.8, 0.5) end
		end
		p.click = function () if qm.spec.small then qm.spec.onSize() else qm.spec.onPin(p.here[1]) end end
		return p
	end)
	qm.people = people
	local function drawPeople()
		people:Reset()
		for _, v in ipairs(qm.spec.pins) do
			local x, y = px(v.x), py(v.y)
			if v.person and v.zone == qm.spec.zone and x >= 0 and x <= map.width and y >= 0 and y <= map.height then
				local with
				for i = 1, people.used do
					local p = people.items[i]
					if math.abs(p.x - x) < PERSON / 2 and math.abs(p.y - y) < PERSON / 2 then with = p end
				end
				if with then
					table.insert(with.here, v)
					with.text:SetText((with.here[1].number or "") .. "+")
				else
					local p = people:Get()
					p.x, p.y, p.here = x, y, { v }
					p.text:SetText(v.number or "")
					p:SetFrameLevel(map.top:GetFrameLevel() + 2)
					p:ClearAllPoints()
					p:SetPoint("CENTER", map, "TOPLEFT", x, -y)
				end
			end
		end
	end
	local zones = J.CreatePool(function ()
		local b = J.CreateSettingButton(parent, "", 100, 18)
		b:SetScript("OnClick", function (self) PlaySound("igMainMenuOptionCheckBoxOn") qm.spec.onZone(self.zone) end)
		return b
	end)
	qm.zones = zones

	local function rowOf(what)
		for _, s in ipairs(qm.spec.steps) do if s.what == what then return s end end
	end

	local function sizeOf(n) return qm.spec.small and math.floor(n * 0.7 + 0.5) or n end -- marks on the small map

	-- What the map shows of the spec's zone: regions { what, corners } and spots { what, x, y, big, click, one }. The game's own areas are regions; one too small to see is a spot. Of the server's spawns, those close together are one spot, many near each other are a region around them, and the rest are a spot each. Up to FEW spots of a target are large, in a red circle; more are small ones without it. w and h are the whole zone's size without zoom, so that zooming in changes no group; an area of the game's own turns from a spot into its shape once it is large enough.
	local function layout(spec, w, h)
		local out, byWhat, order = { regions = {}, spots = {}, w = w, h = h }, {}, {}
		for _, a in ipairs(spec.areas) do
			if a.zone == spec.zone and not hidden[kindOf(a.what)] then
				local x1, x2, y1, y2 = 1, 0, 1, 0
				for _, c in ipairs(a.corners) do x1, x2, y1, y2 = math.min(x1, c[1]), math.max(x2, c[1]), math.min(y1, c[2]), math.max(y2, c[2]) end
				if #a.corners < 3 or (x2 - x1) * w * view.zoom < SMALL or (y2 - y1) * h * view.zoom < SMALL then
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
		under:Reset()
		lines:Reset()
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
		-- the regions in view, in pixels
		local shown, tall = {}, 0
		for _, a in ipairs(shapes.regions) do
			local key, at = {}, {}
			local x1, x2, y1, y2 = math.huge, -math.huge, math.huge, -math.huge
			for i, c in ipairs(a.corners) do
				local x, y = px(c[1]), py(c[2])
				key[i], at[i] = c[1] .. "," .. c[2], { x, y }
				x1, x2, y1, y2 = math.min(x1, x), math.max(x2, x), math.min(y1, y), math.max(y2, y)
			end
			if x2 > 0 and x1 < w and y2 > 0 and y1 < h then
				y1, y2 = math.max(0, y1), math.min(h, y2)
				tall = tall + y2 - y1
				table.insert(shown, { what = a.what, key = table.concat(key, ";"), at = at, y1 = y1, y2 = y2 })
			end
		end
		-- strips of one pixel, or thicker where there would be over about 600
		local step = math.max(1, math.ceil(tall / 600))
		each(shown, function (a) return a.key end, function (a, on)
			local at = a.at
			for top = math.floor(a.y1), math.ceil(a.y2) - 1, step do
				local y = math.max(a.y1 + 0.01, math.min(a.y2 - 0.01, top + step / 2))
				local cross, j = {}, #at
				for n = 1, #at do
					local p, q = at[n], at[j]
					if (p[2] > y) ~= (q[2] > y) then table.insert(cross, (q[1] - p[1]) * (y - p[2]) / (q[2] - p[2]) + p[1]) end
					j = n
				end
				table.sort(cross)
				for n = 1, #cross - 1, 2 do
					local left, right = math.max(0, cross[n]), math.min(w, cross[n + 1])
					if right > left then
						local t = strips:Get()
						t:SetTexture(1, 0.8, 0.15, on and 0.55 or 0.15)
						t:ClearAllPoints()
						t:SetPoint("TOPLEFT", map, "TOPLEFT", left, -top)
						t:SetSize(math.max(1, right - left), math.min(step, h - top))
					end
				end
			end
			local j = #at
			for n = 1, #at do
				local x1, y1, x2, y2 = clip(at[j][1], at[j][2], at[n][1], at[n][2], w, h)
				if x1 then
					for _, k in ipairs({ { under, DARK, qm.spec.small and 3.5 or 4.5 }, { lines, RED, qm.spec.small and 1.8 or 2.5 } }) do
						local t = k[1]:Get()
						t:SetVertexColor(k[2][1], k[2][2], k[2][3], on and 1 or 0.3)
						drawLine(t, map, x1, y1, x2, y2, k[3])
					end
				end
				j = n
			end
		end)
		each(shapes.spots, function (s) return math.floor(s.x / 4) .. ":" .. math.floor(s.y / 4) end, function (s, on)
			local x, y = px(s.x / shapes.w), py(s.y / shapes.h)
			if x < 0 or x > w or y < 0 or y > h then return end
			local m = marks:Get()
			local ring, icon = sizeOf(s.big and RING_SIZE or TINY), sizeOf(s.big and BIG or TINY)
			m:SetSize(ring, ring)
			m.icon:SetTexture(s.click and DIAMOND or SKULL)
			m.icon:SetSize(icon, icon)
			J.SetShown(m.ring, s.big)
			m:SetAlpha(on and 1 or 0.4)
			m:ClearAllPoints()
			m:SetPoint("CENTER", map, "TOPLEFT", x, -y)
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
		for _, s in ipairs(qm.shapes.spots) do
			local reach = s.big and sizeOf(RING_SIZE) / 2 or 6
			if math.abs(px(s.x / qm.shapes.w) - px(x)) < reach and math.abs(py(s.y / qm.shapes.h) - py(y)) < reach then return s end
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
	local function isGray() return JournalCharDB and JournalCharDB.questTab and JournalCharDB.questTab.grayMap and true or false end
	local function drawPins()
		pins:Reset()
		local taken = {}
		for _, s in ipairs(qm.spec.pins) do
			local x, y = px(s.x), py(s.y)
			if not s.person and s.zone == qm.spec.zone and x >= 0 and x <= map.width and y >= 0 and y <= map.height then
				local b = pins:Get()
				b.row = s
				b:SetSize(22, 22)
				b.icon:SetTexture(s.group == "end" and FINISH or s.drop and s.icon or START)
				b:SetFrameLevel(map.top:GetFrameLevel() + 2)
				b:ClearAllPoints()
				-- two in one spot: side by side
				local key = math.floor(x / 10) .. ":" .. math.floor(y / 10)
				b:SetPoint("CENTER", map, "TOPLEFT", x + (taken[key] or 0), -y)
				taken[key] = (taken[key] or 0) + 12
			end
		end
	end
	map.paint = function ()
		local on = isGray()
		for i = 1, map.pieces.used do
			local t = map.pieces.items[i]
			t:SetDesaturated(on)
			if on then t:SetVertexColor(0.6, 0.6, 0.6) else t:SetVertexColor(1, 1, 1) end
		end
		local full = qm.spec.small and qm.spec.full or map.width
		qm.shapes = layout(qm.spec, full, full * MAP_HEIGHT / MAP_WIDTH)
		paint()
		drawPins()
		drawPeople()
	end
	-- Expand and Shrink. The wheel does one thing in each size: it scrolls the page over the small map, and zooms the large one, where it stops at the whole zone.
	local size = J.CreateSettingButton(map.top, "Expand", 62, 20)
	size:SetPoint("TOPRIGHT", map, "TOPRIGHT", -5, -5)
	size:SetScript("OnClick", function () PlaySound("igMainMenuOptionCheckBoxOn") qm.spec.onSize() end)
	J.SetTooltip(size, function (tip)
		tip:SetText(qm.spec.small and "Expand" or "Shrink", 1, 0.82, 0)
		tip:AddLine(qm.spec.small and "Opens the map large, where the mouse wheel zooms and a drag moves it." or "Back to the quest. So does a right click on the whole zone.", 1, 1, 1, true)
	end)
	qm.size = size
	map.click = function () if qm.spec.small then qm.spec.onSize() end end
	map.onUp = function () if not qm.spec.small and qm.spec.onSize then qm.spec.onSize() end end

	local gray = J.CreateSettingButton(map.bar, "Gray", 44, 20)
	gray:SetPoint("LEFT", map.bar, "RIGHT", 2, 0)
	gray:SetScript("OnClick", function ()
		PlaySound("igMainMenuOptionCheckBoxOn")
		JournalCharDB.questTab = JournalCharDB.questTab or {}
		JournalCharDB.questTab.grayMap = not isGray() or nil
		map:Redraw()
	end)
	J.SetTooltip(gray, "Turns the map gray, so that the areas stand out. Click again for its colors.")
	map.buttons.gray = gray
	qm.controls = map.buttons

	function qm:Hide()
		map:Hide()
		legend:Hide()
		zones:Reset()
	end

	function qm:Draw(spec, width, y)
		self.spec, self.lit, self.over = spec, nil, nil
		zones:Reset()
		local look = spec.zone and J.WORLD_ZONES[spec.zone]
		if not look then self:Hide() return y end
		local list = J.QuestMapZones(spec)
		if #list > 1 and not spec.small then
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
		if qm.quest ~= spec.quest then hidden = {} end
		local has = {}
		for _, a in ipairs(spec.areas) do if a.zone == spec.zone then has[kindOf(a.what)] = true end end
		local both = not spec.small and has.kill and has.use and true or false
		J.SetShown(legend, both)
		if both then
			legend:ClearAllPoints()
			legend:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -y)
			legend:Set(KINDS, width)
			y = y + J.MAP_LEGEND_HEIGHT + 2
		end
		local h = math.floor(width * MAP_HEIGHT / MAP_WIDTH)
		map:ClearAllPoints()
		map:SetPoint("TOPLEFT", parent, "TOPLEFT", spec.left or 0, -y)
		map:Show()
		map:SetStill(spec.small)
		size:SetText(spec.small and "Expand" or "Shrink")
		J.SetShown(size, spec.onSize ~= nil)
		size:SetFrameLevel(map.top:GetFrameLevel() + 8) -- over the pins
		qm.quest, map.width, map.height = spec.quest, width, h
		map:SetMap({ folder = look.map, tile = look.tile, overlays = look.overlays, x = 0, y = 0, w = MAP_WIDTH }, (spec.quest or "") .. ":" .. spec.zone .. (spec.small and ":small" or ""))
		return y + h + 8
	end

	return qm
end

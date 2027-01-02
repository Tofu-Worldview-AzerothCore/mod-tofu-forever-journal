-- Tofu Worldview fork: the map on an instance's page, with its bosses, rares, and ways in, and the player's own place while inside.
--
-- Two kinds of maps. Wrath's instances use the client's own (Interface\WorldMap). 3.3.5a has none of the Classic and Burning Crusade ones, so those are pictures of ours in Art\Instances, drawn by tools/build_instance_maps.py: models of the instance's levels, seen from above at an angle. The same tool writes InstanceMapData.lua, by map ID:
--   pages = how many pictures there are, Art\Instances\<map>_<page>; or folder and floors: the client's map folder and its floors, one a page (0: the map without floors), and boxes, one a floor: { y from, to, x from, to }, what of the world its picture shows
--   bosses, rares = { [boss key or creature] = { page, x, y } }, on a page of 1002 x 668
--   ways = { { page, x, y } }: where players come in
--   ends = { { page, x, y, the page it goes on at, pair } }: a way from one page to another, once at each end. Ways inside one page are the dashed lines of the picture
--   levels: for the place of the player and of what the server lists. x on the page = ox + ux * X + uy * Y, y on it = oy + vx * X + vy * Y - vz * Z, with X, Y, Z in the world. The rest is its floor (CoreMapModel.lua, J.LevelAt).
-- Everything lies on the map itself, which fills the pane. At the top right: Flat or 3D, the instance as a model in place of the picture (InstanceModelData.lua, CoreMapModel.lua). At the bottom left: zoom and Reset. At the bottom right: the page, where there are several, and Floors apart where there is such a model. A legend at the top left shows or hides each kind of pin (CoreMapViewer.lua). The choices are in JournalDB until the Journal closes: mapSolid, mapApart, and mapHidden: { [kind] = whether it is hidden }, the kinds the player clicked.
-- Quest givers, vendors, chests, and quest mobs come from the server (TofuInstancePoints.lua), inside and outside, and so does every place of the picked rare. Those of one kind that would cover each other are one pin with their number.
-- An instance that has a place outside (INSTANCE_OUTSIDE in InstanceModelData.lua) has a button Outside (Dungeon or Raid while the outside is shown), which swaps the inside for what leads to its door, such as Blackrock Mountain, flat and in 3D, with the doors of every instance there, its rares, and the ways in from the zones; another click goes back. Its flat picture is one of ours too, under the place's number (OUTSIDE_MAPS, written by tools/build_outside_maps.py): doors and ways = { { page, x, y } } in the order of the model's, rares as above, and whole, which places the player.
-- The player's place comes from the client on its own maps, and from the server (DMP, src/JournalTofuInstanceMap.cpp) on ours, in 3D, and outside, because GetPlayerMapPosition knows only places with a map.

local J = Journal
local setShown = J.SetShown

local WIDTH, HEIGHT, TILE = 1002, 668, 256
local ART = "Interface\\AddOns\\Journal\\Art\\Instances\\"
local SPREAD = 20
local INSET = 7         -- the buttons on the map, from its edge
local MAX_ZOOM = 3
local UNHEARD = 3       -- after this many questions in a row without an answer the server isn't asked again
local ASK = 2           -- seconds between two looks at where the player is
-- the pins on pins.tga, 8 in a row
local BOSS, DEAD, RARE, WAY, END, POINT = 0, 1, 2, 3, 4, 5
local PAIRS = { "A", "B", "C", "D", "F", "G", "H", "J", "K", "L", "M", "N", "P", "Q", "R", "S", "T", "U", "V", "W" }

function J.HasInstanceMap(inst)
	return inst and J.INSTANCE_MAPS[inst.map] ~= nil or false
end

local function pagesOf(map)
	return map.floors and #map.floors or map.pages
end

-- Where a boss is: { page, x, y }, or nil when nobody knows.
local function placeOf(map, boss)
	if boss.rare then return map.rares[boss.display] end
	return map.bosses[boss.key]
end

function J.OnInstanceMap(inst, boss)
	local map = inst and J.INSTANCE_MAPS[inst.map]
	return map and placeOf(map, boss) ~= nil or false
end

-----------------------------------------
-- the player's level on a drawn map

-- The page and place of x, y, z in the world, and which way is forward there (facing: 0 north, a quarter turn west). nil where no level has a floor near.
function J.PlaceOnInstanceMap(map, x, y, z, facing)
	local best = J.LevelAt(map.levels, x, y, z)
	if not best then return nil end
	local north, west = math.cos(facing or 0), math.sin(facing or 0)
	local right, down = best.ux * north + best.uy * west, best.vx * north + best.vy * west
	return best.page, best.ox + best.ux * x + best.uy * y, best.oy + best.vx * x + best.vy * y - best.vz * z, math.atan2(-right, -down)
end

-- The same on the client's own maps, whose floors lie over each other in x and y: the floor of the nearest boss, rare, or way in, of those whose picture holds the place. By their places in the 3D model, as nothing else tells the heights.
local HEIGHT_COUNTS = 3 -- a yard up or down is as far as three along the floor
local function placeOnPainted(map, id, x, y, z)
	local model = J.INSTANCE_MODELS[id]
	local at = model and J.PlaceInMapModel(id, x, y, z)
	local page, gap
	local function near(place, there)
		local box = place and there and map.boxes[place[1]]
		if not box or y < box[1] or y > box[2] or x < box[3] or x > box[4] then return end
		local far = (at[1] - there[1]) ^ 2 + (at[2] - there[2]) ^ 2 + ((at[3] - there[3]) * HEIGHT_COUNTS) ^ 2
		if not gap or far < gap then page, gap = place[1], far end
	end
	if at and #map.floors > 1 then
		for key, place in pairs(map.bosses) do near(place, model.bosses[key]) end
		for entry, place in pairs(map.rares or {}) do near(place, model.rares and model.rares[entry]) end
		if #map.ways == 1 and #model.ways == 1 then near(map.ways[1], model.ways[1]) end
	end
	page = page or #map.floors == 1 and 1
	local box = page and map.boxes[page]
	if not box or y < box[1] or y > box[2] or x < box[3] or x > box[4] then return nil end
	return page, (box[2] - y) / (box[2] - box[1]) * WIDTH, (box[4] - x) / (box[4] - box[3]) * HEIGHT
end

-- The same on the flat map of a place outside: x on the page = ox + ux * X + uy * Y, y on it = oy + vx * X + vy * Y - vz * Z, with X, Y, Z in its 3D model.
local function placeOutside(id, x, y, z, facing)
	local w = J.OUTSIDE_MAPS[id].whole
	local at, ahead = J.PlaceInMapModel(id, x, y, z, facing)
	local function on(p) return w.ox + w.ux * p[1] + w.uy * p[2], w.oy + w.vx * p[1] + w.vy * p[2] - w.vz * p[3] end
	local px, py = on(at)
	local ax, ay = on(ahead)
	return 1, px, py, math.atan2(px - ax, py - ay)
end

-- Where a place of the world is on an instance's flat map: page, x, y; nil where no picture has it.
function J.PlaceOnFlatMap(id, x, y, z)
	local map = J.INSTANCE_MAPS[id]
	if map.folder then return placeOnPainted(map, id, x, y, z) end
	return J.PlaceOnInstanceMap(map, x, y, z)
end

-----------------------------------------
-- the pane

local pane = CreateFrame("Frame")
local state = { page = 1, zoom = 1, left = 0, top = 0, wide = 640 }

local view = CreateFrame("ScrollFrame", nil, pane)
view:SetPoint("CENTER", pane, "CENTER", 0, 0)
view:EnableMouse(true)
view:EnableMouseWheel(true)
local sheet = CreateFrame("Frame", nil, view)
view:SetScrollChild(sheet)
sheet:SetSize(10, 10)
local top = CreateFrame("Frame", nil, sheet) -- the pins, over the picture
top:SetAllPoints(sheet)
local edge = CreateFrame("Frame", nil, pane)
edge:SetAllPoints(view)
J.SetBox(edge, 14, nil, nil, { 0.62, 0.5, 0.3, 1 })
edge:EnableMouse(false)
edge:SetFrameLevel(view:GetFrameLevel() + 12)

local pictures = J.CreatePool(function () return sheet:CreateTexture(nil, "BACKGROUND") end)

local turnTo, draw

local pins = J.CreatePool(function () return J.CreateMapPin(top, function (delta) view:GetScript("OnMouseWheel")(view, delta) end) end)

local bar = CreateFrame("Frame", nil, pane) -- the buttons, over the map and its pins
bar:SetAllPoints(view)
bar:SetFrameLevel(view:GetFrameLevel() + 24)

-- The 3D model lies where the picture is, with pins of its own.
local solid = J.CreateMapModel(pane)
solid:SetAllPoints(view)
solid:Hide()
local solidPins = J.CreatePool(function () return J.CreateMapPin(solid.over, function (delta) ModelViewLib.Zoom(solid, delta) end) end)

local arrow, solidArrow = J.CreatePlayerMark(top), J.CreatePlayerMark(solid.over)

-----------------------------------------
-- the page menu

local function outside() return J.INSTANCE_MODELS[J.INSTANCE_OUTSIDE[state.id]] end
-- The flat map that is shown, or would be.
local function flatId() return state.outside and J.INSTANCE_OUTSIDE[state.id] or state.id end
local function flatMap() if state.outside then return J.OUTSIDE_MAPS[flatId()] end return J.INSTANCE_MAPS[state.id] end
-- The 3D model that is shown, or would be.
local function modelId() return state.outside and J.INSTANCE_OUTSIDE[state.id] or state.id end
local function isSolid() return J.INSTANCE_MODELS[modelId()] ~= nil and (JournalDB.mapSolid or not flatMap()) or false end
local function pageCount(map) return (state.outside or isSolid()) and 1 or pagesOf(map) end

local function pageName(map, i)
	local ctx = J.ctx
	if map.floors then
		return _G["DUNGEON_FLOOR_" .. map.folder:upper() .. map.floors[i]] or ("Floor " .. i)
	end
	-- a page that holds the bosses of one wing alone has the wing's name
	if ctx and ctx.inst and #ctx.inst.wings > 0 then
		local wing, shared, pagesOfWing = nil, false, {}
		for _, boss in ipairs(ctx.bosses or {}) do
			local place = not boss.rare and placeOf(map, boss)
			if place then
				if place[1] == i then
					if wing and wing ~= boss.wing then shared = true end
					wing = boss.wing
				end
				pagesOfWing[boss.wing] = pagesOfWing[boss.wing] or {}
				pagesOfWing[boss.wing][place[1]] = true
			end
		end
		local w = wing and not shared and ctx.inst.wings[wing + 1]
		if w then
			local nth, count = 0, 0
			for p = 1, map.pages do
				if pagesOfWing[wing][p] then
					count = count + 1
					if p <= i then nth = nth + 1 end
				end
			end
			return count > 1 and (w.name .. ", part " .. nth) or w.name
		end
	end
	return "Part " .. i
end

local after = J.CreateButton(bar, ">", 24, 20)
after:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -INSET, INSET)
after:SetScript("OnClick", function () turnTo(state.page + 1) end)
local menu = J.CreateDropdown(bar, 150, function ()
	local items = {}
	for i = 1, pageCount(state.map) do
		table.insert(items, { text = pageName(state.map, i), checked = state.page == i, func = function () turnTo(i) end })
	end
	return items
end)
menu:SetHeight(20)
menu:SetPoint("RIGHT", after, "LEFT", -2, 0)
local before = J.CreateButton(bar, "<", 24, 20)
before:SetPoint("RIGHT", menu, "LEFT", -2, 0)
before:SetScript("OnClick", function () turnTo(state.page - 1) end)
local toApart = J.CreateSettingButton(bar, "Floors apart", 108, 20)
toApart:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -INSET, INSET)
J.SetTooltip(toApart, "Lift every floor off the one below, or put them back.")

local views = J.CreateSwitch(bar, function (key)
	local solidOn = key == "solid" or nil
	if (JournalDB.mapSolid or nil) == solidOn then return end
	JournalDB.mapSolid = solidOn
	state.player, state.spot, state.follow = nil, nil, nil
	draw()
end)
views:SetPoint("TOPRIGHT", bar, "TOPRIGHT", -INSET, -INSET)
local toOutside = J.CreateSwitch(bar, function ()
	state.outside = not state.outside or nil
	state.player, state.spot = nil, nil
	draw()
end)
toOutside:SetPoint("RIGHT", views, "LEFT", -6, 0)

-- Zoom and Reset, the same for both kinds of maps.
local zoomTo
local function zoomBy(steps) if isSolid() then ModelViewLib.Zoom(solid, steps) else zoomTo(state.zoom * 1.25 ^ steps, view:GetWidth() / 2, view:GetHeight() / 2) end end
local minus = J.CreateButton(bar, "-", 24, 20)
minus:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", INSET, INSET)
minus:SetScript("OnClick", function () zoomBy(-1) end)
J.SetTooltip(minus, "Zoom out")
local plus = J.CreateButton(bar, "+", 24, 20)
plus:SetPoint("LEFT", minus, "RIGHT", 2, 0)
plus:SetScript("OnClick", function () zoomBy(1) end)
J.SetTooltip(plus, "Zoom in")
local reset = J.CreateButton(bar, "Reset", 56, 20)
reset:SetPoint("LEFT", plus, "RIGHT", 2, 0)
reset:SetScript("OnClick", function ()
	if isSolid() then ModelViewLib.Reset(solid) return end
	state.zoom, state.left, state.top = 1, 0, 0
	draw()
end)
J.SetTooltip(reset, function (tip)
	tip:SetText("Reset", 1, 1, 1)
	for line in ((isSolid() and ModelViewLib.HINT or "Mouse wheel: zoom  Drag: move") .. "  "):gmatch("(.-)  ") do tip:AddLine(line, 0.8, 0.8, 0.8) end
end)

-----------------------------------------
-- the legend: kinds of pins, shown or hidden

local OFF = { vendor = true, chest = true, mob = true } -- hidden until the player asks for them (Chris, 2026-12-28 and 30)
local function kindShown(kind)
	local hidden = JournalDB.mapHidden and JournalDB.mapHidden[kind]
	if hidden == nil then hidden = OFF[kind] end
	return not hidden
end
local legend = J.CreateMapLegend(bar, { isOn = kindShown, toggle = function (kind)
	JournalDB.mapHidden = JournalDB.mapHidden or {}
	JournalDB.mapHidden[kind] = kindShown(kind)
	draw()
end })
legend:SetPoint("TOPLEFT", bar, "TOPLEFT", INSET, -INSET)
local function cell(i) return { i / 8, (i + 1) / 8, 0, 1 } end
local KINDS = {
	{ key = "boss", text = "Bosses", icon = ART .. "pins", coords = cell(BOSS) },
	{ key = "rare", text = "Rares", icon = "Interface\\TargetingFrame\\UI-TargetingFrame-Skull" },
	{ key = "way", text = "Entrances", icon = ART .. "pins", coords = cell(WAY) },
	{ key = "quest", text = "Quest Givers", icon = "Interface\\GossipFrame\\AvailableQuestIcon" },
	{ key = "target", text = "Quest Mobs", icon = "Interface\\Icons\\Ability_DualWield", coords = { 0.08, 0.92, 0.08, 0.92 } },
	{ key = "mob", text = "Common Quest Mobs", icon = "Interface\\Icons\\Ability_Warrior_Challange", coords = { 0.08, 0.92, 0.08, 0.92 } },
	{ key = "vendor", text = "Vendors", icon = "Interface\\GossipFrame\\VendorGossipIcon" },
	{ key = "chest", text = "Chests", icon = "Interface\\Icons\\INV_Box_02", coords = { 0.08, 0.92, 0.08, 0.92 } },
}
local ICONS = {}
for _, k in ipairs(KINDS) do ICONS[k.key] = k.icon end
local KINDS_OUTSIDE = {
	{ key = "door", text = "Dungeons and Raids", icon = ART .. "pins", coords = cell(END) },
	{ key = "rare", text = "Rares", icon = "Interface\\TargetingFrame\\UI-TargetingFrame-Skull" },
	{ key = "path", text = "Ways In", icon = ART .. "pins", coords = cell(WAY) },
}
for _, k in ipairs(KINDS) do if k.key == "quest" or k.key == "target" or k.key == "mob" then table.insert(KINDS_OUTSIDE, k) end end

-----------------------------------------
-- what the server knows of the instance

-- Asks once for each key and draws again when the answer comes; state[slot].list is it, nil until then.
local function ask(slot, key, load)
	if state[slot] and state[slot].key == key then return end
	local mine, late = { key = key }, false
	state[slot] = mine
	load(function (list)
		mine.list, mine.failed = list, list == nil
		if late and state[slot] == mine and pane:IsVisible() then draw() end
	end)
	late = true
end

local function askServer()
	local ctx = J.ctx
	local key = ctx.inst.id .. ":" .. ctx.variant.id .. ":" .. (J.state or 18)
	ask("points", key, function (done) J.LoadInstancePoints(ctx.inst, ctx.variant, done, true) end)
	local place = J.INSTANCE_OUTSIDE[state.id]
	if state.outside and place then ask("around", place .. ":" .. (J.state or 18), function (done) J.LoadInstancePoints({ id = place }, nil, done, true) end) end
	ask("quests", ctx.inst.id, function (done)
		J.LoadQuests(ctx.inst, function (list)
			local names = {}
			for _, q in ipairs(list or {}) do names[q.id] = q.name end
			done(list and names)
		end)
	end)
	local rare = ctx.boss and ctx.boss.rare and ctx.boss
	if rare then ask("spots", key .. ":" .. rare.key, function (done) J.LoadRarePlaces(ctx.inst, rare, ctx.variant, done) end) else state.spots = nil end
end

-- { { a point, its place } } for every point that has one, on the shown kind of map: { page, x, y }, or { x, y, z, lift }.
local function placed(points, inSolid)
	local out = {}
	for _, p in ipairs(points or {}) do
		local at
		if inSolid then
			at = J.PlaceInMapModel(modelId(), p.x, p.y, p.z)
			if at and not state.outside then at[4] = J.LiftInMapModel(state.id, p.x, p.y, p.z) end
		elseif state.outside then
			at = { placeOutside(flatId(), p.x, p.y, p.z, 0) }
		else
			local page, x, y = J.PlaceOnFlatMap(state.id, p.x, p.y, p.z)
			at = page and { page, x, y }
		end
		if at then table.insert(out, { p, at }) end
	end
	return out
end

local function dressPoint(b, point)
	b.point = point
	b.tip = function ()
		local points = { point }
		for _, other in ipairs(b.others or {}) do table.insert(points, other.point) end
		J.InstancePointTip(points, state.quests and state.quests.list or {})
	end
	if point.kind == "quest" then b.click = function () J.Show({ boss = false, trash = false, target = false, tab = "quests" }) end end
	if point.kind == "target" then b.click = function () J.Show({ boss = false, trash = false, target = J.ctx.inst.id .. ":" .. point.creature, tab = "overview" }) end end
end

-----------------------------------------
-- drawing

local function scale()
	return state.wide / WIDTH * state.zoom
end

local function scrollTo(left, up)
	local w, h = state.wide * state.zoom, state.wide * state.zoom * HEIGHT / WIDTH
	state.left = math.max(0, math.min(w - view:GetWidth(), left))
	state.top = math.max(0, math.min(h - view:GetHeight(), up))
	view:SetHorizontalScroll(state.left)
	view:SetVerticalScroll(state.top)
end

local function drawPicture()
	local map, s = flatMap(), scale()
	pictures:Reset()
	sheet:SetSize(WIDTH * s, HEIGHT * s)
	if map.folder then
		local floor = map.floors[state.page]
		local path = "Interface\\WorldMap\\" .. map.folder .. "\\" .. map.folder .. (floor > 0 and floor .. "_" or "")
		for i = 0, 11 do
			local x, y = i % 4 * TILE, math.floor(i / 4) * TILE
			local w, h = math.min(TILE, WIDTH - x), math.min(TILE, HEIGHT - y)
			local t = pictures:Get()
			t:SetTexture(path .. (i + 1))
			t:SetTexCoord(0, w / TILE, 0, h / TILE)
			t:ClearAllPoints()
			t:SetPoint("TOPLEFT", sheet, "TOPLEFT", x * s, -y * s)
			t:SetSize(w * s, h * s)
		end
	else
		local t = pictures:Get()
		t:SetTexture(ART .. flatId() .. "_" .. (state.outside and 1 or state.page))
		t:SetTexCoord(0, 1, 0, 1)
		t:ClearAllPoints()
		t:SetPoint("TOPLEFT", sheet, "TOPLEFT", 0, 0)
		t:SetSize(WIDTH * s, HEIGHT * s)
	end
end

local function look(b, picked, kind, text, icon)
	b.Look(kind, text, icon or kind == RARE, picked)
end

-- Puts a pin at a place of the page, beside those already there.
local function pinAt(taken, x, y, picked, kind, text, icon)
	local b, s = pins:Get(), scale()
	x, y = x * s, y * s
	local free
	repeat
		free = true
		for _, p in ipairs(taken) do
			if math.abs(p[1] - x) < SPREAD - 1 and math.abs(p[2] - y) < SPREAD - 1 then
				x, free = p[1] + SPREAD, false
			end
		end
	until free
	table.insert(taken, { x, y })
	b:ClearAllPoints()
	b:SetPoint("CENTER", sheet, "TOPLEFT", x, -y)
	b:SetFrameLevel(top:GetFrameLevel() + (picked and 6 or 3))
	look(b, picked, kind, text, icon)
	return b
end

local function bossTip(ctx, boss, killed, spot)
	GameTooltip:SetText(boss.name)
	if boss.rare then GameTooltip:AddLine("Rare: it isn't there every run.", 0.75, 0.75, 1) end
	if spot and spot.chance < 9995 then GameTooltip:AddLine("In this place " .. J.Chance(spot.chance) .. " of the time.", 1, 1, 1) end
	if spot and spot.other then GameTooltip:AddLine("Otherwise " .. spot.other .. ".", 0.6, 0.6, 0.6) end
	local key = ctx.inst.raid and "raids" or "dungeons"
	local done = J.BossDefeated(ctx.inst, boss, J.ViewFor(key))
	if killed then
		GameTooltip:AddLine("Killed in the current lockout.", 1, 1, 1)
	elseif done ~= nil then
		GameTooltip:AddLine(done and "Defeated before" or "Not defeated yet", done and 0.25 or 0.6, done and 1 or 0.6, done and 0.25 or 0.6)
	end
end

-- fn(boss, number, killed) for every boss of the page's difficulty, numbered as in the list beside the map; a rare has no number.
local function eachBoss(fn)
	local ctx, number = J.ctx, 0
	local st = ctx.status and ctx.status.inst == ctx.inst.id and ctx.status.value or nil
	for _, boss in ipairs(ctx.bosses or {}) do
		if J.BossOnVariant(boss, ctx.variant) then
			if not boss.rare then number = number + 1 end
			fn(boss, not boss.rare and number or nil, J.Killed(st, ctx.variant, boss))
		end
	end
end

local function dressBoss(b, boss, killed, spot)
	b.tip = function () bossTip(J.ctx, boss, killed, spot) end
	b.click = function () J.Show({ boss = boss.key, tab = "map" }) end
end

-- Whether a boss has a pin: by the legend, and always when it is the picked one.
local function pinned(boss)
	return J.view.boss == boss.key or kindShown(boss.rare and "rare" or "boss")
end

-- fn(place, spot) for every pin of a boss: the picked rare's places from the server, else the one place of the map's own data.
local function eachSpot(boss, place, inSolid, fn)
	local spots = boss.rare and J.view.boss == boss.key and placed(state.spots and state.spots.list, inSolid) or {}
	for _, s in ipairs(spots) do fn(s[2], s[1]) end
	if #spots == 0 and place then fn(place) end
end

-- Whether a point is one of the quest mob that is picked, which has its pins whatever the legend says.
local function pickedPoint(point)
	local target = J.ctx.target
	return target ~= nil and point.kind == "target" and point.creature == target.creature
end

-- Whether a point is the quest giver a link asked for (J.view.npc), which has a red ring and its pins whatever the legend says.
local function askedPoint(point)
	return point.npc ~= nil and J.view.npc == J.ctx.inst.id .. ":" .. point.npc
end

-- Turns the flat map to the page of the quest giver just asked for, once the server's points are here.
local function turnToAsked()
	local list = state.seek and state.points and state.points.list
	if not list then return end
	state.seek = nil
	local first
	for _, p in ipairs(list) do
		local page = askedPoint(p) and J.PlaceOnFlatMap(state.id, p.x, p.y, p.z)
		if page == state.page then return end
		first = first or page
	end
	if first then state.page, state.zoom, state.left, state.top = first, 1, 0, 0 end
end

-- The legend has only the kinds that this map has.
local function drawLegend(rares, ways, points)
	local room = math.max(120, bar:GetWidth() - (views:GetWidth() or 90) - (outside() and (toOutside:GetWidth() or 50) + 6 or 0) - 2 * INSET - 10)
	if state.outside then
		local kinds = {}
		local any = { door = true, path = true, rare = rares ~= nil }
		for _, p in ipairs(points) do any[p[1].kind] = true end
		for _, k in ipairs(KINDS_OUTSIDE) do if any[k.key] then table.insert(kinds, k) end end
		return legend:Set(kinds, room)
	end
	local kinds, any = {}, { boss = true, way = next(ways) ~= nil }
	eachBoss(function (boss) any.rare = any.rare or boss.rare and rares and rares[boss.display] ~= nil end)
	for _, p in ipairs(points) do any[p[1].kind] = true end
	for _, k in ipairs(KINDS) do if any[k.key] then table.insert(kinds, k) end end
	legend:Set(kinds, room)
end

-- The instance on a map of the server, by its Journal page; the one that is shown when two share it.
local function instanceOn(map)
	if J.ctx.inst.map == map then return J.ctx.inst end
	local found
	J.LoadInstances(function (_, list)
		for _, inst in ipairs(list or {}) do found = found or inst.map == map and inst or nil end
	end)
	return found
end

-- pin(kind, letter, key, place in the model) for every pin of the place outside; it returns the pin, or nil where the map has no spot for it. key: the number of the way, the number of the door, or the rare's creature.
local function eachOutside(model, pin)
	for i, p in ipairs(kindShown("path") and model.ways or {}) do
		local b = pin(WAY, "W", i, p)
		if b then b.tip = function () GameTooltip:SetText("From " .. p.text) end end
	end
	for i, p in ipairs(kindShown("door") and model.doors or {}) do
		local inst = instanceOn(p.map)
		local b = pin(END, "D", i, p)
		if b then
			b.tip = function ()
				GameTooltip:SetText(inst and inst.name or "A dungeon")
				if p.text then GameTooltip:AddLine(p.text, 1, 1, 1) end
				if inst then GameTooltip:AddLine(p.map == state.id and "Click for the map inside." or "Click to open its page.", 0.5, 1, 0.5) end
			end
			if p.map == state.id then
				b.click = function () state.outside = nil draw() end
			elseif inst then
				b.click = function () J.OpenInstance(inst.id) end
			end
		end
	end
	for entry, p in pairs(kindShown("rare") and model.rares or {}) do
		local b = pin(RARE, nil, entry, p)
		if b then
			b.tip = function ()
				GameTooltip:SetText(model.names[entry])
				GameTooltip:AddLine("Rare: it isn't always there.", 0.75, 0.75, 1)
			end
		end
	end
end

-- The points of the page that is shown, those of a kind that would cover each other as one pin.
local function drawPoints(points, page, taken)
	local near, stacks = SPREAD / scale(), {}
	for _, s in ipairs(points) do
		local point, p, stack = s[1], s[2], nil
		local own = askedPoint(point) and "red" or pickedPoint(point)
		if p[1] == page and (own or kindShown(point.kind)) then
			for _, other in ipairs(own and {} or stacks) do
				if other[1].kind == point.kind and not other[4] and (other[2][2] - p[2]) ^ 2 + (other[2][3] - p[3]) ^ 2 < near ^ 2 then stack = other break end
			end
			if stack then table.insert(stack[3], { point = point }) else table.insert(stacks, { point, p, {}, own }) end
		end
	end
	for _, stack in ipairs(stacks) do
		local b = pinAt(taken, stack[2][2], stack[2][3], stack[4], POINT, nil, ICONS[stack[1].kind])
		b.Stack(#stack[3] > 0 and stack[3] or nil)
		dressPoint(b, stack[1])
	end
end

local function drawPins(points)
	local map, taken = state.map, {}
	pins:Reset()
	if state.outside then
		local flat = flatMap()
		eachOutside(outside(), function (kind, letter, key)
			local p = (kind == WAY and flat.ways or kind == END and flat.doors or flat.rares)[key]
			return p and pinAt(taken, p[2], p[3], false, kind, letter)
		end)
		return drawPoints(points, 1, taken)
	end
	for _, p in ipairs(kindShown("way") and map.ways or {}) do
		if p[1] == state.page then
			pinAt(taken, p[2], p[3], false, WAY, "E").tip = function () GameTooltip:SetText("Entrance") end
		end
	end
	for _, p in ipairs(map.ends or {}) do
		if p[1] == state.page then
			local b = pinAt(taken, p[2], p[3], false, END, PAIRS[(p[5] - 1) % #PAIRS + 1])
			b.tip = function ()
				GameTooltip:SetText("Goes on at " .. pageName(map, p[4]))
				GameTooltip:AddLine("Click to go there.", 1, 1, 1)
			end
			b.click = function () turnTo(p[4]) end
		end
	end
	eachBoss(function (boss, number, killed)
		if not pinned(boss) then return end
		eachSpot(boss, placeOf(map, boss), false, function (p, spot)
			if p[1] ~= state.page then return end
			dressBoss(pinAt(taken, p[2], p[3], J.view.boss == boss.key, killed and DEAD or boss.rare and RARE or BOSS, number), boss, killed, spot)
		end)
	end)
	drawPoints(points, state.page, taken)
end

local function drawSolid(model, points)
	local list = {}
	solidPins:Reset()
	local function put(p, picked, kind, text, icon, group)
		local b = solidPins:Get()
		look(b, picked, kind, text, icon)
		table.insert(list, { b, p, picked, group })
		return b
	end
	local function putPoints()
		for _, s in ipairs(points) do
			local own = askedPoint(s[1]) and "red" or pickedPoint(s[1])
			if own or kindShown(s[1].kind) then dressPoint(put(s[2], own, POINT, nil, ICONS[s[1].kind], not own and s[1].kind or nil), s[1]) end
		end
	end
	if state.outside then
		eachOutside(model, function (kind, letter, i, place)
			return put(place, false, kind, letter)
		end)
		putPoints()
		return solid.ShowMap(modelId(), list, JournalDB.mapApart)
	end
	for _, p in ipairs(kindShown("way") and model.ways or {}) do
		put(p, false, WAY, "E").tip = function () GameTooltip:SetText("Entrance") end
	end
	eachBoss(function (boss, number, killed)
		local p
		if boss.rare then p = model.rares and model.rares[boss.display] else p = model.bosses[boss.key] end
		if not pinned(boss) then return end
		eachSpot(boss, p, true, function (at, spot)
			dressBoss(put(at, J.view.boss == boss.key, killed and DEAD or boss.rare and RARE or BOSS, number), boss, killed, spot)
		end)
	end)
	putPoints()
	solid.ShowMap(state.id, list, JournalDB.mapApart)
end

local function drawArrow()
	local p = state.player
	local shown = p and p.id == flatId() and p.page == (state.outside and 1 or state.page)
	setShown(arrow, shown)
	if shown then
		local s = scale()
		arrow:ClearAllPoints()
		arrow:SetPoint("CENTER", sheet, "TOPLEFT", p.x * s, -p.y * s)
		arrow:SetFrameLevel(top:GetFrameLevel() + 9)
		arrow.Point(p.turn)
	end
end

-- The arrow in 3D. None with the floors apart: which of them the player is on isn't known there.
local function drawSolidArrow()
	local p = state.spot
	local model = J.INSTANCE_MODELS[modelId()]
	if not p or p.id ~= modelId() or not model or (JournalDB.mapApart and model.apart) then return solid.ShowPlayer(solidArrow) end
	local at, ahead = J.PlaceInMapModel(p.id, p.x, p.y, p.z, p.facing)
	solid.ShowPlayer(solidArrow, at, ahead, solidArrow.Point)
end

draw = function ()
	local map = state.map
	if not map or not J.ctx or not J.ctx.inst then return end
	local wide = math.min(pane:GetWidth(), pane:GetHeight() * WIDTH / HEIGHT)
	if wide < 50 then return end
	state.wide = wide
	view:SetSize(wide, wide * HEIGHT / WIDTH)
	if state.outside and not outside() then state.outside = nil end
	local model = J.INSTANCE_MODELS[modelId()]
	local inSolid = isSolid()
	views:Set(flatMap() and model and { { "flat", "Flat", "The map as a picture." }, { "solid", "3D", "The map as a model that turns." } } or { inSolid and { "solid", "3D" } or { "flat", "Flat" } }, inSolid and "solid" or "flat")
	setShown(toOutside, outside() ~= nil)
	if outside() then toOutside:Set({ { "out", state.outside and (J.ctx.inst.raid and "Raid" or "Dungeon") or "Outside", state.outside and "Back inside." or "What is outside of the door: " .. outside().name .. "." } }) end
	setShown(view, not inSolid)
	setShown(solid, inSolid)
	setShown(toApart, inSolid and model.apart ~= nil)
	toApart:SetText(JournalDB.mapApart and "Floors together" or "Floors apart")
	askServer()
	turnToAsked()
	local count = pageCount(map)
	setShown(menu, count > 1)
	setShown(before, count > 1)
	setShown(after, count > 1)
	if count > 1 then
		menu:SetText(pageName(map, state.page))
		J.SetEnabled(before, state.page > 1)
		J.SetEnabled(after, state.page < count)
	end
	local points = placed((state.outside and state.around or not state.outside and state.points or {}).list, inSolid)
	drawLegend((state.outside or inSolid) and model.rares or map.rares, inSolid and model.ways or map.ways, points)
	if inSolid then
		drawSolidArrow()
		return drawSolid(model, points)
	end
	drawPicture()
	drawPins(points)
	drawArrow()
	if view.UpdateScrollChildRect then view:UpdateScrollChildRect() end
	scrollTo(state.left, state.top)
end

turnTo = function (page)
	if not state.map or page < 1 or page > pagesOf(state.map) then return end
	state.outside = nil
	if state.page ~= page then state.zoom, state.left, state.top = 1, 0, 0 end
	state.page = page
	draw()
end

toApart:SetScript("OnClick", function ()
	JournalDB.mapApart = not JournalDB.mapApart or nil
	draw()
end)

-----------------------------------------
-- zoom and drag

local function mouse()
	local x, y = GetCursorPosition()
	local s = view:GetEffectiveScale()
	return x / s - (view:GetLeft() or 0), (view:GetTop() or 0) - y / s
end

zoomTo = function (zoom, x, y)
	if not state.map then return end
	local was = state.zoom
	state.zoom = math.max(1, math.min(MAX_ZOOM, zoom))
	if state.zoom < 1.05 then state.zoom = 1 end
	if state.zoom == was then return end
	-- the spot at x, y of the frame stays there
	local f = state.zoom / was
	state.left, state.top = (state.left + x) * f - x, (state.top + y) * f - y
	draw()
end
view:SetScript("OnMouseWheel", function (_, delta) zoomTo(state.zoom * (delta > 0 and 1.25 or 0.8), mouse()) end)
view:SetScript("OnMouseDown", function (self)
	local x, y = mouse()
	self.drag = { x + state.left, y + state.top }
end)
view:SetScript("OnMouseUp", function (self) self.drag = nil end)
view:SetScript("OnHide", function (self) self.drag = nil end)

-----------------------------------------
-- where the player is

local function setPlayer(page, x, y, turn)
	local id = flatId()
	if not page then
		state.player = nil
	else
		state.player = { id = id, page = page, x = x, y = y, turn = turn or 0 }
		-- the first look at an instance the player is in opens the page they are on
		if state.follow and not state.outside then
			state.follow = nil
			if not J.view.boss and page ~= state.page then turnTo(page) return end
		end
	end
	drawArrow()
end

local function lookOnClientMap(map)
	-- never while the world map is open: it would jump under the player
	if WorldMapFrame and WorldMapFrame:IsShown() then return end
	SetMapToCurrentZone()
	if (GetMapInfo() or ""):upper() ~= map.folder:upper() then setPlayer(nil) return end
	local floor = GetCurrentMapDungeonLevel and GetCurrentMapDungeonLevel() or 0
	if DungeonUsesTerrainMap and DungeonUsesTerrainMap() then floor = floor - 1 end
	local x, y = GetPlayerMapPosition("player")
	if (x or 0) == 0 and (y or 0) == 0 then setPlayer(nil) return end
	for i, f in ipairs(map.floors) do
		if f == floor then setPlayer(i, x * WIDTH, y * HEIGHT, GetPlayerFacing and GetPlayerFacing() or 0) return end
	end
	setPlayer(nil)
end

-- Whether a place of the world belongs to the place outside that is shown, a step off its edge included.
local function inBoxes(boxes, x, y, z)
	for _, b in ipairs(boxes) do
		local low, high = b[#b - 1], b[#b]
		if z > low - 5 and z < high + 5 then
			if #b == 5 then
				if (x - b[1]) ^ 2 + (y - b[2]) ^ 2 < (b[3] + 5) ^ 2 then return true end
			elseif x > b[1] - 5 and x < b[2] + 5 and y > b[3] - 5 and y < b[4] + 5 then
				return true
			end
		end
	end
	return false
end

local function lookOnServer(map)
	if state.asking or (state.unheard or 0) >= UNHEARD then return end
	state.asking = true
	local id = modelId()
	J.Request("DMP", nil, function (result, err)
		state.asking = nil
		if not result then
			-- a server without the command never answers: no arrow then
			if err ~= "busy" and err ~= "none" then state.unheard = (state.unheard or 0) + 1 end
			return
		end
		state.unheard = nil
		if modelId() ~= id or not pane:IsVisible() then return end
		local m = result.meta
		local model = J.INSTANCE_MODELS[id]
		local here = tonumber(m[1]) == (state.outside and model.world or id)
		local x, y, z, facing = tonumber(m[2]) or 0, tonumber(m[3]) or 0, tonumber(m[4]) or 0, tonumber(m[5]) or 0
		if state.outside then here = here and inBoxes(model.boxes, x, y, z) end
		if isSolid() then
			state.spot = here and { id = id, x = x, y = y, z = z, facing = facing } or nil
			drawSolidArrow()
		elseif here then
			if state.outside then setPlayer(placeOutside(id, x, y, z, facing)) else setPlayer(J.PlaceOnInstanceMap(map, x, y, z, facing)) end
		else
			setPlayer(nil)
		end
	end)
end

local waited = 0
pane:SetScript("OnUpdate", function (_, elapsed)
	if view.drag then
		local x, y = mouse()
		scrollTo(view.drag[1] - x, view.drag[2] - y)
	end
	arrow.Hover()
	solidArrow.Hover()
	waited = waited + elapsed
	if waited < ASK or not state.map then return end
	waited = 0
	if (IsInInstance() and true or false) == (state.outside and true or false) then
		if state.player then setPlayer(nil) end
		if state.spot then
			state.spot = nil
			drawSolidArrow()
		end
		return
	end
	if state.map.folder and not isSolid() and not state.outside then lookOnClientMap(state.map) else lookOnServer(state.map) end
end)

-----------------------------------------

function pane:Refresh(ctx)
	local map = ctx.inst and J.INSTANCE_MAPS[ctx.inst.map]
	if not map then return end
	local key = ctx.inst.id
	if state.key ~= key then
		state.key, state.id, state.map = key, ctx.inst.map, map
		state.page, state.zoom, state.left, state.top = 1, 1, 0, 0
		state.boss, state.player, state.spot, state.follow = nil, nil, nil, true
		state.outside = nil
		waited = ASK
		-- page 1 has the way in. A map two instances share (Blackrock Spire) opens on the first page with a boss of this one
		local first, mine, all = nil, 0, 0
		for _, boss in ipairs(ctx.bosses or {}) do
			local p = not boss.rare and placeOf(map, boss)
			if p then mine = mine + 1 end
			if p and (not first or p[1] < first) then first = p[1] end
		end
		for _ in pairs(map.bosses) do all = all + 1 end
		if mine == all then first = 1 end
		state.page = first or 1
	end
	-- a boss, a quest mob, or a quest giver just picked turns to its page
	local target = ctx.target
	local picked = ctx.boss and ctx.boss.key or target and "q" .. target.creature or J.view.npc and "n" .. J.view.npc
	if picked ~= state.boss or J.npcAsked then -- the same quest giver asked for again turns the map back to it
		state.boss, J.npcAsked = picked, nil
		state.seek = J.view.npc and true or nil
		if picked then state.outside = target and target.outside and true or nil end -- a boss is inside
		if state.outside then state.zoom, state.left, state.top = 1, 0, 0 end
		local p = ctx.boss and placeOf(map, ctx.boss) or target and not target.outside and { J.PlaceOnFlatMap(state.id, target.places[1].x, target.places[1].y, target.places[1].z) }
		if p and p[1] and p[1] ~= state.page then
			state.page, state.zoom, state.left, state.top = p[1], 1, 0, 0
		end
	end
	for _, slot in ipairs({ "points", "around", "quests", "spots" }) do
		if state[slot] and state[slot].failed then state[slot] = nil end -- asked again
	end
	draw()
end

pane:SetScript("OnSizeChanged", function () if pane:IsVisible() then draw() end end)
J.On("STATUS", function () if pane:IsShown() and J.ctx and J.ctx.inst then pane:Refresh(J.ctx) end end)

J.On("START_OVER", function () state.key = nil end) -- the next map starts whole, on its first page

J.RegisterPane("map", pane)

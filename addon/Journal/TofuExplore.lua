-- Tofu Worldview fork: World's Exploration tab (key explore), the summary of the PvE: World pages on a map. Server prefix EXP (src/JournalTofuExplore.cpp); the cells and their positions are WorldMapData.lua and Art\World, made by tools/build_world_map.py.
--
-- Three pages: the world (its four continents), one continent, and one zone. On the first two each zone is a cell over the game's own painted map, muted so the colors read: dark gray unexplored, yellow in progress, green explored, and dark orange for lands nobody can enter. A zone's page is its painted map in full color with a cell for each place, the quest givers, inns, and flight masters, its progress on every World tab, and its lore; a place's lore opens once the place is found.
--
-- A zone is green when ONE character has explored every place of it (and so everything the game's own achievement asks for); it is green for places alone, whatever is left of its quests or rares (Chris, 2026-12-26). The other numbers are the other tabs' own: J.LoadQuestHeadings, J.LoadBounty, J.CountBooks, J.LoadLoreZones.
--
-- The maps are core's (CoreMapViewer.lua): they zoom and move, and a legend over them shows or hides each kind of thing: the capitals, the way into every dungeon and raid, boats, zeppelins, the tram, and portals (EXPT), and on a zone's map quest givers, inns, and flight masters. What the mouse is over has a dotted line to its other end, in the color of who may use it, and a kind pointed at in the legend has all of its lines.
--
-- Nothing covers a map: all that is told about what the mouse is over stands in a panel at the right (Info), on a continent's and a zone's page over the column there.
--
-- Nothing in 3.3.5a can cut a frame's art to a shape, so a cell is a texture of its own, and what the mouse is over is looked up in WorldMapData.lua's rows (J.WorldCell).

local J = Journal
local setShown = J.SetShown
local Unescape = J.Unescape
local LORE = J.LORE

local KEY = "explore"
local ART = "Interface\\AddOns\\Journal\\Art\\World\\"
local MAP_WIDTH, MAP_HEIGHT = J.MAP_WIDTH, J.MAP_HEIGHT

local UNEXPLORED, STARTED, EXPLORED, CLOSED = 0, 1, 2, 3
-- cell: the tint of a cell; head: the top of the hover card, light enough for dark text
local STATE = {
	[UNEXPLORED] = { text = "Unexplored", cell = { 0.1, 0.1, 0.11 }, head = { 0.72, 0.72, 0.74 }, name = { 0.68, 0.68, 0.7 } },
	[STARTED] = { text = "In progress", cell = { 1, 0.82, 0.1 }, head = { 0.96, 0.86, 0.48 }, name = { 1, 0.82, 0 }, mark = "Interface\\RaidFrame\\ReadyCheck-Waiting" },
	[EXPLORED] = { text = "Explored", cell = { 0.25, 0.85, 0.25 }, head = { 0.65, 0.89, 0.61 }, name = { 0.25, 1, 0.25 }, mark = "Interface\\RaidFrame\\ReadyCheck-Ready" },
	[CLOSED] = { text = "Inaccessible", cell = { 0.85, 0.34, 0 }, head = { 0.95, 0.66, 0.42 }, name = { 0.95, 0.55, 0.2 }, mark = "Interface\\RaidFrame\\ReadyCheck-NotReady" },
}
-- What stands on the maps, by the letters of the server's rows. key: its entry of the Filter menu and the legend; one: what one of them is called.
local POI = "Interface\\Minimap\\POIIcons" -- the game's own marks of its world map: 14 a row, 18 pixels apart, the outermost of each clear
local function poi(i)
	local x, y = i % 14 * 18, math.floor(i / 14) * 18
	return { (x + 1) / 256, (x + 17) / 256, (y + 1) / 256, (y + 17) / 256 }
end
local PINS = {
	C = { key = "cities", icon = J.NameIcon("Stormwind City"), text = "Cities", one = "Capital city" },
	D = { key = "dungeons", icon = POI, coords = poi(41), text = "Dungeons", one = "Dungeon" },
	R = { key = "raids", icon = POI, coords = poi(42), text = "Raids", one = "Raid" },
	B = { key = "boats", icon = POI, coords = poi(145), teams = { A = poi(146), H = poi(148), N = poi(145) }, text = "Boats", one = "Boat" },
	Z = { key = "zeppelins", icon = POI, coords = poi(140), teams = { A = poi(141), H = poi(143), N = poi(140) }, text = "Zeppelins", one = "Zeppelin" },
	T = { key = "tram", icon = "Interface\\Icons\\INV_Misc_Toy_10", coords = { 0.07, 0.93, 0.07, 0.93 }, text = "Tram", one = "Tram" },
	P = { key = "portals", icon = "Interface\\Icons\\Spell_Arcane_PortalDalaran", text = "Portals", one = "Portal" },
	Q = { key = "givers", icon = "Interface\\GossipFrame\\AvailableQuestIcon", text = "Quest givers", one = "Quest giver" },
	I = { key = "inns", icon = "Interface\\Minimap\\Tracking\\Innkeeper", text = "Inns", one = "Inn" },
	F = { key = "flights", icon = "Interface\\Minimap\\Tracking\\FlightMaster", text = "Flight masters", one = "Flight master" },
}
local KINDS = { "C", "D", "R", "B", "Z", "T", "P", "Q", "I", "F" } -- in the order of the legend
local ROUND = { P = true, T = true } -- an icon in a ring of its faction's color; the others are drawn in the color
-- a portal's picture by the zone it leads to; the ones without a portal spell of their own get their neighbor's
local PORTAL_ICON = { [1519] = "Stormwind", [1537] = "IronForge", [1657] = "Darnassus", [3557] = "Exodar", [1637] = "Orgrimmar", [1638] = "ThunderBluff", [1497] = "UnderCity", [3487] = "Silvermoon", [3703] = "Shattrath", [4395] = "Dalaran", [4] = "Stonard", [141] = "Darnassus", [3483] = "Shattrath", [4080] = "Silvermoon" }
local TEAM_COLOR = { A = { 0.3, 0.58, 1 }, H = { 1, 0.3, 0.22 }, N = { 1, 0.82, 0.35 } }
-- How the four painted maps lie to each other, in their pixels, for the way a line takes to another continent.
local LIES = { kal = { 0, 0 }, ek = { 620, 0 }, nor = { 200, -560 }, out = { 300, 600 } }
local RING, DOT = 11, 12
-- how much unexplored ground is covered while a spot with an icon is shown (J.OpenExploreSpot)
local SPOT_COVER = 0.3
-- the ground circled around the places of a creature: how far from each in map pixels; its edge, the strips it is drawn in, and the gaps it closes, in pixels of the screen
local GROUND, GROUND_EDGE, GROUND_STEP, GROUND_GAP = 33, 3, 2, 8
local SANCTUARY = { [3703] = true, [4395] = true, [876] = true }
-- Zones with a row of their own in the sidebar, outside the continent whose painted map they are drawn on.
local APART = { [876] = true }

-- Ways that no boat or portal of the world is, by zone: { icon, name, what the tooltip says }.
local OWN_WAYS = {
	[876] = {
		{ J.ItemIcon and J.ItemIcon(900000) or "Interface\\Icons\\INV_Misc_Rune_01", "Pocket Portal, to GM Island", "From anywhere: use your Pocket Portal and pick Guild Hub." },
		{ "Interface\\Icons\\Spell_Arcane_PortalDalaran", "A.R.T.H.A.S, to every destination", "The teleporter on the manor's upper floor, beside Kreemo the innkeeper." },
	},
}

local CONTINENT = {}
for _, c in ipairs(J.WORLD_CONTINENTS) do CONTINENT[c.key] = c end

local function iconCoords(i)
	local x, y = (i - 1) % 4 / 4, math.floor((i - 1) / 4) / 4
	return x, x + 0.25, y, y + 0.25
end

-- What is at x, y (map pixels) by a table of WorldMapData.lua: an ID of its ids, or nil. A row is pairs of a value and how many squares have it, each a character from # on without the backslash.
function J.WorldCell(look, x, y)
	local row = look.rows[math.floor((y - look.y) / look.h) + 1]
	local column = math.floor((x - look.x) / look.w)
	if not row or column < 0 then return nil end
	local function value(i)
		local b = row:byte(i)
		return b > 92 and b - 36 or b - 35
	end
	for i = 1, #row - 1, 2 do
		column = column - value(i + 1)
		if column < 0 then return look.ids[value(i)] end
	end
	return nil
end

-----------------------------------------
-- talking to the server

-- { zones = { [zone] = { places, best, together, points, bestPoints, achievement, state, era, who } }, explored, total, here, view }
local worlds, worldsAt = {}, {}
local function loadWorld(view, done, force)
	if not force and worlds[view] and GetTime() - worldsAt[view] < 5 then done(worlds[view]) return end
	J.Fetch("EXP" .. view, "EXP", { view }, function (result)
		local out = { zones = {}, total = tonumber(result.meta[1]) or 0, explored = tonumber(result.meta[2]) or 0, here = tonumber(result.meta[3]) or 0, view = view }
		for _, r in ipairs(result.rows) do
			if tonumber(r[1]) then
				out.zones[r[1]] = { places = tonumber(r[2]) or 0, best = tonumber(r[3]) or 0, together = tonumber(r[4]) or 0, points = tonumber(r[5]) or 0, bestPoints = tonumber(r[6]) or 0,
					achievement = tonumber(r[7]) or 0, state = tonumber(r[8]) or 0, era = tonumber(r[9]) or 0, who = J.NonEmpty(Unescape(tostring(r[10] or "-"))) }
			end
		end
		return out
	end, function (out)
		if out then worlds[view], worldsAt[view] = out, J.Now() end
		done(out)
	end)
end

-- A zone's places and pins: { places = { { area, found, mine, asked, name } }, byArea, pins = { { kind, entry, x, y, left, total, name } } }
local function loadZone(zone, view, done)
	J.Fetch("EXPZ" .. zone .. view, "EXPZ", { tostring(zone), view }, function (result)
		local out = { places = {}, byArea = {}, pins = {} }
		for _, r in ipairs(result.rows) do
			if r[1] == "P" then
				local p = { area = r[2], found = r[3] == 1, mine = r[4] == 1, asked = r[5] == 1, name = Unescape(tostring(r[6] or "-")) }
				table.insert(out.places, p)
				out.byArea[p.area] = p
			elseif r[1] == "N" and PINS[r[2]] then
				table.insert(out.pins, { kind = r[2], entry = r[3], x = (tonumber(r[4]) or 0) / 1000, y = (tonumber(r[5]) or 0) / 1000, left = tonumber(r[6]) or 0, total = tonumber(r[7]) or 0, name = Unescape(tostring(r[8] or "-")) })
			end
		end
		table.sort(out.places, function (a, b) return a.name < b.name end)
		return out
	end, done)
end

-- Where one end of a way is on its continent's painted map: { zone, continent, cx, cy }, or nil off every map.
local MAP_CONTINENT = { [0] = "ek", [1] = "kal", [530] = "out", [571] = "nor" }
local function endOf(map, x, y, zone, place)
	local z = J.WORLD_ZONES[zone]
	local c = CONTINENT[z and z.continent or MAP_CONTINENT[map]]
	if not c then return nil end
	local e = { zone = zone, continent = c.key, place = J.NonEmpty(Unescape(tostring(place or "-"))) }
	if map < 0 then
		e.cx, e.cy, e.vague = z.at[1], z.at[2], true
	else
		-- the blood elves' and draenei's lands are on Outland's map in the world, and on the old continents' when painted
		if map == 530 and c.key ~= "out" then x, y = x + c.moved[1], y + c.moved[2] end
		-- a zone with a world of its own is drawn apart from its place, larger (GM Island)
		local own = z and z.world
		local left, right, up, down = unpack(own or c.world)
		local across, along = (left - y) / (left - right), (up - x) / (up - down)
		if own then e.cx, e.cy = z.on[1] + across * z.on[3], z.on[2] + along * z.on[4]
		else e.cx, e.cy = across * MAP_WIDTH, along * MAP_HEIGHT end
		-- a land painted beside its place
		if z and z.moved_by then e.cx, e.cy = e.cx + z.moved_by[1], e.cy + z.moved_by[2] end
	end
	if not z then e.zone = J.WorldCell(c.look, e.cx, e.cy) or 0 end
	return e
end

-- Everything that takes one somewhere: { kind, a, b (its ends; an instance has only a), both (it goes both ways), team "A", "H", or "N" (nil for an instance), era, name, instance, there, back, round (seconds of a boat's or zeppelin's ride from a to b, from b to a, and until it leaves again; nil when unknown) }. The same for every character, so asked once; nothing from a server without it.
local travel
local function loadTravel(done)
	if travel then done() return end
	J.Fetch("EXPT", "EXPT", {}, function (result)
		local out = {}
		for _, r in ipairs(result.rows) do
			local n = {}
			for i = 1, #r do n[i] = tonumber(r[i]) or 0 end
			if r[1] == "I" then
				table.insert(out, { kind = r[3], instance = r[2], a = endOf(n[4], n[5], n[6], n[7]), era = n[8], name = Unescape(tostring(r[9])) })
			elseif r[1] == "T" then
				table.insert(out, { kind = r[2], team = r[3], both = r[4] == 1, era = n[5], a = endOf(n[6], n[7], n[8], n[9], r[15]), b = endOf(n[10], n[11], n[12], n[13], r[16]), name = J.NonEmpty(Unescape(tostring(r[14]))),
					there = (n[17] or 0) > 0 and n[17] or nil, back = (n[18] or 0) > 0 and n[18] or nil, round = (n[19] or 0) > 0 and n[19] or nil })
			end
		end
		for i = #out, 1, -1 do if not PINS[out[i].kind] or not out[i].a or not out[i].instance and not out[i].b then table.remove(out, i) end end
		return out
	end, function (out)
		if out then travel = out end
		done()
	end)
end
J.On("CACHE_RESET", function () travel = nil end)

-- Whether the view shown has someone who may use it.
local function forView(t)
	local view = J.ViewFor(KEY)
	return not t.team or t.team == "N" or view == "E" or t.team == (view == "C" and J.PlayerFaction() or view)
end

-- What an end is called: the stop's own name, else its zone's.
local function endName(e) return e.place or J.WORLD_ZONES[e.zone] and J.WORLD_ZONES[e.zone].name or "?" end

-- The end's place on its zone's map, 0 to 1; nil when only the zone is known or it is off that map.
local function onZoneMap(e)
	local z = J.WORLD_ZONES[e.zone]
	if not z or e.vague then return nil end
	local x, y = (e.cx - z.on[1]) / z.on[3], (e.cy - z.on[2]) / z.on[4]
	if x >= 0 and x <= 1 and y >= 0 and y <= 1 then return x, y end
end

-- What the mouse is over, told in the panel; filled in by build. Info.Point(owner, key, card, more): card() gives what J's sheet paints (createSheet), called again whenever more of it is known; more(), what to ask the server for once the mouse has stayed. Info.Leave(owner), Info.Refresh().
local Info = {}

-- What a click does: an instance's page, or the map at the other end of a way.
local function follow(t, from)
	Info.Leave()
	GameTooltip:Hide()
	if t.instance then J.OpenInstance(t.instance) return end
	local to = from == t.a and t.b or t.a
	if not J.WORLD_ZONES[to.zone] then return end
	local x, y = onZoneMap(to)
	J.OpenExploreSpot(to.zone, { x = x, y = y, name = t.name or "Portal" })
end

-- The entrance of a dungeon or raid, in a red ring on its zone's map; the zone alone when its place isn't on it.
function J.OpenEntrance(inst)
	loadTravel(function ()
		local at
		for _, t in ipairs(travel or {}) do if t.instance == inst.id then at = at or t.a end end
		if at and J.WORLD_ZONES[at.zone] then
			local x, y = onZoneMap(at)
			J.OpenExploreSpot(at.zone, { x = x, y = y, name = inst.name, place = J.WORLD_ZONES[at.zone].name })
		else
			J.ShowOnMap("E", inst.id)
		end
	end)
end

-- A way or an instance in a few words: "The Maiden's Fancy, to Ratchet".
local function wayText(t, from)
	if t.instance then return t.name .. " (" .. PINS[t.kind].one:lower() .. ")" end
	local to = endName(from == t.a and t.b or t.a):gsub(",.*$", "")
	return t.kind == "P" and "Portal to " .. to or t.name .. ", to " .. to
end

-----------------------------------------
-- the Filter and the label

J.RegisterViews(KEY, { E = true, A = true, H = true, C = true })
local function stateFilter(state, key, text) return { key = key, section = "Zones and places", text = text, test = function (e) return e.state == state end } end
local filters = {
	stateFilter(EXPLORED, "explored", "Explored"),
	stateFilter(STARTED, "started", "In progress"),
	stateFilter(UNEXPLORED, "unexplored", "Unexplored"),
	stateFilter(CLOSED, "closed", "Inaccessible"),
}
for _, kind in ipairs(KINDS) do table.insert(filters, { key = PINS[kind].key, section = "On the maps", text = PINS[kind].text, test = function (e) return e.pin == kind end }) end
J.UseFilter(KEY, filters)
local function kindShown(kind) return J.FilterShown(KEY, PINS[kind].key) end
local STATE_KEY = { [UNEXPLORED] = "unexplored", [STARTED] = "started", [EXPLORED] = "explored", [CLOSED] = "closed" }
local function showsState(state) return J.FilterShown(KEY, STATE_KEY[state]) end

local function countPlaces(world)
	local best, places = 0, 0
	for _, z in pairs(world.zones) do best, places = best + z.best, places + z.places end
	return best, places
end
local function report(world)
	local best, places = countPlaces(world)
	if places > 0 then
		J.ReportProgress(KEY, world.view, best, places, "Places explored, in the view shown: for each zone, by the character who has explored the most of it. " .. world.explored .. " of " .. world.total .. " zones are explored.")
	end
end

J.ProvideProgress(KEY, function ()
	local view = J.ViewFor(KEY)
	loadWorld(view, function (world) if world and view == J.ViewFor(KEY) then report(world) end end)
end)

-----------------------------------------
-- boats, portals, and instances on a map
-- A viewer has v.continent (a continent of J.WORLD_CONTINENTS) and v.zone (nil on a continent's map).

-- A place of any continent in the pixels of the viewer's map; one on another continent lies past the map's edge, toward it.
local function mapSpot(v, e)
	local x, y = e.cx + LIES[e.continent][1] - LIES[v.continent.key][1], e.cy + LIES[e.continent][2] - LIES[v.continent.key][2]
	local z = v.zone and J.WORLD_ZONES[v.zone]
	if z then return (x - z.on[1]) / z.on[3] * MAP_WIDTH, (y - z.on[2]) / z.on[4] * MAP_HEIGHT end
	return x, y
end

-----------------------------------------
-- where the player is

local LOOK, AGAIN = 0.1, 2 -- seconds between two looks at the player, and until the client's map is turned to the player's zone once more where it says nothing
local FOLDER = {} -- by a painted map's folder in capitals: its zone
for id, z in pairs(J.WORLD_ZONES) do FOLDER[z.map:upper()] = id end

-- The player's place as an end of a way has it (zone, continent, cx, cy), with turn, and with inexact on a floor that the zone's own map doesn't show (Dalaran's sewers: the city's middle stands for it). nil in an instance and wherever there is no map of ours. false: not to be known now, because the world map is open and would jump under the player. fresh: turn the client's map to the player's zone first.
local function placeOfPlayer(fresh)
	if IsInInstance() then return nil end
	if WorldMapFrame and WorldMapFrame:IsShown() then return false end
	if fresh then SetMapToCurrentZone() end
	local id = FOLDER[(GetMapInfo() or ""):upper()]
	local x, y = GetPlayerMapPosition("player")
	if not id or (x or 0) == 0 and (y or 0) == 0 then return nil end
	local z = J.WORLD_ZONES[id]
	local inexact = z.tile and GetCurrentMapDungeonLevel() > 1 or nil
	if inexact then x, y = 0.5, 0.5 end
	return { zone = id, continent = z.continent, cx = z.on[1] + x * z.on[3], cy = z.on[2] + y * z.on[4], turn = GetPlayerFacing() or 0, inexact = inexact }
end

-- Puts the player's mark on a viewer, on every map of the continent that has the place in view.
local function drawPlayer(v, e)
	local mark = v.player
	local shown = false
	if e and v.map and e.continent == v.continent.key and not (e.inexact and v.zone == e.zone) then
		local x, y, seen = v:Spot(mapSpot(v, e))
		shown = seen
		if seen then
			mark:ClearAllPoints()
			mark:SetPoint("CENTER", v, "TOPLEFT", x, -y)
			mark:SetFrameLevel(v.top:GetFrameLevel() + 6)
			mark.Point(e.turn)
		end
	end
	setShown(mark, shown)
end

local function isOn(v, e) return v.zone and e.zone == v.zone or not v.zone and e.continent == v.continent.key end

-- The line of a way from its end e on v, to be drawn on v.lineHost: x1, y1, x2, y2, and the area it may cover, or nothing. On the page of all four maps (v.siblings) a line runs from map to map while both its ends are in view.
local function lineOf(v, e, o)
	local x1, y1, seen = v:Spot(mapSpot(v, e))
	local x2, y2 = v:Spot(mapSpot(v, o))
	local left, top = v.left or 0, v.under or 0
	local area = { left + 2, top + 2, left + v.width - 2, top + v.height - 2 }
	local w = v.siblings and o.continent ~= e.continent and v.siblings[o.continent]
	if w then
		if not seen then return nil end
		local wx, wy, there = w:Spot(o.cx, o.cy)
		if there then return x1 + left, y1 + top, wx + w.left, wy + w.under, { 0, 0, 5000, 5000 } end
	end
	return x1 + left, y1 + top, x2 + left, y2 + top, area
end

-- Dotted lines with a ring at the far end of each.
local function createLines(parent)
	local lines = J.CreateDottedLines(parent)
	lines.rings = J.CreatePool(function ()
		local t = parent:CreateTexture(nil, "BACKGROUND")
		t:SetTexture(ART .. "icons")
		t:SetTexCoord(iconCoords(RING))
		t:SetSize(30, 30)
		return t
	end)
	function lines:Clear()
		self:Reset()
		self.rings:Reset()
	end
	return lines
end

local function drawLine(lines, v, t, e, alpha)
	local o = e == t.a and t.b or t.a
	local x1, y1, x2, y2, area = lineOf(v, e, o)
	if not x1 then return false end
	local color = TEAM_COLOR[t.team]
	lines:Draw(x1, y1, x2, y2, color, alpha, area)
	if x2 > area[1] and x2 < area[3] and y2 > area[2] and y2 < area[4] then
		local ring = lines.rings:Get()
		ring:SetVertexColor(color[1], color[2], color[3])
		ring:ClearAllPoints()
		ring:SetPoint("CENTER", ring:GetParent(), "TOPLEFT", x2, -y2)
	end
	return true
end

-- Every line of a kind with an end on one of the viewers; kind nil: none.
local function drawLines(lines, viewers, kind)
	lines:Clear()
	if not kind or not kindShown(kind) then return end
	for _, t in ipairs(travel or {}) do
		if t.kind == kind and t.b and forView(t) then
			local drawn = false
			for _, v in ipairs(viewers) do
				for _, e in ipairs({ t.a, t.both and t.b or nil }) do
					if not drawn and isOn(v, e) then drawn = drawLine(lines, v, t, e, J.StageLocked(t.era) and 0.4 or 0.9) end
				end
			end
		end
	end
end

local function makeTrip(v)
	local b = CreateFrame("Button", nil, v.top)
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetAllPoints(b)
	b.ring = b:CreateTexture(nil, "OVERLAY")
	b.ring:SetTexture(ART .. "icons")
	b.ring:SetTexCoord(0.5, 0.75, 0.5, 0.75)
	b.ring:SetPoint("TOPLEFT", b, "TOPLEFT", -1, 1)
	b.ring:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 1, -1)
	b.count = b:CreateFontString(nil, "OVERLAY")
	b.count:SetFont(STANDARD_TEXT_FONT, 9, "OUTLINE")
	b.count:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 4, -3)
	b:SetScript("OnEnter", function (self)
		local list = self.list
		Info.Point(self, list[1].t, function () return v.wayCard(list) end, function () v.askWays(list) end)
		v.hot:Clear()
		for _, s in ipairs(list) do if s.t.b then drawLine(v.hot, v, s.t, s.e, 1) end end
	end)
	b:SetScript("OnLeave", function (self)
		Info.Leave(self)
		v.hot:Clear()
	end)
	b:SetScript("OnClick", function (self)
		if #self.list == 1 then J.Step(follow, self.list[1].t, self.list[1].e) return end
		local menu = {}
		for _, s in ipairs(self.list) do table.insert(menu, { text = wayText(s.t, s.e), notCheckable = true, func = function () CloseDropDownMenus() J.Step(follow, s.t, s.e) end }) end
		table.insert(menu, { text = CANCEL or "Cancel", notCheckable = true, func = function () CloseDropDownMenus() end })
		EasyMenu(menu, JournalMenu, "cursor", 0, 0, "MENU")
	end)
	return b
end

-- Puts what is on the viewer's map on it, each size pixels wide. Instances whose icons would cover each other share one, and so do portals; two boats stand side by side.
local function drawTrips(v, size)
	v.trips:Reset()
	v.hot:Clear()
	local groups = {}
	for _, t in ipairs(travel or {}) do
		if kindShown(t.kind) and forView(t) then
			for _, e in ipairs({ t.a, t.both and t.b or nil }) do
				local x, y, seen = v:Spot(mapSpot(v, e))
				if isOn(v, e) and seen then
					local family = t.instance and "I" or t.kind == "P" and "P" or nil
					local home
					for _, g in ipairs(groups) do
						if family and g.family == family and (g.x - x) ^ 2 + (g.y - y) ^ 2 < (size * 0.8) ^ 2 then home = home or g end
					end
					if not home then
						home = { x = x, y = y, family = family, list = {} }
						table.insert(groups, home)
					end
					table.insert(home.list, { t = t, e = e })
				end
			end
		end
	end
	for i, g in ipairs(groups) do
		-- beside a capital's icon, never on it
		for _, c in ipairs(v.covers or {}) do
			local cx, cy = v:Spot(c[1], c[2])
			local dx, dy, clear = g.x - cx, g.y - cy, (c[3] + size) / 2
			local far = math.sqrt(dx * dx + dy * dy)
			if far < clear then
				if far < 1 then dx, dy, far = 1, 0, 1 end
				g.x, g.y = cx + dx / far * clear, cy + dy / far * clear
			end
		end
		for _ = 1, 5 do
			for k = 1, i - 1 do
				local o = groups[k]
				if (o.x - g.x) ^ 2 + (o.y - g.y) ^ 2 < (size * 0.75) ^ 2 then g.x = o.x + size * 0.85 end
			end
		end
		local b = v.trips:Get()
		b.list = g.list
		local t, open, raid, team = g.list[1].t, false, false, g.list[1].t.team
		for _, s in ipairs(g.list) do
			open = open or not J.StageLocked(s.t.era)
			raid = raid or s.t.kind == "R"
			if s.t.team ~= team then team = "N" end
		end
		local info = PINS[raid and "R" or t.kind]
		local icon = t.kind == "P" and "Interface\\Icons\\Spell_Arcane_Portal" .. (PORTAL_ICON[(g.list[1].e == t.a and t.b or t.a).zone] or "Dalaran") or info.icon
		if b.drawn ~= icon then
			b.drawn = icon
			if ROUND[t.kind] then J.SetPortrait(b.icon, icon) else b.icon:SetTexture(icon) end
		end
		if ROUND[t.kind] then b.icon:SetTexCoord(0, 1, 0, 1) else b.icon:SetTexCoord(unpack(info.teams and info.teams[t.team] or info.coords)) end
		setShown(b.ring, ROUND[t.kind] ~= nil)
		if ROUND[t.kind] then b.ring:SetVertexColor(unpack(TEAM_COLOR[team])) end
		b.icon:SetDesaturated(not open)
		b:SetAlpha(open and 1 or 0.7)
		b.count:SetText(#g.list > 1 and #g.list or "")
		b:SetSize(size, size)
		b:SetFrameLevel(v.top:GetFrameLevel() + 4)
		b:ClearAllPoints()
		b:SetPoint("CENTER", v, "TOPLEFT", g.x, -g.y)
	end
end

-- The kinds that a page's maps have something of, for its legend.
local function kindsOf(viewers, has)
	for _, t in ipairs(travel or {}) do
		for _, v in ipairs(viewers) do
			if not has[t.kind] and forView(t) and (isOn(v, t.a) or t.both and isOn(v, t.b)) then has[t.kind] = true end
		end
	end
	local out = {}
	for _, kind in ipairs(KINDS) do if has[kind] then table.insert(out, { key = kind, text = PINS[kind].text, icon = PINS[kind].icon, coords = PINS[kind].coords }) end end
	return out
end

-- A map of this page; lineHost: the frame its lines are drawn on, its own top by default.
local function createMap(parent, lineHost)
	local v = J.CreateMapViewer(parent)
	v.trips = J.CreatePool(function () return makeTrip(v) end)
	v.hot = createLines(lineHost or v.top)
	v.player = J.CreatePlayerMark(v.top)
	return v
end
local LEGEND = { isOn = kindShown, toggle = function (kind) J.SetFilterShown(KEY, PINS[kind].key, not kindShown(kind)) end }

-----------------------------------------
-- a sheet of the panel: what one thing is, from top to bottom

-- sheet:Paint(card): card = { title, sub, state (a colored top with its name; a plain one without), tint (the title's color), inst (its picture), rows, foot }. A row: { left, right, r, g, b }, { head = text }, { text = text, color = { r, g, b } }, or a text. What doesn't fit is left out from the end, and said so.
local function createSheet(parent)
	local sheet = CreateFrame("Frame", nil, parent)
	J.SetBox(sheet, 14, 3, { 0.05, 0.04, 0.03, 1 }, { 0.66, 0.52, 0.25, 1 })
	local art = sheet:CreateTexture(nil, "BORDER")
	art:SetPoint("TOPLEFT", sheet, "TOPLEFT", 4, -4)
	art:SetPoint("TOPRIGHT", sheet, "TOPRIGHT", -4, -4)
	local top = sheet:CreateTexture(nil, "BORDER")
	top:SetTexture("Interface\\Buttons\\WHITE8X8")
	local mark = sheet:CreateTexture(nil, "OVERLAY")
	mark:SetSize(15, 15)
	local function text(font)
		local fs = sheet:CreateFontString(nil, "OVERLAY", font)
		fs:SetJustifyH("LEFT")
		return fs
	end
	local title, sub, state, foot = text("GameFontNormalLarge"), text("GameFontHighlightSmall"), text("GameFontNormal"), text("GameFontHighlightSmall")
	foot:SetPoint("BOTTOMLEFT", sheet, "BOTTOMLEFT", 12, 10)
	foot:SetTextColor(0.5, 0.8, 0.5)
	state:SetTextColor(0.1, 0.07, 0.03)
	state:SetShadowOffset(0, 0)
	local heads, lines = J.CreatePool(function () return text("GameFontNormal") end), J.CreatePool(function () return text("GameFontHighlightSmall") end)
	-- w, h: its size, which a frame doesn't tell before it is laid out
	function sheet:Paint(card)
		local wide, y = self.w - 24, 10
		self:SetSize(self.w, self.h)
		local s = STATE[card.state]
		setShown(art, card.inst ~= nil)
		if card.inst then
			local high = math.floor((self.w - 8) * 0.45)
			art:SetHeight(high)
			J.SetInstanceArt(art, card.inst, self.w - 8, high)
			y = high + 12
		end
		local from = y
		local function put(fs, gap, x)
			fs:ClearAllPoints()
			fs:SetPoint("TOPLEFT", self, "TOPLEFT", 12 + (x or 0), -y)
			y = y + J.TextHeight(fs, wide - (x or 0)) + gap
		end
		title:SetWidth(wide)
		title:SetText(card.title or "")
		if s then title:SetTextColor(0.1, 0.07, 0.03) title:SetShadowOffset(0, 0) else title:SetTextColor(unpack(card.tint or { 1, 0.82, 0 })) title:SetShadowOffset(1, -1) end
		put(title, 2)
		setShown(sub, (card.sub or "") ~= "")
		if (card.sub or "") ~= "" then
			sub:SetWidth(wide)
			sub:SetText(card.sub)
			if s then sub:SetTextColor(0.1, 0.07, 0.03) sub:SetShadowOffset(0, 0) else sub:SetTextColor(0.85, 0.82, 0.75) sub:SetShadowOffset(1, -1) end
			put(sub, 3)
		end
		setShown(state, s ~= nil)
		setShown(top, s ~= nil)
		setShown(mark, s ~= nil and s.mark ~= nil)
		if s then
			state:SetText(s.text)
			mark:SetTexture(s.mark)
			mark:SetPoint("TOPLEFT", self, "TOPLEFT", 11, -y)
			put(state, 6, s.mark and 19 or 0)
			top:SetVertexColor(s.head[1], s.head[2], s.head[3])
			top:ClearAllPoints()
			top:SetPoint("TOPLEFT", self, "TOPLEFT", 4, -(from - 6))
			top:SetPoint("BOTTOMRIGHT", self, "TOPRIGHT", -4, -y)
		end
		y = y + 6
		foot:SetWidth(wide)
		foot:SetText(card.foot or "")
		local bottom = self.h - 14 - (card.foot and J.TextHeight(foot, wide) + 4 or 0)
		heads:Reset()
		lines:Reset()
		local rows = card.rows or {}
		for i, r in ipairs(rows) do
			if y > bottom - (i < #rows and 28 or 14) then
				local fs = lines:Get()
				fs:SetWidth(wide)
				fs:SetJustifyH("LEFT")
				fs:SetText("...")
				fs:SetTextColor(0.6, 0.6, 0.6)
				put(fs, 0)
				break
			end
			if type(r) == "table" and r.head then
				if i > 1 then y = y + 5 end
				local fs = heads:Get()
				fs:SetWidth(wide)
				fs:SetText(r.head)
				put(fs, 3)
			elseif type(r) == "table" and r[2] then
				local fs, v = lines:Get(), lines:Get()
				fs:SetText(r[1])
				fs:SetTextColor(0.78, 0.74, 0.65)
				v:SetText(r[2])
				v:SetTextColor(r[3] or 1, r[4] or 1, r[5] or 1)
				y = J.PutPair(fs, v, self, 12, y, wide) + 4
			else
				local fs = lines:Get()
				fs:SetWidth(wide)
				fs:SetJustifyH("LEFT")
				fs:SetText(type(r) == "table" and r.text or r)
				if type(r) == "table" then fs:SetTextColor(unpack(r.color)) else fs:SetTextColor(0.75, 0.72, 0.65) end
				put(fs, 4)
			end
		end
	end
	return sheet
end

-- The same in the game's tooltip, for a row of the column that the panel would cover.
local function cardTip(tip, card)
	tip:SetText(card.title, 1, 0.82, 0)
	if card.sub then tip:AddLine(card.sub, 1, 1, 1) end
	for _, r in ipairs(card.rows or {}) do
		if type(r) ~= "table" then tip:AddLine(r, 0.75, 0.72, 0.65, true)
		elseif r.head then tip:AddLine(r.head, 1, 0.82, 0)
		elseif r[2] then tip:AddDoubleLine(r[1], r[2], 0.78, 0.74, 0.65, r[3] or 1, r[4] or 1, r[5] or 1)
		else tip:AddLine(r.text, unpack(r.color)) end
	end
	if card.foot then tip:AddLine(card.foot, 0.5, 0.8, 0.5) end
end

-----------------------------------------
-- a zone's numbers, from the same sources as the tabs

local ROWS = {
	{ key = "places", text = "Places explored" },
	{ key = "points", text = "Achievement places" },
	{ key = "quests", text = "Quests", tab = "Quests" },
	{ key = "rares", text = "Rares killed", tab = "Rares" },
	{ key = "critters", text = "Critters", tab = "Critters" },
	{ key = "bosses", text = "Elite and world bosses", tab = "Elite & World Bosses" },
	{ key = "books", text = "Books read", tab = "Library" },
	{ key = "lore", text = "Lore found" },
}

-- data = { world, quests, bounty, books, lore }: whatever of them has come so far. zone nil: everything there is.
local function numbersOf(data, zone, continent)
	local out = {}
	local function add(key, done, total)
		if (total or 0) <= 0 then return end
		out[key] = out[key] or { 0, 0 }
		out[key][1], out[key][2] = out[key][1] + (done or 0), out[key][2] + total
	end
	local function here(id) return zone == nil and (continent == nil or J.WORLD_ZONES[id] and J.WORLD_ZONES[id].continent == continent and not APART[id]) or id == zone end
	for id, z in pairs(data.world and data.world.zones or {}) do
		if here(id) then
			add("places", z.best, z.places)
			add("points", z.bestPoints, z.points)
		end
	end
	if zone == nil and continent == nil then
		-- the tabs' own totals: what lives or stands in several zones counts once
		for _, h in ipairs(data.quests and data.quests.list or {}) do add("quests", h.done, h.countable) end
		if data.bounty then
			local t = data.bounty.totals
			add("rares", t.R.killed, t.R.total)
			add("critters", t.C.done, t.C.total)
			add("bosses", t.W.killed, t.W.total)
		end
		if data.books then add("books", J.CountBooks(data.view, data.books)) end
	else
		for id, h in pairs(data.quests and data.quests.byId or {}) do if J.WORLD_ZONES[id] and here(id) then add("quests", h.done, h.countable) end end
		for _, g in ipairs(data.bounty and data.bounty.groups or {}) do
			if g.zone and g.zone > 0 and here(g.zone) then
				add(g.section == "R" and "rares" or g.section == "C" and "critters" or "bosses", g.section == "C" and g.done or g.killed, g.total)
			end
		end
		if data.books then for id in pairs(J.WORLD_ZONES) do if here(id) then add("books", J.CountBooks(data.view, data.books, id)) end end end
	end
	for id, l in pairs(data.lore and data.lore.byId or {}) do if here(id) then add("lore", l.known, l.total) end end
	return out
end

-- "Level 10-20, Contested"
local function kindOf(zone)
	local z = J.WORLD_ZONES[zone]
	local side = z.team == "A" and "Alliance" or z.team == "H" and "Horde" or SANCTUARY[zone] and "Sanctuary" or "Contested"
	if z.level then return "Level " .. (z.level[1] == z.level[2] and z.level[1] or z.level[1] .. "-" .. z.level[2]) .. ", " .. side end
	return z.city and "Capital city, " .. side or side
end

local function zoneCardRows(data, zone)
	local rows, n, info = {}, numbersOf(data, zone), data.world.zones[zone]
	for _, r in ipairs(ROWS) do
		local v = n[r.key]
		if v then
			local full = v[1] >= v[2]
			table.insert(rows, { r.text, J.Count(v[1], v[2]), full and 0.4 or 1, 1, full and 0.4 or 1 })
		end
	end
	if info.together > info.best then table.insert(rows, "Your characters have found " .. info.together .. " places between them. One of them has to find them all.") end
	if info.state ~= UNEXPLORED and info.who and data.view ~= "C" then table.insert(rows, (info.state == EXPLORED and "Explored by " or "Furthest: ") .. info.who) end
	if J.StageLocked(info.era) then table.insert(rows, J.StageTag(info.era)) end
	return rows
end

-----------------------------------------
-- the page

local STRIP = 52      -- the summary under the world's and a continent's map
local COUNTS = 178    -- the same summary at the right of a continent's map
local READER = 122    -- the text under a zone's map, at least
local GAP = 6
local PANEL = 222     -- the panel beside the four maps
local HEADLINE = 28   -- the line over the maps: how much is explored, and the legend

local function build(panel)
	local db = JournalCharDB.tofuExplore or {}
	JournalCharDB.tofuExplore = db
	JournalCharDB.loreTab = nil -- the old Lore tab's choices
	-- page: "world", a continent's key, or a zone's ID. pick: the place or lore entry open on a zone's page: { area } or { entry }.
	local state = { page = db.page or "world", data = {}, zone = nil, entries = nil, pick = nil }

	local shell = J.CreatePageBody(panel, { loading = "Unrolling the map..." })
	local body = shell.body

	local render, load, open

	-- Sync row: what the account's characters explored, with the exploration achievements and flight paths (src/JournalTofuSync.h)
	local sync, syncState
	local function missing() return syncState and J.Sync.Amounts(syncState.places, syncState.missing, syncState.paths) end
	local function loadSync()
		J.Sync.State("map", function (s)
			syncState = s or syncState
			sync:Refresh()
		end)
	end
	local NO_EXPERIENCE = "Copied places give no discovery experience when you visit them."
	local function runSync()
		J.Sync.Run("map", function (result) J.Sync.ReportMap(result) end)
		sync:Refresh()
	end
	sync = J.CreateSyncBar(body, {
		notice = function () if missing() and not J.Sync.Running("map") then return "Your character is out of sync with the Journal. Sync?" end end,
		tip = function ()
			local text = "Copies to this character what your account has explored: each zone from whichever character has explored the most of it, and the exploration achievements. Flight paths come only from your characters of the same faction. Nothing past this character's progression stage is copied.\n\n|cffff9040" .. NO_EXPERIENCE .. "|r"
			if missing() then text = text .. "\n\nMissing here: " .. missing() .. "." end
			if syncState and syncState.held > 0 then text = text .. "\n\nSome wait for a later progression stage." end
			return text
		end,
		blocked = function ()
			local v = J.ViewFor(KEY)
			if (v == "A" or v == "H") and v ~= J.OwnFaction() then return "This is the other faction's view; Sync copies to the character you are playing." end
			if J.Sync.Running("map") then return "Sync is running." end
			if not syncState then return "Waiting for the server." end
		end,
		run = function ()
			if syncState.places > 0 and UnitLevel("player") < 80 then
				J.Confirm(NO_EXPERIENCE .. " Sync " .. missing() .. " to this character?", "Sync", runSync)
			else
				runSync()
			end
		end,
		auto = {
			get = function () return syncState and syncState.auto end,
			set = function (on)
				J.Sync.SetAuto("map", on, function (now)
					if syncState and now ~= nil then syncState.auto = now end
					sync:Refresh()
				end)
			end,
			tip = "Runs the same Sync each time you log in with this character. Off until you turn it on. " .. NO_EXPERIENCE,
		},
	})

	local rail = J.CreateRail(body, function (id) open(id) end, { width = J.RAIL_WIDE, top = J.SYNC_BAR_HEIGHT })
	local stage = CreateFrame("Frame", nil, body)
	stage:SetPoint("TOPLEFT", rail, "TOPRIGHT", GAP, 0)
	stage:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, 0)

	open = function (page, pick)
		Info.Leave()
		if state.page ~= page then state.zone, state.entries, state.spot = nil, nil, nil end
		state.page, state.pick = page, pick
		db.page = page
		render()
		if type(page) == "number" then load() end
	end

	local function pickPlace(area)
		state.pick = { area = area }
		render()
	end

	local function stateOf(zone)
		local z = state.data.world and state.data.world.zones[zone]
		return z and z.state or UNEXPLORED
	end

	-----------------------------------------
	-- the panel: beside the four maps, always there; on the other pages over the right column while the mouse is over something

	local card = createSheet(stage) -- what the mouse is over
	card:SetFrameLevel(stage:GetFrameLevel() + 40)
	card:EnableMouse(false)
	card:Hide()
	local idle = createSheet(stage) -- while that is nothing, beside the four maps
	idle:Hide()
	local pointing
	function Info.Refresh() if pointing then card:Paint(pointing.card()) end end
	function Info.Leave(owner)
		if not pointing or owner and pointing.owner ~= owner then return end
		pointing = nil
		card:Hide()
		setShown(idle, state.page == "world" and state.data.world ~= nil)
	end
	function Info.Point(owner, key, make, more)
		if pointing and pointing.owner == owner and pointing.key == key then return end
		local mine = { owner = owner, key = key, card = make }
		pointing = mine
		card:Paint(make())
		card:Show()
		idle:Hide()
		if more then J.Debounce("tofu-explore-more", 0.2, function () if pointing == mine then more() end end) end
	end
	-- Where it stands: from the top right corner of the page.
	local function placePanel(w, h, top)
		for _, s in ipairs({ card, idle }) do
			s.w, s.h = w, h
			s:ClearAllPoints()
			s:SetPoint("TOPRIGHT", stage, "TOPRIGHT", 0, -top)
			s:SetSize(w, h)
		end
	end

	-- What a hover alone asks for, kept until something is found: a zone's places by zone and view, an instance's status, and its quests by instance.
	local more = { zones = {}, status = {}, quests = {} }
	local function askZone(zone)
		local view = state.data.view
		local key = zone .. view
		if more.zones[key] then return end
		loadZone(zone, view, function (got)
			if not got then return end
			more.zones[key] = got
			Info.Refresh()
		end)
	end
	local function askInstance(id)
		local inst = J.Instance(id)
		if not inst then return end
		J.LoadStatus(inst, function (st)
			if not st then return end
			more.status[id] = st
			Info.Refresh()
		end)
		J.LoadQuests(inst, function (quests)
			if not quests then return end
			local done = 0
			for _, q in ipairs(quests) do if q.state == J.QUEST.DONE or bit.band(q.flags or 0, 128) ~= 0 then done = done + 1 end end
			more.quests[id] = { done, #quests }
			Info.Refresh()
		end)
	end

	local GOOD, BAD = { 0.4, 1, 0.4 }, { 1, 0.33, 0.33 }
	local function counted(rows, name, v)
		if not v or v[2] <= 0 then return end
		local full = v[1] >= v[2]
		table.insert(rows, { name, J.Count(v[1], v[2]), full and GOOD[1] or 1, 1, full and GOOD[3] or 1 })
	end
	local function stageRow(rows, era) if J.StageLocked(era) then table.insert(rows, J.StageTag(era)) end end
	-- The first most of a list of texts, and how many more there are.
	local function some(rows, head, list, most)
		if #list == 0 then return end
		table.insert(rows, { head = head })
		for i = 1, #list > most + 1 and most or #list do table.insert(rows, list[i]) end
		if #list > most + 1 then table.insert(rows, "and " .. (#list - most) .. " more") end
	end
	-- The ways that leave a zone, but not the one given.
	local function waysOf(zone, but, instances)
		local out = {}
		for _, t in ipairs(travel or {}) do
			for _, e in ipairs({ t.a, t.both and t.b or nil }) do
				if t ~= but and e.zone == zone and forView(t) and (t.instance ~= nil) == (instances or false) then
					local color = J.StageLocked(t.era) and { 0.55, 0.55, 0.55 } or t.team and TEAM_COLOR[t.team] or { 0.9, 0.87, 0.78 }
					local bosses = t.instance and J.Instance(t.instance) and J.BossCountText(J.Instance(t.instance), J.ViewFor(KEY))
					table.insert(out, bosses and { t.name, bosses, 1, 1, 1 } or { text = t.instance and t.name or wayText(t, e), color = color })
				end
			end
		end
		return out
	end

	local function zoneCard(zone)
		local z, info = J.WORLD_ZONES[zone], state.data.world.zones[zone]
		if not info then return { title = z.name, sub = kindOf(zone) } end
		local rows, found = zoneCardRows(state.data, zone), more.zones[zone .. (state.data.view or "")]
		if found and info.state ~= EXPLORED then
			local missing = {}
			for _, p in ipairs(found.places) do if not p.found then table.insert(missing, p.name) end end
			some(rows, "Not found yet", missing, 6)
		end
		some(rows, "Instances", waysOf(zone, nil, true), 6)
		some(rows, "Ways to other lands", waysOf(zone), z.city and 10 or 4)
		local flights = {}
		for _, p in ipairs(found and found.pins or {}) do if p.kind == "F" then table.insert(flights, p.name) end end
		some(rows, #flights == 1 and "Flight master" or "Flight masters", flights, 3)
		return { title = z.name, sub = kindOf(zone), state = info.state, rows = rows, foot = "Click to open its page." }
	end

	local function clock(seconds)
		local m, s = math.floor(seconds / 60), seconds % 60
		return m == 0 and s .. " s" or m .. " min" .. (s > 0 and " " .. s .. " s" or "")
	end
	-- What a zone at the other end of a way is, in a few rows.
	local function zoneRows(rows, zone)
		local z, info = J.WORLD_ZONES[zone], state.data.world and state.data.world.zones[zone]
		if not z then return end
		table.insert(rows, { head = z.name })
		table.insert(rows, kindOf(zone))
		if not info then return end
		table.insert(rows, { text = STATE[info.state].text, color = STATE[info.state].name })
		local n = numbersOf(state.data, zone)
		counted(rows, "Places explored", n.places)
		counted(rows, "Quests", n.quests)
	end

	local function instanceCard(t)
		local inst = J.Instance(t.instance)
		if not inst then return { title = t.name, sub = PINS[t.kind].one, foot = "Click to open its page." } end
		local rows, sizes, seen = {}, {}, {}
		local low, high = J.TierLevels(inst)
		for _, v in ipairs(inst.variants) do
			if (v.players or 0) > 0 and not seen[v.players] then
				seen[v.players] = true
				table.insert(sizes, v.players)
			end
		end
		table.sort(sizes)
		table.insert(rows, { "Level", low == high and tostring(low) or low .. "-" .. high })
		if #sizes > 0 then table.insert(rows, { "Players", table.concat(sizes, " or ") }) end
		local bosses = J.BossCountText(inst, J.ViewFor(KEY))
		if bosses then table.insert(rows, { J.BossCountName(inst) .. " defeated", bosses, 1, 1, 1 }) end
		counted(rows, "Quests done", more.quests[t.instance])
		local z = J.WORLD_ZONES[t.a.zone]
		if z then table.insert(rows, { "Zone", z.name }) end
		stageRow(rows, t.era)
		local st = more.status[t.instance]
		if st then
			for _, v in ipairs(inst.variants) do
				local s = st.variants[v.id]
				if s and s.saved then table.insert(rows, { "Saved" .. (#inst.variants > 1 and ", " .. v.label or ""), (s.resetIn or 0) > 0 and SecondsToTime and SecondsToTime(s.resetIn, true) or "", 1, 0.6, 0.3 }) end
			end
			for _, v in ipairs(inst.variants) do
				local all = st.requirements[v.id]
				if all and #all > 0 then
					table.insert(rows, { head = "Requirements" })
					for _, r in ipairs(all) do
						local what = J.RequirementText(r)
						if what then table.insert(rows, { text = what, color = r.have and GOOD or r.optional and { 0.75, 0.72, 0.65 } or BAD }) end
					end
					break
				end
			end
		end
		return { title = t.name, sub = PINS[t.kind].one, inst = inst, rows = rows, foot = "Click to open its page." }
	end

	-- How one gets back from where a portal leads, where that isn't by its other end or another portal.
	local BACK = { [4080] = "No portal. The flight master at the Shattered Sun Staging Area, or your Hearthstone." }
	local function routeCard(t, from)
		local to, rows = from == t.a and t.b or t.a, {}
		local who = t.team == "A" and "Alliance" or t.team == "H" and "Horde" or "both factions"
		if t.kind == "P" then
			table.insert(rows, { "Leads to", endName(to) })
			local back = t.both and "The same way"
			for _, o in ipairs(travel or {}) do
				if not back and o ~= t and o.kind == "P" and o.a.zone == to.zone and o.b.zone == from.zone and (o.team == t.team or o.team == "N" or t.team == "N") then back = "By a portal there" end
			end
			table.insert(rows, { "Way back", back or BACK[to.zone] or "No portal" })
		else
			table.insert(rows, { "From", endName(from) })
			table.insert(rows, { "To", endName(to) })
			local ride = from == t.a and t.there or from ~= t.a and t.back or nil
			if ride then table.insert(rows, { "Ride", clock(ride) }) end
			if t.round then table.insert(rows, { "Leaves every", clock(t.round) }) end
		end
		stageRow(rows, t.era)
		zoneRows(rows, to.zone)
		some(rows, "Also leaves from there", waysOf(to.zone, t), 5)
		return { title = t.name or wayText(t, from), sub = PINS[t.kind].one .. ", " .. who, tint = TEAM_COLOR[t.team], rows = rows, foot = t.kind == "P" and "Click to see where it leads." or "Click to see its other end." }
	end

	local function wayCard(list)
		if #list == 1 then return list[1].t.instance and instanceCard(list[1].t) or routeCard(list[1].t, list[1].e) end
		local instances, rows = list[1].t.instance ~= nil, {}
		for _, s in ipairs(list) do
			local t, inst = s.t, s.t.instance and J.Instance(s.t.instance)
			table.insert(rows, { head = instances and t.name or wayText(t, s.e) })
			if inst then
				local low, high = J.TierLevels(inst)
				table.insert(rows, { PINS[t.kind].one .. ", level " .. (low == high and low or low .. "-" .. high), J.BossCountText(inst, J.ViewFor(KEY)) or " ", 1, 1, 1 })
			elseif instances then
				table.insert(rows, PINS[t.kind].one)
			else
				table.insert(rows, { text = t.team == "A" and "Alliance" or t.team == "H" and "Horde" or "Both factions", color = TEAM_COLOR[t.team] })
			end
			stageRow(rows, t.era)
		end
		return { title = #list .. (instances and " instances" or " portals"), sub = "In one place", rows = rows, foot = "Click to pick one." }
	end
	local function askWays(list) if #list == 1 and list[1].t.instance then askInstance(list[1].t.instance) end end

	-- What the panel says beside the four maps while the mouse is over nothing.
	local function idleCard()
		local world, rows, close, count = state.data.world, {}, {}, { [UNEXPLORED] = 0, [STARTED] = 0, [EXPLORED] = 0 }
		for id, z in pairs(world.zones) do
			if J.WORLD_ZONES[id] then
				count[z.state] = (count[z.state] or 0) + 1
				if z.state == STARTED and z.places > 0 then table.insert(close, { id = id, part = z.best / z.places, z = z }) end
			end
		end
		local here = J.WORLD_ZONES[world.here]
		if here then
			table.insert(rows, { head = "You are here" })
			local z = world.zones[world.here]
			table.insert(rows, z and { here.name, J.Count(z.best, z.places), unpack(STATE[z.state].name) } or here.name)
		end
		table.insert(rows, { head = "Zones" })
		for _, s in ipairs({ EXPLORED, STARTED, UNEXPLORED }) do table.insert(rows, { STATE[s].text, tostring(count[s]), unpack(STATE[s].name) }) end
		table.sort(close, function (a, b)
			if a.part ~= b.part then return a.part > b.part end
			return J.WORLD_ZONES[a.id].name < J.WORLD_ZONES[b.id].name
		end)
		if #close > 0 then table.insert(rows, { head = "Closest to explored" }) end
		for i = 1, math.min(12, #close) do table.insert(rows, { J.WORLD_ZONES[close[i].id].name, J.Count(close[i].z.best, close[i].z.places), 1, 0.82, 0 }) end
		return { title = "Azeroth", rows = rows, foot = "Point at the map to read more." }
	end

	-----------------------------------------
	-- the world's and a continent's page

	local wide = CreateFrame("Frame", nil, stage)
	wide:SetAllPoints(stage)

	-- A capital's icon with a ring in its state's color, over the map.
	local function makeCity(canvas)
		local b = CreateFrame("Button", nil, canvas.top)
		b.icon = b:CreateTexture(nil, "ARTWORK")
		b.icon:SetAllPoints(b)
		b.ring = b:CreateTexture(nil, "OVERLAY")
		b.ring:SetTexture(ART .. "icons")
		b.ring:SetTexCoord(iconCoords(RING))
		b.ring:SetAllPoints(b)
		local hl = b:CreateTexture(nil, "HIGHLIGHT")
		hl:SetTexture(ART .. "icons")
		hl:SetTexCoord(iconCoords(RING))
		hl:SetBlendMode("ADD")
		hl:SetAllPoints(b)
		b:SetScript("OnEnter", function (self)
			local zone = self.zone
			Info.Point(self, zone, function () return zoneCard(zone) end, function () askZone(zone) end)
		end)
		b:SetScript("OnLeave", function (self) Info.Leave(self) end)
		b:SetScript("OnClick", function (self) J.Step(open, self.zone) end)
		return b
	end

	-- The lines between the four maps lie on a frame over all of them, under their icons.
	local over = CreateFrame("Frame", nil, wide)
	over:SetAllPoints(wide)
	local maps, lines = {}, createLines(over)
	for _, c in ipairs(J.WORLD_CONTINENTS) do
		local m = createMap(wide, over)
		m.continent = c
		m.cities = J.CreatePool(function () return makeCity(m) end)
		m.wayCard, m.askWays = wayCard, askWays
		m:PlaceButtons("TOPLEFT") -- off the continent's painted name
		m:AddButton("open", "Interface\\COMMON\\UI-Searchbox-Icon", "Open " .. c.name, function () J.Step(open, c.key) end)
		m.up = J.CreateButton(m.top, "Back to Azeroth", 130, 22)
		m.up:SetPoint("TOPRIGHT", m, "TOPRIGHT", -8, -8)
		m.up:SetFrameLevel(m.top:GetFrameLevel() + 7) -- over the icons
		m.up:SetScript("OnClick", function () J.Step(open, "world") end)
		m.over = function (x, y)
			local id = x and J.WorldCell(c.look, x, y)
			if id and id > 0 and (not state.data.world or not showsState(stateOf(id))) then id = nil end
			if id and id < 0 and not showsState(CLOSED) then id = nil end
			if not id then
				m.lit = nil
				m.glow:Hide()
				Info.Leave(m)
				return
			end
			if m.lit ~= id then
				m.lit = id
				local cell = id > 0 and J.WORLD_ZONES[id].cell or id < 0 and c.closed[-id].cell
				if cell then m:Light(ART .. (id > 0 and "z" .. id or c.closed[-id].art), cell[1], cell[2], cell[3], cell[4], 0, cell[5], 0, cell[6]) end
			end
			if id > 0 then
				Info.Point(m, id, function () return zoneCard(id) end, function () askZone(id) end)
			else
				Info.Point(m, id, function () return { title = c.closed[-id].name, state = CLOSED, rows = { c.closed[-id].why } } end)
			end
		end
		m.click = function (x, y)
			local id = J.WorldCell(c.look, x, y)
			if id and id > 0 then J.Step(open, id) end
		end
		m.onUp = function () if state.page == c.key then J.Step(open, "world") end end
		maps[c.key] = m
	end

	over:SetFrameLevel(maps.kal.top:GetFrameLevel())

	-- Over the maps: how many zones are explored, and the legend.
	local headline = wide:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	headline:SetPoint("TOPLEFT", wide, "TOPLEFT", 4, -5)
	local wideLegend = J.CreateMapLegend(wide, LEGEND)
	wideLegend:SetPoint("TOPRIGHT", wide, "TOPRIGHT", 0, -1)

	-- The part of a continent's map that shows all of its land in a frame of this shape.
	local function partOf(c, w, h)
		local x, y, lw, lh = unpack(c.land)
		x, y = x - 6, math.max(0, y - 4)
		lw, lh = lw + 12, math.min(MAP_HEIGHT - y, lh + 8)
		local s = math.min(w / lw, h / lh)
		s = math.max(s, w / MAP_WIDTH, h / MAP_HEIGHT) -- never past the painted map
		local pw, ph = w / s, h / s
		return { folder = c.map, muted = true, x = math.max(0, math.min(MAP_WIDTH - pw, x + lw / 2 - pw / 2)), y = math.max(0, math.min(MAP_HEIGHT - ph, y + lh / 2 - ph / 2)), w = pw }
	end

	local function drawWideLines()
		local shown = {}
		for _, c in ipairs(J.WORLD_CONTINENTS) do if state.page == "world" or state.page == c.key then table.insert(shown, maps[c.key]) end end
		drawLines(lines, shown, state.lineKind)
	end

	-- What is on a continent's painted map, in the part of it in view.
	local function paintContinent(m)
		local c, size = m.continent, m.citySize
		m.cities:Reset()
		m.covers = {}
		if kindShown("C") then
			for id, z in pairs(J.WORLD_ZONES) do
				if z.continent == c.key and z.city and showsState(stateOf(id)) then table.insert(m.covers, { z.at[1], z.at[2], size }) end
			end
		end
		if showsState(CLOSED) then
			for _, n in ipairs(c.closed) do m:Cell(ART .. n.art, STATE[CLOSED].cell, 1, n.cell[1], n.cell[2], n.cell[3], n.cell[4], 0, n.cell[5], 0, n.cell[6]) end
		end
		local painted = c.key == "nor" or c.key == "out" -- the painted map names its zones
		local slack = state.page == "world" and m.view.zoom == 1 and 1.15 or 1.6
		for id, z in pairs(J.WORLD_ZONES) do
			local s = stateOf(id)
			if z.continent == c.key and showsState(s) then
				if z.cell then m:Cell(ART .. "z" .. id, STATE[s].cell, 1, z.cell[1], z.cell[2], z.cell[3], z.cell[4], 0, z.cell[5], 0, z.cell[6]) end
				if z.city then
					local x, y, seen = m:Spot(z.at[1], z.at[2])
					if seen and kindShown("C") then
						local b = m.cities:Get()
						b.zone = id
						b:SetSize(size, size)
						b:SetFrameLevel(m.top:GetFrameLevel() + 3)
						b:ClearAllPoints()
						b:SetPoint("CENTER", m, "TOPLEFT", x, -y)
						if b.drawn ~= id then
							b.drawn = id
							J.SetPortrait(b.icon, J.NameIcon(z.name))
						end
						b.ring:SetVertexColor(unpack(STATE[s].cell))
					end
				elseif not painted then
					m:Label(z.name, z.at[1], z.at[2], z.at[3], 9, slack)
				end
			end
		end
		if showsState(CLOSED) and not painted then
			for _, n in ipairs(c.closed) do m:Label(n.name, n.at[1], n.at[2], n.at[3], 9, 1.3) end
		end
		drawTrips(m, state.page == "world" and 15 or 18)
		drawPlayer(m, state.player)
	end

	local function drawContinent(m, left, top, w, h, size)
		local c = m.continent
		m:ClearAllPoints()
		m:SetPoint("TOPLEFT", wide, "TOPLEFT", left, -top)
		m.left, m.under, m.width, m.height, m.citySize = left, top, w, h, size
		m.siblings = state.page == "world" and maps or nil
		setShown(m.up, state.page == c.key)
		setShown(m.buttons.open, state.page == "world")
		m:Show()
		m:SetMap(partOf(c, w, h), state.page)
	end
	for _, m in pairs(maps) do
		m.paint = paintContinent
		m.onMove = function () Info.Leave() drawWideLines() end
	end

	-- The summary: what each World tab counts, for what the map shows. A click opens the tab.
	local strip = {}
	for i, r in ipairs(ROWS) do
		local b = CreateFrame("Button", nil, wide)
		b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		b.text:SetPoint("TOP", b, "TOP", 0, -8)
		b.count = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		b.count:SetPoint("TOP", b.text, "BOTTOM", 0, -3)
		b.bar = J.CreateBar(b, 4)
		b.bar:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 8, 5)
		b.bar:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -8, 5)
		if r.tab then
			J.CreateHighlight(b)
			b:SetScript("OnClick", function () J.OpenSection(r.key == "books" and "library" or r.key) end)
			J.SetTooltip(b, "Open " .. r.tab, "ANCHOR_TOP")
		end
		strip[i] = b
	end

	local function setCount(b, v)
		b.count:SetText(v and (J.Count(v[1], v[2])) or "...")
		local full = v and v[1] >= v[2]
		if full then b.count:SetTextColor(0.4, 1, 0.4) else b.count:SetTextColor(1, 1, 1) end
		b.bar:SetCount(v and v[1], v and v[2])
	end

	local countBox = J.CreateInset(wide) -- around the summary beside a continent's map
	countBox:SetPoint("BOTTOMRIGHT", wide, "BOTTOMRIGHT", 0, 0)

	local function renderWide(w, h)
		local all = state.page == "world"
		for _, c in ipairs(J.WORLD_CONTINENTS) do maps[c.key]:Hide() end
		local n = numbersOf(state.data, nil, not all and state.page or nil)
		if all then
			-- Kalimdor and the Eastern Kingdoms at the sides, Northrend over Outland between them, each frame in its land's shape, as large as all four fit
			local high = h - STRIP
			local west, east = CONTINENT.kal.land[3] + 12, CONTINENT.ek.land[3] + 16 -- map pixels
			local north, south = MAP_HEIGHT / MAP_WIDTH, 0.96
			-- the height at which the three columns are as wide as the page: tall = west and east at MAP_HEIGHT, and mid * (north + south) + 5
			local room = w - PANEL - GAP - 8
			local tall = math.min(high - HEADLINE - 3, (room + 5 / (north + south)) / ((west + east) / MAP_HEIGHT + 1 / (north + south)))
			local s, mid = tall / MAP_HEIGHT, (tall - 5) / (north + south)
			west, east = west * s, east * s
			local left = math.max(0, (room - west - east - mid) / 2)
			local top = HEADLINE + (high - HEADLINE - 3 - tall) / 2
			drawContinent(maps.kal, left, top, west, tall, 24)
			drawContinent(maps.nor, left + west + 4, top, mid, mid * north, 24)
			drawContinent(maps.out, left + west + 4, top + mid * north + 5, mid, mid * south, 24)
			drawContinent(maps.ek, left + west + mid + 8, top, east, tall, 24)
			placePanel(PANEL, high - HEADLINE - 3, HEADLINE)
			idle:Paint(idleCard())
			local world = state.data.world
			headline:SetText("Azeroth: " .. world.explored .. " of " .. world.total .. " zones explored")
		else
			-- the whole painted map, and the summary at its right
			local high = math.min(h - HEADLINE, (w - COUNTS - GAP) * MAP_HEIGHT / MAP_WIDTH)
			local broad = high * MAP_WIDTH / MAP_HEIGHT
			drawContinent(maps[state.page], 0, HEADLINE, broad, high, 30)
			countBox:SetPoint("TOPLEFT", wide, "TOPLEFT", broad + GAP, -HEADLINE)
			placePanel(w - broad - GAP, h - HEADLINE, HEADLINE)
			headline:SetText(CONTINENT[state.page].name)
		end
		setShown(countBox, not all)
		drawWideLines()
		local shown = {}
		for _, c in ipairs(J.WORLD_CONTINENTS) do if all or state.page == c.key then table.insert(shown, maps[c.key]) end end
		wideLegend:Set(kindsOf(shown, { C = true }), w - J.TextWidth(headline:GetText(), GameFontNormalLarge) - 20, true)
		for i, r in ipairs(ROWS) do
			local b = strip[i]
			b:ClearAllPoints()
			if all then
				b:SetPoint("BOTTOMLEFT", wide, "BOTTOMLEFT", (i - 1) * w / #ROWS, 0)
				b:SetSize(w / #ROWS, STRIP - 2)
			else
				b:SetPoint("TOPLEFT", countBox, "TOPLEFT", 6, -8 - (i - 1) * (STRIP + 6))
				b:SetPoint("RIGHT", countBox, "RIGHT", -6, 0)
				b:SetHeight(STRIP - 2)
			end
			b.text:SetText((r.text:gsub(" explored$", ""):gsub(" killed$", ""):gsub(" read$", ""):gsub(" found$", ""):gsub("^Achievement places$", "Achievement")))
			setCount(b, n[r.key])
		end
	end

	-----------------------------------------
	-- a zone's page: the map, the text under it, and the panel at its right

	local near = CreateFrame("Frame", nil, stage)
	near:SetAllPoints(stage)
	near:Hide()
	local map = createMap(near)
	map.wayCard, map.askWays = wayCard, askWays
	map:PlaceButtons("TOPLEFT")
	map:SetPoint("TOPLEFT", near, "TOPLEFT", 0, -HEADLINE)
	map.lines = createLines(map.top)
	local nearLegend = J.CreateMapLegend(near, LEGEND)
	-- A kind pointed at in the legend shows all of its lines.
	local function light(kind)
		state.lineKind = kind
		if type(state.page) == "number" then drawLines(map.lines, { map }, kind) else drawWideLines() end
	end
	LEGEND.enter, LEGEND.leave = light, function () light(nil) end
	nearLegend:SetPoint("TOPLEFT", near, "TOPLEFT", 0, -1)

	local reader = J.CreateInset(near)
	reader:SetPoint("TOPLEFT", map, "BOTTOMLEFT", 0, -GAP)
	reader:SetPoint("BOTTOMLEFT", near, "BOTTOMLEFT", 0, 0)
	local title = reader:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	title:SetPoint("TOPLEFT", reader, "TOPLEFT", 12, -9)
	title:SetPoint("RIGHT", reader, "RIGHT", -110, 0)
	title:SetJustifyH("LEFT")
	local kind = reader:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	kind:SetPoint("TOPRIGHT", reader, "TOPRIGHT", -14, -12)
	kind:SetTextColor(0.7, 0.7, 0.7)
	local area = J.CreateScrollArea(reader)
	area:SetPoint("TOPLEFT", reader, "TOPLEFT", 12, -32)
	area:SetPoint("BOTTOMRIGHT", reader, "BOTTOMRIGHT", -28, 8)
	-- A fixed width: a string sized by two anchors stops at a few lines.
	local text = area.content:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	text:SetPoint("TOPLEFT", area.content, "TOPLEFT", 0, -2)
	text:SetJustifyH("LEFT")
	text:SetJustifyV("TOP")
	text:SetSpacing(2)
	local function setText(str)
		text:SetText(str)
		area:ScrollToTop()
		area:SetContentHeight(J.TextHeight(text, math.max(200, area:GetWidth() - 10)) + 10)
	end

	-- The zone's panel: core's detail panel in a frame as wide as the map leaves.
	local side = CreateFrame("Frame", nil, near)
	side:SetPoint("TOPRIGHT", near, "TOPRIGHT", 0, 0)
	side:SetPoint("BOTTOMRIGHT", near, "BOTTOMRIGHT", 0, 0)
	local kept = { page = KEY, folds = function ()
		db.folds = db.folds or {}
		return db.folds
	end, redraw = function () render() end }
	local d = J.CreateDetailPanel(side, kept)
	J.CreatePanelRows(d, kept)
	local function unlight()
		map.glow:Hide()
		map.lit = nil
	end

	-- The lore entry about a place, by its area. A place named as its zone is the zone, so no place entry takes it.
	local function entryOf(place)
		if place == state.page then return end
		for _, e in ipairs(state.entries or {}) do
			for _, a in ipairs(e.areas) do if a == place and e.kind == 1 then return e end end
		end
	end

	local pins = J.CreatePool(function ()
		local b = CreateFrame("Button", nil, map.top)
		b:SetSize(16, 16)
		b.icon = b:CreateTexture(nil, "ARTWORK")
		b.icon:SetAllPoints(b)
		b:SetScript("OnEnter", function (self)
			local pin = self.pin
			Info.Point(self, pin, function ()
				local rows = {}
				if pin.kind == "Q" then table.insert(rows, pin.left > 0 and { "Quests still to do", pin.left .. " of " .. pin.total } or { text = "Every quest done", color = GOOD }) end
				return { title = pin.name, sub = PINS[pin.kind].one, rows = rows }
			end)
		end)
		b:SetScript("OnLeave", function (self) Info.Leave(self) end)
		return b
	end)
	-- A place off the map's ground (a reef, a city under it): a round mark instead of a cell.
	local marks = J.CreatePool(function ()
		local b = CreateFrame("Button", nil, map.top)
		b:SetSize(18, 18)
		b.icon = b:CreateTexture(nil, "ARTWORK")
		b.icon:SetTexture(ART .. "icons")
		b.icon:SetTexCoord(iconCoords(DOT))
		b.icon:SetAllPoints(b)
		b:SetScript("OnEnter", function (self) map.placeCard(self, self.area) end)
		b:SetScript("OnLeave", function (self) Info.Leave(self) end)
		b:SetScript("OnClick", function (self) J.Step(pickPlace, self.area) end)
		return b
	end)

	-- The spot another page sent the player to (J.OpenExploreSpot): a ring with its name, around an icon when it has one.
	local spotMark = CreateFrame("Frame", nil, map.top)
	spotMark:SetSize(40, 40)
	spotMark.ring = spotMark:CreateTexture(nil, "OVERLAY")
	spotMark.ring:SetTexture(ART .. "icons")
	spotMark.ring:SetTexCoord(iconCoords(RING))
	spotMark.ring:SetVertexColor(1, 0.25, 0.15)
	spotMark.ring:SetAllPoints(spotMark)
	spotMark.icon = spotMark:CreateTexture(nil, "ARTWORK")
	spotMark.icon:SetSize(22, 22)
	spotMark.icon:SetPoint("CENTER", spotMark, "CENTER", 0, 0)
	spotMark:SetScript("OnEnter", function (self)
		local spot = state.spot
		if not spot then return end
		Info.Point(self, spot, function () return { title = spot.name, sub = spot.place } end)
	end)
	spotMark:SetScript("OnLeave", function (self) Info.Leave(self) end)
	spotMark.name = spotMark:CreateFontString(nil, "OVERLAY")
	spotMark.name:SetFont(STANDARD_TEXT_FONT, 13, "OUTLINE")
	spotMark.name:SetTextColor(1, 0.9, 0.5)
	spotMark:Hide()

	-- Or the ground another page asked for (spot.ground): all that is within GROUND map pixels of one of its places, tinted, with a red edge. The client draws no curves, so it is laid in strips.
	local ground = J.CreatePool(function () return map.top:CreateTexture(nil, "BACKGROUND") end)
	map.ground = ground
	local groundName = map.top:CreateFontString(nil, "OVERLAY")
	groundName:SetFont(STANDARD_TEXT_FONT, 14, "OUTLINE")
	groundName:SetTextColor(1, 0.9, 0.5)
	groundName:SetPoint("TOP", map, "TOP", 0, -12)
	map.groundName = groundName
	local function drawGround(self, places)
		local reach, at = GROUND * self.scale, {}
		local top, bottom = self.height, 0
		for _, p in ipairs(places) do
			local x, y = self:Spot(p[1] * MAP_WIDTH, p[2] * MAP_HEIGHT)
			if x > -reach and y > -reach and x < self.width + reach and y < self.height + reach then
				table.insert(at, { x, y })
				top, bottom = math.min(top, y - reach), math.max(bottom, y + reach)
			end
		end
		-- What lies within r of a place on the line y, as { left, right } from left to right; gaps too small to see are closed.
		local function across(y, r, gap)
			local all, out = {}, {}
			for _, p in ipairs(at) do
				local d = r * r - (p[2] - y) ^ 2
				if d > 0 then table.insert(all, { p[1] - math.sqrt(d), p[1] + math.sqrt(d) }) end
			end
			table.sort(all, function (a, b) return a[1] < b[1] end)
			for _, s in ipairs(all) do
				local last = out[#out]
				if last and s[1] - last[2] < gap then last[2] = math.max(last[2], s[2]) else table.insert(out, s) end
			end
			return out
		end
		local function strip(left, right, y, high, r, g, b, a)
			left, right = math.max(0, left), math.min(self.width, right)
			if right - left < 0.5 then return end
			local t = ground:Get()
			t:SetTexture(r, g, b, a)
			t:ClearAllPoints()
			t:SetPoint("TOPLEFT", self, "TOPLEFT", left, -y)
			t:SetSize(right - left, high)
		end
		for y = math.max(0, math.floor(top)), math.min(self.height, math.ceil(bottom)) - 1, GROUND_STEP do
			local high = math.min(GROUND_STEP, self.height - y)
			-- closed further than the edge, else a hole that is nearly shut would be all edge
			local inner = across(y + high / 2, reach - GROUND_EDGE, 2 * reach)
			for _, s in ipairs(across(y + high / 2, reach, GROUND_GAP)) do
				local from = s[1]
				for _, i in ipairs(inner) do
					local left, right = math.max(i[1], s[1] + 1), math.min(i[2], s[2] - 1)
					if right > left then
						strip(from, left, y, high, 1, 0.2, 0.12, 1)
						strip(left, right, y, high, 1, 0.2, 0.1, 0.22)
						from = right
					end
				end
				strip(from, s[2], y, high, 1, 0.2, 0.12, 1)
			end
		end
	end

	local function placeState(p) return p and p.found and EXPLORED or UNEXPLORED end
	map.placeCard = function (owner, place)
		local p = state.zone and state.zone.byArea[place]
		if not p then return end
		local lines = {}
		if not p.asked then table.insert(lines, "An extra place: the achievement doesn't ask for it.") end
		if p.found and not p.mine and state.data.view ~= "C" then table.insert(lines, "This character hasn't been here.") end
		table.insert(lines, p.found and "Click to read its lore." or "Its lore opens when you find it.")
		Info.Point(owner, place, function () return { title = p.name, state = placeState(p), rows = lines } end)
	end

	local function placeCell(zone, place)
		local q = J.WORLD_ZONES[zone].places[place]
		if q then return ART .. "p" .. zone, q[1], q[2], q[3], q[4], q[5], q[6], q[7], q[8] end
	end
	map.lightPlace = function (place)
		if type(state.page) == "number" and J.WORLD_ZONES[state.page].places[place] then map:Light(placeCell(state.page, place)) else map.glow:Hide() end
	end
	map.over = function (x, y)
		local z = J.WORLD_ZONES[state.page]
		local place = x and z and z.look and J.WorldCell(z.look, x, y)
		local p = place and state.zone and state.zone.byArea[place]
		if not p or not showsState(placeState(p)) then
			if map.lit then map.glow:Hide() end
			map.lit = nil
			Info.Leave(map)
			return
		end
		if map.lit ~= place then
			map.lit = place
			map.lightPlace(place)
		end
		map.placeCard(map, place)
	end
	map.click = function (x, y)
		local z = J.WORLD_ZONES[state.page]
		local place = z and z.look and J.WorldCell(z.look, x, y)
		if place and state.zone and state.zone.byArea[place] then
			J.Step(pickPlace, place)
		end
	end

	local backButton = J.CreateButton(map.top, "", 170, 22)
	backButton:SetPoint("TOPRIGHT", map, "TOPRIGHT", -8, -8)
	map.onUp = function () J.Step(open, APART[state.page] and "world" or J.WORLD_ZONES[state.page].continent) end
	map.onMove = function () Info.Leave() end
	backButton:SetScript("OnClick", map.onUp)
	backButton:SetFrameLevel(map.top:GetFrameLevel() + 7) -- over the icons

	-- What is on a zone's painted map, in the part of it in view.
	map.paint = function (self)
		local z = J.WORLD_ZONES[self.zone]
		pins:Reset()
		marks:Reset()
		-- Puts b on a place of the map (map pixels), or hides it when that isn't in view.
		local function put(b, x, y, level)
			local fx, fy, seen = self:Spot(x, y)
			setShown(b, seen)
			b:ClearAllPoints()
			b:SetPoint("CENTER", self, "TOPLEFT", fx, -fy)
			b:SetFrameLevel(self.top:GetFrameLevel() + level)
		end
		local spot = state.spot
		setShown(spotMark, false)
		ground:Reset()
		setShown(groundName, spot ~= nil and spot.ground ~= nil)
		if spot and spot.ground then
			groundName:SetText(spot.name or "")
			drawGround(self, spot.ground)
		end
		if spot and spot.x and spot.y then
			put(spotMark, spot.x * MAP_WIDTH, spot.y * MAP_HEIGHT, 6)
			spotMark.name:SetText(spot.name or "")
			-- near the map's side the name grows inward, so that it stays on the map
			local at = self:Spot(spot.x * MAP_WIDTH, 0) / self.width
			local side = at > 0.7 and "RIGHT" or at < 0.3 and "LEFT" or ""
			spotMark.name:ClearAllPoints()
			spotMark.name:SetPoint("BOTTOM" .. side, spotMark, "TOP" .. side, 0, -2)
			setShown(spotMark.icon, spot.icon ~= nil)
			if spot.icon then spotMark.icon:SetTexture(spot.icon) end
			spotMark:EnableMouse(spot.icon ~= nil)
		end
		drawLines(self.lines, { self }, state.lineKind)
		drawTrips(self, 18)
		drawPlayer(self, state.player)
		local found = state.zone
		if not found then return end
		for place in pairs(z.places) do
			local p = found.byArea[place]
			local s = placeState(p)
			if p and showsState(s) then
				local lit = state.pick and state.pick.area == place
				local path, x, y, cw, ch, u1, u2, v1, v2 = placeCell(self.zone, place)
				self:Cell(path, picked and { 1, 0.95, 0.6 } or STATE[s].cell, s == UNEXPLORED and (spot and (spot.icon or spot.ground) and SPOT_COVER or 0.85) or 1, x, y, cw, ch, u1, u2, v1, v2)
			end
		end
		for place, at in pairs(z.marks or {}) do
			local p = found.byArea[place]
			local s = placeState(p)
			if p and showsState(s) then
				local b = marks:Get()
				b.area = place
				put(b, at[1], at[2], 1)
				b.icon:SetVertexColor(unpack(STATE[s].cell))
			end
		end
		for _, p in ipairs(found.pins) do
			if kindShown(p.kind) then
				local b = pins:Get()
				b.pin = p
				local finished = p.kind == "Q" and p.left == 0
				b.icon:SetTexture(PINS[p.kind].icon)
				b.icon:SetDesaturated(finished)
				b:SetAlpha(finished and 0.6 or 1)
				put(b, p.x * MAP_WIDTH, p.y * MAP_HEIGHT, finished and 1 or p.kind == "Q" and 2 or 3)
			end
		end
	end

	local function renderMap(w, h)
		local z = J.WORLD_ZONES[state.page]
		map.width, map.height, map.zone, map.continent = w, h, state.page, CONTINENT[z.continent]
		backButton:SetText("Back to " .. (APART[state.page] and "Azeroth" or CONTINENT[z.continent].name))
		map:SetMap({ folder = z.map, tile = z.tile, x = 0, y = 0, w = MAP_WIDTH, overlays = z.overlays }, state.page)
		local has = {}
		for _, p in ipairs(state.zone and state.zone.pins or {}) do has[p.kind] = true end
		nearLegend:Set(kindsOf({ map }, has), w)
	end

	local serial = 0
	local function renderText()
		serial = serial + 1
		local mine = serial
		local pick, entry, p = state.pick, nil, nil
		if pick and pick.area then
			p = state.zone and state.zone.byArea[pick.area]
			entry = entryOf(pick.area)
			-- a place named as its zone is the zone
			if not entry and pick.area == state.page then entry = state.entries and state.entries[1] and state.entries[1].kind == 0 and state.entries[1] or nil end
		elseif pick and pick.entry then
			for _, e in ipairs(state.entries or {}) do if e.id == pick.entry then entry = e end end
		else
			entry = state.entries and state.entries[1] and state.entries[1].kind == 0 and state.entries[1] or nil
		end
		title:SetText(p and p.name or entry and entry.title or J.WORLD_ZONES[state.page].name)
		kind:SetText(entry and entry.kind ~= 0 and (J.LORE_KINDS[entry.kind] or ""):gsub("^Places$", "Place") or p and not (entry and entry.kind == 0) and "Place" or "The zone")
		if not state.entries or (pick and pick.area and not state.zone) then setText("Loading...") return end
		if not entry then
			setText(p and (p.found and "Nothing is written about this place." or "Not found yet. Go there to put it on your map.") or "Nothing is written about this zone.")
			return
		end
		if entry.state == LORE.UNKNOWN then
			if J.StageLocked(entry.era) then setText("|cffff5555This part of the world's story opens at progression stage " .. entry.era .. ".|r")
			else setText("|cff9d9d9dNot found yet.|r\n\n" .. (entry.hint or "Keep exploring") .. " to read about it.") end
			return
		end
		setText("Loading...")
		J.LoadLoreEntry(entry.id, function (full)
			if mine ~= serial then return end
			setText(full and full.text or "The text couldn't be loaded. Try again in a moment.")
			if full then J.LoreMarkRead(entry.id) end
		end)
	end

	local GRAY, WHITE = { 0.55, 0.55, 0.55 }, { 1, 1, 1 }
	local sideOf -- the zone the panel was last drawn for: another one starts at its top
	local function renderSide()
		local zone = state.page
		local info = state.data.world.zones[zone]
		local s = STATE[info.state]
		d.Begin()
		d.Head(J.NameIcon(J.WORLD_ZONES[zone].name) or "Interface\\Icons\\INV_Misc_Map02", J.WORLD_ZONES[zone].name, kindOf(zone), nil, nil, function () state.pick = nil render() end, "Click for the zone's own story.")
		local who = info.who and state.data.view ~= "C" and (info.state == EXPLORED and " by " .. info.who or info.state == STARTED and ", furthest " .. info.who) or ""
		d.Line((s.mark and "|T" .. s.mark .. ":14:14|t " or "") .. s.text .. who, s.name[1], s.name[2], s.name[3])
		if info.together > info.best then d.Note("Your characters have found " .. info.together .. " of " .. info.places .. " places between them. The zone turns green when one character has found them all.") end

		if d.Fold("progress", "Progress") then
			local n = numbersOf(state.data, zone)
			for _, r in ipairs(ROWS) do
				local v = n[r.key]
				if v then
					local o = { name = r.text, figure = (v[1] >= v[2] and "|cff66ff66" or "|cffffffff") .. J.Count(v[1], v[2]) .. "|r", bar = v, color = WHITE }
					if r.tab then
						o.tip = function (tip) tip:AddLine("Click to open " .. r.tab .. " on " .. J.WORLD_ZONES[zone].name .. ".", 0.5, 0.8, 0.5, true) end
						o.click = function ()
							GameTooltip:Hide()
							if r.key == "quests" then J.OpenQuestHeading(zone)
							elseif r.key == "books" then J.OpenShelf(zone)
							else J.OpenBounty(r.key == "rares" and "R" or r.key == "critters" and "C" or "W", zone) end
						end
					elseif r.key == "points" then
						local id = info.achievement
						o.tip = function (tip) tip:AddLine("The places that the game's own achievement asks for" .. (id > 0 and GetAchievementInfo and (": " .. (select(2, GetAchievementInfo(id)) or "")) or "") .. ".", 1, 1, 1, true) end
					end
					d.Row(o)
				end
			end
		end

		-- Its dungeons and raids, then the ways to other lands. A portal that stands in two places is one row; the map has both.
		local places, ways, seen = {}, {}, {}
		for _, t in ipairs(travel or {}) do
			for _, e in ipairs({ t.a, t.both and t.b or nil }) do
				if e.zone == zone and forView(t) then
					local key = wayText(t, e) .. (t.team or "")
					if t.instance then
						table.insert(places, { t = t, e = e })
					elseif not (t.kind == "P" and seen[key]) then
						seen[key] = true
						table.insert(ways, { t = t, e = e })
					end
				end
			end
		end
		local function wayRow(way)
			local t = way.t
			local pin = PINS[t.kind]
			d.Row({
				icon = pin.icon, coords = pin.teams and pin.teams[t.team] or pin.coords, name = t.instance and t.name or wayText(t, way.e), figure = t.instance and "|cff9d9d9d" .. pin.one .. "|r" or nil,
				color = J.StageLocked(t.era) and GRAY or J.FACTION_RGB[t.team] or WHITE,
				tip = function (tip)
					askWays({ way })
					cardTip(tip, wayCard({ way }))
				end,
				click = function () follow(t, way.e) end,
			})
		end
		if #places > 0 and d.Fold("instances", "Instances", #places) then for _, way in ipairs(places) do wayRow(way) end end
		local own = OWN_WAYS[zone] or {}
		if #ways + #own > 0 and d.Fold("transit", "Transit", #ways + #own) then
			for _, o in ipairs(own) do d.Row({ icon = o[1], name = o[2], color = WHITE, tip = function (tip) tip:AddLine(o[2], 1, 1, 1) tip:AddLine(o[3], 1, 0.82, 0, true) end }) end
			for _, way in ipairs(ways) do wayRow(way) end
		end

		-- The places, then the people and the history of the zone's lore.
		if state.zone then
			local found = 0
			for _, p in ipairs(state.zone.places) do if p.found then found = found + 1 end end
			if d.Fold("places", "Places", J.Count(found, #state.zone.places)) then
				for _, p in ipairs(state.zone.places) do
					d.Row({
						icon = ART .. "icons", coords = { iconCoords(DOT) }, tint = STATE[placeState(p)].cell, name = p.name, area = p.area, color = p.found and WHITE or GRAY,
						lit = state.pick ~= nil and state.pick.area == p.area,
						enter = function () if map.lightPlace then map.lightPlace(p.area) end end, leave = unlight,
						click = function () state.pick = { area = p.area } render() end,
					})
				end
				-- The lore's places that are no area of the game, or whose area another entry has: a row each, in no count.
				local shown = {}
				for _, p in ipairs(state.zone.places) do
					local e = entryOf(p.area)
					if e then shown[e] = true end
				end
				for _, e in ipairs(state.entries or {}) do
					if e.kind == 1 and not shown[e] then
						local unknown = e.state == LORE.UNKNOWN
						d.Row({
							icon = ART .. "icons", coords = { iconCoords(DOT) }, tint = STATE[unknown and UNEXPLORED or EXPLORED].cell, name = e.title, figure = J.LoreIsNew(e) and "|cff40ff40New|r" or nil, color = unknown and GRAY or WHITE,
							lit = state.pick ~= nil and state.pick.entry == e.id,
							click = function () state.pick = { entry = e.id } render() end,
						})
					end
				end
			end
		end
		for k = 2, 3 do
			local known, list = 0, {}
			for _, e in ipairs(state.entries or {}) do
				if e.kind == k then
					table.insert(list, e)
					if e.state ~= LORE.UNKNOWN then known = known + 1 end
				end
			end
			if #list > 0 and d.Fold("lore" .. k, J.LORE_KINDS[k], J.Count(known, #list)) then
				for _, e in ipairs(list) do
					d.Row({
						name = e.title, figure = J.LoreIsNew(e) and "|cff40ff40New|r" or nil, color = e.state == LORE.UNKNOWN and GRAY or WHITE,
						lit = state.pick ~= nil and state.pick.entry == e.id,
						click = function () state.pick = { entry = e.id } render() end,
					})
				end
			end
		end
		d.End()
		if sideOf ~= zone then
			sideOf = zone
			d.area:ScrollToTop()
		end
	end

	-----------------------------------------
	-- the sidebar

	local function buildTree()
		local world = state.data.world
		local top = { id = "world", name = "Azeroth", icon = "Interface\\Icons\\INV_Misc_Map02", done = 0, total = 0, tip = "Places explored, by the character who has explored the most of each zone" }
		local tree = { top }
		local function zoneRow(id, z, info)
			local color = STATE[info.state].name
			return { id = id, name = z.name, icon = J.NameIcon(z.name), done = info.best, total = info.places, locked = J.StageLocked(info.era), color = { r = color[1], g = color[2], b = color[3] }, tip = function (tip)
				tip:AddLine(STATE[info.state].text, color[1], color[2], color[3])
				tip:AddLine(kindOf(id), 0.8, 0.8, 0.8)
				if J.StageLocked(info.era) then tip:AddLine(J.StageLine(info.era), 1, 0.33, 0.33) end
			end }
		end
		for _, c in ipairs({ CONTINENT.ek, CONTINENT.kal, CONTINENT.out, CONTINENT.nor }) do
			local row = { id = c.key, name = c.name, icon = J.NameIcon(c.name), done = 0, total = 0, tip = "Places explored", children = {} }
			for id, z in pairs(J.WORLD_ZONES) do
				local info = world.zones[id]
				if z.continent == c.key and info and not APART[id] then
					row.done, row.total = row.done + info.best, row.total + info.places
					if showsState(info.state) or id == state.page then table.insert(row.children, zoneRow(id, z, info)) end
				end
			end
			table.sort(row.children, function (a, b) return a.name < b.name end)
			top.done, top.total = top.done + row.done, top.total + row.total
			table.insert(tree, row)
		end
		for id in pairs(APART) do
			local z, info = J.WORLD_ZONES[id], world.zones[id]
			if z and info then
				top.done, top.total = top.done + info.best, top.total + info.places
				if showsState(info.state) or id == state.page then table.insert(tree, zoneRow(id, z, info)) end
			end
		end
		return tree
	end

	render = function (reveal)
		if not state.data.world then return end
		report(state.data.world)
		rail:Set(buildTree(), state.page, reveal)
		local w, h = stage:GetWidth() or 0, stage:GetHeight() or 0
		if w < 100 or h < 100 then w, h = 974, 550 end -- not laid out yet
		local zone = type(state.page) == "number"
		setShown(near, zone)
		setShown(wide, not zone)
		if zone then
			-- the map in its own shape, as large as leaves the text its room
			local mh = math.floor(h - HEADLINE - GAP - READER)
			local mw = math.floor(mh * MAP_WIDTH / MAP_HEIGHT)
			reader:SetWidth(mw)
			side:SetWidth(w - mw - GAP)
			placePanel(w - mw - GAP, h, 0)
			renderMap(mw, mh)
			renderText()
			renderSide()
		else
			renderWide(w, h)
		end
		setShown(idle, state.page == "world" and not pointing)
		Info.Refresh()
	end

	-----------------------------------------
	-- loading

	-- What of the other tabs has come is drawn at once: the map first, then its numbers.
	local function redraw() if panel:IsVisible() then J.Debounce("tofu-explore-draw", 0.05, function () if panel:IsVisible() then render() end end) end end

	load = function ()
		local wrong = J.ServerStatus()
		if wrong then shell.Say(wrong) return end
		if not state.data.world then shell.Wait() end
		local view = J.ViewFor(KEY)
		local function now() return view == J.ViewFor(KEY) end
		loadWorld(view, function (world, err)
			if not now() then return end
			if not world then
				if not state.data.world then shell.Say("The map couldn't be loaded. Open the tab again to retry.") end
				return
			end
			shell.Show()
			local first = state.data.world == nil
			if state.data.view ~= view then state.data, state.zone, state.entries = { view = view }, nil, nil end
			local data = state.data
			data.world = world
			local target = J.exploreTarget
			J.exploreTarget = nil
			if target and world.zones[target.zone] then
				state.page, state.pick, state.zone, state.entries = target.zone, target.entry and { entry = target.entry } or nil, nil, nil
				-- a spot another page wants to show, and its subzone, when the map has it
				state.spot = target.spot
				map.key = nil -- a map asked for starts whole
				local area = target.spot and target.spot.area
				if area and J.WORLD_ZONES[target.zone] and (J.WORLD_ZONES[target.zone].places[area] or (J.WORLD_ZONES[target.zone].marks or {})[area]) then state.pick = { area = area } end
				db.page = state.page
			end
			if state.page ~= "world" and not CONTINENT[state.page] and not (J.WORLD_ZONES[state.page] and world.zones[state.page]) then state.page = "world" end
			render(first or target ~= nil)

			local page = state.page
			if type(page) == "number" then
				loadZone(page, view, function (zone)
					if zone and now() and state.page == page then state.zone = zone redraw() end
				end)
				J.LoadLoreZone(page, function (entries)
					if not now() or state.page ~= page then return end
					state.entries = entries or {}
					-- an entry about a place opens as that place
					local pick = state.pick
					if pick and pick.entry then
						local z = J.WORLD_ZONES[page]
						for _, e in ipairs(state.entries) do
							local a = e.id == pick.entry and e.kind == 1 and e.areas[1]
							if a and (z.places[a] or z.marks and z.marks[a]) and entryOf(a) == e then state.pick = { area = a } end
						end
					end
					redraw()
				end, view)
			end
			local function got(key) return function (value) if value and now() and state.data == data then data[key] = value redraw() end end end
			J.LoadQuestHeadings(got("quests"), false, view, "Z")
			J.LoadBounty(view, got("bounty"))
			J.LoadLoreZones(got("lore"), view)
			loadTravel(redraw)
			J.LoadInstances(function () J.LoadBossKills(function () end) end)
			J.LoadShelves(function (all) if all then J.LoadBooksRead(view, got("books")) end end)
		end)
	end

	local function shown() return panel:IsVisible() end
	-- What was found just now isn't in an answer from before it.
	local function again()
		for view in pairs(worldsAt) do worldsAt[view] = 0 end
		more.zones, more.quests = {}, {}
		if shown() then J.Debounce("tofu-explore", 1.0, function () if shown() then load() end end) end
	end
	J.On("SYNCED", function (what)
		if what ~= "map" then return end
		again()
		if shown() then loadSync() end
	end)
	J.On("LORE_FOUND", again)
	J.On("BOOK_FOUND", again)
	J.On("START_OVER", function () state.page, state.pick, state.spot, state.zone, state.entries, map.key = "world", nil, nil, nil, nil, nil end)
	J.On("EXPLORE_TARGET", function () if shown() then load() end end)
	J.On("READY", function () if shown() then load() loadSync() end end)
	J.On("MASTER_VIEW", function () if shown() then Info.Leave() sync:Refresh() load() end end)
	J.On("FILTER_CHANGED", function (scope) if scope == KEY and shown() then Info.Leave() render() end end)
	panel:SetScript("OnHide", function () Info.Leave() end)
	-- a place found while the page is open
	local events = CreateFrame("Frame", nil, panel)
	events:RegisterEvent("UI_INFO_MESSAGE")
	events:RegisterEvent("ZONE_CHANGED_NEW_AREA")
	events:SetScript("OnEvent", again)

	-- The player's mark follows while the page is open.
	local follower = CreateFrame("Frame", nil, panel)
	local since, blind, stale = LOOK, 0, true -- stale: the client's map may be on another zone than the player
	follower:SetScript("OnShow", function () since, stale = LOOK, true end)
	follower:RegisterEvent("ZONE_CHANGED_NEW_AREA")
	follower:SetScript("OnEvent", function () stale = true end)
	follower:SetScript("OnUpdate", function (_, elapsed)
		since, blind = since + elapsed, blind + elapsed
		local look = since >= LOOK
		if look then
			since = 0
			local fresh = stale or not state.player and blind >= AGAIN
			local e = placeOfPlayer(fresh)
			if e == false then
				stale = true -- the player turns pages there
			else
				if fresh then blind, stale = 0, false end
				state.player = e
			end
		end
		for _, v in pairs(maps) do
			if v:IsVisible() then
				if look then drawPlayer(v, state.player) end
				v.player.Hover()
			end
		end
		if map:IsVisible() then
			if look then drawPlayer(map, state.player) end
			map.player.Hover()
		end
	end)

	-- The Back button.
	J.RegisterPlace(KEY, {
		get = function () return { page = state.page, pick = state.pick, name = type(state.page) == "number" and J.WORLD_ZONES[state.page] and J.WORLD_ZONES[state.page].name or nil } end,
		set = function (p)
			if state.page == p.page and state.pick == p.pick then return end
			if state.data.world then open(p.page, p.pick) else state.page, state.pick, db.page = p.page, p.pick, p.page end
		end,
	})

	panel.Load = function () load() loadSync() end
	-- for tools/addon_smoke_test.lua
	panel.Explore = { sync = sync, state = state, maps = maps, map = map, strip = strip, rows = d.rows, lines = lines, follow = follow, open = open, pins = pins, marks = marks, spotMark = spotMark, card = function () return card end, idle = idle, info = Info, title = title, text = text }
end

Journal.TofuTab(KEY, {
	enabled = true,
	icon = "Interface\\Icons\\INV_Misc_Map02",
	build = build,
	onShow = function (panel) if panel.Load then panel.Load() end end,
})

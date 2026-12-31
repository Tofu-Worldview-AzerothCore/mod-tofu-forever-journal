-- The quest areas on the Quests page's map (addon/Journal/TofuQuestMap.lua) with a small stand-in for the game: the strips cover each area and nothing else, an area of two objectives is drawn once, small ones are spots, the outline is on the areas' edges, zooming keeps the place under the mouse and never leaves the map, the next step follows the quest's state, and only a quest without areas gets a pin. Run: lua tools/quest_map_test.lua addon/Journal; expected: quest map test OK. With a second argument it writes the strips and lines there, one a line: x, y, width, height, and for a line its color and texture coordinates.
local dir = arg and arg[1] or "addon/Journal"
unpack = unpack or table.unpack
local function region()
	local r = { shown = true }
	return setmetatable(r, { __index = function (_, key)
		if key == "CreateTexture" or key == "CreateFontString" then return function () return region() end end
		if key == "GetFontString" then return function () return region() end end
		if key == "GetStringWidth" then return function () return 60 end end
		if key == "GetFrameLevel" then return function () return 1 end end
		if key == "Show" then return function (self) self.shown = true end end
		if key == "Hide" then return function (self) self.shown = false end end
		if key == "SetSize" then return function (self, w, h) self.w, self.h = w, h end end
		if key == "SetPoint" then return function (self, _, _, _, x, y) self.x, self.y = x, -(y or 0) end end
		if key == "SetTexCoord" then return function (self, ...) self.tc = { ... } end end
		if key == "SetVertexColor" then return function (self, ...) self.color = { ... } end end
		if key == "SetScript" or key == "HookScript" then return function (self, event, fn) self[event] = fn end end
		if type(key) == "string" and key:match("^%u") then return function () end end
	end })
end
function CreateFrame() return region() end
GameTooltip = region()
function PlaySound() end
function GetTime() return 0 end
function GetItemInfo() end
function GetNumQuestLogEntries() return 1 end
function GetQuestLink() return "|Hquest:12:1|h" end
function GetNumQuestLeaderBoards() return 2 end
function GetQuestLogLeaderBoard(n) if n == 1 then return "Defias Trapper slain: 15/15", "monster", 1 end return "Defias Smuggler slain: 3/15", "monster", nil end
Journal = { QUEST = { AVAILABLE = 0, ACTIVE = 1, COMPLETE = 2 }, WORLD_ZONES = { [40] = { name = "Westfall", map = "Westfall" }, [12] = { name = "Elwynn Forest", map = "Elwynn" } }, On = function () end, ItemIcon = function () return "" end }
local J = Journal
function J.Unescape(s) return s == "-" and "" or s end
function J.SetShown(o, on) if on then o:Show() else o:Hide() end end
function J.CreateButton() return region() end
function J.CreateSettingButton() return region() end
function J.SetEnabled() end
function J.SetTooltip() end
function J.SetBox(frame) return frame end
JournalCharDB = {}
local begun, mouse = nil, nil
function J.CreateMapCanvas()
	local m = region()
	m.top = region()
	m.pieces = { used = 1, items = { region() } }
	function m:Begin(b)
		begun, self.map, self.scale = b, b, self.width / b.w
		b.h = self.height / self.scale
	end
	function m:Mouse() return mouse[1], mouse[2] end
	return m
end
function J.CreatePool(make)
	local pool = { items = {}, used = 0 }
	function pool:Get() self.used = self.used + 1 self.items[self.used] = self.items[self.used] or make() self.items[self.used]:Show() return self.items[self.used] end
	function pool:Reset() for _, i in ipairs(self.items) do i:Hide() end self.used = 0 end
	return pool
end
local answer
function J.Fetch(_, _, _, parse, done) done(parse({ rows = answer })) end
local canvas = J.CreateMapCanvas
assert(loadfile(dir .. "/CoreMapViewer.lua"))()
J.CreateMapCanvas = canvas
assert(loadfile(dir .. "/TofuQuestMap.lua"))()

-- The People's Militia (12), as the server sends it: five areas of the Trappers, the same of the Smugglers but one, and Gryan.
answer = {
	{ "E", 0, "C", 234, 0, 40, 108, 563, 475, 1, "Gryan Stoutmantle", "Sentinel Hill", "Westfall" },
	{ "A", "K504", 0, 40, 1, "325_202_312_197_308_200_317_215_321_215" },
	{ "A", "K504", 0, 40, 1, "498_111_492_98_456_99_446_108_440_135_439_146_437_158_464_161_494_116" },
	{ "A", "K95", 0, 40, 1, "498_111_492_98_456_99_446_108_440_135_439_146_437_158_464_161_494_116" },
	{ "A", "K95", 0, 12, 1, "500_500" },
}
local places
J.LoadQuestPlaces(12, function (p) places = p end)
assert(#places.enders == 1 and #places.areas == 4 and places.areas[2].corners[1][1] == 0.498 and #places.areas[4].corners == 1, "the answer is read wrong")
local detail = { kills = { { target = 504, count = 15, name = "Defias Trapper" }, { target = 95, count = 15, name = "Defias Smuggler" } }, items = {} }
local q = { id = 12, state = 1 }
local steps = J.QuestSteps(q, detail, places)
assert(#steps == 3 and steps[1].done and not steps[2].done and steps[2].title:find("3/15", 1, true) and steps[3].what == "E0", "the steps")
assert(J.QuestNextStep(q, steps) == steps[2], "in the log: what is left to do")
q.state = 0 assert(J.QuestNextStep(q, steps) == nil, "not taken: nothing in particular")

local map = J.CreateQuestMap(region())
local spec = { zone = 40, steps = steps, areas = places.areas, pins = {}, onPin = function () end, onZone = function () end }
local W = 600
local bottom = map:Draw(spec, W, 0)
local H = math.floor(W * 668 / 1002)
assert(map.zones.used == 2 and bottom > H, "a button for each zone")
local covered = 0
for i = 1, map.strips.used do local s = map.strips.items[i] covered = covered + s.w * s.h end
local function size(c) local a = 0 for i = 1, #c do local p, n = c[i], c[i % #c + 1] a = a + p[1] * n[2] - n[1] * p[2] end return math.abs(a) / 2 * W * H end
local want = size(places.areas[1].corners) + size(places.areas[2].corners)
assert(math.abs(covered - want) / want < 0.06, "strips cover " .. covered .. " of " .. want)
assert(map.marks.used == 0, "a dot in a zone without a spot")
local edges = #places.areas[1].corners + #places.areas[2].corners
assert(map.lines.used == edges and map.under.used == edges, "a line for each edge")
-- each line's middle is the middle of an edge
for i = 1, map.lines.used do
	local t, near = map.lines.items[i], false
	for _, a in ipairs(places.areas) do
		for n = 1, #a.corners do
			local p, q = a.corners[n], a.corners[n % #a.corners + 1]
			if math.abs((p[1] + q[1]) / 2 * W - t.x - t.w / 2) < 0.6 and math.abs((p[2] + q[2]) / 2 * H - t.y - t.h / 2) < 0.6 then near = true end
		end
	end
	assert(near, "a line off the edges")
end
-- zoom: the place under the mouse stays, the map's edge is never passed, everything stays in the frame
mouse = { 0.32 * 1002, 0.205 * 668 }
local v = map.view
local before = (mouse[1] - v.x) * v.zoom
for _ = 1, 4 do map.map.OnMouseWheel(map.map, 1) end
assert(v.zoom > 2.8 and math.abs((mouse[1] - v.x) * v.zoom - before) < 0.5, "the place under the mouse moved")
assert(begun.x == v.x and math.abs(begun.w - 1002 / v.zoom) < 0.01, "the painted map isn't zoomed")
for _, pool in ipairs({ map.strips, map.lines }) do
	assert(pool.used > 0, "nothing to see zoomed in")
	for i = 1, pool.used do local t = pool.items[i] assert(t.x > -4 and t.y > -4 and t.x + t.w < W + 4 and t.y + t.h < H + 4, "drawn outside the frame") end
end
for _ = 1, 9 do map.map.OnMouseWheel(map.map, 1) end
assert(v.zoom == 4, "zoomed past the end")
map:Draw(spec, W, 0) assert(v.zoom == 4, "a redraw of the same quest loses the zoom")
for _ = 1, 9 do map.map.OnMouseWheel(map.map, -1) end
assert(v.zoom == 1 and v.x == 0 and v.y == 0, "zoomed out: the whole map")
assert(map.lines.used == edges and map.under.used == edges, "outlines of another zoom are left")
local out = arg and arg[2] and io.open(arg[2], "w")
if out then
	for i = 1, map.strips.used do local t = map.strips.items[i] out:write(table.concat({ t.x, t.y, t.w, t.h }, " "), "\n") end
	for _, pool in ipairs({ map.under, map.lines }) do for i = 1, pool.used do local t = pool.items[i] out:write(table.concat({ t.x, t.y, t.w, t.h, t.color[1], t.color[2], t.color[3], table.concat(t.tc, " ") }, " "), "\n") end end
	out:close()
end
spec.zone = 12 map:Draw(spec, W, 0)
assert(map.marks.used == 1 and map.strips.used == 0, "a spot is a mark")
local mark = map.marks.items[1]
assert(mark.ring.shown and mark.w == 32 and mark.x == 300, "a lone spot has a red circle around it")
spec.zone = 40 map:Draw(spec, W, 0)
map.controls.gray.OnClick()
assert(JournalCharDB.questTab.grayMap and map.map.pieces.items[1].color[1] == 0.6, "not gray")
map.controls.gray.OnClick()
assert(not JournalCharDB.questTab.grayMap and map.map.pieces.items[1].color[1] == 1, "gray stays")
assert(map.pins.used == 0, "who takes it back is on the map of the work")
map:Light("K95")
map:Light(nil)
-- a quest with no areas: a pin on who takes it back
local bare = { zone = 40, steps = steps, areas = {}, pins = { steps[3] }, onPin = function () end, onZone = function () end }
map:Draw(bare, W, 0)
assert(map.pins.used == 1 and map.strips.used == 0 and map.zones.used == 0, "no pin for a quest without areas")
map:Draw(spec, W, 0)
-- spawns: a crowd is a region, scattered ones a small mark each, and a few large ones; two on top of each other are one
local function spawns(what, points)
	local areas = {}
	for _, p in ipairs(points) do table.insert(areas, { what = what, zone = 40, corners = { { p[1] / W, p[2] / H } }, spawn = true }) end
	map:Draw({ zone = 40, steps = steps, areas = areas, clicked = { I7 = true }, pins = {}, onPin = function () end, onZone = function () end }, W, 0)
	return map.marks, map.strips.used
end
local crowd, far = {}, {}
for i = 0, 24 do
	table.insert(crowd, { 200 + i % 5 * 15, 100 + math.floor(i / 5) * 15 })
	table.insert(far, { 40 + i % 5 * 110, 30 + math.floor(i / 5) * 80 })
end
local marks, filled = spawns("K504", crowd)
assert(marks.used == 0 and filled > 0, "a crowd of spawns is no region")
local area = 0
for i = 1, filled do local s = map.strips.items[i] area = area + s.w * s.h end
assert(area > 60 * 60 and area < 85 * 85, "the crowd's region is " .. area)
marks, filled = spawns("K504", far)
assert(marks.used == 25 and filled == 0 and not marks.items[1].ring.shown and marks.items[1].w == 9, "scattered spawns")
marks, filled = spawns("K504", { { 100, 100 }, { 104, 102 }, { 300, 200 } })
assert(marks.used == 2 and filled == 0 and marks.items[1].ring.shown, "two spawns in one place are one spot")
local line = {}
for i = 0, 11 do local a = i * math.pi / 6 table.insert(line, { 300 + 48 * math.cos(a), 200 + 48 * math.sin(a) }) end
for i = 1, 20 do table.insert(line, { 348 + i * 20, 200 + (i % 2) * 14 }) end
marks, filled = spawns("K504", line)
assert(marks.used > 20 and filled == 0, "a thin line of spawns is filled in")
assert(J.QuestWorkIsClicked("K-12") and J.QuestWorkIsClicked("O") and J.QuestWorkIsClicked("I7", { I7 = true }) and not J.QuestWorkIsClicked("I8", {}) and not J.QuestWorkIsClicked("K12"), "what is clicked")
-- the legend: only a quest with both kinds of work has it, and a kind clicked off leaves the map
local both = { quest = 5, zone = 40, steps = steps, areas = { { what = "K504", zone = 40, corners = { { 0.2, 0.2 } }, spawn = true }, { what = "K-7", zone = 40, corners = { { 0.6, 0.6 } }, spawn = true } }, pins = {}, onPin = function () end, onZone = function () end }
map:Draw(spec, W, 0)
assert(not map.legend.shown, "a legend for one kind of work")
map:Draw(both, W, 0)
assert(map.legend.shown and map.legend.chips.used == 2 and map.marks.used == 2, "no legend for two kinds")
map.legend.chips.items[1].OnClick(map.legend.chips.items[1])
assert(map.marks.used == 1 and math.abs(map.marks.items[1].x - 360) < 0.01, "what is killed stays")
map:Draw(both, W, 0) assert(map.marks.used == 1, "a redraw brings it back")
both.quest = 6 map:Draw(both, W, 0) assert(map.marks.used == 2, "another quest starts with both")
-- the small map: it stands still, shows what the large one does, and a click or Expand opens it; a right click on the whole large one closes it
both.quest = 7 map:Draw(both, W, 0)
local flips = 0
both.onSize = function () flips = flips + 1 end
both.small, both.full, both.left = true, W, 300
assert(map:Draw(both, W / 3, 0) == math.floor(W / 3 * 668 / 1002) + 8 and not map.legend.shown and map.zones.used == 0, "the small map has more than the map")
assert(map.map.still and map.marks.used == 2 and math.abs(map.marks.items[1].x - 0.2 * W / 3) < 0.01 and map.marks.items[1].w == 22, "the small map's marks")
mouse = { 501, 334 }
map.map.click(501, 334) map.size.OnClick(map.size)
assert(flips == 2, "neither a click nor Expand opens it")
map.map.onUp() assert(flips == 2, "a right click on the small map")
both.small, both.left = nil, nil
map:Draw(both, W, 0)
assert(not map.map.still and map.legend.shown, "the large map stands still")
map.map.click(501, 334) assert(flips == 2, "a click on the large map closes it")
map.map.onUp() assert(flips == 3, "a right click on the whole zone doesn't close it")
print("quest map test OK")

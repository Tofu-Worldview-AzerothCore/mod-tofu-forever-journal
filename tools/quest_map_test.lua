-- The quest areas on the Quests page's map (addon/Journal/TofuQuestMap.lua) with a small stand-in for the game: the strips cover each area and nothing else, an area of two objectives is drawn once, small ones are dots, the next step follows the quest's state, and only a quest without areas gets a pin. Run: lua tools/quest_map_test.lua addon/Journal; expected: quest map test OK. With a second argument it writes the strips there, one a line: x, y, width, height.
local dir = arg and arg[1] or "addon/Journal"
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
function J.CreateButton() return region() end
function J.CreateMapCanvas() local m = region() m.top = region() return m end
function J.CreatePool(make)
	local pool = { items = {}, used = 0 }
	function pool:Get() self.used = self.used + 1 self.items[self.used] = self.items[self.used] or make() self.items[self.used]:Show() return self.items[self.used] end
	function pool:Reset() for _, i in ipairs(self.items) do i:Hide() end self.used = 0 end
	return pool
end
local answer
function J.Fetch(_, _, _, parse, done) done(parse({ rows = answer })) end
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
assert(map.dots.used == 0, "a dot in a zone without a spot")
spec.zone = 12 map:Draw(spec, W, 0)
assert(map.dots.used == 1 and map.strips.used == 0, "a spot is a dot")
spec.zone = 40 map:Draw(spec, W, 0)
assert(map.pins.used == 0, "who takes it back is on the map of the work")
map:Light("K95")
map:Light(nil)
-- a quest with no areas: a pin on who takes it back
local bare = { zone = 40, steps = steps, areas = {}, pins = { steps[3] }, onPin = function () end, onZone = function () end }
map:Draw(bare, W, 0)
assert(map.pins.used == 1 and map.strips.used == 0 and map.zones.used == 0, "no pin for a quest without areas")
map:Draw(spec, W, 0)
local out = arg and arg[2] and io.open(arg[2], "w")
if out then for i = 1, map.strips.used do local s = map.strips.items[i] out:write(s.x, " ", s.y, " ", s.w, " ", s.h, "\n") end out:close() end
print("quest map test OK")

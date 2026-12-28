-- A city leader's Map button (J.OpenCreatureSpot in TofuBounty.lua, J.OpenExploreSpot with an icon in TofuExplore.lua) and its model above its backdrop (TofuPvpBosses.lua), on the smoke test's stand-in for the game. Runs addon_smoke_test.lua with its own steps in place of the others. Run: lua tools/creature_spot_test.lua addon/Journal (Lua 5.3 or later); expected: creature spot test OK.
local dir = arg and arg[1] or "addon/Journal"
arg = { dir }
local file = assert(io.open("tools/addon_smoke_test.lua"))
local source = file:read("*a")
file:close()
local function put(old, new)
	local a, b = source:find(old, 1, true)
	assert(a, "addon_smoke_test.lua no longer has: " .. old)
	source = source:sub(1, a - 1) .. new .. source:sub(b + 1)
end
-- Varian stands in Stormwind, unexplored; Magni's place has no map of ours.
put('\telseif cmd == "BTYM" then', '\telseif cmd == "BTYW" then\n\t\tlist("BTYW", req, args[3] .. ":1:-", { args[3] == "29611" and "0,0,781,179,Stormwind City,Stormwind Keep" or "0,0,-1,-1,Nowhere,-" })\n\telseif cmd == "BTYM" then')
put('\telseif cmd == "EXPZ" then', '\telseif cmd == "EXPZ" and args[3] == "1519" then\n\t\tlist("EXPZ", req, "1519:1", { "P,1519,0,0,1,Stormwind City" })\n\telseif cmd == "EXPZ" then')
local first = assert(source:find('\nstep("raids tab', 1, true), "addon_smoke_test.lua no longer has its raids step")
source = source:sub(1, first) .. [==[
CHECK({ step = step, tick = tick, find = find, findAll = findAll, sent = sent, errors = function () return errors end })
]==]
date = os.date

function CHECK(t)
	local J = Journal
	local ex, coverOf
	local function maps() return t.findAll(function (f) return f.__kind == "Button" and f.__text == "Map" and f:IsVisible() end) end
	local function press(i) local b = maps()[i] b.__scripts.OnClick(b) end

	t.step("the leaders' models lie above their backdrops", function ()
		J.SetMasterView("E")
		J.OpenSection("pvpbosses", true)
		t.tick(1)
		local models = t.findAll(function (f) return f.__kind == "DressUpModel" and f.__parent == J.Pvp.bossesPanel and f:IsVisible() end)
		assert(#models > 0, "no models")
		for _, m in ipairs(models) do
			assert(m.backdrop:GetFrameLevel() < m:GetFrameLevel(), "a backdrop over its model")
			assert(m.over:GetFrameLevel() > m:GetFrameLevel(), "the buttons under the model")
		end
	end)
	t.step("Map opens Exploration on the leader's city, a skull in the ring", function ()
		press(1)
		t.tick(1)
		assert(Journal.IsTabShown("explore"), "Exploration isn't open")
		ex = t.find(function (f) return type(f.Explore) == "table" and f.Explore.spotMark end).Explore
		assert(ex.state.page == 1519, "another map: " .. tostring(ex.state.page))
		local m = ex.spotMark
		assert(m:IsVisible() and m.icon:IsShown() and m.icon:GetTexture():find("Skull"), "no skull")
		assert(m.name:GetText() == "King Varian Wrynn", "no name")
		local s = ex.state.spot
		assert(math.abs(s.x - 0.781) < 1e-6 and math.abs(s.y - 0.179) < 1e-6 and s.place == "Stormwind Keep", "another place")
		m.__scripts.OnEnter(m)
		m.__scripts.OnLeave(m)
		for _, sent in ipairs(t.sent) do assert(not sent:find("^BTYM"), "the game's map was flagged too") end
	end)
	t.step("unexplored ground is lighter only while the skull is there", function ()
		local covers, cell = {}, ex.map.Cell
		ex.map.Cell = function (self, path, color, alpha, ...) table.insert(covers, alpha) return cell(self, path, color, alpha, ...) end
		J.SetMasterView("H") t.tick(1)
		assert(#covers > 0 and covers[#covers] == 0.3, "not lighter: " .. tostring(covers[#covers]))
		J.OpenExploreSpot(1519, { x = 0.5, y = 0.5, name = "A quest giver" }) t.tick(1)
		assert(covers[#covers] == 0.85 and not ex.spotMark.icon:IsShown(), "a quest's spot changed")
		ex.open(12) t.tick(1)
		assert(not ex.spotMark:IsShown(), "the ring stayed on another map")
	end)
	t.step("Back returns to Cities; a place without a map is flagged; leaving first opens nothing", function ()
		J.SetMasterView("E")
		J.OpenSection("pvpbosses", true) t.tick(1)
		press(1) t.tick(1)
		Journal.Back() t.tick(1)
		assert(Journal.IsTabShown("pvpbosses"), "Back went elsewhere")
		local flagged
		press(2) t.tick(1)
		for _, sent in ipairs(t.sent) do flagged = flagged or sent:find("^BTYM:%d+:2784:0:0$") end
		assert(flagged and Journal.IsTabShown("pvpbosses"), "not flagged")
		press(1)
		J.OpenSection("pvpcombat", true) t.tick(1)
		assert(Journal.IsTabShown("pvpcombat"), "pulled away from another page")
	end)
	assert(t.errors() == 0, t.errors() .. " error(s)")
	print("creature spot test OK")
end
assert(load(source, "@addon_smoke_test.lua"))()

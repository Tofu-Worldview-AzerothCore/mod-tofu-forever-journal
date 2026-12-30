-- The hover of Honor Gained in World's four cells names each source (TofuPvpCombat.lua, the P rows honor-<source> of JournalTofuPvpFigures.cpp), also with a server that doesn't send them, and Bounties ends with its to-do card (TofuPvpBounty.lua), on the smoke test's stand-in for the game. Runs addon_smoke_test.lua with its own steps in place of the others. Run: lua tools/honor_sources_test.lua addon/Journal (Lua 5.3 or later); expected: honor sources test OK.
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
-- character, Horde, Alliance
put('\telseif cmd == "PVPG" then', [==[
	elseif cmd == "PVPG" and SPLIT then
		local rows = { "J,2,700,7000,900", "P,all,650,3340,120", "P,players,610,2940,70", "P,today,14,21,2", "P,yesterday,31,44,0", "P,honor-today,410,555,60", "P,honor-yesterday,980,1300,0", "H,8400,750000",
			"P,honor-kills,300,3000,400", "P,honor-quests,50,500,60", "P,honor-duels,6,60,8", "P,honor-other,44,40,32", "P,honor-battles,300,3400,400",
			"P,honor-kills-today,210,300,60", "P,honor-quests-today,0,0,0", "P,honor-duels-today,0,0,0", "P,honor-other-today,0,5,0", "P,honor-battles-today,200,250,0",
			"P,honor-kills-yesterday,80,100,0", "P,honor-quests-yesterday,0,0,0", "P,honor-duels-yesterday,0,0,0", "P,honor-other-yesterday,0,0,0", "P,honor-battles-yesterday,900,1200,0" }
		list("PVPG", req, tostring(#rows), rows)
	elseif cmd == "PVPG" then]==])
local first = assert(source:find('\nstep("raids tab', 1, true), "addon_smoke_test.lua no longer has its raids step")
source = source:sub(1, first) .. [==[
CHECK({ step = step, tick = tick, find = find, errors = function () return errors end })
]==]
date = os.date

function CHECK(t)
	local J = Journal
	local function shown(pattern) return t.find(function (f) return f.__kind == "FontString" and f:IsVisible() and tostring(f.__text):find(pattern) end) end
	local function open(key)
		J.OpenSection("dungeons", true)
		t.tick(1)
		J.OpenSection(key, true)
		t.tick(2)
		assert(not shown("couldn't be"), key .. " wasn't drawn")
	end

	-- The hovers of the cells' honor lines, as "label=number" by the honor shown.
	local function hover(honor)
		local line = t.find(function (f) return f.__kind == "Button" and f:IsVisible() and f.text and tostring(f.text.__text):find(honor) end)
		assert(line, "no line with " .. honor)
		local out, add, double = {}, GameTooltip.AddLine, GameTooltip.AddDoubleLine
		GameTooltip.AddLine = function (_, text) table.insert(out, tostring(text)) end
		GameTooltip.AddDoubleLine = function (_, a, b) table.insert(out, a .. "=" .. b) end
		line.__scripts.OnEnter(line)
		GameTooltip.AddLine, GameTooltip.AddDoubleLine = add, double
		return table.concat(out, "|")
	end

	t.step("a server without the sources", function ()
		J.SetMasterView("E")
		open("pvpcombat")
		assert(shown("^Yesterday$") and not shown("From Kills") and not shown("Other Sources"), "a line for the sources")
	end)

	t.step("honor by source, in the hover alone", function ()
		SPLIT = true
		J.Pvp.Stale("figures")
		open("pvpcombat")
		assert(not shown("From Kills") and not shown("Other Sources"), "a line for the sources")
		for honor, want in pairs({ ["7,900"] = "Kills=3,400|Battlegrounds and Wintergrasp=3,800|Quests=560|Duels=68|Other=72", ["%f[%d,]700"] = "Kills=300|Battlegrounds and Wintergrasp=300|Quests=50|Duels=6|Other=44", ["1,300"] = "Kills=100|Battlegrounds and Wintergrasp=1,200|Quests=0|Duels=0|Other=0" }) do
			local got = hover(honor)
			assert(got:find(want, 1, true), honor .. ": " .. got)
		end
	end)

	t.step("Bounties to Come", function ()
		open("pvpbounty")
		assert(shown("^Bounties to Come$") and shown("^Work in Progress$") and shown("^%- Extended seeking") and shown("^%- Radiant patrols"), "the to-do card or its notice")
		local okay = t.find(function (f) return f.__kind == "Button" and f.__text == (OKAY or "Okay") and f:IsVisible() end)
		okay.__scripts.OnClick(okay)
		t.tick(1)
		assert(not shown("^Work in Progress$") and shown("^Bounties to Come$"), "Okay didn't uncover the card")
		open("pvpbounty")
		assert(shown("^Work in Progress$"), "the notice isn't back")
	end)
	print(t.errors() == 0 and "honor sources test OK" or t.errors() .. " error(s)")
end

assert(load(source, "@tools/addon_smoke_test.lua"))()

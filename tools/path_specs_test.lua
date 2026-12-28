-- Path of the <class> on the page (TofuAchievements.lua, addSpec) on the smoke test's stand-in for the game: the specialization each part was recorded in, whose it is, and one character per view.
-- Usage (any Lua 5.3+): lua tools/path_specs_test.lua
local dir = arg and arg[1] or "addon/Journal"
arg = { dir }
local function read(path) local f = assert(io.open(path)) local s = f:read("*a") f:close() return s end
local source = read("tools/addon_smoke_test.lua")
local function swap(find, with)
	local a, b = source:find(find, 1, true)
	assert(a, "addon_smoke_test.lua no longer has: " .. find)
	source = source:sub(1, a - 1) .. with .. source:sub(b + 1)
end
swap('	elseif cmd == "ACCTW" then', [==[
	elseif CRIT[cmd] then
		local meta, rows = CRIT[cmd](tonumber(args[3]))
		list(cmd, req, meta or tostring(#rows), rows)
	elseif cmd == "ACCTW" then]==])
-- The login and the opening of the window stay; this file's steps replace the rest.
local first = assert(source:find('\nstep("raids tab', 1, true), "addon_smoke_test.lua no longer has its raids step")
source = source:sub(1, first) .. [==[
CHECK({ step = step, tick = tick, find = find, errors = function () return errors end })
]==]

-- guid 1 is the player (Alliance), 2 Zhaal (Horde), who is further along.
local SPECS = {
	[9320] = { "60250,15,1,1,1,1", "60251,12,0,0,1,1", "60252,0,0,0,0,0", "S,60250,3,1,Arms,-", "S,60251,3,1,-,Arms", "S,60250,12,2,Fury,-", "S,60251,12,2,Protection,Fury+Arms" },
	[60594] = { "60277,15,1,1,1,1", "60278,15,1,1,1,1", "60279,15,1,1,1,1", "60280,15,1,1,1,1", "S,60277,15,1,Balance,-", "S,60278,15,1,Feral (Cat),-", "S,60279,15,1,Restoration,-", "S,60280,15,1,Feral (Bear),-" },
}
local TEXT = { [60250] = "Reach level 80", [60251] = "Defeat the Lich King", [60252] = "Win a rated arena match", [60277] = "Reach level 80", [60278] = "Defeat the Lich King", [60279] = "Win a rated arena match", [60280] = "Defeat the Lich King again" }
local PARTS = { [9320] = { 60250, 60251, 60252 }, [60594] = { 60277, 60278, 60279, 60280 } }
CRIT = {
	ACH = function () return nil, { "9320,16,-,0", "60594,0,-,0" } end,
	ACHA = function () return nil, { "60594,1,1766116000,0,0,1" } end,
	ACHT = function () return nil, {} end,
	ACHG = function () return nil, {} end,
	ACHN = function () return nil, {} end,
	ACHI = function () return nil, {} end,
	ACHR = function () return nil, { "P,9320" } end,
	ACHP = function () return nil, { "9320,N,3,3,1,1,1,2,2,2,2,1,2,2", "60594,N,4,4,4,4,1,0,0,4,1,4,0,4" } end,
	ACHC = function (id) return id .. ":" .. #SPECS[id], SPECS[id] end,
	ACHW = function (id) local rows = {} for _, c in ipairs(PARTS[id]) do table.insert(rows, c .. ",0,U,160" .. c .. ",1,0," .. TEXT[c] .. ",-,-," .. c .. ",1") end return id .. ":" .. #rows .. ":0:0", rows end,
}

date = date or os.date
function CHECK(t)
	local J = Journal
	local NAMES = { [9320] = "Path of the Warrior", [60594] = "Path of the Druid" }
	GetAchievementInfo = function (id) if NAMES[id] then return id, NAMES[id], 10, false, nil, nil, nil, "About " .. id .. ".", 0, "Interface\\Icons\\A", "" end end
	GetAchievementCategory = function () return 92 end
	GetCategoryList = function () return { 92 } end
	GetStatisticsCategoryList = function () return {} end
	GetCategoryInfo = function () return "General", -1, 0 end
	GetCategoryNumAchievements = function () return 0 end
	GetAchievementNumCriteria = function (id) return PARTS[id] and #PARTS[id] or 0 end
	GetAchievementCriteriaInfo = function (id, i) local c = PARTS[id][i] return TEXT[c], 0, false, 0, 1, "", 0, 0, "", c end
	local function rowOf(text) return t.find(function (f) return f.__kind == "Button" and rawget(f, "block") and f.block.kind == "row" and f:IsVisible() and f.block.order == text end) end
	local function open(id, view)
		J.SetMasterView(view)
		Journal.OpenAchievement(id)
		t.tick(2)
		local arrow = t.find(function (f) return f.__kind == "Button" and rawget(f, "block") and f.block.toggle and f:IsVisible() end)
		if arrow and not arrow.block.toggle.open then arrow.block.toggle.click() t.tick(2) end
	end
	local function check(text, done, sub, tip)
		local r = assert(rowOf(text), "no row: " .. text)
		assert(r.block.done == done and r.block.sub == sub and r.block.tip == tip, text .. ": " .. tostring(r.block.done) .. ", " .. tostring(r.block.sub) .. ", " .. tostring(r.block.tip))
	end

	J.Account.Refresh() J.Fire("CACHE_RESET") J.SetMasterView("E") t.tick(2)
	t.step("the account: the furthest character's, with its name", function ()
		open(9320, "E")
		check("Reach level 80", true, "Recorded as Fury (Zhaal)")
		check("Defeat the Lich King", true, "Recorded as Protection (Zhaal)", "Also done as Fury, Arms.")
		check("Win a rated arena match", false, nil)
	end)
	t.step("this character: no name, and a part that doesn't count yet", function ()
		open(9320, "C")
		check("Reach level 80", true, "Recorded as Arms")
		check("Defeat the Lich King", false, "Done as Arms, which counts for another part")
		open(9320, "A")
		check("Reach level 80", true, "Recorded as Arms")
	end)
	t.step("still there once it is earned", function ()
		open(60594, "E")
		check("Reach level 80", true, "Recorded as Balance")
		check("Defeat the Lich King", true, "Recorded as Feral (Cat)")
		check("Defeat the Lich King again", true, "Recorded as Feral (Bear)")
		check("Win a rated arena match", true, "Recorded as Restoration")
	end)
	print(t.errors() == 0 and "path specs test OK" or t.errors() .. " error(s)")
	os.exit(t.errors() == 0 and 0 or 1)
end
assert(load(source, "@tools/addon_smoke_test.lua"))()

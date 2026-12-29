-- The Try Gear page (TofuTryGear.lua) on the smoke test's stand-in for the game: what is worn is in color and what is tried in gray, the character wears what is tried, the list of a slot has the best first and says where each item is and whether it is bound, the hands give way to each other, the search goes on until the server is done, the goal, locks, and caps are sent, a refusal is undone, and nothing on the page can equip anything. Runs addon_smoke_test.lua with its own server answers and its own steps in place of the others. Run: lua tools/try_gear_test.lua addon/Journal (Lua 5.3 or later); expected: try gear test OK.
local dir = arg and arg[1] or "addon/Journal"
arg = { dir }
local function read(path) local f = assert(io.open(path)) local s = f:read("*a") f:close() return s end
PAGE = read("addon/Journal/TofuTryGear.lua")
-- The server drops a message with more fields than this without an answer.
MAX_FIELDS = assert(tonumber(read("src/Journal.cpp"):match("MAX_FIELDS = (%d+)")), "Journal.cpp no longer has MAX_FIELDS")
local source = read("tools/addon_smoke_test.lua")
local function swap(find, with)
	local a, b = source:find(find, 1, true)
	assert(a, "addon_smoke_test.lua no longer has: " .. find)
	source = source:sub(1, a - 1) .. with .. source:sub(b + 1)
end
swap('	elseif cmd == "SVCS" then', [==[
	elseif cmd:find("^CST") and CST[cmd] then
		local meta, rows = CST[cmd](args)
		if rows then list(cmd, req, #rows .. (meta ~= "" and ":" .. meta or ""), rows) else reply("ERR:" .. req .. ":" .. meta) end
	elseif cmd == "SVCS" then]==])
local first = assert(source:find('\nstep("raids tab', 1, true), "addon_smoke_test.lua no longer has its raids step")
source = source:sub(1, first) .. [==[
CHECK({ step = step, tick = tick, find = find, errors = function () return errors end, tips = function () return tipLines end })
]==]

local function bit(...) local n = 0 for _, i in ipairs({ ... }) do n = n + 2 ^ i end return ("%d"):format(n) end
-- a: a two-handed sword worn; b: a sword in the bags; c: a shield in the bank; d: a ring worn; e: a ring that binds when equipped; f: a bow
local function run(text) local f = assert(load(text, "smoke")) f() end
ITEMS = {
	"=a,101," .. bit(15) .. ",E,15,1,3789,0,0,0,0,0,1", "=d,104," .. bit(10, 11) .. ",E,10,1,0,0,0,0,0,0,0", "=1e5,102," .. bit(15, 16) .. ",B,2,1,0,0,0,0,0,0,0",
	"=c,103," .. bit(16) .. ",K,0,0,0,0,0,0,0,0,0", "=inf,105," .. bit(10, 11) .. ",B,0,2,0,0,0,0,0,0,0", "=f,106," .. bit(17) .. ",K,3,2,0,0,0,0,-12,4294967295,0",
}
ASKED = {}
CST = {
	CSTI = function () return "", ITEMS end,
	CSTG = function (args)
		table.insert(ASKED, args)
		if REFUSE then local why = REFUSE REFUSE = nil return why end
		return "", { "g_A,900,950", "g_B,20000,21000", "g_M,500,450", "g_P,25000,26000", "g_R,0,0", "g_S,18000,18000", "g_U,1800,1900", "g_avoid,20,22.5", "g_mh,500,450", "g_oh,0,0", "s_str,1200,1150", "s_mhSpeed,3.6,2.6", "c_capMelee,-5,12", args[3]:find("R", 1, true) and "ammo,0" or nil }
	end,
	CSTM = function (args)
		table.insert(ASKED, args)
		SEARCHES = (SEARCHES or 0) + 1
		return "", { "more," .. (SEARCHES < 3 and 1 or 0), "at," .. SEARCHES * 5, "idle,2", "value,512.5", "set,=P1e5.Qc.Linf" }
	end,
	CSTO = function (args)
		table.insert(ASKED, args)
		if args[4] == "16" then return "", { "now,500", "=1e5,620.4,1", "=c,480,0" } end
		if args[4] == "17" then return "", { "now,500", "=f,-,0" } end
		if args[4] == "10" then return "", { "now,500", "=d,500,0", "=inf,512,0" } end
		return "", { "now,500", "=a,500,0", "=1e5,450,0" }
	end,
	CSTL = function () return "", { "49909,S,D", "49930,W,D", "48505,S,U" } end,
}

date = date or os.date
function CHECK(t)
	GetSpellInfo = function (id) if id ~= 0 then return "Spell " .. tostring(id), "Rank 1", "Interface\\Icons\\S" end end
	local names = { [101] = "Big Sword", [102] = "Small Sword", [103] = "Shield", [104] = "Band", [105] = "Loose Band", [106] = "Bow" }
	GetItemInfo = function (item) local id = tonumber(item) or tonumber(tostring(item):match("item:(%d+)")) if names[id] then return names[id], "item:" .. id, 4, 200 + id end end
	GetInventoryItemLink = function () end
	UnitAura = function () end
	local J = Journal
	local function texts()
		local out = {}
		t.find(function (f) if f.__kind == "FontString" and f:IsVisible() and (f.__text or "") ~= "" then table.insert(out, (f.__text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))) end end)
		return "\n" .. table.concat(out, "\n") .. "\n"
	end
	local function shows(what) local all = texts() assert(all:find("\n" .. what .. "\n", 1, true), "not on the page: " .. what .. "\n" .. all) end
	local function has(what) local all = texts() assert(all:find(what, 1, true), "not on the page: " .. what .. "\n" .. all) end
	local function hides(what) assert(not texts():find("\n" .. what .. "\n", 1, true), "still on the page: " .. what) end
	local function press(label) local b = assert(t.find(function (f) return f.__kind == "Button" and f:IsVisible() and f:GetText() == label end), "no button " .. label) b.__scripts.OnClick(b, "LeftButton") t.tick(1) end
	local function slot(id) for _, b in ipairs(J.TryGear.slots) do if b.slot.id == id then return b end end end
	local function click(id, button) local b = slot(id) b.__scripts.OnClick(b, button or "LeftButton") t.tick(1) end
	local function open(id) if J.TryGear.state.open ~= id then click(id) end end
	local function pick(name) local b = assert(t.find(function (f) return f.__kind == "Button" and f:IsVisible() and f.pickRow and f.name:GetText():find(name, 1, true) end), "not in the list: " .. name) b.__scripts.OnClick(b) t.tick(1) end
	local function set() return J.TryGear.writeSet(J.TryGear.state.tried) end
	local function last(cmd) for i = #ASKED, 1, -1 do if ASKED[i][1] == cmd then return ASKED[i] end end end
	local menu
	EasyMenu = function (items) menu = items end
	local function aim(name)
		J.TryGear.pickGoal.__scripts.OnClick(J.TryGear.pickGoal)
		for _, m in ipairs(menu) do if m.text == name then m.func() t.tick(1) return end end
		error("not in the Goal menu: " .. name)
	end

	t.step("nothing on the page can equip an item", function ()
		for _, call in ipairs({ "EquipItemByName", "PickupInventoryItem", "PickupContainerItem", "UseContainerItem", "UseInventoryItem", "AutoEquipCursorItem", "EquipCursorItem", "EquipPendingItem", "UseEquipmentSet" }) do assert(not PAGE:find(call, 1, true), call) end
	end)
	t.step("it opens on what is worn, right after Character Stats", function ()
		local subs
		for _, top in ipairs(J.TOP_TABS) do if top.key == "character" then subs = top.subs end end
		assert(subs[1] == "stats" and subs[2] == "trygear", "the Character tab's pages")
		assert(J.OpenTab("trygear")) t.tick(1)
		for _, b in ipairs(J.TryGear.slots) do b.icon.SetDesaturated = function (self, v) self.__desaturated = v end end
		J.Fire("ITEM_INFO") t.tick(1)
		assert(set() == "=" and slot(15).icon.__desaturated == false, "not worn in color")
		assert(J.TryGear.pickGoal:GetText() == "Melee Damage") shows("Melee Damage") shows("Big Sword") has("450") has("-50 (10%)") shows("Lost") shows("12 short") has("What you wear now.")
		assert(J.TryGear.model.worn:find(":101", 1, true), "the character doesn't wear the sword: " .. tostring(J.TryGear.model.worn))
	end)
	t.step("a slot's list: the best first, where it is, whether it is bound", function ()
		open(16)
		shows("Off Hand") shows("What fits this slot") has("In your bank   iLvl 303") has("In your bags   iLvl 302   loses a cap") shows("+120") shows("-20")
		assert(last("CSTO")[3] == "M" and last("CSTO")[4] == "16" and #last("CSTO") == 11, table.concat(last("CSTO"), ":"))
		pick("Shield")
		assert(set() == "=P0.Qc", "a two-handed weapon stays with a shield: " .. set())
		assert(slot(16).icon.__desaturated == true, "tried is not gray")
		shows("In your bank") shows("Left empty") shows("On")
		assert(J.TryGear.model.worn:find(":103", 1, true) and not J.TryGear.model.worn:find(":101", 1, true), "the character doesn't change")
		open(15) pick("Small Sword")
		assert(set() == "=P1e5.Qc" and last("CSTG")[3] == "=P1e5.Qc", set())
		pick("Big Sword")
		assert(set() == "=Q0" or set() == "=", "the two-handed weapon leaves the shield: " .. set())
		open(10) pick("Loose Band") has("BoE")
		open(11) pick("Loose Band")
		assert(set() == "=Linf", "a ring in both slots: " .. set())
		open(17) shows("Can't join") pick("Bow")
		press("Done")
		has("No ammunition in your bags fits this weapon") hides("Damage per Second") has("2 items change") has("2 not bound yet") shows("Take from Your Bags") shows("Take from Your Bank")
		assert(J.TryGear.state.items.f.link:find("^item:106:0:0:0:0:0:%-12:4294967295:"), J.TryGear.state.items.f.link)
		assert(not J.TryGear.model.worn:find(":106", 1, true), "the bow takes the sword's place on the character")
		aim("Ranged Damage")
		assert(J.TryGear.model.worn:find(":106", 1, true), "the bow doesn't show for a ranged goal")
		aim("Melee Damage")
		click(17, "RightButton")
		assert(set() == "=Linf", "a right-click doesn't take it off")
	end)
	t.step("what can't be worn together is taken back", function ()
		REFUSE = "together"
		open(17) pick("Bow") press("Done")
		assert(set() == "=Linf", set())
	end)
	t.step("the search", function ()
		press("Back to Worn")
		assert(set() == "=")
		J.TryGear.state.locked[10] = true
		press("Find Best") t.tick(2)
		assert(SEARCHES == 3, "asked " .. tostring(SEARCHES) .. " times")
		local a = last("CSTM")
		assert(a[3] == "M" and a[4] == "1" and a[5] == "1024" and a[6] == "10" and a[8] == "=P1e5.Qc.Linf" and a[9] == "R" and #a == 14, table.concat(a, ":"))
		assert(set() == "=Linf.P1e5.Qc", set())
		has("Best found.") has("3 items change") has(", locked")
		assert(#table.concat(a, ":") < 240)
	end)
	t.step("an ability as the goal", function ()
		aim("An Ability")
		shows("Spell 49909") hides("Spell 48505")
		pick("Spell 49909") t.tick(2)
		has("Spell 49909") has("+50")
		press("Find Best") t.tick(2)
		assert(last("CSTM")[3] == "A" and last("CSTM")[13] == "49909", table.concat(last("CSTM"), ":"))
		aim("Another Ability...") shows("Spell 49930")
	end)
	t.step("in combat, and an answer that never comes", function ()
		REFUSE = "combat"
		press("Back to Worn")
		has("Not in combat or in an arena.") press("Try Again") hides("Try Again")
		REFUSE = "timeout"
		aim("Physical Survival")
		has("The server took too long to answer.")
		press("Try Again") has("26,000")
	end)
	t.step("the server takes every message", function ()
		local seen = {}
		for _, a in ipairs(ASKED) do
			seen[a[1]] = true
			assert(#a <= MAX_FIELDS, a[1] .. " has " .. #a .. " fields, and the server takes " .. MAX_FIELDS)
		end
		assert(seen.CSTG and seen.CSTM and seen.CSTO, "not every message was seen")
	end)
	t.step("Character Stats leads here", function ()
		J.OpenTab("stats") t.tick(1)
	end)
	print(t.errors() == 0 and "try gear test OK" or t.errors() .. " error(s)")
end
run(source)

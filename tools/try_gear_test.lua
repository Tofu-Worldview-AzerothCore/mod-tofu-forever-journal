-- The Equipment page (TofuTryGear.lua) on the smoke test's stand-in for the game: the slots pick up, equip, and use as the game's own, the best set is looked for without a button, Show Suggestions puts it on the character with pink edges and equips nothing, Equip Suggested asks once about binding and then equips in order, the bank is left alone while it is closed, a slot's list has the best first, the hands give way to each other, equipment sets save, equip, and delete, a button swaps the melee and the ranged weapons in the picture, the target sits beside the goal, raid buffs count for the set and for the cards, and better ammunition is loaded last. Runs addon_smoke_test.lua with its own server answers and its own steps in place of the others. Run: lua tools/try_gear_test.lua addon/Journal (Lua 5.3 or later); expected: try gear test OK.
local dir = arg and arg[1] or "addon/Journal"
arg = { dir }
local function read(path) local f = assert(io.open(path)) local s = f:read("*a") f:close() return s end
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
CHECK({ fire = fire, step = step, tick = tick, find = find, errors = function () return errors end, tips = function () return tipLines end })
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
		if args[3] == "D" and NOSPELL then return "unknown" end
		local by = args[3] == "D" and { "by_1,49909,1", "by_2,11,1" } or args[3] == "H" and { "by_1,48782,4", "by_2,48825,2", "s_mana5c,120,75" } or args[3] == "T" and { "short,35" } or {}
		local rows = { "g_G,100,120", "g_N,0,0", "g_T,20000,21000", "g_D,900,950", "g_H,3000,3300", "g_B,20000,21000", "g_M,500,450", "g_P,25000,26000", "g_R,0,0", "g_S,18000,18000", "g_avoid,20,22.5", "g_mh,500,450", "g_oh,0,0", "s_str,1200,1150", "s_mhSpeed,3.6,2.6", "s_resilCritCut,8.14,0", "c_capMelee,-5,12", args[4]:find("R", 1, true) and "ammo,0" or nil }
		for _, row in ipairs(by) do table.insert(rows, row) end
		return "", rows
	end,
	CSTM = function (args)
		table.insert(ASKED, args)
		if REFUSE_SEARCH then local why = REFUSE_SEARCH REFUSE_SEARCH = nil return why end
		SEARCHES = (SEARCHES or 0) + 1
		return "", { "more," .. (SEARCHES % 3 ~= 0 and 1 or 0), "at," .. SEARCHES * 5, "idle,2", "value,512.5", "set,=P1e5.Qc.Linf" }
	end,
	CSTO = function (args)
		table.insert(ASKED, args)
		if args[4] == "16" then return "", { "now,500", "=1e5,620.4,1", "=c,480,0" } end
		if args[4] == "17" then return "", { "now,500", "=f,-,0" } end
		if args[4] == "10" then return "", { "now,500", "=d,500,0", "=inf,512,0" } end
		return "", { "now,500", "=a,500,0", "=1e5,450,0" }
	end,
	CSTS = function () return "", { "str,1200", "hp,30000", "mhit,8,164,5,3", "armor,16200" } end,
	CSTD = function (args)
		table.insert(ASKED, args)
		if args[3] == "T" then return "none" end
		return "", { "target,83,10643,0,0", "mh,0,6.5,0,0,24,20,49.5,1250,2.5,500,300,43", "mhHit,600,900,420,720,1200,1800,1500,2", "capMelee,8,8,0,0,0", "gr_capMelee,164,0,0,0", "maxArmor,49905", "maxResist,1519.5", "maxCrit,61.8,104.8", "maxAvoid,88,47,16", "maxHaste,10,50,1200,8.97,860", "spell,9,10,5,95,1.5", "avoid,5,10,5,0", "ehp_phys,60000,49.98", "ehp_holy,30000,0", "ehp_fire,31000,3", "ehp_nature,30000,0", "ehp_frost,40000,25", "ehp_shadow,30000,0", "ehp_arcane,30000,0" }
	end,
	CSTL = function () return "", { "goals," .. (HEALS and "MRDHPSBTGN" or "MRDPSBTG"), "49909,S,D", "49930,W,D", "48505,S,U", HEALS and "48782,S,H" or nil } end,
}

date = date or os.date
GetNumSkillLines = function () return 0 end
function CHECK(t)
	GetSpellInfo = function (id) if id ~= 0 then return "Spell " .. tostring(id), "Rank 1", "Interface\\Icons\\S" end end
	local names = { [101] = "Big Sword", [102] = "Small Sword", [103] = "Shield", [104] = "Band", [105] = "Loose Band", [106] = "Bow" }
	GetItemInfo = function (item) local id = tonumber(item) or tonumber(tostring(item):match("item:(%d+)")) if names[id] then return names[id], "item:" .. id, 4, 200 + id end end
	-- The game's side: what is worn, what is in the bags, and what the cursor holds.
	WORN = { [16] = "item:101:3789:0:0:0:0:0:0:80", [11] = "item:104:0:0:0:0:0:0:0:80" }
	BAGS = { [2] = { [4] = "item:102:0:0:0:0:0:0:0:80" }, [0] = { [7] = "item:105:0:0:0:0:0:0:0:80" }, [-1] = { [3] = "item:103:0:0:0:0:0:0:0:80" } }
	NUM_BAG_SLOTS, NUM_BANKBAGSLOTS, BANK_CONTAINER, EQUIPMENT_SET_IGNORED_SLOT = 4, 7, -1, 1
	local held, said, bound
	CALLS = {}
	local function call(...) table.insert(CALLS, table.concat({ ... }, ":")) end
	GetInventoryItemLink = function (_, inv) return WORN[inv] end
	GetInventoryItemTexture = function (_, inv) return WORN[inv] and "Icon" .. inv end
	GetInventoryItemCount = function () return 1 end
	GetInventoryItemBroken = function () end
	GetInventoryItemCooldown = function () return 0, 0, 1 end
	IsInventoryItemLocked = function () end
	UnitHasRelicSlot = function () return false end
	CooldownFrame_SetTimer = function () end
	CursorCanGoInSlot = function (inv) return inv == 16 end
	ResetCursor = function () end
	GetContainerNumSlots = function (bag) return BAGS[bag] and 16 or 0 end
	GetContainerItemLink = function (bag, place) return BAGS[bag] and BAGS[bag][place] end
	GetContainerItemInfo = function () return "I", 1, nil end
	ClearCursor = function () held = nil end
	CursorHasItem = function () return held ~= nil end
	PickupContainerItem = function (bag, place) call("bag", bag, place) held = { bag = bag, place = place, link = BAGS[bag][place] } end
	PickupInventoryItem = function (inv)
		call("inv", inv)
		if not held then held = WORN[inv] and { inv = inv, link = WORN[inv] } return end
		if held.link:find("item:105", 1, true) and not bound then t.fire("EQUIP_BIND_CONFIRM", inv) end
		if held.bag then BAGS[held.bag][held.place], WORN[inv] = WORN[inv], held.link else WORN[held.inv], WORN[inv] = WORN[inv], held.link end
		held = nil
	end
	EquipPendingItem = function (inv) call("bind", inv) end
	UseInventoryItem = function (inv) call("use", inv) end
	EquipmentManager_UnequipItemInSlot = function (inv) return { inv = inv } end
	EquipmentManager_RunAction = function (a) call("off", a.inv) WORN[a.inv] = nil return true end
	EquipmentManager_EquipSet = function (name) call("set", name) end
	SETS = {}
	GetNumEquipmentSets = function () return #SETS end
	GetEquipmentSetInfo = function (i) if SETS[i] then return SETS[i], "Icon16", i end end
	GetEquipmentSetInfoByName = function (name) for _, n in ipairs(SETS) do if n == name then return "Icon16" end end end
	GetEquipmentSetItemIDs = function () return { 1, 0, 0 } end
	EquipmentManagerClearIgnoredSlotsForSave = function () end
	EquipmentManagerIgnoreSlotForSave = function (slot) call("ignore", slot) end
	SaveEquipmentSet = function (name, icon) call("save", name, icon) for _, n in ipairs(SETS) do if n == name then return end end table.insert(SETS, name) end
	DeleteEquipmentSet = function (name) call("delete", name) for i, n in ipairs(SETS) do if n == name then table.remove(SETS, i) end end end
	GetNumMacroIcons = function () return 0 end
	strtrim = strtrim or function (text) return (text:gsub("^%s+", ""):gsub("%s+$", "")) end
	HandleModifiedItemClick = function (link) call("modified", link:match("item:%d+")) return true end
	IsModifiedClick = function (what) return MODIFIED and what ~= "CHATLINK" end -- Ctrl, not Shift (tools/chat_link_test.lua)
	UnitAura = function () end
	UnitGUID = function () end
	FORM = nil
	GetNumShapeshiftForms = function () return 2 end
	GetShapeshiftForm = function () return FORM or 0 end
	GetShapeshiftFormInfo = function (i) return "I", "Spell " .. ({ 2457, 71 })[i], FORM == i end
	local J = Journal
	local function texts()
		local out = {}
		t.find(function (f) if f.__kind == "FontString" and f:IsVisible() and (f.__text or "") ~= "" then table.insert(out, (f.__text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))) end end)
		return "\n" .. table.concat(out, "\n") .. "\n"
	end
	local function shows(what) local all = texts() assert(all:find("\n" .. what .. "\n", 1, true), "not on the page: " .. what .. "\n" .. all) end
	local function has(what) local all = texts() assert(all:find(what, 1, true), "not on the page: " .. what .. "\n" .. all) end
	local function hides(what) assert(not texts():find("\n" .. what .. "\n", 1, true), "still on the page: " .. what) end
	local function button(label) return t.find(function (f) return f.__kind == "Button" and f:IsVisible() and f:GetText() == label end) end
	local function press(label) local b = assert(t.find(function (f) return f.__kind == "Button" and f:IsVisible() and f:GetText() == label end), "no button " .. label .. ", but " .. tostring(J.TryGear.show:GetText()) .. "\n" .. tostring(J.TryGear.state.note)) b.__scripts.OnClick(b, "LeftButton") t.tick(1) end
	local function slot(id) for _, b in ipairs(J.TryGear.slots) do if b.slot.id == id then return b end end end
	local function click(id, button) local b = slot(id) b.__scripts.OnClick(b, button or "LeftButton") t.tick(1) end
	local function open(id) if J.TryGear.state.open ~= id then click(id) end end
	local function pick(name) local b = assert(t.find(function (f) return f.__kind == "Button" and f:IsVisible() and f.pickRow and f.name:GetText():find(name, 1, true) end), "not in the list: " .. name) b.__scripts.OnClick(b) t.tick(1) end
	local function set() return J.TryGear.writeSet(J.TryGear.state.tried) end
	local function last(cmd) for i = #ASKED, 1, -1 do if ASKED[i][1] == cmd then return ASKED[i] end end end
	local function writeBest() return J.TryGear.state.best and J.TryGear.writeSet(J.TryGear.state.best) or "none" end
	-- What the button of the suggestions says on hover.
	local function tip() local b = J.TryGear.show b.__scripts.OnEnter(b) return (table.concat(t.tips(), "\n"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
	local function says(what) local all = tip() assert(all:find(what, 1, true), "not in the hover: " .. what .. "\n" .. all) end
	local menu
	EasyMenu = function (items) menu = items end
	local function aim(name)
		J.TryGear.pickGoal.__scripts.OnClick(J.TryGear.pickGoal)
		for _, m in ipairs(menu) do if m.text == name then m.func() t.tick(1) return end end
		error("not in the Goal menu: " .. name)
	end

	J.Confirm = function (what, _, run) said = what CONFIRM = run end
	J.AskText = function (_, _, _, _, run) TYPE = run end
	local function pink(id) local b = slot(id) return b.edge:IsVisible() and b.edge.__pink end
	local function calls() local out = table.concat(CALLS, " ") CALLS = {} return out end
	local function list(id) local b = slot(id).arrow b.__scripts.OnClick(b) t.tick(1) end
	local function row(name, button) local b = assert(t.find(function (f) return f.__kind == "Button" and f:IsVisible() and f.pickRow and f.name:GetText():find(name, 1, true) end), "not in the list: " .. name) b.__scripts.OnClick(b, button or "LeftButton") t.tick(1) end

	t.step("it opens on what is worn, and looks for the best set by itself", function ()
		assert(J.OpenTab("trygear")) t.tick(3)
		for _, b in ipairs(J.TryGear.slots) do b.edge.SetVertexColor = function (self, r, g) self.__pink = r == 1 and g == 0.35 end end
		J.Fire("ITEM_INFO") t.tick(1)
		assert(SEARCHES == 3, "asked " .. tostring(SEARCHES) .. " times")
		assert(set() == "=" and writeBest() == "=Linf.P1e5.Qc", "best: " .. writeBest())
		assert(J.TryGear.model.worn:find(":101", 1, true), "the character doesn't wear the sword")
		assert(button("Raid Boss, Behind") and not button("Equip Suggested")) shows("Keep My Caps") shows("Assume Raid Buffs") shows("Damage") shows("Effective Health") shows("Favorite Stats") shows("Equipment Manager")
		says("3 slots change, 1 from your bank, 1 would bind to you.") says("-50 (10%) compared with what you wear") has("GS") hides("Big Sword") hides("Head")
		assert(not pink(15) and slot(15).icon:GetTexture() == "Icon16", "worn is marked")
		local a = last("CSTM")
		assert(a[3] == "M" and a[4] == "1" and a[5] == "0" and a[8] == "=P1e5.Qc.Linf" and a[9] == "R" and a[13] == "10" and a[14] == "0" and #a == 14, table.concat(a, ":"))
		assert(#table.concat(a, ":") < 240 and calls() == "", "something was equipped")
	end)
	t.step("Show Suggestions puts it on the character and equips nothing", function ()
		press("Show Suggestions")
		assert(set() == "=Linf.P1e5.Qc" and pink(15) and pink(16) and pink(11) and not pink(10), set())
		assert(J.TryGear.model.worn:find(":102", 1, true) and not J.TryGear.model.worn:find(":101", 1, true), "the character doesn't change")
		shows("Small Sword") shows("Shield") shows("Strength") shows("-50") shows("Lost")
		-- What the set is for first, beside it the other kind of weapon also when it stays the same, and a single sign on what is written with a minus.
		assert(texts():find("Melee DPS\n.-Ranged DPS\n"), texts()) shows("Same") shows("+8.14%") hides("--8.14%") assert(button("Equip Suggested") and not button("Show Suggestions")) assert(calls() == "")
		assert(last("CSTD")[8] == "0" and last("CSTD")[9] == "=Linf.P1e5.Qc", "the cards stay with what is worn: " .. table.concat(last("CSTD"), ":")) shows("Damage  with the suggested set")
		press("Cancel")
		assert(set() == "=" and not pink(15)) hides("Small Sword")
		-- From the header of Attributes & Skills, with the best set known, and with a goal that first needs a search.
		assert(J.OpenTab("stats")) t.tick(1) press("Show Suggestions") t.tick(3)
		assert(J.IsTabShown("trygear") and set() == writeBest() and set() ~= "=" and button("Cancel"), "the set isn't shown: " .. set())
		press("Cancel")
		assert(J.OpenTab("stats")) t.tick(1) JournalCharDB.stats.keepCaps = false J.Fire("STATS_SETTINGS", "keepCaps") press("Show Suggestions") t.tick(3)
		assert(set() ~= "=" and button("Cancel") and last("CSTM")[4] == "0", "no set after a search: " .. set())
		press("Cancel") JournalCharDB.stats.keepCaps = nil J.Fire("STATS_SETTINGS", "keepCaps") t.tick(3)
		assert(calls() == "", "something was equipped") press("Show Suggestions")
		click(16, "RightButton")
		assert(set() == "=Linf.P1e5" and calls() == "", "a right-click doesn't drop it: " .. set())
		press("Cancel")
	end)
	t.step("the slots work as the game's own", function ()
		click(15) assert(calls() == "inv:16", "a click") ClearCursor()
		click(12, "RightButton") assert(calls() == "use:13", "a right-click")
		MODIFIED = true click(15) MODIFIED = nil assert(calls() == "modified:item:101", "a click with a key")
		local b = slot(-1) b.__scripts.OnReceiveDrag(b) assert(calls() == "inv:0", "ammunition") ClearCursor()
	end)
	t.step("a slot's list", function ()
		list(16)
		shows("Off Hand") has("loses a cap") has("+120") has("-20") has("Bank")
		assert(last("CSTO")[3] == "M" and last("CSTO")[4] == "16" and #last("CSTO") == 11, table.concat(last("CSTO"), ":"))
		row("Shield", "RightButton")
		assert(set() == "=P0.Qc" and pink(15) and pink(16) and calls() == "", "a two-handed weapon stays with a shield: " .. set())
		list(15) row("Big Sword", "RightButton")
		assert(set() == "=", "the two-handed weapon leaves the shield: " .. set())
		list(11) row("Loose Band", "RightButton") list(10) row("Loose Band", "RightButton")
		assert(set() == "=Kinf.Ld", "a ring in both slots: " .. set())
		REFUSE = "together"
		list(17) row("Bow", "RightButton")
		assert(set() == "=Kinf.Ld", "what can't be worn together stays: " .. set())
		press("Cancel")
		list(16) row("Shield") assert(calls() == "", "something came out of a closed bank")
		local searched = SEARCHES
		list(10) row("Lock this slot") t.tick(2)
		assert(last("CSTM")[5] == "1024" and SEARCHES > searched and slot(10).lock:IsVisible(), last("CSTM")[5])
		list(10) row("Unlock this slot") t.tick(2)
	end)
	t.step("the button swaps the weapons in the picture and nothing else", function ()
		local swap, model, bank = J.TryGear.swap, J.TryGear.model, ITEMS[6]
		local function wears(id) return model.worn:find(":" .. id, 1, true) ~= nil end
		local function bow(row, link) ITEMS[6], WORN[18] = row, link t.fire("UNIT_INVENTORY_CHANGED", "player") t.tick(3) end
		local shows, icon = nil, GetItemIcon
		GetItemIcon = function (id) return "icon " .. tostring(id) end
		swap.SetNormalTexture = function (_, texture) shows = texture end
		J.TryGear.model.bar:Show()
		assert(not swap:IsVisible(), "a button without a ranged weapon")
		-- The icon is the weapon a click puts in the character's hands.
		local function offers(id) return shows == GetItemIcon(id) end
		local function click() swap.__scripts.OnClick(swap) t.tick(1) J.TryGear.model.bar:Show() end
		bow(bank:gsub("K,3,2", "E,17,1"), "item:106:0:0:0:0:0:0:0:80")
		assert(swap:IsShown() and offers(106) and wears(101) and not wears(106), model.worn)
		local before = set()
		click()
		assert(offers(101) and wears(106) and not wears(101) and set() == before and calls() == "", model.worn)
		aim("Tank")
		assert(offers(106) and wears(101) and not wears(106), "a new goal keeps the old pick: " .. model.worn)
		aim("Ranged Damage")
		assert(offers(101) and wears(106) and not wears(101), "Ranged Damage starts on melee: " .. model.worn)
		click()
		assert(wears(101) and not wears(106), model.worn)
		aim("Melee Damage")
		bow(bank, nil)
		assert(not swap:IsShown() and wears(101), model.worn)
		GetItemIcon = icon
	end)
	t.step("the target is beside the goal, and a new one gives a new search", function ()
		local b = assert(t.find(function (f) return f.__kind == "Button" and f:IsVisible() and (f:GetText() or ""):find("^Raid Boss") end), "no target menu")
		b.__scripts.OnClick(b)
		assert(JournalTargetMenu:IsVisible(), "the menu stays closed")
		for _, r in ipairs(JournalTargetMenu.rows) do if r.option.key == "D" then r.__scripts.OnClick(r) end end t.tick(3)
		assert(not JournalTargetMenu:IsVisible() and b:GetText() == "Dungeon Boss, Behind", b:GetText())
		assert(last("CSTM")[9] == "D" and last("CSTG")[5] == "D", table.concat(last("CSTM"), ":"))
		local seen = {}
		for _, a in ipairs(ASKED) do if a[1] == "CSTD" then table.insert(seen, a[3]) end end
		assert(table.concat(seen):find("D$"), "the caps don't follow the target: " .. table.concat(seen))
		b.__scripts.OnClick(b)
		for _, r in ipairs(JournalTargetMenu.rows) do if r.option.key == "P" then r.__scripts.OnClick(r) end end
		local armor, resilience = JournalTargetMenu.boxes[1], JournalTargetMenu.boxes[2]
		assert(JournalTargetMenu:IsVisible() and armor:IsVisible() and armor:GetText() == "5000" and resilience:GetText() == "500", "a player's armor and resilience")
		resilience:SetText("99999") t.tick(3)
		assert(JournalCharDB.stats.resilience == 3000 and last("CSTM")[9] == "P" and last("CSTM")[12] == "3000", table.concat(last("CSTM"), ":"))
		for _, r in ipairs(JournalTargetMenu.rows) do if r.option.text == "Front" then r.__scripts.OnClick(r) end end t.tick(3)
		assert(b:GetText() == "Arena and PvP, Front" and last("CSTM")[10] == "0", b:GetText())
		JournalCharDB.stats.behind, JournalCharDB.stats.resilience = true, 500
		JournalCharDB.stats.target = "T" J.Fire("STATS_TARGET") J.StatsShared.loadAll() t.tick(3)
		has("or pick another target above") assert(t.find(function (f) return f.__kind == "Button" and f:IsVisible() and (f:GetText() or ""):find("^My Target, ") end), "no way back from a missing target")
		JournalCharDB.stats.target = "R" J.Fire("STATS_TARGET") J.StatsShared.loadAll() t.tick(3)
	end)
	t.step("Spell Damage names its spells, and Healing has a time", function ()
		aim("Spell Damage") t.tick(2)
		assert(last("CSTM")[3] == "D" and last("CSTG")[3] == "D", table.concat(last("CSTM"), ":"))
		says("950") says("Average of Spell 49909, Spell 11") shows("Keep My Caps") hides("10s")
		J.TryGear.pickGoal.__scripts.OnClick(J.TryGear.pickGoal)
		local function entry(name) for _, m in ipairs(menu) do if m.text == name then return m end end end
		assert(entry("Healing").disabled and not entry("Spell Damage").disabled and not entry("An Ability"), "who has no heals can pick Healing")
		HEALS = true J.StatsShared.forgetAbilities() J.StatsShared.loadAbilities() t.tick(2)
		J.TryGear.pickGoal.__scripts.OnClick(J.TryGear.pickGoal)
		assert(not entry("Healing").disabled, "a healer can't pick Healing")
		aim("Healing") t.tick(2)
		says("3,300") says("healing per second over 10 seconds") says("With Spell 48782 x4, Spell 48825 x2") says("Mana while casting -45 every 5 seconds") shows("10s") hides("Keep My Caps")
		local time, searched = J.TryGear.time, SEARCHES
		time.__scripts.OnValueChanged(time, 1) t.tick(2)
		assert(last("CSTM")[13] == "0" and last("CSTG")[9] == "0" and JournalCharDB.stats.healTime == 0 and SEARCHES > searched, table.concat(last("CSTM"), ":"))
		shows("Burst") says("from one heal") says("With Spell 48782, Spell 48825")
		time.__scripts.OnValueChanged(time, 5) t.tick(2) assert(last("CSTM")[13] == "30") shows("30s")
		time.__scripts.OnValueChanged(time, 3) t.tick(2)
		J.TryGear.pickGoal.__scripts.OnClick(J.TryGear.pickGoal)
		assert(not entry("Health Regen").disabled and not entry("Mana Regen").disabled, "a healer can't pick a regen goal")
		aim("Health Regen") t.tick(2) hides("Keep My Caps") hides("30s")
		NOSPELL = true aim("Spell Damage") t.tick(2) says("You know no spell for this goal.") NOSPELL = nil
	end)
	t.step("Tank: avoidance on the side, crits, and the stance", function ()
		local class = UnitClass
		UnitClass = function () return "Warrior", "WARRIOR" end
		aim("Tank") t.tick(2)
		says("21,000") says("Avoids 22.5% of attacks (+2.5%)") says("Your target can still crit you: 35 defense rating short.") says("The numbers are too low until you use Spell 71.") hides("30s") shows("Keep My Caps")
		local searched = SEARCHES
		FORM = 2 t.fire("UPDATE_SHAPESHIFT_FORM") t.tick(3)
		assert(not tip():find("until you use", 1, true) and SEARCHES > searched, "Defensive Stance doesn't count")
		UnitClass = class
		aim("Melee Damage") t.tick(2) assert(not tip():find("Avoids", 1, true), "avoidance beside damage")
	end)
	t.step("Assume Raid Buffs counts for the set and the cards", function ()
		local b = assert(t.find(function (f) return f.__kind == "CheckButton" and f:IsVisible() and f.label and f.label:GetText() == "Assume Raid Buffs" end), "no box")
		local searched = SEARCHES
		b:SetChecked(true) b.__scripts.OnClick(b) t.tick(3)
		assert(SEARCHES > searched and last("CSTM")[14] == "1" and last("CSTG")[10] == "1" and last("CSTD")[8] == "1" and last("CSTD")[9] == "=", table.concat(last("CSTD"), ":"))
		shows("Damage  with raid buffs")
		b:SetChecked(false) b.__scripts.OnClick(b) t.tick(3)
		assert(last("CSTM")[14] == "0" and last("CSTD")[8] == "0") shows("Damage")
	end)
	t.step("Equip Suggested asks once, equips in order, and leaves a closed bank alone", function ()
		press("Show Suggestions") calls()
		press("Equip Suggested")
		assert(said and said:find("Loose Band", 1, true) and not said:find("Small Sword", 1, true) and calls() == "", "no question about binding")
		CONFIRM() t.tick(3)
		local did = calls()
		assert(did == "bag:0:7 inv:12 bind:12 bag:2:4 inv:16", did)
		assert(WORN[16]:find("item:102", 1, true) and WORN[12]:find("item:105", 1, true) and not WORN[17], "not equipped")
		J.TryGear.state.tried, J.TryGear.state.showing = {}, nil
		-- Two rings that change places.
		bound = true
		ITEMS[2], ITEMS[5] = ITEMS[2]:gsub(",E,10,", ",E,10,"), ITEMS[5]:gsub(",B,0,2,", ",E,11,1,")
		t.fire("BAG_UPDATE") t.tick(3)
		list(10) row("Loose Band", "RightButton") calls() press("Equip Suggested") t.tick(3)
		did = calls() assert(did == "inv:12 inv:11" and WORN[11]:find("item:105", 1, true) and WORN[12]:find("item:104", 1, true), "the rings didn't change places once: " .. did .. " " .. set())
		J.TryGear.state.tried, J.TryGear.state.showing = {}, nil J.Fire("ITEM_INFO") t.tick(1)
		t.fire("BANKFRAME_OPENED") CONFIRM = nil
		press("Show Suggestions") press("Equip Suggested") if CONFIRM then CONFIRM() end t.tick(3)
		assert(WORN[17] and WORN[17]:find("item:103", 1, true), "the shield stays in an open bank: " .. calls())
		t.fire("BANKFRAME_CLOSED") calls()
	end)
	t.step("better ammunition is suggested and loaded last", function ()
		J.TryGear.state.tried, J.TryGear.state.showing = {}, nil
		local best = CST.CSTM
		local before = #ITEMS
		ITEMS[before + 1], ITEMS[before + 2] = "=T201,201,0,E,-1,0,0,0,0,0,0,0,0", "=T202,202,0,B,0,0,0,0,0,0,0,0,0"
		BAGS[2][4], WORN[16] = "item:102:0:0:0:0:0:0:0:80", "item:101:3789:0:0:0:0:0:0:80"
		BAGS[1] = { [2] = "item:202:0:0:0:0:0:0:0:80" }
		CST.CSTM = function (args) table.insert(ASKED, args) return "", { "more,0", "at,0", "idle,20", "value,1", "set,=P1e5.T202" } end
		t.fire("BAG_UPDATE") t.tick(3) calls()
		says("2 slots change") press("Show Suggestions")
		assert(set() == "=P1e5.T202" and pink(-1) and last("CSTG")[4] == "=P1e5.T202", set())
		press("Equip Suggested") t.tick(3)
		local did = calls() assert(did == "bag:2:4 inv:16 bag:1:2 inv:0", did)
		assert(WORN[0]:find("item:202", 1, true))
		-- As it was.
		CST.CSTM, ITEMS[before + 1], ITEMS[before + 2], BAGS[1], WORN[0] = best, nil, nil, nil, nil
		BAGS[2][4], WORN[16] = WORN[16], BAGS[2][4]
		J.TryGear.state.tried, J.TryGear.state.showing = {}, nil t.fire("BAG_UPDATE") t.tick(3) calls()
	end)
	t.step("equipment sets", function ()
		shows("No sets yet")
		press("New Set") row("Main Hand") TYPE("Tank") t.tick(1) J.TryGear.sets.Draw()
		assert(calls() == "save:Tank:-16") shows("Tank")
		press("Save") CONFIRM() assert(calls() == "ignore:1 save:Tank:-16", "slots left alone are lost")
		press("Equip") assert(calls() == "set:Tank")
		press("Delete") CONFIRM() J.TryGear.sets.Draw() assert(calls() == "delete:Tank") shows("No sets yet")
	end)
	t.step("in combat, and an answer that never comes", function ()
		J.TryGear.state.tried = {} J.Fire("ITEM_INFO") t.tick(1)
		InCombatLockdown = function () return true end
		press("Show Suggestions") calls()
		local b = t.find(function (f) return f.__kind == "Button" and f:IsVisible() and f:GetText() == "Equip Suggested" end)
		b.__scripts.OnClick(b) t.tick(1) assert(calls() == "", "a set in combat")
		InCombatLockdown = function () return false end
		press("Cancel")
		REFUSE_SEARCH = "timeout"
		aim("Tank: Physical")
		says("The server took too long to answer.") press("Try Again") t.tick(2) says("26,000") assert(not button("Try Again"))
	end)
	t.step("the server takes every message", function ()
		local seen = {}
		for _, a in ipairs(ASKED) do
			seen[a[1]] = true
			assert(#a <= MAX_FIELDS, a[1] .. " has " .. #a .. " fields, and the server takes " .. MAX_FIELDS)
		end
		assert(seen.CSTG and seen.CSTM and seen.CSTO, "not every message was seen")
	end)
	t.step("All Attributes leads to the list", function ()
		press("All Attributes") assert(J.view.section == "stats") hides("Favorite Stats") hides("Damage") shows("All Stats")
	end)
	print(t.errors() == 0 and "try gear test OK" or t.errors() .. " error(s)")
end
run(source)

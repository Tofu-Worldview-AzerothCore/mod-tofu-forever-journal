-- The Pet page (TofuCharPet.lua) and its Stables (TofuPetStable.lua) on the smoke test's stand-in for the game. As a hunter: the pet that is out with its bars, stats, sources, spells, talents, and diet; its Active Spells and a spell dragged there, food dropped on the model, and its talents unlearned; the same pet dismissed; no pet and its message; every hunter of the account on the views that show them and what each lets you do, and every move. Then as a warlock with a demon, and as a hunter's friend without a pet. Run from the module's root: lua5.4 tools/char_pet_test.lua addon/Journal
local dir = arg and arg[1] or "addon/Journal"
arg = { dir }
local function read(path) local f = assert(io.open(path)) local s = f:read("*a") f:close() return s end
local source = read("tools/addon_smoke_test.lua")
-- The pet that is out, for the client's functions; nil while there is none.
OUT = nil
-- Its own answers in place of the smoke test's.
local a = assert(source:find('\n\telseif cmd == "STB" then', 1, true), "addon_smoke_test.lua no longer answers STB")
local b = assert(source:find('\n\telseif cmd == "BTY" then', a, true), "addon_smoke_test.lua no longer answers BTY after STB")
source = source:sub(1, a) .. [==[
	elseif cmd:sub(1, 3) == "STB" then
		STABLE(cmd, req, args, list, reply)]==] .. source:sub(b)
local plain = source
source = source:gsub('function UnitClass%(%) return "Warrior", "WARRIOR" end', 'function UnitClass() return "Hunter", "HUNTER" end', 1)
local first = assert(source:find('\nstep("raids tab', 1, true), "addon_smoke_test.lua no longer has its raids step")
local tail = [==[
function UnitLevel() return 80 end
function methods:GetLeft() return 100 end
function methods:GetBottom() return 100 end
CHECK({ popup = function () return popup end, popups = function () return StaticPopupDialogs end, step = step, tick = tick, find = find, textShown = textShown, buttonShown = buttonShown, menu = function () return lastMenu end, errors = function () return errors end })
]==]
source = source:sub(1, first) .. tail

date = date or os.date

-- number = { home, slot, creature, look, family, level, exotic, stored, name, talents }
local pets = {
	[1] = { "A", 0, 308, 1000001, 1, 80, 0, 0, "Biscuit", "61682/61683/61684" },
	[2] = { "S", 1, 308, 2000001, 2, 80, 0, 0, "Mochi", "" },
	[3] = { "S", 2, 308, 7000001, 7, 70, 0, 0, "Beaky", "23145" },
	[11] = { "J", 0, 308, 2000002, 2, 80, 0, 1766700000, "Noodle", "61682" },
	[12] = { "J", 0, 308, 39000001, 39, 80, 1, 1766700000, "Rexy", "" },
}
local server = { slots = 2, exotic = 0, why = "-", sent = {}, fail = nil }

-- The other hunters: a Horde one that may swap, one a challenge keeps apart, and one without pets. number = { owner, home, slot, creature, look, family, level, exotic, stored, name }
local hunters = { "H,1,A,80,1,1,Tester", "H,2,H,74,0,1,Zhaal", "H,3,A,60,0,0,Grimm", "H,4,H,12,0,1,Newbie" }
local theirs = {
	[21] = { 2, "A", 0, 308, 1000001, 1, 74, 0, 0, "Rex" },
	[22] = { 2, "S", 3, 308, 1000001, 1, 74, 0, 0, "Fang" },
	[23] = { 2, "J", 0, 308, 1000001, 1, 74, 0, 1766700000, "Howler" },
	[24] = { 2, "J", 0, 308, 2000001, 2, 81, 0, 1766700000, "Giant" },
	[31] = { 3, "J", 0, 308, 2000001, 2, 60, 0, 1766700000, "Oathcat" },
}

function STABLE(cmd, req, args, list, reply)
	if cmd == "STB" and server.nohunter then
		list("STB", req, "2:0:0:0:0:-", { "Q,2,21,A,0,308,1000001,1,74,0,0,Rex", "H,2,H,74,0,1,Zhaal" })
	elseif cmd == "STB" then
		local rows = {}
		if not server.old then
			for n, p in pairs(theirs) do table.insert(rows, "Q," .. p[1] .. "," .. n .. "," .. table.concat(p, ",", 2)) end
			table.insert(rows, "T,23,61682")
			for _, h in ipairs(hunters) do table.insert(rows, h) end
		end
		for n, p in pairs(pets) do
			table.insert(rows, table.concat({ "P", n, p[1], p[2], p[3], p[4], p[5], p[6], p[7], p[8], p[9] }, ","))
			if p[10] ~= "" then table.insert(rows, "T," .. n .. "," .. p[10]) end
			table.insert(rows, "S," .. n .. ",700000,1000,4000," .. (n == 3 and 0 or 9000))
			table.insert(rows, "A," .. n .. ",2649*1/17253*0")
		end
		table.sort(rows)
		list("STB", req, #rows .. ":1:1:" .. server.slots .. ":" .. server.exotic .. ":" .. server.why, rows)
	elseif cmd == "STBL" then
		list("STBL", req, nil, server.old and { "L,2000001,2,0,0,1,308,Tiger%3A black", "L,39000001,39,13,1,1,308,Devilsaur%3A white" } or { "L,2000001,2,0,0,1,308,Tiger%3A black,0", "L,2000002,2,0,0,1,308,Tiger%3A white,1", "L,1000001,1,0,0,1,308,Wolf%3A timber,3", "L,39000001,39,13,1,1,308,Devilsaur%3A white,2", "L,3000009,3,0,0,0,308,Odd spider,0",
			"Z,K,618,Winterspring,2000001/2000002", "Z,K,618,Winterspring,1000001", "Z,E,33,Stranglethorn Vale,2000001", "Z,I,309,Zul'Gurub,39000001",
			"O,2000001,1,A,Tester,Mochi", "O,2000002,1,A,Tester,Noodle", "O,1000001,2,H,Zhaal,Rex", "O,3000009,1,A,Tester,Webs" })
	elseif cmd == "STBW" then
		list("STBW", req, args[3], server.old and { "C,0,308,20,21,2,0,Frostsaber,Winterspring,0" } or { "C,0,308,20,21,2,0,Frostsaber,Winterspring,0,618,9", "C,1,308,80,80,1,13,Cave Cat,Zul'Gurub,1,309,1" })
	elseif cmd == "STBP" then
		server.asked = args[3] .. ":" .. args[4]
		list("STBP", req, args[3], { "500_200_520_210", "900_800" })
	elseif cmd == "STBA" or cmd == "STBU" then
		table.insert(server.sent, cmd .. ":" .. table.concat(args, ":", 3))
		if not server.fail then
			if cmd == "STBA" then for _, s in ipairs(BOOK) do if s[3] == tonumber(args[3]) then s[5] = true end end else for _, x in ipairs(TREE) do x[5] = 0 end end
		end
		reply(cmd .. "R:" .. req .. ":0:" .. (server.fail and "err:" .. server.fail or "ok:-"))
		reply(cmd .. "E:" .. req)
	elseif cmd == "STBF" then
		reply("STBFR:" .. req .. ":3:3") -- meat and fish
		reply("STBFD:" .. req .. ":117,5,1,0;33454,20,1,35000;33451,9,2,17000")
		reply("STBFE:" .. req)
	else
		table.insert(server.sent, cmd .. ":" .. table.concat(args, ":", 3))
		local x, y = tonumber(args[3]), tonumber(args[4])
		if server.fail then
			reply(cmd .. "R:" .. req .. ":0:err:" .. server.fail)
		else
			if cmd == "STBS" then pets[x][1], pets[x][2] = "J", 0
			elseif theirs[x] then
				-- Another hunter's pet becomes this one's.
				local p = theirs[x]
				pets[x], theirs[x] = { cmd == "STBX" and pets[y][1] or y == 0 and "A" or "S", cmd == "STBX" and pets[y][2] or y == 0 and 0 or 2, p[4], p[5], p[6], p[7], p[8], 0, p[10], "61682" }, nil
				if cmd == "STBX" then pets[y][1], pets[y][2] = "J", 0 end
			elseif cmd == "STBT" then pets[x][1], pets[x][2] = y == 0 and "A" or "S", y == 0 and 0 or 2
			else pets[x][1], pets[x][2], pets[y][1], pets[y][2] = pets[y][1], pets[y][2], "J", 0 end
			reply(cmd .. "R:" .. req .. ":0:ok:-")
		end
		reply(cmd .. "E:" .. req)
	end
end

-- The client's side of the pet that is out.
BOOK = { { "Growl", "Rank 9", 2649, true, true }, { "Bite", "Rank 11", 17253, true, true }, { "Thick Hide", "Rank 3", 19612, false, false, true }, { "Follow", "", 1, false, false } } -- a command, which is no spell of its own
TREE = { { "Cobra Reflexes", 1, 1, 2, 1 }, { "Dash", 1, 2, 1, 1 }, { "Bloodthirsty", 2, 1, 2, 0, 1 } } -- name, tier, column, most, learned, planned
local function away() return OUT == nil end
local player = { UnitName = UnitName, UnitLevel = nil }
function PETAPI()
	local unitName, unitLevel, spellLink = UnitName, UnitLevel, GetSpellLink
	function UnitExists(u) return u == "player" or u == "pet" and OUT ~= nil end
	function UnitName(u) if u == "pet" then return OUT and OUT.name end return unitName(u) end
	function UnitLevel(u) if u == "pet" then return OUT and OUT.level end return unitLevel(u) end
	function UnitIsDead(u) return u == "pet" and OUT and OUT.health == 0 or nil end
	function UnitHealth(u) return OUT and OUT.health or 0 end
	function UnitHealthMax(u) return OUT and OUT.most or 0 end
	function UnitPowerType(u) return OUT and OUT.mana and 0 or 2 end
	function UnitPower(u) return OUT and OUT.mana or 100 end
	UnitPowerMax = UnitPower
	function UnitCreatureFamily(u) return OUT and OUT.family or "Wolf" end
	function HasPetUI() if OUT then return 1, not OUT.mana and 1 or nil end end
	function HasPetSpells() if OUT then return #BOOK, "PET" end end
	function GetSpellName(slot, book) if book == "pet" and BOOK[slot] then return BOOK[slot][1], BOOK[slot][2] end end
	function GetSpellLink(slot, book) if book == "pet" then return "|cff71d5ff|Hspell:" .. BOOK[slot][3] .. "|h[" .. BOOK[slot][1] .. "]|h|r" end return spellLink(slot, book) end
	function GetSpellCooldown() end
	function PickupSpell(slot, book) CURSOR = { "spell", slot, book } end
	function GetCursorInfo() if CURSOR then return CURSOR[1], CURSOR[2], CURSOR[3] end end
	function CursorHasSpell() return CURSOR and CURSOR[1] == "spell" and 1 or nil end
	function CursorHasItem() return CURSOR and CURSOR[1] == "item" and 1 or nil end
	function ClearCursor() CURSOR = nil end
	function DropItemOnUnit(unit) FED = unit CURSOR = nil end
	function ResetGroupPreviewTalentPoints(pet) if pet then for _, x in ipairs(TREE) do x[6] = 0 end end end
	function GetSpellTexture() return "Interface\\Icons\\Ability_Hunter_Pet_Wolf" end
	function GetSpellAutocast(slot) return BOOK[slot][4], BOOK[slot][5] end
	function IsPassiveSpell(slot) return BOOK[slot][6] end
	function GetPetHappiness() if OUT and not OUT.mana then return 3, 125, 0 end end
	function GetPetExperience() return 0, 0 end
	function PetCanBeRenamed() return OUT and not OUT.mana end
	function PetCanBeDismissed() return true end
	function IsSpellKnown() return true end
	function GetPetActionInfo(i) return ({ "PET_ACTION_ATTACK", "PET_ACTION_FOLLOW", "PET_ACTION_WAIT", "Growl", nil, nil, nil, "PET_MODE_AGGRESSIVE", "PET_MODE_DEFENSIVE", "PET_MODE_PASSIVE" })[i], "", "", i ~= 4, i == 2 or i == 4 or i == 9 end
	function GetNumTalentTabs(_, pet) return pet and OUT and not OUT.mana and 1 or 0 end
	function GetNumTalents() return #TREE end
	function GetUnspentTalentPoints() return 3 end
	function GetGroupPreviewTalentPointsSpent() return TREE[3][6] end
	function GetTalentTabInfo() local spent = 0 for _, x in ipairs(TREE) do spent = spent + x[5] end return "Ferocity", "", spent, "HunterPetFerocity", TREE[3][6] end
	function GetTalentInfo(_, i) local t = TREE[i] return t[1], "", t[2], t[3], t[5], t[4], nil, true, t[5] + (t[6] or 0), true end
	function GetTalentPrereqs(_, i) if i == 3 then return 1, 1, true, true end end
	local itemInfo = GetItemInfo
	function GetItemInfo(id) if id == 33454 then return "Salted Venison", "|Hitem:33454|h[Salted Venison]|h", 1 end return itemInfo(id) end
	local spellInfo = GetSpellInfo
	local NAMES = { [883] = "Call Pet", [2641] = "Dismiss Pet", [982] = "Revive Pet", [6991] = "Feed Pet", [2649] = "Growl", [17253] = "Bite" }
	function GetSpellInfo(id) if NAMES[id] then return NAMES[id], "Rank 1", "Interface\\Icons\\Ability_Hunter_Pet_Wolf" end return spellInfo(id) end
end

-- CSTA and CSTE: the server's numbers of that pet.
function PETSTATS(cmd, req, args, list)
	if away() then return list(cmd, req, "0", {}) end
	if cmd == "CSTE" then
		return list(cmd, req, nil, args[3] == "ap" and { "0,1800,f,S,0,0,9,0,0,Your%20Ranged%20Attack%20Power", "61682,4,p,S,0,0,2,0,0,-", "48932,300,f,S,0,0,3,0,0,-" } or {})
	end
	local who = OUT.mana and "pet,0,0,0,416" or "pet,1,700000,1000000,2960"
	list(cmd, req, nil, { who, "str,331", "agi,158", "sta,500", "int,0", "spi,100", "hp,14000", "power,100", "powerType," .. (OUT.mana and 0 or 2), "ap,3214", "mhDmg,400,520", "mhSpeed,1.54", "mhaste,30", "mhit,4", "mcrit,15", "expMh,13", "sp,400", "shit,8.5", "scrit,5", "dodge,9", "parry,5", "armor,9000", "res_fire,0", "run,9.1,130", "aoeAvoid,-90", "cap_mhit,4,8", "cap_expMh,13,25.8", "cap_shit,8.5,17" })
end

function CHECK(t)
	PETAPI()
	local J, tick, find, textShown, buttonShown = Journal, t.tick, t.find, t.textShown, t.buttonShown
	-- a section's bar and its figure
	local function bar(name, figure) return find(function (f) return rawget(f, "caret") and type(rawget(f, "figure")) == "table" and type(rawget(f, "text")) == "table" and f.text.__text == name and (not figure or f.figure.__text == figure) and f:IsVisible() end) end
	local function row(name)
		return find(function (f) 
			local r = f.__kind == "Button" and rawget(f, "label") and rawget(f, "side") and rawget(f, "row")
			return r and not r.kind and (r.pet and r.pet.name or r.name) == name and f:IsVisible()
		end)
	end
	-- A kind's row, and one opened to its colors.
	local function kind(name) return find(function (f) local r = f.__kind == "Button" and rawget(f, "side") and rawget(f, "row") return r and r.kind and r.name == name and f:IsVisible() end) end
	local function open(name) local k = assert(kind(name), "no kind " .. name) if not k.row.open then k.__scripts.OnClick(k) tick(1.5) end return kind(name) end
	local function press(b) assert(b, "nothing to press").__scripts.OnClick(b) tick(1.5) end
	local function railRow(name) return find(function (f) return f.__kind == "Button" and f:IsVisible() and not rawget(f, "side") and not rawget(f, "figure") and find(function (x) return x.__kind == "FontString" and x.__parent == f and x.__text == name and x:IsVisible() end) end) end
	-- The place a pet is in on Character: goes there first.
	local function at(place, name) press(assert(railRow(place), "no row " .. place)) return assert(row(name), name .. " is not under " .. place) end
	-- A family of the Bestiary, under Ferocity but for the wide ones.
	local function family(name) if not railRow(name) then press(railRow("Ferocity")) end if not railRow(name) then press(railRow("Cunning")) end press(railRow(name)) end
	local function last() return server.sent[#server.sent] end
	local function talentShown(rank) return find(function (f) return f.__kind == "FontString" and f.__text == rank and f:IsVisible() end) end


	-- an overlay's attributes, once it lies over its button
	local function casts(b) tick(0.1) return rawget(b, "cover") and b.cover:IsShown() and b.cover.__attributes or nil end

	t.step("the pet that is out", function ()
		OUT = { name = "Biscuit", level = 80, health = 12000, most = 14000 }
		ClosePetStables = function () error("closed a stock window that is not open") end
		J.OpenSection("charpet", true)
		tick(3)
		assert(not J.NoticeShown() and not t.popup(), "a notice, or the message of an empty page")
		assert(textShown("^Biscuit$") and textShown("^Level 80$") and textShown("^Summoned$") and not textShown("^Wolf, Ferocity$") and textShown("^Following, Defensive$"), "the card")
		assert(not textShown("^12,000 / 14,000$") and not textShown("^100 / 100$") and textShown("^Happy, 125%% damage$") and textShown("^At your level$"), "the bars")
		-- its stats, as Attributes has them
		assert(textShown("^Attack Power$") and textShown("^3,214$") and textShown("4%% / 8%%"), "the stats")
		assert(not textShown("^Fire Damage Done$") and not textShown("^When last summoned"), "a stat it has nothing in")
		local ap = find(function (f) return type(rawget(f, "r")) == "table" and f.r.stat == "ap" and f:IsVisible() end)
		ap.__scripts.OnEnter(ap) tick(0.5) ap.__scripts.OnLeave(ap)
		press(ap)
		assert(textShown("^From You$") and textShown("^Its Talents$") and textShown("^Its Own$") and textShown("^%+1,800$"), "where attack power comes from")
		press(find(function (f) return type(rawget(f, "fold")) == "string" and f.fold == "pet.ap/9" and f:IsVisible() end))
		assert(textShown("^Your Ranged Attack Power$"), "what of the hunter's")
		press(ap)
		assert(not textShown("^From You$"), "closed again")
		-- its spells: a click casts, a right-click turns autocast
		local bite = find(function (f) return type(rawget(f, "spell")) == "table" and f.spell.name == "Bite" and f:IsVisible() end)
		assert(bite and bite.sub.__text == "Autocast" and casts(bite).macrotext1 == "/cast Bite" and casts(bite).macrotext2 == "/petautocasttoggle Bite" and casts(bite)["shift-type1"] == "none", "Bite")
		local tough = find(function (f) return type(rawget(f, "spell")) == "table" and f.spell.name == "Thick Hide" and f:IsVisible() end)
		assert(tough and not casts(tough) and tough.sub.__text == "Passive", "a passive spell casts")
		-- its talents, from the client
		assert(textShown("^Ferocity, 3 points$") and textShown("^2 to place, |cff40ff401 planned|r$") and buttonShown("Finalize Plan"):IsEnabled(), "the talents")
		-- the buttons
		local page = J.CharPet
		assert(page.call.__text == "Dismiss" and casts(page.call).spell1 == "Dismiss Pet" and buttonShown("Rename"):IsEnabled(), "Dismiss and Rename")
		-- a fight: nothing casts, and all of it comes back
		local lock = InCombatLockdown
		J.Fire("COMBAT", true) J.inCombat = true J.Fire("COMBAT", true)
		tick(0.2)
		assert(not page.call:IsEnabled() and not casts(page.call) and not casts(bite), "a cast in combat")
		J.inCombat = false J.Fire("COMBAT", false)
		InCombatLockdown = lock
		assert(casts(page.call), "nothing casts after the fight")
	end)

	t.step("the diet", function ()
		press(buttonShown("Diet"))
		assert(textShown("^What Biscuit Eats$") and textShown("^In Your Bags$") and textShown("^Full happiness$") and textShown("^Half happiness$") and textShown("^Too low for its level$"), "the foods")
		local crossed = 0
		find(function (f) if rawget(f, "cross") and f.cross:IsVisible() then crossed = crossed + 1 end end)
		assert(crossed == 4, crossed .. " kinds are crossed out")
		local function food(item) return find(function (f) return type(rawget(f, "food")) == "table" and f.food.item == item and f:IsVisible() end) end
		local good, bad = food(33454), food(117)
		assert(casts(good) and casts(good).macrotext1 == "/cast Feed Pet\n/use Salted Venison" and not casts(bad), "feeding")
		press(buttonShown("Diet"))
		assert(not textShown("^In Your Bags$") and not casts(good), "the diet is still open")
	end)

	t.step("Active Spells, and a spell dragged onto it", function ()
		local page = J.CharPet
		local function listed() local out = {} for _, b in ipairs(page.actives.items) do if b:IsVisible() then table.insert(out, b.spell.name) end end return table.concat(out, ",") end
		assert(textShown("^Active Spells$") and listed() == "Bite,Growl", "it lists " .. listed())
		BOOK[2][5] = false
		page.refresh() tick(2)
		local from = find(function (f) return type(rawget(f, "spell")) == "table" and f.spell.name == "Bite" and rawget(f, "drag") and f:IsVisible() end)
		local on = page.actives.items[1]
		assert(on.spell.name == "Bite" and on.sub.__text == "Rank 11" and not rawget(on, "drag") and casts(on).macrotext2 == "/petautocasttoggle Bite", "Bite without autocast")
		assert(casts(from) and not page.drop:IsShown(), "before the drag")
		from.cover.__scripts.OnDragStart(from.cover)
		assert(page.drop:IsVisible() and CURSOR[3] == "pet", "nothing to drop on")
		page.drop.__scripts.OnReceiveDrag(page.drop) tick(1)
		assert(last() == "STBA:17253" and not CURSOR and not page.drop:IsShown(), "the drop: " .. tostring(last()))
		page.refresh() tick(2)
		assert(page.actives.items[1].sub.__text == "Autocast", "its autocast is off")
		-- one that is on stays on, a spell let go elsewhere changes nothing, and a fight starts no drag
		local sent = #server.sent
		from.cover.__scripts.OnDragStart(from.cover) page.drop.__scripts.OnReceiveDrag(page.drop) tick(0.5)
		from.cover.__scripts.OnDragStart(from.cover) ClearCursor() tick(0.5)
		assert(#server.sent == sent + 1 and last() == "STBA:17253" and not page.drop:IsShown(), "a drop that turns something off, or none")
		local lock = InCombatLockdown
		InCombatLockdown = function () return true end
		from.cover.__scripts.OnDragStart(from.cover)
		InCombatLockdown = lock
		assert(not CURSOR, "a drag in combat")
	end)

	t.step("food dropped on the model", function ()
		local model, said, turned = J.CharPet.model, UIErrorsFrame.messages, 0
		local where = GetCursorPosition
		GetCursorPosition = function () turned = turned + 1 return 0, 0 end
		CURSOR, FED = { "item", 33454 }, nil
		model.__scripts.OnMouseDown(model, "LeftButton")
		assert(turned == 0, "a click with food turns the model")
		model.__scripts.OnMouseUp(model, "LeftButton")
		assert(FED == "pet" and not CURSOR, "the click doesn't feed it")
		model.__scripts.OnMouseDown(model, "LeftButton") model.__scripts.OnMouseUp(model, "LeftButton")
		assert(turned > 0, "an empty hand can't turn the model")
		CURSOR, FED = { "item", 33454 }, nil
		model.__scripts.OnReceiveDrag(model)
		assert(FED == "pet", "the drop doesn't feed it")
		local known, health = IsSpellKnown, OUT.health
		local function refused(words) CURSOR, FED = { "item", 33454 }, nil model.__scripts.OnReceiveDrag(model) assert(not FED and CURSOR and said[#said]:find(words), words .. ": " .. tostring(said[#said])) end
		IsSpellKnown = function () return false end refused("Feed Pet") IsSpellKnown = known
		OUT.health = 0 refused("Revive") OUT.health = health
		J.inCombat = true refused("in combat") J.inCombat = false
		local out = OUT OUT = nil refused("Call your pet") OUT = out
		CURSOR, GetCursorPosition = nil, where
	end)

	t.step("the talents: clear, and unlearn", function ()
		local unlearn = buttonShown("Unlearn Talents")
		assert(unlearn:IsEnabled() and buttonShown("Clear Plan"):IsEnabled(), "the three buttons")
		press(unlearn)
		assert(t.popup() and t.popup().which == "JOURNAL_CONFIRM", "nothing is asked")
		local learned = { TREE[1][5], TREE[2][5], TREE[3][6] }
		t.popups()["JOURNAL_CONFIRM"].OnAccept(t.popup(), t.popup().data) StaticPopup_Hide("JOURNAL_CONFIRM") tick(2)
		assert(last():find("^STBU") and textShown("^Ferocity, 0 points$") and not buttonShown("Unlearn Talents"):IsEnabled() and not buttonShown("Clear Plan"):IsEnabled(), "unlearned: " .. tostring(last()))
		TREE[1][5], TREE[2][5], TREE[3][6] = learned[1], learned[2], learned[3]
		J.CharPet.refresh() tick(2)
	end)

	t.step("the same pet, dismissed: the last stats seen, its spells and talents to look at", function ()
		OUT = nil
		J.OpenSection("mounts", true) tick(1)
		J.OpenSection("charpet", true) tick(3)
		assert(not t.popup() and textShown("^Biscuit$") and textShown("^Not summoned$") and textShown("^Dismissed$"), "the card")
		assert(not textShown("^9,000 / 14,000$") and textShown("^Happy, 125%% damage$"), "the bars")
		assert(textShown("^When last summoned") and textShown("^3,214$"), "the last stats")
		local ap = find(function (f) return type(rawget(f, "r")) == "table" and f.r.stat == "ap" and f:IsVisible() end)
		press(ap) assert(textShown("Call the pet to see this%."), "sources of a pet that is away") press(ap)
		local growl = find(function (f) return type(rawget(f, "spell")) == "table" and f.spell.id == 2649 and f:IsVisible() end)
		assert(growl and growl.sub.__text == "Autocast" and not casts(growl), "a spell of a pet that is away")
		assert(textShown("^Ferocity, 3 points$") and not buttonShown("Finalize Plan") and textShown("^Call it to change its talents%.$"), "its talents")
		assert(J.CharPet.call.__text == "Call Pet" and casts(J.CharPet.call).spell1 == "Call Pet" and not buttonShown("Rename"):IsEnabled(), "Call Pet")
		press(buttonShown("Diet"))
		assert(textShown("^Call it to feed it%.$"), "feeding a pet that is away") press(buttonShown("Diet"))
	end)

	t.step("no pet: the message at every visit, the empty page, and the way to the Stables", function ()
		pets[1][1], pets[1][2] = "J", 0
		J.OpenSection("mounts", true) tick(1)
		J.OpenSection("charpet", true) tick(3)
		assert(t.popup() and t.popup().which == "JOURNAL_NO_PET" and textShown("^No Pet Active$"), "no message")
		StaticPopup_Hide("JOURNAL_NO_PET") tick(1)
		assert(textShown("so there is nothing to show here") and not buttonShown("Diet") and not buttonShown("Call Pet") and not textShown("^Happiness$"), "the empty page")
		J.OpenSection("mounts", true) tick(1) J.OpenSection("charpet", true) tick(3)
		assert(t.popup(), "no message at the next visit")
		t.popups()["JOURNAL_NO_PET"].OnAccept() tick(2)
		assert(railRow("Tester") and not railRow("All Pets") and not t.popup(), "Go to Stables")
		Journal.Back() tick(1.5)
		assert(textShown("^No Pet Active$"), "Back from the Stables")
		StaticPopup_Hide("JOURNAL_NO_PET")
		pets[1][1] = "A"
		J.OpenSection("mounts", true) tick(1)
	end)

	t.step("the Stables", function ()
		J.OpenSection("stable", true) tick(3)
		press(find(function (f) return f.__kind == "Button" and rawget(f, "key") == "mine" and type(rawget(f, "text")) == "table" and f:IsVisible() end))
		tick(3)
		assert(Journal.IsTabShown("charpet"), "the Stables button of Collections doesn't open the Pet page")
		-- Account: every hunter with its pets, and nothing to move them with.
		assert(not railRow("All Pets") and railRow("Tester") and railRow("Zhaal") and railRow("Grimm") and railRow("Newbie") and not railRow("Favorites") and textShown("^Tester, level 80$") and not textShown("^Zhaal, level 74$"), "the hunters of the account, open on this one")
		assert(row("Biscuit").kind.__text:find("Summoned") and row("Mochi").kind.__text:find("Slot 1") and row("Noodle").kind.__text:find("Stable Shelf") and at("Zhaal", "Rex").kind.__text:find("Summoned") and row("Fang").kind.__text:find("Slot 3") and not row("Biscuit"), "where each hunter's pets are")
		press(row("Fang"))
		assert(textShown("^Zhaal's, Slot 3$") and textShown("switch the view to Character") and not buttonShown("Swap With Mine") and not buttonShown("Put on Stable Shelf") and not buttonShown("Swap With..."), "a pet can be moved on Account")
		-- Favorites: first, for looks and pets apart, and gone with the last one.
		press(buttonShown("Favorite"))
		assert(railRow("Favorites") and JournalDB.pins.stablePets[22] and not JournalDB.pins.stable, "a favorite pet")
		press(railRow("Favorites"))
		assert(row("Fang") and not row("Rex"), "Favorites doesn't list it alone")
		press(buttonShown("Unfavorite"))
		assert(not railRow("Favorites") and row("Biscuit"), "taken out, and back to this hunter")
		press(row("Noodle"))
		assert(not buttonShown("Swap With Mine") and not buttonShown("Take Out"), "this hunter's own pet can be moved on Account")
		J.SetMasterView("H")
		tick(1)
		assert(textShown("^Zhaal, level 74$") and not row("Biscuit") and not textShown("^Tester, level"), "the Horde's hunters")
		J.SetMasterView("A")
		tick(1)
		assert(row("Biscuit") and at("Grimm", "Oathcat") and not railRow("Zhaal"), "the Alliance's hunters")
		assert(not t.popup(), "the message on a view that is no character's")
		J.SetMasterView("C")
		tick(1)
		assert(not t.popup(), "a hunter is told it is none")
		assert(railRow("With Me") and row("Biscuit") and not row("Mochi") and at("Other Hunters", "Howler") and textShown("^Stored by Your Other Hunters$") and row("Howler").kind.__text:find("Zhaal") and not row("Rex") and not row("Fang"), "what this hunter can reach of the others' pets")
		press(row("Giant"))
		assert(textShown("at least level 81") and not buttonShown("Swap With Mine"):IsEnabled() and not buttonShown("Swap With..."):IsEnabled() and not buttonShown("To Active Stable"):IsEnabled(), "a pet above the hunter's level")
		press(row("Oathcat"))
		assert(textShown("^Challenge characters can only swap") and not buttonShown("Swap With Mine"):IsEnabled(), "a pet across the challenge line")
		assert(at("Active Stable", "Mochi") and bar("Active Stable", "2/2") and at("Stable Shelf", "Noodle") and row("Rexy") and not row("Mochi"), "the three groups")
		press(at("Active Stable", "Beaky"))
		press(bar("Active Stable"))
		assert(bar("Active Stable", "2/2") and not row("Beaky"), "a closed section keeps its pets")
		press(bar("Active Stable"))
		assert(row("Beaky"), "a section opened again")
		-- what the two stables are, on their rows at the left and over their lists
		local said, realTip = {}, GameTooltip
		GameTooltip = setmetatable({ SetText = function (_, x) said = { x } end, AddLine = function (_, x) table.insert(said, x) end }, { __index = realTip })
		local function hover(f) said = {} f.__scripts.OnEnter(f) return table.concat(said, " ") end
		assert(hover(railRow("Active Stable")):find("every hunter has") and hover(bar("Active Stable")):find("every hunter has") and hover(railRow("Stable Shelf")):find("unlimited and free"), "the hovers of the stables")
		GameTooltip = realTip
		-- the nearest stable masters, and the way to one
		local masters = assert(buttonShown("Stable Masters"), "no Stable Masters")
		local function master(name) return find(function (f) return type(rawget(f, "line")) == "table" and f.line.name == name and f:IsVisible() end) end
		assert(not master("Ander Germaine"), "the list starts open")
		press(masters)
		local first, second = master("Ander Germaine"), master("Tarshaw Jaggedscar")
		assert(first and second and first.line.desc == "Old Town, 140 yards away" and second.line.desc == "Kalimdor" and first.line.figure:find("Stormwind City"), "the stable masters")
		local open, went = J.OpenExploreSpot, nil
		J.OpenExploreSpot = function (zone, spot) went = { zone, spot } end
		first.__scripts.OnClick(first) tick(0.5)
		J.OpenExploreSpot = open
		assert(went and went[1] == 1519 and went[2].x == 0.79 and went[2].y == 0.71 and went[2].icon and went[2].name == "Ander Germaine", "the way to a stable master")
		press(masters)
		assert(not master("Ander Germaine"), "the list doesn't close")
		press(railRow("Stable Shelf"))
		assert(not buttonShown("Stable Masters"), "stable masters under the Stable Shelf")
		press(at("With Me", "Biscuit"))
		-- The pet with the hunter: its talents, and the one move it has.
		assert(textShown("^Ferocity, 3 points$"), "Biscuit's talents")
		assert(buttonShown("Put on Stable Shelf") and not buttonShown("Take Out") and not buttonShown("Swap With Mine"), "Biscuit's moves")
		-- A bird has Dive where a wolf has Dash.
		press(at("Active Stable", "Beaky"))
		assert(textShown("^Ferocity, 1 point$") and textShown("Dead|r$"), "Beaky's talents")
		for _, x in ipairs(J.Pets.TalentsOf({ family = 7, spells = { [23145] = true } })) do assert(x.talent.id ~= 2109, "a bird has a wolf's talent") end
		for id, f in pairs(J.PET_FAMILIES) do
			local places = {}
			for _, x in ipairs(J.Pets.TalentsOf({ family = id, spells = {} })) do
				local place = x.talent.row .. "," .. x.talent.col
				assert(not places[place], f.name .. " has two talents at " .. place)
				places[place] = true
			end
		end
		-- A stored pet, with a pet out and the slots full.
		press(at("Stable Shelf", "Noodle"))
		local swapMine = assert(buttonShown("Swap With Mine"), "no swap")
		assert(swapMine:IsEnabled() and not buttonShown("To Active Stable"):IsEnabled(), "a full stable takes another pet")
		press(swapMine)
		assert(last() == "STBX:11:1" and pets[11][1] == "A" and pets[1][1] == "J", "the swap: " .. tostring(last()))
		assert(buttonShown("Put on Stable Shelf") and row("Noodle") and not row("Rexy"), "Noodle isn't followed to where it is now")
		-- Swapping with a pet in a slot, from the menu.
		press(at("Stable Shelf", "Biscuit"))
		press(buttonShown("Swap With..."))
		local menu = t.menu()
		assert(#menu == 4 and menu[3].text:find("Mochi") and menu[4].text:find("Beaky"), "the swap menu")
		menu[3].func()
		tick(1.5)
		assert(last() == "STBX:1:2" and pets[1][1] == "S" and pets[1][2] == 1, "the swap with a slot")
		-- Storing one, then taking one out to the free slot and one to go along.
		press(at("Active Stable", "Beaky"))
		press(buttonShown("Put on Stable Shelf"))
		assert(last() == "STBS:3" and railRow("Active Stable") and row("Beaky") and row("Rexy"), "storing")
		press(buttonShown("To Active Stable"))
		assert(last() == "STBT:3:5" and bar("Active Stable", "2/2"), "to a free slot")
		press(at("With Me", "Noodle"))
		press(buttonShown("Put on Stable Shelf"))
		press(buttonShown("Take Out"))
		assert(last() == "STBT:11:0" and pets[11][1] == "A", "taking out")
		-- An exotic pet without Beast Mastery.
		press(at("Stable Shelf", "Rexy"))
		assert(not buttonShown("Swap With Mine"):IsEnabled() and buttonShown("Swap With..."):IsEnabled() and textShown("Beast Mastery"), "an exotic pet")
		-- Another hunter's pet: it comes, and is this one's from then on.
		press(at("Other Hunters", "Howler"))
		assert(textShown("^Stored by Zhaal") and buttonShown("Swap With Mine"):IsEnabled(), "another hunter's pet can't be taken")
		press(buttonShown("Swap With Mine"))
		assert(last() == "STBX:23:11" and pets[23][1] == "A" and pets[11][1] == "J" and at("With Me", "Howler").side.__text == "74" and buttonShown("Put on Stable Shelf"), "a pet from another hunter: " .. tostring(last()))
		-- The server refuses, and its words show; the list is asked for again.
		press(at("Stable Shelf", "Mochi"))
		server.fail = "Your last move isn't done yet."
		press(buttonShown("Swap With Mine"))
		assert(textShown("^Your last move isn't done yet%.$") and pets[2][1] == "J" and row("Mochi"), "a refusal")
		server.fail = nil
		-- Away from a stable master: everything shows, nothing moves.
		server.why = "Visit a stable master to move pets."
		J.OpenSection("mounts", true)
		tick(1)
		J.Pets.OpenStables()
		tick(1.5)
		press(row("Mochi"))
		assert(textShown("^Visit a stable master") and not buttonShown("Swap With Mine"):IsEnabled() and not buttonShown("Swap With..."):IsEnabled(), "away from a stable master")
		if t.errors() == 0 then HUNTER_OK = true end
	end)
end

-- The same page for a warlock, with a demon out and without one, and the Stables of a character that is no hunter.
function CHECKOTHER(t)
	local J, tick, textShown, buttonShown = Journal, t.tick, t.textShown, t.buttonShown
	PETAPI()
	server.nohunter = true
	t.step("a demon", function ()
		OUT = { name = "Kazgrim", level = 80, health = 5000, most = 6000, mana = 4000, family = "Imp" }
		J.OpenSection("charpet", true) tick(3)
		assert(textShown("^Kazgrim$") and not textShown("^4,000 / 4,000$") and not textShown("^Happiness$") and not textShown("^Experience$") and not buttonShown("Diet") and not buttonShown("Rename"), "the demon's card")
		assert(textShown("^This pet has no talents%.$") and textShown("^3,214$") and buttonShown("Dismiss") and next(JournalCharDB.petStats) == nil and not t.popup(), "a demon's stats and talents")
		OUT = nil
		J.OpenSection("mounts", true) tick(1) J.OpenSection("charpet", true) tick(3)
		assert(textShown("^No Pet Active$") and t.popup() and t.popup().which == "JOURNAL_NO_PET", "no message without a demon")
	end)
	t.step("the Stables, not a hunter", function ()
		t.popups()["JOURNAL_NO_PET"].OnAccept() tick(2)
		assert(t.textShown("^Zhaal, level 74$") and t.textShown("^Rex$") and t.textShown("Character on a hunter") and not t.popup(), "the hunters of the account")
		J.SetMasterView("C")
		t.tick(1)
		assert(t.popup() and t.popup().which == "JOURNAL_STABLE_NOT_HUNTER" and t.textShown("^This character isn't a hunter") and not t.textShown("^Rex$"), "no message at the change to Character")
		J.OpenSection("mounts", true)
		t.tick(1)
		assert(not t.popup(), "the message stays on another page")
		J.Pets.OpenStables()
		t.tick(2)
		assert(t.popup(), "no message at the next visit")
		t.popups()["JOURNAL_STABLE_NOT_HUNTER"].OnAccept()
		t.tick(1)
		assert(J.MasterView() == "E" and t.textShown("^Rex$"), "View Account")
		if t.errors() == 0 and HUNTER_OK then print("pet page test OK") end
	end)
end

-- The second run gets the globals as they were before the first.
local first2 = plain:find('\nstep("raids tab', 1, true)
plain = plain:sub(1, first2) .. tail:gsub("CHECK%(", "CHECKOTHER(")
local before = {}
for k, v in pairs(_G) do before[k] = v end
assert(load(source, "smoke"))()
local ok = HUNTER_OK
for k in pairs(_G) do if before[k] == nil then _G[k] = nil end end
for k, v in pairs(before) do _G[k] = v end
HUNTER_OK = ok
assert(load(plain, "smoke"))()

-- Click casting (TofuClickCast.lua) on the smoke test's stand-in for the game, with the game's own way from a click on a unit frame to an action (SecureTemplates.lua: the order in which an attribute is looked for, and helpbutton and harmbutton). Checks frames registered before and after the Journal loads, what each click does, friendly and hostile on one click, combat, what a frame had before, a specialization each, the check boxes, the raid pullouts, the arena, Clique's clicks and Clique beside the Journal, and that starting over keeps the clicks. The page that binds them is in tools/spells_test.lua. Run: lua tools/click_cast_test.lua addon/Journal (Lua 5.3 or later); expected: click cast test OK.
local dir = arg and arg[1] or "addon/Journal"
arg = { dir }
date = date or os.date
local f = assert(io.open("tools/addon_smoke_test.lua"))
local source = f:read("*a")
f:close()
local function cut(from, to) local a, b = source:find(from, 1, true) assert(a and not source:find(from, b + 1, true), "addon_smoke_test.lua no longer has once: " .. from) source = source:sub(1, a - 1) .. to .. source:sub(b + 1) end
cut("math.atan2 = math.atan2 or", "BEFORE(methods)\nmath.atan2 = math.atan2 or")
cut('for line in io.lines(dir .. "/Journal.toc") do', 'if CLIQUE then CLIQUE() end -- the second run, with Clique installed\nfor line in io.lines(dir .. "/Journal.toc") do')
local first = assert(source:find('\nstep("raids tab', 1, true), "addon_smoke_test.lua no longer has its raids step")
source = source:sub(1, first) .. "\nCHECK({ step = step, tick = tick, fire = fire, said = chatShown, errors = function () return errors end })\n"

-----------------------------------------
-- the client's side

local combat, held, active = false, {}, 1
local changes = 0 -- attributes set on unit frames
local function unitFrame(name, unit, own)
	local b = CreateFrame("Button", name, UIParent)
	b.unit_ = true
	b.__attributes = { unit = unit, ["*type1"] = "target", ["*type2"] = "menu" }
	for k, v in pairs(own or {}) do b.__attributes[k] = v end
	return b
end

function BEFORE(methods)
	local set = methods.SetAttribute
	function methods:SetAttribute(name, value)
		if rawget(self, "unit_") then
			assert(not combat, "an attribute of a unit frame in combat")
			changes = changes + 1
		end
		return set(self, name, value)
	end
	function methods:RegisterForClicks(...)
		assert(not (combat and rawget(self, "unit_")), "RegisterForClicks in combat")
		self.__clicks = { ... }
	end
	PartyMemberFrame1, PlayerFrame = unitFrame("PartyMemberFrame1", "party1"), unitFrame("PlayerFrame", "player")
	EARLY = unitFrame("Grid2Early", "friend")
	ClickCastFrames = { [EARLY] = true }
	TABLE = ClickCastFrames
end

-- SecureTemplates.lua of 3.3.5a.
local SUFFIX = { LeftButton = "1", RightButton = "2", MiddleButton = "3", Button4 = "4", Button5 = "5" }
local function prefix() return (held.alt and "alt-" or "") .. (held.ctrl and "ctrl-" or "") .. (held.shift and "shift-" or "") end
local function find(b, name, button)
	local all, before, after = b.__attributes, prefix(), SUFFIX[button] or "-" .. button
	for _, key in ipairs({ before .. name .. after, "*" .. name .. after, before .. name .. "*", "*" .. name .. "*", name }) do
		if all[key] ~= nil then return all[key] ~= "" and all[key] or nil end
	end
end
local function press(b, button)
	button = button or "LeftButton"
	local heard = b.__clicks and b.__clicks[1] == "AnyUp" or button == "LeftButton" or button == "RightButton"
	if not heard then return "nothing" end
	local unit = find(b, "unit", button)
	if unit == "enemy" then button = find(b, "harmbutton", button) or button elseif unit ~= "neutral" then button = find(b, "helpbutton", button) or button end
	unit = find(b, "unit", button)
	local kind = find(b, "type", button)
	if not kind then return "nothing" end
	local what = kind == "spell" and find(b, "spell", button) or kind == "macro" and (find(b, "macro", button) or find(b, "macrotext", button)) or nil
	return kind .. (what and ":" .. what or "") .. ">" .. unit
end

local function expect(b, button, what, note) local got = press(b, button) assert(got == what, (note or "") .. " " .. prefix() .. tostring(button) .. ": " .. got .. ", not " .. what) end
local function spell(name, rank) return { kind = "spell", name = name, rank = rank } end

IsShiftKeyDown = nil
local function setGame()
	IsShiftKeyDown, IsControlKeyDown, IsAltKeyDown = function () return held.shift end, function () return held.ctrl end, function () return held.alt end
	InCombatLockdown = function () return combat end
	GetActiveTalentGroup = function () return active end
end

local function plain(t)
	local J, step, tick, fire = Journal, t.step, t.tick, t.fire
	local C = J.ClickCast
	setGame()
	local function enter() fire("PLAYER_REGEN_DISABLED") combat = true end
	local function leave() combat = false fire("PLAYER_REGEN_ENABLED") end
	local late = unitFrame("Grid2Late", "friend")
	local foe = unitFrame("Grid2Foe", "enemy")
	ClickCastFrames[late] = true
	ClickCastFrames[foe] = true

	step("without a click bound no frame is touched", function ()
		assert(changes == 0 and not EARLY.__clicks and not late.__clicks, changes .. " changes")
		assert(ClickCastFrames == TABLE, "another table")
		assert(ClickCastFrames[EARLY] and ClickCastFrames[late] and not ClickCastFrames[PlayerFrame], "what the table answers")
		expect(late, "LeftButton", "target>friend")
	end)
	step("a click works on frames from before and after the Journal loaded, and the others stay the frame's own", function ()
		C.Bind("1", spell("Renew"), "any")
		for _, b in ipairs({ EARLY, late }) do
			expect(b, "LeftButton", "spell:Renew>friend")
			expect(b, "RightButton", "menu>friend")
			expect(b, "Button4", "nothing")
			held = { shift = true } expect(b, "LeftButton", "target>friend", "an unbound click with Shift") held = {}
			assert(b.__attributes["*type1"] == "target", "a wildcard is changed")
		end
		held = { shift = true, ctrl = true, alt = true }
		local click = C.ClickOf("Button5")
		assert(click == "alt-ctrl-shift-5" and C.ClickText(click) == "Alt-Ctrl-Shift-Button 5", click)
		C.Bind(click, spell("Flash Heal", "Rank 2"), "any")
		expect(late, "Button5", "spell:Flash Heal(Rank 2)>friend")
		held = {}
		assert(C.ClickOf("Button6") == nil)
		C.Bind("3", spell("Faerie Fire (Feral)"), "any")
		expect(late, "MiddleButton", "spell:Faerie Fire (Feral)()>friend")
		C.Unbind("any:3") C.Unbind("any:" .. click)
	end)
	step("the other actions and macros", function ()
		for i, kind in ipairs({ "target", "menu", "focus", "assist" }) do
			C.Bind("ctrl-" .. i, { kind = kind, name = kind }, "any")
			held = { ctrl = true } expect(late, ({ "LeftButton", "RightButton", "MiddleButton", "Button4" })[i], kind .. ">friend") held = {}
		end
		C.Bind("5", { kind = "macro", name = "Mount" }, "any") expect(late, "Button5", "macro:Mount>friend")
		C.Bind("5", { kind = "macro", name = "Own", text = "/say hi" }, "any") expect(late, "Button5", "macro:/say hi>friend")
		for i = 1, 4 do C.Unbind("any:ctrl-" .. i) end C.Unbind("any:5")
		expect(late, "Button5", "nothing")
	end)
	step("one click holds a friendly and a hostile spell, split by the spell's own kind", function ()
		IsHelpfulSpell = function (slot) return (slot == 1 or slot == 3) and 1 or nil end
		IsHarmfulSpell = function (slot) return (slot == 2 or slot == 3) and 1 or nil end
		assert(C.SetOf(1, "spell") == "help" and C.SetOf(2, "spell") == "harm" and C.SetOf(3, "spell") == "any" and C.SetOf(4, "spell") == "any")
		C.Bind("2", spell("Heal"), "help")
		C.Bind("2", spell("Smite"), "harm")
		expect(late, "RightButton", "spell:Heal>friend") expect(foe, "RightButton", "spell:Smite>enemy")
		C.Bind("2", spell("Greater Heal"), "help")
		expect(late, "RightButton", "spell:Greater Heal>friend", "the second of a kind") expect(foe, "RightButton", "spell:Smite>enemy", "the other kind")
		late.__attributes.unit = "neutral" expect(late, "RightButton", "menu>neutral", "neither friend nor enemy") late.__attributes.unit = "friend"
		C.Unbind("harm:2")
		expect(foe, "RightButton", "menu>enemy") expect(late, "RightButton", "spell:Greater Heal>friend")
		C.Bind("2", spell("Holy Shock"), "any")
		expect(late, "RightButton", "spell:Holy Shock>friend", "one for every unit takes the click whole") expect(foe, "RightButton", "spell:Holy Shock>enemy")
		C.Bind("2", spell("Smite"), "harm")
		expect(late, "RightButton", "spell:Holy Shock>friend") expect(foe, "RightButton", "spell:Smite>enemy")
		C.Unbind("any:2") C.Unbind("harm:2")
	end)
	step("unbinding and taking a frame away bring back what it had", function ()
		local own = unitFrame("OwnFrame", "friend", { type1 = "assist", spell1 = "Own", ["shift-type2"] = "focus" })
		ClickCastFrames[own] = true
		expect(own, "LeftButton", "spell:Renew>friend")
		C.Bind("1", spell("Heal"), "any") expect(own, "LeftButton", "spell:Heal>friend")
		C.Unbind("any:1")
		assert(own.__attributes.type1 == "assist" and own.__attributes.spell1 == "Own", "what it had")
		expect(own, "LeftButton", "assist>friend") expect(late, "LeftButton", "target>friend")
		for _, b in ipairs({ EARLY, late }) do assert(b.__attributes.type1 == nil and b.__attributes.spell1 == nil) end
		C.Bind("1", spell("Renew"), "any")
		ClickCastFrames[own] = nil
		expect(own, "LeftButton", "assist>friend", "taken away") assert(ClickCastFrames[own] == nil)
		C.Bind("shift-1", spell("Shield"), "any")
		assert(own.__attributes["shift-type1"] == nil, "a frame that is gone still gets clicks")
		-- changed by somebody else since: theirs stays
		late.__attributes["shift-type1"] = "focus"
		C.Unbind("any:shift-1")
		assert(late.__attributes["shift-type1"] == "focus" and EARLY.__attributes["shift-type1"] == nil)
		late.__attributes["shift-type1"] = nil
	end)
	step("combat: what is bound works, and frames and changes wait for its end", function ()
		enter()
		expect(late, "LeftButton", "spell:Renew>friend")
		local new = unitFrame("InCombat", "friend")
		ClickCastFrames[new] = true
		C.Bind("3", spell("Heal"), "any") C.Unbind("any:1")
		ClickCastFrames[EARLY] = nil
		expect(new, "LeftButton", "target>friend") expect(late, "LeftButton", "spell:Renew>friend") expect(late, "MiddleButton", "nothing")
		leave()
		expect(new, "MiddleButton", "spell:Heal>friend") expect(new, "LeftButton", "target>friend") expect(late, "MiddleButton", "spell:Heal>friend") expect(late, "LeftButton", "target>friend")
		expect(EARLY, "MiddleButton", "nothing") expect(EARLY, "LeftButton", "target>friend")
		ClickCastFrames[EARLY] = true
		C.Bind("1", spell("Renew"), "any")
	end)
	step("each specialization has its own clicks", function ()
		active = 2 fire("ACTIVE_TALENT_GROUP_CHANGED", 2, 1)
		expect(late, "LeftButton", "target>friend") expect(late, "MiddleButton", "nothing") assert(#C.List() == 0)
		C.Bind("1", spell("Smite"), "any") expect(late, "LeftButton", "spell:Smite>friend")
		active = 1 fire("ACTIVE_TALENT_GROUP_CHANGED", 1, 2)
		expect(late, "LeftButton", "spell:Renew>friend") expect(late, "MiddleButton", "spell:Heal>friend")
	end)
	step("the check boxes: addon frames start on, the game's own off", function ()
		expect(PlayerFrame, "LeftButton", "target>player") assert(not PlayerFrame.__clicks)
		ClickCastFrames[PlayerFrame] = true
		expect(PlayerFrame, "LeftButton", "target>player", "another addon registers one of the game's")
		C.SetOption("blizzard", true)
		expect(PlayerFrame, "LeftButton", "spell:Renew>player") expect(PartyMemberFrame1, "MiddleButton", "spell:Heal>party1")
		ArenaEnemyFrame1 = unitFrame("ArenaEnemyFrame1", "enemy")
		fire("ADDON_LOADED", "Blizzard_ArenaUI")
		expect(ArenaEnemyFrame1, "LeftButton", "spell:Renew>enemy")
		C.SetOption("addons", false)
		expect(late, "LeftButton", "target>friend") expect(PlayerFrame, "LeftButton", "spell:Renew>player")
		C.SetOption("addons", true) C.SetOption("blizzard", false)
		expect(late, "LeftButton", "spell:Renew>friend") expect(PlayerFrame, "LeftButton", "target>player") expect(ArenaEnemyFrame1, "LeftButton", "target>enemy")
	end)
	step("the Raid tab's pullouts", function ()
		PullButtonClearButton = unitFrame("PullButtonClearButton", "friend")
		CreateFrame("Button", "PullButton", UIParent, "RaidPulloutButtonTemplate")
		expect(PullButtonClearButton, "LeftButton", "spell:Renew>friend")
	end)
	step("starting over keeps the clicks", function ()
		C.SetOption("blizzard", true)
		J.StartOver()
		local s = JournalCharDB.clicks
		assert(s and s[1]["any:1"].name == "Renew" and s[2]["any:1"].name == "Smite" and s.blizzard == true and not s.imported, "the clicks are gone")
		expect(late, "LeftButton", "spell:Renew>friend")
	end)
	if t.errors() > 0 then error(t.errors() .. " error(s)") end
end

-----------------------------------------
-- with Clique: its clicks, and its own listener on the same table

local PROFILE = { clicksets = {
	["Default"] = { a = { type = "spell", button = 1, modifier = "", arg1 = "Renew", texture = "r" }, b = { type = "menu", button = "2", modifier = "Ctrl-Shift-" }, c = { type = "spell", button = 3, modifier = "Alt-", arg1 = "Heal", arg2 = 4 }, d = { type = "action", button = 4, modifier = "", arg1 = 12 }, e = { type = "macro", button = 5, modifier = "", arg2 = "/cast [target=clique] Dispel" }, g = { type = "spell", button = 9, modifier = "", arg1 = "Renew" } },
	["Helpful actions"] = { a = { type = "spell", button = "helpbutton1", modifier = "", arg1 = "Flash Heal", arg2 = "Rank 3" } },
	["Harmful actions"] = { a = { type = "spell", button = "harmbutton1", modifier = "Shift-", arg1 = "Smite" }, b = { type = "spell", button = "harmbutton2", modifier = "", arg1 = "Holy Fire" } },
	["Out of Combat"] = { a = { type = "spell", button = 3, modifier = "", arg1 = "Resurrection" } },
} }

local function beside(t)
	local J, step, tick, fire = Journal, t.step, t.tick, t.fire
	local C = J.ClickCast
	setGame()
	step("Clique keeps its frames and its listener, and both hear of a new frame", function ()
		tick(4)
		assert(HEARD[EARLY], "Clique lost a frame from before")
		local new = unitFrame("AfterBoth", "friend")
		ClickCastFrames[new] = true
		assert(HEARD[new], "Clique doesn't hear") expect(new, "LeftButton", "spell:Flash Heal(Rank 3)>friend")
		ClickCastFrames[new] = nil
		assert(not HEARD[new] and new.__attributes.type1 == nil)
		assert(PlayerFrame.__attributes.type1 == nil and not PlayerFrame.__clicks, "one of the game's frames, which Clique has in its list")
	end)
	step("Clique's clicks are taken over once, in both specializations, and the player's own stay", function ()
		local function list(group) local o = {} for k, e in pairs(JournalCharDB.clicks[group]) do table.insert(o, k .. "=" .. e.kind .. ":" .. (e.text or e.name) .. (e.rank and "/" .. e.rank or "")) end table.sort(o) return table.concat(o, ", ") end
		assert(list(1) == "any:1=spell:Renew, any:5=macro:/cast [target=mouseover] Dispel, any:alt-3=spell:Heal/Rank 4, any:ctrl-shift-2=menu:Menu, harm:2=spell:Mine, harm:shift-1=spell:Smite, help:1=spell:Flash Heal/Rank 3", list(1))
		assert(list(2) == "any:4=target:Target", "the profile of the second one: " .. list(2))
		assert(JournalCharDB.clicks.imported and t.said("Taken over from Clique: 6%. Not possible here: 2%."), "what it says")
		expect(EARLY, "LeftButton", "spell:Flash Heal(Rank 3)>friend")
		C.Unbind("any:5")
		fire("PLAYER_LOGIN") tick(4)
		assert(not JournalCharDB.clicks[1]["any:5"], "taken over twice")
	end)
	step("the Journal leaves what Clique has set", function ()
		EARLY.__attributes["shift-type3"] = "spell"
		C.Bind("shift-3", spell("Heal"), "any") C.Unbind("any:shift-3")
		assert(EARLY.__attributes["shift-type3"] == "spell")
	end)
	if t.errors() > 0 then error(t.errors() .. " error(s)") end
end

CHECK = plain
assert(load(source, "=smoke"))()

combat, held, active = false, {}, 1
JournalDB, JournalCharDB = nil, { clicks = { { ["harm:2"] = { kind = "spell", name = "Mine" } } } }
CLIQUE = function ()
	HEARD = {}
	Clique = { Locals = {} }
	CliqueDB = { profileKeys = { ["Tester - Evermore"] = "Healer" }, profiles = { Healer = PROFILE, Second = { clicksets = { ["Default"] = { { type = "target", button = 4, modifier = "" } } } }, ["Somebody - Evermore"] = { clicksets = { ["Default"] = { { type = "assist", button = 1, modifier = "" } } } } }, char = { ["Tester - Evermore"] = { switchSpec = true, secondaryProfile = "Second" } } }
	local events = CreateFrame("Frame")
	events:RegisterEvent("PLAYER_LOGIN")
	events:SetScript("OnEvent", function (_, event)
		if event ~= "PLAYER_LOGIN" or Clique.ccframes then return end
		Clique.ccframes = ClickCastFrames
		for frame in pairs(ClickCastFrames) do HEARD[frame] = true end
		rawset(Clique.ccframes, PlayerFrame, true)
		ClickCastFrames = setmetatable({}, { __newindex = function (_, k, v) HEARD[k] = v rawset(Clique.ccframes, k, v) end })
	end)
end
CHECK = beside
assert(load(source, "=smoke"))()
print("click cast test OK")

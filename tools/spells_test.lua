-- The Spells page (TofuSpells.lua) on the smoke test's stand-in for the game, with the client's rule for secure frames: in combat nothing but a snippet run by the player's own click may show, hide, move, or change one. Checks what each button casts, the sidebar with Organize, the cards and folding them, scrolling, search, every rank, the pet, the key, the menu button, and Escape in combat, the covers, a page taken away in combat, spells learned in combat, and Bind mode: its columns, its panel, a click bound to a spell, and back to Cast when combat starts. What a bound click does is tools/click_cast_test.lua. Run: lua tools/spells_test.lua addon/Journal (Lua 5.3 or later); expected: spells test OK.
local dir = arg and arg[1] or "addon/Journal"
arg = { dir }
local function read(path) local f = assert(io.open(path)) local s = f:read("*a") f:close() return s end
local source = read("tools/addon_smoke_test.lua")
local function cut(from, to) local a, b = source:find(from, 1, true) assert(a and not source:find(from, b + 1, true), "addon_smoke_test.lua no longer has once: " .. from) source = source:sub(1, a - 1) .. to .. source:sub(b + 1) end
cut('math.atan2 = math.atan2 or', 'SECURE(methods, function () return CreateFrame end, function (f) CreateFrame = f end)\nmath.atan2 = math.atan2 or')
local first = assert(source:find('\nstep("raids tab', 1, true), "addon_smoke_test.lua no longer has its raids step")
source = source:sub(1, first) .. "\nCHECK({ step = step, tick = tick, textShown = textShown, fire = fire, frames = allFrames, errors = function () return errors end })\n"
date = date or os.date

-----------------------------------------
-- the client's secure frames

local combat, inSnippet = false, false
local escape -- the button Escape is bound to
local under -- what is under the mouse
local clicked = {}
local function locked(f) return combat and not inSnippet and rawget(f, "__secure") end
local snippets = {}
local function run(code, self, owner, delta)
	local fn = snippets[code]
	if not fn then
		fn = assert(load("local self, owner, delta = ... " .. code, "=snippet", "t", { PlayerInCombat = function () return combat end, math = math }))
		snippets[code] = fn
	end
	local was = inSnippet
	inSnippet = true
	local out = table.pack(pcall(fn, self, owner, delta))
	inSnippet = was
	assert(out[1], out[2])
	return table.unpack(out, 2, out.n)
end

function SECURE(methods, get, set)
	local make = get()
	set(function (kind, name, parent, template)
		local f = make(kind, name, parent, template)
		if template and template:find("Secure") then f.__secure, f.__template = true, template end
		return f
	end)
	for _, what in ipairs({ "Show", "Hide", "SetPoint", "ClearAllPoints", "SetAttribute", "SetSize", "SetWidth", "SetHeight", "SetScale", "SetFrameLevel", "SetFrameStrata", "SetParent" }) do
		local old = methods[what] or function () end
		methods[what] = function (self, ...)
			assert(not locked(self), what .. " on a secure frame in combat")
			if what == "SetPoint" then assert(not (rawget(self, "__secure") and select(2, ...) and type(select(2, ...)) == "table" and select(2, ...) ~= UIParent and not rawget(select(2, ...), "__secure") and self:GetParent() ~= select(2, ...)), "a secure frame hangs on one that isn't") end
			if what == "SetParent" or what == "Show" then assert(not rawget(self, "__secure") or self:GetParent() == UIParent or rawget(self:GetParent(), "__secure"), "a secure frame inside one that isn't") end
			local shown = self:IsShown()
			local out = old(self, ...)
			local all = rawget(self, "__attributes")
			if what == "Show" and not shown and all and all._onshow then run(all._onshow, self, self) end
			if what == "Hide" and shown and all and all._onhide then run(all._onhide, self, self) end
			return out
		end
	end
	function methods:RegisterForClicks(...) assert(not locked(self), "RegisterForClicks in combat") self.__clicks = { ... } end
	function methods:GetFrameRef(label) return assert(self.__refs[label], "no frame " .. label) end
	function methods:Execute(body) assert(not combat) run(body, self, self) end
	function methods:SetBindingClick(_, key, name) assert(inSnippet) if key == "ESCAPE" then escape = _G[name] end end
	function methods:ClearBindings() assert(inSnippet) escape = nil end
	function methods:GetLeft() return 100 end
	function methods:GetBottom() return 50 end
	function methods:GetRight() return 200 end
	function methods:GetTop() return 90 end
	function methods:IsMouseOver() return self == under end
end
function SecureHandlerSetFrameRef(f, label, ref)
	assert(not combat)
	f.__refs = rawget(f, "__refs") or {}
	f.__refs[label] = ref
end
function SecureHandlerWrapScript(f, script, header, body)
	assert(not combat)
	f.__wrap = rawget(f, "__wrap") or {}
	f.__wrap[script] = { header, body }
end
function SetOverrideBindingClick(_, _, key, name) assert(not combat) if key == "ESCAPE" then escape = _G[name] end end
function ClearOverrideBindings(f) assert(not combat) if f == JournalSpells then escape = nil end end
SecureCast = nil
local function click(b, button)
	button = button or "LeftButton"
	local all, wrap = rawget(b, "__attributes") or {}, (rawget(b, "__wrap") or {}).OnClick
	if wrap then run(wrap[2], b, wrap[1]) end
	if all._onclick then run(all._onclick, b, b) end
	if rawget(b, "__template") and b.__template:find("SecureActionButton") then
		local n = button == "LeftButton" and 1 or 2
		local kind = all["type" .. n] or all.type
		if kind then table.insert(clicked, kind .. ":" .. tostring(all[({ spell = "spell", macro = "macrotext" })[kind] and ({ spell = "spell", macro = "macrotext" })[kind] .. n] or kind == "click" and all.clickbutton:GetName())) end
	end
	if b.__scripts.OnClick then b.__scripts.OnClick(b, button) end
	if b.__scripts.PostClick then b.__scripts.PostClick(b, button) end
end

-----------------------------------------
-- a mage with a pet

local BOOK = {} -- name, rank, passive, id
BOOK[1] = { "Auto Attack", "", false, 101 }
BOOK[2] = { "Shadow Resistance", "Racial Passive", true, 102 }
BOOK[3] = { "Random Mount", "", false, 103 }
local FROST = 70 -- more than a page
for r = 1, 3 do table.insert(BOOK, { "Fireball", "Rank " .. r, false, 200 + r }) end
table.insert(BOOK, { "Cooking", "Grand Master", false, nil })
for i = 1, FROST do table.insert(BOOK, { "Frost " .. i, "Rank 1", false, 300 + i }) end
local PET = { { "Growl", "Rank 2", false, 900 }, { "Tough", "", true, 901 } }
local every = false

function CHECK(t)
	local J, tick, step = Journal, t.tick, t.step
	local S, root = J.Spells, J.SpellsRoot
	UnitClass = function () return "Mage", "MAGE", 8 end
	GetNumSpellTabs = function () return 3 end
	GetSpellTabInfo = function (i)
		if i == 1 then return "General", "g", 0, 3, 0, 3 end
		if i == 2 then return "Fire", "f", 3, 4, 3, 2 end
		return "Frost", "i", 7, #BOOK - 7, 5, #BOOK - 7
	end
	-- the slots without the lower ranks
	GetKnownSlotFromHighestRankSlot = function (n) return n <= 3 and n or n + 2 end
	local function at(slot, book) return (book == "pet" and PET or BOOK)[slot] end
	GetSpellName = function (slot, book) local s = at(slot, book) if s then return s[1], s[2] end end
	GetSpellTexture = function (slot, book) return "icon" .. slot end
	IsPassiveSpell = function (slot, book) return at(slot, book)[3] and 1 or nil end
	GetSpellLink = function (slot, book) local s = at(slot, book) return s[4] and "|Hspell:" .. s[4] .. "|h[x]|h" or "|Htrade:1|h[x]|h", not s[4] and "TRADE" or nil end
	GetSpellAutocast = function (slot, book) if book == "pet" and slot == 1 then return 1, 1 end end
	GetSpellCooldown = function () return 0, 0, 1 end
	CooldownFrame_SetTimer = function () end
	HasPetSpells = function () if PET then return #PET, "PET" end end
	PET_TYPE_PET = "Pet"
	GetCVarBool = function (n) return n == "ShowAllSpellRanks" and every end
	SetCVar = function (n, v) if n == "ShowAllSpellRanks" then every = v == "1" end end
	GetBindingKey = function (a) return a == "TOGGLESPELLBOOK" and "P" or nil end

	local key = _G.JournalTofuRedirect_spells
	local function cells(head) -- the spell buttons on the screen, of one card or of all
		local out, on = {}, head == nil
		for _, line in ipairs(S.lines()) do
			if line.cells == nil then on = head == nil or line.name:GetText() == head end
			if line.cells and on and line:IsShown() then for _, b in ipairs(line.cells) do if b:IsShown() then table.insert(out, b) end end end
		end
		return out
	end
	local function headsShown() local o = {} for _, line in ipairs(S.lines()) do if not line.cells and line:IsShown() then table.insert(o, line.name:GetText()) end end return table.concat(o, ",") end
	local function head(name) for _, line in ipairs(S.lines()) do if not line.cells and line:IsShown() and line.name:GetText() == name then return line end end error("no card " .. name) end
	local function node() return root:GetAttribute("node") end
	local function rowsOf() local o = {} S.rail():EachRow(function (c) table.insert(o, c.id) end) return o end
	local function row(id) -- a click on a row of the sidebar: core's own out of combat, the secure button over it in combat
		if combat then
			for _, b in ipairs(S.picks) do if b:IsShown() and b:GetAttribute("node") == id then return click(b) end end
			error("no button over " .. id)
		end
		local found
		local function look(list) for _, c in ipairs(list) do if c.id == id then found = true end look(c.children or {}) end end
		look(S.rail().tree)
		assert(found, "no row " .. id)
		S.pickRow(id)
	end
	local function visible() return root:IsShown() and true or false end
	local function names() local o = {} for _, c in ipairs(S.rail().tree) do table.insert(o, c.name) end return table.concat(o, ",") end
	local function cast(b, button) clicked = {} click(b, button) return clicked[1] end
	local function enter() t.fire("PLAYER_REGEN_DISABLED") combat = true InCombatLockdown = function () return combat end end
	local function leave() combat = false t.fire("PLAYER_REGEN_ENABLED") end
	InCombatLockdown = function () return combat end

	step("the key opens the page: the sidebar, the cards, what each button casts, the pet", function ()
		J.frame:Hide()
		t.fire("SPELLS_CHANGED")
		click(key) tick(0.5)
		assert(J.frame:IsShown() and J.view.section == "spells" and visible(), "the page")
		assert(names() == "General,Fire,Frost,Pet", names())
		assert(node() == "General" and headsShown() == "Standard,Riding,Racials", tostring(node()) .. ": " .. headsShown())
		assert(S.title():GetText() == "General" and S.title().count:GetText() == "3 spells", S.title():GetText() .. S.title().count:GetText())
		assert(cast(cells("Standard")[1]) == "spell:101", clicked[1])
		assert(cells("Racials")[1].spell.name == "Shadow Resistance" and not cast(cells("Racials")[1]), "a passive one casts")
		row("Fire")
		assert(headsShown() == "Offensive,Passives & Other", headsShown())
		local c = cells("Offensive")
		assert(#c == 1 and cast(c[1]) == "spell:203", "the highest rank: " .. tostring(clicked[1]))
		assert(cast(cells("Passives & Other")[1]) == "spell:Cooking(Grand Master)", "a spell without an ID: " .. tostring(clicked[1]))
		assert(c[1]:GetAttribute("shift-type1") == "")
		local drag = c[1].__wrap.OnDragStart
		local a, b, slot, book = run(drag[2], c[1], drag[1])
		assert(a == "clear" and b == "spell" and slot == 6 and book == "spell", "dragging")
		row("Fire/offensive")
		assert(headsShown() == "Offensive" and #cells() == 1 and S.title():GetText() == "Fire: Offensive", "one card alone: " .. headsShown() .. S.title():GetText())
		row("Pet")
		c = cells()
		assert(cast(c[1]) == "macro:/cast Growl" and cast(c[1], "RightButton") == "macro:/petautocasttoggle Growl", "the pet: " .. tostring(clicked[1]))
		assert(c[2].spell.name == "Tough", "the passive one isn't last")
		click(key) tick(0.5)
		assert(not J.frame:IsShown() and not visible(), "the key again")
	end)
	step("Shift-click links a spell, and opens the chat when no box is open", function ()
		row("General") tick(0.1)
		local shift, insert, open, put = IsModifiedClick, ChatEdit_InsertLink, ChatFrame_OpenChat, nil
		IsModifiedClick = function (what) return what == nil or what == "CHATLINK" end
		ChatEdit_InsertLink = function () return false end
		ChatFrame_OpenChat = function (text) put = text end
		local b = cells("Standard")[1]
		b.__scripts.PostClick(b, "LeftButton")
		assert(put == "|Hspell:101|h[x]|h", tostring(put))
		IsModifiedClick, ChatEdit_InsertLink, ChatFrame_OpenChat = shift, insert, open
	end)
	step("folding a card is kept, and a long page scrolls by lines", function ()
		click(key) tick(0.5)
		row("Fire")
		click(head("Offensive"))
		assert(#cells("Offensive") == 0 and #cells("Passives & Other") == 1 and JournalCharDB.spells.folds["Fire/offensive"], "folding")
		row("Frost") row("Fire")
		t.fire("SPELLS_CHANGED") tick(1)
		assert(#cells("Offensive") == 0, "a fold that doesn't last")
		click(head("Offensive"))
		assert(#cells("Offensive") == 1 and not JournalCharDB.spells.folds["Fire/offensive"])
		row("Frost")
		root:SetAttribute("room", 24 + 38 * 5 + 10)
		row("Fire") row("Frost")
		assert(#cells() == 25 and S.arrows.down:IsShown() and not S.arrows.up:IsShown(), "the first lines: " .. #cells())
		click(S.arrows.down)
		assert(headsShown() == "" and S.arrows.up:IsShown() and cells()[1].spell.name == "Frost 1", "one line down")
		for _ = 1, 40 do run(S.wheel:GetAttribute("_onmousewheel"), S.wheel, S.wheel, -1) end
		local c = cells()
		assert(c[#c].spell.name == "Frost 70" and not S.arrows.down:IsShown() and #c == 25, "the end: " .. c[#c].spell.name .. " " .. #c)
		run(S.wheel:GetAttribute("_onmousewheel"), S.wheel, S.wheel, 1)
		assert(S.arrows.down:IsShown())
		root:SetAttribute("room", 2000)
		row("Fire")
	end)
	step("search, and every rank", function ()
		S.search():SetText("frost 6") tick(1)
		assert(node() == "found" and #cells() == 11 and headsShown() == "Frost" and S.title():GetText() == "Search", "found " .. #cells())
		row("Fire") tick(1)
		assert(node() == "Fire" and S.search():GetText() == "", "a row after a search")
		every = true
		t.fire("SPELLS_CHANGED") tick(1)
		assert(#cells("Offensive") == 3, "every rank: " .. #cells("Offensive"))
		every = false
		t.fire("SPELLS_CHANGED") tick(1)
	end)
	step("Organize: by type, and by level", function ()
		S.order("type")
		assert(names() == "Offensive,Passives & Other,Pet", names())
		row("offensive") assert(headsShown() == "Casts" and cells()[1].spell.name == "Fireball", headsShown())
		row("other") assert(headsShown() == "Other,Passives", headsShown())
		row("Pet") assert(headsShown() == "Casts,Passives", headsShown())
		S.order("level")
		assert(names() == "Levels 1 to 10,Levels 11 to 20,No level,Pet", names())
		row("L1") assert(cells()[1].spell.name == "Random Mount")
		S.order("tree")
		assert(names() == "General,Fire,Frost,Pet" and node() == "Fire", "the row picked before: " .. tostring(node()))
	end)
	step("the status buffs of challenges stand under General, Other, while they last, and cast nothing", function ()
		assert(J.GeneralGroup("Homeland Flying", "") == "riding")
		for _, name in ipairs({ "Northern Cloth Scavenging", "Auto-Fishing", "Mixology", "Gem Perfection", "Wormhole: Gadgetzan", "Pick Lock", "Poisons" }) do assert(J.GeneralGroup(name, "") == "professions", name) end
		assert(J.GeneralGroup("Dodge", "Passive") == "standard")
		local old, shown, on = UnitAura, nil, true
		UnitAura = function (_, i, filter)
			if filter == "HELPFUL" and i == 1 then return "Well Fed", nil, "food", 0, nil, 0, 0, "player", nil, nil, 57399 end
			if filter == "HELPFUL" and i == 2 and on then return "Oathbound", nil, "oath", 0, nil, 0, 0, "player", nil, nil, 900080 end
		end
		local tip = GameTooltip.SetUnitAura
		GameTooltip.SetUnitAura = function (_, unit, i, filter) shown = unit .. i .. filter end
		S.events.__scripts.OnEvent(S.events, "UNIT_AURA", "player") tick(1)
		row("General")
		local c = cells("Other")
		assert(#c == 1 and c[1].spell.name == "Oathbound" and not cast(c[1]), "Oathbound: " .. #c .. " " .. headsShown())
		c[1].__scripts.OnEnter(c[1])
		assert(shown == "player2HELPFUL", tostring(shown))
		on = false
		S.events.__scripts.OnEvent(S.events, "UNIT_AURA", "player") tick(1)
		assert(#cells("Other") == 0 and headsShown() == "Standard,Riding,Racials", "a buff that is gone: " .. headsShown())
		UnitAura, GameTooltip.SetUnitAura = old, tip
		row("Fire")
	end)
	local function tick_(label, on)
		for _, b in ipairs(S.boxes) do if b.label:GetText() == label then b:SetChecked(on and 1 or nil) b.__scripts.OnClick(b, "LeftButton") tick(0.5) return end end
		error("no box " .. label)
	end
	step("Show Dividers off: one list for a row, without cards, in the book's order", function ()
		assert(S.boxes[2]:GetChecked() and S.boxes[3]:GetChecked(), "both are on at first")
		row("Fire/offensive")
		tick_("Show Dividers", false)
		assert(node() == "Fire" and headsShown() == "" and #cells() == 2 and cells()[1].spell.name == "Fireball", tostring(node()) .. " " .. #cells())
		assert(#rowsOf() == 4 and S.title():GetText() == "Fire" and S.title().count:GetText() == "2 spells", #rowsOf() .. S.title():GetText())
		row("General")
		assert(#cells() == 3 and cells()[2].spell.name == "Shadow Resistance", "the book's order")
		S.search():SetText("frost 6") tick(1)
		assert(#cells() == 11 and headsShown() == "")
		S.order("type") assert(headsShown() == "" and names() == "Offensive,Passives & Other,Pet") S.order("tree")
		J.frame:Hide() tick(0.5) click(key) tick(0.5)
		assert(JournalCharDB.spells.plain and headsShown() == "", "it doesn't last")
		tick_("Show Dividers", true)
		row("Fire")
		assert(headsShown() == "Offensive,Passives & Other", headsShown())
	end)
	step("Hide Basic Passives off: what the book has and what the game leaves out of it", function ()
		local was, lines_, line, info, groups = BOOK[1], GetNumSkillLines, GetSkillLineInfo, GetSpellInfo, GetNumTalentGroups
		BOOK[1] = { "Dodge", "Passive", true, 81 }
		local LIST = { { "Weapon Skills", 1, 1 }, { "Swords", nil, nil, 5, 0, 0, 5 }, { "Languages", 1, 1 }, { "Language: Common", nil, nil, 300, 0, 0, 300 }, { "Riding", nil, nil, 75, 0, 0, 75 } }
		GetNumSkillLines = function () return #LIST end
		GetSkillLineInfo = function (i) return table.unpack(LIST[i], 1, 13) end
		GetSpellInfo = function (id) return ({ [201] = "One-Handed Swords", [668] = "Language Common", [63645] = "Activate Primary Spec", [63644] = "Activate Secondary Spec" })[id], "", "icon" .. id end
		GetNumTalentGroups = function () return 2 end
		t.fire("SPELLS_CHANGED") tick(1)
		row("General")
		assert(headsShown() == "Riding,Racials", "hidden: " .. headsShown())
		tick_("Hide Basic Passives", false)
		assert(headsShown() == "Riding,Racials,Basic Passives", headsShown())
		local c, said = cells("Basic Passives"), {}
		for _, b in ipairs(c) do table.insert(said, b.spell.name) end
		assert(table.concat(said, ",") == "Activate Primary Spec,Activate Secondary Spec,Dodge,One-Handed Swords,Language Common", table.concat(said, ","))
		assert(cast(c[2]) == "macro:/usetalents 2" and not cast(c[3]) and not cast(c[4]), tostring(clicked[1]))
		local drag = c[1].__wrap.OnDragStart
		assert(run(drag[2], c[1], drag[1]) == false, "a switch is dragged")
		assert(c[4].sub:GetText() == "Weapon skill")
		local tip, asked = GameTooltip.SetHyperlink, nil
		GameTooltip.SetHyperlink = function (_, link) asked = link end
		c[4].__scripts.OnEnter(c[4])
		assert(asked == "spell:201", tostring(asked))
		GameTooltip.SetHyperlink = tip
		row("Fire") assert(cast(cells("Offensive")[1]) == "spell:203", "a button used for a macro before: " .. tostring(clicked[1]))
		tick_("Hide Basic Passives", true)
		BOOK[1], GetNumSkillLines, GetSkillLineInfo, GetSpellInfo, GetNumTalentGroups = was, lines_, line, info, groups
		t.fire("SPELLS_CHANGED") tick(1)
	end)
	step("Summon Friend is left out", function ()
		local was = BOOK[1]
		BOOK[1] = { "Summon Friend", "", false, 45927 }
		t.fire("SPELLS_CHANGED") tick(1)
		row("General")
		assert(headsShown() == "Riding,Racials", headsShown())
		BOOK[1] = was
		t.fire("SPELLS_CHANGED") tick(1)
		assert(headsShown() == "Standard,Riding,Racials", headsShown())
		row("Fire")
	end)
	step("a spell that is two things stands on two cards, and counts once", function ()
		local was = BOOK[8]
		BOOK[8] = { "Cone of Cold", "Rank 1", false, 300 }
		t.fire("SPELLS_CHANGED") tick(1)
		row("Frost")
		assert(headsShown() == "Offensive,Utility,Passives & Other", headsShown())
		assert(cast(cells("Offensive")[1]) == "spell:300" and cast(cells("Utility")[1]) == "spell:300", tostring(clicked[1]))
		assert(S.title().count:GetText() == FROST .. " spells", S.title().count:GetText())
		S.search():SetText("cone") tick(1)
		assert(#cells() == 1, "found twice")
		BOOK[8] = was
		row("Fire")
		t.fire("SPELLS_CHANGED") tick(1)
	end)
	step("a druid's Feral Combat has Cat Form and Bear Form, each with its own cards, in combat too", function ()
		local was, tab, class = BOOK, GetSpellTabInfo, UnitClass
		UnitClass = function () return "Druid", "DRUID", 11 end
		local FERAL = { "Auto Attack", "Faerie Fire (Feral)", "Cat Form", "Claw", "Cower", "Feline Grace", "Maul", "Growl" }
		BOOK = {}
		for i, name in ipairs(FERAL) do BOOK[i] = { name, "", name == "Feline Grace", 400 + i } end
		local slots = GetKnownSlotFromHighestRankSlot
		GetKnownSlotFromHighestRankSlot = function (n) return n end
		GetNumSpellTabs = function () return 2 end
		GetSpellTabInfo = function (i) if i == 1 then return "General", "g", 0, 1, 0, 1 end return "Feral Combat", "c", 1, 7, 1, 7 end
		t.fire("SPELLS_CHANGED") tick(1)
		row("Feral Combat")
		assert(headsShown() == "Offensive,Utility,Cat Form,Offensive,Defensive,Passives & Other,Bear Form,Offensive,Defensive", headsShown())
		assert(#cells() == 7 and S.title().count:GetText() == "7 spells")
		row("Feral Combat/cat")
		assert(headsShown() == "Offensive,Defensive,Passives & Other" and S.title():GetText() == "Feral Combat: Cat Form" and S.title().count:GetText() == "3 spells", headsShown() .. S.title():GetText())
		assert(cast(cells("Offensive")[1]) == "spell:404")
		click(head("Offensive")) assert(#cells("Offensive") == 0 and JournalCharDB.spells.folds["Feral Combat/cat/offensive"]) click(head("Offensive"))
		row("Feral Combat/cat/defensive")
		assert(headsShown() == "Defensive" and #cells() == 1 and S.title():GetText() == "Cat Form: Defensive", S.title():GetText())
		enter()
		row("Feral Combat") assert(headsShown():find("Bear Form", 1, true) and #cells() == 7, "in combat")
		row("Feral Combat/bear") assert(headsShown() == "Offensive,Defensive" and #cells() == 2 and S.title():GetText() == "Feral Combat: Bear Form", headsShown())
		leave() tick(1)
		tick_("Show Dividers", false)
		assert(node() == "Feral Combat" and headsShown() == "" and #cells() == 7, tostring(node()))
		tick_("Show Dividers", true)
		S.order("type") row("offensive") assert(headsShown() == "Casts,Buffs", headsShown()) S.order("tree")
		BOOK, GetSpellTabInfo, UnitClass, GetKnownSlotFromHighestRankSlot = was, tab, class, slots
		GetNumSpellTabs = function () return 3 end
		t.fire("SPELLS_CHANGED") tick(1)
		row("Fire")
	end)
	step("every class: each line is a card and a way there is, no card has a spell twice, and a level is one", function ()
		local kinds, ways = {}, {}
		for _, k in ipairs(J.SPELL_TYPES) do kinds[k.key] = true end
		for _, w in ipairs(J.SPELL_WAYS) do ways[w.key] = true end
		for _, at in ipairs({ { "WARRIOR", "Charge", 4, "utility.casts" }, { "WARRIOR", "Taunt", 10, "defensive.casts" }, { "PALADIN", "Holy Shock", 40, "offensive.casts healing.casts" }, { "HUNTER", "Wing Clip", 12, "utility.control" }, { "HUNTER", "Call Pet", 10, "pets.casts" }, { "PRIEST", "Shadowfiend", 66, "offensive.cooldowns utility.cooldowns" }, { "DEATHKNIGHT", "Death Grip", 55, "defensive.casts" }, { "DEATHKNIGHT", "Bone Shield", 55, "defensive.cooldowns" }, { "SHAMAN", "Bloodlust", 70, "offensive.cooldowns" }, { "MAGE", "Frost Nova", 10, "utility.control" }, { "WARLOCK", "Life Tap", 6, "utility.casts" }, { "DRUID", "Teleport: Moonglade", 10, "utility.casts" }, { "MAGE", "Berserking", nil, "offensive.cooldowns" } }) do
			local places, level = J.SpellPlaces(at[2], at[1])
			local said = {}
			for _, p in ipairs(places) do table.insert(said, p[1] .. "." .. p[2]) end
			assert(table.concat(said, " ") == at[4] and level == at[3], at[1] .. " " .. at[2] .. ": " .. table.concat(said, " ") .. " " .. tostring(level))
		end
		assert(J.SpellPlaces("Nothing of the kind", "MAGE") == nil and select(2, J.SpellPlaces("Homeland Flying", "MAGE")) == 60)
		local class, seen, levels, count = nil, nil, nil, 0
		for line in read(dir .. "/TofuSpellTypes.lua"):gmatch("[^\n]+") do
			if line:find("^\t[A-Z]+ = {$") then class, seen, levels = line, {}, {} end
			local kind, way, list = line:match('^\t\t%["(%l+)%.(%l+)"%] = "(.*)",$')
			if kind then
				assert(kinds[kind] and ways[way], line)
				for name, level in list:gmatch("([^|]+)=(%d+)") do
					assert(not seen[kind .. name], class .. name .. " twice on " .. kind)
					assert((levels[name] or level) == level, class .. name .. " has two levels")
					seen[kind .. name], levels[name], count = true, level, count + 1
				end
			end
		end
		assert(count == 647, count .. " places")
		assert(J.SpellForm("Claw", "DRUID") == "cat" and not J.SpellForm("Faerie Fire (Feral)", "DRUID") and not J.SpellForm("Track Humanoids", "HUNTER"))
	end)
	step("another sub-tab and closing put the buttons away", function ()
		J.OpenSection("stats") tick(0.5) assert(not visible())
		J.OpenSection("spells") tick(0.5) assert(visible() and node() == "Fire")
		J.frame:Hide() assert(not visible())
	end)

	step("combat: the key and the menu button show and hide them, pages turn, spells cast", function ()
		enter()
		click(key) tick(0.5)
		assert(visible() and J.frame:IsShown() and J.view.section == "spells" and not S.plate:IsShown() and not S.note():IsShown(), "the key in combat")
		assert(escape == JournalSpellsClose, "Escape isn't caught")
		row("General") tick(1)
		assert(node() == "General" and cast(cells("Standard")[1]) == "spell:101" and S.rail().selected == "General" and S.title():GetText() == "General", "a row picked in combat")
		click(head("Standard"))
		assert(#cells("Standard") == 0 and #cells("Riding") == 1, "folding in combat")
		click(head("Standard"))
		assert(#cells("Standard") == 1 and not S.organize():IsEnabled() and not S.boxes[2]:IsEnabled() and not S.boxes[3]:IsEnabled(), "Organize in combat")
		click(key) tick(0.5)
		assert(not visible() and not J.frame:IsShown() and not escape, "the key again in combat")
		click(S.over) tick(0.5)
		assert(visible() and J.frame:IsShown(), "the menu button")
		click(escape) tick(0.5)
		assert(not visible() and not J.frame:IsShown(), "Escape")
	end)
	step("combat: the covers put the buttons away before the Journal turns", function ()
		click(key) tick(0.5)
		J.frame.closeButton.over = nil
		local stats
		for _, top in ipairs(J.TopTabs()) do if top.key == "character" then stats = top end end
		assert(stats)
		local subs = S.covers[3]
		assert(subs:IsShown(), "no cover over the sub-tabs")
		local opened = false
		local clickTab = J.ClickTabUnderMouse
		J.ClickTabUnderMouse = function () opened = true J.OpenSection("talents") end
		click(subs) tick(0.5)
		J.ClickTabUnderMouse = clickTab
		assert(opened and not visible() and J.view.section == "talents")
		-- Back, and Forward from the page Back led to.
		click(key) tick(0.5)
		assert(visible() and S.covers[2]:IsShown() and S.covers[5]:IsShown(), "no cover over Back or Forward")
		click(S.covers[2]) tick(0.5)
		assert(not visible() and J.view.section == "talents", "Back in combat: " .. J.view.section)
		J.OpenSection("spells") J.OpenSection("who") tick(0.5)
		click(key) tick(0.5)
		J.OpenSection("who") Journal.Back() tick(0.5)
		click(S.covers[5]) tick(0.5)
		assert(not visible() and J.view.section == "who", "Forward in combat: " .. J.view.section)
		-- The Journal's other keys do the same.
		click(key) tick(0.5) assert(visible() and J.view.section == "spells")
		click(JournalTofuRedirect_who) tick(0.5)
		assert(not visible() and J.view.section == "who", "another key of the Journal")
		-- A sub-tab in combat can't show them: the page says what does.
		J.OpenSection("spells") tick(0.5)
		assert(not visible() and S.note():IsShown() and S.note():GetText():find("P|r", 1, true), "no word of the key")
		click(key) tick(0.5)
		assert(visible() and J.frame:IsShown() and not S.note():IsShown(), "the key on that page")
	end)
	step("combat: the Journal's own keys put the buttons away too", function ()
		leave() tick(2)
		local keys = { J = "JOURNAL_TOGGLE", T = "JOURNAL_LORE", C = "JOURNAL_TAB_CHARACTER", X = "JOURNAL_SPELLS" }
		local order, bound, oldKey, oldSet = { "HEADER_JOURNAL", "JOURNAL_TOGGLE", "JOURNAL_LORE", "JOURNAL_TAB_CHARACTER", "JOURNAL_SPELLS", "JOURNAL_PETS" }, {}, GetBindingKey, SetOverrideBinding
		GetNumBindings = function () return #order end
		GetBinding = function (i) return order[i] end
		GetBindingKey = function (a) for k, v in pairs(keys) do if v == a then return k end end return oldKey(a) end
		SetOverrideBinding = function (_, _, k, action) bound[k] = _G[action:match("^CLICK (.+):LeftButton$")] end
		t.fire("UPDATE_BINDINGS") tick(1)
		assert(bound.J and bound.T and bound.C and bound.X and bound.P == key, "a key isn't bound")
		if not J.frame:IsShown() then click(key) tick(0.5) end
		J.OpenSection("spells") tick(0.5)
		enter()
		assert(visible())
		click(bound.T) tick(0.5)
		assert(not visible() and J.frame:IsShown() and J.view.section == "explore", "Exploration's key")
		click(bound.T) tick(0.5) assert(not J.frame:IsShown(), "Exploration's key again")
		click(bound.X) tick(0.5) assert(visible() and J.view.section == "spells", "Spells' own key")
		click(bound.C) tick(0.5) assert(not visible() and not J.frame:IsShown(), "Character's key on one of its pages")
		click(key) tick(0.5) assert(visible())
		click(bound.J) tick(0.5) assert(not visible() and not J.frame:IsShown(), "the Journal's key")
		GetNumBindings, GetBinding, GetBindingKey, SetOverrideBinding = nil, nil, oldKey, oldSet
		click(key) tick(0.5)
	end)
	step("combat: a page taken away leaves a plate, and the end of combat tidies up", function ()
		J.frame:Hide() tick(0.5)
		assert(visible() and S.plate:IsShown(), "no plate")
		BOOK[1][1] = "Learned"
		t.fire("SPELLS_CHANGED") tick(1)
		leave() tick(1)
		assert(not visible() and not S.plate:IsShown() and not escape and not S.covers[1]:IsShown(), "something is left")
		click(key) tick(0.5)
		row("General")
		assert(cells("Standard")[1].spell.name == "Learned", "what was learned in combat")
		enter()
		assert(escape == JournalSpellsClose and visible(), "combat starts with the page open")
		leave() tick(0.5)
		assert(visible() and not escape)
	end)
	step("Stock clicks the game's own menu button", function ()
		assert(S.stock:IsShown())
		assert(cast(S.stock) == "click:SpellbookMicroButton", tostring(clicked[1]))
		assert(not visible() and not J.frame:IsShown())
	end)
	step("the pet goes", function ()
		PET = nil
		click(key) t.fire("UNIT_PET", "player") tick(1)
		assert(names() == "General,Fire,Frost", names())
	end)
	local function bound() local o = {} for _, c in ipairs(J.ClickCast.List()) do table.insert(o, c.key .. "=" .. c.e.name .. (c.e.rank and "/" .. c.e.rank or "")) end return table.concat(o, ",") end
	local held = {}
	IsShiftKeyDown, IsControlKeyDown, IsAltKeyDown = function () return held.shift end, function () return held.ctrl end, function () return held.alt end
	IsHelpfulSpell = function (slot, book) return at(slot, book)[1]:find("^Frost") and 1 or nil end
	IsHarmfulSpell = function (slot, book) return at(slot, book)[1] == "Fireball" and 1 or nil end
	local function registered(b) return table.concat(b.__clicks, ",") end
	step("Bind: three columns and the panel, a click with any button binds and casts nothing", function ()
		row("Frost")
		local first = cells()
		assert(#first[1]:GetParent().cells == 5 and S.lines()[1]:GetWidth() == 911 and not S.bindPane():IsShown(), "Cast has five columns")
		assert(registered(first[1]) == "LeftButtonUp,RightButtonUp", registered(first[1]))
		assert(cast(first[1]):find("^spell:"), "Cast casts")
		S.mode("bind") tick(0.5)
		assert(S.bindPane():IsVisible() and S.lines()[1]:GetWidth() == 549 and node() == "Frost", "the panel")
		for _, line in ipairs(S.lines()) do if line.cells then assert(not (line.cells[4] and line.cells[4]:IsShown()), "a fourth column") end end
		local c = cells()
		assert(#c == FROST and registered(c[1]) == "AnyUp", #c .. registered(c[1]))
		for _, what in ipairs({ "type1", "type2", "spell1", "macrotext1", "slot" }) do assert(c[1]:GetAttribute(what) == nil, what) end
		held = { shift = true, alt = true }
		assert(not cast(c[1], "Button5"), "a bound click casts")
		held = {}
		assert(not cast(c[1], "RightButton"))
		assert(bound() == "help:2=Frost 1,help:alt-shift-5=Frost 1", bound())
		assert(c[1].clicks:GetText() == "Right, Alt-Shift-Button 5" or c[1].clicks:GetText() == "2 clicks", c[1].clicks:GetText())
		assert(c[1].clicks:IsShown() and not c[1].sub:IsShown() and not c[2].clicks:IsShown() and c[2].sub:IsShown())
		cast(c[1], "Button9")
		assert(#J.ClickCast.List() == 2, "a button that can't be bound")
		local drag = c[1].__wrap.OnDragStart
		assert(run(drag[2], c[1], drag[1]) == false, "a spell is dragged in Bind")
		c[1].__scripts.OnEnter(c[1])
		row("General")
		assert(not cast(cells("Racials")[1], "RightButton") and #J.ClickCast.List() == 2, "a passive is bound")
		cells("Racials")[1].__scripts.OnEnter(cells("Racials")[1])
	end)
	step("Bind: friendly and hostile on one click, the newest of a kind stays, and the rank goes by Every Rank", function ()
		row("Fire/offensive")
		cast(cells()[1], "RightButton")
		assert(bound() == "harm:2=Fireball,help:2=Frost 1,help:alt-shift-5=Frost 1", bound())
		row("Frost") cast(cells()[2], "RightButton")
		assert(bound() == "harm:2=Fireball,help:2=Frost 2,help:alt-shift-5=Frost 1", bound())
		tick_("Every Rank", true)
		row("Fire/offensive")
		local c = cells()
		assert(#c == 3 and c[3].clicks:IsShown() and not c[1].clicks:IsShown(), "a click without a rank is the highest rank's")
		held = { ctrl = true } cast(c[1], "LeftButton") held = {}
		assert(bound():find("harm:ctrl-1=Fireball/Rank 1", 1, true) and c[1].clicks:GetText() == "Ctrl-Left", bound())
		tick_("Every Rank", false)
		row("General") cast(cells("Standard")[1], "MiddleButton")
		assert(bound():find("any:3=", 1, true), "neither kind is for every unit: " .. bound())
	end)
	step("the panel: Remove, the other actions, a macro, and the check boxes", function ()
		local pane = S.bindPane()
		tick(0.5) -- for tools/layout_test.py, here and below
		assert(pane.rows.used == 5 and pane.removes.used == 5, pane.rows.used)
		for i = 1, pane.removes.used do if pane.removes.items[i].key == "harm:ctrl-1" then click(pane.removes.items[i]) break end end
		assert(not bound():find("ctrl-1", 1, true) and pane.rows.used == 4, bound())
		assert(not pane.assign:IsEnabled())
		local function action(key) for _, b in ipairs(t.frames) do if rawget(b, "__parent") == pane.actions and rawget(b, "key") == key then return click(b) end end error("no action " .. key) end
		action("target")
		assert(pane.assign:IsEnabled() and pane.assign:GetText() == "Click here to bind Target", pane.assign:GetText())
		action("target") assert(not pane.assign:IsEnabled(), "picked twice")
		action("focus") tick(0.5)
		held = { shift = true } click(pane.assign, "LeftButton") held = {}
		assert(bound():find("any:shift-1=Focus", 1, true) and not pane.assign:IsEnabled(), bound())
		GetNumMacros = function () return 1, 1 end
		GetMacroInfo = function (i) return ({ [1] = "Mount", [37] = "Heal Me Right Now" })[i], "m" .. i, "" end
		local menu
		local old = EasyMenu
		EasyMenu = function (items) menu = items end
		click(pane.macro)
		assert(#menu == 2 and menu[1].menuList[1].text == "Heal Me Right Now" and menu[2].menuList[1].text == "Mount", "the macros")
		menu[1].menuList[1].func() tick(0.5)
		EasyMenu = old
		click(pane.assign, "Button4")
		assert(bound():find("any:4=Heal Me Right Now", 1, true), bound())
		row("Frost") tick(0.5)
		assert(pane.boxes[1]:GetChecked() and not pane.boxes[2]:GetChecked(), "how the boxes start")
		pane.boxes[2]:SetChecked(1) click(pane.boxes[2])
		assert(J.ClickCast.Option("blizzard"))
		pane.boxes[2]:SetChecked(nil) click(pane.boxes[2])
		assert(not J.ClickCast.Option("blizzard"))
	end)
	step("Bind goes back to Cast when combat starts, when it is picked, and when the Journal closes", function ()
		row("Frost")
		enter() tick(0.5)
		assert(visible() and not S.bindPane():IsShown() and #cells()[1]:GetParent().cells == 5 and cells()[4]:GetParent() == cells()[1]:GetParent(), "combat")
		assert(cast(cells()[1]):find("^spell:") and cells()[1].sub:IsShown() and not cells()[1].clicks:IsShown(), "it casts in combat")
		row("Fire") assert(node() == "Fire")
		S.mode("bind") tick(0.5)
		assert(not S.bindPane():IsShown(), "the switch in combat")
		row("Frost") leave() tick(0.5)
		assert(not S.bindPane():IsShown() and registered(cells()[1]) == "LeftButtonUp,RightButtonUp")
		S.mode("bind") tick(0.5) S.mode("cast") tick(0.5)
		assert(not S.bindPane():IsShown() and S.lines()[1]:GetWidth() == 911 and cast(cells()[1]):find("^spell:"))
		S.mode("bind") tick(0.5)
		local was = bound()
		J.frame:Hide() tick(0.5) click(key) tick(0.5)
		assert(visible() and not S.bindPane():IsShown() and S.lines()[1]:GetWidth() == 911, "after closing")
		assert(bound() == was and was ~= "", "the clicks are the player's own")
	end)
	if t.errors() > 0 then error(t.errors() .. " error(s)") end
	print("spells test OK")
end

assert(load(source, "=smoke"))()

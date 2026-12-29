-- The Spells page (TofuSpells.lua) on the smoke test's stand-in for the game, with the client's rule for secure frames: in combat nothing but a snippet run by the player's own click may show, hide, move, or change one. Checks what each button casts, pages and search, every rank, the pet, the key, the menu button, and Escape in combat, the covers, a page taken away in combat, and spells learned in combat. Run: lua tools/spells_test.lua addon/Journal (Lua 5.3 or later); expected: spells test OK.
local dir = arg and arg[1] or "addon/Journal"
arg = { dir }
local function read(path) local f = assert(io.open(path)) local s = f:read("*a") f:close() return s end
local source = read("tools/addon_smoke_test.lua")
local function cut(from, to) local a, b = source:find(from, 1, true) assert(a and not source:find(from, b + 1, true), "addon_smoke_test.lua no longer has once: " .. from) source = source:sub(1, a - 1) .. to .. source:sub(b + 1) end
cut('math.atan2 = math.atan2 or', 'SECURE(methods, function () return CreateFrame end, function (f) CreateFrame = f end)\nmath.atan2 = math.atan2 or')
local first = assert(source:find('\nstep("raids tab', 1, true), "addon_smoke_test.lua no longer has its raids step")
source = source:sub(1, first) .. "\nCHECK({ step = step, tick = tick, textShown = textShown, fire = fire, errors = function () return errors end })\n"
date = date or os.date

-----------------------------------------
-- the client's secure frames

local combat, inSnippet = false, false
local escape -- the button Escape is bound to
local under -- what is under the mouse
local clicked = {}
local function locked(f) return combat and not inSnippet and rawget(f, "__secure") end
local snippets = {}
local function run(code, self, owner)
	local fn = snippets[code]
	if not fn then
		fn = assert(load("local self, owner = ... " .. code, "=snippet", "t", { PlayerInCombat = function () return combat end }))
		snippets[code] = fn
	end
	local was = inSnippet
	inSnippet = true
	local out = table.pack(pcall(fn, self, owner))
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
	function methods:GetFrameRef(label) return assert(self.__refs[label], "no frame " .. label) end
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
for i = 1, 3 do BOOK[i] = { "General " .. i, "", i == 2, 100 + i } end
local FROST = 70 -- more than a page
for r = 1, 3 do table.insert(BOOK, { "Fireball", "Rank " .. r, false, 200 + r }) end
table.insert(BOOK, { "Cooking", "Grand Master", false, nil })
for i = 1, FROST do table.insert(BOOK, { "Frost " .. i, "Rank 1", false, 300 + i }) end
local PET = { { "Growl", "Rank 2", false, 900 }, { "Tough", "", true, 901 } }
local every = false

function CHECK(t)
	local J, tick, step = Journal, t.tick, t.step
	local S, root = J.Spells, J.SpellsRoot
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
	local function cells(page)
		local out = {}
		for _, b in ipairs(page.cells) do if b:IsShown() then table.insert(out, b) end end
		return out
	end
	local function shownPage() for i, p in ipairs(S.pages) do if p:IsShown() then return i end end end
	local function visible() return root:IsShown() and true or false end
	local function names() local o = {} for _, tab in ipairs(S.tabs) do if tab:IsShown() then table.insert(o, tab.key) end end return table.concat(o, ",") end
	local function cast(b, button) clicked = {} click(b, button) return clicked[1] end
	local function enter() t.fire("PLAYER_REGEN_DISABLED") combat = true InCombatLockdown = function () return combat end end
	local function leave() combat = false t.fire("PLAYER_REGEN_ENABLED") end
	InCombatLockdown = function () return combat end

	step("the key opens the page: schools, what each button casts, the pet", function ()
		J.frame:Hide()
		t.fire("SPELLS_CHANGED")
		click(key) tick(0.5)
		assert(J.frame:IsShown() and J.view.section == "spells" and visible(), "the page")
		assert(names() == "General,Fire,Frost,Frost 2,Pet", names())
		assert(shownPage() == 1)
		local c = cells(S.pages[1])
		assert(#c == 3 and c[3].spell.name == "General 2" and not cast(c[3]), "the passive one isn't last, or casts")
		assert(cast(c[1]) == "spell:101", clicked[1])
		click(S.tabs[2]) assert(shownPage() == 2)
		c = cells(S.pages[2])
		assert(#c == 2 and cast(c[1]) == "spell:203", "the highest rank: " .. tostring(clicked[1]))
		assert(cast(c[2]) == "spell:Cooking(Grand Master)", "a spell without an ID: " .. tostring(clicked[1]))
		assert(c[1]:GetAttribute("shift-type1") == "")
		local drag = c[1].__wrap.OnDragStart
		local a, b, slot, book = run(drag[2], c[1], drag[1])
		assert(a == "clear" and b == "spell" and slot == 6 and book == "spell", "dragging")
		click(S.tabs[5])
		c = cells(S.pages[5])
		assert(cast(c[1]) == "macro:/cast Growl" and cast(c[1], "RightButton") == "macro:/petautocasttoggle Growl", "the pet: " .. tostring(clicked[1]))
		click(key) tick(0.5)
		assert(not J.frame:IsShown() and not visible(), "the key again")
	end)
	step("search, and every rank", function ()
		click(key) tick(0.5)
		click(S.tabs[1])
		S.search():SetText("frost 6") tick(1)
		assert(S.pages.found:IsShown() and not shownPage() and #cells(S.pages.found) == 11, "found " .. #cells(S.pages.found))
		click(S.tabs[2]) tick(1)
		assert(shownPage() == 2 and not S.pages.found:IsShown() and S.search():GetText() == "", "a school after a search")
		every = true
		t.fire("SPELLS_CHANGED") tick(1)
		assert(#cells(S.pages[2]) == 4, "every rank: " .. #cells(S.pages[2]))
		every = false
		t.fire("SPELLS_CHANGED") tick(1)
	end)
	step("another sub-tab and closing put the buttons away", function ()
		J.OpenSection("stats") tick(0.5) assert(not visible())
		J.OpenSection("spells") tick(0.5) assert(visible() and shownPage() == 2)
		J.frame:Hide() assert(not visible())
	end)

	step("combat: the key and the menu button show and hide them, pages turn, spells cast", function ()
		enter()
		click(key) tick(0.5)
		assert(visible() and J.frame:IsShown() and J.view.section == "spells" and not S.plate:IsShown() and not S.note():IsShown(), "the key in combat")
		assert(escape == JournalSpellsClose, "Escape isn't caught")
		click(S.tabs[1]) tick(1)
		assert(shownPage() == 1 and cast(cells(S.pages[1])[1]) == "spell:101", "a page turned in combat")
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
		assert(cells(S.pages[1])[1].spell.name == "Learned", "what was learned in combat")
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
		assert(names() == "General,Fire,Frost,Frost 2", names())
	end)
	if t.errors() > 0 then error(t.errors() .. " error(s)") end
	print("spells test OK")
end

assert(load(source, "=smoke"))()

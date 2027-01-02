--[[ mod-forever-journal, Tofu Worldview fork: the Spellbook page (Character tab, claude/cj/character.md): the spellbook on core's sidebar with Organize, its spells as icons under cards that fold, cast by a click also in combat (Chris, 2026-12-29). The client's own data and TofuSpellTypes.lua; no server side. A switch under the search changes from Cast to Bind, where a click on a spell binds that click to it for unit frames (TofuClickCast.lua) and casts nothing.

Why it is built this way: only a secure button may cast, a secure button locks every frame it sits in or hangs on while in combat, and in combat only the player's own press of a secure button can show, hide, or move one. So:
  - root, with all spell buttons, stands on UIParent and is placed by numbers over the Journal's page, never anchored to it. Out of combat it shows and hides with the page (sync).
  - The page is a list of lines, a card's head or a row of spells, each a secure frame in root. LAYOUT, a snippet of the game's secure code, puts the picked row's lines under each other from the one scrolled to. It runs the same way in and out of combat: after a pick, a fold, or a scroll.
  - The sidebar is core's and part of the Journal. In combat secure buttons lie over its rows; its branches stay as they are until combat ends.
  - In combat the spellbook key and the menu bar's button show and hide root: they run J.SPELLS_TOGGLE before the Journal follows (J.PressSpells). The Journal's other keys run J.SPELLS_HIDE (TofuRedirect.lua).
  - In combat secure covers lie over what leaves the page (the close button, Back, Forward, Stock, both rows of tabs), and Escape goes to the close cover. Each puts root away first, then does what is under it.
  - Anything else that takes the page away in combat, such as a chat command, leaves root on the screen with a plate behind it that says how to close it, until combat ends.
  - Lines get their spells out of combat only; what is learned in combat waits for its end, and so do search, Organize, the check boxes, and the switch.
  - Bind has fewer columns and a panel of the Journal's own at the right. When combat starts the page goes back to Cast, at the last moment before the game locks the buttons. ]]

local J = Journal

local COLUMNS, CELL_WIDTH, CELL_HEIGHT = 5, 181, 38
local HEAD_HEIGHT, CARD_GAP = 24, 8
local LEFT, TOP = J.RAIL_WIDE + 10, 32 -- where the cards start
local WIDTH = COLUMNS * CELL_WIDTH + 6
local BIND_COLUMNS, BIND_GAP = 3, 26 -- in Bind, and the room for the arrows between the cards and the panel
local BOX_GAP = 14 -- before each check box over the cards
local LATER = 20 -- seconds after login until the buttons are made, so that the key works in a first fight too

local root = CreateFrame("Frame", "JournalSpells", UIParent, "SecureHandlerShowHideTemplate")
root:SetFrameStrata("DIALOG")
root:Hide()
root:SetAttribute("lines", 0)
root:SetAttribute("from", 0)
root:SetAttribute("room", 480)
root:SetAttribute("_onshow", [[ if PlayerInCombat() then self:SetBindingClick(true, "ESCAPE", "JournalSpellsClose") end ]])
root:SetAttribute("_onhide", [[ self:ClearBindings() ]])
J.SpellsRoot = root

J.SPELLS_HIDE = [[ self:GetFrameRef("root"):Hide() ]]
J.SPELLS_TOGGLE = [[ local root = self:GetFrameRef("root") if root:IsShown() then root:Hide() else root:Show() end ]]
-- Needs a local root before it. node: the row picked in the sidebar; from: how many of its lines are scrolled past; room: the height for them.
local LAYOUT = ([[
	local node, from, room, count = root:GetAttribute("node"), root:GetAttribute("from") or 0, root:GetAttribute("room"), root:GetAttribute("lines")
	local tail, most = 0, 0
	for i = count, 1, -1 do
		local line = root:GetFrameRef("line" .. i)
		local head, folded = line:GetAttribute("head"), root:GetAttribute("fold" .. line:GetAttribute("card"))
		local on = (line:GetAttribute("top") == node or line:GetAttribute("mid") == node or line:GetAttribute("sub") == node) and (head or not folded) and true or false
		line:SetAttribute("listed", on)
		if on then
			local takes = line:GetAttribute("tall") + (head and folded and GAP or 0)
			line:SetAttribute("takes", takes)
			tail = tail + takes
			if tail > room then most = most + 1 end
		end
	end
	from = math.max(0, math.min(from, most))
	root:SetAttribute("from", from)
	local n, y, more = 0, 0, false
	for i = 1, count do
		local line = root:GetFrameRef("line" .. i)
		local show = false
		if line:GetAttribute("listed") then
			n = n + 1
			local tall = line:GetAttribute("takes")
			if n > from and not more then
				if y + tall > room + 1 then more = true else
					show = true
					line:ClearAllPoints()
					line:SetPoint("TOPLEFT", root, "TOPLEFT", LEFT, -TOP - y)
					y = y + tall
				end
			end
		end
		if show then line:Show() else line:Hide() end
	end
	if from > 0 then root:GetFrameRef("up"):Show() else root:GetFrameRef("up"):Hide() end
	if more then root:GetFrameRef("down"):Show() else root:GetFrameRef("down"):Hide() end
]]):gsub("LEFT, %-TOP", LEFT .. ", -" .. TOP):gsub("GAP", CARD_GAP)
local OF_ROOT = [[ local root = self:GetFrameRef("root") ]]
local PICK = OF_ROOT .. [[ root:SetAttribute("node", self:GetAttribute("node")) root:SetAttribute("from", 0) ]] .. LAYOUT
local FOLD = OF_ROOT .. [[ local fold = "fold" .. self:GetAttribute("card") root:SetAttribute(fold, not root:GetAttribute(fold)) ]] .. LAYOUT
local SCROLL = OF_ROOT .. [[ root:SetAttribute("from", root:GetAttribute("from") + (self:GetAttribute("step") or -delta)) ]] .. LAYOUT
local DRAG = [[ local slot = self:GetAttribute("slot") if not slot then return false end return "clear", "spell", slot, self:GetAttribute("book") ]]

local panel, side, search, organize, rail, org, note, title, hint
local switch, bindPane
local bind = false -- Bind mode, until the Journal closes or combat starts
local boxes = {} -- the check boxes over the cards, from the left
local lines, heads, bars, rows, picks, covers = {}, {}, {}, {}, {}, {}
local sync
local dirty, spells, cards, text = true, {}, {}, "" -- cards: by number, what each line's card is; text: what is searched for

local function saved()
	JournalCharDB.spells = JournalCharDB.spells or {}
	local s = JournalCharDB.spells
	s.folds = s.folds or {} -- the cards folded, by "<row>/<card>"
	-- Two choices that stay when the Journal closes (CoreReset.lua, KEEP; Chris, 2026-12-31): plain, no cards, and basics, the basic passives are listed.
	return s
end

local function columns() return bind and BIND_COLUMNS or COLUMNS end
local function wide() return columns() * CELL_WIDTH + 6 end

-----------------------------------------
-- what the character knows

local function readSpell(slot, book)
	local name, rank = GetSpellName(slot, book)
	if not name then return nil end
	return { name = name, rank = rank or "", slot = slot, book = book, icon = GetSpellTexture(slot, book), passive = IsPassiveSpell(slot, book) and true or false,
		id = tonumber((GetSpellLink(slot, book) or ""):match("spell:(%d+)")) }
end

local GROUPS = { -- the cards of General
	standard = { order = 1, name = "Standard", icon = "Interface\\Icons\\Ability_MeleeDamage" }, professions = { order = 2, name = "Professions", icon = "Interface\\Icons\\Trade_BlackSmithing" },
	riding = { order = 3, name = "Riding", icon = "Interface\\Icons\\Ability_Mount_RidingHorse" }, racials = { order = 4, name = "Racials", icon = "Interface\\Icons\\Achievement_Character_Human_Male" },
	other = { order = 5, name = "Other", icon = "Interface\\Icons\\INV_Misc_Book_09" }, basic = { order = 6, name = "Basic Passives", icon = "Interface\\Icons\\INV_Misc_Book_11", tip = "Weapon skills, armor types, languages, and the like." },
}
local TYPES = {}
for i, kind in ipairs(J.SPELL_TYPES) do TYPES[kind.key] = J.Derive(kind, { order = i }) end
local WAYS = {}
for i, way in ipairs(J.SPELL_WAYS) do WAYS[way.key] = J.Derive(way, { order = i }) end
local FORMS, PET = J.SPELL_FORMS, 90 -- PET: the place of the pet's row

-- The status buffs of challenges and Progression (mod-challenge-modes, ChallengeStatusBuff, and Oathfallen). They are auras, not spells the character knows, so they stand on General's card Other only while the character has them (Chris, 2026-12-30).
local STATUS = { [900080] = true, [900081] = true, [900082] = true, [900083] = true, [900084] = true }

-- run(name, icon, spell, index, filter) for each of them on the character; a true answer ends it.
local function eachStatus(run)
	for _, filter in ipairs({ "HELPFUL", "HARMFUL" }) do
		for i = 1, 40 do
			local name, _, icon, _, _, _, _, _, _, _, spell = UnitAura("player", i, filter)
			if not name then break end
			if STATUS[spell] and run(name, icon, spell, i, filter) then return end
		end
	end
end

local function statusKey()
	local ids = {}
	eachStatus(function (_, _, spell) table.insert(ids, spell) end)
	table.sort(ids)
	return table.concat(ids, ",")
end

-- Spells the page leaves out: Summon Friend, which every character knows, needs Refer-A-Friend (Chris, 2026-12-31).
local LEFT_OUT = { [45927] = true }

-- The basic passives (Chris, 2026-12-31), listed only while Hide Basic Passives is off. BASIC are spells of the book. The others the game leaves out of it: weapon skills, armor types, and languages are known from its Skills list (BASIC_SKILLS, by the name there), and the switches from the number of specializations. All of these have fixed, the line under their name, in place of a slot; one with a macro can be clicked.
local BASIC = { [81] = true, [107] = true, [674] = true, [3127] = true, [18848] = true } -- Dodge, Block, Dual Wield, Parry, Spirit Weapons
local BASIC_SKILLS = {}
for kind, list in pairs({
	["Weapon skill"] = { Axes = 196, ["Two-Handed Axes"] = 197, Bows = 264, Crossbows = 5011, Daggers = 1180, Defense = 204, ["Fist Weapons"] = 15590, Guns = 266, Maces = 198, ["Two-Handed Maces"] = 199, Polearms = 200, Staves = 227, Swords = 201, ["Two-Handed Swords"] = 202, Thrown = 2567, Unarmed = 203, Wands = 5009 },
	["Armor type"] = { Cloth = 9078, Leather = 9077, Mail = 8737, ["Plate Mail"] = 750, Shield = 9116 },
	Language = { ["Language: Common"] = 668, ["Language: Orcish"] = 669, ["Language: Taurahe"] = 670, ["Language: Darnassian"] = 671, ["Language: Dwarven"] = 672, ["Language: Thalassian"] = 813, ["Language: Draconic"] = 814, ["Language: Demon Tongue"] = 815, ["Language: Titan"] = 816, ["Language: Gnomish"] = 7340, ["Language: Troll"] = 7341, ["Language: Gutterspeak"] = 17737, ["Language: Draenei"] = 29932 },
}) do for name, spell in pairs(list) do BASIC_SKILLS[name] = { spell, kind } end end
local SWITCHES = { { 63645, "/usetalents 1" }, { 63644, "/usetalents 2" } } -- the game's own command; the spells themselves can't be cast from a button

local skills -- as last read: the game's Skills window is left alone while it is open (TofuSkills.lua)
local function eachBasic(run)
	local function add(spell, fixed, macro)
		local name, _, icon = GetSpellInfo(spell)
		if name then run({ name = name, rank = "", icon = icon, id = spell, fixed = fixed, macro = macro, passive = not macro, basic = true }) end
	end
	if (GetNumTalentGroups(false, false) or 1) > 1 then for _, s in ipairs(SWITCHES) do add(s[1], "Specialization", s[2]) end end
	if not skills or not (SkillFrame and SkillFrame:IsVisible()) then skills = J.ReadSkills() end
	for _, group in ipairs(skills) do
		for _, skill in ipairs(group.skills) do
			local s = BASIC_SKILLS[skill.name]
			if s then add(s[1], s[2]) end
		end
	end
end

-- Every spell of the character and its pet, with its school, what it is for (kind), how it works (way), and the level it is first learned at. One that stands on two cards is in the list twice, and both have the same one.
local function readBook()
	local all, out, class = GetCVarBool("ShowAllSpellRanks"), {}, select(2, UnitClass("player"))
	local function add(s, order, name, icon)
		if not s or LEFT_OUT[s.id] or BASIC[s.id] and not saved().basics then return end
		s.school, s.schoolOrder, s.schoolIcon, s.at, s.one = name, order, icon, #out, s
		local places
		if order == PET then places = { { "other", s.passive and "passives" or "casts" } } else places, s.level = J.SpellPlaces(s.name, class) end
		if order ~= PET then s.form = J.SpellForm(s.name, class) end
		if order == 1 then
			s.group = J.GeneralGroup(s.name, s.rank)
			if s.status then s.group, places = "other", { { "other", "buffs" } } end
			if s.basic or BASIC[s.id] then s.group = "basic" end
			if s.group == "racials" then s.level = s.level or 1 end
		end
		for _, place in ipairs(places or { { "other", s.passive and "passives" or "other" } }) do table.insert(out, J.Derive(s, { kind = place[1], way = place[2] })) end
	end
	for i = 1, GetNumSpellTabs() or 0 do
		local name, icon, offset, count, topOffset, topCount = GetSpellTabInfo(i)
		if not all then offset, count = topOffset, topCount end
		for n = 1, count or 0 do
			local slot = offset + n
			add(readSpell(all and slot or GetKnownSlotFromHighestRankSlot(slot), BOOKTYPE_SPELL), i, name, icon)
		end
		if i == 1 then
			eachStatus(function (buff, art, spell) add({ name = buff, rank = "", icon = art, passive = true, status = true, fixed = "Buff", id = spell }, i, name, icon) end)
			if saved().basics then eachBasic(function (s) add(s, i, name, icon) end) end
		end
	end
	local count, token = HasPetSpells()
	for slot = 1, count or 0 do add(readSpell(slot, BOOKTYPE_PET), PET, _G["PET_TYPE_" .. (token or "")] or "Pet", "Interface\\Icons\\Ability_Hunter_BeastCall") end
	local top = {} -- the book has a spell's ranks from the lowest up
	for _, s in ipairs(out) do top[s.name] = s.one end
	for _, s in ipairs(out) do s.one.highest = top[s.name] == s.one end
	return out
end

-- The ways Organize divides them. top(s): the sidebar's row; card(s): the card it stands on there. inner: the cards are rows of the sidebar too, and what a druid can use in one form alone stands under that form, with cards of its own. The pet's spells are a row of their own in every order.
local function bySchool(s) return { id = s.school, name = s.school, order = s.schoolOrder, icon = s.schoolIcon } end
local function byKind(s) local k = TYPES[s.kind] return { id = k.key, name = k.name, order = k.order, icon = k.icon, tip = k.tip } end
local function byWay(s) local w = WAYS[s.way] return { id = w.key, name = w.name, order = w.order, icon = w.icon, tip = w.tip } end
local function byGroup(s) local g = GROUPS[s.group] return { id = s.group, name = g.name, order = g.order, icon = g.icon, tip = g.tip } end
local function byLevel(s)
	local ten = s.level and math.floor((s.level - 1) / 10)
	return { id = "L" .. (ten or "x"), name = ten and "Levels " .. ten * 10 + 1 .. " to " .. ten * 10 + 10 or "No level", order = ten or 80, icon = "Interface\\Icons\\INV_Misc_Book_07", tip = not ten and "Learned from a profession, a quest, an item, or this server." or nil }
end
local ORDERS = {
	{ key = "tree", name = "By talent tree", tip = "As in the game's own spellbook, and under each tree what its spells are for.", top = bySchool, card = function (s) return s.group and byGroup(s) or byKind(s) end, inner = true },
	{ key = "type", name = "By type", tip = "What each spell is for and how it works, over all your trees. A few stand on two cards.", top = byKind, card = byWay },
	{ key = "level", name = "By level", tip = "The level at which its first rank is learned.", top = byLevel, card = byKind },
}
for _, o in ipairs(ORDERS) do
	local top, card = o.top, o.card
	function o.top(s) return s.schoolOrder == PET and bySchool(s) or top(s) end
	function o.card(s) return s.schoolOrder == PET and byWay(s) or card(s) end
	function o.path(s)
		local first, last = o.top(s), o.card(s)
		if not o.inner or saved().plain then return { first } end
		local form = s.form and J.Derive(FORMS[s.form], { id = first.id .. "/" .. s.form, order = 100 + FORMS[s.form].order }) -- after the tree's own cards
		last = J.Derive(last, { id = (form or first).id .. "/" .. last.id })
		if form then return { first, form, last } end
		return { first, last }
	end
end

local function orderNow() for _, o in ipairs(ORDERS) do if o.key == org.Order() then return o end end end

-----------------------------------------
-- the buttons

local eachShownCell -- eachShownCell(run): every spell button on the screen

-- What can be bound to a click: no passive, and nothing the book doesn't have.
local function canBind(s) return not s.passive and not s.fixed end

local function clicksOf(s) return canBind(s) and J.ClickCast.ClicksOf(s.name, s.rank, s.highest) or {} end

local function cellTip(self)
	if not self.spell then return end
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	local s = self.spell
	if s.status then -- as on the buff bar, where Oathbound and Oathkeeper get their lists (TofuChallenges.lua)
		eachStatus(function (_, _, spell, index, filter)
			if spell ~= s.id then return end
			GameTooltip:SetUnitAura("player", index, filter)
			return true
		end)
	elseif s.fixed then
		GameTooltip:SetHyperlink("spell:" .. s.id)
	else
		GameTooltip:SetSpell(s.slot, s.book)
	end
	if bind then
		for _, click in ipairs(clicksOf(s)) do GameTooltip:AddLine("Bound to " .. click, 0.4, 1, 0.4) end
		GameTooltip:AddLine(canBind(s) and "Click with any mouse button, and Shift, Ctrl, or Alt if you like, to bind that click." or "This can't be bound to a click.", 0.6, 0.8, 1, true)
	end
	GameTooltip:Show()
end

-- A click on a spell in Bind mode. With Every Rank on, the click keeps the rank; else it casts the highest one known.
local function bindClick(s, button)
	local click = J.ClickCast.ClickOf(button)
	if not (s and click and canBind(s)) or InCombatLockdown() then return end
	PlaySound("igMainMenuOptionCheckBoxOn")
	J.ClickCast.Bind(click, { kind = "spell", name = s.name, rank = GetCVarBool("ShowAllSpellRanks") and J.NonEmpty(s.rank) or nil, icon = s.icon }, J.ClickCast.SetOf(s.slot, s.book))
end

local function makeCell(line, i)
	local b = CreateFrame("Button", nil, line, "SecureActionButtonTemplate")
	b:SetSize(CELL_WIDTH - 4, CELL_HEIGHT - 4)
	b:SetPoint("TOPLEFT", line, "TOPLEFT", 4 + (i - 1) * CELL_WIDTH, -2)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b:RegisterForDrag("LeftButton")
	b:SetAttribute("checkselfcast", true)
	b:SetAttribute("shift-type1", "") -- shift links the spell (below) and casts nothing
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetSize(30, 30)
	b.icon:SetPoint("LEFT", b, "LEFT", 2, 0)
	b.cooldown = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
	b.cooldown:SetAllPoints(b.icon)
	b.name = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	b.name:SetPoint("TOPLEFT", b.icon, "TOPRIGHT", 6, -3)
	b.name:SetSize(CELL_WIDTH - 46, 12)
	b.name:SetJustifyH("LEFT")
	b.sub = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	b.sub:SetPoint("TOPLEFT", b.name, "BOTTOMLEFT", 0, -1)
	b.sub:SetSize(CELL_WIDTH - 46, 12)
	b.sub:SetJustifyH("LEFT")
	b.clicks = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall") -- in Bind, in place of the line above
	b.clicks:SetPoint("TOPLEFT", b.name, "BOTTOMLEFT", 0, -1)
	b.clicks:SetSize(CELL_WIDTH - 46, 12)
	b.clicks:SetJustifyH("LEFT")
	b.clicks:SetTextColor(0.4, 1, 0.4)
	J.CreateHighlight(b)
	b:SetScript("OnEnter", cellTip)
	b:SetScript("OnLeave", function () GameTooltip:Hide() end)
	b:SetScript("PostClick", function (self, button)
		local s = self.spell
		if bind then bindClick(s, button) return end
		if not (s and IsModifiedClick("CHATLINK")) then return end
		if MacroFrame and MacroFrame:IsShown() then
			if not s.passive then ChatEdit_InsertLink(s.rank ~= "" and s.name .. "(" .. s.rank .. ")" or s.name) end -- own: the name goes into the open macro, not into the chat
			return
		end
		local link, trade
		if s.fixed then link = GetSpellLink(s.id) else link, trade = GetSpellLink(s.slot, s.book) end
		J.LinkInChat(trade or link)
	end)
	SecureHandlerWrapScript(b, "OnDragStart", root, DRAG)
	return b
end

local function drawCooldown(b)
	if b.spell.fixed then b.cooldown:Hide() return end
	local start, duration, enable = GetSpellCooldown(b.spell.slot, b.spell.book)
	if start then CooldownFrame_SetTimer(b.cooldown, start, duration, enable) end
end

local function drawCell(b)
	local s = b.spell
	local clicks = bind and clicksOf(s) or {}
	local said = table.concat(clicks, ", ")
	b.clicks:SetText(J.TextWidth(said) > CELL_WIDTH - 46 and #clicks > 1 and #clicks .. " clicks" or said) -- the hover has them all
	J.SetShown(b.clicks, #clicks > 0)
	J.SetShown(b.sub, #clicks == 0)
	if s.fixed then
		b.icon:SetTexture(s.icon)
		b.sub:SetText(s.fixed)
		drawCooldown(b)
		return
	end
	b.icon:SetTexture(GetSpellTexture(s.slot, s.book) or s.icon)
	local _, auto = GetSpellAutocast(s.slot, s.book)
	b.sub:SetText(auto and (s.rank ~= "" and s.rank .. ", autocast" or "Autocast") or s.passive and s.rank == "" and "Passive" or s.rank)
	drawCooldown(b)
end

-- Out of combat only: puts a spell on a button, or takes the button away.
local function setCell(b, s)
	b.spell = s
	J.SetShown(b, s ~= nil)
	if not s then return end
	local pet, cast = s.book == BOOKTYPE_PET, not s.passive and not bind
	if b.binds ~= bind then
		b.binds = bind
		if bind then b:RegisterForClicks("AnyUp") else b:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
	end
	local macro = s.macro or pet and "/cast " .. s.name
	b:SetAttribute("type1", cast and (macro and "macro" or "spell") or nil)
	b:SetAttribute("spell1", cast and not macro and (s.id or s.name .. "(" .. s.rank .. ")") or nil)
	b:SetAttribute("macrotext1", cast and macro or nil)
	b:SetAttribute("type2", cast and pet and "macro" or nil)
	b:SetAttribute("macrotext2", cast and pet and "/petautocasttoggle " .. s.name or nil)
	b:SetAttribute("slot", cast and s.slot or nil)
	b:SetAttribute("book", s.book)
	b.name:SetText(s.name)
	if s.passive then b.name:SetTextColor(0.6, 0.6, 0.6) else b.name:SetTextColor(1, 0.82, 0) end
	drawCell(b)
end

-- A card's head: a click folds the card, in combat too.
local function makeHead()
	local h = CreateFrame("Button", nil, root, "SecureHandlerClickTemplate")
	h:SetSize(WIDTH, HEAD_HEIGHT)
	h:SetAttribute("head", true)
	h:SetAttribute("_onclick", FOLD)
	SecureHandlerSetFrameRef(h, "root", root)
	local plate = h:CreateTexture(nil, "BACKGROUND")
	plate:SetAllPoints(h)
	plate:SetTexture(0.2, 0.15, 0.07, 0.95)
	local edge = h:CreateTexture(nil, "BORDER")
	edge:SetTexture(0.42, 0.36, 0.26, 1)
	edge:SetPoint("BOTTOMLEFT", h, "BOTTOMLEFT", 0, 0)
	edge:SetPoint("BOTTOMRIGHT", h, "BOTTOMRIGHT", 0, 0)
	edge:SetHeight(1)
	h.caret = h:CreateTexture(nil, "OVERLAY")
	h.caret:SetSize(J.CARET_SIZE, J.CARET_SIZE)
	h.caret:SetPoint("LEFT", h, "LEFT", 8, 0)
	h.name = h:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	h.name:SetPoint("LEFT", h.caret, "RIGHT", 6, 0)
	h.count = h:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	h.count:SetPoint("LEFT", h.name, "RIGHT", 8, 0)
	J.CreateHighlight(h)
	h:HookScript("OnClick", function (self)
		PlaySound("igMainMenuOptionCheckBoxOn")
		local card = cards[self.card]
		saved().folds[card.key] = root:GetAttribute("fold" .. self.card) and true or nil
		J.SetCaret(self.caret, not saved().folds[card.key])
		eachShownCell(drawCell)
	end)
	return h
end

-- The bar over a form's cards: core's blue one (J.CreateSectionBar) on a secure frame, and it doesn't fold.
local function makeBar()
	local bar = CreateFrame("Frame", nil, root, "SecureHandlerBaseTemplate")
	bar:SetSize(WIDTH, J.SECTION_BAR)
	J.CreateHeaderBand(bar)
	bar.name = bar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	bar.name:SetPoint("LEFT", bar, "LEFT", 10, 0)
	return bar
end

local function makeRow()
	local row = CreateFrame("Frame", nil, root, "SecureHandlerBaseTemplate")
	row:SetSize(WIDTH, CELL_HEIGHT)
	local under = row:CreateTexture(nil, "BACKGROUND")
	under:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
	under:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, 0)
	under:SetHeight(CELL_HEIGHT)
	under:SetTexture(0.09, 0.08, 0.06, 0.8)
	row.cells = {}
	return row
end

function eachShownCell(run)
	if not root:IsShown() then return end
	for _, line in ipairs(lines) do
		if line.cells and line:IsShown() then for _, b in ipairs(line.cells) do if b.spell and b:IsShown() then run(b) end end end
	end
end

-- Out of combat only.
local function layout() root:Execute("local root = self " .. LAYOUT) end

-----------------------------------------
-- filling

-- The row picked in the sidebar, or the search: its name over the cards, and how many spells it has.
local function drawTitle()
	if not title then return end
	local node, count, name, seen = root:GetAttribute("node"), 0, text ~= "" and "Search" or nil, {}
	for _, c in ipairs(cards) do
		if c.top == node or c.mid == node or c.key == node then
			for _, s in ipairs(c.spells) do
				if not seen[s.one] then seen[s.one], count = true, count + 1 end
			end
			name = name or (c.key == node and not saved().plain and (c.form or c.row) .. ": " .. c.name or c.mid and c.mid == node and c.row .. ": " .. c.form or c.row)
		end
	end
	title:SetText(name or "")
	title.count:SetText(count == 1 and "1 spell" or count .. " spells")
	-- The line of help stands at the right where the title and the check boxes leave it room.
	local used = 4 + J.TextWidth(name or "", GameFontNormalLarge) + 10 + J.TextWidth(title.count:GetText())
	for _, b in ipairs(boxes) do used = used + BOX_GAP + 24 + J.TextWidth(b.label:GetText()) end
	local help = node and spells[#spells] and spells[#spells].schoolOrder == PET and (node == spells[#spells].school or node:find(spells[#spells].school .. "/", 1, true) == 1) and "Right-click a pet's spell for autocast." or "Click to cast, drag to a bar, shift-click to link."
	if bind then help = "A click on a spell binds that click to it." end
	hint:SetText(used + 20 + J.TextWidth(help, GameFontDisableSmall) <= WIDTH - 12 and help or "")
end

-- Makes the lines of every row of the sidebar, or of what the search finds. Out of combat only.
local function setLines()
	local order, byKey, needle, plain = orderNow(), {}, text:lower(), saved().plain
	cards = {}
	for _, s in ipairs(spells) do
		if needle == "" or s.name:lower():find(needle, 1, true) then
			local path = order.path(s)
			local top, form, card = path[1], path[3] and path[2] or nil, path[2] and path[#path] or order.card(s)
			local key = path[2] and card.id or top.id .. "/" .. card.id
			if needle ~= "" then top, form, card, key = { id = "found", name = "Search", order = 0 }, nil, bySchool(s), "found/" .. s.school end
			if plain then card, key = top, top.id end
			local c = byKey[key]
			if not c then
				c = { key = key, top = top.id, row = top.name, mid = form and form.id, form = form and form.name, midOrder = form and form.order or 0, name = card.name, topOrder = top.order, order = card.order, spells = {}, has = {} }
				byKey[key] = c
				table.insert(cards, c)
			end
			if not c.has[s.one] then -- a spell on two cards stands once under its tree
				c.has[s.one] = true
				table.insert(c.spells, s)
			end
		end
	end
	table.sort(cards, function (a, b)
		if a.topOrder ~= b.topOrder then return a.topOrder < b.topOrder end
		if a.top ~= b.top then return a.top < b.top end
		if a.midOrder ~= b.midOrder then return a.midOrder < b.midOrder end
		if a.order ~= b.order then return a.order < b.order end
		return a.name < b.name
	end)
	for _, line in ipairs(lines) do line:Hide() end
	lines = {}
	local usedRows, usedBars = 0, 0
	local function add(line, number, tall)
		local c = cards[number]
		line.card = number
		line:SetAttribute("card", number)
		line:SetAttribute("top", c.top)
		line:SetAttribute("mid", c.mid or "")
		line:SetAttribute("sub", c.key)
		line:SetAttribute("tall", tall)
		line:SetWidth(wide())
		table.insert(lines, line)
		SecureHandlerSetFrameRef(root, "line" .. #lines, line)
	end
	for number, c in ipairs(cards) do
		table.sort(c.spells, function (a, b) -- what is cast stands before what always works
			if not plain and a.passive ~= b.passive then return b.passive end
			return a.at < b.at
		end)
		if c.mid and (not cards[number - 1] or cards[number - 1].mid ~= c.mid) then -- the form's bar, on the tree's page alone
			usedBars = usedBars + 1
			bars[usedBars] = bars[usedBars] or makeBar()
			local bar = bars[usedBars]
			add(bar, number, J.SECTION_BAR + 6)
			bar:SetAttribute("mid", "")
			bar:SetAttribute("sub", "")
			bar:SetAttribute("card", 0) -- no card's fold hides it
			bar.name:SetText(c.form)
		end
		local folded = not plain and saved().folds[c.key] == true
		if not plain then
			heads[number] = heads[number] or makeHead()
			local h = heads[number]
			add(h, number, HEAD_HEIGHT)
			h.name:SetText(c.name)
			h.count:SetText(#c.spells)
			J.SetCaret(h.caret, not folded)
		end
		root:SetAttribute("fold" .. number, folded)
		local across = columns()
		local count = math.ceil(#c.spells / across)
		for n = 1, count do
			usedRows = usedRows + 1
			rows[usedRows] = rows[usedRows] or makeRow()
			local row = rows[usedRows]
			add(row, number, CELL_HEIGHT + (n == count and CARD_GAP or 0))
			for i = 1, COLUMNS do
				local s = i <= across and c.spells[(n - 1) * across + i] or nil
				if s and not row.cells[i] then row.cells[i] = makeCell(row, i) end
				if row.cells[i] then setCell(row.cells[i], s) end
			end
		end
	end
	root:SetAttribute("lines", #lines)
end

-- Shows a row of the sidebar. Out of combat only.
local function show(node, from)
	root:SetAttribute("node", node)
	root:SetAttribute("from", from or 0)
	layout()
	drawTitle()
	eachShownCell(drawCell)
end

-- The sidebar stands ready before the page is first opened: in combat the buttons over its rows go by where they are.
local function makeSide()
	local holder = CreateFrame("Frame", nil, J.content)
	holder:SetAllPoints(J.content)
	holder:Hide()
	side = J.CreateSide(holder, J.RAIL_WIDE)
	side.holder = holder
	org = J.CreateOrganizer({ orders = ORDERS, saved = saved, count = function () return 0, 0 end, tops = true })
	local function pick(id)
		if InCombatLockdown() then return end
		org.Pick(id)
		if text ~= "" then
			text, dirty = "", true
			search:Clear()
			sync()
			return
		end
		rail:Set(rail.tree, id)
		show(id)
	end
	rail = J.CreateRail(side, pick, { top = J.SWITCH_RAIL, width = J.RAIL_WIDE }) -- own: what stands beside it are secure buttons, which no list of core's can hold
	local function reorder(key)
		org.SetOrder(key)
		text, dirty = "", true
		search:Clear()
		sync()
	end
	organize = org.Button(side, 96, reorder)
	local function setMode(key)
		if InCombatLockdown() or bind == (key == "bind") then return end
		bind, dirty = key == "bind", true
		sync()
	end
	switch = J.CreateSwitch(side, setMode, J.RAIL_WIDE)
	switch:SetPoint("TOPLEFT", side, "TOPLEFT", 0, -J.SWITCH_TOP)
	J.Spells.pickRow, J.Spells.order, J.Spells.mode = pick, reorder, setMode -- for the tests
	organize:SetPoint("TOPRIGHT", side, "TOPRIGHT", 0, -3)
	search = J.CreateSearch(side, J.RAIL_WIDE - 114, {})
	search:SetPoint("TOPLEFT", side, "TOPLEFT", 8, -4)
	search.onText = function (typed)
		if InCombatLockdown() then return end
		text, dirty = typed, true
		sync()
	end
end

local over = false -- the Journal was closed: the next list starts at its top
J.On("START_OVER", function () text, dirty, over, bind = "", true, true, false end)
J.On("CLICKS_CHANGED", function () if bind then eachShownCell(drawCell) end end)

local wheel, arrows -- made below
local MODES = { { "cast", "Cast", "A click on a spell casts it." }, { "bind", "Bind", "A click on a spell binds that click to it, for Grid2 and other unit frames." } }

-- What stands beside the cards goes by how wide they are. Out of combat only.
local function placeEdges()
	local right = LEFT + wide()
	wheel:ClearAllPoints()
	wheel:SetPoint("TOPLEFT", root, "TOPLEFT", LEFT, -TOP)
	if bind then wheel:SetPoint("BOTTOMRIGHT", root, "BOTTOMLEFT", right + BIND_GAP - 4, 0) else wheel:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT", 0, 0) end -- the panel has a wheel of its own
	for _, a in pairs(arrows) do
		a:ClearAllPoints()
		a:SetPoint(a.at[1], root, a.at[1], right + 3, a.at[2])
	end
	switch:Set(MODES, bind and "bind" or "cast")
end

local function fill()
	if not dirty or InCombatLockdown() then return end
	dirty = false
	if not side then makeSide() end
	placeEdges()
	spells = readBook()
	local tree, was = org.Build(spells), root:GetAttribute("node")
	setLines()
	local node = text ~= "" and "found" or org.Row()
	rail:Set(tree, text == "" and node or nil)
	show(node, node == was and not over and root:GetAttribute("from") or 0)
	over = false
end

-- The buttons over the sidebar's rows, for combat. Called at its last moment before the game locks them.
local function placePicks()
	local n = 0
	rail:EachRow(function (category, x, y, width, height)
		n = n + 1
		local b = picks[n]
		if not b then
			b = CreateFrame("Button", nil, root, "SecureHandlerClickTemplate")
			b:SetFrameLevel(root:GetFrameLevel() + 20)
			b:SetAttribute("_onclick", PICK)
			SecureHandlerSetFrameRef(b, "root", root)
			J.CreateHighlight(b)
			b:HookScript("OnClick", function (self)
				PlaySound("igMainMenuOptionCheckBoxOn")
				local id = self:GetAttribute("node")
				org.Pick(id)
				rail:Mark(id)
				drawTitle()
				eachShownCell(drawCell)
			end)
			picks[n] = b
		end
		b:SetAttribute("node", category.id)
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", root, "TOPLEFT", x, -J.SWITCH_RAIL - y)
		b:SetSize(math.max(1, width), height)
		b:Show()
	end)
	for i = n + 1, #picks do picks[i]:Hide() end
end

-- The wheel and the two arrows at the right scroll by lines, in combat too.
wheel = CreateFrame("Frame", nil, root, "SecureHandlerMouseWheelTemplate")
wheel:SetFrameLevel(root:GetFrameLevel())
wheel:SetAttribute("_onmousewheel", SCROLL)
SecureHandlerSetFrameRef(wheel, "root", root)
wheel:HookScript("OnMouseWheel", function () eachShownCell(drawCell) end)
arrows = {}
for _, a in ipairs({ { "up", "Up", -1, "TOPLEFT", -TOP }, { "down", "Down", 1, "BOTTOMLEFT", 6 } }) do
	local b = CreateFrame("Button", nil, root, "SecureHandlerClickTemplate")
	b:SetSize(18, 16)
	b.at = { a[4], a[5] } -- placeEdges
	for _, look in ipairs({ "Normal", "Pushed", "Highlight" }) do
		local file = "Interface\\Buttons\\UI-ScrollBar-Scroll" .. a[2] .. "Button-" .. (look == "Normal" and "Up" or look == "Pushed" and "Down" or look)
		if look == "Highlight" then b:SetHighlightTexture(file, "ADD") else b["Set" .. look .. "Texture"](b, file) end
		local art = b["Get" .. look .. "Texture"](b)
		if art then art:SetTexCoord(0.25, 0.75, 0.25, 0.75) end
	end
	b:SetAttribute("step", a[3])
	b:SetAttribute("_onclick", SCROLL)
	SecureHandlerSetFrameRef(b, "root", root)
	SecureHandlerSetFrameRef(root, a[1], b)
	b:HookScript("OnClick", function () eachShownCell(drawCell) end)
	b:Hide()
	arrows[a[1]] = b
end

-----------------------------------------
-- where it stands, and when

local plate -- behind root when the page under it is gone in combat

-- Out of combat only: over the Journal's page, by numbers, at its scale.
local function place()
	local under = J.content
	local x, y = under:GetLeft(), under:GetBottom()
	if not (x and y) then return end
	local scale, w, h = under:GetEffectiveScale() / UIParent:GetEffectiveScale(), under:GetWidth(), under:GetHeight()
	if x == root.x and y == root.y and scale == root.scale and w == root.w and h == root.h then return end
	root.x, root.y, root.scale, root.w, root.h = x, y, scale, w, h
	root:SetScale(scale)
	root:SetSize(w, h)
	root:ClearAllPoints()
	root:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x, y)
	root:SetAttribute("room", h - TOP - 4)
	if #lines > 0 then layout() end
	for _, c in ipairs(covers) do c.placed = nil end
end

-- Puts a cover over a frame of the Journal, or over the row from the frame first to the frame last.
local function placeCover(c)
	local first, last = c.over()
	local x, y = first and first:GetLeft(), first and first:GetBottom()
	local right, top = last and last:GetRight(), last and last:GetTop()
	if not (x and y and right and top and root.x) then return false end
	c:ClearAllPoints()
	c:SetPoint("BOTTOMLEFT", root, "BOTTOMLEFT", x - root.x, y - root.y)
	c:SetSize(math.max(1, right - x), math.max(1, top - y))
	return true
end

local function pageVisible() return panel ~= nil and panel:IsVisible() and true or false end

local function keyName()
	local key = GetBindingKey("TOGGLESPELLBOOK")
	return key and (GetBindingText and GetBindingText(key, "KEY_") or key) or nil
end

local function tell()
	local stray = root:IsShown() and not pageVisible()
	J.SetShown(plate, stray)
	covers.close:SetNormalTexture(stray and "Interface\\Buttons\\UI-Panel-MinimizeButton-Up" or "")
	if not panel then return end
	local away = pageVisible() and not root:IsShown()
	J.SetShown(note, away)
	for _, f in ipairs({ title, title.count, hint }) do J.SetShown(f, not away) end
	for _, b in ipairs(boxes) do J.SetShown(b, not away) end
	J.SetShown(bindPane, bind and not away)
	local key = keyName()
	note:SetText("Press " .. (key and "|cffffd200" .. key .. "|r" or "your spellbook key") .. " to show your spells.\n\nIn combat the game lets only the key and the menu bar's button do that.")
end

function sync()
	if not InCombatLockdown() then
		if pageVisible() then
			fill()
			place()
			for _, c in ipairs(covers) do if c.always then J.SetShown(c, placeCover(c)) end end
			root:Show()
		else
			root:Hide()
		end
	end
	tell()
	eachShownCell(drawCell)
end

-- What the spellbook key and the menu bar's button do once the secure snippet has run. Out of combat the Journal's window decides, and root follows it; in combat root has decided.
function J.PressSpells()
	if not InCombatLockdown() then J.TofuRedirectOpen("spells") return end
	if not root:IsShown() then J.frame:Hide() return end
	if not pageVisible() then J.OpenSection("spells") end
	tell()
end

-----------------------------------------
-- the covers

local function addCover(name, over, run)
	local c = CreateFrame("Button", name, root, "SecureHandlerClickTemplate")
	c:SetFrameLevel(root:GetFrameLevel() + 20)
	c:SetAttribute("_onclick", J.SPELLS_HIDE)
	SecureHandlerSetFrameRef(c, "root", root)
	c:HookScript("OnClick", function ()
		run()
		tell()
	end)
	c.over = over
	c:Hide()
	table.insert(covers, c)
	return c
end

plate = CreateFrame("Frame", nil, root)
plate:SetAllPoints(root)
plate:SetFrameLevel(root:GetFrameLevel())
J.SetBox(plate, 14, 3, { 0.06, 0.05, 0.04, 1 })
plate:Hide()
local plateText = plate:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
plateText:SetPoint("TOP", plate, "TOP", 0, -10)
plateText:SetText("Press Escape to put your spells away. They go by themselves when combat ends.")

covers.close = addCover("JournalSpellsClose", function () return J.frame.closeButton, J.frame.closeButton end, function () J.frame:Hide() end)
addCover(nil, function () return J.backButton, J.backButton end, function () Journal.Back() end)
addCover(nil, function () return J.subBar, J.subBar end, function () J.ClickTabUnderMouse() end)
addCover(nil, function () return J.TopTabEnds() end, function () J.ClickTabUnderMouse() end)
addCover(nil, function () return J.forwardButton, J.forwardButton end, function () Journal.Forward() end)

-- Stock lies under this one out of combat too: a spellbook opened by an addon's code is tainted, and its spells may refuse to cast. This clicks the menu bar's own button, whose script is the game's.
local stock = CreateFrame("Button", "JournalSpellsStock", root, "SecureActionButtonTemplate")
stock:SetFrameLevel(root:GetFrameLevel() + 20)
stock:RegisterForClicks("LeftButtonUp")
stock:SetAttribute("type", "click")
stock:SetAttribute("clickbutton", SpellbookMicroButton)
SecureHandlerWrapScript(stock, "OnClick", root, [[ owner:Hide() ]])
stock:SetScript("PostClick", function () J.frame:Hide() end)
stock:SetScript("OnEnter", function () J.stockButton:LockHighlight() J.stockButton:GetScript("OnEnter")(J.stockButton) end)
stock:SetScript("OnLeave", function () J.stockButton:UnlockHighlight() GameTooltip:Hide() end)
stock.over = function () return J.stockButton, J.stockButton end
stock.always = true
stock:Hide()
table.insert(covers, stock)

-----------------------------------------
-- the menu bar's button

-- A secure button over the game's own, whose script stays as it is, because Stock clicks it. Placed by numbers, so that it doesn't lock the bar in combat, and away while the menu buttons stand on a vehicle's bar.
local over = CreateFrame("Button", "JournalSpellsMenuButton", UIParent, "SecureHandlerClickTemplate")
over:SetAttribute("_onclick", J.SPELLS_TOGGLE)
SecureHandlerSetFrameRef(over, "root", root)
over:HookScript("OnClick", function () J.PressSpells() end)
RegisterStateDriver(over, "visibility", "[bonusbar:5][target=vehicle,exists] hide; show")
over:SetScript("OnEnter", function ()
	SpellbookMicroButton:LockHighlight()
	local enter = SpellbookMicroButton:GetScript("OnEnter")
	if enter then enter(SpellbookMicroButton) end
end)
over:SetScript("OnLeave", function ()
	SpellbookMicroButton:UnlockHighlight()
	GameTooltip:Hide()
end)

local function placeMenuButton()
	local b = SpellbookMicroButton
	if InCombatLockdown() or not b then return end
	local on = b:IsVisible() and J.RedirectIsOn("spells")
	local x, y = b:GetLeft(), b:GetBottom()
	if not (on and x and y) then x, y = -1000, -1000 end
	if x == over.x and y == over.y then return end
	over.x, over.y = x, y
	over:SetFrameStrata(b:GetFrameStrata())
	over:SetFrameLevel(b:GetFrameLevel() + 5)
	over:SetScale(b:GetEffectiveScale() / UIParent:GetEffectiveScale())
	-- The art's upper 18 pixels are empty: the bar's own hit rectangle leaves them out too.
	over:SetSize(b:GetWidth(), b:GetHeight() - 18)
	over:ClearAllPoints()
	over:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x, y)
end

-----------------------------------------
-- the page

-- What waits for the end of combat.
local function setWaiting(waiting)
	if organize then J.SetEnabled(organize, not waiting) end
	if switch then switch:SetAlpha(waiting and 0.5 or 1) end
	for _, b in ipairs(boxes) do J.SetEnabled(b, not waiting) end
end

local function build(p)
	panel = p
	if not side then makeSide() end
	side.holder:SetParent(p)
	side.holder:ClearAllPoints()
	side.holder:SetAllPoints(p)
	side.holder:Show()
	title = p:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	title:SetPoint("TOPLEFT", p, "TOPLEFT", LEFT + 4, -8)
	title.count = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	title.count:SetPoint("LEFT", title, "RIGHT", 10, -1)
	-- is(): whether it is ticked; set(on): a click.
	local function box(label, tip, is, set)
		local b = J.CreateCheck(p, label)
		local last = boxes[#boxes]
		b:SetPoint("LEFT", last and last.label or title.count, "RIGHT", last and BOX_GAP or BOX_GAP + 2, 0)
		b:SetScript("OnClick", function (self)
			set(self:GetChecked() and true or false)
			dirty = true
			sync()
		end)
		J.SetTooltip(b, tip)
		b.is = is
		table.insert(boxes, b)
	end
	box("Every Rank", "Lists the lower ranks of your spells too. The game's own spellbook follows the same choice.", function () return GetCVarBool("ShowAllSpellRanks") end, function (on) SetCVar("ShowAllSpellRanks", on and "1" or "0") end)
	box("Show Dividers", "Sorts the spells of a row onto cards. Without it they stand in one list, as in the game's own spellbook.", function () return not saved().plain end, function (on) saved().plain = not on or nil end)
	box("Hide Basic Passives", "Leaves out weapon skills, armor types, languages, the switches between your specializations, Dodge, Parry, Block, Dual Wield, and Spirit Weapons.", function () return not saved().basics end, function (on) saved().basics = not on or nil end)
	hint = p:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	hint:SetPoint("TOPRIGHT", p, "TOPRIGHT", -12, -11)
	bindPane = J.ClickCast.CreatePanel(p, LEFT + BIND_COLUMNS * CELL_WIDTH + 6 + BIND_GAP, TOP)
	note = p:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	note:SetPoint("CENTER", p, "CENTER", 0, 20)
	note:SetWidth(460)
	p:HookScript("OnShow", function ()
		for _, b in ipairs(boxes) do b:SetChecked(b.is()) end
		setWaiting(InCombatLockdown())
		drawTitle()
		sync()
	end)
	p:HookScript("OnHide", sync)
end

-- The sidebar's row. In combat the game lets nothing change it, so the page comes back as it stands.
J.RegisterPlace("spells", {
	get = function () return org and { order = org.Order(), row = org.Row() } or nil end,
	same = function (a, b) return InCombatLockdown() and true or a.order ~= b.order or a.row == b.row end,
	set = function (p) if not InCombatLockdown() and p.row and rail.tree and p.order == org.Order() then J.Spells.pickRow(p.row) end end,
})

local function learned()
	dirty = true
	J.Debounce("tofu-spells", 0.3, function () if pageVisible() then sync() end end)
end

local since, status = 0, ""
root:SetScript("OnUpdate", function () if not InCombatLockdown() then place() end end)
local events = CreateFrame("Frame")
for _, e in ipairs({ "SPELLS_CHANGED", "SKILL_LINES_CHANGED", "PLAYER_TALENT_UPDATE", "UNIT_AURA", "UNIT_PET", "PET_BAR_UPDATE", "SPELL_UPDATE_COOLDOWN", "UPDATE_SHAPESHIFT_FORM", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do events:RegisterEvent(e) end
events:SetScript("OnUpdate", function (_, elapsed)
	since = since + elapsed
	if since < 1 then return end
	since = 0
	placeMenuButton()
end)
events:SetScript("OnEvent", function (_, event, unit)
	if event == "SPELLS_CHANGED" or event == "UNIT_PET" and unit == "player" then
		learned()
	elseif event == "SKILL_LINES_CHANGED" or event == "PLAYER_TALENT_UPDATE" then
		if JournalCharDB and saved().basics then learned() end
	elseif event == "UNIT_AURA" then
		if unit ~= "player" then return end
		local now = statusKey()
		if now ~= status then
			status = now
			learned()
		end
	elseif event == "SPELL_UPDATE_COOLDOWN" then
		eachShownCell(drawCooldown)
	elseif event == "PET_BAR_UPDATE" or event == "UPDATE_SHAPESHIFT_FORM" then
		eachShownCell(drawCell)
	elseif event == "PLAYER_REGEN_DISABLED" then
		-- The last moment before the game locks secure buttons.
		if text ~= "" then
			text, dirty = "", true
			search:Clear()
		end
		local bound = bind
		if bound then bind, dirty = false, true end
		fill()
		if bound then tell() end
		place()
		placePicks()
		placeMenuButton()
		for _, c in ipairs(covers) do J.SetShown(c, placeCover(c)) end
		if root:IsShown() then SetOverrideBindingClick(root, true, "ESCAPE", "JournalSpellsClose") end
		setWaiting(true)
	elseif event == "PLAYER_REGEN_ENABLED" then
		ClearOverrideBindings(root)
		for _, c in ipairs(covers) do if not c.always then c:Hide() end end
		for _, b in ipairs(picks) do b:Hide() end
		setWaiting(false)
		if rail then rail:Set(rail.tree, rail.selected) end
		if search and search:Text() ~= text then text, dirty = search:Text(), true end -- typed meanwhile
		sync()
	end
end)
J.On("LOGIN", function ()
	placeMenuButton()
	J.After(LATER, function ()
		fill()
		if not InCombatLockdown() then place() end
	end)
end)
J.Spells = { lines = function () return lines end, cards = function () return cards end, rail = function () return rail end, organize = function () return organize end, title = function () return title end, picks = picks, arrows = arrows, wheel = wheel, covers = covers, plate = plate, stock = stock, over = over, events = events, note = function () return note end, boxes = boxes, hint = function () return hint end, search = function () return search end, switch = function () return switch end, bindPane = function () return bindPane end } -- for the tests

Journal.TofuTab("spells", { enabled = true, icon = "Interface\\Icons\\INV_Misc_Book_09", build = build })

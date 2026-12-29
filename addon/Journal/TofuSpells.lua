--[[ mod-forever-journal, Tofu Worldview fork: the Spells page (Character tab, claude/cj/character.md): the spellbook with every school's spells in one grid, the pet's too, cast by a click also in combat (Chris, 2026-12-29). The client's own data; no server side.

Why it is built this way: only a secure button may cast, a secure button locks every frame it sits in or hangs on while in combat, and in combat only the player's own press of a secure button can show, hide, or turn pages of it. So:
  - root, with all buttons, stands on UIParent and is placed by numbers over the Journal's page, never anchored to it. Out of combat it shows and hides with the page (sync).
  - In combat the spellbook key and the menu bar's button show and hide it: they run J.SPELLS_TOGGLE, a snippet of the game's secure code, before the Journal follows (J.PressSpells). The Journal's other keys run J.SPELLS_HIDE (TofuRedirect.lua).
  - In combat secure covers lie over what leaves the page (the close button, Back, Stock, both rows of tabs), and Escape goes to the close cover. Each puts root away first, then does what is under it.
  - Anything else that takes the page away in combat, such as a chat command, leaves root on the screen with a plate behind it that says how to close it, until combat ends.
  - Buttons get their spells out of combat only; what is learned in combat waits for its end. ]]

local J = Journal

local COLUMNS, ROWS, CELL_WIDTH, CELL_HEIGHT = 5, 13, 194, 38
local RAIL, TOP = 190, 34
local PER_PAGE = COLUMNS * ROWS
local LATER = 20 -- seconds after login until the buttons are made, so that the key works in a first fight too

local root = CreateFrame("Frame", "JournalSpells", UIParent, "SecureHandlerShowHideTemplate")
root:SetFrameStrata("DIALOG")
root:Hide()
root:SetAttribute("pages", 0)
root:SetAttribute("_onshow", [[ if PlayerInCombat() then self:SetBindingClick(true, "ESCAPE", "JournalSpellsClose") end ]])
root:SetAttribute("_onhide", [[ self:ClearBindings() ]])
J.SpellsRoot = root

J.SPELLS_HIDE = [[ self:GetFrameRef("root"):Hide() ]]
J.SPELLS_TOGGLE = [[ local root = self:GetFrameRef("root") if root:IsShown() then root:Hide() else root:Show() end ]]
local TURN = [[
	local root, id = self:GetFrameRef("root"), self:GetAttribute("page")
	for i = 1, root:GetAttribute("pages") do
		local page = root:GetFrameRef("page" .. i)
		if i == id then page:Show() else page:Hide() end
	end
	root:GetFrameRef("found"):Hide()
	root:SetAttribute("shown", id)
]]
local DRAG = [[ local slot = self:GetAttribute("slot") if not slot then return false end return "clear", "spell", slot, self:GetAttribute("book") ]]

local panel, search, ranks, note
local pages, tabs, covers = {}, {}, {}
local dirty, built = true, {}

local function saved()
	JournalCharDB.spells = JournalCharDB.spells or {}
	return JournalCharDB.spells
end

-----------------------------------------
-- what the character knows

local function readSpell(slot, book)
	local name, rank = GetSpellName(slot, book)
	if not name then return nil end
	return { name = name, rank = rank or "", slot = slot, book = book, icon = GetSpellTexture(slot, book), passive = IsPassiveSpell(slot, book) and true or false,
		id = tonumber((GetSpellLink(slot, book) or ""):match("spell:(%d+)")) }
end

-- { name, icon, spells } of each school, and of the pet; what is cast stands before what always works.
local function readBook()
	local all, out = GetCVarBool("ShowAllSpellRanks"), {}
	local function add(name, icon, spells)
		if #spells == 0 then return end
		local sorted = {}
		for _, passive in ipairs({ false, true }) do
			for _, s in ipairs(spells) do if s.passive == passive then table.insert(sorted, s) end end
		end
		table.insert(out, { name = name, icon = icon, spells = sorted })
	end
	for i = 1, GetNumSpellTabs() or 0 do
		local name, icon, offset, count, topOffset, topCount = GetSpellTabInfo(i)
		if not all then offset, count = topOffset, topCount end
		local spells = {}
		for n = 1, count or 0 do
			local slot = offset + n
			local s = readSpell(all and slot or GetKnownSlotFromHighestRankSlot(slot), BOOKTYPE_SPELL)
			if s then table.insert(spells, s) end
		end
		add(name, icon, spells)
	end
	local count, token = HasPetSpells()
	if count then
		local spells = {}
		for slot = 1, count do
			local s = readSpell(slot, BOOKTYPE_PET)
			if s then table.insert(spells, s) end
		end
		add(_G["PET_TYPE_" .. (token or "")] or "Pet", "Interface\\Icons\\Ability_Hunter_BeastCall", spells)
	end
	return out
end

-----------------------------------------
-- the buttons

local function cellTip(self)
	if not self.spell then return end
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	GameTooltip:SetSpell(self.spell.slot, self.spell.book)
	GameTooltip:Show()
end

local function makeCell(page, i)
	local b = CreateFrame("Button", nil, page, "SecureActionButtonTemplate")
	b:SetSize(CELL_WIDTH - 4, CELL_HEIGHT - 4)
	b:SetPoint("TOPLEFT", page, "TOPLEFT", (i - 1) % COLUMNS * CELL_WIDTH, -math.floor((i - 1) / COLUMNS) * CELL_HEIGHT)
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
	J.CreateHighlight(b)
	b:SetScript("OnEnter", cellTip)
	b:SetScript("OnLeave", function () GameTooltip:Hide() end)
	b:SetScript("PostClick", function (self)
		local s = self.spell
		if not (s and IsModifiedClick("CHATLINK")) then return end
		if MacroFrame and MacroFrame:IsShown() then
			if not s.passive then ChatEdit_InsertLink(s.rank ~= "" and s.name .. "(" .. s.rank .. ")" or s.name) end
			return
		end
		local link, trade = GetSpellLink(s.slot, s.book)
		if trade or link then ChatEdit_InsertLink(trade or link) end
	end)
	SecureHandlerWrapScript(b, "OnDragStart", root, DRAG)
	return b
end

local function drawCooldown(b)
	local start, duration, enable = GetSpellCooldown(b.spell.slot, b.spell.book)
	if start then CooldownFrame_SetTimer(b.cooldown, start, duration, enable) end
end

local function drawCell(b)
	local s = b.spell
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
	local pet, cast = s.book == BOOKTYPE_PET, not s.passive
	b:SetAttribute("type1", cast and (pet and "macro" or "spell") or nil)
	b:SetAttribute("spell1", cast and not pet and (s.id or s.name .. "(" .. s.rank .. ")") or nil)
	b:SetAttribute("macrotext1", cast and pet and "/cast " .. s.name or nil)
	b:SetAttribute("type2", cast and pet and "macro" or nil)
	b:SetAttribute("macrotext2", cast and pet and "/petautocasttoggle " .. s.name or nil)
	b:SetAttribute("slot", cast and s.slot or nil)
	b:SetAttribute("book", s.book)
	b.name:SetText(s.name)
	if s.passive then b.name:SetTextColor(0.6, 0.6, 0.6) else b.name:SetTextColor(1, 0.82, 0) end
	drawCell(b)
end

local function makePage(ref)
	local page = CreateFrame("Frame", nil, root, "SecureHandlerBaseTemplate")
	page:SetPoint("TOPLEFT", root, "TOPLEFT", RAIL + 12, -TOP)
	page:SetSize(COLUMNS * CELL_WIDTH, ROWS * CELL_HEIGHT)
	page:Hide()
	page.cells = {}
	SecureHandlerSetFrameRef(root, ref, page)
	return page
end

local function setPage(page, spells, first)
	for i = 1, PER_PAGE do
		local s = spells[first + i - 1]
		if s and not page.cells[i] then page.cells[i] = makeCell(page, i) end
		if page.cells[i] then setCell(page.cells[i], s) end
	end
end

local function eachShownCell(run)
	if not root:IsShown() then return end
	for _, page in ipairs({ pages.found, unpack(pages) }) do
		if page:IsShown() then
			for _, b in ipairs(page.cells) do if b.spell and b:IsShown() then run(b) end end
		end
	end
end

-----------------------------------------
-- the schools at the left

local function paintTabs()
	local shown = not (pages.found and pages.found:IsShown()) and root:GetAttribute("shown")
	for i, tab in ipairs(tabs) do J.SetShown(tab.selected, i == shown) end
end

local function makeTab(i)
	local tab = CreateFrame("Button", nil, root, "SecureHandlerClickTemplate")
	tab:SetSize(RAIL, 32)
	tab:SetPoint("TOPLEFT", root, "TOPLEFT", 4, -TOP - (i - 1) * 34)
	tab:SetAttribute("page", i)
	tab:SetAttribute("_onclick", TURN)
	SecureHandlerSetFrameRef(tab, "root", root)
	tab.icon = tab:CreateTexture(nil, "ARTWORK")
	tab.icon:SetSize(26, 26)
	tab.icon:SetPoint("LEFT", tab, "LEFT", 4, 0)
	tab.name = tab:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	tab.name:SetPoint("LEFT", tab.icon, "RIGHT", 8, 0)
	tab.name:SetSize(RAIL - 74, 14)
	tab.name:SetJustifyH("LEFT")
	tab.count = tab:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	tab.count:SetPoint("RIGHT", tab, "RIGHT", -8, 0)
	tab.selected = J.CreateSelected(tab)
	J.CreateHighlight(tab)
	tab:HookScript("OnClick", function (self)
		PlaySound("igAbiliityPageTurn")
		saved().page = self.key
		if search then search:Clear() end
		paintTabs()
		eachShownCell(drawCell)
	end)
	return tab
end

-- Out of combat only.
local function showPage(id)
	for i, page in ipairs(pages) do J.SetShown(page, i == id) end
	pages.found:Hide()
	root:SetAttribute("shown", id)
	paintTabs()
end

-----------------------------------------
-- filling

local function showFound()
	if InCombatLockdown() then return end
	local text = search and search:Text():lower() or ""
	if text == "" then
		if pages.found:IsShown() then showPage(root:GetAttribute("shown") or 1) end
		return
	end
	local list = {}
	for _, school in ipairs(built) do
		for _, s in ipairs(school.spells) do
			if s.name:lower():find(text, 1, true) and #list < PER_PAGE then table.insert(list, s) end
		end
	end
	setPage(pages.found, list, 1)
	for _, page in ipairs(pages) do page:Hide() end
	pages.found:Show()
	paintTabs()
end

local function fill()
	if not dirty or InCombatLockdown() then return end
	dirty = false
	pages.found = pages.found or makePage("found")
	built = readBook()
	local n, at = 0, 1
	for _, school in ipairs(built) do
		local parts = math.ceil(#school.spells / PER_PAGE)
		for part = 1, parts do
			n = n + 1
			pages[n] = pages[n] or makePage("page" .. n)
			tabs[n] = tabs[n] or makeTab(n)
			setPage(pages[n], school.spells, (part - 1) * PER_PAGE + 1)
			local tab = tabs[n]
			tab.key = school.name .. (part > 1 and " " .. part or "")
			tab.icon:SetTexture(school.icon)
			tab.name:SetText(tab.key)
			tab.count:SetText(part == 1 and #school.spells or "")
			tab:Show()
			if tab.key == saved().page then at = n end
		end
	end
	root:SetAttribute("pages", n)
	for i = n + 1, #tabs do
		tabs[i]:Hide()
		pages[i]:Hide()
	end
	showPage(at)
	showFound()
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
	J.SetShown(note, pageVisible() and not root:IsShown())
	local key = keyName()
	note:SetText("Press " .. (key and "|cffffd200" .. key .. "|r" or "your spellbook key") .. " to show your spells.\n\nIn combat the game lets only the key and the menu bar's button do that.")
end

local function sync()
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
plate:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
plate:SetBackdropColor(0.06, 0.05, 0.04, 1)
plate:Hide()
local plateText = plate:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
plateText:SetPoint("TOP", plate, "TOP", 0, -10)
plateText:SetText("Press Escape to put your spells away. They go by themselves when combat ends.")

covers.close = addCover("JournalSpellsClose", function () return J.frame.closeButton, J.frame.closeButton end, function () J.frame:Hide() end)
addCover(nil, function () return J.backButton, J.backButton end, function () Journal.Back() end)
addCover(nil, function () return J.subBar, J.subBar end, function () J.ClickTabUnderMouse() end)
addCover(nil, function () return J.TopTabEnds() end, function () J.ClickTabUnderMouse() end)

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

local function build(p)
	panel = p
	search = J.CreateSearch(p, RAIL - 16, { hint = "Search spells" })
	search:SetPoint("TOPLEFT", p, "TOPLEFT", 14, -6)
	search.onText = showFound
	ranks = J.CreateCheck(p, "Every rank")
	ranks:SetPoint("LEFT", search, "RIGHT", 16, 0)
	ranks:SetScript("OnClick", function (self)
		SetCVar("ShowAllSpellRanks", self:GetChecked() and "1" or "0")
		dirty = true
		sync()
	end)
	J.SetTooltip(ranks, "Lists the lower ranks of your spells too. The game's own spellbook follows the same choice.")
	local hint = p:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	hint:SetPoint("TOPRIGHT", p, "TOPRIGHT", -12, -11)
	hint:SetText("Click to cast, drag to an action bar, shift-click to link. Right-click a pet's spell for autocast.")
	note = p:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	note:SetPoint("CENTER", p, "CENTER", 0, 20)
	note:SetWidth(460)
	p:HookScript("OnShow", function ()
		ranks:SetChecked(GetCVarBool("ShowAllSpellRanks"))
		J.SetEnabled(ranks, not InCombatLockdown())
		sync()
	end)
	p:HookScript("OnHide", sync)
end

local function learned()
	dirty = true
	J.Debounce("tofu-spells", 0.3, function () if pageVisible() then sync() end end)
end

local since = 0
root:SetScript("OnUpdate", function () if not InCombatLockdown() then place() end end)
local events = CreateFrame("Frame")
for _, e in ipairs({ "SPELLS_CHANGED", "UNIT_PET", "PET_BAR_UPDATE", "SPELL_UPDATE_COOLDOWN", "UPDATE_SHAPESHIFT_FORM", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do events:RegisterEvent(e) end
events:SetScript("OnUpdate", function (_, elapsed)
	since = since + elapsed
	if since < 1 then return end
	since = 0
	placeMenuButton()
end)
events:SetScript("OnEvent", function (_, event, unit)
	if event == "SPELLS_CHANGED" or event == "UNIT_PET" and unit == "player" then
		learned()
	elseif event == "SPELL_UPDATE_COOLDOWN" then
		eachShownCell(drawCooldown)
	elseif event == "PET_BAR_UPDATE" or event == "UPDATE_SHAPESHIFT_FORM" then
		eachShownCell(drawCell)
	elseif event == "PLAYER_REGEN_DISABLED" then
		-- The last moment before the game locks secure buttons.
		fill()
		place()
		placeMenuButton()
		for _, c in ipairs(covers) do J.SetShown(c, placeCover(c)) end
		if root:IsShown() then SetOverrideBindingClick(root, true, "ESCAPE", "JournalSpellsClose") end
		if ranks then J.SetEnabled(ranks, false) end
	elseif event == "PLAYER_REGEN_ENABLED" then
		ClearOverrideBindings(root)
		for _, c in ipairs(covers) do if not c.always then c:Hide() end end
		if ranks then J.SetEnabled(ranks, true) end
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
J.Spells = { pages = pages, tabs = tabs, covers = covers, plate = plate, stock = stock, over = over, events = events, note = function () return note end, search = function () return search end } -- for the tests

Journal.TofuTab("spells", { enabled = true, icon = "Interface\\Icons\\INV_Misc_Book_09", build = build })

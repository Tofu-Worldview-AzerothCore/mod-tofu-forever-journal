-- The Journal's core: whom numbers are worked out against, and from which side. One choice for the whole Journal, kept per character, with one button for every page that shows such numbers (Chris, 2026-12-29; claude/cj/core/master-systems.md). Used by Equipment's Damage card (TofuStats.lua).
--
--   J.CreateTargetMenu(host, width)   the button "Against: Raid Boss, Behind", 22 high, and the menu it opens; the page places it. It keeps its text by itself
--   J.Target.Fields()                 what the server's commands take: target, behind, armor, resilience, as text
--   J.Target.Name()                   "Raid Boss"
--   J.Target.Text()                   "Against: Raid Boss, Behind"
-- STATS_TARGET fires after every change: a page asks the server again then.

local J = Journal

J.Target = {}
local LIST = {
	{ key = "S", text = "Same Level", tip = "A creature of your own level." },
	{ key = "D", text = "Dungeon Boss", tip = "2 levels above you, as heroic dungeon bosses are at 80." },
	{ key = "R", text = "Raid Boss", tip = "3 levels above you, as raid bosses are at 80." },
	{ key = "P", text = "Arena and PvP", tip = "A player of your level, with the armor and resilience you type in." },
	{ key = "T", text = "My Target", tip = "Whatever you have targeted, with its real armor, avoidance, and buffs." },
}
local SIDES = {
	{ side = true, text = "Behind", tip = "Nothing can parry or block, and players can't dodge." },
	{ side = false, text = "Front", tip = "Creatures and players can also parry and block." },
}
local BOXES = { { key = "armor", text = "Armor", most = 60000 }, { key = "resilience", text = "Resilience", most = 3000 } }

local function saved()
	JournalCharDB.stats = JournalCharDB.stats or {}
	local s = JournalCharDB.stats
	s.target = s.target or "R"
	if s.behind == nil then s.behind = true end
	s.armor = s.armor or 5000
	s.resilience = s.resilience or 500
	return s
end

function J.Target.Fields()
	local s = saved()
	return s.target, s.behind and "1" or "0", tostring(s.armor), tostring(s.resilience)
end

function J.Target.Name()
	for _, t in ipairs(LIST) do if t.key == saved().target then return t.text end end
	return ""
end

function J.Target.Text() return "Against: " .. J.Target.Name() .. ", " .. (saved().behind and "Behind" or "Front") end

-----------------------------------------
-- the menu: one for every button

local WIDTH, PAD, LINE = 330, 10, 32
local menu, catcher

local function changed() J.Fire("STATS_TARGET") end

local function makeMenu()
	menu = CreateFrame("Frame", "JournalTargetMenu", UIParent)
	menu:SetFrameStrata("FULLSCREEN_DIALOG")
	menu:SetFrameLevel(20)
	menu:SetClampedToScreen(true)
	menu:EnableMouse(true)
	menu:SetWidth(WIDTH)
	menu:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
	menu:SetBackdropColor(0.04, 0.03, 0.02, 1)
	menu:SetBackdropBorderColor(0.69, 0.55, 0.31, 1)
	menu:Hide()
	catcher = CreateFrame("Button", nil, UIParent) -- a click anywhere else closes the menu
	catcher:SetFrameStrata("FULLSCREEN_DIALOG")
	catcher:SetFrameLevel(1)
	catcher:SetAllPoints(UIParent)
	catcher:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	catcher:SetScript("OnClick", function () menu:Hide() end)
	catcher:Hide()
	menu:SetScript("OnShow", function () catcher:Show() end)
	menu:SetScript("OnHide", function (self)
		catcher:Hide()
		self:Hide() -- its page went away: it doesn't come back with it
	end)

	menu.rows, menu.boxes = {}, {}
	local function heading(text)
		local h = menu:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		h:SetText(text)
		return h
	end
	menu.against, menu.from = heading("Against"), heading("Attacking From")
	local function row(option, isOn, pick)
		local b = CreateFrame("Button", nil, menu)
		b:SetSize(WIDTH - 2 * PAD, LINE)
		b.dot = b:CreateTexture(nil, "ARTWORK")
		b.dot:SetTexture("Interface\\Buttons\\UI-RadioButton")
		b.dot:SetSize(16, 16)
		b.dot:SetPoint("TOPLEFT", b, "TOPLEFT", 2, -2)
		b.name = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		b.name:SetPoint("TOPLEFT", b, "TOPLEFT", 24, -3)
		b.name:SetText(option.text)
		b.tip = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		b.tip:SetPoint("TOPLEFT", b.name, "BOTTOMLEFT", 0, -1)
		b.tip:SetPoint("RIGHT", b, "RIGHT", -2, 0)
		b.tip:SetHeight(12)
		b.tip:SetJustifyH("LEFT")
		b.tip:SetText(option.tip)
		J.CreateHighlight(b)
		b.option, b.isOn = option, isOn
		b:SetScript("OnClick", function ()
			PlaySound("igMainMenuOptionCheckBoxOn")
			local new = not isOn()
			pick()
			if option.key == "P" then menu.Draw() else menu:Hide() end -- a player's armor and resilience are typed in here
			if new then changed() end
		end)
		table.insert(menu.rows, b)
	end
	for _, t in ipairs(LIST) do row(t, function () return saved().target == t.key end, function () saved().target = t.key end) end
	for _, t in ipairs(SIDES) do row(t, function () return saved().behind == t.side end, function () saved().behind = t.side end) end
	for i, spec in ipairs(BOXES) do
		local box = J.CreateEditBox(menu, 48, true)
		box:SetMaxLetters(5)
		box.label = menu:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		box.label:SetText(spec.text)
		box.key = spec.key
		box:SetScript("OnTextChanged", function (self)
			local value = math.min(spec.most, tonumber(self:GetText()) or 0)
			if value == saved()[spec.key] then return end
			saved()[spec.key] = value
			J.Debounce("core-target", 0.5, changed)
		end)
		menu.boxes[i] = box
	end

	function menu.Draw()
		local y = PAD
		local function put(region, x, height)
			region:ClearAllPoints()
			region:SetPoint("TOPLEFT", menu, "TOPLEFT", x, -y)
			y = y + height
		end
		put(menu.against, PAD, 18)
		for _, b in ipairs(menu.rows) do
			if b.option == SIDES[1] then
				y = y + 6
				put(menu.from, PAD, 18)
			end
			put(b, PAD, LINE)
			local on = b.isOn()
			b.dot:SetTexCoord(on and 0.25 or 0, on and 0.5 or 0.25, 0, 1)
			if b.option.key == "P" then
				local typed = saved().target == "P"
				for i, box in ipairs(menu.boxes) do
					J.SetShown(box, typed)
					J.SetShown(box.label, typed)
					box.label:ClearAllPoints()
					box.label:SetPoint("TOPLEFT", menu, "TOPLEFT", PAD + 24 + (i - 1) * 124, -y - 5)
					box:ClearAllPoints()
					box:SetPoint("LEFT", box.label, "RIGHT", 10, 0)
					if not box:HasFocus() and tonumber(box:GetText()) ~= saved()[box.key] then box:SetText(tostring(saved()[box.key])) end
				end
				if typed then y = y + 26 end
			end
		end
		menu:SetHeight(y + PAD)
	end
end

function J.CreateTargetMenu(host, width)
	local button = CreateFrame("Button", J.UniqueName("Target"), host)
	button:SetSize(width or 210, 22)
	button:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10, insets = { left = 2, right = 2, top = 2, bottom = 2 } })
	button:SetBackdropColor(0.13, 0.1, 0.06, 1)
	button:SetBackdropBorderColor(0.69, 0.55, 0.31, 1)
	button.caret = button:CreateTexture(nil, "OVERLAY")
	button.caret:SetSize(J.CARET_SIZE, J.CARET_SIZE)
	button.caret:SetPoint("RIGHT", button, "RIGHT", -7, 0)
	J.SetCaret(button.caret, true)
	local text = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	text:SetPoint("LEFT", button, "LEFT", 8, 0)
	text:SetPoint("RIGHT", button.caret, "LEFT", -4, 0)
	text:SetHeight(12)
	text:SetJustifyH("LEFT")
	button:SetFontString(text)
	J.CreateHighlight(button)
	local function draw() button:SetText(J.Target.Text()) end
	button:SetScript("OnShow", draw)
	button:SetScript("OnHide", function (self) if menu and menu.owner == self then menu:Hide() end end)
	button:SetScript("OnClick", function (self)
		PlaySound("igMainMenuOptionCheckBoxOn")
		if not menu then makeMenu() end
		if menu:IsShown() then menu:Hide() return end
		menu.owner = self
		menu:SetScale(self:GetEffectiveScale() / UIParent:GetEffectiveScale())
		menu:ClearAllPoints()
		menu:SetPoint("TOPRIGHT", self, "BOTTOMRIGHT", 0, -2)
		menu.Draw()
		menu:Show()
	end)
	J.SetTooltip(button, "Whom the numbers on this page are worked out against, and from which side. Every page that has this button uses the same choice.")
	J.On("STATS_TARGET", draw)
	draw()
	return button
end

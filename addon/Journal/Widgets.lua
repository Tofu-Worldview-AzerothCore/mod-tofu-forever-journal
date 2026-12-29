-- Journal widgets (from RetailProfessions): buttons, inputs, panes, tabs, dropdowns, scroll
-- areas and item buttons. Stock Blizzard frames, dressed in DragonUI's retail art when DragonUI is
-- loaded.

local J = Journal

local nameCounter = 0
local function uniqueName(base)
	nameCounter = nameCounter + 1
	return "Journal" .. base .. nameCounter
end
J.UniqueName = uniqueName

-- A sub-version of something of the core's (a facet, an order, a kind of model viewer): changes, and everything else from base. The one way a page varies what it shares: J.Derive(J.FACETS.expansion, { tip = "..." }).
function J.Derive(base, changes)
	return setmetatable(changes or {}, { __index = base })
end

-----------------------------------------
-- DragonUI, if it's there and new enough to carry the helpers we borrow

-- DragonUI's nine-slice helper: DragonUI_NineSlice since DragonUI's 2026 rewrite, NineSliceUtils
-- before it.
local NineSliceUtils = _G.DragonUI_NineSlice or _G.NineSliceUtils

function J.Dragon()
	local D = _G.DragonUI
	if D and D._dir and D.atlasinfo and D.SafeSetAtlas and D.SkinRedButton and NineSliceUtils
			and D.CharacterPanel and D.CharacterPanel.ReskinTab then
		return D, D.CharacterPanel
	end
end

local function solid(host, layer, r, g, b, a, sublevel)
	local tex = host:CreateTexture(nil, layer, nil, sublevel)
	tex:SetTexture(r, g, b, a)
	return tex
end

local function tiled(host, layer, sublevel, file)
	local tex = host:CreateTexture(nil, layer, nil, sublevel)
	tex:SetTexture(file, "REPEAT", "REPEAT")
	tex:SetHorizTile(true)
	tex:SetVertTile(true)
	return tex
end

-----------------------------------------
-- window chrome and panes

-- Without DragonUI every window is a stock Blizzard dialog frame: the dialog-box border and
-- background with the gold header plate for its title.
local DIALOG_BACKDROP = {
	bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
	edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
	tile = true, tileSize = 32, edgeSize = 32,
	insets = { left = 11, right = 12, top = 12, bottom = 11 },
}

-- Dresses a window and gives it a title (frame.title), a close button (frame.closeButton) and a
-- title bar to drag it by. DragonUI's metal frame on rock when DragonUI is loaded, otherwise the
-- stock dialog frame. opts = { portrait = round portrait top-left (frame.portrait, DragonUI only;
-- set it with J.SetPortrait), closeName = global name for the close button, onMoved = fn }.
-- Returns true with DragonUI, and the y offset content starts at.
-- The stock header plaque (UI-DialogBox-Header, 256 x 64): the outer HEADER_EDGE of its width on each side is clear, the end caps are HEADER_CAP wide, and HEADER_MIN and HEADER_PAD are the plaque's least inner width and the room either side of the title, in UI units.
local HEADER_SCALE, HEADER_EDGE, HEADER_CAP, HEADER_MIN, HEADER_PAD = 1.2, 0.235, 0.3, 190, 26

function J.DressWindow(frame, opts)
	opts = opts or {}
	local D, CP = J.Dragon()
	local close = CreateFrame("Button", opts.closeName, frame, "UIPanelCloseButton")
	frame.closeButton = close

	-- Tofu (Shell, PvP silo build 1): an opaque base under the window's own background, so nothing behind the window shows through (Chris, 2026-12-20).
	local base = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
	base:SetTexture(0.06, 0.05, 0.04, 1)
	frame.opaqueBase = base

	if D then
		base:SetPoint("TOPLEFT", frame, "TOPLEFT", 2, -21)
		base:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -2, 2)
		local rock = tiled(frame, "BACKGROUND", -7, D._dir .. "UI\\ui-background-rock")
		rock:SetPoint("TOPLEFT", frame, "TOPLEFT", 2, -21)
		rock:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -2, 2)

		local streaks = frame:CreateTexture(nil, "BACKGROUND", nil, -6)
		if D:SafeSetAtlas(streaks, "_UI-Frame-TopTileStreaks") then
			streaks:SetHorizTile(true)
			streaks:SetHeight(43)
			streaks:SetPoint("TOPLEFT", frame, "TOPLEFT", 6, -21)
			streaks:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -2, -21)
		else
			streaks:Hide()
		end

		-- On its own frame above the content, so no child panel draws over the metal.
		local chrome = CreateFrame("Frame", nil, frame)
		chrome:SetAllPoints(frame)
		chrome:SetFrameLevel(frame:GetFrameLevel() + 30)
		chrome:EnableMouse(false)
		local layout = opts.portrait and NineSliceUtils.GetLayout("PortraitFrameTemplate")
			or NineSliceUtils.GetLayout("NoPortraitFrameTemplate") or NineSliceUtils.GetLayout("PortraitFrameTemplate")
		NineSliceUtils.ApplyLayout(chrome, layout)
		frame.chrome = chrome
		if opts.portrait then
			-- Where DragonUI's spellbook puts its portrait, under the frame's ring.
			frame.portrait = chrome:CreateTexture(nil, "ARTWORK")
			frame.portrait:SetSize(58, 58)
			frame.portrait:SetPoint("TOPLEFT", frame, "TOPLEFT", -2, 6)
		end

		frame.title = chrome:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		frame.title:SetPoint("TOP", frame, "TOP", 0, -5)
		close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 2, 2)
		if CP.ModernizeCloseButton then
			CP.ModernizeCloseButton(close, chrome, 1, 0)
			close:SetFrameLevel(chrome:GetFrameLevel() + 5)
		end
	else
		base:SetPoint("TOPLEFT", frame, "TOPLEFT", 11, -12)
		base:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -12, 11)
		frame:SetBackdrop(DIALOG_BACKDROP)
		frame.chrome = frame
		-- Tofu (Shell): the stock header plaque in three slices, its ends at the art's own proportions and its middle stretched, so it grows with the title instead of the title running past it (Chris, 2026-12-21). HEADER_SCALE makes it a little larger than stock.
		local header = CreateFrame("Frame", nil, frame)
		header:SetHeight(64 * HEADER_SCALE)
		header:SetPoint("TOP", frame, "TOP", 0, 14)
		local file = "Interface\\DialogFrame\\UI-DialogBox-Header"
		local capW = 256 * HEADER_CAP * HEADER_SCALE
		local left = header:CreateTexture(nil, "ARTWORK")
		left:SetTexture(file)
		left:SetTexCoord(0, HEADER_CAP, 0, 1)
		left:SetPoint("TOPLEFT") left:SetPoint("BOTTOMLEFT")
		left:SetWidth(capW)
		local right = header:CreateTexture(nil, "ARTWORK")
		right:SetTexture(file)
		right:SetTexCoord(1 - HEADER_CAP, 1, 0, 1)
		right:SetPoint("TOPRIGHT") right:SetPoint("BOTTOMRIGHT")
		right:SetWidth(capW)
		local middle = header:CreateTexture(nil, "ARTWORK")
		middle:SetTexture(file)
		middle:SetTexCoord(HEADER_CAP, 1 - HEADER_CAP, 0, 1)
		middle:SetPoint("TOPLEFT", left, "TOPRIGHT") middle:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT")
		frame.header = header
		frame.title = header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		frame.title:SetPoint("TOP", header, "TOP", 0, -17)
		close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -4, -4)
	end

	-- frame:SetTitleText(text): the title, with the stock plaque sized to it.
	function frame:SetTitleText(text)
		self.title:SetText(text or "")
		if self.header then
			local inside = math.max(HEADER_MIN, math.ceil(self.title:GetStringWidth() or 0) + 2 * HEADER_PAD)
			self.header:SetWidth(inside + 2 * 256 * HEADER_EDGE * HEADER_SCALE)
		end
	end

	local dragBar = CreateFrame("Frame", nil, frame)
	dragBar:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, D and 0 or 12)
	dragBar:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -30, 0)
	dragBar:SetHeight(D and 24 or 36)
	dragBar:EnableMouse(true)
	dragBar:RegisterForDrag("LeftButton")
	dragBar:SetScript("OnDragStart", function () frame:StartMoving() end)
	dragBar:SetScript("OnDragStop", function ()
		frame:StopMovingOrSizing()
		if opts.onMoved then opts.onMoved() end
	end)

	return D and true or false, D and -28 or -32
end

-- A round picture of an icon, as portraits and retail's recipe icons are drawn.
function J.SetPortrait(texture, path)
	if not texture then return end
	if path and SetPortraitToTexture then
		texture:SetTexCoord(0, 1, 0, 1)
		SetPortraitToTexture(texture, path)
	else
		texture:SetTexture(path)
	end
end

-- The stock options box (OptionsBoxTemplate: the tooltip border in 0.4 grey, insets 5), filled
-- with the tooltip background in dark grey so a list reads on the dialog.
local OPTIONS_BOX_BACKDROP = {
	bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
	edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
	tile = true, tileSize = 16, edgeSize = 16,
	insets = { left = 5, right = 5, top = 5, bottom = 5 },
}

-- A recessed pane: retail's InsetFrameTemplate's gold trim with DragonUI, the stock tooltip border without. Either way it is the outline only, with no fill, so the window shows through: a filled pane (DragonUI's marble, or the stock 0.1 gray) made every page look grayed out (Chris, 2026-12-22).
function J.CreateInset(parent)
	local pane = CreateFrame("Frame", nil, parent)
	local D = J.Dragon()
	if D then
		NineSliceUtils.ApplyLayout(pane, NineSliceUtils.GetLayout("InsetFrameTemplate"))
		J.LevelInset(pane, pane:GetFrameLevel())
	else
		pane:SetBackdrop(OPTIONS_BOX_BACKDROP)
		pane:SetBackdropColor(0, 0, 0, 0)
		pane:SetBackdropBorderColor(0.4, 0.4, 0.4, 1)
	end
	return pane
end

-- Sets an inset's frame level and every child frame's (DragonUI's border pieces) to that same level, so its border never draws above frames placed one level higher (a page's text over its cards).
function J.LevelInset(pane, level)
	pane:SetFrameLevel(level)
	for _, child in ipairs({ pane:GetChildren() }) do child:SetFrameLevel(level) end
end

-- The stock category bar (the Currency tab's headers) behind a header row, for the look without
-- DragonUI.
function J.CreateHeaderBand(host)
	local file = "Interface\\TokenFrame\\UI-TokenFrame-CategoryButton"
	local right = host:CreateTexture(nil, "BACKGROUND")
	right:SetTexture(file)
	right:SetTexCoord(0, 0.14453125, 0.296875, 0.578125)
	-- At the art's own 18px height, centred on the row, so the bevel isn't stretched.
	right:SetSize(37, 18)
	right:SetPoint("RIGHT", host, "RIGHT")
	local left = host:CreateTexture(nil, "BACKGROUND")
	left:SetTexture(file)
	left:SetTexCoord(0, 1, 0, 0.28125)
	left:SetHeight(18)
	left:SetPoint("LEFT", host, "LEFT")
	left:SetPoint("RIGHT", right, "LEFT")
	return left, right
end

-- A FauxScrollFrame's bar: DragonUI's thin one, or the stock one.
function J.SkinScrollBar(scroll, scrollName)
	local bar = _G[scrollName .. "ScrollBar"]
	if not bar then return end
	local _, CP = J.Dragon()
	if CP and CP.ReskinScrollBar then
		pcall(CP.ReskinScrollBar, scroll, scroll, -7, 18, -7, true)
		-- DragonUI moves its grip from a hook on the scroll frame's OnVerticalScroll, which our lists
		-- replace with SetScript afterwards; the slider's own value change still reaches it.
		if CP.SyncScrollThumb then
			bar:HookScript("OnValueChanged", function () CP.SyncScrollThumb(scroll) end)
		end
	end
	-- Otherwise the stock scroll bar stays as it is.
end

-----------------------------------------
-- controls

function J.SetEnabled(control, enabled)
	if enabled then control:Enable() else control:Disable() end
end

function J.CreateButton(parent, text, width, height)
	local btn = CreateFrame("Button", uniqueName("Button"), parent, "UIPanelButtonTemplate")
	btn:SetSize(width or 100, height or 22)
	btn:SetText(text or "")
	local D = J.Dragon()
	if D then D.SkinRedButton(btn) end
	return btn
end

-- The "Work in Progress" notice (Chris, 2026-12-25): covers host, a page's view or one card, dims it, and takes its clicks until Okay closes it. Whoever makes one shows it again each time its sub-tab opens. small: the box for a card. Returns the frame; notice:SetNote(text) changes its text, notice.onClose() runs after Okay.
function J.CreateWorkNotice(host, text, small)
	local cover = J.CreateCover(host, small and 420 or 380, small and 118 or 150, small and 0 or 20, small)
	local box = cover.box
	local title = box:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	title:SetPoint("TOP", box, "TOP", 0, small and -12 or -24)
	title:SetText("Work in Progress")
	local note = box:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	note:SetPoint("TOP", title, "BOTTOM", 0, small and -6 or -10)
	note:SetWidth(small and 390 or 320)
	note:SetText(text)
	local okay = J.CreateButton(box, OKAY or "Okay", 110, small and 22 or 24)
	okay:SetPoint("BOTTOM", box, "BOTTOM", 0, small and 10 or 20)
	okay:SetScript("OnClick", function ()
		cover:Hide()
		if cover.onClose then cover.onClose() end
	end)
	function cover:SetNote(t) note:SetText(t) end
	return cover
end

local function skinInput(eb)
	local D = J.Dragon()
	if not D then return end
	local regions = { eb:GetRegions() }
	for i = 1, #regions do
		local r = regions[i]
		if r:GetObjectType() == "Texture" then
			local path = r:GetTexture()
			if type(path) == "string" and path:lower():find("common%-input%-border") then
				r:SetTexture(0, 0, 0, 0.55)
			end
		end
	end
end

function J.CreateEditBox(parent, width, numeric)
	local eb = CreateFrame("EditBox", uniqueName("EditBox"), parent, "InputBoxTemplate")
	eb:SetSize(width or 120, 20)
	-- InputBoxTemplate's boxes take the keyboard as soon as they exist; ours only when clicked.
	eb:SetAutoFocus(false)
	eb:ClearFocus()
	if numeric then eb:SetNumeric(true) end
	eb:SetScript("OnEscapePressed", function (self) self:ClearFocus() end)
	eb:SetScript("OnEnterPressed", function (self) self:ClearFocus() end)
	skinInput(eb)
	return eb
end

function J.CreateCheck(parent, label)
	local name = uniqueName("Check")
	local cb = CreateFrame("CheckButton", name, parent, "UICheckButtonTemplate")
	cb:SetSize(24, 24)
	local text = _G[name .. "Text"]
	text:SetText(label or "")
	text:SetFontObject(GameFontHighlightSmall)
	cb.label = text
	local _, CP = J.Dragon()
	if CP and CP.SkinCheckbox then CP.SkinCheckbox(cb) end
	return cb
end

-- A square item button with a quality border.
function J.CreateItemButton(parent, size)
	local btn = CreateFrame("Button", nil, parent)
	btn:SetSize(size or 37, size or 37)
	btn.icon = btn:CreateTexture(nil, "ARTWORK")
	btn.icon:SetAllPoints(btn)
	btn.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	btn.border = btn:CreateTexture(nil, "OVERLAY")
	btn.border:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
	btn.border:SetBlendMode("ADD")
	btn.border:SetPoint("CENTER", btn, "CENTER")
	btn.border:SetSize((size or 37) * 1.8, (size or 37) * 1.8)
	btn.border:Hide()
	btn.count = btn:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
	btn.count:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -2, 2)
	local hl = btn:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints(btn)
	hl:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
	hl:SetBlendMode("ADD")

	btn.SetItem = function (self, texture, quality, count)
		self.icon:SetTexture(texture)
		if quality and quality >= 2 then
			local r, g, b = J.QualityColor(quality)
			self.border:SetVertexColor(r, g, b)
			self.border:Show()
		else
			self.border:Hide()
		end
		self.count:SetText(count and count > 1 and count or "")
	end
	return btn
end

-----------------------------------------
-- journal widgets

-- A tab along the top of a pane. The stock top tab (TabButtonTemplate) without DragonUI, a red
-- DragonUI button with a gold edge for the selected one with it.
function J.CreateTab(parent, text, onClick)
	local D = J.Dragon()
	local tab
	if D then
		tab = J.CreateButton(parent, text, 80, 22)
		tab:SetWidth(math.max(70, tab:GetFontString():GetStringWidth() + 24))
		tab.edge = CreateFrame("Frame", nil, tab)
		tab.edge:SetPoint("TOPLEFT", tab, "TOPLEFT", -3, 3)
		tab.edge:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", 3, -3)
		tab.edge:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12 })
		tab.edge:SetBackdropBorderColor(1, 0.82, 0, 1)
		tab.edge:Hide()
		function tab:SetSelected(selected)
			if selected then self.edge:Show() else self.edge:Hide() end
		end
	else
		tab = CreateFrame("Button", uniqueName("Tab"), parent, "TabButtonTemplate")
		tab:SetText(text)
		PanelTemplates_TabResize(tab, 4)
		function tab:SetSelected(selected)
			if selected then PanelTemplates_SelectTab(self) else PanelTemplates_DeselectTab(self) end
		end
	end
	tab:SetScript("OnClick", function (self)
		PlaySound("igCharacterInfoTab")
		onClick(self)
	end)
	return tab
end

-- A button that opens a menu (EasyMenu) under itself: "Classic", "10 Player", "All Classes".
-- items() returns the EasyMenu entries when it opens.
local menuFrame = CreateFrame("Frame", "JournalMenu", UIParent, "UIDropDownMenuTemplate")

function J.CreateDropdown(parent, width, items)
	local btn = J.CreateButton(parent, "", width or 120, 22)
	local arrow = btn:CreateTexture(nil, "OVERLAY")
	arrow:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow")
	arrow:SetSize(10, 12)
	arrow:SetPoint("RIGHT", btn, "RIGHT", -6, 0)
	local fs = btn:GetFontString()
	if fs then
		fs:ClearAllPoints()
		fs:SetPoint("LEFT", btn, "LEFT", 8, 0)
		fs:SetPoint("RIGHT", arrow, "LEFT", -2, 0)
	end
	btn:SetScript("OnClick", function (self)
		if DropDownList1 and DropDownList1:IsShown() and menuFrame.owner == self then
			CloseDropDownMenus()
			return
		end
		menuFrame.owner = self
		EasyMenu(items(), menuFrame, self, 0, 0, "MENU")
	end)
	return btn
end

-- Tofu (Shell): the Sync row at the top of a sub-tab's page (Chris, 2026-12-21, chosen from mockups over Sync in the title bar): Auto-sync and Sync now at the right, and at the left a red text only while the character is out of sync. The row stays when there is no text. The page's scroll area starts J.SYNC_BAR_HEIGHT lower. spec:
--   notice = fn() -> text or nil     what to say while this character is out of sync
--   tip = fn() -> text               Sync now's hover: what it copies
--   blocked = fn() -> reason or nil  why Sync can't run right now (grays both out, and says why on hover)
--   run = fn()                       Sync now
--   auto = { get = fn() -> true, false, or nil (not known yet: hidden), set = fn(on), tip = text } or nil
-- bar:Refresh() after anything those read changes; J.RefreshTitleSync() refreshes every row on screen too.
J.SYNC_BAR_HEIGHT = 26
J.syncBars = {}

function J.CreateSyncBar(parent, spec)
	local bar = CreateFrame("Frame", nil, parent)
	bar:SetPoint("TOPLEFT", parent, "TOPLEFT", 8, -4)
	bar:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -8, -4)
	bar:SetHeight(J.SYNC_BAR_HEIGHT - 4)
	local button = J.CreateButton(bar, "Sync now", 86, 20)
	button:SetPoint("RIGHT", bar, "RIGHT", 0, 0)
	local auto = J.CreateCheck(bar, "Auto-sync")
	local text = bar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	text:SetPoint("LEFT", bar, "LEFT", 4, 0)
	text:SetHeight(20)
	text:SetJustifyH("LEFT")
	text:SetTextColor(1, 0.35, 0.3)
	bar.button, bar.auto, bar.text = button, auto, text

	local function hover(control, title, body)
		-- hover still says why a grayed-out control is off (where the client has the call)
		if control.SetMotionScriptsWhileDisabled then control:SetMotionScriptsWhileDisabled(true) end
		control:SetScript("OnEnter", function (self)
			GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
			GameTooltip:AddLine(title)
			local why = spec.blocked and spec.blocked()
			if why then GameTooltip:AddLine(why, 1, 0.3, 0.3, true) end
			local line = body()
			if line and line ~= "" then GameTooltip:AddLine(line, 1, 1, 1, true) end
			GameTooltip:Show()
		end)
		control:SetScript("OnLeave", function () GameTooltip:Hide() end)
	end
	hover(button, "Sync now", function () return spec.tip and spec.tip() end)
	hover(auto, "Auto-sync", function () return spec.auto and spec.auto.tip end)
	button:SetScript("OnClick", function ()
		if not (spec.blocked and spec.blocked()) then spec.run() end
	end)
	auto:SetScript("OnClick", function (self)
		if spec.auto then spec.auto.set(self:GetChecked() and true or false) end
	end)

	function bar:Refresh()
		local why = spec.blocked and spec.blocked()
		J.SetEnabled(button, not why)
		local on = spec.auto and spec.auto.get()
		if on == nil then
			auto:Hide()
			text:SetPoint("RIGHT", button, "LEFT", -8, 0)
		else
			auto:ClearAllPoints()
			auto:SetPoint("RIGHT", button, "LEFT", -(math.ceil(auto.label:GetStringWidth() or 50) + 12), 0)
			auto:SetChecked(on and true or false)
			J.SetEnabled(auto, not why)
			auto:Show()
			text:SetPoint("RIGHT", auto, "LEFT", -8, 0)
		end
		text:SetText(spec.notice and spec.notice() or "")
	end
	table.insert(J.syncBars, bar)
	return bar
end

-- The headings that divide a detail panel, small gold capitals over a thin rule: the achievement panel's (TofuAccomplish.lua) and the quest pane's (TofuQuestLog.lua). J.CreateDividers(parent): d:Reset(), then d:Put(text, y, width, x) places one y below parent's top (x from its left, 0 when left out) and returns the y under it.
function J.CreateDividers(parent)
	local d = {}
	local pool = J.CreatePool(function ()
		local h = CreateFrame("Frame", nil, parent)
		h.text = h:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		h.text:SetPoint("TOPLEFT", h, "TOPLEFT", 0, 0)
		h.text:SetJustifyH("LEFT")
		h.text:SetTextColor(1, 0.82, 0)
		h.rule = h:CreateTexture(nil, "ARTWORK")
		h.rule:SetTexture(1, 0.82, 0, 0.25)
		h.rule:SetHeight(1)
		h.rule:SetPoint("BOTTOMLEFT", h, "BOTTOMLEFT", 0, 0)
		h.rule:SetPoint("BOTTOMRIGHT", h, "BOTTOMRIGHT", 0, 0)
		return h
	end)
	function d:Reset() pool:Reset() end
	function d:Put(text, y, width, x)
		local h = pool:Get()
		y = y + 6
		h:ClearAllPoints()
		h:SetPoint("TOPLEFT", parent, "TOPLEFT", x or 0, -y)
		h.text:SetWidth(width)
		h.text:SetText(text)
		local height = (h.text:GetStringHeight() or 10) + 3
		h:SetSize(width, height)
		return y + height + 5
	end
	return d
end

-- The one expand and collapse arrow of the Journal (Chris, 2026-12-24 and 2026-12-26): a small button, its arrow right while closed and down while open. Both are the chat window's scroll down button, cropped to its edge, and turned a quarter for closed. texture is square, J.CARET_SIZE across; a texture used for anything else afterwards needs its SetTexCoord set again.
J.CARET_SIZE = 12
local CARET_LEFT, CARET_RIGHT, CARET_TOP, CARET_BOTTOM = 3 / 32, 28 / 32, 4 / 32, 27 / 32
function J.SetCaret(texture, open)
	texture:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up")
	if open then
		texture:SetTexCoord(CARET_LEFT, CARET_RIGHT, CARET_TOP, CARET_BOTTOM)
	else -- the corners in the client's order: upper left, lower left, upper right, lower right
		texture:SetTexCoord(CARET_RIGHT, CARET_TOP, CARET_LEFT, CARET_TOP, CARET_RIGHT, CARET_BOTTOM, CARET_LEFT, CARET_BOTTOM)
	end
end

-- A scrolling area for content of any height: content is the child to put things on; call
-- area:SetContentHeight(h) after laying it out.
function J.CreateScrollArea(parent)
	local name = uniqueName("Scroll")
	local scroll = CreateFrame("ScrollFrame", name, parent, "UIPanelScrollFrameTemplate")
	local content = CreateFrame("Frame", nil, scroll)
	content:SetSize(10, 10)
	scroll:SetScrollChild(content)
	scroll.content = content
	scroll:EnableMouseWheel(true)
	scroll:SetScript("OnSizeChanged", function (self, w)
		content:SetWidth(math.max(10, (w or self:GetWidth()) - 4))
	end)
	local _, CP = J.Dragon()
	if CP and CP.ReskinScrollBar then pcall(CP.ReskinScrollBar, scroll, scroll, -7, 18, -7, true) end
	-- The scroll child always draws at full brightness and above the scroll bar and any skin art: whatever a skin does to the scroll frame's alpha or levels, the page is never dimmed (Chris's screenshot, 2026-12-21: every page in the scroll area at about a third of its brightness under DragonUI). A fade asked of the scroll frame goes to its scroll bar.
	local bar = _G[name .. "ScrollBar"]
	local setAlpha = scroll.SetAlpha
	setAlpha(scroll, 1)
	content:SetAlpha(1)
	scroll.SetAlpha = function (_, a) if bar then bar:SetAlpha(a) end end
	content.SetAlpha = function () end
	if bar then bar:SetFrameLevel(scroll:GetFrameLevel() + 1) end
	content:SetFrameLevel(scroll:GetFrameLevel() + 3)

	function scroll:SetContentHeight(h)
		content:SetHeight(math.max(1, h))
		self:UpdateScrollChildRect()
		local maxScroll = math.max(0, h - self:GetHeight())
		if self:GetVerticalScroll() > maxScroll then self:SetVerticalScroll(maxScroll) end
		if bar then
			if maxScroll > 0 then bar:Show() else bar:Hide() end
		end
	end

	function scroll:ScrollToTop()
		self:SetVerticalScroll(0)
	end
	return scroll
end

-- A pool of frames made on demand: pool:Get() hands out the next one, pool:Reset() hides them all.
function J.CreatePool(make)
	local pool = { items = {}, used = 0 }
	function pool:Get()
		self.used = self.used + 1
		local item = self.items[self.used]
		if not item then
			item = make()
			self.items[self.used] = item
		end
		item:Show()
		return item
	end
	function pool:Reset()
		for i = 1, #self.items do self.items[i]:Hide() end
		self.used = 0
	end
	return pool
end

-- For a page that asks the server before it can draw: wait.Start() calls show(), which says so, only after J.WAIT_DELAY seconds, so that a quick answer never flashes a "Loading..."; wait.Stop() when the page has something to show. Until then what was on screen stays.
J.WAIT_DELAY = 0.4
function J.CreateWait(show)
	local wait, turn, waiting = {}, 0, false
	function wait.Start()
		if waiting then return end
		waiting, turn = true, turn + 1
		local mine = turn
		J.After(J.WAIT_DELAY, function () 
			if not waiting or mine ~= turn then return end
			waiting = false -- shown, or the page was closed: the next Start counts anew
			show()
		end)
	end
	function wait.Stop() waiting = false end
	return wait
end

-- Puts a tooltip on a frame: text is a string or fn(tooltip).
function J.SetTooltip(frame, text, anchor)
	frame:SetScript("OnEnter", function (self)
		GameTooltip:SetOwner(self, anchor or "ANCHOR_RIGHT")
		if type(text) == "function" then text(GameTooltip, self) else GameTooltip:SetText(text, 1, 1, 1, 1, true) end
		GameTooltip:Show()
	end)
	frame:SetScript("OnLeave", function () GameTooltip:Hide() end)
end

-- Whether Shift-compare is safe for this item. The 3.3.5 client crashes (#132 at 0x00620727)
-- when it compares against worn gear whose item record isn't in its cache yet, which is
-- common right after the cache is wiped. Anything missing is queried; the next hover compares.
function J.CanCompare(entry)
	local ready = GetItemInfo(entry) ~= nil
	if not ready then J.QueryItem(entry) end
	for slot = 1, 19 do
		local worn = GetInventoryItemID("player", slot)
		if worn and not GetItemInfo(worn) then
			J.QueryItem(worn)
			ready = false
		end
	end
	return ready
end

-- An item's tooltip, with the gear you wear beside it while Shift is held.
function J.ShowItemTooltip(owner, entry)
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	GameTooltip:SetHyperlink("item:" .. entry)
	if IsShiftKeyDown() and GameTooltip_ShowCompareItem and J.CanCompare(entry) then GameTooltip_ShowCompareItem(GameTooltip) end
	GameTooltip:Show()
end

-- Clicks on an item: Shift links it in chat, Ctrl tries it on.
function J.HandleItemClick(entry, name, quality)
	local link = J.ItemLink(entry, name, quality)
	if IsModifiedClick("CHATLINK") then
		if not ChatEdit_InsertLink(link) then ChatFrame_OpenChat(link) end
		return true
	elseif IsModifiedClick("DRESSUP") then
		DressUpItemLink(link)
		return true
	end
	return false
end

-- How many rows of a list fit in host, less pad for its border. rows grows to that many, make(i) making each, and the ones past it are hidden; the caller hides the ones it has no entry for. Asked at every draw: before the window is first laid out host has no height and 10 is the answer, and redraw() runs when it gets another height.
function J.FitRows(rows, host, rowHeight, make, redraw, pad)
	local height = host:GetHeight() or 0
	local n = height > 1 and math.max(1, math.floor((height - (pad or 12)) / rowHeight)) or 10
	for i = #rows + 1, n do rows[i] = make(i) end
	for i = n + 1, #rows do rows[i]:Hide() end
	rows.fits = height
	if not rows.watched then
		rows.watched = true
		local function resized(self) if math.abs((self:GetHeight() or 0) - rows.fits) > 1 then redraw() end end
		if host:GetScript("OnSizeChanged") then host:HookScript("OnSizeChanged", resized) else host:SetScript("OnSizeChanged", resized) end
	end
	return n
end

-- The one button that opens or closes everything a page can fold: "Expand all" while isOpen() is false, else "Collapse all"; toggle(open) does it. button:Update() after isOpen's answer changed otherwise.
function J.CreateFoldButton(parent, isOpen, toggle)
	local b = J.CreateButton(parent, "", 104, 22)
	b.caret = b:CreateTexture(nil, "OVERLAY")
	b.caret:SetSize(J.CARET_SIZE, J.CARET_SIZE)
	b.caret:SetPoint("LEFT", b, "LEFT", 8, 0)
	function b:Update()
		local open = isOpen() and true or false
		J.SetCaret(self.caret, open)
		self:SetText(open and "   Collapse all" or "   Expand all")
	end
	b:SetScript("OnClick", function (self)
		PlaySound("igMainMenuOptionCheckBoxOn")
		toggle(not isOpen())
		self:Update()
	end)
	b:Update()
	return b
end

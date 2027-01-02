-- The Journal's core: the headings, rows, and links of every side panel, in one look (Chris, 2026-12-30). A page says what a row is; how it looks is one table here, so a change to it changes every page.
--
-- The looks (J.PANEL_LOOKS): "standard" is what every page has. The others are the formats pages had before 2026-12-30, each once, to go back to:
--   one page back to an old look      J.PANEL_LOOK_OF.<sub-tab key> = "<look>"
--   an old look for every page        J.PANEL_LOOK = "<look>"
--   to try one in the game            /jlook <look>, /jlook <look> here (the sub-tab shown alone), /jlook off; without a word it lists them
--
--   J.CreatePanelRows(host, opts)     once for a panel: adds the functions below to host. host is a detail panel (J.CreateDetailPanel), or a table of the page's own with content (the frame), and y, width, and x (where the next line starts, the room there is, and how far right), which the page sets before it draws and may change for a second column.
--                                     opts: page (the sub-tab's key), redraw() (draws the panel again), folds() (a table to keep what was clicked in; a detail panel has its own), level() (optional, a frame level for the rows), fixed (true: its headings have no arrow and never close, in any look; then folds is needed for host.Opens alone)
--     host.Reset()                    a table of the page's own only: empties it, before a draw
--     host.Fold(key, text, figure, indent, count)   the heading of a section that a click closes and opens; returns whether it is open: write what is in it only then. count: how many rows it has; past J.PANEL_LONG it starts closed
--     host.Row(o)                     a row that is a link as a whole; returns it. o:
--                                       text or name, desc (a gray second line), figure (at the right), tags (framed words after the name), indent
--                                       icon with coords, or done (true or false: a check mark), or columns(mark, icon), a function that paints both
--                                       item with quality (its tooltip, Shift, Ctrl, and its page at a click), click, tip (a text, or a function that adds to the tooltip)
--                                       color, dim (gray, the icon too), locked (gray with a padlock), lit (a gold band)
--                                       open (true or false: the arrow) with toggle(); with a click of its own only the arrow opens it
--                                       bar = { done, total } (a progress bar under it), tint (the icon's color)
--                                       enter, leave (what else happens under the mouse), action (the word on its button in a look with buttons)
--     host.Opens(key, o, open)        a row that a click opens and closes, closed at first unless open; returns whether it is open
--     host.Sources(list, state, indent, change)   J.SourceLines (CoreSources.lua) as rows: list is J.GroupSources', state the page's table; change(o, line), optional, changes a row before it is drawn
--     host.Head(icon, name, kind, color, dim, click, tip)   the top: the icon in its box, the name, and under it what it is; dim: a gray icon; click: the top is a button, which tip describes
--     host.SlotHead(o)                the same with a slot for the icon: o = { item, state (J.CreateItemSlot's), name, text, color, tip(tooltip), click(), drop() }
--     host.Text(text, r, g, b, indent, font)   a line of text, small without a font
--   Links, each the o of host.Row, with o.<field> = what else the page knows; one look, hover, and click for each kind of thing everywhere:
--     J.ItemRow(item, more), J.QuestRow(id, name, more), J.VendorRow(kind, id, vendor, wanted, more), J.InstanceRow(id, name, extra, more), J.AchievementRow(id, more)

local J = Journal

-- font, small: of the name and of the second line. icon, tall: an icon's size without and with a second line. least: a row's height. link, plain: the color of what a click opens and of what only tells. wrap: a long name takes more lines, else it is cut.
-- folds: headings open and close. closed: they start closed. joined: the figure follows the second line. frame: a border around the icon. button: the click is on a small button, not on the row. done: the color of a finished one.
local GOLD, WHITE = { 1, 0.82, 0 }, { 1, 1, 1 }
J.PANEL_LOOKS = {
	standard = { about = "every page since 2026-12-30, World Events and Currencies before", font = "GameFontNormal", icon = 18, tall = 28, least = 22, link = GOLD, plain = WHITE, wrap = true, folds = true },
	pane = { about = "Quests before 2026-12-30", font = "GameFontHighlight", icon = 18, tall = 18, least = 22, link = WHITE, plain = WHITE, wrap = true, joined = true },
	ledger = { about = "Reputations before 2026-12-30", font = "GameFontHighlight", icon = 18, tall = 28, least = 22, link = WHITE, plain = WHITE, folds = true, closed = true },
	compact = { about = "Compendium, Gear Vault, and the battleground maps before 2026-12-30", font = "GameFontHighlightSmall", icon = 16, tall = 16, least = 18, link = { 0.5, 0.75, 1 }, plain = WHITE, wrap = true },
	checklist = { about = "Achievements before 2026-12-30", font = "GameFontHighlightSmall", icon = 16, tall = 16, least = 16, link = { 0.85, 0.85, 0.85 }, plain = { 0.85, 0.85, 0.85 }, done = { 0.4, 1, 0.4 }, wrap = true },
	tiles = { about = "Professions before 2026-12-30", font = "GameFontHighlight", icon = 26, tall = 26, least = 32, link = WHITE, plain = WHITE, frame = true },
	buttons = { about = "Rares, Critters, and Badges and Emblems before 2026-12-30", font = "GameFontHighlightSmall", icon = 16, tall = 16, least = 22, link = { 0.9, 0.9, 0.9 }, plain = { 0.9, 0.9, 0.9 }, wrap = true, button = true },
}
J.PANEL_LOOK = "standard"
J.PANEL_LOOK_OF = {}
J.PANEL_LONG = 10

local READY, NOT_READY = "Interface\\RaidFrame\\ReadyCheck-Ready", "Interface\\Buttons\\UI-CheckBox-Up"
local STEP = J.CARET_SIZE + 4 -- the arrow's room

local hosts = {}
function J.PanelLook(page)
	local tried = JournalDB and JournalDB.panelLooks or {}
	return J.PANEL_LOOKS[tried[page] or tried.all or J.PANEL_LOOK_OF[page] or J.PANEL_LOOK] or J.PANEL_LOOKS.standard
end

-----------------------------------------
-- one row

local function hover(b)
	local o = b.line
	if o.enter then o.enter() end
	if o.item then
		J.ShowItemTooltip(b, o.item)
	elseif o.tip then
		GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
		GameTooltip:SetText(o.name or o.text, 1, 0.82, 0, 1, true)
	else
		return
	end
	if type(o.tip) == "function" then o.tip(GameTooltip) elseif o.tip then GameTooltip:AddLine(o.tip, 0.6, 0.8, 1, true) end
	if o.item and not o.click then J.AddCollectionLine(GameTooltip, o.item) end
	GameTooltip:Show()
end

local function act(b)
	local o = b.line
	if o.item and J.HandleItemClick(o.item, o.name, o.quality) then return end
	if o.click then J.Step(o.click) elseif o.toggle then o.toggle() elseif o.item then J.OpenItemClick(o.item, o.name, o.quality) end
end

local function makeRow(content)
	local b = CreateFrame("Button", nil, content)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b.band = b:CreateTexture(nil, "BACKGROUND")
	b.band:SetAllPoints(b)
	b.band:SetTexture(1, 0.82, 0, 0.16)
	b.caret = b:CreateTexture(nil, "ARTWORK")
	b.caret:SetSize(J.CARET_SIZE, J.CARET_SIZE)
	b.edge = b:CreateTexture(nil, "BORDER")
	b.edge:SetTexture(0.42, 0.35, 0.24, 1)
	b.check = b:CreateTexture(nil, "ARTWORK")
	b.edge:SetPoint("TOPLEFT", b.check, "TOPLEFT", -1, 1)
	b.edge:SetPoint("BOTTOMRIGHT", b.check, "BOTTOMRIGHT", 1, -1)
	b.mark = b:CreateTexture(nil, "ARTWORK")
	b.mark:SetSize(16, 16)
	local function text(font)
		local fs = b:CreateFontString(nil, "OVERLAY", font)
		fs:SetJustifyH("LEFT")
		return fs
	end
	b.figure = text("GameFontHighlightSmall")
	b.figure:SetJustifyH("RIGHT")
	b.figure:SetHeight(12) -- one line, cut when it is too long
	b.lock = J.CreateLock(b, 12)
	b.name, b.desc = text("GameFontNormal"), text("GameFontHighlightSmall")
	b.desc:SetTextColor(0.72, 0.72, 0.72)
	b.bar = J.CreateBar(b, 3)
	b.bar:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 2, 0)
	b.bar:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -2, 0)
	b.icon, b.text, b.title, b.detail, b.sub, b.side = b.check, b.name, b.name, b.desc, b.desc, b.figure -- the names the pages' tests know them by
	b.tags = J.CreatePool(function () return J.CreateTag(b) end)
	b.glow = J.CreateHighlight(b, 0.2)
	b:SetScript("OnEnter", hover)
	b:SetScript("OnLeave", function (self)
		if self.line.leave then self.line.leave() end
		GameTooltip:Hide()
	end)
	b:SetScript("OnClick", act)
	b.arrow = CreateFrame("Button", nil, b)
	b.arrow:SetScript("OnClick", function () b.line.toggle() end)
	return b
end

-- Fills b with o in the look L, width wide; returns its height.
local function fill(b, o, L, width)
	b.line = o
	b.item, b.tip, b.click, b.what = o.item, o.tip, o.click, o.what
	local fold, two = o.open ~= nil, J.NonEmpty(o.desc) ~= nil
	local left, acts = fold and STEP or 0, o.item ~= nil or o.click ~= nil or o.toggle ~= nil
	J.SetShown(b.caret, fold)
	if fold then
		J.SetCaret(b.caret, o.open)
		b.caret:SetPoint("TOPLEFT", b, "TOPLEFT", 2, -(L.least - J.CARET_SIZE) / 2)
	end
	J.SetShown(b.arrow, fold and o.click ~= nil)
	J.SetShown(b.band, o.lit)

	-- its button, in a look that has them
	local pressed = L.button and o.click ~= nil and not fold
	if pressed and not b.press then
		b.press = J.CreateButton(b, "", 44, 18)
		b.press:SetScript("OnClick", function () act(b) end)
	end
	if b.press then J.SetShown(b.press, pressed) end
	if pressed then
		b.press:SetText(o.action or "Open")
		b.press:SetPoint("TOPLEFT", b, "TOPLEFT", left, -2)
		left = left + 50
	end

	-- the icon, or the check mark
	local size = o.icon and (two and L.tall or L.icon) or 14
	local pictured = o.icon ~= nil or o.done ~= nil or o.columns ~= nil
	J.SetShown(b.check, pictured)
	J.SetShown(b.edge, L.frame and o.icon ~= nil)
	b.mark:Hide()
	local top = math.max(2, math.floor((L.least - size) / 2))
	if o.columns then
		b.mark:Show()
		b.mark:SetPoint("TOPLEFT", b, "TOPLEFT", left + 2, -3)
		left, size = left + 19, 18
		b.check:SetTexCoord(0, 1, 0, 1)
		b.check:SetVertexColor(1, 1, 1)
		o.columns(b.mark, b.check)
	elseif pictured then
		b.check:SetTexture(o.icon or o.done and READY or NOT_READY)
		b.check:SetTexCoord(unpack(o.coords or { 0, 1, 0, 1 }))
		b.check:SetVertexColor(unpack(o.tint or WHITE))
		b.check:SetDesaturated(o.dim and o.icon ~= nil or false)
		b.check:SetAlpha((o.icon or o.done) and 1 or 0.35)
	end
	b.check:SetSize(size, size)
	b.check:SetPoint("TOPLEFT", b, "TOPLEFT", left + 2, -top)
	if pictured then left = left + size + 7 elseif not fold then left = left + 2 end

	-- the figure, and the padlock before it
	local figure, desc = o.figure or "", o.desc or ""
	if L.joined and figure ~= "" then
		desc, figure, two = desc ~= "" and desc .. " - " .. figure or figure, "", true
	end
	b.figure:SetWidth(0)
	b.figure:SetText(figure)
	b.figure:SetPoint("TOPRIGHT", b, "TOPRIGHT", -4, -math.floor((L.least - 11) / 2))
	local needed, most = figure ~= "" and J.TextWidth(figure) or 0, math.floor((width - left) * 0.6)
	local right = figure ~= "" and math.min(needed, most) + 10 or 4
	if needed > most then b.figure:SetWidth(right - 9) end -- else as wide as it is, so that nothing can cut it
	J.SetShown(b.lock, o.locked)
	if o.locked then
		b.lock:SetPoint("TOPRIGHT", b, "TOPRIGHT", -right, -math.floor((L.least - 12) / 2))
		right = right + 14
	end

	-- the name, with its tags after it
	J.SetFont(b.name, L.font)
	b.name:SetText(o.text or o.name or "")
	local c = (o.dim or o.locked) and J.LOCKED_TEXT_COLOR or o.done and L.done or o.color or (acts and (o.click or o.item) and L.link or L.plain)
	b.name:SetTextColor(c[1], c[2], c[3])
	local room, taken = math.max(40, width - left - right), 0
	b.tags:Reset()
	local widths = {}
	for i, tag in ipairs(o.tags or {}) do
		widths[i] = b.tags:Get():Set(tag)
		taken = taken + widths[i] + 4
	end
	local wide = room - taken
	if taken > 0 then
		wide = math.max(40, math.min(wide, J.TextWidth(o.text or o.name, _G[L.font])))
	end
	b.name:SetWidth(wide)
	b.name:ClearAllPoints()
	local line = math.max(3, math.floor((L.least - 13) / 2))
	b.name:SetPoint("TOPLEFT", b, "TOPLEFT", left, -((two and size > 20) and 3 or line))
	local x = left + wide + 4
	for i, w in ipairs(widths) do
		local tag = b.tags.items[i]
		tag:ClearAllPoints()
		tag:SetPoint("TOPLEFT", b, "TOPLEFT", x, -3)
		x = x + w + 4
	end
	local high = L.wrap and J.TextHeight(b.name, wide) or 14
	if not L.wrap then b.name:SetHeight(14) end
	J.SetShown(b.desc, two)
	b.desc:SetText(two and desc or "")
	local height = high + line + 4
	if two then
		b.desc:SetPoint("TOPLEFT", b.name, "BOTTOMLEFT", 0, -1)
		height = height + 1 + (L.wrap and J.TextHeight(b.desc, width - left - 4) or 12)
		if not L.wrap then b.desc:SetSize(width - left - 4, 12) end
	end
	J.SetShown(b.glow, acts and not pressed)
	b:EnableMouse(acts or o.tip ~= nil or o.enter ~= nil)
	height = math.max(L.least, height, pictured and size + top + 2 or 0)
	J.SetShown(b.bar, o.bar ~= nil)
	if o.bar then
		b.bar:SetCount(o.bar[1], o.bar[2])
		height = height + 3
	end
	b:SetSize(width, height)
	b.arrow:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
	b.arrow:SetSize(STEP, L.least)
	return height
end

-----------------------------------------
-- a panel's

function J.CreatePanelRows(host, opts)
	local content, pools = host.content, {}
	-- A detail panel empties its pools at its own Begin; a table of the page's own has Reset.
	local pool = host.Pool or function (make)
		local p = J.CreatePool(make)
		table.insert(pools, p)
		return p
	end
	if not host.Pool then
		host.y, host.width = host.y or 0, host.width or 200
		function host.Reset() for _, p in ipairs(pools) do p:Reset() end end
	end
	local function look() return J.PanelLook(opts.page) end
	local function place(b, indent, height)
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", content, "TOPLEFT", (host.x or 0) + indent, -host.y)
		if opts.level then b:SetFrameLevel(opts.level()) end
		host.y = host.y + height
	end
	-- A detail panel keeps what was clicked by itself.
	local function turnedOver(key) if host.Turned then return host.Turned(key) end return opts.folds()[key] == true end
	local function turn(key)
		if host.Turn then host.Turn(key) return end
		PlaySound("igMainMenuOptionCheckBoxOn")
		local turned = opts.folds()
		turned[key] = not turned[key] or nil
		opts.redraw()
	end

	host.rows = pool(function () return makeRow(content) end)
	local heads = pool(function ()
		local b = CreateFrame("Button", nil, content)
		b.caret = b:CreateTexture(nil, "ARTWORK")
		b.caret:SetSize(J.CARET_SIZE, J.CARET_SIZE)
		b.caret:SetPoint("LEFT", b, "LEFT", 1, 1)
		b.figure = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		b.figure:SetPoint("RIGHT", b, "RIGHT", -4, 1)
		J.AddDividerLook(b)
		b.text:SetPoint("RIGHT", b.figure, "LEFT", -6, 0)
		b.text:SetHeight(12)
		b.glow = J.CreateHighlight(b, 0.15)
		b:SetScript("OnClick", function (self) turn(self.fold) end)
		return b
	end)
	local texts = pool(function ()
		local fs = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		fs:SetJustifyH("LEFT")
		return fs
	end)

	function host.Fold(key, text, figure, indent, count)
		local L, b, open = look(), heads:Get(), true
		local folds = L.folds and not opts.fixed or false
		indent = indent or 0
		if folds then
			open = not (L.closed or (count or 0) > J.PANEL_LONG)
			if turnedOver(key) then open = not open end
			J.SetCaret(b.caret, open)
		end
		b.fold = key
		b:EnableMouse(folds)
		J.SetShown(b.caret, folds)
		J.SetShown(b.glow, folds)
		b.text:SetPoint("LEFT", b, "LEFT", folds and J.CARET_SIZE + 5 or 0, 1)
		b.text:SetText(text)
		b.figure:SetText(figure or "")
		b:SetSize(host.width - indent, 16)
		host.y = host.y + 6
		place(b, indent, 20)
		return open
	end
	function host.Row(o)
		local b, indent = host.rows:Get(), o.indent or 0
		place(b, indent, 0) -- first, because a text of a row that is nowhere yet has no height to ask for
		host.y = host.y + fill(b, o, look(), host.width - indent)
		return b
	end
	function host.Opens(key, o, open)
		key = "row/" .. key
		o.open = (open or false) ~= turnedOver(key)
		o.toggle = function () turn(key) end
		host.Row(o)
		return o.open
	end
	host.badges = pool(function ()
		local badge = J.CreateBadge(content, 26)
		badge.icon:SetPoint("CENTER", badge, "CENTER", 0, 0)
		return badge
	end)
	-- click, optional: what a click on the top does; tip says it.
	local tops = pool(function ()
		local b = CreateFrame("Button", nil, content)
		J.CreateHighlight(b, 0.15)
		b:SetScript("OnClick", function (self)
			PlaySound("igMainMenuOptionCheckBoxOn")
			self.click()
		end)
		J.SetTooltip(b, function (tip, self) tip:SetText(self.tipText, 1, 1, 1) end)
		return b
	end)
	function host.Head(icon, name, kind, color, dim, click, tip)
		local badge, from, c = host.badges:Get(), host.y, color or GOLD
		badge:ClearAllPoints()
		badge:SetPoint("TOPLEFT", content, "TOPLEFT", host.x or 0, -from)
		badge.icon:SetTexture(icon)
		badge.icon:SetDesaturated(dim or false)
		host.y = from + 3
		host.Text(name, c[1], c[2], c[3], 44, "GameFontNormalLarge")
		host.y = host.y - 2
		if J.NonEmpty(kind) then host.Text(kind, 0.8, 0.74, 0.6, 44) end
		host.y = math.max(host.y, from + 42)
		if click then
			local b = tops:Get()
			b.click, b.tipText = click, tip
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", content, "TOPLEFT", host.x or 0, -from)
			b:SetSize(host.width, host.y - from)
		end
	end
	-- The top of a thing with a slot: the slot, a click on it, and what is dropped on it.
	local slots = pool(function ()
		local b = J.CreateItemSlot(content, 40)
		b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		b:SetScript("OnClick", function (self) if self.line.click then self.line.click() end end)
		b:SetScript("OnReceiveDrag", function (self) if self.line.drop then self.line.drop() end end)
		J.SetTooltip(b, function (tip, self)
			tip:SetText(self.line.name, 1, 0.82, 0)
			if self.line.tip then self.line.tip(tip) end
		end)
		return b
	end)
	function host.SlotHead(o)
		local b, from, c = slots:Get(), host.y, o.color or GOLD
		b.line = o
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", content, "TOPLEFT", (host.x or 0) + 2, -from)
		b:Set(J.ItemIcon(o.item), o.state)
		host.y = from + 3
		host.Text(o.name, c[1], c[2], c[3], 52, "GameFontNormalLarge")
		host.y = host.y - 2
		host.Text(o.text, 1, 1, 1, 52)
		host.y = math.max(host.y, from + 48)
	end
	function host.Text(text, r, g, b, indent, font)
		indent = indent or 0
		local fs
		fs, host.y = J.WriteText(texts:Get(), content, (host.x or 0) + indent, host.y, host.width - indent, text, r, g, b, font)
		return fs
	end
	function host.Sources(list, state, indent, change)
		local lines = J.SourceLines(list, state, opts.redraw)
		for _, l in ipairs(lines) do
			local o = { indent = (indent or 0) + 14 * (l.depth or 0), text = l.text, desc = J.NonEmpty(l.detail), figure = l.side and l.side ~= "" and "|cffb0b0b0" .. l.side .. "|r" or nil, tip = l.tip }
			if l.fold ~= nil then o.open, o.toggle = l.fold, l.click else o.click = l.click end
			if l.head or l.loose then o.icon = l.icon end
			if l.more then o.color = GOLD end
			if change then change(o, l) end
			host.Row(o)
		end
		return #lines
	end
	table.insert(hosts, { content = content, redraw = opts.redraw })
end

-----------------------------------------
-- links

local function with(o, more)
	for k, v in pairs(more or {}) do o[k] = v end
	return o
end

function J.ItemRow(item, more)
	local name, _, quality = GetItemInfo(item)
	if not name then J.QueryItem(item) end -- ITEM_INFO draws the page again
	quality = quality or more and more.quality
	local r, g, b = J.QualityColor(quality or 1)
	name = name or more and more.name or "Loading..."
	local o = with({ item = item, icon = J.ItemIcon(item), color = { r, g, b } }, more)
	o.name, o.quality = name, quality
	return o
end

function J.QuestRow(id, name, more)
	return with({ text = name, click = function () Journal.OpenQuest(id) end, tip = "Click to open this quest." }, more)
end

-- kind, id: what J.OpenVendor takes. wanted(), optional: whether the page is still shown when the answer comes.
function J.VendorRow(kind, id, v, wanted, more)
	local locked, off, never = J.StageLocked(v.era or 0), (v.why or 0) >= 2, not J.VendorPlaced(v)
	local title, tag = J.NonEmpty(v.title), J.VendorTag(v)
	return with({ icon = "Interface\\GossipFrame\\VendorGossipIcon", name = v.name, color = not locked and not off and v.faction and J.FACTION_RGB[v.faction] or nil, locked = locked, dim = off, figure = "|cffb0b0b0" .. v.zone .. "|r", action = not never and "Map" or nil,
		desc = J.NonEmpty((title or "") .. (tag and (title and "  " or "") .. tag or "")), click = not never and function () J.OpenVendor(kind, id, v, wanted) end or nil,
		tip = function (tip)
			for _, line in ipairs(J.VendorWhy(v)) do tip:AddLine(line, 1, 1, 1, true) end
			if not never then tip:AddLine("Click to see it on the map.", 0.6, 0.8, 1, true) end
		end }, more)
end

function J.InstanceRow(id, name, extra, more)
	return with({ icon = "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01", name = name, figure = "|cffb0b0b0Dungeons & Raids|r", click = function () J.OpenInstance(id, extra) end, tip = "Click to open its page." }, more)
end

function J.AchievementRow(id, more)
	local _, name, _, _, _, _, _, _, _, icon = GetAchievementInfo(id)
	return with({ icon = icon, name = name or "Achievement " .. id, click = function () Journal.OpenAchievement(id) end, tip = "Click to open this achievement." }, more)
end

-----------------------------------------
-- trying a look in the game

SLASH_JOURNALLOOK1 = "/jlook"
SlashCmdList.JOURNALLOOK = function (msg)
	local name, here = (msg or ""):lower():match("^%s*(%S*)%s*(%S*)")
	if name == "off" then
		JournalDB.panelLooks = nil
		J.Print("Every page has its own look again.")
	elseif J.PANEL_LOOKS[name] then
		JournalDB.panelLooks = JournalDB.panelLooks or {}
		local page = here == "here" and J.view and J.view.section or "all"
		if page == "all" then JournalDB.panelLooks = { all = name } else JournalDB.panelLooks[page] = name end
		J.Print("The side panels " .. (page == "all" and "of every page" or "of this page") .. " have the look " .. name .. ". /jlook off puts them back.")
	else
		J.Print("/jlook <name> tries a look on every page, /jlook <name> here on the page shown, /jlook off puts them back:")
		for key, L in pairs(J.PANEL_LOOKS) do J.Print("  " .. key .. ": " .. L.about) end
		return
	end
	for _, h in ipairs(hosts) do if h.content:IsVisible() then h.redraw() end end
end

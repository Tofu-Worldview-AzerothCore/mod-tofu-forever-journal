-- The Journal's core: the one detail panel, what a page shows at its right about the entry picked: the model viewer on top, and under it a scroll area that is written from the top down.
--
--   J.CreateDetailPanel(parent, opts)  opts: model (the model's height; nil: no model), kind (of the model viewer, J.MODEL_KINDS; "panel"), left (the frame it stands beside; fills parent from there), folds() and redraw() (for d.Fold and d.Opens: a table to keep what was clicked in, and drawing the panel again; a catalog page gives both)
--     d.model, d.area, d.content       the viewer, the scroll area, and the frame to make things on
--     d.Pool(make)                     a pool of what the page adds (buttons, rows); emptied at every d.Begin()
--     d.Begin()                        starts a draw: empties it, and shows the model
--     d.Line(text, r, g, b, font, indent)   a line of text; returns it
--     d.Heading(text), d.Note(text)    the heading of a section, one of J.CreateDividers; a gray remark
--     d.Fold(key, text, figure, indent)  the heading of a section that a click closes and opens, in the look of J.CreateDividers with an arrow; whether it is open, so the page writes what is in it only then
--     d.Gap(height)
--     d.Put(frame, x, height)          places a frame at x and goes on height below
--     d.NoModel()                      this draw has no model: the text takes its room
--     d.y, d.width                     where the next line starts, and the room there is
--     d.End()                          ends the draw
--     d.Empty(title, text)             nothing is picked: a title and what the category is about, or nothing; hides the model
--   J.AddPanelRows(d)                  once, for a panel that lists things: the standard top and rows (World Events, Equipment's Currencies)
--     d.Head(icon, name, kind)         the top: the icon in its box, the name, and under it what it is
--     d.Row(o)                         a row that is a link as a whole: the fields of J.CreateEntryRow's Fill with { item, quality, tip(tooltip), click }; without desc it is one line high
--                                      o.indent moves it to the right; o.icon = false: no icon and no check mark; o.coords, o.tint: the icon's part of its picture, and its color; o.bar = { done, total }: a progress bar under it; o.picked: the gold bar behind it; o.enter(), o.leave(): what else the mouse over it does (Exploration lights the place on its map)
--     d.Opens(key, o)                  a row that a click opens and closes, closed at first, with an arrow in place of the icon; whether it is open, as d.Fold
--     d.PlaceRow(o, tall)              such a row, empty, for a caller that fills it by itself
--     d.SlotHead(o)                    the top for an item with a slot of its own, in place of d.Head: { item, state ("in", "have", or nil: J.CreateItemSlot's Set), name, color = { r, g, b }, text (under the name), tip(tooltip), click, drop (what a drag onto the slot does) }
--     d.Sources(list, letter, id, state)   where a thing comes from, core's drop-downs (CoreSources.lua): list from J.LoadSourcesNear, state a table of the page's that keeps what is open. Whether there was anything to write

local J = Journal

-- Writes text on fs, a font string of the caller's pool, at x, y of host and width wide: returns fs and the y under it. Without a color it is white, without a font small. d.Line is the one for a detail panel; a page calls this for texts on a frame of its own (Reputations' card).
function J.WriteText(fs, host, x, y, width, text, r, g, b, font)
	fs:SetFontObject(_G[font or "GameFontHighlightSmall"])
	fs:ClearAllPoints()
	fs:SetPoint("TOPLEFT", host, "TOPLEFT", x, -y)
	fs:SetText(text)
	fs:SetTextColor(r or 1, g or 1, b or 1)
	return fs, y + J.TextHeight(fs, width) + 4
end

function J.CreateDetailPanel(parent, opts)
	opts = opts or {}
	local d = { y = 0, width = 0, opts = opts }
	local right = J.CreateInset(parent)
	right:SetPoint("TOPLEFT", opts.left or parent, opts.left and "TOPRIGHT" or "TOPLEFT", opts.left and 6 or 0, 0)
	right:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 0, 0)
	d.frame = right

	local area = J.CreateScrollArea(right)
	if opts.model then
		d.model = J.CreateModelView(right, opts.kind)
		d.model:SetPoint("TOPLEFT", right, "TOPLEFT", 8, -8)
		d.model:SetPoint("TOPRIGHT", right, "TOPRIGHT", -8, -8)
		d.model:SetHeight(opts.model)
	end
	local function placeArea(model)
		if model then area:SetPoint("TOPLEFT", d.model, "BOTTOMLEFT", 0, -6) else area:SetPoint("TOPLEFT", right, "TOPLEFT", 8, -8) end
	end
	placeArea(d.model)
	area:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", -28, 8)
	d.area, d.content = area, area.content

	local title = right:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	title:SetPoint("TOPLEFT", right, "TOPLEFT", 16, -16)
	title:SetPoint("RIGHT", right, "RIGHT", -16, 0)
	title:SetJustifyH("LEFT")
	local about = right:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	about:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
	about:SetJustifyH("LEFT")
	about:SetSpacing(3)

	local rules = J.CreateDividers(d.content)
	local pools = {}
	function d.Pool(make)
		local pool = J.CreatePool(make)
		table.insert(pools, pool)
		return pool
	end
	local texts = d.Pool(function ()
		local fs = d.content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		fs:SetJustifyH("LEFT")
		return fs
	end)

	local function clear()
		for _, pool in ipairs(pools) do pool:Reset() end
		rules:Reset()
		d.y, d.width = 0, math.max(200, d.content:GetWidth() - 4)
	end
	function d.Begin()
		clear()
		title:Hide()
		about:Hide()
		if d.model then
			placeArea(true)
			d.model:Show()
		end
	end
	function d.NoModel()
		if not d.model then return end
		d.model:Hide()
		placeArea(false)
	end
	function d.Line(text, r, g, b, font, indent)
		indent = indent or 0
		local fs
		fs, d.y = J.WriteText(texts:Get(), d.content, indent, d.y, d.width - indent, text, r, g, b, font)
		return fs
	end
	function d.Heading(text) d.y = rules:Put(text, d.y, d.width) end
	-- What a click has turned from how it starts.
	function d.Turned(key) return opts.folds()[key] == true end
	function d.Turn(key)
		PlaySound("igMainMenuOptionCheckBoxOn")
		local turned = opts.folds()
		turned[key] = not turned[key] or nil
		opts.redraw()
	end
	local folds = d.Pool(function ()
		local b = CreateFrame("Button", nil, d.content)
		b:SetHeight(16)
		b.caret = b:CreateTexture(nil, "ARTWORK")
		b.caret:SetSize(J.CARET_SIZE, J.CARET_SIZE)
		b.caret:SetPoint("LEFT", b, "LEFT", 1, 1)
		b.figure = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		b.figure:SetPoint("RIGHT", b, "RIGHT", -2, 1)
		J.AddDividerLook(b)
		b.text:SetPoint("LEFT", b, "LEFT", J.CARET_SIZE + 5, 1)
		b.text:SetPoint("RIGHT", b.figure, "LEFT", -6, 0)
		b.text:SetHeight(12)
		J.CreateHighlight(b, 0.15)
		b:SetScript("OnClick", function (self) d.Turn(self.fold) end)
		return b
	end)
	function d.Fold(key, text, figure, indent)
		local b, open = folds:Get(), not d.Turned(key)
		indent = indent or 0
		b.fold = key
		J.SetCaret(b.caret, open)
		b.text:SetText(text)
		b.figure:SetText(figure or "")
		b:SetWidth(d.width - indent)
		d.y = d.y + 6
		d.Put(b, indent, 21)
		return open
	end
	function d.Note(text) return d.Line(text, 0.6, 0.6, 0.6) end
	function d.Gap(height) d.y = d.y + height end
	function d.Put(frame, x, height)
		frame:ClearAllPoints()
		frame:SetPoint("TOPLEFT", d.content, "TOPLEFT", x or 0, -d.y)
		d.y = d.y + (height or 0)
		return frame
	end
	function d.End() area:SetContentHeight(d.y + 10) end
	function d.Empty(heading, text)
		clear()
		title:SetText(heading or "")
		about:SetText(text or "")
		J.TextHeight(about, math.max(200, right:GetWidth() - 32)) -- held by both sides it would be cut to one line
		J.SetShown(title, heading ~= nil)
		J.SetShown(about, heading ~= nil)
		if d.model then
			J.ShowCreature(d.model, nil)
			d.model:Hide()
		end
		area:SetContentHeight(1)
	end
	return d
end

-----------------------------------------
-- a panel that lists things

local LINE, TALL = 22, 36
local WHITE, WHOLE = { 1, 1, 1 }, { 0, 1, 0, 1 }

function J.AddPanelRows(d)
	local opts = d.opts
	d.rows = d.Pool(function ()
		local b = CreateFrame("Button", nil, d.content)
		b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		J.CreateEntryRow(b)
		b.caret = b:CreateTexture(nil, "ARTWORK")
		b.caret:SetSize(J.CARET_SIZE, J.CARET_SIZE)
		b.caret:SetPoint("LEFT", b, "LEFT", 5, 0)
		b.glow = J.CreateHighlight(b, 0.2)
		b:SetScript("OnEnter", function (self)
			local o = self.line
			if o.enter then o.enter() end
			if o.item then
				J.ShowItemTooltip(self, o.item)
			elseif o.tip then
				GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
				GameTooltip:SetText(o.name, 1, 0.82, 0)
			end
			if o.tip then
				o.tip(GameTooltip)
				GameTooltip:Show()
			end
		end)
		b:SetScript("OnLeave", function (self)
			GameTooltip:Hide()
			if self.line.leave then self.line.leave() end
		end)
		J.HoverWhole(b, { b.name, b.desc })
		b.chosen = J.CreateSelected(b)
		b.bar = J.CreateBar(b, 3)
		b.bar:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 2, 1)
		b.bar:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -2, 1)
		b:SetScript("OnClick", function (self)
			local o = self.line
			if o.item and J.HandleItemClick(o.item, o.name, o.quality) then return end
			if o.click then J.Step(o.click) elseif o.item then J.OpenItemClick(o.item, o.name, o.quality) end
		end)
		return b
	end)
	function d.PlaceRow(o, tall)
		local b, height, indent = d.rows:Get(), tall and TALL or LINE, o.indent or 0
		b.line = o
		b:SetSize(d.width - indent, height)
		J.SetShown(b.check, o.open == nil and o.icon ~= false)
		J.SetShown(b.chosen, o.picked)
		J.SetShown(b.bar, o.bar ~= nil)
		if o.bar then
			b.bar:SetCount(o.bar[1], o.bar[2])
			height = height + 3
			b:SetHeight(height)
		end
		J.SetShown(b.caret, o.open ~= nil)
		if o.open ~= nil then J.SetCaret(b.caret, o.open) end
		J.SetShown(b.glow, o.click ~= nil or o.item ~= nil)
		return d.Put(b, indent, height)
	end
	-- What a click opens is gold, what only tells is white.
	function d.Row(o)
		local b = d.PlaceRow(o, o.desc ~= nil)
		o.color = o.color or o.locked and J.LOCKED_TEXT_COLOR or not o.click and WHITE or nil
		b:Fill(o)
		if not o.desc then
			b.check:SetSize(18, 18)
			b.name:SetPoint("TOPLEFT", b, "TOPLEFT", o.icon == false and 4 or 24, -3)
		end
		local coords, tint = o.coords or WHOLE, o.tint or WHITE
		b.check:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
		b.check:SetVertexColor(tint[1], tint[2], tint[3])
		local left = o.icon == false and 4 or not o.desc and 24 or o.icon and 36 or 22
		J.FitText(b.desc, o.desc, b:GetWidth() - left - (b.marks:SetEntry(o.marks or {}) or 0) - 8, GameFontHighlightSmall)
		if o.tags and #o.tags > 0 then return end -- Fill placed the name before them
		J.FitText(b.name, o.name, b:GetWidth() - left - J.TextWidth(o.figure) - (o.locked and 14 or 0) - 8, GameFontNormal, GameFontNormalSmall)
	end
	function d.Opens(key, o)
		o.open = d.Turned(key)
		o.color = o.color or WHITE
		o.click = function () d.Turn(key) end
		d.Row(o)
		return o.open
	end
	d.badges = d.Pool(function ()
		local badge = J.CreateBadge(d.content, 26)
		badge.icon:SetPoint("CENTER", badge, "CENTER", 0, 0)
		return badge
	end)
	function d.Head(icon, name, kind)
		local badge = d.Put(d.badges:Get(), 0, 0)
		badge.icon:SetTexture(icon)
		d.Gap(3)
		d.Line(name, 1, 0.82, 0, "GameFontNormalLarge", 44)
		d.y = d.y - 2
		d.Line(kind, 0.8, 0.74, 0.6, nil, 44)
		d.y = math.max(d.y, 42)
	end
	d.slots = d.Pool(function ()
		local b = J.CreateItemSlot(d.content, 40)
		b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		b:SetScript("OnClick", function (self) if self.line.click then self.line.click() end end)
		b:SetScript("OnReceiveDrag", function (self) if self.line.drop then self.line.drop() end end)
		J.SetTooltip(b, function (tip, self)
			tip:SetText(self.line.name, 1, 0.82, 0)
			if self.line.tip then self.line.tip(tip) end
		end)
		return b
	end)
	function d.SlotHead(o)
		local b = d.Put(d.slots:Get(), 2, 0)
		b.line = o
		b:Set(J.ItemIcon(o.item), o.state)
		d.Gap(3)
		local c = o.color or { 1, 0.82, 0 }
		d.Line(o.name, c[1], c[2], c[3], "GameFontNormalLarge", 52)
		d.y = d.y - 2
		d.Line(o.text, 1, 1, 1, nil, 52)
		d.y = math.max(d.y, 48)
	end
	local STEP = 14
	function d.Sources(list, letter, id, state)
		local lines = J.SourceLines(J.GroupSources(list, letter, id), state, opts.redraw)
		for _, l in ipairs(lines) do
			local indent = STEP * l.depth
			if l.head then
				d.Row({ indent = indent, name = "|T" .. l.icon .. ":16:16:0:0|t " .. l.text, color = WHITE, figure = l.side, open = l.fold, click = l.click })
			elseif l.more then
				d.Row({ indent = indent, name = l.text, click = l.click })
			else
				d.Row({ indent = indent, name = l.text, desc = J.NonEmpty(((l.detail or ""):gsub("\n", ". "))), icon = l.icon or l.fold == nil and "Interface\\QuestFrame\\UI-Quest-BulletPoint" or nil, figure = l.side, open = l.fold, click = l.click, tip = l.tip and function (tip) l.tip(tip) end or nil })
			end
		end
		return #lines > 0
	end
end

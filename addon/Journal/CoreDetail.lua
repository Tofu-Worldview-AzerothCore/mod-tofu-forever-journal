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
-- What a panel lists, its headings, rows, and links: J.CreatePanelRows (CoreRows.lua).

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

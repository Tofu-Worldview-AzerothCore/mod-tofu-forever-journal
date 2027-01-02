-- The Journal's core: a list whose rows open. What a page with an icon for each thing and the places of each under it is made of: the Stable's Bestiary, its list of pets, and Critters.
--
--   J.CreateMarkedIcon(parent, mark)   an icon, the eagle that wraps around it, and a second small icon in a column of its own, which stays empty where there is nothing to say: returns the three textures. mark: the second one's texture
--   J.DrawEagle(texture, scarce)       the eagle of J.SCARCE[scarce], or none
--   J.CreateOpeningRow(b, opts)        puts the parts of a row on b, which J.CreateList made. opts: mark (as above), fold(b) (the click on a section's bar)
--     b:Fill(r)                        draws it as one of
--       { section = name, figure, open }                 the blue bar over a part of the list
--       { cell = name, side, sub }                       one of the places under a row: its name, a figure at the right, and a line under both; { cell = text } alone is a remark
--       { label, icon, level, open, side, color, done, full, scarce, mark, locked, gray, near, picked }
--           level      0 (a row with rows of its own kind under it) or 1; nil: a list where nothing opens
--           open       whether what is under it shows; nil: no arrow
--           done       filled green; full: also a check mark on the icon and a green figure
--           mark       whether the second icon shows; near: it stands closer, in a list without eagles
--   J.OPENING_ROW                      how high such a row is: as high as the eagle
--   J.CreateShowcase(parent, opts)     what stands beside such a list: a title with its marked icon, a line of facts, and the model, which fills the rest. opts: mark, pins (the keys of J.CreatePinButton it can have, nil for none), marks(tip, o) (the hover of the icon), facts(tip, o) (the hover of the line). show.frame is placed by the page
--     show.Set(o, creature, locked)    o: { id, name, icon, scarce, mark, facts = { texts }, pin = its key among opts.pins (the first) }; nil: nothing is picked
--     show.Beside(width)               leaves room at the right of the model for a column of the page's own
--     show.model, show.title
--   J.OpenGround(command, fields, at)  opens Exploration with the ground of a kind of creature circled: at = { zone, name, label, place }; the command answers rows of x_y in tenths of a percent, joined by _. The page has to be on screen still when the answer comes: at.wanted()

local J = Journal
local function setShown(region, on) J.SetShown(region, on) end -- defined in a later file

J.OPENING_ROW = 36

-- Who has a look (STBL): the eagle's color, and what it means. The eagle is the client's own nameplate mark for elites, gray for silver.
J.SCARCE = {
	[1] = { silver = true, text = "Only rare beasts have this look." },
	[2] = { text = "Only elite beasts have this look." },
	[3] = { text = "No ordinary beast has this look, only elites and rares." },
}
-- The art curls around what is at its left; mirrored, around what is at its right. The icon sits in the middle of the curl.
local EAGLE = "Interface\\Tooltips\\EliteNameplateIcon"
local EAGLE_RIGHT, EAGLE_BOTTOM = 37 / 64, 27 / 32
local EAGLE_WIDTH, EAGLE_HEIGHT, EAGLE_X, EAGLE_Y = 46, 33.5, -3.7, -1
local ICON, MARK, MARK_GAP, NEAR_GAP = 18, 16, 14, 5
local NAME_X = ICON + MARK_GAP + MARK + 6 -- from the icon's left to the name's
-- From the row's left, by level: the arrow and the icon; and the cell of a place.
local CARET_X, ICON_X, FLAT_X, PLACE_X = { [0] = 6, 24 }, { [0] = 38, 58 }, 6, 44
local WHITE, GREEN = { 1, 1, 1 }, { 0.4, 1, 0.4 }

function J.DrawEagle(texture, scarce)
	local s = J.SCARCE[scarce or 0]
	setShown(texture, s ~= nil)
	if s then texture:SetDesaturated(s.silver or false) end
end

function J.CreateMarkedIcon(parent, markTexture)
	local icon = parent:CreateTexture(nil, "ARTWORK")
	icon:SetSize(ICON, ICON)
	icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	local eagle = parent:CreateTexture(nil, "OVERLAY")
	eagle:SetTexture(EAGLE)
	eagle:SetTexCoord(EAGLE_RIGHT, 0, 0, EAGLE_BOTTOM)
	eagle:SetSize(EAGLE_WIDTH, EAGLE_HEIGHT)
	eagle:SetPoint("CENTER", icon, "CENTER", EAGLE_X, EAGLE_Y)
	eagle:Hide()
	local mark = parent:CreateTexture(nil, "ARTWORK")
	mark:SetSize(MARK, MARK)
	mark:SetPoint("LEFT", icon, "RIGHT", MARK_GAP, 0)
	mark:SetTexture(markTexture)
	mark:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	mark:Hide()
	return icon, eagle, mark
end

local function smallText(b)
	local fs = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	fs:SetHeight(12)
	fs:SetJustifyH("LEFT")
	return fs
end

local function fill(b, r)
	local entry, cell = r.label ~= nil, r.cell ~= nil
	setShown(b.section, r.section ~= nil)
	if r.section then b.section:Set(r.section, r.figure, r.open) end
	setShown(b.icon, entry)
	setShown(b.label, entry)
	setShown(b.cell, cell)
	b.beast:SetText(r.cell or "")
	b.zone:SetText(r.sub or "")
	-- A cell's figure stands beside its name, so that the line under it has the width to itself.
	b.side:ClearAllPoints()
	if cell then b.side:SetPoint("TOPRIGHT", b, "TOPRIGHT", -6, -5) else b.side:SetPoint("RIGHT", b, "RIGHT", -6, 0) end
	b.side:SetText(r.side or "")
	local side = r.full and GREEN or { 0.7, 0.7, 0.7 }
	b.side:SetTextColor(side[1], side[2], side[3])

	local x, gap = r.level and ICON_X[r.level] or FLAT_X, r.near and NEAR_GAP or MARK_GAP
	b.icon:SetPoint("LEFT", b, "LEFT", x, 0)
	if entry then b.icon:SetTexture(r.icon) end
	b.icon:SetDesaturated(r.gray or false)
	b.mark:SetPoint("LEFT", b.icon, "RIGHT", gap, 0)
	b.label:SetPoint("LEFT", b, "LEFT", x + NAME_X - MARK_GAP + gap, 0)
	b.label:SetText(r.label or "")
	local done = r.done or r.full or false
	local color = done and GREEN or r.color or WHITE
	b.label:SetTextColor(color[1], color[2], color[3])
	setShown(b.fill, done)
	setShown(b.check, r.full or false)
	local opens = entry and r.level ~= nil
	setShown(b.caret, opens)
	if opens then
		J.SetCaret(b.caret, r.open)
		b.caret:SetPoint("LEFT", b, "LEFT", CARET_X[r.level], 0)
	end
	J.DrawEagle(b.eagle, r.scarce)
	setShown(b.mark, r.mark or false)
	J.SetLocked(b, r.locked or false, { size = 12, point = { "CENTER", b.icon, "BOTTOMRIGHT", -2, 4 } })
	setShown(b.selectedBg, r.picked or false)
end

function J.CreateOpeningRow(b, opts)
	b.fill = b:CreateTexture(nil, "BACKGROUND")
	b.fill:SetPoint("TOPLEFT", b, "TOPLEFT", 0, -1)
	b.fill:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 1)
	b.fill:SetTexture(0.13, 0.36, 0.12, 0.85)
	b.selectedBg = J.CreateSelected(b)
	J.CreateHighlight(b)
	b.caret = b:CreateTexture(nil, "ARTWORK")
	b.caret:SetSize(J.CARET_SIZE, J.CARET_SIZE)
	b.icon, b.eagle, b.mark = J.CreateMarkedIcon(b, opts.mark)
	b.check = b:CreateTexture(nil, "OVERLAY")
	b.check:SetSize(14, 14)
	b.check:SetPoint("CENTER", b.icon, "BOTTOMRIGHT", -2, 3)
	b.check:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
	b.side = smallText(b)
	b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	b.label:SetPoint("RIGHT", b.side, "LEFT", -4, 0)
	b.label:SetHeight(14)
	b.label:SetJustifyH("LEFT")
	-- A place under a row: a cell with a name over a line of its own.
	b.cell = b:CreateTexture(nil, "BACKGROUND")
	b.cell:SetPoint("TOPLEFT", b, "TOPLEFT", PLACE_X, -1)
	b.cell:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 1)
	b.cell:SetTexture(1, 1, 1, 0.06)
	b.beast = smallText(b)
	b.beast:SetPoint("TOPLEFT", b, "TOPLEFT", PLACE_X + 8, -5)
	b.beast:SetPoint("RIGHT", b.side, "LEFT", -4, 0)
	b.zone = smallText(b)
	b.zone:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", PLACE_X + 8, 5)
	b.zone:SetPoint("RIGHT", b, "RIGHT", -6, 0)
	b.zone:SetTextColor(0.65, 0.62, 0.57)
	b.section = J.CreateSectionBar(b, function () if opts.fold then opts.fold(b) end end)
	b.section:SetPoint("LEFT", b, "LEFT", 0, 0)
	b.section:SetPoint("RIGHT", b, "RIGHT", 0, 0)
	b.section:Hide()
	b.Fill = fill
end

function J.CreateShowcase(parent, opts)
	local show = {}
	local frame = J.CreateInset(parent)
	show.frame = frame
	local shown -- what Set drew last
	local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	show.title = title
	title:SetPoint("RIGHT", frame, "RIGHT", opts.pins and -100 or -12, 0)
	title:SetHeight(18)
	title:SetJustifyH("LEFT")
	local pins = {}
	for _, key in ipairs(opts.pins or {}) do
		pins[key] = J.CreatePinButton(frame, key)
		pins[key]:SetHeight(22)
		pins[key]:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -8, -7)
	end
	-- As on a row of the list, and with the same hover.
	local badge = CreateFrame("Frame", nil, frame)
	badge:SetPoint("TOPLEFT", frame, "TOPLEFT", 6, -5)
	badge:SetSize(24 + NAME_X, 36)
	badge:EnableMouse(true)
	local icon, eagle, mark = J.CreateMarkedIcon(badge, opts.mark)
	icon:SetPoint("LEFT", badge, "LEFT", 20, 0)
	badge:SetScript("OnEnter", function (self)
		if not shown then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(shown.name, 1, 1, 1)
		if opts.marks(GameTooltip, shown) then GameTooltip:Show() else GameTooltip:Hide() end
	end)
	badge:SetScript("OnLeave", function () GameTooltip:Hide() end)
	local facts = smallText(frame)
	facts:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -3)
	facts:SetPoint("RIGHT", frame, "RIGHT", -12, 0)
	-- More about it than the line has room for.
	local hover = CreateFrame("Frame", nil, frame)
	hover:SetPoint("TOPLEFT", facts, "TOPLEFT", 0, 2)
	hover:SetPoint("BOTTOMRIGHT", facts, "BOTTOMRIGHT", 0, -2)
	hover:EnableMouse(true)
	J.SetTooltip(hover, function (tip) if shown then opts.facts(tip, shown) end end)
	J.HoverWhole(hover, { facts })
	local model = J.CreateModelView(frame)
	show.model = model

	local beside
	function show.Beside(width)
		if beside == width then return end
		-- Another size: the model is fitted to its frame when it loads.
		if beside then J.ShowCreature(model, nil) end
		beside = width
		model:ClearAllPoints()
		model:SetPoint("TOPLEFT", frame, "TOPLEFT", 8, -46)
		model:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", width > 0 and -width - 16 or -8, 8)
	end
	show.Beside(0)

	function show.Set(o, creature, locked)
		shown = o
		setShown(model, o ~= nil)
		setShown(badge, o ~= nil)
		local key = o and (o.pin or opts.pins and opts.pins[1])
		for k, b in pairs(pins) do setShown(b, k == key) end
		title:SetText(o and o.name or "")
		J.FitText(facts, o and table.concat(o.facts, "  |cff808080-|r  ") or "", frame:GetWidth() - NAME_X - 40, GameFontHighlightSmall)
		J.ShowCreature(model, o and creature or nil, locked)
		if not o then return end
		if key then pins[key]:SetEntry(o.id) end
		icon:SetTexture(o.icon)
		J.DrawEagle(eagle, o.scarce)
		setShown(mark, o.mark or false)
		title:SetPoint("TOPLEFT", frame, "TOPLEFT", 26 + (o.mark and NAME_X or ICON + 16), -10)
	end
	return show
end

function J.OpenGround(command, fields, at)
	J.Request(command, fields, function (result)
		if at.wanted and not at.wanted() then return end
		if not result then J.Print(at.name .. ": its places couldn't be loaded. Try again in a moment.") return end
		local ground = {}
		for _, row in ipairs(result.rows) do
			for x, y in tostring(row[1]):gmatch("(%d+)_(%d+)") do table.insert(ground, { x / 1000, y / 1000 }) end
		end
		if #ground == 0 or not J.WORLD_ZONES[at.zone] then J.Print(at.name .. ": " .. at.place .. " isn't on any map the Journal has.") return end
		J.OpenExploreSpot(at.zone, { name = at.label or at.name, ground = ground })
	end)
end

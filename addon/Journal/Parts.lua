-- Tofu Worldview fork: the small pieces every page of the Journal is built from. Each thing two pages show alike is made here, once; a page passes only what is its own. tools/shared_parts_test.py fails when a page makes one of these itself.
--
-- Texts:
--   J.Percent(done, total)            "12%", rounded down, so only a finished one says 100%
--   J.Count(done, total)              "19 / 1,575"
--   J.CountPercent(done, total)       "19/1,575, 1%", what every open tab's label says
--   J.DateText = J.FormatDate         "12/27/26" (CoreEntries.lua)
--   J.Rate(part, all, none)           "60% (12 / 20)", a share with its count, or none ("-")
--   J.SplitRow(row, n)                a raw server row as at most n values
--   J.CreateNotice(name, title, width, close, other, run)   a window that tells the player something, with two buttons
--   J.AfterCombat(key, run)            now, or when combat ends
--   J.StageName(stage)                "Progression stage 9"
--   J.StageLine(stage)                "Opens at progression stage 9", the short lock text; J.LockLine is the long one
--   J.StageTag(stage)                 the same in red, for a line of details
--   J.IsProgression(stage, ends, event)  whether it carries J.PROGRESSION_TAG, the label of what is tied to progression stages
--   J.LeaveState(ends, mine, part)    of something that nothing gives from stage ends on: "leaves", "gone", "had" (mine: it is collected), or nil when it stays
--   J.LeaveTag(ends, mine, part)      the same as a short colored text, or nil; J.LeaveNote(ends, part) is the sentence for a hover, in J.PROGRESSION_COLOR. part: only one part of what it asks for must be done before that stage, so afterwards it is "begun" and never "gone"
--   J.FactionText(faction, text)      text (its name without one) in the faction's color
--   J.LoadingText()                   what a page says until the server part answers
--   J.ExpansionStage(stage)           0, 8, or 13: the first stage of the expansion a stage is in
--
-- Texts that fit. The client draws letters a little wider than GetStringWidth says, so a box as wide as its measured text still wraps or cuts it (the zones on Exploration's Azeroth panel, 2026-12-30). A page never sizes a text by GetStringWidth or a wrapped one by GetStringHeight; it uses these, and tools/layout_test.py finds the rest:
--   J.TextWidth(text, font)           the room a line needs; font: GameFontHighlightSmall without one
--   J.TextHeight(fs, width)           gives a wrapped text its width, and returns the height it can need
--   J.PutPair(name, value, host, x, y, width)   a name at the left and its value at the right of one line; when both don't fit, the value stands under the name. Returns the y under them
--   J.FitText(fs, text, room, font, small)   one line: in font, else in small, else a size smaller; still too long, it ends in "..." and fs.cut is true
--   J.HoverWhole(frame, texts)        once per row: a hover with the whole of each text that J.FitText had to cut, under what the row's own hover says
--
-- Controls:
--   J.CreateHighlight(host, a, r, g, b)   the glow of a row under the mouse
--   J.CreateSelected(host)            the gold bar behind the picked row
--   J.CreateLock(host, height)        the padlock; the page places, shows, and hides it
--   J.CreateSectionBar(parent, toggle)  the blue bar over a section of a list, which a click closes and opens; bar:Set(name, figure, open)
--   J.CreateBar(host, height, edged, texture)  a progress bar on a dark track; edged: with the border of the achievement bars, gold until full; texture: another art than the flat one. bar:SetCount(done, total) fills it, brighter once full; bar:SetTint(r, g, b) gives it a color of its own
--   J.CreateSearch(host, width, opts) a search box, which says "Search" on every page (Chris, 2026-12-29). opts: inset (left of the text), least (letters a search needs), delay (seconds, 0: at once). The page sets box.onText = function (text) ... end, called with "" below least letters. box:Text() what is searched for; box:Fill(text) and box:Clear() change it without a call
--   J.CreateCard(host, solid)         a box with a thin border for one thing of a page; solid: darker, for the one with the buttons
--   J.CreateHeadRow(host, y, height, under, x)   a row with a name and a figure, and the frame under it: see there
--   J.CreateTitledCard(host, name)    a solid card under the blue bar: card.title, card.figure (a text at the bar's right), and card.body, the frame under the bar for what is in it
--   J.CreateCover(host, width, height, y, small)   darkens host under a box: see there
--   J.CreateSide(host, width)         the frame at the left of a page
--   J.CreateList(host, rowHeight, makeRow, draw, opts)   a list that scrolls by rows, as many as fit: see there
--   J.CreatePageBody(panel, opts)     a page and what it says while it has nothing to show: see there
--   J.CreateOrganize(host, width, opts)   the Organize button: see there
--   J.Confirm(text, accept, run)      asks first: run() after the button named accept
--   J.AskText(text, accept, value, maxLetters, run, empty)   asks for a text, value filled in: run(text); an empty one counts only with empty
--   J.CreateListHead(host, opts)      what stands above a collection's list: the newest five, its count, and the column heads: see there

local J = Journal

-----------------------------------------
-- texts

function J.Percent(done, total)
	return (total or 0) > 0 and math.floor(100 * done / total) .. "%" or "0%"
end

function J.Count(done, total)
	return J.Number(done) .. " / " .. J.Number(total)
end

function J.CountPercent(done, total)
	return J.Number(done) .. "/" .. J.Number(total) .. ", " .. J.Percent(done, total)
end

function J.StageName(stage)
	return "Progression stage " .. (stage or 0)
end
function J.StageLine(stage)
	return "Opens at progression stage " .. (stage or 0)
end

function J.StageTag(stage)
	return "|cffff5555" .. J.StageLine(stage) .. "|r"
end

-- The violet of everything that goes away at a later progression stage, as on Quests and Achievements.
J.PROGRESSION_COLOR = { 0.76, 0.6, 1 }
J.PROGRESSION_TAG = "|cffc299ffProgression|r"

-- Whether something is labeled Progression, whatever the character and whether or not it is there yet: it goes away at a stage, or opens at one that is not just an expansion's first; anything of a world event that waits for a stage.
function J.IsProgression(stage, ends, event)
	stage = tonumber(stage) or 0
	return (ends or 0) > 0 or stage > 0 and (event or stage ~= J.ExpansionStage(stage)) and true or false
end

function J.LeaveState(ends, mine, part)
	if (ends or 0) == 0 or not J.Has(J.HELLO_PROGRESSION) then return nil end
	return mine and "had" or (J.state or 18) < ends and "leaves" or part and "begun" or "gone"
end

function J.LeaveTag(ends, mine, part)
	local state = J.LeaveState(ends, mine, part)
	return state == "had" and "|cff808080Progression|r"
		or state == "gone" and "|cffff5555Gone since stage " .. ends .. "|r"
		or state == "begun" and "|cffc299ffProgression: begun before stage " .. ends .. "|r"
		or state == "leaves" and "|cffc299ffProgression: " .. (part and "begin " or "") .. "before stage " .. ends .. "|r"
		or nil
end

function J.LeaveNote(ends, part)
	if part and J.LeaveState(ends) then return "Progression: only a Progression character can get this. One thing its achievement asks for must be done before stage " .. ends .. "/18; the rest can be done later." end
	return J.LeaveState(ends) and "Progression: only a Progression character can get this, and only before stage " .. ends .. "/18." or nil
end

function J.FactionText(faction, text)
	text = text or J.FACTION_NAME[faction] or ""
	local color = J.FACTION_COLOR[faction]
	return color and ("|cff" .. color .. text .. "|r") or text
end

function J.LoadingText()
	return J.noServer and "The Journal's server part isn't answering." or "Loading..."
end

-- Splits a raw row on ',' into at most n values (the last keeps any further commas).
function J.SplitRow(row, n)
	local out, start = {}, 1
	while #out < n - 1 do
		local at = row:find(",", start, true)
		if not at then break end
		table.insert(out, row:sub(start, at - 1))
		start = at + 1
	end
	table.insert(out, row:sub(start))
	return unpack(out)
end
-- "60% (12 / 20)", or none ("-") without any.
function J.Rate(part, all, none)
	if (all or 0) <= 0 then return none or "-" end
	return J.Percent(part, all) .. " (" .. J.Count(part, all) .. ")"
end
function J.ExpansionStage(stage)
	stage = tonumber(stage) or 0
	return stage >= 13 and 13 or stage >= 8 and 8 or 0
end

-----------------------------------------
-- texts that fit

local DRAWN = 1.08 -- how much wider than it says the client may draw a text
local SMALLEST = 9
-- Gives a text a font object, in a size of its own when there is one. The client does nothing when the text already has that object, even when SetFont changed its size since, so the size is always set.
function J.SetFont(fs, font, size)
	font = type(font) == "string" and _G[font] or font
	fs:SetFontObject(font)
	local path, own, flags = STANDARD_TEXT_FONT, nil, nil
	if font and font.GetFont then path, own, flags = font:GetFont() end -- the tests' fonts have none
	if size or own then fs:SetFont(path, size or own, flags) end
end

local ruler
local function needs(text, font, size)
	if not ruler then
		ruler = (J.frame or UIParent):CreateFontString(nil, "BACKGROUND")
		ruler:SetPoint("TOPLEFT")
		ruler:Hide()
	end
	J.SetFont(ruler, font, size)
	ruler:SetText(text)
	return math.ceil((ruler:GetStringWidth() or 0) * DRAWN) + 1
end
function J.TextWidth(text, font) return needs(text or "", font or GameFontHighlightSmall) end

function J.TextHeight(fs, width)
	fs:SetHeight(0)
	fs:SetWidth(width / DRAWN)
	local height = math.ceil(fs:GetStringHeight() or 12)
	fs:SetWidth(width)
	return height
end

function J.PutPair(name, value, host, x, y, width)
	local left, right = J.TextWidth(name:GetText()), J.TextWidth(value:GetText())
	name:ClearAllPoints()
	value:ClearAllPoints()
	name:SetPoint("TOPLEFT", host, "TOPLEFT", x, -y)
	name:SetJustifyH("LEFT")
	if left + right + 6 <= width then
		name:SetSize(width - right - 6, 12)
		value:SetPoint("TOPRIGHT", host, "TOPLEFT", x + width, -y)
		value:SetSize(0, 12) -- as wide as it is: it fits
		value:SetJustifyH("RIGHT")
		return y + 12
	end
	y = y + J.TextHeight(name, width) + 1
	value:SetPoint("TOPLEFT", host, "TOPLEFT", x + 10, -y)
	value:SetJustifyH("LEFT")
	return y + J.TextHeight(value, width - 10)
end

function J.FitText(fs, text, room, font, small)
	text = text or ""
	local r, g, b = fs:GetTextColor()
	local size
	if needs(text, font) > room then
		font = small or font
		if needs(text, font) > room then size = SMALLEST end
	end
	J.SetFont(fs, font, size)
	fs:SetTextColor(r, g, b) -- a font object brings its own color
	fs.cut = size ~= nil and needs(text, font, size) > room
	fs:SetText(text)
end

-- J.FitText for a place that can hold more lines: a text that is still too long at the smallest size goes on up to `most` lines of LINE pixels. The text's own height becomes `one` for a single line, else what its lines need, and is returned with the number of lines.
local LINE = 10
function J.FitLines(fs, text, room, most, one, font, small)
	J.FitText(fs, text, room, font, small)
	local lines, height = 1, one
	if fs.cut and most > 1 then
		local single = ruler:GetStringHeight() or LINE -- FitText measured it last, at the smallest size
		ruler:SetWidth(room / DRAWN)
		local all = math.max(2, math.floor((ruler:GetStringHeight() or 0) / math.max(1, single) + 0.5))
		ruler:SetWidth(0)
		fs.cut = all > most
		lines = math.min(all, most)
		height = lines * LINE + 1
	end
	fs:SetHeight(height)
	return height, lines
end

function J.HoverWhole(frame, texts)
	local had = frame:GetScript("OnEnter") ~= nil
	local function enter(self)
		local own = had and GameTooltip:IsShown() -- the row's own hover came first
		for _, fs in ipairs(texts) do
			if fs.cut and fs:IsVisible() then
				if not own then
					GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
					own = true
				end
				GameTooltip:AddLine(fs:GetText(), 1, 1, 1, true)
				GameTooltip:Show()
			end
		end
	end
	local function leave() GameTooltip:Hide() end
	for _, fs in ipairs(texts) do fs.whole = frame end -- tools/layout_test.py looks for it
	frame:EnableMouse(true)
	if had then frame:HookScript("OnEnter", enter) else frame:SetScript("OnEnter", enter) end
	if frame:GetScript("OnLeave") then frame:HookScript("OnLeave", leave) else frame:SetScript("OnLeave", leave) end
end

-----------------------------------------
-- controls

function J.CreateHighlight(host, a, r, g, b)
	local glow = host:CreateTexture(nil, "HIGHLIGHT")
	glow:SetAllPoints(host)
	glow:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
	glow:SetBlendMode("ADD")
	if a then glow:SetVertexColor(r or 1, g or 1, b or 1, a) end
	return glow
end

-- A line that is a link, for a pane without panel rows: line:Set(link) with J.ReputationLink's { text, icon, tip, click }, or nil to hide it.
function J.CreateLinkLine(parent)
	local b = CreateFrame("Button", nil, parent)
	b:SetHeight(16)
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetSize(14, 14)
	b.icon:SetPoint("LEFT", b, "LEFT", 0, 0)
	b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	b.text:SetPoint("LEFT", b.icon, "RIGHT", 4, 0)
	b.text:SetPoint("RIGHT", b, "RIGHT", 0, 0)
	b.text:SetJustifyH("LEFT")
	J.CreateHighlight(b)
	b:SetScript("OnClick", function (self)
		if not self.link then return end
		PlaySound("igMainMenuOptionCheckBoxOn")
		self.link.click()
	end)
	J.SetTooltip(b, function (tip)
		if not b.link then return end
		tip:SetText(b.link.text, 1, 0.82, 0, 1, true)
		tip:AddLine(b.link.tip, 0.6, 0.8, 1, true)
	end, "ANCHOR_RIGHT")
	function b:Set(link)
		self.link = link
		if link then
			self.icon:SetTexture(link.icon)
			self.text:SetText(link.text)
		end
		J.SetShown(self, link ~= nil)
	end
	b:Hide()
	return b
end

function J.CreateSelected(host)
	local bar = host:CreateTexture(nil, "BACKGROUND")
	bar:SetAllPoints(host)
	bar:SetTexture("Interface\\QuestFrame\\UI-QuestLogTitleHighlight")
	bar:SetBlendMode("ADD")
	bar:SetVertexColor(1, 0.82, 0, 0.5)
	return bar
end

function J.CreateLock(host, height)
	local lock = host:CreateTexture(nil, "OVERLAY")
	lock:SetTexture(J.LOCK_TEXTURE)
	lock:SetTexCoord(unpack(J.LOCK_COORDS))
	lock:SetSize((height or 14) * 0.82, height or 14)
	return lock
end

-- A small framed word after a name (a kind of quest or faction): tag:Set(text) sets it and its width, which it returns.
J.TAG_HEIGHT = 14
function J.CreateTag(host)
	local t = CreateFrame("Frame", nil, host)
	t:SetHeight(J.TAG_HEIGHT)
	J.SetBox(t, 1, nil, nil, { 0.66, 0.56, 0.36, 1 }, { edgeFile = "Interface\\Buttons\\WHITE8X8" })
	t.text = t:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	t.text:SetPoint("CENTER", t, "CENTER", 0, 0)
	t.text:SetTextColor(0.94, 0.86, 0.66)
	function t:Set(text)
		self.text:SetText(text)
		local width = J.TextWidth(text) + 6
		self:SetWidth(width)
		return width
	end
	return t
end

local BAR, FULL, EDGED, EDGED_FULL = { 0.1, 0.6, 0.1 }, { 0.25, 0.85, 0.25 }, { 0.9, 0.7, 0.1 }, { 0.25, 1, 0.25 }

-- The blue bar over a section of a list (Chris, 2026-12-30), the one heading of its kind: the Currency tab's own art, the Journal's arrow, the section's name, and a figure at the right. The whole bar is the button that closes and opens the section. bar:Set(name, figure, open), figure nil for none; toggle(bar) is a click.
J.SECTION_BAR = 22
function J.CreateSectionBar(parent, toggle)
	local b = CreateFrame("Button", nil, parent)
	b:SetHeight(J.SECTION_BAR)
	J.CreateHeaderBand(b)
	b.caret = b:CreateTexture(nil, "ARTWORK")
	b.caret:SetSize(J.CARET_SIZE, J.CARET_SIZE)
	b.caret:SetPoint("LEFT", b, "LEFT", 6, 0)
	b.figure = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	b.figure:SetPoint("RIGHT", b, "RIGHT", -8, 0)
	b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	b.text:SetPoint("LEFT", b.caret, "RIGHT", 5, 0)
	b.text:SetPoint("RIGHT", b.figure, "LEFT", -5, 0)
	b.text:SetHeight(14)
	b.text:SetJustifyH("LEFT")
	J.CreateHighlight(b, 0.2)
	b:SetScript("OnClick", function (self)
		PlaySound("igMainMenuOptionCheckBoxOn")
		toggle(self)
	end)
	function b:Set(name, figure, open)
		J.SetCaret(self.caret, open)
		self.text:SetText(name)
		self.figure:SetText(figure or "")
	end
	return b
end

-- The star that makes a row of a list a favorite: gold when it is one, a faint gray when not. The page gives it its click and hover. star:SetOn(on).
function J.CreateFavoriteStar(parent)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(20, 20)
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetTexture(J.FAVORITES.icon)
	b.icon:SetSize(16, 16)
	b.icon:SetPoint("CENTER", b, "CENTER", 0, 0)
	J.CreateHighlight(b, 0.3)
	function b:SetOn(on)
		self.on = on and true or false
		self.icon:SetDesaturated(not on)
		self.icon:SetAlpha(on and 1 or 0.35)
	end
	return b
end

-- A card that lists things in sections under one header: an arrow that folds the whole card, its name, a count, a search, and the button that closes or opens every section (All Stats and All Skills on Attributes & Skills). The page draws the rows on card.content.
-- o: saved() gives the table that keeps .folded and .closed (sections by name), names() every section's name, changed() draws the page again, tip the hover of the search.
-- card:Begin(width) starts a drawing and returns whether the card is open and the y under the header; card:Section(name, figure, y) puts a section's blue bar there and returns whether it is open and the y under it; card:Finish(y, count) ends it and returns the card's height. card:Want() is what is searched, in lower case. card:Unfold() opens the card for the next drawing.
function J.CreateListCard(host, name, o)
	local card = CreateFrame("Frame", nil, host)
	J.SetBox(card, 14, 3, nil, { 0.75, 0.62, 0.35, 1 })
	local content = CreateFrame("Frame", nil, card)
	content:SetPoint("TOPLEFT", card, "TOPLEFT", 8, -6)
	content:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -8, 6)
	card.content = content
	local head = CreateFrame("Button", nil, content)
	head:SetPoint("TOPLEFT", content, "TOPLEFT", 0, 0)
	head:SetSize(28 + J.TextWidth(name, "GameFontNormalLarge"), 24)
	head.caret = head:CreateTexture(nil, "ARTWORK")
	head.caret:SetSize(J.CARET_SIZE, J.CARET_SIZE)
	head.caret:SetPoint("LEFT", head, "LEFT", 4, 0)
	head.title = head:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	head.title:SetPoint("LEFT", head.caret, "RIGHT", 6, 0)
	head.title:SetText(name)
	J.CreateHighlight(head)
	head:SetScript("OnClick", function ()
		PlaySound("igMainMenuOptionCheckBoxOn")
		o.saved().folded = not o.saved().folded or nil
		o.changed()
	end)
	local count = content:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	count:SetPoint("LEFT", head.title, "RIGHT", 10, -1)
	local function closed()
		local s = o.saved()
		s.closed = s.closed or {}
		return s.closed
	end
	local fold = J.CreateFoldButton(content, function () return next(closed()) == nil end, function (open)
		o.saved().closed = {}
		if not open then for _, section in ipairs(o.names()) do closed()[section] = true end end
		o.changed()
	end)
	fold:SetPoint("TOPRIGHT", content, "TOPRIGHT", -4, 0)
	local search = J.CreateSearch(content, 150, { delay = 0.15 })
	search:SetPoint("RIGHT", fold, "LEFT", -8, 0)
	search.onText = function () o.changed() end
	J.SetTooltip(search, o.tip)
	card.search = search
	local bars = J.CreatePool(function ()
		return J.CreateSectionBar(content, function (self)
			closed()[self.group] = not closed()[self.group] or nil
			o.changed()
		end)
	end)

	function card:IsOpen() return not o.saved().folded end
	function card:Unfold() o.saved().folded = nil end
	function card:Want() return search:Text():lower() end
	function card:Begin(width)
		local open = self:IsOpen()
		self:SetWidth(width)
		bars:Reset()
		J.SetCaret(head.caret, open)
		J.SetShown(search, open)
		J.SetShown(fold, open)
		fold:Update()
		return open, 30
	end
	-- A search looks into closed sections too.
	function card:Section(section, figure, y)
		local open = self:Want() ~= "" or not closed()[section]
		local bar = bars:Get()
		bar.group = section
		bar:ClearAllPoints()
		bar:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
		bar:SetPoint("RIGHT", content, "RIGHT", 0, 0)
		bar:Set(section, figure, open)
		return open, y + J.SECTION_BAR + 2
	end
	function card:Finish(y, words)
		count:SetText(words or "")
		local height = self:IsOpen() and y + 16 or 36
		self:SetHeight(height)
		return height
	end
	return card
end

function J.CreateBar(host, height, edged, texture)
	local bar = CreateFrame("StatusBar", nil, host)
	bar:SetStatusBarTexture(texture or "Interface\\TargetingFrame\\UI-StatusBar")
	bar:SetHeight(height)
	bar:SetMinMaxValues(0, 1)
	bar:EnableMouse(false)
	if edged then
		bar.edge = bar:CreateTexture(nil, "BACKGROUND")
		bar.edge:SetPoint("TOPLEFT", bar, "TOPLEFT", -1, 1)
		bar.edge:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 1, -1)
		bar.edge:SetTexture(0.5, 0.45, 0.35, 1)
	end
	bar.track = bar:CreateTexture(nil, edged and "BORDER" or "BACKGROUND")
	bar.track:SetAllPoints(bar)
	if edged then bar.track:SetTexture(0.06, 0.05, 0.04, 1) else bar.track:SetTexture(0.2, 0.165, 0.125, 1) end -- light enough to show an empty bar on the dark plates
	local tint
	function bar:SetTint(r, g, b) tint = r and { r, g, b } or nil end
	function bar:SetCount(done, total)
		done, total = done or 0, total or 0
		self:SetMinMaxValues(0, math.max(1, total))
		self:SetValue(done)
		local full = total > 0 and done >= total
		local c = tint or edged and (full and EDGED_FULL or EDGED) or full and FULL or BAR
		self:SetStatusBarColor(c[1], c[2], c[3])
	end
	return bar
end

function J.CreateCard(host, solid)
	local card = CreateFrame("Frame", nil, host)
	return J.SetBox(card, 10, 2, solid and { 0.13, 0.11, 0.07, 0.95 } or { 0.09, 0.08, 0.06, 0.8 }, { 0.42, 0.36, 0.26, 1 })
end

-- A row at the top of host (y from its top, height) with a name and a figure, and the frame for what stands under it, which starts at under: head (head.name, head.figure), body. The name is x from the row's left; the caller places the figure.
function J.CreateHeadRow(host, y, height, under, x)
	local head = CreateFrame("Frame", nil, host)
	head:SetPoint("TOPLEFT", host, "TOPLEFT", 8, -y)
	head:SetPoint("TOPRIGHT", host, "TOPRIGHT", -8, -y)
	head:SetHeight(height)
	head.name = head:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	head.name:SetPoint("LEFT", head, "LEFT", x, 0)
	head.figure = head:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	local body = CreateFrame("Frame", nil, host)
	body:SetPoint("TOPLEFT", host, "TOPLEFT", 0, -under)
	body:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", 0, 0)
	return head, body
end

-- A card under the blue bar that heads every list of the Journal (Guild, Who, Talents). The page places it.
function J.CreateTitledCard(host, name)
	local card = J.CreateCard(host, true)
	local bar, body = J.CreateHeadRow(card, 7, 18, 25, 10)
	J.CreateHeaderBand(bar)
	bar.name:SetText(name or "")
	bar.figure:SetPoint("RIGHT", bar, "RIGHT", -10, 0)
	card.title, card.figure, card.body = bar.name, bar.figure, body
	return card
end

-- The dark box with an icon at the top left of a detail panel, beside its title (the quest pane, Reputations): badge.icon, size by size, which the page places and fills.
function J.CreateBadge(host, size)
	local badge = CreateFrame("Frame", nil, host)
	badge:SetSize(36, 36)
	badge:SetPoint("TOPLEFT", host, "TOPLEFT", 0, 0)
	J.SetBox(badge, 10, 2, { 0.1, 0.08, 0.05, 1 }, { 0.7, 0.58, 0.32, 1 })
	badge.icon = badge:CreateTexture(nil, "ARTWORK")
	badge.icon:SetSize(size, size)
	return badge
end

-- The ID of what a detail panel shows, gray, at the panel's bottom right (achievements, quests): line:SetID(id, tip); without an id it is empty. tip is its hover, which says where the thing comes from. The panel leaves 24 px free at its foot.
function J.CreateIDLine(pane)
	local line = CreateFrame("Frame", nil, pane)
	line:SetSize(80, 14)
	line:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", -10, 7)
	line:EnableMouse(true)
	line.text = line:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	line.text:SetPoint("RIGHT", line, "RIGHT", 0, 0)
	line.text:SetJustifyH("RIGHT")
	J.SetTooltip(line, function (tip) if line.tip then tip:AddLine(line.tip) end end)
	function line:SetID(id, tip)
		self.text:SetText(id and tostring(id) or "")
		self.tip = id and tip or nil
	end
	return line
end

-- The lines of a page of running text (the Wiki, Patch Notes): lines.Line(font, text, x, y, width) writes one and returns its height and its text, lines.used is how many are out, and lines.Reset() hides them all and starts again. spacing: between the rows of one text.
function J.CreateLines(content, spacing)
	local lines, made = { used = 0 }, {}
	function lines.Line(font, text, x, y, width)
		lines.used = lines.used + 1
		local fs = made[lines.used]
		if not fs then
			fs = content:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
			fs:SetJustifyH("LEFT")
			fs:SetJustifyV("TOP")
			fs:SetSpacing(spacing)
			made[lines.used] = fs
		end
		fs:SetFontObject(font)
		fs:ClearAllPoints()
		fs:SetPoint("TOPLEFT", content, "TOPLEFT", x, -y)
		fs:SetWidth(width)
		fs:SetText(text)
		fs:Show()
		return J.TextHeight(fs, width), fs
	end
	function lines.Reset()
		for i = 1, lines.used do made[i]:Hide() end
		lines.used = 0
	end
	return lines
end

-- Darkens host and keeps clicks from it, for a box over it: cover, and cover.box (width by height, in the middle, y above it). small: the thin border, and the mouse wheel still scrolls what is under it.
function J.CreateCover(host, width, height, y, small)
	local cover = CreateFrame("Frame", nil, host)
	cover:SetAllPoints(host)
	cover:SetFrameLevel(host:GetFrameLevel() + 30)
	cover:EnableMouse(true)
	if not small then
		cover:EnableMouseWheel(true)
		cover:SetScript("OnMouseWheel", function () end)
	end
	local dim = cover:CreateTexture(nil, "BACKGROUND")
	dim:SetAllPoints(cover)
	dim:SetTexture(0, 0, 0, 0.65)
	local box = CreateFrame("Frame", nil, cover)
	box:SetSize(width, height)
	box:SetPoint("CENTER", cover, "CENTER", 0, y or 0)
	J.SetBox(box, small and 16 or 32, small and 4 or { left = 11, right = 12, top = 12, bottom = 11 }, true, nil, { bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background", edgeFile = not small and "Interface\\DialogFrame\\UI-DialogBox-Border" or nil, tile = true, tileSize = 32 })
	cover.box = box
	return cover
end

function J.CreateSearch(host, width, opts)
	local box = J.CreateEditBox(host, width)
	local id = J.UniqueName("Search")
	local last = ""
	box.hint = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	box.hint:SetPoint("LEFT", box, "LEFT", opts.inset or 2, 0)
	box.hint:SetText("Search")
	box.hint:SetTextColor(0.6, 0.6, 0.6)
	local function showHint() J.SetShown(box.hint, (box:GetText() or "") == "" and not box:HasFocus()) end
	function box:Text()
		local text = self:GetText() or ""
		return #text >= (opts.least or 1) and text or ""
	end
	-- Emptied, or filled, by the page itself, which draws what follows.
	function box:Fill(text)
		last = text
		if (self:GetText() or "") ~= text then self:SetText(text) end
		showHint()
	end
	function box:Clear()
		self:Fill("")
		self:ClearFocus()
	end
	box:SetScript("OnTextChanged", function (self)
		showHint()
		local text = self:Text()
		if text == last then return end
		last = text
		local function tell() if last == text and box.onText then box.onText(text) end end
		if opts.delay == 0 then tell() else J.Debounce(id, opts.delay or 0.3, tell) end
	end)
	J.On("START_OVER", function () box:Clear() end)
	box:SetScript("OnEditFocusGained", function (self) self.hint:Hide() end)
	box:SetScript("OnEditFocusLost", function () showHint() if box.onLeave then box.onLeave() end end)
	box:SetScript("OnEscapePressed", function (self)
		self:SetText("")
		self:ClearFocus()
	end)
	return box
end

StaticPopupDialogs["JOURNAL_CONFIRM"] = {
	text = "%s",
	button2 = CANCEL,
	OnAccept = function (self, data) if data and data.run then data.run() end end,
	timeout = 0,
	whileDead = 1,
	hideOnEscape = 1,
}
StaticPopupDialogs["JOURNAL_TEXT"] = {
	text = "%s",
	button2 = CANCEL,
	hasEditBox = 1,
	OnShow = function (self, data)
		local box = _G[self:GetName() .. "EditBox"]
		box:SetText(data and data.value or "")
		box:HighlightText()
		box:SetFocus()
	end,
	OnAccept = function (self, data)
		local text = (_G[self:GetName() .. "EditBox"]:GetText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
		if data and (text ~= "" or data.empty) then data.run(text) end
	end,
	EditBoxOnEnterPressed = function (self)
		local parent = self:GetParent()
		StaticPopupDialogs["JOURNAL_TEXT"].OnAccept(parent, parent.data)
		parent:Hide()
	end,
	EditBoxOnEscapePressed = function (self) self:GetParent():Hide() end,
	timeout = 0,
	whileDead = 1,
	hideOnEscape = 1,
}

function J.Confirm(text, accept, run)
	StaticPopupDialogs["JOURNAL_CONFIRM"].button1 = accept
	StaticPopup_Show("JOURNAL_CONFIRM", text, nil, { run = run })
end

function J.AskText(text, accept, value, maxLetters, run, empty)
	local t = StaticPopupDialogs["JOURNAL_TEXT"]
	t.button1, t.maxLetters = accept, maxLetters
	StaticPopup_Show("JOURNAL_TEXT", text, nil, { run = run, value = value, empty = empty })
end

function J.CreateSide(host, width, foot)
	local side = CreateFrame("Frame", nil, host)
	side:SetPoint("TOPLEFT", host, "TOPLEFT", 0, 0)
	side:SetPoint("BOTTOMLEFT", host, "BOTTOMLEFT", 0, foot or 0)
	side:SetWidth(width)
	return side
end

-- A list in host (an inset) with rows of one height, as many as fit. makeRow(row) fills in a new row, already placed; draw() draws entries list.offset + 1 on, beginning with list.Begin() (how many rows, and that offset) and ending with list.Update(total, message), message for when there is nothing to list. list.Top() goes to the top; list.Reveal(i, total) scrolls to entry i when it is out of view. opts, for a list that isn't alone in its pane: x, y (where the rows start), pad (the height they can't use), box (the scroll area's left, top, right, and bottom), frame ("Button"), inner (true: only the scroll area's height counts, not the pane's), resized (instead of draw when the height changes).
function J.CreateList(host, rowHeight, makeRow, draw, opts)
	opts = opts or {}
	local list = { rows = {}, count = 0, offset = 0 }
	local x, y, area = opts.x or 6, opts.y or 6, opts.box or { 4, -4, -26, 4 }
	local name = J.UniqueName("List")
	local scroll = CreateFrame("ScrollFrame", name, host, "FauxScrollFrameTemplate")
	scroll:SetPoint("TOPLEFT", host, "TOPLEFT", area[1], area[2])
	scroll:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", area[3], area[4])
	list.scroll = scroll
	list.empty = host:CreateFontString(nil, "OVERLAY", "GameFontDisable")
	list.empty:SetPoint("TOP", host, "TOP", 0, -54 - y)
	list.empty:SetWidth(math.max(120, (host:GetWidth() or 0) - 40))
	list.empty:Hide()
	local function make(i)
		local row = CreateFrame(opts.frame or "Button", nil, host)
		row:SetHeight(rowHeight)
		row:SetPoint("TOPLEFT", host, "TOPLEFT", x, -y - (i - 1) * rowHeight)
		row:SetPoint("RIGHT", scroll, "RIGHT", 0, 0)
		makeRow(row)
		return row
	end
	-- Begins a draw: as many rows as the pane holds, and where the list stands.
	function list.Begin()
		list.count = J.FitRows(list.rows, opts.inner and scroll or host, rowHeight, make, opts.resized or draw, opts.pad)
		list.offset = FauxScrollFrame_GetOffset(scroll)
		return list.count, list.offset
	end
	function list.Update(total, message)
		FauxScrollFrame_Update(scroll, total, list.count, rowHeight)
		list.empty:SetText(message or "")
		J.SetShown(list.empty, message ~= nil)
	end
	local quiet = false -- true: the list moves without a draw
	local function go(offset)
		FauxScrollFrame_SetOffset(scroll, offset)
		local bar = _G[name .. "ScrollBar"]
		if bar then bar:SetValue(offset * rowHeight) end
	end
	function list.Top() go(0) end
	function list.Reveal(i, total)
		local offset = FauxScrollFrame_GetOffset(scroll)
		if i > offset and i <= offset + list.count then return end
		go(math.max(0, math.min(i - 1, total - list.count)))
		draw()
	end
	scroll:SetScript("OnVerticalScroll", function (self, offset) FauxScrollFrame_OnVerticalScroll(self, offset, rowHeight, quiet and function () end or draw) end)
	J.On("START_OVER", function ()
		quiet = true
		go(0)
		scroll:SetVerticalScroll(0)
		quiet = false
	end)
	return list
end

-- page.body holds the page. page.Say(text, sub) shows a message instead of it, and page.Show() the page again. page.Wait() says opts.loading ("Loading..."), but only once an answer takes a moment (J.WAIT_DELAY); until then what was there stays. A text for Say that begins with "Loading" waits the same way. page.Ready() is true once the server part answers, else the page says so.
function J.CreatePageBody(panel, opts)
	opts = opts or {}
	local page = { body = CreateFrame("Frame", nil, panel) }
	page.body:SetAllPoints(panel)
	page.body:Hide()
	page.status = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	page.status:SetPoint("CENTER", panel, "CENTER", 0, 20)
	page.status:SetWidth(520)
	page.sub = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	page.sub:SetPoint("TOP", page.status, "BOTTOM", 0, -10)
	page.sub:SetWidth(520)
	local function say(text, sub)
		page.body:Hide()
		page.status:SetText(text)
		page.sub:SetText(sub or "")
		page.status:Show()
		J.SetShown(page.sub, sub ~= nil)
	end
	local loading = opts.loading or "Loading..."
	local wait = J.CreateWait(function () if panel:IsVisible() then say(loading) end end)
	function page.Wait(text)
		loading = text or opts.loading or "Loading..."
		wait.Start()
	end
	function page.Say(text, sub)
		if text:find("^Loading") then page.Wait(text) return end
		wait.Stop()
		say(text, sub)
	end
	function page.Show()
		wait.Stop()
		page.status:Hide()
		page.sub:Hide()
		page.body:Show()
	end
	function page.Ready()
		if J.serverReady then return true end
		page.Say(J.LoadingText())
		return false
	end
	return page
end

-- opts: orders() -> { { key, name, tip }, ... } as offered now, current() -> key, pick(key).
function J.CreateOrganize(host, width, opts)
	local button = J.CreateDropdown(host, width or 96, function ()
		local items = {}
		for _, o in ipairs(opts.orders()) do
			table.insert(items, { text = o.name, checked = opts.current() == o.key, tooltipTitle = o.name, tooltipText = o.tip, func = function ()
				CloseDropDownMenus()
				if opts.current() ~= o.key then opts.pick(o.key) end
			end })
		end
		return items
	end)
	button:SetText("Organize")
	J.SetTooltip(button, function (tip)
		for _, o in ipairs(opts.orders()) do
			if o.key == opts.current() then
				tip:SetText("Organize: " .. o.name, 1, 0.82, 0)
				tip:AddLine(o.tip, 1, 1, 1, true)
			end
		end
	end)
	return button
end

-----------------------------------------
-- above the list of a collection

-- Every sub-tab of Collections has the same head over its list (Chris, 2026-12-27): a card with the five newest, "Collected: 19 / 1,575" under it (Chris, 2026-12-29), and two column heads that sort (Chris, 2026-12-28; CoreColumns.lua).
--   opts.key         the sub-tab's key: J.CollectionSort(key) keeps the order, and COLLECTION_SORT (key) fires when it changes
--   opts.title       "Recent mounts"; opts.none what the card says when it is empty
--   opts.name        the first column ("Name"), and opts.had the second ("Collected"); opts.tip more about the second
--   opts.newest(n)   the newest n, newest first; without it there is no card with them, and none of its options (the Armory; Chris, 2026-12-29)
--   opts.icon(e), opts.tooltip(tip, e), opts.click(e)
-- head.Set(label, done, total) draws it; total nil: a plain number. head.height: how far down the list starts.
local RECENT, TILE = 5, 28

-- A slot that holds a real item (the Library's letters, the Armory's pieces): b.icon, and b:Set(texture, state, r, g, b2): state "in" (in its slot; the frame in the color given), "have" (can be put in: a gold frame), "read" (nothing to put in, but it counts: an amber frame), or anything else (still to find).
function J.CreateItemSlot(parent, size)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(size, size)
	local under = b:CreateTexture(nil, "BACKGROUND")
	under:SetTexture("Interface\\Buttons\\UI-EmptySlot-Disabled")
	under:SetSize(size * 5 / 3, size * 5 / 3)
	under:SetPoint("CENTER", b, "CENTER", 0, 0)
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetPoint("TOPLEFT", b, "TOPLEFT", 2, -2)
	b.icon:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -2, 2)
	b.glow = b:CreateTexture(nil, "OVERLAY")
	b.glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
	b.glow:SetBlendMode("ADD")
	b.glow:SetSize(size * 1.75, size * 1.75)
	b.glow:SetPoint("CENTER", b, "CENTER", 0, 0)
	b.glow:Hide()
	b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
	function b:Set(texture, state, red, green, blue)
		self.icon:SetTexture(texture)
		local full = state == "in" or state == "read"
		self.icon:SetDesaturated(not full)
		self.icon:SetAlpha(full and 1 or state == "have" and 0.75 or 0.3)
		J.SetShown(self.glow, full or state == "have")
		if state == "have" then red, green, blue = 1, 0.82, 0 elseif state == "read" then red, green, blue = 1, 0.5, 0.15 end
		self.glow:SetVertexColor(red or 0.4, green or 1, blue or 0.4, 0.8)
	end
	return b
end

function J.CreateListHead(host, opts)
	local head = {}
	-- J.CollectionSort's words for a column and its way.
	local order = J.CreateOrder({
		{ key = "name", name = opts.name or "Name", left = 8, width = 110 },
		{ key = "had", name = opts.had or "Collected", first = "down", right = 28, width = 110, tip = opts.tip },
	}, {
		sorts = true, default = "name",
		get = function ()
			local dated = J.CollectionDated(opts.key)
			if dated then return "had", dated == "newest" end
			return "name", J.CollectionSort(opts.key) == "za"
		end,
		set = function (key, down) J.SetCollectionSort(opts.key, key == "had" and (down and "newest" or "oldest") or down and "za" or nil) end,
	})
	local heads = J.CreateColumnHeads(host, order, function () end) -- COLLECTION_SORT draws the list
	head.heads = heads
	head.count = host:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	head.count:SetJustifyH("LEFT")

	local function setCount(label, done, total)
		heads.Draw()
		head.count:SetText(label .. ": |cffffffff" .. (total and J.Count(done, total) or J.Number(done)) .. "|r")
	end
	if not opts.newest then
		head.count:SetPoint("TOPLEFT", host, "TOPLEFT", 6, -7)
		head.count:SetPoint("RIGHT", host, "RIGHT", -6, 0)
		heads:SetPoint("TOPLEFT", host, "TOPLEFT", 0, -24)
		heads:SetPoint("RIGHT", host, "RIGHT", 0, 0)
		head.height, head.Set = 24 + J.COLUMN_HEAD, setCount
		return head
	end

	local card = J.CreateInset(host)
	card:SetPoint("TOPLEFT", host, "TOPLEFT", 0, 0)
	card:SetPoint("RIGHT", host, "RIGHT", 0, 0)
	card:SetHeight(58)
	head.count:SetPoint("TOPLEFT", card, "BOTTOMLEFT", 6, -7)
	head.count:SetPoint("RIGHT", host, "RIGHT", -6, 0)
	heads:SetPoint("TOPLEFT", card, "BOTTOMLEFT", 0, -24)
	heads:SetPoint("RIGHT", host, "RIGHT", 0, 0)
	head.height = 58 + 24 + J.COLUMN_HEAD
	local caption = card:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	caption:SetPoint("TOPLEFT", card, "TOPLEFT", 8, -7)
	head.caption = caption
	local none = card:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	none:SetPoint("CENTER", card, "CENTER", 0, -8)
	head.tiles = {}
	for i = 1, RECENT do
		local b = CreateFrame("Button", nil, card)
		b:SetSize(TILE, TILE)
		b:SetPoint("TOPLEFT", card, "TOPLEFT", 10 + (i - 1) * 47, -23)
		b.icon = b:CreateTexture(nil, "ARTWORK")
		b.icon:SetAllPoints(b)
		b:SetPushedTexture("Interface\\Buttons\\UI-Quickslot-Depress")
		b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
		b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		b:SetScript("OnClick", function (self) if self.recent then J.Step(opts.click, self.recent) end end)
		J.SetTooltip(b, function (tip, self) if self.recent then opts.tooltip(tip, self.recent) end end, "ANCHOR_RIGHT")
		head.tiles[i] = b
	end
	function head.Set(label, done, total)
		setCount(label, done, total)
		caption:SetText(type(opts.title) == "function" and opts.title() or opts.title)
		none:SetText(opts.none or "The next one you collect shows here.")
		local list = opts.newest(RECENT)
		for i, b in ipairs(head.tiles) do
			b.recent = list[i]
			J.SetShown(b, list[i] ~= nil)
			if list[i] then b.icon:SetTexture(opts.icon(list[i])) end
		end
		J.SetShown(none, #list == 0)
	end
	return head
end

-- Orders a list by when each was had, for a sort of J.CollectionSort (nil: only what is had first; "za": that, with same turned around): at(e) is its time, nil or 0 when it isn't known. What isn't had comes last, what was there before the Journal kept count is the oldest; same(a, b) settles the rest.
function J.SortByDate(list, sort, had, at, same)
	local dated = sort == "newest" or sort == "oldest"
	table.sort(list, function (a, b)
		local ha, hb = had(a) and true or false, had(b) and true or false
		if ha ~= hb then return ha end
		if ha and dated then
			local x, y = at(a) or 0, at(b) or 0
			if x ~= y then if sort == "newest" then return x > y end return x < y end
		end
		if sort == "za" then return same(b, a) end
		return same(a, b)
	end)
	return list
end

-- The newest n of a list by at(e); those without a time are left out.
function J.Newest(list, n, at)
	local out = {}
	for _, e in ipairs(list) do if (at(e) or 0) > 0 then table.insert(out, e) end end
	table.sort(out, function (a, b)
		local x, y = at(a), at(b)
		if x ~= y then return x > y end
		return (a.id or 0) > (b.id or 0)
	end)
	for i = #out, n + 1, -1 do out[i] = nil end
	return out
end

-----------------------------------------
-- A window of its own that tells the player something: a title, a scrolling text, and two buttons. Escape and its close button close it.
--
-- f = J.CreateNotice(name, title, width, close, other, run): close and other are the buttons' words, run is called after the second one closed the window. f.scroll.content holds the text, f.textWidth wide; f:Open(height) shows the window at the size its text needs.

local NOTICE_MIN, NOTICE_MAX = 170, 480

function J.CreateNotice(name, title, width, close, other, run)
	local f = CreateFrame("Frame", name, UIParent)
	f:SetFrameStrata("DIALOG")
	f:SetToplevel(true)
	f:SetSize(width, NOTICE_MIN)
	f:SetPoint("CENTER", UIParent, "CENTER", 0, 60)
	f:SetMovable(true)
	f:SetClampedToScreen(true)
	f:EnableMouse(true)
	f:Hide()
	local top = 10 - J.DressWindow(f, { closeName = name .. "CloseButton" })
	f:SetTitleText(title)
	table.insert(UISpecialFrames, name)
	f.scroll = J.CreateScrollArea(f)
	f.scroll:SetPoint("TOPLEFT", f, "TOPLEFT", 26, -top)
	f.scroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -44, 54)
	f.textWidth = width - 26 - 44 - 8

	local ok = J.CreateButton(f, close, 110, 24)
	ok:SetPoint("BOTTOMRIGHT", f, "BOTTOM", -6, 20)
	ok:SetScript("OnClick", function () f:Hide() end)
	local more = J.CreateButton(f, other, 130, 24)
	more:SetPoint("BOTTOMLEFT", f, "BOTTOM", 6, 20)
	more:SetScript("OnClick", function ()
		f:Hide()
		run()
	end)

	function f:Open(height)
		self:SetHeight(math.max(NOTICE_MIN, math.min(NOTICE_MAX, height + top + 66)))
		self:Show()
		self.scroll:SetContentHeight(height + 4)
		self.scroll:ScrollToTop()
	end
	return f
end

-- Runs run now, or when combat ends. A later call with the same key takes the place of one that still waits.
local afterCombat, quiet = {}, nil
function J.AfterCombat(key, run)
	if not InCombatLockdown() then run() return end
	afterCombat[key] = run
	if quiet then return end
	quiet = CreateFrame("Frame")
	quiet:RegisterEvent("PLAYER_REGEN_ENABLED")
	quiet:SetScript("OnEvent", function ()
		local waiting = afterCombat
		afterCombat = {}
		for _, start in pairs(waiting) do start() end
	end)
end

-----------------------------------------
-- A page that is not built yet: its name, and what it will do. Its Work in Progress notice is the notice of its row in J.TOFU_TABS.

function J.CreatePlannedPage(panel, name, text)
	local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	title:SetPoint("TOP", panel, "TOP", 0, -90)
	title:SetText(name)
	local body = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	body:SetPoint("TOP", title, "BOTTOM", 0, -24)
	body:SetWidth(560)
	body:SetJustifyH("LEFT")
	body:SetSpacing(4)
	body:SetText(text)
end

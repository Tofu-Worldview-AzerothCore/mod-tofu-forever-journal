-- Tofu Worldview fork: a month of days in the look of the game's own calendar (Blizzard_Calendar), with its pictures. World Events is made on it (TofuWorldEvents.lua), which says what stands on a day; this file only draws. No server side.
--
-- J.CreateMonthGrid(parent, width, height, spec) returns a frame of that size. spec: fill(cell) gives what a day has, pickDay(cell) and pickLabel(label, cell) run at a click, step(n) at the arrows, limits() -> whether there is a month before, and one after.
--   cell = { from, to (unix time, the player's own midnights), year, month, day, offset (-1, 0, or 1: the month before, the one shown, or the next) }
--   fill returns { labels = { { text, r, g, b, picked, ... } }, art, overlay (paths of the game's holiday pictures, or nil), icon (path of an icon over the names, for a day without art, or nil), picked (the day itself is), tip(tooltip) }
-- J.MONTHS and J.WEEKDAYS (Sunday first) are the names, J.DayStart(year, month, day) a day's first second.
-- grid:Draw(year, month) shows a month; grid.cells are the 42 days, each with .cell and .labels (the buttons shown are .labels[1] to .labels[.shown]).

local J = Journal

local ART = "Interface\\Calendar\\"
local PLAIN = ART .. "Holidays\\Calendar_DefaultHoliday"
local HEAD, WEEK = 36, 22 -- the row with the month's name, and the weekdays
local MOST = 4 -- names on a day
local SMALL = 12 -- a name's height on one line; a longer one goes on more lines where the day has the room
local NUMBER = 20 -- the room of the day's number over the names
local ICON = 40 -- the side of a day's icon, at most
-- The game's days are 91 pixels wide and high; ours take the room there is.
local STOCK_DAY = 91

J.MONTHS = {}
for i, name in ipairs({ "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December" }) do J.MONTHS[i] = _G["MONTH_" .. name:upper()] or name end
J.WEEKDAYS = {}
for i, name in ipairs({ "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday" }) do J.WEEKDAYS[i] = _G["WEEKDAY_" .. name:upper()] or name end

-- The player's own midnight; a day or month past the end of its month or year is the one that follows.
function J.DayStart(year, month, day) return time({ year = year, month = month, day = day, hour = 0 }) end

local function arrow(parent, way, click)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(26, 26)
	local path = "Interface\\Buttons\\UI-SpellbookIcon-" .. way .. "Page-"
	b:SetNormalTexture(path .. "Up")
	b:SetPushedTexture(path .. "Down")
	b:SetDisabledTexture(path .. "Disabled")
	b:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
	b:SetScript("OnClick", function ()
		PlaySound("igAbiliityPageTurn")
		click()
	end)
	return b
end

local function picture(host, layer, file, left, right, top, bottom)
	local t = host:CreateTexture(nil, layer)
	t:SetTexture(ART .. file)
	t:SetTexCoord(left, right, top, bottom)
	return t
end

-- A light over the whole of host; the layer HIGHLIGHT shows only under the mouse.
local function glow(host, ...)
	local t = picture(host, ...)
	t:SetBlendMode("ADD")
	t:SetAllPoints(host)
	return t
end

local function createLabel(day, spec)
	local b = CreateFrame("Button", nil, day)
	glow(b, "HIGHLIGHT", "EventHighlight", 0, 1, 0, 0.5)
	b.on = glow(b, "ARTWORK", "EventHighlight", 0, 1, 0, 0.5)
	b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	b.text:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
	b.text:SetJustifyH("LEFT")
	b.text:SetJustifyV("TOP")
	b:SetScript("OnClick", function (self)
		PlaySound("igMainMenuOptionCheckBoxOn")
		spec.pickLabel(self.label, day.cell)
	end)
	b:SetScript("OnEnter", function () day:GetScript("OnEnter")(day) end)
	b:SetScript("OnLeave", function () GameTooltip:Hide() end)
	return b
end

local function createDay(grid, index, w, h, spec)
	local day = CreateFrame("Button", nil, grid)
	day:SetSize(w, h)
	day:SetPoint("TOPLEFT", grid, "TOPLEFT", (index - 1) % 7 * w, -(HEAD + WEEK + math.floor((index - 1) / 7) * h))
	-- The stone behind a day, in one of the game's four kinds; the game picks them at random.
	local side, down = 90 / 256 - 0.001, 90 / 256 * math.min(1, h / STOCK_DAY) - 0.001
	local x, y = index * 5 % 3 % 2 * side, math.floor(index * 7 / 3) % 2 * (90 / 256)
	picture(day, "BACKGROUND", "CalendarBackground", x, x + side, y, y + down):SetAllPoints(day)
	-- The holiday's picture, cut above and below as much as the day is lower than the game's.
	local cut = math.max(0, 1 - h / STOCK_DAY) / 2
	local TOP, BOTTOM = 0.7109375 * cut, 0.7109375 * (1 - cut)
	day.art = day:CreateTexture(nil, "BORDER")
	day.art:SetAllPoints(day)
	day.art:SetTexCoord(0, 0.7109375, TOP, BOTTOM)
	-- Under the shade, the ribbon, and the dark of another month.
	day.icon = day:CreateTexture(nil, "BORDER")
	day.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	day.shade = picture(day, "ARTWORK", "CalendarEventBackground", 0, 0.671875, 0, 0.671875)
	day.shade:SetPoint("BOTTOMLEFT", day, "BOTTOMLEFT", 0, 0)
	day.shade:SetPoint("BOTTOMRIGHT", day, "BOTTOMRIGHT", 0, 0)
	day.overlay = day:CreateTexture(nil, "OVERLAY")
	day.overlay:SetAllPoints(day)
	day.overlay:SetTexCoord(0, 0.7109375, TOP, BOTTOM)
	day.dark = day:CreateTexture(nil, "OVERLAY")
	day.dark:SetTexture(0, 0, 0, 0.6)
	day.dark:SetAllPoints(day)
	day.on = glow(day, "OVERLAY", "Highlights", 0, 0.34375, 0, 0.6875)
	glow(day, "HIGHLIGHT", "Highlights", 0, 0.34375, 0, 0.6875):SetAlpha(0.5)
	day.number = day:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	day.number:SetPoint("TOPLEFT", day, "TOPLEFT", 6, -5)
	day.more = day:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	day.more:SetPoint("TOPRIGHT", day, "TOPRIGHT", -6, -6)
	day.labels = {}
	for i = 1, MOST do day.labels[i] = createLabel(day, spec) end
	day:SetScript("OnClick", function (self)
		PlaySound("igMainMenuOptionCheckBoxOn")
		spec.pickDay(self.cell)
	end)
	day:SetScript("OnEnter", function (self)
		if not self.tip then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		self.tip(GameTooltip)
		GameTooltip:Show()
	end)
	day:SetScript("OnLeave", function () GameTooltip:Hide() end)

	function day:Fill(o)
		self.tip = o.tip
		self.number:SetText(self.cell.day)
		J.SetShown(self.dark, self.cell.offset ~= 0)
		J.SetShown(self.on, o.picked)
		-- A name without a picture of its own has the game's plain one, as there.
		J.SetShown(self.art, o.art ~= nil)
		if o.art and not self.art:SetTexture(o.art) then self.art:SetTexture(PLAIN) end
		J.SetShown(self.overlay, o.overlay ~= nil and self.overlay:SetTexture(o.overlay) and true or false)
		local shown = math.min(#o.labels, MOST)
		local texts, high, spare = self.labels, {}, math.floor((h - NUMBER - 3 - shown * SMALL) / 10)
		local total = 0
		for _, most in ipairs({ 2, 9 }) do -- a second line for each name first, then what is left
			for i = 1, shown do
				local fs, had = texts[i].text, high[i] and high[i].lines or 1
				if not high[i] or fs.cut then
					local height, lines = J.FitLines(fs, o.labels[i].text, w - 10, math.min(most, had + math.max(0, spare)), SMALL, GameFontHighlightSmall)
					spare = spare - (lines - had)
					high[i] = { height = height, lines = lines }
				end
			end
		end
		for i = 1, shown do total = total + high[i].height end
		self.shown = shown
		-- In the middle of the room over the names.
		local room = h - 3 - total
		local size = math.max(8, math.min(ICON, room - 6))
		J.SetShown(self.icon, o.icon ~= nil and o.art == nil)
		self.icon:SetTexture(o.icon)
		self.icon:SetSize(size, size)
		self.icon:SetPoint("TOP", self, "TOP", 0, -(room - size) / 2)
		self.more:SetText(#o.labels > MOST and "+" .. #o.labels - MOST or "")
		J.SetShown(self.shade, shown > 0)
		self.shade:SetHeight(math.min(h, total + 24))
		local under = 3 + total
		for i, b in ipairs(self.labels) do
			local l = i <= shown and o.labels[i]
			b.label = l or nil
			J.SetShown(b, l)
			if l then
				under = under - high[i].height
				b:SetSize(w - 10, high[i].height)
				b:SetPoint("BOTTOMLEFT", self, "BOTTOMLEFT", 5, under)
				b.text:SetWidth(w - 10) -- the day's hover has every name whole
				b.text:SetTextColor(l.r or 1, l.g or 1, l.b or 1)
				J.SetShown(b.on, l.picked)
			end
		end
	end
	return day
end

function J.CreateMonthGrid(parent, width, height, spec)
	local grid = CreateFrame("Frame", nil, parent)
	local w, h = math.floor(width / 7), math.floor((height - HEAD - WEEK) / 6)
	grid:SetSize(w * 7, HEAD + WEEK + h * 6)

	local band = picture(grid, "BORDER", "CalendarBackground", 0, 0.5546875, 0.828125, 0.96875)
	band:SetSize(172, 34)
	band:SetPoint("TOP", grid, "TOP", 0, -1)
	grid.title = grid:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
	grid.title:SetPoint("CENTER", band, "CENTER", 0, 0)
	local before, after = arrow(grid, "Prev", function () spec.step(-1) end), arrow(grid, "Next", function () spec.step(1) end)
	before:SetPoint("RIGHT", band, "LEFT", 0, 0)
	after:SetPoint("LEFT", band, "RIGHT", 0, 0)
	grid.before, grid.after = before, after

	local first = CALENDAR_FIRST_WEEKDAY or 1
	for i = 1, 7 do
		local left = i % 2 * (90 / 256 - 0.001)
		local back = picture(grid, "BACKGROUND", "CalendarBackground", left, left + 90 / 256 - 0.001, 180 / 256, 208 / 256 - 0.001)
		back:SetSize(w, WEEK)
		back:SetPoint("TOPLEFT", grid, "TOPLEFT", (i - 1) * w, -HEAD)
		local name = grid:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		name:SetPoint("CENTER", back, "CENTER", 0, 0)
		name:SetTextColor(1, 1, 0.6)
		name:SetText(J.WEEKDAYS[(i + first - 2) % 7 + 1])
	end
	grid.cells = {}
	for i = 1, 42 do grid.cells[i] = createDay(grid, i, w, h, spec) end

	-- The game's gold ring around today.
	local ring = CreateFrame("Frame", nil, grid)
	ring:SetSize(145 * w / STOCK_DAY, 140 * h / STOCK_DAY)
	ring:SetFrameLevel(grid:GetFrameLevel() + 8)
	picture(ring, "BORDER", "CurrentDay", 0.0078125, 0.57421875, 0.0390625, 0.5859375):SetAllPoints(ring)
	grid.ring = ring

	function grid:Draw(year, month)
		self.title:SetText(J.MONTHS[month] .. " " .. year)
		local back, forth = spec.limits()
		J.SetEnabled(before, back)
		J.SetEnabled(after, forth)
		local lead = (date("*t", J.DayStart(year, month, 1)).wday - first) % 7
		local now = time()
		ring:Hide()
		for i, day in ipairs(self.cells) do
			local from = J.DayStart(year, month, i - lead)
			local at = date("*t", from)
			day.cell = { from = from, to = J.DayStart(year, month, i - lead + 1), year = at.year, month = at.month, day = at.day, offset = i <= lead and -1 or at.month ~= month and 1 or 0 }
			day:Fill(spec.fill(day.cell))
			if now >= from and now < day.cell.to then
				ring:ClearAllPoints()
				ring:SetPoint("CENTER", day, "CENTER", 0, 0)
				ring:Show()
			end
		end
	end
	return grid
end

-- Tofu Worldview fork: Finder & Progress, the second view of Dungeons & Raids (Chris, 2026-12-30; J.view.page = "finder", the switch is J.DUNGEON_VIEWS in InstanceList.lua). At the left the game's own Dungeon Finder (TofuLfd.lua); at the right what the queue is doing, the dungeons entered this hour, Reset Dungeons, Clear Lockouts, and where every dungeon and raid stands for the characters that are looked at: locked, in progress, or fresh. Server side: LFDL and LFDC (src/JournalTofuRedirect.cpp), whose header has every field.

local J = Journal
local setShown = J.SetShown

local GAP, ROW, CARD_HEIGHT = 8, 20, 112
local ASKED_FOR = 5 -- seconds an answer is good for
local RED, YELLOW, WHITE, GREY = { 1, 0.42, 0.35 }, { 1, 0.82, 0 }, { 1, 1, 1 }, { 0.6, 0.6, 0.6 }

local page = CreateFrame("Frame", nil, J.pageArea)
page:SetAllPoints(J.pageArea)
page:Hide()

-- { used, limit, next, clearable, possible, copper, item, items, runs = { { who = { name, class, team }, instance, variant, locked, down, bosses, killed, left, resets, inside } } }, with the view it is of and when it came; nil until the first answer.
local data, failed
local closed = { fresh = true } -- the sections, by key
local draw, load

local built = false
local list, sections, rows, hourText, hourNext, resetButton, clearButton, empty, switch

-----------------------------------------
-- the two buttons

local function priceText()
	local parts = {}
	if (data.copper or 0) > 0 then table.insert(parts, J.Money(data.copper)) end
	if (data.items or 0) > 0 then table.insert(parts, data.items .. " " .. (GetItemInfo(data.item) or "tokens")) end
	return #parts > 0 and table.concat(parts, " and ") or nil
end

-- Asks again a little after something changed: the client's own lockouts too, which other pages read.
local function changed()
	if RequestRaidInfo then RequestRaidInfo() end
	J.Fire("LOCKOUTS_CHANGED")
end

local function clearLockouts()
	local price = priceText()
	J.Confirm("Clear every lockout and every dungeon in progress of this character and of the bots in its group" .. (price and " for " .. price or "") .. "?\n\nThe instance you are standing in stays as it is.", "Clear", function ()
		J.Request("LFDC", nil, function (result, err)
			J.Print(result and J.Unescape(tostring(result.meta[2] or "")) or err == "busy" and "the realm is busy. Try again in a moment." or "the lockouts couldn't be cleared.")
			changed()
		end)
	end)
end

local function resetDungeons()
	J.Confirm("Reset your dungeons? Every dungeon on normal difficulty that you have been in starts over. It is free.", "Reset", function ()
		ResetInstances()
		J.After(1.5, changed)
	end)
end

-----------------------------------------
-- the list

local function stateText(run)
	local count = run.bosses > 0 and " " .. run.down .. "/" .. run.bosses or ""
	if not run.locked then return "In progress" .. count end
	return "Locked" .. count .. (run.left > 0 and ", " .. J.Duration(run.left) or "")
end

local function rowTip(tip, b)
	local inst, run = b.inst, b.run
	b.hovered = true
	tip:SetText(inst.name, 1, 0.82, 0)
	if not run then
		tip:AddLine("Fresh: nothing is saved, so the next visit starts from the beginning.", 1, 1, 1, true)
		return
	end
	tip:AddLine(J.ModeLabel(inst, b.variant), 1, 1, 1)
	tip:AddDoubleLine(run.locked and "Locked to this run" or "In progress", J.ClassColored(run.who.name, run.who.class), run.locked and RED[1] or YELLOW[1], run.locked and RED[2] or YELLOW[2], run.locked and RED[3] or YELLOW[3], 1, 1, 1)
	local writing = true
	J.LoadBosses(inst, function (bosses)
		if not writing then -- the answer came later: the hover is written again, now with them
			if bosses and b.run == run and b.hovered then b:GetScript("OnEnter")(b) end
			return
		end
		for _, boss in ipairs(bosses or {}) do
			if not boss.rare and not boss.unsaved and boss.key < 32 and J.BossOnVariant(boss, b.variant) then
				local down = bit.band(run.killed, 2 ^ boss.key) ~= 0
				tip:AddDoubleLine(boss.name, down and "Defeated" or "Alive", down and 0.25 or 1, 1, down and 0.25 or 1, down and 0.25 or 0.6, down and 1 or 0.6, down and 0.25 or 0.6)
			end
		end
	end)
	writing = false
	if run.left > 0 then tip:AddLine("Resets in " .. J.Duration(run.left) .. ".", 1, 1, 1) end
	if run.inside then tip:AddLine("You are in it now.", 1, 1, 1)
	elseif run.resets then tip:AddLine("Reset Dungeons or Clear Lockouts starts it over.", 1, 1, 1, true)
	else tip:AddLine("Clear Lockouts starts it over before then.", 1, 1, 1, true) end
end

local function makeRow()
	local b = CreateFrame("Button", nil, list.content)
	b:SetHeight(ROW)
	local function text(font, from, to)
		local fs = b:CreateFontString(nil, "OVERLAY", font)
		fs:SetHeight(14)
		fs:SetJustifyH("LEFT")
		fs.from, fs.to = from, to
		return fs
	end
	b.name, b.mode, b.who, b.state = text("GameFontHighlight", 0, 0.38), text("GameFontHighlightSmall", 0.39, 0.51), text("GameFontHighlightSmall", 0.52, 0.72), text("GameFontHighlightSmall", 0.73, 1)
	J.CreateHighlight(b, 0.3)
	J.SetTooltip(b, rowTip)
	b:HookScript("OnLeave", function (self) self.hovered = nil end)
	b:SetScript("OnClick", function (self)
		PlaySound("igMainMenuOptionCheckBoxOn")
		J.OpenInstance(self.inst.id, self.variant and { variant = self.variant.id, tier = self.variant.expansion } or nil)
	end)
	return b
end

local function placeRow(b, y, width)
	b:ClearAllPoints()
	b:SetPoint("TOPLEFT", list.content, "TOPLEFT", 0, -y)
	b:SetWidth(width)
	for _, fs in ipairs({ b.name, b.mode, b.who, b.state }) do
		fs:ClearAllPoints()
		fs:SetPoint("LEFT", b, "LEFT", 8 + fs.from * (width - 16), 0)
		fs:SetWidth((fs.to - fs.from) * (width - 16))
	end
end

draw = function ()
	if not built or not page:IsVisible() then return end
	switch:Set(J.DUNGEON_VIEWS.choices, J.DUNGEON_VIEWS.now())
	sections:Reset()
	rows:Reset()
	setShown(resetButton, data ~= nil)
	setShown(clearButton, data ~= nil and data.possible)
	empty:SetText(not data and (failed and "This realm's Journal can't show lockouts yet." or "Loading...") or "")
	if not data then
		hourText:SetText("")
		hourNext:SetText("")
		return
	end
	hourText:SetText("|cffffffff" .. data.used .. "|r of |cffffffff" .. data.limit .. "|r dungeons and raids entered")
	hourNext:SetText(data.used > 0 and "The next one is free again in " .. J.Duration(math.max(data.next, 60)) .. "." or "Random dungeons of the finder don't count.")
	local price = priceText()
	clearButton:SetText("Clear Lockouts" .. (price and ": " .. (data.items == 0 and data.copper % 10000 == 0 and J.Number(data.copper / 10000) .. "g" or price) or ""))
	J.SetEnabled(clearButton, data.clearable > 0)
	J.SetEnabled(resetButton, CanShowResetInstances and CanShowResetInstances() and true or false)

	J.LoadInstances(function (byId, all)
		if not byId then return end
		local parts = { { key = "locked", name = "Locked", entries = {} }, { key = "progress", name = "In Progress", entries = {} }, { key = "fresh", name = "Fresh", entries = {} } }
		local saved = {}
		for _, run in ipairs(data.runs) do
			local inst = byId[run.instance]
			local variant = inst and J.Variant(inst, run.variant)
			if variant then
				saved[inst.id] = true
				table.insert(parts[run.locked and 1 or 2].entries, { inst = inst, variant = variant, run = run })
			end
		end
		for _, inst in ipairs(all or {}) do if not saved[inst.id] then table.insert(parts[3].entries, { inst = inst }) end end
		local y, width = 0, math.max(200, (list:GetWidth() or 0) - 4)
		local own = J.ViewFor("dungeons") == "C"
		for _, part in ipairs(parts) do
			table.sort(part.entries, function (a, b)
				if a.inst.name ~= b.inst.name then return a.inst.name < b.inst.name end
				if not a.run or not b.run then return a.inst.id < b.inst.id end
				if a.variant.id ~= b.variant.id then return a.variant.id < b.variant.id end
				return a.run.who.name < b.run.who.name
			end)
			local bar = sections:Get()
			bar.key = part.key
			bar:ClearAllPoints()
			bar:SetPoint("TOPLEFT", list.content, "TOPLEFT", 0, -y)
			bar:SetWidth(width)
			bar:Set(part.name, #part.entries, not closed[part.key])
			y = y + J.SECTION_BAR + 2
			for _, e in ipairs(closed[part.key] and {} or part.entries) do
				local b = rows:Get()
				b.inst, b.variant, b.run = e.inst, e.variant, e.run
				placeRow(b, y, width)
				b.name:SetText(e.inst.name)
				-- What the character's stage hasn't opened is gray on its own view alone, as in the Instance Record.
				b.name:SetTextColor(unpack(not e.run and own and J.InstanceLocked(e.inst) and GREY or WHITE))
				b.mode:SetText(e.run and J.ModeLabel(e.inst, e.variant) or e.inst.raid and "Raid" or "Dungeon")
				b.who:SetText(e.run and J.ClassColored(e.run.who.name, e.run.who.class) or "")
				b.state:SetText(e.run and stateText(e.run) or "")
				b.state:SetTextColor(unpack(e.run and e.run.locked and RED or YELLOW))
				y = y + ROW
			end
			y = y + 6
		end
		list:SetContentHeight(y)
	end)
end

-----------------------------------------
-- the server's answer

local function parse(result)
	local m, out, people = result.meta, { runs = {} }, {}
	for i, key in ipairs({ "used", "limit", "next", "clearable", "possible", "copper", "item", "items" }) do out[key] = tonumber(m[i]) or 0 end
	out.possible = out.possible == 1
	for _, r in ipairs(result.rows) do
		if r[1] == "C" then
			people[r[2]] = { class = r[3], team = r[4] == 1 and "H" or "A", name = J.Unescape(tostring(r[5])) }
		elseif r[1] == "S" and people[r[2]] then
			table.insert(out.runs, { who = people[r[2]], instance = r[3], variant = r[4], locked = r[5] == "L", down = r[6], bosses = r[7], killed = r[8], left = r[9], resets = r[10] == 1, inside = r[11] == 1 })
		end
	end
	return out
end

load = function (fresh)
	local view = J.ViewFor("dungeons")
	if not fresh and data and data.view == view and GetTime() - data.at < ASKED_FOR then return end
	J.Fetch("LFDL" .. view, "LFDL", { view }, parse, function (answer, err)
		if view ~= J.ViewFor("dungeons") then return end
		if answer then
			data, failed = answer, nil
			data.view, data.at = view, GetTime()
		elseif not data or data.view ~= view then
			data, failed = nil, err or true
		end
		draw()
	end)
end

-----------------------------------------
-- the frames

local function build()
	built = true
	switch = J.CreateSwitch(page, J.DUNGEON_VIEWS.pick, J.RAIL_WIDE)
	switch:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -J.SWITCH_TOP)
	local title = page:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	title:SetPoint("TOPLEFT", page, "TOPLEFT", 8, -8)
	title:SetText("Dungeon Finder")

	local left = J.CreateInset(page)
	left:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -J.SWITCH_RAIL)
	left:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 0, 0)
	left:SetWidth(J.FINDER_WIDTH + 4)
	local finder = CreateFrame("Frame", nil, left)
	finder:SetSize(J.FINDER_WIDTH, J.FINDER_HEIGHT)
	finder:SetPoint("TOPLEFT", left, "TOPLEFT", 2, -2)

	local right = CreateFrame("Frame", nil, page)
	right:SetPoint("TOPLEFT", page, "TOPLEFT", J.FINDER_WIDTH + 4 + GAP, 0)
	right:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, 0)
	local queue = J.CreateTitledCard(right, "Queue")
	queue:SetPoint("TOPLEFT", right, "TOPLEFT", 0, 0)
	queue:SetHeight(CARD_HEIGHT)
	local hour = J.CreateTitledCard(right, "This Hour and Lockouts")
	hour:SetPoint("TOPRIGHT", right, "TOPRIGHT", 0, 0)
	hour:SetHeight(CARD_HEIGHT)
	local function widths()
		local half = ((right:GetWidth() or 0) - GAP) / 2
		if half < 100 then return end
		queue:SetWidth(half)
		hour:SetWidth(half)
	end
	local function text(host, font, y)
		local fs = host:CreateFontString(nil, "OVERLAY", font)
		fs:SetPoint("TOPLEFT", host, "TOPLEFT", 12, -y)
		fs:SetPoint("RIGHT", host, "RIGHT", -12, 0)
		fs:SetJustifyH("LEFT")
		return fs
	end
	local state, details = text(queue.body, "GameFontHighlight", 8), text(queue.body, "GameFontHighlightSmall", 26)
	hourText, hourNext = text(hour.body, "GameFontNormal", 8), text(hour.body, "GameFontHighlightSmall", 26)
	resetButton = J.CreateButton(hour.body, "Reset Dungeons", 130, 22)
	resetButton:SetPoint("BOTTOMLEFT", hour.body, "BOTTOMLEFT", 10, 10)
	resetButton:SetScript("OnClick", resetDungeons)
	J.SetTooltip(resetButton, "The game's own reset, for free: your dungeons in progress on normal difficulty start over. It works outside of them, and in a group for its leader alone.")
	clearButton = J.CreateButton(hour.body, "Clear Lockouts", 180, 22)
	clearButton:SetPoint("LEFT", resetButton, "RIGHT", 8, 0)
	clearButton:SetScript("OnClick", clearLockouts)
	J.SetTooltip(clearButton, function (tip)
		tip:SetText("Clear Lockouts", 1, 0.82, 0)
		tip:AddLine("Every dungeon and raid of the character you are playing is fresh again, on every difficulty, and so are those of the bots in its group. As often as you like.", 1, 1, 1, true)
		if data and data.clearable == 0 then tip:AddLine("There is nothing to clear.", 0.6, 0.6, 0.6)
		elseif data and priceText() then tip:AddLine("Costs " .. priceText() .. ".", 1, 1, 1) end
		tip:AddLine("The dungeons entered this hour still count.", 0.6, 0.6, 0.6, true)
	end)
	for _, b in ipairs({ resetButton, clearButton }) do if b.SetMotionScriptsWhileDisabled then b:SetMotionScriptsWhileDisabled(true) end end

	local pane = J.CreateInset(right)
	pane:SetPoint("TOPLEFT", right, "TOPLEFT", 0, -CARD_HEIGHT - GAP)
	pane:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", 0, 0)
	list = J.CreateScrollArea(pane)
	list:SetPoint("TOPLEFT", pane, "TOPLEFT", 8, -8)
	list:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", -28, 8)
	list:SetScript("OnMouseWheel", function (self, delta)
		local most = math.max(0, self.content:GetHeight() - self:GetHeight())
		self:SetVerticalScroll(math.max(0, math.min(most, self:GetVerticalScroll() - delta * ROW * 3)))
	end)
	empty = pane:CreateFontString(nil, "OVERLAY", "GameFontDisableLarge")
	empty:SetPoint("CENTER", pane, "CENTER", 0, 0)
	sections = J.CreatePool(function ()
		return J.CreateSectionBar(list.content, function (bar)
			closed[bar.key] = not closed[bar.key] or nil
			draw()
		end)
	end)
	rows = J.CreatePool(makeRow)
	right:SetScript("OnSizeChanged", function () widths() draw() end)
	widths()

	J.CreateDungeonFinder(finder, function (now, more)
		state:SetText(now)
		details:SetText(more)
	end)
end

function page:Refresh()
	if not built then build() end
	draw()
	load()
end

J.On("LOCKOUTS_CHANGED", function () if page:IsVisible() then load(true) elseif data then data.at = -100 end end)
J.On("MASTER_VIEW", function () if page:IsVisible() then draw() load() end end)
J.On("START_OVER", function ()
	wipe(closed)
	closed.fresh = true
end)

J.RegisterPage("finder", page)

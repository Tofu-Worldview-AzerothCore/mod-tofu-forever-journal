-- The Journal's core: the one achievement box. Split from Widgets.lua by purpose; the list of core files is in claude/cj/core.md, What core owns.

local J = Journal

-----------------------------------------
-- Tofu (Shell, K6): the achievement box, one for the whole Journal (Chris, 2026-12-21). A header row (a caret, the label, "done / total", and a bar that fills the rest of the row), and under it, while open, the achievements in two columns, a series as one row (its last step, with the progress toward it; TofuSeries.lua). It counts by the view (J.CountIn, J.DoneIn): a faction view holds the neutral achievements plus that faction's own, the account view all of them, a neutral one (scope "faction") counted once per faction. A neutral achievement is never cloned per faction: the view decides whose characters count.
--
--   J.CreateAchievementBox(parent, opts)   a frame the page places itself (TOPLEFT and a width); opts.onResize(box) runs when its height changes (opened, closed, new data)
--   box:SetData(key, label, entries, view)   key names the box (whether it is open is in JournalCharDB.achBoxOpen[key] until the Journal closes); entries are core entries (CoreEntries.lua, Account-wide display) with an id, in the order to list them; view "E", "A", "H", or "C" (nil: "E")
--   box:GetCounts()                   done, total in the view
--   box:IsOpen(), box:SetOpen(on)     the list shown or not
--   box:GetContentHeight()            the height it needs: J.ACH_BOX_HEADER, plus the rows while open; 0 for a box with nothing in the view (it hides)
--   J.AchievementEntriesFromFactions(listA, listH, era)   core entries from two lists of { id, done, date, by } (one per faction, as PvP's PVPA sends): scope "faction", tagged with the faction when only one list has it, by = the first of each faction; era a number or fn(id)
--
-- A row: green done in the view; gold half done (the account view of a neutral achievement only one faction has); gray not done; gray with a padlock when past the character's stage and not done. Its hover: name, description, who earned it first (per faction on the account view), what is missing, the lock line, and "Click to open it in the Achievements tab." A click calls Journal.OpenAchievement(id).

J.ACH_BOX_HEADER = 20
J.ACH_BOX_ROW = 16

local ACH_GREEN, ACH_GOLD, ACH_GRAY = "40ff40", "ffd200", "8a8a8a"
local FACTION_NAME, FACTION_COLOR = J.FACTION_NAME, J.FACTION_COLOR

local function achInfo(id)
	if not GetAchievementInfo or not id or id == 0 then return nil end
	local ok, aid, name, _, _, _, _, _, description, _, icon = pcall(GetAchievementInfo, id)
	if not ok or not aid then return nil end
	return { name = name, description = description, icon = icon }
end

-- "6,200 | 3,100 / 10,000" on the account view for what each faction reaches with all its characters (red, then blue), else the view's own number.
local function amountOf(row, p, view)
	local e = row.entry
	local sides = view == "E" and not e.faction and p.have and J.Series.SidesOf(e.id)
	if not sides then return J.Count(p.have or p.done, p.need or p.total) end
	return J.FactionText("H", J.Number(sides.H)) .. " | " .. J.FactionText("A", J.Number(sides.A)) .. " / " .. J.Number(p.need)
end

local function earnedLine(tip, prefix, first)
	if not first then return end
	local name = first.name or (J.Account and first.guid and J.Account.Name(first.guid)) or "another character"
	local when = J.FormatDate(first.date)
	tip:AddLine(prefix .. (when and ("First earned " .. when .. " by " .. name) or ("Earned by " .. name)), 0.25, 1, 0.25, true)
end

-- The state of an entry in a view: "done", "half", "locked", or "open"; nil when it is not in the view.
local function achState(e, view)
	local done, total = J.CountIn(e, view)
	if total == 0 then return nil end
	if done >= total then return "done" end
	if done > 0 then return "half" end
	if J.StageLocked(e.era) then return "locked" end
	return "open"
end
J.AchievementState = achState

-- What a series' steps have in common before a colon ("Gladiator: "), left out of its hover's list.
local function commonPrefix(names)
	local prefix = names[1] and names[1]:match("^[^:]+: ")
	for _, name in ipairs(names) do
		if not prefix or name:sub(1, #prefix) ~= prefix then return "" end
	end
	return prefix or ""
end

-- The hover's lines for a series: the steps earned and the number so far, each step up to the next one, then how many are left.
local function seriesLines(tip, row, view)
	local steps, p, needs = row.steps, J.Series.Progress(row, view), J.Series.Needs(row.steps)
	local line = "Step " .. p.done .. " of " .. p.total .. " earned"
	if p.have then
		line = line .. " · " .. amountOf(row, p, view)
		local who = p.who and p.who > 0 and J.Account and J.Account.Name(p.who)
		if who then line = line .. " (" .. who .. ")" end
	end
	tip:AddLine(line, 1, 1, 1, true)
	local names, nextStep = {}, nil
	for i, step in ipairs(steps) do
		local info = achInfo(step.id)
		names[i] = info and info.name or ("Achievement " .. step.id)
	end
	local skip = #commonPrefix(names)
	for i, step in ipairs(steps) do
		local done = J.CountIn(step, p.side) > 0
		if done or not nextStep then
			local name = names[i]:sub(skip + 1)
			local need = needs and J.Number(needs[i])
			if need and not name:find(tostring(needs[i]), 1, true) and not name:find(need, 1, true) then name = need .. " · " .. name end
			if done then tip:AddLine(name, 0.25, 1, 0.25) else
				nextStep = i
				tip:AddLine(name .. " (next)", 1, 0.82, 0)
			end
		end
	end
	local left = #steps - p.done - 1
	if left > 0 then
		local range = needs and nextStep and needs[nextStep + 1] and (J.Number(needs[nextStep + 1]) .. (left > 1 and (" to " .. J.Number(needs[#needs])) or "") .. " · ") or ""
		tip:AddLine(range .. left .. " more step" .. (left == 1 and "" or "s"), 0.6, 0.6, 0.6)
	end
end

local function achTooltip(tip, row, view, info)
	local e = row.entry
	tip:AddLine(info and info.name or ("Achievement " .. e.id))
	if info and info.description and info.description ~= "" then tip:AddLine(info.description, 1, 1, 1, true) end
	if row.steps then seriesLines(tip, row, view) end
	local state = achState(e, view)
	if view == "C" then
		if e.doneHere then tip:AddLine("Earned by this character.", 0.25, 1, 0.25) else tip:AddLine("Not earned by this character yet.", 0.6, 0.6, 0.6) end
	elseif view == "A" or view == "H" then
		local first = e.by and e.by[view]
		if first then earnedLine(tip, "", first) else tip:AddLine("Not earned by any of your " .. FACTION_NAME[view] .. " characters yet.", 0.6, 0.6, 0.6, true) end
	elseif e.scope == "faction" and not e.faction then
		for _, f in ipairs({ "H", "A" }) do
			local first = e.by and e.by[f]
			local tag = "|cff" .. FACTION_COLOR[f] .. FACTION_NAME[f] .. ":|r "
			if first then earnedLine(tip, tag, first) else tip:AddLine(tag .. "not earned yet", 0.6, 0.6, 0.6, true) end
		end
		if state == "half" then
			local missing = e.by and e.by.A and "H" or "A"
			tip:AddLine("Your " .. FACTION_NAME[missing] .. " characters still need it.", 1, 0.82, 0, true)
		end
	else
		local first = e.first or (e.faction and e.by and e.by[e.faction])
		if first then earnedLine(tip, "", first) else tip:AddLine("Not earned by any of your characters yet.", 0.6, 0.6, 0.6, true) end
	end
	J.AddLockLine(tip, e.era)
	local sides = J.Series.SidesOf(e.id)
	if sides and J.Accomplish then tip:AddLine(J.Accomplish.WAR_NOTE, J.Accomplish.SHARED_COLOR[1], J.Accomplish.SHARED_COLOR[2], J.Accomplish.SHARED_COLOR[3], true) end
	tip:AddLine("Click to open it in the Achievements tab.", 0.6, 0.6, 0.6)
end

function J.CreateAchievementBox(parent, opts)
	opts = opts or {}
	local box = CreateFrame("Frame", nil, parent)
	box:SetHeight(1)
	local key, label, entries, view = nil, "", {}, "E"
	local shown = {}  -- { entry, steps, state }: the entries in the view, of a series its last step (J.Series.Rows)
	local doneCount, totalCount = 0, 0
	local lastHeight

	-- the header: the whole row toggles the list
	local header = CreateFrame("Button", nil, box)
	header:SetPoint("TOPLEFT", box, "TOPLEFT", 0, 0)
	header:SetPoint("TOPRIGHT", box, "TOPRIGHT", 0, 0)
	header:SetHeight(J.ACH_BOX_HEADER)
	J.CreateHighlight(header)
	local caret = header:CreateTexture(nil, "OVERLAY")
	caret:SetSize(J.CARET_SIZE, J.CARET_SIZE)
	caret:SetPoint("LEFT", header, "LEFT", 0, 0)
	local text = header:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	text:SetPoint("LEFT", caret, "RIGHT", 4, 0)
	text:SetJustifyH("LEFT")
	local bar = J.CreateBar(header, 12, true)
	-- from the count to the right edge, so an empty bar still shows (Chris, 2026-12-21)
	bar:SetPoint("LEFT", text, "RIGHT", 8, 0)
	bar:SetPoint("RIGHT", header, "RIGHT", -2, 0)
	box.header, box.caret, box.text, box.bar = header, caret, text, bar

	local rows = J.CreatePool(function ()
		local b = CreateFrame("Button", nil, box)
		b:SetHeight(J.ACH_BOX_ROW)
		b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		b.text:SetPoint("LEFT", b, "LEFT", 0, 0)
		b.text:SetPoint("RIGHT", b, "RIGHT", 0, 0)
		b.text:SetJustifyH("LEFT")
		b.lock = J.CreateLock(b, 12)
		b.lock:SetPoint("RIGHT", b, "LEFT", -1, 0)
		J.CreateHighlight(b)
		b:SetScript("OnClick", function (self) if self.entry and Journal.OpenAchievement then Journal.OpenAchievement(self.entry.id) end end)
		b:SetScript("OnEnter", function (self)
			if not self.entry then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			achTooltip(GameTooltip, self.row, view, achInfo(self.entry.id))
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", function () GameTooltip:Hide() end)
		return b
	end)

	function box:IsOpen()
		local saved = key and JournalCharDB and JournalCharDB.achBoxOpen
		return saved and saved[key] and true or false
	end

	function box:GetCounts()
		return doneCount, totalCount
	end

	function box:GetContentHeight()
		if totalCount == 0 then return 0 end
		if not self:IsOpen() then return J.ACH_BOX_HEADER end
		return J.ACH_BOX_HEADER + math.ceil(#shown / 2) * J.ACH_BOX_ROW + 4
	end

	-- Places the rows for the box's width; tells the page when the height changed.
	function box:Layout()
		rows:Reset()
		local open = self:IsOpen()
		J.SetCaret(caret, open)
		if open then
			local width = math.max(200, self:GetWidth() or 0)
			local colW = math.floor((width - 14) / 2)
			local half = math.ceil(#shown / 2)
			for i, s in ipairs(shown) do
				local col = i <= half and 0 or 1
				local row = col == 0 and i - 1 or i - half - 1
				local b = rows:Get()
				b.entry, b.row = s.entry, s
				b:ClearAllPoints()
				b:SetPoint("TOPLEFT", self, "TOPLEFT", 14 + col * colW, -J.ACH_BOX_HEADER - row * J.ACH_BOX_ROW)
				b:SetWidth(colW - 8)
				local info = achInfo(s.entry.id)
				local name = info and info.name or ("Achievement " .. s.entry.id)
				local color = (s.state == "done" and ACH_GREEN) or (s.state == "half" and ACH_GOLD) or ACH_GRAY
				local progress = ""
				if s.steps and s.state ~= "done" then
					local p = J.Series.Progress(s, view)
					progress = "  |cffd8c8a0" .. amountOf(s, p, view) .. "|r"
				end
				b.text:SetText("|cff" .. color .. name .. "|r" .. progress)
				if s.state == "locked" then b.lock:Show() else b.lock:Hide() end
			end
		end
		local h = self:GetContentHeight()
		if h > 0 then self:Show() else self:Hide() end
		self:SetHeight(math.max(1, h))
		if h ~= lastHeight then
			lastHeight = h
			if opts.onResize then opts.onResize(self) end
		end
	end

	function box:SetOpen(on)
		if not key or not JournalCharDB then return end
		JournalCharDB.achBoxOpen = JournalCharDB.achBoxOpen or {}
		JournalCharDB.achBoxOpen[key] = on and true or nil
		if on then
			J.Series.WantAmounts()
		end
		self:Layout()
	end

	function box:SetData(newKey, newLabel, newEntries, newView)
		key, label, entries, view = newKey, newLabel or "", newEntries or {}, newView or "E"
		shown, doneCount, totalCount = {}, 0, 0
		for _, row in ipairs(J.Series.Rows(entries, view)) do
			local done, total = J.CountIn(row.entry, view)
			doneCount, totalCount = doneCount + done, totalCount + total
			row.state = achState(row.entry, view)
			table.insert(shown, row)
		end
		if #shown > 0 and self:IsOpen() then J.Series.WantAmounts() end
		local full = totalCount > 0 and doneCount >= totalCount
		text:SetText((full and "|cff" .. ACH_GREEN or "|cffd8c8a0") .. label .. " " .. J.Count(doneCount, totalCount) .. "|r")
		bar:SetCount(doneCount, totalCount)
		self:Layout()
	end

	-- The series or the numbers toward their last steps came in.
	local function refresh()
		if key and box:IsVisible() then box:SetData(key, label, entries, view) end
	end
	J.On("SERIES", refresh)
	J.On("AMOUNTS", refresh)

	header:SetScript("OnClick", function () box:SetOpen(not box:IsOpen()) end)
	header:SetScript("OnEnter", function (self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:AddLine(label)
		GameTooltip:AddLine(string.format("%d of %d earned%s.", doneCount, totalCount, view == "E" and " (a neutral achievement counts once for each faction)" or ""), 1, 1, 1, true)
		GameTooltip:AddLine("A series of achievements counts once, when its last one is earned.", 1, 1, 1, true)
		GameTooltip:AddLine(box:IsOpen() and "Click to hide them." or "Click to show them.", 0.6, 0.6, 0.6)
		GameTooltip:Show()
	end)
	header:SetScript("OnLeave", function () GameTooltip:Hide() end)
	box:SetScript("OnSizeChanged", function (self) if self:IsOpen() then self:Layout() end end)
	return box
end

function J.AchievementEntriesFromFactions(listA, listH, era)
	local out, byId = {}, {}
	local function add(list, f)
		for _, a in ipairs(list or {}) do
			local e = byId[a.id]
			if not e then
				local stage = type(era) == "function" and era(a.id) or era or 0
				e = { id = a.id, scope = "faction", era = stage, by = {}, sides = {} }
				byId[a.id] = e
				table.insert(out, e)
			end
			e.sides[f] = true
			if a.done then e.by[f] = { guid = 0, date = tonumber(a.date) or 0, name = a.by } end
		end
	end
	add(listA, "A")
	add(listH, "H")
	for _, e in ipairs(out) do
		if e.sides.A and not e.sides.H then e.faction = "A" elseif e.sides.H and not e.sides.A then e.faction = "H" end
		e.sides = nil
		local a, h = e.by.A, e.by.H
		if a and h then
			if a.date > 0 and (h.date == 0 or a.date <= h.date) then e.first = a else e.first = h end
		else
			e.first = a or h
		end
	end
	return out
end

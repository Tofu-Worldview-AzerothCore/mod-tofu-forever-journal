-- The Quests tab: every quest of the realm under the quest log's headings (zones by continent,
-- dungeons, raids, battlegrounds, classes, professions, world events and the rest), with your
-- progress on each. Pick a heading on the left for its quests on the right, chains in the order
-- they're done; the search box finds quests by name. The list and the pane beside it are TofuQuestLog.lua's. Other addons open it
-- on a quest with Journal.OpenQuest (at the end).
-- Tofu: core's master view (the Viewing button) picks whose quests are listed and whose progress
-- counts: Character only what this character can do, a faction what it can do, Account everything.
-- The Organize button picks how the left side is sorted: by zone (continents and zones, then
-- Miscellaneous) or by source (the world, dungeons, raids, PvP, classes, ...). The left side is core's
-- sidebar, and the Filter button is the title bar's (J.RegisterFilter below).
-- Tofu: the switch under the search picks the record: Quest Record, what was ever done (the default), which is this file's page, or Weekly Progress, a page of core's template (TofuQuestResets.lua). This file holds what they share: the orders, the look of a heading, the Filter, the sub-tab's label, the switch, and Back.
-- Tofu: Journal.OpenDailyQuests opens Weekly Progress. A server that can't tell has no switch.

local J = Journal
local setShown = J.SetShown
local Q = J.QUEST

local LIST_WIDTH = J.RAIL_WIDE
local BANNER = 62        -- Tofu: the band over the list and the pane
local QUESTS_WIDTH = 356 -- Tofu: the list; the pane has the rest
local UNOBTAINABLE = 400000 -- Tofu: the heading of what nobody can do (JournalQuests.cpp)

-- Tofu: the groups of the left side for each order the server sorts by (Z by zone, S by source), and
-- the groups inside a group. A group's icon is its name's (J.NameIcon) or its own.
local ICONS = "Interface\\Icons\\"
local CONTINENTS = {
	{ key = "E", name = "Eastern Kingdoms" },
	{ key = "K", name = "Kalimdor" },
	{ key = "O", name = "Outland" },
	{ key = "N", name = "Northrend" },
	{ key = "G", name = "GM Island" },
}
local ORDERS = {
	Z = { key = "Z", name = "By zone", tip = "Continents and their zones. A dungeon's or class's quest is in the zone of its entrance or its giver.",
		groups = { CONTINENTS[1], CONTINENTS[2], CONTINENTS[3], CONTINENTS[4], CONTINENTS[5], { key = "X", name = "Miscellaneous", icon = ICONS .. "INV_Misc_Bag_08" } } },
	S = { key = "S", name = "By source", tip = "Where a quest comes from: the world, a dungeon, a raid, PvP, a class, a profession, or an event.",
		groups = {
			{ key = "World", name = "World", icon = ICONS .. "INV_Misc_Map02", groups = CONTINENTS },
			{ key = "D", name = "Dungeons", icon = ICONS .. "Achievement_Boss_EdwinVancleef" },
			{ key = "R", name = "Raids", icon = ICONS .. "Achievement_Boss_LichKing" },
			{ key = "B", name = "PvP", icon = ICONS .. "Achievement_BG_winWSG" },
			{ key = "C", name = "Classes", icon = ICONS .. "Ability_DualWield" },
			{ key = "P", name = "Professions", icon = ICONS .. "Trade_BlackSmithing" },
			{ key = "W", name = "World Events", icon = ICONS .. "INV_Holiday_Christmas_Present_01" },
			{ key = "X", name = "Miscellaneous", icon = ICONS .. "INV_Misc_Bag_08" },
		} },
}
local TERRITORY = { A = "Alliance", H = "Horde" }
local SANCTUARY = { [3703] = true, [4395] = true } -- Shattrath City, Dalaran
local function territoryOf(h) return TERRITORY[h.territory] or (SANCTUARY[h.id] and "Sanctuary") or "Contested" end

J.RegisterViews("quests", { E = true, A = true, H = true, C = true })
local function viewNow() return J.ViewFor("quests") end

-- Tofu: the sub-tab's label, every heading's count together.
local function countAll(headings)
	local done, countable = 0, 0
	for _, h in ipairs(headings.list) do
		done, countable = done + h.done, countable + h.countable
	end
	return done, countable
end
local function report(headings, order)
	local done, countable = countAll(headings)
	J.ReportProgress("quests", viewNow(), done, countable, "Quests done, in the view shown. On the Account view a quest both factions can do counts once for each. Repeatable quests count once they've been turned in.", function (faction, got)
		J.LoadQuestHeadings(function (out) if out then got(countAll(out)) else got(nil) end end, false, faction, order)
	end)
	return done, countable
end

J.ProvideProgress("quests", function ()
	local view, order = viewNow(), JournalCharDB.questTab and ORDERS[JournalCharDB.questTab.order] and JournalCharDB.questTab.order or "Z"
	J.LoadQuestHeadings(function (out) if out and view == viewNow() then report(out, order) end end, false, view, order)
end)

local function levelText(h)
	if not h.low or h.low == 0 then return "" end
	if h.low == h.high then return tostring(h.low) end
	return h.low .. "-" .. h.high
end

local function locked(h)
	return J.StageLocked(h.era)
end

-- Tofu: whether a heading is a zone of the open world, which has a territory.
local function isZone(h)
	return h.group == "E" or h.group == "K" or h.group == "O" or h.group == "N"
end

-- The Filter button's categories (claude/cj/world.md, Decisions). A quest is in one of Progress, in at most one of Progression, and in Type once for how often it is done and once for how many players it takes; it hides when one it is in is unticked.
local band = bit.band
local function progressOf(q)
	if q.reset and (#q.reset.did > 0 or q.reset.cover) and q.state ~= Q.ACTIVE and q.state ~= Q.COMPLETE then return "done" end
	if (q.unobtainable or 0) > 0 and q.state == Q.LOCKED then return "unobtainable" end
	if q.state == Q.ACTIVE or q.state == Q.COMPLETE then return "log" end
	if q.state == Q.MISSED or band(q.bits or 0, 2) ~= 0 then return "missed" end
	if band(q.flags or 0, 128) ~= 0 then return "again" end
	if q.state == Q.DONE then return q.half and "half" or "done" end
	if q.state == Q.AVAILABLE then return "now" end
	return "later"
end
local function stageOf(q)
	if q.state == Q.ERA then return "locked" end
	if q.state == Q.DONE then return nil end
	if (q.endStage or 0) > 0 and not J.StageLocked(q.endStage) then return "passed" end
	local bits, last = q.bits or 0, q.endLevel or 0
	if (q.endStage or 0) > 0 or band(bits, 128) ~= 0 and band(bits, 256) == 0 or last > 0 and (UnitLevel("player") or 0) <= last then return "leaves" end
	return nil
end
local function kindOf(q)
	if q.reset then return nil end -- that record is only daily and weekly quests
	local flags = q.flags or 0
	if band(flags, 3) ~= 0 then return "daily" end
	if band(flags, 4) ~= 0 then return "repeatable" end
	return "once"
end
local GROUP_TYPES = { [1] = true, [62] = true, [81] = true, [85] = true, [88] = true, [89] = true, [1001] = true, [1002] = true, [1003] = true }
local function byStage() return J.Has(J.HELLO_PROGRESSION) end
-- A section whose options are what of(quest) can say: { key, text, when, tip }.
local function choices(section, of, list)
	local out = {}
	for i, c in ipairs(list) do out[i] = { c[1], c[2], function (q) return of(q) == c[1] end, c[3], c[4] } end
	return J.Filters.Choices(section, out)
end
J.UseFilter("quests", {
	choices("Progress", progressOf, {
		{ "now", "Can do now" },
		{ "log", "In my quest log" },
		{ "later", "Not ready yet" },
		{ "done", "Done", nil, "Unticked, zones and other headings you've finished leave the sidebar too." },
		{ "half", "Done on one faction only", function () return viewNow() == "E" end, "On the Account view a quest both factions can do counts once for each." },
		{ "again", "Done before, repeatable" },
		{ "missed", "Missed" },
	}),
	choices("Availability", stageOf, {
		{ "locked", "Locked by a later stage", byStage },
		{ "leaves", "Limited time", nil, "Quests that go away for good: at a later progression stage, above a level, at a standing with a faction, or once another quest is taken or turned in. The quest's Details say what ends it." },
		{ "passed", "Gone since an earlier stage", byStage },
	}),
	J.Filters.Unobtainable(function () return false end, function (q) return progressOf(q) == "unobtainable" end),
	choices("Type", kindOf, { { "once", "One-time" }, { "daily", "Daily and weekly" }, { "repeatable", "Other repeatable" } }),
	J.Filters.Choices("Type", { { "group", "Group, dungeon, and raid", function (q) return GROUP_TYPES[q.type or 0] or band(q.flags or 0, 56) ~= 0 end }, { "stages", "Only in some stages", function (q) return (q.endStage or 0) > 0 end, byStage, "Quests that go away at a later progression stage, some of them for another version. Each version counts on its own." } }),
})

local function headingColor(h)
	if locked(h) then return 0.6, 0.6, 0.6 end
	local c = h.territory and J.QUEST_TEAM_COLOR[h.territory]
	if c then return c[1], c[2], c[3] end
	return nil
end

-- A heading's name, icon, color, and levels, for the sidebar of either record; and what its hover says of the place.
local function headingLook(h)
	local r, g, b = headingColor(h)
	local icon, coords = J.NameIcon(h.name)
	return { name = h.name, icon = icon, coords = coords, note = levelText(h), color = r and { r = r, g = g, b = b } or nil }
end
local function headingTip(tip, h)
	if isZone(h) then
		local c = h.territory and J.QUEST_TEAM_COLOR[h.territory] or { 1, 1, 1 }
		tip:AddLine(territoryOf(h) .. (SANCTUARY[h.id] and "" or " territory"), c[1], c[2], c[3])
	end
	if levelText(h) ~= "" then tip:AddLine("Level " .. levelText(h), 1, 1, 1) end
end

-- "The Barrens (10-25, Horde)"
local function headingTitle(h)
	local bits = {}
	if levelText(h) ~= "" then table.insert(bits, levelText(h)) end
	if isZone(h) then table.insert(bits, territoryOf(h)) end
	return h.name .. (#bits > 0 and (" (" .. table.concat(bits, ", ") .. ")") or "")
end

local orderBefore -- the order a link changed, until the player picks one: Back may put it back
-- Journal.OpenQuest's quest, until the tab has picked its heading: { id, heading, name, done }.
local pendingOpen
local pendingBack -- Tofu: what the Back button reopens: { heading, clear = whether a search gives way }

-- Tofu: which record the page shows, "ever" or "reset", and whether the server said it can't tell the second.
local refused = false
local function recordNow()
	return not refused and JournalCharDB.questTab and JournalCharDB.questTab.record == "reset" and "reset" or "ever"
end
local function setRecord(record)
	JournalCharDB.questTab = JournalCharDB.questTab or {}
	JournalCharDB.questTab.record = record
end
J.On("READY", function () refused = false end)

local function buildRecord(panel, switchSpec)
	local db = JournalCharDB.questTab or {}
	JournalCharDB.questTab = db
	if not ORDERS[db.order] then db.order = "Z" end
	-- The choices of the page's old Filter button.
	if db.hideDone then J.SetFilterShown("quests", "done", false) end
	if db.hideMissed then J.SetFilterShown("quests", "missed", false) end
	db.hideDone, db.hideMissed, db.onlyAvailable, db.hideFinished, db.collapsed = nil, nil, nil, nil, nil

	-- keep: the quest Journal.OpenQuest opened, shown whatever the filters; focus: that quest, to
	-- scroll to once its heading's quests are in.
	local state = { headings = nil, selected = nil, keep = nil, focus = nil }

	local shell = J.CreatePageBody(panel, { loading = "Loading quests..." })
	local body = shell.body

	-- left: search, Organize, headings

	local left = J.CreateSide(body, LIST_WIDTH)

	local search = J.CreateSearch(left, LIST_WIDTH - 110, { delay = 0.4 })
	search:SetPoint("TOPLEFT", left, "TOPLEFT", 8, -4)

	local renderList, renderRight, load

	-- Tofu: how the left side is sorted.
	local organize = J.CreateOrganize(left, 96, {
		orders = function () return { ORDERS.Z, ORDERS.S } end,
		current = function () return db.order end,
		pick = function (key)
			db.order = key
			orderBefore = nil
			load()
		end,
	})
	organize:SetPoint("TOPRIGHT", left, "TOPRIGHT", 0, -3)

	local switch = J.CreateSwitch(left, switchSpec.pick, LIST_WIDTH)
	switch:SetPoint("TOPLEFT", left, "TOPLEFT", 0, -J.SWITCH_TOP)

	local selectHeading
	local rail = J.CreateRail(left, function (id)
		local h = state.headings and state.headings.byId[id]
		if h then selectHeading(h) end
	end, { top = J.SWITCH_RAIL, width = LIST_WIDTH, folders = true })
	-- Tofu: without the switch the sidebar takes its place.
	local function paintSwitch()
		local now = switchSpec.now()
		setShown(switch, now ~= nil)
		if now then switch:Set(switchSpec.choices, now) end
		rail:SetPoint("TOPLEFT", left, "TOPLEFT", 0, now and -J.SWITCH_RAIL or -30)
	end

	-- right: the heading's quests

	-- Tofu: a band with the zone's painted map, its name, and how much of it is done; under it the list and the pane.
	local right = CreateFrame("Frame", nil, body)
	right:SetPoint("TOPLEFT", left, "TOPRIGHT", 8, 0)
	right:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, 0)
	local band = J.CreateInset(right)
	band:SetPoint("TOPLEFT", right, "TOPLEFT", 0, 0)
	band:SetPoint("TOPRIGHT", right, "TOPRIGHT", 0, 0)
	band:SetHeight(BANNER)
	local listHost = J.CreateInset(right)
	listHost:SetPoint("TOPLEFT", band, "BOTTOMLEFT", 0, -4)
	listHost:SetPoint("BOTTOMLEFT", right, "BOTTOMLEFT", 0, 0)
	listHost:SetWidth(QUESTS_WIDTH)
	local paneHost = J.CreateInset(right)
	paneHost:SetPoint("TOPLEFT", listHost, "TOPRIGHT", 4, 0)
	paneHost:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", 0, 0)

	local art -- the painted map behind the band, made at its first use
	local front = CreateFrame("Frame", nil, band)
	front:SetAllPoints(band)
	local shade = front:CreateTexture(nil, "BACKGROUND")
	shade:SetPoint("TOPLEFT", band, "TOPLEFT", 4, -4)
	shade:SetPoint("BOTTOMRIGHT", band, "BOTTOMRIGHT", -4, 4)
	shade:SetTexture(0, 0, 0, 0.55)
	local function showArt(zone)
		local look = zone and J.WORLD_ZONES and J.WORLD_ZONES[zone]
		if look and J.CreateMapCanvas then
			if not art then
				art = J.CreateMapCanvas(band)
				art:SetPoint("TOPLEFT", band, "TOPLEFT", 4, -4)
				art:EnableMouse(false)
			end
			local width, height = math.floor(right:GetWidth() or 0) - 8, BANNER - 8
			if width > 100 and (art.zone ~= zone or art.width ~= width or art.height ~= height) then
				art.zone, art.width, art.height = zone, width, height
				art:Begin({ folder = look.map, tile = look.tile, x = 0, y = 290, w = 1002, overlays = look.overlays, muted = true })
			end
			art:Show()
			front:SetFrameLevel(art.top:GetFrameLevel() + 3)
		elseif art then
			art:Hide()
		end
	end

	local bar = J.CreateBar(front, 6)
	bar:SetPoint("BOTTOMLEFT", band, "BOTTOMLEFT", 12, 9)
	bar:SetPoint("BOTTOMRIGHT", band, "BOTTOMRIGHT", -12, 9)
	local function showBar(done, total)
		setShown(bar, total > 0)
		bar:SetCount(done, total)
	end

	local title = front:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	title:SetPoint("TOPLEFT", right, "TOPLEFT", 12, -9)
	title:SetPoint("RIGHT", right, "RIGHT", -124, 0)
	title:SetJustifyH("LEFT")
	local subtitle = front:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
	subtitle:SetPoint("RIGHT", right, "RIGHT", -12, 0)
	subtitle:SetJustifyH("LEFT")

	local fold = J.CreateFoldButton(front, function () return JournalCharDB.questGroupsOpen end, function (open)
		J.SetAllQuestGroups(open)
		renderRight()
	end)
	fold:SetPoint("TOPRIGHT", right, "TOPRIGHT", -10, -9)
	J.SetTooltip(fold, "Opens or closes every section and quest chain on this page.")

	local list = J.CreateQuestLog(listHost, paneHost) -- Tofu
	local pickQuest = list.Pick -- a click on a quest, here or in the pane: a step of Back
	function list:Pick(id) J.Step(pickQuest, self, id) end

	local empty = listHost:CreateFontString(nil, "OVERLAY", "GameFontDisable")
	empty:SetPoint("TOP", listHost, "TOP", 0, -80)
	empty:SetWidth(300)

	-----------------------------------------
	-- the headings

	selectHeading = function (h)
		if state.selected ~= h then list:Reset() end
		state.keep, state.focus = nil, nil
		state.selected = h
		db.heading = h and h.id or nil
		search:Clear()
		renderList()
		renderRight()
	end

	local function finished(h)
		return h.countable > 0 and h.done >= h.countable
	end

	local function headingRow(h)
		local row = J.Derive(headingLook(h), { id = h.id, done = h.done, total = h.countable, locked = locked(h) })
		row.tip = function (tip)
			headingTip(tip, h)
			-- Tofu: repeatables count once turned in, and missed quests count as not done.
			tip:AddLine("Repeatable quests count once they've been turned in. A quest missed for good still counts as not done.", 0.6, 0.6, 0.6, true)
			if locked(h) then tip:AddLine(J.StageLine(h.era), 1, 0.33, 0.33) end
		end
		if h.id ~= UNOBTAINABLE then return row end
		return { id = h.id, name = h.name, icon = ICONS .. "INV_Misc_QuestionMark", tip = function (tip)
			tip:AddLine(h.total .. " quests nobody can do: turned off in this version, broken, or never given out.", 1, 1, 1, true)
			tip:AddLine("They count in no total. One that gets fixed goes back to its zone.", 0.6, 0.6, 0.6, true)
		end }
	end

	-- Tofu: a tree of any depth: groups hold headings, or groups (By source: World holds the continents). A group with nothing in it is left out.
	local function buildTree()
		local byGroup, hideFinished = {}, not J.FilterShown("quests", "done")
		for _, h in ipairs(state.headings.list) do
			if h.id ~= UNOBTAINABLE or J.FilterShown("quests", "unobtainable") then
				byGroup[h.group] = byGroup[h.group] or {}
				table.insert(byGroup[h.group], h)
			end
		end
		local function add(g)
			local icon, coords = g.icon, nil
			if not icon then icon, coords = J.NameIcon(g.name) end
			local row = { id = state.order .. g.key, name = g.name, icon = icon, coords = coords, done = 0, total = 0, children = {} }
			local any = false
			for _, sub in ipairs(g.groups or {}) do
				local child = add(sub)
				if child then
					any = true
					row.done, row.total = row.done + child.done, row.total + child.total
					table.insert(row.children, child)
				end
			end
			for _, h in ipairs(not g.groups and byGroup[g.key] or {}) do
				any = true
				row.done, row.total = row.done + h.done, row.total + h.countable
				if not (hideFinished and finished(h)) or h == state.selected then table.insert(row.children, headingRow(h)) end
			end
			return any and row or nil
		end
		local tree = {}
		for _, g in ipairs(ORDERS[state.order].groups) do
			local row = add(g)
			if row then table.insert(tree, row) end
		end
		return tree
	end

	renderList = function (reveal)
		if not state.headings then return end
		report(state.headings, state.order)
		local searching = #(search:GetText() or "") >= 3
		rail:Set(buildTree(), not searching and state.selected and state.selected.id or nil, reveal)
	end

	-----------------------------------------
	-- the quests

	local function filtered(quests)
		local passes, out = J.FilterTest("quests"), {}
		for _, q in ipairs(quests) do
			if q.id == state.keep or passes(q, state.view) then table.insert(out, q) end
		end
		return out
	end

	local serial = 0
	local function show(quests, none)
		if not quests then
			list:Render({})
			empty:SetText("The quests couldn't be loaded. Try again in a moment.")
			empty:Show()
			return
		end
		local shown = filtered(quests)
		list.reveal = state.focus and state.focus.id or list.reveal -- Tofu: opens what the focused quest stands in, once
		list.view = state.view -- Tofu
		list.heading = #(search:GetText() or "") >= 3 and "search" or state.selected and state.selected.id or 0 -- Tofu: whose sections they are
		list:Render(shown, quests)
		if #shown == 0 then
			empty:SetText(#quests == 0 and none or "No quests here match the filter.")
			empty:Show()
		else
			empty:Hide()
		end
		local f = state.focus
		if f then
			state.focus = nil
			if list:ScrollTo(f.id) then
				f.done(true)
			elseif not f.searched and #f.name >= 3 then
				-- Past the most a heading sends: find it by name instead.
				f.searched = true
				state.focus = f
				search:Fill(f.name)
				renderList()
				renderRight()
			else
				f.done(false)
			end
		end
	end

	renderRight = function ()
		serial = serial + 1
		local mine = serial
		fold:Update()
		local text = (search:GetText() or ""):match("^%s*(.-)%s*$")
		if #text >= 3 then
			showArt(nil)
			showBar(0, 0)
			title:SetText("Search: " .. text)
			title:SetTextColor(1, 0.82, 0)
			subtitle:SetText("Quests whose name has \"" .. text .. "\" in it (at most 50)")
			J.SearchQuests(text, function (quests)
				if mine ~= serial then return end
				for _, q in ipairs(quests or {}) do
					local h = state.headings and state.headings.byId[q.heading]
					q.note = h and h.name or nil
				end
				show(quests, "No quest has that in its name.")
			end, state.view, state.order)
			return
		end
		local h = state.selected
		if not h then
			showArt(nil)
			showBar(0, 0)
			title:SetText("")
			subtitle:SetText("")
			list:Render({})
			empty:SetText("Pick a zone or a heading on the left.")
			empty:Show()
			return
		end
		showArt(isZone(h) and h.id or nil)
		showBar(h.done, h.countable)
		title:SetText(headingTitle(h))
		local cr, cg, cb = headingColor(h)
		title:SetTextColor(cr or 1, cg or 0.82, cb or 0)
		local bits = {}
		-- on Account the second number can be the higher one: a quest both factions can do counts once for each
		table.insert(bits, h.total .. (h.id == UNOBTAINABLE and "" or " available") .. (h.total == 1 and " quest" or " quests"))
		if h.countable > 0 then table.insert(bits, h.done .. "/" .. h.countable .. " total done") end
		if h.id == UNOBTAINABLE then table.insert(bits, "nobody can do these, and they count in no total") end
		if locked(h) then table.insert(bits, J.StageTag(h.era)) end
		subtitle:SetText(table.concat(bits, " - "))
		empty:SetText("Loading...")
		empty:Show()
		J.LoadHeadingQuests(h.id, function (quests)
			if mine ~= serial or state.selected ~= h then return end
			if quests and quests.total and quests.total > #quests then
				subtitle:SetText(subtitle:GetText() .. " - |cffff8020showing the first " .. #quests .. "; search for the rest|r")
			end
			show(quests, "No quests here for you.")
		end, nil, state.view, state.order)
	end

	-----------------------------------------
	-- loading

	load = function (force)
		local view, order = viewNow(), db.order
		paintSwitch()
		local problem, sub = J.ServerStatus()
		if not problem and not J.Has(J.HELLO_QUESTS) then
			problem, sub = "This realm doesn't list its quests yet",
				"The realm's journal module has its Quests tab turned off (Journal.Quests.Enable), or is older than this addon."
		end
		if problem then shell.Say(problem, sub) return end
		if not state.headings then shell.Wait() end
		local function got(out)
			-- Tofu: another view or order was picked meanwhile; its own answer is on the way.
			if view ~= viewNow() or order ~= db.order then return end
			if not out then
				if not state.headings then shell.Say("The quests couldn't be loaded", "Try again in a moment with /journal refresh.") end
				return
			end
			shell.Show()
			local first, reordered = not state.headings, state.order ~= order
			if not first and state.view ~= view then list:Reset() end
			state.headings, state.view, state.order = out, view, order
			-- Where you are, when that changed since you last looked; else what you had open.
			local pick
			if out.here ~= 0 and out.here ~= db.lastHere and out.byId[out.here] then
				pick = out.byId[out.here]
				db.lastHere = out.here
			end
			-- Tofu: a zone asked for (Exploration's Quests row).
			if J.questHeading then
				pick = out.byId[J.questHeading] or pick
				search:Clear()
			end
			J.questHeading = nil
			pick = pick or (state.selected and out.byId[state.selected.id]) or out.byId[db.heading or -1]
				or out.byId[out.here] or out.list[1]
			-- Tofu: the Back button's heading, and the quest that was open there.
			local back = pendingBack
			pendingBack = nil
			if back and out.byId[back.heading or 0] then
				pick = out.byId[back.heading]
				if back.clear and search:Text() ~= "" then
					search:Clear()
				end
			end
			-- Journal.OpenQuest: the quest's heading, the quest opened and marked.
			local open = pendingOpen
			pendingOpen = nil
			if open and not out.byId[open.heading] then
				open.done(false)
				open = nil
			end
			if open then pick = out.byId[open.heading] end
			if pick and state.selected and pick.id ~= state.selected.id then list:Reset() end
			state.selected = pick
			db.heading = pick and pick.id or nil
			if open then
				list:Reset()
				list.open, list.highlight = open.id, open.id
				state.keep, state.focus = open.id, open
				search:Clear()
			end
			renderList(first or reordered or open ~= nil)
			renderRight()
		end
		J.LoadQuestHeadings(got, force, view, order)
	end

	search.onText = function ()
		list:Reset()
		renderList()
		renderRight()
	end

	-- Tofu: for the Back button. A quest is opened again as Journal.OpenQuest does, without its search by name when the filter hides it now.
	local place = {
		get = function ()
			local h = state.selected
			return h and { heading = h.id, quest = list.open or nil, order = db.order, name = h.name } or nil
		end,
		same = function (a, b) return a.quest == b.quest and (a.heading == b.heading or a.order ~= b.order and orderBefore ~= a.order and orderBefore ~= b.order) end,
		set = function (p)
			-- The order is the player's choice: only one that a link changed comes back. In another one a quest is looked for under its heading there.
			if p.order ~= db.order and p.order == orderBefore then db.order, orderBefore = p.order, db.order end
			if p.order ~= db.order and p.quest then
				J.FindQuest(p.quest, function (q)
					if not q then return end
					pendingBack = { heading = q.heading, clear = true }
					pendingOpen = { id = q.id, heading = q.heading, name = q.name, done = function () end }
					load()
				end, viewNow(), db.order)
				return
			end
			-- Asked for even when it still stands: a list on its way may pick the zone the character is in now.
			local stands = state.selected and state.selected.id == p.heading and (list.open or nil) == p.quest
			pendingBack = { heading = p.heading, clear = not stands }
			if not stands then list:Reset() end
			if p.quest and not stands then pendingOpen = { id = p.quest, heading = p.heading, name = "", done = function () end } end
			load()
		end,
	}

	local function shown() return panel:IsVisible() end
	-- Quest log changes come often (every kill of a quest's creature): asked again a little later.
	J.On("QUESTS_STALE", function () if shown() then J.Debounce("quest-tab", 5.0, function () if shown() then load() end end) end end)
	J.On("SECTION_SERVER", function () if shown() then load() end end)
	J.On("FILTER_CHANGED", function (scope)
		if scope ~= "quests" or not shown() or not state.headings then return end
		renderList()
		renderRight()
	end)
	J.On("MASTER_VIEW", function () if shown() then load() end end) -- Tofu
	-- A list of the order before is of no use: the page loads as at its first opening.
	J.On("START_OVER", function ()
		if db.order ~= "Z" then state.headings = nil end
		db.order, orderBefore, pendingBack = "Z", nil, nil
		state.selected, state.keep, state.focus = nil, nil, nil
		list:Reset()
		list.reveal = nil
		list.pane:StartOver()
	end)

	return { Open = load, place = place }
end

-----------------------------------------
-- Tofu: the two records, a frame each on the sub-tab's panel

local function build(panel)
	local hosts, pages = {}, {}
	for _, record in ipairs({ "ever", "reset" }) do
		hosts[record] = CreateFrame("Frame", nil, panel)
		hosts[record]:SetAllPoints(panel)
		hosts[record]:Hide()
	end
	local both = {}
	local switch = {
		choices = {
			{ "ever", "Quest Record", "Every quest, and whether it was ever done." },
			{ "reset", "Weekly Progress", "The daily and weekly quests, and who did them since the last reset. A rotation, of which only one quest can be done, is one line and counts once." },
		},
		now = function () if refused then return nil end return recordNow() end,
		pick = function (record)
			if recordNow() == record then return end
			J.Step(function ()
				setRecord(record)
				both.Open()
			end)
		end,
	}
	pages.ever = buildRecord(hosts.ever, switch)

	-- Shows the record picked, as it was left. What keeps the tab from showing quests at all is said by Quest Record.
	function both.Open(again)
		local record = J.ServerStatus() == nil and J.Has(J.HELLO_QUESTS) and recordNow() or "ever"
		for key, host in pairs(hosts) do setShown(host, key == record) end
		if record == "reset" and not pages.reset then
			pages.reset = J.CreateQuestResets(hosts.reset, { orders = { ORDERS.Z, ORDERS.S }, look = headingLook, tip = headingTip, report = report, switch = switch, refuse = function ()
				refused = true
				J.Print("this realm's Journal can't show today's and this week's quests yet.")
				both.Open()
			end })
			return
		end
		pages[record].Open(again)
	end
	function both.EndSearch()
		if pages.reset and pages.reset.Searching() then pages.reset.OpenRow(pages.reset.org.Row()) end
	end

	J.RegisterPlace("quests", {
		get = function ()
			local record = hosts.reset:IsShown() and "reset" or "ever"
			local p = pages[record].place.get()
			if p then p.record = record end
			return p
		end,
		same = function (a, b) return a.record == b.record and pages[a.record].place.same(a, b) end,
		set = function (p)
			setRecord(p.record or "ever")
			both.Open()
			pages[recordNow()].place.set(p)
		end,
	})
	return both
end

local tab
J.AddSection({
	key = "quests", name = "Quests", order = 25, icon = "Interface\\Icons\\INV_Misc_Book_08",
	build = function (panel) tab = build(panel) end,
	onShow = function () if tab then tab.Open() end end,
})

-- Tofu: opens the tab on a zone, sorted by zone.
function J.OpenQuestHeading(zone)
	J.RememberPlace("quests")
	J.questHeading = zone
	setRecord("ever")
	if JournalCharDB.questTab.order ~= "Z" then orderBefore = JournalCharDB.questTab.order end
	JournalCharDB.questTab.order = "Z"
	J.OpenSection("quests")
end

-- Tofu: for other addons: opens the Journal on Quests in Weekly Progress. Returns false, and does nothing, when the page or that record isn't available.
function Journal.OpenDailyQuests()
	if refused or not J.Has(J.HELLO_QUESTS) or not J.SectionName("quests") then return false end
	J.RememberPlace("quests")
	local wasShown = Journal.IsTabShown("quests")
	setRecord("reset")
	if tab then tab.EndSearch() end
	J.OpenSection("quests")
	-- Already on the tab, its onShow doesn't run again.
	if wasShown and tab then tab.Open() end
	return true
end

-- Opens the journal's Quests tab on a quest: its heading picked, the quest scrolled to, opened
-- and marked, whatever the filters. Works for any quest the tab lists, one the character can't take
-- yet included. The realm is asked where the quest is first, so the answer comes later:
-- done(true) once it shows, or done(false) when the tab doesn't list it (disabled, unknown, or, in the
-- Viewing choice of the moment, not one it lists), and then nothing is shown. Returns false at once, without calling done,
-- when the realm can't (no Quests tab, or a module older than this), true when it asked.
function Journal.OpenQuest(questId, done)
	local id = tonumber(questId)
	done = done or function () end
	if not id or not J.Has(J.HELLO_QUESTS) or not J.Has(J.HELLO_QUEST_LINKS) then return false end
	J.FindQuest(id, function (q)
		if not q then done(false) return end
		-- q.id: the version of the quest the tab lists (one per faction, say).
		pendingOpen = { id = q.id, heading = q.heading, name = q.name, done = done }
		J.RememberPlace("quests")
		setRecord("ever") -- Tofu: the record that lists every quest
		local wasShown = Journal.IsTabShown("quests")
		J.OpenSection("quests")
		-- Already on the tab, its onShow doesn't run again.
		if wasShown and tab then tab.Open() end
	end, viewNow(), (JournalCharDB.questTab and ORDERS[JournalCharDB.questTab.order] and JournalCharDB.questTab.order) or "Z")
	return true
end

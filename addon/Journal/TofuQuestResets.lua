-- Tofu Worldview fork: Weekly Progress, the second record of World's Quests page (key quests; the switch, the orders, and the Filter are QuestTab.lua's): the daily and weekly quests, and who did them since the last reset. It is a page of core's template (CorePage.lua): its sidebar, Organize, search, list, and rows. Its right side is the pane Quest Record has (J.CreateQuestPane, TofuQuestLog.lua).
--
-- A rotation, quests of which a character can do one a day or a week, is one entry and counts once; its quests are in the pane. In a search each quest is an entry of its own.
--
-- An entry: { id = the quest's ID or "set<id>", name, heading, q = the quest the row and the pane show, members = { quests }, rotation, done, faction }. Quests are J.QuestsSinceReset's copies. The answers are Data.lua's: J.LoadQuestHeadings, J.LoadQuestResets, J.LoadHeadingQuests, J.SearchQuests.
--
-- J.CreateQuestResets(host, spec): the page. spec: orders (QuestTab.lua's two), look(heading), tip(tip, heading), report(headings, order), switch (CorePage.lua's), refuse() (the server is older than this record).

local J = Journal
local Q = J.QUEST
local L = J.QuestLook

local KEY = "quests"
local FRESH = 5     -- seconds until an answer is asked for again when the page opens
local LIST_WIDTH = 356
local TEXT_WIDTH = LIST_WIDTH - 50 -- a row's second line

local function saved()
	JournalCharDB.questTab = JournalCharDB.questTab or {}
	local db = JournalCharDB.questTab
	db.resetHeading = nil -- the row picked before this was a page of the template
	db.weekly = db.weekly or {}
	return db.weekly
end

-- Whether a quest needs no more doing in the view: one of its characters did it, or another quest that stands for it.
local function settled(q) return #q.reset.did > 0 or q.reset.cover ~= nil end

-- The quest a rotation shows: the one that was done, else what this character can do now, else the one on offer today.
local function standsFor(members)
	local best, rank
	for _, q in ipairs(members) do
		local open = q.state == Q.AVAILABLE or q.state == Q.ACTIVE or q.state == Q.COMPLETE
		local r = #q.reset.did > 0 and 1 or open and 2 or q.reset.cover and 4 or bit.band(q.bits or 0, 8) == 0 and 3 or 5
		if not rank or r < rank then best, rank = q, r end
	end
	return best
end

local function entryOf(members, set)
	local q = set and standsFor(members) or members[1]
	local e = { id = set and "set" .. set or q.id, name = q.name, heading = q.heading, q = q, members = members, rotation = set ~= nil, faction = q.team, done = #q.reset.did > 0, era = q.era }
	if set then
		local giver, team = members[1].giver, members[1].team
		for _, m in ipairs(members) do
			if m.giver ~= giver then giver = nil end
			if m.team ~= team then team = nil end
		end
		if giver and giver ~= "" then e.name = giver .. "'s rotation" end
		e.faction = team
	end
	if not e.done then
		e.done = true
		for _, m in ipairs(members) do if not settled(m) then e.done = false end end
	end
	return e
end

-- A heading's quests as entries: two or more of one set are a rotation, at the place of the first.
local function entriesOf(quests)
	local sets, out = {}, {}
	for _, q in ipairs(quests) do
		local set = q.reset.set
		if set then
			sets[set] = sets[set] or {}
			table.insert(sets[set], q)
		end
	end
	for _, q in ipairs(quests) do
		local set = q.reset.set
		if not set or #sets[set] < 2 then
			table.insert(out, entryOf({ q }))
		elseif sets[set][1] == q then
			table.insert(out, entryOf(sets[set], set))
		end
	end
	return out
end

-- How many entries those are and how many are done, from the record alone: the bars stand before a heading's quests are asked for. The same rules as above.
local function countOf(ids, record)
	local sets, list = {}, {}
	for _, id in ipairs(ids) do
		local set = (record.setsOf[id] or {})[1]
		if set and sets[set] then
			table.insert(sets[set], id)
		else
			local unit = { id }
			if set then sets[set] = unit end
			table.insert(list, unit)
		end
	end
	local done = 0
	for _, unit in ipairs(list) do
		local any, all = false, true
		for _, id in ipairs(unit) do
			if record.done[id] then any = true elseif not J.QuestDoneInstead(record, id) then all = false end
		end
		if any or all then done = done + 1 end
	end
	return done, #list
end

-----------------------------------------
-- the data, for each view and order

local known = {} -- [view .. order] = { list = { headings }, byId, headings = the server's own answer, record, at }
J.On("CACHE_RESET", function () known = {} end)
J.On("QUESTS_CHANGED", function () for _, d in pairs(known) do d.at = 0 end end)

local function build(headings, record)
	local d = { list = {}, byId = {}, headings = headings, record = record, at = GetTime() }
	for i, h in ipairs(headings.list) do
		local ids = record.headings[h.id]
		if ids then
			local done, total = countOf(ids, record)
			local copy = J.Derive(h, { place = i, done = done, total = total })
			table.insert(d.list, copy)
			d.byId[h.id] = copy
		end
	end
	return d
end

local function quests(list, view, order)
	local d = known[view .. order]
	return d and J.QuestsSinceReset(list, d.record, view) or {}
end

-----------------------------------------
-- a row

local measure
local function whoDid(q, width)
	if not measure then
		measure = UIParent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		measure:Hide()
	end
	return L.whoDid(q, width, measure)
end

local function detailOf(e, view)
	local q = e.q
	local status, c = L.statusOf(q, view)
	local text = J.Colored(status, c[1], c[2], c[3])
	if #q.reset.did == 0 then
		if q.reset.cover then return "|cff7fae7fCovered by " .. q.reset.cover .. "|r" end
		return e.rotation and q.name ~= e.name and q.name .. ": " .. text or text
	end
	if q.reset.own then return e.rotation and q.name ~= e.name and text .. " with " .. q.name or text end
	return whoDid(q, TEXT_WIDTH) .. (e.rotation and q.name ~= e.name and "  " .. q.name or "")
end

local function drawRow(b, e, page)
	local q, view = e.q, page.View()
	-- the ! while this character can still do it, whoever else did
	local _, _, now = L.columnsOf(q)
	local mine = q.state == Q.DONE or q.reset.cover ~= nil
	local tags = { q.reset.weekly and "Weekly" or "Daily" }
	if e.rotation then table.insert(tags, "1 of " .. q.reset.size) end
	b:Fill({
		done = e.done, name = e.name, color = mine and { 0.55, 0.55, 0.55 } or { L.nameColor(q) }, locked = J.StageLocked(q.era),
		figure = now and "|T" .. now .. ":14:14:0:0|t" or "", desc = detailOf(e, view), marks = { faction = e.faction, raceMask = not e.rotation and q.races or nil }, tags = tags,
	})
end

local function makeRow(b, page)
	b:SetScript("OnEnter", function (self)
		local e = self.entry
		if not e then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(e.q.name, 1, 0.82, 0)
		L.hoverOf(GameTooltip, e.q, page.View())
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function () GameTooltip:Hide() end)
end

-----------------------------------------
-- the page

local function holds(e, id)
	if e.id == id then return true end
	for _, q in ipairs(e.members) do if q.id == id then return true end end
	return false
end

-- The quest pane as the template's panel, and what the pane wants of the list beside it.
local function createPanel(frame, page)
	local list, member, of = {}, nil, nil -- the quest of the entry picked that the player chose in the pane, and that entry
	local pane = J.CreateQuestPane(frame, list)
	local panel = { pane = pane }
	J.On("START_OVER", function () member, of, list.wants, list.wanted = nil, nil, nil, nil end)
	function panel.Show(e)
		if not e or e.id ~= of then member, of = e and e.id == list.wants and list.wanted or nil, e and e.id end
		list.wants, list.wanted = nil, nil
		list.view, list.heading, list.all = page.View(), page.Searching() and "search" or page.org.Row(), {}
		for _, other in ipairs(page.all or {}) do for _, q in ipairs(other.members) do table.insert(list.all, q) end end
		local shown = e and e.q
		for _, q in ipairs(e and e.members or {}) do if q.id == member then shown = q end end
		pane:Show(shown)
	end
	function list:Pick(id)
		for _, e in ipairs(page.all or {}) do
			if holds(e, id) then
				if e.id == of then member = id panel.Show(e) return end
				self.wants, self.wanted = e.id, id
				page.Select(e)
				return
			end
		end
	end
	function list:PickVersion(id) Journal.OpenQuest(id) end
	function list.ToZone(q) J.Step(page.OpenRow, q.heading, q.id) end
	return panel
end

-- The first worth doing, as on Quest Record.
local function firstOf(page)
	local best, rank
	for _, e in ipairs(page.entries or {}) do
		local state = e.q.state
		local r = state == Q.COMPLETE and 1 or state == Q.ACTIVE and 2 or state == Q.AVAILABLE and 3 or not e.done and 4 or 5
		if not rank or r < rank then best, rank = e, r end
	end
	return best
end

function J.CreateQuestResets(host, spec)
	local page
	local force = false -- the next request passes over what is kept: a reset has just passed

	-- An order of Organize: the groups a heading's stands in, then the heading.
	local function orderOf(o)
		local paths = {}
		local function walk(groups, above)
			for i, g in ipairs(groups) do
				local icon, coords = g.icon, nil
				if not icon then icon, coords = J.NameIcon(g.name) end
				local path = {}
				for _, node in ipairs(above) do table.insert(path, node) end
				table.insert(path, { id = o.key .. g.key, name = g.name, icon = icon, coords = coords, order = i })
				if g.groups then walk(g.groups, path) else paths[g.key] = path end
			end
		end
		walk(o.groups, {})
		return { key = o.key, name = o.name, tip = o.tip, path = function (h)
			local out = {}
			for _, node in ipairs(paths[h.group] or {}) do table.insert(out, node) end
			if #out == 0 then return nil end
			table.insert(out, J.Derive(spec.look(h), { id = h.id, order = h.place, tip = function (tip)
				spec.tip(tip, h)
				tip:AddLine("Daily and weekly quests done since the last reset" .. (page.View() == "C" and " by this character." or " by at least one character of the view.") .. " A rotation counts once.", 0.6, 0.6, 0.6, true)
			end }))
			return out
		end }
	end

	page = J.CreateCatalogPage(host, {
		key = KEY, part = true, saved = saved, loading = "Loading quests...", switch = spec.switch, itemInfo = false,
		data = {
			perView = true, perOrder = true,
			peek = function (view, order) return known[view .. order] end,
			outdated = function (view, order) local d = known[view .. order] return not d or GetTime() - d.at >= FRESH end,
			load = function (view, done, order)
				local again = force
				force = false
				J.LoadQuestHeadings(function (headings)
					if not headings then done(nil) return end
					J.LoadQuestResets(function (record, err)
						if record then
							known[view .. order] = build(headings, record)
							done(known[view .. order])
							return
						end
						done(nil)
						if err == "bad" or err == "unknown" then spec.refuse() end
					end, again, view, order)
				end, again, view, order)
			end,
			items = function (d) return d.list end,
			loadRow = function (row, view, done, order)
				J.LoadHeadingQuests(row, function (list)
					for _, q in ipairs(list or {}) do q.heading = row end
					done(entriesOf(quests(list, view, order)))
				end, nil, view, order, true)
			end,
			groupOf = function (e, d) return d.byId[e.heading] end,
			is = holds,
			report = function (d) spec.report(d.headings, page and page.org.Order() or saved().organize or spec.orders[1].key) end,
		},
		organize = {
			orders = { orderOf(spec.orders[1]), orderOf(spec.orders[2]) },
			count = function (x) if x.q then return x.done and 1 or 0, 1 end return x.done, x.total end,
			-- as on Quest Record: with Done unticked, finished headings leave the sidebar
			filter = function ()
				local all = J.FilterShown(KEY, "done")
				return function (h) return all or h.done < h.total end
			end,
		},
		passes = function ()
			local test = J.FilterTest(KEY)
			return function (e, view) return test(e.q, view) end
		end,
		search = { least = 3, delay = 0.4, ask = function (text, view, done)
			local order = page.org.Order()
			J.SearchQuests(text, function (list)
				local d, out = known[view .. order], {}
				for _, q in ipairs(quests(list, view, order)) do
					q.note = d.byId[q.heading] and d.byId[q.heading].name or nil
					table.insert(out, entryOf({ q }))
				end
				done(out)
			end, view, order, true)
		end },
		-- The game counts only the character that is played, whatever the view (TofuUI's DailyCap.lua gives the server's own numbers).
		list = { note = { name = "Daily quests done today", tip = "Counts this character only.", figure = function () return (GetDailyQuestsCompleted() or 0) .. " of " .. (GetMaxDailyQuests() or 25) end },
			width = LIST_WIDTH, make = makeRow, draw = drawRow, click = function (e) return L.linkClick(e.q) end },
		detail = { panel = createPanel, default = firstOf },
	})

	local function again()
		if known[page.View() .. page.org.Order()] then known[page.View() .. page.org.Order()].at = 0 end
		page.Refresh()
	end
	-- A turn-in, or a change in the quest log: asked again a little later.
	J.On("QUESTS_STALE", function () if host:IsVisible() then J.Debounce("quest-resets", 5, function () if host:IsVisible() then again() end end) end end)
	J.On("SECTION_SERVER", function () if host:IsVisible() then again() end end)

	-- The pane's time counts down. Once a reset has passed the record is asked again: a little after it, and no sooner than every 20 seconds in case the server is late.
	local ticker, waited, askedAt, said = CreateFrame("Frame", nil, host), 0, 0, nil
	ticker:SetScript("OnUpdate", function (_, elapsed)
		waited = waited + elapsed
		if waited < 1 then return end
		waited = 0
		local d, now = page.data, GetTime()
		if not d then return end
		local q = page.detail.frame:IsVisible() and page.picked and page.picked.q
		local left = q and J.Duration(math.max(0, q.reset.at - now))
		if left ~= said then
			said = left
			if q and not page.panel.pane.large then page.panel.pane:Draw() end
		end
		if now > math.min(d.record.dailyAt, d.record.weeklyAt) + 3 and now - askedAt > 20 then
			askedAt, force = now, true
			page.Refresh()
		end
	end)
	return page
end

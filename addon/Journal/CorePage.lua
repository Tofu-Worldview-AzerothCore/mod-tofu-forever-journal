-- The Journal's core: the page templates. A page built from one gives its data, the look of its rows, and its options; how it behaves is written here once, for all of them: what is picked and kept, the search, the Filter, the view, Organize, Sort by, drawing at once from what is known, asking again when that is old, Back, and what it says when there is nothing to list.
--
-- J.CreateCatalogPage(panel, spec): the sidebar with a search box and Organize, a list, and a detail panel. Returns the page. spec:
--   key, saved()          the sub-tab's key, and its own table in JournalCharDB
--   loading               what it says while the first answer is awaited
--   data                  where the page's data comes from:
--       peek(view)            what is known for a view, or nil
--       load(view, done)      asks for it; done(data), or done(nil) without an answer
--       outdated(view)        whether what is known is to be asked for again
--       perView               true when each view has data of its own
--       items(data)           what the sidebar is built from: the entries themselves, or groups of them (with loadRow)
--       loadRow(row, view, done)   for a page whose entries come one row at a time: done(list of entries)
--       groupOf(entry, data)       and the item (group) an entry is in
--       report(data)          the sub-tab's label; at every draw
--   organize              the organizer's orders, keep, count, tops, all, and, when the items are groups, filter (CoreOrganize.lua)
--   search                { hint, least, delay, match(entry, text) } or, when the server searches, { ..., ask(text, view, done) }
--   list                  { width, make(row, page), draw(row, entry, page), sort(list), head = J.CreateListHead's opts with label }; rows are J.CreateEntryRow's unless make says otherwise
--   detail                { model, kind, build(d, page), draw(d, entry, extra, page), load(entry, done(extra)), start(extra, page), intro(item) -> title, text, steady, default(page) }
--       default               the entry shown while none is picked (page.all, page.entries, and page.Searching()), or nil
--       load                  asks for more about the entry picked; draw gets nil until it is here. steady: it doesn't change when the data is asked for again
--   scene                 a view of the page's own in place of the list, the panel, or both: { build(frame, page), mode(page) -> "list" (in place of the list's rows, beside the panel; page.entries, and page.message when there are none), "under" (beneath the list's head), "full" (all that is right of the sidebar), or nil (the list and the panel), draw(mode, page) }
--   target(data)          an item another page asked this one to open on, once, or nil
--   itemInfo              true: draws again when the client learns an item
--   passes()              for a page whose entries stand for several things: a function (entry, view) in place of the Filter's own test
-- page: .picked, .extra, .data, .org, .search, .detail; page.View(), page.Draw(), page.DrawList(), page.DrawDetail(), page.Select(entry), page.ShowEntry(entry) (whatever was searched, filtered, or picked), page.OpenRow(id), page.OpenAt(order, id), page.Refresh(), page.Close() (nothing picked), page.Reload() (asks again about the entry picked); .entries, what the list has after the Filter, and .all, before it

local J = Journal

local ENTRY_ROW = 36
local READY, NOT_READY = "Interface\\RaidFrame\\ReadyCheck-Ready", "Interface\\RaidFrame\\ReadyCheck-NotReady"

-- The one look of a list's row: a check mark, the name, a figure at the right with the padlock beside it, and under them a line of details with the restriction marks. b:Fill({ done, bright (the check mark's, 0 to 1, when a thing half done is to stand out), icon (a picture in place of the check mark, for what is not done or missing), name, color = { r, g, b }, figure, locked, desc, marks = entry, tags = { words in frames after the name, as on Quests } }).
function J.CreateEntryRow(b)
	b.check = b:CreateTexture(nil, "ARTWORK")
	b.check:SetSize(14, 14)
	b.check:SetPoint("TOPLEFT", b, "TOPLEFT", 2, -3)
	b.figure = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	b.figure:SetPoint("TOPRIGHT", b, "TOPRIGHT", -4, -4)
	b.lock = J.CreateLock(b, 12)
	b.lock:SetPoint("RIGHT", b.figure, "LEFT", -2, 0)
	b.name = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	b.name:SetPoint("TOPLEFT", b, "TOPLEFT", 22, -3)
	b.name:SetHeight(14)
	b.name:SetJustifyH("LEFT")
	b.tags = J.CreatePool(function () return J.CreateTag(b) end)
	b.marks = J.CreateMarks(b, 14)
	b.marks:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -2, 2)
	b.desc = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	b.desc:SetPoint("TOPLEFT", b.name, "BOTTOMLEFT", 0, -2)
	b.desc:SetPoint("RIGHT", b.marks, "LEFT", -4, 0)
	b.desc:SetHeight(12)
	b.desc:SetJustifyH("LEFT")
	b.desc:SetTextColor(0.7, 0.7, 0.7)
	function b:Fill(o)
		self.check:SetTexture(o.icon or o.done and READY or NOT_READY)
		self.check:SetAlpha(o.icon and 1 or o.bright or o.done and 1 or 0.35)
		self.check:SetSize(o.icon and 28 or 14, o.icon and 28 or 14)
		local left = o.icon and 36 or 22
		self.name:ClearAllPoints()
		self.name:SetPoint("TOPLEFT", self, "TOPLEFT", left, -3)
		self.name:SetText(o.name)
		local c = o.color or { 1, 0.82, 0 }
		self.name:SetTextColor(c[1], c[2], c[3])
		self.figure:SetText(o.figure or "")
		J.SetShown(self.lock, o.locked)
		self.tags:Reset()
		if o.tags and #o.tags > 0 then
			local widths, taken = {}, 0
			for i, text in ipairs(o.tags) do
				widths[i] = self.tags:Get():Set(text)
				taken = taken + widths[i] + 4
			end
			self.name:SetWidth(0)
			local room = self:GetWidth() - left - (self.figure:GetStringWidth() or 0) - (o.locked and 14 or 0) - 10
			local wide = math.max(40, math.min((self.name:GetStringWidth() or room) + 2, room - taken))
			self.name:SetWidth(wide)
			local x = left + wide + 4
			for i, width in ipairs(widths) do
				local tag = self.tags.items[i]
				tag:ClearAllPoints()
				tag:SetPoint("TOPLEFT", self, "TOPLEFT", x, -3)
				x = x + width + 4
			end
		else
			self.name:SetPoint("RIGHT", o.locked and self.lock or self.figure, "LEFT", -4, 0)
		end
		self.desc:SetText(o.desc or "")
		self.marks:SetEntry(o.marks or {})
	end
end

function J.CreateCatalogPage(panel, spec)
	local KEY, data, listSpec, detailSpec = spec.key, spec.data, spec.list, spec.detail
	local page = { key = KEY }
	local lists = {}  -- [row] = its entries, for a page that asks for them row by row
	local extras = {} -- [entry's ID] = what detail.load brought
	local words, found = nil, nil -- what is searched for, and what the server found
	local loading, revealed = false, false
	local back -- the entry Back asked for, until its list is here

	local function filterTest() return spec.passes and spec.passes() or J.FilterTest(KEY) end

	local shell = J.CreatePageBody(panel, { loading = spec.loading })
	local body = shell.body
	function page.View() return J.ViewFor(KEY) end
	local view = page.View

	local org = J.CreateOrganizer(J.Derive(spec.organize, { saved = spec.saved, filter = spec.organize.filter or function ()
		local passes, v = filterTest(), view()
		return function (item) return passes(item, v) end
	end }))
	page.org = org

	-----------------------------------------
	-- the frames: the sidebar, the list, the detail panel

	local side = J.CreateSide(body, J.RAIL_WIDE)
	local search
	local organize = org.Button(side, 96, function (key)
		local item = page.picked and (data.groupOf and data.groupOf(page.picked, page.data) or not data.groupOf and page.picked)
		org.SetOrder(key)
		if item then org.PickFor(item) end
		words, found, revealed = nil, nil, false
		search:Clear()
		page.Draw()
	end)
	if organize then organize:SetPoint("TOPRIGHT", side, "TOPRIGHT", 0, -3) end
	search = J.CreateSearch(side, J.RAIL_WIDE - (organize and 114 or 16), spec.search)
	search:SetPoint("TOPLEFT", side, "TOPLEFT", 8, -4)
	page.search = search
	local rail = J.CreateRail(side, function (id) page.OpenRow(id) end, { top = 30, width = J.RAIL_WIDE, folders = not spec.organize.tops })

	local column = CreateFrame("Frame", nil, body)
	column:SetPoint("TOPLEFT", side, "TOPRIGHT", 6, 0)
	column:SetPoint("BOTTOMLEFT", side, "BOTTOMRIGHT", 6, 0)
	column:SetWidth(listSpec.width)
	local head = listSpec.head and J.CreateListHead(column, listSpec.head)
	local pane = J.CreateInset(column)
	pane:SetPoint("TOPLEFT", column, "TOPLEFT", 0, head and -head.height or 0)
	pane:SetPoint("BOTTOMRIGHT", column, "BOTTOMRIGHT", 0, 0)

	local detail = J.CreateDetailPanel(body, J.Derive(detailSpec, { left = column, folds = function ()
		local db = spec.saved()
		db.folds = db.folds or {}
		return db.folds
	end, redraw = function () page.DrawDetail() end }))
	page.detail = detail
	if detailSpec.build then detailSpec.build(detail, page) end

	local scene = spec.scene and CreateFrame("Frame", nil, body)
	if scene then
		scene:Hide()
		page.scene = scene
		spec.scene.build(scene, page)
	end
	-- Shows the page's own view when it has one for what is open; true when it took the place of the rows (part "list") or of the panel.
	local function drawScene(part)
		local mode = scene and page.data and spec.scene.mode(page) or nil
		if scene then
			J.SetShown(column, mode ~= "full")
			J.SetShown(pane, mode == nil)
			J.SetShown(detail.frame, mode == nil or mode == "list")
			scene:ClearAllPoints()
			if mode == "list" then
				scene:SetAllPoints(pane)
			else
				scene:SetPoint("TOPLEFT", side, "TOPRIGHT", 6, mode == "under" and head and -head.height or 0)
				scene:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, 0)
			end
			J.SetShown(scene, mode ~= nil)
			if mode and (part == "list" or mode ~= "list") then spec.scene.draw(mode, page) end
		end
		return mode ~= nil and (part == "list" or mode ~= "list")
	end

	-----------------------------------------
	-- drawing

	-- What the list is made of before the Filter, or nil while it isn't known.
	local function unfiltered()
		if words and spec.search.ask then return found end
		if not page.data then return nil end
		if data.loadRow then return lists[org.Row() or false] end
		local out, v = {}, view()
		for _, e in ipairs(data.items(page.data)) do
			if (not spec.organize.keep or spec.organize.keep(e, v)) and (words or org.Lists(e)) then table.insert(out, e) end
		end
		return out
	end

	local function message(all, shown)
		if shown > 0 then return nil end
		if not all then return (words or org.Row()) and "Loading..." or "Pick a category on the left." end
		if words and (#all == 0 or not spec.search.ask) then return "Nothing matches the search." end
		return #all > 0 and "Nothing here matches the filter." or "Nothing here."
	end

	local rows
	local loadExtra, find
	function page.Searching() return words ~= nil end
	function page.DrawList()
		local all, v, entries = unfiltered(), view(), {}
		local passes = filterTest()
		for _, e in ipairs(all or {}) do
			if passes(e, v) and (not words or spec.search.ask or spec.search.match(e, words)) then table.insert(entries, e) end
		end
		if listSpec.sort then listSpec.sort(entries) end
		page.all, page.entries = all or {}, entries
		if head then
			local done, total = 0, 0
			for _, e in ipairs(all or {}) do
				local have, of = spec.organize.count(e)
				done, total = done + have, total + of
			end
			head.Set(listSpec.head.label, done, total)
		end
		page.message = message(all, #entries)
		-- What Back asked for comes before the page's own choice.
		local first = not page.picked and detailSpec.default and (back and find(back) or detailSpec.default(page))
		if first then
			page.picked, page.extra = first, extras[first.id]
			if detailSpec.start then detailSpec.start(page.extra, page) end
			if detailSpec.load and not page.extra then loadExtra(first, true) end
		end
		if drawScene("list") then return end
		local count, offset = rows.Begin()
		for i = 1, count do
			local b, e = rows.rows[i], entries[offset + i]
			b.entry = e
			J.SetShown(b, e ~= nil)
			if e then
				listSpec.draw(b, e, page)
				J.SetShown(b.selectedBg, page.picked == e)
			end
		end
		rows.Update(#entries, page.message)
	end
	rows = J.CreateList(pane, ENTRY_ROW, function (b)
		J.CreateEntryRow(b)
		if listSpec.make then listSpec.make(b, page) end
		b.selectedBg = J.CreateSelected(b)
		J.CreateHighlight(b)
		b:SetScript("OnClick", function (self) if self.entry then page.Select(self.entry) end end)
	end, page.DrawList)

	function page.DrawDetail()
		if drawScene("panel") then return end
		local e = page.picked
		if e then
			detail.Begin()
			detailSpec.draw(detail, e, page.extra, page)
			detail.End()
			return
		end
		local item
		if detailSpec.intro and page.data and not words and org.Row() ~= "all" then
			for _, x in ipairs(data.items(page.data)) do if org.Lists(x) then item = x break end end
		end
		if item then detail.Empty(detailSpec.intro(item)) else detail.Empty() end
	end

	local function drawSide(reveal)
		if page.data then rail:Set(page.tree or {}, not words and org.Row() or nil, reveal) end
	end

	-----------------------------------------
	-- picking

	local function drop() page.picked, page.extra = nil, nil end

	loadExtra = function (e, first)
		detailSpec.load(e, function (extra)
			extras[e.id] = extra
			if not page.picked or page.picked.id ~= e.id then return end
			page.extra = extra
			if first and detailSpec.start then detailSpec.start(extra, page) end
			page.DrawDetail()
		end)
	end
	function page.Select(e)
		back = nil
		page.picked, page.extra = e, extras[e.id]
		if detailSpec.start then detailSpec.start(page.extra, page) end
		page.DrawList()
		page.DrawDetail()
		detail.area:ScrollToTop()
		if detailSpec.load and not page.extra then loadExtra(e, true) end
	end

	find = function (id)
		for _, e in ipairs(unfiltered() or {}) do if e.id == id then return e end end
	end
	local function goBack()
		local e = back and find(back)
		if not e then return end
		page.Select(e)
	end

	-- Asks for the picked row's entries when they aren't known.
	local function needRow()
		local row, v = org.Row(), view()
		if not data.loadRow or not row or lists[row] or words then return end
		data.loadRow(row, v, function (entries)
			if v ~= view() then return end
			lists[row] = entries or {}
			if org.Row() == row and not words then
				page.DrawList()
				goBack()
			end
		end)
	end

	function page.Close()
		drop()
		page.DrawList()
		page.DrawDetail()
	end
	function page.Reload()
		if page.picked and detailSpec.load then loadExtra(page.picked) end
	end

	function page.OpenRow(id)
		words, found, back = nil, nil, nil
		search:Clear()
		org.Pick(id)
		drop()
		rows.Top()
		if not page.data then return end
		drawSide()
		page.DrawList()
		page.DrawDetail()
		needRow()
	end

	function page.ShowEntry(e)
		words, found, revealed = nil, nil, false
		search:Clear()
		if not filterTest()(e, view()) then J.ShowAll(KEY) end
		org.PickFor(e)
		page.Draw()
		page.Select(e)
	end

	-- Opens on a row of an order, or on the first one of a group (its top row's ID).
	function page.OpenAt(order, id)
		words, found, back, revealed = nil, nil, nil, false
		search:Clear()
		org.SetOrder(order)
		org.Pick(id)
		drop()
		if page.data and panel:IsVisible() then page.Draw() end
	end

	search.onText = function (text)
		words, found = text ~= "" and text:lower() or nil, nil
		if words and scene then drop() end
		drawSide()
		if words and spec.search.ask then
			local v = view()
			spec.search.ask(text, v, function (entries)
				if search:Text() ~= text or v ~= view() then return end
				found = entries or {}
				drop()
				rows.Top()
				page.DrawList()
				page.DrawDetail()
			end)
			return
		end
		rows.Top()
		page.DrawList()
		page.DrawDetail()
		needRow()
	end

	-----------------------------------------
	-- the data

	-- New data in place of the old: what was picked is found again by its ID, and what was asked about it stays on screen until it is here anew.
	local function take(new, row, entries)
		if page.data == new then return end
		local inSearch, moved = words and spec.search.ask, data.loadRow and org.Row() ~= row
		local kept = data.loadRow and moved and lists[org.Row() or false] or nil
		page.data, lists = new, {}
		if entries then lists[row] = entries end
		if kept then lists[org.Row()] = kept end
		if not detailSpec.steady then extras = {} end
		if inSearch or moved or not page.picked then return end
		local id, had = page.picked.id, page.extra
		page.picked = nil
		for _, e in ipairs(entries or not data.loadRow and data.items(new) or {}) do if e.id == id then page.picked = e end end
		if not page.picked then page.extra = nil return end
		if detailSpec.load and not extras[id] then loadExtra(page.picked, had == nil) end
	end

	function page.Draw()
		if not shell.Ready() then return end
		if not page.data then
			page.data = data.peek(view())
			if not page.data then
				shell.Wait()
				page.Refresh()
				return
			end
		end
		shell.Show()
		data.report(page.data)
		local asked = spec.target and spec.target(page.data)
		if asked then
			org.PickFor(asked)
			drop()
			words, found, revealed = nil, nil, false
			search:Clear()
		end
		page.tree = org.Build(data.items(page.data))
		drawSide(not revealed)
		revealed = true
		page.DrawList()
		page.DrawDetail()
		goBack()
		needRow()
	end

	-- The page as it is stays until the new data is here, and with it the entries of the row that is open.
	function page.Refresh()
		if loading then return end
		loading = true
		local v = view()
		data.load(v, function (new)
			loading = false
			if v ~= view() and data.perView then page.Refresh() return end -- another view was picked meanwhile
			if not new then
				if not page.data then shell.Say("The server did not answer. Open the tab again to retry.") end
				return
			end
			local row = org.Row()
			local function show(entries)
				if data.perView and v ~= view() then return end
				take(new, row, entries)
				if panel:IsVisible() then page.Draw() end
			end
			if data.loadRow and page.data and row then data.loadRow(row, v, show) else show() end
		end)
	end

	-- Draws what is known, and asks again when that is old: things change while the tab is closed.
	function page.Open()
		local v = view()
		if data.perView and page.shownView ~= v then
			page.data, lists, found = data.peek(v), {}, nil
			drop()
			if words and spec.search.ask then
				words = nil
				search:Clear()
			end
		end
		page.shownView = v
		page.Draw()
		if J.serverReady and page.data and data.outdated(v) then page.Refresh() end
	end
	panel.Page = page

	-- The view, the Filter, or the order changed: what the list no longer has is no longer picked.
	local function relist()
		if not panel:IsVisible() then return end
		if data.perView and page.shownView ~= view() then page.Open() return end
		if not page.data then return end
		local e = page.picked
		if e and not ((not spec.organize.keep or data.loadRow or spec.organize.keep(e, view())) and filterTest()(e, view())) then drop() end
		rows.Top()
		page.Draw()
	end
	J.On("READY", function () if panel:IsVisible() then page.Open() end end)
	J.On("MASTER_VIEW", relist)
	J.On("FILTER_CHANGED", function (scope) if scope == KEY then relist() end end)
	if head then J.On("COLLECTION_SORT", function (key) if key == KEY then relist() end end) end
	if spec.itemInfo then J.On("ITEM_INFO", function () if panel:IsVisible() and page.data then page.DrawList() page.DrawDetail() end end) end
	J.On("CACHE_RESET", function () page.data, lists, extras = nil, {}, {} end)

	-- The Back button.
	J.RegisterPlace(KEY, {
		get = function () return { organize = org.Order(), row = org.Row(), entry = page.picked and page.picked.id, name = page.picked and page.picked.name or nil } end,
		set = function (p)
			if org.Order() == p.organize and org.Row() == p.row and (page.picked and page.picked.id) == p.entry then return end
			words, found = nil, nil
			search:Clear()
			org.SetOrder(p.organize)
			org.Pick(p.row)
			drop()
			back = p.entry
			if page.data then page.Draw() end
		end,
	})
	page.Open()
	return page
end

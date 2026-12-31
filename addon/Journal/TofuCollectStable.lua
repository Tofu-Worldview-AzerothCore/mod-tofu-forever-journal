-- Tofu Worldview fork: the Stable sub-tab of Collections (C16; claude/cj/collections/stable.md): the Bestiary. Server prefix STB (src/JournalTofuCollectStable.cpp). Families and talent trees: PetTalentData.lua. What the server says of pets and looks: TofuPets.lua.
--
-- Every look a tameable beast can have, collected while a hunter of the account has a pet with it. A look is a kind and a color ("Bat: brown"), and the list has a row for each kind that opens to its colors, and under each color the places where a beast with it lives, a click from Exploration's map. A silver eagle marks a look only rares have, a gold one a look no beast below elite has; the Beast Mastery icon marks an exotic pet.
--
-- A beast that a quest, an object, or a fight calls is a source like any other. Looks nobody can get (e.gone, the reason) stand under Unobtainable, gray and in no total (Chris, 2026-12-31).
--
-- The switch's other side, Stables, opens the Pet page (TofuCharPet.lua) with every pet of the hunters listed.

local J = Journal
local P = J.Pets
local setShown = J.SetShown
local family, matches, addMarks, EXOTIC_ICON, GROUPS = P.Family, P.Matches, P.AddMarks, P.EXOTIC_ICON, P.GROUPS

local KEY = "stable"
local LIST_WIDTH = 290
local function text(v) return J.Unescape(tostring(v or "-")) end
local function num(v) return tonumber(v) or 0 end

-- What Organize offers.
local ORDERS = {
	{ key = "group", name = "By group", tip = "Ferocity, Tenacity, and Cunning: the talents a pet gets." },
	{ key = "expansion", name = "By expansion", tip = "Which part of the progression opens each look on this server." },
}

-- test: which looks to count, every one without it.
local function countLooks(view, test) return J.SumCounts(P.looks and P.looks.list, test, function (e)
	if e.gone then return 0, 0 end
	return J.CountIn(e, view)
end) end

local function report()
	local view = J.ViewFor(KEY)
	local done, total = countLooks(view)
	J.ReportProgress(KEY, view, done, total, "Looks of hunter pets collected. One counts while a hunter has a pet with it, stored ones included.")
end

J.RegisterViews(KEY, { E = true, H = true, A = true, C = true })
J.ProvideProgress(KEY, function (fresh)
	if P.looks and not fresh then report() return end
	P.LoadLooks(function (l) if l then report() end end)
end)

local function hasScarce() return P.looks ~= nil and P.looks.scarce end
local function collected(e, view) return J.DoneIn(e, view or J.ViewFor(KEY)) end
J.RegisterFilter(KEY, {
	{ key = "collected", section = "Progress", text = "Collected", test = function (e, view) return collected(e, view) end },
	{ key = "missing", section = "Progress", text = "Not collected", test = function (e, view) return not collected(e, view) end },
	{ key = "locked", section = "Availability", text = "Locked by a later stage", when = function () return J.Has(J.HELLO_PROGRESSION) end, test = function (e, view) return J.StageLocked(e.era) and not collected(e, view) end },
	J.Filters.Unobtainable(function (e, view) return collected(e, view) end, function (e) return e.gone ~= nil end),
	-- A look nothing in the world has is in none of these three, and always shows.
	{ key = "common", section = "Found on", any = true, text = "Ordinary beasts", when = hasScarce, test = function (e) return e.listed and e.scarce == 0 end },
	{ key = "rares", section = "Found on", any = true, text = "Only rares (silver eagle)", when = hasScarce, test = function (e) return e.scarce == 1 end },
	{ key = "elites", section = "Found on", any = true, text = "Only elites (gold eagle)", when = hasScarce, test = function (e) return e.scarce >= 2 end },
	{ key = "exotic", section = "Beast Mastery", text = "Exotic", test = function (e) return e.exotic end },
	{ key = "ordinary", section = "Beast Mastery", text = "Not exotic", test = function (e) return not e.exotic end },
})

-----------------------------------------
-- categories: a sidebar row's id and what it lists

-- "f<family>", "g<talent tree>", "x<stage>" and "x<stage>:<family>", "none" for looks nothing in the world has, "gone" and "gone:<family>" for those nobody can get, which are in no other; anything else lists all.
local function categoryTest(id)
	local kind, rest = id:sub(1, 1), id:sub(2)
	if id == "none" then return function (e) return #e.places == 0 and not e.gone end end
	if id:sub(1, 4) == "gone" then local f = tonumber(id:sub(6)) return function (e) return e.gone ~= nil and (not f or e.family == f) end end
	if kind == "f" and tonumber(rest) then local f = tonumber(rest) return function (e) return e.family == f and not e.gone end end
	if kind == "g" then local g = tonumber(rest) return function (e) return family(e.family).tree == g and not e.gone end end
	if kind == "x" then
		local stage, f = rest:match("^(%d+):?(%d*)$")
		f = tonumber(f)
		return function (e) return #e.places > 0 and J.ExpansionStage(e.era) == tonumber(stage) and (not f or e.family == f) end
	end
	return function () return true end
end

-- What a search lists: by name and family, and only when none has such a name, by the zone or instance a beast with the look lives in ("black" is a color before it is Blackrock).
local function searchTest(query)
	local function named(e) return matches(query, e.name, family(e.family).name) end
	for _, e in ipairs(P.looks and P.looks.list or {}) do if named(e) then return named end end
	return function (e) return matches(query, unpack(e.places)) end
end

-----------------------------------------
-- the tab

local function build(panel)
	local db = JournalCharDB.tofuStable or {}
	JournalCharDB.tofuStable = db
	-- picks: the category picked in each order. open: the kinds the player opened or closed (true, false), by e.kind; found: the same during a search. spread: the looks opened to their places, by id. places: what the server said of a look's places, by id: { list }, { failed = true }, or { } while it is asked. query: what the search box holds, lower case, or nil.
	local state = { picks = {}, open = {}, found = {}, spread = {}, places = {}, query = nil, look = nil, rows = {} }

	local shell = J.CreatePageBody(panel)
	local body = shell.body

	local renderAll, renderRail, renderList, renderDetail, refresh, choose, reveal, list, loadPlaces, openPlace

	-- The pets of the view: every hunter's, a faction's, or this character's own.
	local function petsShown()
		local out, view = {}, J.ViewFor(KEY)
		for _, h in ipairs(P.mine and P.mine.hunters or {}) do if view == "E" or h.team == view or view == "C" and h.me then for _, p in ipairs(h.pets) do table.insert(out, p) end end end
		return out
	end

	-- What opens a look comes from the server, so an older one has one order.
	local function offered(o) return o.key ~= "expansion" or J.Has(J.HELLO_PROGRESSION) and P.looks ~= nil and P.looks.placed end
	local function order()
		for _, o in ipairs(ORDERS) do if o.key == db.order and offered(o) then return o end end
		return ORDERS[1]
	end
	local function picked() return state.picks[order().key] or "" end
	-- The row that lists a look.
	local function rowOfLook(e)
		if e.gone then return "gone:" .. e.family end
		if order().key ~= "expansion" then return "f" .. e.family end
		return #e.places == 0 and "none" or "x" .. J.ExpansionStage(e.era) .. ":" .. e.family
	end

	-- left: the two views, search, Organize, and the categories

	local left = J.CreateSide(body, J.RAIL_WIDE)
	local clearSearch

	local views = J.CreateSwitch(left, function (view) if view == "mine" then P.OpenStables() end end, J.RAIL_WIDE)
	views:SetPoint("TOPLEFT", left, "TOPLEFT", 0, -2)

	-- From here on the side is as on every page of Collections, 28 lower.
	local search = J.CreateSearch(left, J.RAIL_WIDE - 110, { delay = 0.2 })
	search:SetPoint("TOPLEFT", left, "TOPLEFT", 8, -32)
	search.onText = function (typed)
		state.query, state.found = J.NonEmpty(typed:lower():match("^%s*(.-)%s*$")), {}
		if not panel:IsVisible() then return end
		renderRail()
		renderList(true)
	end
	clearSearch = function ()
		state.query = nil
		search:Clear()
	end

	local organize = J.CreateOrganize(left, 96, {
		orders = function ()
			local out = {}
			for _, o in ipairs(ORDERS) do if offered(o) then table.insert(out, o) end end
			return out
		end,
		current = function () return order().key end,
		pick = function (key)
			db.order = key
			clearSearch()
			renderRail(true)
			renderList(true)
		end,
	})
	organize:SetPoint("TOPRIGHT", left, "TOPRIGHT", 0, -31)

	-- A category ends a search, which looks through all of them.
	local rail = J.CreateRail(left, function (id)
		clearSearch()
		state.picks[order().key] = id
		renderRail()
		renderList(true)
	end, { top = 58, width = J.RAIL_WIDE, folders = true })

	-- middle: the looks

	local column = CreateFrame("Frame", nil, body)
	column:SetPoint("TOPLEFT", left, "TOPRIGHT", 6, 0)
	column:SetPoint("BOTTOMLEFT", left, "BOTTOMRIGHT", 6, 0)
	column:SetWidth(LIST_WIDTH)

	-- A pet's number grows with every pet tamed, so the highest is the newest; the game keeps no date.
	local function newestPets(n)
		local list = {}
		for _, p in ipairs(petsShown()) do table.insert(list, p) end
		return J.Newest(list, n, function (p) return p.number end)
	end
	-- The newest pet of the view with each look.
	local function lookAges()
		local out = {}
		for _, p in ipairs(petsShown()) do out[p.look] = math.max(out[p.look] or 0, p.number) end
		return out
	end
	local head = J.CreateListHead(column, {
		key = KEY, name = "Family", had = "Tamed", title = "Recent pets", none = "The next pet you tame shows here.",
		tip = "By when the pet was tamed.",
		newest = newestPets,
		icon = function (p) return family(p.family).icon end,
		click = function (p)
			local look = P.looks and P.looks.byId[p.look]
			J.RememberPlace(KEY)
			clearSearch()
			if look then state.picks[order().key] = rowOfLook(look) state.open[look.kind] = true choose({ look = look }) end
			renderRail(true)
			renderList(true)
			reveal()
		end,
		tooltip = function (tip, p)
			tip:SetText(p.name, 1, 1, 1)
			tip:AddLine(family(p.family).name .. ", level " .. p.level .. (p.owner and ", " .. p.owner.name .. "'s" or ""), 1, 0.82, 0)
			tip:AddLine("Click to show it.", 0.6, 0.8, 1)
		end,
	})

	local middle = J.CreateInset(column)
	middle:SetPoint("TOPLEFT", column, "TOPLEFT", 0, -head.height)
	middle:SetPoint("BOTTOMRIGHT", column, "BOTTOMRIGHT", 0, 0)

	local function makeRow(b)
		J.CreateOpeningRow(b, { mark = EXOTIC_ICON })
		b:SetScript("OnClick", function (self)
			local r = self.row
			if not r or r.wait then return end
			if r.place then J.Step(openPlace, r) return end
			if r.kind then
				local kept = state.query and state.found or state.open
				kept[r.kind] = not r.open
				renderList()
				return
			end
			-- The first click on a look shows it with its places, the next puts them away.
			if r.look then
				local open = not (state.look == r.look and state.spread[r.look.id])
				state.spread[r.look.id] = open or nil
				if open then loadPlaces(r.look) end
				J.Step(choose, r)
				renderList()
				return
			end
			J.Step(choose, r)
		end)
		b:SetScript("OnEnter", function (self)
			local r = self.row
			if not r or r.wait then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			local w = r.place
			if w then
				GameTooltip:SetText(w.name, 1, 1, 1)
				GameTooltip:AddLine(w.place .. (w.count and ", " .. w.count .. (w.count == 1 and " place" or " places") or ""), 0.75, 0.75, 0.75)
				if w.how then GameTooltip:AddLine(w.how, 0.85, 0.85, 1, true) end
				if J.StageLocked(w.era) then GameTooltip:AddLine(J.LockLine(w.era), 1, 0.4, 0.3, true) end
				if w.at then GameTooltip:AddLine(w.inside and "Click to open its page" or "Click to reveal in map", 0.5, 0.9, 0.5) end
				GameTooltip:Show()
				return
			end
			GameTooltip:SetText(r.name or r.look.name, 1, 1, 1)
			if addMarks(GameTooltip, r.scarce, r.exotic) then GameTooltip:Show() else GameTooltip:Hide() end
		end)
		b:SetScript("OnLeave", function () GameTooltip:Hide() end)
	end

	-- right: the picked one

	local pane = J.CreateShowcase(body, {
		mark = EXOTIC_ICON,
		marks = function (tip, o) return addMarks(tip, o.scarce, o.mark) end,
		-- Every pet with the look, since the line has room for one.
		facts = function (tip, o)
			if not o.owners or #o.owners == 0 then return end
			tip:SetText("Collected", 0.4, 1, 0.4)
			for _, owner in ipairs(o.owners) do tip:AddLine(owner.pet .. ", " .. owner.name .. "'s", 1, 1, 1) end
		end,
	})
	local right = pane.frame
	right:SetPoint("TOPLEFT", column, "TOPRIGHT", 6, 0)
	right:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, 0)

	-----------------------------------------
	-- drawing

	local function inTree(tree, id)
		for _, row in ipairs(tree) do if row.id == id or row.children and inTree(row.children, id) then return true end end
		return false
	end

	renderRail = function (reveal)
		local tree = {}
		local view = J.ViewFor(KEY)
		local passing = J.FilterEntries(P.looks and P.looks.list or {}, KEY, nil, view)
		-- The row of a category, nil when the view and the Filter leave nothing in it; its bar counts the view.
		local function row(id, name, icon, tip, children)
			local test, here = categoryTest(id), false
			for _, e in ipairs(passing) do if test(e) then here = true break end end
			local done, total = countLooks(view, test)
			if not here or total == 0 and id:sub(1, 4) ~= "gone" then return nil end
			return { id = id, name = name, icon = icon, done = done, total = total, tip = tip, children = children }
		end
		-- The families in what test lists, each with the id prefix .. family.
		local function familyRows(out, prefix, test)
			local last
			for _, e in ipairs(P.looks and P.looks.list or {}) do
				if e.family ~= last and (not test or test(e)) then
					last = e.family
					local f = family(last)
					table.insert(out, row(prefix .. last, f.name, f.icon, f.tree and J.PET_TALENTS[f.tree].name or nil))
				end
			end
			return out
		end
		local by = order().key
		if by == "expansion" then
			for _, x in ipairs(J.EXPANSIONS) do
				local id = "x" .. x.stage
				table.insert(tree, row(id, x.name, x.icon, "By the progression stage that opens it here.", familyRows({}, id .. ":", categoryTest(id))))
			end
			table.insert(tree, row("none", "No Known Place", "Interface\\Icons\\INV_Misc_QuestionMark", "Looks your pets have that no beast in the world has."))
		else
			for _, g in ipairs(GROUPS) do
				local id = "g" .. g.tree
				table.insert(tree, row(id, J.PET_TALENTS[g.tree].name, g.icon, nil, familyRows({}, "f", categoryTest(id))))
			end
		end
		table.insert(tree, row("gone", "Unobtainable", "Interface\\Icons\\INV_Misc_Bone_Skull_02", "Looks that nobody can have on this server: never released, or only on creatures that can't be tamed. They count in no total.", familyRows({}, "gone:", categoryTest("gone"))))
		if P.looks and not inTree(tree, picked()) then
			local first = J.FirstCategory(tree)
			state.picks[by], reveal = first and first.id or "", true
		end
		rail:Set(tree, not state.query and picked() or nil, reveal)
	end

	-- By when it was tamed: without kinds, by the newest pet with a look; looks without one come last. By family backwards: kind by kind, each with its rows after it.
	local function byAge(rows)
		local sort = J.CollectionSort(KEY)
		if not sort then return rows end
		if sort == "za" then
			local parts, out = {}, {}
			for _, r in ipairs(rows) do
				if not r.indent or #parts == 0 then table.insert(parts, {}) end
				table.insert(parts[#parts], r)
			end
			for i = #parts, 1, -1 do for _, r in ipairs(parts[i]) do table.insert(out, r) end end
			return out
		end
		local place, ages = {}, lookAges()
		for i, r in ipairs(rows) do place[r] = i end
		local function age(r) return ages[r.look.id] end
		return J.SortByDate(rows, sort, function (r) return age(r) ~= nil end, age, function (a, b) return place[a] < place[b] end)
	end

	local function levelOf(w)
		return (w.low == w.high and w.low or w.low .. "-" .. w.high) .. ((w.rank == 2 or w.rank == 4) and " rare" or "") .. ((w.rank == 1 or w.rank == 2) and " elite" or "")
	end

	local function buildRows()
		local out = {}
		local list, test, view = {}, state.query and searchTest(state.query) or categoryTest(picked()), J.ViewFor(KEY)
		for _, e in ipairs(P.looks and P.looks.list or {}) do if test(e) then table.insert(list, e) end end
		local function lookRow(e, name, indent)
			return { look = e, name = e.name, label = name, indent = indent, gray = e.gone ~= nil, scarce = e.scarce, exotic = e.exotic, done = collected(e, view) }
		end
		list = J.FilterEntries(list, KEY, nil, view)
		if J.CollectionDated(KEY) then
			for _, e in ipairs(list) do table.insert(out, lookRow(e, e.name)) end
			return out
		end
		local only = true
		for _, e in ipairs(list) do only = only and e.kind == list[1].kind end
		local last
		for _, e in ipairs(list) do
			if not last or last.kind ~= e.kind then
				local done, total = countLooks(view, function (x) return x.kind == e.kind and test(x) end)
				local open
				if state.query then open = state.found[e.kind] else open = state.open[e.kind] end
				-- A search opens what it finds, and a kind with the list to itself is open from the start.
				if open == nil then open = only or state.query ~= nil end
				last = { kind = e.kind, name = e.kindName, label = e.kindName, family = e.family, gray = total == 0, open = open, scarce = P.looks.kinds[e.kind], exotic = true, locked = true, count = total > 0 and done .. "/" .. total or "", full = total > 0 and done == total, looks = {} }
				table.insert(out, last)
			end
			last.looks[e] = true
			last.exotic = last.exotic and e.exotic
			last.locked = last.locked and J.StageLocked(e.era) and not collected(e, view)
			if last.open then table.insert(out, lookRow(e, e.color, true)) end
		end
		return out
	end

	-- The rows with the places of each look that is open, last because a sort moves a look with them.
	local function withPlaces(rows)
		local out = {}
		for _, r in ipairs(rows) do
			table.insert(out, r)
			if r.look and state.spread[r.look.id] then
				r.open = true
				local known = state.places[r.look.id] or {}
				for _, w in ipairs(known.list or {}) do table.insert(out, { place = w, of = r.look }) end
				if not known.list then
					table.insert(out, { wait = known.failed and "Its places couldn't be loaded." or "Loading..." })
				elseif #known.list == 0 then
					table.insert(out, { wait = r.look.gone or "Nothing in the world has this look." })
				end
			end
		end
		return out
	end

	local function drawList()
		if not list then return end
		local count, offset = list.Begin()
		local view = J.ViewFor(KEY)
		for i = 1, count do
			local b = list.rows[i]
			local r = state.rows[offset + i]
			b.row = r
			setShown(b, r ~= nil)
			if r then
				local e, w = r.look, r.place
				if w then
					b:Fill({ cell = w.name, side = levelOf(w), sub = w.place .. (w.how and "  |cffc0c0c0" .. w.how .. "|r" or "") .. (J.StageLocked(w.era) and "  |cffff6655(stage " .. w.era .. ")|r" or "") })
				elseif r.wait then
					b:Fill({ cell = r.wait })
				else
					-- A closed kind stands for the picked look inside it.
					b:Fill({ label = r.label, icon = family(e and e.family or r.family).icon, level = r.indent and 1 or 0, open = r.open, side = r.count, gray = r.gray, color = r.gray and { 0.6, 0.6, 0.6 } or r.kind and { 1, 0.82, 0 } or nil, done = r.done, full = r.full, scarce = r.scarce, mark = r.exotic,
						locked = e and J.StageLocked(e.era) and not r.done or r.kind and r.locked, picked = e and e == state.look or r.kind and not r.open and state.look ~= nil and r.looks[state.look] })
				end
			end
		end
		local message
		if not P.looks then message = "Loading..."
		elseif #state.rows == 0 then message = #P.looks.list > 0 and (state.query and "Nothing matches the search, the filter, and the view." or "Nothing here matches the filter or the view.") or "The server sent no looks." end
		list.Update(#state.rows, message)
		local done, total = countLooks(view, state.query and searchTest(state.query) or categoryTest(picked()))
		head.Set("Collected", done, total)
	end
	list = J.CreateList(middle, J.OPENING_ROW, makeRow, drawList)
	-- Scrolls to what is picked.
	reveal = function ()
		if state.look and not state.open[state.look.kind] then
			state.open[state.look.kind] = true
			renderList()
		end
		for i, r in ipairs(state.rows) do if r.look and r.look == state.look then list.Reveal(i, #state.rows) return end end
	end

	renderList = function (top)
		if top then list.Top() end
		state.rows = withPlaces(byAge(buildRows()))
		drawList()
	end

	local function drawLook(e)
		local view = J.ViewFor(KEY)
		local parts = { family(e.family).name }
		if e.exotic then table.insert(parts, "exotic, needs Beast Mastery") end
		local first, more = e.owners[1], #e.owners - 1
		table.insert(parts, first and "|cff66ff66Collected: " .. first.pet .. ", " .. first.name .. "'s" .. (more > 0 and " and " .. more .. " more" or "") .. "|r" or e.gone and "|cffff5555Unobtainable. " .. e.gone .. "|r" or "|cffff6666Not collected yet|r")
		if J.StageLocked(e.era) then table.insert(parts, J.StageTag(e.era)) end
		pane.Set({ id = e.id, name = e.name, icon = family(e.family).icon, scarce = e.scarce, mark = e.exotic, facts = parts, owners = e.owners }, e.creature, J.StageLocked(e.era) and not collected(e, view))
	end

	renderDetail = function ()
		if state.look then drawLook(state.look) return end
		pane.Set(nil)
	end

	choose = function (row)
		state.look = row.look
		drawList()
		renderDetail()
	end

	loadPlaces = function (e)
		local known = state.places[e.id]
		if known and not known.failed then return end
		local asked = {}
		state.places[e.id] = asked
		J.Request("STBW", { tostring(e.id) }, function (result)
			if state.places[e.id] ~= asked then return end
			if result then asked.list = {} else asked.failed = true end
			for _, r in ipairs(result and result.rows or {}) do
				if r[1] == "C" then
					local at = num(r[11])
					table.insert(asked.list, { index = num(r[2]), low = num(r[4]), high = num(r[5]), rank = num(r[6]), era = num(r[7]), name = text(r[8]), place = text(r[9]), inside = num(r[10]) == 1, at = at > 0 and at or nil, count = r[12] and num(r[12]), how = J.NonEmpty(text(r[13])) })
				end
			end
			if panel:IsVisible() then renderList() end
		end)
	end

	-- A click on a place: its ground on Exploration, or the page of the dungeon or raid it is in.
	openPlace = function (r)
		local e, w = r.of, r.place
		if not w.at then return end
		if state.look ~= e then choose({ look = e }) end
		if w.inside then J.OpenInstance(w.at) return end
		local asked = {}
		state.asked = asked
		-- Gone elsewhere meanwhile, or another place clicked: nothing opens.
		J.OpenGround("STBP", { tostring(e.id), tostring(w.index) }, { zone = w.at, name = w.name, label = w.name .. ", level " .. levelOf(w), place = w.place, wanted = function () return state.asked == asked and panel:IsVisible() end })
	end

	-- The first look of the list, when none is picked.
	local function pickFirst()
		if state.look then return end
		for _, r in ipairs(state.rows) do
			if r.look then choose(r) return end
			-- A closed kind shows its first look.
			if r.kind and not r.open then
				for _, e in ipairs(P.looks.list) do if r.looks[e] then choose({ look = e }) return end end
			end
		end
	end

	renderAll = function ()
		if not shell.Ready() then return end
		shell.Show()
		views:Set({ { "mine", "Stables" }, { "looks", "Bestiary" } }, "looks")
		if P.looks then report() end
		renderRail(true)
		renderList(true)
		pickFirst()
		renderDetail()
	end

	-- Asks for both lists again. keep: only the pets moved, the page stays where it is.
	refresh = function (keep)
		P.Load(function (m) if m and panel:IsVisible() then renderList() end end)
		P.LoadLooks(function (l)
			if not l then return end
			state.look = state.look and l.byId[state.look.id] or nil
			report()
			if not panel:IsVisible() then return end
			renderRail()
			renderList(not keep)
			pickFirst()
			renderDetail()
		end)
	end

	function panel.Render()
		renderAll()
		if J.serverReady then refresh(true) end
	end

	J.On("READY", function () if panel:IsVisible() then panel.Render() end end)
	J.On("MASTER_VIEW", function ()
		if panel:IsVisible() then renderAll() end
	end)
	J.On("FILTER_CHANGED", function (scope) if scope == KEY and panel:IsVisible() then renderRail() renderList(true) end end)
	J.On("COLLECTION_PINS", function (key) if key == KEY and panel:IsVisible() then renderRail() renderList() renderDetail() end end)
	J.On("COLLECTION_SORT", function (key) if key == KEY and panel:IsVisible() then renderList(true) end end)
	J.On("START_OVER", function ()
		state.picks, state.open, state.found, state.spread, state.query, state.look = {}, {}, {}, {}, nil, nil
	end)
	J.On("CACHE_RESET", function ()
		state.look, state.spread, state.places = nil, {}, {}
	end)

	-- A pet tamed or given up while the page is open.
	local events = CreateFrame("Frame", nil, panel)
	events:RegisterEvent("UNIT_PET")
	events:SetScript("OnEvent", function (_, _, unit)
		if unit ~= "player" then return end
		J.Debounce("stable", 1, function () if panel:IsVisible() and J.serverReady then refresh(true) end end)
	end)

	J.RegisterPlace(KEY, {
		get = function () return { order = order().key, category = picked(), id = state.look and state.look.id, name = state.look and state.look.name } end,
		same = function (a, b) return a.id == b.id and (a.order ~= b.order or a.category == b.category) end,
		set = function (p)
			clearSearch()
			local look = P.looks and P.looks.byId[p.id]
			-- The order is the player's choice: in another one a look is shown in its own category there.
			if p.order == order().key then state.picks[p.order] = p.category elseif look then state.picks[order().key] = rowOfLook(look) end
			state.look = look
			renderAll()
			if look then choose({ look = look }) reveal() end
		end,
	})

	renderAll()
end

Journal.TofuTab(KEY, {
	enabled = true,
	icon = "Interface\\Icons\\Ability_Hunter_BeastTaming",
	build = build,
	onShow = function (p) if p.Render then p.Render() end end,
})

-- The stock stable window keeps working for its own slots, and has a button that opens this page.
local stock = CreateFrame("Frame")
stock:RegisterEvent("PET_STABLE_SHOW")
stock:SetScript("OnEvent", function (self)
	if self.button or not PetStableFrame then return end
	self.button = J.CreateButton(PetStableFrame, "Journal", 70, 20)
	self.button:SetPoint("TOPRIGHT", PetStableFrame, "TOPRIGHT", -46, -46)
	self.button:SetFrameLevel(PetStableFrame:GetFrameLevel() + 5)
	self.button:SetScript("OnClick", function ()
		P.OpenStables()
	end)
	J.SetTooltip(self.button, "Every pet you have, in the Journal: any number of them, with their talents.")
end)

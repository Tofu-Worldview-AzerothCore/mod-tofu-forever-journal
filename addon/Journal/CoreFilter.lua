-- The Journal's core: the one Filter system. Split from Widgets.lua by purpose; the list of core files is in claude/cj/core.md, What core owns.

local J = Journal

-- Filters: the Filter button in the title bar (Frame.lua) is in the same spot on every sub-tab, and each sub-tab gives it its own categories (Chris, 2026-12-23). An entry is hidden when any category it belongs to is unticked. The view decides whose entries are listed, so no category is about faction, race, or class. A category:
--   { key, text, test = function (entry, view), section = "Progress", default = false, any = true, when = function (), tip = text }
--   section: the gold title it stands under. default = false: it starts unticked. when: false leaves it out of the menu and of the test. tip: more for its hover.
--   any: for what an entry can be several of (sources). An entry in at least one of the section's categories shows while one of those is ticked; an entry in none of them always shows.
-- scope is the sub-tab's key; choices last until the Journal closes (JournalCharDB.filters[scope][key]; CoreReset.lua).
--   J.UseFilter(key, options)        gives sub-tab key its Filter menu, once, when its file loads or its page is built. Without it the button is grayed there. options: a list of categories, or of lists of them, mostly from the library below; the menu shows them in the order of J.FILTER_SECTIONS, whatever order they come in
--   J.Filters                        the library: what more than one page filters by, worded and tested once (further down)
--   J.AddFilter(key, options)        more options for it
--   J.FilterOf(key)                  those categories, or nil
--   J.FilterCategories(extra, omit)  J.FILTERS (doneHere, doneAccount, notDone, locked) plus the extra categories, without the keys in omit (a set)
--   J.FilterEntries(list, scope, cats, view)   the entries that pass; with a view, only the entries in it, done as that view counts them. cats: the registered ones when nil, else J.FILTERS
--   J.FilterTest(scope, cats)        function (entry, view) -> whether it passes, for a page that walks its own list; make a new one for each draw
--   J.FilterShown(scope, key), J.SetFilterShown(scope, key, on)   one category; setting fires FILTER_CHANGED (scope, key, on)
--   J.ShowAll(scope, cats), J.ResetFilters(scope, cats), J.ShowOnly(scope, key, cats)   every category ticked; each back to its default; only this one of its section. Each fires FILTER_CHANGED (scope) once
--   J.FiltersChanged(scope, cats)    the categories that are not at their default

-- Done for a filter: in the view, or anywhere on the account without one.
local function doneFor(e, view)
	if view then return J.DoneIn(e, view) end
	return J.DoneOnAccount(e) and true or false
end

local filterDefaults = {} -- [scope][key] = false for the categories that start unticked
local registeredFilters = {}

-- The sections of the menu, from the top, on every page. One that isn't here comes after them, in the page's order.
J.FILTER_SECTIONS = { "Progress", "Availability", "Status", "Mount type", "Type", "Kind", "Source" }
local SECTION_ORDER = {}
for i, name in ipairs(J.FILTER_SECTIONS) do SECTION_ORDER[name] = i end

local function registerFilter(key, cats)
	registeredFilters[key] = cats
	filterDefaults[key] = {}
	for _, c in ipairs(cats) do if c.default == false then filterDefaults[key][c.key] = false end end
	if J.UpdateFilterButton then J.UpdateFilterButton() end
end

function J.UseFilter(key, options)
	local cats, places = {}, {}
	for _, o in ipairs(options) do
		if o.key then table.insert(cats, o) else for _, c in ipairs(o) do table.insert(cats, c) end end
	end
	for i, c in ipairs(cats) do
		c.section = c.section or "Progress"
		places[c] = i
	end
	table.sort(cats, function (a, b)
		local x, y = SECTION_ORDER[a.section] or 99, SECTION_ORDER[b.section] or 99
		if x ~= y then return x < y end
		return places[a] < places[b]
	end)
	registerFilter(key, cats)
end
J.RegisterFilter = J.UseFilter -- the old name, for the pages WAITING in tools/shared_parts_test.py

-- More options for a page that has some.
function J.AddFilter(key, options)
	J.UseFilter(key, { registeredFilters[key] or {}, options })
end

-- The library. is(entry, view) is whether the entry is done, in the page's own sense; changes replaces fields of a category (its key above all, under which the player's choice is kept).
local function hasProgression() return J.Has(J.HELLO_PROGRESSION) end
local function with(category, changes)
	for k, v in pairs(changes or {}) do category[k] = v end
	return category
end

J.Filters = {}

-- Done and not done, in the page's words: J.Filters.Progress(is, { "killed", "Killed" }, { "notKilled", "Not killed" }). started, for what can be half done: { "started", "Started", test }.
function J.Filters.Progress(is, done, missing, started)
	local out = { { key = done[1], text = done[2], section = "Progress", test = is } }
	if started then
		table.insert(out, { key = started[1], text = started[2], section = "Progress", test = started[3] })
		table.insert(out, { key = missing[1], text = missing[2], section = "Progress", test = function (e, view) return not is(e, view) and not started[3](e, view) and not (started.locked and J.StageLocked(e.era)) end })
	else
		table.insert(out, { key = missing[1], text = missing[2], section = "Progress", test = function (e, view) return not is(e, view) end })
	end
	return out
end

-- What the character's stage hasn't opened and nobody of the view has done. Ticked by default: locked things always show, with a padlock, until the player hides them.
function J.Filters.Locked(is, changes)
	return with({ key = "locked", section = "Availability", text = "Locked by a later stage", when = hasProgression, test = function (e, view) return J.StageLocked(e.era) and not is(e, view) end }, changes)
end

-- What nothing gives from a stage on (e.ends): still to come for this character, or past. Collected things are in neither, nor is what can still be finished after that stage (e.partEnds).
function J.Filters.Leaves(is)
	local function at(state) return function (e, view) return J.LeaveState(e.ends, is(e, view), e.partEnds) == state end end
	return {
		{ key = "leaves", section = "Availability", text = "Leaves at a later stage", when = hasProgression, test = at("leaves") },
		{ key = "passed", section = "Availability", text = "Gone since an earlier stage", when = hasProgression, test = at("gone") },
	}
end

-- What nobody can get or do on this realm. The same entry on every page that lists such things, shown until the player unticks it (Chris, 2026-12-28); what is had always shows, and none of it counts in a total.
function J.Filters.Unobtainable(is, isGone, changes)
	return with({ key = "unobtainable", section = "Availability", text = "Unobtainable", tip = "What nobody can get or do on this realm: never released, turned off, or with nothing that gives it. It counts in no total.", test = function (e, view) return isGone(e) and not is(e, view) end }, changes)
end

-- Who did it: this character, another one, or nobody.
function J.Filters.ByWhom()
	return J.Filters.Choices("Progress", {
		{ "doneHere", "Done by this character", function (e) return e.doneHere and true or false end },
		{ "doneAccount", "Done on another character", function (e, view) return not e.doneHere and (view and J.DoneIn(e, view) or not view and e.first ~= nil) end },
		{ "notDone", "Not done", function (e, view) return not doneFor(e, view) end },
	})
end

-- A section with a check for each choice: { { key, text, test, when, tip }, ... }. any: an entry can be several of them (sources, kinds), and shows while one is ticked.
function J.Filters.Choices(section, choices, any)
	local out = {}
	for _, c in ipairs(choices) do table.insert(out, { key = c[1], text = c[2], test = c[3], when = c[4], tip = c[5], section = section, any = any }) end
	return out
end

function J.FilterOf(key)
	return registeredFilters[key]
end

local function filterDefault(scope, key)
	return not (filterDefaults[scope] and filterDefaults[scope][key] == false)
end

function J.FilterShown(scope, key)
	local f = JournalCharDB and JournalCharDB.filters and JournalCharDB.filters[scope]
	if f and f[key] ~= nil then return f[key] end
	-- the old setting of the locked filter
	if key == "locked" and JournalCharDB and JournalCharDB.hideLocked and JournalCharDB.hideLocked[scope] then return false end
	return filterDefault(scope, key)
end

-- Saves one choice without telling anyone; only a choice that isn't the default is kept.
local function saveFilter(scope, key, on)
	JournalCharDB.filters = JournalCharDB.filters or {}
	JournalCharDB.filters[scope] = JournalCharDB.filters[scope] or {}
	on = on and true or false
	if on == filterDefault(scope, key) then JournalCharDB.filters[scope][key] = nil else JournalCharDB.filters[scope][key] = on end
	if key == "locked" and JournalCharDB.hideLocked then JournalCharDB.hideLocked[scope] = nil end
end

function J.SetFilterShown(scope, key, on)
	if not JournalCharDB then return end
	saveFilter(scope, key, on)
	J.Fire("FILTER_CHANGED", scope, key, on and true or false)
	if key == "locked" then J.Fire("HIDE_LOCKED", scope, not on) end
end

function J.HideLocked(scope)
	return not J.FilterShown(scope, "locked")
end

function J.SetHideLocked(scope, on)
	J.SetFilterShown(scope, "locked", not on)
end

function J.HideLockedMenuItem(scope, onChange)
	return { text = "Hide locked by progression", checked = J.HideLocked(scope), keepShownOnClick = true, isNotRadio = true,
		func = function ()
			J.SetHideLocked(scope, not J.HideLocked(scope))
			if onChange then onChange() end
		end }
end

function J.CreateHideLockedCheck(parent, scope, onChange)
	local cb = J.CreateCheck(parent, "Hide locked")
	cb:SetChecked(J.HideLocked(scope))
	cb:SetScript("OnClick", function (self)
		J.SetHideLocked(scope, self:GetChecked() and true or false)
		if onChange then onChange() end
	end)
	J.SetTooltip(cb, "Hides what your progression has not reached yet. Off: it shows, locked.")
	return cb
end

function J.FilterLocked(list, scope, isLocked)
	if not J.HideLocked(scope) then return list end
	isLocked = isLocked or function (e) return J.StageLocked(e and e.era) end
	local out = {}
	for _, e in ipairs(list) do if not isLocked(e) then table.insert(out, e) end end
	return out
end

J.FILTERS = J.Filters.ByWhom()
table.insert(J.FILTERS, J.Filters.Locked(doneFor))

function J.FilterCategories(extra, omit)
	local out = {}
	for _, c in ipairs(J.FILTERS) do if not (omit and omit[c.key]) then table.insert(out, c) end end
	for _, c in ipairs(extra or {}) do table.insert(out, c) end
	return out
end

local function catsOf(scope, cats)
	return cats or registeredFilters[scope] or J.FILTERS
end

local function applies(c)
	return not c.when or c.when() and true or false
end

-- Several choices at once, and one FILTER_CHANGED for all of them. pick(category): on, off, or nil to leave it.
local function setMany(scope, cats, pick)
	if not JournalCharDB then return end
	local changed, locked = false, nil
	for _, c in ipairs(cats) do
		local on = pick(c)
		if on ~= nil and on ~= J.FilterShown(scope, c.key) then
			saveFilter(scope, c.key, on)
			changed = true
			if c.key == "locked" then locked = not on end
		end
	end
	if not changed then return end
	J.Fire("FILTER_CHANGED", scope)
	if locked ~= nil then J.Fire("HIDE_LOCKED", scope, locked) end
end

function J.ShowAll(scope, cats)
	setMany(scope, catsOf(scope, cats), function () return true end)
end

function J.ResetFilters(scope, cats)
	setMany(scope, catsOf(scope, cats), function (c) return c.default ~= false end)
end

function J.ShowOnly(scope, key, cats)
	cats = catsOf(scope, cats)
	local section
	for _, c in ipairs(cats) do if c.key == key then section = c.section or "" end end
	setMany(scope, cats, function (c)
		if (c.section or "") ~= section or not applies(c) then return nil end
		return c.key == key
	end)
end

function J.FiltersChanged(scope, cats)
	local out = {}
	for _, c in ipairs(catsOf(scope, cats)) do
		if applies(c) and J.FilterShown(scope, c.key) ~= (c.default ~= false) then table.insert(out, c) end
	end
	return out
end

function J.FilterTest(scope, cats)
	local hidden, groups, bySection = {}, {}, {}
	for _, c in ipairs(catsOf(scope, cats)) do
		if applies(c) then
			local on = J.FilterShown(scope, c.key)
			if c.any then
				local name = c.section or ""
				if not bySection[name] then
					bySection[name] = { cats = {}, off = false }
					table.insert(groups, bySection[name])
				end
				table.insert(bySection[name].cats, { test = c.test, on = on })
				if not on then bySection[name].off = true end
			elseif not on then
				table.insert(hidden, c)
			end
		end
	end
	return function (e, view)
		for _, c in ipairs(hidden) do if c.test(e, view) then return false end end
		for _, g in ipairs(groups) do
			if g.off then
				local member, shown = false, false
				for _, c in ipairs(g.cats) do
					if c.test(e, view) then
						member = true
						if c.on then shown = true break end
					end
				end
				if member and not shown then return false end
			end
		end
		return true
	end
end

function J.FilterEntries(list, scope, cats, view)
	local passes = J.FilterTest(scope, cats)
	local out = {}
	for _, e in ipairs(list) do
		if (not view or J.InView(e, view)) and passes(e, view) then table.insert(out, e) end
	end
	return out
end

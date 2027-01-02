-- /jlinks: asks the server for the sources of everything a page lists them for, builds the same rows the pages draw (CoreSources.lua), and notes every row and Source button that a click does nothing on (Chris, 2027-01-02).
--   /jlinks          starts, or goes on where it stopped; it also goes on by itself after a login
--   /jlinks stop     pauses
--   /jlinks status   how far it is and what it found
--   /jlinks clear    forgets everything, to start over
-- What it finds is kept in JournalDB.linkAudit, which the game writes to disk at a logout or /reload. Not covered: the sources under a quest's starting item (Quests) and under a quest's items (Reputations), whose lists are only known a quest at a time.

local J = Journal

local PACE = 0.8   -- seconds between two things: the server gives each character 4 requests' worth a second, and a sources request costs 2
local PATIENCE = 20 -- seconds without an answer before going on
local EVERY = 200  -- things between two progress lines

local queue, at, running, turn = nil, 0, false, 0
local seen = {}

local function store()
	JournalDB.linkAudit = JournalDB.linkAudit or { done = {}, bad = {}, checked = 0 }
	return JournalDB.linkAudit
end

-----------------------------------------
-- what to check

local function add(page, letter, id, kind)
	id = tonumber(id)
	if not id or id <= 0 or seen[letter .. id] then return end
	seen[letter .. id] = true
	table.insert(queue, { page = page, letter = letter, id = id, kind = kind })
end

local function fields(text)
	local out = {}
	for part in text:gmatch("[^,]+") do table.insert(out, part) end
	return out
end

-- Each step lists what one page has and calls done(); false or an error is said, so that a page never goes missing without a word.
local function compendium(done)
	J.AskServer("CMPI", nil, function (result)
		for _, r in ipairs(result and result.rows or {}) do
			local f = fields(r[1])
			if f[1] == "I" then add("Compendium", "I", f[2]) end
		end
		done(result)
	end, true)
end

local function professions(done)
	J.AskServer("PROF", nil, function (result)
		local skills = {}
		for _, r in ipairs(result and result.rows or {}) do if r[1] == "S" then table.insert(skills, tostring(r[2])) end end
		local i = 0
		local function nextSkill()
			i = i + 1
			if not skills[i] then done(result) return end
			J.AskServer("PROFL", { skills[i] }, function (list)
				for _, r in ipairs(list and list.rows or {}) do
					if r[1] == "R" then add("Professions", "S", r[2]) elseif r[1] == "O" then add("Professions", "I", r[2]) end
				end
				if not list then J.Print("link audit: couldn't list the recipes of profession " .. skills[i] .. ".") end
				J.After(PACE, nextSkill)
			end)
		end
		nextSkill()
	end)
end

local function library(done)
	J.LoadShelves(function (all)
		for _, b in ipairs(all and all.leaves or {}) do add("Library", "I", b.item) end
		done(all)
	end)
end

local function collection(kind)
	return function (done)
		J.LoadCatalog(kind, function (catalog)
			for _, e in ipairs(catalog and catalog.list or {}) do
				if not e.extra then add(J.KINDS[kind].name, J.KINDS[kind].letter, e.id, kind) end
			end
			done(catalog)
		end)
	end
end

local function gear(done)
	J.LoadGearCatalog(function (catalog)
		local cards, i = catalog and catalog.cards or {}, 0
		local function nextCards()
			if i >= #cards then done(catalog) return end
			local ids = {}
			while #ids < 16 and i < #cards do
				i = i + 1
				table.insert(ids, tostring(cards[i].id))
			end
			J.AskServer("GEARC", { table.concat(ids, ".") }, function (result)
				for _, r in ipairs(result and result.rows or {}) do if r[1] == "P" then add("Gear Vault", "I", r[4]) end end
				if not result then J.Print("link audit: couldn't list " .. #ids .. " Gear Vault cards.") end
				J.After(PACE, nextCards)
			end)
		end
		nextCards()
	end)
end

-- Wardrobe last: it is by far the longest.
local function steps()
	local out, kinds = { { "Compendium", compendium }, { "Professions", professions }, { "Library", library } }, {}
	for kind in pairs(J.KINDS) do if kind ~= "appearance" then table.insert(kinds, kind) end end
	table.sort(kinds)
	table.insert(kinds, J.KINDS.appearance and "appearance" or nil)
	for _, kind in ipairs(kinds) do
		if kind == "appearance" then table.insert(out, { "Gear Vault", gear }) end
		table.insert(out, { J.KINDS[kind].name, collection(kind) })
	end
	return out
end

-----------------------------------------
-- checking one

local function note(reason, job, what, zones)
	local a = store()
	a.bad[reason] = a.bad[reason] or {}
	table.insert(a.bad[reason], job.page .. "|" .. job.letter .. job.id .. "|" .. (what or "") .. (zones and "|zones " .. zones or ""))
end

-- Why a click does nothing on this row, and the zones that go with it.
local function why(row)
	local s = row.source
	if not s then return row.zone and "a vein, herb, or school in a zone without a map" or "a vein, herb, or school with no place and no dungeon page", row.zone end
	if s.zones and s.zones[1] then
		local ids = {}
		for _, p in ipairs(s.zones) do table.insert(ids, p.zone) end
		return "no zone it is in has a map", table.concat(ids, ".")
	end
	return "no place on an open map and no dungeon page (kind " .. s.kind .. ")"
end

-- The rows of what a container (box) or an entry comes from; boxes met on the way are queued like everything else.
local function checkRows(job, groups)
	for _, g in ipairs(groups) do
		for _, row in ipairs(g.rows) do
			if row.box then
				if row.box.lost then
					note("a container with no known source", job, row.text)
				else
					add(job.page, "I", row.box.item)
				end
			elseif not row.click then
				local reason, zones = why(row)
				note(reason, job, row.source and row.source.name ~= "" and row.source.name or row.text, zones)
			end
		end
	end
end

-- A Collections page with a Source button: something gives the entry, but the button has nowhere to go. A container is left to its own rows.
local function checkButton(job, list)
	local placed = false
	for _, s in ipairs(list) do
		if s.kind == "I" and not s.lost then return end
		placed = placed or not (s.kind == "S" or s.kind == "B" or s.kind == "H" or s.kind == "R" or s.kind == "N" or s.kind == "+")
	end
	if placed and not J.LikeliestSource(list, job.letter, job.id) then note("the Source button does nothing", job, list[1].name) end
end

local function summary()
	local a, total = store(), 0
	local reasons = {}
	for reason, list in pairs(a.bad) do
		total = total + #list
		table.insert(reasons, { reason, #list })
	end
	table.sort(reasons, function (x, y) return x[2] > y[2] end)
	J.Print("link audit: " .. J.Number(a.checked) .. " things checked, " .. J.Number(total) .. " dead links." .. (queue and " " .. J.Number(#queue - at) .. " to go." or ""))
	for _, r in ipairs(reasons) do J.Print("  " .. J.Number(r[2]) .. ": " .. r[1]) end
end

local function step(mine)
	if not running or mine ~= turn then return end
	at = at + 1
	local job = queue[at]
	if not job then
		at, running, store().running = at - 1, false, nil
		summary()
		local missed = 0
		for _, j in ipairs(queue) do if not store().done[j.letter .. j.id] then missed = missed + 1 end end
		if missed > 0 then J.Print("link audit: " .. J.Number(missed) .. " things got no answer from the server and are NOT checked. /jlinks asks for them again.") end
		J.Print("link audit done. /reload writes it to disk.")
		return
	end
	local a, key = store(), job.letter .. job.id
	if a.done[key] and a.done[key] ~= 2 then return step(mine) end
	local answered = false
	local function go()
		if at % EVERY == 0 then J.Print("link audit: " .. J.Number(at) .. " / " .. J.Number(#queue) .. " (" .. job.page .. ")") end
		J.After(PACE, function () step(mine) end)
	end
	J.LoadSourcesNear(job.letter, job.id, function (list)
		if answered or mine ~= turn then return end -- it calls again once a container's origin is known
		answered = true
		if list then
			local groups = J.GroupSources(list, job.letter, job.id)
			-- A thing checked before a pause is only opened again for the containers in it.
			if a.done[key] == 2 then
				for _, g in ipairs(groups) do for _, row in ipairs(g.rows) do if row.box and not row.box.lost then add(job.page, "I", row.box.item) end end end
			else
				checkRows(job, groups)
				if job.kind then checkButton(job, list) end
				a.checked = a.checked + 1
			end
			a.done[key] = 1
			for _, s in ipairs(list) do if s.kind == "I" and not s.lost then a.done[key] = 2 end end
		end
		go()
	end)
	J.After(PATIENCE, function ()
		if answered or mine ~= turn then return end
		answered = true
		go()
	end)
end

-----------------------------------------
-- the command

local function start()
	if running then J.Print("link audit is running. /jlinks status says how far it is.") return end
	if J.ServerStatus() or not J.Has(J.HELLO_COLLECTIONS) then J.Print("link audit needs the server's Journal.") return end
	turn = turn + 1
	local mine, list, i = turn, steps(), 0
	running, store().running = true, true
	queue, at, seen = {}, 0, {}
	J.Print("link audit: listing what every page has...")
	J.LoadCollectionLinks(function ()
		local function nextStep()
			if mine ~= turn or not running then return end
			i = i + 1
			local s = list[i]
			if not s then
				J.Print("link audit: " .. J.Number(#queue) .. " things to check, plus what containers among them lead to, about " .. J.Duration(#queue * (PACE + 0.2)) .. " in all. It goes on in the background.")
				step(mine)
				return
			end
			local before = #queue
			s[2](function (ok)
				if mine ~= turn then return end
				J.Print("link audit: " .. s[1] .. (ok and ", " .. J.Number(#queue - before) .. " things." or " couldn't be listed and is NOT checked."))
				J.After(PACE, nextStep)
			end)
		end
		nextStep()
	end)
end

SLASH_JOURNALLINKS1 = "/jlinks"
SlashCmdList.JOURNALLINKS = function (msg)
	local word = (msg or ""):lower():match("^%s*(%S*)")
	if word == "stop" then
		turn, running, store().running = turn + 1, false, nil
		J.Print("link audit paused. /jlinks goes on.")
	elseif word == "status" then
		summary()
	elseif word == "clear" then
		turn, running, queue, at = turn + 1, false, nil, 0
		JournalDB.linkAudit = nil
		J.Print("link audit forgotten.")
	else
		start()
	end
end

-- An audit cut off by a logout goes on by itself, once the server has said what it has.
J.On("READY", function () if JournalDB.linkAudit and JournalDB.linkAudit.running and not running then J.After(10, start) end end)

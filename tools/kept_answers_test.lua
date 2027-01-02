-- Kept answers (Core.lua, J.OpenFromKept) on the smoke test's stand-in for the game: opens every page, logs in again with what was saved and a server that keeps silent, and checks that the pages draw all the same; that an answer that comes in unchanged draws nothing again, that a changed one opens the page once more in place, and that a new data stamp, an answer nobody kept, and what asks for something in play go to the server. Run: lua tools/kept_answers_test.lua addon/Journal (Lua 5.3 or later); expected: kept answers test OK.
local dir = arg and arg[1] or "addon/Journal"
arg = { dir }
local file = assert(io.open("tools/addon_smoke_test.lua"))
local source = file:read("*a")
file:close()
local function put(old, new)
	local a, b = source:find(old, 1, true)
	assert(a, "addon_smoke_test.lua no longer has: " .. old)
	source = source:sub(1, a - 1) .. new .. source:sub(b + 1)
end
-- HOLD keeps the server from answering, but for the greeting. CHANGE(cmd, rows) may return other rows.
put("\t\twhile #outbox > 0 do serve(table.remove(outbox, 1)) end", "\t\tlocal later = {} while #outbox > 0 do local m = table.remove(outbox, 1) if HOLD and not tostring(m):find('HELLO', 1, true) then table.insert(later, m) else serve(m) end end for _, m in ipairs(later) do table.insert(outbox, m) end")
local first = assert(source:find('\nstep("raids tab', 1, true), "addon_smoke_test.lua no longer has its raids step")
source = source:sub(1, first) .. "\nCHECK({ step = step, tick = tick, find = find, sent = sent, fire = fire, texts = function () local o = {} find(function (f) if f.__kind == 'FontString' and f:IsVisible() and f.__text and f.__text ~= '' then o[#o + 1] = tostring(f.__text) end end) return o end, errors = function () return errors end })\n"
date = date or os.date
local chunk = function () assert(load(source, "@addon_smoke_test.lua"))() end
-- A later login: without the first one's own checks.
local failed = false
local chunkOnce = chunk
chunk = function ()
	local check = CHECK
	CHECK = function (t)
		-- What the addon asks, answered or not.
		t.sent = {}
		local send = SendAddonMessage
		SendAddonMessage = function (prefix, msg, ...) if prefix == "JNL" then table.insert(t.sent, msg) end return send(prefix, msg, ...) end
		check(t) failed = failed or t.errors() > 0 end
	chunkOnce()
end
local function relog()
	local a, b = assert(source:find('step("open the journal: classic dungeons"', 1, true)), assert(source:find("-- The Source button of Mounts and Pets", 1, true))
	source = source:sub(1, a - 1) .. source:sub(b)
	put('assert(bindings["SHIFT-J"] == "JOURNAL_TOGGLE", "Shift-J was not bound")', "")
	relog = function () end
end

-- pages without questions of their own, or with ones that are about this moment
local LIVE = { lfd = true, spells = true, talents = true, guild = true, group = true, who = true, trygear = true, stats = true, services = true, server = true, patches = true, directory = true, charpet = true, companions = true, currencies = true, report = true, dungeons = true, emblems = true }
-- How many texts a page draws of its own. The Wardrobe's sources are asked for when an item is shown, as the Compendium's are, so they are not counted.
local function own(t, key)
	local texts = t.texts()
	if key == "appearance" then for i, s in ipairs(texts) do if s == "Sources" then return i end end end
	return #texts
end
local seen, pages = {}, {}
-- "Loading..." alone is a part of a page (a model, where something comes from).
local function waits(t) for _, text in ipairs(t.texts()) do if text:find("^Loading %a") or text:find("couldn't be") then return text end end return nil end

function CHECK(t)
	local J = Journal
	t.step("every page once", function ()
		J.SetMasterView("E")
		for _, top in ipairs(J.TopTabs()) do for _, key in ipairs(top.subs) do
			if not LIVE[key] then
				J.OpenSection(key, true) t.tick(3)
				assert(J.view.section == key, key)
				-- The stand-in has no answer for some pages.
				if not waits(t) and #t.texts() > 2 then
					table.insert(pages, key)
					seen[key] = own(t, key)
				end
			end
		end end
		assert(#pages > 25, "only " .. #pages .. " pages")
		assert(JournalCharDB.kept.answers["GEAR:"] and JournalCharDB.kept.answers["BTY:E"] and not JournalCharDB.kept.answers["PVPC:"], "what is kept")
	end)
end
chunk()
relog()
local saved = JournalCharDB
JournalCharDB.view.section = "gear"

function CHECK(t)
	local J = Journal
	t.step("after a login every page draws before the server says a word", function ()
		assert(JournalCharDB == saved, "the saved settings are gone")
		local bad = {}
		for _, key in ipairs(pages) do
			HOLD = true
			J.OpenSection(key, true)
			t.tick(0.2)
			local w = waits(t)
			if w or own(t, key) < seen[key] * 0.8 then table.insert(bad, key .. " (" .. tostring(w) .. ", " .. own(t, key) .. " texts of " .. seen[key] .. ")") end
			HOLD = false t.tick(1)
		end
		assert(#bad == 0, "not drawn: " .. table.concat(bad, "; "))
		assert(#t.sent > 40, "the server isn't asked")
	end)
end
chunk()

-- A login where the standings have changed, and one where the server has new data.
for q, a in pairs(JournalCharDB.kept.answers) do if q == "REP:" then a.text = a.text:gsub(";?[^;]+$", "") end if q == "ACCT:" then a.meta = "0" end end
function CHECK(t)
	local J = Journal
	local function count(cmd) local n = 0 for _, m in ipairs(t.sent) do if m:find("^" .. cmd .. ":") then n = n + 1 end end return n end
	t.step("a changed answer opens the page once more, from the answers that just came", function ()
		HOLD = true
		J.OpenSection("reputations", true) t.tick(1)
		assert(not waits(t), waits(t))
		local before = #t.texts()
		assert(count("REP") == 1, "asked " .. count("REP") .. " times")
		HOLD = false t.tick(3)
		assert(#t.texts() >= before and count("REP") == 1, "the second opening asked again")
		J.OpenSection("stable", true) t.tick(1) J.OpenSection("reputations", true) t.tick(1)
		assert(count("REP") == 1, "fresh data is asked for again")
		assert(J.Now() == GetTime() and not J.IsKept())
	end)
	t.step("a handler's error doesn't leave the clock behind", function ()
		JournalCharDB.kept.answers["O:"] = { at = 0, meta = "", text = "1,1" }
		local ok = J.OpenFromKept("a page", function () J.Request("O", nil, function () assert(J.IsKept() and J.Now() < GetTime()) error("x") end) end, function () end)
		assert((not ok or true) and not J.IsKept() and J.Now() == GetTime())
	end)
	t.step("an answer of a moment ago does for a page's first opening, without another question", function ()
		local got
		J.Request("STAT", nil, function () end) t.tick(1)
		J.OpenFromKept("page 2", function () J.Request("STAT", nil, function (result) got = J.Now() end) end, function () end)
		assert(got and got <= GetTime() and got > GetTime() - 2 and count("STAT") == 1, "asked again")
	end)
	t.step("an answer that comes back the same opens nothing again, another one does once", function ()
		local again, seenRows = 0, nil
		local function open() J.Request("TRPL", nil, function (result) seenRows = #result.rows end) J.Request("TRPL", nil, function () end) end
		J.OpenFromKept("a page", open, function () again = again + 1 end)
		t.tick(1)
		assert(again == 0 and count("TRPL") == 1, again .. " openings, " .. count("TRPL") .. " questions")
		JournalCharDB.kept.answers["OWN:K"].text = "1,1"
		J.OpenFromKept("a page", function () J.Request("OWN", { "K" }, function (result) seenRows = #result.rows end) end, function () again = again + 1 end)
		assert(seenRows == 1, "not from disk")
		t.tick(1)
		assert(again == 1, again .. " openings")
	end)
	t.step("what isn't a page's opening asks the server", function ()
		local got
		J.Request("GEAR", nil, function (result) got = result and not J.IsKept() end)
		assert(got == nil, "answered from disk")
		t.tick(1) assert(got)
	end)
end
chunk()

JournalCharDB.kept.key = "another server's data"
function CHECK(t)
	local J = Journal
	t.step("new data on the server: nothing old is shown", function ()
		HOLD = true
		J.OpenSection("gear", true) t.tick(1)
		assert(waits(t), "drawn from old answers")
		HOLD = false t.tick(3)
		assert(not waits(t) and next(JournalCharDB.kept.answers), "not kept again")
	end)
end
chunk()
print(failed and "kept answers test FAILED" or "kept answers test OK")

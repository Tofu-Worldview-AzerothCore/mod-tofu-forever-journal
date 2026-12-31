-- Pages that keep their data between openings (P.Get and P.Loader in TofuPvp.lua, TofuBounty.lua, TofuGear.lua, TofuPatches.lua; J.CreateWait in Widgets.lua), on the smoke test's stand-in for the game: a page opened again draws at once and asks nothing while its data is fresh, asks again without a gap once it is old or something changed it, a slow first answer says "Loading", a quick one doesn't, and an open PvP page loads the others ahead. Runs addon_smoke_test.lua with its own steps in place of the others. Run: lua tools/page_reopen_test.lua addon/Journal (Lua 5.3 or later); expected: page reopen test OK.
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
-- HOLD keeps the server from answering.
put("\t\twhile #outbox > 0 do serve(table.remove(outbox, 1)) end", "\t\tif not HOLD then local later = {} while #outbox > 0 do local m = table.remove(outbox, 1) if SKIP and tostring(m):find(SKIP, 1, true) then table.insert(later, m) else serve(m) end end for _, m in ipairs(later) do table.insert(outbox, m) end end")
put('\telseif cmd == "BTYM" then', '\telseif cmd == "BTYW" then\n\t\tlist("BTYW", req, "1:1:-", { "0,0,401,552,Westfall,Jangolode Mine" })\n\telseif cmd == "BTYM" then')
local first = assert(source:find('\nstep("raids tab', 1, true), "addon_smoke_test.lua no longer has its raids step")
source = source:sub(1, first) .. [==[
CHECK({ step = step, tick = tick, find = find, sent = sent, fire = fire, errors = function () return errors end })
]==]
date = os.date

function CHECK(t)
	local J = Journal
	local P = J.Pvp
	local function shown(pattern) return t.find(function (f) return f.__kind == "FontString" and f:IsVisible() and tostring(f.__text or ""):find(pattern) end) end
	local function since(at, prefix)
		local count = 0
		for i = at + 1, #t.sent do if t.sent[i]:find("^" .. prefix .. ":") then count = count + 1 end end
		return count
	end
	local function broken() assert(not shown("couldn't be drawn"), tostring((shown("couldn't be drawn") or {}).__text)) assert(not shown("couldn't be loaded"), "not loaded") end
	-- a page's requests, and a text that is on it once it is drawn
	local PVP = {
		{ "pvpcombat", "PVPG", "^Honor Points$" }, { "pvpbg", "PVPM", "^Warsong Gulch$" }, { "pvparena", "PVPT", "^Arena Points$" }, { "pvp", "PVPK", "^Contributions$" },
		{ "pvpworld", "PVPM", "Eastern Plaguelands" }, { "pvpbounty", "PVPB", "^Gankers$" }, { "pvpbosses", "PVPL", "Magni" },
	}
	local OTHERS = { { "rares", "BTY", "^Slark$" }, { "bosses", "BTY", "^Azuregos$" } --[[ the counts Rares just asked for are this page's too ]], { "gear", "GEAR", "Battlegear of Might" }, { "patches", "PNTL", "%d" } }

	t.step("a quick answer never says Loading, a slow one does after a moment", function ()
		J.SetMasterView("E")
		HOLD = true
		J.OpenSection("pvpcombat", true) t.tick(0.2)
		assert(not shown("^Loading"), "Loading at once")
		t.tick(0.5)
		assert(shown("^Loading World"), "no Loading after a wait")
		HOLD = false t.tick(0.3)
		assert(not shown("^Loading World") and shown("^Honor Points$"), "not drawn when the answer came") broken()
	end)
	t.step("an open PvP page loads the others ahead, each answer once", function ()
		t.tick(12)
		for _, p in ipairs(PVP) do for _, names in ipairs({ P.NEEDS[p[1]]() }) do for _, name in ipairs(names) do assert(P.Held(name), p[1] .. ": " .. name .. " not loaded ahead") end end end
		assert(since(0, "PVPA") == 2 and since(0, "PVPG") == 1 and since(0, "PVPT") == 1, "asked twice")
	end)
	t.step("every PvP page then draws at once and asks nothing", function ()
		local at = #t.sent
		HOLD = true
		for _, p in ipairs(PVP) do
			J.OpenSection(p[1], true)
			assert(shown(p[3]), p[1] .. ": not drawn at once") broken()
			t.tick(0.1)
			assert(not shown("^Loading %a"), p[1] .. ": Loading")
		end
		HOLD = false t.tick(1)
		for _, p in ipairs(PVP) do assert(since(at, p[2]) == 0, p[1] .. ": asked again while fresh") end
		assert(since(at, "PVPA") == 0, "boxes asked again")
	end)
	t.step("old data stands until the new is in, and a failed answer keeps it", function ()
		J.OpenSection("services", true) t.tick(31)
		local at = #t.sent
		HOLD = true
		J.OpenSection("pvpbounty", true) t.tick(1)
		assert(shown("^Gankers$") and not shown("^Loading %a"), "old data went") broken()
		HOLD = false t.tick(1)
		assert(since(at, "PVPB") == 2, "not asked again after 30 seconds: " .. since(at, "PVPB"))
		P.Stale()
		local ask = P.ASK.bounty
		P.ASK.bounty = function (_, done) done(nil) end
		J.OpenSection("pvp", true) t.tick(1) J.OpenSection("pvpbounty", true) t.tick(1)
		assert(shown("^Gankers$"), "a refused answer took the page away") broken()
		P.ASK.bounty = ask
	end)
	t.step("an event that changes the data asks again at the next opening", function ()
		J.OpenSection("pvpcombat", true) t.tick(1)
		J.OpenSection("services", true) t.tick(1)
		t.fire("CHAT_MSG_COMBAT_HONOR_GAIN", "x")
		local at = #t.sent
		J.OpenSection("pvpcombat", true) t.tick(1)
		assert(since(at, "PVPG") == 1, "the figures were not asked again after a kill")
		-- one that comes while an answer is on its way: that answer is not fresh
		P.Stale("figures")
		HOLD = true
		J.OpenSection("services", true) J.OpenSection("pvpcombat", true) t.tick(0.1)
		t.fire("CHAT_MSG_COMBAT_HONOR_GAIN", "x")
		HOLD = false t.tick(1)
		at = #t.sent
		J.OpenSection("services", true) J.OpenSection("pvpcombat", true) t.tick(1)
		assert(since(at, "PVPG") == 1, "an answer from before the kill counts as fresh")
	end)
	t.step("a change of view on a page with both factions draws at once", function ()
		J.OpenSection("pvpbosses", true) t.tick(1)
		HOLD = true
		J.SetMasterView("H") assert(shown("Magni") and not shown("^Loading %a"), "Horde") broken()
		J.SetMasterView("E") HOLD = false t.tick(1) broken()
	end)
	t.step("the creature pages, the Armory, and Patch Notes keep their data and what was picked", function ()
		for _, p in ipairs(OTHERS) do J.OpenSection(p[1], true) t.tick(2) assert(shown(p[3]), p[1] .. ": not drawn") end
		-- pick a set, and open the page again when its data is old
		J.OpenSection("gear", true) t.tick(1)
		local class = t.find(function (f) return f.__kind == "Button" and f:IsVisible() and type(rawget(f, "entry")) == "table" and f.entry.holds and f.entry.key == 7 end)
		class.__scripts.OnClick(class) t.tick(1)
		local row = t.find(function (f) return f.__kind == "Button" and f:IsVisible() and type(rawget(f, "card")) == "table" and rawget(f, "slots") and f.card.name == "The Earthfury" end) -- the shaman's set
		row.__scripts.OnClick(row) t.tick(1)
		OTHERS[3][3] = "^The Earthfury$" -- its stand is open now
		J.OpenSection("services", true) t.tick(31)
		for _, p in ipairs(OTHERS) do
			local at = #t.sent
			HOLD = true
			J.OpenSection(p[1], true) t.tick(1)
			assert(shown(p[3]) and not shown("^Loading %a"), p[1] .. ": the old data went")
			HOLD = false t.tick(1)
			assert(since(at, p[2]) == (p[1] == "bosses" and 0 or 1), p[1] .. ": asked " .. since(at, p[2]) .. " times")
			assert(shown(p[3]), p[1] .. ": gone after the new data")
			at = #t.sent
			J.OpenSection("services", true) J.OpenSection(p[1], true) t.tick(1)
			assert(since(at, p[2]) == 0, p[1] .. ": asked again while fresh")
		end
		J.OpenSection("gear", true) t.tick(1)
		local count = 0
		t.find(function (f) if f.__kind == "FontString" and f:IsVisible() and tostring(f.__text or ""):find("The Earthfury") then count = count + 1 end end)
		assert(count >= 1, "the picked set is no longer open") -- its rack
	end)
	t.step("a creature picked while its list is asked for again keeps its places", function ()
		local function pick(id) local row = t.find(function (f) return f.__kind == "Button" and rawget(f, "category") and f.category.id == id and f:IsVisible() end) row.__scripts.OnClick(row) end
		J.OpenSection("rares", true) t.tick(2)
		J.OpenSection("services", true) t.tick(31)
		J.OpenSection("rares", true)
		-- the counts come, and the pick is made before the list does
		SKIP = "BTYB" t.tick(0.5)
		pick(20001424) t.tick(0.5)
		SKIP = nil t.tick(1)
		assert(shown("Jangolode Mine"), "the places stay on Loading")
	end)
	t.step("a page left before its first answer still says Loading when it is opened again", function ()
		J.Pvp.Stale()
		local said = 0
		local wait = J.CreateWait(function () said = said + 1 end)
		wait.Start() t.tick(1) wait.Start() t.tick(1)
		assert(said == 2, "said " .. said)
		wait.Start() wait.Stop() t.tick(1)
		assert(said == 2, "said after Stop")
	end)
	t.step("no hover says what the game keeps no count of", function ()
		for _, name in ipairs({ "TofuPvp", "TofuPvpCombat", "TofuPvpBattlegrounds", "TofuPvpArena", "TofuPvpWorld", "TofuPvpBosses", "TofuPvpRank", "TofuStatistics" }) do
			for line in io.lines(dir .. "/" .. name .. ".lua") do
				local code = line:gsub("%-%-.*$", "")
				for _, bad in ipairs({ "keeps no", "Journal began", "from the day", "own count:" }) do assert(not code:find(bad, 1, true), name .. ": " .. line) end
			end
		end
	end)
	if t.errors() > 0 then error(t.errors() .. " error(s)") end
	print("page reopen test OK")
end

assert(load(source, "@addon_smoke_test.lua"))()

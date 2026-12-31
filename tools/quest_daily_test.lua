-- The Quests page (QuestTab.lua, TofuQuestLog.lua, Quests.lua) on the smoke test's stand-in for the game: sections and chains that fold, a chain's line, the pages a target opens, the versions by stage, what a quest's Details say (TofuQuestDetails.lua), and who a quest is limited to. Weekly Progress has tools/quest_resets_test.lua. Run as the other Lua tests; expected "quest daily test OK".
local dir = arg and arg[1] or "addon/Journal"
arg = { dir }
local function read(path) local f = assert(io.open(path)) local s = f:read("*a") f:close() return s end
local source = read("tools/addon_smoke_test.lua")
local a = assert(source:find('\n\telseif cmd == "QSTI" then', 1, true), "addon_smoke_test.lua no longer answers QSTI")
source = source:sub(1, a) .. [==[
	elseif cmd == "QSTR" then
		local meta, rows = SERVER.resets(args)
		if meta then list("QSTR", req, meta, rows) else reply("ERR:" .. req .. ":" .. rows) end
	elseif (cmd == "Z" or cmd == "X") and args[6] == "R" then
		list(cmd, req, cmd == "Z" and args[3] .. ":3:3" or "2", SERVER.quests(cmd, args))]==] .. source:sub(a)
-- The targets of every quest: a boss with a page, and an item that he alone drops.
local function swap(from, to)
	local x, y = source:find(from, 1, true)
	assert(x, "addon_smoke_test.lua no longer has: " .. from)
	source = source:sub(1, x - 1) .. to .. source:sub(y + 1)
end
swap('"K,639,1,Edwin VanCleef"', '"K,639,1,Edwin VanCleef,6,7,0,0", "K,641,10,Goblin Woodcarver,6,0,0,0", "K,99,1,Morgaine,0,0,0,0"')
swap('"I,3637,1,Head of VanCleef"', '"I,3637,1,Head of VanCleef,Edwin VanCleef,6,7,0,0"')
-- The login and the opening of the window stay; this test's own steps replace the rest.
local first = assert(source:find('\nstep("raids tab', 1, true), "addon_smoke_test.lua no longer has its raids step")
source = source:sub(1, first) .. [==[
CHECK({ step = step, tick = tick, find = find, textShown = textShown, buttonShown = buttonShown, clickRail = clickRail, railRow = railRow, fire = fire, sent = sent, tip = function () return tipLines end, errors = function () return errors end })
]==]

date = date or os.date
local completed = 7
function GetDailyQuestsCompleted() return completed end
function GetMaxDailyQuests() return 25 end
function GetQuestResetTime() return 7200 end

-- Tester is the player. 7778: a daily of both factions, done before, that Tester can take. 7780: a weekly Tester has not the level for. 7781: a daily of the Horde. 12 has one daily, not on offer today.
local CHARACTERS = { { 1, "Tester", 1, 1, "A" }, { 2, "Zo", 7, 2, "H" }, { 3, "Bo", 8, 7, "A" }, { 4, "Do", 1, 2, "H" }, { 5, "Ka", 8, 1, "A" } }
SERVER = { did = { [2] = { 7778, 7781 }, [3] = { 7778 }, [4] = { 7778 }, [5] = { 7778 } }, own = 0, weekly = 270000, daily = 7200 }
function SERVER.resets(args)
	if SERVER.old then return nil, "bad" end
	local view, rows = args[3], {}
	local mine = false
	for _, q in ipairs(SERVER.did[1] or {}) do if q == 7778 then mine = true end end
	local function inView(c) return view == "E" or view == "C" and c[1] == 1 or view == "A" and c[5] == "A" or view == "H" and c[5] == "H" end
	for _, c in ipairs(CHARACTERS) do if inView(c) then table.insert(rows, "C," .. table.concat(c, ",")) end end
	local horde = (view == "E" or view == "H") and ",7781/6" or ""
	table.insert(rows, "L,40,7778/" .. (mine and 3 or SERVER.own) .. ",7780/4")
	if horde ~= "" then table.insert(rows, "L,40" .. horde) end -- a heading's list goes on in another row
	table.insert(rows, "L,12,7782/3")
	if SERVER.sets then table.insert(rows, "L,40,7791/" .. (SERVER.stew or 0) .. ",7792/6,7793/6") end
	for _, c in ipairs(CHARACTERS) do
		local did = {}
		for _, q in ipairs(SERVER.did[c[1]] or {}) do if q ~= 7781 or horde ~= "" then table.insert(did, q) end end
		if inView(c) and #did > 0 then table.insert(rows, "D," .. c[1] .. "," .. table.concat(did, ",")) end
	end
	for _, row in ipairs(SERVER.sets or {}) do table.insert(rows, row) end
	return #rows .. ":" .. SERVER.weekly .. ":" .. SERVER.daily .. ":1", rows
end
function SERVER.quests(cmd, args)
	local view = args[4]
	local out = {}
	local function add(id, heading, state, flags, name, team, bits)
		if cmd == "X" then table.insert(out, "C," .. id .. "," .. heading) end
		table.insert(out, "Q," .. id .. "," .. state .. ",10,10," .. flags .. ",0,0,C,261," .. name .. ",Guard Thomas,-,0,0")
		table.insert(out, "R," .. id .. ",-,-")
		table.insert(out, "V," .. id .. "," .. team .. ",0,0,0,0,0," .. bits .. ",Zo,4,108,0")
	end
	if cmd == "Z" and args[3] == "12" then
		add(7782, 12, 3, 133, "Resting Thing", "-", 8)
		return out
	end
	add(7778, 40, 3, 133, "Daily Thing", "-", 0) -- Done: the view's own state, which must not become a check
	add(7780, 40, 4, 2, "Weekly Thing", "-", 0)
	for i = 1, SERVER.sets and 3 or 0 do add(7790 + i, 40, i == 1 and 0 or 6, 1, "Stew " .. i, "-", i == 1 and 0 or 8) end
	if view == "E" or view == "H" then add(7781, 40, 6, 1, "Horde Thing", "H", 1) end
	return out
end

function CHECK(t)
	local J, tick, find, textShown, buttonShown, clickRail, railRow = Journal, t.tick, t.find, t.textShown, t.buttonShown, t.clickRail, t.railRow
	local function rowOf(id) return find(function (f) return f.__kind == "Button" and type(rawget(f, "quest")) == "table" and f.quest.id == id and f:IsVisible() end) end
	local function asked(pattern)
		local n = 0
		for _, msg in ipairs(t.sent) do if msg:find(pattern) then n = n + 1 end end
		return n
	end
	local function press(name) local b = assert(buttonShown(name), "no button " .. name) b.__scripts.OnClick(b) tick(1) end
	local function view(v) J.SetMasterView(v) tick(1) end
	local function checks(text) return select(2, text:gsub("ReadyCheck%-Ready", "")) end
	local function icon(id) return tostring(rowOf(id).icon:GetTexture()) end
	local function check(id) local c = rowOf(id).check return c:IsShown() and tostring(c:GetTexture()) or "none" end
	local function count(id) local c = railRow(id).category return c.done .. "/" .. c.total end
	local function hover(id) local r = rowOf(id) r.__scripts.OnEnter(r) return table.concat(t.tip(), "\n") end
	local function pick(id) local r = rowOf(id) r.__scripts.OnClick(r) tick(0.5) end
	local function dim(id) return (select(2, J.QuestLook.columnsOf(rowOf(id).quest))) end
	local function status(id) return (J.QuestLook.statusOf(rowOf(id).quest, J.ViewFor("quests"))) end

	t.step("Quest Record is the default and asks nothing new", function ()
		J.OpenSection("quests", true)
		tick(1)
		assert(textShown("^Sentinel Hill$") and not rowOf(7778), "the sections don't start closed")
		assert(textShown("^45 available quests %- 3/44 total done$"), "the counts under the zone's name")
		J.QuestLook.setSectionOpen("40:Sentinel Hill", true)
		J.Fire("SECTION_SERVER")
		assert(JournalCharDB.questSections["40:Sentinel Hill"] == true, "an opened section isn't kept")
		J.QuestLook.setSectionOpen("40:Sentinel Hill", false)
		assert(next(JournalCharDB.questSections) == nil, "a section back at its default is kept")
		assert(J.QuestLook.sectionOpen("search:Sentinel Hill") and not J.QuestLook.sectionOpen("40:Chains"), "what a search finds is hidden")
		J.SetAllQuestSections(true)
		J.OpenSection("mounts", true) tick(1)
		J.OpenSection("quests", true) tick(1)
		assert(rowOf(166) or textShown("^The Defias Brotherhood"), "the page as it was")
		assert(asked("^QSTR") == 0 and asked(":R$") == 0, "the record asked without need")
		assert(count(40) == "3/44" and rowOf(7778).check:IsShown() and rowOf(7778).check:GetPoint() == "LEFT", "Ever done changed")
		assert(not textShown("resets in"), "the resets in Ever done")
	end)
	t.step("a chain's line: the check, then the next step", function ()
		local L, Q = J.QuestLook, J.QUEST
		local function m(state, again, half) return { id = 1, state = state, flags = again and 132 or 0, half = half } end
		local function look(done, total, quests, crumbs) local a, _, b, grey = L.chainColumns({ quests = quests, crumbs = crumbs or {}, done = done, total = total }) return (a or "-"):match("[^\\]+$") .. " " .. (b or "-"):match("[^\\]+$") .. (grey and " gray" or "") end
		local function is(want, ...) local got = look(...) assert(got == want, got .. " in place of " .. want) end
		is("ReadyCheck-Ready -", 2, 2, { m(Q.DONE), m(Q.DONE) })
		is("ReadyCheck-Ready DailyActiveQuestIcon", 2, 2, { m(Q.DONE), m(Q.AVAILABLE, true) })
		is("- AvailableQuestIcon", 1, 2, { m(Q.AVAILABLE, true), m(Q.AVAILABLE) })
		is("- AvailableQuestIcon gray", 1, 2, { m(Q.DONE), m(Q.PREREQ) })
		is("ReadyCheck-Waiting -", 0, 1, { m(Q.DONE, false, "A") })
		is("- ReadyCheck-NotReady", 1, 2, { m(Q.DONE) }, { { crumb = { state = Q.MISSED } } })
		local g = find(function (f) return f.__kind == "Button" and rawget(f, "pips") and f:IsVisible() end)
		if g then assert(select(4, g.check:GetPoint()) < select(4, g.icon:GetPoint()), "the check isn't left of the icon") end
	end)
	t.step("a chain's line: who all of it is limited to, and squares up to six", function ()
		local L = J.QuestLook
		local PALADIN, WARRIOR, BLOOD_ELF, ORC, HUMAN = 2, 1, 512, 2, 1
		local function is(want, ...)
			local item, all = { counted = {} }, {}
			for i, q in ipairs({ ... }) do all[i] = { id = i, team = q[1] or nil, races = q[2], classes = q[3] } item.counted[i] = true end
			table.insert(all, { id = 99, team = "A", races = HUMAN, classes = WARRIOR }) -- of no chain
			local got = L.whoOf(L.chainLimit(item, all)) or "all"
			assert(got == want, got .. " in place of " .. want)
		end
		is("Horde only", { "H", 0, 0 }, { "H", 0, PALADIN }, { "H", BLOOD_ELF, PALADIN })
		is("Horde, " .. J.ClassName(2) .. " only", { "H", 0, PALADIN }, { "H", BLOOD_ELF, PALADIN })
		is("Blood Elf, " .. J.ClassName(2) .. " only", { "H", BLOOD_ELF, PALADIN }, { "H", BLOOD_ELF, PALADIN })
		is("Orc or Blood Elf only", { "H", BLOOD_ELF, 0 }, { "H", ORC, 0 })
		is("Alliance only", { "A", 0, 0 }, { "A", 0, 0 })
		is("all", { "H", 0, 0 }, { "A", 0, 0 }, { "H", 0, 0 })
		is("all", { false, 0, 0 }, { "H", BLOOD_ELF, 0 })
		is(J.ClassName(2) .. " only", { "H", BLOOD_ELF, PALADIN }, { "A", HUMAN, PALADIN })

		local host, paneHost = CreateFrame("Frame"), CreateFrame("Frame")
		host:SetSize(400, 400) paneHost:SetSize(300, 400)
		local list = J.CreateQuestLog(host, paneHost)
		list.heading, list.view = 4242, "E"
		L.setSectionOpen("4242:Chains", true)
		local function line(n, team)
			local quests = {}
			for i = 1, n do quests[i] = { id = 900000 + i, name = "Part " .. i, chainName = "Chain of " .. n, group = 900001, step = i, steps = n, state = J.QUEST.AVAILABLE, level = 10, minLevel = 1, flags = 0, bits = 0, team = team, races = 0, classes = 0, giver = "", where = "", giverKind = "-", era = 0, rewards = {}, choices = {}, breadcrumbs = {} } end
			list:Render(quests, quests)
			local g = find(function (f) return f.__kind == "Button" and rawget(f, "pips") and rawget(f, "chain") == "Chain of " .. n and f:IsVisible() end)
			assert(g, "no line for a chain of " .. n)
			local shown = 0
			for _, p in ipairs(g.pips) do if p:IsShown() then shown = shown + 1 end end
			return shown, g.count:GetText() or "", g
		end
		local shown, count, g = line(6, "H")
		assert(shown == 6 and count == "", "six quests are not six squares: " .. shown .. " " .. count)
		assert(g.marks[1].icon:IsShown() and g.marks[1].icon:GetTexture():find("Horde"), "no crest on a Horde chain")
		local x = select(4, g.marks[1].icon:GetPoint())
		g.__scripts.OnEnter(g) g.__scripts.OnLeave(g)
		shown, count, g = line(7, "H")
		assert(shown == 0 and count == "0/7", "seven quests are not numbers: " .. shown .. " " .. count)
		assert(select(4, g.marks[1].icon:GetPoint()) == x, "the crests don't line up")
		shown, count, g = line(3, nil)
		assert(shown == 3 and not (g.marks[1] and g.marks[1].icon:IsShown()), "a crest on a chain for both factions")

		-- the same on a dungeon page's Quests tab
		local tab = J.CreateQuestList(host, {})
		tab.view = "E"
		local function head(team)
			local quests = {}
			for i = 1, 3 do quests[i] = { id = 910000 + i, name = "Step " .. i, chainName = "Dungeon chain", group = 910001, step = i, steps = 3, state = J.QUEST.AVAILABLE, level = 10, minLevel = 1, flags = 0, bits = 0, team = team, races = 0, classes = PALADIN, giver = "", where = "", giverKind = "-", era = 0, rewards = {}, choices = {}, breadcrumbs = {} } end
			tab:Render(quests, quests)
			local h = find(function (f) return f.__kind == "Button" and rawget(f, "key") == 910001 and rawget(f, "start") and f:IsVisible() end)
			assert(h, "no chain on the dungeon's list")
			local n = 0
			for _, m in ipairs(h.marks) do if m:IsShown() then n = n + 1 end end
			return n, h
		end
		local n, h = head("H")
		assert(n == 2 and h.marks[1].icon:GetTexture():find("Horde") and h.marks[1].tip == "Horde, " .. J.ClassName(2) .. " only", "a dungeon's Horde Paladin chain: " .. n)
		assert(head(nil) == 1, "a dungeon's Paladin chain keeps its crest")
	end)
	t.step("on Account a quest both factions can do counts for each, in its section and its chain too", function ()
		local L = J.QuestLook
		local list = J.CreateQuestLog(CreateFrame("Frame"), CreateFrame("Frame"))
		list.heading, list.view = 4243, "E"
		L.setSectionOpen("4243:Chains", true)
		L.setSectionOpen("4243:Started by an item", true)
		local function q(id, bits, o)
			local out = { id = id, name = "Quest " .. id, state = bit.band(bits, 96) ~= 0 and J.QUEST.DONE or J.QUEST.AVAILABLE, level = 10, minLevel = 1, flags = 0, bits = bits, races = 0, classes = 0, giver = "", giverEntry = 1, where = "", giverKind = "I", era = 0, rewards = {}, choices = {}, breadcrumbs = {}, unobtainable = 0 }
			if bits == 48 then out.half = "A" elseif bits == 80 then out.half = "H" end
			for k, v in pairs(o or {}) do out[k] = v end
			return out
		end
		local function lineOf(id) return find(function (f) return f.__kind == "Button" and type(rawget(f, "quest")) == "table" and f.quest.id == id and rawget(f, "marks") and f:IsVisible() end) end
		local function crests(id)
			local out, marks = "", L.marksOf(lineOf(id).quest) -- the stand-in keeps no alpha, so that comes from the marks themselves
			for i, m in ipairs(lineOf(id).marks) do if m.icon:IsShown() then out = out .. m.icon:GetTexture():match("PVP%-(%a)") .. (marks[i].dim and "-" or "+") end end
			return out
		end
		local function render(...) list:Render({ ... }, { ... }) end
		render(q(1, 16))
		assert(textShown("^0/2$") and crests(1) == "H-A-", "nobody did it: " .. crests(1))
		render(q(1, 48), q(2, 112), q(3, 0, { team = "H" }))
		assert(textShown("^3/5$") and crests(1) == "H-A+" and crests(2) == "H+A+" and crests(3) == "H+", "one side, both, and one faction's: " .. crests(1) .. " " .. crests(2) .. " " .. crests(3))
		assert(lineOf(1).side:GetText() == "", "the faction in words beside its crest")
		assert(L.sidesText(q(1, 48)) == "Done on Alliance. Still to do on Horde." and L.sidesText(q(3, 0)) == nil, "its text")
		local function part(i, bits) return q(900000 + i, bits, { group = 900001, step = i, steps = 3, chainName = "Both", giverKind = "-" }) end
		render(part(1, 112), part(2, 48), part(3, 16))
		local g = find(function (f) return f.__kind == "Button" and rawget(f, "pips") and rawget(f, "chain") == "Both" and f:IsVisible() end)
		assert(g.done == 3 and g.total == 6 and not g.pips[1].half:IsShown() and g.pips[2].half:IsShown() and not g.pips[3].half:IsShown(), "the chain's squares")
		-- the other views send no bit 16: once each, and no crests
		render(q(1, 0))
		assert(textShown("^0/1$") and crests(1) == "", "counted twice in another view")
	end)
	t.step("a quest's boss opens its page", function ()
		pick(7778)
		local function paneRow(what) return find(function (f) return f.__kind == "Button" and rawget(f, "title") and rawget(f, "detail") and f:IsVisible() and (f.title:GetText() or ""):find(what, 1, true) end) end
		local boss, trash, plain, item = paneRow("Slay |cffffd100Edwin VanCleef|r"), paneRow("Slay |cffffd100Goblin Woodcarver|r x10"), paneRow("Slay Morgaine"), paneRow("Head of VanCleef")
		assert(boss and trash and plain and item, "the targets' names")
		assert(boss.tip == "Click to open this boss." and trash.tip:find("dungeon or raid") and not plain.click and not plain.tip, "what a click opens")
		assert(item.detail:GetText():find("Dropped by |cffffd100Edwin VanCleef|r", 1, true) and item.tip == boss.tip and item.item == 3637, "who drops it")
		item.__scripts.OnEnter(item)
		item.__scripts.OnLeave(item)
		boss.__scripts.OnClick(boss)
		tick(1)
		assert(J.view.page == "instance" and J.view.instance == 6 and J.view.boss == 6, "the boss's page")
		J.TargetPage({ 6, 0, 0, 0 }, 1).open()
		tick(1)
		assert(J.view.instance == 6 and J.view.boss == nil, "a dungeon's own page keeps the boss that was open")
		Journal.Back()
		tick(1)
		if J.view.section ~= "quests" then Journal.Back() tick(1) end
		assert(J.view.section == "quests" and paneRow("Slay |cffffd100Edwin"), "Back doesn't return to the quest")
	end)
	t.step("chains and sections fold whatever is picked", function ()
		local L = J.QuestLook
		local host, paneHost = CreateFrame("Frame"), CreateFrame("Frame")
		host:SetWidth(356) host:SetHeight(400) paneHost:SetWidth(300) paneHost:SetHeight(400)
		local list = J.CreateQuestLog(host, paneHost)
		list.heading = "test"
		local function q(i, group) return { id = 48 + i, name = "Sweet Amber", state = 0, level = 44, minLevel = 30, flags = 0, giver = "G", where = "The Dagger Hills", giverKind = "C", rewards = {}, choices = {}, group = group, step = i, steps = 3 } end
		local quests = { q(0, 48), q(1, 48), q(2, 48), q(9) }
		local function rows() return list.rows.used end
		J.SetAllQuestGroups(true)
		list:Render(quests)
		assert(rows() == 4, "expanded")
		list:Pick(49)
		L.setGroupOpen(48, false)
		list:Render(quests)
		assert(rows() == 1, "a chain with the picked quest in it stays open")
		list:Pick(50)
		assert(rows() == 4 and L.groupOpen(48), "a quest picked in the pane doesn't open its chain")
		L.setSectionOpen("test:The Dagger Hills", false)
		list:Render(quests)
		assert(rows() == 3, "a section stays open")
		J.SetAllQuestGroups(false)
		list:Render(quests)
		assert(rows() == 0, "Collapse all")
		list.reveal = 57
		list:Render(quests)
		assert(rows() == 1, "a quest asked for stays hidden")
		J.SetAllQuestGroups(false)
		J.SetAllQuestSections(true)
	end)
	t.step("the versions of other progression stages, and the order of the pane", function ()
		local L, flags = J.QuestLook, J.flags
		J.flags = bit.bor(flags, J.HELLO_PROGRESSION)
		local versions = { { id = 550, era = 0, endStage = 18, state = 3, level = 30 }, { id = 14351, era = 18, endStage = 0, state = 4, level = 30 } }
		local function q(id, era, ends, state) return { id = id, name = "Battle of Hillsbrad", state = state, level = 30, minLevel = 19, flags = 0, era = era, endStage = ends, versions = versions, giver = "G", where = "Tarren Mill", giverKind = "C", rewards = {}, choices = {}, money = 500, doneBy = "Zo", doneCount = 1 } end
		local early, late = q(550, 0, 18, J.QUEST.DONE), q(14351, 18, 0, J.QUEST.ERA)
		assert(L.stagesOf(early) == "Stages 0-17" and L.stagesOf(late) == "Stage 18" and L.stagesText(6, 13) == "Stages 6-12" and L.stagesText(8, 0) == "Stages 8-18", "the stages in words")
		assert(L.sideText(early):find("Stages 0-17", 1, true) and L.stagesOf({ era = 3, endStage = 0 }) == nil, "the tag of a line")
		versions[1].state, versions[2].state = J.QUEST.DONE, J.QUEST.ERA
		local host, paneHost = CreateFrame("Frame"), CreateFrame("Frame")
		host:SetWidth(356) host:SetHeight(400) paneHost:SetWidth(300) paneHost:SetHeight(400)
		local create, order = J.CreatePanelRows, ""
		J.CreatePanelRows = function (host, opts)
			create(host, opts)
			local fold, reset = host.Fold, host.Reset
			function host.Reset() order = "" reset() end
			function host.Fold(key, text, ...) order = order .. (order ~= "" and " " or "") .. text return fold(key, text, ...) end
		end
		local list = J.CreateQuestLog(host, paneHost)
		list.heading, list.view = "test", "E"
		list:Render({ early, late })
		assert(list.rows.used == 2, "each version is a line of its own")
		list:Pick(550)
		local pool = list.pane.versions
		assert(pool.used == 2 and pool.items[1]:GetText():find("ReadyCheck") and pool.items[1]:GetText():find("ffd200Stages 0-17", 1, true) and pool.items[2]:GetText():find("c299ffStage 18", 1, true), "the versions' buttons")
		pool.items[2].__scripts.OnClick(pool.items[2])
		assert(list.pane.quest == late and pool.items[2]:GetText():find("ffd200Stage 18", 1, true), "a button doesn't show its version")
		list:Pick(550)
		assert(order == "Progress Sources Objectives Rewards", "the pane's order: " .. order)
		J.CreatePanelRows, J.flags = create, flags
	end)

	t.step("what ends a quest, and what it asks for", function ()
		local L, Q, flags, stage = J.QuestLook, J.QUEST, J.flags, J.state
		local function q(o) return J.Derive({ id = 13603, name = "A Blade Fit For A Champion", state = Q.AVAILABLE, level = 80, minLevel = 77, flags = 5, bits = 128, endStage = 0, endLevel = 0, rewards = {}, choices = {}, money = 0, giver = "G", where = "Icecrown", giverKind = "C" }, o) end
		local function src(o) return J.Derive({ givers = {}, spots = {}, ends = {}, choice = {}, needs = {} }, o) end
		local function linesOf(quest, s)
			local lines = {}
			for _, e in ipairs(J.QuestDetails(quest, s)) do table.insert(lines, (e.label ~= "" and e.label .. ": " or "") .. e.text .. (e.note and " " .. e.note or "")) end
			return lines
		end
		local function plain(quest, s) return (table.concat(linesOf(quest, s), " / "):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "*")) end
		local function check(quest, s, want) local got = plain(quest, s) assert(got == want, "got: " .. got .. "\nwant: " .. want) end
		local ender = { kind = "Q", id = 13718, value = 0, over = false, have = 0, name = "The Valiant's Charge" }
		local labels = {}
		for i, name in ipairs({ "Hated", "Hostile", "Unfriendly", "Neutral", "Friendly", "Honored", "Revered", "Exalted" }) do labels[i], _G["FACTION_STANDING_LABEL" .. i] = _G["FACTION_STANDING_LABEL" .. i], name end
		local needs = { { kind = "q", id = 13593, met = true, value = 0, have = 0, name = "Valiant Of Stormwind" } }
		local daily = "Repeats: Daily. Resets in 2h 0m."
		check(q({}), src({ ends = { ender }, needs = needs }), "Limited time: Goes away for good once you turn in The Valiant's Charge. You haven't turned it in yet. / Requires: Valiant Of Stormwind * / " .. daily)
		check(q({ state = Q.DONE, bits = 384 }), src({ ends = { J.Derive(ender, { over = true, have = 2 }) } }), "Gone: You turned in The Valiant's Charge, which ended it. Another character can still do it. / " .. daily)
		check(q({ bits = 129 }), src({ ends = { ender } }), "Limited time: Goes away for good once you turn in The Valiant's Charge. / " .. daily)
		local function rep(value, have, over) return src({ ends = { { kind = "R", id = 970, value = value, over = over or false, have = have, name = "Sporeggar" } } }) end
		check(q({ flags = 0 }), rep(3000, 1850), "Limited time: Goes away at Friendly with Sporeggar. You are Neutral, 1,850 of 3,000.")
		check(q({ flags = 0 }), rep(8999, 3100), "Limited time: Goes away at Honored with Sporeggar. You are Friendly, 100 of 6,000.")
		check(q({ flags = 0 }), rep(500, -100), "Limited time: Goes away at Neutral, 500 of 3,000, with Sporeggar. You are Unfriendly, 2,900 of 3,000.")
		check(q({ flags = 0 }), rep(42000, 42500, true), "Gone: Your standing with Sporeggar has reached Exalted. It comes back if your standing falls.")
		check(q({ flags = 0 }), rep(0, 500, true), "Limited time: Only while you are below Neutral with Sporeggar. You are Neutral, 500 of 3,000.")
		check(q({ flags = 0, state = Q.MISSED }), src({ ends = { { kind = "T", id = 5, value = 0, over = true, have = 1, name = "Next" } } }), "Gone: You took Next, which it leads to. Another character can still do it.")
		check(q({ flags = 0, state = Q.MISSED }), src({ choice = { { id = 5, have = 2, name = "Other" }, { id = 6, have = 0, name = "Third" } } }), "Gone: You did Other instead. Another character can still do it. / Pick one: Only one of these can be done: this one, or Other. * / or Third.")
		check(q({ flags = 0, state = Q.DONE }), src({ ends = { ender }, needs = needs }), "")
		check(q({ flags = 1, bits = 8, state = Q.LOCKED }), src({ rotation = { on = false, count = 5 }, needs = { { kind = "a", id = 2817, met = false, value = 0, have = 0, name = "Exalted" } } }), "Requires: The achievement Exalted / Rotation: One of 5 quests that take turns. Not on offer today. / " .. daily)
		check(q({ bits = 0 }), nil, daily)
		J.flags, J.state = bit.bor(flags, J.HELLO_PROGRESSION), 13
		check(q({ flags = 0, bits = 0, endStage = 18 }), nil, "Limited time: Goes away for good at progression stage 18 (Ruby Sanctum). You are at stage 13.")
		J.flags, J.state = flags, stage

		-- the mark in the lists: violet for a limited one, whatever it is otherwise; not once it is over, or another character's
		local function mark(o) return (L.iconOf(q(o)) or ""):match("QuestTimed%a+") or "" end
		assert(mark({}) == "QuestTimedAvailable" and mark({ state = Q.COMPLETE }) == "QuestTimedTurnIn" and mark({ state = Q.LOCKED }) == "QuestTimedAvailable", "a limited quest isn't violet")
		assert(mark({ bits = 0 }) == "" and mark({ bits = 129 }) == "" and mark({ bits = 384 }) == "" and mark({ state = Q.MISSED }) == "", "a quest that nothing ends is violet")
		assert(L.sideText(q({})):find("Daily", 1, true) and L.sideText(q({ flags = 0 })):find("Limited", 1, true), "the tag of a line")

		-- in the pane: under both columns, over the chain, and a click opens what ends it
		local host, paneHost = CreateFrame("Frame"), CreateFrame("Frame")
		paneHost:SetWidth(520) paneHost:SetHeight(400)
		local load, open, opened = J.LoadQuestSource, Journal.OpenQuest, nil
		J.LoadQuestSource = function (_, done) done(src({ ends = { ender }, needs = needs })) end
		Journal.OpenQuest = function (id) opened = id end
		local pane = J.CreateQuestPane(paneHost, { all = {}, view = "C" })
		pane:Show(q({}))
		local rows = pane.rows.rows
		assert(rows.used == 3 and rows.items[1].text:GetText():find("The Valiant's Charge", 1, true), "the pane's details: " .. rows.used)
		rows.items[1].__scripts.OnClick(rows.items[1])
		assert(opened == 13718, "a click doesn't open the quest that ends it")
		J.LoadQuestSource, Journal.OpenQuest = load, open
		for i = 1, 8 do _G["FACTION_STANDING_LABEL" .. i] = labels[i] end
	end)

	t.step("the pane's status, and why", function ()
		local Q, host = J.QUEST, CreateFrame("Frame")
		host:SetWidth(520) host:SetHeight(400)
		local load, answer = J.LoadQuestSource, nil
		J.LoadQuestSource = function (_, done) done(J.Derive({ givers = {}, spots = {}, ends = {}, choice = {}, needs = {} }, answer)) end
		local pane = J.CreateQuestPane(host, { all = {}, view = "E" })
		-- line: what stands under the status; reason: what its hover says
		local function check(o, src, status, line, reason)
			answer = src
			pane:Show(nil)
			pane:Show(J.Derive({ id = 1452, name = "Kocktail", state = Q.LOCKED, level = 43, minLevel = 38, flags = 0, bits = 0, endStage = 0, endLevel = 0, rewards = {}, choices = {}, money = 0, giver = "G", where = "Tanaris", giverKind = "C" }, o))
			local shown = src.why or src.unobtainable
			local seen = shown and find(function (f) return f.__kind == "FontString" and f:IsVisible() and (f:GetText() or ""):find(shown, 1, true) end) and true or false
			local hover = pane.stateHover:IsShown() and pane.stateHover.reason or nil
			assert(pane.state:GetText() == status and seen == line and hover == reason, tostring(pane.state:GetText()) .. ", line " .. tostring(seen) .. ", hover " .. tostring(hover))
		end
		-- its ID at the foot, and what the hover says of where it comes from
		for id, tip in pairs({ [1452] = "Quest ID", [900000] = "Quest ID: Tofu Worldview", [108743] = "Quest ID: added by a server module", [9501300] = "Quest ID: added by a server module" }) do
			pane:Show(J.Derive({ id = id, name = "Kocktail", state = Q.LOCKED, level = 43, minLevel = 38, flags = 0, bits = 0, endStage = 0, endLevel = 0, rewards = {}, choices = {}, money = 0, giver = "G", where = "Tanaris", giverKind = "C" }, {}))
			assert(pane.idLine.text:GetText() == tostring(id) and pane.idLine.tip == tip, "the quest's ID: " .. tostring(pane.idLine.text:GetText()) .. ", " .. tostring(pane.idLine.tip))
		end
		pane:Show(nil)
		assert(pane.idLine.text:GetText() == "" and not pane.idLine.tip, "an ID without a quest")
		local other = J.OwnFaction() == "A" and "H" or "A"
		check({ bits = 1, team = other }, { why = "Not for this character" }, "Unavailable", false, other == "A" and "Needs an Alliance character" or "Needs a Horde character")
		check({ state = Q.LOW_LEVEL }, { why = "Needs level 38" }, "Unavailable", false, "Needs level 38")
		check({ state = Q.PREREQ }, { why = "Finish Another first" }, "Unavailable", true, "Finish Another first")
		check({ state = Q.PREREQ }, {}, "Unavailable", false, "Needs an earlier quest")
		check({ state = Q.MISSED }, { why = "You did Another instead" }, "Missed", true, "You did Another instead")
		check({ unobtainable = 2 }, { unobtainable = "Nothing in the game gives it" }, "Unavailable", true, "Nothing in the game gives it")
		check({ state = Q.AVAILABLE }, {}, "Available", false, nil)
		J.LoadQuestSource = load
	end)

	t.step("who a quest is limited to", function ()
		local L = J.QuestLook
		local function check(team, races, classes, marks, no, who)
			local q = { team = team, races = races, classes = classes }
			local got, out = L.marksOf(q), 0
			for _, m in ipairs(got) do if m.no then out = out + 1 end end
			assert(#got == marks and out == no and L.whoOf(q) == who, tostring(L.whoOf(q)) .. ", " .. #got .. " marks, " .. out .. " crossed out")
		end
		check(nil, 0, 0, 0, 0, nil)
		check(nil, 0, 32, 1, 0, J.ClassName(6) .. " only")
		check(nil, 0, 1503, 1, 1, "Every class but " .. J.ClassName(6))
		check(nil, 0, 35, 3, 0, table.concat({ J.ClassName(1), J.ClassName(2), "or " .. J.ClassName(6) }, ", ") .. " only")
		check("H", 0, 431, 4, 3, "Horde only, every class but " .. table.concat({ J.ClassName(5), J.ClassName(7), "and " .. J.ClassName(11) }, ", "))
		check("H", 162, 0, 4, 0, "Orc, Tauren, or Troll only")
		check("A", 77, 0, 2, 1, "Every Alliance race but Draenei")
		check("H", 512, 1519, 3, 1, "Blood Elf only, every class but " .. J.ClassName(5))
	end)
	if t.errors() == 0 then print("quest daily test OK") end
end

local run = assert(load(source, "smoke"))
run()

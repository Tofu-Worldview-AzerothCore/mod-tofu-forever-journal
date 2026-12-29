-- "Weekly Progress" on the Quests page (QuestTab.lua, TofuQuestLog.lua, Quests.lua, Data.lua) on the smoke test's stand-in for the game: the switch and its saved choice, the marks and counts of all four views, the search, the band's times and today's count, a rotation done as a whole, sections and chains that fold, who a quest is limited to, the pane's dividers, asking again at a reset and after a turn-in, Journal.OpenDailyQuests, Back, and a server without the command. Runs addon_smoke_test.lua with its own server answers (field order as src/JournalQuests.cpp sends it) and its own steps in place of the others. Run: lua tools/quest_daily_test.lua addon/Journal (Lua 5.3 or later); expected: quest daily test OK.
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
		assert(count(40) == "3/44" and rowOf(7778).check:IsShown() and rowOf(7778).check:GetPoint() == "LEFT" and rowOf(7778).who:GetText() == "", "Ever done changed")
		for _, name in ipairs({ "Quest Record", "Weekly Progress" }) do
			local b = assert(buttonShown(name), "no switch")
			assert(6.5 * #name + 16 <= b:GetWidth(), name .. " doesn't fit")
		end
		assert(buttonShown("Quest Record"):GetWidth() + buttonShown("Weekly Progress"):GetWidth() < J.RAIL_WIDE, "the switch is wider than the sidebar")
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
	t.step("Account: every character's own check", function ()
		press("Weekly Progress")
		assert(JournalCharDB.questTab.record == "reset" and asked("^QSTR:%d+:E:Z$") == 1 and asked("^Z:%d+:40:E:Z:R$") == 1, "not asked")
		assert(rowOf(7778) and rowOf(7780) and rowOf(7781) and not rowOf(167) and not rowOf(9999) and not textShown("^The Defias Brotherhood"), "not only daily and weekly quests")
		assert(not railRow(1519) and count(40) == "2/3" and count(12) == "0/1" and count("ZE") == "2/4", "the counts: " .. count(40))
		local who = rowOf(7778).who:GetText()
		assert(checks(who) == 3 and who:find("Zo") and who:find("Bo") and who:find("Do") and not who:find("Ka") and who:find("+1", 1, true), "three names, then +n: " .. who)
		assert(who:find("|cff68ccefBo|r", 1, true) or who:find("|cff%x+Bo|r"), "no class color")
		assert(icon(7778):find("DailyQuestIcon"), "Tester can still take it: " .. icon(7778))
		assert(icon(7780) == "nil" and icon(7781) == "nil", "a mark on what can't be taken")
		assert(rowOf(7780).who:GetText() == "" and rowOf(7780):GetHeight() < rowOf(7778):GetHeight(), "a line of names with nobody in it")
		local tip = hover(7778)
		assert(checks(tip) == 4 and tip:find("Ka") and tip:find("Tester.*not done"), "the hover: " .. tip)
		assert(hover(7781):find("Bo.*not done, can't do it"), "who can't do it")
		pick(7778)
		assert(textShown("^TODAY$") and textShown("ReadyCheck%-Ready.*Ka") and textShown("ReadyCheck%-NotReady.*Tester.*not done"), "the pane")
		assert(not textShown("Done by:"), "what was ever done, in the pane")
		pick(7780)
		assert(textShown("^THIS WEEK$"), "a weekly quest's pane")
		assert(textShown("Daily quests today: 7 / 25") and textShown("Daily: resets in 1h 59m") and textShown("Weekly: resets in 3d"), "the band")
		local fold = assert(buttonShown("   Collapse all"), "no fold button for the sections")
		fold.__scripts.OnClick(fold)
		tick(0.5)
		assert(not rowOf(7778) and buttonShown("   Expand all"), "the sections stay open")
		fold.__scripts.OnClick(fold)
		tick(0.5)
		assert(rowOf(7778) and buttonShown("   Collapse all"), "the sections stay closed")
	end)
	t.step("Horde and Alliance: only that faction's characters", function ()
		view("H")
		local who = rowOf(7778).who:GetText()
		assert(checks(who) == 2 and who:find("Zo") and who:find("Do") and not who:find("Bo") and count(40) == "2/3", "Horde: " .. who)
		assert(not hover(7778):find("Tester"), "the other faction in the hover")
		view("A")
		who = rowOf(7778).who:GetText()
		assert(checks(who) == 2 and who:find("Bo") and who:find("Ka") and not who:find("Zo") and not rowOf(7781) and count(40) == "1/2", "Alliance: " .. who)
	end)
	t.step("Character: a check, the !, or nothing", function ()
		view("C")
		assert(icon(7778):find("DailyQuestIcon") and icon(7780) == "nil" and rowOf(7778).who:GetText() == "" and count(40) == "0/2", "the ! and nothing: " .. icon(7778))
		assert(not rowOf(7778).check:IsShown(), "a check from another day")
		assert(status(7780) == "Needs level 10", "the hover's reason: " .. status(7780))
		clickRail(12)
		assert(icon(7782) == "nil" and status(7782) == "Not offered today", "done on an earlier day, resting today: " .. status(7782))
		clickRail(40)
		-- turned in
		local before = asked("^QSTR")
		SERVER.did[1] = { 7778 }
		completed = 8
		t.fire("QUEST_LOG_UPDATE")
		tick(8)
		assert(asked("^QSTR") == before + 1, "not asked again after a turn-in")
		assert(check(7778):find("ReadyCheck%-Ready") and icon(7778) == "nil" and count(40) == "1/2" and status(7778) == "Done today" and textShown("today: 8 / 25"), "the check")
		view("E")
		local who = rowOf(7778).who:GetText()
		assert(who:find("Tester") and icon(7778) == "nil" and check(7778) == "none", "Tester's check is not beside the name: " .. who .. icon(7778))
		J.SetFilterShown("quests", "done", false)
		assert(not rowOf(7778) and rowOf(7780), "the filter Done")
		J.ResetFilters("quests")
		J.SetFilterShown("quests", "daily", false)
		assert(rowOf(7778), "the filter for daily quests empties the record")
		J.ResetFilters("quests")
	end)
	t.step("the search, and the order by source", function ()
		local box = find(function (f) return f.__kind == "EditBox" and rawget(f, "hint") and f.hint.__text == "Search" and f:IsVisible() end)
		box:SetText("thing")
		tick(1)
		assert(asked("^X:%d+:thing:E:Z:R$") == 1 and rowOf(7778) and textShown("^Daily and weekly quests whose name"), "the search")
		box:SetText("")
		tick(1)
		JournalCharDB.questTab.order = "S"
		J.Fire("SECTION_SERVER")
		tick(1)
		assert(asked("^QSTR:%d+:E:S$") == 1 and rowOf(7778) and count("SWorld") == "2/4", "by source")
		JournalCharDB.questTab.order = "Z"
		J.Fire("SECTION_SERVER")
		tick(1)
	end)
	t.step("a rotation: one quest completes the set", function ()
		local function again() J.Fire("QUESTS_CHANGED") tick(6) end
		local function header() return find(function (f) return f.__kind == "Button" and f:IsVisible() and rawget(f, "count") and rawget(f, "name") and f.name:GetText() == "Guard Thomas: one of 3 each day" end) end
		-- 7791 to 7793 are a pool's; 7793 and 7778 an exclusive group: 7778, done by four, covers 7793 and says nothing of the others
		SERVER.sets = { "S,500,7791,7792", "S,500,7793" }
		again()
		assert(header() and header().count:GetText() == "" and icon(7791):find("DailyQuestIcon") and icon(7792) == "nil" and status(7792) == "Not offered today", "nobody did it")
		local before = count(40)
		SERVER.did[2] = { 7778, 7781, 7791 }
		table.insert(SERVER.sets, "N,7791,Stew 1")
		again()
		assert(count(40) == (tonumber(before:match("^%d+")) + 3) .. before:match("/.*"), "the set doesn't count as done: " .. before .. " to " .. count(40))
		assert(header().count:GetText():find("Done"), "the section doesn't say so")
		assert(check(7791):find("ReadyCheck%-Ready") and icon(7791) == "nil" and not dim(7791) and rowOf(7791).who:GetText():find("Zo"), "the one that was done")
		for _, id in ipairs({ 7792, 7793 }) do
			assert(check(id):find("ReadyCheck%-Ready") and icon(id) == "nil" and dim(id) and rowOf(id).who:GetText():find("Covered by Stew 1", 1, true) and status(id) == "Done today with Stew 1", "the rest: " .. status(id))
		end
		assert(hover(7792):find("One of 3 each day", 1, true) and hover(7792):find("Zo.*did Stew 1") and hover(7792):find("Bo.*not done"), "its hover: " .. hover(7792))
		pick(7792)
		assert(textShown("^ROTATION$") and textShown("^One of 3 each day") or textShown("One of 3 each day%.|r$"), "the pane")
		J.SetFilterShown("quests", "done", false)
		assert(not rowOf(7791) and not rowOf(7792), "the filter Done")
		J.ResetFilters("quests")
		-- only the character's own in its own view
		view("C")
		assert(icon(7792) == "nil" and icon(7791):find("DailyQuestIcon"), "another character's in the character's own view")
		view("E")
		-- a set shared with one of them isn't passed on to the others
		SERVER.did[2] = { 7778, 7781 }
		SERVER.sets = { "S,500,7791,7792,7793", "S,100000600,7778,7793", "N,7778,Daily Thing" }
		again()
		assert(status(7793) == "Done today with Daily Thing" and status(7792) == "Not offered today", "passed on: " .. status(7792))
		SERVER.sets = nil
		again()
	end)
	t.step("a reset while the page is open", function ()
		SERVER.daily = 30
		t.fire("QUEST_LOG_UPDATE")
		tick(8)
		assert(textShown("Daily: resets in 2%ds"), "seconds")
		local before = asked("^QSTR")
		SERVER.did, SERVER.daily, completed = {}, 86400, 0
		tick(20)
		assert(asked("^QSTR") == before, "asked before the reset")
		tick(20)
		assert(asked("^QSTR") == before + 1, "asked " .. asked("^QSTR") - before .. " times after the reset")
		assert(count(40) == "0/3" and rowOf(7778).who:GetText() == "" and icon(7778):find("DailyQuestIcon") and textShown("today: 0 / 25") and textShown("Daily: resets in 23h"), "after the reset")
	end)
	t.step("back to Ever done, OpenDailyQuests, and Back", function ()
		press("Quest Record")
		assert(JournalCharDB.questTab.record == "ever" and count(40) == "3/44" and rowOf(7778).check:IsShown() and not textShown("resets in"), "Ever done didn't come back as it was")
		J.OpenSection("dungeons", true)
		tick(0.5)
		assert(Journal.OpenDailyQuests() == true, "refused")
		tick(1)
		assert(J.view.section == "quests" and JournalCharDB.questTab.record == "reset" and rowOf(7780), "not opened")
		assert(Journal.OpenQuest(167), "OpenQuest")
		tick(1)
		assert(rowOf(167) and JournalCharDB.questTab.record == "ever", "a link to a quest that is neither daily nor weekly")
		Journal.Back()
		tick(1)
		assert(rowOf(7780) and JournalCharDB.questTab.record == "reset", "Back forgot the record")
		press("Quest Record")
		assert(Journal.OpenDailyQuests() and true, "refused on the page itself")
		tick(1)
		assert(rowOf(7780), "not opened from the page itself")
		J.frame:Hide()
		assert(Journal.OpenDailyQuests() == true, "refused with the window closed")
		tick(1)
		assert(J.frame:IsShown() and rowOf(7780), "not opened with the window closed")
	end)
	t.step("no page, and a server without the command", function ()
		press("Quest Record")
		local flags = J.flags
		J.flags = flags - J.HELLO_QUESTS
		assert(Journal.OpenDailyQuests() == false and JournalCharDB.questTab.record == "ever", "no Quests page")
		J.flags = flags
		SERVER.old = true
		tick(6)
		press("Weekly Progress")
		tick(1)
		assert(not buttonShown("Weekly Progress") and not buttonShown("Quest Record"), "the switch stays")
		assert(count(40) == "3/44" and rowOf(7778), "the page is lost")
		assert(Journal.OpenDailyQuests() == false, "opens what the server can't tell")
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
		local create, order = J.CreateDividers, ""
		J.CreateDividers = function (parent)
			local d = create(parent)
			local put, reset = d.Put, d.Reset
			function d:Reset() order = "" reset(self) end
			function d:Put(text, ...) order = order .. (order ~= "" and " " or "") .. text return put(self, text, ...) end
			return d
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
		assert(order == "PROGRESS SOURCE OBJECTIVES REWARDS", "the pane's order: " .. order)
		J.CreateDividers, J.flags = create, flags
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

-- "Today and this week" on the Quests page (QuestTab.lua, TofuQuestLog.lua, Quests.lua, Data.lua) on the smoke test's stand-in for the game: the switch and its saved choice, the marks and counts of all four views, the search, the band's times and today's count, asking again at a reset and after a turn-in, Journal.OpenDailyQuests, Back, and a server without the command. Runs addon_smoke_test.lua with its own server answers (field order as src/JournalQuests.cpp sends it) and its own steps in place of the others. Run: lua tools/quest_daily_test.lua addon/Journal (Lua 5.3 or later); expected: quest daily test OK.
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
	for _, c in ipairs(CHARACTERS) do
		local did = {}
		for _, q in ipairs(SERVER.did[c[1]] or {}) do if q ~= 7781 or horde ~= "" then table.insert(did, q) end end
		if inView(c) and #did > 0 then table.insert(rows, "D," .. c[1] .. "," .. table.concat(did, ",")) end
	end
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
	local function count(id) local c = railRow(id).category return c.done .. "/" .. c.total end
	local function hover(id) local r = rowOf(id) r.__scripts.OnEnter(r) return table.concat(t.tip(), "\n") end
	local function pick(id) local r = rowOf(id) r.__scripts.OnClick(r) tick(0.5) end
	local function status(id) return (J.QuestLook.statusOf(rowOf(id).quest, J.ViewFor("quests"))) end

	t.step("Ever done is the default and asks nothing new", function ()
		J.OpenSection("quests", true)
		tick(1)
		assert(rowOf(166) or textShown("^The Defias Brotherhood"), "the page as it was")
		assert(asked("^QSTR") == 0 and asked(":R$") == 0, "the record asked without need")
		assert(count(40) == "3/44" and rowOf(7778).check:IsShown() and rowOf(7778).who:GetText() == "", "Ever done changed")
		for _, name in ipairs({ "Ever done", "Today and this week" }) do
			local b = assert(buttonShown(name), "no switch")
			assert(6.5 * #name + 16 <= b:GetWidth(), name .. " doesn't fit")
		end
		assert(buttonShown("Ever done"):GetWidth() + buttonShown("Today and this week"):GetWidth() < J.RAIL_WIDE, "the switch is wider than the sidebar")
		assert(not textShown("resets in"), "the resets in Ever done")
	end)
	t.step("Account: every character's own check", function ()
		press("Today and this week")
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
		assert(textShown("^Today$") and textShown("ReadyCheck%-Ready.*Ka") and textShown("ReadyCheck%-NotReady.*Tester.*not done"), "the pane")
		assert(not textShown("Done by:"), "what was ever done, in the pane")
		pick(7780)
		assert(textShown("^This week$"), "a weekly quest's pane")
		assert(textShown("Daily quests today: 7 / 25") and textShown("Daily: resets in 1h 59m") and textShown("Weekly: resets in 3d"), "the band")
		assert(not find(function (f) return f.__kind == "Button" and f:IsVisible() and (f.__text or ""):find("pand all") or f.__kind == "Button" and f:IsVisible() and (f.__text or ""):find("lapse all") end), "a fold button with nothing to fold")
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
		assert(icon(7778):find("ReadyCheck%-Ready") and count(40) == "1/2" and status(7778) == "Done today" and textShown("today: 8 / 25"), "the check")
		view("E")
		local who = rowOf(7778).who:GetText()
		assert(who:find("Tester") and icon(7778) == "nil", "Tester's check is not beside the name: " .. who .. icon(7778))
		J.SetFilterShown("quests", "done", false)
		assert(not rowOf(7778) and rowOf(7780), "the filter Done")
		J.ResetFilters("quests")
		J.SetFilterShown("quests", "daily", false)
		assert(rowOf(7778), "the filter for daily quests empties the record")
		J.ResetFilters("quests")
	end)
	t.step("the search, and the order by source", function ()
		local box = find(function (f) return f.__kind == "EditBox" and rawget(f, "hint") and f.hint:GetText() == "Search quests" end)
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
		press("Ever done")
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
		press("Ever done")
		assert(Journal.OpenDailyQuests() and true, "refused on the page itself")
		tick(1)
		assert(rowOf(7780), "not opened from the page itself")
		J.frame:Hide()
		assert(Journal.OpenDailyQuests() == true, "refused with the window closed")
		tick(1)
		assert(J.frame:IsShown() and rowOf(7780), "not opened with the window closed")
	end)
	t.step("no page, and a server without the command", function ()
		press("Ever done")
		local flags = J.flags
		J.flags = flags - J.HELLO_QUESTS
		assert(Journal.OpenDailyQuests() == false and JournalCharDB.questTab.record == "ever", "no Quests page")
		J.flags = flags
		SERVER.old = true
		tick(6)
		press("Today and this week")
		tick(1)
		assert(not buttonShown("Today and this week") and not buttonShown("Ever done"), "the switch stays")
		assert(count(40) == "3/44" and rowOf(7778), "the page is lost")
		assert(Journal.OpenDailyQuests() == false, "opens what the server can't tell")
	end)
	if t.errors() == 0 then print("quest daily test OK") end
end

local run = assert(load(source, "smoke"))
run()

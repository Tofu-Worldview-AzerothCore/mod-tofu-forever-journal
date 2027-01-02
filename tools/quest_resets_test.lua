-- Weekly Progress on the Quests page (TofuQuestResets.lua, a page of core's template) on the smoke test's stand-in for the game: the switch, who did what in every view, a rotation as one line, the counts, the pane, the search, both orders, a reset while the page is open, OpenDailyQuests, Back, and a server without the record. Run as the other Lua tests; expected "quest resets test OK".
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
	local function rowOf(id) return find(function (f) return f.__kind == "Button" and type(rawget(f, "entry")) == "table" and f.entry.members and f.entry.id == id and f:IsVisible() end) end
	local function asked(pattern)
		local n = 0
		for _, msg in ipairs(t.sent) do if msg:find(pattern) then n = n + 1 end end
		return n
	end
	local function press(name) local b = assert(find(function (f) return rawget(f, "key") and rawget(f, "text") and type(f.text) == "table" and f.text.GetText and f.text:GetText() == name and f:IsVisible() end), "no switch " .. name) b.__scripts.OnClick(b) tick(1) end
	local function switchShown() return find(function (f) return rawget(f, "text") and type(f.text) == "table" and f.text.GetText and f.text:GetText() == "Weekly Progress" and f:IsVisible() end) end
	local function view(v) J.SetMasterView(v) tick(1) end
	local function checks(text) return select(2, text:gsub("ReadyCheck%-Ready", "")) end
	local function count(id) local c = railRow(id).category return c.done .. "/" .. c.total end
	local function desc(id) return rowOf(id).desc:GetText() end
	local function done(id) return tostring(rowOf(id).check:GetTexture()):find("ReadyCheck%-Ready") ~= nil end
	local function open(id) return rowOf(id).figure:GetText():find("DailyQuestIcon") ~= nil end
	local function hover(id) local r = rowOf(id) r.__scripts.OnEnter(r) return table.concat(t.tip(), "\n") end
	local function pick(id) local r = rowOf(id) r.__scripts.OnClick(r) tick(0.5) end
	local function page() return find(function (f) return rawget(f, "Page") and f.Page.key == "quests" end).Page end
	local function again() J.Fire("QUESTS_CHANGED") tick(6) end

	t.step("the switch, and Account: who did what", function ()
		J.OpenSection("quests", true)
		tick(1)
		assert(asked("^QSTR") == 0 and count(40) == "3/44", "the record asked without need")
		local function wide() local b = switchShown() local all = b:GetParent() return b:GetWidth() == (J.RAIL_WIDE + 2) / 2 and all:GetWidth() == J.RAIL_WIDE end
		assert(wide(), "the switch isn't as wide as the sidebar on Quest Record")
		press("Weekly Progress")
		assert(wide(), "the switch isn't as wide as the sidebar on Weekly Progress")
		assert(JournalCharDB.questTab.record == "reset" and asked("^QSTR:%d+:E:Z$") == 1, "not asked")
		if not rowOf(7778) then clickRail(40) tick(1) end
		assert(asked("^Z:%d+:40:E:Z:R$") == 1 and rowOf(7778) and rowOf(7780) and rowOf(7781), "the list")
		assert(not railRow(1519) and count(40) == "2/3" and count(12) == "0/1" and count("ZE") == "2/4", "the counts: " .. count(40))
		local who = desc(7778)
		assert(checks(who) == 3 and who:find("Zo") and who:find("Bo") and who:find("Do") and not who:find("Ka") and who:find("+1", 1, true), "three names, then +n: " .. who)
		assert(done(7778) and open(7778), "done by others, and Tester can still take it")
		assert(not done(7780) and not open(7780) and desc(7780):find("Needs level 10"), "a weekly out of reach: " .. desc(7780))
		assert(rowOf(7778).tags.used == 1 and rowOf(7778):GetHeight() == rowOf(7780):GetHeight(), "the tag, and rows of one height")
		local tip = hover(7778)
		assert(checks(tip) == 4 and tip:find("Ka") and tip:find("Tester.*not done") and hover(7781):find("Bo.*not done, can't do it"), "the hover: " .. tip)
		pick(7778)
		assert(textShown("^Today$") and textShown("ReadyCheck%-Ready.*Ka") and textShown("Resets in 1h 59m%.|r$") and not textShown("of 25 daily quests"), "the pane")
		local card = find(function (f) return rawget(f, "figure") and type(f.figure) == "table" and f.figure.GetText and f.figure:GetText() == "7 of 25" and f:IsVisible() end)
		assert(card and textShown("^Daily quests done today$"), "the day's count over the list")
		local set, said = GameTooltip.SetText, nil
		GameTooltip.SetText = function (_, text) said = text end
		card.__scripts.OnEnter(card)
		GameTooltip.SetText = set
		assert(said == "Counts this character only.", "the count's hover")
		pick(7780)
		assert(textShown("^This week$") and textShown("Resets in 3d %d+h%.|r$"), "a weekly quest's pane")
	end)
	t.step("Horde, Alliance, and Character", function ()
		view("H")
		assert(checks(desc(7778)) == 2 and not desc(7778):find("Bo") and count(40) == "2/3" and not hover(7778):find("Tester"), "Horde: " .. desc(7778))
		view("A")
		assert(checks(desc(7778)) == 2 and not desc(7778):find("Zo") and not rowOf(7781) and count(40) == "1/2", "Alliance: " .. desc(7778))
		view("C")
		assert(open(7778) and not done(7778) and count(40) == "0/2", "Character: a check from another day")
		clickRail(12) tick(1)
		assert(desc(7782):find("Not offered today"), "resting today: " .. desc(7782))
		clickRail(40) tick(1)
		local before = asked("^QSTR")
		SERVER.did[1] = { 7778 }
		completed = 8
		t.fire("QUEST_LOG_UPDATE")
		tick(8)
		assert(asked("^QSTR") == before + 1, "not asked again after a turn-in")
		assert(done(7778) and not open(7778) and count(40) == "1/2" and desc(7778):find("Done today"), "turned in: " .. desc(7778))
		pick(7778)
		assert(textShown("^8 of 25$"), "the day's count")
		view("E")
		assert(desc(7778):find("Tester") and not open(7778), "Tester's own")
		J.SetFilterShown("quests", "done", false)
		assert(not rowOf(7778) and rowOf(7780), "the filter Done")
		J.ResetFilters("quests")
		J.SetFilterShown("quests", "daily", false)
		assert(rowOf(7778), "the filter for daily quests empties the record")
		J.ResetFilters("quests")
	end)
	t.step("the search, its way back to the zone, and the order by source", function ()
		local box = find(function (f) return f.__kind == "EditBox" and rawget(f, "hint") and f.hint:GetText():find("^Search") and f:IsVisible() end)
		box:SetText("thing")
		tick(1)
		assert(asked("^X:%d+:thing:E:Z:R$") == 1 and rowOf(7778), "the search")
		pick(7780)
		local b = assert(find(function (f) return f.__kind == "Button" and f:IsVisible() and f.GetText and f:GetText() == "Show in quest list" end), "no way to its zone")
		b.__scripts.OnClick(b)
		tick(1)
		assert(not page().Searching() and page().org.Row() == 40 and page().picked.id == 7780 and JournalCharDB.questTab.record == "reset", "Show in")
		page().OpenAt("S", 40)
		tick(1)
		assert(asked("^QSTR:%d+:E:S$") == 1 and rowOf(7778) and count("SWorld") == "2/4", "by source")
		page().OpenAt("Z", 40)
		tick(1)
		assert(rowOf(7778), "back by zone")
	end)
	t.step("a rotation is one line that counts once", function ()
		SERVER.did[1] = nil
		again()
		local before = count(40)
		SERVER.sets = { "S,500,7791,7792,7793" }
		again()
		local done0, total0 = before:match("(%d+)/(%d+)")
		done0, total0 = tonumber(done0), tonumber(total0)
		assert(rowOf("set500") and not rowOf(7791) and count(40) == done0 .. "/" .. total0 + 1, "one line, one count: " .. count(40))
		local e = rowOf("set500").entry
		assert(#e.members == 3 and e.name == "Guard Thomas's rotation" and e.q.id == 7791 and not e.done and open("set500") and rowOf("set500").tags.used == 2, "what it shows")
		SERVER.did[2] = { 7778, 7781, 7792 }
		table.insert(SERVER.sets, "N,7792,Stew 2")
		again()
		assert(count(40) == done0 + 1 .. "/" .. total0 + 1 and done("set500") and rowOf("set500").entry.q.id == 7792 and desc("set500"):find("Zo") and desc("set500"):find("Stew 2"), "done: " .. desc("set500"))
		pick("set500")
		assert(textShown("^Rotation$") and textShown("One of 3 each day") and page().panel.pane.quest.id == 7792, "the pane")
		local other = assert(find(function (f) return f.__kind == "Button" and rawget(f, "title") and f:IsVisible() and (f.title:GetText() or ""):find("Stew 3") end), "the others")
		other.__scripts.OnClick(other)
		tick(0.5)
		assert(page().panel.pane.quest.id == 7793 and page().picked.id == "set500", "another quest of it in the pane")
		again()
		assert(page().panel.pane.quest.id == 7793, "a new answer drops the quest picked")
		J.SetFilterShown("quests", "done", false)
		assert(not rowOf("set500"), "the filter Done")
		J.ResetFilters("quests")
		view("C")
		assert(not done("set500") and open("set500"), "another character's in the character's own view")
		view("E")
		SERVER.did[2], SERVER.sets = { 7778, 7781 }, { "S,500,7791,7792,7793", "S,100000600,7778,7793", "N,7778,Daily Thing" }
		again()
		assert(not done("set500") and rowOf("set500").entry.q.id == 7791, "one that another set covers doesn't finish the rotation")
		SERVER.sets = nil
		again()
	end)
	t.step("a reset while the page is open", function ()
		pick(7778)
		SERVER.daily = 30
		t.fire("QUEST_LOG_UPDATE")
		tick(8)
		assert(textShown("Resets in 2%ds"), "seconds")
		local before = asked("^QSTR")
		SERVER.did, SERVER.daily, completed = {}, 86400, 0
		tick(20)
		assert(asked("^QSTR") == before, "asked before the reset")
		tick(20)
		assert(asked("^QSTR") == before + 1, "asked " .. asked("^QSTR") - before .. " times after the reset")
		assert(count(40) == "0/3" and not done(7778) and open(7778) and textShown("^0 of 25$"), "after the reset")
	end)
	t.step("Quest Record as it was, OpenDailyQuests, and Back", function ()
		press("Quest Record")
		assert(JournalCharDB.questTab.record == "ever" and count(40) == "3/44" and not rowOf(7778), "Quest Record")
		J.OpenSection("dungeons", true)
		tick(0.5)
		assert(Journal.OpenDailyQuests() == true, "refused")
		tick(1)
		assert(J.view.section == "quests" and rowOf(7780), "not opened")
		pick(7780)
		assert(Journal.OpenQuest(167), "OpenQuest")
		tick(1)
		assert(JournalCharDB.questTab.record == "ever" and not rowOf(7780), "a link to a quest that is neither")
		Journal.Back()
		tick(1)
		assert(rowOf(7780) and page().picked.id == 7780 and JournalCharDB.questTab.record == "reset", "Back forgot the record or the quest")
		J.frame:Hide()
		assert(Journal.OpenDailyQuests() == true, "refused with the window closed")
		tick(1)
		assert(J.frame:IsShown() and JournalCharDB.questTab.record == "reset" and page().picked, "not opened with the window closed")
	end)
	t.step("a server without the record", function ()
		press("Quest Record")
		local flags = J.flags
		J.flags = flags - J.HELLO_QUESTS
		assert(Journal.OpenDailyQuests() == false and JournalCharDB.questTab.record == "ever", "no Quests page")
		J.flags = flags
		SERVER.old = true
		tick(6)
		press("Weekly Progress")
		tick(1)
		assert(not switchShown() and count(40) == "3/44", "the switch stays, or the page is lost")
		assert(Journal.OpenDailyQuests() == false, "opens what the server can't tell")
	end)
	if t.errors() == 0 then print("quest resets test OK") end
end

local run = assert(load(source, "smoke"))
run()

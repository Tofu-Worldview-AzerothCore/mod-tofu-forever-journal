-- Finder & Progress (TofuFinder.lua, TofuLfd.lua) on the smoke test's stand-in for the game: the switch, the old sub-tab's key, the Dungeon Finder (roles, menu, a random dungeon, the list, the notices, Find Group), the lockouts by section, their hover, Reset Raids, and Reset Dungeons. Run: lua tools/finder_test.lua addon/Journal (Lua 5.3 or later); expected: finder test OK. It cuts the smoke test at its step "raids tab": keep it.
local dir = arg and arg[1] or "addon/Journal"
arg = { dir }
local function read(path) local f = assert(io.open(path)) local s = f:read("*a") f:close() return s end
local source = read("tools/addon_smoke_test.lua")
local mark = '\telseif cmd == "LFDL" then'
local at = assert(source:find(mark, 1, true), "addon_smoke_test.lua no longer answers LFDL")
source = source:sub(1, at - 1) .. '\telseif cmd == "LFDC" then CLEARS = (CLEARS or 0) + 1 FINDER, FINDER_ROWS = "3:60:2520:0:1:2500000:0:0", {} list("LFDC", req, "1:Your lockouts are cleared.", {})\n' .. source:sub(at)
local first = assert(source:find('\nstep("raids tab', 1, true), "addon_smoke_test.lua no longer has its raids step")
source = source:sub(1, first) .. [==[
CHECK({ step = step, tick = tick, find = find, textShown = textShown, buttonShown = buttonShown, sent = sent, tip = function () return table.concat(tipLines, "\n") end, errors = function () return errors end })
]==]
date = date or os.date
FINDER_ROWS = { "C,1,8,1,Tofumage", "S,1,6,0,P,1,2,8,0,1,0", "S,1,159,0,L,1,2,1,190000,0,0", "C,2,5,0,Tofupriest", "S,2,159,0,L,0,2,0,7200,0,0" }

function CHECK(t)
	local J, tick, textShown, buttonShown = Journal, t.tick, t.textShown, t.buttonShown
	local function press(b) b.__scripts.OnClick(b) tick(1) end
	local function switch(text) return t.find(function (f) return f.__kind == "Button" and f:IsVisible() and rawget(f, "text") and f.text.__text == text end) end
	local function row(name, who) return t.find(function (f) return rawget(f, "mode") and rawget(f, "who") and f:IsVisible() and f.name.__text == name and (f.who.__text or ""):find(who or "", 1, true) end) end
	local function bar(name) return t.find(function (f) return rawget(f, "caret") and rawget(f, "figure") and f:IsVisible() and f.text.__text == name end) end
	local reset, canReset = 0, true
	CanShowResetInstances, ResetInstances = function () return canReset end, function () reset = reset + 1 end
	J.Confirm = function (text, accept, run) ASKED = text run() end

	t.step("the switch, and the key of the old sub-tab", function ()
		J.OpenSection("dungeons", true)
		tick(1)
		assert(switch("Instance Record") and switch("Finder & Progress"), "no switch over the list")
		press(switch("Finder & Progress"))
		assert(J.view.section == "dungeons" and J.view.page == "finder" and switch("Instance Record"), "the switch")
		assert(not t.find(function (f) return f.__kind == "Button" and f.__parent == J.subBar and (f.__text or ""):find("Dungeon Finder") and f:IsVisible() end), "the sub-tab is still there")
		Journal.Back() tick(1)
		assert(J.view.page == "home", "Back")
		assert(J.OpenSection("lfd") and J.view.page == "finder" and J.frame:IsShown(), "the key opens it")
		J.OpenSection("lfd")
		assert(not J.frame:IsShown(), "the key again closes the Journal")
		J.OpenSection("lfd") tick(1)
		J.OpenSection("dungeons", true) tick(1)
		assert(J.view.page == "home", "a click on the sub-tab leads to the list")
	end)

	local function role(name) return t.find(function (f) return rawget(f, "def") and rawget(f, "cover") and f:IsVisible() and f.name.__text == name end) end
	local function dungeon(name) return t.find(function (f) return rawget(f, "caret") and rawget(f, "heroic") and f:IsVisible() and f.name.__text == name end) end
	local function check(b) b.check:SetChecked(not b.check:GetChecked()) b.check.__scripts.OnClick(b.check) tick(1) end
	local function said() local all = table.concat(LFG.said, ", ") LFG.said = {} return all end
	local function art(file) return t.find(function (f) return f.__kind == "Texture" and f:IsVisible() and tostring(f.__texture):find(file, 1, true) end) end
	local function reopen() local host = role("Tank") or t.find(function (f) return rawget(f, "def") and rawget(f, "cover") end) host = host.__parent.__parent host:Hide() host:Show() tick(1) end -- the client hides and shows it with the page
	local menu
	EasyMenu = function (items) menu = items end
	local function choose(name) -- through the dropdown
		local b = t.find(function (f) return f.__kind == "Button" and f:IsVisible() and (f.__text == "Random Lich King Heroic" or f.__text == "Random Classic Dungeon" or f.__text == "Specific Dungeons") end)
		b.__scripts.OnClick(b)
		for _, item in ipairs(menu) do if item.text == name then if item.func then item.func() end tick(1) return item end end
		error("not in the menu: " .. name)
	end

	t.step("the Dungeon Finder: roles and a random dungeon", function ()
		LFG.said = {}
		J.OpenSection("lfd", true) tick(1)
		reopen()
		assert(said():find("RequestLFDPlayerLockInfo", 1, true), "the locks aren't asked for")
		assert(textShown("^You are not in the queue%.$"), "the queue")
		assert(J.stockButton:IsEnabled(), "Stock is gray on the finder's view")
		assert(role("Tank").check:GetChecked() and role("Tank").can and not role("Healer").can and not role("Healer").check:IsShown() and role("Guide").can, "the roles")
		check(role("Damage"))
		assert(LFG.roles[2] and LFG.roles[4] and not LFG.roles[1] and said() == "roles", "a role")
		assert(textShown("^Random Dungeon$") and textShown("^Emblem of Frost$") and textShown("^Money:  22") and textShown("^Experience:  4,000$") and art("BACKGROUND-HEROIC"), "the best random dungeon")
		LFG.done = true
		choose("Random Classic Dungeon")
		assert(textShown("subsequent to the first") and art("BACKGROUND-QUESTPAPER"), "the other one, done today")
		press(buttonShown("Find Group"))
		assert(said() == "ClearAllLFGDungeons, SetLFGDungeon 258, JoinLFG", "Find Group")
		LFG.random[261] = nil
		local closed = choose("Random Lich King Heroic")
		assert(closed.disabled and closed.tooltipText:find("gear", 1, true), "a closed one")
	end)

	t.step("the Dungeon Finder: the list", function ()
		choose("Specific Dungeons")
		assert(art("BACKGROUND-DUNGEONWALL") and not textShown("^Random Dungeon$"), "the pane")
		local mines, library = assert(dungeon("The Deadmines")), dungeon("Scarlet Monastery - Library")
		assert(mines.check:GetChecked() and mines.level.__text == "(15 - 25)" and dungeon("Classic Dungeons").check:GetChecked(), "a dungeon")
		assert(library.lock:IsShown() and not library.check:IsShown(), "a lock")
		library.__scripts.OnEnter(library)
		assert(t.tip():find("better gear", 1, true), "why it is locked: " .. t.tip())
		press(dungeon("Ahn'kahet: The Old Kingdom"))
		assert(LFGEnabledList[204] and dungeon("Lich King Heroic").check:GetChecked() and dungeon("Lich King Heroic").heroic:IsShown(), "a click on a dungeon ticks it")
		press(dungeon("Classic Dungeons"))
		assert(not dungeon("The Deadmines") and dungeon("Lich King Heroic"), "a group folds")
		press(buttonShown("Find Group"))
		assert(said() == "ClearAllLFGDungeons, SetLFGDungeon 204, SetLFGDungeon 6, JoinLFG", "a folded group is joined too")
		press(buttonShown("   Collapse all"))
		assert(not dungeon("Ahn'kahet: The Old Kingdom"), "Collapse all")
		press(buttonShown("   Expand all"))
		assert(dungeon("The Deadmines") and dungeon("Ahn'kahet: The Old Kingdom"), "Expand all")
		LFG.mode, LFGQueuedForList = "queued", { [6] = true }
		tick(1) choose("Specific Dungeons")
		assert(dungeon("The Deadmines").check:GetChecked() and not dungeon("Ahn'kahet: The Old Kingdom").check:GetChecked() and not dungeon("The Deadmines").check:IsEnabled() and not role("Tank").check:IsEnabled(), "in the queue")
		press(buttonShown("Leave Queue"))
		assert(said() == "LeaveLFG", "Leave Queue")
		LFG.mode = nil
	end)

	t.step("the Dungeon Finder: the notices", function ()
		LFG.cooldown = GetTime() + 600
		tick(1)
		assert(not textShown("You recently queued"), "the cooldown is over the list too")
		choose("Random Classic Dungeon")
		assert(textShown("You recently queued") and textShown("^9 Min$"), "the cooldown")
		LFG.cooldown, LFG.deserter = nil, GetTime() + 600
		choose("Specific Dungeons")
		assert(textShown("You recently deserted"), "a deserter")
		LFG.deserter, LFG.mode = nil, "listed" tick(1)
		assert(textShown("Raid Browser") and not buttonShown("Find Group"):IsEnabled(), "listed")
		LFG.mode, LFG.lost = nil, true tick(1)
		assert(textShown("finish |cffffffffGundrak") and not buttonShown("Find Group"):IsEnabled(), "a lost member")
		press(buttonShown("Yes"))
		assert(said() == "PartyLFGStartBackfill", "Yes")
		press(buttonShown("Hide"))
		assert(not textShown("Gundrak") and buttonShown("Find Group"):IsEnabled(), "Hide")
		LFG.lost = nil
		local party, leader = GetNumPartyMembers, IsPartyLeader
		GetNumPartyMembers, IsPartyLeader, LFG.tired = function () return 2 end, function () return true end, true
		choose("Random Classic Dungeon")
		assert(textShown("One of your group members has recently queued") and textShown("On Cooldown") and buttonShown("Join as Party"), "a tired member")
		GetNumPartyMembers, IsPartyLeader, LFG.tired = party, leader, nil
		local level = UnitLevel
		UnitLevel = function () return 10 end
		choose("Specific Dungeons")
		assert(textShown("opens at level 15") and not buttonShown("Find Group"), "too low")
		UnitLevel = level
		J.Show({ page = "home" })
		assert(not J.stockButton:IsEnabled(), "Stock isn't gray on the list")
		J.Show({ page = "finder" }) reopen()
		assert(buttonShown("Find Group"), "back at the level")
	end)

	t.step("where everything stands", function ()
		assert(textShown("3|r of |cffffffff60|r") and textShown("free again in 42m"), "the hour")
		assert(tonumber(bar("Locked").figure.__text) == 2 and tonumber(bar("In Progress").figure.__text) == 1 and bar("Fresh"), "the sections")
		local own = assert(row("Naxxramas", "Tofumage"), "a lockout")
		assert(own.state.__text == "Locked 1/2, 2d 4h" and row("Naxxramas", "Tofupriest").state.__text == "Locked 0/2, 2h 0m", own.state.__text)
		assert(row("Deadmines").state.__text == "In progress 1/2", row("Deadmines").state.__text)
		row("Deadmines").__scripts.OnEnter(row("Deadmines")) tick(1)
		assert(t.tip():find("Mr. Smite", 1, true) and t.tip():find("Reset Dungeons or Reset Raids", 1, true), t.tip())
		local n = tonumber(bar("Fresh").figure.__text)
		press(bar("Fresh"))
		local fresh = 0
		t.find(function (f) if rawget(f, "mode") and rawget(f, "who") and f:IsVisible() and not f.run then fresh = fresh + 1 end end)
		assert(n > 0 and fresh == n, fresh .. " fresh rows of " .. n)
	end)

	t.step("Reset Dungeons and Reset Raids", function ()
		press(buttonShown("Reset Dungeons")) tick(2)
		assert(reset == 1, "the game's reset")
		canReset = false
		local inside = IsInInstance
		IsInInstance = function () return 1, "party" end
		buttonShown("Reset Dungeons").__scripts.OnEnter(buttonShown("Reset Dungeons"))
		assert(t.tip():find("outside", 1, true), t.tip())
		IsInInstance = inside
		local clear = assert(buttonShown("Reset Raids: 250g"), "the price")
		assert(clear:IsEnabled(), "gray with something to clear")
		press(clear) tick(7)
		assert(CLEARS == 1 and ASKED:find("250", 1, true), "asked, then cleared")
		assert(tonumber(bar("Locked").figure.__text) == 0 and tonumber(bar("In Progress").figure.__text) == 0 and not buttonShown("Reset Raids: 250g"):IsEnabled() and not buttonShown("Reset Dungeons"):IsEnabled(), "after it")
	end)

	assert(t.errors() == 0, t.errors() .. " error(s)")
	print("finder test OK")
end

assert(load(source, "@tools/addon_smoke_test.lua"))()

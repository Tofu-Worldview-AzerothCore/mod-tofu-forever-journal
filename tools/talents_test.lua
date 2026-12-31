-- The Talents page (TofuTalents.lua) on the smoke test's stand-in for the game: three trees with ranks and the lines between talents, points planned, taken back, and learned after a question, the second specialization, the pet's tree, glyphs, the talent sets (lists, comparing, and every button), and the game's own preview option put back. Run: lua tools/talents_test.lua addon/Journal (Lua 5.3 or later); expected: talents test OK.
local dir = arg and arg[1] or "addon/Journal"
arg = { dir }
local function read(path) local f = assert(io.open(path)) local s = f:read("*a") f:close() return s end
local source = read("tools/addon_smoke_test.lua")
local first = assert(source:find('\nstep("raids tab', 1, true), "addon_smoke_test.lua no longer has its raids step")
local a = source:find('	elseif cmd == "SVCB" then', 1, true) or assert(source:find('	elseif cmd == "SVCS" then', 1, true), "addon_smoke_test.lua no longer has its SVCS answer")
source = source:sub(1, a - 1) .. [==[
	elseif cmd == "SVCB" then
		local rows = SETS[msg:match("^SVCB:%d+:(%a)")]
		list("SVCB", req, #rows .. ":1:0:0:" .. EQUIPPED .. ":" .. DUAL, rows)
	elseif cmd == "SVCD" then
		list("SVCD", req, "", BUILDS[msg:match("^SVCD:%d+:(.+)$")])
]==] .. source:sub(a)
first = assert(source:find('\nstep("raids tab', 1, true))
SETS = {
	c = { "7,1,Raid,Tester,80,7,0,0,1,1", "7,2,Solo,Tester,80,6,0,0,0,1" },
	a = { "7,1,Raid,Tester,80,7,0,0,1,1", "8,0,Alt 9/0/0,Alt,80,9,0,0,0,0" },
	s = { "9,4,Deep,Friend,80,9,0,0,0,0", "A,9,4,Copy of Deep", "A,9,4,Alt 9/0/0", "7,1,Raid,Tester,80,7,0,0,1,1" },
}
BUILDS = { ["7:2"] = { "T,1001,5", "T,1002,1", "G,1,58", "G,2,0" }, ["9:4"] = { "T,1001,5", "T,1002,3", "T,1003,1" }, ["8:0"] = { "T,1001,5" }, ["7:1"] = { "T,1001,5", "T,1002,2" } }
EQUIPPED, DUAL = "Raid", "10000000:40"
source = source:sub(1, first) .. "\nCHECK({ step = step, tick = tick, textShown = textShown, fire = fire, popup = function () return popup end, sent = sent, errors = function () return errors end })\n"
date = date or os.date

function CHECK(t)
	local J, tick, step = Journal, t.tick, t.step
	local did, level, active, points, pet = {}, 80, 1, 3, false
	-- name, tier, column, rank, most, needs { tier, column }
	local TREE = { { "Improved Fireball", 1, 2, 5, 5 }, { "Ignite", 2, 2, 2, 3, { 1, 2 } }, { "Beside", 2, 3, 0, 1, { 2, 2 } }, { "Deep", 3, 1, 0, 2, { 1, 2 } }, { "Improved Fire and Frost Resistance", 9, 4, 0, 1 } }
	local plan = {}
	local function planned(group) local n = 0 if group == active then for _, v in pairs(plan) do n = n + v end end return n end
	local cvar = "0"
	GetCVar = function () return cvar end
	SetCVar = function (n, v) if n == "previewTalents" then cvar = v end end
	UnitLevel = function () return level end
	UnitExists = function (u) return u == "pet" and pet end
	GetNumTalentGroups = function (_, p) return p and 1 or 2 end
	GetActiveTalentGroup = function (_, p) return p and 1 or active end
	GetNumTalentTabs = function (_, p) return p and (pet and 1 or 0) or 3 end
	GetNumTalents = function (tab) return tab == 1 and #TREE or 0 end
	GetTalentTabInfo = function (tab, _, p, g) return p and "Ferocity" or ({ "Arcane", "Fire", "Frost" })[tab], "icon", tab == 1 and g == 1 and 7 or 0, "MageFire", tab == 1 and planned(g) or 0 end
	GetTalentInfo = function (_, i, _, _, g) local x = TREE[i] local r = g == 1 and x[4] or 0 return x[1], "i", x[2], x[3], r, x[5], nil, 1, r + (g == active and plan[i] or 0), 1 end
	GetTalentPrereqs = function (_, i) local n = TREE[i][6] if n then return n[1], n[2], 1, 1 end end
	GetUnspentTalentPoints = function () return points end
	GetGroupPreviewTalentPointsSpent = function (_, g) return planned(g) end
	AddPreviewTalentPoints = function (tab, i, n) plan[i] = (plan[i] or 0) + n t.fire("PREVIEW_TALENT_POINTS_CHANGED") end
	ResetGroupPreviewTalentPoints = function () plan = {} t.fire("PREVIEW_TALENT_POINTS_CHANGED") end
	LearnPreviewTalents = function (p) table.insert(did, "learn " .. tostring(p)) end
	SetActiveTalentGroup = function (g) table.insert(did, "use " .. g) end
	IsCurrentSpell = function () end
	IsControlKeyDown = function () return false end
	GetGlyphSocketInfo = function (id) local minor = id % 2 == 0 return id ~= 6, minor and 2 or 1, id == 1 and 57 or nil end
	local info = GetSpellInfo
	GetSpellInfo = function (id) if id == 57 then return "Glyph of Fireball", "", "g" end return info(id) end

	local function talent(tree, name)
		for i = 1, tree.talents.used do local b = tree.talents.items[i] if TREE[b.index][1] == name then return b end end
	end
	local function press(b, button) b.__scripts.OnClick(b, button or "LeftButton") tick(0.3) end

	step("three trees with ranks, and lines to what a talent needs", function ()
		assert(J.OpenTab("talents")) tick(0.5)
		local T = J.Talents
		assert(T.trees[3]:IsShown() and t.textShown("^Arcane$") and T.tabs[1]:GetText():find("Primary (7 / 0 / 0)", 1, true) and T.tabs[2]:GetText():find("Secondary (0 / 0 / 0)", 1, true))
		assert(cvar == "1", "the preview is off")
		assert(talent(T.trees[1], "Ignite").rank:GetText() == "2" and talent(T.trees[1], "Beside").border:IsShown())
		assert(not talent(T.trees[1], "Improved Fire and Frost Resistance").border:IsShown(), "a tier not reached is open")
		-- Down; across; and across, then down.
		assert(T.trees[1].heads.used == 3 and T.trees[1].lines.used == 4, "lines " .. T.trees[1].lines.used)
		assert(not T.controls.learn:IsEnabled() and t.textShown("3 points to place"))
	end)
	step("Shift-click links a talent and a glyph, and opens the chat when no box is open", function ()
		local T, link, glyph, shift, insert, open, put = J.Talents, GetTalentLink, GetGlyphLink, IsModifiedClick, ChatEdit_InsertLink, ChatFrame_OpenChat, nil
		GetTalentLink = function (_, i) return "|Htalent:" .. 1000 + i .. ":1|h[x]|h" end
		GetGlyphLink = function (i) return i == 1 and "|Hglyph:1|h[x]|h" or "" end
		IsModifiedClick = function (what) return what == nil or what == "CHATLINK" end
		ChatEdit_InsertLink = function () return false end
		ChatFrame_OpenChat = function (text) put = text end
		press(talent(T.trees[1], "Ignite")) assert(put and put:find("talent:1002", 1, true) and next(plan) == nil, "the talent: " .. tostring(put))
		put = nil press(T.glyphs[1]) assert(put == "|Hglyph:1|h[x]|h", "the glyph: " .. tostring(put))
		put = nil press(T.glyphs[2]) assert(put == nil, "an empty glyph slot")
		GetTalentLink, GetGlyphLink, IsModifiedClick, ChatEdit_InsertLink, ChatFrame_OpenChat = link, glyph, shift, insert, open
	end)
	step("another page shows a talent", function ()
		local link = GetTalentLink
		GetTalentLink = function (tab, i) return tab == 1 and "|Htalent:" .. 1000 + i .. ":1|h[x]|h" or nil end
		J.OpenSection("dungeons", true) tick(0.5)
		assert(J.HasTalent(1002) and not J.HasTalent(5) and not J.ShowTalent(5), "another class's talent")
		assert(J.ShowTalent(1002)) tick(0.5)
		local T = J.Talents
		assert(J.IsTabShown("talents") and talent(T.trees[1], "Ignite").found:IsShown() and not talent(T.trees[1], "Beside").found:IsShown(), "not lit up")
		J.OpenSection("dungeons", true) tick(0.5) J.OpenTab("talents") tick(0.5)
		assert(not talent(T.trees[1], "Ignite").found:IsShown(), "still lit up")
		GetTalentLink = link
	end)
	step("points are planned, taken back, cleared, and learned after a question", function ()
		local T = J.Talents
		press(talent(T.trees[1], "Ignite"))
		press(talent(T.trees[1], "Beside"))
		assert(talent(T.trees[1], "Ignite").rank:GetText() == "3" and t.textShown("2 planned") and t.textShown("^1 point to place"))
		press(talent(T.trees[1], "Ignite"), "RightButton")
		assert(talent(T.trees[1], "Ignite").rank:GetText() == "2")
		press(T.controls.learn)
		assert(#did == 0, "it doesn't ask")
		t.popup().data.run()
		assert(did[1] == "learn nil", did[1])
		press(T.controls.reset)
		assert(not T.controls.reset:IsEnabled())
	end)
	step("Ctrl plans and takes back every rank, a tree clears its own plan, and no talent hides under a click", function ()
		local T, ctrl, hidden = J.Talents, IsControlKeyDown, 0
		local deep = talent(T.trees[1], "Deep")
		local hide = deep.Hide
		deep.Hide = function (...) hidden = hidden + 1 return hide(...) end
		assert(not T.trees[1].undo:IsShown(), "nothing to clear")
		-- Drawn at the click, before any time passes.
		deep.__scripts.OnClick(deep, "LeftButton")
		assert(deep.rank:GetText() == "1" and T.trees[1].undo:IsShown(), "it waits for a later frame")
		IsControlKeyDown = function () return true end
		press(deep, "RightButton") assert(deep.rank:GetText() == "0")
		press(deep) assert(deep.rank:GetText() == "2", deep.rank:GetText())
		press(talent(T.trees[1], "Ignite")) assert(talent(T.trees[1], "Ignite").rank:GetText() == "3", "more than the points left, or not all")
		press(talent(T.trees[1], "Ignite"), "RightButton") assert(talent(T.trees[1], "Ignite").rank:GetText() == "2", "a learned rank is taken back")
		press(talent(T.trees[1], "Ignite"))
		IsControlKeyDown = ctrl
		press(T.trees[1].undo)
		assert(deep.rank:GetText() == "0" and talent(T.trees[1], "Ignite").rank:GetText() == "2" and not T.trees[1].undo:IsShown(), "the tree's plan stays")
		assert(hidden == 0, "a talent hides while it is drawn")
		deep.Hide, plan = nil, {} -- its stand-in keeps a 0 for what was taken back
	end)
	step("the other specialization is looked at, and switched to", function ()
		local T = J.Talents
		press(T.tabs[2])
		assert(T.controls.use:IsShown() and not T.controls.learn:IsShown() and talent(T.trees[1], "Ignite").rank:GetText() == "0")
		press(talent(T.trees[1], "Ignite"))
		assert(next(plan) == nil, "a point in a specialization not in use")
		press(T.controls.use) assert(did[2] == "use 2")
		active = 2 t.fire("ACTIVE_TALENT_GROUP_CHANGED") tick(0.3)
		assert(T.controls.learn:IsShown())
	end)
	step("glyphs, and the pet", function ()
		local T = J.Talents
		assert(T.glyphs[1].name:GetText() == "Fireball" and T.glyphs[2].name:GetText():find("Empty") and T.glyphs[6].name:GetText():find("Locked") and T.glyphs[4].kind:GetText() == "Minor")
		pet = true t.fire("UNIT_PET", "player") tick(0.3)
		press(T.tabs[3])
		assert(T.trees[1]:IsShown() and not T.trees[2]:IsShown() and t.textShown("^Ferocity$") and not T.glyphs[1]:IsShown())
		pet = false t.fire("UNIT_PET", "player") tick(0.3)
		assert(T.trees[2]:IsShown() and T.glyphs[1]:IsShown(), "the pet's tree stays without a pet")
	end)
	step("talent sets: the lists, and what each may do", function ()
		local T = J.Talents
		UnitName = function (u) return u == "player" and "Tester" or nil end
		GetTalentLink = function (tab, i) return tab == 1 and "|Htalent:" .. 1000 + i .. ":1|h[x]|h" or nil end
		active = 1 t.fire("ACTIVE_TALENT_GROUP_CHANGED") tick(1.5)
		J.OpenTab("who") tick(0.3) J.OpenTab("talents") tick(1)
		local C = T.controls
		local function row(name) for _, r in ipairs(C.list.rows) do if r:IsShown() and r.name:GetText():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") == name then return r end end end
		local function last(p) for i = #t.sent, 1, -1 do if t.sent[i]:find(p) then return true end end return false end
		assert(row("Raid") and row("Solo") and row("Raid").name:GetText():find("|cff40ff40", 1, true) and not row("Solo").name:GetText():find("|c", 1, true) and row("Raid").points:GetText() == "7/0/0" and C.equipped:GetText():find("Raid", 1, true), "the character's sets")
		assert(not C.load:IsEnabled() and not C.over:IsShown() and not C.copy:IsShown() and not C.stop:IsShown())
		-- One of its own: two points less, none more, and a glyph.
		press(row("Solo")) tick(0.5)
		assert(C.compare:GetText():find("0 to add", 1, true) and C.compare:GetText():find("1 to take off", 1, true), C.compare:GetText())
		assert(talent(T.trees[1], "Ignite").change:GetText() == "2 > 1" and talent(T.trees[1], "Ignite").change:IsShown() and not talent(T.trees[1], "Ignite").rank:IsShown())
		assert(talent(T.trees[1], "Improved Fireball").rank:IsShown() and not talent(T.trees[1], "Improved Fireball").change:IsShown())
		assert(T.trees[1].spent:GetText():find("7 > ", 1, true), T.trees[1].spent:GetText())
		assert(T.glyphs[1].kind:GetText() == "Major, changes" and T.glyphs[4].kind:GetText() == "Minor")
		assert(C.over:IsShown() and C.rename:IsShown() and C.delete:IsShown() and not C.copy:IsShown())
		press(C.load) assert(not last("setload")) t.popup().data.run() tick(2) assert(last("^SVCX:%d+:setload:2:7$"), "load")
		press(C.over) t.popup().data.run() tick(2) assert(last("^SVCX:%d+:setover:2$"), "overwrite")
		press(row("Solo")) tick(0.5)
		press(C.rename) t.popup().data.run("So:lo|2") tick(2) assert(last("^SVCX:%d+:setname:2:Solo2$"), "rename")
		press(C.stop) assert(not C.stop:IsShown() and talent(T.trees[1], "Ignite").rank:IsShown() and T.glyphs[1].name:GetText() == "Fireball")
		-- Everyone's: a friend's set is copied and loaded, never deleted.
		press(C.scopes.s) tick(0.5)
		press(row("Deep")) tick(0.5)
		assert(C.compare:GetText():find("2 to add", 1, true) and C.copy:IsShown() and not C.over:IsShown() and not C.delete:IsShown() and T.glyphs[1].kind:GetText() == "Major")
		-- Equal builds are one row, with their other names in its hover.
		local shown = 0
		for _, r in ipairs(C.list.rows) do if r:IsShown() then shown = shown + 1 end end
		local lines, add = {}, GameTooltip.AddLine
		GameTooltip.AddLine = function (_, text) table.insert(lines, text) end
		row("Deep").__scripts.OnEnter(row("Deep"))
		assert(shown == 2 and lines[1] == "Also called Copy of Deep, Alt 9/0/0", tostring(lines[1]))
		lines = {}
		row("Raid").__scripts.OnEnter(row("Raid"))
		assert(#lines == 0, "a hover without another name")
		GameTooltip.AddLine = add
		press(C.copy) tick(2) assert(last("^SVCX:%d+:setcopy:4:9$"), "copy")
		press(row("Deep")) assert(not C.stop:IsShown(), "a second click keeps it")
		press(C.scopes.a) tick(0.5)
		assert(row("Alt 9/0/0"))
		-- A new set's usual name, and the reset.
		press(C.save) tick(0.5) assert(t.popup().data.value == "Tester 7/0/0", t.popup().data.value)
		t.popup().data.run("Tester 7/0/0") tick(2) assert(last("^SVCX:%d+:setsave:Tester 7/0/0$"), "save")
		press(C.resetAll) assert(not last("talentreset")) t.popup().data.run() tick(2) assert(last("^SVCX:%d+:talentreset$"), "reset")
		-- The other specialization can be compared, not loaded.
		press(T.tabs[2]) press(row("Raid")) tick(0.5)
		assert(C.compare:GetText():find("7 to add", 1, true) and not C.load:IsEnabled() and not C.save:IsEnabled() and not C.resetAll:IsEnabled())
	end)
	step("the + sells Dual Talent Specialization until the character has it", function ()
		local C, groups, money = J.Talents.controls, GetNumTalentGroups, 9999999
		local own, errors, said = GetMoney, UIErrorsFrame.AddMessage, nil
		GetMoney = function () return money end
		UIErrorsFrame.AddMessage = function (_, text) said = text end
		local function bought() for _, m in ipairs(t.sent) do if m:find("^SVCX:%d+:dualspec$") then return true end end end
		assert(not C.plus:IsShown(), "it shows with two specializations")
		GetNumTalentGroups = function () return 1 end
		t.fire("PLAYER_TALENT_UPDATE") tick(1.5)
		assert(C.plus:IsShown() and C.plus:GetText() == "+")
		C.plus.__scripts.OnEnter(C.plus)
		press(C.plus) assert(said and said:find("money") and not bought(), "without the money")
		money, level, said = 10000000, 39, nil
		press(C.plus) assert(said and said:find("level 40") and not bought(), "too low")
		level = 80
		press(C.plus) assert(not bought(), "it doesn't ask") t.popup().data.run() tick(2) assert(bought(), "not bought")
		DUAL = "-1:40" J.OpenTab("who") tick(0.3) J.OpenTab("talents") tick(1)
		assert(not C.plus:IsShown(), "it shows when it is not offered")
		GetNumTalentGroups, GetMoney, UIErrorsFrame.AddMessage = groups, own, errors
	end)
	step("too young, and the game's option put back", function ()
		level = 9 t.fire("PLAYER_LEVEL_UP") tick(0.3)
		assert(t.textShown("Talents open at level 10") and not J.Talents.trees[1]:IsShown() and not J.Talents.controls.card:IsShown())
		J.OpenTab("who") tick(0.3)
		assert(cvar == "0", "the preview option stays on")
	end)
	if t.errors() > 0 then error(t.errors() .. " error(s)") end
	print("talents test OK")
end

assert(load(source, "=smoke"))()

-- The Talents page (TofuTalents.lua) on the smoke test's stand-in for the game: three trees with ranks and the lines between talents, points planned, taken back, and learned after a question, the second specialization, the pet's tree, glyphs, and the game's own preview option put back. Run: lua tools/talents_test.lua addon/Journal (Lua 5.3 or later); expected: talents test OK.
local dir = arg and arg[1] or "addon/Journal"
arg = { dir }
local function read(path) local f = assert(io.open(path)) local s = f:read("*a") f:close() return s end
local source = read("tools/addon_smoke_test.lua")
local first = assert(source:find('\nstep("raids tab', 1, true), "addon_smoke_test.lua no longer has its raids step")
source = source:sub(1, first) .. "\nCHECK({ step = step, tick = tick, textShown = textShown, fire = fire, popup = function () return popup end, errors = function () return errors end })\n"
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

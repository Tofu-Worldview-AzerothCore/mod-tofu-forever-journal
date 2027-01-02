-- Tofu Worldview fork: the Professions tab: every profession and recipe on the server, which of the account's characters have them, and crafting with any of them (Chris, 2026-12-26; claude/cj/professions.md). Server prefixes PROF (src/JournalTofuProfessions.cpp) and CRF (src/JournalTofuCrafting.cpp).
--
-- Primary, Secondary, and Other are one page (build) with the professions of their group in core's sidebar: every one in every view, whether or not this character has it, Herbalism, Skinning, and Fishing with their skill alone. Other has Runeforging, Poisons, and the recipes nobody can learn (Unobtainable, never counted, under its own Work in Progress notice). The other subtabs are files of their own: TofuProfessionOverview.lua (Overview and Leveling Path) and TofuCompendium.lua.
--
-- Each control does one thing. The view says whose recipes count and who can lend one. Organize, over the sidebar, says what a profession opens into (TofuProfessionGroups.lua). The title bar's Filter is the only thing that hides recipes; Has materials over the list is one of its choices at hand. The list's column heads sort it (CoreColumns.lua), the highest skill first. The title bar's Stock opens the profession's own window. The search over the sidebar looks through every profession of the page, the one over the list through the profession shown (Chris, 2027-01-01).
--
-- The master view: Account every recipe and every character; Horde or Alliance the neutral recipes and that faction's, known by that faction's characters; Character what this character can learn. Nothing is remembered: the page asks the server again each time it opens, so an unlearned profession or a character that left the account is gone from it.
--
-- Middle: the profession's highest skill in the view and its specializations as icons, lit when somebody in the view has them, then the recipes. A recipe past the character's progression era is never left out: it is grayed out with a padlock. Right (kit.recipePanel): the picked recipe as cards, its skill-up chance, materials, and where it comes from (the collections' source lookup), over one card with who crafts, how many, and the queue.
--
-- Crafting: the server casts for the character (CRF), so no tradeskill window is needed and a recipe of another character will do, except in the character view. One request is one craft; the next is sent when the server says that it is done, so a craft that fails or is broken off stops the rest. Craft puts a recipe in the queue (JournalCharDB.tofuProfessions.line, one for all professions), after the parts the characters of the view can make, and the queue goes on by itself until it is empty or stopped: by Stop, by moving, or by Escape. Then it waits for Resume, also over a logout.
--
-- How many can be made (Craft all, Can make, and Has materials all ask most) goes by the played character's bags alone and through every part that any recipe of the view makes, and through the items that turn into another when used, such as motes (the server's list, CRFC). Those are used one at a time as steps of the queue (CRFU). The station and the tools are not in the number: the queue stops and says so.

local J = Journal
local setShown = J.SetShown
local Unescape = J.Unescape

local RECIPE_KNOWN, RECIPE_LOCKED, RECIPE_AUTO, RECIPE_DISCOVERY, RECIPE_NOT_YOURS, RECIPE_NO_TOOL = 0x1, 0x2, 0x4, 0x8, 0x10, 0x20
local SRC_VENDOR, SRC_DROP, SRC_QUEST, SRC_ACHIEVEMENT, SRC_TRAINER, SRC_CONTAINER, SRC_FISHING, SRC_EVENT = 0x1, 0x2, 0x4, 0x8, 0x20, 0x40, 0x80, 0x100

local LIST_WIDTH = 392
local LIST_ROW = 20
local SUB_DEPTH = 6

local PRIMARY, SECONDARY, OTHER = 1, 2, 3
local POISONS, RUNEFORGING = 40, 776
local NO_RECIPES = { [182] = true, [393] = true, [356] = true } -- Herbalism, Skinning, Fishing
local USES = -1 -- the skill number, here alone, of an item that turns into another one when used
local GONE = 0 -- the row and the server's skill number of the recipes nobody can learn

local PAGES = {
	{ key = "professions", group = PRIMARY, icon = "Interface\\Icons\\Trade_BlackSmithing" },
	{ key = "profsecondary", group = SECONDARY, icon = "Interface\\Icons\\INV_Misc_Food_15" },
	{ key = "profother", group = OTHER, icon = "Interface\\Icons\\Ability_Rogue_DualWeild" },
}

-- The professions that are not on Primary.
local SIDE_SKILLS = { [185] = SECONDARY, [129] = SECONDARY, [356] = SECONDARY, [776] = OTHER, [40] = OTHER }

-- The spell that opens each profession's window (rank 1; the client casts the highest rank known). Mining's window is Smelting.
local OPEN_SPELL = {
	[171] = 2259, [164] = 2018, [333] = 7411, [202] = 4036, [165] = 2108, [197] = 3908, [755] = 25229, [773] = 45357,
	[185] = 2550, [129] = 3273, [186] = 2656, [776] = 53428,
}

local TICK = "Interface\\RaidFrame\\ReadyCheck-Ready"

local function has(flags, bit_) return bit.band(flags or 0, bit_) ~= 0 end

-----------------------------------------
-- what counts in a view

-- Whether the view lists the recipe at all.
local function inView(r, view)
	if view == "C" then return not has(r.flags, RECIPE_NOT_YOURS) end
	return view == "E" or r.faction == "-" or r.faction == view
end

-- The characters of the view that know it, this character first.
local function knownBy(r, view) return J.CharactersIn(r.who, view, true) end

local function knownIn(r, view)
	for _, c in ipairs(r.who) do
		if view == "E" or (view == "C" and c.me) or c.team == view then return true end
	end
	return false
end

-- How many of a recipe the bags have the materials for; the bank doesn't count, because crafting takes from the bags.
local function makeable(r)
	if #r.reagents == 0 then return 0 end
	local n
	for _, g in ipairs(r.reagents) do
		local can = math.floor((GetItemCount(g.item) or 0) / math.max(1, g.count))
		if not n or can < n then n = can end
	end
	return n
end

local most -- how many of a recipe can be made with its parts made first: set further down, with the plans

-- The kinds of source of a recipe, for the filter. Organize has its one main source (TofuProfessionGroups.lua).
local SOURCES = {
	{ key = "trainer", name = "Trainer", color = { 0.35, 0.8, 0.35 }, test = function (r) return has(r.bits, SRC_TRAINER) end },
	{ key = "vendor", name = "Vendor", color = { 1, 0.82, 0 }, test = function (r) return has(r.bits, SRC_VENDOR) or has(r.bits, SRC_EVENT) end },
	{ key = "drop", name = "Drop", color = { 1, 0.5, 0.35 }, test = function (r) return has(r.bits, SRC_DROP) or has(r.bits, SRC_CONTAINER) or has(r.bits, SRC_FISHING) end },
	{ key = "quest", name = "Quest", color = { 1, 1, 0.4 }, test = function (r) return has(r.bits, SRC_QUEST) or has(r.bits, SRC_ACHIEVEMENT) end },
	{ key = "discovery", name = "Discovery", color = { 0.75, 0.55, 1 }, test = function (r) return has(r.flags, RECIPE_DISCOVERY) end },
	{ key = "auto", name = "Learned with the skill", color = { 0.7, 0.85, 1 }, test = function (r) return has(r.flags, RECIPE_AUTO) end },
}

local skillUp -- which skill-up a recipe gives this character: set further down, where the professions are known

-- gone: with the filter of the recipes nobody can learn, for the page that lists them.
local function filters(gone)
	local colors, sources = {}, {}
	for _, c in ipairs({ { "orange", "Orange" }, { "yellow", "Yellow" }, { "green", "Green" }, { "gray", "Gray" } }) do
		table.insert(colors, { c[1], c[2], function (r) return skillUp(r) == c[1] end })
	end
	for _, s in ipairs(SOURCES) do table.insert(sources, { s.key, s.name, s.test }) end
	return {
		J.Filters.Progress(function (r, view) return knownIn(r, view or "E") end, { "known", "Known" }, { "notKnown", "Not known" }),
		gone and J.Filters.Unobtainable(function () return false end, function (r) return r.skill == GONE end) or {},
		J.Filters.Choices("Materials in your bags", { { "haveMats", "Have them all", function (r, view) return most(r, view or "E") > 0 end }, { "lackMats", "Missing some", function (r, view) return most(r, view or "E") == 0 end } }),
		J.Filters.Choices("Skill-up for this character", colors, true),
		J.Filters.Choices("Source", sources, true),
		J.Filters.Locked(function (r, view) return knownIn(r, view or "E") end, { test = function (r, view) return has(r.flags, RECIPE_LOCKED) and not knownIn(r, view or "E") end }),
		J.Filters.Choices("Expansion", J.ProfessionGroups.Expansions(), true),
		J.Filters.Choices("Rarity", J.ProfessionGroups.Rarities(), true),
		J.Filters.Choices("Armor slot", J.ProfessionGroups.Slots(), true),
	}
end

-- The Filter button's categories (title bar).
for _, page in ipairs(PAGES) do
	J.UseFilter(page.key, filters(page.group == OTHER))
	J.RegisterViews(page.key, { E = true, H = true, A = true, C = true })
end

local function recipeName(r)
	if r.name then return GetItemInfo(r.item) or r.name end
	local name = GetSpellInfo(r.spell)
	return name or ("Recipe " .. r.spell)
end

local function recipeIcon(r)
	if r.item > 0 then return J.ItemIcon(r.item) end
	local _, _, icon = GetSpellInfo(r.spell)
	return icon or "Interface\\Icons\\INV_Misc_QuestionMark"
end

-- What state a recipe nobody can learn is in: { name, its color, what it means }. Its craft or product decides (src/JournalTofuProfessions.cpp, MISSING and UNLISTED), and NOTES says what is wrong with one, by its spell, or by its item with a minus when it has none.
local GONE_STATES = {
	{ "Finished", "ff66ff66", "It works, and only lacks a way to learn it." },
	{ "Faulty", "ffff9933", "It does something other than its name says." },
	{ "Does nothing", "ffb9b2a6", "What it makes has no use." },
	{ "No craft", "ffff6655", "The item works, but the craft that made it is gone." },
}
local NOTES = {
	[2336] = "The elixir has no effect.",
	[54020] = "No recipe takes what it makes.",
	[12720] = "The box has no effect.",
	[12722] = "The radio has no effect.",
	[12904] = "The radio has no effect.",
	[12900] = "Using it releases an explosive sheep.",
	[67790] = "It makes a Wormhole Generator: Northrend, which has a recipe of its own.",
	[57231] = "It makes a hunter's Glyph of Aimed Shot.",
	[30555] = "Its schematic exists, but nothing gives it.",
	[50969] = "It makes Wyrmscale Leg Armor.",
	[48534] = "Nothing tells which profession it was for.",
	[60975] = "Using the carpet runs the craft again. It never teaches the mount.",
	[27964] = "It puts Lifestealing on the weapon.",
	[71067] = "No recipe takes the bar it makes.",
	[26904] = "The gem has no stats and fits no socket.",
	[26905] = "The gem has no stats and fits no socket.",
	[-23684] = "The bandage has no effect, and its craft is gone too.",
	[-23683] = "The lozenge has no effect, and its craft is gone too.",
}
local function goneState(r)
	return r.product == 3 and 2 or r.product == 2 and 3 or r.why == 4 and 4 or 1
end
-- Its name in color, and what to say about it.
local function goneText(r)
	local s = GONE_STATES[goneState(r)]
	return "|c" .. s[2] .. s[1] .. "|r", NOTES[r.spell > 0 and r.spell or -r.item] or s[3]
end
local function addGoneState(r)
	if r.skill ~= GONE then return end
	local name, note = goneText(r)
	GameTooltip:AddLine(" ")
	GameTooltip:AddLine("Unobtainable: " .. name, 1, 1, 1)
	GameTooltip:AddLine(note, 1, 0.82, 0, true)
end

-- What it makes, or its spell.
local function recipeTooltip(owner, r)
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	if r.item > 0 then GameTooltip:SetHyperlink("item:" .. r.item) else GameTooltip:SetHyperlink("spell:" .. r.spell) end
	addGoneState(r)
	GameTooltip:Show()
end

-- The recipe itself, as a profession link shows it: its materials, tools, and station.
local function ownTooltip(owner, r)
	if r.spell == 0 then return recipeTooltip(owner, r) end
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	GameTooltip:SetHyperlink("enchant:" .. r.spell)
	-- The client may have no recipe tooltip for a craft no profession has.
	if r.skill == GONE and r.item > 0 and GameTooltip:NumLines() == 0 then return recipeTooltip(owner, r) end
	addGoneState(r)
	GameTooltip:Show()
end

-----------------------------------------
-- data: the professions, and each one's recipes when they are needed, from the server

-- old: the lists from before the professions were last asked for, good for OLD_LISTS seconds to plan with; listAt: when each came. uses: the items that turn into another one when used.
local OLD_LISTS = 300
-- chars: the account's characters, this one first. levels[skill]: { char, value, max } of everyone who has it. specs[skill]: { spell, who }.
local P = { skills = nil, chars = {}, levels = {}, specs = {}, gone = 0, lists = {}, old = {}, listAt = {}, bySpell = {}, uses = nil, useWaiters = nil, producers = nil, bags = 0, dirty = true, age = 0, waiters = nil, listWaiters = {} }

local function parseReagents(text)
	local out = {}
	for id, count in tostring(text or "-"):gmatch("(%d+)%*(%d+)") do
		table.insert(out, { item = tonumber(id), count = tonumber(count) })
	end
	return out
end

local function skillById(id)
	for _, s in ipairs(P.skills or {}) do if s.id == id then return s end end
	return nil
end

local function charInView(c, view)
	return view == "E" or (view == "C" and c.me) or c.team == view
end

-- The best of a view in a profession: { char, value, max }, or nil when nobody has it.
local function highest(id, view)
	local best
	for _, l in ipairs(P.levels[id] or {}) do
		if charInView(l.char, view) and (not best or l.value > best.value) then best = l end
	end
	return best
end

local COUNTS = { "neutral", "neutralAll", "horde", "hordeAll", "alliance", "allianceAll" }

-- done, total of a profession in a view, or nil when the view leaves it out (one this character doesn't have, on the character view).
local function countOf(s, view)
	local c = s.views[view]
	if not c then return nil end
	return c.neutral + c.horde + c.alliance, c.neutralAll + c.hordeAll + c.allianceAll
end

-- done, total of a page's professions in a view.
local function countPage(page, view) return J.SumCounts(P.skills, function (s) return s.group == page.group end, function (s) return countOf(s, view) end) end

local function report()
	local view = J.MasterView()
	for _, page in ipairs(PAGES) do
		local done, total = countPage(page, view)
		if total > 0 then
			J.ReportProgress(page.key, view, done, total, "Recipes the characters of this view know. A recipe counts while a character knows it: unlearning its profession or deleting the character takes it back. The recipes nobody can learn are not counted.")
		else
			Journal.SetTabProgress(page.key, nil)
		end
	end
end

local function pick(text, from)
	local out = {}
	for n in tostring(text or "-"):gmatch("%d+") do
		local v = from[tonumber(n)]
		if v then table.insert(out, v) end
	end
	return out
end

local function sortLevels(list)
	table.sort(list, function (a, b) if a.value ~= b.value then return a.value > b.value end return a.char.name < b.char.name end)
end

-- done(ok) once the professions and their counts are here; they are asked for again after markDirty.
local function loadSkills(done)
	if P.skills and not P.dirty then done(true) return end
	if P.waiters then table.insert(P.waiters, done) return end
	P.waiters = { done }
	P.dirty = false
	J.Request("PROF", nil, function (result)
		local ok = result ~= nil
		if ok then
			local skills, byId, chars, levels, specs = {}, {}, {}, {}, {}
			for _, r in ipairs(result.rows) do
				local id = tonumber(r[2]) or 0
				if r[1] == "S" then
					byId[id] = { id = id, group = tonumber(r[3]) or OTHER, value = tonumber(r[4]) or 0, max = tonumber(r[5]) or 0, name = Unescape(tostring(r[6] or "-")), views = {} }
					table.insert(skills, byId[id])
				elseif r[1] == "V" and byId[id] then
					local c = {}
					for i, key in ipairs(COUNTS) do c[key] = tonumber(r[3 + i]) or 0 end
					byId[id].views[tostring(r[3])] = c
				elseif r[1] == "C" then
					table.insert(chars, { guid = id, name = Unescape(tostring(r[3])), class = tonumber(r[4]) or 0, team = tostring(r[5]), level = tonumber(r[6]) or 0, me = #chars == 0 })
				elseif r[1] == "L" and chars[tonumber(r[3]) or 0] then
					levels[id] = levels[id] or {}
					table.insert(levels[id], { char = chars[tonumber(r[3])], value = tonumber(r[4]) or 0, max = tonumber(r[5]) or 0 })
				elseif r[1] == "X" then
					specs[id] = specs[id] or {}
					table.insert(specs[id], { spell = tonumber(r[3]) or 0, who = pick(r[4], chars) })
				elseif r[1] == "U" then
					P.gone = id
				end
			end
			for _, list in pairs(levels) do sortLevels(list) end
			table.sort(skills, function (a, b) return a.name < b.name end)
			for id, list in pairs(P.lists) do P.old[id] = list end
			P.skills, P.chars, P.levels, P.specs, P.lists, P.bySpell, P.producers, P.age = skills, chars, levels, specs, {}, {}, nil, J.Now()
			for id in pairs(NO_RECIPES) do P.lists[id] = {} end
			report()
		else
			P.dirty = true
		end
		local waiters = P.waiters
		P.waiters = nil
		for _, fn in ipairs(waiters) do fn(ok) end
	end)
end

-- done(list, asked) with a profession's recipes (GONE: the ones nobody can learn), or nil when the server didn't answer. asked is what it was asked for, since a page may have moved on.
local function loadList(skill, done)
	if P.lists[skill] then done(P.lists[skill], skill) return end
	if P.listWaiters[skill] then table.insert(P.listWaiters[skill], done) return end
	P.listWaiters[skill] = { done }
	J.Request("PROFL", { tostring(skill) }, function (res)
		local list = res and {} or nil
		local chars, places, homes, me = {}, {}, {}, UnitName("player")
		for _, r in ipairs(res and res.rows or {}) do
			local kind, rec = r[1], nil
			if kind == "C" then
				local name = Unescape(tostring(r[3]))
				table.insert(chars, { guid = tonumber(r[2]) or 0, name = name, class = tonumber(r[4]) or 0, team = tostring(r[5]), value = tonumber(r[6]) or 0, max = tonumber(r[7]) or 0, me = name == me })
			elseif kind == "P" then
				table.insert(places, Unescape(tostring(r[2])))
			elseif kind == "H" then
				homes[tostring(r[2])] = { theme = tonumber(tostring(r[2]):match("^%d+")) or 0, group = tonumber(r[3]) or 0, name = Unescape(tostring(r[4])) }
			elseif kind == "R" then
				rec = {
					skill = skill, spell = tonumber(r[2]) or 0, item = tonumber(r[3]) or 0, count = tonumber(r[4]) or 1,
					learnAt = tonumber(r[5]) or 0, yellow = tonumber(r[6]) or 0, gray = tonumber(r[7]) or 0,
					flags = tonumber(r[8]) or 0, era = tonumber(r[9]) or 0, bits = tonumber(r[10]) or 0,
					reagents = parseReagents(r[11]), faction = tostring(r[12] or "-"), who = pick(r[13], chars), places = pick(r[14], places),
					kind = tostring(r[15] or "x"), expansion = tonumber(r[16]) or 0, station = tonumber(r[17]) or 0, tools = tostring(r[18] or "-"),
					home = homes[tostring(r[19])], quality = tonumber(r[20]), food = tonumber(r[21]) or 0,
				}
				P.bySpell[rec.spell] = rec
			elseif kind == "O" then
				rec = { skill = skill, spell = 0, item = tonumber(r[2]) or 0, count = 1, learnAt = tonumber(r[3]) or 0, yellow = 0, gray = 0, flags = 0, era = tonumber(r[4]) or 0, bits = tonumber(r[5]) or 0,
					reagents = parseReagents(r[9]), faction = "-", who = pick(r[6], chars), places = {}, name = Unescape(tostring(r[7] or "-")), price = tonumber(r[8]) or 0, poison = true, kind = "p", expansion = 0, station = 0, tools = "-" }
				if J.StageLocked(rec.era) then rec.flags = RECIPE_LOCKED end
			elseif kind == "M" then
				rec = { skill = GONE, of = tonumber(r[3]) or 0, spell = tonumber(r[2]) or 0, item = tonumber(r[4]) or 0, count = 1, learnAt = 0, yellow = 0, gray = 0, flags = 0, era = 0, bits = 0,
					name = tonumber(r[2]) == 0 and Unescape(tostring(r[8] or "-")) or nil, why = tonumber(r[5]) or 1, product = tonumber(r[6]) or 1, reagents = {}, faction = "-", who = pick(r[7], chars), places = {}, kind = "x", expansion = 0, station = 0, tools = "-" }
			end
			if rec then table.insert(list, rec) end
		end
		P.lists[skill], P.listAt[skill] = list, J.Now()
		P.producers = nil
		local waiters = P.listWaiters[skill]
		P.listWaiters[skill] = nil
		for _, fn in ipairs(waiters) do fn(list, skill) end
	end)
end

-- done() once the items that turn into another one when used are here: each looks like a recipe with one reagent. An older server has none.
local function loadUses(done)
	if P.uses then done() return end
	if P.useWaiters then table.insert(P.useWaiters, done) return end
	P.useWaiters = { done }
	J.Request("CRFC", nil, function (result)
		local list = {}
		for _, r in ipairs(result and result.rows or {}) do
			local item, takes, made, count = tonumber(r[2]), tonumber(r[3]), tonumber(r[4]), tonumber(r[5])
			if r[1] == "C" and item and takes and made then
				table.insert(list, { skill = USES, use = item, spell = 0, item = made, count = count or 1, reagents = { { item = item, count = takes } }, learnAt = 0, yellow = 0, gray = 0, flags = 0, who = {}, faction = "-", station = 0, tools = "-", kind = "x", name = "Material" })
			end
		end
		P.uses, P.producers = list, nil
		local waiters = P.useWaiters
		P.useWaiters = nil
		for _, fn in ipairs(waiters) do fn() end
	end)
end

-- A profession's recipes to plan with: the newest here, or the ones from before, while they are young enough.
local function listFor(skill)
	return P.lists[skill] or GetTime() - (P.listAt[skill] or -OLD_LISTS) < OLD_LISTS and P.old[skill] or nil
end

local db
local line = {} -- the queue: set further down

-- The professions the queue works with: this character's own, those of recipes in it, and with a view those of every character in it, whose recipes make the sub-crafts.
local function craftSkills(view)
	local out = {}
	for _, s in ipairs(P.skills or {}) do
		local queued = false
		for _, e in ipairs(line) do queued = queued or e.skill == s.id end
		if queued or not NO_RECIPES[s.id] and s.id ~= RUNEFORGING and s.id ~= POISONS and (s.value > 0 or (view and highest(s.id, view))) then table.insert(out, s) end
	end
	return out
end

-- done() once the recipes of those professions are here, and what using an item makes.
local function loadOwn(done, view)
	loadSkills(function (ok)
		if not ok then done() return end
		local mine, i = craftSkills(view), 0
		local function nextSkill()
			i = i + 1
			while mine[i] and listFor(mine[i].id) do i = i + 1 end
			if not mine[i] then done() return end
			loadList(mine[i].id, nextSkill)
		end
		loadUses(nextSkill)
	end)
end

-- learned: the recipes themselves changed, so the old lists are no good either.
local function markDirty(learned)
	P.dirty = true
	if learned == true then P.old = {} end
	J.Fire("TOFU_PROFESSIONS_DIRTY")
end

for _, page in ipairs(PAGES) do
	J.ProvideProgress(page.key, function (fresh)
		if fresh and P.skills and GetTime() - P.age > 5 then P.dirty = true end
		loadSkills(function (ok) if ok then report() end end)
	end)
end

local canMake -- whether the view lets this character make a recipe: set further down

-- Every way to make an item for the queue: what turns into it when used, then the recipes of anyone the view lets craft for this character, the most per craft first, then the lowest skill.
local function producers(view)
	if P.producers and P.producers.view == view then return P.producers.of end
	local out = {}
	local function add(r)
		out[r.item] = out[r.item] or {}
		table.insert(out[r.item], r)
	end
	for _, u in ipairs(P.uses or {}) do add(u) end
	local seen = {}
	for _, lists in ipairs({ P.lists, P.old }) do
		for skill in pairs(lists) do
			if not seen[skill] and skill ~= GONE and skill ~= POISONS then
				seen[skill] = true
				for _, r in ipairs(listFor(skill) or {}) do if r.item > 0 and #r.reagents > 0 and canMake(r, view) then add(r) end end
			end
		end
	end
	for _, list in pairs(out) do
		table.sort(list, function (a, b)
			if (a.use ~= nil) ~= (b.use ~= nil) then return a.use ~= nil end
			if a.count ~= b.count then return a.count > b.count end
			if a.learnAt ~= b.learnAt then return a.learnAt < b.learnAt end
			return (a.use or a.spell) < (b.use or b.spell)
		end)
	end
	P.producers = { view = view, of = out }
	return out
end

-- Orange, yellow, green, or gray, as the tradeskill window colors a recipe for this character's skill; nil in a profession it doesn't have.
skillUp = function (r)
	local s = skillById(r.skill)
	local value = s and s.value or 0
	if value == 0 then return nil end
	if value < r.yellow then return "orange" end
	if value < math.floor((r.yellow + r.gray) / 2) then return "yellow" end
	if value < r.gray then return "green" end
	return "gray"
end

local SKILL_UP = { orange = { 1, 0.5, 0.25 }, yellow = { 1, 1, 0 }, green = { 0.25, 0.75, 0.25 }, gray = { 0.5, 0.5, 0.5 } }

-- White for a profession this character doesn't have.
local function difficultyColor(r)
	local c = SKILL_UP[skillUp(r) or ""]
	if c then return c[1], c[2], c[3] end
	return 0.95, 0.95, 0.95
end

-----------------------------------------
-- the queue: one list for this character, whatever the profession, made one entry after the other (Chris, 2026-12-28)

-- line holds the entries: { skill, spell, item, count, view, pick (the crafter picked by name), credit (the rule when it was put in the queue), poison, use (the item that is used in place of a craft), target (what to enchant), targetItem }. The line outlives a logout and then waits for Resume.

local function initDb()
	if db then return db end
	JournalCharDB.tofuProfessions = JournalCharDB.tofuProfessions or {}
	db = JournalCharDB.tofuProfessions
	db.show, db.source, db.view, db.selected, db.listBy = nil, nil, nil, nil, nil -- the choices of the page's older versions
	line = db.line or {}
	db.line = line
	-- Until 2026-12-28 each profession had a queue of its own.
	for skill, q in pairs(db.queue or {}) do
		for _, e in ipairs(q) do table.insert(line, { skill = skill, spell = e.spell, count = e.count, view = "E" }) end
	end
	db.queue = nil
	for i = #line, 1, -1 do if line[i].target then table.remove(line, i) end end -- where an item lies in the bags is only good for a session
	return db
end

-- The recipe of an entry. The lists are asked for again after every new skill point, so it is kept while the line needs it.
local kept = setmetatable({}, { __mode = "k" })
local function recipeOf(e)
	local r = not e.poison and not e.use and P.bySpell[e.spell] or nil
	for _, u in ipairs(e.use and P.uses or {}) do if u.use == e.use and u.item == e.item then r = u end end
	for _, p in ipairs(e.poison and P.lists[POISONS] or {}) do if p.item == e.item then r = p end end
	if r then kept[e] = r end
	return r or kept[e]
end

-----------------------------------------
-- plans: what is made before what, and how many there can be (Chris, 2027-01-01)

-- What plans start from, until the bags, the line, or the recipes change (forget): { view, prods, line (what the line makes of an item, less what it takes), left (what there is of an item to plan with), most and sure (the answers of most), ceilings (those of ceilingOf, by level) }.
local stock
local function forget() stock = nil end

local function stockOf(view)
	local prods = producers(view)
	if stock and stock.view == view and stock.prods == prods then return stock end
	stock = { view = view, prods = prods, line = {}, left = {}, most = {}, sure = {}, ceilings = {} }
	for i = 1, SUB_DEPTH do stock.ceilings[i] = {} end
	for _, e in ipairs(line) do
		local r = recipeOf(e)
		if r then
			if r.item > 0 then stock.line[r.item] = (stock.line[r.item] or 0) + r.count * e.count end
			for _, g in ipairs(r.reagents) do stock.line[g.item] = (stock.line[g.item] or 0) - g.count * e.count end
		end
	end
	return stock
end

-- What the bags have of an item and the line leaves over, with what the line makes of it. The bank doesn't count.
local function spare(s, item)
	local n = s.left[item]
	if not n then
		n = math.max(0, (GetItemCount(item) or 0) + (s.line[item] or 0))
		s.left[item] = n
	end
	return n
end

-- How many of a recipe an amount of each thing is enough for; of(item) says how much there is.
local function enoughFor(r, of)
	local n
	for _, g in ipairs(r.reagents) do
		local can = math.floor(of(g.item) / math.max(1, g.count))
		if not n or can < n then n = can end
	end
	return n or 0
end

-- The most there could be of an item with so many levels of parts, as if no two things ever needed the same material: what is more than that needs no try.
local function ceilingOf(s, item, levels)
	local ways = levels > 0 and s.prods[item]
	if not ways then return spare(s, item) end
	local known = s.ceilings[levels]
	if not known[item] then
		local n = spare(s, item)
		for _, p in ipairs(ways) do n = n + enoughFor(p, function (part) return ceilingOf(s, part, levels - 1) end) * p.count end
		known[item] = math.min(n, 1e6)
	end
	return known[item]
end

-- The steps to n crafts of a recipe, in their order, or nil when the materials are not enough. Every way to make a part is tried, and several together when none is enough by itself. What is asked for is a chain: to have so many of an item (at most SUB_DEPTH levels of parts, and nothing that is being made already further up), or to note a step once its parts are there. A branch that fails takes back what it took.
-- tries: how long to go on. Past that it counts as not enough, which is a few less of something that many transmutes lead to (measured on the real recipes: LIST_TRIES misses 1 in 20 of what can be made by a few, and none of them altogether).
local TRIES, LIST_TRIES = 1500, 250
local function solve(s, r, n, tries)
	local left, steps = {}, {}
	local run
	local function have(item) return left[item] or spare(s, item) end
	local function most_(item) return ceilingOf(s, item, SUB_DEPTH) end
	local function within(p, times)
		for _, g in ipairs(p.reagents) do if g.count * times > most_(g.item) then return false end end
		return true
	end
	-- What times crafts of p need, before goal: first what is there already, then what has the fewest ways to be made.
	local function parts(p, times, depth, above, goal)
		local order = {}
		for i, g in ipairs(p.reagents) do
			local ways = have(g.item) >= g.count * times and 0 or #(s.prods[g.item] or {})
			order[i] = { g = g, ways = ways, at = i }
		end
		table.sort(order, function (a, b) if a.ways ~= b.ways then return a.ways < b.ways end return a.at < b.at end)
		goal = { make = p, times = times, goal = goal }
		for i = #order, 1, -1 do goal = { item = order[i].g.item, count = order[i].g.count * times, depth = depth, above = above, from = 1, goal = goal } end
		return goal
	end
	local function try(goal)
		local before, done = {}, #steps
		for item, count in pairs(left) do before[item] = count end
		if not run(goal) then return false end
		left = before
		for i = #steps, done + 1, -1 do steps[i] = nil end
		return true
	end
	function run(goal)
		if not goal then return true end
		tries = tries - 1
		if tries < 0 then return false end
		if goal.make then
			local p, was = goal.make, have(goal.make.item)
			if p.item > 0 then left[p.item] = was + p.count * goal.times end
			table.insert(steps, { r = p, n = goal.times })
			if run(goal.goal) then return true end
			table.remove(steps)
			left[p.item] = was
			return false
		end
		local item, was = goal.item, have(goal.item)
		local short = goal.count - was
		if short <= 0 then
			left[item] = was - goal.count
			if run(goal.goal) then return true end
			left[item] = was
			return false
		end
		if goal.depth >= SUB_DEPTH or goal.count > most_(item) then return false end
		local up = goal.above
		while up do
			if up.item == item then return false end
			up = up.above
		end
		local ways, above = s.prods[item] or {}, { item = item, above = goal.above }
		left[item] = 0
		for i = goal.from, #ways do
			local p = ways[i]
			local times = math.ceil(short / p.count)
			if p ~= r and within(p, times) and run(parts(p, times, goal.depth + 1, above, { item = item, count = short, depth = SUB_DEPTH, goal = goal.goal })) then return true end
		end
		-- As many as one way gives, and the rest from the ones after it.
		for i = goal.from, #ways - 1 do
			local p = ways[i]
			local low, high = 0, p == r and 0 or math.min(math.ceil(short / p.count) - 1, enoughFor(p, most_))
			while low < high do
				local times = math.ceil((low + high) / 2)
				if try(parts(p, times, goal.depth + 1, above)) then low = times else high = times - 1 end
			end
			if low > 0 and run(parts(p, low, goal.depth + 1, above, { item = item, count = short, depth = goal.depth, above = goal.above, from = i + 1, goal = goal.goal })) then return true end
		end
		left[item] = was
		return false
	end
	if run(parts(r, n, 0, r.item > 0 and { item = r.item } or nil)) then return steps end
	return nil
end

-- What n crafts of a recipe take: the steps in their order, or nil and the reagents there are not enough of, whatever is made first (item = true).
local function planFor(r, n, view)
	local s = stockOf(view)
	local steps = solve(s, r, n, TRIES)
	if steps then return steps, {} end
	local missing, fine, short = {}, { item = r.item, count = r.count, reagents = {} }, {}
	for _, g in ipairs(r.reagents) do
		if spare(s, g.item) < g.count * n then table.insert(short, g) else table.insert(fine.reagents, g) end
	end
	for _, g in ipairs(short) do
		table.insert(fine.reagents, g)
		if not solve(s, fine, n, TRIES) then
			table.remove(fine.reagents)
			missing[g.item] = true
		end
	end
	if not next(missing) then for _, g in ipairs(short) do missing[g.item] = true end end
	return nil, missing
end

-- How many of a recipe can be made, its parts first, beside what the line takes. A poison is made by the server in one go, from what is there. sure: for the recipe picked; a list has hundreds and gives each less time.
most = function (r, view, sure)
	if #r.reagents == 0 then return 0 end
	local s = stockOf(view)
	if s.sure[r] or not sure and s.most[r] then return s.sure[r] or s.most[r] end
	local low = s.most[r] or enoughFor(r, function (item) return spare(s, item) end)
	if not r.poison then
		local high = enoughFor(r, function (item) return ceilingOf(s, item, SUB_DEPTH) end)
		if low == 0 and high > 0 and solve(s, r, 1, TRIES) then low = 1 end -- whether there is one at all is never a guess
		while low > 0 and low < high do
			local n = math.ceil((low + high) / 2)
			if solve(s, r, n, sure and TRIES or LIST_TRIES) then low = n else high = n - 1 end
		end
	end
	s.most[r] = low
	if sure then s.sure[r] = low end
	return low
end

-----------------------------------------
-- crafting, by the server

local job -- the craft under way: { entry, r, spell, name, quiet (Stop was pressed), drop (its entry was taken off) }
local running = false -- whether the next entry follows by itself
local last -- the last craft that was made: { spell, by }
local note -- why the line stands still

-- Who a craft counts for when several characters know the recipe (Chris, 2026-12-27; this character at first, then this order, 2027-01-01): the letters of the CRF command (src/JournalTofuCrafting.cpp).
local CREDITS = {
	{ key = "d", name = "This character first", tip = "This character, when it knows the recipe and has the tools. Otherwise the character that learned it first." },
	{ key = "f", name = "First to learn", tip = "The character that learned the recipe first." },
	{ key = "s", name = "Most skill-ups", tip = "The character the recipe is orange or yellow for, then green." },
	{ key = "i", name = "Most items", tip = "The character whose specialization makes extra items or perfect gems. Without one, as Most skill-ups." },
}
local function creditNow()
	for _, c in ipairs(CREDITS) do if db and c.key == db.credit then return c end end
	return CREDITS[1]
end

-- A character picked by name goes before the rule, for its profession and until the Journal closes (Chris, 2026-12-28). For a recipe it doesn't know the server goes by most skill-ups.
local pickedCrafter = {}
J.On("START_OVER", function () wipe(pickedCrafter) end)
local function crafterPick(skill, set)
	if set ~= nil then pickedCrafter[skill] = set or nil end
	return pickedCrafter[skill]
end

-- What the CRF commands take for the view and who crafts.
local function howTo(view, pick, credit) return view .. (pick and "=" .. pick or credit or creditNow().key) end

-- done(result) with who a craft would count for: { name, me, why, value, max, spec, chance of a skill point in tenths of a percent, tools (whose are looked at, c the crafter's or m this character's, then 1 or 0 for each) }, or nil.
local function askCrafter(r, view, done)
	J.Request("CRFW", { tostring(r.spell), howTo(view, pickedCrafter[r.skill]) }, function (result)
		local m = result and result.meta
		if not m or m[1] ~= "ok" then done(nil) return end
		done({ name = Unescape(tostring(m[2] or "-")), me = tonumber(m[3]) == 1, why = tostring(m[4]), value = tonumber(m[5]) or 0, max = tonumber(m[6]) or 0, spec = tonumber(m[7]) or 0, chance = tonumber(m[8]), tools = tostring(m[9] or "-") })
	end)
end

-- Whether the view lets this character make a recipe: its own always, another character's anywhere but in the character view.
canMake = function (r, view)
	if r.skill == GONE then return false end
	if r.poison then return knownIn(r, view) and not has(r.flags, RECIPE_LOCKED) end
	if has(r.flags, RECIPE_KNOWN) then return true end
	return knownIn(r, view) and r.skill ~= RUNEFORGING and not has(r.flags, RECIPE_LOCKED) and (r.item > 0 or r.kind:sub(1, 2) == "e/")
end

-- Escape stops the line, as it does a cast. The game doesn't take a cast the server started for the player's own. Bindings can't change in combat.
local stopper = CreateFrame("Button", "JournalTofuStopCraft", UIParent)
local function bindEscape()
	if InCombatLockdown() then return end
	ClearOverrideBindings(stopper)
	if running or job then SetOverrideBindingClick(stopper, true, "ESCAPE", "JournalTofuStopCraft") end
end

local function lineChanged()
	forget()
	bindEscape()
	J.Fire("TOFU_PROFESSIONS_CRAFT")
end

local pump
local tallies = setmetatable({}, { __mode = "k" }) -- of an entry: what was made and by whom

-- Says in chat what an entry came to, when somebody else's hand was in it.
local function sayMade(e, name)
	local t = tallies[e]
	if not t or #t.names == 1 and t.names[1] == UnitName("player") then return end
	local names = {}
	for _, by in ipairs(t.names) do table.insert(names, #t.names > 1 and by .. " (" .. t.by[by] .. ")" or by) end
	J.Print("made " .. t.made .. " x " .. name .. ". Crafted by " .. table.concat(names, ", ") .. (t.extra > 0 and ", with " .. t.extra .. " more or perfect from a specialization" or "") .. ".")
	tallies[e] = nil
end

local function takeOff(e)
	for i, x in ipairs(line) do if x == e then table.remove(line, i) return end end
end

-- Whether the item to enchant still lies where it was picked.
local function targetThere(e)
	local t = e.target
	local link = t[1] == "E" and GetInventoryItemLink("player", t[3]) or t[1] == "P" and GetContainerItemLink(t[2], t[3])
	return link ~= nil and tonumber(link:match("item:(%d+)")) == e.targetItem
end

-- A crafter's skill after a craft, put in the numbers the pages have (Chris, 2026-12-29).
local function noteSkill(skill, name, value, max)
	local levels = P.levels and P.levels[skill]
	if not levels or max == 0 then return end
	for _, l in ipairs(levels) do
		if l.char.name == name and (l.value ~= value or l.max ~= max) then
			l.value, l.max = value, max
			local s = l.char.me and skillById(skill)
			if s then s.value, s.max = value, max end
			sortLevels(levels)
			J.Debounce("tofu-prof-levels", 0.1, function () J.Fire("TOFU_PROFESSIONS_SKILL") end) -- once the next craft is under way
			return
		end
	end
end

-- One request for an entry: one craft, or all of its poisons.
local function run(e, r)
	local this = { entry = e, r = r, spell = r.spell, name = recipeName(r) }
	local many = e.poison and math.min(100, e.count) or 1
	if e.target and not targetThere(e) then
		running, note = false, "The item to enchant was moved"
		takeOff(e)
		lineChanged()
		return
	end
	job, note = this, nil
	local fields = e.use and { tostring(e.use) } or e.poison and { tostring(e.item), tostring(many), e.view } or { tostring(e.spell), howTo(e.view, e.pick, e.credit) }
	for _, v in ipairs(e.target or {}) do table.insert(fields, tostring(v)) end
	J.Request(e.use and "CRFU" or e.poison and "CRFP" or "CRF", fields, function (result, err)
		if job ~= this then return end
		job = nil
		P.crafts = (P.crafts or 0) + 1
		local ok, text = result and result.meta[1] == "ok", result and Unescape(tostring(result.meta[2] or "-"))
		if ok and not this.drop then
			if not e.poison and not e.use then
				local t = tallies[e] or { made = 0, extra = 0, names = {}, by = {} }
				tallies[e] = t
				local by = text ~= "-" and text ~= "" and text or UnitName("player")
				if not t.by[by] then table.insert(t.names, by) end
				t.by[by] = (t.by[by] or 0) + 1
				t.made, t.extra = t.made + 1, t.extra + (tonumber(result.meta[3]) or 0)
				last = { spell = r.spell, by = by, value = tonumber(result.meta[4]) or 0, max = tonumber(result.meta[5]) or 0, chance = tonumber(result.meta[6]) }
				noteSkill(r.skill, by, last.value, last.max)
			end
			e.count = e.count - many
			if e.count <= 0 then
				takeOff(e)
				sayMade(e, this.name)
			elseif running then
				run(e, r)
				lineChanged()
				return
			end
		elseif not ok and not this.drop then
			running = false
			note = this.quiet and "Stopped" or result and text or err == "timeout" and "The server didn't answer" or "It can't be crafted right now"
			if not this.quiet then J.Print(this.name .. ": " .. note) end
		end
		pump()
	end)
end

-- Goes on with the first entry the bags have the materials for. What was just made can take a moment to reach the bags.
local waits = 0
pump = function ()
	if job or not running then lineChanged() return end
	if #line == 0 then
		running = false
		lineChanged()
		return
	end
	for _, e in ipairs(line) do
		local r = recipeOf(e)
		if r and (#r.reagents == 0 or makeable(r) > 0) then
			waits = 0
			run(e, r)
			lineChanged()
			return
		end
	end
	waits = waits + 1
	if waits < 8 then
		J.Debounce("tofu-craft-line", 0.3, pump)
	else
		running, waits, note = false, 0, "Materials are missing in your bags"
	end
	lineChanged()
end

-- Starts or goes on. After a login the recipes of the line have to come first.
local function resume()
	initDb()
	if #line == 0 or running then return end
	running, note = true, nil
	loadOwn(pump)
	lineChanged()
end

local function stopLine()
	running, waits = false, 0
	if job then
		job.quiet = true
		J.Request("CRFX", nil, function () end)
	end
	note = "Stopped"
	lineChanged()
end
stopper:SetScript("OnClick", stopLine)

local function dropEntry(e)
	takeOff(e)
	if job and job.entry == e then
		job.drop = true
		J.Request("CRFX", nil, function () end)
	end
	lineChanged()
end

-- Puts n crafts of a recipe at the end of the line, its missing parts before it, and starts. target: what to enchant, { "P", bag, slot } or { "E", 0, slot }, and targetItem its item.
local function craft(r, n, view, target, targetItem)
	initDb()
	forget()
	local steps = not r.poison and planFor(r, n, view) or { { r = r, n = n } }
	for i, s in ipairs(steps) do
		local tail, x, at = line[#line], s.r, i == #steps and target or nil
		local pick = not x.use and pickedCrafter[x.skill] or nil
		if tail and not at and not tail.target and tail.spell == x.spell and tail.item == x.item and tail.use == x.use and tail.view == view and tail.pick == pick then
			tail.count = tail.count + s.n
		else
			local e = { skill = x.skill, spell = x.spell, item = x.item, use = x.use, count = s.n, view = view, pick = pick, credit = creditNow().key, poison = x.poison, target = at, targetItem = at and targetItem }
			kept[e] = x
			table.insert(line, e)
		end
	end
	if running then lineChanged() else resume() end
end

-----------------------------------------
-- what to enchant: the worn items and the ones in the bags that take it, with the vellums, in a menu

-- Where an enchant goes (the kind of the recipe) by the client's names of the slots.
local ENCHANT_SLOTS = {
	["e/1"] = { INVTYPE_HEAD = true }, ["e/3"] = { INVTYPE_SHOULDER = true }, ["e/5"] = { INVTYPE_CHEST = true, INVTYPE_ROBE = true }, ["e/6"] = { INVTYPE_WAIST = true }, ["e/7"] = { INVTYPE_LEGS = true }, ["e/8"] = { INVTYPE_FEET = true },
	["e/9"] = { INVTYPE_WRIST = true }, ["e/10"] = { INVTYPE_HAND = true }, ["e/11"] = { INVTYPE_FINGER = true }, ["e/14"] = { INVTYPE_SHIELD = true }, ["e/16"] = { INVTYPE_CLOAK = true },
	["e/w/1"] = { INVTYPE_WEAPON = true, INVTYPE_2HWEAPON = true, INVTYPE_WEAPONMAINHAND = true, INVTYPE_WEAPONOFFHAND = true }, ["e/w/2"] = { INVTYPE_2HWEAPON = true },
}
local VELLUMS = { armor = { [38682] = true, [37602] = true, [43145] = true }, weapon = { [39349] = true, [39350] = true, [43146] = true } }

StaticPopupDialogs["JOURNAL_REPLACE_ENCHANT"] = {
	text = "%s already has an enchant. Replace it?",
	button1 = YES, button2 = NO,
	OnAccept = function (self, data) if data then data() end end,
	timeout = 0, whileDead = 1, hideOnEscape = 1, showAlert = 1,
}

local function enchantTargets(r)
	local out, slots = {}, ENCHANT_SLOTS[r.kind] or {}
	local vellums = r.skill == 333 and VELLUMS[r.kind:sub(1, 4) == "e/w/" and "weapon" or "armor"] or {}
	local function add(link, target, where)
		local id = link and tonumber(link:match("item:(%d+)"))
		if not id then return end
		local name, _, quality, _, _, _, _, _, place, icon = GetItemInfo(link)
		if not vellums[id] and not slots[place or ""] then return end
		table.insert(out, { name = name or link, id = id, link = link, icon = icon, quality = quality or 1, where = where, target = target, enchanted = (tonumber(link:match("item:%d+:(%d+)")) or 0) > 0 })
	end
	for slot = 1, 19 do add(GetInventoryItemLink("player", slot), { "E", 0, slot }, "worn") end
	for bag = 0, 4 do
		for slot = 1, GetContainerNumSlots(bag) or 0 do add(GetContainerItemLink(bag, slot), { "P", bag, slot }, "in your bags") end
	end
	return out
end

-----------------------------------------
-- the queue panel beside the stock tradeskill window

local side

local function renderSide()
	if not side or not (TradeSkillFrame and TradeSkillFrame:IsShown()) then return end
	initDb()
	if #line == 0 or (IsTradeSkillLinked and IsTradeSkillLinked()) then side:Hide() return end
	local lines = {}
	for i, e in ipairs(line) do
		if i > 12 then
			table.insert(lines, "|cff808080...and " .. (#line - 12) .. " more|r")
			break
		end
		table.insert(lines, ((e.poison or e.use) and GetItemInfo(e.item) or GetSpellInfo(e.spell) or ("Recipe " .. e.spell)) .. " |cffffffffx" .. e.count .. "|r")
	end
	side.text:SetText(table.concat(lines, "\n"))
	side.craft:SetText((running or job) and "Stop" or "Resume")
	side:SetHeight(math.max(90, J.TextHeight(side.text, 190) + 74))
	side:Show()
end

local function makeSide()
	if side or not TradeSkillFrame then return end
	side = J.CreateInset(TradeSkillFrame)
	side:SetWidth(210)
	side:SetPoint("TOPLEFT", TradeSkillFrame, "TOPRIGHT", -34, -14)
	side.title = side:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	side.title:SetPoint("TOPLEFT", side, "TOPLEFT", 10, -8)
	side.title:SetText("Crafting queue")
	side.text = side:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	side.text:SetPoint("TOPLEFT", side.title, "BOTTOMLEFT", 0, -6)
	side.text:SetWidth(190)
	side.text:SetJustifyH("LEFT")
	side.craft = J.CreateButton(side, "Resume", 120, 22)
	side.craft:SetPoint("BOTTOMLEFT", side, "BOTTOMLEFT", 8, 8)
	side.craft:SetScript("OnClick", function () if running or job then stopLine() else resume() end end)
	J.SetTooltip(side.craft, "Crafts what is in the Journal's queue, or stops. Moving or Escape stops it too.")
	local journal = J.CreateButton(side, "Journal", 70, 22)
	journal:SetPoint("LEFT", side.craft, "RIGHT", 4, 0)
	journal:SetScript("OnClick", function () if Journal.OpenTab then Journal.OpenTab("professions") end end)
	side:Hide()
end

-----------------------------------------
-- events

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("TRADE_SKILL_SHOW")
events:RegisterEvent("TRADE_SKILL_CLOSE")
events:RegisterEvent("TRADE_SKILL_UPDATE")
events:RegisterEvent("SKILL_LINES_CHANGED")
events:RegisterEvent("CHAT_MSG_SYSTEM")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("BAG_UPDATE")
events:SetScript("OnEvent", function (self, event, a1, a2)
	if event == "BAG_UPDATE" then
		forget()
	elseif event == "PLAYER_LOGIN" then
		initDb()
	elseif event == "PLAYER_REGEN_DISABLED" then
		if not InCombatLockdown() then ClearOverrideBindings(stopper) end -- Escape is the game's again in a fight
	elseif event == "PLAYER_REGEN_ENABLED" then
		bindEscape()
	elseif event == "TRADE_SKILL_SHOW" then
		makeSide()
		J.Debounce("tofu-prof-side", 0.2, renderSide)
	elseif event == "TRADE_SKILL_UPDATE" then
		J.Debounce("tofu-prof-side", 0.5, renderSide)
	elseif event == "TRADE_SKILL_CLOSE" then
		if side then side:Hide() end
	elseif event == "SKILL_LINES_CHANGED" then
		J.Debounce("tofu-prof-skill", 5.0, markDirty) -- every point gained while crafting
	elseif event == "CHAT_MSG_SYSTEM" then
		-- "You have learned how to create a new item: ..." and "You have learned a new spell: ...".
		local text = tostring(a1 or "")
		local recipe = ERR_LEARN_RECIPE_S and ERR_LEARN_RECIPE_S:gsub("%%s", ".+")
		local spell = ERR_LEARN_SPELL_S and ERR_LEARN_SPELL_S:gsub("%%s", ".+")
		if (recipe and text:find(recipe)) or (spell and text:find(spell)) then J.Debounce("tofu-prof-dirty", 1.0, function () markDirty(true) end) end
	end
end)

J.On("TOFU_PROFESSIONS_CRAFT", renderSide)
-- Before the pages', which draw from it.
J.On("BAGS", function ()
	P.bags = P.bags + 1
	forget()
end)

-----------------------------------------
-- the pages: Primary, Secondary, and Other

local Groups = J.ProfessionGroups

-- A profession's groups in the order picked, kept until its recipes come again.
local trees = setmetatable({}, { __mode = "k" })
local function treeOf(list)
	local key = Groups.Order(db.organize).key
	local t = trees[list]
	if not t or t.key ~= key then
		local groups, at = Groups.Tree(list, key)
		t = { key = key, groups = groups or {}, at = at }
		trees[list] = t
	end
	return t
end

-- The game's crafting stations and tools (SpellFocusObject.dbc and TotemCategory.dbc of 3.3.5a); a tool that is one item goes by its item.
local STATIONS = { [1] = "Anvil", [3] = "Forge", [4] = "Cooking Fire", [543] = "Black Forge", [623] = "Black Anvil", [663] = "Alchemy Lab", [883] = "Moonwell", [1362] = "Icebellow Anvil", [1423] = "Altar of Shadows", [1552] = "Runeforge", [1613] = "Ghostly Cooking Fire" }
local TOOLS = { [6] = "Runed Copper Rod", [7] = "Runed Silver Rod", [8] = "Runed Golden Rod", [9] = "Runed Truesilver Rod", [10] = "Runed Arcanite Rod", [12] = "Philosopher's Stone", [14] = "Arclight Spanner", [15] = "Gyromatic Micro-Adjustor", [41] = "Runed Fel Iron Rod", [62] = "Runed Adamantite Rod", [63] = "Runed Eternium Rod", [121] = "Virtuoso Inking Set", [162] = "Blacksmith Hammer", [190] = "Runed Titanium Rod" }
local TOOL_ITEMS = { [20815] = "Jeweler's Kit", [20824] = "Simple Grinder" }

-- kind: c a category, i one item.
local function toolName(kind, id)
	return kind == "c" and (TOOLS[id] or "a tool") or TOOL_ITEMS[id] or GetItemInfo(id) or "a tool"
end

-- How to get a specialization here: the profession trainers' quests of the original game, or Meezlo Coinwhistle's tomes; the three weapon masters have only a tome.
local TOME_ONLY = { [17041] = true, [17040] = true, [17039] = true }

local function specTooltip(owner, spec, view)
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	GameTooltip:SetHyperlink("spell:" .. spec.spell)
	local names = {}
	for _, c in ipairs(spec.who) do if charInView(c, view) then table.insert(names, J.ClassColored(c.name, c.class)) end end
	GameTooltip:AddLine(" ")
	GameTooltip:AddLine(#names > 0 and "Learned by " .. table.concat(names, ", ") or "Not learned by anyone in this view", #names > 0 and 0.4 or 1, #names > 0 and 1 or 0.4, 0.4, true)
	if #names == 0 then GameTooltip:AddLine((TOME_ONLY[spec.spell] and "From" or "From its quest, or from") .. " a tome sold by Meezlo Coinwhistle on GM Island. One specialization doesn't rule out another.", 0.8, 0.8, 0.8, true) end
	GameTooltip:Show()
end

local ROW_ICONS = { [RUNEFORGING] = "Interface\\Icons\\Spell_DeathKnight_FrozenRuneWeapon", [POISONS] = "Interface\\Icons\\Ability_Poisons", [GONE] = "Interface\\Icons\\INV_Misc_Note_02" }

-- Why nobody can learn a recipe, and what it would make (src/JournalTofuProfessions.cpp, MISSING).
local WHY = { "No trainer, item, or quest teaches it.", "The item that teaches it exists, but nothing in the game gives it.", "The game's data links it to no profession, and nothing teaches it.", "The game's data has no craft for it any more." }

-- What the page takes from above, in one table: Lua 5.1 lets a function use 60 outer names at most. enchantMenu is made at the first enchant.
local kit = { goneState = goneState, goneText = goneText, goneStates = GONE_STATES, groups = Groups, treeOf = treeOf, ownTooltip = ownTooltip, credits = CREDITS, creditNow = creditNow, askCrafter = askCrafter, crafterPick = crafterPick, stations = STATIONS, toolName = toolName, specTooltip = specTooltip, enchantTargets = enchantTargets, craft = craft, resume = resume, stopLine = stopLine, dropEntry = dropEntry, recipeOf = recipeOf, shown = {} }
function kit.line() return line end
function kit.job() return job end
function kit.running() return running end
function kit.last() return last end
function kit.note() return note end

-----------------------------------------
-- the right side of a page: the picked recipe as cards, and under it the one card to craft with

-- Pictures for the stations; the items the tools of a group stand for (IDs from recall).
kit.stationIcons = { [1] = "Trade_BlackSmithing", [543] = "Trade_BlackSmithing", [623] = "Trade_BlackSmithing", [1362] = "Trade_BlackSmithing", [3] = "Spell_Fire_Fire", [4] = "Spell_Fire_Fire", [1613] = "Spell_Fire_Fire", [663] = "Trade_Alchemy", [883] = "Spell_Nature_MoonGlow", [1423] = "Spell_Shadow_SealOfKings", [1552] = "Spell_DeathKnight_FrozenRuneWeapon" }
kit.toolItems = { [6] = 6218, [7] = 6339, [8] = 11130, [9] = 11145, [10] = 16207, [41] = 22461, [62] = 22462, [63] = 22463, [190] = 44452, [12] = 9149, [14] = 6219, [15] = 10498, [121] = 39505, [162] = 5956 }

function kit.qualityColor(quality)
	local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality or 1]
	return c and c.hex or "|cffffffff", c and c.r or 1, c and c.g or 1, c and c.b or 1
end

-- What stands in the way of crafting a recipe whatever the materials, or nil.
function kit.whyNot(r, v)
	if canMake(r, v) then return nil end
	if has(r.flags, RECIPE_LOCKED) then return nil end -- the head says so
	if r.skill == RUNEFORGING then return select(2, UnitClass("player")) == "DEATHKNIGHT" and "This character doesn't know that rune" or "Only a Death Knight who knows it" end
	local others = knownIn(r, "E")
	return v == "C" and others and "Another character's: switch to Account" or not others and "Nobody knows it yet" or "Nobody in this view knows it"
end

-- ctx: view(), profession() the one shown when no recipe is picked. Returns Show(recipe), and Craft() for what changes with each craft.
function kit.recipePanel(right, ctx)
	local GAP, TILE = 6, 32
	local shown -- the recipe on the page
	local out = {}

	local craftCard = J.CreateCard(right, true)
	craftCard:SetPoint("BOTTOMLEFT", right, "BOTTOMLEFT", 6, 6)
	craftCard:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", -6, 6)
	local area = J.CreateScrollArea(right)
	area:SetPoint("TOPLEFT", right, "TOPLEFT", 6, -6)
	local content = area.content
	-- What is drawn on the cards themselves lies here: on the content it would be behind their background.
	local over = CreateFrame("Frame", nil, content)
	over:SetAllPoints(content)
	local function width() local w = area:GetWidth() or 0 return w > 100 and w or 500 end

	-- An icon in a border with a name and a line under it.
	local function makeTile(parent)
		local f = CreateFrame("Button", nil, parent)
		f.edge = f:CreateTexture(nil, "BORDER")
		f.icon = f:CreateTexture(nil, "ARTWORK")
		f.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
		f.edge:SetPoint("TOPLEFT", f.icon, "TOPLEFT", -1, 1)
		f.edge:SetPoint("BOTTOMRIGHT", f.icon, "BOTTOMRIGHT", 1, -1)
		f.text = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		f.text:SetJustifyH("LEFT")
		f.sub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		f.sub:SetJustifyH("LEFT")
		f.value = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		f.value:SetPoint("RIGHT", f, "RIGHT", -4, 0)
		J.CreateHighlight(f, 0.25)
		f:SetScript("OnLeave", function () GameTooltip:Hide() end)
		return f
	end
	-- opts: icon, size, text, font, sub, value, edge { r, g, b }, indent, tip (fn of the tile), click
	local function fillTile(f, opts)
		local size = opts.size or TILE - 6
		f:SetHeight(size + 6)
		f.icon:ClearAllPoints()
		local from = 4 + (opts.indent or 0)
		f.icon:SetPoint("LEFT", f, "LEFT", from, 0)
		f.icon:SetSize(size, size)
		f.icon:SetTexture(opts.icon)
		setShown(f.icon, opts.icon ~= nil)
		setShown(f.edge, opts.icon ~= nil)
		local e = opts.edge or { 0.42, 0.35, 0.24 }
		f.edge:SetTexture(e[1], e[2], e[3], 1)
		local x, two = from + (opts.icon and size + 8 or 0), opts.sub ~= nil and opts.sub ~= ""
		f.text:SetFontObject(opts.font or GameFontHighlight)
		f.value:SetText(opts.value or "")
		for _, fs in ipairs({ f.text, f.sub }) do
			fs:ClearAllPoints()
			fs:SetPoint("LEFT", f, "LEFT", x, not two and 0 or fs == f.text and size * 0.22 or -size * 0.26)
			fs:SetPoint("RIGHT", f.value, "LEFT", -6, not two and 0 or fs == f.text and size * 0.22 or -size * 0.26)
			fs:SetHeight(fs == f.text and opts.font and 18 or 13)
		end
		f.text:SetText(opts.text or "")
		f.sub:SetText(two and opts.sub or "")
		f:SetScript("OnEnter", opts.tip)
		f:SetScript("OnClick", opts.click)
		f:EnableMouse(opts.tip ~= nil or opts.click ~= nil)
	end

	local cards = J.CreatePool(function ()
		local c = J.CreateCard(content)
		c.title = c:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		c.title:SetPoint("TOPLEFT", c, "TOPLEFT", 10, -8)
		c.right = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		c.right:SetPoint("TOPRIGHT", c, "TOPRIGHT", -10, -9)
		return c
	end)
	local tiles = J.CreatePool(function () return makeTile(content) end)
	local turned, folds = {}, {} -- the rows that were opened, and what is open under Sources
	J.On("START_OVER", function () wipe(turned) wipe(folds) end)
	local rows, card = { content = content }, nil -- card: the one being filled
	J.CreatePanelRows(rows, { page = ctx.page, folds = function () return turned end, redraw = function () out.Show(shown) end, level = function () return card:GetFrameLevel() + 2 end })
	local texts = J.CreatePool(function ()
		local fs = over:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		fs:SetJustifyH("LEFT")
		fs:SetSpacing(2)
		return fs
	end)

	-- y: how far down the card goes, top: where it starts on the page.
	local y, top
	local function open(title, info)
		card, y = cards:Get(), title and 28 or 8
		card:ClearAllPoints()
		card:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -top)
		card:SetPoint("RIGHT", content, "RIGHT", 0, 0)
		card.title:SetText(title or "")
		card.right:SetText(info or "")
		over:SetFrameLevel(card:GetFrameLevel() + 2)
		return card
	end
	local function close()
		card:SetHeight(y + 6)
		top = top + y + 6 + GAP
		area:SetContentHeight(top)
	end
	-- half: 1 or 2 for half of the card, nil for all of it.
	local function tile(opts, half)
		local f = tiles:Get()
		f:ClearAllPoints()
		f:SetFrameLevel(card:GetFrameLevel() + 2)
		f:SetPoint("TOPLEFT", card, half == 2 and "TOP" or "TOPLEFT", half == 2 and 3 or 6, -y)
		f:SetPoint("RIGHT", card, half == 1 and "CENTER" or "RIGHT", half == 1 and -3 or -6, 0)
		fillTile(f, opts)
		if half ~= 1 then y = y + f:GetHeight() + 2 end
		return f
	end
	-- Core's rows in the card, over all of it or half.
	local function core(name, half, ...)
		rows.x, rows.y, rows.width = half == 2 and math.floor(width() / 2) + 3 or 6, top + y, half and math.floor(width() / 2) - 9 or width() - 16
		local got = rows[name](...)
		if half ~= 1 then y = rows.y - top end
		return got
	end
	local function text(words, font)
		local fs = texts:Get()
		fs:ClearAllPoints()
		fs:SetFontObject(font or GameFontHighlight)
		fs:SetPoint("TOPLEFT", card, "TOPLEFT", 10, -y)
		fs:SetText(words)
		y = y + J.TextHeight(fs, width() - 24) + 6
	end

	-----------------------------------------
	-- the recipe

	local crafterOf, crafter -- who crafts the recipe: what the answer is for, and the server's answer

	-- A tool of the recipe, the i-th: whether it is there, and in whose bags that was looked up: nil and "Asking..." until the server has said who crafts.
	local function toolState(r, v, i)
		local c = crafter and crafter.recipe == r and crafter.view == v and crafter or nil
		local whose, all = tostring(c and c.tools or ""):match("^([cm])(%d+)$")
		if not whose then
			if canMake(r, v) and r.skill ~= RUNEFORGING and not r.poison and not c then return nil, "Finding out who crafts this..." end
			local has_ = not has(r.flags, RECIPE_NO_TOOL)
			return has_, "Checked in your bags.", has_ and "You have it." or "You don't have it."
		end
		local has_ = all:sub(i, i) == "1"
		if whose == "c" then return has_, "Checked in " .. c.name .. "'s bags, who is crafting this.", c.name .. (has_ and " has it." or " doesn't have it.") end
		return has_, c.me and "Checked in your bags: this character is crafting it." or "Checked in your bags: " .. c.name .. " is crafting this with your tools.", has_ and "You have it." or "You don't have it."
	end

	-- Station and tools, at the right of the head, each tool with a mark for there or missing.
	local needs = J.CreatePool(function () return makeTile(content) end)
	local function drawNeeds(r, head)
		needs:Reset()
		local list = {}
		if r.station > 0 then table.insert(list, { "Interface\\Icons\\" .. (kit.stationIcons[r.station] or "INV_Misc_Wrench_01"), "Crafted at: " .. (kit.stations[r.station] or "a crafting station") }) end
		local tools = 0
		for kind, id in r.tools:gmatch("([ci])(%d+)") do
			id, tools = tonumber(id), tools + 1
			local item = kind == "i" and id or kit.toolItems[id]
			table.insert(list, { item and J.ItemIcon(item) or "Interface\\Icons\\INV_Misc_Wrench_01", "Tool: " .. kit.toolName(kind, id), tools })
		end
		local v = ctx.view()
		for i, n in ipairs(list) do
			local f = needs:Get()
			f:ClearAllPoints()
			f:SetWidth(34)
			f:SetPoint("RIGHT", head, "RIGHT", -(#list - i) * 36, 0)
			f:SetFrameLevel(head:GetFrameLevel() + 2)
			local there, where, says
			if n[3] then there, where, says = toolState(r, v, n[3]) end
			fillTile(f, { icon = n[1], edge = there and { 0.3, 0.75, 0.3 } or there == false and { 0.9, 0.2, 0.15 } or nil, tip = function (self)
				GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
				GameTooltip:AddLine(n[2], 1, 1, 1)
				if where then GameTooltip:AddLine(where, 0.8, 0.8, 0.8, true) end
				if says then GameTooltip:AddLine(says, there and 0.4 or 1, there and 1 or 0.33, there and 0.4 or 0.33, true) end
				GameTooltip:Show()
			end })
			if not f.mark then
				f.mark = f:CreateTexture(nil, "OVERLAY")
				f.mark:SetSize(13, 13)
				f.mark:SetPoint("BOTTOMRIGHT", f.icon, "BOTTOMRIGHT", 3, -3)
			end
			f.mark:SetTexture(there and TICK or "Interface\\RaidFrame\\ReadyCheck-NotReady")
			setShown(f.mark, there ~= nil)
		end
		return #list
	end

	local function drawHead(r, v)
		local gone, known, locked = r.skill == GONE, knownIn(r, v), has(r.flags, RECIPE_LOCKED)
		local name, _, quality = nil, nil, nil
		if r.item > 0 then
			name, _, quality = GetItemInfo(r.item)
			if not name then J.QueryItem(r.item) end
		end
		local _, qr, qg, qb = kit.qualityColor(quality)
		local state
		if gone then
			local of = skillById(r.of)
			state = "|cffb9b2a6Unobtainable|r" .. (of and "   " .. of.name or "")
		elseif known then
			state = r.poison and "|cff66ff66Usable|r" or "|cff66ff66Known|r"
		elseif locked then
			state = J.StageTag(r.era)
		else
			state = r.poison and "|cffffd200Not usable yet|r" or "|cffffd200" .. (kit.whyNot(r, v) or "Not known") .. "|r"
		end
		if known and not gone and kit.whyNot(r, v) then state = "|cffffd200" .. kit.whyNot(r, v) .. "|r" end
		if J.FACTION_RGB[r.faction] then state = state .. "   " .. J.FactionText(r.faction, J.FACTION_NAME[r.faction]) .. " only" end
		if r.count > 1 then state = state .. "   |cffc0c0c0makes " .. r.count .. "|r" end
		open()
		local f = tile({ icon = recipeIcon(r), size = 44, text = recipeName(r), font = GameFontNormalLarge, sub = state, edge = { qr, qg, qb },
			tip = function (self) if r.spell > 0 or gone then kit.ownTooltip(self, r) else J.ShowItemTooltip(self, r.item) end end,
			click = r.item > 0 and function () J.HandleItemClick(r.item) end or nil })
		f.text:SetTextColor(qr, qg, qb)
		local n = drawNeeds(r, f)
		f.value:SetText("")
		f.text:SetPoint("RIGHT", f, "RIGHT", -8 - n * 36, 44 * 0.22)
		f.sub:SetPoint("RIGHT", f, "RIGHT", -8 - n * 36, -44 * 0.26)
		close()
	end

	-- From the skill it is learned at to where it gives nothing more, with the skill of whoever crafts it (Chris, 2026-12-29).
	local segments, marks = {}, {}
	for i = 1, 4 do
		segments[i] = over:CreateTexture(nil, "ARTWORK")
		segments[i]:SetHeight(9)
		marks[i] = over:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	end
	local pointer = over:CreateTexture(nil, "OVERLAY")
	pointer:SetTexture(1, 1, 1, 1)
	pointer:SetSize(2, 15)
	local pointerText = over:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	local function hideSkill()
		for i = 1, 4 do segments[i]:Hide() marks[i]:Hide() end
		pointer:Hide()
		pointerText:Hide()
	end
	local whoCrafts -- set further down
	local function drawSkill(r, v)
		hideSkill()
		if r.gray <= 0 or r.poison or r.skill == RUNEFORGING then return end
		local s, w = skillById(r.skill), whoCrafts(r, v)
		-- Nobody to craft it: this character, or the best one of the view, with what learning it would give.
		local later = not canMake(r, v)
		if later then
			local best = s and s.value == 0 and v ~= "C" and highest(r.skill, v)
			w = s and s.value > 0 and { name = UnitName("player"), value = s.value, max = s.max } or best and { name = best.char.name, value = best.value, max = best.max } or nil
		end
		local info, color = "", "ffb9b2a6"
		if w and w.max > 0 and w.value >= w.max then
			info = "None: at the skill cap"
		elseif w and later then
			info = w.value < r.learnAt and "Needs " .. r.learnAt .. " to learn" or ""
		elseif w and w.chance then
			local mid = math.floor((r.yellow + r.gray) / 2)
			info = (w.chance % 10 == 0 and "%d%%" or "%.1f%%"):format(w.chance / 10)
			color = w.value < r.yellow and "ffff8040" or w.value < mid and "ffffff00" or w.value < r.gray and "ff40bf40" or color
		end
		open("Skill-up", (w and kit.colored(w.name) .. (later and not knownIn(r, v) and ", once learned" or "") .. (info ~= "" and "  " or "") or "") .. "|c" .. color .. info .. "|r")
		local from, mid = math.min(r.learnAt, r.yellow), math.floor((r.yellow + r.gray) / 2)
		local to = r.gray + math.max(8, (r.gray - from) * 0.15)
		local long = width() - 20
		local at, colors = { from, r.yellow, mid, r.gray, to }, { SKILL_UP.orange, SKILL_UP.yellow, SKILL_UP.green, SKILL_UP.gray }
		for i = 1, 4 do
			local x, x2 = (at[i] - from) / (to - from) * long, (at[i + 1] - from) / (to - from) * long
			local seg, c = segments[i], colors[i]
			setShown(seg, x2 - x >= 1)
			if x2 - x >= 1 then
				seg:ClearAllPoints()
				seg:SetPoint("TOPLEFT", card, "TOPLEFT", 10 + x, -y - 14)
				seg:SetWidth(x2 - x)
				seg:SetTexture(c[1], c[2], c[3], 0.85)
			end
			setShown(marks[i], x2 - x >= 26)
			marks[i]:ClearAllPoints()
			marks[i]:SetPoint("TOPLEFT", card, "TOPLEFT", 10 + x, -y)
			marks[i]:SetText(at[i])
			marks[i]:SetTextColor(c[1], c[2], c[3])
		end
		if w and w.value > 0 then
			local part = math.max(0, math.min(1, (w.value - from) / (to - from)))
			pointer:ClearAllPoints()
			pointer:SetPoint("TOPLEFT", card, "TOPLEFT", 9 + part * long, -y - 11)
			pointer:Show()
			pointerText:ClearAllPoints()
			pointerText:SetPoint(part > 0.5 and "TOPRIGHT" or "TOPLEFT", card, "TOPLEFT", 10 + part * long, -y - 28)
			pointerText:SetText(w.name .. " " .. J.Count(w.value, w.max))
			pointerText:Show()
		end
		-- As high while the server's answer is awaited, so that the cards below stay where they are.
		y = y + ((w or not later) and 42 or 26)
		close()
	end

	local countBox -- set below
	local function count() return math.max(1, tonumber(countBox:GetText()) or 1) end

	-- What a click on a material opens, and what its hover says of it: its slot in the Compendium, or for a weapon or armor piece without one the quest that gives it (Chris, 2027-01-01). Nothing when there is neither.
	local quests = {} -- by item: the source that is a quest, false for none, true while the server is asked
	local function materialLink(item)
		if Journal.InCompendium and Journal.InCompendium(item) then return function () Journal.OpenCompendium(item) end, "Click to open it in the Compendium." end
		local place = select(9, GetItemInfo(item))
		if not J.NonEmpty(place) or place == "INVTYPE_BAG" then
			if place and Journal.InCompendium and Journal.InCompendium(item) == nil then return function () Journal.OpenCompendium(item) end, "Click to open it in the Compendium." end
			return function () end
		end
		if quests[item] == nil then
			quests[item] = true
			J.LoadSourcesNear("I", item, function (list)
				local found = false
				for _, src in ipairs(list or {}) do if src.kind == "Q" and not found and J.SourcePage(src) then found = src end end
				if list == nil then found = nil end -- no answer: asked again at the next draw
				local was = quests[item]
				quests[item] = found
				if was == true and found and shown and right:IsVisible() then out.Show(shown) end
			end)
		end
		local quest = type(quests[item]) == "table" and quests[item] or nil
		if not quest then return function () end end
		return function () Journal.OpenQuest(quest.quest) end, "Click to open the quest that gives it."
	end

	local function drawMaterials(r, v)
		if #r.reagents == 0 then
			if r.poison and not has(r.flags, RECIPE_LOCKED) then
				open("Price", J.Money(r.price) .. " each")
				text("Since Wrath of the Lich King, poisons are bought ready-made.", GameFontHighlightSmall)
				close()
			end
			return
		end
		local enchant = r.item == 0
		local times = not enchant and canMake(r, v) and count() or 1
		local missing = canMake(r, v) and not r.poison and select(2, planFor(r, times, v)) or nil
		open("Materials", r.poison and "Before Wrath, rogues make their poisons from materials." or times > 1 and "for " .. times or "")
		local from, tallest = y, 0
		for i, g in ipairs(r.reagents) do
			local name, _, quality = GetItemInfo(g.item)
			if not name then J.QueryItem(g.item) end
			local need, bags = g.count * times, GetItemCount(g.item) or 0
			local bank = (GetItemCount(g.item, true) or 0) - bags
			local enough, comes = bags >= need, missing and not missing[g.item]
			local click, tip = materialLink(g.item)
			core("Row", i % 2 == 1 and 1 or 2, J.ItemRow(g.item, { click = click, tip = tip,
				desc = (enough and "|cff66ff66" or comes and "|cffffd200" or "|cffff6666") .. J.Count(bags, need) .. "|r" .. (not enough and (comes and "  crafted first" or bank > 0 and "  |cffc0c0c0" .. bank .. " in the bank|r") or "") }))
			tallest = math.max(tallest, rows.y - top - y)
			if i % 2 == 0 or i == #r.reagents then
				y = math.max(y, from + tallest)
				from, tallest = y, 0
			end
		end
		close()
	end

	local function drawSources(r)
		open("Sources")
		local start = y
		if has(r.flags, RECIPE_AUTO) then core("Row", nil, { icon = "Interface\\Icons\\INV_Misc_Book_09", text = "Learned on its own", desc = "with the profession's skill" }) end
		if has(r.flags, RECIPE_DISCOVERY) then core("Row", nil, { icon = "Interface\\Icons\\INV_Misc_QuestionMark", text = "Discovery", desc = "a chance when you craft other recipes of this profession" }) end
		local mine, at, before = card, y, top
		local wait = texts:Get()
		wait:ClearAllPoints()
		wait:SetFontObject(GameFontDisableSmall)
		wait:SetPoint("TOPLEFT", card, "TOPLEFT", 10, -y)
		wait:SetText("Loading...")
		y = y + 16
		close()
		local kind, id = r.poison and "I" or "S", r.poison and r.item or r.spell
		local turn, answered = out.turn, false
		if folds.of ~= r then folds.of, folds.all = r, nil end
		J.LoadSourcesNear(kind, id, function (list)
			if turn ~= out.turn or shown ~= r then return end
			if answered then out.Show(r) return end -- where a container comes from
			answered = true
			wait:SetText("")
			card, y, top = mine, at, before
			core("Sources", nil, J.GroupSources(list or {}, kind, id), folds)
			if y == start then text("No source found on this server.", GameFontDisableSmall) end
			close()
		end)
	end

	-- With no recipe picked: everyone in the view who has the profession.
	local function drawPeople(s, v)
		open(s and s.name or "Professions")
		local any = false
		for _, l in ipairs(s and P.levels[s.id] or {}) do
			if charInView(l.char, v) then
				any = true
				core("Row", nil, { text = J.ClassIcon(l.char.class, 18) .. "  " .. J.ClassColored(l.char.name, l.char.class), figure = J.Count(l.value, l.max) })
			end
		end
		if s and not any and s.id ~= POISONS and s.id ~= RUNEFORGING then text(v == "C" and "This character has not trained it." or "Nobody in this view has trained it.", GameFontDisable) end
		if not s or not NO_RECIPES[s.id] then text("Pick a recipe to see what it needs and where it comes from.", GameFontDisable) end
		close()
	end

	-----------------------------------------
	-- crafting: who, how many, and the line

	function kit.colored(name)
		for _, c in ipairs(P.chars) do if c.name == name then return J.ClassColored(name, c.class) end end
		return name
	end
	local who = J.CreateDropdown(craftCard, 110, function ()
		local r, items = shown, { { text = "Crafted by", isTitle = true, notCheckable = true } }
		local pick = r and kit.crafterPick(r.skill)
		local function changed()
			crafterOf = nil
			out.Craft()
		end
		for _, c in ipairs(kit.credits) do
			table.insert(items, { text = c.name, checked = not pick and kit.creditNow() == c, tooltipTitle = c.name, tooltipText = c.tip, func = function ()
				db.credit = c.key
				if r then kit.crafterPick(r.skill, false) end
				changed()
			end })
		end
		table.insert(items, { text = "|TInterface\\Buttons\\WHITE8X8:1:170|t", disabled = true, notCheckable = true })
		for _, c in ipairs(r and knownBy(r, ctx.view()) or {}) do
			local words, spec = J.ClassColored(c.name, c.class), {}
			for _, l in ipairs(P.levels[r.skill] or {}) do if l.char.name == c.name then words = words .. "  " .. J.Count(l.value, l.max) end end
			for _, s in ipairs(P.specs[r.skill] or {}) do for _, w in ipairs(s.who) do if w.name == c.name then table.insert(spec, GetSpellInfo(s.spell) or nil) end end end
			table.insert(items, { text = words, checked = pick == c.name, tooltipTitle = c.name, tooltipText = (#spec > 0 and table.concat(spec, ", ") .. ". " or "") .. "Crafts everything it knows in this profession until you close the Journal.", func = function ()
				kit.crafterPick(r.skill, c.name)
				changed()
			end })
		end
		return items
	end)
	who:SetHeight(24)
	J.SetTooltip(who, function (tip)
		tip:AddLine("Crafted by")
		local pick = shown and kit.crafterPick(shown.skill)
		tip:AddLine("Your choice: " .. (pick and kit.colored(pick) or kit.creditNow().name), 1, 1, 1)
		if crafter and crafter.recipe == shown then
			local n = crafter.max > 0 and " (" .. J.Count(crafter.value, crafter.max) .. ")" or ""
			tip:AddLine(crafter.name .. n .. ": " .. (crafter.why == "p" and "your pick" or crafter.why == "m" and (crafter.tools == "-" and "knows it" or "knows it and has the tool") or crafter.why == "i" and "has " .. (GetSpellInfo(crafter.spec) or "the specialization") or crafter.why == "f" and "learned it first" or "can gain skill") .. ".", 0.4, 1, 0.4, true)
		end
		tip:AddLine("Whoever crafts gets the skill point and the achievement progress, at once or at its next login, and its specialization counts. What is made goes into this character's bags.", 1, 1, 1, true)
	end)

	countBox = J.CreateEditBox(craftCard, 40, true)
	countBox:SetText("1")
	J.SetTooltip(countBox, "How many to craft.")
	local makeButton = J.CreateButton(craftCard, "Craft", 110, 24)
	local allButton = J.CreateButton(craftCard, "Craft all", 110, 24)
	J.SetTooltip(makeButton, "Crafts it with the materials in your bags, at the right crafting station. Press it again, or on another recipe, and it goes in the queue. Parts your characters can make are crafted first, and motes, essences, and the like are turned into what it takes.")
	J.SetTooltip(allButton, "As many as the materials in your bags allow, beside what the queue needs. Parts that your characters can make count too, and motes, essences, and the like that turn into what it takes. Those are made first.")

	local rule = craftCard:CreateTexture(nil, "ARTWORK")
	rule:SetTexture(0.36, 0.33, 0.27, 0.8)
	rule:SetHeight(1)
	local now = makeTile(craftCard)
	now:SetPoint("RIGHT", craftCard, "RIGHT", -100, 0)
	local bar = J.CreateBar(now, 8)
	bar:SetTint(0.85, 0.64, 0)
	bar:SetPoint("BOTTOMLEFT", now, "BOTTOMLEFT", 46, 4)
	bar:SetPoint("RIGHT", now, "RIGHT", -6, 0)
	local stop = J.CreateButton(craftCard, "Stop", 66, 22)
	stop:SetPoint("RIGHT", craftCard, "RIGHT", -30, 0)
	J.SetTooltip(stop, function (tip)
		tip:AddLine((kit.running() or kit.job()) and "Stops crafting. The queue waits." or "Goes on with the queue.", 1, 1, 1, true)
		tip:AddLine("Moving or Escape stops it too.", 0.8, 0.8, 0.8, true)
	end)
	stop:SetScript("OnClick", function () if kit.running() or kit.job() then kit.stopLine() else kit.resume() end end)
	local function makeRemove(parent)
		local b = CreateFrame("Button", nil, parent)
		b:SetSize(16, 16)
		b.x = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		b.x:SetPoint("CENTER", b, "CENTER", 0, 0)
		b.x:SetText("x")
		J.CreateHighlight(b)
		return b
	end
	local drop = makeRemove(craftCard)
	drop:SetPoint("RIGHT", craftCard, "RIGHT", -10, 0)
	J.SetTooltip(drop, "Takes it off the queue.")
	-- The cast of the craft under way, as the client's own cast bar shows it.
	bar:SetScript("OnUpdate", function (self)
		local job = kit.job()
		local name, _, _, _, from, to = UnitCastingInfo("player")
		if job and name and from and to and to > from and name == GetSpellInfo(job.spell) then
			self:SetMinMaxValues(0, 1)
			self:SetValue(math.max(0, math.min(1, (GetTime() * 1000 - from) / (to - from))))
		else
			self:SetValue(0)
		end
	end)
	local nextText = craftCard:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	nextText:SetText("Next")
	local SLOTS = 9
	local queued = {}
	for i = 1, SLOTS do
		local f = J.CreateItemButton(craftCard, 26)
		queued[i] = f
	end
	local more = craftCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")

	local function entryLook(e)
		local r = kit.recipeOf(e)
		local name = r and recipeName(r) or GetSpellInfo(e.spell or 0) or "Recipe"
		return name, r and recipeIcon(r) or e.item and e.item > 0 and J.ItemIcon(e.item) or "Interface\\Icons\\INV_Misc_QuestionMark"
	end

	-- The line under the controls, from at down. Returns where it ends.
	local function drawLine(at, ruled)
		local all, job = kit.line(), kit.job()
		local first = job and not job.drop and job.entry or all[1]
		local any = first ~= nil
		setShown(rule, ruled)
		rule:ClearAllPoints()
		rule:SetPoint("TOPLEFT", craftCard, "TOPLEFT", 8, -at)
		rule:SetPoint("TOPRIGHT", craftCard, "TOPRIGHT", -8, -at)
		for _, f in ipairs({ now, stop, drop }) do setShown(f, any) end
		for _, f in ipairs(queued) do f:Hide() end
		nextText:Hide()
		more:Hide()
		if not any then
			setShown(rule, false)
			return at
		end
		at = at + 5
		local name, icon = entryLook(first)
		now:SetPoint("TOPLEFT", craftCard, "TOPLEFT", 6, -at)
		fillTile(now, { icon = icon, size = 30, text = name .. (first.count > 1 and "  |cffc0c0c0" .. first.count .. " left|r" or ""), sub = " " })
		now.sub:SetText(not kit.running() and not job and "|cffffd200" .. (kit.note() or "Waiting") .. "|r" or "")
		now.sub:SetPoint("LEFT", now, "LEFT", 46, -8)
		setShown(bar, kit.running() or job ~= nil)
		stop:SetPoint("TOP", craftCard, "TOP", 0, -at - 7)
		stop:SetText((kit.running() or job) and "Stop" or "Resume")
		drop:SetPoint("TOP", craftCard, "TOP", 0, -at - 10)
		drop:SetScript("OnClick", function () kit.dropEntry(first) end)
		at = at + 38
		local i = 0
		for _, e in ipairs(all) do
			if e ~= first then
				i = i + 1
				local f = queued[i]
				if f then
					local n, tex = entryLook(e)
					f:ClearAllPoints()
					f:SetPoint("TOPLEFT", craftCard, "TOPLEFT", 44 + (i - 1) * 31, -at - 2)
					f:SetItem(tex, nil, e.count)
					J.SetTooltip(f, function (tip)
						tip:AddLine(n .. " x" .. e.count, 1, 1, 1)
						tip:AddLine("Click to take it off the queue.", 0.6, 0.8, 1)
					end)
					f:SetScript("OnClick", function () GameTooltip:Hide() kit.dropEntry(e) end)
					f:Show()
				end
			end
		end
		if i > 0 then
			nextText:ClearAllPoints()
			nextText:SetPoint("TOPLEFT", craftCard, "TOPLEFT", 10, -at - 10)
			nextText:Show()
			if i > SLOTS then
				more:ClearAllPoints()
				more:SetPoint("TOPLEFT", craftCard, "TOPLEFT", 46 + SLOTS * 31, -at - 10)
				more:SetText("and " .. (i - SLOTS) .. " more")
				more:Show()
			end
			at = at + 32
		end
		return at + 2
	end

	-- Who crafts the recipe: { name, value, max, chance }. While the queue runs, whoever made the last one; nil until the server has said.
	whoCrafts = function (r, v)
		local made = kit.job() and kit.last()
		if made and made.spell == r.spell then return { name = made.by, value = made.value, max = made.max, chance = made.chance } end
		return crafter and crafter.recipe == r and crafter.view == v and crafter or nil
	end
	local function sayCrafter(r, v)
		local w = whoCrafts(r, v)
		who:SetText(kit.colored(v == "C" and UnitName("player") or w and w.name or kit.crafterPick(r.skill) or "..."))
	end
	local function askCrafter(r, v)
		J.SetEnabled(who, v ~= "C")
		local key = r.spell .. v .. kit.creditNow().key .. (kit.crafterPick(r.skill) or "") .. "/" .. (P.crafts or 0) .. (r.tools ~= "-" and "/" .. P.bags or "")
		sayCrafter(r, v)
		if crafterOf == key or kit.job() then return end
		crafterOf = key
		kit.askCrafter(r, v, function (c)
			if crafterOf ~= key then return end
			crafter = c
			if not c then
				crafterOf = nil
				return
			end
			c.recipe, c.view = r, v
			if shown == r and right:IsVisible() then out.Show(r) end -- the skill-up card is the crafter's
		end)
	end

	local function enchantMenu(r, v, owner)
		local items = { { text = "Enchant which item?", isTitle = true, notCheckable = true } }
		for i, t in ipairs(kit.enchantTargets(r)) do
			if i > 28 then break end
			table.insert(items, { text = kit.qualityColor(t.quality) .. t.name .. "|r  " .. t.where, icon = t.icon, notCheckable = true, func = function ()
				local function go() kit.craft(r, 1, v, t.target, t.id) end
				if t.enchanted then
					local popup = StaticPopup_Show("JOURNAL_REPLACE_ENCHANT", t.name)
					if popup then popup.data = go end
				else
					go()
				end
			end })
		end
		if #items == 1 then table.insert(items, { text = "Nothing you wear or carry takes it", disabled = true, notCheckable = true }) end
		table.insert(items, { text = CANCEL or "Cancel", notCheckable = true, func = function () end })
		kit.enchantMenu = kit.enchantMenu or CreateFrame("Frame", "JournalTofuEnchantMenu", UIParent, "UIDropDownMenuTemplate")
		EasyMenu(items, kit.enchantMenu, owner, 0, 0, "MENU")
	end

	-- The whole card: the controls for a recipe that can be crafted here, and the line when something is in it. Gone without either.
	function out.Craft()
		local r, v = shown, ctx.view()
		local can = r ~= nil and r.skill ~= GONE and canMake(r, v)
		local enchant = can and not r.poison and r.item == 0
		local buys = can and r.poison and #r.reagents == 0
		local asks = can and r.skill ~= RUNEFORGING and not r.poison
		setShown(who, asks or false)
		setShown(countBox, can and not enchant)
		setShown(makeButton, can)
		setShown(allButton, can and not enchant and not buys)
		local at = 8
		if asks then askCrafter(r, v) end
		if can then
			-- One line: the buttons share what the count leaves.
			local row = {}
			for _, w in ipairs({ who, countBox, makeButton, allButton }) do if w:IsShown() then table.insert(row, w) end end
			local boxes = countBox:IsShown() and 1 or 0
			local each = math.floor(((craftCard:GetWidth() or 0) - 20 - boxes * 46 - (#row - 1) * 6) / (#row - boxes))
			local x = 10
			for _, w in ipairs(row) do
				local box = w == countBox
				w:ClearAllPoints()
				w:SetPoint("TOPLEFT", craftCard, "TOPLEFT", box and x + 6 or x, box and -at - 2 or -at)
				if not box then w:SetWidth(math.max(60, each)) end
				x = x + (box and 46 or each) + 6
			end
			at = at + 30
			local n, wants = most(r, v, true), enchant and 1 or count()
			local ready = buys or #r.reagents == 0 or n >= wants or not r.poison and planFor(r, wants, v) ~= nil
			makeButton:SetText(enchant and "Enchant" or buys and "Buy" or "Craft")
			J.SetEnabled(makeButton, ready)
			allButton:SetText("Craft all" .. (n > 0 and " (" .. n .. ")" or ""))
			J.SetEnabled(allButton, n > 0)
			makeButton:SetScript("OnClick", function (self)
				countBox:ClearFocus()
				if enchant then enchantMenu(r, v, self) else kit.craft(r, count(), v) end
			end)
			allButton:SetScript("OnClick", function ()
				forget()
				local all = most(r, v, true)
				if all > 0 then kit.craft(r, all, v) end
			end)
		end
		at = drawLine(at, can)
		setShown(craftCard, at > 8)
		craftCard:SetHeight(at + 6)
		area:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", -26, at > 8 and at + 18 or 6)
	end

	local drawn -- the recipe the cards show
	function out.Show(r)
		local v = ctx.view()
		if r ~= drawn then
			countBox.was = "1"
			countBox:SetText("1")
		end
		shown, drawn = r, r
		out.turn = (out.turn or 0) + 1
		cards:Reset()
		tiles:Reset()
		texts:Reset()
		rows.Reset()
		needs:Reset()
		hideSkill()
		top = 0
		local turn = out.turn
		out.Craft()
		if out.turn ~= turn then return end -- drawn again already, with who crafts
		if not r then drawPeople(ctx.profession(), v) return end
		drawHead(r, v)
		if r.skill == GONE then
			local name, note = kit.goneText(r)
			open("State")
			text(name)
			text(note)
			close()
			open("Unobtainable")
			text(WHY[r.why] or WHY[1])
			text("Not counted in any total." .. (r.why < 3 and " It joins its profession's list once the game has a way to learn it." or ""), GameFontDisableSmall)
			close()
			return
		end
		drawSkill(r, v)
		drawMaterials(r, v)
		drawSources(r)
	end
	countBox:SetScript("OnTextChanged", function ()
		if drawn and right:IsVisible() and countBox.was ~= countBox:GetText() then
			countBox.was = countBox:GetText()
			out.Show(drawn)
		end
	end)
	return out
end

local function build(panel, page)
	initDb()
	db.picked = db.picked or {}
	local state = { skill = db.picked[page.key], cat = nil, selected = nil, rows = {}, search = "", find = "", shut = {} }

	local shell = J.CreatePageBody(panel)
	local body = shell.body

	local needPage, needParts, findBox
	local take, goneShown, render, renderRail, renderMiddle, renderList, renderDetail
	local listing

	local function view() return J.ViewFor(page.key) end

	-----------------------------------------
	-- left: the professions

	local left = J.CreateSide(body, J.RAIL_WIDTH)
	local searchBox = J.CreateSearch(left, J.RAIL_WIDTH - 110, { delay = 0 })
	searchBox:SetPoint("TOPLEFT", left, "TOPLEFT", 8, -4)
	J.SetTooltip(searchBox, "Finds a recipe, what it makes, or a reagent in every profession of this page.")
	searchBox.onText = function (text)
		state.search = text:lower()
		if not P.skills then return end
		listing.Top()
		if state.search ~= "" then needPage() end
		renderRail()
		renderMiddle()
	end

	local organize = J.CreateOrganize(left, 96, {
		orders = function () return kit.groups.OrdersFor(state.skill) end,
		current = function () return kit.groups.Order(db.organize).key end,
		pick = function (key)
			db.organize, state.cat = key, nil
			listing.Top()
			renderRail(true)
			renderMiddle()
		end,
	})
	organize:SetPoint("TOPRIGHT", left, "TOPRIGHT", 0, -3)

	local rail = J.CreateRail(left, function (id)
		local skill = tonumber(id) or tonumber(tostring(id):match("^(%d+):"))
		local goneAgain = skill == GONE and state.skill ~= GONE
		if skill ~= state.skill then state.Unfind() end
		state.skill, state.cat, state.selected = skill, tonumber(id) == nil and id or nil, nil
		db.picked[page.key] = skill
		state.search = ""
		searchBox:Clear()
		listing.Top()
		render()
		if goneAgain and panel.ShowGoneNotice then panel.ShowGoneNotice() end
	end, { top = 30 })

	-----------------------------------------
	-- middle: the profession's count, search, and list

	local middle = CreateFrame("Frame", nil, body)
	middle:SetPoint("TOPLEFT", body, "TOPLEFT", J.RAIL_WIDTH + 6, 0)
	middle:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", J.RAIL_WIDTH + 6, 0)
	middle:SetWidth(LIST_WIDTH)

	local title = middle:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	title:SetPoint("TOPLEFT", middle, "TOPLEFT", 2, -4)
	local totals = middle:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	totals:SetPoint("TOPRIGHT", middle, "TOPRIGHT", -2, -6)
	totals:SetJustifyH("RIGHT")
	title:SetJustifyH("LEFT")
	title:SetHeight(18)
	-- The highest skill of the view.
	local best = middle:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	best:SetPoint("TOPLEFT", middle, "TOPLEFT", 2, -24)
	best:SetPoint("RIGHT", middle, "RIGHT", -142, 0)
	best:SetJustifyH("LEFT")

	-- Neutral, Horde, and Alliance recipes apart, for a profession that has one side's.
	local bars = {}
	for i = 1, 3 do
		local bar = J.CreateBar(middle, 6)
		bar.name = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		bar.name:SetPoint("BOTTOMLEFT", bar, "TOPLEFT", 0, 2)
		bar.count = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		bar.count:SetPoint("BOTTOMRIGHT", bar, "TOPRIGHT", 0, 2)
		bars[i] = bar
	end

	local tools = CreateFrame("Frame", nil, middle)
	tools:SetHeight(24)
	-- One icon per specialization of the profession, lit when somebody in the view has it.
	local specIcons = {}
	for i = 1, 5 do
		local b = CreateFrame("Button", nil, tools)
		b:SetSize(22, 22)
		b.icon = b:CreateTexture(nil, "ARTWORK")
		b.icon:SetAllPoints(b)
		b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
		b.ring = b:CreateTexture(nil, "OVERLAY")
		b.ring:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
		b.ring:SetBlendMode("ADD")
		b.ring:SetPoint("CENTER", b, "CENTER", 0, 0)
		b.ring:SetSize(38, 38)
		b.ring:SetVertexColor(0.3, 1, 0.3)
		b:SetScript("OnEnter", function (self) if self.spec then kit.specTooltip(self, self.spec, view()) end end)
		b:SetScript("OnLeave", function () GameTooltip:Hide() end)
		b:SetScript("OnClick", function (self)
			local link = self.spec and IsModifiedClick("CHATLINK") and GetSpellLink and GetSpellLink(self.spec.spell)
			J.LinkInChat(link)
		end)
		specIcons[i] = b
	end

	-- One of the Filter's choices at hand (Chris, 2026-12-28).
	local hasMats = J.CreateCheck(middle, "Has materials")
	hasMats:SetScript("OnClick", function (self)
		local on = self:GetChecked() and true or false
		J.SetFilterShown(page.key, "haveMats", true)
		J.SetFilterShown(page.key, "lackMats", not on)
	end)
	J.SetTooltip(hasMats, "Lists only what the materials in your bags are enough for, the parts made first. The same choice is in the Filter menu.")
	local function onlyMats() return J.FilterShown(page.key, "haveMats") and not J.FilterShown(page.key, "lackMats") end

	local order = J.CreateOrder({
		{ key = "name", name = "Recipe", left = 32, width = 120, value = recipeName },
		{ key = "make", name = "Can make", first = "down", right = 88, width = 66, tip = "How many the materials in your bags are enough for, the parts made first, of the recipes that can be crafted here.", value = function (r)
			local n = canMake(r, view()) and most(r, view()) or 0
			return n > 0 and n or nil
		end },
		{ key = "skill", name = "Skill", first = "down", right = 46, width = 36, tip = "The skill the recipe is learned at.", value = function (r) return r.learnAt end },
	}, {
		default = "skill",
		get = function () return db.sort or "skill", db.sortDown end,
		set = function (key, down) db.sort, db.sortDown = key, down end,
	})

	-- The recipes nobody can learn have their state in place of the last two columns.
	local goneOrder = J.CreateOrder({
		{ key = "name", name = "Recipe", left = 32, width = 120, value = recipeName },
		{ key = "state", name = "State", right = 20, width = 60, value = kit.goneState, tip = function ()
			local out = {}
			for i, s in ipairs(kit.goneStates) do out[i] = "|c" .. s[2] .. s[1] .. "|r: " .. s[3] end
			return table.concat(out, "\n")
		end },
	}, { default = "name" })

	-- Searches the profession shown alone; the one over the sidebar searches them all, and takes this one's place while it does.
	findBox = J.CreateSearch(middle, LIST_WIDTH - 14, { delay = 0 })
	J.SetTooltip(findBox, "Finds a recipe, what it makes, or a reagent in this profession alone.")
	findBox.onText = function (text)
		state.find = text:lower()
		if not P.skills then return end
		listing.Top()
		renderList()
	end
	function state.Unfind()
		state.find = ""
		findBox:Clear()
	end

	local legend = CreateFrame("Frame", nil, middle)
	legend:SetSize(LIST_WIDTH, 16)
	legend:SetPoint("BOTTOMLEFT", middle, "BOTTOMLEFT", 4, 3)
	local function legendMark(text, x, other)
		local tick = legend:CreateTexture(nil, "ARTWORK")
		tick:SetSize(14, 14)
		tick:SetPoint("LEFT", legend, "LEFT", x, 0)
		tick:SetTexture(TICK)
		if other then
			tick:SetDesaturated(true)
			tick:SetVertexColor(1, 0.82, 0)
		end
		local fs = legend:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		fs:SetPoint("LEFT", tick, "RIGHT", 4, 0)
		fs:SetText(text)
	end
	legendMark("this character knows it", 0)
	legendMark("another of yours does", 170, true)

	local listPane = J.CreateInset(middle)
	listPane:SetPoint("TOPLEFT", middle, "TOPLEFT", 0, -44 - J.COLUMN_HEAD)
	local heads = J.CreateColumnHeads(middle, order, function ()
		listing.Top()
		renderList()
	end)
	heads:SetPoint("BOTTOMLEFT", listPane, "TOPLEFT", 0, 0)
	heads:SetPoint("RIGHT", middle, "RIGHT", 0, 0)
	local goneHeads = J.CreateColumnHeads(middle, goneOrder, function ()
		listing.Top()
		renderList()
	end)
	goneHeads:SetAllPoints(heads)
	listPane:SetPoint("BOTTOMRIGHT", middle, "BOTTOMRIGHT", 0, 22)

	local function makeListRow(b)
		b.icon = b:CreateTexture(nil, "ARTWORK")
		b.icon:SetSize(16, 16)
		b.icon:SetPoint("LEFT", b, "LEFT", 2, 0)
		b.caret = b:CreateTexture(nil, "ARTWORK")
		b.caret:SetSize(J.CARET_SIZE, J.CARET_SIZE)
		b.caret:SetPoint("LEFT", b, "LEFT", 4, 0)
		b.mark = b:CreateTexture(nil, "OVERLAY")
		b.mark:SetSize(14, 14)
		b.mark:SetPoint("RIGHT", b, "RIGHT", -2, 0)
		b.level = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		b.level:SetPoint("RIGHT", b.mark, "LEFT", -4, 0)
		b.side = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		b.make = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		b.make:SetPoint("RIGHT", b, "RIGHT", -62, 0)
		b.side:SetPoint("RIGHT", b, "RIGHT", -92, 0)
		b.name = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		b.name:SetPoint("LEFT", b.icon, "RIGHT", 4, 0)
		b.name:SetPoint("RIGHT", b.side, "LEFT", -4, 0)
		b.name:SetJustifyH("LEFT")
		b.selectedBg = J.CreateSelected(b)
		J.CreateHighlight(b)
		b:SetScript("OnClick", function (self)
			if self.head then
				state.shut[self.head] = not state.shut[self.head]
				renderList()
				return
			end
			local r = self.recipe
			if not r then return end
			if IsModifiedClick("CHATLINK") then
				local link = r.spell > 0 and GetSpellLink and GetSpellLink(r.spell) or select(2, GetItemInfo(r.item))
				J.LinkInChat(link)
				return
			end
			J.Step(function ()
				state.selected = r
				renderList()
				renderDetail()
			end)
		end)
		b:SetScript("OnEnter", function (self) if self.recipe then recipeTooltip(self, self.recipe) end end)
		b:SetScript("OnLeave", function () GameTooltip:Hide() end)
	end

	-----------------------------------------
	-- right: the recipe, and the card to craft with

	local right = J.CreateInset(body)
	right:SetPoint("TOPLEFT", middle, "TOPRIGHT", 6, 0)
	right:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, 0)

	-- What the title bar's Stock opens: the profession shown.
	local function profession() return skillById(state.selected and state.selected.skill ~= GONE and state.selected.skill or state.skill or -1) end
	J.StockBySpell(page.key, function ()
		local s = P.skills and profession()
		if not s or not OPEN_SPELL[s.id] then return nil, s and "The game has no window of its own for " .. s.name .. "." or "Pick a profession first: Stock opens its window." end
		if s.value == 0 then return nil, "This character has no " .. s.name .. ", so the game has no window for it." end
		local spell = GetSpellInfo(OPEN_SPELL[s.id])
		if not spell then return nil, "The game has no window of its own for this page." end
		return s.name, spell
	end)
	kit.shown[page.key] = function ()
		local s = P.skills and profession()
		return s and s.id
	end
	local detail = kit.recipePanel(right, { page = page.key, view = view, profession = profession })

	-----------------------------------------
	-- the recipes nobody can learn have a notice of their own over the list and the recipe

	if page.group == OTHER then
		local host = CreateFrame("Frame", nil, body)
		host:SetPoint("TOPLEFT", middle, "TOPLEFT", 0, 0)
		host:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", 0, 0)
		host:EnableMouse(false)
		local notice
		function panel.ShowGoneNotice()
			if not notice then
				notice = J.CreateWorkNotice(host, "These recipes are in the game's files, but nobody can learn them yet, and some are unfinished. They are not counted anywhere. Bringing them back is planned.")
			end
			notice:Show()
		end
		function panel.HideGoneNotice() if notice then notice:Hide() end end
	end

	-----------------------------------------
	-- rendering

	local function matches(r, text)
		if text == "" then return true end
		if recipeName(r):lower():find(text, 1, true) then return true end
		if r.item > 0 then
			local itemName = GetItemInfo(r.item)
			if itemName and itemName:lower():find(text, 1, true) then return true end
		end
		for _, g in ipairs(r.reagents) do
			local name = GetItemInfo(g.item)
			if name and name:lower():find(text, 1, true) then return true end
		end
		return tostring(r.spell) == text
	end

	local function sideText(faction) return J.FactionText(faction, J.FACTION_NAME[faction]) end

	-- Every profession of the page, in every view.
	local function shownSkills()
		local out = {}
		for _, s in ipairs(P.skills or {}) do if s.group == page.group then table.insert(out, s) end end
		return out
	end

	-- The groups of a profession, as rows under it: { id, name, done, total, children }. They count everything; one the view has nothing of, or the Filter empties, is left out.
	local function groupRows(skill)
		local list = P.lists[skill]
		if not list then return nil end
		local v, shown = view(), J.FilterTest(page.key)
		local function rowsOf(groups)
			local out = {}
			for _, g in ipairs(groups or {}) do
				local icon, coords, color = kit.groups.Look(g.name)
				local row, any = { id = skill .. ":" .. g.key, name = g.name, icon = icon, coords = coords, color = color, done = 0, total = 0 }, false
				for _, r in ipairs(g.list) do
					if inView(r, v) then
						row.total = row.total + 1
						if knownIn(r, v) then row.done = row.done + 1 end
						any = any or shown(r, v)
					end
				end
				if any then
					row.children = rowsOf(g.kids)
					table.insert(out, row)
				end
			end
			return out
		end
		return rowsOf(kit.treeOf(list).groups)
	end

	-- The group picked, in rows of groupRows.
	local function rowOf(rows, id)
		for _, row in ipairs(rows or {}) do
			local found = row.id == id and row or rowOf(row.children, id)
			if found then return found end
		end
	end

	-- The recipes nobody can learn have a row on the Other page, unless the filter hides them.
	goneShown = function () return page.group == OTHER and P.gone > 0 and J.FilterShown(page.key, "unobtainable") end

	renderRail = function (reveal)
		local tree, v = {}, view()
		for _, s in ipairs(shownSkills()) do
			local done, total = countOf(s, v)
			local c, top = s.views[v], highest(s.id, v)
			local note = s.id ~= POISONS and s.id ~= RUNEFORGING and tostring(top and top.value or 0) or nil
			local children = s.id == state.skill and s.id ~= POISONS and groupRows(s.id) or nil
			local opens = s.id ~= POISONS and not NO_RECIPES[s.id] and (P.lists[s.id] and #kit.treeOf(P.lists[s.id]).groups > 0 or not P.lists[s.id] and kit.groups.Opens(s.id, db.organize))
			table.insert(tree, { id = s.id, name = s.name, icon = ROW_ICONS[s.id] or J.NameIcon(s.name), note = note, done = done, total = total, children = children, opens = opens, tip = function (tip)
				if c and c.hordeAll + c.allianceAll > 0 then
					tip:AddLine("Neutral: " .. J.Count(c.neutral, c.neutralAll), 1, 1, 1)
					if c.hordeAll > 0 then tip:AddLine("Horde: " .. J.Count(c.horde, c.hordeAll), unpack(J.FACTION_RGB.H)) end
					if c.allianceAll > 0 then tip:AddLine("Alliance: " .. J.Count(c.alliance, c.allianceAll), unpack(J.FACTION_RGB.A)) end
				end
				if top then
					tip:AddLine("Highest skill: " .. J.Count(top.value, top.max) .. (v ~= "C" and " (" .. top.char.name .. ")" or ""), 0.8, 0.8, 0.8)
				elseif s.id ~= POISONS then
					tip:AddLine(v == "C" and "Not trained on this character" or "Not trained by anyone in this view", 0.8, 0.8, 0.8)
				end
			end })
		end
		if goneShown() then
			table.insert(tree, { id = GONE, name = "Unobtainable", icon = ROW_ICONS[GONE], tip = P.gone .. " recipes that nobody can learn yet. Not counted in any total." })
		end
		rail:Set(tree, state.search == "" and (state.cat or state.skill) or nil, reveal)
	end

	-- Whether a search looks through the whole page; the recipes nobody can learn are searched alone.
	local function searching() return state.search ~= "" and state.skill ~= GONE end

	-- The recipes in the order of the column heads; equal ones by name.
	local function sorted(list)
		local name, at, out = {}, {}, {}
		for i, r in ipairs(list) do name[r], at[r], out[i] = recipeName(r), i, r end
		return (state.skill == GONE and goneOrder or order).Sort(out, function (a, b)
			if name[a] ~= name[b] then return name[a] < name[b] end
			return at[a] < at[b]
		end)
	end

	local function inCategory(r)
		if not state.cat then return true end
		local at = P.lists[r.skill] and kit.treeOf(P.lists[r.skill]).at[r]
		return at ~= nil and (r.skill .. ":" .. at[1] == state.cat or at[2] ~= nil and r.skill .. ":" .. at[2] == state.cat)
	end

	-- The rows of the list: the recipes that pass, under their profession in a search and for the ones nobody can learn.
	local function buildRows()
		local v, shown, rows = view(), J.FilterTest(page.key), {}
		local function add(head, list)
			local out, done = {}, 0
			for _, r in ipairs(list) do
				if matches(r, state.search) and (state.search ~= "" or matches(r, state.find)) and (r.skill == GONE or (inView(r, v) and shown(r, v) and (searching() or inCategory(r)))) then
					table.insert(out, r)
					if knownIn(r, v) then done = done + 1 end
				end
			end
			out = sorted(out)
			if not head then rows = out return end
			if #out == 0 then return end
			table.insert(rows, { head = head, name = head, done = done, total = #out, plain = state.skill == GONE })
			if not state.shut[head] then for _, r in ipairs(out) do table.insert(rows, r) end end
		end
		if state.skill == GONE then
			local byName, names = {}, {}
			for _, r in ipairs(P.lists[GONE] or {}) do
				local s = skillById(r.of)
				local name = s and s.name or "Other"
				if not byName[name] then
					byName[name] = {}
					table.insert(names, name)
				end
				table.insert(byName[name], r)
			end
			table.sort(names)
			for _, name in ipairs(names) do add(name, byName[name]) end
		elseif searching() then
			for _, s in ipairs(shownSkills()) do add(s.name, P.lists[s.id] or {}) end
		else
			add(nil, state.skill and P.lists[state.skill] or {})
		end
		return rows
	end

	local function drawHead(b, h)
		b.recipe, b.head = nil, h.head
		b.icon:Hide()
		b.mark:Hide()
		b.selectedBg:Hide()
		b.caret:Show()
		J.SetCaret(b.caret, not state.shut[h.head])
		b.name:SetText(h.name)
		b.name:SetTextColor(unpack(h.color or { 1, 0.82, 0 }))
		b.side:SetText("")
		b.make:SetText("")
		b.level:SetText(h.plain and tostring(h.total) or (J.Count(h.done, h.total)))
	end

	local function drawRecipe(b, r, v)
		b.recipe, b.head = r, nil
		b.caret:Hide()
		b.icon:Show()
		b.icon:SetTexture(recipeIcon(r))
		local n = canMake(r, v) and most(r, v, state.selected == r) or 0
		b.name:SetText(recipeName(r))
		b.make:SetText(n > 0 and "|cff66ff66" .. n .. "|r" or "")
		b.side:SetText(v == "E" and sideText(r.faction) or "")
		b.level:SetText(r.skill == GONE and (kit.goneText(r)) or r.learnAt > 0 and tostring(r.learnAt) or "")
		setShown(b.selectedBg, state.selected == r)
		local known, mine = knownIn(r, v), knownIn(r, "C")
		if not known and has(r.flags, RECIPE_LOCKED) then
			b.name:SetTextColor(0.45, 0.45, 0.45)
			b.icon:SetDesaturated(true)
			b.icon:SetAlpha(0.5)
			b.mark:SetTexture(J.LOCK_TEXTURE)
			b.mark:SetTexCoord(0, 0.71875, 0, 0.875)
			b.mark:SetVertexColor(1, 1, 1)
			b.mark:Show()
			return
		end
		b.icon:SetDesaturated(false)
		b.icon:SetAlpha(known and 1 or 0.75)
		local cr, cg, cb = difficultyColor(r)
		local dim = known and 1 or 0.65
		b.name:SetTextColor(cr * dim, cg * dim, cb * dim)
		b.mark:SetTexture(TICK)
		b.mark:SetTexCoord(0, 1, 0, 1)
		b.mark:SetVertexColor(1, 1, 1)
		if not mine then b.mark:SetVertexColor(1, 0.82, 0) end
		b.mark:SetDesaturated(not mine)
		setShown(b.mark, known)
	end

	renderList = function ()
		if not P.skills then return end
		local list = state.skill and P.lists[state.skill]
		state.rows = buildRows()
		local count, offset = listing.Begin()
		offset = math.max(0, math.min(offset, #state.rows - count))
		local v = view()
		for i = 1, count do
			local b, r = listing.rows[i], state.rows[offset + i]
			setShown(b, r ~= nil)
			if not r then b.recipe, b.head = nil, nil elseif r.head then drawHead(b, r) else drawRecipe(b, r, v) end
		end
		local message
		if #state.rows > 0 then
			message = nil
		elseif NO_RECIPES[state.skill] and not searching() then
			message = (skillById(state.skill) or {}).name .. " has no recipes. Its skill is above, and everyone who has it is at the right."
		elseif not list then
			message = state.failed and "The recipes couldn't be loaded. Try again in a moment." or "Loading..."
		else
			message = #list > 0 and "Nothing here matches the search or filters." or "No recipes."
		end
		listing.Update(#state.rows, message)
		local reveal = state.reveal
		state.reveal = nil
		for i, r in ipairs(reveal and state.rows or {}) do
			if r == reveal then listing.Reveal(i, #state.rows) return end
		end
	end
	listing = J.CreateList(listPane, LIST_ROW, makeListRow, renderList)

	renderMiddle = function ()
		local s, v = skillById(state.skill or -1), view()
		local c = s and s.views[v]
		local shown = {}
		local top = s and highest(s.id, v)
		best:SetText("")
		if state.skill == GONE then
			title:SetText("Unobtainable")
			totals:SetText(P.gone .. " recipes, not counted")
		elseif c then
			local done, total = countOf(s, v)
			title:SetText(s.name)
			local group = state.cat and rowOf(groupRows(s.id), state.cat)
			if group then title:SetText((state.cat:match("^%d+:(.+)$") or group.name):gsub("/", ": ", 1)) done, total = group.done, group.total end
			totals:SetText(J.Count(done, total) .. (s.id == POISONS and " usable" or " known"))
			if c.hordeAll + c.allianceAll > 0 then
				table.insert(shown, { "Neutral", c.neutral, c.neutralAll, { 1, 1, 1 }, { 0.18, 0.66, 0.29 } })
				if c.hordeAll > 0 then table.insert(shown, { "Horde", c.horde, c.hordeAll, J.FACTION_RGB.H, { 0.75, 0.22, 0.17 } }) end
				if c.allianceAll > 0 then table.insert(shown, { "Alliance", c.alliance, c.allianceAll, J.FACTION_RGB.A, { 0.25, 0.5, 0.84 } }) end
			end
		else
			title:SetText(s and s.name or "")
			totals:SetText(s and not NO_RECIPES[s.id] and "Not trained" or "")
		end
		if searching() then
			title:SetText("Search")
			totals:SetText("")
			shown = {}
		elseif s and s.id ~= POISONS then
			best:SetText(top and ("Highest skill " .. J.Count(top.value, top.max) .. (v ~= "C" and "   " .. J.ClassColored(top.char.name, top.char.class) or "")) or v == "C" and "Not trained on this character" or "Not trained by anyone in this view")
		end
		local specs = s and not searching() and P.specs[s.id] or {}
		for i, b in ipairs(specIcons) do
			local spec = specs[i]
			b.spec = spec
			setShown(b, spec ~= nil)
			if spec then
				b:ClearAllPoints()
				b:SetPoint("RIGHT", tools, "RIGHT", -4 - (#specs - i) * 27, 0)
				local _, _, icon = GetSpellInfo(spec.spell)
				local lit = false
				for _, ch in ipairs(spec.who) do lit = lit or charInView(ch, v) end
				b.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
				b.icon:SetDesaturated(not lit)
				b.icon:SetAlpha(lit and 1 or 0.45)
				setShown(b.ring, lit)
			end
		end
		for i, bar in ipairs(bars) do
			local d = shown[i]
			setShown(bar, d ~= nil)
			if d then
				local width = (LIST_WIDTH - 4 - 10 * (#shown - 1)) / #shown
				bar:ClearAllPoints()
				bar:SetPoint("TOPLEFT", middle, "TOPLEFT", 2 + (i - 1) * (width + 10), -58)
				bar:SetWidth(width)
				bar:SetTint(unpack(d[5]))
				bar:SetCount(d[2], d[3])
				bar.name:SetText(d[1])
				bar.name:SetTextColor(unpack(d[4]))
				bar.count:SetText(J.Count(d[2], d[3]))
			end
		end
		tools:ClearAllPoints()
		tools:SetPoint("TOPRIGHT", middle, "TOPRIGHT", 0, -20)
		tools:SetWidth(140)
		local top_ = #shown > 0 and 68 or 44
		local finds = state.search == "" and state.skill ~= nil and not NO_RECIPES[state.skill]
		setShown(findBox, finds)
		if finds then
			findBox:SetPoint("TOPLEFT", middle, "TOPLEFT", 8, -top_)
			top_ = top_ + 24
		end
		listPane:SetPoint("TOPLEFT", middle, "TOPLEFT", 0, -top_ - J.COLUMN_HEAD)
		-- The check box follows the name, which gives way when both don't fit beside the count.
		local room = LIST_WIDTH - 20 - 112 - J.TextWidth(totals:GetText(), GameFontHighlight)
		local named = math.min(room, J.TextWidth(title:GetText(), GameFontNormalLarge))
		J.FitText(title, title:GetText(), named, GameFontNormalLarge, GameFontNormal)
		title:SetWidth(named)
		hasMats:SetPoint("TOPLEFT", middle, "TOPLEFT", named + 6, -1)
		setShown(hasMats, state.skill ~= GONE and not NO_RECIPES[state.skill])
		hasMats:SetChecked(onlyMats())
		heads.Draw()
		goneHeads.Draw()
		setShown(heads, state.skill ~= GONE)
		setShown(goneHeads, state.skill == GONE)
		setShown(legend, state.skill ~= GONE and not NO_RECIPES[state.skill] and v ~= "C")
		renderList()
	end

	renderDetail = function ()
		J.Fire("STOCK_CHANGED")
		detail.Show(state.selected)
	end

	-- A recipe of an earlier list in the one that is here now.
	local function sameRecipe(list, was)
		for _, r in ipairs(was and list or {}) do
			if r.spell == was.spell and r.item == was.item and r.learnAt == was.learnAt then return r end
		end
	end

	-- The recipes of the profession picked, asked for when they are not here.
	local function needList()
		local skill = state.skill
		if not skill or P.lists[skill] then return end
		state.failed = false
		loadList(skill, function (list, asked)
			if asked ~= state.skill or not panel:IsVisible() then return end
			state.failed = not list
			needParts()
			state.selected = sameRecipe(list, state.selected)
			take()
			renderRail(true)
			renderMiddle()
			renderDetail()
		end)
	end

	-- The recipes of the view's other professions, whose parts count in Can make, Has materials, and Craft all: once for each view while the lists are young (listFor), one profession after the other, after the list that is shown. What is here draws at once, and again when the rest is.
	needParts = function ()
		local v = view()
		local since = kit.partsAt and GetTime() - kit.partsAt or OLD_LISTS
		if kit.partsFor == v and P.old == kit.partsFrom and since < OLD_LISTS - 30 then return end
		kit.partsFor, kit.partsFrom, kit.partsAt = v, P.old, GetTime()
		loadOwn(function ()
			if not panel:IsVisible() or not P.skills or view() ~= v then return end
			if onlyMats() then renderRail() end
			renderList()
			renderDetail()
		end, v)
	end

	-- Every recipe of the page, for a search.
	needPage = function ()
		for _, s in ipairs(shownSkills()) do
			if not P.lists[s.id] then loadList(s.id, function () if panel:IsVisible() and state.search ~= "" then renderList() end end) end
		end
	end

	-- The profession picked before, else the first one this character has, else the first.
	local function choose()
		local list = shownSkills()
		if state.skill == GONE and goneShown() then return end
		local own, first
		for _, s in ipairs(list) do
			if s.id == state.skill then return end
			first = first or s.id
			if s.value > 0 and not NO_RECIPES[s.id] then own = own or s.id end
		end
		state.Unfind()
		state.skill, state.cat, state.selected = own or first or (goneShown() and GONE) or nil, nil
		if state.skill == GONE then panel.ShowGoneNotice() end
	end

	-- What another page asked for (Journal.OpenRecipe): its profession at once, the recipe once its list is here.
	take = function ()
		local w = kit.wanted
		if not w or w.key ~= page.key then return end
		if state.skill ~= w.skill or state.search ~= "" then
			state.skill, state.cat, state.selected, state.search = w.skill, nil, nil, ""
			state.Unfind()
			db.picked[page.key] = w.skill
			searchBox:Clear()
		end
		local list = P.lists[w.skill]
		if w.spell and not list then return end
		kit.wanted = nil
		for _, r in ipairs(w.spell and list or {}) do
			if r.spell == w.spell then
				if not inView(r, view()) then J.SetMasterView("E") end
				state.cat, state.selected, state.reveal = nil, r, r
				state.Unfind()
			end
		end
	end

	local function draw()
		shell.Show()
		report()
		take()
		choose()
		renderRail()
		renderMiddle()
		renderDetail()
		needList()
		if state.skill and P.lists[state.skill] then needParts() end
		if state.search ~= "" then needPage() end
		if panel.HideGoneNotice and state.skill ~= GONE then panel.HideGoneNotice() end
	end

	render = function ()
		if not shell.Ready() then return end
		if P.skills and not P.dirty then draw() return end
		if P.skills then
			draw()
		else
			shell.Say("Loading professions...")
		end
		loadSkills(function (ok)
			if not panel:IsVisible() then return end
			if ok then draw() elseif not P.skills then shell.Say("The professions couldn't be loaded. Try again in a moment.") end
		end)
	end

	panel.Render = render
	J.On("START_OVER", function () state.skill, state.cat, state.selected, state.search, state.find, state.shut, state.reveal = nil, nil, nil, "", "", {}, nil end)
	-- The groups of Organize's order are the player's choice: a group of another order is no place to go back to.
	J.RegisterPlace(page.key, {
		get = function ()
			local r, s = state.selected, P.skills and skillById(state.skill or -1)
			return { skill = state.skill, order = kit.groups.Order(db.organize).key, cat = state.cat, recipe = r, name = r and recipeName(r) or s and s.name or nil }
		end,
		same = function (a, b)
			local x, y = a.recipe, b.recipe
			if a.skill ~= b.skill or not x ~= not y or x and (x.spell ~= y.spell or x.item ~= y.item or x.learnAt ~= y.learnAt) then return false end
			return a.order ~= b.order or a.cat == b.cat
		end,
		set = function (p)
			if p.skill == GONE and not goneShown() then return end
			if p.skill ~= state.skill or state.find ~= "" and p.recipe and not matches(p.recipe, state.find) then state.Unfind() end
			state.skill, state.cat = p.skill, p.order == kit.groups.Order(db.organize).key and p.cat or nil
			state.selected = p.skill and P.lists[p.skill] and sameRecipe(P.lists[p.skill], p.recipe) or p.recipe
			state.reveal = state.selected
			db.picked[page.key] = p.skill
			state.search = ""
			searchBox:Clear()
			if P.skills then draw() end
		end,
	})
	panel.Opened = function ()
		if P.skills and GetTime() - P.age > 5 then P.dirty = true end
		-- The notice of the recipes nobody can learn belongs to a click on their row, not to opening the page.
		if state.skill == GONE and #shownSkills() > 0 then state.skill = nil end
		render()
	end
	J.On("TOFU_PROFESSIONS_CRAFT", function () if panel:IsVisible() and P.skills then detail.Craft() end end)

	J.On("TOFU_PROFESSIONS_SKILL", function ()
		if not panel:IsVisible() or not P.skills then return end
		renderRail()
		renderMiddle()
		renderDetail()
	end)

	J.On("READY", function () if panel:IsVisible() then render() end end)
	J.On("MASTER_VIEW", function ()
		if not panel:IsVisible() or not P.skills then return end
		listing.Top()
		state.selected = nil
		draw()
	end)
	J.On("FILTER_CHANGED", function (scope)
		if scope ~= page.key or not panel:IsVisible() or not P.skills then return end
		listing.Top()
		if state.skill == GONE and not goneShown() then state.selected = nil draw() return end
		renderRail()
		renderMiddle()
	end)
	-- The Compendium says which materials have a slot, and the client which are worn.
	local function namesCame() if panel:IsVisible() and P.skills and state.selected then J.Debounce("tofu-prof-names-" .. page.key, 0.3, function () if panel:IsVisible() and P.skills and state.selected then renderDetail() end end) end end
	J.On("ITEM_INFO", namesCame)
	J.On("TOFU_COMPENDIUM_KNOWN", namesCame)
	J.On("TOFU_PROFESSIONS_DIRTY", function () if panel:IsVisible() then render() end end)
	J.On("BAGS", function () if panel:IsVisible() and P.skills and not P.dirty then if onlyMats() then renderRail() end renderList() renderDetail() end end)
end

-- For other pages: opens a profession's recipes, on a recipe when one is given (its spell), whatever the filters. A view that doesn't list the recipe gives way to Account. Returns false when the page isn't there.
function Journal.OpenRecipe(skill, spell)
	local key = PAGES[SIDE_SKILLS[skill] or PRIMARY].key
	if not J.SectionName(key) then return false end
	kit.wanted = { key = key, skill = skill, spell = spell }
	J.RememberPlace(key)
	J.OpenSection(key)
	return true
end

-- For TofuRedirect.lua: opens the profession whose crafting window the client was about to show, by the name GetTradeSkillLine gives it, or closes the journal while it shows that profession. Returns false for a name it doesn't know.
local MINING_SKILL = 2575 -- the spell Mining: the window that Smelting opens carries its name
function J.ToggleProfession(name)
	local skill
	for id, spell in pairs(OPEN_SPELL) do
		if name and name ~= "" and GetSpellInfo(id == 186 and MINING_SKILL or spell) == name then skill = id end
	end
	if not skill then return false end
	local key = PAGES[SIDE_SKILLS[skill] or PRIMARY].key
	local shown = kit.shown[key]
	if J.frame:IsShown() and J.view.section == key and shown and shown() == skill then
		J.frame:Hide()
		return true
	end
	return Journal.OpenRecipe(skill)
end

for _, page in ipairs(PAGES) do
	Journal.TofuTab(page.key, {
		enabled = true,
		icon = page.icon,
		build = function (panel) build(panel, page) end,
		onShow = function (p) if p.Opened then p.Opened() end end,
	})
end

-- Tofu Worldview fork: the Professions tab: every profession and recipe on the server, which of the account's characters have them, and crafting with any of them (Chris, 2026-12-26; claude/cj/professions.md). Server prefixes PROF (src/JournalTofuProfessions.cpp) and CRF (src/JournalTofuCrafting.cpp).
--
-- Primary, Secondary, and Other are one page (build) with the professions of their group in core's sidebar: every one in every view, whether or not this character has it, Herbalism, Skinning, and Fishing with their skill alone. Other has Runeforging, Poisons, and the recipes nobody can learn (Unobtainable, never counted, under its own Work in Progress notice). The other subtabs are files of their own: TofuProfessionOverview.lua (Overview and Leveling Path) and TofuCompendium.lua.
--
-- Each control does one thing. The view says whose recipes count and who can lend one. Organize, over the sidebar, says what a profession opens into (TofuProfessionGroups.lua). The title bar's Filter is the only thing that hides recipes; Has materials over the list is one of its choices at hand. The list's column heads sort it (CoreColumns.lua). The title bar's Stock opens the profession's own window. The search looks through every profession of the page.
--
-- The master view: Account every recipe and every character; Horde or Alliance the neutral recipes and that faction's, known by that faction's characters; Character what this character can learn. Nothing is remembered: the page asks the server again each time it opens, so an unlearned profession or a character that left the account is gone from it.
--
-- Middle: the profession's highest skill in the view and its specializations as icons, lit when somebody in the view has them, then the recipes. A recipe past the character's progression era is never left out: it is grayed out with a padlock. Right: the crafting controls all together at the bottom, who crafts, how many, and the queue, and over them the picked recipe: who knows it, what it needs, and where it comes from (the collections' source lookup).
--
-- Crafting: the server casts for the character (CRF), so no tradeskill window is needed and a recipe of another character will do, except in the character view. One request is one craft; the next is sent when the server says that it is done, so a craft that fails or is broken off stops the rest. The queue (JournalCharDB.tofuProfessions.queue, one list per profession) adds the reagents the character can craft itself first, as their own entries.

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
local function knownBy(r, view)
	local out = {}
	for _, c in ipairs(r.who) do
		if view == "E" or (view == "C" and c.me) or c.team == view then table.insert(out, c.me and 1 or #out + 1, c) end
	end
	return out
end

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
		J.Filters.Choices("Materials in your bags", { { "haveMats", "Have them all", function (r) return makeable(r) > 0 end }, { "lackMats", "Missing some", function (r) return makeable(r) == 0 end } }),
		J.Filters.Choices("Skill-up for this character", colors, true),
		J.Filters.Choices("Source", sources, true),
		J.Filters.Locked(function (r, view) return knownIn(r, view or "E") end, { test = function (r, view) return has(r.flags, RECIPE_LOCKED) and not knownIn(r, view or "E") end }),
		J.Filters.Choices("Expansion", J.ProfessionGroups.Expansions(), true),
		J.Filters.Choices("Rarity", J.ProfessionGroups.Rarities(), true),
		J.Filters.Choices("Armor slot", J.ProfessionGroups.Slots(), true),
	}
end

-- The Filter button's categories (title bar). A recipe past the character's stage is never hidden for that, so there is no locked category (Chris).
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

-- What it makes, or its spell.
local function recipeTooltip(owner, r)
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	if r.item > 0 then GameTooltip:SetHyperlink("item:" .. r.item) else GameTooltip:SetHyperlink("spell:" .. r.spell) end
	GameTooltip:Show()
end

-- The recipe itself, as a profession link shows it: its materials, tools, and station.
local function ownTooltip(owner, r)
	if r.spell == 0 then return recipeTooltip(owner, r) end
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	GameTooltip:SetHyperlink("enchant:" .. r.spell)
	GameTooltip:Show()
end

-----------------------------------------
-- data: the professions, and each one's recipes when they are needed, from the server

-- chars: the account's characters, this one first. levels[skill]: { char, value, max } of everyone who has it. specs[skill]: { spell, who }.
local P = { skills = nil, chars = {}, levels = {}, specs = {}, gone = 0, lists = {}, bySpell = {}, producers = nil, dirty = true, age = 0, waiters = nil, listWaiters = {} }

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
local function countPage(page, view)
	local done, total = 0, 0
	for _, s in ipairs(P.skills or {}) do
		if s.group == page.group then
			local d, t = countOf(s, view)
			done, total = done + (d or 0), total + (t or 0)
		end
	end
	return done, total
end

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
			for _, list in pairs(levels) do table.sort(list, function (a, b) if a.value ~= b.value then return a.value > b.value end return a.char.name < b.char.name end) end
			table.sort(skills, function (a, b) return a.name < b.name end)
			P.skills, P.chars, P.levels, P.specs, P.lists, P.bySpell, P.producers, P.age = skills, chars, levels, specs, {}, {}, nil, GetTime()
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
					why = tonumber(r[5]) or 1, product = tonumber(r[6]) or 1, reagents = {}, faction = "-", who = pick(r[7], chars), places = {}, kind = "x", expansion = 0, station = 0, tools = "-" }
			end
			if rec then table.insert(list, rec) end
		end
		P.lists[skill] = list
		P.producers = nil
		local waiters = P.listWaiters[skill]
		P.listWaiters[skill] = nil
		for _, fn in ipairs(waiters) do fn(list, skill) end
	end)
end

local db

-- The professions the queue works with: this character's own, those of recipes in it, and with a view those of every character in it, whose recipes make the sub-crafts.
local function craftSkills(view)
	local out = {}
	for _, s in ipairs(P.skills or {}) do
		local q = db and db.queue[s.id]
		if not NO_RECIPES[s.id] and s.id ~= RUNEFORGING and s.id ~= POISONS and (s.value > 0 or (q and #q > 0) or (view and highest(s.id, view))) then table.insert(out, s) end
	end
	return out
end

-- done() once the recipes of those professions are here.
local function loadOwn(done, view)
	loadSkills(function (ok)
		if not ok then done() return end
		local mine, i = craftSkills(view), 0
		local function nextSkill()
			i = i + 1
			if not mine[i] then done() return end
			loadList(mine[i].id, nextSkill)
		end
		nextSkill()
	end)
end

local function ownLoaded()
	if not P.skills then return false end
	for _, s in ipairs(craftSkills()) do if not P.lists[s.id] then return false end end
	return true
end

local function markDirty()
	P.dirty = true
	J.Fire("TOFU_PROFESSIONS_DIRTY")
end

for _, page in ipairs(PAGES) do
	J.ProvideProgress(page.key, function (fresh)
		if fresh and P.skills and GetTime() - P.age > 5 then P.dirty = true end
		loadSkills(function (ok) if ok then report() end end)
	end)
end

local canMake -- whether the view lets this character make a recipe: set further down

-- The recipe an item of the queue is crafted with, by anyone the view lets craft for this character: the most per craft, then the lowest skill.
local function producers(view)
	if P.producers and P.producers.view == view then return P.producers.of end
	local out = {}
	for skill, list in pairs(P.lists) do
		for _, r in ipairs(skill ~= GONE and skill ~= POISONS and list or {}) do
			if r.item > 0 and canMake(r, view) then
				local cur = out[r.item]
				if not cur or r.count > cur.count or (r.count == cur.count and r.learnAt < cur.learnAt) then out[r.item] = r end
			end
		end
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
-- a recipe's sources (the upstream W command, kind S; rows J.ParseSources reads them)

local sourceCache = {}

-- kind S: a recipe's spell; I: an item (a poison).
local function loadSources(kind, id, done)
	local key = kind .. id
	if sourceCache[key] then done(sourceCache[key]) return end
	if not J.Has(J.HELLO_COLLECTIONS) then done({}) return end
	J.Request("W", { kind, tostring(id) }, function (result)
		if result then sourceCache[key] = J.ParseSources(result.rows) end
		done(sourceCache[key] or {})
	end)
end

J.On("CACHE_RESET", function () sourceCache = {} end)

-----------------------------------------
-- the queue

local function initDb()
	if db then return db end
	JournalCharDB.tofuProfessions = JournalCharDB.tofuProfessions or {}
	db = JournalCharDB.tofuProfessions
	db.queue = db.queue or {}
	db.show, db.source, db.view, db.selected, db.listBy = nil, nil, nil, nil, nil -- the choices of the page's older versions
	return db
end

local function queueOf(skill)
	local q = db.queue[skill]
	if not q then
		q = {}
		db.queue[skill] = q
	end
	return q
end

local function queueSize()
	local n = 0
	for _, q in pairs(db.queue) do n = n + #q end
	return n
end

-- What the whole queue makes and uses of an item.
local function queueTotals(item)
	local produced, needed = 0, 0
	for _, q in pairs(db.queue) do
		for _, e in ipairs(q) do
			local r = P.bySpell[e.spell]
			if r then
				if r.item == item then produced = produced + r.count * e.count end
				for _, g in ipairs(r.reagents) do
					if g.item == item then needed = needed + g.count * e.count end
				end
			end
		end
	end
	return produced, needed
end

local function have(item)
	return GetItemCount(item, true) or 0
end

-- Adds n crafts of a recipe, after first adding what must be crafted of its reagents (sub-crafts, each in its own profession's queue).
local function addToQueue(r, n, view, depth, chain)
	if n <= 0 then return end
	depth = depth or 0
	chain = chain or {}
	if r.item > 0 then chain[r.item] = true end
	if depth < SUB_DEPTH then
		local prods = producers(view)
		for _, g in ipairs(r.reagents) do
			local p = prods[g.item]
			if p and p.spell ~= r.spell and not chain[g.item] then
				local produced, needed = queueTotals(g.item)
				local spare = math.max(0, have(g.item) + produced - needed)
				local short = g.count * n - spare
				if short > 0 then addToQueue(p, math.ceil(short / p.count), view, depth + 1, chain) end
			end
		end
	end
	if r.item > 0 then chain[r.item] = nil end
	local q = queueOf(r.skill)
	for _, e in ipairs(q) do
		if e.spell == r.spell then
			e.count = e.count + n
			return
		end
	end
	table.insert(q, { spell = r.spell, count = n })
end

-- Every item the queue still lacks: what it needs, less what is in bags and bank, less what it crafts itself.
local function missingMaterials()
	local seen, out = {}, {}
	for _, q in pairs(db.queue) do
		for _, e in ipairs(q) do
			local r = P.bySpell[e.spell]
			for _, g in ipairs(r and r.reagents or {}) do
				if not seen[g.item] then
					seen[g.item] = true
					local produced, needed = queueTotals(g.item)
					local short = needed - produced - have(g.item)
					if short > 0 then
						table.insert(out, { item = g.item, short = short, bags = GetItemCount(g.item) or 0, bank = have(g.item) - (GetItemCount(g.item) or 0) })
					end
				end
			end
		end
	end
	table.sort(out, function (a, b) return a.item < b.item end)
	return out
end

local function queueChanged()
	J.Fire("TOFU_PROFESSIONS_QUEUE")
end

-----------------------------------------
-- crafting, by the server

local job -- the crafts under way: { spell, left, view, target, name, skill (of the queue entry), by = how many each character made, extra = what their specializations added }

-- Who a craft counts for when several characters know the recipe (Chris, 2026-12-27): the letters of the CRF command (src/JournalTofuCrafting.cpp).
local CREDITS = {
	{ key = "s", name = "Most skill-ups", tip = "The character the recipe is orange or yellow for, then green." },
	{ key = "i", name = "Most items", tip = "The character whose specialization makes extra items or perfect gems. Without one, as Most skill-ups." },
	{ key = "f", name = "First to learn", tip = "The character that learned the recipe first." },
}
local function creditNow()
	for _, c in ipairs(CREDITS) do if db and c.key == db.credit then return c end end
	return CREDITS[1]
end

-- A character picked by name goes before the rule, for its profession and until the Journal closes (Chris, 2026-12-28). For a recipe it doesn't know the server goes by most skill-ups.
local pickedCrafter = {}
J.frame:HookScript("OnHide", function () pickedCrafter = {} end)
local function crafterPick(skill, set)
	if set ~= nil then pickedCrafter[skill] = set or nil end
	return pickedCrafter[skill]
end

-- What the CRF commands take for the view and who crafts.
local function howTo(view, pick) return view .. (pick and "=" .. pick or creditNow().key) end

-- done(result) with who a craft would count for: { name, me, why, value, max, spec }, or nil.
local function askCrafter(r, view, done)
	J.Request("CRFW", { tostring(r.spell), howTo(view, pickedCrafter[r.skill]) }, function (result)
		local m = result and result.meta
		if not m or m[1] ~= "ok" then done(nil) return end
		done({ name = Unescape(tostring(m[2] or "-")), me = tonumber(m[3]) == 1, why = tostring(m[4]), value = tonumber(m[5]) or 0, max = tonumber(m[6]) or 0, spec = tonumber(m[7]) or 0 })
	end)
end

local function jobChanged() J.Fire("TOFU_PROFESSIONS_CRAFT") end

-- Whether the view lets this character make a recipe: its own always, another character's anywhere but in the character view.
canMake = function (r, view)
	if r.skill == GONE then return false end
	if r.poison then return knownIn(r, view) and not has(r.flags, RECIPE_LOCKED) end
	if has(r.flags, RECIPE_KNOWN) then return true end
	return knownIn(r, view) and r.skill ~= RUNEFORGING and not has(r.flags, RECIPE_LOCKED) and (r.item > 0 or r.kind:sub(1, 2) == "e/")
end

local function onMade()
	local q = job.skill and db.queue[job.skill]
	for i, e in ipairs(q or {}) do
		if e.spell == job.spell then
			e.count = e.count - 1
			if e.count <= 0 then table.remove(q, i) end
			J.Fire("TOFU_PROFESSIONS_QUEUE")
			return
		end
	end
end

local function step()
	local this = job
	local fields = { tostring(this.spell), howTo(this.view, this.pick) }
	for _, v in ipairs(this.target or {}) do table.insert(fields, tostring(v)) end
	J.Request("CRF", fields, function (result, err)
		if job ~= this then return end
		local ok, text = result and result.meta[1] == "ok", result and Unescape(tostring(result.meta[2] or "-"))
		if ok then
			this.left = this.left - 1
			this.made = (this.made or 0) + 1
			local by = text ~= "-" and text or UnitName("player")
			if not this.by[by] then table.insert(this.by, by) end
			this.by[by] = (this.by[by] or 0) + 1
			this.last = by
			this.extra = this.extra + (tonumber(result.meta[3]) or 0)
			onMade()
			if this.left > 0 and not this.stop then
				step()
				jobChanged()
				return
			end
			if #this.by > 1 or this.by[1] ~= UnitName("player") then
				local names = {}
				for _, by in ipairs(this.by) do table.insert(names, #this.by > 1 and by .. " (" .. this.by[by] .. ")" or by) end
				J.Print("made " .. this.made .. " x " .. this.name .. ". Crafted by " .. table.concat(names, ", ") .. (this.extra > 0 and ", with " .. this.extra .. " more or perfect from a specialization" or "") .. ".")
			end
		else
			J.Print(this.name .. ": " .. (result and text or err == "timeout" and "the server didn't answer." or "it can't be crafted right now."))
		end
		job = nil
		P.crafts = (P.crafts or 0) + 1
		jobChanged()
	end)
end

-- n crafts of a recipe, one after the other. target: what to enchant, { "P", bag, slot } or { "E", 0, slot }.
local function craft(r, n, view, target, skill)
	if job then return end
	job = { spell = r.spell, left = math.max(1, n), view = view, target = target, name = recipeName(r), skill = skill, by = {}, extra = 0, pick = pickedCrafter[r.skill] }
	step()
	jobChanged()
end

-- Makes or buys poisons.
local function takePoison(r, n, view)
	if job then return end
	local this = { name = recipeName(r), left = 1 }
	job = this
	jobChanged()
	J.Request("CRFP", { tostring(r.item), tostring(math.min(100, math.max(1, n))), view }, function (result)
		if job ~= this then return end
		job = nil
		if not result or result.meta[1] ~= "ok" then J.Print(this.name .. ": " .. (result and Unescape(tostring(result.meta[2] or "-")) or "the server didn't answer.")) end
		jobChanged()
	end)
end

-- The next entry of the queue the bags have the materials for, all of its count. skill: only that profession's.
local function craftNext(skill)
	initDb()
	loadOwn(function ()
		local any
		for _, s in ipairs(P.skills or {}) do
			for _, e in ipairs((not skill or skill == s.id) and db.queue[s.id] or {}) do
				any = true
				local r = P.bySpell[e.spell]
				local n = r and math.min(e.count, #r.reagents > 0 and makeable(r) or e.count) or 0
				if n > 0 then
					craft(r, n, has(r.flags, RECIPE_KNOWN) and J.MasterView() == "C" and "C" or "E", nil, s.id)
					return
				end
			end
		end
		J.Print(any and "nothing in the queue can be made with what is in your bags. The Journal's queue lists what is missing." or "the queue is empty.")
	end)
end

-- Which profession the open tradeskill window is, by a recipe of the queue or of the lists here; nil for another player's.
local function openWindowSkill()
	if not (TradeSkillFrame and TradeSkillFrame:IsShown()) or (IsTradeSkillLinked and IsTradeSkillLinked()) then return nil end
	local at = {}
	for i = 1, GetNumTradeSkills() do
		local link = GetTradeSkillRecipeLink(i)
		local spell = link and tonumber(link:match("enchant:(%d+)"))
		if spell then at[spell] = true end
	end
	for skill, q in pairs(db.queue) do
		for _, e in ipairs(q) do if at[e.spell] then return skill end end
	end
	for spell in pairs(at) do if P.bySpell[spell] then return P.bySpell[spell].skill end end
	return nil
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
		table.insert(out, { name = name or link, link = link, icon = icon, quality = quality or 1, where = where, target = target, enchanted = (tonumber(link:match("item:%d+:(%d+)")) or 0) > 0 })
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
	local skill = openWindowSkill()
	local q = skill and db.queue[skill]
	side.skill = skill
	if not q or #q == 0 then side:Hide() return end
	local lines = {}
	for i, e in ipairs(q) do
		if i > 12 then
			table.insert(lines, "|cff808080...and " .. (#q - 12) .. " more|r")
			break
		end
		table.insert(lines, (GetSpellInfo(e.spell) or ("Recipe " .. e.spell)) .. " |cffffffffx" .. e.count .. "|r")
	end
	side.text:SetText(table.concat(lines, "\n"))
	side:SetHeight(math.max(90, side.text:GetStringHeight() + 74))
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
	side.craft = J.CreateButton(side, "Craft next", 120, 22)
	side.craft:SetPoint("BOTTOMLEFT", side, "BOTTOMLEFT", 8, 8)
	side.craft:SetScript("OnClick", function () craftNext(side.skill) end)
	J.SetTooltip(side.craft, "Crafts the next queue entry you have the materials for, all of its count. Click again for the next one.")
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
events:SetScript("OnEvent", function (self, event, a1, a2)
	if event == "PLAYER_LOGIN" then
		initDb()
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
		if (recipe and text:find(recipe)) or (spell and text:find(spell)) then J.Debounce("tofu-prof-dirty", 1.0, markDirty) end
	end
end)

J.On("TOFU_PROFESSIONS_QUEUE", function () renderSide() end)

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

local function toolText(r)
	local out = {}
	for kind, id in r.tools:gmatch("([ci])(%d+)") do
		id = tonumber(id)
		table.insert(out, kind == "c" and (TOOLS[id] or "a tool") or TOOL_ITEMS[id] or GetItemInfo(id) or "a tool")
	end
	return table.concat(out, " and ")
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
local WHY = { "No trainer, item, or quest teaches it.", "The item that teaches it exists, but nothing in the game gives it." }
local PRODUCT = { nil, "What it makes is a name and a picture so far: it does nothing.", "It is mixed up: it points at something other than its name says." }

-- What the page takes from above, in one table: Lua 5.1 lets a function use 60 outer names at most. enchantMenu is made at the first enchant.
local kit = { groups = Groups, treeOf = treeOf, ownTooltip = ownTooltip, credits = CREDITS, creditNow = creditNow, askCrafter = askCrafter, crafterPick = crafterPick, stations = STATIONS, toolText = toolText, specTooltip = specTooltip, enchantTargets = enchantTargets, takePoison = takePoison, craft = craft, craftNext = craftNext }

-- The room the queue's line takes under the crafting buttons.
function kit.queueRow(withQueue) return withQueue and 32 or 0 end

local function build(panel, page)
	initDb()
	db.picked = db.picked or {}
	local withQueue = page.group ~= OTHER
	local state = { skill = db.picked[page.key], cat = nil, queue = false, selected = nil, rows = {}, search = "", shut = {} }

	local shell = J.CreatePageBody(panel)
	local body = shell.body

	local needPage
	local take, goneShown, render, renderRail, renderMiddle, renderList, renderDetail, renderQueue
	local listing

	local function view() return J.ViewFor(page.key) end

	-----------------------------------------
	-- left: the professions, and the queue under them

	local left = J.CreateSide(body, J.RAIL_WIDTH)
	local searchBox = J.CreateSearch(left, J.RAIL_WIDTH - 110, { hint = "Search", delay = 0 })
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
		state.skill, state.cat, state.selected, state.queue = skill, tonumber(id) == nil and id or nil, nil, false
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
	title:SetPoint("RIGHT", totals, "LEFT", -6, 0)
	title:SetJustifyH("LEFT")
	title:SetHeight(18)
	-- The highest skill of the view.
	local best = middle:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	best:SetPoint("TOPLEFT", middle, "TOPLEFT", 2, -24)
	best:SetPoint("RIGHT", middle, "RIGHT", -2, 0)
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
			if link and not ChatEdit_InsertLink(link) then ChatFrame_OpenChat(link) end
		end)
		specIcons[i] = b
	end

	-- One of the Filter's choices at hand (Chris, 2026-12-28).
	local hasMats = J.CreateCheck(tools, "Has materials")
	hasMats:SetPoint("LEFT", tools, "LEFT", -2, 0)
	hasMats:SetScript("OnClick", function (self)
		local on = self:GetChecked() and true or false
		J.SetFilterShown(page.key, "haveMats", true)
		J.SetFilterShown(page.key, "lackMats", not on)
	end)
	J.SetTooltip(hasMats, "Lists only what the materials in your bags are enough for. The same choice is in the Filter menu.")
	local function onlyMats() return J.FilterShown(page.key, "haveMats") and not J.FilterShown(page.key, "lackMats") end

	local order = J.CreateOrder({
		{ key = "name", name = "Recipe", left = 32, width = 120, value = recipeName },
		{ key = "make", name = "Can make", first = "down", right = 88, width = 66, tip = "How many the materials in your bags are enough for, of the recipes that can be crafted here.", value = function (r)
			local n = canMake(r, view()) and makeable(r) or 0
			return n > 0 and n or nil
		end },
		{ key = "skill", name = "Skill", right = 46, width = 36, tip = "The skill the recipe is learned at.", value = function (r) return r.learnAt end },
	}, {
		default = "skill",
		get = function () return db.sort or "skill", db.sortDown end,
		set = function (key, down) db.sort, db.sortDown = key, down end,
	})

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
	listPane:SetPoint("TOPLEFT", tools, "BOTTOMLEFT", 0, -2 - J.COLUMN_HEAD)
	local heads = J.CreateColumnHeads(middle, order, function ()
		listing.Top()
		renderList()
	end)
	heads:SetPoint("BOTTOMLEFT", listPane, "TOPLEFT", 0, 0)
	heads:SetPoint("RIGHT", middle, "RIGHT", 0, 0)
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
				if link and not ChatEdit_InsertLink(link) then ChatFrame_OpenChat(link) end
				return
			end
			state.selected, state.queue = r, false
			renderList()
			renderDetail()
		end)
		b:SetScript("OnEnter", function (self) if self.recipe then recipeTooltip(self, self.recipe) end end)
		b:SetScript("OnLeave", function () GameTooltip:Hide() end)
	end

	-----------------------------------------
	-- right: the recipe, or the queue's materials and buttons

	local right = J.CreateInset(body)
	right:SetPoint("TOPLEFT", middle, "TOPRIGHT", 6, 0)
	right:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, 0)

	local area = J.CreateScrollArea(right)
	area:SetPoint("TOPLEFT", right, "TOPLEFT", 8, -8)
	area:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", -28, kit.queueRow(withQueue) + 88)
	local content = area.content

	local lines = J.CreatePool(function ()
		local f = CreateFrame("Button", nil, content)
		f.icon = f:CreateTexture(nil, "ARTWORK")
		f.icon:SetSize(18, 18)
		f.icon:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -1)
		f.text = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		f.text:SetJustifyH("LEFT")
		f.text:SetPoint("TOPLEFT", f, "TOPLEFT", 22, -2)
		f.text:SetPoint("RIGHT", f, "RIGHT", 0, 0)
		f.sub = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
		f.sub:SetJustifyH("LEFT")
		f.sub:SetPoint("TOPLEFT", f.text, "BOTTOMLEFT", 0, -1)
		f.sub:SetPoint("RIGHT", f, "RIGHT", 0, 0)
		f.up = J.CreateButton(f, "^", 20, 18)
		f.up:SetPoint("RIGHT", f, "RIGHT", -46, 0)
		f.down = J.CreateButton(f, "v", 20, 18)
		f.down:SetPoint("LEFT", f.up, "RIGHT", 2, 0)
		f.remove = J.CreateButton(f, "x", 20, 18)
		f.remove:SetPoint("LEFT", f.down, "RIGHT", 2, 0)
		return f
	end)

	local function resetLine(f)
		f:SetScript("OnClick", nil)
		f:SetScript("OnEnter", nil)
		f:SetScript("OnLeave", nil)
		f.icon:SetTexture(nil)
		f.icon:Hide()
		f.text:SetFontObject(GameFontHighlightSmall)
		f.text:SetText("")
		f.sub:SetText("")
		f.up:Hide()
		f.down:Hide()
		f.remove:Hide()
		f.text:SetPoint("RIGHT", f, "RIGHT", 0, 0)
	end

	local y
	local function addLine(text, opts)
		opts = opts or {}
		local f = lines:Get()
		resetLine(f)
		f:ClearAllPoints()
		f:SetPoint("TOPLEFT", content, "TOPLEFT", opts.indent or 0, y)
		f:SetPoint("RIGHT", content, "RIGHT", 0, 0)
		if opts.font then f.text:SetFontObject(opts.font) end
		local pad = 0
		if opts.icon then
			f.icon:SetTexture(opts.icon)
			f.icon:Show()
			f.text:SetPoint("TOPLEFT", f, "TOPLEFT", 22, -2)
		else
			f.text:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -2)
		end
		if opts.buttons then
			f.text:SetPoint("RIGHT", f, "RIGHT", -70, 0)
			pad = 2
		end
		f.text:SetText(text or "")
		f.sub:SetText(opts.sub or "")
		local h = f.text:GetStringHeight() + 4 + pad
		if opts.sub and opts.sub ~= "" then h = h + f.sub:GetStringHeight() + 1 end
		if opts.icon then h = math.max(h, 22) end
		f:SetHeight(h)
		y = y - h - (opts.gap or 2)
		return f
	end

	-- Everything to craft with, together at the bottom: who crafts, what stands in the way, how many, and the queue.
	local base = kit.queueRow(withQueue)
	local rule = right:CreateTexture(nil, "ARTWORK")
	rule:SetTexture(0.36, 0.33, 0.27, 0.8)
	rule:SetHeight(1)
	rule:SetPoint("BOTTOMLEFT", right, "BOTTOMLEFT", 10, base + 82)
	rule:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", -10, base + 82)
	local countBox = J.CreateEditBox(right, 40, true)
	countBox:SetPoint("BOTTOMLEFT", right, "BOTTOMLEFT", 12, base + 10)
	countBox:SetText("1")
	local makeButton = J.CreateButton(right, "Craft", 74, 22)
	makeButton:SetPoint("LEFT", countBox, "RIGHT", 6, 0)
	local allButton = J.CreateButton(right, "Craft all", 74, 22)
	allButton:SetPoint("LEFT", makeButton, "RIGHT", 2, 0)
	local addButton = J.CreateButton(right, "Add to queue", 104, 22)
	addButton:SetPoint("LEFT", allButton, "RIGHT", 2, 0)
	J.SetTooltip(addButton, "Adds this many crafts to the profession's queue. Reagents that a character of this view can craft and you don't have are added first, as their own entries.")

	local queueText = right:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	queueText:SetPoint("BOTTOMLEFT", right, "BOTTOMLEFT", 12, 14)
	local queueButton = J.CreateButton(right, "Show", 74, 22)
	queueButton:SetPoint("BOTTOMLEFT", right, "BOTTOMLEFT", 150, 8)
	queueButton:SetScript("OnClick", function ()
		state.queue = not state.queue
		renderList()
		renderDetail()
	end)
	J.SetTooltip(queueButton, "What this character is set to craft, and the materials still missing. Click again to go back to the recipe.")
	local craftButton = J.CreateButton(right, "Craft next", 100, 22)
	craftButton:SetPoint("LEFT", queueButton, "RIGHT", 4, 0)
	craftButton:SetScript("OnClick", function () kit.craftNext() end)
	J.SetTooltip(craftButton, "Crafts the next queue entry you have the materials for, all of its count. Click again for the next one.")
	local clearButton = J.CreateButton(right, "Clear", 70, 22)
	clearButton:SetPoint("LEFT", craftButton, "RIGHT", 4, 0)
	clearButton:SetScript("OnClick", function ()
		if IsShiftKeyDown() then
			db.queue = {}
			queueChanged()
		else
			J.Print("Shift-click Clear to empty the whole queue.")
		end
	end)
	-- What stands in the way of crafting, or what is being made.
	local craftNote = right:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	craftNote:SetPoint("BOTTOMLEFT", right, "BOTTOMLEFT", 12, base + 38)
	craftNote:SetWidth(330)
	craftNote:SetJustifyH("LEFT")

	-- Who crafts: the rule, or a character picked by name from the ones who know the recipe. While the queue shows, the rule alone.
	local crafterLabel = right:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	crafterLabel:SetPoint("BOTTOMLEFT", right, "BOTTOMLEFT", 12, base + 60)
	crafterLabel:SetText("Crafted by")
	local crafterOf, crafter -- what the text stands for, and the server's answer
	local creditButton = J.CreateDropdown(right, 190, function ()
		local r = not state.queue and state.selected or nil
		local pick = r and kit.crafterPick(r.skill)
		local function changed()
			crafterOf = nil
			renderDetail()
		end
		local items = { { text = "Who crafts", isTitle = true, notCheckable = true } }
		for _, c in ipairs(kit.credits) do
			table.insert(items, { text = c.name, checked = not pick and kit.creditNow() == c, tooltipTitle = c.name, tooltipText = c.tip, func = function ()
				db.credit = c.key
				if r then kit.crafterPick(r.skill, false) end
				changed()
			end })
		end
		if not r then return items end
		table.insert(items, { text = "One character, until the Journal closes", isTitle = true, notCheckable = true })
		for _, c in ipairs(knownBy(r, view())) do
			local text = J.ClassColored(c.name, c.class)
			for _, l in ipairs(P.levels[r.skill] or {}) do if l.char.name == c.name then text = text .. "  " .. J.Count(l.value, l.max) end end
			for _, spec in ipairs(P.specs[r.skill] or {}) do for _, who in ipairs(spec.who) do if who.name == c.name then text = text .. "  |cff9d9d9d" .. (GetSpellInfo(spec.spell) or "") .. "|r" end end end
			table.insert(items, { text = text .. (c.me and "  (this character)" or ""), checked = pick == c.name, func = function ()
				kit.crafterPick(r.skill, c.name)
				changed()
			end })
		end
		return items
	end)
	creditButton:SetPoint("BOTTOMLEFT", right, "BOTTOMLEFT", 76, base + 55)
	J.SetTooltip(creditButton, function (tip)
		tip:AddLine("Who crafts")
		for _, c in ipairs(kit.credits) do tip:AddLine("|cffffd200" .. c.name .. ":|r " .. c.tip, 1, 1, 1, true) end
		tip:AddLine("|cffffd200A character:|r always that one for this profession, until you close the Journal.", 1, 1, 1, true)
		tip:AddLine("Whoever crafts gets the skill point and the achievement progress, at once or at its next login, and its specialization counts. What is made goes into this character's bags.", 0.8, 0.8, 0.8, true)
	end)
	local crafterText = right:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	crafterText:SetPoint("BOTTOMLEFT", creditButton, "BOTTOMRIGHT", 8, 5)
	crafterText:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", -10, base + 60)
	crafterText:SetHeight(12)
	crafterText:SetJustifyH("LEFT")

	local function colored(name)
		for _, c in ipairs(P.chars) do if c.name == name then return J.ClassColored(name, c.class) end end
		return name
	end

	-- The button and the text beside it, from the server's answer or, while something is being made, from the last craft.
	local function sayCrafter(r, v)
		local crafter = crafter and crafter.recipe == r and crafter or nil -- while something is made, another recipe can be looked at
		local pick, name = kit.crafterPick(r.skill), job and job.spell == r.spell and job.last or crafter and crafter.name
		if v == "C" then creditButton:SetText("This character") crafterText:SetText("") return end
		creditButton:SetText(pick and (not name or pick == name) and colored(pick) or (pick and "Most skill-ups" or kit.creditNow().name) .. (name and ": " .. colored(name) or ""))
		if not crafter or crafter.name ~= name then crafterText:SetText("") return end
		local count = crafter.max > 0 and J.Count(crafter.value, crafter.max) or ""
		crafterText:SetText(crafter.why == "p" and count or crafter.why == "i" and (GetSpellInfo(crafter.spec) or "specialization") or crafter.why == "f" and (kit.creditNow().key == "f" and "learned it first" or "no more skill from it") or "can gain skill, " .. count)
	end

	local function showCrafter(r, v)
		local ask = r and r.skill ~= RUNEFORGING and not r.poison and canMake(r, v) or false
		local rules = state.queue and v ~= "C"
		setShown(creditButton, ask or rules)
		setShown(crafterLabel, ask or rules)
		setShown(crafterText, ask)
		J.SetEnabled(creditButton, v ~= "C" and not job)
		if not ask then creditButton:SetText(kit.creditNow().name) return end
		local key = r.spell .. v .. kit.creditNow().key .. (kit.crafterPick(r.skill) or "") .. "/" .. (P.crafts or 0)
		if crafterOf == key or job or v == "C" then sayCrafter(r, v) return end
		crafterOf, crafter = key, nil
		sayCrafter(r, v)
		kit.askCrafter(r, v, function (who)
			if crafterOf ~= key then return end
			crafter = who
			if who then who.recipe = r else crafterOf = nil end
			sayCrafter(r, v)
		end)
	end

	-- The queue's line, whatever is shown above it.
	local function showQueueRow()
		setShown(queueText, withQueue)
		setShown(queueButton, withQueue)
		setShown(craftButton, withQueue)
		local n = queueSize()
		queueText:SetText("Queue: " .. (n == 0 and "empty" or n .. (n == 1 and " entry" or " entries")))
		queueButton:SetText(state.queue and "Hide" or "Show")
		J.SetEnabled(craftButton, n > 0 and not job)
	end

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

	local function passes(r)
		if state.search == "" then return true end
		if recipeName(r):lower():find(state.search, 1, true) then return true end
		if r.item > 0 then
			local itemName = GetItemInfo(r.item)
			if itemName and itemName:lower():find(state.search, 1, true) then return true end
		end
		for _, g in ipairs(r.reagents) do
			local name = GetItemInfo(g.item)
			if name and name:lower():find(state.search, 1, true) then return true end
		end
		return tostring(r.spell) == state.search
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
		return order.Sort(out, function (a, b)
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
				if passes(r) and (r.skill == GONE or (inView(r, v) and shown(r, v) and (searching() or inCategory(r)))) then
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
		local n = canMake(r, v) and makeable(r) or 0
		b.name:SetText(recipeName(r))
		b.make:SetText(n > 0 and "|cff66ff66" .. n .. "|r" or "")
		b.side:SetText(v == "E" and sideText(r.faction) or "")
		b.level:SetText(r.learnAt > 0 and tostring(r.learnAt) or "")
		setShown(b.selectedBg, state.selected == r and not state.queue)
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
		tools:SetPoint("TOPLEFT", middle, "TOPLEFT", 0, #shown > 0 and -70 or -40)
		tools:SetPoint("RIGHT", middle, "RIGHT", 0, 0)
		setShown(hasMats, state.skill ~= GONE and not NO_RECIPES[state.skill])
		hasMats:SetChecked(onlyMats())
		heads.Draw()
		setShown(legend, state.skill ~= GONE and not NO_RECIPES[state.skill] and v ~= "C")
		renderList()
	end

	local function reagentLine(g, times)
		local name, _, quality = GetItemInfo(g.item)
		if not name then J.QueryItem(g.item) end
		local need = g.count * (times or 1)
		local got = have(g.item)
		local color = got >= need and "|cff66ff66" or "|cffff6666"
		local hex = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality or 1] and ITEM_QUALITY_COLORS[quality or 1].hex or "|cffffffff"
		local text = (name and (hex .. name .. "|r") or ("item " .. g.item)) .. "  " .. color .. J.Count(got, need) .. "|r"
		local f = addLine(text, { icon = J.ItemIcon(g.item), indent = 6 })
		f:SetScript("OnEnter", function (self) J.ShowItemTooltip(self, g.item) end)
		f:SetScript("OnLeave", function () GameTooltip:Hide() end)
		f:SetScript("OnClick", function () J.HandleItemClick(g.item) end)
	end

	-- The buttons under a recipe: what they make of it, and why they are gray.
	local function showCrafting(r)
		local v = view()
		local enchant = r and not r.poison and r.item == 0 and r.kind:sub(1, 2) == "e/"
		local shown = r and r.skill ~= GONE and (r.poison or r.item > 0 or enchant) and not state.queue
		setShown(countBox, shown and not enchant or false)
		setShown(makeButton, shown or false)
		setShown(allButton, shown and not enchant and #r.reagents > 0 or false)
		setShown(addButton, shown and r.item > 0 and not r.poison or false)
		showCrafter(shown and r or nil, v)
		craftNote:SetText("")
		if job and not state.queue then craftNote:SetText("Making " .. job.name .. (job.left > 1 and ", " .. job.left .. " left" or "")) end
		if not shown then return end
		makeButton:ClearAllPoints()
		if enchant then makeButton:SetPoint("BOTTOMLEFT", right, "BOTTOMLEFT", 10, base + 10) else makeButton:SetPoint("LEFT", countBox, "RIGHT", 6, 0) end
		local can, n, buys = canMake(r, v), makeable(r), r.poison and #r.reagents == 0
		if job then
			makeButton:SetText("Stop")
			J.SetEnabled(makeButton, job.spell ~= nil)
			J.SetEnabled(allButton, false)
			makeButton:SetScript("OnClick", function () if job then job.stop = true craftNote:SetText("Stopping after this one") end end)
			return
		end
		makeButton:SetText(enchant and "Enchant" or buys and "Buy" or "Craft")
		if not can then
			local others = knownIn(r, "E")
			craftNote:SetText(has(r.flags, RECIPE_LOCKED) and "" or r.skill == RUNEFORGING and (select(2, UnitClass("player")) == "DEATHKNIGHT" and "This character doesn't know that rune" or "Only a Death Knight who knows it") or v == "C" and others and "Another character's: switch to Account" or not others and "Nobody knows it yet" or "Nobody in this view knows it")
		elseif not buys and n == 0 and #r.reagents > 0 then
			craftNote:SetText("Materials missing")
		end
		J.SetEnabled(makeButton, can and (buys or n > 0 or #r.reagents == 0))
		J.SetEnabled(allButton, can and n > 0)
		J.SetEnabled(addButton, can)
		local function run(count)
			if r.poison then kit.takePoison(r, count, v) else kit.craft(r, count, v) end
		end
		makeButton:SetScript("OnClick", function (self)
			if not enchant then run(math.max(1, tonumber(countBox:GetText()) or 1)) return end
			local items = { { text = "Enchant which item?", isTitle = true, notCheckable = true } }
			for i, t in ipairs(kit.enchantTargets(r)) do
				if i > 28 then break end
				local color = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[t.quality] and ITEM_QUALITY_COLORS[t.quality].hex or "|cffffffff"
				table.insert(items, { text = color .. t.name .. "|r  " .. t.where, icon = t.icon, notCheckable = true, func = function ()
					local function go() kit.craft(r, 1, v, t.target) end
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
			EasyMenu(items, kit.enchantMenu, self, 0, 0, "MENU")
		end)
		allButton:SetScript("OnClick", function () run(makeable(r)) end)
	end
	J.SetTooltip(makeButton, "The Journal crafts it for you, at the right crafting station and with the materials in your bags. Another character's recipe works in every view but Character: the craft is then that character's, with the skill point.")
	J.SetTooltip(allButton, "Crafts as many as the materials in your bags allow.")

	-- A profession with no recipe picked: everyone in the view who has it.
	local function renderPeople(s)
		if not s then return end
		local v = view()
		addLine(s.name, { font = GameFontNormalLarge, gap = 6 })
		local any = false
		for _, l in ipairs(P.levels[s.id] or {}) do
			if charInView(l.char, v) then
				any = true
				addLine(J.ClassColored(l.char.name, l.char.class) .. "  |cffffffff" .. J.Count(l.value, l.max) .. "|r" .. (l.char.me and v ~= "C" and "  |cffc0c0c0this character|r" or ""), { indent = 6 })
			end
		end
		if not any and s.id ~= POISONS and s.id ~= RUNEFORGING then addLine(v == "C" and "This character has not trained it." or "Nobody in this view has trained it.", { indent = 6, font = GameFontDisableSmall }) end
		y = y - 8
	end

	renderDetail = function ()
		lines:Reset()
		y = 0
		local r = state.selected
		showCrafting(r)
		showQueueRow()
		setShown(clearButton, state.queue)
		J.Fire("STOCK_CHANGED")
		if state.queue then
			renderQueue()
			return
		end
		local s = skillById(r and r.skill ~= GONE and r.skill or state.skill or -1)
		if not r then
			renderPeople(s)
			if not s or not NO_RECIPES[s.id] then addLine("Pick a recipe to see who knows it, what it needs, and where it comes from.", { font = GameFontDisable }) end
			area:SetContentHeight(-y)
			return
		end
		local v = view()
		local gone = r.skill == GONE
		local known, locked = knownIn(r, v), has(r.flags, RECIPE_LOCKED)
		local cr, cg, cb = difficultyColor(r)
		local head = addLine(recipeName(r), { font = GameFontNormalLarge, icon = r.item > 0 and r.spell > 0 and "Interface\\Icons\\INV_Scroll_06" or recipeIcon(r), gap = 6 })
		if not locked then head.text:SetTextColor(cr, cg, cb) end
		head:SetScript("OnEnter", function (self) kit.ownTooltip(self, r) end)
		head:SetScript("OnLeave", function () GameTooltip:Hide() end)

		if gone then
			local of = skillById(r.of)
			addLine("|cffb9b2a6Unobtainable|r" .. (of and ("   " .. of.name) or ""), { gap = 6 })
			addLine(WHY[r.why] or WHY[1])
			if PRODUCT[r.product] then addLine(PRODUCT[r.product]) end
			addLine("Not counted in any total. It joins its profession's list once the game has a way to learn it.", { gap = 8, font = GameFontDisableSmall })
		else
			local stateText
			if known then
				stateText = r.poison and "|cff66ff66Usable|r" or "|cff66ff66Known|r"
			elseif locked then
				stateText = "|cffff5555" .. J.LockLine(r.era) .. "|r"
			else
				stateText = r.poison and "|cffffd200Not usable yet|r" or "|cffffd200Not known|r"
			end
			addLine(stateText .. (J.FACTION_RGB[r.faction] and ("   " .. sideText(r.faction) .. " only") or ""))
			local skillText = r.poison and ("Rogues of level " .. r.learnAt) or r.skill == RUNEFORGING and "Death Knights only" or ("Learn at " .. r.learnAt)
			if r.gray > 0 then
				skillText = skillText .. "   |cffff8040" .. math.min(r.learnAt, r.yellow) .. "|r |cffffff00" .. r.yellow .. "|r |cff40c040" .. math.floor((r.yellow + r.gray) / 2) .. "|r |cff808080" .. r.gray .. "|r"
			end
			addLine(skillText, { gap = 8 })
		end
		local who = knownBy(r, v)
		if not gone or #who > 0 then
			addLine(r.poison and "Usable by" or "Known by", { font = GameFontNormal })
			for _, c in ipairs(who) do
				local note = r.poison and ("level " .. c.value) or (c.value > 0 and s) and (s.name .. " " .. c.value) or ""
				if c.me then note = "this character" .. (note ~= "" and (", " .. note) or "") end
				addLine(J.ClassColored(c.name, c.class) .. (note ~= "" and ("  |cffc0c0c0" .. note .. "|r") or ""), { indent = 6 })
			end
			if #who == 0 then addLine("Nobody in this view.", { indent = 6, font = GameFontDisableSmall }) end
			y = y - 6
		end
		if r.poison then
			if #r.reagents == 0 and not has(r.flags, RECIPE_LOCKED) then addLine("Price: " .. J.Money(r.price) .. " each", { gap = 8 }) end
			addLine(#r.reagents > 0 and "Before Wrath of the Lich King, rogues make their poisons from materials." or "Since Wrath of the Lich King, poisons are bought ready-made.", { gap = 8, font = GameFontDisableSmall })
		elseif r.item > 0 then
			local name = GetItemInfo(r.item)
			if not name then J.QueryItem(r.item) end
			local f = addLine((gone and "Would make: " or "Makes: ") .. (name or ("item " .. r.item)) .. (r.count > 1 and (" x" .. r.count) or ""), { icon = J.ItemIcon(r.item), gap = 8 })
			f:SetScript("OnEnter", function (self) J.ShowItemTooltip(self, r.item) end)
			f:SetScript("OnLeave", function () GameTooltip:Hide() end)
			f:SetScript("OnClick", function () J.HandleItemClick(r.item) end)
		else
			addLine(r.kind:sub(1, 2) == "e/" and "Enchants an item you pick, or a vellum." or "Makes no item.", { gap = 8 })
		end
		if r.station > 0 or r.tools ~= "-" then
			if r.station > 0 then addLine("Crafted at: |cffffffff" .. (kit.stations[r.station] or "a crafting station") .. "|r", { font = GameFontNormalSmall }) end
			if r.tools ~= "-" then addLine("Tool: " .. (has(r.flags, RECIPE_NO_TOOL) and "|cffff6666" or "|cff66ff66") .. kit.toolText(r) .. "|r", { font = GameFontNormalSmall }) end
			y = y - 6
		end
		if #r.reagents > 0 then
			addLine("Reagents", { font = GameFontNormal })
			for _, g in ipairs(r.reagents) do reagentLine(g) end
			y = y - 6
		end
		if gone then
			area:SetContentHeight(-y)
			return
		end
		addLine("Where it comes from", { font = GameFontNormal })
		if has(r.flags, RECIPE_AUTO) then addLine("Learned on its own with the profession's skill.", { indent = 6 }) end
		if has(r.flags, RECIPE_DISCOVERY) then addLine("Discovery: a chance to learn it when you craft other recipes of this profession.", { indent = 6 }) end
		local here = y
		local sourceLine = addLine("Loading...", { indent = 6, font = GameFontDisableSmall })
		area:SetContentHeight(-y)

		addButton:SetScript("OnClick", function ()
			local n = math.max(1, tonumber(countBox:GetText()) or 1)
			loadOwn(function ()
				addToQueue(P.bySpell[r.spell] or r, n, view())
				queueChanged()
				J.Print("added " .. n .. " x " .. recipeName(r) .. " to the crafting queue.")
			end, view())
		end)

		local kind, id = r.poison and "I" or "S", r.poison and r.item or r.spell
		loadSources(kind, id, function (list)
			if state.selected ~= r or state.queue then return end
			sourceLine:Hide()
			y = here
			if #list == 0 and not has(r.flags, RECIPE_AUTO) and not has(r.flags, RECIPE_DISCOVERY) then
				addLine("No source found on this server.", { indent = 6, font = GameFontDisableSmall })
			end
			for _, src in ipairs(list) do
				local stitle, sdetail, sicon = J.DescribeSource(src)
				local f = addLine(stitle or "?", { indent = 6, icon = sicon, sub = sdetail })
				if src.kind ~= "+" and src.kind ~= "N" and src.kind ~= "R" then
					f:SetScript("OnClick", function ()
						J.Request("M", { "S", kind, tostring(id), tostring(src.index) }, function (result, err)
							local where = result and result[2] and Unescape(result[2])
							if where and where ~= "" then J.Print("flagged on your map: " .. where) elseif err then J.Print("no map flag for that one.") end
						end)
					end)
					J.SetTooltip(f, "Click to flag it on your map.")
				end
			end
			area:SetContentHeight(-y)
		end)
	end

	renderQueue = function ()
		addLine("Crafting queue", { font = GameFontNormalLarge, gap = 4 })
		addLine("Each click of Craft next crafts the next entry you have the materials for, all of its count, at its crafting station. Sub-crafts come first in their own profession's queue.", { gap = 8, font = GameFontDisableSmall })
		if not ownLoaded() then
			addLine("Loading...", { font = GameFontDisable })
			area:SetContentHeight(-y)
			loadOwn(function () if ownLoaded() and state.queue and panel:IsVisible() then renderDetail() end end)
			return
		end
		local any = false
		for _, s in ipairs(P.skills or {}) do
			local q = db.queue[s.id]
			if q and #q > 0 then
				any = true
				local head = addLine(s.name, { font = GameFontNormal, gap = 2 })
				local id = OPEN_SPELL[s.id]
				local _, _, icon = GetSpellInfo(id or 0)
				head.icon:SetTexture(icon)
				head.icon:Show()
				head.text:SetPoint("TOPLEFT", head, "TOPLEFT", 22, -2)
				for i, e in ipairs(q) do
					local r = P.bySpell[e.spell]
					local f = addLine((GetSpellInfo(e.spell) or ("Recipe " .. e.spell)) .. "  |cffffffffx" .. e.count .. "|r", { indent = 8, icon = r and recipeIcon(r), buttons = true })
					f.up:Show()
					f.down:Show()
					f.remove:Show()
					J.SetEnabled(f.up, i > 1)
					J.SetEnabled(f.down, i < #q)
					f.up:SetScript("OnClick", function () q[i], q[i - 1] = q[i - 1], q[i]; queueChanged() end)
					f.down:SetScript("OnClick", function () q[i], q[i + 1] = q[i + 1], q[i]; queueChanged() end)
					f.remove:SetScript("OnClick", function () table.remove(q, i); queueChanged() end)
					if r then
						f:SetScript("OnClick", function ()
							local of = skillById(r.skill)
							if of and of.group ~= page.group then return end
							state.queue, state.skill, state.cat, state.selected = false, r.skill, nil, r
							db.picked[page.key] = r.skill
							render()
						end)
					end
				end
				y = y - 6
			end
		end
		if not any then
			addLine("The queue is empty. Pick a known recipe and click Add to queue.", { font = GameFontDisable })
		else
			local miss = missingMaterials()
			addLine("Missing materials", { font = GameFontNormal })
			if #miss == 0 then
				addLine("Nothing: you have everything the queue needs.", { indent = 6 })
			end
			for _, m in ipairs(miss) do
				local name = GetItemInfo(m.item)
				if not name then J.QueryItem(m.item) end
				local f = addLine((name or ("item " .. m.item)) .. "  |cffff6666" .. m.short .. " more|r", { indent = 6, icon = J.ItemIcon(m.item),
					sub = (m.bank > 0) and ("you have " .. m.bags .. " in your bags and " .. m.bank .. " in the bank") or nil })
				f:SetScript("OnEnter", function (self) J.ShowItemTooltip(self, m.item) end)
				f:SetScript("OnLeave", function () GameTooltip:Hide() end)
				f:SetScript("OnClick", function () J.HandleItemClick(m.item) end)
			end
		end
		area:SetContentHeight(-y)
		if job then craftNote:SetText("Making " .. job.name .. (job.left > 1 and ", " .. job.left .. " left" or "")) end
	end

	-- The recipes of the profession picked, asked for when they are not here.
	local function needList()
		local skill = state.skill
		if not skill or P.lists[skill] then return end
		state.failed = false
		loadList(skill, function (list, asked)
			if asked ~= state.skill or not panel:IsVisible() then return end
			state.failed = not list
			local was = state.selected
			state.selected = nil
			if was and list then
				for _, r in ipairs(list) do
					if r.spell == was.spell and r.item == was.item and r.learnAt == was.learnAt then state.selected = r end
				end
			end
			take()
			renderRail(true)
			renderMiddle()
			renderDetail()
		end)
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
		state.skill, state.cat, state.selected = own or first or (goneShown() and GONE) or nil, nil
		if state.skill == GONE then panel.ShowGoneNotice() end
	end

	-- What another page asked for (Journal.OpenRecipe): its profession at once, the recipe once its list is here.
	take = function ()
		local w = kit.wanted
		if not w or w.key ~= page.key then return end
		if state.skill ~= w.skill or state.search ~= "" then
			state.skill, state.cat, state.selected, state.search = w.skill, nil, nil, ""
			db.picked[page.key] = w.skill
			searchBox:Clear()
		end
		state.queue = false
		local list = P.lists[w.skill]
		if w.spell and not list then return end
		kit.wanted = nil
		for _, r in ipairs(w.spell and list or {}) do
			if r.spell == w.spell then
				if not inView(r, view()) then J.SetMasterView("E") end
				state.cat, state.selected, state.reveal = nil, r, r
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
	panel.Opened = function ()
		if P.skills and GetTime() - P.age > 5 then P.dirty = true end
		-- The notice of the recipes nobody can learn belongs to a click on their row, not to opening the page.
		if state.skill == GONE and #shownSkills() > 0 then state.skill = nil end
		state.queue = false
		render()
	end
	J.On("TOFU_PROFESSIONS_CRAFT", function () if panel:IsVisible() and P.skills then if state.queue then renderDetail() else showCrafting(state.selected) showQueueRow() end end end)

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
	J.On("TOFU_PROFESSIONS_QUEUE", function () if panel:IsVisible() and P.skills then renderDetail() end end)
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

for _, page in ipairs(PAGES) do
	Journal.TofuTab(page.key, {
		enabled = true,
		icon = page.icon,
		build = function (panel) build(panel, page) end,
		onShow = function (p) if p.Opened then p.Opened() end end,
	})
end

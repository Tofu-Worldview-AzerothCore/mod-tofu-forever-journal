-- Tofu Worldview fork: what the sub-tabs of Accomplishments share (claude/cj/achievements.md): the account's achievements, whose records count (views), and the stock achievement window's look. Loads before TofuAchievements.lua, TofuStatistics.lua, TofuTitles.lua, and TofuChallenges.lua. Server: src/JournalTofuAchievements.cpp.
--
--   A.Load(done)                     the achievement list with who on the account has each; done(true) or done(false)
--   A.entries, A.byId                entries { id, flags, faction, scope, era, gone, doneHere, first, by } for the shared done helpers (Widgets.lua); scope "faction": PvP, each faction earns it by itself; every other one both factions can earn is earned once for the account
--   A.Info(id)                       the client's name, points, description, icon, reward, category, completed, and date
--   A.Count(list, view)              done, total
--   A.Sides(list, view)              on the account view { H = { done, total }, A = { done, total } }, nil on the others and for a list where the factions don't differ; A.CountText(list, view): "done / total", there each faction's in its color; A.CreateCountBar(parent): a bar for either, bar:Set(list, view)
--   A.EarnedViews(entry, view)       the views whose first earner stands for an entry: on the account view each faction that has it
--   A.DateIn(entry, view)            "MM/DD/YY" and a sortable number, for the view's first earner
--   A.AmountIn(entry, view)          have, need, kind, of: progress toward an achievement that asks for more than one of something
--   entry.twin, A.VersionFor(e, side)   the other faction's version of a one-faction achievement; the version a faction can earn
--   A.LoadRewards(done)              asks once per session for what every achievement gives; A.RewardOf(id): nil until the server answered (an older one never does), false for none, else { item, quality, itemName, once, title, buff, buffName, extras }, extras: { { item, count } } that come in the same letter; A.ExtrasText(extras) names them
--   A.LoadNotes(done)                asks what the notes of the Realm Firsts and of this character's Path of the <class> say; A.SpecialNotes(id): that achievement's gray lines, or nil
--   A.series                         { [achievement id] = series }, a series { root, list }: the steps in order
--   A.CategoryOf(entry)              the id of the category the Journal lists an achievement in
--   A.CategoryNamed(name)            the id of the category with that name, such as a dungeon's; A.IsUnder(id, top): whether a category is top or below it
--   A.AchievementTree(view)          the category tree of a view, by core's rule (CategoryPage.lua): the top categories, the shown ones by id, and the shown one every id is found in
--   A.CreateRail(parent, fn)         the category list at the left (core's J.CreateRail): rail:Set(tree, selected)
--   A.CreateRecent(parent)           the Recently earned card: recent:Set(list)
--   A.CreateList(parent, kinds)      a scrolling list that only draws what is visible: list:Set(items), items { kind, height, ... }
--   A.CreateMini                     the summary page's small plate: plate:Fill(spec)
--   A.CreateCell                     the Achievements list's card, border only, with a progress bar or an earned line
--   A.CreateDetail(parent, top)      the panel at the right: detail:Show(blocks), detail:SetFooter(text, tip)
--
-- The art is the client's own (Interface\AchievementFrame), with the sizes and colors of Blizzard_AchievementUI.

local J = Journal
local setShown = J.SetShown

local A = {}
J.Accomplish = A

A.FLAG_STATISTIC, A.FLAG_REALM_FIRST, A.FLAG_FEAT, A.FLAG_TOFU, A.FLAG_RETAIL, A.FLAG_SHARED_WORK, A.FLAG_PVP = 0x01, 0x02, 0x04, 0x08, 0x10, 0x40, 0x80
A.TOP = 30 -- height of the row with the view buttons, search, and filter

local ART = "Interface\\AchievementFrame\\"
local QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"

function A.Has(flags, bit_) return bit.band(flags or 0, bit_) ~= 0 end

function A.MyFaction()
	local f = UnitFactionGroup("player")
	return f == "Alliance" and "A" or f == "Horde" and "H" or nil
end

-----------------------------------------
-- the client's side of an achievement

local infos = {}
A.texts = {} -- the server's { name, points, category } for faction achievements the client doesn't give

function A.Info(id)
	local inf = infos[id]
	if inf then return inf end
	local ok, _, name, points, completed, month, day, year, description, _, icon, rewardText = pcall(GetAchievementInfo, id)
	if ok and name then
		inf = { name = name, points = points or 0, completed = completed and true or false, month = month, day = day, year = year,
			description = description or "", icon = icon or QUESTION, reward = rewardText or "" }
	else
		local t = A.texts[id]
		inf = { name = t and t.name or ("Achievement " .. id), points = t and t.points or 0, completed = false, description = "", icon = QUESTION, reward = "", missing = true }
	end
	local okc, category = pcall(GetAchievementCategory, id)
	inf.category = okc and category or (A.texts[id] and A.texts[id].category) or nil
	infos[id] = inf
	return inf
end

-- The client's criteria with this character's progress.
function A.Criteria(id)
	local out = {}
	local ok, n = pcall(GetAchievementNumCriteria, id)
	for i = 1, (ok and n or 0) do
		local okc, description, _, completed, quantity, required, _, _, _, quantityString, criteriaId = pcall(GetAchievementCriteriaInfo, id, i)
		if okc then
			table.insert(out, { description = description or "", completed = completed and true or false, quantity = quantity or 0, required = required or 0, quantityString = quantityString, id = criteriaId })
		end
	end
	return out
end

-----------------------------------------
-- loading

A.entries, A.byId = nil, nil

local INDEX_FORM = 4 -- raised when a row gets another field: a list kept in the older form is asked for again
local function loadIndex(done)
	local cache = J.Cache()
	if cache and cache.accomplishments and cache.accomplishments.form == INDEX_FORM then done(cache.accomplishments) return end
	J.Request("ACH", nil, function (result)
		if not result then done(nil) return end
		local idx = { list = {}, form = INDEX_FORM }
		for _, r in ipairs(result.rows) do
			local first, last = tostring(r[1]):match("^(%d+)%-?(%d*)$")
			first = tonumber(first)
			last = tonumber(last) or first
			if first then
				for id = first, last do
					table.insert(idx.list, { id = id, flags = tonumber(r[2]) or 0, faction = tostring(r[3] or "-"), era = tonumber(r[4]) or 0, gone = tonumber(r[5]) or 0 })
				end
			end
		end
		if cache then
			cache.accomplishments = idx
			cache.tofuAchievements = nil -- the list of an older version
		end
		done(idx)
	end)
end

-- The first earner of each faction as a list for J.Account.Fill, earliest first.
function A.Earners(allianceGuid, allianceDate, hordeGuid, hordeDate)
	local list = {}
	for _, e in ipairs({ { allianceGuid, allianceDate }, { hordeGuid, hordeDate } }) do
		local guid = tonumber(e[1]) or 0
		if guid > 0 then table.insert(list, { guid = guid, date = tonumber(e[2]) or 0, name = J.Account.Name(guid) }) end
	end
	table.sort(list, function (a, b) return a.date < b.date end)
	return list
end

local function fillAccount(rows)
	local who, mine = {}, {}
	for _, r in ipairs(rows or {}) do
		local id = tonumber(r[1]) or 0
		who[id] = A.Earners(r[2], r[3], r[4], r[5])
		mine[id] = tonumber(r[6]) == 1 -- the viewer has it, even when another character of its faction was first
	end
	for _, e in ipairs(A.entries) do
		J.Account.Fill(e, who[e.id])
		-- The client knows this character's own at once, the server's answer may be a moment old.
		if mine[e.id] or A.Info(e.id).completed then
			e.doneHere = true
			local me = { date = 0, name = UnitName("player") }
			e.first = e.first or me
			local side = A.MyFaction()
			if side then e.by[side] = e.by[side] or me end
		end
	end
end

local waiting
local function finish(ok)
	local list = waiting or {}
	waiting = nil
	for _, fn in ipairs(list) do fn(ok) end
end

local function loadTexts(done)
	for _, e in ipairs(A.entries) do
		if e.faction and A.Info(e.id).missing then
			J.Request("ACHF", nil, function (result)
				for _, r in ipairs(result and result.rows or {}) do
					A.texts[tonumber(r[1]) or 0] = { category = tonumber(r[2]), points = tonumber(r[3]) or 0, name = J.Unescape(tostring(r[4] or "-")) }
				end
				infos = {}
				done()
			end)
			return
		end
	end
	done()
end

-- Progress by view: core's (TofuSeries.lua).
function A.AmountIn(e, view)
	return J.Series.AmountIn(e.id, view)
end

function A.AmountText(value, kind)
	return kind == "G" and J.Money(value) or J.Number(value)
end

-- Achievements each faction has its own version of (Call to Arms! 908 and 909): e.twin is the other faction's. An older server doesn't know the command; then nothing is paired.
local pairsAsked
local function loadPairs(done)
	if pairsAsked then done() return end
	J.Request("ACHT", nil, function (result)
		for _, r in ipairs(result and A.byId and result.rows or {}) do
			local a, h = A.byId[tonumber(r[1]) or 0], A.byId[tonumber(r[2]) or 0]
			if a and h then a.twin, h.twin = h, a end
		end
		pairsAsked = result ~= nil and A.byId ~= nil
		done()
	end)
end

-- The version of an achievement that a faction can earn: itself, or its twin; nil when that faction has none.
function A.VersionFor(e, side)
	if not e.faction or e.faction == side then return e end
	return e.twin
end

-- The server's series (TofuSeries.lua) as this tab's entries: Level 10 to 80, the mount counts. A step both factions have a version of has both side by side.
A.series = {}
local function buildSeries()
	A.series = {}
	for _, ids in ipairs(J.Series.lists) do
		local s = { list = {} }
		for _, id in ipairs(ids) do
			if A.byId[id] then table.insert(s.list, A.byId[id]) end
		end
		if #s.list > 1 then
			s.root = s.list[1].id
			for _, e in ipairs(s.list) do A.series[e.id] = s end
		end
	end
end

-- What each achievement gives, by the server's own tables, for this character's faction and gender.
local rewards, rewardsWaiting
-- "54218x10+50301x10" as { { item, count } }, nil for none.
local function readExtras(text)
	local out = {}
	for item, count in tostring(text or ""):gmatch("(%d+)x(%d+)") do table.insert(out, { item = tonumber(item), count = tonumber(count) }) end
	return #out > 0 and out or nil
end

function A.LoadRewards(done)
	if rewards then done() return end
	if rewardsWaiting then table.insert(rewardsWaiting, done) return end
	rewardsWaiting = { done }
	J.Request("ACHI", nil, function (result)
		if result then
			rewards = {}
			for _, r in ipairs(result.rows) do
				local item, title = tonumber(r[2]) or 0, J.Unescape(tostring(r[6] or "-"))
				rewards[tonumber(r[1]) or 0] = {
					item = item > 0 and item or nil, quality = tonumber(r[3]) or 1, itemName = J.Unescape(tostring(r[5] or "-")),
					title = (tonumber(r[4]) or 0) > 0 and title ~= "" and title or nil, titleId = tonumber(r[4]) or 0,
					buff = (tonumber(r[7]) or 0) > 0 and tonumber(r[7]) or nil, buffName = J.Unescape(tostring(r[8] or "-")), extras = readExtras(r[9]),
				}
			end
		end
		local list = rewardsWaiting or {}
		rewardsWaiting = nil
		for _, fn in ipairs(list) do fn() end
	end)
end

-- What the notes of some achievements say (src/JournalTofuAchievements.cpp, ACHR). Asked again each time a page loads, because a character's deeds change; the last answer shows until then. nil: an older server, which has no notes.
local notes
local notesWaiting
function A.LoadNotes(done)
	if notesWaiting then table.insert(notesWaiting, done) return end
	notesWaiting = { done }
	J.Request("ACHR", nil, function (result)
		if result then
			notes = {}
			for _, r in ipairs(result.rows) do
				local id = tonumber(r[2]) or 0
				if r[1] == "T" then
					notes[id] = { limit = tonumber(r[3]) or 0, deathKnight = tonumber(r[4]) or 0, need = r[5] }
				elseif r[1] == "P" then
					notes[id] = { path = true }
				end
			end
		end
		local list = notesWaiting or {}
		notesWaiting = nil
		for _, fn in ipairs(list) do fn() end
	end)
end

-- What a Realm First's time is taken up to, and which other characters of the account Sync gives it to.
local REALM_FIRST_NEED = {
	L = { "to level 80", "are level 80, and of its class or race if it names one" },
	S = { "to 450 skill", "have 450 in the profession" },
	V = { "to the last of the four reputations", "have the four reputations" },
	R = { "to the raid kill", "have killed the same boss in a 25-player raid" },
}

-- "7 hours 30 minutes"
local function hoursText(minutes)
	local h, m = math.floor(minutes / 60), math.floor(minutes % 60)
	return J.Number(h) .. (h == 1 and " hour" or " hours") .. (m > 0 and (" " .. m .. (m == 1 and " minute" or " minutes")) or "")
end

function A.SpecialNotes(id)
	local n = notes and notes[id]
	if not n then return nil end
	if n.need then
		local need = REALM_FIRST_NEED[n.need] or REALM_FIRST_NEED.R
		local limit = n.limit > 0 and hoursText(n.limit / 60) .. " played" or "none"
		if n.deathKnight ~= n.limit then limit = limit .. " (death knights: " .. (n.deathKnight > 0 and hoursText(n.deathKnight / 60) or "none") .. ")" end
		return { "Time limit: " .. limit .. ", from the character's first login " .. need[1] .. ", at any experience rate.", "Once one character makes it, Sync gives it to the others on the account that " .. need[2] .. ", however long they took." }
	end
	return { "One character has to do every part, each in a different talent specialization: the one it has at that moment." }
end

-- "10 x Landro's Gift Box, 10 x Landro's Pet Box"; an item the client hasn't seen yet is asked for and reads "an item" until then.
function A.ExtrasText(extras)
	local out = {}
	for _, x in ipairs(extras) do
		local name = GetItemInfo(x.item)
		if not name then J.QueryItem(x.item) end
		table.insert(out, (x.count > 1 and (x.count .. " x ") or "") .. (name or "an item"))
	end
	return table.concat(out, ", ")
end

function A.RewardOf(id)
	if not rewards then return nil end
	return rewards[id] or false
end

-- The Journal's own category tree and what it lists elsewhere than the client does (src/JournalTofuCategories.cpp), asked once per session: { list = { { id, parent, counted, icon, name, tip } }, byId, place = { [achievement] = category } }. false: the server has none, and the client's own categories show.
local categories
local clientOrder -- [achievement] = its place in the client's own categories
local function loadCategories(done)
	if categories ~= nil then done() return end
	J.Request("ACHG", nil, function (result)
		if result then
			local t = { list = {}, byId = {}, place = {} }
			for _, r in ipairs(result.rows) do
				if r[1] == "C" then
					local tip = J.Unescape(tostring(r[7] or "-"))
					local c = { id = tonumber(r[2]) or 0, parent = tonumber(r[3]) or 0, counted = tonumber(r[4]) == 1, icon = "Interface\\Icons\\" .. J.Unescape(tostring(r[5])), name = J.Unescape(tostring(r[6])), tip = tip ~= "-" and tip ~= "" and tip or nil }
					table.insert(t.list, c)
					t.byId[c.id] = c
				elseif r[1] == "P" then
					for id = tonumber(r[3]) or 1, tonumber(r[4]) or 0 do t.place[id] = tonumber(r[2]) end
				end
			end
			categories = #t.list > 0 and t or false
		end
		done()
	end)
end

function A.CategoryOf(e)
	return categories and categories.place[e.id] or A.Info(e.id).category
end

-- The id of the first category of this name, "The" left out and capitals aside; nil without one. A.IsUnder(id, top): whether a category is top or below it.
function A.CategoryNamed(name)
	local function plain(text) return (text:lower():gsub("^the ", "")) end
	for _, c in ipairs(categories and categories.list or {}) do if plain(c.name) == plain(name) then return c.id end end
end
function A.IsUnder(id, top)
	for _ = 1, 8 do
		if id == top then return true end
		local c = categories and categories.byId[id]
		if not c then return false end
		id = c.parent
	end
	return false
end

-- PvP is each faction's own war (Chris, 2026-12-27): what both can earn counts once for each (core's "faction" scope), so on the account view it is done when both have it. Everything else both can earn is earned once for the account, and Sync brings it to the characters of both.
function A.ScopeOf(split, faction)
	return split and not faction and "faction" or nil
end

function A.Load(done)
	if waiting then table.insert(waiting, done) return end
	waiting = { done }
	loadIndex(function (idx)
		if not idx then finish(false) return end
		if not A.entries then
			A.entries, A.byId = {}, {}
			for _, r in ipairs(idx.list) do
				local e = { id = r.id, flags = r.flags, era = r.era, gone = r.gone or 0, faction = r.faction ~= "-" and r.faction or nil }
				if not A.Has(e.flags, A.FLAG_STATISTIC) then e.scope = A.ScopeOf(A.Has(e.flags, A.FLAG_PVP), e.faction) end
				table.insert(A.entries, e)
				A.byId[e.id] = e
			end
		end
		infos = {}
		loadTexts(function () loadCategories(function ()
			J.Account.Roster(function ()
				J.Request("ACHA", nil, function (result)
					if not A.entries then finish(false) return end -- the cache was reset meanwhile
					fillAccount(result and result.rows)
					J.Series.Load(function ()
						if not A.entries then finish(false) return end
						buildSeries()
						loadPairs(function () J.Series.LoadAmounts(function () finish(A.entries ~= nil) end) end)
					end)
				end)
			end)
		end) end)
	end)
end

J.On("CACHE_RESET", function ()
	A.entries, A.byId, pairsAsked, rewards, categories, clientOrder = nil, nil, nil, nil, nil, nil
	infos = {}
end)

-----------------------------------------
-- counting

function A.Count(list, view)
	local c = J.CountDone(list, view)
	return c.done, c.total
end

-- One entry in a faction's count on the account view: done, total. What is earned once for the account counts for both factions whoever earned it, as its card is green then.
function A.CountForSide(e, side)
	local done, total = J.CountIn(e, side)
	if total > 0 and e.scope ~= "faction" and not J.EntryFaction(e) then done = (J.CountIn(e, "E")) end
	return done, total
end

function A.Sides(list, view)
	if view ~= "E" then return nil end
	local sides, differ = { H = { done = 0, total = 0 }, A = { done = 0, total = 0 } }, false
	for _, e in ipairs(list) do
		differ = differ or e.scope == "faction" or J.EntryFaction(e) ~= nil
		for f, side in pairs(sides) do
			local d, t = A.CountForSide(e, f)
			side.done, side.total = side.done + d, side.total + t
		end
	end
	return differ and sides or nil
end

function A.CountText(list, view, between)
	local sides = A.Sides(list, view)
	if not sides then return J.Count(A.Count(list, view)) end
	local parts = {}
	for _, f in ipairs({ "H", "A" }) do
		if sides[f].total > 0 then table.insert(parts, J.FactionText(f, J.Count(sides[f].done, sides[f].total))) end
	end
	return table.concat(parts, between or " | ")
end

-- 8 px high: one green bar, or on the account view the Horde's over the Alliance's.
function A.CreateCountBar(parent)
	local host = CreateFrame("Frame", nil, parent)
	host:SetHeight(8)
	local bars = {}
	for i = 1, 2 do
		local bar = J.CreateBar(host, 4)
		bar:SetPoint("LEFT", host, "LEFT", 0, 0)
		bar:SetPoint("RIGHT", host, "RIGHT", 0, 0)
		bars[i] = bar
	end
	bars[1]:SetPoint("TOP", host, "TOP", 0, 0)
	bars[2]:SetPoint("BOTTOM", host, "BOTTOM", 0, 0)
	bars[2]:SetTint(unpack(J.FACTION_RGB.A))
	function host:Set(list, view)
		local sides = A.Sides(list, view)
		J.SetShown(bars[2], sides ~= nil)
		bars[1]:SetHeight(sides and 4 or 8)
		if sides then
			bars[1]:SetTint(unpack(J.FACTION_RGB.H))
			bars[1]:SetCount(sides.H.done, sides.H.total)
			bars[2]:SetCount(sides.A.done, sides.A.total)
		else
			bars[1]:SetTint()
			bars[1]:SetCount(A.Count(list, view))
		end
	end
	return host
end

-- The sidebar's hover of a category from J.BuildCategories counts by faction too.
function A.SplitCounts(byId, view)
	for _, c in pairs(byId) do c.countText = function () return A.CountText(c.branch, view) end end
end

function A.EarnedViews(entry, view)
	if view ~= "E" or entry.scope ~= "faction" then return (J.CountIn(entry, view)) > 0 and { view } or {} end
	local out = {}
	for _, f in ipairs({ "H", "A" }) do if (J.CountIn(entry, f)) > 0 then table.insert(out, f) end end
	return out
end

-- The sub-tab's label, from entries: the view's count, on the account view each faction's too. Returns the view's done and total.
function A.ReportList(key, list, view, tip)
	local done, total = A.Count(list, view)
	if total == 0 then Journal.SetTabProgress(key, nil) return done, total end
	J.ReportProgress(key, view, done, total, tip, A.Sides(list, view))
	return done, total
end

-- What counts toward completion: every achievement in a category that the tree counts, Feats of Strength included, which only give no points (Chris, 2026-12-26). Other (unobtainable, arena seasons, admin) is listed and not counted. Without the tree (an older server) the feats stand in their own stock category and are left out.
local function isCounted(e)
	local c = categories and categories.byId[A.CategoryOf(e) or 0]
	if c then return c.counted end
	return not A.Has(e.flags, A.FLAG_FEAT)
end

-- What stands in a category outside every total: nobody can earn it here.
function A.Uncounted(e)
	local c = categories and categories.byId[A.CategoryOf(e) or 0]
	return c ~= nil and c ~= false and not c.counted
end

function A.Counted()
	local out = {}
	for _, e in ipairs(A.entries or {}) do
		if not A.Has(e.flags, A.FLAG_STATISTIC) and isCounted(e) then table.insert(out, e) end
	end
	return out
end

function A.DateIn(entry, view)
	if view == "C" then
		local inf = A.Info(entry.id)
		if not entry.doneHere or not inf.month then return nil, 0 end
		return string.format("%02d/%02d/%02d", inf.month, inf.day, inf.year), inf.year * 10000 + inf.month * 100 + inf.day
	end
	local first = (view == "A" or view == "H") and entry.by and entry.by[view] or view == "E" and entry.first or nil
	local text = first and J.FormatDate(first.date)
	if not text then return nil, 0 end
	return text, tonumber(date("%y%m%d", first.date)) or 0 -- own: a number to sort by, never shown
end

-----------------------------------------
-- the row above the panes

-- Achievements and Titles show the four views of core's master view ("Viewing:" in the title bar; claude/cj/core.md, Master view).
A.VIEWS = { E = true, H = true, A = true, C = true }
-- Registered at load, so the title bar's menu knows them before a sub-tab is first built. Challenges and Progression registers its own three (TofuChallenges.lua), Statistics none: it shows a column per view.
for _, key in ipairs({ "achievements", "titles" }) do J.RegisterViews(key, A.VIEWS) end


-----------------------------------------
-- the category list at the left

-- The icon of each statistics category in the sidebar, by the client's category id (Achievement_Category.dbc) or the Journal's own; one missing here gets its parent's. An achievement category's comes from the server with the tree. Every file is in the 3.3.5a client's SpellIcon.dbc.
local CATEGORY_ICONS = {
	[130] = "Achievement_Character_Human_Male", [140] = "INV_Misc_Coin_01", [145] = "INV_Potion_54", [147] = "Achievement_Reputation_01", [191] = "INV_Chest_Plate16", [141] = "Ability_DualWield", [128] = "Ability_Rogue_FeignDeath", [135] = "Ability_Hunter_BeastCall02", [136] = "Achievement_PVP_P_01", [137] = "INV_Sword_39",
	[122] = "INV_Misc_Bone_HumanSkull_01", [123] = "Achievement_Arena_2v2_7", [124] = "Achievement_BG_winWSG", [125] = "Achievement_Boss_EdwinVancleef", [126] = "INV_Misc_Map02", [127] = "Spell_Holy_Resurrection", [133] = "Achievement_Quests_Completed_08", [14807] = "Achievement_Boss_LichKing", [14821] = "Achievement_Boss_EdwinVancleef", [14822] = "Achievement_Boss_Illidan", [14823] = "INV_Trinket_Naxxramas04", [14963] = "Achievement_Dungeon_UlduarRaid_Archway_01", [15021] = "Achievement_Reputation_ArgentChampion", [15062] = "achievement_dungeon_icecrown_icecrownentrance",
	[132] = "INV_Misc_Book_08", [178] = "Trade_Fishing", [173] = "Trade_BlackSmithing", [134] = "Ability_Mount_RidingHorse", [131] = "INV_Misc_GroupLooking", [21] = "Achievement_BG_winWSG", [152] = "Achievement_Arena_2v2_7", [153] = "Achievement_BG_winAB", [154] = "INV_BannerPVP_02",
	-- the Journal's own statistics (TofuStatistics.lua)
	objectives = "INV_BannerPVP_01", bounties = "Ability_Hunter_BeastCall02", collections = "Ability_Mount_RidingHorse",
}
for id, name in pairs(CATEGORY_ICONS) do CATEGORY_ICONS[id] = "Interface\\Icons\\" .. name end

-- Core's sidebar (J.CreateRail) under the search row, or from opts.top.
function A.CreateRail(parent, onSelect, opts)
	opts = opts or {}
	return J.CreateRail(parent, onSelect, { top = opts.top or A.TOP, icons = CATEGORY_ICONS })
end

-- The Recently earned card, A.SUMMARY high; the page places it. recent:Set(list) shows the first five of list, { name, icon, who, click, tip(tooltip) }.
A.SUMMARY = 100
function A.CreateRecent(parent)
	local recent = J.CreateInset(parent)
	recent:SetHeight(A.SUMMARY)
	local title = recent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	title:SetPoint("TOPLEFT", recent, "TOPLEFT", 10, -9)
	title:SetText("Recently earned")
	local none = recent:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	none:SetPoint("CENTER", recent, "CENTER", 0, -6)
	none:SetText("Nothing earned yet.")
	local tiles = {}
	for i = 1, 5 do
		local b = CreateFrame("Button", nil, recent)
		b:SetHeight(A.SUMMARY - 36)   -- 26 above, 10 below, as at the sides
		b:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", tile = true, edgeSize = 10, tileSize = 16, insets = { left = 2, right = 2, top = 2, bottom = 2 } })
		b:SetBackdropBorderColor(0.4, 0.4, 0.4)
		b.icon = b:CreateTexture(nil, "ARTWORK")
		b.icon:SetSize(24, 24)
		b.icon:SetPoint("TOPLEFT", b, "TOPLEFT", 6, -6)
		b.name = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		b.name:SetPoint("TOPLEFT", b.icon, "BOTTOMLEFT", 0, -3)
		b.name:SetPoint("RIGHT", b, "RIGHT", -5, 0)
		b.name:SetHeight(12)
		b.name:SetJustifyH("LEFT")
		b.who = b:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
		b.who:SetPoint("TOPLEFT", b.name, "BOTTOMLEFT", 0, -1)
		b.who:SetPoint("RIGHT", b, "RIGHT", -5, 0)
		b.who:SetHeight(12)
		b.who:SetJustifyH("LEFT")
		b:SetScript("OnClick", function (self) if self.recent and self.recent.click then self.recent.click() end end)
		J.SetTooltip(b, function (tip, self) if self.recent then self.recent.tip(tip) end end)
		tiles[i] = b
	end
	recent:SetScript("OnSizeChanged", function (self, w)
		local width = math.floor(((w or self:GetWidth()) - 20 - 4 * 6) / 5)
		for i, b in ipairs(tiles) do
			b:SetWidth(width)
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", recent, "TOPLEFT", 10 + (i - 1) * (width + 6), -26)
		end
	end)
	function recent:Set(list)
		for i, b in ipairs(tiles) do
			local item = list[i]
			b.recent = item
			setShown(b, item ~= nil)
			if item then
				b.icon:SetTexture(item.icon)
				b.name:SetText(item.name)
				b.who:SetText(item.who or "")
			end
		end
		setShown(none, #list == 0)
	end
	return recent
end

-- The pane right of the category list; right: the width to leave for a detail panel.
function A.CreateStage(body, rail, right)
	local pane = J.CreateInset(body)
	pane:SetPoint("TOPLEFT", rail, "TOPRIGHT", 4, 0)
	pane:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", -(right or 0), 0)
	return pane
end

-- A stage's title row and the frame for the list under it: header (with header.name and header.count) and that frame.
function A.CreateHeader(stage)
	local header = CreateFrame("Frame", nil, stage)
	header:SetPoint("TOPLEFT", stage, "TOPLEFT", 8, -6)
	header:SetPoint("TOPRIGHT", stage, "TOPRIGHT", -8, -6)
	header:SetHeight(22)
	header.name = header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	header.name:SetPoint("LEFT", header, "LEFT", 2, 0)
	header.count = header:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	header.count:SetPoint("LEFT", header.name, "RIGHT", 8, 0)
	local host = CreateFrame("Frame", nil, stage)
	host:SetPoint("TOPLEFT", stage, "TOPLEFT", 0, -26)
	host:SetPoint("BOTTOMRIGHT", stage, "BOTTOMRIGHT", 0, 0)
	return header, host
end

-----------------------------------------
-- a list that only draws its visible items

-- kinds: { name = { make = function (parent) return frame end, fill = function (frame, item) end } }. An item's frame gets its width from the list and its height from item.height.
function A.CreateList(parent, kinds)
	local list = CreateFrame("Frame", nil, parent)
	list:SetPoint("TOPLEFT", parent, "TOPLEFT", 6, -6)
	list:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -28, 6)
	local area = J.CreateScrollArea(list)
	area:SetAllPoints(list)
	local pools = {}
	for name, k in pairs(kinds) do pools[name] = J.CreatePool(function () return k.make(area.content) end) end
	local items, tops, shownFirst, shownLast = {}, {}, 0, 0

	function list.Width()
		local w = area:GetWidth() or 0
		return w > 300 and (w - 6) or 630
	end

	local function draw(force)
		local height = area:GetHeight() or 0
		if height < 150 then height = 480 end
		local from = area:GetVerticalScroll() or 0
		local first, last = nil, 0
		for i, item in ipairs(items) do
			if tops[i] + item.height >= from and tops[i] <= from + height then
				first = first or i
				last = i
			elseif first then
				break
			end
		end
		first = first or 1
		if not force and first == shownFirst and last == shownLast then return end
		shownFirst, shownLast = first, last
		for _, pool in pairs(pools) do pool:Reset() end
		for i = first, last do
			local item = items[i]
			local f = pools[item.kind]:Get()
			f:ClearAllPoints()
			f:SetPoint("TOPLEFT", area.content, "TOPLEFT", item.indent or 0, -tops[i])
			f:SetWidth(list.Width() - (item.indent or 0))
			f:SetHeight(item.height)
			kinds[item.kind].fill(f, item)
		end
	end

	area:HookScript("OnVerticalScroll", function () draw(false) end)
	area:HookScript("OnSizeChanged", function () draw(true) end)

	function list:Set(newItems, keepScroll)
		items, tops = newItems, {}
		local y = 0
		for i, item in ipairs(items) do
			tops[i] = y
			y = y + item.height + (item.gap or 0)
		end
		if not keepScroll then area:SetVerticalScroll(0) end
		area:SetContentHeight(y + 4)
		draw(true)
	end

	-- Scrolls so that the first item test(item) accepts is at the top.
	function list:ScrollTo(test)
		for i, item in ipairs(items) do
			if test(item) then
				if i > 1 and items[i - 1].kind == "header" then i = i - 1 end -- with its heading
				local limit = math.max(0, (tops[#items] or 0) + items[#items].height + 4 - (area:GetHeight() or 0))
				area:SetVerticalScroll(math.min(tops[i], limit))
				draw(true)
				return
			end
		end
	end
	return list
end

-----------------------------------------
-- plates

local RED, GRAY, GOLD = { 0.7, 0.15, 0.05 }, { 0.5, 0.5, 0.5 }, { 1, 0.675, 0.125 }

local function texture(frame, layer, file, l, r, t, b)
	local tex = frame:CreateTexture(nil, layer)
	tex:SetTexture(ART .. file)
	if l then tex:SetTexCoord(l, r, t, b) end
	return tex
end

-- A card's or a cell's mouse: the border in color under it, its spec's tip, and its spec's click.
local function hoverable(p, color)
	p:SetScript("OnEnter", function (self)
		self:SetBackdropBorderColor(color[1], color[2], color[3])
		local spec = self.spec
		if not spec or not spec.tip then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		spec.tip(GameTooltip)
		GameTooltip:Show()
	end)
	p:SetScript("OnLeave", function (self)
		GameTooltip:Hide()
		self:Color()
	end)
	p:SetScript("OnClick", function (self) if self.spec and self.spec.click then self.spec.click() end end)
end

-- The parts of a plate: parchment, title bar, icon in its frame, shield.
local function dress(p, iconSize, shieldSize)
	p:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", tile = true, edgeSize = 16, tileSize = 16 })
	p.paper = texture(p, "BACKGROUND", "UI-Achievement-Parchment-Horizontal")
	p.paper:SetPoint("TOPLEFT", p, "TOPLEFT", 3, -3)
	p.paper:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -3, 3)
	p.bar = texture(p, "ARTWORK", "UI-Achievement-Title")
	p.bar:SetPoint("TOPLEFT", p, "TOPLEFT", 5, -5)
	p.bar:SetPoint("TOPRIGHT", p, "TOPRIGHT", -5, -5)
	p.bar:SetAlpha(0.8)

	p.iconFrame = CreateFrame("Frame", nil, p)
	p.iconFrame:SetSize(iconSize + 10, iconSize + 10)
	p.icon = p.iconFrame:CreateTexture(nil, "ARTWORK")
	p.icon:SetSize(iconSize, iconSize)
	p.icon:SetPoint("CENTER", p.iconFrame, "CENTER", 0, iconSize * 0.06)
	p.frame = p.iconFrame:CreateTexture(nil, "OVERLAY")
	p.frame:SetTexture(ART .. "UI-Achievement-IconFrame")
	p.frame:SetTexCoord(0, 0.5625, 0, 0.5625)
	p.frame:SetSize(iconSize * 1.44, iconSize * 1.44)
	p.frame:SetPoint("CENTER", p.iconFrame, "CENTER", -1, 2)

	p.shieldFrame = CreateFrame("Frame", nil, p)
	p.shieldFrame:SetSize(shieldSize, shieldSize)
	p.shield = p.shieldFrame:CreateTexture(nil, "BACKGROUND")
	p.shield:SetAllPoints(p.shieldFrame)
	p.points = p.shieldFrame:CreateFontString(nil, "OVERLAY")
	p.points:SetPoint("CENTER", p.shieldFrame, "CENTER", -shieldSize * 0.02, shieldSize * 0.06)

	p.name = p:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	p.tag = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	p.description = p:CreateFontString(nil, "OVERLAY")
	p.description:SetFontObject(AchievementDescriptionFont)
	p.description:SetJustifyV("TOP")
	p.date = p.shieldFrame:CreateFontString(nil, "OVERLAY")
	p.date:SetFontObject(AchievementDateFont)

	hoverable(p, GOLD)

	function p:Color()
		local spec = self.spec or {}
		local c = spec.selected and GOLD or spec.done and RED or GRAY
		self:SetBackdropBorderColor(c[1], c[2], c[3])
	end

	-- Full color when done, the stock gray look when not.
	function p:Saturate(done)
		self.paper:SetTexture(ART .. (done and "UI-Achievement-Parchment-Horizontal" or "UI-Achievement-Parchment-Horizontal-Desaturated"))
		if done then self.bar:SetTexCoord(0, 0.9765625, 0, 0.3125) else self.bar:SetTexCoord(0, 0.9765625, 0.34375, 0.65625) end
		local i, f = done and 1 or 0.55, done and 1 or 0.75
		self.icon:SetVertexColor(i, i, i)
		self.frame:SetVertexColor(f, f, f)
		local n = done and 1 or 0.65
		self.name:SetTextColor(n, n, n)
		self.points:SetTextColor(n, n, n)
		if done then
			self.description:SetTextColor(0, 0, 0)
			self.description:SetShadowOffset(0, 0)
		else
			self.description:SetTextColor(1, 1, 1)
			self.description:SetShadowOffset(1, -1)
		end
	end

	function p:FillCommon(spec)
		self.spec = spec
		self:Saturate(spec.done)
		self:Color()
		self.name:SetText(spec.name or "")
		self.tag:SetText(spec.tag or "")
		self.icon:SetTexture(spec.icon or QUESTION)
		local c = spec.iconCoords or { 0, 1, 0, 1 }
		self.icon:SetTexCoord(c[1], c[2], c[3], c[4])
		self.description:SetText(spec.description or "")
		local points = tonumber(spec.points) or 0
		self.shield:SetTexture(ART .. (points > 0 and "UI-Achievement-Shields" or "UI-Achievement-Shields-NoPoints"))
		if spec.done then self.shield:SetTexCoord(0, 0.5, 0, 1) else self.shield:SetTexCoord(0.5, 1, 0, 1) end
		self.points:SetText(points > 0 and points or "")
		setShown(self.shieldFrame, not spec.noShield)
		self.date:SetText(spec.date or "")
		J.SetLocked(self.iconFrame, spec.locked and not spec.done, { size = iconSize * 0.45, point = { "BOTTOMRIGHT", self.iconFrame, "BOTTOMRIGHT", -2, 4 } })
	end
end

-- The summary page's small plate, 48 high: icon, name, one line, shield or a button at the right. spec: name, description, icon, iconCoords, points, noShield, done, date, tag, locked, selected, tip(tooltip), click, button = { text, click }.
function A.CreateMini(parent)
	local p = CreateFrame("Button", nil, parent)
	dress(p, 32, 40)
	p.bar:SetHeight(20)
	p.iconFrame:SetPoint("LEFT", p, "LEFT", 9, 0)
	p.shieldFrame:SetPoint("RIGHT", p, "RIGHT", -10, 1)
	p.points:SetFontObject(GameFontHighlightSmall)
	p.name:SetPoint("TOP", p.bar, "TOP", 0, -3)
	p.name:SetWidth(330)
	p.name:SetHeight(14)
	p.tag:SetPoint("LEFT", p.bar, "LEFT", 54, 0)
	p.description:SetPoint("TOP", p, "TOP", 0, -28)
	p.description:SetHeight(12)
	p.date:SetPoint("RIGHT", p.shieldFrame, "LEFT", -6, -8)
	p.button = J.CreateButton(p, "", 70, 20)
	p.button:SetPoint("RIGHT", p, "RIGHT", -10, 0)
	p.button:SetScript("OnClick", function () if p.spec.button then p.spec.button.click() end end)

	function p:Fill(spec)
		self:FillCommon(spec)
		self.paper:SetTexCoord(0, 1, 1 - 48 / 256, 1)
		self.description:SetWidth(self:GetWidth() - 230)
		if spec.done then self.date:SetTextColor(0.2, 0.15, 0.1) else self.date:SetTextColor(0.8, 0.8, 0.8) end
		setShown(self.button, spec.button ~= nil)
		if spec.button then self.button:SetText(spec.button.text) end
	end
	return p
end

-- The Achievements list's card (claude/cj/achievements.md, Decisions): green with a light green fill when completed in the view, yellow when started, gray when not, gray with a padlock when past the stage. 62 high, 74 with a series' pips.
-- spec: name, description, icon, points, state ("done", "started", "open", "locked"), line (the text under the description: "Zhaal 11/02/26", "Brannoc 37 / 100", or the lock line), amount = { have, need } for a bar, pips = { true, "part", or false, ... }, series = { open }, tag, selected, click, tip(tooltip).
local CELL_COLORS = { done = { 0.25, 0.8, 0.25 }, started = { 1, 0.82, 0 }, open = { 0.45, 0.45, 0.45 }, locked = { 0.3, 0.3, 0.3 } }
function A.CreateCell(parent)
	local p = CreateFrame("Button", nil, parent)
	p:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", tile = true, edgeSize = 12, tileSize = 16, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
	p.fill = p:CreateTexture(nil, "BACKGROUND")
	p.fill:SetPoint("TOPLEFT", p, "TOPLEFT", 3, -3)
	p.fill:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -3, 3)
	p.fill:SetTexture(0.25, 0.8, 0.25, 0.12)
	p.iconFrame = CreateFrame("Frame", nil, p)
	p.iconFrame:SetSize(40, 40)
	p.iconFrame:SetPoint("LEFT", p, "LEFT", 6, 0)
	p.icon = p.iconFrame:CreateTexture(nil, "ARTWORK")
	p.icon:SetSize(30, 30)
	p.icon:SetPoint("CENTER", p.iconFrame, "CENTER", 0, 1)
	p.frame = texture(p.iconFrame, "OVERLAY", "UI-Achievement-IconFrame", 0, 0.5625, 0, 0.5625)
	p.frame:SetSize(43, 43)
	p.frame:SetPoint("CENTER", p.iconFrame, "CENTER", -1, 2)
	p.shieldFrame = CreateFrame("Frame", nil, p)
	p.shieldFrame:SetSize(40, 40)
	p.shieldFrame:SetPoint("RIGHT", p, "RIGHT", -6, 0)
	p.shield = p.shieldFrame:CreateTexture(nil, "BACKGROUND")
	p.shield:SetAllPoints(p.shieldFrame)
	p.points = p.shieldFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	p.points:SetPoint("CENTER", p.shieldFrame, "CENTER", -1, 2)
	p.name = p:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	p.name:SetPoint("TOPLEFT", p, "TOPLEFT", 52, -7)
	p.name:SetPoint("RIGHT", p.shieldFrame, "LEFT", -4, 0)
	p.name:SetHeight(14)
	p.name:SetJustifyH("LEFT")
	p.description = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	p.description:SetPoint("TOPLEFT", p.name, "BOTTOMLEFT", 0, -1)
	p.description:SetPoint("RIGHT", p.shieldFrame, "LEFT", -4, 0)
	p.description:SetHeight(12)
	p.description:SetJustifyH("LEFT")
	p.check = p:CreateTexture(nil, "OVERLAY")
	p.check:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
	p.check:SetSize(14, 14)
	p.line = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	p.line:SetHeight(12)
	p.line:SetJustifyH("LEFT")
	p.progress = J.CreateBar(p, 6)
	p.progress:SetTint(0.9, 0.7, 0)
	p.pips = J.CreatePool(function ()
		local dot = p:CreateTexture(nil, "OVERLAY")
		dot:SetSize(12, 5)
		return dot
	end)
	p.plus = texture(p, "OVERLAY", "UI-Achievement-PlusMinus")
	p.plus:SetSize(12, 12)

	hoverable(p, { 1, 1, 1 })

	function p:Color()
		local spec = self.spec or {}
		local c = spec.selected and { 0.4, 0.6, 1 } or CELL_COLORS[spec.state or "open"]
		self:SetBackdropBorderColor(c[1], c[2], c[3])
	end

	function p:Fill(spec)
		self.spec = spec
		local earned = spec.state == "done"
		J.SetShown(self.fill, earned)
		local locked = spec.state == "locked"
		self:Color()
		self.name:SetText(spec.name or "")
		for _, tag in ipairs({ spec.tag or "", spec.marks or "" }) do
			if tag ~= "" then self.name:SetText(self.name:GetText() .. "  " .. tag) end
		end
		self.description:SetText(spec.description or "")
		self.icon:SetTexture(spec.icon or QUESTION)
		self.icon:SetDesaturated(not earned)
		local v = earned and 1 or 0.6
		self.icon:SetVertexColor(v, v, v)
		local points = tonumber(spec.points) or 0
		self.shield:SetTexture(ART .. (points > 0 and "UI-Achievement-Shields" or "UI-Achievement-Shields-NoPoints"))
		if earned then self.shield:SetTexCoord(0, 0.5, 0, 1) else self.shield:SetTexCoord(0.5, 1, 0, 1) end -- AchievementShield_Saturate and _Desaturate
		self.points:SetText(points > 0 and points or "")
		if earned then self.name:SetTextColor(1, 1, 1) elseif locked then self.name:SetTextColor(0.5, 0.5, 0.5) else self.name:SetTextColor(0.9, 0.9, 0.9) end
		self.description:SetTextColor(locked and 0.5 or 0.8, locked and 0.5 or 0.8, locked and 0.5 or 0.8)
		J.SetLocked(self.iconFrame, locked, { size = 14, point = { "BOTTOMRIGHT", self.iconFrame, "BOTTOMRIGHT", -2, 3 } })

		local amount = not earned and not locked and spec.amount or nil
		J.SetShown(self.check, earned)
		local y = -36
		self.check:ClearAllPoints()
		self.check:SetPoint("TOPLEFT", self, "TOPLEFT", 50, y + 1)
		self.line:ClearAllPoints()
		self.line:SetPoint("TOPLEFT", self, "TOPLEFT", earned and 66 or 52, y)
		self.line:SetPoint("RIGHT", self.shieldFrame, "LEFT", -4, 0)
		self.line:SetText(spec.line or "")
		local c = spec.state == "done" and { 0.3, 1, 0.3 } or spec.state == "started" and { 1, 0.82, 0 } or locked and J.LOCK_LINE_COLOR or { 0.65, 0.65, 0.65 }
		self.line:SetTextColor(c[1], c[2], c[3])
		J.SetShown(self.progress, amount ~= nil)
		if amount then
			self.progress:ClearAllPoints()
			self.progress:SetPoint("TOPLEFT", self, "TOPLEFT", 52, y - 14)
			self.progress:SetPoint("RIGHT", self.shieldFrame, "LEFT", -8, 0)
			self.progress:SetCount(math.min(amount.have, amount.need), amount.need)
		end
		self.pips:Reset()
		for i, done in ipairs(spec.pips or {}) do
			local dot = self.pips:Get()
			dot:ClearAllPoints()
			dot:SetPoint("BOTTOMLEFT", self, "BOTTOMLEFT", 52 + (i - 1) * 15, 7)
			if done == "part" then dot:SetTexture(1, 0.82, 0, 1) elseif done then dot:SetTexture(0.25, 0.8, 0.25, 1) else dot:SetTexture(0.3, 0.3, 0.3, 0.8) end
		end
		J.SetShown(self.plus, spec.series ~= nil)
		if spec.series then
			self.plus:ClearAllPoints()
			self.plus:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", -52, 5)
			local left = earned and 0 or 0.5
			if spec.series.open then self.plus:SetTexCoord(left, left + 0.5, 0.5, 1) else self.plus:SetTexCoord(left, left + 0.5, 0, 0.5) end
		end
	end
	return p
end
A.CELL = { make = A.CreateCell, fill = function (f, item) f:Fill(item.spec) end }

-----------------------------------------
-- the detail panel at the right

A.DETAIL_WIDTH = 258

-- detail:Show(blocks, keepScroll). A block is one of:
--   { kind = "head", name, icon, done }                       icon and title
--   { kind = "text", text, color = { r, g, b }, font }        a paragraph
--   { kind = "title", text }                                  a small heading over a rule
--   { kind = "bar", have, need, text, toggle = { open, click } }   a status bar; toggle: a caret after it that opens or closes a list
--   { kind = "row", text, sub, done, check, tip, click, item } a line with a check mark; sub: a gray second line; check = false: no mark
--   { kind = "button", text, click }
-- A row: text, done, sub, tip, click, item (its tooltip on hover) with note (a line under that tooltip), and icon (in place of the check mark; check = false for neither).
function A.CreateDetail(body, top)
	local pane = J.CreateInset(body)
	pane:SetPoint("TOPRIGHT", body, "TOPRIGHT", 0, -(top or A.TOP))
	pane:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, 0)
	pane:SetWidth(A.DETAIL_WIDTH)
	local area = J.CreateScrollArea(pane)
	area:SetPoint("TOPLEFT", pane, "TOPLEFT", 9, -9)
	area:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", -28, 24)
	local content = area.content
	-- The achievement ID, gray, at the bottom right: its range tells where it comes from.
	local footer = CreateFrame("Frame", nil, pane)
	footer:SetSize(80, 14)
	footer:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", -10, 7)
	footer:EnableMouse(true)
	footer.text = footer:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	footer.text:SetPoint("RIGHT", footer, "RIGHT", 0, 0)
	footer.text:SetJustifyH("RIGHT")
	J.SetTooltip(footer, function (tip) if footer.tip then tip:AddLine(footer.tip) end end)
	local WIDTH = A.DETAIL_WIDTH - 46

	local icon = content:CreateTexture(nil, "ARTWORK")
	icon:SetSize(36, 36)
	local frame = texture(content, "OVERLAY", "UI-Achievement-IconFrame", 0, 0.5625, 0, 0.5625)
	frame:SetSize(52, 52)
	frame:SetPoint("CENTER", icon, "CENTER", -1, 0)
	local texts = J.CreatePool(function ()
		local fs = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		fs:SetJustifyH("LEFT")
		return fs
	end)
	local dividers = J.CreateDividers(content)
	local bars = J.CreatePool(function ()
		local b = J.CreateBar(content, 14, false, "Interface\\PaperDollInfoFrame\\UI-Character-Skills-Bar")
		b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		b.text:SetPoint("CENTER", b, "CENTER", 0, 0)
		return b
	end)
	local buttons = J.CreatePool(function ()
		local b = J.CreateButton(content, "", WIDTH, 22)
		b:SetScript("OnClick", function (self) if self.block.click then self.block.click() end end)
		return b
	end)
	local rows = J.CreatePool(function ()
		local b = CreateFrame("Button", nil, content)
		b.check = b:CreateTexture(nil, "ARTWORK")
		b.check:SetSize(14, 14)
		b.check:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
		b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		b.text:SetJustifyH("LEFT")
		b.sub = b:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
		b.sub:SetJustifyH("LEFT")
		b.sub:SetPoint("TOPLEFT", b.text, "BOTTOMLEFT", 0, -1)
		J.CreateHighlight(b)
		b:SetScript("OnEnter", function (self)
			local r = self.block
			if r.item then
				J.ShowItemTooltip(self, r.item)
				if r.note then GameTooltip:AddLine(r.note, 0.5, 0.85, 1, true) end
				local linked = r.opens and J.AddCollectionLine(GameTooltip, r.item)
				if r.note or linked then GameTooltip:Show() end
				return
			end
			if not r.tip then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(r.text, 1, 0.82, 0, 1, true)
			GameTooltip:AddLine(r.tip, 1, 1, 1, true)
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", function () GameTooltip:Hide() end)
		b:SetScript("OnClick", function (self) if self.block.click then self.block.click() end end)
		return b
	end)

	local toggles = J.CreatePool(function ()
		local b = CreateFrame("Button", nil, content)
		b:SetSize(16, 16)
		b.arrow = b:CreateTexture(nil, "ARTWORK")
		b.arrow:SetAllPoints(b)
		b:SetScript("OnClick", function (self) if self.block.toggle.click then self.block.toggle.click() end end)
		J.SetTooltip(b, function (tip, self) tip:AddLine(self.block.toggle.open and "Hide what counts" or "Show everything that counts") end)
		return b
	end)
	local detail = { pane = pane }
	function detail:SetFooter(text, tip)
		footer.text:SetText(text or "")
		footer.tip = tip
	end
	function detail:Show(blocks, keepScroll)
		for _, pool in ipairs({ texts, dividers, bars, buttons, rows, toggles }) do pool:Reset() end
		icon:Hide()
		frame:Hide()
		local y = 0
		local function place(f, x)
			f:ClearAllPoints()
			f:SetPoint("TOPLEFT", content, "TOPLEFT", x or 0, -y)
		end
		for _, b in ipairs(blocks) do
			if b.kind == "head" then
				y = y + 6
				place(icon, 6)
				icon:SetTexture(b.icon or QUESTION)
				local v = b.done and 1 or 0.6
				icon:SetVertexColor(v, v, v)
				icon:Show()
				frame:Show()
				local fs = texts:Get()
				place(fs, 56)
				fs:SetFontObject(GameFontNormal)
				fs:SetTextColor(1, 0.82, 0)
				fs:SetWidth(WIDTH - 56)
				fs:SetText(b.name)
				y = y + math.max(44, fs:GetStringHeight() + 8)
			elseif b.kind == "text" then
				local fs = texts:Get()
				place(fs)
				fs:SetFontObject(b.font or GameFontHighlightSmall)
				local c = b.color or { 1, 1, 1 }
				fs:SetTextColor(c[1], c[2], c[3])
				fs:SetWidth(WIDTH)
				fs:SetText(b.text)
				y = y + fs:GetStringHeight() + 6
			elseif b.kind == "title" then
				y = dividers:Put(b.text, y, WIDTH)
			elseif b.kind == "bar" then
				local f = bars:Get()
				place(f)
				f:SetWidth(b.toggle and WIDTH - 20 or WIDTH)
				if b.toggle then
					local arrow = toggles:Get()
					arrow.block = b
					arrow:ClearAllPoints()
					arrow:SetPoint("LEFT", f, "RIGHT", 3, 0)
					J.SetCaret(arrow.arrow, b.toggle.open)
				end
				f:SetCount(b.have, b.need)
				f.text:SetText(b.text)
				y = y + 20
			elseif b.kind == "button" then
				local f = buttons:Get()
				f.block = b
				place(f)
				f:SetText(b.text)
				y = y + 28
			elseif b.kind == "row" then
				local f = rows:Get()
				f.block = b
				place(f)
				local x = b.icon and 20 or b.check == false and 0 or 18
				f:SetWidth(WIDTH)
				f.text:ClearAllPoints()
				f.text:SetPoint("TOPLEFT", f, "TOPLEFT", x, -1)
				f.text:SetWidth(WIDTH - x)
				f.text:SetText(b.text)
				if b.done then f.text:SetTextColor(0.4, 1, 0.4) else f.text:SetTextColor(0.85, 0.85, 0.85) end
				setShown(f.check, x > 0)
				f.check:SetTexture(b.icon or b.done and "Interface\\RaidFrame\\ReadyCheck-Ready" or "Interface\\Buttons\\UI-CheckBox-Up")
				f.check:SetSize(b.icon and 16 or 14, b.icon and 16 or 14)
				if b.icon then f.check:SetTexCoord(0.07, 0.93, 0.07, 0.93) else f.check:SetTexCoord(0, 1, 0, 1) end
				f.sub:SetWidth(WIDTH - x)
				f.sub:SetText(b.sub or "")
				local h = f.text:GetStringHeight() + ((b.sub or "") ~= "" and (f.sub:GetStringHeight() + 1) or 0) + 4
				h = math.max(b.icon and 19 or 16, h)
				f:SetHeight(h)
				y = y + h
			end
		end
		area:SetContentHeight(y + 6)
		if not keepScroll then area:ScrollToTop() end
	end
	return detail
end

A.MINI = { make = A.CreateMini, fill = function (f, item) f:Fill(item.spec) end }

-- A heading in the stock statistics style.
A.HEADER = {
	make = function (parent)
		local f = CreateFrame("Frame", nil, parent)
		local file = "UI-Achievement-Stat-Buttons"
		local left = texture(f, "BACKGROUND", file, 0, 0.08984375, 0, 0.1796875)
		left:SetSize(23, 23)
		left:SetPoint("LEFT", f, "LEFT", 0, 0)
		local right = texture(f, "BACKGROUND", file, 0.91015625, 1, 0, 0.1796875)
		right:SetSize(23, 23)
		right:SetPoint("RIGHT", f, "RIGHT", 0, 0)
		local middle = texture(f, "BACKGROUND", file, 0.08984375, 0.91015625, 0, 0.1796875)
		middle:SetHeight(23)
		middle:SetPoint("LEFT", left, "RIGHT", 0, 0)
		middle:SetPoint("RIGHT", right, "LEFT", 0, 0)
		f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
		f.title:SetPoint("CENTER", f, "CENTER", 0, 0)
		return f
	end,
	fill = function (f, item) f.title:SetText(item.text) end,
}

-- Plain centered text.
A.NOTE = {
	make = function (parent)
		local f = CreateFrame("Frame", nil, parent)
		f.text = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		f.text:SetPoint("TOPLEFT", f, "TOPLEFT", 40, -8)
		f.text:SetPoint("RIGHT", f, "RIGHT", -40, 0)
		return f
	end,
	fill = function (f, item) f.text:SetText(item.text) end,
}

-- The summary page's status bars, two to a row. item.bars: { { text, done, total, right, click, tip } }, one or two.
local function createStatusBar(parent)
	local bar = J.CreateBar(parent, 19, false, "Interface\\PaperDollInfoFrame\\UI-Character-Skills-Bar")
	local top = CreateFrame("Button", nil, bar)
	top:SetAllPoints(bar)
	local left = texture(top, "BORDER", "UI-Achievement-Header", 0.423828125, 0.486, 0.56640625, 0.75)
	left:SetSize(32, 48)
	left:SetPoint("LEFT", top, "LEFT", -15, 2)
	local right = texture(top, "BORDER", "UI-Achievement-Header", 0.486, 0.423828125, 0.56640625, 0.75)
	right:SetSize(32, 48)
	right:SetPoint("RIGHT", top, "RIGHT", 15, 2)
	local middle = texture(top, "BORDER", "UI-Achievement-Header", 0.889224609375, 0.486, 0.56640625, 0.75)
	middle:SetPoint("TOPLEFT", left, "TOPRIGHT", 0, 0)
	middle:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT", 0, 0)
	bar.text = top:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	bar.text:SetPoint("LEFT", top, "LEFT", 8, 1)
	bar.right = top:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	bar.right:SetPoint("RIGHT", top, "RIGHT", -8, 1)
	top:SetScript("OnClick", function () if bar.data and bar.data.click then bar.data.click() end end)
	J.SetTooltip(top, function (tip)
		if not bar.data or not bar.data.tip then return end
		tip:AddLine(bar.data.text)
		tip:AddLine(bar.data.tip, 1, 1, 1, true)
	end)
	function bar:Fill(data)
		self.data = data
		self:SetCount(data.done, data.total)
		self.text:SetText(data.text)
		self.right:SetText(data.right or J.Count(data.done, data.total))
	end
	return bar
end

A.BARS = {
	make = function (parent)
		local f = CreateFrame("Frame", nil, parent)
		f[1], f[2] = createStatusBar(f), createStatusBar(f)
		return f
	end,
	fill = function (f, item)
		local n = #item.bars
		local width = f:GetWidth()
		for i = 1, 2 do
			local bar = f[i]
			setShown(bar, item.bars[i] ~= nil)
			if item.bars[i] then
				local w = n == 1 and not item.half and (width - 24) or (width - 48) / 2
				bar:ClearAllPoints()
				bar:SetPoint("LEFT", f, "LEFT", 12 + (i - 1) * (w + 24), 0)
				bar:SetWidth(w)
				bar:Fill(item.bars[i])
			end
		end
	end,
}

-- Bars two to a row, as list items.
function A.BarItems(bars, single)
	local out = {}
	if single then
		for _, b in ipairs(bars) do table.insert(out, { kind = "bars", height = 32, bars = { b } }) end
		return out
	end
	for i = 1, #bars, 2 do table.insert(out, { kind = "bars", height = 32, bars = { bars[i], bars[i + 1] }, half = true }) end
	return out
end

-- The bars of a category that has nothing of its own (J.CategoryPage), one to a row; a click opens the subcategory.
function A.CategoryBars(children, choose, view)
	local bars = {}
	for _, c in ipairs(children) do table.insert(bars, { text = c.name, done = c.done, total = c.total, right = A.CountText(c.branch, view), tip = c.tip, click = function () J.Step(choose, c.id) end }) end
	return A.BarItems(bars, true)
end

-----------------------------------------
-- the client's category tree for achievements or statistics

-- Returns the top categories, each { id, name, children, list }, with the entries test(entry) accepts in the client's own order.
function A.Tree(stats, test)
	local ok, ids = pcall(stats and GetStatisticsCategoryList or GetCategoryList)
	ids = ok and ids or {}
	local byId, top = {}, {}
	for _, cid in ipairs(ids) do
		local okc, name, parent = pcall(GetCategoryInfo, cid)
		byId[cid] = { id = cid, name = okc and name or ("Category " .. cid), parent = okc and parent or -1, children = {}, list = {} }
	end
	for _, cid in ipairs(ids) do
		local c = byId[cid]
		local parent = c.parent and c.parent > 0 and byId[c.parent]
		table.insert(parent and parent.children or top, c)
	end
	local other = { id = "other", name = "Other", icon = "Interface\\Icons\\INV_Misc_Bag_08", children = {}, list = {} }
	for _, e in ipairs(A.entries or {}) do
		if A.Has(e.flags, A.FLAG_STATISTIC) == stats and test(e) then
			table.insert((byId[A.Info(e.id).category or 0] or other).list, e)
		end
	end
	if #other.list > 0 then
		byId.other = other
		table.insert(top, other)
	end
	for _, c in pairs(byId) do
		local order = {}
		local okn, n = pcall(GetCategoryNumAchievements, c.id)
		for i = 1, (okn and n or 0) do
			local oki, id = pcall(GetAchievementInfo, c.id, i)
			if oki and id and not order[id] then order[id] = i end
		end
		table.sort(c.list, function (a, b)
			local x, y = order[a.id] or 100000 + a.id, order[b.id] or 100000 + b.id
			return x < y
		end)
	end
	return top, byId
end

-- Every Realm First's hover says so, on Achievements and Titles.
-- What an achievement is besides its text: the marks after its name on a card, and the notes of its hover and its detail.
A.FEAT_COLOR = { 0.9, 0.7, 0.35 }
A.PROGRESSION_COLOR = { 0.76, 0.6, 1 } -- the violet of everything that goes away at a later progression stage, as on Quests
A.SHARED_COLOR = { 0.35, 0.85, 0.85 }
A.FEAT_NOTE = "Feat of Strength: it gives no achievement points."
A.SHARED_NOTE = "Shared by your characters: more than one of them can work on this, and what they do is added up."
A.WAR_NOTE = "Shared by your characters of the same faction: more than one of them can work on this, and what they do is added up. Horde and Alliance each earn it by themselves."

-- What an achievement that several characters can work on says about it, or nil.
function A.SharedNote(e)
	return A.Has(e.flags, A.FLAG_SHARED_WORK) and (A.Has(e.flags, A.FLAG_PVP) and A.WAR_NOTE or A.SHARED_NOTE) or nil
end

function A.Marks(e)
	local marks = {}
	if A.Has(e.flags, A.FLAG_FEAT) then table.insert(marks, "|cffe6b359Feat|r") end
	if (e.gone or 0) > 0 then table.insert(marks, "|cffc299ffProgression|r") end
	return table.concat(marks, "  ")
end

-- Achievements whose stage limit is on one part only; the rest can be done at any later stage.
local GONE_PART = {
	[9391] = "Lord Kazzak must be killed",
	[60388] = "Lord Kazzak, for Memories of Fel, Frost and Fire, must be killed",
}

function A.GoneNote(e)
	if (e.gone or 0) > 0 and GONE_PART[e.id] then
		return "Progression: only a Progression character can earn this. " .. GONE_PART[e.id] .. " before stage " .. e.gone .. "/18; the rest can be done later."
	end
	return (e.gone or 0) > 0 and "Progression: only a Progression character can earn this, and only before stage " .. e.gone .. "/18." or nil
end

-- The notes of a hover, after everything else. One character must complete an achievement unless it says otherwise, so only the shared ones say something, in a paragraph of its own: it is no part of what the achievement asks for.
function A.AddNotes(tip, e)
	local function line(text, c) tip:AddLine(text, c[1], c[2], c[3], true) end
	if A.Has(e.flags, A.FLAG_FEAT) then line(A.FEAT_NOTE, A.FEAT_COLOR) end
	if A.GoneNote(e) then line(A.GoneNote(e), A.PROGRESSION_COLOR) end
	for _, text in ipairs(A.SpecialNotes(e.id) or {}) do line(text, A.NOTE_COLOR) end
	if A.SharedNote(e) then
		tip:AddLine(" ")
		line(A.SharedNote(e), A.SHARED_COLOR)
	end
end

A.NOTE_COLOR = { 0.7, 0.7, 0.7 }
A.REALM_FIRST_NOTE = "Every character that is fast enough earns it, not only the first on the realm, so that early players have no advantage."

-- The place of every achievement in the client's own order: its categories' as listed, and within one the client's.
local function orderOf(id)
	if not clientOrder then
		clientOrder = {}
		local ok, ids = pcall(GetCategoryList)
		local n = 0
		for _, cid in ipairs(ok and ids or {}) do
			local okn, count = pcall(GetCategoryNumAchievements, cid)
			for i = 1, (okn and count or 0) do
				local oki, a = pcall(GetAchievementInfo, cid, i)
				if oki and a and not clientOrder[a] then
					n = n + 1
					clientOrder[a] = n
				end
			end
		end
	end
	return clientOrder[id] or 100000 + id
end

function A.AchievementTree(view, keep)
	local top
	if categories then
		local byId = {}
		top = {}
		for _, c in ipairs(categories.list) do
			byId[c.id] = { id = c.id, name = c.name, icon = c.icon, tip = c.tip, children = {}, list = {} }
			table.insert(byId[c.parent] and byId[c.parent].children or top, byId[c.id])
		end
		local lost = { id = "lost", name = "Uncategorized", icon = "Interface\\Icons\\INV_Misc_QuestionMark", children = {}, list = {} } -- the client has no row of it, and the tree no place
		table.insert(top, lost)
		for _, e in ipairs(A.entries or {}) do
			if not A.Has(e.flags, A.FLAG_STATISTIC) then table.insert((byId[A.CategoryOf(e) or 0] or lost).list, e) end
		end
		local function sort(list)
			for _, c in ipairs(list) do
				table.sort(c.list, function (a, b) return orderOf(a.id) < orderOf(b.id) end)
				sort(c.children)
			end
		end
		sort(top)
	else
		top = A.Tree(false, function () return true end)
	end
	return J.BuildCategories(top, {
		keep = function (e) return select(2, J.CountIn(e, view)) > 0 and (not keep or keep(e)) end,
		count = function (list) return A.Count(list, view) end,
		unit = function (e) return e.twin and math.min(e.id, e.twin.id) or e.id end,
	})
end

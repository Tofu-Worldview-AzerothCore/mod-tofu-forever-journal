-- Tofu Worldview fork: the PvP top tab's shared code (PvP silo; build 1, 2026-12-20). Server prefix PVP (src/JournalTofuPvp.cpp and JournalTofuPvpProgress.cpp).
--
-- The PvP top tab has seven sub-tabs, each a file of its own: Honor Rank (TofuPvpRank.lua, key pvp), Battlegrounds (TofuPvpBattlegrounds.lua, pvpbg), Arena (TofuPvpArena.lua, pvparena), Objectives (TofuPvpWorld.lua, pvpworld), Bounties (TofuPvpBounty.lua, pvpbounty), Combat (TofuPvpCombat.lua, pvpcombat), and Cities (TofuPvpBosses.lua, pvpbosses). This file holds what they share, as Journal.Pvp (J.Pvp):
--   the faction view: core's master view (the button at the left of the title bar, J.MasterView) picks which faction's account records every sub-tab shows (P.View, P.SetView). Which views a sub-tab has: J.RegisterViews below and in its own file. Horde and Alliance never mix.
--   Sync: each sub-tab with achievements has a Sync row at its top (core's J.CreateSyncBar) drawn by P.CreateSyncRow, with its own Sync (P.SyncTab, or Honor Rank's P.SyncRank) and Auto-sync (P.LoadAutoSync, PVPU), both grayed out while the other faction is shown. A sub-tab calls P.OnShow(key) and P.OnHide(key).
--   completion: PVPC gives every sub-tab's done/total for both factions; each sub-tab's label shows the viewed faction's count, both factions' on the account view (J.ReportProgress), and the window title both factions' average of the sub-tabs' percentages.
--   the data requests (PVP, PVPK, PVPA, PVPM, PVPB, PVPS, PVPU, PVPY, PVPG, PVPL, PVPV, and Arena's PVPQ, PVPT), a page layout helper (P.Page), achievement boxes (pg:AchBox, on core's J.CreateAchievementBox), mark chips (P.MarkCounts), the tab's icons (P.ICON, P.Icon), and the Buffian tooltip lines.

local J = Journal
local P = {}
J.Pvp = P

-- The race, class, and faction names and icons are core's (Widgets.lua).
P.CLASS_FILE, P.RACE_FACTION, P.RACE_ICON, P.RACE_NAME = J.CLASS_FILE, J.RACE_FACTION, J.RACE_ICON, J.RACE_NAME
P.COLOR, P.NAME = J.FACTION_COLOR, J.FACTION_NAME
P.ClassIcon, P.RaceIcon, P.ClassName, P.ClassColored = J.ClassIcon, J.RaceIcon, J.ClassName, J.ClassColored

function P.n(v) return tonumber(v) or 0 end
local n = P.n

-- The lock line every Journal tab uses, in red.
function P.LockText(era) return "|cffff5555" .. J.LockLine(era) .. "|r" end

function P.FactionText(letter)
	if not P.COLOR[letter] then return "Neutral" end
	return J.FactionText(letter)
end

P.Date = J.FormatDate

-- A click that opens Currencies (TofuCurrencies.lua) on an item: a mark, a token, J.HONOR, or J.ARENA.
function P.OpenCurrency(item)
	return function () J.OpenCurrency(item) end
end
P.CURRENCY_TIP = "View in Currencies."

-----------------------------------------
-- the faction view

-- The factions a sub-tab's boxes show: both on the account view.
function P.FactionsShown(key)
	local v = P.BoxView(key)
	return v == "E" and { "H", "A" } or { v }
end

function P.Own()
	return UnitFactionGroup and UnitFactionGroup("player") == "Horde" and "H" or "A"
end

-- The faction the PvP sub-tabs show: the master view's, or the player's own when the master view is Account or Character.
function P.View()
	local v = J.MasterView and J.MasterView()
	if v == "A" or v == "H" then return v end
	return P.Own()
end

-- Honor Rank's view: E (the account), A, or H (core's J.ViewFor; it registers no Character view).
function P.RankView()
	local v = J.ViewFor and J.ViewFor("pvp")
	if v == "E" or v == "A" or v == "H" then return v end
	return P.Own()
end

-----------------------------------------
-- What the server answered, kept between openings, so that a page already seen draws at once (Chris, 2026-12-26). An answer is asked for again when a page wants it and it is older than FRESH seconds, or when something happened that changes it (P.Stale); until the new one is in, the old one stands.
--
-- An answer's name is a kind of P.ASK, with what it is asked for after a colon: "pvp", "figures", "rank:E", "marks:H", "boxes:A", "bounty:H", "bosses:A", "arena".

local FRESH = 30
P.ASK = {}                    -- [kind] = fn(what, got): asks the server and calls got(answer), or got(nil) when it refused
local kept, asked = {}, {}    -- [name] = { value, at, stale }; [name] = those waiting for one on its way, with stale

-- Whether two answers say the same; at is only when they came.
local function same(a, b)
	if a == b then return true end
	if type(a) ~= "table" or type(b) ~= "table" then return false end
	for k, v in pairs(a) do if k ~= "at" and not same(v, b[k]) then return false end end
	for k in pairs(b) do if k ~= "at" and a[k] == nil then return false end end
	return true
end

-- The answer kept, however old, or nil.
function P.Held(name) return kept[name] and kept[name].value end

-- done(answer, new), at once while the one kept is fresh: new says that it differs from the one kept before. done(nil) when the server refused; what was kept stays.
function P.Get(name, done)
	local k, now = kept[name], GetTime()
	if k and not k.stale and now - k.at < FRESH then done(k.value, false) return end
	if asked[name] then table.insert(asked[name], done) return end
	local mine = { done }
	asked[name] = mine
	if k then k.stale = nil end
	local kind, what = name:match("^(%a+):?(%a*)$")
	P.ASK[kind](what, function (value)
		asked[name] = nil
		local old, new = kept[name], false
		if value then
			new = not (old and same(old.value, value))
			if not new then
				old.value.at = value.at
				value = old.value
			end
			kept[name] = { value = value, at = J.Now(), stale = mine.stale }
		elseif old then
			old.stale = true
		end
		for _, fn in ipairs(mine) do fn(value, new) end
	end)
end

-- Something changed these kinds of answers, all of them without a kind: the next page that wants one asks again. One on its way may have been read before the change, so it doesn't count as fresh either.
function P.Stale(...)
	local kinds = {}
	for _, kind in ipairs({ ... }) do kinds[kind] = true end
	for _, list in ipairs({ kept, asked }) do
		for name, x in pairs(list) do
			if not next(kinds) or kinds[name:match("^%a+")] then x.stale = true end
		end
	end
end

do
	local CHANGES = {
		PLAYER_ENTERING_WORLD = {}, -- a battleground or an arena game may have ended, and time has passed
		CHAT_MSG_COMBAT_HONOR_GAIN = { "pvp", "figures", "rank", "bounty", "bosses", "boxes" }, PLAYER_PVP_KILLS_CHANGED = { "pvp", "figures", "rank", "bounty", "bosses", "boxes" },
		PLAYER_DEAD = { "figures", "bounty" }, DUEL_FINISHED = { "figures" }, CURRENCY_DISPLAY_UPDATE = { "pvp", "marks" }, ARENA_TEAM_UPDATE = { "pvp", "arena" },
	}
	local f = CreateFrame("Frame")
	for event in pairs(CHANGES) do f:RegisterEvent(event) end
	f:SetScript("OnEvent", function (_, event) if CHANGES[event] then P.Stale(unpack(CHANGES[event])) end end)
	J.On("CACHE_RESET", function () P.Stale() end)
end

-- The seconds left now of a time in the answer "pvp", counted from when it came in.
function P.Left(data, seconds)
	return math.max(0, seconds - (GetTime() - (data.at or GetTime())))
end

P.ASK.pvp = function (_, done)
	J.Request("PVP", nil, function (result)
		if not result then done(nil) return end
		local out = { at = J.Now(), team = tostring(result.meta[2] or "A"), teams = {}, bySlot = {}, battlegrounds = {}, zones = {}, currencies = {}, callToArms = {}, maxGroup = {}, minLevel = {}, arena = { locked = false, era = 0, minLevel = 0, ratedLevel = 0, skirmishHonor = false } }
		for _, r in ipairs(result.rows) do
			local kind = r[1]
			if kind == "S" then
				out.honor, out.honorCap, out.arenaPoints, out.arenaCap = n(r[2]), n(r[3]), n(r[4]), n(r[5])
				out.kills, out.today, out.yesterday, out.season = n(r[6]), n(r[7]), n(r[8]), n(r[9])
				-- Rate.Honor, which the game's reward amounts leave out (1 from a server before forever-journal's battleground descriptions commit)
				out.honorRate = r[10] and n(r[10]) / 100 or 1
			elseif kind == "W" then
				out.wg = { loaded = n(r[2]) == 1, defender = tostring(r[3] or "N"), war = n(r[4]) == 1, seconds = n(r[5]), locked = n(r[6]) == 1, era = n(r[7]),
					-- joining it from here (not from an older server): the least level, and whether this character is in the battle or the queue
					minLevel = n(r[8]), canJoin = n(r[9]) == 1, inBattle = n(r[10]) == 1, queued = n(r[11]) == 1 }
			elseif kind == "T" then
				local t = { slot = n(r[2]), size = n(r[3]), rating = n(r[4]), weekGames = n(r[5]), weekWins = n(r[6]), seasonGames = n(r[7]), seasonWins = n(r[8]), rank = n(r[9]), name = J.Unescape(tostring(r[10] or "-")), members = {} }
				table.insert(out.teams, t)
				out.bySlot[t.slot] = t
			elseif kind == "M" then
				local t = out.bySlot[n(r[2])]
				if t then table.insert(t.members, { class = n(r[3]), rating = n(r[4]), seasonGames = n(r[5]), seasonWins = n(r[6]), weekGames = n(r[7]), online = n(r[8]) == 1, name = J.Unescape(tostring(r[9] or "-")) }) end
			elseif kind == "B" then
				table.insert(out.battlegrounds, { type = n(r[2]), map = n(r[3]), minLevel = n(r[4]), maxLevel = n(r[5]), played = n(r[6]), won = n(r[7]), locked = n(r[8]) == 1, era = n(r[9]), name = J.Unescape(tostring(r[10] or "-")) })
			elseif kind == "A" then
				-- the least level to queue, the level a team can be made at, and whether skirmish kills pay honor (0 and false from an older server)
				out.arena = { locked = n(r[2]) == 1, era = n(r[3]), minLevel = n(r[4]), ratedLevel = n(r[5]), skirmishHonor = n(r[6]) == 1 }
			elseif kind == "Z" then
				table.insert(out.zones, { key = tostring(r[2] or ""), zone = n(r[3]), loaded = n(r[4]) == 1, locked = n(r[5]) == 1, era = n(r[6]), name = J.Unescape(tostring(r[7] or "-")),
					-- who holds it, each faction's part, and the whole (nil from an older server; HolderOf in JournalTofuPvp.cpp says what the parts are)
					holder = r[8] and { team = tostring(r[8]), H = n(r[9]), A = n(r[10]), of = n(r[11]) } or nil })
			elseif kind == "G" then
				out.gurubashi = { valid = n(r[2]) == 1, running = n(r[3]) == 1, seconds = n(r[4]), chests = n(r[5]), locked = n(r[6]) == 1, era = n(r[7]) }
			elseif kind == "V" then
				local name = J.Unescape(tostring(r[5] or "-")):gsub("^Call to Arms:%s*", ""):gsub("!$", "")
				table.insert(out.callToArms, { id = n(r[2]), active = n(r[3]) == 1, seconds = n(r[4]), name = name, lasts = n(r[6]) })
			elseif kind == "Q" then
				out.maxGroup[n(r[2])], out.minLevel[n(r[2])] = n(r[3]), n(r[4])
			elseif kind == "C" then
				table.insert(out.currencies, { item = n(r[2]), count = n(r[3]), group = tostring(r[4] or ""), name = J.Unescape(tostring(r[5] or "-")) })
			end
		end
		done(out)
	end)
end

-- Honor Rank for a view (PVPK, view E, A, or H): the rank (a faction's; on E the higher of the two), both factions' ranks and kills, the view's sums, the 14 ranks with the ranked faction's titles and rank achievements, Buffian's unlocks and item ranks, and the view's characters.
P.rankCache = { items = {}, ranks = {} }

P.ASK.rank = function (view, done)
	J.Request("PVPK", { view }, function (result)
		if not result then done(nil) return end
		local team = tostring(result.meta[2] or "A")
		local out = { view = view, team = team, ranks = {}, unlocks = {}, items = {}, characters = {} }
		for _, r in ipairs(result.rows) do
			local kind = r[1]
			if kind == "K" then
				out.on, out.rank, out.kills, out.honor = n(r[2]) == 1, n(r[3]), n(r[4]), n(r[5])
				out.ownKills, out.ownHonor, out.honorCap = n(r[6]), n(r[7]), n(r[8])
				out.todayKills, out.todayHonor, out.yesterdayKills, out.yesterdayHonor = n(r[9]), n(r[10]), n(r[11]), n(r[12])
				out.held, out.auto, out.hasUnlocks = n(r[13]), n(r[14]) == 1, n(r[15]) == 1
				-- both factions' ranks and kills, and the faction the titles are (the view's; on the account view the player's own) (an older server sends only the viewed faction's)
				if r[20] ~= nil then
					out.factions = { H = { rank = n(r[16]), kills = n(r[17]) }, A = { rank = n(r[18]), kills = n(r[19]) } }
					out.rankTeam = tostring(r[20])
				end
			elseif kind == "R" then
				out.ranks[n(r[2])] = { rank = n(r[2]), need = n(r[3]), title = n(r[4]), name = J.Unescape(tostring(r[5] or "-")), achievement = n(r[6]), otherName = r[7] and J.Unescape(tostring(r[7])) or nil, otherAchievement = n(r[8]),
					-- what the rank's achievement mails, and the other faction's (nil: nothing, or an older server)
					reward = n(r[9]) > 0 and { item = n(r[9]), quality = n(r[10]), name = J.Unescape(tostring(r[11] or "-")) } or nil,
					otherReward = n(r[12]) > 0 and { item = n(r[12]), quality = n(r[13]), name = J.Unescape(tostring(r[14] or "-")) } or nil }
			elseif kind == "U" then
				out.unlocks[n(r[2])] = J.Unescape(tostring(r[3] or "-"))
			elseif kind == "I" then
				out.items[n(r[2])] = n(r[3])
			elseif kind == "P" then
				local f = tostring(r[10] or team)
				table.insert(out.characters, { guid = n(r[2]), level = n(r[3]), class = n(r[4]), kills = n(r[5]), honor = n(r[6]), own = n(r[7]), me = n(r[8]) == 1, name = J.Unescape(tostring(r[9] or "-")), team = (f == "H" or f == "A") and f or "A", race = n(r[11]), gender = n(r[12]) })
			end
		end
		if out.rank == nil then done(nil) return end
		if not out.rankTeam then
			out.rankTeam = (team == "H" or team == "A") and team or P.Own()
			out.factions = { [out.rankTeam] = { rank = out.rank, kills = out.kills } }
		end
		P.rankCache.items = out.items
		if out.rankTeam == P.Own() then P.rankCache.ranks = out.ranks end
		done(out)
	end)
end

-- Rank Sync (grant: the own faction's rank titles now) and the Auto-sync setting (auto true or false; nil leaves it). done(granted, held, auto, achievements copied) or done(nil).
function P.SyncRank(grant, auto, done)
	local autoField = auto == nil and "-" or (auto and "1" or "0")
	J.Request("PVPS", { grant and "1" or "0", autoField }, function (result)
		if not result then done(nil) return end
		if grant then P.Stale("rank", "boxes") end
		done(n(result.meta[1]), n(result.meta[2]), n(result.meta[3]) == 1, n(result.meta[4]), n(result.meta[5]), n(result.meta[6]) == 1)
	end)
end

-- The counts the Journal keeps because the game has none, by their key in P.Figure (Figure in JournalTofuPvpFigures.h); the battleground ones by battleground type, the arena ones by team size.
P.OWN = { FACTION_DEATHS = "J1", HONOR_EARNED = "J2", WORKSHOPS = "J3", TOWERS = "J4", WORLD_BLOWS = "J5", PET_DEATHS = "J6", NPC_KILLS = "J8", NPC_DEATHS = "J9" }
function P.OwnBattlegroundBlows(battleground) return "J" .. (100 + battleground) end
function P.OwnBattlegroundDeaths(battleground) return "J" .. (400 + battleground) end
function P.OwnArenaBlows(size) return "J" .. (200 + size) end
function P.OwnArenaKills(size) return "J" .. (300 + size) end

-- The tab's figures (PVPG): stats[<statistic id, or a key of P.OWN>] = { C, H, A } and duelHonor = { C, H, A }, for this character and for each faction's characters added up. done(figures) or done(nil).
P.ASK.figures = function (_, done)
	J.Request("PVPG", nil, function (result)
		if not result then done(nil) return end
		local out = { stats = {}, duelHonor = { C = 0, H = 0, A = 0 }, honor = 0, honorCap = 0 }
		for _, r in ipairs(result.rows) do
			if r[1] == "S" then
				out.stats[n(r[2])] = { C = n(r[3]), H = n(r[4]), A = n(r[5]) }
			elseif r[1] == "J" then
				out.stats["J" .. n(r[2])] = { C = n(r[3]), H = n(r[4]), A = n(r[5]) }
			elseif r[1] == "P" then
				out.stats[tostring(r[2] or "")] = { C = n(r[3]), H = n(r[4]), A = n(r[5]) }
			elseif r[1] == "H" then
				out.honor, out.honorCap = n(r[2]), n(r[3])
			elseif r[1] == "D" then
				out.duelHonor = { C = n(r[2]), H = n(r[3]), A = n(r[4]) }
			end
		end
		done(out)
	end)
end

-- The hover line of every figure of today and yesterday: the core counts its honor days in UTC.
P.DAY_LINE = "A new day starts at midnight UTC: 7 PM Eastern, 8 PM in summer."

-- Enemy faction kills (once PvP kills) and honor by day (P rows): keys of P.Figure. They are honorable kills and every other kill of the enemy faction, NPCs too (JournalTofuPvpFigures.cpp).
P.PVP = { ALL = "all", PLAYERS = "players", TODAY = "today", YESTERDAY = "yesterday", HONOR_TODAY = "honor-today", HONOR_YESTERDAY = "honor-yesterday" }

-- Every vendor that takes honor (kind H) or arena points (P), or every Arena Organizer (O) (PVPV): { { entry, goods, locked, stage, zone, name, title, faction, why, talk, ends, reason }, ... }, by zone and name (J.VendorRow's fields; why, talk, and reason as CoreVendorGoods.lua has them). done(list) or done(nil).
function P.LoadVendors(kind, done)
	J.Request("PVPV", { kind }, function (result)
		if not result then done(nil) return end
		local out = {}
		for _, r in ipairs(result.rows) do
			if r[1] == "V" then
				local title = J.Unescape(tostring(r[8] or "-"))
				local zone = J.Unescape(tostring(r[6] or "-"))
				table.insert(out, { entry = n(r[2]), goods = n(r[3]), locked = n(r[4]) == 1, stage = n(r[5]), era = n(r[5]), zone = zone ~= "-" and zone or "", name = J.Unescape(tostring(r[7] or "-")), title = title ~= "-" and title or "",
					why = n(r[9]), faction = n(r[10]) == 1 and "A" or n(r[10]) == 2 and "H" or nil, talk = tonumber(r[11]) ~= 0, ends = n(r[12]), reason = tostring(r[13] or "-") })
			end
		end
		done(out)
	end)
end

-- A figure in a view (E both factions added, H, A, or C): id a statistic's, a key of P.OWN or P.PVP, or "duelHonor". 0 when the server sent none.
function P.Figure(figures, id, view)
	local f = figures and (id == "duelHonor" and figures.duelHonor or figures.stats[id])
	if not f then return 0 end
	if view == "E" then return f.H + f.A end
	return f[view] or 0
end

-- Joins the arena queue (PVPQ): size 2, 3, or 5; mode S a skirmish alone, G a skirmish with the group, R a rated game. done(result): "ok" or the server's reason; done(nil) without an answer.
function P.JoinArena(size, mode, done)
	J.Request("PVPQ", { size, mode }, function (result)
		done(result and tostring(result.meta[1] or "") or nil)
	end)
end

-- A sub-tab's achievement Sync (tab bg, arena, world, bounty, combat, or bosses). done(granted, held back by the progression stage) or done(nil).
function P.SyncTab(tab, done)
	J.Request("PVPY", { tab }, function (result)
		if not result then done(nil) return end
		done(n(result.meta[1]), n(result.meta[2]))
	end)
end

-- Achievement boxes for a faction (PVPA): boxes[key] = { { id, done, date, by, stage, copied }, ... } (copied: no character earned it itself, so no Sync gives it).
-- The same answer carries the world PvP objectives: boxes.objectives[zone] = { { id, done, date, by, name }, ... }, and boxes.objectivesTracked (false when the server is built without core patch 0010).
local copied = {} -- by faction, the IDs of its boxes' copied achievements
P.ASK.boxes = function (team, done)
	J.Request("PVPA", { team }, function (result)
		if not result then done(nil) return end
		copied[team] = {}
		local out = { objectives = {}, objectivesTracked = n(result.meta[3]) == 1 }
		for _, r in ipairs(result.rows) do
			if r[1] == "X" then
				local key = tostring(r[2] or "")
				out[key] = out[key] or {}
				table.insert(out[key], { id = n(r[3]), done = n(r[4]) == 1, date = n(r[5]), by = J.Unescape(tostring(r[6] or "-")), stage = n(r[7]) })
				if n(r[4]) == 1 and r[8] and n(r[8]) == 0 then copied[team][n(r[3])] = true end
			elseif r[1] == "O" then
				local zone = tostring(r[2] or "")
				out.objectives[zone] = out.objectives[zone] or {}
				table.insert(out.objectives[zone], { id = n(r[3]), done = n(r[4]) == 1, date = n(r[5]), by = J.Unescape(tostring(r[6] or "-")), name = J.Unescape(tostring(r[7] or "-")) })
			end
		end
		done(out)
	end)
end

-- The view of a sub-tab's achievement boxes: its master view (J.ViewFor), E, A, or H; the Character view shows the player's own faction (Chris, 2026-12-21: it counts the faction's achievements, with a notice when this character lacks some).
function P.BoxView(key)
	local v = J.ViewFor and J.ViewFor(key) or P.View()
	if v == "E" or v == "A" or v == "H" then return v end
	return P.Own()
end

-- Both factions' boxes made into core entries (J.AchievementEntriesFromFactions): ach.entries(boxKey), counted once per faction on the account view; a and h are the answers "boxes:A" and "boxes:H", nil for a faction not loaded.
function P.Achievements(view, a, h)
	local ach, cache = { view = view, A = a, H = h }, {}
	function ach.entries(key)
		if cache[key] then return cache[key] end
		local la, lh = a and a[key], h and h[key]
		local stage = {}
		for _, list in ipairs({ la or {}, lh or {} }) do
			for _, x in ipairs(list) do stage[x.id] = x.stage or 0 end
		end
		cache[key] = J.AchievementEntriesFromFactions(la, lh, function (id) return stage[id] or 0 end)
		return cache[key]
	end
	return ach
end

-- The names of a box view's answers (P.BoxView): one faction's boxes, or both on the account view.
function P.BoxNames(view) return view == "E" and { "boxes:H", "boxes:A" } or { "boxes:" .. view } end

-- The achievement boxes kept for a box view, or nil while one is missing.
local built = {}
function P.HeldAchievements(view)
	for _, name in ipairs(P.BoxNames(view)) do if not P.Held(name) then return nil end end
	local a, h = view ~= "H" and P.Held("boxes:A") or nil, view ~= "A" and P.Held("boxes:H") or nil
	local ach = built[view]
	if not ach or ach.A ~= a or ach.H ~= h then
		ach = P.Achievements(view, a, h)
		built[view] = ach
	end
	return ach
end

-- Asks for several answers at once; done(ok, new) when all are in: ok false when one was refused, new true when one changed.
function P.GetAll(names, done)
	local left, ok, new = #names, true, false
	if left == 0 then done(true, false) return end
	for _, name in ipairs(names) do
		P.Get(name, function (value, changed)
			left = left - 1
			if value == nil then ok = false end
			new = new or changed
			if left == 0 then done(ok, new) end
		end)
	end
end

-- For a caller that wants one thing: done(answer) or done(nil).
function P.LoadFigures(done) P.Get("figures", done) end
function P.LoadRank(view, done) P.Get("rank:" .. (view or P.Own()), done) end
function P.LoadAchievements(view, done)
	P.GetAll(P.BoxNames(view), function (ok) done(ok and P.HeldAchievements(view) or nil) end)
end

-- How many achievements of these boxes the player's own faction has and this character lacks (the client's own completed flag).
function P.MissingHere(lists)
	local own, missing = P.Own(), 0
	for _, entries in ipairs(lists) do
		for _, e in ipairs(entries) do
			if e.by and e.by[own] and not (copied[own] and copied[own][e.id]) and GetAchievementInfo then
				local ok, aid, _, _, completed = pcall(GetAchievementInfo, e.id)
				if ok and aid and not completed then missing = missing + 1 end
			end
		end
	end
	return missing
end

-- Marks and tokens for a faction (PVPM): marks[item] = { own, total }.
P.ASK.marks = function (team, done)
	J.Request("PVPM", { team }, function (result)
		if not result then done(nil) return end
		local out = {}
		for _, r in ipairs(result.rows) do
			if r[1] == "M" then out[n(r[2])] = { own = n(r[3]), total = n(r[4]) } end
		end
		done(out)
	end)
end

-- Bounties for a faction (PVPB): its enemy map gankers (tier M), assassins (A), and elites (E), with the faction's kills. rank is the guild rank's name, team the group a target always hunts with; nil for one that hunts alone, and rank too from an older server.
P.ASK.bounty = function (team, done)
	J.Request("PVPB", { team }, function (result)
		if not result then done(nil) return end
		local function text(v)
			v = v ~= nil and J.Unescape(tostring(v)) or "-"
			return v ~= "-" and v ~= "" and v or nil
		end
		local out = { on = n(result.meta[2]) == 1, team = team, guilds = {}, targets = {} }
		for _, r in ipairs(result.rows) do
			if r[1] == "N" then
				out.guilds[tostring(r[2])] = J.Unescape(tostring(r[3] or "-"))
			elseif r[1] == "H" then
				table.insert(out.targets, { faction = team == "H" and "A" or "H",
					tier = tostring(r[2] or "M"), guid = n(r[3]), level = n(r[4]), class = n(r[5]), race = n(r[6]), gender = n(r[7]), online = n(r[8]) == 1, hunting = n(r[9]) == 1,
					kills = n(r[10]), deaths = n(r[11]), first = n(r[12]), itemLevel = n(r[13]), zone = J.Unescape(tostring(r[14] or "-")), firstBy = J.Unescape(tostring(r[15] or "-")), name = J.Unescape(tostring(r[16] or "-")), rank = text(r[17]), team = text(r[18]),
				})
			end
		end
		done(out)
	end)
end

-- Cities for a faction (PVPL): the enemy city leaders it hunts, in the order the page shows them. first and firstBy: its first kill (first 0 without a known date); most and mostBy: the most kills one of its characters has, 0 when only an achievement proves the kill. melee: { level, health, min, max, speed in ms }, nil from an older server; spells: what it casts in combat.
P.ASK.bosses = function (team, done)
	J.Request("PVPL", { team }, function (result)
		if not result then done(nil) return end
		local function text(v) return v ~= nil and J.Unescape(tostring(v)) or "-" end
		local out, byEntry = {}, {}
		for _, r in ipairs(result.rows) do
			local boss = byEntry[n(r[2])]
			if r[1] == "M" and boss then
				boss.melee = { level = n(r[3]), health = n(r[4]), min = n(r[5]), max = n(r[6]), speed = n(r[7]) }
			elseif r[1] == "S" and boss then
				table.insert(boss.spells, n(r[3]))
			elseif r[1] == "L" then
				table.insert(out, { spells = {}, entry = n(r[2]), killed = n(r[3]) == 1, first = n(r[4]), firstBy = text(r[5]), most = n(r[6]), mostBy = text(r[7]), stage = n(r[8]), zone = text(r[9]), name = text(r[10]) })
				byEntry[n(r[2])] = out[#out]
			end
		end
		done(out)
	end)
end

-- An achievement was earned or copied.
function P.Forget() P.Stale("boxes", "rank", "bosses") end

-----------------------------------------
-- what a page draws from

-- What each page draws from, by its key: fn() gives the names of the answers it can't draw without, then of those it draws without until they come. A page's file sets its own.
P.NEEDS = {}

-- Loads a page made with P.Page (pg). spec: key (P.NEEDS), draw(), loading and failed (texts), clear() before and placed() after each draw (optional). page.missed[name]: the server refused that answer the last time. page.Render() draws what is kept, or waits for it; page.Refresh() does that and asks for whatever is missing or no longer fresh, and draws again when something changed.
function P.Loader(panel, pg, spec)
	local page, round, refused = { missed = {} }, 0, false
	local function status(text)
		if spec.clear then spec.clear() end
		pg:Status(text)
	end
	local wait = J.CreateWait(function () if panel:IsVisible() then status(spec.loading) end end)

	local function ready()
		for _, name in ipairs((P.NEEDS[spec.key]())) do if not P.Held(name) then return false end end
		return true
	end

	function page.Render()
		if not panel:IsVisible() then return end
		if not J.serverReady then
			wait.Stop()
			status(J.LoadingText())
		elseif ready() then
			wait.Stop()
			if spec.clear then spec.clear() end
			pg:Begin()
			local ok, err = pcall(spec.draw)
			if not ok then pg:Line("This page couldn't be drawn: " .. tostring(err), GameFontHighlightSmall, 0, 1, 0.3, 0.3) end
			pg:Finish()
			if spec.placed then spec.placed() end
		elseif refused then
			wait.Stop()
			status(spec.failed)
		else
			wait.Start()
		end
	end

	function page.Refresh()
		if not panel:IsVisible() then return end
		round, refused = round + 1, false
		wait.Stop()
		local mine = round
		page.Render()
		if not J.serverReady then return end
		local drawn = ready()
		local needs, beside = P.NEEDS[spec.key]()
		P.GetAll(needs, function (ok, new)
			if mine ~= round then return end
			refused = not ok
			if new or not drawn then page.Render() end
			P.RefreshSyncBar()
		end)
		for _, name in ipairs(beside or {}) do
			P.Get(name, function (value, new)
				local missed = value == nil
				new = new or missed ~= (page.missed[name] or false)
				page.missed[name] = missed
				if new and mine == round and ready() then page.Render() end
			end)
		end
	end

	J.On("READY", page.Refresh)
	J.On("PVP_VIEW", page.Refresh)
	return page
end

-----------------------------------------
-- completion

local TABS = {
	{ tab = "rank", key = "pvp" },
	{ tab = "bg", key = "pvpbg" },
	{ tab = "arena", key = "pvparena" },
	{ tab = "world", key = "pvpworld" },
	{ tab = "bounty", key = "pvpbounty" },
	{ tab = "combat", key = "pvpcombat" },
	{ tab = "bosses", key = "pvpbosses" },
}

-- %s: whose characters count, "Horde", "Alliance", or on the account view both, each faction on its own.
local TIPS = {
	rank = "Counts the 14 %s honor ranks your account has reached, and the honorable kill achievements it has earned.",
	bg = "Counts the battleground, Call to Arms, and Wintergrasp achievements your %s characters have earned.",
	arena = "Counts the arena achievements your %s characters have earned: the general ones and each team size's rating steps.",
	world = "Counts the Gurubashi Arena and Venture Bay achievements your %s characters have earned, and each world PvP objective they have captured at least once (towers, beacons, Halaa, Venture Bay, a Silithyst turn-in, and the Gurubashi Arena chest).",
	bounty = "Counts the enemy gankers, assassins, and elites your %s characters have killed at least once, and the bounty achievements they have earned.",
	combat = "Counts the enemy faction kill, dueling, and world combat achievements your %s characters have earned.",
	bosses = "Counts the enemy city leaders your %s characters have killed at least once, and the city raid and defense achievements they have earned.",
}

P.completion = nil

-- Shows the loaded completion: each sub-tab's count of the view's faction, on the account view each faction's (J.ReportProgress), the account's count being both added up. The window title follows from them: each faction's average of its sub-tabs' percentages (Frame.lua, averageTop).
function P.ApplyCompletion()
	local c = P.completion
	if not c then return end
	local view = P.RankView()
	for _, t in ipairs(TABS) do
		local x = c[t.tab] or {}
		local done, total, sides = 0, 0, {}
		for _, f in ipairs(view == "E" and { "H", "A" } or { view }) do
			if x[f] then done, total, sides[f] = done + x[f].done, total + x[f].total, x[f] end
		end
		if total > 0 then
			J.ReportProgress(t.key, view, done, total, string.format(TIPS[t.tab], view == "E" and "Horde and Alliance" or P.NAME[view]) .. (view == "E" and " Each faction is counted on its own." or ""), sides)
		else
			Journal.SetTabProgress(t.key, nil)
		end
	end
end

function P.RefreshCompletion()
	J.Request("PVPC", nil, function (result)
		if not result then return end
		local out = {}
		for _, r in ipairs(result.rows) do
			if r[1] == "P" then
				out[tostring(r[2])] = { A = { done = n(r[3]), total = n(r[4]) }, H = { done = n(r[5]), total = n(r[6]) } }
			end
		end
		P.completion = out
		P.ApplyCompletion()
	end)
end

-- Asked again when a PvP sub-tab is shown (at most every 5 seconds), after a Sync, and once after login.
local lastCompletion = 0
function P.MaybeRefreshCompletion()
	local now = GetTime and GetTime() or 0
	if now - lastCompletion < 5 and P.completion then return end
	lastCompletion = now
	P.RefreshCompletion()
end

-----------------------------------------
-- Sync now and Auto-sync (core's Sync row, J.CreateSyncBar) for each sub-tab

local currentKey      -- the PvP sub-tab shown, or nil

-- Auto-sync of each sub-tab for this character (PVPU), by server tab name; nil until the server answers (an older server never does, and the check box stays hidden).
P.auto = nil

local function refreshBars()
	J.RefreshTitleSync()
end
P.RefreshSyncBar = refreshBars

-- Asks for this character's Auto-sync settings (once per login), or sets one (tab, on) and keeps the answer.
function P.LoadAutoSync(tab, on)
	if tab == nil then
		if P.auto or P.autoAsked then return end
		P.autoAsked = true
	end
	local fields = tab and { tab, on and "1" or "0" } or nil
	J.Request("PVPU", fields, function (result)
		if not result then return end
		P.auto = {}
		for i, t in ipairs(TABS) do if result.meta[i] then P.auto[t.tab] = n(result.meta[i]) == 1 end end
		refreshBars()
	end)
end

-- Loads what the tab's other pages draw from while one is open, so that they draw at once when they are opened: one answer at a time, only what was never loaded, and with a pause after each, because of the request budget (16, and 2 for each of these; 4 more a second).
local AHEAD_START, AHEAD_GAP = 1.5, 0.6
local ahead = false
local function loadAhead()
	ahead = false
	if not currentKey or not J.serverReady then return end
	for _, t in ipairs(TABS) do
		if P.NEEDS[t.key] then
			for _, names in ipairs({ P.NEEDS[t.key]() }) do
				for _, name in ipairs(names) do
					if not P.Held(name) and not asked[name] then
						ahead = true
						P.Get(name, function (value) if value then J.After(AHEAD_GAP, loadAhead) else ahead = false end end)
						return
					end
				end
			end
		end
	end
end
local function startAhead()
	if ahead then return end
	ahead = true
	J.After(AHEAD_START, loadAhead)
end

-- A sub-tab's onShow: its Sync, the counts, and what the other sub-tabs draw from.
function P.OnShow(key)
	currentKey = key
	J.RefreshTitleSync()
	P.LoadAutoSync()
	P.MaybeRefreshCompletion()
	startAhead()
end

function P.OnHide(key)
	if currentKey == key then currentKey = nil end
end

-- Honor Rank, Objectives, Bounties, and Cities show the account, Horde, or Alliance; Battlegrounds, Arena, and Combat all four views (their achievement boxes follow them; the Character view counts the player's own faction, P.BoxView).
for _, t in ipairs(TABS) do
	local views = { A = true, H = true }
	if t.tab == "rank" or t.tab == "world" or t.tab == "bounty" or t.tab == "bosses" then views.E = true end
	if t.tab == "bg" or t.tab == "arena" or t.tab == "combat" then views.E, views.C = true, true end
	J.RegisterViews(t.key, views)
end

-- Switches the faction every PvP sub-tab shows: the master view.
function P.SetView(f)
	if f ~= "A" and f ~= "H" then return end
	J.SetMasterView(f)
end

-- Every sub-tab follows the master view; PVP_VIEW fires when the faction shown or Honor Rank's view changes.
local lastView
J.On("MASTER_VIEW", function ()
	local view = (J.MasterView and J.MasterView() or "") .. P.View() .. P.RankView()
	refreshBars()
	if view == lastView then return end
	lastView = view
	P.ApplyCompletion()
	J.Fire("PVP_VIEW", P.View())
	if currentKey then startAhead() end
end)

-----------------------------------------
-- What a Sync prints; held: the achievements it left out because they are past this character's progression stage.
function P.ReportSync(granted, what, held)
	if granted == nil then
		J.Print("Sync didn't answer. Try again in a moment.")
		return
	end
	held = held or 0
	local later = held > 0 and string.format("%d achievement%s past this character's progression stage, so Sync again after advancing.", held, held == 1 and " is" or "s are") or nil
	if granted == 0 then
		if later then J.Print("Sync: nothing to add right now. " .. later) return end
		J.Print("Sync: this character already has every " .. what .. " your " .. P.NAME[P.Own()] .. " characters have.")
		return
	end
	J.Print(string.format("Sync: %d achievement%s for this character.", granted, granted == 1 and "" or "s") .. (later and " " .. later or ""))
end

-- A sub-tab's Sync row, over its page (pg.area moves under it, unless the page places it itself: spec.placed). spec:
--   tab        the server's name for it (bg, arena, world, bounty, combat, bosses, rank)
--   what       "arena achievement", as the messages and the red notice say it
--   entries()  its achievements; nil until they are loaded. The notice counts those the player's faction has, this character lacks, and its stage allows; on the other faction's view, where Sync is off, it is hidden.
--   gives, extra, stays, note   the tooltip: which achievements, what comes with them, what stays with each character, and one more sentence
--   notice(), auto, tip(), run()   Honor Rank's own: a notice that goes first, and its texts and Sync in place of the usual ones
function P.CreateSyncRow(panel, pg, spec)
	local tab, bar = spec.tab, nil
	local function own() return P.NAME[P.Own()] end
	bar = J.CreateSyncBar(panel, {
		notice = function ()
			local first = spec.notice and spec.notice()
			if first then return first end
			local entries = P.View() == P.Own() and spec.entries()
			if not entries then return end
			local open = {}
			for _, e in ipairs(entries) do if not J.StageLocked(e.era) then table.insert(open, e) end end
			local missing = P.MissingHere({ open })
			if missing > 0 then
				return string.format("This character is missing %d %s%s your %s characters have; sync to get %s.", missing, spec.what, missing == 1 and "" or "s", own(), missing == 1 and "it" or "them")
			end
		end,
		blocked = function ()
			if P.View() == P.Own() then return end
			return string.format("You're on a %s character, so Sync works only on the %s view. Pick %s at the top left to sync.", own(), own(), own())
		end,
		auto = {
			get = function () return P.auto and P.auto[tab] end,
			set = function (on) P.LoadAutoSync(tab, on) end,
			tip = spec.auto or "When on, this character gets these achievements from your other " .. own() .. " characters each time it logs in, up to its progression stage, with their titles and rewards (reward items come by mail). On by default.",
		},
		tip = spec.tip or function ()
			return "Gives this character the " .. spec.gives .. " achievements your other " .. own() .. " characters have earned (" .. (spec.extra or "titles and rewards") .. " come with them). " .. (spec.stays and (spec.stays .. " stay with each character. ") or "") .. (spec.note or "") .. "Nothing is taken away."
		end,
		run = spec.run or function ()
			P.SyncTab(tab, function (granted, held)
				P.ReportSync(granted, spec.what, held)
				P.Forget()
				lastCompletion = 0
				P.RefreshCompletion()
				panel.Render()
			end)
		end,
	})
	if not spec.placed then pg.area:SetPoint("TOPLEFT", panel, "TOPLEFT", 6, -6 - J.SYNC_BAR_HEIGHT) end
	return bar
end

-- The entries of several achievement boxes in one list (keys in order), for a Sync row.
function P.EntriesOf(boxes, keys)
	local out = {}
	for _, key in ipairs(keys) do
		for _, e in ipairs(boxes.entries(key)) do table.insert(out, e) end
	end
	return out
end

-----------------------------------------
-- a page: a scrolling area laid out top to bottom

P.ICONS_WIDTH = 38

-- The tab's icons, by what they stand for (Chris, 2026-12-24: icons instead of words wherever one can say it; a hover always names them). Every file is in the client's SpellIcon.dbc.
local ICONS = "Interface\\Icons\\"
P.ICON = {
	arena = "Interface\\PVPFrame\\PVP-ArenaPoints-Icon",
	kills = ICONS .. "Ability_DualWield", blows = ICONS .. "Ability_Rogue_Eviscerate", deaths = ICONS .. "INV_Misc_Bone_HumanSkull_01", factionDeaths = ICONS .. "Ability_Creature_Cursed_02",
	wins = ICONS .. "INV_BannerPVP_03", duels = ICONS .. "Ability_Warrior_Challange", duelsWon = ICONS .. "Ability_Warrior_DecisiveStrike",
	flags = ICONS .. "Achievement_BG_captureflag_WSG", flagsEye = ICONS .. "Achievement_BG_captureflag_EOS", flagsReturned = ICONS .. "Achievement_BG_returnXflags_def_WSG",
	towers = ICONS .. "Spell_Fire_SelfDestruct", towersDefended = ICONS .. "Achievement_BG_DefendXtowers_AV", workshops = ICONS .. "INV_Misc_Gear_01",
	account = ICONS .. "INV_Misc_GroupLooking", today = ICONS .. "INV_Misc_PocketWatch_01", yesterday = ICONS .. "INV_Misc_PocketWatch_02",
	battlegrounds = ICONS .. "Achievement_BG_masterofallBGs", wintergrasp = ICONS .. "INV_EssenceOfWintergrasp", world = ICONS .. "INV_BannerPVP_03",
	gankers = ICONS .. "Ability_Rogue_Ambush", assassins = ICONS .. "Ability_Stealth", elites = ICONS .. "Ability_Hunter_MarkedForDeath",
	bounties = ICONS .. "INV_Misc_Note_02", cities = ICONS .. "Achievement_Leader_King_Varian_Wrynn", leadersA = ICONS .. "INV_BannerPVP_02", leadersH = ICONS .. "INV_BannerPVP_01",
}

-- The honor icon of a faction (H or A; the player's own without one).
function P.HonorIcon(team)
	return "Interface\\PVPFrame\\PVP-Currency-" .. P.NAME[team or P.Own()]
end

function P.IconPath(icon)
	return icon == "honor" and P.HonorIcon() or P.ICON[icon] or icon
end

-- An icon as text: a key of P.ICON, "honor", or a path; the Icons folder's gray rim is cut off.
function P.Icon(icon, size)
	size = size or 16
	local path = P.IconPath(icon)
	return string.format(path:find("Icons\\", 1, true) and "|T%s:%d:%d:0:0:64:64:5:59:5:59|t" or "|T%s:%d:%d|t", path, size, size)
end

P.Crest = J.CrestIcon

-- The look of Character Services' cards: a dark fill and a gold border. A cell, a small card on another one, has the Achievements list's border: thinner, gray, and green once all of it is earned.
local WHITE = "Interface\\Buttons\\WHITE8X8"
local GOLD, GRAY, GREEN = { 0.75, 0.62, 0.35 }, { 0.42, 0.4, 0.36 }, { 0.25, 0.75, 0.25 }

-- The part of a loading screen that fills w x h without stretching it: texture coordinates { left, right, top, bottom }. A loading screen file holds a 4:3 picture; its top and bottom are left out (the logo and the loading bar, as on Character Services).
P.SCREEN_BOTTOM = 0.78
function P.ScreenCrop(w, h)
	local TOP, BOTTOM, SHAPE = 0.2, P.SCREEN_BOTTOM, 4 / 3
	local wide, high = 1, SHAPE * h / w
	if high > BOTTOM - TOP then
		high = BOTTOM - TOP
		wide = high * w / (h * SHAPE)
	end
	local middle = (TOP + BOTTOM) / 2
	return { (1 - wide) / 2, (1 + wide) / 2, middle - high / 2, middle + high / 2 }
end

-- How far a card reaches past what is placed on it: at each side, above, and below (Chris, 2026-12-24: nothing may look as if it juts out of its card). CARD_NEXT is the way from a card's last line to the first line of the next card, 8 between the two borders.
local CARD_SIDE, CARD_TOP, CARD_BOTTOM = 12, 10, 10
local CARD_NEXT = CARD_BOTTOM + 8 + CARD_TOP

function P.Page(panel)
	local pg = { y = 0, width = 600, CARD_NEXT = CARD_NEXT }
	-- between the content of two cards side by side, 6 between their borders
	pg.CARD_GAP = 2 * CARD_SIDE + 6
	local status = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	status:SetPoint("CENTER", panel, "CENTER", 0, 20)
	status:SetWidth(560)
	pg.status = status

	local area = J.CreateScrollArea(panel)
	area:SetPoint("TOPLEFT", panel, "TOPLEFT", 6, -6)
	area:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -24, 2)
	pg.area = area
	panel.pg = pg
	-- Everything is placed on an inner frame PAD_X and PAD_Y inside the scroll child, so the cards (pg:Box, which reach past the text by CARD_SIDE, CARD_TOP, and CARD_BOTTOM) are not clipped at the scroll area's edges. Levels, for the mouse, are set again at every draw and on every pooled frame as it is used: cards at the scroll child + 1, the text frame at + 4, links and bars at the text frame + 1, buttons and achievement boxes at + 2. What is drawn on top is textOnTop's business, below.
	local PAD_X, PAD_Y = CARD_SIDE + 2, CARD_TOP + 2
	local cards = area.content
	-- what lies on a card but under the text: maps and cells
	local front = CreateFrame("Frame", nil, cards)
	front:SetAllPoints(cards)
	local content = CreateFrame("Frame", nil, cards)
	content:SetPoint("TOPLEFT", cards, "TOPLEFT", PAD_X, -PAD_Y)
	content:SetPoint("TOPRIGHT", cards, "TOPRIGHT", -PAD_X, -PAD_Y)
	content:SetHeight(1)
	local function levelContent() content:SetFrameLevel(cards:GetFrameLevel() + 4) end
	levelContent()
	pg.content = content
	-- Inside a scroll area the 3.3.5a client draws frames in the order they were attached to the scroll child, whatever their levels (levels only decide who gets the mouse). The cards and pictures are made after the text frame, so they covered every text and button (Chris's test in game, 2026-12-24: attaching the text frame again brought them all back). So whenever a draw made a new card, cell, or map, the front frame and then the text frame are attached again, last. The cards have a fill, so a cell attached before its card would be hidden by it.
	local newBehind = false
	local function textOnTop()
		if not newBehind then return end
		newBehind = false
		front:SetParent(UIParent)
		front:SetParent(cards)
		front:SetFrameLevel(cards:GetFrameLevel() + 2)
		content:SetParent(UIParent)
		content:SetParent(cards)
		levelContent()
	end

	local fonts = J.CreatePool(function ()
		local fs = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		fs:SetJustifyH("LEFT")
		return fs
	end)
	local links = J.CreatePool(function ()
		local b = CreateFrame("Button", nil, content)
		b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		b.text:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
		b.text:SetJustifyH("LEFT")
		J.CreateHighlight(b)
		return b
	end)
	local bars = J.CreatePool(function ()
		local s = J.CreateBar(content, 14, true)
		s.text = s:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		s.text:SetPoint("CENTER", s, "CENTER", 0, 0)
		return s
	end)
	-- A card (or a cell) with its picture on BORDER, the shade over it on ARTWORK, and a tint over both on OVERLAY: 3.3.5a has no sublevels.
	local function cardPool(parent, edge)
		return J.CreatePool(function ()
			newBehind = true
			local f = CreateFrame("Frame", nil, parent)
			J.SetBox(f, edge, 3, true)
			local function layer(name)
				local t = f:CreateTexture(nil, name)
				t:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -4)
				t:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -4, 4)
				t:SetTexture(WHITE)
				return t
			end
			f.shade, f.tint = layer("ARTWORK"), layer("OVERLAY")
			return f
		end)
	end
	local insets, cells = cardPool(cards, 14), cardPool(front, 12)
	local textures = J.CreatePool(function ()
		return content:CreateTexture(nil, "ARTWORK")
	end)
	-- core's achievement boxes; opening or closing one draws the page again (not while the page is being drawn)
	local achBoxes = J.CreatePool(function ()
		local box = J.CreateAchievementBox(content, { onResize = function (b) if not pg.drawing and b.redraw then b.redraw() end end })
		return box
	end)
	local maps = J.CreatePool(function ()
		newBehind = true
		local f = CreateFrame("Frame", nil, front)
		f.pieces = J.CreatePool(function () return f:CreateTexture(nil, "BACKGROUND") end)
		-- darker toward the bottom, as on Character Services
		f.shade = f:CreateTexture(nil, "ARTWORK")
		f.shade:SetAllPoints(f)
		f.shade:SetTexture(WHITE)
		f.shade:SetGradientAlpha("VERTICAL", 0, 0, 0, 0.72, 0, 0, 0, 0.2)
		f.glow = f:CreateTexture(nil, "OVERLAY")
		f.glow:SetAllPoints(f)
		f.glow:SetTexture(0.1, 0.6, 0.1, 0.25)
		return f
	end)
	local buttons = J.CreatePool(function ()
		local b = J.CreateButton(content, "", 100, 20)
		return b
	end)
	-- the notices over cards of work to come: those closed stay closed until the sub-tab opens again
	local notices, closed = {}, {}
	panel:HookScript("OnShow", function () wipe(closed) end)
	-- each table's order (core's J.CreateOrder), for the session
	local sorting = {}

	function pg:Begin()
		fonts:Reset() links:Reset() bars:Reset() insets:Reset() textures:Reset() buttons:Reset() achBoxes:Reset() maps:Reset() cells:Reset()
		for _, n in pairs(notices) do n:Hide() end
		levelContent()
		self.y = 0
		self.width = math.max(400, (area:GetWidth() or 640) - 2 * PAD_X - 8)
		status:Hide()
		area:Show()
	end

	function pg:Finish()
		area:SetContentHeight(-self.y + 8 + 2 * PAD_Y)
		textOnTop()
	end

	function pg:Status(text)
		area:Hide()
		status:SetText(text)
		status:Show()
	end

	function pg:Line(str, font, x, r, g, b, w)
		local fs = fonts:Get()
		J.SetFont(fs, font or GameFontHighlightSmall)
		fs:SetTextColor(r or 1, g or 1, b or 1)
		fs:ClearAllPoints()
		fs:SetPoint("TOPLEFT", content, "TOPLEFT", x or 0, self.y)
		fs:SetText(str)
		self.y = self.y - J.TextHeight(fs, w or (self.width - (x or 0))) - 4
		return fs
	end

	function pg:Heading(str)
		self:Line(str, GameFontNormalLarge, 0, 1, 0.82, 0)
		self.y = self.y - 2
	end

	-- A text placed at an exact spot (columns, tiles); returns its height.
	function pg:Cell(str, x, top, w, font, r, g, b)
		local fs = fonts:Get()
		J.SetFont(fs, font or GameFontHighlightSmall)
		fs:SetTextColor(r or 1, g or 1, b or 1)
		fs:ClearAllPoints()
		fs:SetPoint("TOPLEFT", content, "TOPLEFT", x, top)
		fs:SetText(str)
		return J.TextHeight(fs, w), fs
	end

	-- A row of cells { text, x, width, r, g, b }; returns the row's top.
	function pg:Row(cols, font, r, g, b)
		local top, h = self.y, 0
		for _, col in ipairs(cols) do
			h = math.max(h, (self:Cell(col[1], col[2], top, col[3], font, col[4] or r, col[5] or g, col[6] or b)))
		end
		self.y = self.y - h - 4
		return top, h
	end

	-- A clickable text; at = { x, top, w } places it without moving down the page.
	function pg:Link(str, x, onClick, tip, at)
		local b = links:Get()
		b.fold, b.sort, b.person = nil, nil, nil
		b:SetFrameLevel(content:GetFrameLevel() + 1)
		local w = at and at[3] or (self.width - (x or 0))
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", content, "TOPLEFT", at and at[1] or (x or 0), at and at[2] or self.y)
		b.text:SetWidth(w)
		b.text:SetText(str)
		local tw = b.text:GetStringWidth() or w
		b:SetWidth(math.min(w, tw + 4))
		b:SetHeight(b.text:GetStringHeight() + 2)
		b:SetScript("OnClick", onClick)
		if type(tip) == "function" then
			b:SetScript("OnEnter", function (self) GameTooltip:SetOwner(self, "ANCHOR_RIGHT") tip(GameTooltip) GameTooltip:Show() end)
			b:SetScript("OnLeave", function () GameTooltip:Hide() end)
		else
			J.SetTooltip(b, tip or "Click to open it.")
		end
		if not at then self.y = self.y - b:GetHeight() - 3 end
		return b
	end

	-- A character's race and class icons at x, top, with a hover that names both ("Draenei Rogue"): the first column of every table of characters, left of the name (Chris, 2026-12-23). ICONS_WIDTH is the least width it needs. Nothing is drawn for a race and class the server didn't send.
	function pg:CharacterIcons(c, x, top)
		local icons = P.RaceIcon(c.race, c.gender, 16) .. " " .. P.ClassIcon(c.class, 16)
		if icons == " " then return end
		local race, class = P.RACE_NAME[c.race], P.ClassName(c.class)
		local b = self:Link(icons, nil, nil, function (tip)
			tip:AddLine((race and class and race .. " " or race or "") .. (class and P.ClassColored(class, c.class) or ""), 1, 1, 1)
		end, { x, top, P.ICONS_WIDTH })
		b:SetWidth(P.ICONS_WIDTH)
		b:SetHeight(18)
		return b
	end

	function pg:Bar(value, max, label, x, r, g, b, w, top)
		local s = bars:Get()
		s:SetFrameLevel(content:GetFrameLevel() + 1)
		s:ClearAllPoints()
		s:SetPoint("TOPLEFT", content, "TOPLEFT", x or 0, top or self.y)
		s:SetWidth(w or math.min(380, self.width - (x or 0)))
		s:SetTint(r or 0.9, g or 0.7, b or 0.1)
		s:SetCount(math.min(value, max), max)
		s.text:SetText(label or "")
		s:EnableMouse(false)
		s:SetScript("OnEnter", nil)
		if not top then self.y = self.y - 20 end
		return s
	end

	-- Sets a card's or a cell's place and look: gold or gray border, green once complete; tint = { r, g, b, a }.
	local function dress(f, x, top, w, h, opts, border)
		f:ClearAllPoints()
		f:SetPoint("TOPLEFT", content, "TOPLEFT", x, top)
		f:SetSize(w, h)
		f.wide, f.high = w, h
		if f.strip then f.strip:Reset() end
		f.shade:Hide()
		local c = opts and opts.complete and GREEN or border
		f:SetBackdropColor(0, 0, 0, 0.6)
		f:SetBackdropBorderColor(c[1], c[2], c[3], 1)
		local tint = opts and (opts.tint or opts.complete and { 0.1, 0.6, 0.1, 0.18 })
		if tint then f.tint:SetVertexColor(tint[1], tint[2], tint[3], tint[4] or 0.3) end
		J.SetShown(f.tint, tint)
		return f
	end

	-- A card behind everything placed since startY. opts: tint = { r, g, b, a }, complete = true (green).
	function pg:Box(startY, opts)
		local f = insets:Get()
		f:SetFrameLevel(cards:GetFrameLevel() + 1)
		dress(f, -CARD_SIDE, startY + CARD_TOP, self.width + 2 * CARD_SIDE, startY - self.y + CARD_TOP + CARD_BOTTOM, opts, GOLD)
		self.y = self.y - CARD_NEXT
		return f
	end

	-- A cell on a card: a small card from top, h high, opts as pg:Box's. Doesn't move down.
	function pg:CellCard(x, top, w, h, opts)
		local f = cells:Get()
		f:SetFrameLevel(cards:GetFrameLevel() + 3)
		return dress(f, x, top, w, h, opts, GRAY)
	end

	-- core's achievement box at x on this line, entries counted in view (E, A, H); redraw draws the page again when it opens or closes. Returns the box (box:GetCounts()), which hides when nothing is in the view.
	function pg:AchBox(key, label, entries, view, x, redraw, w)
		x = x or 0
		local box = achBoxes:Get()
		box:SetFrameLevel(content:GetFrameLevel() + 2)
		box.redraw = redraw
		box:ClearAllPoints()
		box:SetPoint("TOPLEFT", content, "TOPLEFT", x, self.y)
		box:SetWidth(w or (self.width - x))
		self.drawing = true
		box:SetData(key, label, entries, view)
		self.drawing = false
		local h = box:GetContentHeight()
		if h > 0 then self.y = self.y - h - 2 end
		return box
	end

	-- A card for what is still to come, always the last of its page (Chris, 2026-12-25): title, icon, and one line per entry of list, under J.CreateWorkNotice's notice, which shows again each time the sub-tab opens. text: the notice's.
	function pg:WorkCard(key, str, icon, list, text)
		local start = self.y
		self:Header(str, icon)
		for _, l in ipairs(list) do
			self:Line("- " .. l, GameFontHighlight, 4, 0.92, 0.88, 0.78, self.width - 8):SetJustifyH("LEFT")
		end
		-- high enough for the notice
		self.y = math.min(self.y, start - 118)
		local card = self:Box(start)
		if closed[key] then return end
		local n = notices[key]
		if not n then
			n = J.CreateWorkNotice(content, text, true)
			n.onClose = function () closed[key] = true end
			notices[key] = n
		end
		n:ClearAllPoints()
		n:SetPoint("TOPLEFT", content, "TOPLEFT", 4 - CARD_SIDE, start + CARD_TOP - 4)
		n:SetSize(card.wide - 8, card.high - 8)
		n:SetFrameLevel(content:GetFrameLevel() + 10)
		n:Show()
	end

	-- The headings of a table whose columns sort, with core's J.CreateOrder (CoreColumns.lua). columns: that function's, with head or icon, x, w, and center. Moves down past them.
	local HEAD_HEIGHT = 18
	local function orderOf(key, columns)
		local old = sorting[key]
		if old then
			-- The columns are made again at every draw, with new places.
			for i = #old.columns, 1, -1 do old.columns[i] = nil end
			for i, c in ipairs(columns) do old.columns[i] = c end
			return old
		end
		local own = {}
		for i, c in ipairs(columns) do own[i] = c end
		sorting[key] = J.CreateOrder(own)
		return sorting[key]
	end
	function pg:SortHeads(key, columns, redraw)
		local order = orderOf(key, columns)
		local top, now, down = self.y, order.Now()
		for _, c in ipairs(columns) do
			c.name = c.name or c.head
			local text = c.icon and P.Icon(c.icon, 14) or "|cffd9c48f" .. (c.head or "") .. "|r"
			if not c.value then
				self:Cell(text, c.x, top, c.w, GameFontNormalSmall)
			else
				local b = self:Link(text, nil, function ()
					order.Click(c.key)
					redraw()
				end, function (t) order.Hover(t, c) end, { c.x, top, c.w })
				b.sort = key .. ":" .. c.key   -- for tools/addon_smoke_test.lua
				local wide = b:GetWidth()
				if c.center then
					b:ClearAllPoints()
					b:SetPoint("TOPLEFT", content, "TOPLEFT", c.x + math.floor((c.w - wide) / 2), top)
				end
				if c == now then
					local x = c.x + (c.center and math.floor((c.w + wide) / 2) or wide) + 1
					self:Texture(J.SORT_ARROW, math.min(x, c.x + c.w - 5), top - 2, 9, 8, { J.SortArrow(down) })
				end
			end
		end
		self.y = top - HEAD_HEIGHT
	end

	-- Sorts rows by the column picked in pg:SortHeads, or by before(a, b), which also orders equal ones.
	function pg:SortRows(key, rows, columns, before) orderOf(key, columns).Sort(rows, before) end

	-- A card at x, w wide, behind everything placed since startY down to the current line, without moving down (cards side by side; the caller moves on). Returns the frame.
	function pg:Card(startY, x, w, opts)
		local y = self.y
		local f = self:Box(startY, opts)
		self.y = y
		f:ClearAllPoints()
		f:SetPoint("TOPLEFT", content, "TOPLEFT", x - CARD_SIDE, startY + CARD_TOP)
		f.wide = w + 2 * CARD_SIDE
		f:SetWidth(f.wide)
		return f
	end

	-- Puts loading screens behind the text of a card (pg:Box's or pg:Card's frame), side by side in equal parts when there are several, each cut to its part's shape (P.ScreenCrop). bright: the pictures' brightness (SCREEN_BRIGHT); a shade over them darkens toward the bottom, as on Character Services.
	-- closed: the height the card has while closed, for one that opened. Its pictures keep the place and size they have on the closed card, are darker (OPEN_BRIGHT), go on downward as far as the picture reaches, and fade out there (Chris, 2026-12-26: opening a card must not change its picture).
	local SCREEN_BRIGHT, OPEN_BRIGHT = 0.72, 0.3
	function pg:Screens(card, paths, bright, closed)
		bright = bright or closed and OPEN_BRIGHT or SCREEN_BRIGHT
		card.strip = card.strip or J.CreatePool(function () return card:CreateTexture(nil, "BORDER") end)
		card.strip:Reset()
		card.shade:SetGradientAlpha("VERTICAL", 0, 0, 0, 0.86, 0, 0, 0, 0.42)
		card.shade:Show()
		local w, h = card.wide - 8, math.max(1, card.high - 8)
		local part = w / #paths
		local coords = P.ScreenCrop(part, closed and math.max(1, closed - 8) or h)
		local fades = false
		if closed then
			-- texture height per unit of the closed card's
			local step = (coords[4] - coords[3]) / math.max(1, closed - 8)
			local reach = (P.SCREEN_BOTTOM - coords[3]) / step
			fades = h > reach
			h = math.min(h, reach)
			coords[4] = coords[3] + h * step
		end
		for i, path in ipairs(paths) do
			local t = card.strip:Get()
			t:ClearAllPoints()
			t:SetPoint("TOPLEFT", card, "TOPLEFT", 4 + (i - 1) * part, -4)
			t:SetSize(part, h)
			t:SetTexture(path)
			t:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
			-- also takes back the fade of a texture used before
			t:SetVertexColor(bright, bright, bright, 1)
			if fades then t:SetGradientAlpha("VERTICAL", bright, bright, bright, 0, bright, bright, bright, 1) end
		end
	end

	-- Draws a zone's world map behind the text of a card (pg:Box's or pg:Card's frame), cut to its shape and dark enough to read on; complete adds the green of a finished card. m = { map = its folder in Interface\\WorldMap, x, y = the map pixel (of 1002 x 668) in the middle, w = map pixels across the card, overlays = { { texture, width, height, x, y }, ... } the explored areas }. Frames can't clip in 3.3.5a, so every piece is cut with its texture coordinates. From World Objectives (CJ - PvP World, 2026-12-23).
	function pg:Map(card, m, complete)
		-- SHADE, under the frame's own shade: dark enough to read the text over (Chris, 2026-12-24: darker than an even 0.38)
		local MAP_WIDTH, MAP_HEIGHT, TILE, SHADE = 1002, 668, 256, 0.42
		local f = maps:Get()
		f:SetFrameLevel(cards:GetFrameLevel() + 2)
		f:ClearAllPoints()
		f:SetPoint("TOPLEFT", card, "TOPLEFT", 4, -4)
		f:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -4, 4)
		local w, h = card.wide - 8, math.max(1, card.high - 8)
		local cw = m.w
		local ch = cw * h / w
		if ch > MAP_HEIGHT then cw, ch = cw * MAP_HEIGHT / ch, MAP_HEIGHT end
		local cx = math.max(0, math.min(MAP_WIDTH - cw, m.x - cw / 2))
		local cy = math.max(0, math.min(MAP_HEIGHT - ch, m.y - ch / 2))
		local scale = w / cw
		f.pieces:Reset()
		-- the smallest texture file side that holds this many pixels (WorldMapFrame.lua: 16 doubled until it fits)
		local function side(pixels)
			local s = 16
			while s < pixels do s = s * 2 end
			return s
		end
		-- a piece at px, py of the map showing pw x ph pixels of a file fw x fh
		local function piece(layer, path, px, py, pw, ph, fw, fh)
			local x1, y1 = math.max(px, cx), math.max(py, cy)
			local x2, y2 = math.min(px + pw, cx + cw), math.min(py + ph, cy + ch)
			if x2 <= x1 or y2 <= y1 then return end
			local t = f.pieces:Get()
			t:SetDrawLayer(layer)
			t:ClearAllPoints()
			t:SetPoint("TOPLEFT", f, "TOPLEFT", (x1 - cx) * scale, -(y1 - cy) * scale)
			t:SetSize((x2 - x1) * scale, (y2 - y1) * scale)
			t:SetTexture(path)
			t:SetTexCoord((x1 - px) / fw, (x2 - px) / fw, (y1 - py) / fh, (y2 - py) / fh)
			t:SetVertexColor(SHADE, SHADE, SHADE)
		end
		local folder = "Interface\\WorldMap\\" .. m.map .. "\\"
		for i = 0, 11 do
			local px, py = (i % 4) * TILE, math.floor(i / 4) * TILE
			piece("BACKGROUND", folder .. m.map .. (i + 1), px, py, math.min(TILE, MAP_WIDTH - px), math.min(TILE, MAP_HEIGHT - py), TILE, TILE)
		end
		for _, o in ipairs(m.overlays or {}) do
			local wide = math.ceil(o[2] / TILE)
			for row = 0, math.ceil(o[3] / TILE) - 1 do
				for col = 0, wide - 1 do
					local pw, ph = math.min(TILE, o[2] - col * TILE), math.min(TILE, o[3] - row * TILE)
					piece("BORDER", folder .. o[1] .. (row * wide + col + 1), o[4] + col * TILE, o[5] + row * TILE, pw, ph, side(pw), side(ph))
				end
			end
		end
		J.SetShown(f.glow, complete)
	end

	-- A red notice in its own floating card (the Honor Rank out-of-sync line).
	function pg:Notice(str)
		local start = self.y
		self.y = self.y - 4
		self:Line(str, GameFontNormal, 4, 1, 0.35, 0.3)
		self.y = self.y - 2
		self:Box(start, { tint = { 0.45, 0.05, 0.03, 0.55 } })
	end

	function pg:Texture(path, x, top, w, h, coords, r, g, b)
		local t = textures:Get()
		t:ClearAllPoints()
		t:SetPoint("TOPLEFT", content, "TOPLEFT", x, top)
		t:SetSize(w, h)
		t:SetTexture(path)
		if coords then t:SetTexCoord(coords[1], coords[2], coords[3], coords[4]) else t:SetTexCoord(0, 1, 0, 1) end
		t:SetVertexColor(r or 1, g or 1, b or 1)
		t:SetAlpha(1)
		t:SetDrawLayer("ARTWORK")
		return t
	end

	-- An icon in the Achievements page's frame, size across; path a key of P.ICON, "honor", or a texture.
	function pg:FramedIcon(path, x, top, size)
		local t = self:Texture(P.IconPath(path), x, top, size, size, { 0.07, 0.93, 0.07, 0.93 })
		-- the stock frame is 43 wide around an icon of 30, its middle 1 left of and 1 above the icon's
		local k = size / 30
		self:Texture("Interface\\AchievementFrame\\UI-Achievement-IconFrame", x - 7.5 * k, top + 7.5 * k, 43 * k, 43 * k, { 0, 0.5625, 0, 0.5625 }):SetDrawLayer("OVERLAY")
		return t
	end

	-- A card's title with its framed icon at the left; w the width left for both. Moves down past it. Returns the title's text and where the text starts.
	function pg:Header(str, icon, x, w)
		x = x or 0
		local top = self.y
		self:FramedIcon(icon, x + 2, top - 1, 20)
		local _, fs = self:Cell(str, x + 32, top - 3, (w or self.width) - 32, GameFontNormalLarge, 1, 0.82, 0)
		self.y = top - 30
		return fs, x + 32
	end

	-- Whether the card named key is open; open until closed; it lasts until the Journal closes.
	function pg:IsOpen(key)
		local closed = JournalCharDB and JournalCharDB.pvpClosed
		return not (closed and closed[key])
	end

	-- The Journal's arrow at x from top and the button that opens and closes the card named key, w wide over the title line; str is its hover's title, tip the line under it. h: the height of a title of several lines, which the button covers with the arrow at its middle. The title starts pg.FOLD_WIDTH right of x. Returns whether the card is open.
	pg.FOLD_WIDTH = J.CARET_SIZE + 8
	function pg:Fold(key, str, x, top, w, redraw, tip, h)
		local open = self:IsOpen(key)
		J.SetCaret(self:Texture(nil, x, h and top - (h - J.CARET_SIZE) / 2 or top - 5, J.CARET_SIZE, J.CARET_SIZE), open)
		local b = self:Link("", nil, function ()
			if not JournalCharDB then return end
			JournalCharDB.pvpClosed = JournalCharDB.pvpClosed or {}
			JournalCharDB.pvpClosed[key] = open or nil
			redraw()
		end, function (t)
			t:AddLine(str)
			if tip then t:AddLine(tip, 1, 1, 1, true) end
			t:AddLine(open and "Click to hide it." or "Click to show it.", 0.6, 0.6, 0.6)
		end, { x, top + 2, w })
		b:SetWidth(w)
		b:SetHeight(h and h + 4 or 26)
		b.fold = key   -- for tools/addon_smoke_test.lua
		return open
	end

	-- pg:Header with pg:Fold's arrow before it, at x (0 when left out), w wide. Returns pg:Header's values and whether the card is open.
	function pg:FoldHeader(key, str, icon, redraw, tip, w, x)
		x, w = x or 0, w or self.width
		local open = self:Fold(key, str, x, self.y, w, redraw, tip)
		local fs, textX = self:Header(str, icon, x + self.FOLD_WIDTH, w - self.FOLD_WIDTH)
		return fs, textX, open
	end

	-- Two cards of one row: the end of each, given { low = the end of its contents, open }. A closed card beside an open one keeps its own height, else both are as tall as the taller. Returns the row's end.
	function pg:RowEnds(row)
		local bottom, any = math.huge, false
		for _, c in ipairs(row) do
			bottom = math.min(bottom, c.low)
			any = any or c.open
		end
		for _, c in ipairs(row) do c.bottom = (c.open or not any) and bottom or c.low end
		return bottom
	end

	-- Figures side by side from x, w wide, on the next line when one doesn't fit: { icon, text, hover, onClick }. The icon says what a figure is and the hover names it. Moves down past them.
	function pg:Stats(list, x, w, size)
		local GAP, LINE = 16, 20
		local cx = x
		for _, s in ipairs(list) do
			-- the color is in the text: the links are pooled and pg:Link never resets a color set on one
			local l = self:Link(P.Icon(s[1], size or 16) .. " |cffffffff" .. s[2] .. "|r", nil, s[4], s[3], { cx, self.y, w })
			local wide = l:GetWidth()
			if cx > x and cx + wide > x + w then
				self.y = self.y - LINE
				cx = x
				l:ClearAllPoints()
				l:SetPoint("TOPLEFT", content, "TOPLEFT", cx, self.y)
			end
			cx = cx + wide + GAP
		end
		if #list > 0 then self.y = self.y - LINE end
	end

	-- A figure in a cell of its own: a framed icon, the number large, and what it is under it; the whole cell has the hover.
	pg.TILE_HEIGHT = 50
	function pg:Tile(icon, value, label, tip, x, top, w)
		self:CellCard(x, top, w, self.TILE_HEIGHT)
		self:FramedIcon(icon, x + 13, top - 11, 28)
		self:Cell(value, x + 54, top - 9, w - 60, GameFontNormalLarge, 1, 1, 1)
		self:Cell(label, x + 54, top - 28, w - 60, GameFontHighlightSmall, 0.8, 0.75, 0.6)
		local l = self:Link("", nil, nil, tip, { x + 4, top - 4, w - 8 })
		l:SetWidth(w - 8)
		l:SetHeight(self.TILE_HEIGHT - 8)
	end

	-- Whether what is named key was opened; closed until then, and again when the Journal closes. pg:SetOpened(key, on) opens or closes it.
	function pg:IsOpened(key)
		return JournalCharDB and JournalCharDB.pvpOpen and JournalCharDB.pvpOpen[key] and true or false
	end

	function pg:SetOpened(key, on)
		if not JournalCharDB then return end
		JournalCharDB.pvpOpen = JournalCharDB.pvpOpen or {}
		JournalCharDB.pvpOpen[key] = on and true or nil
	end

	-- A line with an arrow that opens and closes what follows it (pg:IsOpened), as the header of core's achievement box: the whole line, w wide, is the button and lights up under the mouse. Returns whether it is open.
	function pg:FoldLine(key, str, x, w, redraw, tip)
		local top = self.y
		local open = self:IsOpened(key)
		J.SetCaret(self:Texture(nil, x, top - (J.ACH_BOX_HEADER - J.CARET_SIZE) / 2, J.CARET_SIZE, J.CARET_SIZE), open)
		self:Cell(str, x + J.CARET_SIZE + 4, top - 5, w - J.CARET_SIZE - 4, GameFontHighlightSmall, 0.85, 0.78, 0.63)
		local b = self:Link("", nil, function ()
			self:SetOpened(key, not open)
			redraw()
		end, function (t)
			t:AddLine(str)
			if tip then t:AddLine(tip, 1, 1, 1, true) end
			t:AddLine(open and "Click to hide it." or "Click to show it.", 0.6, 0.6, 0.6)
		end, { x, top, w })
		b:SetWidth(w)
		b:SetHeight(J.ACH_BOX_HEADER)
		b.fold = key
		self.y = top - J.ACH_BOX_HEADER - 2
		return open
	end

	-- The card of a currency this character holds (Chris, 2026-12-25): its icon, amount, and cap over a picture, and at the right a button for each list of people, who take it or have to do with it. One list is open at a time; a row opens the map where that person stands (J.OpenVendor; Chris, 2026-12-30).
	-- spec: key (the sub-tab's), icon, label, value, cap, currency (J.HONOR or J.ARENA), screens (the picture, pg:Screens), redraw, note() for lines under the amount, and lists from the right: { kind (P.LoadVendors'), text and hide (the button while closed and open), head (the column of names), who (what they are, as "vendors"), tip, none (the line of an empty list), goods (true: with what they sell) }.
	local LIST_WIDTH, POINTS_HEIGHT, PERSON_HEIGHT = 150, 60, 20
	local people = {} -- by sub-tab: which list is open, and what the server answered
	J.On("START_OVER", function () wipe(people) end)

	local function peopleRows(self, spec, list, found)
		local wide = self.width - 24
		local c = list.goods and { 12, 12 + math.floor(wide * 0.26), 12 + math.floor(wide * 0.56), 12 + math.floor(wide * 0.92) } or { 12, 12 + math.floor(wide * 0.36), 12 + math.floor(wide * 0.66), 12 + wide }
		local heads = { { "Where", c[1], c[2] - c[1] - 6 }, { list.head, c[2], c[3] - c[2] - 6 } }
		if list.goods then
			table.insert(heads, { "Sells", c[3], c[4] - c[3] - 6 })
			table.insert(heads, { "Items", c[4], wide - c[4] + 12 })
		end
		self:Row(heads, GameFontNormalSmall, 0.7, 0.7, 0.7)
		local zone
		for _, v in ipairs(found) do
			local top = self.y
			local off, tag = v.why >= 2, J.VendorTag(v)
			local cells = {
				{ v.zone ~= zone and v.zone or "", c[1], c[2] - c[1] - 6, 1, 0.82, 0 },
				{ off and "|cff808080" .. v.name .. "|r" or v.name, c[2], c[3] - c[2] - 6 },
				{ v.locked and not off and v.why == 0 and P.LockText(v.stage) or tag or list.goods and v.title or "", c[3], c[4] - c[3] - 6, 0.8, 0.75, 0.6 },
			}
			if list.goods then table.insert(cells, { J.Number(v.goods), c[4], wide - c[4] + 12 }) end
			self:Row(cells, GameFontHighlightSmall)
			zone = v.zone
			self.y = math.min(self.y, top - PERSON_HEIGHT)
			local b = self:Link("", nil, J.VendorPlaced(v) and function ()
				J.OpenVendor(list.kind, nil, v, function () return Journal.IsTabShown(spec.key) end)
			end or nil, function (tip)
				tip:AddLine(v.name)
				for _, line in ipairs(J.VendorWhy(v)) do tip:AddLine(line, 1, 1, 1, true) end
				if J.VendorPlaced(v) then tip:AddLine("Click to see it on the map.", 0.6, 0.6, 0.6) end
			end, { 4, top + 4, self.width - 8 })
			b:SetWidth(self.width - 8)
			b:SetHeight(top - self.y)
			b.person = v.name -- for tools/addon_smoke_test.lua
		end
	end

	function pg:PointsCard(spec)
		local start = self.y
		self:FramedIcon(spec.icon, 12, start - 9, 38)
		self:Cell(spec.label, 68, start - 6, 200, GameFontNormal, 1, 0.82, 0)
		local h, fs = self:Cell(J.Number(spec.value), 68, start - 24, 300, GameFontNormalHuge or GameFontNormalLarge, 1, 1, 1)
		local w = fs:GetStringWidth() or 60
		self:Cell("/ " .. J.Number(spec.cap), 68 + w + 8, start - 24 - math.max(0, h - 14), 150, GameFontHighlight, 0.8, 0.75, 0.6)
		local open = self:Link("", nil, P.OpenCurrency(spec.currency), P.CURRENCY_TIP, { 0, start, 60 })
		open:SetWidth(68 + w + 100)
		open:SetHeight(56)
		local s = people[spec.key] or {}
		people[spec.key] = s
		local shown
		local right = self.width - 4
		for _, list in ipairs(spec.lists) do
			local on = s.open == list.kind
			if on then shown = list end
			right = right - LIST_WIDTH
			self:Button(on and list.hide or list.text, right, start - 16, LIST_WIDTH, function ()
				s.open = not on and list.kind or nil
				if s.open then
					-- asked each time it opens: an event's people and the arena seasons' vendors come and go
					local ask = {}
					s.ask, s.found, s.failed = ask, nil, nil
					P.LoadVendors(list.kind, function (found)
						if s.ask ~= ask then return end
						s.found, s.failed = found, not found
						spec.redraw()
					end)
				end
				spec.redraw()
			end, list.tip):SetHeight(26)
			right = right - 8
		end
		self.y = start - POINTS_HEIGHT
		if spec.note then spec.note() end
		local closed = start - self.y + CARD_TOP + CARD_BOTTOM
		if shown then
			local mine = {}
			for _, v in ipairs(s.found or {}) do if J.VendorShown(v, spec.key) then table.insert(mine, v) end end
			if #mine > 0 then
				peopleRows(self, spec, shown, mine)
			else
				self:Line(s.found and #s.found > 0 and "None in this view." or s.found and shown.none or s.failed and "The " .. shown.who .. " couldn't be loaded. Close the list and open it again." or "Loading the " .. shown.who .. "...", GameFontHighlightSmall, 12, 0.8, 0.8, 0.8)
			end
		end
		self:Screens(self:Box(start), spec.screens, nil, shown and closed or nil)
	end

	-- A button placed at an exact spot.
	function pg:Button(text, x, top, w, onClick, tip, enabled)
		local b = buttons:Get()
		b:SetFrameLevel(content:GetFrameLevel() + 2)
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", content, "TOPLEFT", x, top)
		b:SetSize(w, 20)
		b:SetText(text)
		b:SetScript("OnClick", onClick)
		J.SetTooltip(b, tip or text)
		J.SetEnabled(b, enabled ~= false)
		-- the hover of a gray button says why it is off
		if b.SetMotionScriptsWhileDisabled then b:SetMotionScriptsWhileDisabled(true) end
		return b
	end

	return pg
end

-----------------------------------------
-- queues and statistics

-- Wintergrasp's card, for the Battlegrounds page (Chris, 2026-12-23: it is no world objective). Draws at x from pg.y down, w wide, and moves pg.y: its marks, who holds it, the battle timer, the Vault of Archavon, the workshops captured and towers destroyed (the Journal's own counts), and its achievements (box WG). data: the answer "pvp"; marks: { H = , A = }, the answers "marks"; ach: P.LoadAchievements's; redraw: draws the page again when the box opens or closes; figures, view: P.LoadFigures's answer (nil while it loads) and the view they are shown for. head(x, w): draws the title in place of the plain one, moves down past it (the page's Join buttons), and returns whether the card is open; a closed one ends there. Returns whether every achievement is earned, and whether the card is open. The page then makes the card frame (pg:Card) and puts pg:Screens with P.WINTERGRASP_SCREEN behind it.
P.WINTERGRASP_SCREEN = "Interface\\Glues\\LoadingScreens\\LoadScreenWintergrasp"

-- What pg:AchBox would count of entries in view, for a card whose box is closed away: done, total.
function P.CountBox(entries, view)
	local done, total = 0, 0
	for _, row in ipairs(J.Series.Rows(entries, view)) do
		local d, t = J.CountIn(row.entry, view)
		done, total = done + d, total + t
	end
	return done, total
end

-- Links side by side from pg.y down, each on the next line when it doesn't fit beside the one before. row.Finish() moves pg.y under them.
function P.LinkRow(pg, x, w)
	local cx, row = x, {}
	function row.Add(text, click, tip)
		local l = pg:Link(text, nil, click, tip, { cx, pg.y, w })
		local tw = l.text:GetStringWidth() + 14
		if cx > x and cx + tw > x + w then
			pg.y = pg.y - 18
			cx = x
			l:ClearAllPoints()
			l:SetPoint("TOPLEFT", pg.content, "TOPLEFT", cx, pg.y)
		end
		cx = cx + tw
	end
	function row.Finish() if cx > x then pg.y = pg.y - 18 end end
	return row
end

function P.WintergraspCard(pg, x, w, data, marks, ach, redraw, figures, view, head)
	local wg = data.wg or {}
	if not head then
		pg:Header("Wintergrasp", "wintergrasp", x, w)
	elseif not head(x, w) then
		local done, total = P.CountBox(ach.entries("WG"), ach.view)
		return total > 0 and done >= total, false
	end
	local row = P.LinkRow(pg, x, w)
	for _, c in ipairs(data.currencies) do
		if c.group == "WG" then row.Add(P.MarkCounts(c, marks, view), P.OpenCurrency(c.item), P.MarkTip(c.name)) end
	end
	row.Finish()
	if not wg.loaded then
		pg:Line("Off on this server.", GameFontHighlightSmall, x, 0.8, 0.8, 0.8, w)
	else
		pg:Line("Held by " .. P.Crest(wg.defender) .. " " .. P.FactionText(wg.defender) .. (wg.war and (". The battle is on: " .. J.Duration(P.Left(data, wg.seconds)) .. " left.") or (". Next battle in " .. J.Duration(P.Left(data, wg.seconds)) .. ".")), GameFontHighlight, x, nil, nil, nil, w)
		-- the character's own faction, whatever the view: it is who can enter
		local text = "|cffff5555Vault of Archavon: closed to your faction until it takes Wintergrasp.|r"
		if wg.war then
			text = "|cffff8040Vault of Archavon: closed while the battle is on.|r"
		elseif wg.defender == P.Own() then
			text = "|cff40ff40Vault of Archavon: open to your faction.|r"
		end
		pg:Line(text, GameFontHighlightSmall, x, nil, nil, nil, w)
	end
	if wg.locked then pg:Line(P.LockText(wg.era), GameFontHighlightSmall, x, nil, nil, nil, w) end
	pg:Line("Holding Wintergrasp opens the Vault of Archavon and the fortress vendors.", GameFontHighlightSmall, x, 0.92, 0.88, 0.78, w)
	local function capture(icon, id, label, text)
		local function value(v) return figures and J.Number(P.Figure(figures, id, v)) or "-" end
		return { icon, value(view), function (tip)
			tip:AddLine(label)
			tip:AddLine(text, 1, 1, 1, true)
			if view == "E" then
				for _, f in ipairs({ "H", "A" }) do tip:AddLine(P.FactionText(f) .. "  " .. value(f), 1, 1, 1) end
			end
		end }
	end
	pg:Stats({
		capture("workshops", P.OWN.WORKSHOPS, "Workshops Captured", "A workshop counts for every character standing at it when it turns to their side during a battle."),
		capture("towers", P.OWN.TOWERS, "Towers Destroyed", "A tower counts for whoever lands the last hit, siege engines included."),
	}, x, w)
	local box = pg:AchBox("pvpbg-WG", "Achievements", ach.entries("WG"), ach.view, x, redraw, w)
	local done, total = box:GetCounts()
	return total > 0 and done >= total, true
end

-- Joins the Wintergrasp battle or its queue (PVPW), alone or with the group; done gets the server's word (TofuBattlefieldJoin.h of mod-tofubots-adjustments, with "stage" and "bad"), or nil without an answer.
function P.JoinWintergrasp(group, done)
	J.Request("PVPW", { group and "G" or "S" }, function (result)
		done(result and tostring(result.meta[1] or "bad") or nil)
	end)
end

-- The character's battleground and arena queues, a line each.
function P.QueueLines()
	local out = {}
	if not GetBattlefieldStatus then return out end
	for i = 1, MAX_BATTLEFIELD_QUEUES or 2 do
		local ok, status, mapName, _, _, _, teamSize, rated = pcall(GetBattlefieldStatus, i)
		if ok and status and status ~= "none" and status ~= "error" then
			local name = mapName or "?"
			if (teamSize or 0) > 0 then name = string.format("%dv%d %s", teamSize, teamSize, rated and "rated arena" or "arena skirmish") end
			if status == "queued" then
				local waited = (GetBattlefieldTimeWaited and GetBattlefieldTimeWaited(i) or 0) / 1000
				local expected = (GetBattlefieldEstimatedWaitTime and GetBattlefieldEstimatedWaitTime(i) or 0) / 1000
				table.insert(out, string.format("|cff40ff40In queue:|r %s · %s waited%s", name, J.Duration(waited), expected > 0 and (" · about " .. J.Duration(expected) .. " expected") or ""))
			elseif status == "confirm" then
				table.insert(out, "|cffffd200Ready:|r " .. name .. " · enter from the minimap icon")
			elseif status == "active" then
				table.insert(out, "|cffffd200In battle:|r " .. name)
			end
		end
	end
	return out
end

-----------------------------------------
-- achievement boxes and mark chips

-- The client's name and icon of an achievement.
function P.AchievementInfo(id)
	if not GetAchievementInfo or not id or id == 0 then return nil end
	local ok, aid, name, points, completed, month, day, year, description, flags, icon = pcall(GetAchievementInfo, id)
	if not ok or not aid then return nil end
	return { name = name, points = points, description = description, icon = icon }
end


-- A battleground mark's text (Chris, 2026-12-24): its icon alone, how many this character has in white, and in parentheses the faction totals, Horde | Alliance on the account view, one faction's on the others (the character's own on Character). c a currency of the answer "pvp"; marks { H = , A = }, the answers "marks"; view E, H, A, or C.
function P.MarkCounts(c, marks, view)
	local icon = GetItemIcon and GetItemIcon(c.item)
	local parts = {}
	for _, f in ipairs(view == "E" and { "H", "A" } or { view == "C" and P.Own() or view }) do
		local m = marks and marks[f] and marks[f][c.item]
		table.insert(parts, "|cff" .. P.COLOR[f] .. J.Number(m and m.total or 0) .. "|r")
	end
	return (icon and ("|T" .. icon .. ":16:16|t") or c.name) .. " |cffffffff" .. J.Number(c.count or 0) .. "|r |cff9d9d9d(|r" .. table.concat(parts, "|cff9d9d9d | |r") .. "|cff9d9d9d)|r"
end

-- A mark chip's hover: only where to see it (Chris, 2026-12-21).
function P.MarkTip()
	return function (tip)
		tip:AddLine(P.CURRENCY_TIP, 1, 1, 1, true)
	end
end

-----------------------------------------
-- Buffian's tooltip lines

-- Two lines on the tooltip of every item the twink vendors sell (the server's item list, from TofuBuffVendorRanks.h): "Requires Level 19 or lower" (the server refuses use above 19) and "Requires Scout (Rank 1)" with the rank title of the character's own faction (the vendor refuses the purchase without that rank title or a higher one); wording Chris, 2026-12-21. Each is red when this character falls short. The server enforces both; these only show them. IsTitleKnown returns 1 or 0 in 3.3.5a, and 0 is true in Lua, so it is compared with 1.
local RED, WHITE = { 1, 0.125, 0.125 }, { 1, 1, 1 }
local function rankTooltip(tip)
	local _, itemLink = tip:GetItem()
	local id = itemLink and tonumber(itemLink:match("item:(%d+)"))
	local need = id and P.rankCache.items[id]
	if not need then return end
	local c = (UnitLevel("player") or 0) <= 19 and WHITE or RED
	tip:AddLine("Requires Level 19 or lower", c[1], c[2], c[3])
	if need > 0 then
		local held = false
		for r = need, 14 do
			local t = P.rankCache.ranks[r]
			if t and t.title and IsTitleKnown(t.title) == 1 then held = true break end
		end
		local t = P.rankCache.ranks[need]
		c = held and WHITE or RED
		tip:AddLine("Requires " .. ((t and t.name ~= "" and t.name ~= "-") and (t.name .. " (Rank " .. need .. ")") or ("Rank " .. need)), c[1], c[2], c[3])
	end
	tip:Show()
end
for _, tip in ipairs({ GameTooltip, ItemRefTooltip }) do
	if tip and tip.HookScript then tip:HookScript("OnTooltipSetItem", rankTooltip) end
end

-- An achievement earned here makes the boxes and the counts stale: they are asked for again at the next showing, and the counts now when a PvP sub-tab is open.
do
	local f = CreateFrame("Frame")
	f:RegisterEvent("ACHIEVEMENT_EARNED")
	f:SetScript("OnEvent", function ()
		P.Forget()
		lastCompletion = 0
		if currentKey then J.Debounce("pvpcompletion", 2, P.RefreshCompletion) end
	end)
end

-- The item list and the completion are asked for once after login, so the lines and the counts show before the tab is ever opened.
local asked = false
J.On("READY", function ()
	if asked then return end
	asked = true
	J.After(8, function ()
		P.LoadRank(P.Own(), function () end)
		P.RefreshCompletion()
	end)
end)

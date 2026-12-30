-- Journal data: asks the server for each part of the journal and keeps the answers.
-- Instance lists, boss lists and loot are kept across sessions until the server's data stamp
-- changes; abilities and what tokens turn into for the session (bosses can be seen casting new
-- abilities); a player's status and quests are always asked fresh, with a few seconds' grace for
-- redraws.

local J = Journal

local Unescape = J.Unescape

-- One request per key at a time; everyone asking meanwhile gets the same answer.
local inflight = {}
local function fetch(key, cmd, fields, parse, done, raw)
	if inflight[key] then
		table.insert(inflight[key], done)
		return
	end
	inflight[key] = { done }
	J.Request(cmd, fields, function (result, err)
		local waiting = inflight[key] or {}
		inflight[key] = nil
		local value = result and parse(result) or nil
		for _, fn in ipairs(waiting) do fn(value, err) end
	end, raw)
end
J.Fetch = fetch

-- A page's headings, asked again only after 5 seconds: out.list and out.byId of what read(row) makes of the rows of a letter, over what start(meta) gives. kept: the caller's table of answers by key; J.Outdate(kept) makes all of them old, and they are still there to draw from.
function J.FetchHeadings(kept, key, cmd, fields, letter, start, read, done, force)
	local have = kept[key]
	if not force and have and GetTime() - have.at < 5 then done(have.out) return end
	fetch(cmd .. key, cmd, fields, function (result)
		local out = start(result.meta)
		out.list, out.byId = {}, {}
		for _, r in ipairs(result.rows) do
			if r[1] == letter then
				local h = read(r)
				table.insert(out.list, h)
				out.byId[h.id] = h
			end
		end
		return out
	end, function (out)
		if out then kept[key] = { out = out, at = J.Now() } end
		done(out)
	end)
end
function J.Outdate(kept) for _, have in pairs(kept) do have.at = 0 end end

-----------------------------------------
-- instances

local instances, instanceList

-- The Dungeon Finder's info per LFG id: { name, typeID, ..., texture (10), ... }. FrameXML's
-- LFGDungeonInfo (what LFGGetDungeonInfoByID reads) is only filled once the Dungeon Finder list
-- has been opened, so ask the client for the same table ourselves.
local LFG_TEXTURE = 10
local lfgInfo

local function lfgTexture(lfgId)
	if not lfgId or lfgId == 0 then return nil end
	if not lfgInfo then
		lfgInfo = _G.LFGDungeonInfo
		if type(lfgInfo) ~= "table" and GetLFDChoiceInfo then
			local ok, info = pcall(GetLFDChoiceInfo, {})
			lfgInfo = ok and type(info) == "table" and info or nil
		end
		if not lfgInfo then return nil end
	end
	local entry = lfgInfo[lfgId]
	local texture = type(entry) == "table" and entry[LFG_TEXTURE]
	if type(texture) == "string" and texture ~= "" then return texture end
end

local function buildInstances(rows)
	local byId, list = {}, {}
	for _, r in ipairs(rows) do
		local kind = r[1]
		if kind == "I" then
			local inst = {
				id = r[2], map = r[3], raid = r[4] == 1, expansion = r[5], minLevel = r[6], maxLevel = r[7],
				targetLevel = r[8], lfgId = r[9], name = Unescape(tostring(r[10])), zone = Unescape(tostring(r[11] or "-")),
				low = (r[12] or 0) > 0 and r[12] or nil, high = (r[13] or 0) > 0 and r[13] or nil, -- Tofu: as the Pocket Portal has them
				wings = {}, variants = {},
			}
			inst.texture = lfgTexture(inst.lfgId)
			byId[inst.id] = inst
			table.insert(list, inst)
		elseif kind == "W" and byId[r[2]] then
			table.insert(byId[r[2]].wings, { index = r[3], lfgId = r[4], minLevel = r[5], maxLevel = r[6],
				name = Unescape(tostring(r[7])), targetLevel = tonumber(r[8]) })
		elseif kind == "V" and byId[r[2]] then
			table.insert(byId[r[2]].variants, { id = r[3], difficulty = r[4], expansion = r[5], players = r[6],
				minLevel = r[7], reqState = r[8], label = Unescape(tostring(r[9])) })
		end
	end
	for _, inst in ipairs(list) do
		table.sort(inst.wings, function (a, b) return a.index < b.index end)
		local tiers = {}
		for _, v in ipairs(inst.variants) do tiers[v.expansion] = true end
		inst.tiers = tiers
	end
	return byId, list
end

-- Calls done(byId, list) once the instance list is here.
function J.LoadInstances(done)
	if instances then done(instances, instanceList) return end
	local cache = J.Cache()
	if cache.list then
		instances, instanceList = buildInstances(cache.list)
		J.Fire("INSTANCES_LOADED")
		done(instances, instanceList)
		return
	end
	if not J.Has(J.HELLO_JOURNAL) then done(nil) return end
	fetch("D", "D", nil, function (result) return result.rows end, function (rows)
		if not rows then done(nil) return end
		J.Cache().list = rows
		instances, instanceList = buildInstances(rows)
		J.Fire("INSTANCES_LOADED")
		done(instances, instanceList)
	end)
end

function J.Instance(id)
	return instances and instances[id]
end

-- Journal.InstanceLevels' index (below), rebuilt from the list on the next call.
local levelsByLfg

J.On("CACHE_RESET", function ()
	instances, instanceList = nil, nil
	levelsByLfg = nil
end)

-- (Journal.InstanceLevels is the public one, by Dungeon Finder id.)
-- An instance's levels on a tier's tab: its own, or for a tab of another expansion (40 player
-- Onyxia and Naxxramas with the classic raids) that expansion's top level, as its raids have. The
-- best level is a dungeon's, "~32-40" across its wings when they differ.
local TOP_LEVEL = { [0] = 60, [1] = 70, [2] = 80 }
function J.TierLevels(inst, tier)
	if tier and inst.expansion ~= tier and TOP_LEVEL[tier] then
		return TOP_LEVEL[tier], TOP_LEVEL[tier], nil
	end
	local minLevel, maxLevel = inst.low or inst.minLevel, inst.high or inst.maxLevel
	if inst.raid or not inst.targetLevel or inst.targetLevel == 0 then return minLevel, maxLevel, nil end
	local lo, hi = inst.targetLevel, inst.targetLevel
	for _, w in ipairs(inst.wings) do
		if (w.targetLevel or 0) > 0 then lo, hi = math.min(lo, w.targetLevel), math.max(hi, w.targetLevel) end
	end
	return minLevel, maxLevel, lo == hi and ("~" .. lo) or ("~" .. lo .. "-" .. hi)
end

-- For other addons (Journal.API 3): an instance's levels as the journal shows them, by the
-- Dungeon Finder id of the instance or of one of its wings, nil while unknown (asking starts
-- loading the list). One entry per expansion it has tabs in (40 player Onyxia at 60, the Wrath one
-- at 80), oldest first: { expansion, raid, minLevel, maxLevel, best ("~31", "~32-40", nil for
-- raids), players (its largest tab), wings = { { name, minLevel, maxLevel, best } } }.
-- Journal.OnInstanceLevels(callback) calls back each time the list is loaded or reloaded.
local levelCallbacks = {}

local function indexLevels()
	levelsByLfg = {}
	for _, inst in ipairs(instanceList or {}) do
		local players = {}
		for _, v in ipairs(inst.variants) do
			local e = v.expansion or inst.expansion
			players[e] = math.max(players[e] or 0, tonumber(v.players) or 0)
		end
		players[inst.expansion] = players[inst.expansion] or 0
		local wings = {}
		for _, w in ipairs(inst.wings) do
			table.insert(wings, { name = w.name, minLevel = w.minLevel, maxLevel = w.maxLevel,
				best = (w.targetLevel or 0) > 0 and ("~" .. w.targetLevel) or nil })
		end
		local versions = {}
		for e, size in pairs(players) do
			local minLevel, maxLevel, best = J.TierLevels(inst, e ~= inst.expansion and e or nil)
			table.insert(versions, { expansion = e, raid = inst.raid, minLevel = minLevel, maxLevel = maxLevel,
				best = best, players = size > 0 and size or nil, wings = e == inst.expansion and wings or {} })
		end
		table.sort(versions, function (a, b) return a.expansion < b.expansion end)
		if (tonumber(inst.lfgId) or 0) > 0 then levelsByLfg[inst.lfgId] = versions end
		for _, w in ipairs(inst.wings) do
			if (tonumber(w.lfgId) or 0) > 0 then levelsByLfg[w.lfgId] = versions end
		end
	end
end

function Journal.InstanceLevels(lfgId)
	lfgId = tonumber(lfgId)
	if not lfgId then return nil end
	if not instances then
		if J.serverReady then J.LoadInstances(function () end) end
		return nil
	end
	if not levelsByLfg then indexLevels() end
	return levelsByLfg[lfgId]
end

function Journal.OnInstanceLevels(callback)
	if type(callback) == "function" then table.insert(levelCallbacks, callback) end
end

-----------------------------------------
-- quest drops (Journal.API 4)
--
-- For other addons: the items quests ask for that one kill of a creature can drop, with the chance
-- it drops each, worked out from the realm's loot tables like the boss loot. By creature entry;
-- nil while unknown (asking starts loading it, once per creature per session), {} when it drops
-- none. Each: { item = id, name = "Un'Goro Soil", chance = 32.18 (0-100), questOnly = true when it
-- only drops while you have the quest, conditional = true when it has extra drop conditions }.
-- Every quest item it drops, not only your quests': pick the ones your quest log needs.
-- Journal.OnCreatureQuestDrops(callback) calls callback(entry) when a creature's answer arrives.
local questDrops, questDropsAsked = {}, {}
local questDropCallbacks = {}

function Journal.CreatureQuestDrops(entry)
	entry = tonumber(entry)
	if not entry or entry <= 0 then return nil end
	local known = questDrops[entry]
	if known then return known end
	if questDropsAsked[entry] or not J.Has(J.HELLO_QUEST_DROPS) then return nil end
	questDropsAsked[entry] = true
	J.Request("UQ", { tostring(entry) }, function (result, err)
		if err or not result then
			questDropsAsked[entry] = nil   -- asked again on a later hover
			return
		end
		local list = {}
		for _, r in ipairs(result.rows) do
			local item, chance, flags = tonumber(r[1]), tonumber(r[2]), tonumber(r[3]) or 0
			if item and chance then
				table.insert(list, { item = item, name = J.Unescape(tostring(r[4] or "-")), chance = chance / 100,
					questOnly = bit.band(flags, 1) ~= 0, conditional = bit.band(flags, 4) ~= 0 })
			end
		end
		questDrops[entry] = list
		for _, callback in ipairs(questDropCallbacks) do callback(entry) end
	end)
	return nil
end

function Journal.OnCreatureQuestDrops(callback)
	if type(callback) == "function" then table.insert(questDropCallbacks, callback) end
end

J.On("INSTANCES_LOADED", function ()
	levelsByLfg = nil
	for _, callback in ipairs(levelCallbacks) do pcall(callback) end
end)

-- Another addon asked before the realm answered: load the list once it's there.
J.On("READY", function ()
	if #levelCallbacks > 0 and not instances then J.LoadInstances(function () end) end
end)

-- Tofu: the faction whose land an instance's entrance is in, "A" or "H"; nil in a contested zone.
local sideOf
function J.InstanceSide(inst)
	if not sideOf then
		sideOf = {}
		for _, z in pairs(J.WORLD_ZONES) do sideOf[z.name] = z.team end
	end
	return sideOf[inst.zone]
end

-- "Level 29-45": never the best level (Chris, 2026-12-30)
function J.LevelText(inst, tier)
	local minLevel, maxLevel = J.TierLevels(inst, tier)
	return minLevel == maxLevel and "Level " .. minLevel or "Level " .. minLevel .. "-" .. maxLevel
end

-- The tab of an instance to show for a tier: the one the era has opened, the later one when
-- several are open (25 player over 10), else the first.
-- An instance's quests for a tier's tab: in an instance with tabs in more than one expansion
-- (Onyxia, Naxxramas), the quests of that expansion's levels (up to 60, 61-70, 71-80).
function J.QuestsForTier(inst, tier, quests)
	if not quests or tier == nil then return quests end
	local mixed = false
	for _, v in ipairs(inst.variants) do
		if v.expansion ~= inst.expansion then mixed = true end
	end
	if not mixed then return quests end
	local out = {}
	for _, q in ipairs(quests) do
		local level = tonumber(q.level) or 0
		local band = level > 70 and 2 or level > 60 and 1 or 0
		if level <= 0 or band == tier then table.insert(out, q) end
	end
	return out
end

function J.VariantsFor(inst, tier)
	local out = {}
	for _, v in ipairs(inst.variants) do
		if tier == nil or v.expansion == tier then table.insert(out, v) end
	end
	return out
end

function J.Variant(inst, id)
	for _, v in ipairs(inst.variants) do
		if v.id == id then return v end
	end
end

function J.IsLocked(variant)
	return J.Has(J.HELLO_PROGRESSION) and (J.state or 18) < (variant.reqState or 0)
end

-- An instance is locked for a tier when every tab it has there is.
function J.InstanceLocked(inst, tier)
	local any = false
	for _, v in ipairs(J.VariantsFor(inst, tier)) do
		any = true
		if not J.IsLocked(v) then return false end
	end
	return any
end

-----------------------------------------
-- bosses

local function buildBosses(rows)
	local list = {}
	for _, r in ipairs(rows) do
		table.insert(list, { key = r[1], wing = r[2], display = r[3], rare = bit.band(r[4], 1) ~= 0,
			chest = bit.band(r[4], 2) ~= 0, difficulties = r[5], name = Unescape(tostring(r[6])),
			-- Tofu: no lockout knows it; and what sets it apart (J.BOSS_KIND), with the game event it comes with, the stages that meet it, and how to bring it
			unsaved = bit.band(r[4], 4) ~= 0, kind = tonumber(r[7]) or 0, event = tonumber(r[8]) or 0, from = tonumber(r[9]) or 0, till = tonumber(r[10]) or 255,
			how = J.NonEmpty(r[11] and Unescape(tostring(r[11]))) })
		-- Tofu: the bosses of a fight that has several: { { entry, name } }, nil for any other
		local members = {}
		for entry, name in tostring(r[12] or ""):gmatch("(%d+)/([^/]+)") do table.insert(members, { entry = tonumber(entry), name = Unescape(name) }) end
		if #members > 1 then list[#list].members = members end
	end
	return list
end

-- Tofu: what sets a boss apart from the others of its dungeon or raid (Chris, 2026-12-30), as src/JournalIndex.cpp sends it.
J.BOSS_KIND = { QUEST = 1, SUMMONED = 2, LIMITED = 3, PROGRESSION = 4 }
local BOSS_TAGS = { "Quest", "Summoned", nil, "|cffc299ffProgression|r" }
-- The word beside its name; nil for an ordinary one. A limited one's is when it comes: J.WhenEvent.
function J.BossTag(boss) return BOSS_TAGS[boss.kind or 0] end
-- Why this character can't meet it at its stage, or nil.
function J.BossStageText(boss)
	if J.StageLocked(boss.from) then return J.StageLine(boss.from) end
	if (boss.till or 255) < 255 and J.LeaveState(boss.till) == "gone" then return "Gone since progression stage " .. boss.till end
end

local bosses = {}
function J.LoadBosses(inst, done)
	if bosses[inst.id] then done(bosses[inst.id]) return end
	local cache = J.Cache()
	if cache.bosses[inst.id] then
		bosses[inst.id] = buildBosses(cache.bosses[inst.id])
		done(bosses[inst.id])
		return
	end
	fetch("B" .. inst.id, "B", { tostring(inst.id) }, function (result) return result.rows end, function (rows)
		if not rows then done(nil) return end
		J.Cache().bosses[inst.id] = rows
		bosses[inst.id] = buildBosses(rows)
		done(bosses[inst.id])
	end)
end

J.On("CACHE_RESET", function () bosses = {} end)

-- Is the boss fought on this tab? Seeded tabs (40 player) follow the normal encounter list.
function J.BossOnVariant(boss, variant)
	local d = variant.id >= 100 and 0 or variant.difficulty
	return bit.band(boss.difficulties, 2 ^ d) ~= 0
		or (variant.id >= 100 and bit.band(boss.difficulties, 2 ^ variant.difficulty) ~= 0)
end

-----------------------------------------
-- the player's status: lockouts, era locks, requirements

local status, statusAt = {}, {}
function J.LoadStatus(inst, done, force)
	if not force and status[inst.id] and GetTime() - statusAt[inst.id] < 5 then done(status[inst.id]) return end
	fetch("S" .. inst.id, "S", { tostring(inst.id) }, function (result)
		local out = { state = tonumber(result.meta[2]) or 18, variants = {}, requirements = {} }
		for _, r in ipairs(result.rows) do
			if r[1] == "V" then
				out.variants[r[2]] = { locked = r[3] == 1, reqState = r[4], saved = r[5] == 1, resetIn = r[6], killed = r[7] or 0,
					at = GetTime() }
			elseif r[1] == "R" then
				out.requirements[r[2]] = out.requirements[r[2]] or {}
				local function str(v) return Unescape(tostring(v or "-")) end
				-- What it is, and where to get it (see Index::HandleStatus): source G giver, Q quest
				-- reward, D drop, V vendor, B boss.
				table.insert(out.requirements[r[2]], { kind = r[3], id = r[4], have = r[5] == 1, name = str(r[6]),
					optional = r[7] == 1, source = tostring(r[8] or "-"), sourceId = tonumber(r[9]) or 0,
					sourceName = str(r[10]), where = str(r[11]), inst = tonumber(r[12]) or 0, boss = tonumber(r[13]) or 0,
					text = str(r[14]), note = str(r[15]) })
			end
		end
		return out
	end, function (value)
		if value then
			status[inst.id], statusAt[inst.id] = value, GetTime()
			J.state = value.state
		end
		done(value)
	end)
end

J.On("LOCKOUTS_CHANGED", function ()
	for k in pairs(statusAt) do statusAt[k] = 0 end
	J.Fire("STATUS_STALE")
end)

function J.Killed(st, variant, boss)
	local v = st and st.variants[variant.id]
	if not v or not v.saved or boss.key >= 32 then return false end
	return bit.band(v.killed, 2 ^ boss.key) ~= 0
end

-----------------------------------------
-- Tofu: bosses and rares defeated at least once, on any difficulty (DNG, src/JournalTofuCounts.cpp). Rares count like bosses (Chris, 2026-12-29).

local VIEW_FIELD = { C = "viewer", H = "horde", A = "alliance" }
local RARE_KEYS = 100 -- a rare's boss key less this is its bit
J.RegisterViews("dungeons", { E = true, H = true, A = true, C = true })

local kills, killsAt
-- Calls done(kills) with { [instance] = { bosses = masks, rares = masks, rareEncounters, madeFor = { [variant] = players } } }, or nil from a server without it. masks: { counted, viewer, horde, alliance, both }, bits by boss key, a rare's less 100 (both: a boss with a version for each faction). fresh asks again, at most every few seconds; else the last answer will do.
function J.LoadBossKills(done, fresh)
	if kills and (not fresh or GetTime() - killsAt < 5) then done(kills) return end
	fetch("DNG", "DNG", nil, function (result)
		local out = {}
		local function masks(r, at, both)
			local function n(i) return tonumber(r[i]) or 0 end
			return { counted = n(at), viewer = n(at + 1), horde = n(at + 2), alliance = n(at + 3), both = both }
		end
		for _, r in ipairs(result.rows) do
			if r[1] ~= "S" then
				local encounters = tonumber(r[11]) or 0
				local k = { bosses = masks(r, 2, tonumber(r[6]) or 0), rares = masks(r, 7, 0), rareEncounters = encounters, madeFor = {} }
				k.bosses.counted = bit.bor(k.bosses.counted, encounters)
				out[tonumber(r[1]) or 0] = k
			end
		end
		for _, r in ipairs(result.rows) do
			if r[1] == "S" and out[r[2]] then out[r[2]].madeFor[r[3]] = r[4] end
		end
		return out
	end, function (value)
		if value then
			local first = kills == nil
			kills, killsAt = value, GetTime()
			if first or fresh then J.Fire("BOSS_KILLS") end
		end
		done(kills)
	end)
end
J.On("LOCKOUTS_CHANGED", function () if killsAt then killsAt = -100 end end)
J.On("CACHE_RESET", function () kills = nil end)

-- What a view's characters have defeated, as a mask. The account view: any of them, and for a boss with a version for each faction both of them (Chris, 2026-12-26).
local function defeated(k, view)
	if view == "E" then return bit.bor(k.horde, k.alliance) - bit.band(bit.bor(k.horde, k.alliance), k.both) + bit.band(bit.band(k.horde, k.alliance), k.both) end
	return k[VIEW_FIELD[view]]
end

-- A boss's masks and its bit in them.
local function placeOf(inst, boss)
	local k = kills and kills[inst.id]
	if not k then return nil end
	if boss.key < 32 then return k.bosses, 2 ^ boss.key end
	local at = boss.key - RARE_KEYS
	if at < 0 or at > 31 then return nil end
	return k.rares, 2 ^ at
end

-- Whether a boss has a Horde and an Alliance version.
function J.BossTwoSided(inst, boss)
	local k, mask = placeOf(inst, boss)
	return k ~= nil and bit.band(k.both, mask) ~= 0
end

-- Whether a view's characters have defeated a boss or a rare; nil while unknown.
function J.BossDefeated(inst, boss, view)
	local k, mask = placeOf(inst, boss)
	if not k or bit.band(k.counted, mask) == 0 then return nil end
	return bit.band(defeated(k, view), mask) ~= 0
end

-- A rare of the list, or an encounter that is a rare by rank, such as Lorgus Jett.
function J.IsRareBoss(inst, boss)
	local k = kills and kills[inst.id]
	return boss.rare or k ~= nil and boss.key < 32 and bit.band(k.rareEncounters, 2 ^ boss.key) ~= 0
end

local function bitsIn(mask)
	local n = 0
	for i = 0, 31 do if bit.band(mask, 2 ^ i) ~= 0 then n = n + 1 end end
	return n
end

-- Bosses and rares defeated and in all, of one instance in a view; only = "bosses" leaves the rares out. nil while unknown.
function J.BossCount(inst, view, only)
	local k = kills and kills[inst.id]
	if not k then return nil end
	local counted = k.bosses.counted
	if only then counted = counted - bit.band(counted, k.rareEncounters) end
	local done, total = bitsIn(bit.band(defeated(k.bosses, view), counted)), bitsIn(counted)
	if not only then done, total = done + bitsIn(bit.band(defeated(k.rares, view), k.rares.counted)), total + bitsIn(k.rares.counted) end
	return done, total
end

-- What that count is of: "Bosses", or "Bosses and rares" where there are any.
function J.BossCountName(inst)
	local k = kills and kills[inst.id]
	return k and (k.rares.counted ~= 0 or k.rareEncounters ~= 0) and "Bosses and rares" or "Bosses"
end

-- The same as text, "4/6", a faction's in its color, and whether it is full; nil while unknown or with no boss that counts.
function J.BossCountText(inst, view)
	local done, total = J.BossCount(inst, view)
	if not done or total == 0 then return nil end
	return "|cff" .. (J.FACTION_COLOR[view] or "ffffff") .. done .. "/" .. total .. "|r", done >= total
end

-- How many players a mode is made for: "1-10M (5M stock)", without the second part where it is as many as it lets in.
function J.ModeSizeText(inst, variant)
	local k = kills and kills[inst.id]
	local stock = k and k.madeFor[variant.id]
	return "1-" .. variant.players .. "M" .. (stock and stock ~= variant.players and " (" .. stock .. "M stock)" or "")
end

-- The sub-tab's label.
local function reportBosses(list)
	local view, done, total = J.ViewFor("dungeons"), 0, 0
	for _, inst in ipairs(list) do
		local d, t = J.BossCount(inst, view)
		done, total = done + (d or 0), total + (t or 0)
	end
	if total > 0 then J.ReportProgress("dungeons", view, done, total, "Bosses and rares defeated at least once, on any difficulty. A fight that differs for Horde and Alliance needs both on the Account view.") end
end
J.On("BOSS_KILLS", function () J.LoadInstances(function (_, list) if list then reportBosses(list) end end) end)
J.On("MASTER_VIEW", function () if kills then J.LoadInstances(function (_, list) if list then reportBosses(list) end end) end end)

-----------------------------------------
-- abilities (this session)

local function parseUnits(result)
	-- units.rewards: lines on what the boss gives besides its loot.
	local units, byEntry = { rewards = {} }, {}
	for _, r in ipairs(result.rows) do
		if r[1] == "U" then
			local u = { entry = r[2], level = r[3], rank = r[4], health = r[5], add = r[6] == 1,
				name = Unescape(tostring(r[7])), spells = {} }
			byEntry[u.entry] = u
			table.insert(units, u)
		elseif r[1] == "S" and byEntry[r[2]] then
			-- r[6]: the server's description, for a spell whose tooltip has none
			table.insert(byEntry[r[2]].spells, { spell = r[3], tags = r[4], castMs = r[5],
				text = J.NonEmpty(r[6] and Unescape(tostring(r[6]))) })
		elseif r[1] == "N" and byEntry[r[2]] then
			for _, s in ipairs(byEntry[r[2]].spells) do
				if s.spell == r[3] then s.note = J.NonEmpty(Unescape(tostring(r[4] or "-"))) end
			end
		elseif r[1] == "E" and byEntry[r[2]] then
			byEntry[r[2]].enrage = { spell = r[3], seconds = r[4] }
		elseif r[1] == "R" and J.NonEmpty(Unescape(tostring(r[2] or "-"))) then
			table.insert(units.rewards, Unescape(tostring(r[2])))
		end
	end
	return units
end

local abilities = {}
local function loadUnits(key, cmd, fields, done)
	if abilities[key] then done(abilities[key]) return end
	fetch(cmd .. key, cmd, fields, parseUnits, function (units)
		if units then abilities[key] = units end
		done(units)
	end)
end
function J.LoadAbilities(inst, boss, variant, done)
	loadUnits(inst.id .. ":" .. boss.key .. ":" .. variant.id, "A", { tostring(inst.id), tostring(boss.key), tostring(variant.id) }, done)
end
-- Tofu: a world boss's.
function J.LoadBossAbilities(creature, done)
	loadUnits("W" .. creature, "INSA", { tostring(creature) }, done)
end

-----------------------------------------
-- Tofu: the numbers of a fight, what the group does to them, a rare's places, and trash drops (src/JournalTofuInstance.cpp and JournalTofuInstancePlaces.cpp). A server without a command gives nil.

-- A fight by creature: { low, high, health, mana, armor, hitLow, hitHigh, every, school, offHand, add, name, resists = { { school, value } }, immune = { mechanics, others, schools } or nil, parts = { [spell] = { { kind, from, to, school, every, lasts, radius, follows } } } }.
local function parseFight(result)
	local out = {}
	for _, r in ipairs(result.rows) do
		local n = out[r[2]]
		if r[1] == "C" then
			out[r[2]] = { low = r[3], high = r[4], health = r[5], mana = r[6], armor = r[7], hitLow = r[8], hitHigh = r[9], every = r[10], school = r[11], offHand = r[12] == 1, add = r[13] == 1, name = Unescape(tostring(r[14])), resists = {}, parts = {} }
		elseif n and r[1] == "R" then
			table.insert(n.resists, { school = r[3], value = r[4] })
		elseif n and r[1] == "I" then
			n.immune = { mechanics = r[3], others = r[4], schools = r[5] }
		elseif n and r[1] == "D" then
			n.parts[r[3]] = n.parts[r[3]] or {}
			table.insert(n.parts[r[3]], { kind = r[4], from = r[5], to = r[6], school = r[7], every = r[8], lasts = r[9], radius = r[10], follows = r[11] == 1 })
		end
	end
	return out
end

local fights = {}
-- cmd "INSN" with { instance, boss, variant }, or "INSC" with { creature } for a world boss.
function J.LoadFight(cmd, fields, done)
	for i, v in ipairs(fields) do fields[i] = tostring(v) end
	local key = cmd .. table.concat(fields, ":")
	if fights[key] then done(fights[key]) return end
	fetch(key, cmd, fields, parseFight, function (fight)
		if fight then fights[key] = fight end
		done(fight)
	end)
end

-- When a fight's creatures do what, by creature: { timers = { [spell] = { first, firstTo, again, againTo } } (milliseconds; nil: unknown; again 0: only once), marks = { { health, spells = { spell, ... } } } from high to low, phases = { { creature, number, health (nil: something else starts it), name, spells, note } } }. cmd "INSF" with { instance, boss, variant }, or "INSW" with { creature }.
local function parseTimes(result)
	local out = {}
	local function spells(text)
		local list = {}
		for id in tostring(text or "-"):gmatch("%d+") do table.insert(list, tonumber(id)) end
		return list
	end
	for _, r in ipairs(result.rows) do
		local t = out[r[2]] or { timers = {}, marks = {}, phases = {} }
		out[r[2]] = t
		if r[1] == "T" then
			t.timers[r[3]] = { first = tonumber(r[4]), firstTo = tonumber(r[5]), again = tonumber(r[6]), againTo = tonumber(r[7]) }
		elseif r[1] == "M" then
			table.insert(t.marks, { health = r[3], spells = spells(r[4]) })
		elseif r[1] == "H" then
			table.insert(t.phases, { creature = r[2], number = r[3], health = tonumber(r[4]), name = Unescape(tostring(r[5])), spells = spells(r[6]), note = J.NonEmpty(Unescape(tostring(r[7] or "-"))) })
		end
	end
	return out
end

local times = {}
function J.LoadFightTimes(cmd, fields, done)
	for i, v in ipairs(fields) do fields[i] = tostring(v) end
	local key = cmd .. table.concat(fields, ":")
	if times[key] then done(times[key]) return end
	fetch(key, cmd, fields, parseTimes, function (value)
		if value then times[key] = value end
		done(value)
	end)
end

-- What the number of players does in a mode: { now, inside, madeFor, most, rows = { [players] = { health, damage, mana } } }, with rows only where it does something. Asked again after a few seconds, because the group changes.
local scales, scalesAt = {}, {}
function J.LoadScale(inst, variant, done)
	local key = inst.id .. ":" .. variant.id
	if scales[key] and GetTime() - scalesAt[key] < 3 then done(scales[key]) return end
	fetch("INSG" .. key, "INSG", { tostring(inst.id), tostring(variant.id) }, function (result)
		local m = result.meta
		local out = { now = tonumber(m[1]) or 1, inside = tonumber(m[2]) == 1, madeFor = tonumber(m[3]) or 0, most = tonumber(m[4]) or 0, rows = {} }
		for _, r in ipairs(result.rows) do out.rows[r[1]] = { health = r[2] / 1000, damage = r[3] / 1000, mana = r[4] / 1000 } end
		return out
	end, function (scale)
		if scale then scales[key], scalesAt[key] = scale, GetTime() end
		done(scale)
	end)
end

local places = {}
-- Where a rare of an instance can stand in a mode and at this character's stage, likeliest first: { { chance (hundredths of a percent, as J.Chance takes it), other = who stands there otherwise, or nil, x, y, z } }.
function J.LoadRarePlaces(inst, boss, variant, done)
	local function pick(rows)
		local list, d, stage = {}, variant.id >= 100 and 0 or variant.difficulty, J.state or 18
		for _, r in ipairs(rows) do
			if r[1] == "S" and r[2] == boss.key and bit.band(r[4], 2 ^ d) ~= 0 and stage >= r[9] and stage < r[10] then
				table.insert(list, { x = r[5], y = r[6], z = r[7], chance = r[8] * 10, other = r[11] ~= 0 and J.NonEmpty(Unescape(tostring(r[12] or "-"))) or nil })
			end
		end
		table.sort(list, function (a, b)
			if a.chance ~= b.chance then return a.chance > b.chance end
			if a.x ~= b.x then return a.x < b.x end
			return a.y < b.y
		end)
		return list
	end
	if places[inst.id] then done(pick(places[inst.id])) return end
	fetch("INSP" .. inst.id, "INSP", { tostring(inst.id) }, function (result) return result.rows end, function (rows)
		if rows then places[inst.id] = rows end
		done(rows and pick(rows))
	end)
end

-----------------------------------------
-- loot (kept with the stamp)

local function buildLoot(rows)
	local list = {}
	for _, r in ipairs(rows) do
		table.insert(list, { item = r[1], chance = r[2], flags = r[3], minCount = r[4], maxCount = r[5], quality = r[6],
			class = r[7], subclass = r[8], invType = r[9], ilvl = r[10], reqLevel = r[11], boss = r[12],
			name = Unescape(tostring(r[13])), classes = r[14] or 0,
			-- the progression stages it drops at: from era on, and no longer at ends (0: for good)
			era = r[15] or 0, ends = (r[16] or 255) < 255 and r[16] or 0 })
	end
	return list
end

local loot = {}
local function loadLoot(key, cmd, fields, done)
	if loot[key] then done(loot[key]) return end
	local cache = J.Cache()
	if cache.loot[key] then
		loot[key] = buildLoot(cache.loot[key])
		done(loot[key])
		return
	end
	fetch(cmd .. key, cmd, fields, function (result)
		return result.rows
	end, function (rows)
		if not rows then done(nil) return end
		J.Cache().loot[key] = rows
		loot[key] = buildLoot(rows)
		done(loot[key])
	end)
end
function J.LoadLoot(inst, bossKey, variant, done)
	loadLoot(inst.id .. ":" .. bossKey .. ":" .. variant.id, "L", { tostring(inst.id), tostring(bossKey), tostring(variant.id) }, done)
end
-- Tofu: a world boss's.
function J.LoadBossLoot(creature, done)
	loadLoot("W" .. creature, "INSL", { tostring(creature) }, done)
end

-- Tofu: what only the other creatures of an instance drop, as loot; boss is the creature likeliest to drop it, kinds how many kinds do. Second value: { [creature] = { name, count } }.
local trash = {}
function J.LoadTrash(inst, variant, done)
	local key = inst.id .. ":" .. variant.id
	if trash[key] then done(trash[key].items, trash[key].from) return end
	fetch("INST" .. key, "INST", { tostring(inst.id), tostring(variant.id) }, function (result)
		local rows, kinds, from = {}, {}, {}
		for _, r in ipairs(result.rows) do
			local letter = table.remove(r, 1)
			if letter == "I" then
				table.insert(rows, r)
				kinds[#rows] = r[17]
			elseif letter == "C" then
				from[r[1]] = { count = r[2], name = Unescape(tostring(r[3])) }
			end
		end
		local items = buildLoot(rows)
		for i, item in ipairs(items) do item.kinds = kinds[i] end
		return { items = items, from = from }
	end, function (value)
		if value then trash[key] = value end
		done(value and value.items, value and value.from)
	end)
end

J.On("CACHE_RESET", function () loot = {} ; abilities = {} ; fights, times, places, trash, scales = {}, {}, {}, {}, {} end)

-----------------------------------------
-- tokens: what one turns into (this session)

local tokens = {}
J.On("CACHE_RESET", function () tokens = {} end)

function J.TokenResults(item)
	return tokens[item]
end

function J.LoadTokens(item, done)
	if tokens[item] then done(tokens[item]) return end
	fetch("K" .. item, "K", { tostring(item) }, function (result)
		local list = {}
		for _, r in ipairs(result.rows) do
			table.insert(list, { item = r[1], classes = r[2], kind = r[3], quality = r[4], ilvl = r[5],
				name = Unescape(tostring(r[6] or "-")) })
		end
		return list
	end, function (list)
		if list then tokens[item] = list end
		done(list)
	end)
end

-----------------------------------------
-- quests (fresh)

-- Q and R rows (and the Quests tab's C rows, the heading a search result is under, and S rows,
-- where a quest's chain starts) into quests, in the order the server sent them. Tofu: B rows (a
-- breadcrumb into the quest's chain) into q.breadcrumbs, a T row (the quest a breadcrumb leads to)
-- into q.leadsTo. Tofu: the S row's group (the chain's first quest at startup) into q.group, and
-- N rows (a chain's name) into q.chainName. Tofu: the V row, who can do the quest and until when:
-- q.team ("A", "H", or nil), q.races and q.classes (masks, 0 for no limit of their own), q.endStage
-- (the progression stage it goes away at), q.endLevel (the highest level it can be done at), q.type
-- (the server's quest type; 1001 to 1003 for the Dungeon Finder's), q.bits (1 not for this character,
-- 2 missed by this character only, 4 a world event's, 8 not on offer today; on the Account view, 16 counts once
-- for each faction, 32 done on Alliance, 64 done on Horde), q.half ("A" or "H": the one faction that has done a
-- quest that counts for both), q.doneBy, and q.doneCount.
local function parseQuests(rows)
	local list, byId, headingOf, chainNames, areaNames = {}, {}, {}, {}, {}
	local function items(text, into)
		if type(text) ~= "string" then return end
		for id, n in text:gmatch("(%d+)%*(%d+)") do table.insert(into, { id = tonumber(id), n = tonumber(n) }) end
	end
	for _, r in ipairs(rows) do
		if r[1] == "Q" then
			local q = { id = r[2], state = r[3], level = r[4], minLevel = r[5], flags = r[6], xp = r[7], money = r[8],
				giverKind = r[9], giverEntry = r[10], name = Unescape(tostring(r[11])), giver = Unescape(tostring(r[12] or "-")),
				where = Unescape(tostring(r[13] or "-")), step = tonumber(r[14]) or 0, era = tonumber(r[15]) or 0,
				heading = headingOf[r[2]], rewards = {}, choices = {} }
			byId[q.id] = q
			table.insert(list, q)
		elseif r[1] == "R" and byId[r[2]] then
			items(r[3], byId[r[2]].rewards)
			items(r[4], byId[r[2]].choices)
		elseif r[1] == "C" then
			headingOf[r[2]] = r[3]
		elseif r[1] == "S" and byId[r[2]] then
			local q = byId[r[2]]
			q.steps = tonumber(r[4]) or 0
			q.start = { id = r[3], giverKind = tostring(r[5] or "-"), name = Unescape(tostring(r[6])),
				giver = Unescape(tostring(r[7] or "-")), where = Unescape(tostring(r[8] or "-")) }
			q.group = tonumber(r[9]) or r[3]
		elseif r[1] == "N" then
			chainNames[r[2]] = Unescape(tostring(r[3]))
		elseif r[1] == "B" and byId[r[2]] then
			local q = byId[r[2]]
			q.breadcrumbs = q.breadcrumbs or {}
			table.insert(q.breadcrumbs, { id = r[3], state = r[4], giverKind = tostring(r[5] or "-"),
				name = Unescape(tostring(r[6])), giver = Unescape(tostring(r[7] or "-")),
				where = Unescape(tostring(r[8] or "-")), into = r[9] })
		elseif r[1] == "V" and byId[r[2]] then
			local q = byId[r[2]]
			q.team = (r[3] == "A" or r[3] == "H") and r[3] or nil
			q.races, q.classes = tonumber(r[4]) or 0, tonumber(r[5]) or 0
			q.endStage, q.endLevel = tonumber(r[6]) or 0, tonumber(r[7]) or 0
			q.type, q.bits = tonumber(r[8]) or 0, tonumber(r[9]) or 0
			local alliance, horde = bit.band(q.bits, 32) ~= 0, bit.band(q.bits, 64) ~= 0
			if bit.band(q.bits, 16) ~= 0 and alliance ~= horde then q.half = alliance and "A" or "H" end
			q.doneBy, q.doneCount = J.NonEmpty(Unescape(tostring(r[10] or "-"))), tonumber(r[11]) or 0
			q.area, q.unobtainable = tonumber(r[12]) or 0, tonumber(r[13]) or 0
		elseif r[1] == "O" and byId[r[2]] then
			-- the versions of a quest that progression swaps, this one among them, the earliest first
			local q = byId[r[2]]
			q.versions = q.versions or {}
			table.insert(q.versions, { id = r[3], era = tonumber(r[4]) or 0, endStage = tonumber(r[5]) or 0, state = tonumber(r[6]) or 0, level = tonumber(r[7]) or 0 })
		elseif r[1] == "H" then
			areaNames[r[2]] = Unescape(tostring(r[3] or "-"))
		elseif r[1] == "T" and byId[r[2]] then
			byId[r[2]].leadsTo = { id = r[3], name = Unescape(tostring(r[4])) }
		elseif r[1] == "W" and byId[r[2]] then
			local keys = {}
			for key in tostring(r[3]):gmatch("%d+") do keys[tonumber(key)] = true end
			byId[r[2]].bosses = keys -- Tofu: the keys of the bosses of its instance that it is about
		end
	end
	for _, q in ipairs(list) do
		q.areaName = J.NonEmpty(areaNames[q.area or 0])
		if q.group then q.chainName = chainNames[q.group] or (q.start and q.start.name) end
	end
	return list
end

local quests, questsAt = {}, {}
function J.LoadQuests(inst, done, force)
	if not force and quests[inst.id] and GetTime() - questsAt[inst.id] < 5 then done(quests[inst.id]) return end
	fetch("Q" .. inst.id, "Q", { tostring(inst.id) }, function (result)
		return parseQuests(result.rows)
	end, function (list)
		if list then quests[inst.id], questsAt[inst.id] = list, GetTime() end
		done(list)
	end)
end

-- Tofu: every request below takes the view whose quests are listed and counted ("C", "E", "A", "H";
-- nil is "C") and the order of the headings ("S" by source, "Z" by zone; nil is "S"). Answers are kept
-- per view and order. resets: only the daily and weekly quests.
local function look(view, order, resets)
	view, order = view or "C", order or "S"
	return { view, order, resets and "R" or nil }, view .. order .. (resets and "R" or "")
end

-- The Quests tab's headings: { list = { { group, id, total, countable, done, era, low, high, name, territory } }, here = id }.
-- territory (Tofu): "A" or "H" for a faction's zone, nil for a contested one or no zone.
local headings = {}
function J.LoadQuestHeadings(done, force, view, order)
	if not J.Has(J.HELLO_QUESTS) then done(nil) return end
	local fields, key = look(view, order)
	J.FetchHeadings(headings, key, "G", fields, "G", function (meta) return { here = tonumber(meta[2]) or 0 } end, function (r)
		return { group = tostring(r[2]), id = r[3], total = r[4], countable = r[5], done = r[6], era = r[7],
			low = r[8], high = r[9], name = Unescape(tostring(r[10] or "-")),
			territory = (r[11] == "A" or r[11] == "H") and r[11] or nil }
	end, done, force)
end

-- Every quest under a heading (list.total: how many there are, when the server sent fewer).
local headingQuests, headingQuestsAt = {}, {}
function J.LoadHeadingQuests(id, done, force, view, order, resets)
	if not J.Has(J.HELLO_QUESTS) then done(nil) return end
	local fields, key = look(view, order, resets)
	key = id .. key
	table.insert(fields, 1, tostring(id))
	if not force and headingQuests[key] and GetTime() - headingQuestsAt[key] < 5 then done(headingQuests[key]) return end
	fetch("Z" .. key, "Z", fields, function (result)
		local list = parseQuests(result.rows)
		-- A very long heading is cut short: how many it has.
		list.total = tonumber(result.meta[3]) or #list
		return list
	end, function (list)
		if list then headingQuests[key], headingQuestsAt[key] = list, J.Now() end
		done(list)
	end)
end

-- Quests by name, each with the heading it's under.
function J.SearchQuests(text, done, view, order, resets)
	text = (text or ""):gsub("[:;|]", " "):match("^%s*(.-)%s*$")
	if #text < 3 or not J.Has(J.HELLO_QUESTS) then done(nil) return end
	local fields, key = look(view, order, resets)
	table.insert(fields, 1, text)
	fetch("X" .. key .. text:lower(), "X", fields, function (result)
		return parseQuests(result.rows)
	end, done)
end

-- One quest, with the heading it's under (q.heading), or nil when the Quests tab doesn't list it.
function J.FindQuest(id, done, view, order)
	if not J.Has(J.HELLO_QUEST_LINKS) then done(nil) return end
	local fields, key = look(view, order)
	table.insert(fields, 1, tostring(id))
	fetch("I" .. id .. key, "I", fields, function (result)
		return parseQuests(result.rows)
	end, function (list)
		done(list and list[1] and list[1].heading and list[1] or nil)
	end)
end

-- Tofu: the daily and weekly quests a view lists, and who of its characters did them since the last reset (QSTR, src/JournalQuests.cpp):
-- { characters = { { guid, name, class, race, team ("A" or "H") } }, me = guid, headings = { [id] = { quest, ... } }, state = { [quest] = this character's own state }, done = { [quest] = { [guid] = true } }, dailyAt, weeklyAt = GetTime() of the next resets }.
-- nil with the server's error when it has no answer; "bad" or "unknown" is a server older than this.
local resets, resetsAt = {}, {}
function J.LoadQuestResets(done, force, view, order)
	if not J.Has(J.HELLO_QUESTS) then done(nil) return end
	local fields, key = look(view, order)
	if not force and resets[key] and GetTime() - resetsAt[key] < 5 then done(resets[key]) return end
	fetch("QSTR" .. key, "QSTR", fields, function (result)
		local out = { characters = {}, me = tonumber(result.meta[4]) or 0, headings = {}, state = {}, done = {}, sets = {}, setsOf = {}, names = {} }
		out.weeklyAt = J.Now() + (tonumber(result.meta[2]) or 0)
		out.dailyAt = J.Now() + (tonumber(result.meta[3]) or 0)
		for _, r in ipairs(result.rows) do
			if r[1] == "C" then
				table.insert(out.characters, { guid = r[2], name = Unescape(tostring(r[3])), class = tonumber(r[4]) or 0, race = tonumber(r[5]) or 0, team = r[6] == "H" and "H" or "A" })
			elseif r[1] == "L" then
				local quests = out.headings[r[2]] or {}
				out.headings[r[2]] = quests
				for i = 3, #r do
					local id, state = tostring(r[i]):match("^(%d+)/(%d+)$")
					if id then
						table.insert(quests, tonumber(id))
						out.state[tonumber(id)] = tonumber(state)
					end
				end
			elseif r[1] == "D" then
				for i = 3, #r do
					out.done[r[i]] = out.done[r[i]] or {}
					out.done[r[i]][r[2]] = true
				end
			elseif r[1] == "S" then -- quests of which a character can do one a day or a week
				local set = out.sets[r[2]] or {}
				out.sets[r[2]] = set
				for i = 3, #r do
					table.insert(set, r[i])
					out.setsOf[r[i]] = out.setsOf[r[i]] or {}
					if out.setsOf[r[i]][#out.setsOf[r[i]]] ~= r[2] then table.insert(out.setsOf[r[i]], r[2]) end
				end
			elseif r[1] == "N" then
				out.names[r[2]] = Unescape(tostring(r[3]))
			end
		end
		return out
	end, function (out, err)
		if out then resets[key], resetsAt[key] = out, J.Now() end
		done(out, err)
	end)
end

J.On("QUESTS_CHANGED", function ()
	for k in pairs(resetsAt) do resetsAt[k] = 0 end
	for k in pairs(questsAt) do questsAt[k] = 0 end
	for k in pairs(headingQuestsAt) do headingQuestsAt[k] = 0 end
	J.Outdate(headings)
	J.Fire("QUESTS_STALE")
end)

-- The page of a target, from the four fields the server writes for it (JournalTofuTargets.h) from r[at] on: { open = fn, tip, and in an instance: instance, boss (its key, or nil) }, nil without one. An older server sends none.
function J.TargetPage(r, at)
	local instance, boss, variant, world = tonumber(r[at]) or 0, tonumber(r[at + 1]) or 0, tonumber(r[at + 2]) or 0, tonumber(r[at + 3]) or 0
	if world > 0 then
		return { tip = "Click to open this world boss.", open = function () J.OpenWorldBoss(world) end }
	elseif instance > 0 then
		return { instance = instance, boss = boss > 0 and boss - 1 or nil, tip = boss > 0 and "Click to open this boss." or "Click to open the dungeon or raid it is in.",
			open = function () J.OpenInstance(instance, { boss = boss > 0 and boss - 1 or false, variant = variant > 0 and variant or nil }) end }
	end
end

local questDetail = {}
function J.LoadQuestDetail(quest, done)
	if questDetail[quest] then done(questDetail[quest]) return end
	fetch("T" .. quest, "QD", { tostring(quest) }, function (result)
		local d = { text = {}, kills = {}, items = {} }
		for _, r in ipairs(result.rows) do
			if r[1] == "O" then
				table.insert(d.text, Unescape(tostring(r[2] or "")))
			elseif r[1] == "K" then
				table.insert(d.kills, { target = r[2], count = r[3], name = Unescape(tostring(r[4] or "-")), page = J.TargetPage(r, 5) })
			elseif r[1] == "I" then
				table.insert(d.items, { item = r[2], count = r[3], name = Unescape(tostring(r[4] or "-")), giver = Unescape(tostring(r[5] or "-")), page = J.TargetPage(r, 6) })
			elseif r[1] == "P" then
				d.prev = { id = r[2], done = r[3] == 1, name = Unescape(tostring(r[4] or "-")) }
			end
		end
		local _, class = UnitClass("player")
		d.objectives = J.FillPlaceholders(table.concat(d.text))
		d.class = class
		return d
	end, function (d)
		if d then questDetail[quest] = d end
		done(d)
	end)
end

-- Quest and book text keeps the client's placeholders: fills in the usual ones ($N name, $C class,
-- $R race, $B line break, $G male:female;).
function J.FillPlaceholders(text)
	local name = UnitName("player") or ""
	local race = UnitRace("player") or ""
	return (text:gsub("%$[Nn]", name):gsub("%$[Cc]", (UnitClass("player"))):gsub("%$[Rr]", race)
		:gsub("%$[Bb]", "\n"):gsub("%$[Gg]([^:;]*):([^;]*);", function (male, female)
			return UnitSex("player") == 3 and female or male
		end))
end

-----------------------------------------
-- where am I, map flags, search

function J.Here(done)
	if not J.Has(J.HELLO_JOURNAL) then done(nil) return end
	J.Request("H", nil, function (result, err)
		if not result then done(nil) return end
		done(tonumber(result[1]), tonumber(result[2]))
	end)
end

function J.ShowOnMap(kind, id)
	if not J.Has(J.HELLO_MAP_PINS) then return end
	J.Request("M", { kind, tostring(id) }, function (result, err)
		if result and result[1] == "ok" then
			J.Print(Unescape(result[2] or ""))
		else
			J.Print("that place isn't on any map the Journal knows.")
		end
	end)
end

function J.Search(text, done)
	text = (text or ""):gsub("[:;|]", " "):match("^%s*(.-)%s*$")
	if #text < 3 or not J.Has(J.HELLO_JOURNAL) then done(nil) return end
	fetch("F" .. text:lower(), "F", { text }, function (result)
		local out = {}
		for _, r in ipairs(result.rows) do
			if r[1] == "I" then
				table.insert(out, { kind = "I", instance = r[2] })
			elseif r[1] == "B" then
				table.insert(out, { kind = "B", instance = r[2], boss = r[3] })
			elseif r[1] == "L" then
				table.insert(out, { kind = "L", instance = r[2], boss = r[3], variant = r[4], item = r[5], chance = r[6], quality = r[7] })
			end
		end
		return out
	end, done)
end

-- Tofu Worldview fork: World's Rares, Critters, and World Bosses tabs (keys rares, critters, and bosses). Server prefix BTY (src/JournalTofuBounty.cpp).
--
-- Two checklists on the same page layout: every rare players can reach and every critter, each creature entry its own row; World Bosses, at the end of this file, is a page like a dungeon boss's. The faction leaders are on PvP's Cities (TofuPvpBosses.lua), which shows them on Exploration through J.OpenCreatureSpot below. Each list is grouped by where the creatures live: open world by continent and zone, dungeons and raids by instance. Each creature shows who of the view killed it (and, for critters, gave it a /love), counting from install plus what the achievements already prove, and every spawn with its zone map coordinates and a Map button.
--
-- Counted: every entry once for the account, whichever faction did it (Chris, 2026-12-26).

local J = Journal
local Unescape = J.Unescape

local STATE_KILLED, STATE_KILLED_ACH, STATE_LOVED, STATE_LOVED_ACH = 0x1, 0x2, 0x4, 0x8
local RANK_ELITE, RANK_RARE_ELITE, RANK_BOSS, RANK_RARE = 1, 2, 3, 4

local LIST_WIDTH = 330

-- The three pages by the server's section letter.
local SECTIONS = {
	R = { key = "rares", name = "Rares", icon = "Interface\\Icons\\INV_Misc_Head_Dragon_01", tip = "Rares killed, in the view shown. One kill counts for the whole account." },
	C = { key = "critters", name = "Critters", icon = "Interface\\Icons\\Spell_Magic_PolymorphRabbit", tip = "Critters given a /love, in the view shown. One counts for the whole account." },
	W = { key = "bosses", name = "World Bosses", icon = "Interface\\Icons\\INV_Misc_Head_Dragon_Black", tip = "World bosses killed, in the view shown. One kill counts for the whole account." },
}
local PLACE_ICONS = { ["Dungeons and raids"] = "Interface\\Icons\\Achievement_Boss_EdwinVancleef", ["Summoned"] = "Interface\\Icons\\INV_Misc_Rune_01" }

local function has(flags, b) return bit.band(flags or 0, b) ~= 0 end
local function killed(state) return has(state, STATE_KILLED) or has(state, STATE_KILLED_ACH) end
local function loved(state) return has(state, STATE_LOVED) or has(state, STATE_LOVED_ACH) end

-- The Filter's options, per page.
for letter, s in pairs(SECTIONS) do
	local function isKilled(e) return killed(e.state) end
	local function isLoved(e) return loved(e.state) end
	local love = letter == "C" and J.Filters.Choices("Love", { { "loved", "Loved", isLoved }, { "notLoved", "Not loved", function (e) return not isLoved(e) end } }) or {}
	J.UseFilter(s.key, { J.Filters.Progress(isKilled, { "killed", "Killed" }, { "notKilled", "Not killed" }), love, J.Filters.Locked(isKilled), letter == "W" and J.Filters.Leaves(isKilled) or {} })
	J.RegisterViews(s.key, { E = true, A = true, H = true, C = true })
end

local function text(v) return Unescape(tostring(v or "-")) end

local function levelText(e)
	if e.minLevel == e.maxLevel then return tostring(e.minLevel) end
	return e.minLevel .. "-" .. e.maxLevel
end

local function rankText(rank)
	if rank == RANK_RARE_ELITE then return "Rare Elite" end
	if rank == RANK_RARE then return "Rare" end
	if rank == RANK_BOSS then return "Boss" end
	if rank == RANK_ELITE then return "Elite" end
	return nil
end

-----------------------------------------
-- talking to the server

local function parseEntry(r, section, view)
	return {
		id = tostring(r[1]) .. "@" .. tostring(r[2]), section = section, view = view,
		group = tonumber(r[1]) or 0, entry = tonumber(r[2]) or 0, rank = tonumber(r[3]) or 0,
		minLevel = tonumber(r[4]) or 0, maxLevel = tonumber(r[5]) or 0, era = tonumber(r[6]) or 0,
		state = tonumber(r[7]) or 0, kills = tonumber(r[8]) or 0, lastKill = tonumber(r[9]) or 0,
		firstLove = tonumber(r[10]) or 0, spawnsHere = tonumber(r[11]) or 0, spawns = tonumber(r[12]) or 0,
		summoned = tonumber(r[13]) == 1, name = text(r[14]), areas = text(r[15]),
		killedBy = J.NonEmpty(text(r[16])), killedAt = tonumber(r[17]) or 0, lovedBy = J.NonEmpty(text(r[18])), lovedAt = tonumber(r[19]) or 0,
	}
end

-- The counts and groups of the three lists in a view, asked once for whoever needs them within a few seconds: { totals = { R, C, W }, groups, byId, view }. An open-world group's zone is its zone ID.
local overviews, waiting = {}, {}
function J.LoadBounty(view, done, force)
	local known = overviews[view]
	if known and not force and GetTime() - known.at < 5 then done(known) return end
	if waiting[view] then table.insert(waiting[view], done) return end
	waiting[view] = { done }
	J.Request("BTY", { view }, function (result)
		local out
		if result then
			local m = result.meta
			out = {
				view = view, at = J.Now(), groups = {}, byId = {},
				totals = {
					R = { total = tonumber(m[2]) or 0, killed = tonumber(m[3]) or 0 },
					C = { total = tonumber(m[6]) or 0, loved = tonumber(m[7]) or 0, killed = tonumber(m[8]) or 0 },
					W = { total = tonumber(m[9]) or 0, killed = tonumber(m[10]) or 0 },
				},
			}
			for _, r in ipairs(result.rows) do
				if r[1] == "G" and SECTIONS[tostring(r[3])] then
					local g = {
						id = tonumber(r[2]) or 0, section = tostring(r[3]), where = tostring(r[4]),
						era = tonumber(r[6]) or 0, total = tonumber(r[7]) or 0, killed = tonumber(r[8]) or 0, loved = tonumber(r[9]) or 0,
						label = text(r[10]), parent = text(r[11]),
					}
					g[g.where == "I" and "instance" or "zone"] = tonumber(r[5]) or 0
					table.insert(out.groups, g)
					out.byId[g.id] = g
				end
			end
			overviews[view] = out
		end
		local list = waiting[view]
		waiting[view] = nil
		for _, fn in ipairs(list) do fn(out) end
	end)
end
J.On("CACHE_RESET", function () overviews = {} end)

-- Whether a view's counts are to be asked for again: older than FRESH seconds, or from before the last kill of the player's group or an emote (a critter loved).
local FRESH = 30
local changedAt = 0
local function old(known)
	return not known or GetTime() - known.at >= FRESH or known.at <= changedAt
end
local function outdated(view) return old(overviews[view]) end
do
	local f = CreateFrame("Frame")
	f:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
	f:RegisterEvent("CHAT_MSG_TEXT_EMOTE")
	f:SetScript("OnEvent", function (_, event, _, what) if event == "CHAT_MSG_TEXT_EMOTE" or what == "PARTY_KILL" then changedAt = GetTime() end end)
end

local function loadGroup(id, section, view, done)
	J.Request("BTYG", { tostring(id), view }, function (result)
		if not result then done(nil) return end
		local out = {}
		for _, r in ipairs(result.rows) do table.insert(out, parseEntry(r, section, view)) end
		done(out)
	end)
end

local function search(textValue, section, view, done)
	local cleaned = textValue:gsub("[:;,|%%]", " ")
	J.Request("BTYF", { cleaned, view, section }, function (result)
		if not result then done(nil) return end
		local out = {}
		for _, r in ipairs(result.rows) do table.insert(out, parseEntry(r, section, view)) end
		done(out)
	end)
end

local function loadWhere(entry, group, done)
	J.Request("BTYW", { tostring(entry), tostring(group or 0) }, function (result)
		if not result then done(nil) return end
		local out = { how = text(result.meta[3]), spots = {}, at = GetTime() }
		for _, r in ipairs(result.rows) do
			table.insert(out.spots, {
				index = tonumber(r[1]) or 0, map = tonumber(r[2]) or 0, x = tonumber(r[3]) or -1, y = tonumber(r[4]) or -1,
				zone = text(r[5]), area = text(r[6]), delay = tonumber(r[7]), back = tonumber(r[8]),
			})
		end
		done(out)
	end)
end

local function pin(entry, group, index, done)
	J.Request("BTYM", { tostring(entry), tostring(group or 0), tostring(index) }, function (result)
		done(result and result.meta[1] == "ok", result and text(result.meta[2]) or "")
	end)
end

-- Flags a creature's spawn on the map and says in chat where it is, or that it is on another map. group 0 is all its spawns, index counts from 0.
function J.FlagSpot(entry, name, group, index)
	pin(entry, group, index, function (ok, where)
		if ok then
			J.Print(name .. ": " .. where .. ". It is flagged on your map.")
		else
			J.Print(name .. ": that spot is on another map. Travel there to see the flag.")
		end
	end)
end

-- Opens Exploration on the map a creature stands on, with icon in a ring on its first spawn there. wanted(), when given, is asked once the server has answered: false when the player has gone elsewhere meanwhile. Without a map of ours it is flagged on the game's own.
function J.OpenCreatureSpot(entry, name, icon, wanted)
	loadWhere(entry, 0, function (where)
		if wanted and not wanted() then return end
		if not where then J.Print(name .. ": its place couldn't be loaded. Try again in a moment.") return end
		for _, s in ipairs(where.spots) do
			if s.x >= 0 and s.y >= 0 then
				for zone, z in pairs(J.WORLD_ZONES) do
					if z.name == s.zone then
						-- the server sends tenths of a percent
						J.OpenExploreSpot(zone, { x = s.x / 1000, y = s.y / 1000, name = name, place = s.area ~= "" and s.area or s.zone, icon = icon })
						return
					end
				end
			end
		end
		J.FlagSpot(entry, name, 0, 0)
	end)
end

-----------------------------------------
-- the tab

-- The sub-tabs' labels: rares and world bosses killed, critters loved.
local function report(overview)
	for letter, s in pairs(SECTIONS) do
		local function count(o)
			local t = o.totals[letter]
			return letter == "C" and t.loved or t.killed, t.total
		end
		local done, total = count(overview)
		J.ReportProgress(s.key, overview.view, done, total, s.tip)
	end
end

local function provide()
	local view = J.ViewFor("rares")
	J.LoadBounty(view, function (overview) if overview and view == J.ViewFor("rares") then report(overview) end end)
end
for _, s in pairs(SECTIONS) do J.ProvideProgress(s.key, provide) end

-- Opens a page on a zone's group, World Bosses on a boss too; without one, as it was.
local wanted = {}
function J.OpenBounty(section, zone, boss)
	wanted[section], wanted.boss = zone, boss
	local key = SECTIONS[section].key
	J.RememberPlace(key)
	local wasShown = Journal.IsTabShown(key)
	J.OpenSection(key)
	if wasShown then J.Fire("BOUNTY_TARGET", section) end
end
function J.OpenWorldBoss(entry) J.OpenBounty("W", nil, entry) end

local ORDER = { ["Eastern Kingdoms"] = 1, ["Kalimdor"] = 2, ["Outland"] = 3, ["Northrend"] = 4, ["Dungeons and raids"] = 6, ["Summoned"] = 7 }
local GREEN, RED = "|cff66ff66", "|cffff6666"

-- What was open is kept in JournalCharDB.tofuCreatures, by page; before 2026-12-27 as a group, and before 2026-12-26 for the three together.
local function saved(key)
	JournalCharDB.tofuBounty = nil
	JournalCharDB.tofuCreatures = JournalCharDB.tofuCreatures or {}
	local db = JournalCharDB.tofuCreatures[key] or {}
	JournalCharDB.tofuCreatures[key] = db
	db.at = db.at or {}
	if db.group then db.at.place, db.group = db.group, nil end
	return db
end

-- Who of the view did it first, and when; the server sends no name for the character's own view.
local function byWhom(who, at)
	local day = J.FormatDate(at)
	return (who and (" by " .. who) or "") .. (day and (" on " .. day) or "")
end

-- What the view knows of a creature's death, as lines { text, color }.
local GREY, WHITE = { 0.75, 0.75, 0.75 }, { 1, 1, 1 }
local function killLines(e)
	local out = {}
	local function say(line, color) table.insert(out, { line, color or WHITE }) end
	if killed(e.state) then
		local who = byWhom(e.killedBy, e.killedAt)
		say(GREEN .. "Killed|r" .. (who ~= "" and who or has(e.state, STATE_KILLED) and "" or " (an achievement shows it)"))
	else
		say(RED .. "Not killed yet|r")
	end
	if e.kills > 0 then
		local last = J.FormatDate(e.lastKill)
		say("This character: " .. e.kills .. (e.kills == 1 and " kill" or " kills") .. (last and (", last on " .. last) or ""), GREY)
	end
	return out
end

local HEART, SPOT = "Interface\\Icons\\INV_ValentinesCandy", "Interface\\Icons\\INV_Misc_Map_01"
local zoneIds
-- The zone of a spawn by its English name, or nil: a dungeon, or land without a map.
local function zoneOf(name)
	if not zoneIds then
		zoneIds = {}
		for id, z in pairs(J.WORLD_ZONES) do zoneIds[z.name] = id end
	end
	return zoneIds[name]
end

-- where: what BTYW answered, nil until it is here.
local function drawDetail(d, e, where, page)
	J.ShowCreature(d.model, e.entry, J.StageLocked(e.era))
	d.Line(e.name, 1, 0.82, 0, "GameFontNormalLarge")
	local info = { "Level " .. levelText(e), "ID " .. e.entry }
	local rank = rankText(e.rank)
	if rank then table.insert(info, 2, rank) end
	d.Line(table.concat(info, "   "), 0.75, 0.75, 0.75)
	if J.StageLocked(e.era) then d.Line(J.LockLine(e.era), unpack(J.LOCK_LINE_COLOR)) end
	if d.Fold("progress", "Progress") then
		for i, l in ipairs(killLines(e)) do d.Row({ text = l[1], color = l[2], done = i == 1 and killed(e.state) or i > 1 and nil }) end
		if e.section == "C" then
			local who = loved(e.state) and (e.lovedBy and byWhom(e.lovedBy, e.lovedAt) or byWhom(nil, e.firstLove)) or ""
			d.Row({ icon = HEART, dim = not loved(e.state), text = loved(e.state) and "|cffff99ccLoved|r" .. (who ~= "" and who or has(e.state, STATE_LOVED) and "" or " (a squirrel achievement shows it)") or "Not loved yet: target it and type /love" })
		end
	end

	if not d.Fold("where", "Where", where and #where.spots > 0 and J.Number(#where.spots) or nil, nil, where and #where.spots) then return end
	local g = page.data and page.data.byId[e.group]
	if g and (g.instance or 0) > 0 then d.Row(J.InstanceRow(g.instance, g.label)) end
	if not where then d.Note("Loading...") return end
	if where.how ~= "" then d.Line(where.how, 0.85, 0.85, 1) end
	if #where.spots == 0 and where.how == "" then d.Note("No fixed spawn.") end
	for _, s in ipairs(where.spots) do
		local zone, mapped = zoneOf(s.zone), s.x >= 0 and s.y >= 0
		local name = s.area ~= "" and s.area or s.zone ~= "" and s.zone or "Map " .. s.map
		d.Row({ icon = SPOT, text = name, desc = s.area ~= "" and J.NonEmpty(s.zone) or nil, figure = mapped and string.format("%.1f, %.1f", s.x / 10, s.y / 10) or nil, action = "Map",
			click = function ()
				if zone and mapped then J.OpenExploreSpot(zone, { x = s.x / 1000, y = s.y / 1000, name = e.name, place = name, icon = "Interface\\TargetingFrame\\UI-TargetingFrame-Skull" }) else J.FlagSpot(e.entry, e.name, e.group, s.index) end
			end, tip = zone and mapped and "Click to see it on Exploration." or "Click to flag it on your map." })
	end
	if #where.spots >= 60 then d.Note("Only the first 60 spawns are listed.") end
	if not e.summoned and e.spawns > e.spawnsHere and page.search:Text() == "" then
		d.Note(string.format("It also lives elsewhere (%d spawns in all): search its name to see every zone.", e.spawns))
	end
end

local RANK_COLORS = { [RANK_RARE_ELITE] = { 1, 0.82, 0 }, [RANK_RARE] = { 0.8, 0.8, 0.95 }, [RANK_BOSS] = { 1, 0.4, 0.3 } }
local PLAIN = { 0.9, 0.9, 0.9 }

local function drawRow(b, e, page)
	local where = e.areas
	if e.summoned then
		where = where ~= "" and where or "Summoned"
	elseif e.spawnsHere > 0 then
		where = (where ~= "" and (where .. "  ") or "") .. "|cff808080" .. e.spawnsHere .. (e.spawnsHere == 1 and " spawn" or " spawns") .. "|r"
	end
	local g = page.search:Text() ~= "" and page.data and page.data.byId[e.group]
	if g then where = g.label .. (where ~= "" and (": " .. where) or "") end
	b:Fill({ done = killed(e.state), name = e.name, color = RANK_COLORS[e.rank] or PLAIN, figure = "Lv " .. levelText(e), locked = J.StageLocked(e.era), desc = where })
	if b.love then
		b.love:SetDesaturated(not loved(e.state))
		b.love:SetAlpha(loved(e.state) and 1 or 0.35)
	end
end

local function build(panel, SECTION)
	local KEY, loves = SECTIONS[SECTION].key, SECTION == "C"
	local function doneIn(g) return loves and g.loved or g.killed end
	local function itemsOf(overview)
		local out = {}
		for _, g in ipairs(overview.groups) do if g.section == SECTION then table.insert(out, g) end end
		return out
	end
	local function countLine(tip, dead, total) tip:AddLine(loves and ("Loved. Killed: " .. J.Count(dead, total)) or "Killed", 1, 1, 1) end

	-- A zone, dungeon, or way to summon, and what it is in: a continent, dungeons and raids, or summoned. Critters count the loved ones.
	local function placeNode(g)
		return { id = g.id, name = g.label, icon = J.NameIcon(g.label), tip = function (tip) countLine(tip, g.killed, g.total) end }
	end
	local function parentNode(g)
		return { id = SECTION .. ":" .. g.parent, name = g.parent, order = ORDER[g.parent] or 5, icon = PLACE_ICONS[g.parent] or J.NameIcon(g.parent), tip = function (tip)
			local dead, total = 0, 0
			for _, x in ipairs(panel.Page.data and itemsOf(panel.Page.data) or {}) do if x.parent == g.parent then dead, total = dead + x.killed, total + x.total end end
			countLine(tip, dead, total)
		end }
	end

	J.CreateCatalogPage(panel, {
		key = KEY, saved = function () return saved(KEY) end, loading = "Loading the lists...",
		data = {
			perView = true,
			peek = function (view) return overviews[view] end,
			load = function (view, done) J.LoadBounty(view, done, outdated(view)) end,
			outdated = outdated,
			items = itemsOf,
			loadRow = function (id, view, done) loadGroup(id, SECTION, view, done) end,
			groupOf = function (e, overview) return overview and overview.byId[e.group] end,
			report = report,
		},
		target = function (overview)
			local zone = wanted[SECTION]
			wanted[SECTION] = nil
			for _, g in ipairs(zone and itemsOf(overview) or {}) do if g.zone == zone then return g end end
		end,
		organize = {
			orders = {
				{ key = "place", name = "By place", tip = "Where they live: continents and their zones, dungeons and raids, and what is summoned.", path = function (g) return { parentNode(g), placeNode(g) } end },
				J.OrderBy(J.FACETS.expansion, function (g) return { placeNode(g) } end, { tip = "Which part of the progression opens each place on this server." }),
			},
			count = function (g) return doneIn(g), g.total end,
			-- The server counts a place without its creatures, so a place leaves only when the Filter surely leaves nothing of it.
			filter = function ()
				local function on(key) return J.FilterShown(KEY, key) end
				return function (g)
					local open = on("notKilled") and (on("locked") or not J.StageLocked(g.era)) and g.total - g.killed or 0
					if (on("killed") and g.killed or 0) + open <= 0 then return false end
					return not loves or (on("loved") and g.loved or 0) + (on("notLoved") and g.total - g.loved or 0) > 0
				end
			end,
		},
		search = { least = 2, delay = 0.4, ask = function (value, view, done) search(value, SECTION, view, done) end },
		list = {
			width = LIST_WIDTH, draw = drawRow,
			make = loves and function (b)
				b.love = b:CreateTexture(nil, "ARTWORK")
				b.love:SetSize(14, 14)
				b.love:SetPoint("TOPLEFT", b.check, "BOTTOMLEFT", 0, -2)
				b.love:SetTexture("Interface\\Icons\\INV_ValentinesCandy")
			end or nil,
		},
		detail = {
			model = 170, build = function (d, page) J.CreatePanelRows(d, { page = KEY, redraw = function () page.DrawDetail() end }) end, draw = drawDetail, steady = true,
			load = function (e, done) loadWhere(e.entry, e.group, function (where) done(where or { how = "", spots = {} }) end) end,
		},
	})
	J.On("BOUNTY_TARGET", function (section) if section == SECTION and panel:IsVisible() then panel.Page.Open() end end)
end

for _, letter in ipairs({ "R", "C" }) do
	local s = SECTIONS[letter]
	Journal.TofuTab(s.key, {
		enabled = true,
		icon = s.icon,
		build = function (panel) build(panel, letter) end,
		onShow = function (panel) if panel.Page then panel.Page.Open() end end,
	})
end

-----------------------------------------
-- World Bosses (key bosses): laid out as a dungeon's page. Left: every world boss with loot, by expansion, progression stage, or continent. Middle: the zone's map with a skull where the boss stands, or its model, large; under it a card with a small model, a sentence of lore, and tips. Right: Overview (when it is there and where, whether it is up, and core's boss view) and Loot (the instance page's list, Loot.lua). The list is server command BTYB (src/JournalTofuBounty.cpp), the fight and the loot INSC, INSA, INSW, and INSL (src/JournalTofuInstance.cpp).
--
-- JournalCharDB.tofuCreatures.bosses keeps tab ("loot") and stage = "model" while the player prefers the model large, as JournalCharDB.instanceStage does for a dungeon.

do
	local KEY = SECTIONS.W.key

	local RIGHT_WIDTH, GAP, MODEL_WIDTH = 386, 6, 160 -- as Instance.lua's
	local RING, SKULL = "Interface\\AddOns\\Journal\\Art\\World\\icons", "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8"
	local TABS = { { "overview", "overview" }, { "loot", "loot" } }
	local GREY, UP, DOWN = { 0.62, 0.62, 0.62 }, { 0.4, 1, 0.4 }, { 1, 0.4, 0.4 }
	local ASK_AGAIN = 20 -- seconds until Overview asks again whether the boss is up

	-- Each boss's icon, its place in the lore (zone, entry), and the card's texts. By hand, 2026-12-29, from data/lore and the boss scripts and spells at core 020e207.
	local BOSSES = {
		[6109] = { icon = "INV_Misc_Head_Dragon_Blue", zone = 16, entry = 16304, lore = "A great dragon of the blue flight, who ranges the south of Azshara and guards the secrets of the arcane.", bring = "a magic dispel for Chill.", watch = "for Reflection: hold your spells while it is up. Whoever dies to him is marked, and stunned if they come back to the fight." },
		[12397] = { icon = "Spell_Shadow_SummonFelGuard", zone = 4, entry = 4009, lore = "A demon lord driven back to the Tainted Scar after the Legion's defeat in the Third War, until the Dark Portal opened again.", bring = "curse removal for Mark of Kazzak, and a magic dispel for Twisted Reflection, which heals him.", watch = "for your mana: Mark of Kazzak drains it, and whoever has none left explodes." },
		[14887] = { icon = "INV_Misc_Head_Dragon_Green", zone = 331, entry = 331037, lore = "One of Ysera's chief servants, who comes out of the Emerald Dream at Bough Shadow twisted by the Nightmare.", watch = "for the druid spirits she calls at 75, 50, and 25% health, and the green fog, which puts you to sleep." },
		[14888] = { icon = "INV_Misc_Head_Dragon_Green", zone = 47, entry = 47010, lore = "Once a lieutenant of Ysera, he has returned from the Dream at Seradane twisted by the Nightmare.", watch = "for the spirits he draws out of you at 75, 50, and 25% health: they heal him if they reach him. The green fog puts you to sleep." },
		[14889] = { icon = "INV_Misc_Head_Dragon_Green", zone = 357, entry = 357009, lore = "A huge green dragon twisted by the Nightmare, seen at Dream Bough, where the waking world touches the Dream.", bring = "a disease cure for Volatile Infection.", watch = "for Corruption of the Earth at 75, 50, and 25% health, which takes a share of everyone's health, and the green fog, which puts you to sleep." },
		[14890] = { icon = "INV_Misc_Head_Dragon_Green", zone = 10, entry = 10015, lore = "A green dragon lost to the Nightmare, who rages in the Twilight Grove that peace is a fleeting thing.", watch = "for his shades: at 75, 50, and 25% health he leaves the fight to three of them. He fears, and the green fog puts you to sleep." },
		[17711] = { icon = "Spell_Shadow_SummonInfernal", zone = 3520, lore = "A war machine of the Burning Legion that walks the ground before the Black Temple.", watch = "for Earthquake, which hits everyone, and Crush Armor on the tank. Whoever he kills is marked, and dies again if they come back to the fight." },
		[18728] = { icon = "Spell_Shadow_SummonFelGuard", zone = 3483, entry = 3483304, lore = "The doom lord who reopened the Dark Portal and commands the Burning Legion in Outland from the Throne of Kil'jaeden.", bring = "a magic dispel for Twisted Reflection, which heals him.", watch = "for your mana: Mark of Kazzak drains it, and whoever has none left explodes. Every death heals him." },
	}
	local TIPS = { { "bring", "Bring", "80d67a" }, { "watch", "Watch", "ff997a" } }

	local function kept() return saved(KEY) end

	-----------------------------------------
	-- the list: { view, at, entries, overview, byId = the overview's zones }

	local known = {}
	J.On("CACHE_RESET", function () known = {} end)

	local function load(view, done)
		J.LoadBounty(view, function (overview)
			if not overview then done(nil) return end
			J.Request("BTYB", { view }, function (result)
				if not result then done(nil) return end
				local out = { view = view, at = J.Now(), entries = {}, overview = overview, byId = overview.byId }
				for _, r in ipairs(result.rows) do
					local e = parseEntry(r, "W", view)
					local g = overview.byId[e.group]
					e.zone, e.zoneName, e.parent = g and g.zone, g and g.label or "", g and g.parent or "Elsewhere"
					-- the stages it is there for; a server without them knows only its zone's
					e.era, e.ends = tonumber(r[20]) or e.era, tonumber(r[21]) or 0
					table.insert(out.entries, e)
				end
				known[view] = out
				done(out)
			end)
		end, outdated(view))
	end

	-----------------------------------------
	-- progression

	local function gone(e) return J.LeaveState(e.ends) == "gone" end

	-- The stages in a few words, for the sidebar: "stage 8+", "before stage 8"; nil without any.
	local function stagesShort(e)
		if not J.Has(J.HELLO_PROGRESSION) then return nil end
		if e.ends > 0 then return "|cff" .. (gone(e) and "ff5555" or "c299ff") .. "before stage " .. e.ends .. "|r" end
		return e.era > 0 and "stage " .. e.era .. "+" or nil
	end

	-- For Overview: a text and its color.
	local function stagesLong(e)
		if e.ends > 0 then return "Only before stage " .. e.ends .. (gone(e) and ": gone for this character" or ""), gone(e) and DOWN or J.PROGRESSION_COLOR end
		if e.era == 0 then return "At every stage" end
		local how = J.STAGE_OPENED_BY[e.era]
		return "From stage " .. e.era .. " on (" .. (J.TIER_NAMES[e.era] or J.EraName(e.era)) .. ")" .. (J.StageLocked(e.era) and how and ": " .. how:sub(1, 1):lower() .. how:sub(2) or ""), J.StageLocked(e.era) and DOWN or nil
	end

	-----------------------------------------
	-- the stage, the card, and the tabs

	-- The zone's whole map, with a skull where the boss stands.
	local function createMap(parent, size)
		local map = J.CreateMapViewer(parent)
		local pin = CreateFrame("Frame", nil, map.top)
		pin:SetSize(size, size)
		pin:EnableMouse(true)
		J.SetTooltip(pin, function (tip) if map.tip then map.tip(tip) end end)
		local ring, skull = pin:CreateTexture(nil, "BORDER"), pin:CreateTexture(nil, "ARTWORK")
		ring:SetTexture(RING)
		ring:SetTexCoord(0.5, 0.75, 0.5, 0.75)
		ring:SetVertexColor(1, 0.15, 0.1)
		ring:SetAllPoints(pin)
		skull:SetTexture(SKULL)
		skull:SetSize(size * 0.55, size * 0.55)
		skull:SetPoint("CENTER", pin, "CENTER", 0, 0)
		function map.paint(v)
			local x, y, shown
			if v.spot then x, y, shown = v:Spot(v.spot[1], v.spot[2]) end
			J.SetShown(pin, shown or false)
			if shown then pin:SetPoint("CENTER", v, "TOPLEFT", x, -y) end
		end
		function map.Draw(zone, spot)
			local z = J.WORLD_ZONES[zone]
			map.spot = spot and spot.x >= 0 and spot.y >= 0 and { spot.x / 1000 * J.MAP_WIDTH, spot.y / 1000 * J.MAP_HEIGHT } or nil
			map:SetMap({ folder = z.map, tile = z.tile, overlays = z.overlays, x = 0, y = 0, w = J.MAP_WIDTH }, zone)
		end
		return map
	end

	local function build(frame, page)
		local right = CreateFrame("Frame", nil, frame)
		right:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
		right:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
		right:SetWidth(RIGHT_WIDTH)
		local area = J.CreateInset(right)
		area:SetPoint("TOPLEFT", right, "TOPLEFT", 0, -30)
		area:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", 0, 0)
		local pickedName = right:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		pickedName:SetPoint("TOPRIGHT", right, "TOPRIGHT", -6, -9)
		pickedName:SetSize(RIGHT_WIDTH - 180, 14)
		pickedName:SetJustifyH("RIGHT")

		local function redraw() page.DrawDetail() end
		local tabs = J.CreateBossTabs(right, { overview = "Overview", loot = "Loot" }, function (tab)
			kept().tab = tab == "loot" and tab or nil
			redraw()
		end)

		-- The map keeps the shape of the game's own; what is left under it is the card's.
		local middle, top, under = CreateFrame("Frame", nil, frame), nil, nil
		middle:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
		middle:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT", -GAP, 0)
		top, under = CreateFrame("Frame", nil, middle), CreateFrame("Frame", nil, middle)
		top:SetPoint("TOPLEFT", middle, "TOPLEFT", 0, 0)
		top:SetPoint("TOPRIGHT", middle, "TOPRIGHT", 0, 0)
		top:SetHeight(376)
		under:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -GAP)
		under:SetPoint("BOTTOMRIGHT", middle, "BOTTOMRIGHT", 0, 0)
		local card = J.CreateCard(under)
		card:SetPoint("TOPLEFT", under, "TOPLEFT", 0, 0)
		card:SetPoint("BOTTOMRIGHT", under, "BOTTOMRIGHT", 0, 0)
		local model, texts = CreateFrame("Frame", nil, card), CreateFrame("Frame", nil, card)
		model:SetPoint("TOPLEFT", card, "TOPLEFT", 0, 0)
		model:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 0, 0)
		model:SetWidth(MODEL_WIDTH)
		texts:SetPoint("TOPLEFT", model, "TOPRIGHT", 4, 0)
		texts:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", 0, 0)
		local notes = J.CreateDetailPanel(texts)
		local links = notes.Pool(function () return J.CreateButton(notes.content, "Read its lore", 110, 20) end)

		-- what is looked at in the fight: a creature of it; gone with the boss
		local boss, unit
		J.On("START_OVER", function () boss, unit = nil, nil end)
		local stage = J.CreateBossStage(top, {
			card = model,
			swap = function ()
				kept().stage = kept().stage ~= "model" and "model" or nil
				redraw()
			end,
		})
		local map = createMap(stage.host, 34)
		map:SetPoint("TOPLEFT", stage.host, "TOPLEFT", 0, 0)
		middle:SetScript("OnSizeChanged", function (_, width, height)
			if not width or width < 100 then return end
			top:SetHeight(math.min(width * J.MAP_HEIGHT / J.MAP_WIDTH, math.max(200, (height or 555) - 130)))
			if page.picked and frame:IsVisible() then redraw() end
		end)

		local overview = J.CreateBossView(area)
		local loot = J.CreateLootPane(function ()
			local e = page.picked
			return e and { key = "W" .. e.entry, load = function (done) J.LoadBossLoot(e.entry, done) end, nothing = "This boss drops nothing the Journal lists." } or nil
		end)
		loot:SetParent(area)
		loot:SetPoint("TOPLEFT", area, "TOPLEFT", 6, -6)
		loot:SetPoint("BOTTOMRIGHT", area, "BOTTOMRIGHT", -6, 6)
		J.On("ITEM_INFO", function () if loot:IsVisible() then loot:Refresh() end end)
		page.stage, page.map = stage, map

		-- When it is there, where, whether it is up, and who killed it.
		local function facts(e, places)
			local fact = overview.Fact
			if J.Has(J.HELLO_PROGRESSION) then
				local text, color = stagesLong(e)
				fact("Stage", text, function (tip) tip:AddLine("You are at progression stage " .. (J.state or 0) .. "/18. A character outside of its stages can't see it.", 1, 1, 1, true) end, color) -- own: a sentence
			end
			local s = places and places.spots[1]
			if not s then
				fact("Location", places and e.zoneName or "...")
			else
				local place = s.area ~= "" and s.area .. ", " .. s.zone or s.zone
				fact("Location", place, function (tip) tip:AddLine("Click to see it on Exploration's map.", 1, 1, 1) end, nil, function ()
					if J.WORLD_ZONES[e.zone or 0] and s.x >= 0 then J.OpenExploreSpot(e.zone, { x = s.x / 1000, y = s.y / 1000, name = e.name, place = place }) else J.FlagSpot(e.entry, e.name, 0, s.index) end
				end)
				local left = s.back and s.back - (GetTime() - places.at)
				local hidden = J.StageLocked(e.era) or gone(e)
				if not left then
					fact("Right now", "Nobody can tell")
				elseif left <= 0 then
					fact("Right now", hidden and "Up, but not for this character" or "Up", nil, hidden and GREY or UP)
				else
					fact("Right now", "Killed. Back in " .. J.Duration(left), nil, DOWN)
				end
				if s.delay then fact("Comes back", J.Duration(s.delay) .. " after a kill") end
			end
			local lines = killLines(e)
			fact("Killed", killed(e.state) and (byWhom(e.killedBy, e.killedAt):gsub("^ ", ""):gsub("^%l", string.upper)) or "Not yet", function (tip) for _, l in ipairs(lines) do tip:AddLine(l[1], 1, 1, 1, true) end end, killed(e.state) and UP or DOWN)
		end

		local function drawNotes(e)
			local about, n = BOSSES[e.entry] or {}, notes
			if n.about ~= e.entry then
				n.about = e.entry
				n.area:ScrollToTop()
			end
			n.Begin()
			n.Line(e.name, 1, 0.82, 0)
			if about.lore then n.Line(about.lore, 1, 1, 1, "GameFontHighlightSmall") end
			for _, t in ipairs(TIPS) do
				if about[t[1]] then
					n.Gap(3)
					n.Line("|cff" .. t[3] .. t[2] .. "|r " .. about[t[1]], 1, 1, 1, "GameFontHighlightSmall")
				end
			end
			if about.zone then
				n.Gap(4)
				local b = links:Get()
				b:SetScript("OnClick", function () J.OpenLore(about.zone, about.entry) end)
				n.Put(b, 0, 22)
			end
			n.End()
		end

		return function (e, places)
			if boss ~= e.entry then boss, unit = e.entry, nil end
			local db = kept()
			local tab = db.tab == "loot" and "loot" or "overview"
			tabs.Set(TABS, tab)
			pickedName:SetText(e.name)
			drawNotes(e)

			local width, spot = math.floor(middle:GetWidth() or 0), places and places.spots[1]
			local hidden = J.StageLocked(e.era) or gone(e)
			local onMap = stage.Show({ name = e.name, creature = unit or e.entry, locked = hidden, map = J.WORLD_ZONES[e.zone or 0] ~= nil and width > 60, model = db.stage == "model" })
			J.SetShown(map, onMap)
			if onMap then
				map.width, map.height = width, math.floor(math.min(width * J.MAP_HEIGHT / J.MAP_WIDTH, top:GetHeight() or 376))
				map.tip = function (tip)
					tip:SetText(e.name, 1, 0.82, 0)
					tip:AddLine((spot.area ~= "" and spot.area .. ", " or "") .. spot.zone, 1, 1, 1)
				end
				map.Draw(e.zone, spot)
			end

			local spec = { key = "W" .. e.entry, title = e.name, before = function () facts(e, places) end, picked = unit or e.entry, pick = function (creature)
				unit = creature
				redraw()
			end }
			-- Drawn when each answer comes, as on an instance's page.
			local ready = false
			local function draw()
				if not ready or page.picked ~= e then return end
				if tab == "overview" then overview.Show(spec) end
			end
			J.LoadFight("INSC", { e.entry }, function (numbers) spec.fight = numbers draw() end)
			J.LoadFightTimes("INSW", { e.entry }, function (times) spec.times = times draw() end)
			J.LoadBossAbilities(e.entry, function (units)
				spec.units, spec.failed = units, not units
				draw()
			end)
			ready = true
			J.SetShown(overview.panel.frame, tab == "overview")
			J.SetShown(loot, tab == "loot")
			draw()
			if tab == "loot" then loot:Refresh() end
			if places and GetTime() - places.at > ASK_AGAIN and page.askedAt ~= places.at then
				page.askedAt = places.at -- once for each answer
				page.Reload()
			end
		end
	end

	-----------------------------------------
	-- the page

	local function create(panel)
		local draw
		local function bossNode(e)
			local about = BOSSES[e.entry]
			return { id = e.entry, name = e.name, icon = about and "Interface\\Icons\\" .. about.icon or J.NameIcon(e.name), note = stagesShort(e), tip = function (tip)
				tip:AddLine(e.zoneName .. ", level " .. levelText(e), 1, 1, 1)
				local note = J.LeaveNote(e.ends)
				if note then tip:AddLine("Progression: here only for a character before stage " .. e.ends .. "/18.", J.PROGRESSION_COLOR[1], J.PROGRESSION_COLOR[2], J.PROGRESSION_COLOR[3], true) end
			end }
		end
		local function stageNode(e)
			local from = e.ends > 0 and 0 or e.era
			return { id = "stage" .. from, name = from == 0 and "From the start" or "Stage " .. from .. ": " .. (J.TIER_NAMES[from] or J.EraName(from)), order = from, icon = "Interface\\Icons\\INV_Misc_Book_09", tip = "Killed" }
		end
		J.CreateCatalogPage(panel, {
			key = KEY, saved = kept, loading = "Loading the world bosses...",
			place = { get = function () return kept().tab end, set = function (tab) kept().tab = tab end },
			data = {
				perView = true,
				peek = function (view) return known[view] end,
				load = load,
				outdated = function (view) return old(known[view]) end,
				items = function (data) return data.entries end,
				report = function (data) report(data.overview) end,
			},
			target = function (data)
				local zone, boss = wanted.W, wanted.boss
				wanted.W, wanted.boss = nil, nil
				for _, e in ipairs((zone or boss) and data.entries or {}) do if boss and e.entry == boss or zone and e.zone == zone then return e end end
			end,
			organize = {
				orders = {
					J.OrderBy(J.FACETS.expansion, function (e) return { bossNode(e) } end, { tip = "Which part of the progression opens each one on this server.", when = false }),
					{ key = "stage", name = "By progression stage", tip = "The stage each one is there from.", when = function () return J.Has(J.HELLO_PROGRESSION) end, path = function (e) return { stageNode(e), bossNode(e) } end },
					{ key = "place", name = "By place", tip = "The continents they are on.", path = function (e)
						return { { id = "W:" .. e.parent, name = e.parent, order = ORDER[e.parent] or 5, icon = J.NameIcon(e.parent), tip = "Killed" }, bossNode(e) }
					end },
				},
				count = function (e) return killed(e.state) and 1 or 0, 1 end,
			},
			search = { match = function (e, words)
				return e.name:lower():find(words, 1, true) ~= nil or e.zoneName:lower():find(words, 1, true) ~= nil or tostring(e.entry) == words
			end },
			list = { width = 330, draw = drawRow },
			detail = {
				model = 170, build = function (d, page) J.CreatePanelRows(d, { page = KEY, redraw = function () page.DrawDetail() end }) end, draw = drawDetail, steady = true,
				load = function (e, done) loadWhere(e.entry, 0, function (places) done(places or { how = "", spots = {}, at = GetTime() }) end) end,
				-- The row picked is the boss itself; what a search finds is listed until one is picked.
				default = function (page) return not page.Searching() and page.entries[1] or nil end,
			},
			scene = {
				build = function (frame, page) draw = build(frame, page) end,
				mode = function (page) return page.picked and "full" or nil end,
				draw = function (_, page) draw(page.picked, page.extra) end,
			},
		})
		J.On("BOUNTY_TARGET", function (section) if section == "W" and panel:IsVisible() then panel.Page.Open() end end)
	end

	Journal.TofuTab(KEY, {
		enabled = true, icon = SECTIONS.W.icon, build = create,
		onShow = function (panel) if panel.Page then panel.Page.Open() end end,
	})
end

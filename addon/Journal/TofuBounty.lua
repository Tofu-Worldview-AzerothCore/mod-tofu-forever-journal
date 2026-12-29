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
	J.UseFilter(s.key, { J.Filters.Progress(isKilled, { "killed", "Killed" }, { "notKilled", "Not killed" }), love, J.Filters.Locked(isKilled) })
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
				view = view, at = GetTime(), groups = {}, byId = {},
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

local function buildDetail(d)
	d.mapButtons = d.Pool(function ()
		local b = J.CreateButton(d.content, "Map", 44, 18)
		b:SetScript("OnClick", function (self) J.FlagSpot(self.entry.entry, self.entry.name, self.entry.group, self.index) end)
		return b
	end)
	d.dungeonButtons = d.Pool(function ()
		local b = J.CreateButton(d.content, "Open dungeon page", 140, 20)
		b:SetScript("OnClick", function (self) J.OpenInstance(self.instance) end)
		return b
	end)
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
	d.Gap(4)

	for _, l in ipairs(killLines(e)) do d.Line(l[1], unpack(l[2])) end
	if e.section == "C" then
		if loved(e.state) then
			local who = e.lovedBy and byWhom(e.lovedBy, e.lovedAt) or byWhom(nil, e.firstLove)
			d.Line("|cffff99ccLoved|r" .. (who ~= "" and who or has(e.state, STATE_LOVED) and "" or " (a squirrel achievement shows it)"))
		else
			d.Line("Not loved yet: target it and type /love")
		end
	end
	d.Gap(6)

	local g = page.data and page.data.byId[e.group]
	if g and (g.instance or 0) > 0 then
		local b = d.dungeonButtons:Get()
		b.instance = g.instance
		d.Put(b, 0, 26)
	end

	d.Heading("Where")
	if not where then d.Note("Loading...") return end
	if where.how ~= "" then d.Line(where.how, 0.85, 0.85, 1) end
	if #where.spots == 0 and where.how == "" then d.Note("No fixed spawn.") end
	for _, s in ipairs(where.spots) do
		local place = s.zone ~= "" and s.zone or ("Map " .. s.map)
		if s.area ~= "" then place = place .. ", " .. s.area end
		if s.x >= 0 and s.y >= 0 then place = place .. string.format("  |cffffffff%.1f, %.1f|r", s.x / 10, s.y / 10) end
		local b, top = d.mapButtons:Get(), d.y
		b.entry, b.index = e, s.index
		d.Put(b, 0, 3)
		d.Line(place, 0.9, 0.9, 0.9, nil, 50)
		d.y = math.max(top + 20, d.y - 1)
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
		search = { hint = "Search name or ID", least = 2, delay = 0.4, ask = function (value, view, done) search(value, SECTION, view, done) end },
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
			model = 170, build = buildDetail, draw = drawDetail, steady = true,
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
-- World Bosses (key bosses): a dungeon boss's page for the bosses out in the world. Left: every world boss with loot, by continent or expansion. Middle: the model with its zone's map in the corner, or the map with the model there. Right: Fight (core's boss view), Loot (the instance page's list, Loot.lua), and Where. The list is server command BTYB (src/JournalTofuBounty.cpp), the fight and the loot INSC, INSA, INSW, and INSL (src/JournalTofuInstance.cpp).
--
-- JournalCharDB.tofuCreatures.bosses keeps tab (what the right side shows) and stage = "map" while the player prefers the map in the middle.

do
	local KEY = SECTIONS.W.key

	local RIGHT_WIDTH = 346
	local SMALL_MAP = 156 -- how wide the map in the corner is
	local RING, SKULL = "Interface\\AddOns\\Journal\\Art\\World\\icons", "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8"
	local TABS = { { "fight", "fight" }, { "loot", "loot" }, { "where", "where" } }
	local GREY, UP, DOWN = { 0.62, 0.62, 0.62 }, { 0.4, 1, 0.4 }, { 1, 0.4, 0.4 }
	local ASK_AGAIN = 20 -- seconds until Where asks again whether the boss is up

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
				local out = { view = view, at = GetTime(), entries = {}, overview = overview, byId = overview.byId }
				for _, r in ipairs(result.rows) do
					local e = parseEntry(r, "W", view)
					local g = overview.byId[e.group]
					e.zone, e.zoneName, e.parent = g and g.zone, g and g.label or "", g and g.parent or "Elsewhere"
					table.insert(out.entries, e)
				end
				known[view] = out
				done(out)
			end)
		end, outdated(view))
	end

	-----------------------------------------
	-- the stage and the tabs

	-- A zone's whole map in a frame, with a skull where the boss stands.
	local function setMap(map, zone, spot)
		local z = J.WORLD_ZONES[zone]
		map.spot = spot and spot.x >= 0 and spot.y >= 0 and { spot.x / 1000 * J.MAP_WIDTH, spot.y / 1000 * J.MAP_HEIGHT } or nil
		map:SetMap({ folder = z.map, tile = z.tile, overlays = z.overlays, x = 0, y = 0, w = J.MAP_WIDTH }, zone)
	end

	local function createMap(parent, size)
		local map = J.CreateMapViewer(parent)
		local pin = CreateFrame("Frame", nil, map.top)
		pin:SetSize(size, size)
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
		local middle = CreateFrame("Frame", nil, frame)
		middle:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
		middle:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT", -8, 0)

		local function redraw() page.DrawDetail() end
		local function open(tab)
			kept().tab = tab
			redraw()
		end
		local tabs = J.CreateBossTabs(right, { fight = "Fight", loot = "Loot", where = "Where" }, open)

		-- what is looked at in the fight: a creature of it, or one of its phases; gone with the boss
		local boss, unit, phase
		local corner = CreateFrame("Frame", nil, middle)
		local function swap()
			kept().stage = kept().stage ~= "map" and "map" or nil
			redraw()
		end
		local stage = J.CreateBossStage(middle, { small = corner, swap = swap, pick = function (p)
			phase, unit = p, p and p.creature or nil
			if p then kept().tab = "fight" end
			redraw()
		end })
		corner:SetParent(stage.host)
		corner:SetFrameLevel(stage.host:GetFrameLevel() + 40)
		corner:SetSize(SMALL_MAP, SMALL_MAP * J.MAP_HEIGHT / J.MAP_WIDTH)
		corner:SetPoint("BOTTOMRIGHT", stage.host, "BOTTOMRIGHT", -4, 4)
		local smallMap = J.CreateMapCanvas(corner)
		smallMap.click = swap
		local largeMap = createMap(stage.host, 34)
		smallMap:SetPoint("TOPLEFT", corner, "TOPLEFT", 0, 0)
		largeMap:SetPoint("TOPLEFT", stage.host, "TOPLEFT", 0, 0)
		middle:SetScript("OnSizeChanged", function () if page.picked and frame:IsVisible() then redraw() end end)

		local fight = J.CreateBossView(area)
		local where = J.CreateDetailPanel(area)
		buildDetail(where)
		local loot = J.CreateLootPane(function ()
			local e = page.picked
			return e and { key = "W" .. e.entry, load = function (done) J.LoadBossLoot(e.entry, done) end, nothing = "This boss drops nothing the Journal lists." } or nil
		end)
		loot:SetParent(area)
		loot:SetPoint("TOPLEFT", area, "TOPLEFT", 6, -6)
		loot:SetPoint("BOTTOMRIGHT", area, "BOTTOMRIGHT", -6, 6)
		J.On("ITEM_INFO", function () if loot:IsVisible() then loot:Refresh() end end)
		page.stage, page.maps = stage, { small = smallMap, large = largeMap }

		local function drawWhere(e, places)
			local d = where
			d.Begin()
			d.Line(e.name, 1, 0.82, 0, "GameFontNormalLarge")
			if not places then
				d.Note("Loading...")
				return d.End()
			end
			if #places.spots == 0 then d.Note("The Journal knows no place for it.") end
			for _, s in ipairs(places.spots) do
				d.Line(s.area ~= "" and s.area .. ", " .. s.zone or s.zone, 1, 1, 1)
				if s.x >= 0 then d.Line(string.format("%.1f, %.1f", s.x / 10, s.y / 10), unpack(GREY)) end
				d.Gap(4)
				local b = d.mapButtons:Get()
				b.entry, b.index = e, s.index
				d.Put(b, 0, 26)
				d.Heading("Up now?")
				local left = s.back and s.back - (GetTime() - places.at)
				if not left then
					d.Note("Nobody can tell now.")
				elseif left <= 0 then
					d.Line("Yes, it is up.", unpack(UP))
					if J.StageLocked(e.era) then d.Line("You can't see it yet: " .. J.LockLine(e.era), unpack(J.LOCK_LINE_COLOR)) end
				else
					d.Line("No, it was killed. It is back in " .. J.Duration(left) .. ".", unpack(DOWN))
				end
				if s.delay then d.Line("After a kill it takes " .. J.Duration(s.delay) .. " to come back.", unpack(GREY)) end
			end
			d.End()
		end

		return function (e, places)
			if boss ~= e.entry then
				boss, unit, phase = e.entry, nil, nil
				fight.panel.area:ScrollToTop()
			end
			local db = kept()
			local tab = db.tab == "loot" and "loot" or db.tab == "where" and "where" or "fight"
			tabs.Set(TABS, tab)

			-- The zone's map, as wide as the middle; the small one is a button that brings it.
			local width = math.floor(middle:GetWidth() or 0)
			local spot, hasMap = places and places.spots[1], J.WORLD_ZONES[e.zone or 0] ~= nil and width > 60
			local onMap = stage.Show({ name = e.name, creature = unit or e.entry, locked = J.StageLocked(e.era), map = hasMap, model = db.stage ~= "map" })
			J.SetShown(largeMap, onMap)
			if onMap then
				largeMap.width, largeMap.height = width, math.floor(width * J.MAP_HEIGHT / J.MAP_WIDTH)
				setMap(largeMap, e.zone, spot)
			elseif hasMap then
				local z = J.WORLD_ZONES[e.zone]
				smallMap.width, smallMap.height = corner:GetWidth(), corner:GetHeight()
				smallMap:Begin({ folder = z.map, tile = z.tile, overlays = z.overlays, x = 0, y = 0, w = J.MAP_WIDTH })
			end

			local spec = { key = "W" .. e.entry, title = e.name, notes = {}, phase = phase, picked = unit or e.entry, pick = function (creature)
				unit = creature
				redraw()
			end }
			if J.StageLocked(e.era) then table.insert(spec.notes, { J.LockLine(e.era), J.LOCK_LINE_COLOR }) end
			for _, l in ipairs(killLines(e)) do table.insert(spec.notes, l) end
			-- Drawn when each answer comes, as on an instance's page.
			local ready = false
			local function draw()
				if not ready or page.picked ~= e then return end
				stage.Phases(spec.times, spec.units, phase)
				if tab == "fight" then fight.Show(spec) end
			end
			J.LoadFight("INSC", { e.entry }, function (numbers) spec.fight = numbers draw() end)
			J.LoadFightTimes("INSW", { e.entry }, function (times) spec.times = times draw() end)
			J.LoadBossAbilities(e.entry, function (units)
				spec.units, spec.failed = units, not units
				draw()
			end)
			ready = true
			J.SetShown(fight.panel.frame, tab == "fight")
			J.SetShown(where.frame, tab == "where")
			J.SetShown(loot, tab == "loot")
			draw()
			if tab == "loot" then loot:Refresh() end
			if tab == "where" then
				drawWhere(e, places)
				if places and GetTime() - places.at > ASK_AGAIN then page.Reload() end
			end
		end
	end

	-----------------------------------------
	-- the page

	local function create(panel)
		local draw
		local function bossNode(e)
			return { id = e.entry, name = e.name, icon = J.NameIcon(e.name), tip = function (tip) tip:AddLine(e.zoneName .. ", level " .. levelText(e), 1, 1, 1) end }
		end
		J.CreateCatalogPage(panel, {
			key = KEY, saved = kept, loading = "Loading the world bosses...",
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
					{ key = "place", name = "By place", tip = "The continents they are on.", path = function (e)
						return { { id = "W:" .. e.parent, name = e.parent, order = ORDER[e.parent] or 5, icon = J.NameIcon(e.parent), tip = "Killed" }, bossNode(e) }
					end },
					J.OrderBy(J.FACETS.expansion, function (e) return { bossNode(e) } end, { tip = "Which part of the progression opens each one on this server." }),
				},
				count = function (e) return killed(e.state) and 1 or 0, 1 end,
			},
			search = { hint = "Search name, zone, or ID", match = function (e, words)
				return e.name:lower():find(words, 1, true) ~= nil or e.zoneName:lower():find(words, 1, true) ~= nil or tostring(e.entry) == words
			end },
			list = { width = 330, draw = drawRow },
			detail = {
				model = 170, build = buildDetail, draw = drawDetail, steady = true,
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

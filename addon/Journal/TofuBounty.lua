-- Tofu Worldview fork: World's Rares and Elite & World Bosses tabs (keys rares and bosses), and what they share with Critters (J.Bounty; TofuCritters.lua). Server prefix BTY (src/JournalTofuBounty.cpp).
--
-- The faction leaders are on PvP's Cities (TofuPvpBosses.lua), which shows them on Exploration through J.OpenCreatureSpot below. Who of the view killed what counts from install plus what the achievements already prove.
--
-- Counted: every entry once for the account, whichever faction did it (Chris, 2026-12-26). A critter counts once it was killed or given a /love (Chris, 2026-12-30).

local J = Journal
local Unescape = J.Unescape

local STATE_KILLED, STATE_KILLED_ACH, STATE_LOVED, STATE_LOVED_ACH = 0x1, 0x2, 0x4, 0x8
local RANK_ELITE, RANK_RARE_ELITE, RANK_BOSS, RANK_RARE = 1, 2, 3, 4

-- The three pages by the server's section letter.
local SECTIONS = {
	R = { key = "rares", name = "Rares", icon = "Interface\\Icons\\INV_Misc_Head_Dragon_01", tip = "Rares killed, in the view shown. One kill counts for the whole account." },
	C = { key = "critters", name = "Critters", icon = "Interface\\Icons\\Spell_Magic_PolymorphRabbit", tip = "Critters killed or given a /love, in the view shown. One counts for the whole account." },
	W = { key = "bosses", name = "Elite & World Bosses", icon = "Interface\\Icons\\INV_Misc_Head_Dragon_Black", tip = "World bosses and outdoor elite bosses killed, in the view shown. One kill counts for the whole account." },
}
local PLACE_ICONS = { ["Dungeons and raids"] = "Interface\\Icons\\Achievement_Boss_EdwinVancleef", ["Elsewhere"] = "Interface\\Icons\\INV_Misc_Map_01", ["Summoned"] = "Interface\\Icons\\INV_Misc_Rune_01" }

local function has(flags, b) return bit.band(flags or 0, b) ~= 0 end
local function killed(state) return has(state, STATE_KILLED) or has(state, STATE_KILLED_ACH) end
local function loved(state) return has(state, STATE_LOVED) or has(state, STATE_LOVED_ACH) end
local function critterDone(e) return killed(e.state) or loved(e.state) end

-- The Filter's options, per page.
for letter, s in pairs(SECTIONS) do
	local function isKilled(e) return killed(e.state) end
	local function isLoved(e) return loved(e.state) end
	local love = letter == "C" and J.Filters.Choices("Love", { { "loved", "Loved", isLoved }, { "notLoved", "Not loved", function (e) return not isLoved(e) end } }) or {}
	local kinds = letter == "W" and J.Filters.Choices("Kind", { { "world", "World bosses", function (e) return e.rank == RANK_BOSS end }, { "elite", "Elite bosses", function (e) return e.rank ~= RANK_BOSS end } }) or {}
	J.UseFilter(s.key, { J.Filters.Progress(isKilled, { "killed", "Killed" }, { "notKilled", "Not killed" }), love, kinds, J.Filters.Locked(letter == "C" and critterDone or isKilled), letter ~= "C" and J.Filters.Leaves(isKilled) or {}, J.Filters.Unobtainable(letter == "C" and critterDone or isKilled, function (e) return e.gone end) })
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
					C = { total = tonumber(m[6]) or 0, done = tonumber(m[11]) or tonumber(m[7]) or 0 }, -- killed or loved; an older server sends the loved ones alone
					W = { total = tonumber(m[9]) or 0, killed = tonumber(m[10]) or 0 },
				},
			}
			for _, r in ipairs(result.rows) do
				if r[1] == "G" and SECTIONS[tostring(r[3])] then
					local g = {
						id = tonumber(r[2]) or 0, section = tostring(r[3]), where = tostring(r[4]),
						era = tonumber(r[6]) or 0, total = tonumber(r[7]) or 0, killed = tonumber(r[8]) or 0, done = tonumber(r[12]) or tonumber(r[9]) or 0,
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

-- The sub-tabs' labels: rares and world bosses killed, critters killed or loved.
local function report(overview)
	for letter, s in pairs(SECTIONS) do
		local function count(o)
			local t = o.totals[letter]
			return letter == "C" and t.done or t.killed, t.total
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
	if section == "C" then J.Bounty.WantCritters(zone) end
	local key = SECTIONS[section].key
	J.RememberPlace(key)
	local wasShown = Journal.IsTabShown(key)
	J.OpenSection(key)
	if wasShown then J.Fire("BOUNTY_TARGET", section) end
end
function J.OpenWorldBoss(entry) J.OpenBounty("W", nil, entry) end

local ORDER = { ["Eastern Kingdoms"] = 1, ["Kalimdor"] = 2, ["Outland"] = 3, ["Northrend"] = 4, ["Dungeons and raids"] = 6, ["Elsewhere"] = 7, ["Summoned"] = 8 }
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

local SPOT = "Interface\\Icons\\INV_Misc_Map_01"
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
	end

	if not d.Fold("where", "Location", where and #where.spots > 0 and J.Number(#where.spots) or nil, nil, where and #where.spots) then return end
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
end

-- What a zone or dungeon is in, for Organize: a continent, dungeons and raids, or summoned.
local function landNode(section, parent, tip) return { id = section .. ":" .. parent, name = parent, order = ORDER[parent] or 5, icon = PLACE_ICONS[parent] or J.NameIcon(parent), tip = tip } end

-- For Critters (TofuCritters.lua).
J.Bounty = { SECTIONS = SECTIONS, ORDER = ORDER, Killed = killed, Loved = loved, CritterDone = critterDone, Outdated = old, Saved = saved, ByWhom = byWhom, KillLines = killLines, LandNode = landNode }

-----------------------------------------
-- Elite & World Bosses and Rares (keys bosses and rares): one page for both, laid out as a dungeon's (Chris, 2026-12-28, 30, and 31). Left: every boss or rare under its zone, by place, expansion, or progression stage, the bosses first by kind; what nobody can meet stands under Unobtainable, in no total. Middle: the zone's map with a skull on each spawn, or the creature's model, large; under it a card with a small model, a sentence or two of lore, and for a world boss tips. Right: Overview (when it is there and where, how long it takes to come back, who killed it, and core's boss view) and Loot (the instance page's list, Loot.lua). The list is server command BTYB (src/JournalTofuBounty.cpp), the fight and the loot INSC, INSA, INSW, and INSL (src/JournalTofuInstance.cpp). The rares' lore and icons are J.RARE_LORE (RareLore.lua, generated).
--
-- A rare of several zones is an entry in each and counts once. One in a dungeon has no map here: its model stands in the middle, and Location opens the dungeon's page. Whether a rare is up is not told (Chris, 2026-12-30).
--
-- JournalCharDB.tofuCreatures.<key> keeps tab ("loot") and stage = "model" while the player prefers the model large, as JournalCharDB.instanceStage does for a dungeon.

do
	local RIGHT_WIDTH, GAP, MODEL_WIDTH = 386, 6, 160 -- as Instance.lua's
	local RING, SKULL = "Interface\\AddOns\\Journal\\Art\\World\\icons", "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8"
	local TABS = { { "overview", "overview" }, { "loot", "loot" } }
	local GREY, UP, DOWN = { 0.62, 0.62, 0.62 }, { 0.4, 1, 0.4 }, { 1, 0.4, 0.4 }
	local MOST_SPOTS = 60 -- the server sends no more places of a creature
	local ASK_AGAIN = 20 -- seconds until Overview asks again whether the boss is up

	-- Each world boss's icon, its place in the lore (zone, entry), and the card's texts. By hand, 2026-12-29 and 31, from data/lore and the boss scripts and spells at core 020e207. An elite boss gets a plain sentence (about).
	local BOSSES = {
		[6109] = { icon = "INV_Misc_Head_Dragon_Blue", zone = 16, entry = 16304, lore = "A great dragon of the blue flight, who ranges the south of Azshara and guards the secrets of the arcane.", bring = "a magic dispel for Chill.", watch = "for Reflection: hold your spells while it is up. Whoever dies to him is marked, and stunned if they come back to the fight." },
		[12397] = { icon = "Spell_Shadow_SummonFelGuard", zone = 4, entry = 4009, lore = "A demon lord driven back to the Tainted Scar after the Legion's defeat in the Third War, until the Dark Portal opened again.", bring = "curse removal for Mark of Kazzak, and a magic dispel for Twisted Reflection, which heals him.", watch = "for your mana: Mark of Kazzak drains it, and whoever has none left explodes." },
		[14887] = { icon = "INV_Misc_Head_Dragon_Green", zone = 331, entry = 331037, lore = "One of Ysera's chief servants, who comes out of the Emerald Dream at Bough Shadow twisted by the Nightmare.", watch = "for the druid spirits she calls at 75, 50, and 25% health, and the green fog, which puts you to sleep." },
		[14888] = { icon = "INV_Misc_Head_Dragon_Green", zone = 47, entry = 47010, lore = "Once a lieutenant of Ysera, he has returned from the Dream at Seradane twisted by the Nightmare.", watch = "for the spirits he draws out of you at 75, 50, and 25% health: they heal him if they reach him. The green fog puts you to sleep." },
		[14889] = { icon = "INV_Misc_Head_Dragon_Green", zone = 357, entry = 357009, lore = "A huge green dragon twisted by the Nightmare, seen at Dream Bough, where the waking world touches the Dream.", bring = "a disease cure for Volatile Infection.", watch = "for Corruption of the Earth at 75, 50, and 25% health, which takes a share of everyone's health, and the green fog, which puts you to sleep." },
		[14890] = { icon = "INV_Misc_Head_Dragon_Green", zone = 10, entry = 10015, lore = "A green dragon lost to the Nightmare, who rages in the Twilight Grove that peace is a fleeting thing.", watch = "for his shades: at 75, 50, and 25% health he leaves the fight to three of them. He fears, and the green fog puts you to sleep." },
		[17711] = { icon = "Spell_Shadow_SummonInfernal", zone = 3520, lore = "A war machine of the Burning Legion that walks the ground before the Black Temple.", watch = "for Earthquake, which hits everyone, and Crush Armor on the tank. Whoever he kills is marked, and dies again if they come back to the fight." },
		[18728] = { icon = "Spell_Shadow_SummonFelGuard", zone = 3483, entry = 3483304, lore = "The doom lord who reopened the Dark Portal and commands the Burning Legion in Outland from the Throne of Kil'jaeden.", bring = "a magic dispel for Twisted Reflection, which heals him.", watch = "for your mana: Mark of Kazzak drains it, and whoever has none left explodes. Every death heals him." },
		[14435] = { icon = "INV_Sword_39", zone = 1377, entry = 1377305, lore = "The Windseeker, prince of the air elementals, whose essence was split and bound. Highlord Demitrian calls him back for whoever holds both halves of the bindings." },
		[14862] = { icon = "INV_Misc_Bone_HumanSkull_01", lore = "An emissary of the Qiraji who comes to Silithus when somebody draws the ancient glyphs for the quest The Calling." },
		[15203] = { icon = "Spell_Fire_Fire", lore = "Prince of the Abyssal Council's fire, called at a Greater Wind Stone in Silithus by those who wear the full disguise and signet of the Twilight's Hammer.", watch = "for Blast Wave, and for Mark of Flames, which makes fire hurt more." },
		[15204] = { icon = "Spell_Nature_Cyclone", lore = "High marshal of the Abyssal Council's air, called at a Greater Wind Stone in Silithus by those who wear the full disguise and signet of the Twilight's Hammer.", watch = "for Enveloping Winds, which takes a player out of the fight, and Updraft." },
		[15205] = { icon = "Spell_Nature_EarthShock", lore = "Baron of the Abyssal Council's earth, called at a Greater Wind Stone in Silithus by those who wear the full disguise and signet of the Twilight's Hammer.", watch = "for Massive Tremor, which hits everyone near him, and Mortal Strike on the tank." },
		[15305] = { icon = "Spell_Frost_SummonWaterElemental", lore = "Lord of the Abyssal Council's water, called at a Greater Wind Stone in Silithus by those who wear the full disguise and signet of the Twilight's Hammer.", bring = "a poison cure for Venom Spit.", watch = "for Sunder Armor on the tank." },
		[15467] = { icon = "Ability_Hunter_Pet_CoreHound", lore = "A two-headed hound of the old war, who rises from Lake Elune'ara in Moonglade during the Lunar Festival when enough fireworks are lit and his minions fall.", watch = "for Starfall and his cleave. The light that is left where he dies gives a blessing: stand in it." },
		[15571] = { icon = "INV_Misc_Fish_01", zone = 16, entry = 16022, lore = "A monster of the deep in Azshara's Bay of Storms, who carries a shard of the Scepter of the Shifting Sands and comes to an arcanite buoy.", watch = "for the water: the fight is on and under the waves." },
		[18338] = { icon = "Spell_Shadow_SummonFelGuard", lore = "A doom lord who led the Burning Legion's attack on the cities of Azeroth in the days before the Dark Portal opened again." },
		[9503000] = { icon = "INV_Misc_Bone_HumanSkull_01", lore = "What the Corrupted Ashbringer keeps of Highlord Mograine. Tirion Fordring draws it out in the Eastern Plaguelands, and it must be beaten to cleanse the blade.", bring = "about ten players.", watch = "for Mortal Strike, Shadow Bolt Volley, and a frenzy below 30% health." },
		[28103] = { icon = "INV_Misc_Bone_HumanSkull_01", zone = 3711, entry = 3711037, lore = "One of the three who lead the Scourge down the Avalanche into Sholazar Basin.", bring = "Freya's Horn and the Etymidian, which the quest Reclamation lends you.", watch = "for Mortal Strike and Shadow Barrage." },
		[28208] = { icon = "INV_Misc_Head_Dragon_01", zone = 3711, entry = 3711037, lore = "The frost wyrm among the three who lead the Scourge down the Avalanche into Sholazar Basin.", bring = "Freya's Horn and the Etymidian, which the quest Reclamation lends you.", watch = "for Wing Buffet and the skeletons he calls." },
		[28212] = { icon = "INV_Misc_Bone_HumanSkull_01", zone = 3711, entry = 3711037, lore = "The sculptor of flesh among the three who lead the Scourge down the Avalanche into Sholazar Basin.", bring = "Freya's Horn and the Etymidian, which the quest Reclamation lends you.", watch = "for Poison Spray." },
		[31099] = { icon = "INV_Misc_Bone_HumanSkull_01", lore = "The abomination of Naxxramas, whom the Lich King sends to Acherus when the Knights of the Ebon Blade turn on him. Only a Death Knight on the last quests of the Scarlet Enclave meets him here.", watch = "for Hateful Strike, and a frenzy at 5% health." },
		[31565] = { icon = "Spell_Shadow_AntiShadow", zone = 1497, entry = 1497402, lore = "The dreadlord who served Sylvanas and betrayed her at the Wrath Gate. Thrall and the Horde fight their way to him in the Undercity.", watch = "for Shadow Bolt Volley. Thrall's strength carries you through the battle: stay near him." },
		[31844] = { icon = "INV_Misc_Bone_HumanSkull_01", zone = 1497, entry = 1497402, lore = "The first thing that Putress's plague throws at Thrall and the Horde in the courtyard over the Undercity.", watch = "for where Thrall is: his strength carries you through the battle." },
		[32483] = { icon = "Ability_Hunter_Pet_Worm", zone = 1497, entry = 1497402, lore = "A worm grown fat on blight, which bars King Varian's way through the sewers of the Undercity.", watch = "for Blight Breath, and for Ingest, which swallows a player." },
		[32511] = { icon = "INV_Misc_Bone_HumanSkull_01", zone = 1497, entry = 1497402, lore = "The gatekeeper of the traitors in the Undercity, who stands before the inner rooms.", watch = "for Veil of Shadow, which cuts healing." },
		[32588] = { icon = "Achievement_Boss_Illidan", lore = "A vision of the past. As Arthas you fight the duel at the foot of Icecrown again, on the quest The Hunter and the Prince.", watch = "for your health: you have only what the vision lends you." },
	}
	local TIPS = { { "bring", "Bring", "80d67a" }, { "watch", "Watch", "ff997a" } }

	-- What the card says of a creature: { lore, bring, watch, zone and entry of its lore, icon (a file) }.
	local function about(e)
		if BOSSES[e.entry] then return BOSSES[e.entry] end
		if e.section == "W" then return { lore = "An elite boss" .. (e.zoneName ~= "" and " of " .. e.zoneName or "") .. (e.brings == "Q" and ", there for a quest." or e.brings == "S" and ", who comes only when called." or ".") } end
		local known = J.RARE_LORE[e.entry]
		if known then return { lore = known[1], icon = known[2], zone = known[3], entry = known[4] } end
		-- One the generated list doesn't have, from a module or a later core.
		local place = J.NonEmpty(not e.summoned and e.areas:match("^[^,]+") or "")
		return { lore = "A rare creature " .. (e.summoned and "that comes only when it is called" or "seen " .. (place and "around " .. place .. (e.zoneName ~= "" and place ~= e.zoneName and ", in " .. e.zoneName or "") or "in " .. (e.zoneName ~= "" and e.zoneName or "the wilds"))) .. "." }
	end

	-----------------------------------------
	-- the lists, by section and view: { view, at, entries, overview, byId = the overview's zones }

	local known = { W = {}, R = {} }
	J.On("CACHE_RESET", function () known = { W = {}, R = {} } end)

	local function load(section, view, done)
		J.LoadBounty(view, function (overview)
			if not overview then done(nil) return end
			J.Request("BTYB", section == "W" and { view } or { view, section }, function (result)
				if not result then done(nil) return end
				local out = { view = view, at = J.Now(), entries = {}, overview = overview, byId = overview.byId }
				for _, r in ipairs(result.rows) do
					local e = parseEntry(r, section, view)
					local g = overview.byId[e.group]
					e.zone, e.zoneName, e.parent, e.instance = g and g.zone, g and g.label or "", g and g.parent or "Elsewhere", g and g.instance
					-- the stages it is there for; a server without them knows only its zone's
					e.era, e.ends = tonumber(r[20]) or e.era, tonumber(r[21]) or 0
					-- what nobody can meet, what brings it (Q a quest, S somebody calls it), and its holiday; a server without them lists only what stands there
					e.gone, e.brings, e.event = tonumber(r[22]) == 1, J.NonEmpty(text(r[23])), J.NonEmpty(text(r[24]))
					table.insert(out.entries, e)
				end
				known[section][view] = out
				done(out)
			end)
		end, outdated(view))
	end

	-----------------------------------------
	-- progression

	local function past(e) return J.LeaveState(e.ends) == "gone" end

	-- The stages in a few words, for the sidebar: "stage 8+", "before stage 8"; nil without any.
	local function stagesShort(e)
		if not J.Has(J.HELLO_PROGRESSION) then return nil end
		if e.ends > 0 then return "|cff" .. (past(e) and "ff5555" or "c299ff") .. "before stage " .. e.ends .. "|r" end
		return e.era > 0 and "stage " .. e.era .. "+" or nil
	end

	-- For Overview: a text and its color.
	local function stagesLong(e)
		if e.ends > 0 then return "Only before stage " .. e.ends .. (past(e) and ": gone for this character" or ""), past(e) and DOWN or J.PROGRESSION_COLOR end
		if e.era == 0 then return "At every stage" end
		local how = J.STAGE_OPENED_BY[e.era]
		return "From stage " .. e.era .. " on (" .. (J.TIER_NAMES[e.era] or J.EraName(e.era)) .. ")" .. (J.StageLocked(e.era) and how and ": " .. how:sub(1, 1):lower() .. how:sub(2) or ""), J.StageLocked(e.era) and DOWN or nil
	end

	-----------------------------------------
	-- the stage, the card, and the tabs

	-- The zone's whole map, with a skull on every place the creature stands at; the more there are, the smaller.
	local PINS = { { 1, 34 }, { 4, 28 }, { 12, 22 }, { math.huge, 17 } } -- up to so many places, so large
	local function createMap(parent)
		local map = J.CreateMapViewer(parent)
		local pins = J.CreatePool(function ()
			local pin = CreateFrame("Frame", nil, map.top)
			pin:EnableMouse(true)
			J.SetTooltip(pin, function (tip) map.tip(tip, pin.spot) end)
			local ring = pin:CreateTexture(nil, "BORDER")
			pin.skull = pin:CreateTexture(nil, "ARTWORK")
			ring:SetTexture(RING)
			ring:SetTexCoord(0.5, 0.75, 0.5, 0.75)
			ring:SetVertexColor(1, 0.15, 0.1)
			ring:SetAllPoints(pin)
			pin.skull:SetTexture(SKULL)
			pin.skull:SetPoint("CENTER", pin, "CENTER", 0, 0)
			return pin
		end)
		map.spots = {}
		function map.paint(v)
			pins:Reset()
			local size
			for _, p in ipairs(PINS) do size = size or #v.spots <= p[1] and p[2] or nil end
			for _, spot in ipairs(v.spots) do
				local x, y, shown = v:Spot(spot[1], spot[2])
				if shown then
					local pin = pins:Get()
					pin.spot = spot.place
					pin:SetSize(size, size)
					pin.skull:SetSize(size * 0.55, size * 0.55)
					pin:ClearAllPoints()
					pin:SetPoint("CENTER", v, "TOPLEFT", x, -y)
				end
			end
		end
		-- places: what BTYW answered, or nil; those in another zone are left out
		function map.Draw(zone, places)
			local z = J.WORLD_ZONES[zone]
			map.spots = {}
			for _, s in ipairs(places and places.spots or {}) do
				if s.x >= 0 and s.y >= 0 and s.zone == places.spots[1].zone then table.insert(map.spots, { s.x / 1000 * J.MAP_WIDTH, s.y / 1000 * J.MAP_HEIGHT, place = s }) end
			end
			map:SetMap({ folder = z.map, tile = z.tile, overlays = z.overlays, x = 0, y = 0, w = J.MAP_WIDTH }, zone)
		end
		return map
	end

	local function build(frame, page, SECTION)
		local function kept() return saved(SECTIONS[SECTION].key) end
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
		local map = createMap(stage.host)
		map:SetPoint("TOPLEFT", stage.host, "TOPLEFT", 0, 0)
		middle:SetScript("OnSizeChanged", function (_, width, height)
			if not width or width < 100 then return end
			top:SetHeight(math.min(width * J.MAP_HEIGHT / J.MAP_WIDTH, math.max(200, (height or 555) - 130)))
			if page.picked and frame:IsVisible() then redraw() end
		end)

		local overview = J.CreateBossView(area)
		local loot = J.CreateLootPane(function ()
			local e = page.picked
			return e and { key = SECTION .. e.entry, load = function (done) J.LoadBossLoot(e.entry, done) end, nothing = SECTION == "W" and "This boss drops nothing the Journal lists." or "It drops nothing the Journal lists. World drops are left out." } or nil
		end)
		loot:SetParent(area)
		loot:SetPoint("TOPLEFT", area, "TOPLEFT", 6, -6)
		loot:SetPoint("BOTTOMRIGHT", area, "BOTTOMRIGHT", -6, 6)
		J.On("ITEM_INFO", function () if loot:IsVisible() then loot:Refresh() end end)
		page.stage, page.map = stage, map

		-- When it is there, where, whether it is up, and who killed it.
		local function facts(e, places)
			local fact = overview.Fact
			if e.gone then
				fact("Unobtainable", e.areas, function (tip) tip:AddLine("Nobody can meet it on this server. It counts in no total.", 1, 1, 1, true) end, DOWN)
				if not killed(e.state) then return end
			elseif J.Has(J.HELLO_PROGRESSION) then
				local text, color = stagesLong(e)
				fact("Stage", text, function (tip) tip:AddLine("You are at progression stage " .. (J.state or 0) .. "/18. A character outside of its stages can't see it.", 1, 1, 1, true) end, color) -- own: a sentence
			end
			local s = places and places.spots[1]
			local how = places and J.NonEmpty(places.how)
			if how and not e.gone then
				local quest = e.brings == "Q"
				fact("Brought by", (how:gsub("^Summoned:? ?", ""):gsub("^%l", string.upper)), function (tip) tip:AddLine(quest and "It is there to fight while somebody is on this quest." or "It has no place of its own: it comes when something calls it.", 1, 1, 1, true) end)
			end
			if e.event then fact("Holiday", e.event, function (tip) tip:AddLine("It is there only during this holiday.", 1, 1, 1, true) end, J.PROGRESSION_COLOR) end
			if (e.instance or 0) > 0 then
				fact("Location", e.zoneName, function (tip) tip:AddLine("Click to open its page.", 1, 1, 1) end, nil, function () J.OpenInstance(e.instance) end)
			elseif not s then
				fact("Location", places and (e.zoneName ~= "" and e.zoneName or "Nobody can tell") or "...")
			else
				local mapped = J.WORLD_ZONES[e.zone or 0] and s.x >= 0
				local place = s.area ~= "" and s.area .. ", " .. s.zone or s.zone
				if #places.spots > 1 then
					place = (#places.spots >= MOST_SPOTS and MOST_SPOTS .. " places or more in " or #places.spots .. " places in ") .. e.zoneName
				end
				fact("Location", place, function (tip)
					if #places.spots > 1 and e.areas ~= "" then tip:AddLine(e.areas, 1, 1, 1, true) end
					tip:AddLine(mapped and "Click to see it on Exploration's map." or "Click to flag it on your map.", 1, 1, 1)
				end, nil, function ()
					if not mapped then J.FlagSpot(e.entry, e.name, e.group, s.index) return end
					if #places.spots == 1 then J.OpenExploreSpot(e.zone, { x = s.x / 1000, y = s.y / 1000, name = e.name, place = place }) return end
					local ground = {}
					for _, x in ipairs(places.spots) do if x.x >= 0 and x.zone == s.zone then table.insert(ground, { x.x / 1000, x.y / 1000 }) end end
					J.OpenExploreSpot(e.zone, { name = e.name, ground = ground })
				end)
				if SECTION == "W" and s.delay then
					local left = s.back and s.back - (GetTime() - places.at)
					local hidden = J.StageLocked(e.era) or past(e)
					if not left then
						fact("Right now", "Nobody can tell")
					elseif left <= 0 then
						fact("Right now", hidden and "Up, but not for this character" or "Up", nil, hidden and GREY or UP)
					else
						fact("Right now", "Killed. Back in " .. J.Duration(left), nil, DOWN)
					end
				end
				local least, most
				for _, x in ipairs(places.spots) do if x.delay then least, most = math.min(least or x.delay, x.delay), math.max(most or 0, x.delay) end end
				if least then fact("Comes back", (least == most and J.Duration(least) or J.Duration(least) .. " to " .. J.Duration(most)) .. " after a kill") end
			end
			local lines = killLines(e)
			fact("Killed", killed(e.state) and (byWhom(e.killedBy, e.killedAt):gsub("^ ", ""):gsub("^%l", string.upper)) or "Not yet", function (tip) for _, l in ipairs(lines) do tip:AddLine(l[1], 1, 1, 1, true) end end, killed(e.state) and UP or DOWN)
		end

		local function drawNotes(e)
			local about, n = about(e), notes
			if n.about ~= e.id then
				n.about = e.id
				n.area:ScrollToTop()
			end
			n.Begin()
			n.Line(e.name, 1, 0.82, 0)
			if not BOSSES[e.entry] then n.Line(rankText(e.rank) .. ", level " .. levelText(e) .. ", ID " .. e.entry, 0.75, 0.75, 0.75, "GameFontHighlightSmall") end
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

			local width = math.floor(middle:GetWidth() or 0)
			local hidden = J.StageLocked(e.era) or past(e)
			local hasMap = J.WORLD_ZONES[e.zone or 0] ~= nil and width > 60
			local onMap = stage.Show({ name = e.name, creature = unit or e.entry, locked = hidden, map = hasMap, model = db.stage == "model" })
			J.SetShown(map, onMap)
			-- without a map the model is large already, so the card is the text's
			J.SetShown(model, hasMap)
			texts:SetPoint("TOPLEFT", hasMap and model or card, hasMap and "TOPRIGHT" or "TOPLEFT", 4, 0)
			if onMap then
				map.width, map.height = width, math.floor(math.min(width * J.MAP_HEIGHT / J.MAP_WIDTH, top:GetHeight() or 376))
				map.tip = function (tip, spot)
					tip:SetText(e.name, 1, 0.82, 0)
					tip:AddLine((spot.area ~= "" and spot.area .. ", " or "") .. spot.zone, 1, 1, 1)
					tip:AddLine(string.format("%.1f, %.1f", spot.x / 10, spot.y / 10), 0.75, 0.75, 0.75)
				end
				map.Draw(e.zone, places)
			end

			local spec = { key = SECTION .. e.entry, title = e.name, before = function () facts(e, places) end, picked = unit or e.entry, pick = function (creature)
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
			if SECTION == "W" and places and GetTime() - places.at > ASK_AGAIN and page.askedAt ~= places.at then
				page.askedAt = places.at -- once for each answer
				page.Reload()
			end
		end
	end

	-----------------------------------------
	-- the pages

	local ZONE_ID = 10000000 -- a sidebar row of a creature: its group times this and its entry, a number, so that it is the same row in every order
	local KINDS = {
		[true] = { id = "kindworld", name = "World Bosses", icon = SECTIONS.W.icon, order = 1, tip = "Killed. Creatures of boss rank, for a group or a raid." },
		[false] = { id = "kindelite", name = "Elite Bosses", icon = "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01", order = 2, tip = "Killed. Outdoor elites with many times the health of their level, or the target of a group quest." },
	}
	-- What nobody can meet: in every order under this row, and in no total.
	local GONE = { id = "gone", name = "Unobtainable", icon = "Interface\\Icons\\INV_Misc_Bone_Skull_02", order = 99, tip = "Never released, or of an event that doesn't run on this server." }

	local function create(panel, SECTION)
		local KEY, rares = SECTIONS[SECTION].key, SECTION == "R"
		local function kept()
			local db = saved(KEY)
			if type(db.at.place) == "number" and db.at.place < ZONE_ID then db.at.place = nil end -- a zone or a boss, from before 2027
			return db
		end
		local draw
		local function creatureNode(e)
			local icon = about(e).icon
			return { id = (e.group + 1) * ZONE_ID + e.entry, name = e.name, order = e.minLevel, icon = icon and "Interface\\Icons\\" .. icon or J.NameIcon(e.name), note = not (rares and e.ends == 0) and stagesShort(e) or "Lv " .. levelText(e), tip = function (tip)
				tip:AddLine(rankText(e.rank) .. (e.zoneName ~= "" and ", " .. e.zoneName or "") .. ", level " .. levelText(e), 1, 1, 1)
				if e.gone then tip:AddLine(e.areas .. ". It counts in no total.", 1, 0.33, 0.33, true) return end
				tip:AddLine(killed(e.state) and "Killed" .. byWhom(e.killedBy, e.killedAt) or "Not killed yet", 0.8, 0.8, 0.8, true)
				if e.brings and e.areas ~= "" and e.spawns == 0 then tip:AddLine(e.areas, 0.8, 0.8, 0.8, true) end
				if e.event then tip:AddLine("Limited time: " .. e.event, J.PROGRESSION_COLOR[1], J.PROGRESSION_COLOR[2], J.PROGRESSION_COLOR[3], true) end
				if J.LeaveNote(e.ends) then tip:AddLine("Progression: here only for a character before stage " .. e.ends .. "/18.", J.PROGRESSION_COLOR[1], J.PROGRESSION_COLOR[2], J.PROGRESSION_COLOR[3], true) end
			end }
		end
		-- What stands under a top row: a creature under its zone, dungeon, or way to be summoned; one that nobody can meet has none.
		local function under(e)
			if e.gone then return { creatureNode(e) } end
			return { { id = "g" .. e.group, name = e.zoneName, icon = J.NameIcon(e.zoneName), tip = "Killed" }, creatureNode(e) }
		end
		local function path(top, e)
			local out = under(e)
			table.insert(out, 1, e.gone and GONE or top)
			return out
		end
		local function stageNode(e)
			local from = e.ends > 0 and 0 or e.era
			return { id = "stage" .. from, name = from == 0 and "From the start" or "Stage " .. from .. ": " .. (J.TIER_NAMES[from] or J.EraName(from)), order = from, icon = "Interface\\Icons\\INV_Misc_Book_09", tip = "Killed" }
		end
		local function parentNode(e)
			return landNode(SECTION, e.parent, "Killed")
		end
		local orders = {
			J.OrderBy(J.Derive(J.FACETS.expansion, { of = function (_, e) return e.gone and GONE or J.FACETS.expansion:of(e) end }), under, { tip = "Which part of the progression opens each one on this server.", when = false }),
			{ key = "stage", name = "By progression stage", tip = "The stage each one is there from.", when = function () return J.Has(J.HELLO_PROGRESSION) end, path = function (e)
				local out = path(stageNode(e), e)
				if not e.gone then out[2].id = out[1].id .. "/" .. out[2].id end -- a zone can stand under several stages
				return out
			end },
			{ key = "place", name = "By place", tip = rares and "Where they live: continents and their zones, dungeons and raids, and what is summoned." or "Where they are fought: continents and their zones.", path = function (e) return path(parentNode(e), e) end },
		}
		if rares then
			table.insert(orders, 1, table.remove(orders))
		else
			table.insert(orders, 1, { key = "kind", name = "By kind", tip = "World bosses, and the elite bosses of each zone.", path = function (e)
				local world = e.rank == RANK_BOSS
				local out = path(KINDS[world], e)
				if e.gone then return out end
				if world then table.remove(out, 2) else out[2].id = "elite/" .. out[2].id end
				return out
			end })
		end
		J.CreateCatalogPage(panel, {
			key = KEY, saved = kept, loading = rares and "Loading the rares..." or "Loading the bosses...",
			place = { get = function () return kept().tab end, set = function (tab) kept().tab = tab end },
			data = {
				perView = true,
				peek = function (view) return known[SECTION][view] end,
				load = function (view, done) load(SECTION, view, done) end,
				outdated = function (view) return old(known[SECTION][view]) end,
				items = function (data) return data.entries end,
				report = function (data) report(data.overview) end,
			},
			target = function (data)
				local zone, boss = wanted[SECTION], not rares and wanted.boss or nil
				wanted[SECTION] = nil
				if not rares then wanted.boss = nil end
				for _, e in ipairs((zone or boss) and data.entries or {}) do if boss and e.entry == boss or zone and e.zone == zone then return e end end
			end,
			organize = {
				orders = orders,
				count = function (e)
					if e.gone then return 0, 0 end
					return killed(e.state) and 1 or 0, 1
				end,
				unit = function (e) return e.entry end,
			},
			search = { match = function (e, words)
				return e.name:lower():find(words, 1, true) ~= nil or e.zoneName:lower():find(words, 1, true) ~= nil or e.areas:lower():find(words, 1, true) ~= nil or tostring(e.entry) == words
			end },
			list = { width = 330, draw = drawRow },
			detail = {
				model = 170, build = function (d, page) J.CreatePanelRows(d, { page = KEY, redraw = function () page.DrawDetail() end }) end, draw = drawDetail, steady = true,
				load = function (e, done) loadWhere(e.entry, e.group, function (places) done(places or { how = "", spots = {}, at = GetTime() }) end) end,
				-- The row picked is the creature itself; what a search finds is listed until one is picked.
				default = function (page) return not page.Searching() and page.entries[1] or nil end,
			},
			scene = {
				build = function (frame, page) draw = build(frame, page, SECTION) end,
				mode = function (page) return page.picked and "full" or nil end,
				draw = function (_, page) draw(page.picked, page.extra) end,
			},
		})
		J.On("BOUNTY_TARGET", function (section) if section == SECTION and panel:IsVisible() then panel.Page.Open() end end)
	end

	for _, letter in ipairs({ "R", "W" }) do
		Journal.TofuTab(SECTIONS[letter].key, {
			enabled = true, icon = SECTIONS[letter].icon, build = function (panel) create(panel, letter) end,
			onShow = function (panel) if panel.Page then panel.Page.Open() end end,
		})
	end
end

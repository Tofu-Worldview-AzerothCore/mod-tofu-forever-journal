-- Tofu Worldview fork: World's Reputations sub-tab: every faction, how far each character of the account is with it, where its people are, what each standing buys, how to raise it, and the game's own reputation bar. Core's catalog page (CorePage.lua) with core's goods (CoreVendorGoods.lua). The map beside a faction's standing is the Quests pane's (TofuQuestMap.lua): its people, or the creature or target that was clicked under Kills or Quests. Server side: src/JournalTofuReputations.cpp (REP, REPI, REPS, REPF).
--
-- An entry is core's (era, faction, doneHere, by, first) with { id, name, group, expansion, about, note, uncounted, rival, home, tabard, symbol, leader, all = { { character, standing } } by standing }. Done: exalted.

local J = Journal
local KEY = "reputations"
local ICONS = "Interface\\Icons\\"

local NEUTRAL, EXALTED = 3, 7 -- ranks: hated to exalted, 0 to 7
local BOTTOM = { [0] = -42000, -6000, -3000, 0, 3000, 9000, 21000, 42000 }
local SIZE = { [0] = 36000, 3000, 3000, 3000, 6000, 12000, 21000, 1000 }
local COLOR = { [0] = { 0.9, 0.25, 0.2 }, { 0.9, 0.25, 0.2 }, { 0.95, 0.5, 0.2 }, { 0.95, 0.85, 0.3 }, { 0.45, 0.85, 0.35 }, { 0.35, 0.9, 0.6 }, { 0.35, 0.8, 0.95 }, { 0.8, 0.6, 1 } }

local function icon(name) return ICONS .. name end
local TOP = {
	cities = { id = "cities", order = 1, name = "Cities", icon = icon("INV_Misc_Tournaments_banner_Human") },
	world = { id = "world", order = 2, name = "World", icon = icon("Achievement_Reputation_01") },
	raids = { id = "raids", order = 3, name = "Raids", icon = icon("INV_Misc_Bone_HumanSkull_01"), tip = "Factions that a raid's kills raise." },
	pvp = { id = "pvp", order = 4, name = "PvP", icon = icon("INV_BannerPVP_02"), tip = "Factions of the battlegrounds." },
}
local UNDER = {
	A = { id = "cities/A", order = 1, name = "Alliance", icon = icon("INV_BannerPVP_02") },
	H = { id = "cities/H", order = 2, name = "Horde", icon = icon("INV_BannerPVP_01") },
	G = { id = "cities/G", order = 3, name = "Steamwheedle Cartel", icon = icon("Achievement_GoblinHead") },
}

-- { id, name, group (A, H, G: cities; W: world; R: raids; P: PvP), expansion, side, about, more }; more.symbol: the race whose tournament symbol stands for a city; more.leader: { creature, name }, one of PvP's Cities
local F = {
	{ 72, "Stormwind", "A", 1, "A", "The human capital, in Elwynn Forest.", { symbol = "human", leader = { 29611, "King Varian Wrynn" } } },
	{ 47, "Ironforge", "A", 1, "A", "The mountain city of the dwarves, in Dun Morogh.", { symbol = "dwarf", leader = { 2784, "King Magni Bronzebeard" } } },
	{ 69, "Darnassus", "A", 1, "A", "The night elves' city in the boughs of Teldrassil.", { symbol = "nightelf", leader = { 7999, "Tyrande Whisperwind" } } },
	{ 54, "Gnomeregan Exiles", "A", 1, "A", "The gnomes who lost Gnomeregan and live on in Ironforge.", { symbol = "gnome", leader = { 7937, "High Tinker Mekkatorque" } } },
	{ 930, "Exodar", "A", 2, "A", "The draenei and their crashed ship on Azuremyst Isle.", { symbol = "draenei", leader = { 17468, "Prophet Velen" } } },
	{ 76, "Orgrimmar", "H", 1, "H", "The orcs' capital, in Durotar.", { symbol = "orc", leader = { 4949, "Thrall" } } },
	{ 68, "Undercity", "H", 1, "H", "The Forsaken beneath the ruins of Lordaeron.", { symbol = "scourge", leader = { 10181, "Lady Sylvanas Windrunner" } } },
	{ 81, "Thunder Bluff", "H", 1, "H", "The tauren on their mesas over Mulgore.", { symbol = "tauren", leader = { 3057, "Cairne Bloodhoof" } } },
	{ 530, "Darkspear Trolls", "H", 1, "H", "The trolls who followed the orcs to Durotar.", { symbol = "troll", leader = { 10540, "Vol'jin" } } },
	{ 911, "Silvermoon City", "H", 2, "H", "The blood elves' capital, rebuilt after the Scourge.", { symbol = "bloodelf", leader = { 16802, "Lor'themar Theron" } } },
	{ 21, "Booty Bay", "G", 1, nil, "The Steamwheedle Cartel's port in Stranglethorn, run by Baron Revilgaz.", { home = 2496 } },
	{ 577, "Everlook", "G", 1, nil, "The Steamwheedle Cartel's trading post in the snows of Winterspring.", { home = 10305 } },
	{ 369, "Gadgetzan", "G", 1, nil, "The Steamwheedle Cartel's chief town, in the desert of Tanaris.", { home = 7564 } },
	{ 470, "Ratchet", "G", 1, nil, "The Steamwheedle Cartel's harbor on the coast of the Barrens, run by Gazlowe.", { home = 3391 } },

	{ 529, "Argent Dawn", "W", 1, nil, "The order that stands against the Scourge in the Plaguelands." },
	{ 87, "Bloodsail Buccaneers", "W", 1, nil, "The pirates off Stranglethorn. They like whoever harms Booty Bay, so their standing costs the Steamwheedle Cartel's.", { home = 2546, uncounted = true } },
	{ 609, "Cenarion Circle", "W", 1, nil, "The druids of Moonglade, who hold Silithus against the silithid and the Twilight's Hammer." },
	{ 909, "Darkmoon Faire", "W", 1, nil, "Silas Darkmoon's traveling fair. Its people are there only while the fair is.", { home = 14828 } },
	{ 92, "Gelkis Clan Centaur", "W", 1, nil, "A centaur clan of southern Desolace, at war with the Magram: a kill of one clan pleases the other.", { home = 5397, uncounted = true } },
	{ 93, "Magram Clan Centaur", "W", 1, nil, "A centaur clan of eastern Desolace, at war with the Gelkis: a kill of one clan pleases the other.", { home = 5398, uncounted = true } },
	{ 349, "Ravenholdt", "W", 1, nil, "The assassins' manor in the hills of Alterac, sworn enemy of the Syndicate.", { home = 6707 } },
	{ 809, "Shen'dralar", "W", 1, nil, "The last highborne of Eldre'Thalas, keepers of the library in Dire Maul.", { home = 14368 } },
	{ 59, "Thorium Brotherhood", "W", 1, nil, "Dwarven master smiths who watch Blackrock Mountain and trade with their friends in the Grim Guzzler." },
	{ 576, "Timbermaw Hold", "W", 1, nil, "The one furbolg tribe free of corruption, in the tunnel between Felwood and Winterspring." },
	{ 70, "Syndicate", "W", 1, nil, "The outlaw nobles of Alterac. Nothing worth having comes of their friendship.", { home = 2597, uncounted = true } },
	{ 922, "Tranquillien", "W", 1, "H", "The Forsaken and blood elves who hold a town in the Ghostlands." },
	{ 589, "Wintersaber Trainers", "W", 1, "A", "The night elves who raise the great cats of Winterspring." },

	{ 942, "Cenarion Expedition", "W", 2, nil, "The druids who study Outland from Cenarion Refuge in Zangarmarsh." },
	{ 989, "Keepers of Time", "W", 2, nil, "The bronze dragons who guard the Caverns of Time." },
	{ 1015, "Netherwing", "W", 2, nil, "The dragons of Shadowmoon Valley, born of Deathwing's brood and changed by the Nether." },
	{ 1038, "Ogri'la", "W", 2, nil, "The enlightened ogres of the Blade's Edge Mountains, who live among the apexis crystals." },
	{ 970, "Sporeggar", "W", 2, nil, "The sporelings of western Zangarmarsh, who pay with Glowcaps." },
	{ 933, "The Consortium", "W", 2, nil, "Ethereal traders, smugglers, and thieves under Nexus-Prince Haramad." },
	{ 946, "Honor Hold", "W", 2, "A", "The veterans of the Sons of Lothar in Hellfire Peninsula." },
	{ 947, "Thrallmar", "W", 2, "H", "Thrall's expedition through the Dark Portal, in Hellfire Peninsula." },
	{ 978, "Kurenai", "W", 2, "A", "Broken who threw off their slavers and settled at Telaar in Nagrand." },
	{ 941, "The Mag'har", "W", 2, "H", "Brown-skinned orcs untouched by demon blood, at Garadar in Nagrand." },
	{ 1011, "Lower City", "W", 2, nil, "The refugees of every race in Shattrath City." },
	{ 1031, "Sha'tari Skyguard", "W", 2, nil, "Shattrath's riders of the sky, in Terokkar and the Blade's Edge Mountains." },
	{ 1077, "Shattered Sun Offensive", "W", 2, nil, "The Aldor and the Scryers together against Kael'thas on the Isle of Quel'Danas." },
	{ 932, "The Aldor", "W", 2, nil, "The draenei priests of Shattrath City.", { rival = 934 } },
	{ 934, "The Scryers", "W", 2, nil, "The blood elves who left Kael'thas for the naaru of Shattrath City.", { rival = 932 } },
	{ 935, "The Sha'tar", "W", 2, nil, "The naaru who rule Shattrath City." },

	{ 1037, "Alliance Vanguard", "W", 3, "A", "The Alliance's armies in Northrend, all four of its forces together." },
	{ 1050, "Valiance Expedition", "W", 3, "A", "King Varian Wrynn's army in Northrend. What it gives counts for the Alliance Vanguard, which has the vendors.", { home = 25250 } },
	{ 1068, "Explorers' League", "W", 3, "A", "Dwarves who dig for their origin in the Howling Fjord. What it gives counts for the Alliance Vanguard, which has the vendors.", { home = 24807 } },
	{ 1126, "The Frostborn", "W", 3, "A", "The frost dwarves of the Storm Peaks. What they give counts for the Alliance Vanguard, which has the vendors.", { home = 30182 } },
	{ 1094, "The Silver Covenant", "W", 3, "A", "Vereesa Windrunner's high elves, who want no blood elf in Dalaran." },
	{ 1052, "Horde Expedition", "W", 3, "H", "The Horde's armies in Northrend, all four of its forces together." },
	{ 1085, "Warsong Offensive", "W", 3, "H", "Garrosh Hellscream's army in the Borean Tundra. What it gives counts for the Horde Expedition, which has the vendors.", { home = 25237 } },
	{ 1067, "The Hand of Vengeance", "W", 3, "H", "The Forsaken in the Howling Fjord. What they give counts for the Horde Expedition, which has the vendors.", { home = 23780 } },
	{ 1124, "The Sunreavers", "W", 3, "H", "Aethas Sunreaver's blood elves in Dalaran." },
	{ 1064, "The Taunka", "W", 3, "H", "The tauren's cousins of the north. What they give counts for the Horde Expedition, which has the vendors.", { home = 24129 } },
	{ 1106, "Argent Crusade", "W", 3, nil, "Tirion Fordring's order against the Lich King.", { tabard = 43154 } },
	{ 1090, "Kirin Tor", "W", 3, nil, "The mages of Dalaran.", { tabard = 43157 } },
	{ 1098, "Knights of the Ebon Blade", "W", 3, nil, "Darion Mograine's death knights, free of the Lich King.", { tabard = 43155, note = "Every class can raise them. Death Knights start at Friendly." } },
	{ 1073, "The Kalu'ak", "W", 3, nil, "The tuskarr, fishers and whalers on Northrend's coasts." },
	{ 1119, "The Sons of Hodir", "W", 3, nil, "The frost giants of Dun Niffelem in the Storm Peaks. A chain of quests makes them friends first." },
	{ 1091, "The Wyrmrest Accord", "W", 3, nil, "The dragonflights allied against the blue one, at Wyrmrest Temple.", { tabard = 43156 } },
	{ 1104, "Frenzyheart Tribe", "W", 3, nil, "The wolvar of Sholazar Basin, at war with the Oracles.", { rival = 1105 } },
	{ 1105, "The Oracles", "W", 3, nil, "The gorlocs of Sholazar Basin, at war with the Frenzyheart.", { rival = 1104 } },

	{ 749, "Hydraxian Waterlords", "R", 1, nil, "Water elementals off Azshara, enemies of Ragnaros.", { home = 13278 } },
	{ 270, "Zandalar Tribe", "R", 1, nil, "The trolls on Yojamba Isle who fight the Blood God." },
	{ 910, "Brood of Nozdormu", "R", 1, nil, "The bronze dragons of Silithus.", { home = 15192 } },
	{ 967, "The Violet Eye", "R", 2, nil, "The Kirin Tor's spies on Medivh." },
	{ 990, "The Scale of the Sands", "R", 2, nil, "Soridormi's bronze dragons." },
	{ 1012, "Ashtongue Deathsworn", "R", 2, nil, "Akama's chosen, who plot against Illidan." },
	{ 1156, "The Ashen Verdict", "R", 3, nil, "The Argent Crusade and the Ebon Blade before the Lich King's gates." },

	{ 890, "Silverwing Sentinels", "P", 1, "A", "The night elves who defend Ashenvale in Warsong Gulch." },
	{ 730, "Stormpike Guard", "P", 1, "A", "The dwarves of Alterac Valley." },
	{ 509, "The League of Arathor", "P", 1, "A", "The Alliance's force in Arathi Basin." },
	{ 889, "Warsong Outriders", "P", 1, "H", "The orcs who fell the trees of Ashenvale, in Warsong Gulch." },
	{ 729, "Frostwolf Clan", "P", 1, "H", "The orcs of Alterac Valley." },
	{ 510, "The Defilers", "P", 1, "H", "The Forsaken in Arathi Basin." },
}

local KIND = { P = "PvP", R = "Raid" }
local list, byId = {}, {}
for i, f in ipairs(F) do
	local e = { id = f[1], order = i, name = f[2], group = f[3], expansion = f[4], faction = f[5], about = f[6], era = 0, tags = KIND[f[3]] and { KIND[f[3]] } or nil, all = {} }
	for k, v in pairs(f[7] or {}) do e[k] = v end
	list[i], byId[e.id] = e, e
end

local function kindPath(e)
	if e.group == "W" then
		local x = J.EXPANSIONS[e.expansion]
		return { TOP.world, J.Derive(x, { id = "world/" .. x.id }) }
	end
	if UNDER[e.group] then return { TOP.cities, UNDER[e.group] } end
	return { e.group == "R" and TOP.raids or TOP.pvp }
end

local function saved()
	JournalCharDB.tofuReputations = JournalCharDB.tofuReputations or {}
	local db = JournalCharDB.tofuReputations
	-- Every section starts closed; folds holds the closed ones. Before 2026-12-30 Kills to Other factions were one section, raise.
	if db.sections ~= 2 then
		local old = db.sections and db.folds or { raise = true, vendors = true, rewards = true }
		db.sections, db.folds = 2, { kills = old.raise, quests = old.raise, items = old.raise, spill = old.raise, vendors = old.vendors, rewards = old.rewards }
	end
	return db
end

-----------------------------------------
-- standings

local function rankOf(standing)
	for rank = EXALTED, 1, -1 do if standing >= BOTTOM[rank] then return rank end end
	return 0
end
local function label(rank) return _G["FACTION_STANDING_LABEL" .. rank + 1] or tostring(rank) end
local function colored(rank, text)
	local c = COLOR[rank]
	return string.format("|cff%02x%02x%02x%s|r", math.floor(c[1] * 255), math.floor(c[2] * 255), math.floor(c[3] * 255), text or label(rank))
end
local function inRank(standing)
	local rank = rankOf(standing)
	return standing - BOTTOM[rank], SIZE[rank], rank
end

local function mine(e)
	for _, x in ipairs(e.all) do if x.character.here then return x end end
end
-- The best character of a view, or nil when it has none that can raise the faction.
local function best(e, view)
	for _, x in ipairs(e.all) do if view == "E" or view == "C" and x.character.here or view == x.character.side then return x end end
end

-- What nobody has a reason to raise is listed, and counts in no total. Of two rivals only one can be raised at a time, so on the character's own view the two are one.
local function count(e, view)
	view = view or J.ViewFor(KEY)
	if e.uncounted then return 0, 0 end
	local done, total = J.CountIn(e, view)
	local rival = e.rival and view == "C" and byId[e.rival]
	if rival and done == 0 and (rival.doneHere or rival.order < e.order) then return 0, 0 end
	return done, total
end

J.RegisterViews(KEY, { E = true, A = true, H = true, C = true })
J.UseFilter(KEY, {
	J.Filters.Progress(J.DoneIn, { "exalted", "Exalted" }, { "notStarted", "Neutral or below" }, { "raised", "Friendly to Revered", function (e, view)
		local x = best(e, view)
		return x ~= nil and x.standing >= BOTTOM[NEUTRAL + 1] and not J.DoneIn(e, view)
	end }),
	J.Filters.Locked(J.DoneIn),
})

-----------------------------------------
-- the data

local known
local FRESH = 30

local function take(result)
	local characters = {}
	for _, e in ipairs(list) do e.all, e.by, e.first, e.doneHere, e.era = {}, {}, nil, false, 0 end
	local at = {}
	for _, r in ipairs(result.rows) do
		if r[1] == "C" then
			local c = { index = tonumber(r[2]), guid = tonumber(r[3]), side = tostring(r[4]), class = tonumber(r[5]), here = tonumber(r[7]) == 1, name = J.Unescape(tostring(r[8])), standings = {} }
			table.insert(characters, c)
			at[c.index] = c
		elseif r[1] == "S" and at[tonumber(r[2])] then
			for id, standing in tostring(r[3]):gmatch("(%d+)%*(%-?%d+)") do at[tonumber(r[2])].standings[tonumber(id)] = tonumber(standing) end
		elseif r[1] == "E" and byId[tonumber(r[2])] then
			byId[tonumber(r[2])].era = tonumber(r[3]) or 0
		end
	end
	for _, e in ipairs(list) do
		for _, c in ipairs(characters) do
			if not e.faction or e.faction == c.side then
				local x = { character = c, standing = c.standings[e.id] or 0 }
				table.insert(e.all, x)
				if x.standing >= BOTTOM[EXALTED] then
					local who = { guid = c.guid, name = c.name, date = 0 }
					e.first = e.first or who
					e.by[c.side] = e.by[c.side] or who
					if c.here then e.doneHere = true end
				end
			end
		end
		table.sort(e.all, function (a, b)
			if a.standing ~= b.standing then return a.standing > b.standing end
			return a.character.name < b.character.name
		end)
	end
	known = { list = list, characters = characters, at = J.Now() }
end

local wanted -- the faction another page asked for, until the page has loaded
local reveal -- shows it, set below

local function report()
	local view, done, total = J.ViewFor(KEY), 0, 0
	for _, e in ipairs(list) do
		local have, of = count(e, view)
		done, total = done + have, total + of
	end
	J.ReportProgress(KEY, view, done, total, "Factions a character of the view is Exalted with.")
	-- A faction another page asked for, now that the standings are here.
	if wanted then
		local e = byId[wanted]
		wanted = nil
		J.After(0, function () reveal(e) end)
	end
end

local function load(_, done)
	J.Request("REP", {}, function (result)
		if result then take(result) end
		done(result and { list = list } or nil)
	end)
end

J.ProvideProgress(KEY, function (fresh)
	if known and not fresh then report() return end
	load(nil, function () if known then report() end end)
end)

-- What one faction sells, and what its people ask: the goods stay for the session, the rest is asked each time.
local goodsOf = {}
J.On("CACHE_RESET", function () known, goodsOf = nil, {} end)

local function parseFaction(result)
	local out = { discount = tonumber(result.meta[2]) or 0, vendors = {}, kills = {}, quests = {}, items = {}, spill = {}, rewards = {} }
	local at = {} -- the places of kills, by their number
	for _, r in ipairs(result.rows) do
		local function n(i) return tonumber(r[i]) or 0 end
		local function s(i) return J.Unescape(tostring(r[i])) end
		local side = ({ "A", "H" })[n(4)]
		if r[1] == "V" or r[1] == "H" then
			local v = { entry = n(2), era = n(3), faction = side, zone = n(5), x = n(6) / 1000, y = n(7) / 1000, many = n(8) == 1, place = s(9), name = s(10), title = J.NonEmpty(s(11)), ends = n(12) }
			if r[1] == "H" then out.home = v else table.insert(out.vendors, v) end
		elseif r[1] == "K" then
			at[n(2)] = { era = n(3), zone = n(4), instance = n(5), difficulty = J.NonEmpty(s(6)), place = s(7), most = 0, fewest = 0, creatures = {} }
			table.insert(out.kills, at[n(2)])
		elseif r[1] == "M" and at[n(2)] then
			-- creatures a player can't tell apart are one
			local k, same = at[n(2)], nil
			for _, c in ipairs(k.creatures) do if c.name == s(10) and c.amount == n(4) and c.til == n(5) then same = c end end
			if same then
				table.insert(same.ids, n(3))
			else
				table.insert(k.creatures, { ids = { n(3) }, amount = n(4), til = n(5), page = J.TargetPage(r, 6), name = s(10) })
				k.most, k.fewest = math.max(k.most, n(4)), k.fewest == 0 and n(4) or math.min(k.fewest, n(4))
			end
		elseif r[1] == "Q" then
			table.insert(out.quests, { quest = n(2), amount = n(3), repeats = tostring(r[4]), era = n(5), from = n(6), stop = tonumber(r[7]), faction = ({ "A", "H" })[n(8)], name = s(9) })
		elseif r[1] == "N" then
			out.once = { count = n(2), done = n(3), amount = n(4), left = n(5) }
		elseif r[1] == "I" then
			table.insert(out.items, { item = n(2), amount = n(3), name = s(4) })
		elseif r[1] == "S" then
			table.insert(out.spill, { from = n(2), percent = n(3), til = n(4) })
		elseif r[1] == "R" then
			table.insert(out.rewards, { item = n(2), quest = n(3), rank = n(4), quality = n(5), era = n(6), faction = ({ "A", "H" })[n(7)], choice = n(8) == 1, name = s(9), questName = s(10), ends = n(11) })
			J.NoteRecipe(n(2), n(12), n(13))
		end
	end
	-- The character's own side first, then what is open, then by place and name.
	local own = J.OwnFaction()
	table.sort(out.vendors, function (a, b)
		local x, y = a.faction and a.faction ~= own and 1 or 0, b.faction and b.faction ~= own and 1 or 0
		if x ~= y then return x < y end
		if a.era ~= b.era then return a.era < b.era end
		if a.ends ~= b.ends then return (a.ends == 0 and 99 or a.ends) > (b.ends == 0 and 99 or b.ends) end
		if a.place ~= b.place then return a.place < b.place end
		return a.name < b.name
	end)
	out.own, out.many = {}, {}
	for _, v in ipairs(out.vendors) do table.insert(v.many and out.many or out.own, v) end
	for i, v in ipairs(out.own) do v.number = i end
	table.sort(out.kills, function (a, b)
		if a.most ~= b.most then return a.most > b.most end
		return a.place .. (a.difficulty or "") < b.place .. (b.difficulty or "")
	end)
	for _, k in ipairs(out.kills) do
		table.sort(k.creatures, function (a, b)
			if a.amount ~= b.amount then return a.amount > b.amount end
			if a.name ~= b.name then return a.name < b.name end
			return a.til > b.til
		end)
	end
	table.sort(out.quests, function (a, b)
		if a.amount ~= b.amount then return a.amount > b.amount end
		return a.name < b.name
	end)
	return out
end

local function loadFaction(e, done)
	J.LoadWithGoods(goodsOf, e.id, "F", { e.id }, {
		function (got) J.Request("REPI", { tostring(e.id), tostring(e.home or 0) }, function (result) got(result and parseFaction(result)) end) end,
	}, done)
end

-----------------------------------------
-- the game's own reputation bar, over the experience bar: one faction at a time, kept by the game for each character

local page -- the catalog page, once it is built
local pending -- the faction just put on the bar ("" for none), until the game says so itself

local function clientName(e) return GetFactionInfoByID and GetFactionInfoByID(e.id) or e.name end
local function isTracked(e) return clientName(e) == (pending or GetWatchedFactionInfo() or "") end

-- Where a faction stands in the game's list: its index, or nil and whether something closed may hide it. The list has only what the character has met.
local function indexOf(name)
	local closed = false
	for i = 1, GetNumFactions() do
		local n, _, _, _, _, _, _, _, header, collapsed, has = GetFactionInfo(i)
		if n == name and (not header or has) then return i end
		closed = closed or header and collapsed and true or false
	end
	return nil, closed
end
local function canTrack(e)
	local i, hidden = indexOf(clientName(e))
	return i ~= nil or hidden
end

-- The game's own code draws its bar and moves the action bars over it, which an addon may not do in a fight; the bar then follows after it.
local late = CreateFrame("Frame")
local function drawBar()
	if InCombatLockdown() then late:RegisterEvent("PLAYER_REGEN_ENABLED") return end
	if ReputationWatchBar_Update then ReputationWatchBar_Update() end
end
late:SetScript("OnEvent", function (self)
	self:UnregisterEvent("PLAYER_REGEN_ENABLED")
	drawBar()
end)

local function redrawTracked()
	if page and page.detail.frame:IsVisible() then
		page.DrawList()
		page.DrawDetail()
	end
end

local function track(e)
	local name = clientName(e)
	if isTracked(e) then
		SetWatchedFactionIndex(0)
		pending = ""
	else
		-- what is closed opens for the look, and closes again
		local opened, i = {}, 1
		while not indexOf(name) and i <= GetNumFactions() do
			local n, _, _, _, _, _, _, _, header, collapsed = GetFactionInfo(i)
			if header and collapsed then
				opened[n] = true
				ExpandFactionHeader(i)
			end
			i = i + 1
		end
		local index = indexOf(name)
		if index then SetWatchedFactionIndex(index) end
		for at = GetNumFactions(), 1, -1 do
			local n, _, _, _, _, _, _, _, header, collapsed = GetFactionInfo(at)
			if header and not collapsed and opened[n] then CollapseFactionHeader(at) end
		end
		if not index then J.Print("this character hasn't met " .. e.name .. " yet.") return end
		pending = name
	end
	PlaySound("igMainMenuOptionCheckBoxOn")
	drawBar()
	redrawTracked()
	local now = pending
	J.After(1, function ()
		if pending ~= now then return end
		pending = nil
		drawBar()
		redrawTracked()
	end)
end

-----------------------------------------
-- the list's rows

local function drawRow(b, e)
	local view = J.ViewFor(KEY)
	local own, top = mine(e), best(e, view)
	local shown = own or top
	local desc
	if J.StageLocked(e.era) then
		desc = J.StageTag(e.era)
	elseif own and (view == "C" or not top or top == own) then
		local have, of, rank = inRank(own.standing)
		desc = rank < EXALTED and J.Count(have, of) or #e.all > 1 and "Your best character" or ""
	elseif top then
		desc = "Best: " .. J.ClassColored(top.character.name, top.character.class) .. ", " .. colored(rankOf(top.standing))
	else
		desc = "No " .. (J.FACTION_NAME[e.faction or view] or "") .. " character"
	end
	local locked, tags = J.StageLocked(e.era), e.tags
	if isTracked(e) then
		tags = { "Tracked" }
		for _, tag in ipairs(e.tags or {}) do table.insert(tags, tag) end
	end
	b:Fill({ done = J.DoneIn(e, view), name = e.name, color = locked and J.LOCKED_TEXT_COLOR or e.faction and J.FACTION_RGB[e.faction] or nil, tags = tags, figure = shown and colored(rankOf(shown.standing)) or "", locked = locked, desc = desc, marks = e })
end

-----------------------------------------
-- the card: at the top, always in view, the standing beside the map; under it the sections, all of them rows that fold

local LINE, TALL = 22, 36
local MOST_ROWS = 40
local STEP = 16 -- how far a row stands in from the one that opens it
local GRAY = "|cffb0b0b0"
local MARK = "Interface\\Icons\\Achievement_Reputation_01"
local SKULL = "Interface\\TargetingFrame\\UI-TargetingFrame-Skull"
local QUEST, DAILY = "Interface\\GossipFrame\\AvailableQuestIcon", "Interface\\GossipFrame\\DailyQuestIcon"
local VENDOR = "Interface\\GossipFrame\\VendorGossipIcon"

local opened = {}  -- [faction] = { [a row that opens] = true or false }
local personZone = {} -- [faction] = the zone last picked for its people
local large        -- the faction whose map is large
local shown        -- what the map shows in place of the people: { id = the faction, key, name, what, areas (nil while it loads), clicked, zone }
local spots = {}   -- places asked for before, by what was asked
J.On("CACHE_RESET", function () spots = {} end)
J.On("START_OVER", function ()
	wipe(opened)
	wipe(personZone)
	large, shown = nil, nil
end)

local function until_(rank) return "until " .. label(rank) end
-- The standing at which something stops, in words: a new standing, or how far into one.
local function stopText(stop)
	local rank = rankOf(stop)
	if stop == BOTTOM[rank] then return until_(rank) end
	if rank < EXALTED and stop + 1 == BOTTOM[rank + 1] then return until_(rank + 1) end
	return "until " .. J.Number(stop - BOTTOM[rank]) .. " into " .. label(rank)
end
local function plus(amount) return "|cff66ff66+" .. J.Number(amount) .. "|r" end
local OVER = " |cffff9966(over)|r"
-- A kill counts through the rank the database gives, but never takes a character into the next one: it ends one point short of it.
local function killOver(own, til) return own ~= nil and til < EXALTED and own.standing >= BOTTOM[til + 1] - 1 end

-- What an earlier stage took away for this character.
local function gone(x) return J.LeaveState(x.ends) == "gone" end
-- What a stage changes about a vendor, a good, or a quest, in the words the other pages use: still to come, gone, or leaving.
local function stageNote(x) return J.StageLocked(x.era) and J.StageTag(x.era) or J.LeaveTag(x.ends, false) end

local function hasMap(zone) return zone and J.WORLD_ZONES[zone] ~= nil end

local function buildDetail(d, page)
	-- One row: { text, figure, icon, desc, indent, item, tip(tooltip), click, dim, lit, fold (open or not) and toggle }. A row that folds does so at a click anywhere, or at its arrow alone when it has a click of its own.
	d.lines = d.Pool(function ()
		local b = CreateFrame("Button", nil, d.content)
		b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		b.band = b:CreateTexture(nil, "BACKGROUND")
		b.band:SetAllPoints(b)
		b.band:SetTexture(1, 0.82, 0, 0.16)
		b.caret = b:CreateTexture(nil, "ARTWORK")
		b.caret:SetSize(J.CARET_SIZE, J.CARET_SIZE)
		b.caret:SetPoint("TOPLEFT", b, "TOPLEFT", 1, -5)
		b.icon = b:CreateTexture(nil, "ARTWORK")
		b.figure = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		b.figure:SetPoint("TOPRIGHT", b, "TOPRIGHT", -2, -5)
		b.figure:SetJustifyH("RIGHT")
		b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		b.text:SetPoint("RIGHT", b.figure, "LEFT", -6, 0)
		b.text:SetHeight(14)
		b.text:SetJustifyH("LEFT")
		b.desc = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		b.desc:SetPoint("TOPLEFT", b.text, "BOTTOMLEFT", 0, -1)
		b.desc:SetPoint("RIGHT", b, "RIGHT", -2, 0)
		b.desc:SetHeight(12)
		b.desc:SetJustifyH("LEFT")
		b.desc:SetTextColor(0.72, 0.72, 0.72)
		b.glow = J.CreateHighlight(b, 0.2)
		b:SetScript("OnEnter", function (self)
			local o = self.line
			if o.item then
				J.ShowItemTooltip(self, o.item)
				if o.tip then o.tip(GameTooltip) GameTooltip:Show() end
			elseif o.tip then
				GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
				o.tip(GameTooltip)
				GameTooltip:Show()
			end
		end)
		b:SetScript("OnLeave", function () GameTooltip:Hide() end)
		b:SetScript("OnClick", function (self)
			local o = self.line
			if o.item and J.HandleItemClick(o.item, o.name, o.quality) then return end
			if o.click then o.click() elseif o.toggle then o.toggle() elseif o.item then J.OpenItemClick(o.item, o.name, o.quality) end
		end)
		b.arrow = CreateFrame("Button", nil, b)
		b.arrow:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
		b.arrow:SetSize(STEP, LINE)
		b.arrow:SetScript("OnClick", function () b.line.toggle() end)
		return b
	end)
	function d.Row(o)
		local b, indent = d.lines:Get(), o.indent or 0
		b.line = o
		local left, size = o.fold ~= nil and STEP or 0, o.icon and (o.desc and 28 or 18) or 0
		J.SetShown(b.caret, o.fold ~= nil)
		if o.fold ~= nil then J.SetCaret(b.caret, o.fold) end
		J.SetShown(b.arrow, o.fold ~= nil and o.click ~= nil)
		J.SetShown(b.band, o.lit)
		J.SetShown(b.icon, o.icon ~= nil)
		if o.icon then
			b.icon:SetTexture(o.icon)
			b.icon:SetSize(size, size)
			b.icon:SetPoint("TOPLEFT", b, "TOPLEFT", left + 1, o.desc and -4 or -2)
			b.icon:SetDesaturated(o.dim and true or false)
		end
		b.text:SetPoint("TOPLEFT", b, "TOPLEFT", left + (o.icon and size + 6 or 0), -4)
		b.text:SetText(o.text)
		local c = o.dim and J.LOCKED_TEXT_COLOR or o.color or { 1, 1, 1 }
		b.text:SetTextColor(c[1], c[2], c[3])
		b.figure:SetText(o.figure or "")
		b.desc:SetText(o.desc or "")
		J.SetShown(b.desc, o.desc ~= nil)
		local acts = o.item ~= nil or o.click ~= nil or o.toggle ~= nil
		J.SetShown(b.glow, acts)
		b:EnableMouse(acts or o.tip ~= nil)
		local height = o.desc and TALL or LINE
		b:SetSize(d.width - indent, height)
		d.Put(b, indent, height)
		return b
	end
	-- A row that opens and closes; true when it is open. A lone one starts open.
	function d.Opens(id, key, o, alone)
		opened[id] = opened[id] or {}
		local open = opened[id][key]
		if open == nil then open = alone and true or false end
		o.fold = open
		o.toggle = function ()
			PlaySound("igMainMenuOptionCheckBoxOn")
			opened[id][key] = not open
			page.DrawDetail()
		end
		d.Row(o)
		return open
	end

	local head = CreateFrame("Frame", nil, d.frame)
	head:SetPoint("TOPLEFT", d.frame, "TOPLEFT", 8, -8)
	d.head = head
	-- the faction's icon in a dark box beside its name, as on the Quests pane
	local badge = J.CreateBadge(head, 26)
	badge.icon:SetPoint("CENTER", badge, "CENTER", 0, 0)
	d.badge = badge
	d.rules = J.CreateDividers(head)
	local bar = J.CreateBar(head, 14, false, "Interface\\PaperDollInfoFrame\\UI-Character-Skills-Bar")
	bar.text = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	bar.text:SetPoint("CENTER", bar, "CENTER", 0, 0)
	d.bar = bar
	-- on the standing's heading
	local button = J.CreateButton(head, "Track", 96, 18)
	button:SetScript("OnClick", function (self) track(self.entry) end)
	J.SetTooltip(button, function (tip, self)
		local e = self.entry
		tip:SetText(isTracked(e) and "Stop Tracking" or "Track", 1, 0.82, 0)
		if not self.met then
			tip:AddLine("This character hasn't met this faction yet.", 1, 0.6, 0.4, true)
			return
		end
		tip:AddLine(isTracked(e) and "Takes it off the bar at the bottom of the screen." or "Shows this standing on the game's own bar at the bottom of the screen, in place of the one tracked now.", 1, 1, 1, true)
		tip:AddLine("A right-click on a faction in the list does the same.", 0.6, 0.8, 1, true)
	end)
	if button.SetMotionScriptsWhileDisabled then button:SetMotionScriptsWhileDisabled(true) end
	d.track = button
	-- the leader of a city
	local leader = CreateFrame("Button", nil, head)
	leader:SetHeight(LINE)
	leader.icon = leader:CreateTexture(nil, "ARTWORK")
	leader.icon:SetSize(18, 18)
	leader.icon:SetPoint("LEFT", leader, "LEFT", 1, 0)
	leader.icon:SetTexture(SKULL)
	leader.text = leader:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	leader.text:SetPoint("LEFT", leader, "LEFT", 24, 0)
	leader.text:SetPoint("RIGHT", leader, "RIGHT", -2, 0)
	leader.text:SetHeight(12)
	leader.text:SetJustifyH("LEFT")
	J.CreateHighlight(leader, 0.2)
	leader:SetScript("OnClick", function (self) J.OpenLeader(self.entry.leader[1]) end)
	J.SetTooltip(leader, function (tip, self)
		tip:SetText(self.entry.leader[2], 1, 0.82, 0)
		tip:AddLine("Leader of " .. self.entry.name .. ". Click to open it on PvP's Cities page.", 0.6, 0.8, 1, true)
	end)
	d.leader = leader
	d.texts = d.Pool(function ()
		local fs = head:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		fs:SetJustifyH("LEFT")
		return fs
	end)
	d.map = J.CreateQuestMap(head)
	d.map:Hide()
	local empty = d.Empty
	function d.Empty(...)
		head:Hide()
		empty(...)
	end
	d.page = page
end

-- Shows something on the map, or its people again when it is what the map shows. ask(done) gives done its areas, J.CreateQuestMap's.
local function show(d, e, what, ask)
	PlaySound("igMainMenuOptionCheckBoxOn")
	if shown and shown.id == e.id and shown.key == what.key then
		shown = nil
	else
		local now = J.Derive(what, { id = e.id })
		shown = now
		ask(function (areas)
			if shown ~= now then return end
			if not areas or #areas == 0 then
				shown = nil
				J.Print("the map has no place for " .. what.name .. ".")
			else
				now.areas = areas
			end
			d.page.DrawDetail()
		end)
	end
	d.page.DrawDetail()
end
local function isShown(e, key) return shown ~= nil and shown.id == e.id and shown.key == key end

-- The places a command answers with, as areas of a zone.
local function askSpots(command, args, zone, what)
	return function (done)
		local key = command .. table.concat(args, ":")
		if spots[key] then done(spots[key]) return end
		J.Request(command, args, function (result)
			local out = {}
			for _, r in ipairs(result and result.rows or {}) do table.insert(out, { what = what, zone = zone, corners = { { (tonumber(r[1]) or 0) / 1000, (tonumber(r[2]) or 0) / 1000 } }, spawn = true }) end
			if result then spots[key] = out end
			done(out)
		end)
	end
end

local function peopleOf(x)
	if not x or x.failed then return {} end
	return #x.own > 0 and x.own or x.home and { x.home } or {}
end
local function onMap(v) return hasMap(v.zone) and v.x >= 0 and v.y >= 0 end
local function openPerson(v) J.OpenExploreSpot(v.zone, { x = v.x, y = v.y, name = v.name, place = v.place, icon = MARK }) end

-- What the map shows (J.CreateQuestMap's spec), or nil when there is nothing to show.
local function mapOf(d, e, x)
	local on = shown and shown.areas and shown or nil
	local spec = { quest = "rep" .. e.id .. "/" .. (on and on.key or ""), steps = on and { { what = on.what, name = on.name, title = on.name } } or {}, areas = on and on.areas or {}, clicked = on and on.clicked, pins = {} }
	if not on then
		for _, v in ipairs(peopleOf(x)) do
			if onMap(v) then table.insert(spec.pins, { person = true, zone = v.zone, x = v.x, y = v.y, number = #x.own > 1 and v.number or nil, name = v.name, title = v.title, place = v.place, who = v }) end
		end
	end
	local zones, wanted = J.QuestMapZones(spec), on and on.zone or not on and personZone[e.id]
	for _, z in ipairs(zones) do if z == wanted then spec.zone = z end end
	spec.zone = spec.zone or zones[1]
	if not spec.zone then return nil end
	spec.onPin = function (pin) openPerson(pin.who) end
	spec.onZone = function (zone)
		if on then on.zone = zone else personZone[e.id] = zone end
		d.page.DrawDetail()
	end
	spec.onSize = function ()
		large = large ~= e.id and e.id or nil
		d.page.DrawDetail()
	end
	return spec, zones, on
end

local function drawHead(d, e, x, own)
	local head, full, y = d.head, d.width, 0
	head:Show()
	d.rules:Reset()
	d.bar:Hide()
	d.track:Hide()
	d.leader:Hide()
	local path = kindPath(e)
	d.badge.icon:SetTexture(e.symbol and icon("INV_Misc_Tournaments_symbol_" .. e.symbol) or path[#path].icon)
	local spec, zones, on = mapOf(d, e, x)
	if not spec then large = nil end
	local big = large == e.id
	local wide = spec and not big and math.floor(full * 0.54) or full
	local function line(text, r, g, b, font, left, width)
		local _
		_, y = J.WriteText(d.texts:Get(), head, left or 0, y, width or wide, text, r, g, b, font)
	end
	local c = e.faction and J.FACTION_RGB[e.faction] or { 1, 0.82, 0 }
	local kinds = {}
	if e.faction then table.insert(kinds, J.FactionText(e.faction, J.FACTION_NAME[e.faction] .. " only")) end
	for _, tag in ipairs(e.tags or {}) do table.insert(kinds, tag) end
	if e.uncounted then table.insert(kinds, "not in the count") end
	if #kinds == 0 then table.insert(kinds, J.EXPANSIONS[e.expansion].name) end
	y = 2
	line(e.name, c[1], c[2], c[3], "GameFontNormalLarge", 44, wide - 44)
	y = y - 2
	line(table.concat(kinds, "  "), 0.8, 0.8, 0.8, nil, 44, wide - 44)
	y = math.max(y, 40) + 2
	if big then
		-- as large as leaves room for the rows under it
		local room = d.frame:GetHeight()
		room = (room and room > 100 and room or 540) * 0.6 - y
		spec.quest = spec.quest .. "/large"
		y = d.map:Draw(spec, math.min(full, math.floor(room * J.MAP_WIDTH / J.MAP_HEIGHT)), y)
	else
		line(e.about, 0.9, 0.9, 0.9)
		if e.note then line(e.note, 0.9, 0.9, 0.9) end
		if e.rival then line("Only one of " .. e.name .. " and " .. byId[e.rival].name .. " can be raised at a time: what one gains, the other loses.", 0.9, 0.9, 0.9) end
		if J.StageLocked(e.era) then line(J.LockLine(e.era), unpack(J.LOCK_LINE_COLOR)) end
		if own then
			local have, of, rank = inRank(own.standing)
			local bar, tint, button = d.bar, COLOR[rank], d.track
			y = d.rules:Put("Standing", y + 2, wide)
			button.entry, button.met = e, canTrack(e)
			button:SetText(isTracked(e) and "Stop Tracking" or "Track")
			J.SetEnabled(button, button.met)
			button:ClearAllPoints()
			button:SetPoint("BOTTOMRIGHT", head, "TOPLEFT", wide, -(y - 6))
			button:Show()
			bar:SetWidth(wide)
			bar:SetTint(tint[1] * 0.6, tint[2] * 0.6, tint[3] * 0.6) -- dark enough to read the words on it
			bar:SetCount(rank == EXALTED and 1 or have, rank == EXALTED and 1 or of)
			bar.text:SetText(label(rank) .. (rank < EXALTED and "  " .. J.Count(have, of) or ""))
			bar:ClearAllPoints()
			bar:SetPoint("TOPLEFT", head, "TOPLEFT", 0, -y)
			bar:Show()
			y = y + 19
			if rank < EXALTED then line(J.Number(BOTTOM[rank + 1] - own.standing) .. " to " .. colored(rank + 1) .. (rank + 1 < EXALTED and ", " .. J.Number(BOTTOM[EXALTED] - own.standing) .. " to " .. colored(EXALTED) or ""), 0.8, 0.8, 0.8) end
		end
		if e.leader then
			local b = d.leader
			b.entry = e
			b.text:SetText(GRAY .. "Leader:|r |cffffd200" .. e.leader[2] .. "|r")
			b:SetWidth(wide)
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", head, "TOPLEFT", 0, -y)
			b:Show()
			y = y + LINE
		end
		if spec then
			local left, under = wide + 12, y
			spec.small, spec.left, spec.full = true, left, full
			y = d.map:Draw(spec, full - left, 0) - 4
			line(J.WORLD_ZONES[spec.zone].name .. (#zones > 1 and ", and " .. #zones - 1 .. " more zone" .. (#zones > 2 and "s" or "") or "") .. (on and ": |cffffffff" .. on.name .. "|r" or ""), 0.85, 0.78, 0.56, nil, left, full - left)
			y = math.max(y, under)
		else
			d.map:Hide()
		end
	end
	head:SetSize(full, y)
	d.area:SetPoint("TOPLEFT", d.frame, "TOPLEFT", 8, -(12 + y))
end

local function drawVendors(d, e, x)
	local people = peopleOf(x)
	if #x.own == 0 then d.Note(#x.many > 0 and "It has no vendor of its own." or x.home and "It has no vendor. This is who is at its home." or "It has no vendor, and nobody of it stands anywhere.") end
	if x.discount > 0 and #x.own > 0 then d.Line("They ask " .. x.discount .. "% less of this character.", 0.4, 1, 0.4) end
	for _, v in ipairs(people) do
		local mapped = onMap(v)
		d.Row({ icon = VENDOR, text = (#x.own > 1 and "|cffffd200" .. v.number .. ".|r " or "") .. (v.faction and J.FactionText(v.faction, v.name) or v.name),
			desc = J.NonEmpty((v.title or "") .. (stageNote(v) and (v.title and "  " or "") .. stageNote(v) or "")), figure = v.place, dim = J.StageLocked(v.era) or gone(v), click = mapped and function () openPerson(v) end or nil,
			tip = function (tip)
				tip:SetText(v.name, 1, 0.82, 0)
				tip:AddLine(mapped and "Click to see it on Exploration." or "It isn't at a place on a map.", 0.6, 0.8, 1)
			end })
	end
	if UNDER[e.group] and e.group ~= "G" then
		d.Row({ icon = J.ItemIcon(44990), text = "Champion's Seals", figure = GRAY .. "Currencies|r", click = function () J.OpenCurrency(44990) end, tip = function (tip)
			tip:SetText("Champion's Seals", 1, 0.82, 0)
			tip:AddLine("Who takes them, where they come from, and what they buy. Click to open them in Currencies.", 1, 1, 1, true)
		end })
	end
end

local CHECK = "|TInterface\\RaidFrame\\ReadyCheck-Ready:13:13:0:0|t "

local function factionName(id) return byId[id] and byId[id].name or GetFactionInfoByID and GetFactionInfoByID(id) or "faction " .. id end
-- The standings a vendor asks for besides this faction's, when it wants them all at once: "Exalted with The Aldor and The Sha'tar", or nil.
local function besides(e, v)
	local names, rank = {}, nil
	for _, s in ipairs(v.together or {}) do
		if s.faction ~= e.id then
			table.insert(names, factionName(s.faction))
			rank = math.max(rank or 0, s.rank)
		end
	end
	return rank and label(rank) .. " with " .. table.concat(names, #names > 2 and ", " or " and ") or nil
end

-- Goods and quest rewards by the standing they ask for.
local function drawRewards(d, e, x, own)
	local numbers, ranks, order = {}, {}, {}
	for _, v in ipairs(x.own) do numbers[v.name .. "/" .. v.place] = v.number end
	local function add(rank, r)
		if not ranks[rank] then ranks[rank] = {} table.insert(order, rank) end
		table.insert(ranks[rank], r)
	end
	for _, g in ipairs(x.goods or {}) do add(g.standing and g.standing.rank or 0, { good = g, name = g.name, quality = g.quality }) end
	local seen = {}
	for _, r in ipairs(x.rewards) do
		local key = r.rank .. "/" .. r.item
		if seen[key] then
			seen[key].quests = seen[key].quests + 1
		else
			local row = { reward = r, name = r.name, quality = r.quality, quests = 1 }
			seen[key] = row
			add(r.rank, row)
		end
	end
	if #order == 0 then d.Note("A standing with them buys nothing.") return end
	table.sort(order)
	for _, rank in ipairs(order) do
		local free = true
		for _, r in ipairs(ranks[rank]) do free = free and r.good ~= nil and r.good.standing ~= nil and J.NeedsNoStanding(r.good.standing) end
		local state = rank == 0 and "" or free and "|cff66ff66your race needs none|r  " or own and own.standing >= BOTTOM[rank] and "|cff66ff66reached|r  " or ""
		local n = #ranks[rank]
		if d.Opens(e.id, "rank" .. rank, { text = rank == 0 and "Without a standing" or colored(rank), figure = state .. GRAY .. J.Number(n) .. (n == 1 and " item" or " items") .. "|r" }, #order == 1) then
			table.sort(ranks[rank], function (a, b)
				local x, y = gone(a.good or a.reward), gone(b.good or b.reward)
				if x ~= y then return y end
				if (a.good ~= nil) ~= (b.good ~= nil) then return a.good ~= nil end
				if a.quality ~= b.quality then return a.quality > b.quality end
				if a.name ~= b.name then return a.name < b.name end
				return (a.good and a.good.id or a.reward.quest .. "") < (b.good and b.good.id or b.reward.quest .. "")
			end)
			for _, r in ipairs(ranks[rank]) do
				local red, green, blue = J.QualityColor(r.quality)
				local o = { quality = r.quality, color = { red, green, blue }, indent = STEP }
				if r.good then
					local g, sellers, at = r.good, {}, {}
					for _, v in ipairs(g.vendors) do
						local n = numbers[v.name .. "/" .. v.zone]
						if n then table.insert(at, n) else sellers.many = true end
					end
					table.sort(at)
					o.item, o.name, o.text, o.figure = g.item, g.name, GetItemInfo(g.item) or g.name, J.PriceText(g)
					local parts = {}
					local kind = J.GoodType(g)
					if kind ~= "" then table.insert(parts, kind) end
					if g.faction and not e.faction then table.insert(parts, J.FactionText(g.faction)) end
					if #at > 0 and #x.own > 1 then table.insert(parts, "vendor " .. table.concat(at, ", ")) elseif #at == 0 and sellers.many then table.insert(parts, "tabard and ammunition vendors") end
					local also = {}
					for _, v in ipairs(g.vendors) do table.insert(also, besides(e, v)) end
					if #also > 0 and #also == #g.vendors then table.insert(parts, "|cffff9966" .. (#also == 1 and "also " .. also[1] or "also asks for other factions") .. "|r") end
					if stageNote(g) then table.insert(parts, stageNote(g)) end
					o.desc, o.dim = table.concat(parts, "  "), J.StageLocked(g.era) or gone(g)
					o.tip = function (tip)
						tip:AddLine(" ")
						for _, v in ipairs(g.vendors) do
							tip:AddLine("Sold by " .. v.name .. ", " .. v.zone, 0.8, 0.8, 0.8)
							if besides(e, v) then tip:AddLine("Also asks for " .. besides(e, v) .. ".", 1, 0.6, 0.4, true) end
						end
						if J.LeaveNote(g.ends) then tip:AddLine(J.LeaveNote(g.ends), J.PROGRESSION_COLOR[1], J.PROGRESSION_COLOR[2], J.PROGRESSION_COLOR[3], true) end
						J.AddCollectionLine(tip, g.item)
					end
				else
					local w = r.reward
					o.item, o.name, o.text, o.figure = w.item, w.name, GetItemInfo(w.item) or w.name, "quest"
					o.desc = (w.choice and "A choice of " or "From ") .. J.QuestText({ name = w.questName, plain = true }, 12) .. (r.quests > 1 and " and " .. r.quests - 1 .. " more" or "") .. (stageNote(w) and "  " .. stageNote(w) or "")
					o.dim = J.StageLocked(w.era) or gone(w)
					o.click = function () Journal.OpenQuest(w.quest) end
					o.tip = function (tip) tip:AddLine("Click to open the quest.", 0.1, 1, 0.1) end
				end
				o.icon = J.ItemIcon(o.item)
				if J.AccountHas(o.item) then
					local more = o.tip
					o.text = CHECK .. o.text
					o.tip = function (tip)
						tip:AddLine("Your account has it.", 0.4, 1, 0.4)
						more(tip)
					end
				end
				d.Row(o)
			end
		end
	end
end

-----------------------------------------
-- Kills and Quests

local REPEATS = { D = "Daily", W = "Weekly", M = "Monthly", R = "Repeatable" }
local YOURS = "The amount is what this character gets."

-- Opens an instance on its map, at a boss when one is given, or its page when it has no map.
local function openInstance(inst, boss)
	if inst then J.OpenInstance(inst.id, { tab = J.HasInstanceMap(inst) and "map" or nil, boss = boss or false }) end
end

local function drawKills(d, e, x, own)
	for i = 1, math.min(MOST_ROWS, #x.kills) do
		local k = x.kills[i]
		local locked, over, til = J.StageLocked(k.era), true, k.creatures[1] and k.creatures[1].til
		for _, c in ipairs(k.creatures) do
			over = over and killOver(own, c.til)
			if c.til ~= til then til = nil end
		end
		local n = #k.creatures
		local stops = til and (til < EXALTED and " " .. until_(til + 1) or "") or ", some stop earlier"
		local open = d.Opens(e.id, "kill" .. k.place .. (k.difficulty or ""), { icon = SKULL, dim = over or locked, text = k.place .. (k.difficulty and ", " .. k.difficulty or "") .. "  " .. GRAY .. J.Number(n) .. (n == 1 and " creature" or " creatures") .. "|r" .. (locked and "  " .. J.StageTag(k.era) or ""),
			figure = (k.fewest < k.most and plus(k.fewest) .. " to " or "") .. plus(k.most) .. GRAY .. stops .. "|r" .. (over and OVER or "") }, #x.kills == 1)
		for at = 1, open and math.min(MOST_ROWS, n) or 0 do
			local c = k.creatures[at]
			local done, key, hint, click = killOver(own, c.til), "K" .. table.concat(c.ids, ".") .. "/" .. k.zone, nil, nil
			if hasMap(k.zone) then
				hint = "Click to see where it lives on the map."
				click = function () show(d, e, { key = key, name = c.name, what = "K" .. c.ids[1], zone = k.zone }, askSpots("REPS", { tostring(k.zone), table.concat(c.ids, ".", 1, math.min(#c.ids, 40)) }, k.zone, "K" .. c.ids[1])) end
			elseif c.page and c.page.instance then
				hint = c.page.boss and "Click to open this boss on its map." or "Click to open the map of " .. k.place .. "."
				click = function () J.LoadInstances(function (byInstance) openInstance(byInstance and byInstance[c.page.instance], c.page.boss) end) end
			elseif c.page then
				hint, click = c.page.tip, c.page.open
			end
			d.Row({ indent = STEP * 2, dim = done or locked, lit = isShown(e, key), text = c.name, figure = plus(c.amount) .. (c.til < EXALTED and GRAY .. " " .. until_(c.til + 1) .. "|r" or "") .. (done and OVER or ""), click = click, tip = function (tip)
				tip:SetText(c.name, 1, 0.82, 0)
				if c.til < EXALTED then
					tip:AddLine((done and "This character gets nothing for it any more. " or "") .. "Its kills stop one point short of " .. label(c.til + 1) .. ", at " .. J.Number(SIZE[c.til] - 1) .. " of " .. J.Number(SIZE[c.til]) .. " " .. label(c.til) .. ".", 1, 0.6, 0.4, true)
				else
					tip:AddLine("Its kills never stop counting.", 1, 1, 1, true)
				end
				tip:AddLine(YOURS, 0.7, 0.7, 0.7, true)
				if hint then tip:AddLine(isShown(e, key) and "Click to take it off the map." or hint, 0.6, 0.8, 1, true) end
			end })
		end
		if open and n > MOST_ROWS then d.Line("And " .. J.Number(n - MOST_ROWS) .. " more.", 0.6, 0.6, 0.6, nil, STEP * 2) end
	end
	if #x.kills > MOST_ROWS then d.Note("And " .. #x.kills - MOST_ROWS .. " more places.") end
end

local work = {}    -- [quest] = { detail, places }, each false when it failed
local gives = {}   -- [item] = { list = J.LoadSourcesNear's, or false, state = J.SourceLines' }
J.On("CACHE_RESET", function () work, gives = {}, {} end)

-- What gives an item a quest asks for: core's drop-downs, whose places this page's map shows.
local function drawGivers(d, e, item, name)
	local g = gives[item]
	if not g then
		g = { state = {} }
		gives[item] = g
		J.LoadSourcesNear("I", item, function (list)
			g.list = list or false
			if d.frame:IsVisible() then d.page.DrawDetail() end
		end)
	end
	if not g.list or #g.list == 0 then
		d.Line(g.list == nil and "Loading..." or "Nothing in the game's data says what gives it.", 0.6, 0.6, 0.6, nil, STEP * 3)
		return
	end
	for _, l in ipairs(J.SourceLines(J.GroupSources(g.list, "I", item), g.state, function () d.page.DrawDetail() end)) do
		if l.head then
			d.Row({ indent = STEP * 3, icon = l.icon, text = l.text, figure = GRAY .. l.side .. "|r", fold = l.fold, toggle = l.click })
		elseif l.more then
			d.Row({ indent = STEP * 4, text = l.text, color = { 1, 0.82, 0 }, click = l.click })
		else
			local s, click, key = l.source, l.click, nil
			local zone = s and s.zones and s.zones[1] and s.zones[1].zone
			if zone and hasMap(zone) then
				key = "S" .. item .. "/" .. s.index
				local what = (s.kind == "D" or s.kind == "P") and "K" .. item or "K-" .. item -- a skull, or the diamond
				click = function () show(d, e, { key = key, name = s.name ~= "" and s.name or name, what = what, zone = zone }, askSpots("NEARP", { "I", tostring(item), tostring(zone), tostring(s.index) }, zone, what)) end
			end
			d.Row({ indent = STEP * 4, text = l.text, figure = l.side, desc = J.NonEmpty(l.detail), lit = key and isShown(e, key), click = click, tip = l.tip and function (tip) l.tip(tip, key and (isShown(e, key) and "Click to take it off the map." or "Click to see it on the map.") or nil) end })
		end
	end
end

-- What a quest asks for, each with its places on the map.
local function drawWork(d, e, q)
	local w = work[q.quest]
	if not w then
		w = {}
		work[q.quest] = w
		local function got(key)
			return function (value)
				w[key] = value or false
				if d.frame:IsVisible() then d.page.DrawDetail() end
			end
		end
		J.LoadQuestDetail(q.quest, got("detail"))
		J.LoadQuestPlaces(q.quest, got("places"))
	end
	if not w.detail then
		d.Line(w.detail == nil and "Loading..." or "What it asks for couldn't be loaded.", 0.6, 0.6, 0.6, nil, STEP * 2)
		return
	end
	local places, any, pages = w.places or nil, false, {}
	for _, k in ipairs(w.detail.kills) do pages["K" .. k.target] = k.page end
	for _, s in ipairs(J.QuestSteps({ id = q.quest }, w.detail, places)) do
		if s.group == "do" then
			any = true
			local key = "Q" .. q.quest .. "/" .. s.what
			local hint, click
			if s.placed then
				hint = "Click to see it on the map."
				click = function ()
					local areas = {}
					for _, a in ipairs(places.areas) do if a.what == s.what and hasMap(a.zone) then table.insert(areas, a) end end
					show(d, e, { key = key, name = s.name, what = s.what, clicked = places.clicked, zone = s.zone }, function (done) done(areas) end)
				end
			elseif pages[s.what] then
				hint, click = pages[s.what].tip, pages[s.what].open
			elseif s.inside then
				hint = "Click to open " .. s.inside .. "."
				click = function () J.LoadInstances(function (_, all) for _, inst in ipairs(all or {}) do if inst.name == s.inside then openInstance(inst) return end end end) end
			end
			local o = { indent = STEP * 2, icon = s.icon, text = s.title, figure = s.inside and GRAY .. s.inside .. "|r" or nil, item = s.item, lit = isShown(e, key), click = click, tip = function (tip)
				if not s.item then tip:SetText(s.name, 1, 0.82, 0) end
				if s.item then tip:AddLine("The arrow shows what gives it.", 0.6, 0.8, 1, true) end
				if hint then tip:AddLine(isShown(e, key) and "Click to take it off the map." or hint, 0.6, 0.8, 1, true) end
			end }
			if s.item then
				if d.Opens(e.id, key, o) then drawGivers(d, e, s.item, s.name) end
			else
				d.Row(o)
			end
		end
	end
	if not any then d.Line(w.detail.objectives ~= "" and w.detail.objectives or "Turning it in is enough.", 0.8, 0.8, 0.8, nil, STEP * 2) end
end

local function drawQuests(d, e, x, own)
	if x.once then
		d.Row({ icon = QUEST, text = "Quests done once: " .. J.Count(x.once.done, x.once.count), figure = x.once.left > 0 and plus(x.once.left) .. GRAY .. " left|r" or GRAY .. "all done|r", tip = function (tip)
			tip:SetText("Quests done once", 1, 0.82, 0)
			tip:AddLine("All of them give " .. J.Number(x.once.amount) .. " together. Search on Quests finds them by the names of their givers and zones.", 1, 1, 1, true)
		end })
	end
	for i = 1, math.min(MOST_ROWS, #x.quests) do
		local q = x.quests[i]
		local over = own ~= nil and q.stop ~= nil and own.standing >= q.stop
		local early = own ~= nil and rankOf(own.standing) < q.from
		if d.Opens(e.id, "quest" .. q.quest, { icon = DAILY, dim = over or early or J.StageLocked(q.era), color = { 1, 0.82, 0 }, text = J.QuestText({ name = q.name, team = q.faction, plain = not q.faction or over or early or J.StageLocked(q.era), bare = true }, 12) .. "  " .. GRAY .. (REPEATS[q.repeats] or REPEATS.R) .. "|r" .. (J.StageLocked(q.era) and "  " .. J.StageTag(q.era) or ""),
			figure = plus(q.amount) .. GRAY .. (early and " from " .. label(q.from) or "") .. (q.stop and " " .. stopText(q.stop) or "") .. "|r" .. (over and OVER or ""), click = function () Journal.OpenQuest(q.quest) end, tip = function (tip)
				tip:SetText(q.name, 1, 0.82, 0)
				if q.stop then tip:AddLine((over and "This character can't take it any more. " or "") .. "It is offered " .. stopText(q.stop) .. ".", 1, 0.6, 0.4, true) end
				tip:AddLine(YOURS, 0.7, 0.7, 0.7, true)
				tip:AddLine("The arrow shows what it asks for. Click the name to open the quest.", 0.6, 0.8, 1, true)
			end }) then drawWork(d, e, q) end
	end
	if #x.quests > MOST_ROWS then d.Note("And " .. #x.quests - MOST_ROWS .. " more quests.") end
end

local function drawItems(d, e, x)
	if e.tabard then
		d.Row({ item = e.tabard, icon = J.ItemIcon(e.tabard), text = GetItemInfo(e.tabard) or "Tabard of the faction", desc = "Worn in a level 80 dungeon, its kills count here." })
		if not GetItemInfo(e.tabard) then J.QueryItem(e.tabard) end
	end
	for _, i in ipairs(x.items) do d.Row({ item = i.item, name = i.name, icon = J.ItemIcon(i.item), text = GetItemInfo(i.item) or i.name, figure = plus(i.amount) }) end
end

-- What other factions pass on, those of one share together; the head says what rivals do to each other.
local function spillOf(e, x)
	local groups, order, count = {}, {}, 0
	for _, s in ipairs(x.spill) do
		local from = byId[s.from]
		if from and s.from ~= e.rival then
			local key = s.percent .. "/" .. s.til
			if not groups[key] then
				groups[key] = { percent = s.percent, til = s.til, names = {} }
				table.insert(order, groups[key])
			end
			table.insert(groups[key].names, from.name)
			count = count + 1
		end
	end
	return order, count
end
local function drawSpill(d, groups)
	for _, g in ipairs(groups) do
		local names = table.concat(g.names, ", ")
		if g.percent > 0 then
			d.Line(g.percent .. "% of what is gained with " .. names .. " counts here too" .. (g.til < EXALTED and ", " .. until_(g.til + 1) or "") .. ".")
		else
			d.Line("What is gained with " .. names .. " takes " .. -g.percent .. "% as much away here.", 1, 0.6, 0.4)
		end
	end
end

local function drawDetail(d, e, x)
	local own = mine(e)
	if shown and shown.id ~= e.id then shown = nil end
	if large and large ~= e.id then large = nil end
	drawHead(d, e, x, own)
	if not x or x.failed then
		d.Gap(6)
		d.Note(x and "The server did not answer. Pick the faction again to retry." or "Loading...")
		return
	end
	-- How to raise it, a section for each way there is.
	local groups, others = spillOf(e, x)
	local items, stops = #x.items + (e.tabard and 1 or 0), false
	for _, k in ipairs(x.kills) do for _, c in ipairs(k.creatures) do stops = stops or c.til < EXALTED end end
	for _, q in ipairs(x.quests) do stops = stops or q.stop ~= nil end
	local any = #x.kills > 0 or #x.quests > 0 or x.once or items > 0 or others > 0
	d.Gap(4)
	local kills, quests = #x.kills > 0, #x.quests > 0 or x.once
	if kills or quests then d.Note((kills and quests and "Kills and quests" or kills and "Kills" or "Quests") .. " count through Exalted" .. (stops and ", unless the line says where it stops." or ".")) end
	if e.group == "P" then d.Note("What the team achieves in its battleground raises it" .. (any and " too." or ".")) elseif not any then d.Note("Nothing this character can do raises it.") end
	if #x.kills > 0 and d.Fold("kills", "Kills", J.Number(#x.kills)) then drawKills(d, e, x, own) end
	if (#x.quests > 0 or x.once) and d.Fold("quests", "Quests", #x.quests > 0 and J.Number(#x.quests) or nil) then drawQuests(d, e, x, own) end
	if items > 0 and d.Fold("items", "Items", J.Number(items)) then drawItems(d, e, x) end
	if others > 0 and d.Fold("spill", "Other factions", J.Number(others)) then drawSpill(d, groups) end
	if d.Fold("vendors", "Vendors", J.Number(#x.own)) then drawVendors(d, e, x) end
	if d.Fold("rewards", "Rewards", J.Number(#(x.goods or {}) + #x.rewards)) then drawRewards(d, e, x, own) end
end

-----------------------------------------
-- the page

local function find(text, _, done)
	local words, out, has = text:lower(), {}, {}
	local function answer(result)
		for _, r in ipairs(result and result.rows or {}) do has[tonumber(r[1]) or 0] = true end
		local view = J.ViewFor(KEY)
		for _, e in ipairs(list) do if (has[e.id] or e.name:lower():find(words, 1, true)) and J.InView(e, view) then table.insert(out, e) end end
		done(out)
	end
	J.Request("REPF", { (text:gsub("[:;,|%%]", " ")) }, answer)
end

local function build(panel)
	page = J.CreateCatalogPage(panel, {
		key = KEY, saved = saved, loading = "Loading the standings...", itemInfo = true,
		data = {
			peek = function () return known and { list = list } or nil end,
			load = load,
			outdated = function () return not known or GetTime() - known.at >= FRESH end,
			items = function (data) return data.list end,
			report = report,
		},
		organize = {
			orders = {
				{ key = "kind", name = "By kind", tip = "Cities, the world by expansion, raids, and PvP.", path = kindPath },
				{ key = "expansion", name = "By expansion", tip = "The expansion each faction came with, and under it its kind.", path = function (e)
					local x, kind = J.EXPANSIONS[e.expansion], e.group == "W" and TOP.world or UNDER[e.group] and TOP.cities or e.group == "R" and TOP.raids or TOP.pvp
					return { x, J.Derive(kind, { id = x.id .. "/" .. kind.id }) }
				end },
			},
			keep = function (e, view) return J.InView(e, view or J.ViewFor(KEY)) end,
			count = function (e) return count(e) end,
		},
		search = { least = 2, delay = 0.4, ask = find },
		list = { width = 300, make = function (b)
			b:SetScript("OnMouseUp", function (self, button) if button == "RightButton" and self.entry and self:IsMouseOver() then track(self.entry) end end)
		end, draw = drawRow, sort = function (entries) table.sort(entries, function (a, b) return a.order < b.order end) end },
		detail = {
			build = buildDetail, draw = drawDetail, load = loadFaction,
			intro = function () return "Reputations", "Pick a faction to see where its people are, how far each of your characters is, what each standing buys, and what raises it." end,
		},
	})
	J.OnPurse(function () if panel:IsVisible() and panel.Page.picked then panel.Page.DrawDetail() end end)
	-- A standing that changes while the page is open: asked again a moment later.
	local f = CreateFrame("Frame")
	f:RegisterEvent("UPDATE_FACTION")
	f:SetScript("OnEvent", function ()
		J.Debounce("standings", 2, function ()
			if known then known.at = 0 end
			if panel:IsVisible() then panel.Page.Refresh() end
		end)
	end)
end

local tab = Journal.TofuTab(KEY, {
	enabled = true,
	icon = "Interface\\Icons\\Achievement_Reputation_01",
	build = build,
	onShow = function (panel)
		if not panel.Page then return end
		panel.Page.Open()
		-- What the rewards open, and which of them the account has.
		J.LoadCollected(function () if panel:IsVisible() and panel.Page.picked then panel.Page.DrawDetail() end end)
	end,
})

function reveal(e)
	-- A view that would hide it gives way; the Filter does in page.ShowEntry.
	if not J.InView(e, J.ViewFor(KEY)) then J.SetMasterView("E") end
	tab.Page.ShowEntry(e)
end

-- Journal.OpenReputation(faction ID): the page on that faction, for links from other pages; false when it isn't one of its own.
function Journal.OpenReputation(id)
	if not (tab and byId[id]) then return false end
	J.RememberPlace(KEY)
	wanted = not (known and tab.Page) and id or nil
	Journal.OpenTab(KEY)
	if not wanted and known and tab.Page then reveal(byId[id]) end
	return true
end

function J.IsReputation(id) return byId[id] ~= nil end

-- Tofu Worldview fork: World's Reputations sub-tab: every faction, how far each character of the account is with it, where its people are, what each standing buys, and how to raise it. Core's catalog page (CorePage.lua) with core's goods (CoreVendorGoods.lua). Server side: src/JournalTofuReputations.cpp (REP, REPI, REPF).
--
-- An entry is core's (era, faction, doneHere, by, first) with { id, name, group, expansion, about, note, uncounted, rival, home, tabard, all = { { character, standing } } by standing }. Done: exalted.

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
	G = { id = "cities/G", order = 3, name = "Goblin towns", icon = icon("INV_Misc_Coin_01") },
}

-- { id, name, group (A, H, G: cities; W: world; R: raids; P: PvP), expansion, side, about, more }
local F = {
	{ 72, "Stormwind", "A", 1, "A", "The human capital and seat of King Varian Wrynn." },
	{ 47, "Ironforge", "A", 1, "A", "The mountain city of the dwarves, ruled by King Magni Bronzebeard." },
	{ 69, "Darnassus", "A", 1, "A", "The night elves' city in the boughs of Teldrassil, led by Tyrande Whisperwind." },
	{ 54, "Gnomeregan Exiles", "A", 1, "A", "The gnomes who lost Gnomeregan and live on in Ironforge under High Tinker Mekkatorque." },
	{ 930, "Exodar", "A", 2, "A", "The draenei and their crashed ship on Azuremyst Isle, led by the Prophet Velen." },
	{ 76, "Orgrimmar", "H", 1, "H", "The orcs' capital in Durotar and seat of Warchief Thrall." },
	{ 68, "Undercity", "H", 1, "H", "The Forsaken beneath the ruins of Lordaeron, ruled by Lady Sylvanas Windrunner." },
	{ 81, "Thunder Bluff", "H", 1, "H", "The tauren on their mesas over Mulgore, led by Cairne Bloodhoof." },
	{ 530, "Darkspear Trolls", "H", 1, "H", "The trolls who followed Thrall to Durotar, led by Vol'jin." },
	{ 911, "Silvermoon City", "H", 2, "H", "The blood elves' capital, rebuilt after the Scourge, under Lor'themar Theron." },
	{ 21, "Booty Bay", "G", 1, nil, "The Steamwheedle Cartel's port in Stranglethorn, run by Baron Revilgaz.", { home = 2496 } },
	{ 577, "Everlook", "G", 1, nil, "The Steamwheedle Cartel's trading post in the snows of Winterspring.", { home = 10305 } },
	{ 369, "Gadgetzan", "G", 1, nil, "The Steamwheedle Cartel's chief town, in the desert of Tanaris.", { home = 7564 } },
	{ 470, "Ratchet", "G", 1, nil, "The Steamwheedle Cartel's harbor on the coast of the Barrens, run by Gazlowe.", { home = 3391 } },

	{ 529, "Argent Dawn", "W", 1, nil, "The order that stands against the Scourge in the Plaguelands." },
	{ 87, "Bloodsail Buccaneers", "W", 1, nil, "The pirates off Stranglethorn. They like whoever harms Booty Bay, so their standing costs the goblin towns'.", { home = 2546, uncounted = true } },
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

	{ 749, "Hydraxian Waterlords", "R", 1, nil, "Water elementals off Azshara, enemies of Ragnaros. Molten Core raises them.", { home = 13278 } },
	{ 270, "Zandalar Tribe", "R", 1, nil, "The trolls on Yojamba Isle who fight the Blood God. Zul'Gurub raises them." },
	{ 910, "Brood of Nozdormu", "R", 1, nil, "The bronze dragons of Silithus. The Temple of Ahn'Qiraj raises them.", { home = 15192 } },
	{ 967, "The Violet Eye", "R", 2, nil, "The Kirin Tor's spies on Medivh. Karazhan raises them." },
	{ 990, "The Scale of the Sands", "R", 2, nil, "Soridormi's bronze dragons. The Battle for Mount Hyjal raises them." },
	{ 1012, "Ashtongue Deathsworn", "R", 2, nil, "Akama's chosen, who plot against Illidan. The Black Temple raises them." },
	{ 1156, "The Ashen Verdict", "R", 3, nil, "The Argent Crusade and the Ebon Blade before the Lich King's gates. Icecrown Citadel raises them." },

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
	return JournalCharDB.tofuReputations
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
	known = { list = list, characters = characters, at = GetTime() }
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
	for _, r in ipairs(result.rows) do
		local function n(i) return tonumber(r[i]) or 0 end
		local function s(i) return J.Unescape(tostring(r[i])) end
		local side = ({ "A", "H" })[n(4)]
		if r[1] == "V" or r[1] == "H" then
			local v = { entry = n(2), era = n(3), faction = side, zone = n(5), x = n(6) / 1000, y = n(7) / 1000, many = n(8) == 1, place = s(9), name = s(10), title = J.NonEmpty(s(11)) }
			if r[1] == "H" then out.home = v else table.insert(out.vendors, v) end
		elseif r[1] == "K" then
			table.insert(out.kills, { fewest = n(2), most = n(3), til = n(4), kinds = n(5), era = n(6), difficulty = J.NonEmpty(s(7)), place = s(8) })
		elseif r[1] == "Q" then
			table.insert(out.quests, { quest = n(2), amount = n(3), repeats = tostring(r[4]), era = n(5), from = n(6), til = n(7), faction = ({ "A", "H" })[n(8)], name = s(9) })
		elseif r[1] == "N" then
			out.once = { count = n(2), done = n(3), amount = n(4), left = n(5) }
		elseif r[1] == "I" then
			table.insert(out.items, { item = n(2), amount = n(3), name = s(4) })
		elseif r[1] == "S" then
			table.insert(out.spill, { from = n(2), percent = n(3), til = n(4) })
		elseif r[1] == "R" then
			table.insert(out.rewards, { item = n(2), quest = n(3), rank = n(4), quality = n(5), era = n(6), faction = ({ "A", "H" })[n(7)], choice = n(8) == 1, name = s(9), questName = s(10) })
		end
	end
	-- The character's own side first, then what is open, then by place and name.
	local own = J.OwnFaction()
	table.sort(out.vendors, function (a, b)
		local x, y = a.faction and a.faction ~= own and 1 or 0, b.faction and b.faction ~= own and 1 or 0
		if x ~= y then return x < y end
		if a.era ~= b.era then return a.era < b.era end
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
	table.sort(out.quests, function (a, b)
		if a.amount ~= b.amount then return a.amount > b.amount end
		return a.name < b.name
	end)
	return out
end

local function loadFaction(e, done)
	local out, waiting = nil, 2
	local function ready()
		waiting = waiting - 1
		if waiting > 0 then return end
		if out then out.goods = goodsOf[e.id] end
		done(out or { failed = true })
	end
	J.Request("REPI", { tostring(e.id), tostring(e.home or 0) }, function (result)
		out = result and parseFaction(result)
		ready()
	end)
	if goodsOf[e.id] and goodsOf[e.id].stage == J.state then ready() return end
	J.LoadGoods("F", { e.id }, function (goods)
		if goods then
			goods.stage = J.state
			goodsOf[e.id] = goods
		end
		ready()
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
	local locked = J.StageLocked(e.era)
	b:Fill({ done = J.DoneIn(e, view), name = e.name, color = locked and J.LOCKED_TEXT_COLOR or e.faction and J.FACTION_RGB[e.faction] or nil, tags = e.tags, figure = shown and colored(rankOf(shown.standing)) or "", locked = locked, desc = desc, marks = e })
end

-----------------------------------------
-- the card

local MAP_ZONE = {} -- [faction] = the zone last picked for its map
local PIN = 20
local LINE, TALL = 17, 32
local MOST_ROWS = 40

local function buildDetail(d, page)
	-- One line of a section: { icon, text, figure, desc, indent, item, tip(tooltip), click, dim }.
	d.lines = d.Pool(function ()
		local b = CreateFrame("Button", nil, d.content)
		b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		b.icon = b:CreateTexture(nil, "ARTWORK")
		b.icon:SetPoint("TOPLEFT", b, "TOPLEFT", 1, -1)
		b.figure = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		b.figure:SetPoint("TOPRIGHT", b, "TOPRIGHT", -2, -2)
		b.figure:SetJustifyH("RIGHT")
		b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		b.text:SetPoint("RIGHT", b.figure, "LEFT", -6, 0)
		b.text:SetHeight(12)
		b.text:SetJustifyH("LEFT")
		b.desc = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		b.desc:SetPoint("TOPLEFT", b.text, "BOTTOMLEFT", 0, -3)
		b.desc:SetPoint("RIGHT", b, "RIGHT", -2, 0)
		b.desc:SetHeight(12)
		b.desc:SetJustifyH("LEFT")
		b.desc:SetTextColor(0.65, 0.65, 0.65)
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
			if o.click then o.click() elseif o.item then J.OpenItemClick(o.item, o.name, o.quality) end
		end)
		return b
	end)
	function d.Row(o)
		local b, indent = d.lines:Get(), o.indent or 0
		b.line = o
		local size = o.icon and (o.desc and 28 or 15) or 0
		J.SetShown(b.icon, o.icon ~= nil)
		if o.icon then
			b.icon:SetTexture(o.icon)
			b.icon:SetSize(size, size)
			b.icon:SetDesaturated(o.dim and true or false)
		end
		b.text:SetPoint("TOPLEFT", b, "TOPLEFT", o.icon and size + 6 or 0, -2)
		b.text:SetText(o.text)
		local c = o.dim and J.LOCKED_TEXT_COLOR or o.color or { 1, 1, 1 }
		b.text:SetTextColor(c[1], c[2], c[3])
		b.figure:SetText(o.figure or "")
		b.desc:SetText(o.desc or "")
		J.SetShown(b.desc, o.desc ~= nil)
		J.SetShown(b.glow, o.item ~= nil or o.click ~= nil)
		b:EnableMouse(o.item ~= nil or o.click ~= nil or o.tip ~= nil)
		local height = o.desc and TALL or LINE
		b:SetSize(d.width - indent, height)
		d.Put(b, indent, height)
		return b
	end

	d.bars = d.Pool(function () return J.CreateBar(d.content, 14, true) end)
	local function newButton()
		local b = J.CreateButton(d.content, "", 44, 18)
		b:SetScript("OnClick", function (self) self.click() end)
		return b
	end
	d.buttons, d.zones = d.Pool(newButton), d.Pool(newButton)
	d.maps = d.Pool(function ()
		local map = J.CreateMapViewer(d.content)
		map.pins = J.CreatePool(function ()
			local p = J.CreateMapPin(map.top, nil, PIN)
			p.tip = function ()
				local tip = GameTooltip
				for _, v in ipairs(p.here) do
					tip:AddLine((v.number and v.number .. ". " or "") .. v.name, 1, 0.82, 0)
					if v.title then tip:AddLine(v.title, 0.8, 0.8, 0.8) end
					if v.place ~= J.WORLD_ZONES[v.zone].name then tip:AddLine("Inside " .. v.place, 0.8, 0.8, 0.8) end
				end
			end
			return p
		end)
		map.paint = function ()
			map.pins:Reset()
			local at = {}
			for _, v in ipairs(map.people) do
				local x, y, inView = map:Spot(v.x * J.MAP_WIDTH, v.y * J.MAP_HEIGHT)
				if v.zone == map.zone and v.x >= 0 and v.y >= 0 and inView then
					-- people who stand together share a pin
					local with
					for _, p in ipairs(at) do if math.abs(p.x - x) < PIN / 2 and math.abs(p.y - y) < PIN / 2 then with = p end end
					if with then
						table.insert(with.here, v)
						with.text:SetText((with.here[1].number or "") .. "+")
					else
						local p = map.pins:Get()
						p.x, p.y, p.here = x, y, { v }
						p.text:SetText(v.number or "")
						p:SetFrameLevel(map.top:GetFrameLevel() + 2)
						p:ClearAllPoints()
						p:SetPoint("CENTER", map, "TOPLEFT", x, -y)
						table.insert(at, p)
					end
				end
			end
		end
		map.onScroll = function (delta) d.area:GetScript("OnMouseWheel")(d.area, delta) end
		return map
	end)
	d.page = page
end

-- The map, a button for each zone when there are several, and the people with a Map button each.
local function drawHome(d, e, x)
	local people = #x.own > 0 and x.own or x.home and { x.home } or {}
	if #people == 0 then
		d.Note(#x.many > 0 and "It has no vendor of its own." or "It has no vendor, and nobody of it stands anywhere.")
	end
	local zones, has = {}, {}
	for _, v in ipairs(people) do
		if v.x >= 0 and v.y >= 0 and J.WORLD_ZONES[v.zone] and not has[v.zone] then
			has[v.zone] = true
			table.insert(zones, v.zone)
		end
	end
	local zone = has[MAP_ZONE[e.id]] and MAP_ZONE[e.id] or zones[1]
	if #zones > 1 then
		local left = 0
		for _, id in ipairs(zones) do
			local b = d.zones:Get()
			b:SetText((id == zone and "|cffffd200" or "|cffb0b0b0") .. J.WORLD_ZONES[id].name .. "|r")
			local wide = math.min(d.width, (b:GetFontString() and b:GetFontString():GetStringWidth() or 80) + 18)
			if left > 0 and left + wide > d.width then left, d.y = 0, d.y + 20 end
			b:SetWidth(wide)
			b.click = function ()
				MAP_ZONE[e.id] = id
				d.page.DrawDetail()
			end
			d.Put(b, left, 0)
			left = left + wide + 3
		end
		d.y = d.y + 21
	end
	if zone then
		local map, look = d.maps:Get(), J.WORLD_ZONES[zone]
		map.width, map.height = d.width, math.floor(d.width * J.MAP_HEIGHT / J.MAP_WIDTH)
		map.people, map.zone = people, zone
		d.Put(map, 0, map.height + 6)
		map:SetMap({ folder = look.map, tile = look.tile, overlays = look.overlays, x = 0, y = 0, w = J.MAP_WIDTH }, e.id .. ":" .. zone)
	end
	if #x.own == 0 and x.home then d.Note("It has no vendor. This is where it is at home:") end
	for _, v in ipairs(people) do
		local start = d.y
		local b = d.buttons:Get()
		b:SetText("Map")
		b:SetWidth(44)
		b.click = function ()
			if v.number then
				J.FlagVendor({ kind = "F", asked = e.id }, v)
			elseif J.WORLD_ZONES[v.zone] and v.x >= 0 then
				J.OpenExploreSpot(v.zone, { x = v.x, y = v.y, name = v.name, place = v.place, icon = "Interface\\Icons\\Achievement_Reputation_01" })
			end
		end
		J.SetShown(b, v.number ~= nil or J.WORLD_ZONES[v.zone] ~= nil and v.x >= 0)
		d.Put(b, 0, 1)
		d.Line((v.number and "|cffffd200" .. v.number .. ".|r " or "") .. (v.faction and J.FactionText(v.faction, v.name) or v.name), 1, 1, 1, nil, 52)
		d.Line((v.title and v.title .. ", " or "") .. v.place .. (J.StageLocked(v.era) and "  " .. J.StageTag(v.era) or ""), 0.7, 0.7, 0.7, nil, 52)
		d.y = math.max(start + 24, d.y + 1)
	end
	if #x.many > 0 then d.Note("Some of its goods are also sold by traders who deal for many factions, such as the tabard vendors.") end
	if UNDER[e.group] and e.group ~= "G" then
		local b = d.buttons:Get()
		b:SetText("Champion's Seals")
		b:SetWidth(130)
		b.click = function () J.OpenBadge(44990) end
		d.Gap(2)
		d.Put(b, 0, 22)
		d.Note("What the quartermaster at the Argent Tournament sells for them alone is on Badges and Emblems.")
	end
end

local function drawProgress(d, e, own)
	if not own then
		d.Note("Only " .. J.FACTION_NAME[e.faction] .. " characters can raise it.")
		return
	end
	local have, of, rank = inRank(own.standing)
	local bar = d.bars:Get()
	bar:SetWidth(d.width - 2)
	local c = COLOR[rank]
	bar:SetTint(c[1], c[2], c[3])
	bar:SetCount(rank == EXALTED and 1 or have, rank == EXALTED and 1 or of)
	d.Put(bar, 1, 19)
	d.Line(colored(rank) .. (rank < EXALTED and ", " .. J.Number(have) .. " of " .. J.Number(of) or ""))
	if rank < EXALTED then
		d.Line(J.Number(BOTTOM[rank + 1] - own.standing) .. " more to " .. colored(rank + 1) .. (rank + 1 < EXALTED and ", " .. J.Number(BOTTOM[EXALTED] - own.standing) .. " more to " .. colored(EXALTED) or "") .. ".", 0.8, 0.8, 0.8)
	end
end

local function drawCharacters(d, e)
	if #e.all == 0 then d.Note("The account has no " .. (J.FACTION_NAME[e.faction] or "") .. " character.") end
	for _, x in ipairs(e.all) do
		local have, of, rank = inRank(x.standing)
		d.Row({ text = J.ClassColored(x.character.name, x.character.class) .. (x.character.here and " |cffb0b0b0(this one)|r" or ""), figure = colored(rank) .. (rank < EXALTED and "  |cffb0b0b0" .. J.Count(have, of) .. "|r" or "") })
	end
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
		local reached = own and own.standing >= BOTTOM[rank]
		local free = true
		for _, r in ipairs(ranks[rank]) do free = free and r.good ~= nil and r.good.standing ~= nil and J.NeedsNoStanding(r.good.standing) end
		local state = rank == 0 and "" or free and "|cff66ff66your race needs none|r" or reached and "|cff66ff66reached|r" or own and "|cffff9966" .. J.Number(BOTTOM[rank] - own.standing) .. " more|r" or "|cffff9966not yet|r"
		d.Gap(3)
		d.Row({ text = rank == 0 and "Without a standing" or colored(rank), figure = state })
		table.sort(ranks[rank], function (a, b)
			if (a.good ~= nil) ~= (b.good ~= nil) then return a.good ~= nil end
			if a.quality ~= b.quality then return a.quality > b.quality end
			if a.name ~= b.name then return a.name < b.name end
			return (a.good and a.good.id or a.reward.quest .. "") < (b.good and b.good.id or b.reward.quest .. "")
		end)
		for _, r in ipairs(ranks[rank]) do
			local red, green, blue = J.QualityColor(r.quality)
			local o = { quality = r.quality, color = { red, green, blue }, indent = 6 }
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
				if J.StageLocked(g.era) then table.insert(parts, J.StageTag(g.era)) end
				o.desc, o.dim = table.concat(parts, "  "), J.StageLocked(g.era)
				o.tip = function (tip)
					tip:AddLine(" ")
					for _, v in ipairs(g.vendors) do tip:AddLine("Sold by " .. v.name .. ", " .. v.zone, 0.8, 0.8, 0.8) end
				end
			else
				local w = r.reward
				o.item, o.name, o.text, o.figure = w.item, w.name, GetItemInfo(w.item) or w.name, "quest"
				o.desc = (w.choice and "A choice of " or "From ") .. w.questName .. (r.quests > 1 and " and " .. r.quests - 1 .. " more" or "") .. (J.StageLocked(w.era) and "  " .. J.StageTag(w.era) or "")
				o.dim = J.StageLocked(w.era)
				o.click = function () Journal.OpenQuest(w.quest) end
				o.tip = function (tip) tip:AddLine("Click to open the quest.", 0.1, 1, 0.1) end
			end
			o.icon = J.ItemIcon(o.item)
			d.Row(o)
		end
	end
end

local REPEATS = { D = "Daily", W = "Weekly", M = "Monthly", R = "Repeatable" }
local function until_(rank) return rank >= EXALTED and "to Exalted" or "until the end of " .. label(rank) end
local function plus(amount) return "|cff66ff66+" .. J.Number(amount) .. "|r" end

local function drawRaise(d, e, x, own)
	local standing = own and own.standing or 0
	local any
	local function heading(text)
		if any then d.Gap(5) end
		any = true
		d.Line(text, 0.95, 0.85, 0.6)
	end
	local function more(all) if #all > MOST_ROWS then d.Note("And " .. #all - MOST_ROWS .. " more.") end end
	if #x.kills > 0 then
		heading("Kills")
		for i = 1, math.min(MOST_ROWS, #x.kills) do
			local k = x.kills[i]
			local over = own and rankOf(standing) > k.til
			d.Row({ indent = 6, dim = over or J.StageLocked(k.era), text = k.place .. (k.difficulty and ", " .. k.difficulty or "") .. (J.StageLocked(k.era) and "  " .. J.StageTag(k.era) or ""), figure = (k.fewest < k.most and plus(k.fewest) .. " to " or "") .. plus(k.most) .. "  |cffb0b0b0" .. until_(k.til) .. "|r",
				tip = function (tip)
					tip:SetText(k.place, 1, 0.82, 0)
					tip:AddLine(k.kinds == 1 and "One kind of creature there counts." or k.kinds .. " kinds of creatures there count.", 1, 1, 1)
					tip:AddLine(over and "They no longer raise this character." or "Each kill counts " .. until_(k.til) .. ".", 1, 1, 1)
				end })
		end
		more(x.kills)
	end
	if #x.quests > 0 or x.once then
		heading("Quests")
		if x.once then
			d.Row({ indent = 6, text = "Quests done once: " .. J.Count(x.once.done, x.once.count), figure = x.once.left > 0 and plus(x.once.left) .. " |cffb0b0b0left|r" or "|cffb0b0b0all done|r", tip = function (tip)
				tip:SetText("Quests done once", 1, 0.82, 0)
				tip:AddLine("All of them give " .. J.Number(x.once.amount) .. " together. Search on Quests finds them by the names of their givers and zones.", 1, 1, 1, true)
			end })
		end
		for i = 1, math.min(MOST_ROWS, #x.quests) do
			local q = x.quests[i]
			local over = own and q.til < 255 and rankOf(standing) > q.til
			local early = own and rankOf(standing) < q.from
			local kind = REPEATS[q.repeats] or REPEATS.R
			if early then kind = kind .. ", from " .. label(q.from) elseif over then kind = kind .. ", over" end
			d.Row({ indent = 6, dim = over or early or J.StageLocked(q.era), color = { 1, 0.82, 0 }, text = q.name .. (J.StageLocked(q.era) and "  " .. J.StageTag(q.era) or ""), figure = plus(q.amount) .. "  |cffb0b0b0" .. kind .. "|r", click = function () Journal.OpenQuest(q.quest) end, tip = function (tip)
				tip:SetText(q.name, 1, 0.82, 0)
				tip:AddLine("Click to open the quest.", 0.1, 1, 0.1)
			end })
		end
		more(x.quests)
	end
	if #x.items > 0 or e.tabard then
		heading("Items")
		if e.tabard then
			d.Row({ indent = 6, item = e.tabard, icon = J.ItemIcon(e.tabard), text = GetItemInfo(e.tabard) or "Tabard of the faction", desc = "Worn in a level 80 dungeon, its kills count here." })
			if not GetItemInfo(e.tabard) then J.QueryItem(e.tabard) end
		end
		for _, i in ipairs(x.items) do d.Row({ indent = 6, item = i.item, name = i.name, icon = J.ItemIcon(i.item), text = GetItemInfo(i.item) or i.name, figure = plus(i.amount) }) end
	end
	if #x.spill > 0 then
		local groups, order = {}, {}
		for _, s in ipairs(x.spill) do
			local from = byId[s.from]
			if from then
				local key = s.percent .. "/" .. s.til
				if not groups[key] then
					groups[key] = { percent = s.percent, til = s.til, names = {} }
					table.insert(order, groups[key])
				end
				table.insert(groups[key].names, from.name)
			end
		end
		if #order > 0 then heading("Other factions") end
		for _, g in ipairs(order) do
			local names = table.concat(g.names, ", ")
			local ending = g.til < EXALTED and ", " .. until_(g.til) or ""
			if g.percent > 0 then
				d.Line(g.percent .. "% of what is gained with " .. names .. " counts here too" .. ending .. ".", 1, 1, 1, nil, 6)
			else
				d.Line("What is gained with " .. names .. " takes " .. -g.percent .. "% as much away here.", 1, 0.6, 0.4, nil, 6)
			end
		end
	end
	if not any then
		d.Note(e.group == "P" and "Its battleground raises it: what the team achieves there." or "Nothing this character can do raises it.")
	elseif e.group == "P" then
		d.Note("What the team achieves in its battleground raises it too.")
	end
	if any then d.Note("The amounts are what this character gets.") end
end

local function drawDetail(d, e, x)
	local own = mine(e)
	local c = e.faction and J.FACTION_RGB[e.faction] or { 1, 0.82, 0 }
	d.Line(e.name, c[1], c[2], c[3], "GameFontNormalLarge")
	local kinds = {}
	if e.faction then table.insert(kinds, J.FactionText(e.faction, J.FACTION_NAME[e.faction] .. " only")) end
	for _, tag in ipairs(e.tags or {}) do table.insert(kinds, tag) end
	if e.uncounted then table.insert(kinds, "not in the count") end
	if #kinds > 0 then d.Line(table.concat(kinds, "  "), 0.8, 0.8, 0.8) end
	d.Line(e.about, 0.9, 0.9, 0.9)
	if e.note then d.Line(e.note, 0.9, 0.9, 0.9) end
	if e.rival then d.Line("Only one of " .. e.name .. " and " .. byId[e.rival].name .. " can be raised at a time: what one gains, the other loses.", 0.9, 0.9, 0.9) end
	if J.StageLocked(e.era) then d.Line(J.LockLine(e.era), unpack(J.LOCK_LINE_COLOR)) end
	if x and not x.failed and x.discount > 0 and #x.own > 0 then d.Line("Its vendors ask " .. x.discount .. "% less of this character.", 0.4, 1, 0.4) end

	local function waiting()
		if x and not x.failed then return false end
		d.Note(x and "The server did not answer. Pick the faction again to retry." or "Loading...")
		return true
	end
	if d.Fold("home", "Headquarters") and not waiting() then drawHome(d, e, x) end
	if d.Fold("progress", "Progress", own and colored(rankOf(own.standing)) or nil) then drawProgress(d, e, own) end
	if d.Fold("characters", "Characters", J.Number(#e.all)) then drawCharacters(d, e) end
	if d.Fold("rewards", "Rewards", x and not x.failed and J.Number(#(x.goods or {}) + #x.rewards) or nil) and not waiting() then drawRewards(d, e, x, own) end
	if d.Fold("raise", "How to raise it") and not waiting() then drawRaise(d, e, x, own) end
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
	J.CreateCatalogPage(panel, {
		key = KEY, saved = saved, loading = "Loading the standings...", itemInfo = true,
		data = {
			peek = function () return known and { list = list } or nil end,
			load = load,
			outdated = function () return not known or GetTime() - known.at >= FRESH end,
			items = function (data) return data.list end,
			report = report,
		},
		organize = {
			all = { name = "All", icon = icon("Achievement_Reputation_08"), tip = "Every faction." },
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
		search = { hint = "Search factions and rewards", least = 2, delay = 0.4, ask = find },
		list = { width = 300, draw = drawRow, sort = function (entries) table.sort(entries, function (a, b) return a.order < b.order end) end },
		detail = {
			build = buildDetail, draw = drawDetail, load = loadFaction,
			intro = function () return "Reputations", "Pick a faction to see where its people are, how far each of your characters is, what each standing buys, and how to raise it." end,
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
	onShow = function (panel) if panel.Page then panel.Page.Open() end end,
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

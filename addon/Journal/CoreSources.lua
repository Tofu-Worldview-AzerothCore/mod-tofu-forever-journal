-- Where a thing comes from, grouped and sorted (Chris, 2026-12-29): every source by kind (veins and herbs by their name, vendors, trainers, quests, drops, and so on), each kind a drop-down, the nearest to the character first and drops by their chance.
-- The Compendium's Sources, a recipe's (TofuProfessions.lua), the item that starts a quest (TofuQuestLog.lua), and the hover of the Source button (Collections.lua) draw what this file works out, each in its own rows. Server: NEAR and NEARP (src/JournalCollections.cpp).
--   J.LoadSourcesNear(letter, id, done)   done(list): J.ParseSources' sources with s.zones = { { zone, map, count, yards }, ... }, the nearest first (yards nil on another continent), s.zoneCount, and s.hostile; nil when it failed. done runs again when it is known where a container comes from.
--   J.GroupSources(list, letter, id, live) the groups: { key, name, icon, unit, rows, last }; a row: { text, detail, side, tip(tooltip, hint: what a click does when the page gives it another), click, source, box (a container: its item), plain (its detail without where it comes from) }. live: J.LoadLive's answer, for the coin shop and the Black Market. Those, notes, and the auction house have no place: { loose, name, detail, icon }. last: a row under the others that Show all never hides, the world drop of Drops: every creature that drops the thing in under 2% of its kills, where more than 10 drop it (Chris, 2026-12-31; src/JournalTofuDrops.h decides).
--   J.SourceLines(groups, state, redraw)  what to draw now, first a J.ReputationLink for each standing the sources ask for: { head, text, icon, side, fold, click }, { text, detail, side, tip, click, fold (a container, open or not) }, or { more, text, click }, each with its depth, 0 at the left. state: the page's own table, which holds what is open; redraw() runs after a click.
--   J.SourceClick(s, letter, id, name, named)  what a click on a source does: the hover's line and the function, or nil. A place opens on Exploration, in the nearest of its zones that has a map, never as a flag on the game's map (Chris, 2026-12-31). named: the line says name
--   J.SourceDistance(s)                   how far a source is, for sorting
--   J.ZoneArea(zone)                      about how much land a zone has, in square kilometers, or nil.

local J = Journal

local MARK = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_2" -- the circle
local FIRST = 10       -- rows before Show all
local KEEP = 20        -- seconds an answer is used again: the character moves
local MOST_INDEXES = 30 -- sources of one spot request

-----------------------------------------
-- how big a zone is

-- The map's lookup (WorldMapData.lua) says which zone each square of a continent is in; a square is a fixed piece of land.
local areas
function J.ZoneArea(zone)
	if not areas then
		areas = {}
		for _, c in ipairs(J.WORLD_CONTINENTS or {}) do
			local look, world = c.look, c.world
			local across, down = look.w * math.abs(world[1] - world[2]) / 1002, look.h * math.abs(world[3] - world[4]) / 668 -- yards
			local square = across * down * 0.9144 * 0.9144 / 1000000
			for _, row in ipairs(look.rows) do
				for i = 1, #row - 1, 2 do
					local a, b = row:byte(i, i + 1)
					local id = look.ids[a > 92 and a - 36 or a - 35]
					if id then areas[id] = (areas[id] or 0) + (b > 92 and b - 36 or b - 35) * square end
				end
			end
		end
		for id, z in pairs(J.WORLD_ZONES or {}) do if z.times and areas[id] then areas[id] = areas[id] / (z.times * z.times) end end -- drawn larger than it is
	end
	return areas[zone]
end

local function rounded(n) return n >= 10 and J.Number(math.floor(n + 0.5)) or ("%.1f"):format(n) end
local function density(place)
	local size = J.ZoneArea(place.zone)
	return size and size > 0 and place.count / size or nil
end

-----------------------------------------
-- asking

local answers = {} -- key -> { at, list }
J.On("CACHE_RESET", function () answers = {} end)

function J.LoadSourcesNear(letter, id, done)
	local key = letter .. id
	local kept = answers[key]
	if kept and GetTime() - kept.at < KEEP then done(kept.list) return end
	if not J.Has(J.HELLO_COLLECTIONS) then done({}) return end
	local function finish(rows, places)
		local list, byIndex = J.MergeQuestVersions(J.ParseSources(rows)), {}
		for _, s in ipairs(list) do byIndex[s.index] = s end
		for _, r in ipairs(places or {}) do
			local s = byIndex[r[2]]
			if s and r[1] == "Z" then
				s.zones = s.zones or {}
				table.insert(s.zones, { zone = r[3], map = r[4], count = r[5], yards = r[6] >= 0 and r[6] or nil })
				s.zoneCount = r[7]
			elseif s and r[1] == "X" then
				s.hostile = true
			end
		end
		answers[key] = { at = GetTime(), list = list }
		done(list)
		-- Where the likeliest container comes from, for a hover, which can't open it.
		local box
		for _, s in ipairs(list) do if s.kind == "I" and not s.lost and (not box or (s.chance or 0) > (box.chance or 0)) then box = s end end
		if box then J.LoadOrigins({ box }, function () done(list) end) end
	end
	J.Request("NEAR", { letter, tostring(id) }, function (result, err)
		if result then
			local rows, places = {}, {}
			for _, r in ipairs(result.rows) do table.insert((r[1] == "Z" or r[1] == "X") and places or rows, r) end
			finish(rows, places)
		elseif err == "none" then
			finish({})
		else -- a server from before NEAR
			J.Request("W", { letter, tostring(id) }, function (old, why)
				if old then finish(old.rows) elseif why == "none" then finish({}) else done(nil) end
			end)
		end
	end)
end

-----------------------------------------
-- where a click goes

-- Opens Exploration on what the sources with these indexes have in a zone: a single place in a red ring with the circle on it, several circled.
local function openSpots(letter, id, zone, indexes, name)
	local list = {}
	for i = 1, math.min(#indexes, MOST_INDEXES) do list[i] = tostring(indexes[i]) end
	J.Request("NEARP", { letter, tostring(id), tostring(zone), table.concat(list, ".") }, function (result)
		local spots = {}
		for _, r in ipairs(result and result.rows or {}) do table.insert(spots, { (tonumber(r[1]) or 0) / 1000, (tonumber(r[2]) or 0) / 1000 }) end
		if #spots == 0 then
			J.Print("the map has no place for " .. name .. ".")
		elseif #spots == 1 then
			J.OpenExploreSpot(zone, { x = spots[1][1], y = spots[1][2], name = name, icon = MARK, place = J.WORLD_ZONES[zone].name })
		else
			J.OpenExploreSpot(zone, { name = name, ground = spots })
		end
	end)
end

local function hasMap(zone) return zone and J.WORLD_ZONES and J.WORLD_ZONES[zone] and J.OpenExploreSpot and true or false end

-- Where a source is shown: the nearest of its zones that has a map (Chris, 2027-01-02: a Giant Clam had no link because its nearest zone has none).
local function mappedPlace(s)
	for _, p in ipairs(s.zones or {}) do if hasMap(p.zone) then return p end end
end

-- Opens a dungeon or raid on a chest or a creature that is no boss: a chest on its map, with the chests shown, a creature on what the others in there drop.
local function openInside(s)
	if s.kind == "G" then
		JournalDB.mapHidden = JournalDB.mapHidden or {}
		JournalDB.mapHidden.chest = false
		J.OpenInstance(s.inside, { tab = "map", boss = false, trash = false })
	else
		J.OpenInstance(s.inside, { tab = "loot", boss = false, trash = true })
	end
end

-- What a click on a source leads to on another page of the Journal, for every page that lists sources: the hover's line and the function, or nil. A chest or creature in a dungeon opens the dungeon, a quest its own page.
function J.SourcePage(s)
	if (s.kind == "D" or s.kind == "G") and (s.instance or 0) > 0 then return "Click to open it in the dungeon journal.", function () J.OpenInstance(s.instance, { boss = s.boss and s.boss > 0 and s.boss or nil, tab = "loot", variant = s.variant }) end end
	if (s.inside or 0) > 0 then return s.kind == "G" and "Click to see the chests on the dungeon's map." or "Click to open its dungeon.", function () openInside(s) end end
	if s.kind == "Q" and s.how ~= 2 and J.Has(J.HELLO_QUESTS) and J.Has(J.HELLO_QUEST_LINKS) then return "Click to open this quest.", function () Journal.OpenQuest(s.quest) end end
end

local function openAchievement(id)
	if Journal.OpenAchievement and Journal.OpenAchievement(id) then return end
	if not AchievementFrame and AchievementFrame_LoadUI then AchievementFrame_LoadUI() end
	if AchievementFrame and AchievementFrame_SelectAchievement then
		ShowUIPanel(AchievementFrame)
		AchievementFrame_SelectAchievement(id)
	end
end

-- What a click on a source does: the hover's line and the function, or nil. A container's opens its own sources instead (SourceLines).
function J.SourceClick(s, letter, id, name, named)
	local tip, open = J.SourcePage(s)
	if tip then return tip, open end
	if s.kind == "C" and (s.skill or 0) > 0 and Journal.OpenRecipe then return "Click to open its recipe in Professions.", function () Journal.OpenRecipe(s.skill, s.spell) end end
	local place = mappedPlace(s)
	if place then return "Click to see " .. (named and name or "it") .. " on Exploration.", function () openSpots(letter, id, place.zone, { s.index }, name) end end
	if s.kind == "A" then return "Click to open the achievement.", function () openAchievement(s.achievement) end end
	if s.kind == "F" and hasMap(s.area) then return "Click to open the zone on Exploration.", function () J.OpenLore(s.area) end end
end

-----------------------------------------
-- the groups

-- In the order they stand in; the veins and herbs come first, each a group of its own.
local KINDS = {
	{ key = "T", name = "Trainers", icon = "Interface\\GossipFrame\\TrainerGossipIcon" },
	{ key = "V", name = "Vendors", icon = "Interface\\GossipFrame\\VendorGossipIcon" },
	{ key = "U", name = "Guild Vendors", icon = "Interface\\GossipFrame\\TabardGossipIcon" },
	{ key = "Q", name = "Quests", icon = "Interface\\GossipFrame\\AvailableQuestIcon" },
	{ key = "A", name = "Achievements", icon = "Interface\\AchievementFrame\\UI-Achievement-TinyShield" },
	{ key = "C", name = "Professions", icon = "Interface\\Icons\\Trade_Engineering" },
	{ key = "F", name = "Fishing", icon = "Interface\\Icons\\Trade_Fishing" },
	{ key = "G", name = "Chests", icon = "Interface\\Icons\\INV_Box_02" },
	{ key = "D", name = "Drops", icon = "Interface\\Icons\\INV_Misc_Bag_07" },
	{ key = "K393", name = "Skinned from Creatures", icon = "Interface\\Icons\\INV_Misc_Pelt_Wolf_01" },
	{ key = "K186", name = "Mined from Creatures", icon = "Interface\\Icons\\Trade_Mining" },
	{ key = "K182", name = "Herbs from Creatures", icon = "Interface\\Icons\\Spell_Nature_NatureTouchGrow" },
	{ key = "K202", name = "Salvaged from Creatures", icon = "Interface\\Icons\\Trade_Engineering" },
	{ key = "P", name = "Pickpocketing", icon = "Interface\\Icons\\INV_Misc_Bag_11" },
	{ key = "I", name = "Containers", icon = "Interface\\Icons\\INV_Misc_Bag_10" },
}
-- A line of their own, under everything that has a place.
local LOOSE = { S = true, B = true, H = true, R = true, N = true, ["+"] = true }
local GATHER = { [2] = { "Mining: ", "Interface\\Icons\\Trade_Mining" }, [3] = { "Herbalism: ", "Interface\\Icons\\Spell_Nature_NatureTouchGrow" } }
local BY_CHANCE = { D = true, P = true, G = true, F = true, I = true, K393 = true, K186 = true, K182 = true, K202 = true }

local function chanceOf(s) return s.ppm or (s.chance or 0) * 100 end
local function short(ppm)
	if ppm <= 0 or ppm >= 995000 then return nil end
	return ppm < 100 and "under 0.01%" or J.ChanceText(ppm / 100)
end

-- How far, for sorting: on this continent, on another, nowhere on one, and last who won't deal with the character.
function J.SourceDistance(s)
	local place = s.zones and s.zones[1]
	return (place and (place.yards or 1000000) or 2000000) + (s.hostile and 10000000 or 0)
end

local function sorted(rows, chance)
	for i, r in ipairs(rows) do r.at = i end
	table.sort(rows, function (a, b)
		if chance and a.chance ~= b.chance then return a.chance > b.chance end
		if a.far ~= b.far then return a.far < b.far end
		return a.at < b.at
	end)
	return rows
end

local function zoneName(zone) return J.WORLD_ZONES and J.WORLD_ZONES[zone] and J.WORLD_ZONES[zone].name end

local function awayLine(tip, yards)
	if yards then tip:AddLine(yards < 30 and "The nearest is right beside you." or ("The nearest is about " .. J.Number(yards) .. " yards from you."), 0.7, 0.7, 0.7, true) end
end

-- How thickly a zone is strewn with something, and what that is worked out from.
local function densityLines(tip, name, place)
	local size, per = J.ZoneArea(place.zone), density(place)
	if not per then return end
	tip:AddDoubleLine("Size of the zone", ("about %.1f sq km"):format(size), 0.8, 0.8, 0.8, 1, 1, 1)
	tip:AddDoubleLine(name .. " there", J.Number(place.count), 0.8, 0.8, 0.8, 1, 1, 1)
	tip:AddDoubleLine("Density", rounded(per) .. " per sq km", 0.8, 0.8, 0.8, 1, 0.82, 0)
end

-- One group for each name a vein, herb, or school has: a row for each zone, with how many there are for its size.
local function gathered(name, prefix, icon, list, letter, id)
	local zones, rows, best = {}, {}, 0
	-- What it asks for, such as a quest or a stage, without the place.
	local _, note = J.DescribeSource(list[1], nil, true)
	note = note or ""
	if note:sub(1, #list[1].where) == list[1].where then note = note:sub(#list[1].where + 1):gsub("^ %- ", "") end
	note = note ~= "" and note or nil
	for _, s in ipairs(list) do
		best = math.max(best, chanceOf(s))
		for _, p in ipairs(s.zones or {}) do
			local z = zones[p.zone]
			if not z then
				z = { zone = p.zone, count = 0, indexes = {} }
				zones[p.zone] = z
				table.insert(rows, z)
			end
			z.count = z.count + p.count
			if p.yards and (not z.yards or p.yards < z.yards) then z.yards = p.yards end
			table.insert(z.indexes, s.index)
		end
	end
	for _, z in ipairs(rows) do
		local per = density(z)
		z.text, z.detail = zoneName(z.zone) or "Another zone", note
		z.side = per and rounded(per) .. " per sq km" or J.Number(z.count)
		z.far, z.chance = z.yards or 1000000 - math.min(z.count, 90000), 0
		local click = hasMap(z.zone) and function () openSpots(letter, id, z.zone, z.indexes, name) end or nil
		z.click = click
		z.tip = function (tip)
			tip:SetText(name .. ", " .. z.text, 1, 0.82, 0)
			densityLines(tip, name, z)
			tip:AddLine("Not all of them are up at the same time.", 0.7, 0.7, 0.7, true)
			awayLine(tip, z.yards)
			if click then tip:AddLine("Click to see them on Exploration.", 0.6, 0.8, 1, true) end
		end
	end
	-- One inside instances only, or a server that tells no places.
	for _, s in ipairs(list) do
		if not s.zones then
			local hint, click = J.SourceClick(s, letter, id, name)
			table.insert(rows, { text = s.where ~= "" and s.where or name, detail = note, far = 2000000, chance = 0, click = click, tip = hint and function (tip) tip:SetText(name, 1, 0.82, 0) tip:AddLine(hint, 0.6, 0.8, 1, true) end or nil })
		end
	end
	sorted(rows)
	local chance = short(best)
	return { key = prefix .. name, name = prefix .. name .. (chance and " |cffc0c0c0(" .. chance .. ")|r" or ""), icon = icon, unit = "zone", rows = rows, far = rows[1] and rows[1].far or 3000000 }
end

local TEAMS = { "A", "H" }

-- A quest's name with its icons.
local function questText(s)
	return J.QuestText({ name = s.name, team = TEAMS[s.faction or 0], races = s.races, classes = s.classes, repeats = s.repeats })
end

-- J.DescribeSource without what the row shows in another way: the faction, which is an icon, and where a container comes from, which it opens into.
local function plainly(s, bare)
	if s.kind == "K" then
		local bits = {}
		if s.where ~= "" then table.insert(bits, s.where) end
		if not bare then table.insert(bits, short(s.ppm or 0) or "always") end
		return s.name, table.concat(bits, " - ")
	end
	return J.DescribeSource(setmetatable({ faction = false, team = false, from = false }, { __index = s }), nil, bare)
end

local function originText(from)
	if from.kind == "K" then return from.name .. (from.where ~= "" and " - " .. from.where or "") end
	local title, detail = plainly(from)
	if from.kind == "Q" and (from.how or 0) == 0 then title = questText(from) end
	return title .. (detail and detail ~= "" and " - " .. detail:gsub("\n", " ") or "")
end

local function rowOf(s, kind, letter, id)
	local chance = BY_CHANCE[kind] and short(chanceOf(s)) or nil -- it stands at the right
	local place = mappedPlace(s) or s.zones and s.zones[1]
	local near = place and zoneName(place.zone) -- the zone it is shown in
	local function described(bare)
		local title, detail = plainly(s, bare)
		detail = detail or ""
		if near and s.where and s.where ~= "" and near ~= s.where then
			local from, to = detail:find(s.where, 1, true)
			if from then detail = detail:sub(1, from - 1) .. near .. detail:sub(to + 1) end
		end
		return title or "?", detail
	end
	local title, full = described(false)
	local _, detail = described(chance ~= nil)
	if (s.how or 0) == 0 and s.kind ~= "K" then title = title:gsub("^[^:]+: ", "", 1) end -- the group says what it is
	local name = s.name and s.name ~= "" and s.name or title
	if s.kind == "Q" then
		title = ((s.how == 1 or s.how == 3) and title:match("^[^:]+: ") or "") .. (s.how == 2 and title or questText(s))
	else
		local team = TEAMS[s.kind == "U" and s.faction or s.team or 0]
		if team then title = title .. " " .. J.CrestIcon(team, 14) end
	end
	local box = s.kind == "I" and { item = s.item, lost = s.lost } or nil
	if box and box.lost then detail = detail .. (detail ~= "" and " - " or "") .. "|cff9d9d9dNo known source|r" end
	local plain = detail
	local origin = s.kind == "I" and s.from and ("|cffc0c0c0To get that:|r " .. originText(s.from)) or nil
	if origin then
		detail = detail .. (detail ~= "" and "\n" or "") .. origin
		full = full .. (full ~= "" and "\n" or "") .. origin
	end
	if s.hostile then detail = detail .. (detail ~= "" and " - " or "") .. "|cffff5555won't deal with you|r" end
	local hint, click = J.SourceClick(s, letter, id, name)
	return {
		text = title, detail = detail ~= "" and detail or nil, side = chance, click = click, box = box, plain = plain,
		chance = chanceOf(s), far = J.SourceDistance(s), source = s,
		tip = function (tip, says)
			tip:SetText(title, 1, 0.82, 0, 1, true)
			if full ~= "" then tip:AddLine(full, 1, 1, 1, true) end
			local who = s.kind == "Q" and J.QuestLook.whoOf({ team = TEAMS[s.faction or 0], races = s.races, classes = s.classes })
			if who then tip:AddLine(who .. ".", 0.8, 0.8, 0.8, true) end
			if place and place.count > 1 then densityLines(tip, "Places in " .. (near or "the zone"), place) end
			if (s.zoneCount or 0) > 1 then tip:AddLine("Also in " .. (s.zoneCount - 1) .. " other zone" .. (s.zoneCount > 2 and "s" or "") .. ".", 0.7, 0.7, 0.7, true) end
			if place then awayLine(tip, place.yards) end
			if box and not box.lost and not says then tip:AddLine("Click to see where it comes from.", 0.6, 0.8, 1, true) end
			if says or hint then tip:AddLine(says or hint, 0.6, 0.8, 1, true) end
		end,
	}
end

-- The world drop's row: how many creatures more, their levels, and how seldom. It leads nowhere, because they are everywhere.
local function worldRow(s)
	local title, detail = J.DescribeSource(s)
	return {
		text = title, detail = detail, source = s,
		tip = function (tip)
			tip:SetText(title, 1, 0.82, 0, 1, true)
			tip:AddLine(detail .. ".", 1, 1, 1, true)
			tip:AddLine("Part of what creatures of these levels drop now and then, so no single one is worth hunting for it.", 0.7, 0.7, 0.7, true)
		end,
	}
end

function J.GroupSources(list, letter, id, live)
	local groups, byKind, names, order, loose = {}, {}, {}, {}, {}
	local world -- the creatures that drop it too seldom to be named (s.others: how many), as the last row of Drops
	for _, s in ipairs(list) do if s.kind == "R" and (s.others or 0) > 0 then world = s end end
	for _, s in ipairs(list) do
		local gather = s.kind == "G" and (s.instance or 0) == 0 and (GATHER[s.gather] or s.school and { "Fishing: ", "Interface\\Icons\\Trade_Fishing" })
		if gather then
			local key = gather[1] .. s.name
			if not names[key] then
				names[key] = { gather = gather, name = s.name, list = {} }
				table.insert(order, names[key])
			end
			table.insert(names[key].list, s)
		elseif s == world then
			byKind.D = byKind.D or {}
		elseif LOOSE[s.kind] then
			local title, detail, icon = J.DescribeSource(s, live)
			table.insert(loose, { key = "loose", loose = true, name = title or "?", detail = detail, icon = icon, rows = {} })
		else
			local kind = s.kind == "K" and "K" .. (s.skill or 393) or s.kind
			byKind[kind] = byKind[kind] or {}
			table.insert(byKind[kind], rowOf(s, kind, letter, id))
		end
	end
	for _, n in ipairs(order) do table.insert(groups, gathered(n.name, n.gather[1], n.gather[2], n.list, letter, id)) end
	for i, g in ipairs(groups) do g.at = i end
	table.sort(groups, function (a, b) if a.far ~= b.far then return a.far < b.far end return a.at < b.at end)
	for _, k in ipairs(KINDS) do
		if byKind[k.key] then table.insert(groups, { key = k.key, name = k.name, icon = k.icon, rows = sorted(byKind[k.key], BY_CHANCE[k.key]), last = k.key == "D" and world and worldRow(world) or nil }) end
	end
	for _, l in ipairs(loose) do table.insert(groups, l) end
	return groups
end

-- Every source of an item as a section of a panel (J.CreatePanelRows), as the Compendium lists them. state: a table of the page's, kept between draws; none: what to say of an item without a source; redraw: draws the panel again once the answer is in.
function J.SourceSection(d, letter, id, title, state, redraw, none)
	if not d.Fold("sources", title) then return end
	state.near = state.near or {}
	local list = state.near[letter .. id]
	if list == nil then
		state.near[letter .. id] = false -- asked
		local now = true
		J.LoadSourcesNear(letter, id, function (got)
			state.near[letter .. id] = got or {}
			if not now then redraw() end
		end)
		now = false
		list = state.near[letter .. id]
	end
	if not list then d.Note("Loading...") return end
	if d.Sources(J.GroupSources(list, letter, id), state) == 0 then d.Note(none or "Nothing on this server gives it: no creature, vendor, quest, achievement, or recipe.") end
end

-- state, optional, for a page with a list of its own (a Darkmoon Deck's cards): names = { [group key] = its heading }, order = { [group key] = function (row) its place }, and all = { [group key] = true } to show every row.
-- A lone group stands open until it is closed. A container opens into its own sources, which are asked for at the first click: the rows alone when they are of one kind, else a group for each kind.
local DEEPEST = 6
function J.SourceLines(groups, state, redraw)
	local out = {}
	state.open, state.all, state.boxes = state.open or {}, state.all or {}, state.boxes or {}
	local function click(change)
		return function ()
			PlaySound("igMainMenuOptionCheckBoxOn")
			change()
			redraw()
		end
	end
	local add -- (groups, depth, path)
	local function rowLine(r, depth, path)
		local line = {}
		for k, v in pairs(r) do line[k] = v end
		line.depth = depth
		if r.box then line.detail = J.NonEmpty(r.plain) end
		table.insert(out, line)
		local box = r.box
		if not box or box.lost or depth >= DEEPEST then return end
		local key = path .. "/" .. box.item
		local open = state.open[key] or false
		line.fold = open
		line.click = click(function ()
			state.open[key] = not open
			if open or state.boxes[box.item] then return end
			J.LoadSourcesNear("I", box.item, function (list)
				state.boxes[box.item] = list or {}
				redraw()
			end)
		end)
		if not open then return end
		local list = state.boxes[box.item]
		if not list then
			table.insert(out, { depth = depth + 1, text = "|cff9d9d9dLoading...|r" })
		elseif #list == 0 then
			table.insert(out, { depth = depth + 1, text = "|cff9d9d9dNo known source|r" })
		else
			add(J.GroupSources(list, "I", box.item), depth + 1, key)
		end
	end
	local function rowsOf(g, depth, key)
		local by = depth <= 1 and state.order and state.order[key]
		if by then table.sort(g.rows, function (a, b) return by(a) < by(b) end) end
		local n = #g.rows
		local shown = (state.all[key] or n <= FIRST + 1) and n or FIRST
		for i = 1, shown do rowLine(g.rows[i], depth, key) end
		if shown < n then table.insert(out, { depth = depth, more = true, text = "Show all " .. J.Number(n), click = click(function () state.all[key] = true end) }) end
		if g.last then rowLine(g.last, depth, key) end
	end
	function add(list, depth, path)
		local folds = 0
		for _, g in ipairs(list) do if not g.loose then folds = folds + 1 end end
		for _, g in ipairs(list) do
			local key = path .. g.key
			if g.loose then
				table.insert(out, { depth = depth, loose = true, text = g.name, detail = g.detail, icon = g.icon })
			elseif depth > 0 and folds == 1 and not g.unit then
				rowsOf(g, depth, key)
			else
				local open = state.open[key]
				if open == nil then open = folds == 1 end
				local n = #g.rows
				table.insert(out, { depth = depth, head = true, text = depth == 0 and state.names and state.names[g.key] or g.name, icon = g.icon, side = n == 0 and "" or J.Number(n) .. (g.unit and " " .. g.unit .. (n == 1 and "" or "s") or ""), fold = open, click = click(function () state.open[key] = not open end) })
				if open then rowsOf(g, depth + 1, key) end
			end
		end
	end
	add(groups, 0, "")
	-- A link to each faction and standing the sources ask for, over the groups.
	local linked, at = {}, 0
	for _, g in ipairs(groups) do
		for _, r in ipairs(g.rows) do
			local s = r.source
			local key = s and s.standing and s.standing .. "*" .. (s.standingRank or 0)
			local link = key and not linked[key] and J.ReputationLink and J.ReputationLink(s.standing, s.standingRank)
			if link then
				linked[key], at = true, at + 1
				link.depth, link.loose = 0, true
				table.insert(out, at, link)
			end
		end
	end
	return out
end

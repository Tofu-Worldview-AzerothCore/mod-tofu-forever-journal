-- Tofu Worldview fork: the points on an instance's map besides its bosses, rares, and ways in: who gives or takes quests, vendors, chests, and what quests want killed. The server lists them (INSP, src/JournalTofuInstancePlaces.cpp); TofuInstanceMap.lua draws them.

local J = Journal

local KINDS = { q = "quest", v = "vendor", c = "chest" } -- the server's letters; locked doors (d) aren't shown (Chris, 2026-12-28)

-- kind "target": a quest mob with a name of its own (creature, quests = by ID, titles = the names of those on no instance's list); "mob": one of many.
-- { { kind, name, x, y, z, chance in ten-thousandths, repairs, boss = whether it holds a boss's loot, starts, ends = quests by ID, npc = "C<creature>" or "G<object>" of a quest giver, key, picking = what opens it } }
local function build(rows)
	local list, quests, locks, mobs, titles = {}, {}, {}, {}, {}
	for _, r in ipairs(rows) do
		if r[1] == "Q" then
			local mine = { starts = {}, ends = {} }
			for id in tostring(r[4]):gmatch("%d+") do mine.starts[tonumber(id)] = true end
			for id in tostring(r[5]):gmatch("%d+") do mine.ends[tonumber(id)] = true end
			quests[r[2] .. r[3]] = mine
		elseif r[1] == "M" then
			local wanted = {}
			for id in tostring(r[5]):gmatch("%d+") do wanted[tonumber(id)] = true end
			mobs[r[2]] = { kind = r[3] == 1 and "target" or "mob", creature = r[2], name = J.Unescape(tostring(r[4])), quests = wanted }
		elseif r[1] == "N" then
			titles[r[2]] = J.Unescape(tostring(r[3]))
		elseif r[1] == "L" then
			locks[r[2]] = { key = r[3] ~= 0 and J.NonEmpty(J.Unescape(tostring(r[5]))) or nil, picking = r[4] > 0 and r[4] or nil }
		end
	end
	for _, r in ipairs(rows) do
		local kind = r[1] == "P" and KINDS[r[2]]
		if kind then
			local p = { kind = kind, difficulties = r[5], x = r[6], y = r[7], z = r[8], chance = r[9] * 10, from = r[10], till = r[11], name = J.Unescape(tostring(r[13])) }
			local mine, lock = quests[r[3] .. r[4]], locks[r[4]]
			if kind == "quest" then p.starts, p.ends, p.npc = mine and mine.starts or {}, mine and mine.ends or {}, r[3] .. r[4] end
			if kind == "vendor" then p.repairs = r[12] % 2 == 1 end
			if kind == "chest" then
				p.boss = r[12] % 2 == 1
				if lock then p.key, p.picking = lock.key, lock.picking end
			end
			table.insert(list, p)
		elseif r[1] == "W" and mobs[r[2]] then
			local m = mobs[r[2]]
			table.insert(list, { kind = m.kind, creature = m.creature, name = m.name, quests = m.quests, titles = titles, difficulties = r[3], x = r[4], y = r[5], z = r[6], chance = r[7] * 10, from = r[8], till = r[9] })
		end
	end
	return list
end

local kept = {}
J.On("CACHE_RESET", function () kept = {} end)

-- inst: an instance, or { id = the number of a place outside of some (INSTANCE_OUTSIDE) }, for which variant is left out. mobs: quest mobs too. done(list), those of a difficulty that are there at the player's stage; nil when the server doesn't answer.
function J.LoadInstancePoints(inst, variant, done, mobs)
	local function pick(all)
		local list, d, stage = {}, (not variant or variant.id >= 100) and 0 or variant.difficulty, J.state or 18
		for _, p in ipairs(all) do
			if (mobs or not p.creature) and bit.band(p.difficulties, 2 ^ d) ~= 0 and stage >= p.from and stage < p.till then table.insert(list, p) end
		end
		return list
	end
	if kept[inst.id] then return done(pick(kept[inst.id])) end
	J.Fetch("INSP" .. inst.id, "INSP", { tostring(inst.id) }, function (result) return result.rows end, function (rows)
		if rows then kept[inst.id] = build(rows) end
		done(rows and pick(kept[inst.id]))
	end)
end

-- done(list): the quest mobs with a name of their own, inside in the mode and outside of the door, by name: { creature, name, quests = by ID, outside = the number of the place outside, or nil, places = their points }. Only the inside's while the place outside has no answer.
function J.LoadQuestTargets(inst, variant, done)
	local found = {}
	local function take(points, outside)
		local byCreature = {}
		for _, p in ipairs(points or {}) do
			if p.kind == "target" then
				local t = byCreature[p.creature]
				if not t then
					t = { creature = p.creature, name = p.name, quests = p.quests, titles = p.titles, outside = outside, places = {} }
					byCreature[p.creature] = t
					table.insert(found, t)
				end
				table.insert(t.places, p)
			end
		end
	end
	local function finish()
		table.sort(found, function (a, b)
			if a.name ~= b.name then return a.name < b.name end
			return not a.outside and b.outside ~= nil
		end)
		done(found)
	end
	J.LoadInstancePoints(inst, variant, function (inside)
		take(inside)
		local place = J.INSTANCE_OUTSIDE[inst.map]
		if not place then return finish() end
		J.LoadInstancePoints({ id = place }, nil, function (points)
			take(points, place)
			finish()
		end, true)
	end, true)
end

-----------------------------------------
-- hovers

local START, ENDS = "|TInterface\\GossipFrame\\AvailableQuestIcon:14|t", "|TInterface\\GossipFrame\\ActiveQuestIcon:14|t"
local MANY = { quest = "Quest givers", vendor = "Vendors", chest = "Chests", target = "Quest mobs", mob = "Quest mobs" }
local MOST = 12 -- lines of a pin that stands for several

local function questLines(p, names)
	local ids, others = {}, 0
	local starts, ends, titles = p.starts or {}, p.ends or {}, p.titles or {}
	for _, list in ipairs({ starts, ends, p.quests or {} }) do for id in pairs(list) do ids[id] = true end end
	local lines = {}
	for id in pairs(ids) do
		local name = names[id] or titles[id]
		if name then
			table.insert(lines, { name, (starts[id] and START .. (ends[id] and ENDS or "") .. " " or ends[id] and ENDS .. " " or "") .. name })
		else
			others = others + 1
		end
	end
	table.sort(lines, function (a, b) return a[1] < b[1] end)
	for _, line in ipairs(lines) do GameTooltip:AddLine(line[2], 1, 1, 1) end
	if others > 0 then GameTooltip:AddLine(others .. (#lines > 0 and " more" or "") .. (others == 1 and " quest" or " quests") .. " not on the Quests tab", 0.6, 0.6, 0.6) end
end

local function opens(p)
	if p.key and p.picking then return "Opens with " .. p.key .. ", or lockpicking " .. p.picking end
	return p.key and "Opens with " .. p.key or p.picking and "Lockpicking " .. p.picking or nil
end

-- Fills GameTooltip for the points of one pin; names: { [quest] = its name }.
function J.InstancePointTip(points, names)
	local p = points[1]
	if #points == 1 then
		GameTooltip:SetText(p.name)
		if p.kind == "quest" then questLines(p, names) end
		if p.quests then
			GameTooltip:AddLine("Killed for:", 1, 0.82, 0)
			questLines(p, names)
		end
		if p.kind == "vendor" then GameTooltip:AddLine(p.repairs and "Vendor, repairs gear" or "Vendor", 1, 1, 1) end
		if p.kind == "chest" then
			GameTooltip:AddLine(p.boss and "Holds a boss's loot" or "Chest", 1, 1, 1)
			if opens(p) then GameTooltip:AddLine(opens(p), 1, 1, 1) end
		end
		if p.chance < 9995 then GameTooltip:AddLine("There " .. J.Chance(p.chance) .. " of the time.", 0.75, 0.75, 1) end
	else
		GameTooltip:SetText(MANY[p.kind] .. " (" .. #points .. ")")
		local count, order = {}, {}
		for _, q in ipairs(points) do
			if not count[q.name] then table.insert(order, q.name) end
			count[q.name] = (count[q.name] or 0) + 1
		end
		for i, name in ipairs(order) do
			if i > MOST then GameTooltip:AddLine("and " .. #order - MOST .. " more", 0.6, 0.6, 0.6) break end
			GameTooltip:AddLine(name .. (count[name] > 1 and " x" .. count[name] or ""), 1, 1, 1)
		end
		GameTooltip:AddLine("Zoom in to tell them apart.", 0.6, 0.6, 0.6)
	end
	if p.kind == "quest" then GameTooltip:AddLine("Click for the quests in here.", 0.5, 1, 0.5) end
end

-- Tofu: what each mount is good for (claude/cj/collections.md, Mounts by function, and Best Mounts): its speeds and abilities from the catalog, the one function it is filed under, and the page of the best ones that Collections.lua draws.
--
--   J.ParseRide(text)                 the catalog's "<ground>-<flight>-<swim>-<abilities>" as { ground, flight, swim, abilities }, or nil
--   J.MountFunction(e)                "flying", "ground", "swimming", or "vanity": what it is most used for
--   J.MOUNT_FUNCTIONS                 { { key, name, icon, tip } }, in the order shown
--   J.RideSpeed(e, way, riding, fast) the percent it adds "ground", "flight", or "swim"; riding: the rider's skill, nil for the most it can do; fast: the rider knows a mount that always flies at +310%
--   J.BestMounts(entries, spec)       the page's cards: { { key, name, sections = { { key, name, icon, speed, list, have, total } } } }. entries: what the view, the Filter, and the search let through, collected ones first by name. spec: riding and fast as above

local J = Journal
local band = bit.band
local ICONS = "Interface\\Icons\\"

-- RideAbility in src/JournalCollections.cpp.
local ABILITY = { WATER_WALK = 0x01, PARACHUTE = 0x02, SLOW_FALL = 0x04, PASSENGERS = 0x08, VENDORS = 0x10, SCALES_GROUND = 0x20, SCALES_FLIGHT = 0x40, NEEDS_310 = 0x80 }

function J.ParseRide(text)
	local ground, flight, swim, abilities = tostring(text or ""):match("^(%d+)%-(%d+)%-(%d+)%-(%d+)$")
	if not ground then return nil end
	return { ground = tonumber(ground), flight = tonumber(flight), swim = tonumber(swim), abilities = tonumber(abilities) }
end

J.MOUNT_FUNCTIONS = {
	{ key = "flying", name = "Flying", icon = "Ability_Mount_Gryphon_01", tip = "Mounts that fly, whatever else they can do." },
	{ key = "ground", name = "Ground", icon = "Ability_Mount_RidingHorse", tip = "Mounts that are best on land." },
	{ key = "swimming", name = "Swimming", icon = "Ability_Hunter_Pet_Turtle", tip = "Mounts that swim at least as fast as they run." },
	{ key = "vanity", name = "Vanity", icon = "INV_Misc_Toy_10", tip = "Mounts too slow to be of use, kept for their looks." },
}

local SLOW_GROUND, SLOW_FLIGHT = 30, 60 -- as fast as this or slower is for the looks
local LAND = { [401633] = true } -- Bestowed Trawling Mammoth swims as fast as it runs, and is a land animal all the same (Chris, 2026-12-28)

function J.MountFunction(e)
	local r = e.ride
	if not r then return band(e.flags or 0, J.ENTRY.FLYING) ~= 0 and "flying" or "ground" end
	if r.flight > 0 then return r.flight <= SLOW_FLIGHT and "vanity" or "flying" end
	if r.swim > 0 and r.swim >= r.ground and not LAND[e.id] then return "swimming" end
	return r.ground <= SLOW_GROUND and "vanity" or "ground"
end

-- As the core's spell_gen_mount and mod-retail-pets' flyers go by the riding skill.
function J.RideSpeed(e, way, riding, fast)
	local r = e.ride
	if not r then return 0 end
	local speed = r[way]
	if not riding or speed == 0 then return speed end
	if way == "ground" and band(r.abilities, ABILITY.SCALES_GROUND) ~= 0 then
		return riding < 75 and 0 or riding < 150 and math.min(speed, 60) or speed
	elseif way == "flight" and band(r.abilities, ABILITY.SCALES_FLIGHT) ~= 0 then
		if riding < 225 then return 0 elseif riding < 300 then return math.min(speed, 150) end
		return not fast and band(r.abilities, ABILITY.NEEDS_310) ~= 0 and math.min(speed, 280) or speed
	end
	return speed
end

-- Whether it makes the ones with NEEDS_310 fly at +310% too: one that flies so by its own spell.
function J.AlwaysFastest(e)
	return e.ride ~= nil and e.ride.flight >= 310 and band(e.ride.abilities, ABILITY.SCALES_FLIGHT) == 0
end

local CARDS = {
	{ key = "speeds", name = "Fastest Speeds", sections = {
		{ key = "ground", name = "Ground", icon = "Ability_Mount_RidingHorse", way = "ground" },
		{ key = "flight", name = "Flying", icon = "Ability_Mount_Gryphon_01", way = "flight" },
		{ key = "swim", name = "Swimming", icon = "Ability_Hunter_Pet_Turtle", way = "swim" },
	} },
	{ key = "abilities", name = "Special Abilities", sections = {
		{ key = "water", name = "Water Walking", icon = "Spell_Frost_WindWalkOn", any = { ABILITY.WATER_WALK } },
		{ key = "parachute", name = "Parachute", icon = "Ability_Mount_RocketMount", any = { ABILITY.PARACHUTE } },
		{ key = "slowfall", name = "Slow Fall", icon = "Spell_Magic_FeatherFall", any = { ABILITY.SLOW_FALL } },
		{ key = "passengers", name = "Passengers and Vendors", icon = "Ability_Mount_Mammoth_Brown", any = { ABILITY.PASSENGERS, ABILITY.VENDORS } },
	} },
}

function J.BestMounts(entries, spec)
	local cards = {}
	for _, c in ipairs(CARDS) do
		local card = { key = c.key, name = c.name, sections = {} }
		for _, s in ipairs(c.sections) do
			local out = { key = s.key, name = s.name, icon = ICONS .. s.icon, list = {}, have = 0, total = 0 }
			if s.way then
				-- The fastest of what is let through, and every one that is as fast.
				for _, e in ipairs(entries) do
					local speed = J.RideSpeed(e, s.way, spec.riding, spec.fast)
					if speed > 0 and speed > (out.speed or 0) then out.speed, out.list = speed, {} end
					if speed > 0 and speed == out.speed then table.insert(out.list, e) end
				end
			else
				local top, at = {}, {}
				for i, e in ipairs(entries) do
					local has = false
					for _, bit in ipairs(s.any) do has = has or e.ride ~= nil and band(e.ride.abilities, bit) ~= 0 end
					if has then
						table.insert(out.list, e)
						top[e], at[e] = 0, i
						for _, way in ipairs({ "ground", "flight", "swim" }) do top[e] = math.max(top[e], J.RideSpeed(e, way, spec.riding, spec.fast)) end
					end
				end
				table.sort(out.list, function (a, b)
					if a.mine ~= b.mine then return a.mine end
					if top[a] ~= top[b] then return top[a] > top[b] end
					return at[a] < at[b]
				end)
			end
			for _, e in ipairs(out.list) do
				if e.mine then out.have = out.have + 1 end
				if e.mine or band(e.flags or 0, J.ENTRY.UNOBTAINABLE) == 0 then out.total = out.total + 1 end
			end
			table.insert(card.sections, out)
		end
		table.insert(cards, card)
	end
	return cards
end

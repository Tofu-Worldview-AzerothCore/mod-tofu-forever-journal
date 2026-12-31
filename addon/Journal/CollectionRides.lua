-- Tofu: what each mount is good for (claude/cj/collections.md, Mounts by function and by best): its speeds and abilities from the catalog, the one function it is filed under, and the best ones, for the order by best (J.BestTree in CollectionTree.lua).
--
--   J.ParseRide(text)                 the catalog's "<ground>-<flight>-<swim>-<abilities>-<scales>" as { ground, flight, swim, abilities, scales }, or nil
--   J.MountFunction(e)                "flying", "ground", "swimming", "shapeshift", "vanity" (too slow to be of use), or "temporary": what it is most used for
--   J.MOUNT_FUNCTIONS                 { { key, name, icon, tip, parts } }, in the order shown. parts: { { key, name, icon, tip, one } }, the functions listed together under this one, each as a whole instead of by source; one: what a single mount of it is called
--   J.MountFunctionName(e)            "Flying mount", "Shapeshift": what a mount's page calls it
--   J.RideSpeed(e, way, riding, fast) the percent it adds "ground", "flight", or "swim"; riding: the rider's skill, nil for the most it can do; fast: the rider knows a mount that always flies at +310%
--   J.BestMounts(entries, spec)       the folders of the order by best: { { key, name, icon, sections = { { key, name, icon, speed, list, have, total } } } }. entries: what the view, the Filter, and the search let through, collected ones first by name. The cards are Fastest Speeds, Special Abilities, and No Riding Skill Needed; a mount can be in several. spec: riding and fast as above, and abilities = { { bit, icon, name } }, a section each, as the server lists them (mod_forever_journal_tofu_mount_ability)

local J = Journal
local band = bit.band
local ICONS = "Interface\\Icons\\"

-- RideScale in src/JournalCollections.cpp.
local SCALES_GROUND, SCALES_FLIGHT, NEEDS_310, NEEDS_NO_SKILL = 0x1, 0x2, 0x4, 0x8

function J.ParseRide(text)
	local ground, flight, swim, abilities, scales = tostring(text or ""):match("^(%d+)%-(%d+)%-(%d+)%-(%d+)%-(%d+)$")
	if not ground then return nil end
	return { ground = tonumber(ground), flight = tonumber(flight), swim = tonumber(swim), abilities = tonumber(abilities), scales = tonumber(scales) }
end

J.MOUNT_FUNCTIONS = {
	{ key = "flying", name = "Flying", icon = "Ability_Mount_Gryphon_01", tip = "Mounts that fly, whatever else they can do." },
	{ key = "ground", name = "Ground", icon = "Ability_Mount_RidingHorse", tip = "Mounts that are best on land." },
	{ key = "swimming", name = "Swimming", icon = "Ability_Hunter_Pet_Turtle", tip = "Mounts that swim at least as fast as they run." },
	{ key = "vanity", name = "Vanity", icon = "INV_Misc_Toy_10", tip = "Mounts for the fun of it: the ones you turn into, and the ones too slow to be of use.", parts = {
		{ key = "shapeshift", name = "Shapeshifts", icon = "Ability_Druid_TravelForm", tip = "You turn into these instead of riding them. The forms of druids and shamans are among them.", one = "Shapeshift" },
		{ key = "vanity", name = "Slow Mounts", icon = "INV_Misc_Toy_10", tip = "Mounts too slow to be of use, kept for their looks.", one = "Vanity mount" },
	} },
	{ key = "temporary", name = "Temporary", icon = "INV_Misc_PocketWatch_01", tip = "Mounts that are an item for some days and are never learned." },
}

local SLOW_GROUND, SLOW_FLIGHT = 30, 60 -- as fast as this or slower is for the looks
local LAND = { [401633] = true } -- Bestowed Trawling Mammoth swims as fast as it runs, and is a land animal all the same (Chris, 2026-12-28)

function J.MountFunction(e)
	if e.temporary then return "temporary" end
	if e.shapeshift then return "shapeshift" end
	local r = e.ride
	if not r then return band(e.flags or 0, J.ENTRY.FLYING) ~= 0 and "flying" or "ground" end
	if r.flight > 0 then return r.flight <= SLOW_FLIGHT and "vanity" or "flying" end
	if r.swim > 0 and r.swim >= r.ground and not LAND[e.id] then return "swimming" end
	return r.ground <= SLOW_GROUND and "vanity" or "ground"
end

function J.MountFunctionName(e)
	local key = J.MountFunction(e)
	for _, f in ipairs(J.MOUNT_FUNCTIONS) do
		for _, p in ipairs(f.parts or {}) do if p.key == key then return p.one end end
		if not f.parts and f.key == key then return f.name .. " mount" end
	end
end

-- As the core's spell_gen_mount and mod-retail-pets' flyers go by the riding skill.
function J.RideSpeed(e, way, riding, fast)
	local r = e.ride
	if not r then return 0 end
	local speed = r[way]
	if not riding or speed == 0 then return speed end
	if way == "ground" and band(r.scales, SCALES_GROUND) ~= 0 then
		return riding < 75 and 0 or riding < 150 and math.min(speed, 60) or speed
	elseif way == "flight" and band(r.scales, SCALES_FLIGHT) ~= 0 then
		if riding < 225 then return 0 elseif riding < 300 then return math.min(speed, 150) end
		return not fast and band(r.scales, NEEDS_310) ~= 0 and math.min(speed, 280) or speed
	end
	return speed
end

-- Whether it makes the ones with NEEDS_310 fly at +310% too: one that flies so by its own spell.
function J.AlwaysFastest(e)
	return e.ride ~= nil and e.ride.flight >= 310 and band(e.ride.scales, SCALES_FLIGHT) == 0
end

local SPEEDS = {
	{ key = "ground", name = "Ground", icon = "Ability_Mount_RidingHorse", way = "ground" },
	{ key = "flight", name = "Flying", icon = "Ability_Mount_Gryphon_01", way = "flight" },
	{ key = "swim", name = "Swimming", icon = "Ability_Hunter_Pet_Turtle", way = "swim" },
}

-- What any character can learn, without Apprentice Riding.
local function anyone(e) return band(e.ride.scales, NEEDS_NO_SKILL) ~= 0 end
local NO_SKILL = {
	{ key = "land", name = "On Land", icon = "Ability_Mount_RidingHorse", test = function (e) return anyone(e) and (e.ride.ground > 0 or e.ride.swim == 0) end },
	{ key = "water", name = "In the Water", icon = "Ability_Hunter_Pet_Turtle", test = function (e) return anyone(e) and e.ride.swim > 0 end },
}

function J.BestMounts(all, spec)
	local cards, entries = {}, {}
	for _, e in ipairs(all) do if not e.temporary and not e.form then table.insert(entries, e) end end -- what is gone in some days is nobody's best, and a form is no mount
	local abilities = {}
	for _, a in ipairs(spec.abilities or {}) do table.insert(abilities, { key = "a" .. a.bit, name = a.name, icon = a.icon, test = function (e) return band(e.ride.abilities, a.bit) ~= 0 end }) end
	local wanted = { { key = "speeds", name = "Fastest Speeds", icon = "Ability_Rogue_Sprint", sections = SPEEDS } }
	if #abilities > 0 then table.insert(wanted, { key = "abilities", name = "Special Abilities", icon = "INV_Misc_Orb_02", sections = abilities }) end
	table.insert(wanted, { key = "noskill", name = "No Riding Skill Needed", icon = "INV_Misc_Book_09", sections = NO_SKILL })
	for _, c in ipairs(wanted) do
		local card = { key = c.key, name = c.name, icon = c.icon, sections = {} }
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
					if e.ride and s.test(e) then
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

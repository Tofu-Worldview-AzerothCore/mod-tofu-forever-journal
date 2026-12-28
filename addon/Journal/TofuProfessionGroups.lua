--[[ mod-forever-journal, Tofu Worldview fork: how the Professions tab sorts a profession's recipes into groups (Chris, 2026-12-27; claude/cj/professions.md, R13). No frames: the page asks for the tree and draws it.

Every order puts a recipe in exactly one place, two levels at most, and none depends on who looks or on what is in the bags. A group is worth opening from MIN recipes on: smaller ones join Other, at both levels, by the profession's whole list, so that a filter or a search never moves a recipe. A level with one group isn't a level. The recipes are the ones TofuProfessions.lua reads from the server, with home = { theme, sub, name, group } or nil, quality or nil, and food.

Released under the MIT License. ]]

local J = Journal
local bit = bit
local G = {}
J.ProfessionGroups = G

local MIN = 4
local OTHER = "Other"

local ALCHEMY, BLACKSMITHING, COOKING, ENCHANTING, ENGINEERING, FIRST_AID, INSCRIPTION, JEWELCRAFTING, LEATHERWORKING, MINING, TAILORING, RUNEFORGING = 171, 164, 185, 333, 202, 129, 773, 755, 165, 186, 197, 776

-- Item classes and places of a kind, "i/<class>/<subclass>/<inventory type>" (KindOf in src/JournalTofuProfessions.cpp).
local WORN = { "Head", "Neck", "Shoulders", "Shirt", "Chest", "Waist", "Legs", "Feet", "Wrists", "Hands", "Rings", "Trinkets", "One-Hand", "Shield", "Ranged", "Back", "Two-Hand", nil, "Tabard", "Chest", "One-Hand", "Off-Hand", "Off-Hand", nil, "Thrown", "Ranged" }
local WORN_ORDER = {}
for i, name in ipairs({ "Head", "Neck", "Shoulders", "Back", "Chest", "Shirt", "Tabard", "Wrists", "Hands", "Waist", "Legs", "Feet", "Rings", "Trinkets", "One-Hand", "Off-Hand", "Shield", "Two-Hand", "Ranged", "Thrown" }) do WORN_ORDER[name] = i end
local ARMOR = { "Cloth Armor", "Leather Armor", "Mail Armor", "Plate Armor" }
local WEAPONS = { [0] = "Axes", "Axes", "Bows", "Guns", "Maces", "Maces", "Polearms", "Swords", "Swords", [10] = "Staves", [13] = "Fist Weapons", [15] = "Daggers", [16] = "Thrown", [18] = "Crossbows", [19] = "Wands" }
local GEMS = { [0] = "Red", "Blue", "Yellow", "Purple", "Green", "Orange", "Meta" }
local CLASSES = { "Warrior", "Paladin", "Hunter", "Rogue", "Priest", "Death Knight", "Shaman", "Mage", "Warlock", [11] = "Druid" }
local ENCHANTED = { [5] = "Chest", [8] = "Boots", [9] = "Bracers", [10] = "Gloves", [11] = "Rings", [14] = "Shields", [16] = "Cloaks" }
local FOOD = { "Stamina and Spirit", "Attack Power", "Spell Power", "Combat Ratings", "Mana", "Feasts", "Other Buffs", "No Buff" }
local RANKS = { "Apprentice (1-75)", "Journeyman (76-150)", "Expert (151-225)", "Artisan (226-300)" }

local function kindOf(r)
	local class, sub, place = r.kind:match("^i/(%d+)/(%d+)/(%d+)$")
	return tonumber(class), tonumber(sub), tonumber(place)
end

local function nameOf(r) return r.name or GetSpellInfo(r.spell) or "" end

local function wornAs(r)
	if r.kind == "e/w/1" then return "One-Hand" elseif r.kind == "e/w/2" then return "Two-Hand" end
	local class, _, place = kindOf(r)
	if class and class ~= 2 and class ~= 4 then return nil end
	return WORN[place or tonumber(r.kind:match("^e/(%d+)$")) or 0]
end

-- What a recipe makes: its group, and the part of the group.
local BY_TYPE = {
	[COOKING] = function (r) return FOOD[r.food or 0] end,
	[FIRST_AID] = function (_, class, sub) return class == 0 and sub == 7 and "Bandages" or "Anti-Venoms" end,
	[MINING] = function () return "Bars" end,
	[RUNEFORGING] = function () return "Runes" end,
	[ALCHEMY] = function (r, class, sub, place)
		if nameOf(r):find("^Transmute") then return "Transmutes" end
		if class == 0 and sub >= 1 and sub <= 3 then return ({ "Potions", "Elixirs", "Flasks" })[sub] end
		return place == 12 and "Trinkets" or "Oils and Other"
	end,
	[JEWELCRAFTING] = function (_, class, sub, place)
		if class == 3 then return "Gems", GEMS[sub] or OTHER end
		if class == 4 and (place == 2 or place == 11 or place == 12) then return "Jewelry", place == 2 and "Necklaces" or WORN[place] end
	end,
	[INSCRIPTION] = function (_, class, sub, place)
		if class == 16 then return "Glyphs", CLASSES[sub] end
		if class == 0 and sub == 4 then return "Scrolls" end
		if place == 23 then return "Off-Hands" end
		if class == 7 and sub == 1 then return "Inks" end
		if class == 7 and (sub == 14 or sub == 15) then return "Vellums" end
		return not class and "Shoulder Inscriptions" or nil
	end,
	[ENGINEERING] = function (r, class, sub, place)
		local name = nameOf(r)
		if not class then return "Tinkers" end
		if class == 4 then return (place == 0 or place == 2 or place == 12) and "Trinkets and Gadgets" or "Goggles and Armor" end
		if class == 2 or class == 6 then return "Guns and Ammunition" end
		if class == 7 and sub == 2 then return "Explosives" end
		if class == 7 and sub == 1 then return "Parts" end
		if name:find("[Ss]cope") or name:find("Crosshairs") then return "Scopes" end
		if name:find("[Ff]irework") or name:find("Cluster") or (class == 15 and sub == 3 and name:find("Rocket")) then return "Fireworks" end
		return class == 15 and (sub == 2 or sub == 5) and "Mounts and Pets" or "Trinkets and Gadgets"
	end,
	[ENCHANTING] = function (r, class)
		if r.kind == "e/w/1" then return "Weapon Enchants", "One-Hand" elseif r.kind == "e/w/2" then return "Weapon Enchants", "Two-Hand and Staff" end
		if not class then
			local on = tonumber(r.kind:match("^e/(%d+)$"))
			return on and "Armor Enchants", ENCHANTED[on] or OTHER
		end
		if class == 0 then return "Oils" end
		return (class == 7 or class == 3) and "Rods and Materials" or nil
	end,
}

-- The three that make armor and weapons.
local function gearType(r, class, sub, place)
	if not class then return "Enhancements" end
	if class == 4 then
		if place == 16 then return "Cloaks" end
		if place == 4 or (place == 20 and sub == 0) then return "Shirts and Dresses" end
		if place == 14 then return "Shields" end
		return ARMOR[sub], WORN[place]
	end
	if class == 2 then return "Weapons", WEAPONS[sub] or OTHER end
	if class == 1 or class == 11 then return r.skill == LEATHERWORKING and "Bags and Quivers" or "Bags" end
	if class == 0 and (sub == 6 or r.skill == BLACKSMITHING) then return "Enhancements" end
	return class == 7 and "Materials" or nil
end

-- The headings by source, in the order they are listed; the keys are the server's themes (Homes::Theme, and 32 for a trainer).
local THEMES = { [0x20] = { 1, "Trainer" }, [0x1] = { 2, "Vendor" }, [0x2000] = { 3, "Reputation" }, [0x2] = { 4, "Drop" }, [0x4] = { 5, "Quest" }, [0x8] = { 7, "Achievement" }, [0x4000] = { 8, "PvP" }, [0x100] = { 9, "World Events" }, [0x40] = { 10, "Container" }, [0x80] = { 11, "Fishing" } }
local RECIPE_AUTO, RECIPE_DISCOVERY = 0x4, 0x8

local function sourceOf(r)
	local theme = r.home and THEMES[r.home.theme]
	if theme then return theme[2], r.home.name ~= "-" and r.home.name or nil, theme[1] end
	if bit.band(r.flags, RECIPE_AUTO) ~= 0 then return "Trainer", nil, 1 end
	if bit.band(r.flags, RECIPE_DISCOVERY) ~= 0 then return "Discovery", nil, 6 end
end

G.ORDERS = {
	{ key = "type", name = "By type", tip = "What each recipe makes.", path = function (r) return (BY_TYPE[r.skill] or gearType)(r, kindOf(r)) end },
	{ key = "source", name = "By source", tip = "Where each recipe comes from. One with several sources is under its main one.", path = sourceOf },
	{ key = "expansion", name = "By expansion", tip = "Which part of the game each recipe is from, by its skill and materials.", keepSmall = true, path = function (r)
		local rank = math.min(4, math.max(1, math.ceil(r.learnAt / 75)))
		return (J.EXPANSIONS[(r.expansion or 0) + 1] or J.EXPANSIONS[1]).name, (r.expansion or 0) == 0 and RANKS[rank] or nil, r.expansion or 0, rank
	end },
	{ key = "slot", name = "By slot", tip = "Where what it makes is worn.", path = function (r) local slot = wornAs(r) return slot or "Not Worn", nil, slot and WORN_ORDER[slot] or 99 end },
	{ key = "rarity", name = "By rarity", tip = "The quality of what it makes, the best first.", keepSmall = true, path = function (r)
		local rarity = J.RARITIES[r.quality or -1]
		return rarity and rarity.name or "Enchants", nil, rarity and rarity.order or 99
	end },
}

-----------------------------------------
-- the tree

-- Adds up one level: { name, rank, list } by name, in the order they come.
local function gather(list, at)
	local out, byName = {}, {}
	for _, r in ipairs(list) do
		local name, rank = at(r)
		name = name or OTHER
		local g = byName[name]
		if not g then
			g = { name = name, rank = name ~= OTHER and rank or nil, list = {} }
			byName[name] = g
			table.insert(out, g)
		end
		table.insert(g.list, r)
	end
	return out, byName
end

-- Small groups into Other, then the order: by rank where the order has one, else the largest first; Other last. A lone group is no level: nil.
local function settle(groups, byName, keepSmall)
	local out, other, small = {}, byName[OTHER], 0
	for _, g in ipairs(groups) do if g ~= other and #g.list < MIN then small = small + 1 end end
	-- One small group alone keeps its name: Other would say less.
	local fold = not keepSmall and (other or small > 1)
	for _, g in ipairs(groups) do
		if g ~= other and #g.list < MIN and fold then
			other = other or { name = OTHER, list = {} }
			for _, r in ipairs(g.list) do table.insert(other.list, r) end
		elseif g ~= other then
			table.insert(out, g)
		end
	end
	table.sort(out, function (a, b)
		if a.rank ~= b.rank then return (a.rank or 98) < (b.rank or 98) end
		if #a.list ~= #b.list and not a.rank then return #a.list > #b.list end
		return a.name < b.name
	end)
	if other then table.insert(out, other) end
	return #out > 1 and out or nil
end

function G.Order(key)
	for _, o in ipairs(G.ORDERS) do if o.key == key then return o end end
	return G.ORDERS[1]
end

-- The professions an order doesn't divide, for the arrow before their recipes are here. After that the tree says it.
local WHOLE = {
	type = { [MINING] = true, [RUNEFORGING] = true }, source = { [RUNEFORGING] = true }, expansion = { [RUNEFORGING] = true },
	slot = { [MINING] = true, [COOKING] = true, [FIRST_AID] = true }, rarity = { [COOKING] = true, [FIRST_AID] = true, [RUNEFORGING] = true },
}
function G.Opens(skill, key) return not WHOLE[G.Order(key).key][skill] end

-- The orders the Organize button offers for a profession: by slot only where something is worn.
function G.OrdersFor(skill)
	local out = {}
	for _, o in ipairs(G.ORDERS) do if o.key ~= "slot" or not WHOLE.slot[skill] then table.insert(out, o) end end
	return out
end

-- The icon, its coords, and the color of a group: core's for a rarity, an expansion, and a class; nil for the profession's own icon.
function G.Look(name)
	for quality, r in pairs(J.RARITIES) do
		if r.name == name then
			local red, green, blue = J.QualityColor(quality)
			return r.icon, nil, { r = red, g = green, b = blue }
		end
	end
	for _, x in ipairs(J.EXPANSIONS) do if x.name == name then return x.icon end end
	return J.NameIcon(name)
end

-- The groups of a profession's whole list: { key, name, list, kids = the same or nil }, or nil when it doesn't open. at: recipe -> { group key, part key or nil }.
function G.Tree(list, key)
	local order = G.Order(key)
	local path = {}
	for _, r in ipairs(list) do
		local group, part, rank, partRank = order.path(r)
		path[r] = { group, part, rank, partRank }
	end
	local groups, byName = gather(list, function (r) return path[r][1], path[r][3] end)
	local tree = settle(groups, byName, order.keepSmall)
	local at = {}
	for _, g in ipairs(tree or {}) do
		g.key = g.name
		if g.name ~= OTHER then
			local parts, partOf = gather(g.list, function (r) return path[r][2], path[r][4] end)
			g.kids = settle(parts, partOf, order.keepSmall)
		end
		for _, r in ipairs(g.list) do at[r] = { g.key } end
		for _, kid in ipairs(g.kids or {}) do
			kid.key = g.name .. "/" .. kid.name
			for _, r in ipairs(kid.list) do at[r][2] = kid.key end
		end
	end
	return tree, at
end

-- The Filter button's two categories that are orders too, as J.Filters.Choices takes them. What has no rarity or isn't armor has a choice of its own.
function G.Rarities()
	local out = {}
	for quality = 5, 1, -1 do table.insert(out, { "quality" .. quality, J.RARITIES[quality].name, function (r) return r.quality == quality end }) end
	table.insert(out, { "qualityNone", "Enchants", function (r) return r.quality == nil end })
	return out
end

function G.Expansions()
	local out = {}
	for i, x in ipairs(J.EXPANSIONS) do table.insert(out, { "expansion" .. i, x.name, function (r) return (r.expansion or 0) == i - 1 end }) end
	return out
end

local ARMOR_SLOTS = { "Head", "Shoulders", "Back", "Chest", "Wrists", "Hands", "Waist", "Legs", "Feet" }
local IS_ARMOR = {}
for _, name in ipairs(ARMOR_SLOTS) do IS_ARMOR[name] = true end
function G.Slots()
	local out = {}
	for _, name in ipairs(ARMOR_SLOTS) do table.insert(out, { "slot" .. name, name, function (r) return wornAs(r) == name end }) end
	table.insert(out, { "slotNone", "Everything else", function (r) return not IS_ARMOR[wornAs(r) or ""] end })
	return out
end

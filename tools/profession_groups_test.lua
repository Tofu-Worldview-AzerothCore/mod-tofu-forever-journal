-- The groups of the Professions tab (addon/Journal/TofuProfessionGroups.lua): every recipe in exactly one place, small groups folded, a lone group no level. From the repo root: lua tools/profession_groups_test.lua
local dir = arg and arg[1] or "addon/Journal"
Journal = Journal or {}
Journal.EXPANSIONS = { { name = "Classic" }, { name = "The Burning Crusade" }, { name = "Wrath of the Lich King" } }
Journal.RARITIES = {}
for q, name in pairs({ [0] = "Poor", "Common", "Uncommon", "Rare", "Epic", "Legendary" }) do Journal.RARITIES[q] = { name = name, order = 7 - q } end
bit = bit or { band = function (a, b)
	local r, p = 0, 1
	while a > 0 and b > 0 do
		if a % 2 == 1 and b % 2 == 1 then r = r + p end
		a, b, p = math.floor(a / 2), math.floor(b / 2), p * 2
	end
	return r
end }
GetSpellInfo = GetSpellInfo or function () end
local f = assert(io.open(dir .. "/TofuProfessionGroups.lua"))
assert((loadstring or load)(f:read("*a")))()
f:close()
local G = Journal.ProfessionGroups

local failed = 0
local function check(what, ok) if not ok then failed = failed + 1 end print((ok and "ok   " or "FAIL ") .. what) end

local id = 0
local function recipes(list, n, skill, kind, more)
	for _ = 1, n do
		id = id + 1
		local r = { skill = skill, spell = id, kind = kind, name = "Recipe " .. id, flags = 0, food = 0, expansion = 0, learnAt = 1 }
		for k, v in pairs(more or {}) do r[k] = v end
		table.insert(list, r)
	end
	return list
end
local function shape(tree)
	local out = {}
	for _, g in ipairs(tree or {}) do
		local kids = {}
		for _, k in ipairs(g.kids or {}) do table.insert(kids, k.name .. " " .. #k.list) end
		table.insert(out, g.name .. " " .. #g.list .. (#kids > 0 and " (" .. table.concat(kids, ", ") .. ")" or ""))
	end
	return table.concat(out, "; ")
end
local function is(what, list, key, wanted)
	local tree, at = G.Tree(list, key)
	local got, n = shape(tree), 0
	for _, g in ipairs(tree or {}) do n = n + #g.list end
	check(what .. (got == wanted and "" or ": " .. got), got == wanted)
	check(what .. ": every recipe once", not tree or n == #list)
	for _, r in ipairs(tree and list or {}) do if not at[r] then check(what .. ": a recipe without a place", false) return end end
end

local smith = recipes({}, 6, 164, "i/4/4/5")
recipes(smith, 5, 164, "i/4/4/1") recipes(smith, 1, 164, "i/4/4/3") recipes(smith, 2, 164, "i/4/4/6")
recipes(smith, 8, 164, "i/2/7/13") recipes(smith, 2, 164, "i/13/0/0") recipes(smith, 1, 164, "i/15/0/0")
is("armor by slot inside its material, small slots in Other", smith, "type", "Plate Armor 14 (Chest 6, Head 5, Other 3); Weapons 8; Other 3")
is("by slot in the order of the body", smith, "slot", "Head 5; Chest 6; One-Hand 8; Other 6")

local enchants = recipes({}, 5, 333, "e/9") recipes(enchants, 4, 333, "e/16") recipes(enchants, 4, 333, "e/w/1") recipes(enchants, 4, 333, "e/w/2")
is("enchants by what they go on", enchants, "type", "Armor Enchants 9 (Bracers 5, Cloaks 4); Weapon Enchants 8 (One-Hand 4, Two-Hand and Staff 4)")
is("one group is no level", recipes({}, 26, 186, "i/7/7/0"), "type", "")
local dishes = recipes({}, 5, 185, "i/0/5/0", { food = 1 }) recipes(dishes, 2, 185, "i/0/5/0", { food = 6 })
is("one small group keeps its name", dishes, "type", "Stamina and Spirit 5; Feasts 2")

local from = recipes({}, 5, 171, "i/0/1/0", { home = { theme = 0x2, sub = 1, name = "Raids" } })
recipes(from, 4, 171, "i/0/1/0", { home = { theme = 0x2, sub = 6, name = "World Drops" } })
recipes(from, 4, 171, "i/0/1/0", { home = { theme = 0x20, sub = 0, name = "-" } }) recipes(from, 1, 171, "i/0/1/0", { flags = 0x4 })
recipes(from, 4, 171, "i/0/1/0", { flags = 0x8 })
is("by source, with what comes with the skill under Trainer", from, "source", "Trainer 5; Drop 9 (Raids 5, World Drops 4); Discovery 4")

local ages = recipes({}, 2, 171, "i/0/1/0") recipes(ages, 3, 171, "i/0/1/0", { learnAt = 280 }) recipes(ages, 1, 171, "i/0/1/0", { learnAt = 350, expansion = 1 })
is("by expansion, Classic by rank", ages, "expansion", "Classic 5 (Apprentice (1-75) 2, Artisan (226-300) 3); The Burning Crusade 1")
local fine = recipes({}, 2, 164, "i/2/7/13", { quality = 4 }) recipes(fine, 1, 164, "i/2/7/13", { quality = 2 }) recipes(fine, 1, 164, "x")
is("by rarity, the best first", fine, "rarity", "Epic 2; Uncommon 1; Enchants 1")
local passes = 0
for _, c in ipairs(G.Slots()) do for _, r in ipairs(smith) do if c[1] == "slotHead" and c[3](r) then passes = passes + 1 end end end
check("the slot filter", passes == 5)
print(failed == 0 and "all passed" or failed .. " failed")
if failed > 0 then error("failed") end

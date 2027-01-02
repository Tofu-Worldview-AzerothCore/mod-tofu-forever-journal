-- The sidebar of the Collections pages (CollectionTree.lua) and their kinds (CollectionTypes.lua): every category the generated SQL writes is on its page, each entry is counted in one place of each order, a group of one category gives way to it, and the Filter knows every kind. Run: lua tools/collection_tree_test.lua addon/Journal (Lua 5.1 or later; the core doc's Testing section has the runner).
local dir = arg and arg[1] or "addon/Journal"
bit = bit or { band = function (a, b)
	local out, p = 0, 1
	while a > 0 and b > 0 do
		if a % 2 == 1 and b % 2 == 1 then out = out + p end
		a, b, p = math.floor(a / 2), math.floor(b / 2), p * 2
	end
	return out
end }
JournalCharDB = {}
local progression, rides = true, false
local list = {}
Journal = {
	HELLO_PROGRESSION = 1, Has = function () return progression end,
	KINDS = { mounts = { name = "Mounts" }, pets = { name = "Pets" }, toys = { name = "Toys" }, consumables = { name = "Consumables" }, appearance = { name = "Wardrobe" }, curiosities = { name = "Curiosities" }, fish = { name = "Treasures" } },
	SOURCE = { { bit = 0x2000, name = "Reputation" }, { bit = 1, name = "Vendor" }, { bit = 2, name = "Drop" }, { bit = 8, name = "Achievement" }, { bit = 0x100, name = "World Event" } },
	HasRides = function () return rides end, ENTRY = { FLYING = 4, UNOBTAINABLE = 16 },
	QualityColor = function () return 1, 1, 1 end, NameIcon = function () end, ItemIcon = function () return "icon" end,
	EachListed = function (_, _, fn) for _, e in ipairs(list) do fn(e, e.mine) end end,
}
GetCategoryInfo = function (id) local c = ({ [95] = { "Player vs. Player", -1 }, [14801] = { "Alterac Valley", 95 } })[id] if c then return c[1], c[2] end end
local J = Journal
StaticPopupDialogs = {}
for _, name in ipairs({ "Parts", "CoreFilter", "CoreFacets" }) do assert(loadfile(dir .. "/" .. name .. ".lua"))() end
assert(loadfile(dir .. "/CollectionTypes.lua"))()
assert(loadfile(dir .. "/CollectionRides.lua"))()
assert(loadfile(dir .. "/CollectionTree.lua"))()

local errors = 0
local function check(what, ok) if not ok then errors = errors + 1 print("ERROR " .. what) end end

-- The SQL's keys, and no id used twice on a page.
local letters = { M = "mounts", P = "pets", T = "toys", K = "consumables", A = "appearance", U = "curiosities", F = "fish" }
local keys, used = {}, {}
for kind, groups in pairs(J.COLLECTION_TYPES) do
	keys[kind], used[kind] = {}, {}
	local function add(c, key)
		check(kind .. ": category " .. key .. " twice", not keys[kind][key])
		check(kind .. ": " .. key .. " has no name or icon", type(c[2]) == "string" and type(c[3]) == "string")
		keys[kind][key] = c[4] and "group" or "leaf"
	end
	for _, g in ipairs(groups) do
		add(g, g[1])
		for _, c in ipairs(g[4] or {}) do add(c, c[1]) end
	end
end
local rows, moved = 0, {}
-- The items of Curiosities and Treasures (tools/item_pages.tsv): on no other page, so a row of Toys or Consumables for one files nothing.
for line in io.lines(dir .. "/../../data/sql/db-world/updates/mod_forever_journal_tofu_collections_2026_12_26_01.sql") do
	local item, letter, key = line:match("^%((%d+), '([UFA])', '([%w%-]+)', '")
	if item then
		-- A fish that can be held is on Treasures and on Wardrobe, with one slot (Chris, 2027-01-01).
		check("item " .. item .. " is on two pages", not moved[item] or moved[item] == "F" and letter == "A" and key == "held-fish" or moved[item] == "A" and letter == "F")
		moved[item] = letter
		check(letters[letter] .. ": item " .. item .. " is filed under " .. key .. ", which is not a category of the page", keys[letters[letter]][key] == "leaf")
		used[letters[letter]][key] = true
	end
end
check("no rows read from the item pages' SQL", moved["4984"] and moved["6292"])
for line in io.lines(dir .. "/../../data/sql/db-world/updates/mod_forever_journal_tofu_collections_2026_12_26_00.sql") do
	local letter, id, key = line:match("^%('(%u)', (%d+), '([%w%-]+)'%)")
	if letter and (letter == "M" or letter == "P" or not moved[id]) then
		rows = rows + 1
		if keys[letters[letter]][key] ~= "leaf" and not used[letters[letter]][key] then check(letters[letter] .. ": the SQL files under " .. key .. ", which is not a category of the page", false) end
		used[letters[letter]][key] = true
	end
end
check("no rows read from the SQL", rows > 4000)
for kind, all in pairs(keys) do
	for key, what in pairs(all) do if what == "leaf" and key ~= "other" and not used[kind][key] then check(kind .. ": nothing is filed under " .. key, false) end end
end

-- Two vendors' mounts, one faction of each of two expansions, one drop, one achievement two deep, one with no source, and one whose heading the server didn't name.
list = {
	{ id = 1, category = "wolf", home = "1-1", quality = 3, era = 0, mine = true }, { id = 2, category = "cat", home = "1-4", quality = 4, era = 8 }, { id = 3, category = "-", home = "0-0", quality = 1, era = 0 },
	{ id = 4, category = "drake", home = "8192-1015", quality = 4, era = 8, mine = true }, { id = 5, category = "nonsense", home = "8192-1119", quality = 4, era = 13 }, { id = 6, home = "2-1", quality = 3, era = 12 },
	{ id = 7, home = "8-14801", quality = 4, era = 0 }, { id = 8, home = "256-3", quality = 2, era = 0 },
}
local catalog = { headings = { list = {} } }
for _, h in ipairs({ { 1, 1, 0, "City Mounts" }, { 1, 4, 0, "Other Vendors" }, { 2, 1, 0, "Raids" }, { 0x2000, 1015, 8, "Netherwing" }, { 0x2000, 1119, 13, "The Sons of Hodir" } }) do
	local heading = { theme = h[1], sub = h[2], group = h[3], name = h[4] }
	table.insert(catalog.headings.list, heading)
	catalog.headings[h[1] .. "-" .. h[2]] = heading
end
local function names(tree)
	local out = {}
	for _, r in ipairs(tree) do table.insert(out, r.name .. " " .. r.done .. "/" .. r.total .. (r.children and " (" .. names(r.children) .. ")" or "")) end
	return table.concat(out, "; ")
end
local function is(order, wanted) local got = names((J.CollectionTree("mounts", order, catalog))) check("order " .. order .. ": " .. got, got == wanted) end
_G.ITEM_QUALITY4_DESC, _G.ITEM_QUALITY3_DESC, _G.ITEM_QUALITY2_DESC, _G.ITEM_QUALITY1_DESC = "Epic", "Rare", "Uncommon", "Common"
is("S", "Reputation 1/2 (Netherwing 1/1; The Sons of Hodir 0/1); Vendor 1/2 (City Mounts 1/1; Other Vendors 0/1); Drop 0/1; Achievement 0/1; World Event 0/1; No Known Source 0/1")
is("R", "Epic 1/4 (Reputation 1/2; Vendor 0/1; Achievement 0/1); Rare 1/2 (Vendor 1/1; Drop 0/1); Uncommon 0/1; Common 0/1")
is("E", "Classic 1/3 (Vendor 1/1; Achievement 0/1; World Event 0/1); The Burning Crusade 1/3 (Reputation 1/1; Vendor 0/1; Drop 0/1); Wrath of the Lich King 0/1; No Known Source 0/1")
for _, order in ipairs({ "S", "R", "E" }) do
	local _, ids = J.CollectionTree("mounts", order, catalog)
	local inOne = 0
	for id, row in pairs(ids) do
		local n = 0
		for _, e in ipairs(list) do if J.InCategory("mounts", id, e) then n = n + 1 end end
		check(id .. " lists " .. n .. ", its row counts " .. row.total, n == row.total)
		inOne = inOne + n
	end
	check("each entry once in the order " .. order, inOne == #list)
	for _, e in ipairs(list) do check("the home of entry " .. e.id .. " by " .. order, ids[J.CategoryHome("mounts", order, e)]) end
end
-- Two expansions with two factions each: the factions stand under them.
for i, f in ipairs({ 1031, 1090 }) do
	table.insert(list, { id = 20 + i, home = "8192-" .. f, quality = 4, era = 8 })
	table.insert(catalog.headings.list, { theme = 0x2000, sub = f, group = i == 1 and 8 or 13, name = "Faction " .. f })
end
check("factions by expansion", names({ (J.CollectionTree("mounts", "S", catalog))[1] }) == "Reputation 1/4 (The Burning Crusade 1/2 (Netherwing 1/1; Faction 1031 0/1); Wrath of the Lich King 0/2 (The Sons of Hodir 0/1; Faction 1090 0/1))")
check("a row's text", J.HomeText(catalog, list[1]) == "Vendor: City Mounts" and J.HomeText(catalog, list[7]) == "Achievement: Player vs. Player" and J.HomeText(catalog, list[8]) == "World Event" and J.HomeText(catalog, list[3]) == "")
-- A server without themes: the first of its sources.
list = { { id = 30, sources = 3, quality = 1, era = 0 }, { id = 31, sources = 0, quality = 1, era = 0 } }
is("S", "Vendor 0/1; No Known Source 0/1")
-- The Filter's kinds.
for kind, groups in pairs(J.COLLECTION_TYPES) do
	check(kind .. ": a filter for each kind", #J.FilterOf(kind) == #groups)
	for _, g in ipairs(groups) do for _, c in ipairs(g[4] or { g }) do check(kind .. ": " .. c[1] .. " has a kind", J.TypeOf(kind, { category = c[1] }) == g[1]) end end
	check(kind .. ": no category is Miscellaneous", J.TypeOf(kind, {}) == "other" and J.TypeOf(kind, { category = "nonsense" }) == "other")
end
check("the default order", J.CollectionOrder("mounts") == "S")
J.CollectionChoice("mounts").order = "E"
check("the picked order", J.CollectionOrder("mounts") == "E" and J.CollectionOrder("pets") == "S")
progression = false
check("by expansion on a server without progression", J.CollectionOrder("mounts") == "S")
J.CollectionChoice("pets").order = "T"
check("the old order by type", J.CollectionOrder("pets") == "S")
-- By function: what each mount is most used for, by its speeds; the flags stand in without them.
for _, c in ipairs({ { "100-280-0-0-0", "flying" }, { "130-310-280-1-0", "flying" }, { "100-60-0-2-0", "vanity" }, { "0-60-0-0-0", "vanity" }, { "30-310-280-0-0", "flying" }, { "100-0-0-1-0", "ground" }, { "60-0-150-0-0", "swimming" }, { "100-0-100-0-0", "swimming" }, { "130-0-100-0-0", "ground" },
	{ "30-0-100-0-0", "swimming" }, { "100-0-30-0-0", "ground" }, { "30-0-0-0-0", "vanity" }, { "0-0-0-0-0", "vanity" }, { "0-0-60-0-0", "swimming" }, { "60-0-0-0-0", "ground" } }) do
	check(c[1] .. " is " .. c[2], J.MountFunction({ id = 1, ride = J.ParseRide(c[1]) }) == c[2])
end
check("the mammoth that swims", J.MountFunction({ id = 401633, ride = J.ParseRide("100-0-100-0-0") }) == "ground")
check("without speeds", J.MountFunction({ flags = 4 }) == "flying" and J.MountFunction({ flags = 0 }) == "ground" and J.ParseRide(nil) == nil and J.ParseRide("-") == nil)
J.CollectionChoice("mounts").order, J.CollectionChoice("pets").order = "F", "F"
check("by function without speeds", J.CollectionOrder("mounts") == "S" and #J.CollectionOrders("mounts") == 2)
rides = true
check("by function", J.CollectionOrder("mounts") == "F" and J.CollectionOrder("pets") == "S" and J.CollectionOrders("mounts")[2].key == "F" and #J.CollectionOrders("pets") == 2)
list = {
	{ id = 1, home = "1-1", ride = J.ParseRide("100-0-0-0-0"), mine = true }, { id = 2, home = "2-1", ride = J.ParseRide("60-0-0-0-0") }, { id = 3, home = "2-1", ride = J.ParseRide("100-280-0-0-0") },
	{ id = 4, home = "0-0", ride = J.ParseRide("30-0-100-0-0") }, { id = 5, home = "8-14801", ride = J.ParseRide("0-0-0-0-0"), mine = true },
}
is("F", "Flying 0/1; Ground 1/2 (Vendor 1/1; Drop 0/1); Swimming 0/1; Vanity 1/1")
-- What you turn into, a form among it, is listed apart from what is slow, and neither by source.
table.insert(list, { id = 6, home = "2-1", shapeshift = true, ride = J.ParseRide("100-280-0-0-0"), mine = true })
table.insert(list, { id = 7, home = "4-3", shapeshift = true, form = true, ride = J.ParseRide("0-0-0-0-0") })
is("F", "Flying 0/1; Ground 1/2 (Vendor 1/1; Drop 0/1); Swimming 0/1; Vanity 2/3 (Shapeshifts 1/2; Slow Mounts 1/1)")
check("what they are called", J.MountFunctionName(list[6]) == "Shapeshift" and J.MountFunctionName(list[5]) == "Vanity mount" and J.MountFunctionName(list[3]) == "Flying mount")
check("a form is nobody's best", #J.BestMounts({ list[7] }, { abilities = {} })[1].sections[1].list == 0 and #J.BestMounts({ list[6] }, { abilities = {} })[1].sections[1].list == 1)
for _, e in ipairs(list) do check("the home of " .. e.id .. " by function", select(2, J.CollectionTree("mounts", "F", catalog))[J.CategoryHome("mounts", "F", e)]) end
-- The best ones: ties, a rider's skill, and who has an ability.
local function best(spec, ...)
	local out, entries = {}, {}
	for i, t in ipairs({ ... }) do entries[i] = { id = i, mine = t[2] or false, flags = 0, ride = J.ParseRide(t[1]) } end
	spec.abilities = spec.abilities or { { bit = 1, name = "Water", icon = "a" }, { bit = 2, name = "Parachute", icon = "b" }, { bit = 4, name = "Slow", icon = "c" }, { bit = 8, name = "Passengers", icon = "d" } }
	for _, card in ipairs(J.BestMounts(entries, spec)) do if (card.key == "noskill") == (spec.noskill or false) then for _, s in ipairs(card.sections) do
		local ids = {}
		for _, e in ipairs(s.list) do table.insert(ids, e.id) end
		table.insert(out, (s.speed or "") .. ":" .. table.concat(ids, ","))
	end end end
	return table.concat(out, " ")
end
local function bestIs(what, got, wanted) check(what .. ": " .. got, got == wanted) end
bestIs("ties", best({}, { "130-0-0-0-0", true }, { "100-280-0-0-0" }, { "130-310-280-1-0" }, { "60-0-280-0-0" }), "130:1,3 310:3 280:3,4 :3 : : :")
bestIs("nothing", best({}), ": : : : : : :")
local broom, steed = { "100-280-0-0-3" }, { "100-310-0-0-7" }
bestIs("riding 75", best({ riding = 75 }, broom, { "100-0-0-0-0" }), "100:2 : : : : : :")
bestIs("riding 150", best({ riding = 150 }, broom, { "100-0-0-0-0" }), "100:1,2 : : : : : :")
bestIs("riding 225", best({ riding = 225 }, broom, steed, { "60-150-0-0-0" }), "100:1,2 150:1,2,3 : : : : :")
bestIs("riding 300", best({ riding = 300 }, broom, steed), "100:1,2 280:1,2 : : : : :")
bestIs("riding 300 with a mount of 310", best({ riding = 300, fast = true }, broom, steed), "100:1,2 310:2 : : : : :")
bestIs("abilities, collected first and then the fastest", best({}, { "60-0-30-1-0" }, { "130-0-100-1-0" }, { "100-0-0-1-0", true }, { "100-280-0-2-0" }, { "100-0-0-4-0" }, { "100-0-0-8-0" }, { "100-0-0-8-0" }), "130:2 280:4 100:2 :3,2,1 :4 :5 :6,7")
bestIs("a new ability is a section", best({ abilities = { { bit = 2 ^ 30, name = "Fire Trail", icon = "e" } } }, { "60-0-0-1073741824-0" }), "60:1 : : :1")
bestIs("no abilities, no card", best({ abilities = {} }, { "60-0-0-1-0" }), "60:1 : :")
bestIs("no riding skill: on land, in the water, in both, and a flag of a scaling mount apart", best({ noskill = true }, { "30-0-0-0-8" }, { "30-0-100-0-8", true }, { "0-0-0-0-8" }, { "0-0-60-0-8" }, { "60-0-0-0-0" }, { "100-0-150-0-1" }, { "30-0-30-1-0" }), ":2,1,3 :2,4")
bestIs("no riding skill, none", best({ noskill = true }, { "100-0-100-0-0" }), ": :")
print(errors == 0 and "collection tree test OK" or errors .. " error(s)")

-- Tofu: the sidebar of the Collections pages (Mounts, Pets, Toys, Consumables, Tabards and Shirts, Curiosities, Trophy Fish): the categories of each page, and the three ways its Organize button sorts them (claude/cj/collections.md, Categories). Which type an entry is comes with the catalog (world table mod_forever_journal_tofu_collections_category, written by tools/build_collection_categories.py); its sources and expansion from what the catalog had already. The list at the left is core's sidebar (J.CreateRail).
--
--   J.COLLECTION_ORDERS                       { { key, name, tip } }: T by type, S by source, E by expansion
--   J.CollectionOrder(kind)                   the order the character picked for a page
--   J.CollectionTree(kind, order, catalog)    the sidebar's tree for the view shown, and its rows by id; only what has entries is in it
--   J.InCategory(kind, id, entry)             whether a category (a row's id) lists an entry; "all" lists every one
--   J.CategoryHome(kind, order, entry)        the id of the first category that lists an entry
-- A group of one category gives way to it. The bars count the view, whatever the Filter hides.

local J = Journal
local band = bit.band
local ICONS = "Interface\\Icons\\"

J.COLLECTION_ORDERS = {
	{ key = "T", name = "By type", tip = "What each one is." },
	{ key = "S", name = "By source", tip = "Where each one comes from. One with several sources is listed under each of them." },
	{ key = "E", name = "By expansion", tip = "Which part of the progression opens each one on this server." },
}

local TYPES = J.COLLECTION_TYPES -- CollectionTypes.lua

local SOURCE_ICONS = {
	[0x001] = "INV_Misc_Coin_01", [0x002] = "INV_Misc_Bone_HumanSkull_01", [0x004] = "INV_Misc_Note_01", [0x008] = "Achievement_General", [0x010] = "Trade_BlackSmithing", [0x020] = "INV_Misc_Book_09", [0x040] = "INV_Box_02",
	[0x080] = "Trade_Fishing", [0x100] = "INV_Holiday_Christmas_Present_01", [0x400] = "INV_Misc_Coin_16", [0x800] = "INV_Misc_Coin_02", [0x1000] = "INV_Shirt_GuildTabard_01", [0x200] = "INV_Misc_Note_02",
}
-- By the first progression stage of each expansion (Journal::Era in JournalSources.h).
local EXPANSIONS = {
	{ "0", "Classic", ICONS .. "INV_Misc_Map_01" },
	{ "8", "The Burning Crusade", ICONS .. "Achievement_Zone_Outland_01" },
	{ "13", "Wrath of the Lich King", ICONS .. "Achievement_Zone_Northrend_01" },
}
local NO_SOURCE = { "none", "No Known Source", ICONS .. "INV_Misc_QuestionMark" }

local known = {} -- [kind] = { [category key] = true }
for kind, groups in pairs(TYPES) do
	known[kind] = {}
	for _, g in ipairs(groups) do
		if g[4] then for _, c in ipairs(g[4]) do known[kind][c[1]] = true end else known[kind][g[1]] = true end
	end
end

local function typeOf(kind, e)
	return known[kind][e.category or ""] and e.category or "other"
end

local function expansionOf(e)
	local era = e.era or 0
	return era >= 13 and "13" or era >= 8 and "8" or "0"
end

-- Runs fn(key) for each category of an order that lists the entry.
local function eachKey(kind, order, e, fn)
	if order == "T" then return fn(typeOf(kind, e)) end
	if (e.sources or 0) == 0 then return fn("none") end
	if order == "E" then return fn(expansionOf(e)) end
	for _, src in ipairs(J.SOURCE) do
		if band(e.sources, src.bit) ~= 0 then fn(tostring(src.bit)) end
	end
end

function J.InCategory(kind, id, e)
	if not id or id == "all" then return true end
	local order, wanted, found = id:sub(1, 1), id:sub(3), false
	eachKey(kind, order, e, function (key) if key == wanted then found = true end end)
	return found
end

function J.CategoryHome(kind, order, e)
	local home
	eachKey(kind, order, e, function (key) home = home or (order .. ":" .. key) end)
	return home or "all"
end

-- What the character picked, kept per page: { order, [order] = the category's id }.
function J.CollectionChoice(kind)
	JournalCharDB.collectionTree = JournalCharDB.collectionTree or {}
	JournalCharDB.collectionTree[kind] = JournalCharDB.collectionTree[kind] or {}
	return JournalCharDB.collectionTree[kind]
end

function J.CollectionOrder(kind)
	local order = J.CollectionChoice(kind).order
	return (order == "S" or order == "E" and J.Has(J.HELLO_PROGRESSION)) and order or "T"
end

local TIPS = {
	S = "One with several sources is in each of them, so these add up to more than All.",
	E = "By the progression stage that opens it here, which can be later or earlier than the item's own expansion.",
}

function J.CollectionTree(kind, order, catalog)
	local counts, all = {}, { done = 0, total = 0 }
	J.EachListed(kind, catalog, function (e, mine)
		all.done, all.total = all.done + (mine and 1 or 0), all.total + 1
		eachKey(kind, order, e, function (key)
			local c = counts[key] or { done = 0, total = 0 }
			counts[key] = c
			c.done, c.total = c.done + (mine and 1 or 0), c.total + 1
		end)
	end)
	local byId = {}
	local function leaf(key, name, icon)
		local c = counts[key]
		if not c then return nil end
		local row = { id = order .. ":" .. key, name = name, icon = icon, done = c.done, total = c.total, tip = TIPS[order] }
		byId[row.id] = row
		return row
	end
	local tree = { { id = "all", name = "All " .. J.KINDS[kind].name, icon = ICONS .. "INV_Misc_Book_11", done = all.done, total = all.total } }
	byId.all = tree[1]
	if order == "T" then
		for _, g in ipairs(TYPES[kind]) do
			if g[4] then
				local row = { id = "T:" .. g[1], name = g[2], icon = ICONS .. g[3], done = 0, total = 0, children = {} }
				for _, c in ipairs(g[4]) do
					local child = leaf(c[1], c[2], ICONS .. c[3])
					if child then
						row.done, row.total = row.done + child.done, row.total + child.total
						table.insert(row.children, child)
					end
				end
				if #row.children == 1 then table.insert(tree, row.children[1]) elseif #row.children > 1 then table.insert(tree, row) end
			else
				table.insert(tree, leaf(g[1], g[2], ICONS .. g[3]))
			end
		end
	else
		if order == "S" then
			for _, src in ipairs(J.SOURCE) do table.insert(tree, leaf(tostring(src.bit), src.name, ICONS .. SOURCE_ICONS[src.bit])) end
		else
			for _, x in ipairs(EXPANSIONS) do table.insert(tree, leaf(x[1], x[2], x[3])) end
		end
		table.insert(tree, leaf(NO_SOURCE[1], NO_SOURCE[2], NO_SOURCE[3]))
	end
	return tree, byId
end

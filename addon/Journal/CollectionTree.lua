-- Tofu: the sidebar of the Collections pages: the ways the Organize button of Mounts and Pets sorts them, and the orders of the item pages (claude/cj/collections.md, Categories), and what kind of thing each entry is, for the Filter. Every entry is in one place of each order. Where it stands by source, its main theme, comes with the catalog (JournalTofuHomes.h on the server), and so do the names of the headings; its kind is a key of CollectionTypes.lua. The list at the left is core's sidebar (J.CreateRail).
--
--   J.COLLECTION_ORDERS                       { { key, name, tip } }: S by source, F by function and B by best (mounts alone; CollectionRides.lua), R by rarity, E by expansion
--   J.CollectionOrders(kind)                  the ones a page offers
--   J.CollectionOrder(kind)                   the order the character picked for a page
--   J.CollectionTree(kind, order, catalog)    the sidebar's tree for the view shown, its rows by id, and the count of them all; only what has entries is in it. No row lists the whole page (Chris, 2026-12-28)
--   J.FirstCategory(tree)                    the row a page opens on when none was picked
--   J.InCategory(kind, id, entry)             whether a category (a row's id) lists an entry; no id lists every one, "pinned" the player's favorites
--   J.IsPinned(kind, id), J.TogglePin(kind, id)   the player's favorites, in the row Favorites, for the whole account; event COLLECTION_PINS (kind). "Pin" is the old word, which the saved variables and ids keep. Mounts and Pets take only what is collected (J.FAVORITE_KINDS, J.CanFavorite)
--   J.CollectionOrdersOf(kind, catalog)       the item pages' orders for core's organizer (TofuCabinet.lua): by effect, then the three above; catalog() gives the page's
--   J.CategoryHome(kind, order, entry)        the id of the category that lists an entry
--   J.HomeText(catalog, entry)                "PvP: Honor", what an entry's row says under its name
-- A heading with one category under it gives way to it and keeps its own name. The bars count the view, whatever the Filter hides.

local J = Journal
local band = bit.band
local ICONS = "Interface\\Icons\\"

J.COLLECTION_ORDERS = {
	{ key = "S", name = "By source", tip = "What each one is about: a holiday, a raid, a profession. Each is in one place; its page lists every way to get it." },
	{ key = "F", name = "By function", tip = "What each mount is most used for: flying, riding, swimming, or its looks. Then by source." },
	{ key = "B", name = "By best", tip = "The fastest mounts on the ground, in the air, and in the water, the ones with a special ability, and the ones any character can learn without riding skill. A mount can be in several of these. On your character, the best it has; on the other views, the best there are." },
	{ key = "R", name = "By rarity", tip = "The color of its name, then by source." },
	{ key = "E", name = "By expansion", tip = "Which part of the progression opens each one on this server, then by source." },
}

-- By source bit (J.SOURCE), and by "<bit>-<subcategory>" where a subcategory has an icon of its own (the subcategories: JournalTofuHomes.h).
local SOURCE_ICONS = {
	[0x001] = "INV_Misc_Coin_01", [0x002] = "INV_Misc_Bone_HumanSkull_01", [0x004] = "INV_Misc_Note_01", [0x008] = "Achievement_General", [0x010] = "Trade_BlackSmithing", [0x020] = "INV_Misc_Book_09", [0x040] = "INV_Box_02",
	[0x080] = "Trade_Fishing", [0x100] = "INV_Holiday_Christmas_Present_01", [0x200] = "INV_Misc_Note_02", [0x400] = "INV_Misc_Coin_16", [0x800] = "INV_Misc_Coin_02", [0x1000] = "INV_Shirt_GuildTabard_01",
	[0x2000] = "Achievement_Reputation_01", [0x4000] = "INV_BannerPVP_01", [0x8000] = "INV_Hammer_23",
}
local SUB_ICONS = { ["1-1"] = "Ability_Mount_RidingHorse", ["1-2"] = "Achievement_Reputation_ArgentChampion", ["4-3"] = "INV_Misc_Book_11" }
local VENDOR, QUEST, ACHIEVEMENT, TRAINER, CONTAINER, REPUTATION = 0x1, 0x4, 0x8, 0x20, 0x40, 0x2000

-----------------------------------------
-- where an entry stands

-- The achievement category at the top of the client's tree, and its name.
local tops = {}
local function topCategory(id)
	if not tops[id] then
		local top, title = id, nil
		for _ = 1, 5 do
			local ok, name, parent = pcall(GetCategoryInfo, top)
			if not ok or not name then break end
			title = name
			if not parent or parent <= 0 then break end
			top = parent
		end
		tops[id] = { title and top or 0, title or "Other" }
	end
	return tops[id][1], tops[id][2]
end

-- The theme (a source bit, 0 for none) and the subcategory of an entry. A server without themes says only which sources it has: the first of J.SOURCE is taken.
local function homeOf(e)
	if not e.homeTheme then
		local theme, sub = (e.home or ""):match("^(%d+)%-(%d+)$")
		theme, sub = tonumber(theme), tonumber(sub)
		if not theme then
			theme, sub = 0, 0
			for _, src in ipairs(J.SOURCE) do
				if band(e.sources or 0, src.bit) ~= 0 then theme = src.bit == TRAINER and QUEST or src.bit break end
			end
		end
		if theme == ACHIEVEMENT and sub > 0 then sub = topCategory(sub) end
		e.homeTheme, e.homeSub = theme, sub
	end
	return e.homeTheme, e.homeSub
end

-- The functions of mounts that are listed as a whole, not by source.
local WHOLE = {}
for _, f in ipairs(J.MOUNT_FUNCTIONS) do for _, p in ipairs(f.parts or {}) do WHOLE[p.key] = true end end

-- The id of the one category of an order that lists the entry; nil by best, where it can be in several or in none (J.BestTree).
local function idOf(order, e)
	if order == "B" then return nil end
	local theme, sub = homeOf(e)
	if order == "R" then return "R:" .. (e.quality or 1) .. "-" .. theme end
	if order == "F" then
		local f = J.MountFunction(e)
		return WHOLE[f] and "F:" .. f or "F:" .. f .. "-" .. theme
	end
	if theme == 0 then return order .. ":none" end
	if order == "E" then return "E:" .. J.ExpansionStage(e.era) .. "-" .. theme end
	return "S:" .. theme .. "-" .. sub
end

-- Kept for the account, not the character.
function J.IsPinned(kind, id)
	local pins = JournalDB and JournalDB.pins and JournalDB.pins[kind]
	return pins ~= nil and pins[id] == true
end

function J.TogglePin(kind, id)
	JournalDB.pins = JournalDB.pins or {}
	JournalDB.pins[kind] = JournalDB.pins[kind] or {}
	JournalDB.pins[kind][id] = not JournalDB.pins[kind][id] or nil
	J.Fire("COLLECTION_PINS", kind)
end

-- Not the star of J.FAVORITES: on Critters a star marks what has been met.
J.PINNED = { name = "Favorites", icon = ICONS .. "INV_Misc_Note_01", tip = "Your favorites, on any character. Each is in its own category too." }

-- The favorites of Mounts and Pets (Chris, 2026-12-31): the same record, only for what is collected, and shown on Character, Mounts & Companions too (TofuCompanions.lua).
J.FAVORITE_KINDS = { mounts = true, pets = true }
J.FAVORITES = { name = "Favorites", icon = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_1", tip = "Your favorites, on any character. Each is in its own category too, and those a character has learned are on its Mounts & Companions page." }

-- Whether an entry can become a favorite: this character has learned it, or another of the account has.
function J.CanFavorite(kind, e)
	return e ~= nil and not e.temporary and J.OwnedIn(kind, e, "E") and true or false
end

function J.InCategory(kind, id, e)
	if id == "pinned" then return J.IsPinned(kind, e.id) end
	return not id or idOf(id:sub(1, 1), e) == id
end

function J.CategoryHome(kind, order, e)
	return idOf(order, e)
end

local function sourceOf(bit)
	for _, src in ipairs(J.SOURCE) do if src.bit == bit then return src end end
end

-- The faction of an entry that is listed under a reputation, or nil.
function J.HomeFaction(e)
	local theme, sub = homeOf(e)
	if theme == REPUTATION and sub > 0 then return sub end
end

function J.HomeText(catalog, e)
	local theme, sub = homeOf(e)
	local src = sourceOf(theme)
	if not src then return "" end
	local name = theme == ACHIEVEMENT and sub > 0 and select(2, topCategory(sub)) or catalog and catalog.headings[theme .. "-" .. sub] and catalog.headings[theme .. "-" .. sub].name
	return name and src.name .. ": " .. name or src.name
end

-----------------------------------------
-- the orders

-- What the character picked, kept per page: { order, [order] = the category's id }.
function J.CollectionChoice(kind)
	JournalCharDB.collectionTree = JournalCharDB.collectionTree or {}
	JournalCharDB.collectionTree[kind] = JournalCharDB.collectionTree[kind] or {}
	return JournalCharDB.collectionTree[kind]
end

-- By expansion only on a server that sends progression, by function and by best only for mounts whose speeds the server sends.
local function offered(kind, order)
	if order == "E" then return J.Has(J.HELLO_PROGRESSION) end
	if order == "F" or order == "B" then return kind == "mounts" and J.HasRides() end
	return order == "S" or order == "R"
end

function J.CollectionOrders(kind)
	local out = {}
	for _, o in ipairs(J.COLLECTION_ORDERS) do if offered(kind, o.key) then table.insert(out, o) end end
	return out
end

function J.CollectionOrder(kind)
	local order = J.CollectionChoice(kind).order
	return offered(kind, order) and order or "S"
end

function J.FirstCategory(tree)
	for _, row in ipairs(tree) do
		if row.children then return J.FirstCategory(row.children) end
		if row.id ~= "pinned" then return row end
	end
end

-- The sidebar of the order by best: a folder for each card of J.BestMounts and a category for each of its sections that has a mount, whose list the page shows as it is. Pins and what the counts count are J.CollectionTree's.
function J.BestTree(kind, catalog, cards)
	local _, plain, all = J.CollectionTree(kind, "S", catalog)
	local tree, byId = {}, {}
	if plain.pinned then
		byId.pinned = plain.pinned
		table.insert(tree, plain.pinned)
	end
	for _, card in ipairs(cards) do
		local folder = { id = "B:g" .. card.key, name = card.name, icon = ICONS .. card.icon, done = 0, total = 0, children = {} }
		for _, s in ipairs(card.sections) do
			if #s.list > 0 then
				local row = { id = "B:" .. card.key .. "-" .. s.key, name = s.speed and s.name .. " +" .. s.speed .. "%" or s.name, icon = s.icon, done = s.have, total = s.total, list = s.list, tip = s.speed and "Every mount that adds " .. s.speed .. "%, the most there is." or nil }
				byId[row.id] = row
				table.insert(folder.children, row)
				folder.done, folder.total = folder.done + s.have, folder.total + s.total
			end
		end
		if #folder.children > 0 then table.insert(tree, folder) end
	end
	return tree, byId, all
end

local EXPANSION_TIP = "By the progression stage that opens it here, which can be later or earlier than the item's own expansion."

function J.CollectionTree(kind, order, catalog)
	local counts, all, pins = {}, { done = 0, total = 0 }, { done = 0, total = 0 }
	local subs = {} -- [theme] = { [subcategory] = true }
	J.EachListed(kind, catalog, function (e, mine, counted)
		local id = idOf(order, e)
		local c = counts[id] or { done = 0, total = 0 }
		counts[id] = c
		for _, t in ipairs({ all, c, J.IsPinned(kind, e.id) and pins or nil }) do t.done, t.total = t.done + (mine and 1 or 0), t.total + (counted == false and 0 or 1) end
		if J.IsPinned(kind, e.id) then pins.any = true end
		local theme, sub = homeOf(e)
		subs[theme] = subs[theme] or {}
		subs[theme][sub] = true
	end)
	local byId = {}
	local tree = {}
	if pins.any then
		byId.pinned = J.Derive(J.FAVORITES, { id = "pinned", done = pins.done, total = pins.total })
		table.insert(tree, 1, byId.pinned)
	end
	local tip = order == "E" and EXPANSION_TIP or nil

	local function leaf(id, name, icon, coords, color)
		local c = counts[id]
		if not c then return nil end
		byId[id] = { id = id, name = name, icon = icon, coords = coords, color = color, done = c.done, total = c.total, tip = tip }
		return byId[id]
	end
	-- Adds a heading over its categories to a list: nothing without any, and with one of them that one alone, under the heading's name (or its own).
	local function group(into, id, name, icon, children, color, ownName)
		if #children == 0 then return end
		if #children == 1 and not children[1].children then
			local only = children[1]
			if not ownName then only.name, only.icon, only.coords, only.color = name, icon, nil, color end
			table.insert(into, only)
			return
		end
		local row = { id = id, name = name, icon = icon, color = color, done = 0, total = 0, tip = tip, children = children }
		for _, c in ipairs(children) do row.done, row.total = row.done + c.done, row.total + c.total end
		table.insert(into, row)
	end
	local function bySource(prefix)
		local children = {}
		for _, src in ipairs(J.SOURCE) do table.insert(children, leaf(prefix .. src.bit, src.name, ICONS .. SOURCE_ICONS[src.bit])) end
		return children
	end

	if order == "R" then
		for quality = 7, 0, -1 do
			local children = bySource("R:" .. quality .. "-")
			table.insert(children, leaf("R:" .. quality .. "-0", "No Known Source", ICONS .. "INV_Misc_QuestionMark"))
			local r, g, b = J.QualityColor(quality)
			group(tree, "R:g" .. quality, J.RARITIES[quality].name, J.RARITIES[quality].icon, children, { r = r, g = g, b = b })
		end
		return tree, byId, all
	end
	if order == "F" then
		for _, f in ipairs(J.MOUNT_FUNCTIONS) do
			local children = {}
			if f.parts then
				for _, p in ipairs(f.parts) do
					tip = p.tip
					table.insert(children, leaf("F:" .. p.key, p.name, ICONS .. p.icon))
				end
			else
				children = bySource("F:" .. f.key .. "-")
				table.insert(children, leaf("F:" .. f.key .. "-0", "No Known Source", ICONS .. "INV_Misc_QuestionMark"))
			end
			tip = f.tip
			group(tree, "F:g" .. f.key, f.name, ICONS .. f.icon, children)
			tip = nil
		end
		return tree, byId, all
	end
	if order == "E" then
		for _, x in ipairs(J.EXPANSIONS) do group(tree, "E:g" .. x.stage, x.name, x.icon, bySource("E:" .. x.stage .. "-")) end
		table.insert(tree, leaf("E:none", "No Known Source", ICONS .. "INV_Misc_QuestionMark"))
		return tree, byId, all
	end

	for _, src in ipairs(J.SOURCE) do
		local theme, icon = src.bit, ICONS .. SOURCE_ICONS[src.bit]
		local children, groups, left = {}, {}, {}
		for sub in pairs(subs[theme] or {}) do left[sub] = true end
		local function add(sub, name, stage)
			if not left[sub] then return end
			left[sub] = nil
			local own, coords = SUB_ICONS[theme .. "-" .. sub], nil
			if own then own = ICONS .. own elseif theme == CONTAINER and sub > 1 then own = J.ItemIcon(sub) elseif name then own, coords = J.NameIcon(name) end
			local row = leaf("S:" .. theme .. "-" .. sub, name or "Other", own, coords)
			if not row then return end
			if stage then
				groups[stage] = groups[stage] or {}
				table.insert(groups[stage], row)
			else
				table.insert(children, row)
			end
		end
		if theme == ACHIEVEMENT then
			local list = {}
			for sub in pairs(left) do table.insert(list, { sub, select(2, topCategory(sub)) }) end
			table.sort(list, function (a, b) if a[2] ~= b[2] then return a[2] < b[2] end return a[1] < b[1] end)
			for _, c in ipairs(list) do add(c[1], c[2]) end
		else
			for _, h in ipairs(catalog.headings and catalog.headings.list or {}) do
				if h.theme == theme then add(h.sub, h.name ~= "" and h.name or nil, theme == REPUTATION and h.group or nil) end
			end
		end
		-- One the server named no heading for.
		local rest = {}
		for sub in pairs(left) do table.insert(rest, sub) end
		table.sort(rest)
		for _, sub in ipairs(rest) do add(sub) end
		-- The factions stand under their expansion, unless there is only one.
		local expansions = 0
		for _, x in ipairs(J.EXPANSIONS) do if groups[x.stage] then expansions = expansions + 1 end end
		for _, x in ipairs(J.EXPANSIONS) do
			if groups[x.stage] and expansions > 1 then
				group(children, "S:" .. theme .. "-g" .. x.stage, x.name, x.icon, groups[x.stage], nil, true)
			else
				for _, row in ipairs(groups[x.stage] or {}) do table.insert(children, row) end
			end
		end
		group(tree, "S:g" .. theme, src.name, icon, children)
	end
	table.insert(tree, leaf("S:none", "No Known Source", ICONS .. "INV_Misc_QuestionMark"))
	return tree, byId, all
end

-----------------------------------------
-- the item pages' orders, for core's organizer

local THEME_ORDER = {}
for i, src in ipairs(J.SOURCE) do THEME_ORDER[src.bit] = i end
local NO_SOURCE = { id = "S:none", name = "No Known Source", icon = ICONS .. "INV_Misc_QuestionMark", order = 99 }

-- What each theme of a catalog holds: its subcategories, and the expansions its factions are of.
local function themesOf(catalog)
	if catalog.themes then return catalog.themes end
	local themes, places = {}, {}
	for i, h in ipairs(catalog.headings and catalog.headings.list or {}) do places[h.theme .. "-" .. h.sub] = i end
	for _, e in ipairs(catalog.list) do
		local theme, sub = homeOf(e)
		local t = themes[theme] or { subs = 0, stages = 0, sub = {}, stage = {} }
		themes[theme] = t
		if not t.sub[sub] then
			local h = catalog.headings and catalog.headings[theme .. "-" .. sub]
			t.subs, t.sub[sub] = t.subs + 1, { order = places[theme .. "-" .. sub] or 1000, name = theme == ACHIEVEMENT and select(2, topCategory(sub)) or h and h.name ~= "" and h.name or nil, stage = theme == REPUTATION and h and h.group or nil }
			local stage = t.sub[sub].stage
			if stage and not t.stage[stage] then t.stages, t.stage[stage] = t.stages + 1, true end
		end
	end
	catalog.themes = themes
	return themes
end

local function themeNode(e, id)
	local theme = homeOf(e)
	local src = sourceOf(theme)
	return src and { id = id or "s" .. theme, name = src.name, icon = ICONS .. SOURCE_ICONS[theme], order = THEME_ORDER[theme] } or J.Derive(NO_SOURCE, { id = id or "s0" })
end

local function sourceNodes(catalog, e)
	local theme, sub = homeOf(e)
	if theme == 0 then return { NO_SOURCE } end
	local id, t = "S:" .. theme .. "-" .. sub, themesOf(catalog)[theme]
	-- A theme with one subcategory is that one.
	if t.subs == 1 then return { themeNode(e, id) } end
	local mine = t.sub[sub]
	local own, coords = SUB_ICONS[theme .. "-" .. sub], nil
	if own then own = ICONS .. own elseif theme == CONTAINER and sub > 1 then own = J.ItemIcon(sub) elseif mine.name then own, coords = J.NameIcon(mine.name) end
	local path = { themeNode(e, "S:g" .. theme) }
	if mine.stage and t.stages > 1 then
		for _, x in ipairs(J.EXPANSIONS) do if x.stage == mine.stage then table.insert(path, { id = "S:" .. theme .. "-g" .. x.stage, name = x.name, icon = x.icon, order = x.order }) end end
	end
	table.insert(path, { id = id, name = mine.name or "Other", icon = own, coords = coords, order = mine.order })
	return path
end

local typeNodes = {} -- [kind] = { [category key] = its nodes }
-- A group's children can be groups of their own (Professions, then Cooking, then a food kind).
local function addType(into, g, path, order)
	local nodes = {}
	for i, n in ipairs(path) do nodes[i] = n end
	table.insert(nodes, { id = "T:" .. g[1], name = g[2], icon = ICONS .. g[3], order = order })
	if not g[4] then into[g[1]] = nodes return end
	for n, c in ipairs(g[4]) do addType(into, c, nodes, n) end
end
for kind, groups in pairs(J.COLLECTION_TYPES) do
	typeNodes[kind] = {}
	for i, g in ipairs(groups) do addType(typeNodes[kind], g, {}, i) end
end

local UNOBTAINABLE = { id = "U", name = "Unobtainable", icon = ICONS .. "INV_Misc_QuestionMark", order = 1000000, tip = function (tip)
	tip:AddLine("Nothing on this server gives it. It counts in no total.", 0.8, 0.8, 0.8, true)
end }
-- Every item in it is in its slot, which the row counts; no other count has it.
local REMOVED = { id = "removed", name = "Removed", icon = ICONS .. "INV_Crate_02", order = 1000001, each = true, tip = function (tip)
	tip:AddLine("No longer on this page. Each stays in its slot until you take it out. It counts in no total.", 0.8, 0.8, 0.8, true)
end }
-- An entry, or a place of them: none is collected, and nothing gives any.
local function nothingGives(e)
	for _, x in ipairs(e.slots or { e }) do
		if x.mine or bit.band(x.flags or 0, J.ENTRY.UNOBTAINABLE) == 0 then return false end
	end
	return true
end

function J.CollectionOrdersOf(kind, catalog)
	local look = kind == "appearance" or kind == "fish"
	local nodes = typeNodes[kind]
	local function theme(e) return { themeNode(e) } end
	local orders = {
		{ key = "type", name = look and "By kind" or "By effect", tip = look and "What kind of thing each one is." or "What each one does.", path = function (e) return nodes[e.category or ""] or nodes.other end },
		{ key = "source", name = J.COLLECTION_ORDERS[1].name, tip = J.COLLECTION_ORDERS[1].tip, path = function (e) return sourceNodes(catalog(), e) end },
		J.OrderBy(J.FACETS.rarity, theme),
		J.OrderBy(J.FACETS.expansion, theme),
	}
	-- What left the page has its own row in every order, on every page. What nothing gives stands in one row, last, and in no other (Chris, 2027-01-01): all of the Wardrobe's, and of Treasures the Darkmoon Decks' (Chris, 2027-01-02).
	for i, order in ipairs(orders) do
		local path = order.path
		orders[i] = J.Derive(order, { path = function (e) if e.removed then return { REMOVED } end if (kind == "appearance" or kind == "fish" and e.category == "deck") and nothingGives(e) then return { UNOBTAINABLE } end return path(e) end })
	end
	return orders
end

-----------------------------------------
-- what kind of thing an entry is: a section of the page's Filter, by the groups of CollectionTypes.lua

local groupOf = {} -- [kind] = { [category key] = its top group's key }
local function addGroup(into, g, top)
	if not g[4] then into[g[1]] = top return end
	for _, c in ipairs(g[4]) do addGroup(into, c, top) end
end
for kind, groups in pairs(J.COLLECTION_TYPES) do
	groupOf[kind] = {}
	for _, g in ipairs(groups) do addGroup(groupOf[kind], g, g[1]) end
	local types = {}
	for _, g in ipairs(groups) do table.insert(types, { "type-" .. g[1], g[2], function (e) return J.TypeOf(kind, e) == g[1] end }) end
	J.AddFilter(kind, J.Filters.Choices("Type", types))
end

function J.TypeOf(kind, e)
	return groupOf[kind][e.category or ""] or "other"
end

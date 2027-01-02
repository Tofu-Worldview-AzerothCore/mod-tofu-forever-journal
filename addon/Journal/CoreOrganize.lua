-- The Journal's core: the one Organize system. It keeps which way a page's sidebar is sorted and which row is picked, builds the sidebar's tree for it, and knows which row lists an entry. The page gives its orders; everything else is the same on every page.
--
--   J.OrderBy(facet, inner, changes)   an order: the facet's values, and under each what inner(item) says: a list of nodes, from the top. changes replaces its key, name, tip, or when. For an order without a facet on top, write { key, name, tip, path = function (item) -> list of nodes }.
--   J.CreateOrganizer(spec)            spec:
--       orders        the orders, the first one the default; one whose when() is false isn't offered
--       saved()       the page's own table in JournalCharDB; the organizer keeps organize (the order) and at (the row picked in each order) in it
--       keep(item)    whether the view has the item (all without it)
--       count(item)   its done and total
--       unit(item)    what the item is a copy of, for a page whose things can stand in several rows (a book in two zones, an item for each): a row counts each unit once, however many copies are under it; nil without it
--       filter()      a function (item) -> whether the Filter leaves anything of it, asked for once a build: a row the Filter empties leaves the sidebar, and the bars go on counting everything
--       tops          true: a top row is a page of its own, which lists everything under it; without it such a row only opens and closes
--       all           { name, icon, tip } for a first row that lists everything, or nil
--       pinned        { name, icon, tip, is(item) } for a first row ("pinned") with the player's favorites, there while it lists something; each item stays under its own row too
--   A node is a facet's (CoreFacets.lua). With staged = true it stands by the first progression stage of what is in it, and only then by its order (Chris, 2026-12-31). With each = true its row counts every item in it as done, whatever count(item) says. Its id is unique in the tree. Under a facet J.OrderBy puts the facet's value before a text id ("q4/F"); a number stays as it is, the same row in every order.
--   org.Order(), org.SetOrder(key)     the order now
--   org.Build(items)                   the tree for the sidebar (rail:Set). When the row picked is gone, the next best one is picked: the first beside it, else the first of all
--   org.Row(), org.Pick(id)            the row picked, "all", or nil
--   org.RowOf(item)                    the row that lists an item; org.PickFor(item) picks it
--   org.Lists(item)                    whether the picked row lists the item
--   org.Button(host, width)            the Organize button; onChange() after another order was picked. nil with one order: nothing to pick

local J = Journal

function J.OrderBy(facet, inner, changes)
	changes = changes or {}
	changes.path = function (item)
		local top = facet:of(item)
		if not top then return nil end
		local path = { top }
		for _, node in ipairs(inner(item)) do
			table.insert(path, type(node.id) == "number" and node or J.Derive(node, { id = top.id .. "/" .. node.id }))
		end
		return path
	end
	return J.Derive(facet, changes)
end

-- A node that is staged stands by the first progression stage of what is in it (item.stage, else item.era), and then by its order.
local function before(a, b)
	if a.staged and b.staged and a.stage ~= b.stage then return a.stage < b.stage end
	if a.order ~= b.order then return a.order < b.order end
	return a.name < b.name
end

function J.CreateOrganizer(spec)
	local org = {}
	local tops = {} -- [row] = the ID of the top row it is under, as last built
	local db = spec.saved()
	db.at = db.at or {}

	function org.Orders()
		local out = {}
		for _, o in ipairs(spec.orders) do if not o.when or o.when() then table.insert(out, o) end end
		return out
	end
	local function order()
		local all = org.Orders()
		for _, o in ipairs(all) do if o.key == db.organize then return o end end
		return all[1]
	end
	function org.Order() return order().key end
	function org.SetOrder(key) db.organize = key ~= spec.orders[1].key and key or nil end
	function org.Row() return db.at[org.Order()] end
	function org.Pick(id) db.at[org.Order()] = id end

	function org.RowOf(item)
		local path = order().path(item)
		return path and path[#path].id
	end
	function org.PickFor(item)
		local id = org.RowOf(item)
		if id then org.Pick(id) end
	end
	function org.Lists(item)
		local row = org.Row()
		if row == "pinned" and spec.pinned then return spec.pinned.is(item) end
		if row == "all" then return spec.all ~= nil end
		if spec.tops and row then
			for _, node in ipairs(order().path(item) or {}) do if node.id == row then return true end end
			return false
		end
		return row ~= nil and org.RowOf(item) == row
	end

	function org.Build(items)
		local tree, byId, leaves, pathOf = {}, {}, {}, order().path
		local passes = spec.filter and spec.filter()
		local pinned = spec.pinned and { id = "pinned", name = spec.pinned.name, icon = spec.pinned.icon, done = 0, total = 0, tip = function (tip) tip:AddLine(spec.pinned.tip, 1, 1, 1, true) end }
		for _, item in ipairs(items) do
			local path = (not spec.keep or spec.keep(item)) and pathOf(item)
			local list, done, total, shown = tree, 0, 0, false
			if path then
				done, total = spec.count(item)
				shown = not passes or passes(item)
				if pinned and spec.pinned.is(item) then pinned.done, pinned.total = pinned.done + done, pinned.total + total end
			end
			for depth, node in ipairs(path or {}) do
				local id = node.id
				local row = byId[id]
				if not row then
					row = { id = id, name = node.name, order = node.order or 0, icon = node.icon, coords = node.coords, color = node.color, note = node.note, done = 0, total = 0, era = item.era or 0, staged = node.staged, stage = item.stage or item.era or 0, children = depth < #path and {} or nil }
					local r = row
					row.tip = function (tip)
						if type(node.tip) == "function" then node.tip(tip, r) elseif node.tip then tip:AddLine(node.tip, 0.8, 0.8, 0.8, true) end
						if r.locked then tip:AddLine(J.StageLine(r.era), 1, 0.33, 0.33) end
					end
					byId[id] = row
					table.insert(list, row)
				end
				local unit = spec.unit and spec.unit(item)
				if unit then row.units = row.units or {} end
				if not unit or not row.units[unit] then
					row.done, row.total = row.done + (node.each and 1 or done), row.total + (node.each and 1 or total)
					if unit then row.units[unit] = true end
				end
				row.era = math.min(row.era, item.era or 0)
				row.stage = math.min(row.stage, item.stage or item.era or 0)
				row.shown = row.shown or shown
				list = row.children
			end
		end
		tops = {}
		local function tidy(list, top)
			for i = #list, 1, -1 do if not list[i].shown then table.remove(list, i) end end
			table.sort(list, before)
			for _, row in ipairs(list) do
				tops[row.id] = top or row.id
				if row.children then
					tidy(row.children, top or row.id)
				else
					row.locked = J.StageLocked(row.era)
					table.insert(leaves, row.id)
				end
			end
		end
		local was, picked = tops, org.Row()
		local top = picked and was[picked]
		tidy(tree)
		if spec.all and #tree > 0 then
			local all = { id = "all", name = spec.all.name, icon = spec.all.icon, done = 0, total = 0, tip = function (tip) tip:AddLine(spec.all.tip, 1, 1, 1) end }
			for _, row in ipairs(tree) do all.done, all.total = all.done + row.done, all.total + row.total end
			table.insert(tree, 1, all)
		end
		if pinned and pinned.total > 0 then table.insert(tree, 1, pinned) end
		if picked == "all" and spec.all or picked == "pinned" and pinned and pinned.total > 0 or picked and tops[picked] then return tree end
		-- One saved long ago, or asked for by its group alone, says its top row itself.
		if not top and type(picked) == "string" then top = picked:match("^[^:/]+") end
		if spec.tops then
			-- The favorites are a row the player picks, never the one a page opens on while it has one for everything.
			org.Pick(top and tops[top] and top or tree[1] and (spec.all and "all" or tree[1].id))
			return tree
		end
		local best
		for _, id in ipairs(leaves) do if not best and tops[id] == top then best = id end end
		org.Pick(best or leaves[1])
		return tree
	end

	function org.Button(host, width, onChange)
		if #spec.orders < 2 then return nil end
		return J.CreateOrganize(host, width, { orders = org.Orders, current = org.Order, pick = function (key) onChange(key) end })
	end
	return org
end

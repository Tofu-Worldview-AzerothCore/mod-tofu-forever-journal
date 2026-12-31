--[[ mod-forever-journal, Tofu Worldview fork: the Journal's one system for tables whose columns sort (Chris, 2026-12-28: a click on a column's heading, never a Sort by button; claude/cj/core/master-systems.md). It says which column a list goes by, sorts the list, and draws the headings.

  J.CreateOrder(columns, opts)
      columns: { key, name (the heading), title (the hover's first line; else name), tip, first = "down" for a column whose first click puts the highest first, value(row) = what it sorts by, nil always last }; one without value is only a heading
      opts.default   the key of the column a new list goes by; nil: in the order the page gives
      opts.get()     key, down as saved, and opts.set(key, down); without them the order lasts for the session
      opts.sorts     true: the page sorts by itself from order.Now()
  order.Now()               the column, and whether it goes down; nil for the page's own order
  order.Click(key)          that column, or the other way when it is the one already
  order.Clear()             back to the default column, or to the page's own order
  order.Sort(rows, before)  sorts rows in place; before(a, b) settles equal ones, and is the whole order without a column
  order.Hover(tip, column)  the hover of a heading

  J.CreateColumnHeads(host, order, redraw)   a strip J.COLUMN_HEAD high with the headings; the caller places it. A column also has left (px from the strip's left) or right (px from its right), width, center = true for a name in the middle, icon (in place of its name).
      heads.Draw()          shows which column is on and which way

The PvP pages draw their headings on their own scrolling page (pg:SortHeads in TofuPvp.lua) with J.CreateOrder and J.SortArrow.

Released under the MIT License. ]]

local J = Journal

J.COLUMN_HEAD = 18
local COLOR = "|cffd9c48f"

-- The arrow of the column a table goes by: up for A to Z and low to high.
J.SORT_ARROW = "Interface\\Buttons\\UI-SortArrow"
function J.SortArrow(down)
	if down then return 0, 0.5625, 1, 0 end
	return 0, 0.5625, 0, 1
end

function J.CreateOrder(columns, opts)
	opts = opts or {}
	local order, by, falling = { columns = columns }, opts.default, nil
	local function column(key)
		for _, c in ipairs(columns) do if c.key == key and (c.value or opts.sorts) then return c end end
	end
	local function firstWay(c) return c.first == "down" end
	function order.Now()
		local key, down = by, falling
		if opts.get then key, down = opts.get() end
		local c = column(key) or column(opts.default)
		if not c then return nil end
		if down == nil or c.key ~= key then down = firstWay(c) end
		return c, down
	end
	function order.Click(key)
		local c, now, down = column(key), order.Now()
		if not c then return end
		if now == c then down = not down else down = firstWay(c) end
		by, falling = key, down
		if opts.set then opts.set(key, down) end
	end
	function order.Clear()
		by, falling = opts.default, nil
		if opts.set then opts.set(nil, nil) end
	end
	function order.Sort(rows, before)
		local c, down = order.Now()
		local at = {}
		for _, r in ipairs(c and c.value and rows or {}) do
			local v = c.value(r)
			at[r] = type(v) == "string" and v:lower() or v
		end
		table.sort(rows, function (a, b)
			local x, y = at[a], at[b]
			if x ~= y then
				if x == nil then return false end
				if y == nil then return true end
				if down then return x > y end
				return x < y
			end
			return before(a, b)
		end)
		return rows
	end
	J.On("START_OVER", function () by, falling = opts.default, nil end)
	function order.Hover(tip, c)
		tip:AddLine(c.title or c.name)
		if c.tip then tip:AddLine(type(c.tip) == "function" and c.tip() or c.tip, 1, 1, 1, true) end
		if not column(c.key) then return end
		tip:AddLine(order.Now() == c and "Click to turn the order around." or "Click to sort by this column.", 0.6, 0.6, 0.6)
	end
	return order
end

function J.CreateColumnHeads(host, order, redraw)
	local strip = CreateFrame("Frame", nil, host)
	strip:SetHeight(J.COLUMN_HEAD)
	strip.heads = {}
	for i, c in ipairs(order.columns) do
		local b = CreateFrame("Button", nil, strip)
		b:SetHeight(J.COLUMN_HEAD)
		b:SetWidth(c.width or 60)
		if c.right then b:SetPoint("RIGHT", strip, "RIGHT", -c.right, 0) else b:SetPoint("LEFT", strip, "LEFT", c.left or 0, 0) end
		b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		b.arrow = b:CreateTexture(nil, "OVERLAY")
		b.arrow:SetTexture(J.SORT_ARROW)
		b.arrow:SetSize(9, 8)
		-- The arrow stands on the side the column's numbers don't line up with.
		if c.icon then
			b.icon = b:CreateTexture(nil, "ARTWORK")
			b.icon:SetTexture(c.icon)
			b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
			b.icon:SetSize(14, 14)
			b.icon:SetPoint("CENTER", b, "CENTER", 0, 0)
			b.arrow:SetPoint("LEFT", b.icon, "RIGHT", 1, 0)
		elseif c.center then
			b.text:SetPoint("CENTER", b, "CENTER", 0, 0)
			b.arrow:SetPoint("LEFT", b.text, "RIGHT", 1, 0)
		elseif c.right then
			b.text:SetPoint("RIGHT", b, "RIGHT", 0, 0)
			b.arrow:SetPoint("RIGHT", b.text, "LEFT", -2, 0)
		else
			b.text:SetPoint("LEFT", b, "LEFT", 0, 0)
			b.arrow:SetPoint("LEFT", b.text, "RIGHT", 2, 0)
		end
		if not c.icon then b.text:SetText(COLOR .. c.name .. "|r") end
		J.CreateHighlight(b)
		b.column = c
		b:SetScript("OnClick", function ()
			order.Click(c.key)
			strip.Draw()
			redraw()
		end)
		J.SetTooltip(b, function (tip) order.Hover(tip, c) end)
		strip.heads[i] = b
	end
	function strip.Draw()
		local now, down = order.Now()
		for _, b in ipairs(strip.heads) do
			J.SetShown(b.arrow, b.column == now)
			if b.column == now then b.arrow:SetTexCoord(J.SortArrow(down)) end
		end
	end
	strip.Draw()
	return strip
end

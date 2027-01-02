-- Tofu Worldview fork: the list of stats, one part for the Attributes page (TofuStats.lua) and the Pet page (TofuCharPet.lua): blue sections that fold, a row for each stat with its total and its cap, and under a stat that was clicked what it comes from. It only draws; what a stat is worth and where it comes from is the page's.

local J = Journal

J.STAT_COLUMNS = { 0, 0.44, 0.66 }
local COLUMNS = J.STAT_COLUMNS
local SOURCE_HEIGHT = 18
local GRAY = "|cff999999"
local function color(code, what) return code .. what .. "|r" end

local function text(host, font)
	local t = host:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
	t:SetJustifyH("LEFT")
	return t
end

-- content: what the list is drawn on, by the caller's own numbers. A stat is r { key } with its numbers v. o:
--   nameAt: where a stat's name begins, after its arrow; with o.pin, a check box stands before that
--   opened(), unfolded(): the stats whose sources are listed, by key, and the groups and pieces open in them
--   closed(): the sections that are folded, by name, when list.Section draws them
--   listed(key): the sources of a stat, nil while they are asked for
--   breakdown(r, v, list): the groups of its sources in order { is: { name, icon, rgb, tip }, id, lines, sorted: pieces of gear }, and amount(sum) for the words of one
--   icon(group), piece(slot, item): what a group and a worn piece look like
--   title(r), total(r, v), lit(r, v): the name, the words of the total, and whether the row is white
--   cap(r, v): anything while the stat has a cap; bar(row): makes the bar for it; showCap(bar, cap, width): fills the bar and gives its words; limit(r, v): the words of a stat without one
--   hover(row), toggled(key), redraw()
--   pin: { tip, get(key), set(key, on) }
-- list.Begin(), then list.Titles, list.Section or the page's own sections (J.CreateListCard), and list.Stat from the top down: each takes the width and the y and gives the next y. list.titles: the font strings of the headings.
function J.CreateStatList(content, o)
	local list = {}
	local titles = {}
	for i, label in ipairs({ "Stat", "Total", "Cap", o.pin and "Favorite" or nil }) do
		titles[i] = text(content, "GameFontNormalSmall")
		titles[i]:SetText(label)
	end
	local heads = J.CreatePool(function ()
		return J.CreateSectionBar(content, function (self)
			o.closed()[self.group] = not o.closed()[self.group] or nil
			o.redraw()
		end)
	end)
	local rows = J.CreatePool(function ()
		local b = CreateFrame("Button", nil, content)
		b.cells = {}
		for i = 1, 3 do b.cells[i] = text(b) end
		b.caret = b:CreateTexture(nil, "ARTWORK")
		b.caret:SetSize(J.CARET_SIZE, J.CARET_SIZE)
		b.caret:SetPoint("LEFT", b, "LEFT", o.nameAt - 17, 0)
		b.bar = o.bar(b)
		b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
		b:SetScript("OnEnter", function (self) o.hover(self) end)
		b:SetScript("OnLeave", function () GameTooltip:Hide() end)
		b:SetScript("OnClick", function (self)
			PlaySound("igMainMenuOptionCheckBoxOn")
			o.opened()[self.r.key] = not o.opened()[self.r.key] or nil
			o.toggled(self.r.key)
			o.redraw()
		end)
		if o.pin then
			b.pin = J.CreateCheck(b)
			b.pin:SetSize(20, 20)
			b.pin:SetPoint("LEFT", b, "LEFT", 11, 0)
			b.pin:SetScript("OnClick", function (self)
				PlaySound(self:GetChecked() and "igMainMenuOptionCheckBoxOn" or "igMainMenuOptionCheckBoxOff")
				o.pin.set(b.r.key, self:GetChecked() and true or nil)
				o.redraw()
			end)
			J.SetTooltip(b.pin, o.pin.tip)
		end
		return b
	end)

	-- What an opened stat comes from: a line for each group, and under an opened one its pieces of gear, talents, and buffs, each with the hover of the real thing.
	local lines = J.CreatePool(function ()
		local b = CreateFrame("Button", nil, content)
		b:SetHeight(SOURCE_HEIGHT)
		b.rule = b:CreateTexture(nil, "BACKGROUND")
		b.rule:SetTexture(0.75, 0.62, 0.35, 0.3)
		b.rule:SetHeight(1)
		b.rule:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
		b.rule:SetPoint("TOPRIGHT", b, "TOPRIGHT", 0, 0)
		b.caret = b:CreateTexture(nil, "ARTWORK")
		b.caret:SetSize(J.CARET_SIZE, J.CARET_SIZE)
		b.caret:SetPoint("LEFT", b, "LEFT", 2, 0)
		b.swatch = b:CreateTexture(nil, "ARTWORK")
		b.swatch:SetSize(8, 8)
		b.swatch:SetPoint("LEFT", b, "LEFT", 37, 0)
		b.icon = b:CreateTexture(nil, "ARTWORK")
		b.icon:SetSize(14, 14)
		b.icon:SetPoint("LEFT", b, "LEFT", 18, 0)
		b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		b.name = text(b)
		b.name:SetHeight(12)
		b.amount = text(b)
		b.amount:SetHeight(12)
		b.glow = J.CreateHighlight(b)
		b:SetScript("OnEnter", function (self) if self.tip then self.tip(self) end end)
		b:SetScript("OnLeave", function () GameTooltip:Hide() end)
		b:SetScript("OnClick", function (self)
			if self.fold and not IsModifiedClick() then
				PlaySound("igMainMenuOptionCheckBoxOn")
				o.unfolded()[self.fold] = not o.unfolded()[self.fold] or nil
				GameTooltip:Hide()
				o.redraw()
			elseif self.click then
				self.click()
			end
		end)
		return b
	end)
	-- l: { name, amount, indent, fold = its key in unfolded(), rgb = a group's color in the caps' bars, icon, tip, click, rule }.
	local function drawLine(width, y, l)
		local b = lines:Get()
		b.fold, b.tip, b.click = l.fold, l.tip, l.click
		local x = o.nameAt + (l.indent or 0) * 18
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", content, "TOPLEFT", x, -y)
		b:SetWidth(width - x)
		J.SetShown(b.rule, l.rule)
		J.SetShown(b.caret, l.fold ~= nil)
		if l.fold then J.SetCaret(b.caret, o.unfolded()[l.fold]) end
		J.SetShown(b.swatch, l.rgb ~= nil)
		if l.rgb then b.swatch:SetTexture(l.rgb[1], l.rgb[2], l.rgb[3], 1) end
		J.SetShown(b.icon, l.icon ~= nil)
		if l.icon then b.icon:SetTexture(l.icon) end
		local at, amount = l.rgb and 50 or l.icon and 37 or 19, 6 + COLUMNS[2] * width - x
		b.name:ClearAllPoints()
		b.name:SetPoint("LEFT", b, "LEFT", at, 0)
		b.name:SetWidth(amount - at - 8)
		b.name:SetText(l.name)
		b.amount:ClearAllPoints()
		b.amount:SetPoint("LEFT", b, "LEFT", amount, 0)
		b.amount:SetWidth(width - x - amount - 4)
		b.amount:SetText(l.amount or "")
		local live = l.fold ~= nil or l.tip ~= nil
		J.SetShown(b.glow, live)
		b:EnableMouse(live)
		return y + SOURCE_HEIGHT
	end
	-- A talent, a buff, or a part of a piece; a line of the caps can name several buffs of which one is enough.
	local function drawSource(width, y, indent, line, amount)
		if line.from then
			local from = line.from
			return drawLine(width, y, { name = from.name, amount = amount(line), indent = indent, icon = from.icon, tip = from.tip, click = from.click })
		end
		if type(line[1]) == "string" then return drawLine(width, y, { name = line[1], amount = line[2] .. color(GRAY, " toward the cap"), indent = indent }) end
		for k, from in ipairs(line[1]) do
			y = drawLine(width, y, { name = from.name, amount = k > 1 and color(GRAY, "or this instead") or line[2] .. color(GRAY, line.assumed and " assumed" or line.others and " active now" or " toward the cap"), indent = indent, icon = from.icon, tip = from.tip, click = from.click })
		end
		return y
	end
	local function drawSources(width, y, r, v)
		local known = o.listed(r.key)
		if type(known) == "string" then return drawLine(width, y, { name = color(GRAY, known) }) + 4 end
		if not known then return drawLine(width, y, { name = color(GRAY, "Loading...") }) + 4 end
		local groups, amount = o.breakdown(r, v, known)
		for _, g in ipairs(groups) do
			local key = r.key .. "/" .. g.id
			local more = #g.lines + #g.sorted > 0
			y = drawLine(width, y, { name = g.is.name, amount = amount(g), fold = more and key or nil, icon = o.icon(g.is), rgb = g.is.rgb, rule = true, tip = g.is.tip and function (owner)
				GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
				GameTooltip:SetText(g.is.name, 1, 0.82, 0)
				GameTooltip:AddLine(g.is.tip, 1, 1, 1, 1)
				GameTooltip:Show()
			end })
			if more and o.unfolded()[key] then
				for _, piece in ipairs(g.sorted) do
					local from, inside = o.piece(piece.slot, piece.item), key .. "/" .. piece.slot
					local parts = #piece.lines > 1 or not piece.lines[1].itself
					y = drawLine(width, y, { name = from.name, amount = amount(piece), indent = 1, fold = parts and inside or nil, icon = from.icon, tip = from.tip, click = from.click })
					if parts and o.unfolded()[inside] then
						for _, line in ipairs(piece.lines) do y = drawSource(width, y, 2, line, amount) end
					end
				end
				for _, line in ipairs(g.lines) do y = drawSource(width, y, 1, line, amount) end
			end
		end
		if #groups == 0 then y = drawLine(width, y, { name = color(GRAY, "Nothing adds to it.") }) end
		return y + 4
	end

	list.titles = titles
	function list.Begin()
		heads:Reset()
		rows:Reset()
		lines:Reset()
	end
	function list.Titles(width, y, shown)
		for i, t in ipairs(titles) do
			J.SetShown(t, shown ~= false)
			t:ClearAllPoints()
			t:SetPoint("TOPLEFT", content, "TOPLEFT", i == 4 and 2 or (i == 1 and o.nameAt or 6) + COLUMNS[i] * width, -y)
		end
		return shown == false and y or y + 16
	end
	function list.Section(width, y, name, count, open)
		local h = heads:Get()
		h.group = name
		h:ClearAllPoints()
		h:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -(y + 4))
		h:SetWidth(width)
		h:Set(name, count, open)
		return y + 28
	end
	-- One row: the stat's cells, and its cap when it has one, else its limit; then its sources while it is open.
	function list.Stat(width, y, r, v)
		local cap = o.cap(r, v)
		local b = rows:Get()
		b.r, b.v = r, v
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
		b:SetWidth(width)
		local cells = { o.title(r), o.total(r, v) }
		J.SetShown(b.bar, cap ~= nil)
		if b.pin then b.pin:SetChecked(o.pin.get(r.key) and true or false) end
		local tall = cap and 28 or 18
		b:SetHeight(tall)
		if cap then
			cells[3] = o.showCap(b.bar, cap, width - 14 - COLUMNS[3] * width)
			b.bar:ClearAllPoints()
			b.bar:SetPoint("TOPLEFT", b, "TOPLEFT", 6 + COLUMNS[3] * width, -4)
			b.bar:SetPoint("RIGHT", b, "RIGHT", -8, 0)
		else
			local most = o.limit and o.limit(r, v)
			cells[3] = most and color(GRAY, most) or nil
		end
		J.SetCaret(b.caret, o.opened()[r.key])
		local lit = o.lit(r, v)
		for i, cell in ipairs(b.cells) do
			cell:ClearAllPoints()
			if i == 3 then cell:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 6 + COLUMNS[3] * width, 2) else cell:SetPoint("LEFT", b, "LEFT", (i == 1 and o.nameAt or 6) + COLUMNS[i] * width, 0) end
			cell:SetWidth(((COLUMNS[i + 1] or 1) - COLUMNS[i]) * width - (i == 1 and o.nameAt or i == 3 and 14 or 6))
			cell:SetHeight(12)
			cell:SetText(cells[i] or "")
			if lit then cell:SetTextColor(1, 1, 1) else cell:SetTextColor(0.5, 0.5, 0.5) end
		end
		y = y + tall
		if o.opened()[r.key] then y = drawSources(width, y, r, v) end
		return y
	end
	return list
end

-- Asks where the opened stats come from, one after the other so that the server isn't asked for all at once. state: opened, sources (false while asked, nil when not), and listed, what stands under the rows. load(key, done) asks for one.
function J.LoadOpenedStats(state, load, redraw)
	for key in pairs(state.opened) do
		if state.sources[key] == nil then
			load(key, function ()
				state.listed[key] = state.sources[key]
				redraw()
				J.LoadOpenedStats(state, load, redraw)
			end)
			return
		elseif state.sources[key] then
			state.listed[key] = state.sources[key]
		end
	end
end

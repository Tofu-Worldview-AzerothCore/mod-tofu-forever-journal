-- Tofu Worldview fork: the Talents page (Character tab, claude/cj/character.md): all three trees side by side, both specializations and the pet's tree, points placed as a plan and learned together, the glyphs, and the talent sets (Chris, 2026-12-29). Everything but the sets is the client's own data and functions. A glyph is put in or taken out in the game's own window, which opens by itself when one is used.
--
-- Points are placed with the client's own preview (AddPreviewTalentPoints), which the player may have turned off in the game's options (CVar previewTalents). The page turns it on while it is open and puts it back after.
--
-- Talent sets: the character's own, the account's, and everyone's of the same class, from the server (src/JournalTofuServices.cpp, commands SVCB, SVCD, and SVCX; the rules are mod-tofu-character-services'). A set that is picked is laid over the trees: what it adds, what it takes off, and what stays. A set of another character is its talents alone.

local J = Journal

local TREE_WIDTH, STEP_Y = 272, J.TALENT_STEP_Y
local LEFT, HEAD = 28, 34
local OPEN_AT = 10 -- the level talents start at

local panel, message
local trees, specTabs, glyphs, controls = {}, {}, {}, {}
local picked -- the view: { pet =, group = }
local sets -- the lists by scope: { rows =, at = }, and what the server said with the last one: offered, loadCost, resetCost, equipped
local scope = "c"
local compared -- the set laid over the trees: a row of a list, with ranks (by tree and place) and glyphs (by slot) once they are here
local draw, loadSets
local found -- the talent another page asked for: { tab =, index = }, in the specialization in use

local function views()
	local out = {}
	local groups = GetNumTalentGroups(false, false) or 1
	for g = 1, groups do table.insert(out, { group = g, name = groups == 1 and "Talents" or g == 1 and "Primary" or "Secondary" }) end
	if (GetNumTalentTabs(false, true) or 0) > 0 and UnitExists("pet") then table.insert(out, { pet = true, group = 1, name = "Pet" }) end
	return out
end

local function isActive(v) return v.pet or v.group == GetActiveTalentGroup(false, false) end

-- Points that can still be placed.
local left = J.TalentPointsLeft

local function spentText(v)
	local parts = {}
	for t = 1, GetNumTalentTabs(false, v.pet) or 0 do
		local _, _, spent, _, planned = GetTalentTabInfo(t, false, v.pet, v.group)
		table.insert(parts, (spent or 0) + (planned or 0))
	end
	return table.concat(parts, " / ")
end

-----------------------------------------
-- a tree

local function clearTree(tab)
	J.ClearTalentPlan(tab, picked)
	draw()
end

local function makeTree(i)
	local tree = J.CreateTalentTree(panel, {
		width = TREE_WIDTH, height = HEAD + 11 * STEP_Y + 6, left = LEFT, top = HEAD, head = true, undo = function (tree) clearTree(tree.tab) end,
		tip = function (b, t) if t.want then GameTooltip:AddLine(compared.name .. ": " .. t.want .. " of " .. t.most .. (t.want ~= t.rank and ", you have " .. t.rank or ""), 0.4, 1, 0.4) end end,
		click = function (t, back, all) if J.PlanTalent(t, picked, back, all) then draw() end end,
	})
	tree:SetPoint("TOPLEFT", panel, "TOPLEFT", 6 + (i - 1) * (TREE_WIDTH + 6), -32)
	tree.tab = i
	return tree
end

-- The ranks the picked set has in a tree, nil while nothing is compared here.
local function wanted(v, tab) return compared and compared.ranks and not v.pet and compared.ranks[tab] or nil end

local function drawTree(tree, v)
	local live = J.LiveTalentTree(tree.tab, v, isActive(v))
	local want = wanted(v, tree.tab)
	if want then
		live.wantSpent = 0
		for _, rank in pairs(want) do live.wantSpent = live.wantSpent + rank end
		for _, t in ipairs(live.talents) do t.want = want[t.index] or 0 end
	end
	if found and live.active and not v.pet and found.tab == tree.tab then for _, t in ipairs(live.talents) do t.found = t.index == found.index end end
	tree:Set(live)
end

-----------------------------------------
-- glyphs

local function drawGlyphs(v)
	local rows = {}
	for _, kind in ipairs({ 1, 2 }) do
		for id = 1, 6 do
			local enabled, glyphKind, spell = GetGlyphSocketInfo(id, v.group)
			if (glyphKind == 2 and 2 or 1) == kind then table.insert(rows, { id = id, kind = kind, enabled = enabled, spell = spell }) end
		end
	end
	J.SetShown(controls.glyphs, not v.pet)
	for i, g in ipairs(glyphs) do
		local r = rows[i]
		J.SetShown(g, r ~= nil and not v.pet)
		if r then
			g.id = r.id
			local name, _, icon = nil, nil, nil
			if r.spell then name, _, icon = GetSpellInfo(r.spell) end
			g.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_Rune_01")
			g.icon:SetDesaturated(not name)
			g.icon:SetAlpha(name and 1 or 0.4)
			g.kind:SetText(r.kind == 1 and "Major" or "Minor")
			g.now = nil
			-- What loading the picked set puts in this slot.
			local other = compared and compared.glyphs and compared.glyphs[r.id]
			if other and r.enabled and other ~= (r.spell or 0) then
				local otherName, _, otherIcon = GetSpellInfo(other)
				g.now = name or "Empty"
				g.icon:SetTexture(otherIcon or "Interface\\Icons\\INV_Misc_Rune_01")
				g.icon:SetDesaturated(not otherName)
				g.icon:SetAlpha(otherName and 1 or 0.4)
				g.name:SetText(otherName and "|cff33ff33" .. otherName:gsub("^Glyph of ", "") .. "|r" or "|cffff4c40Empty|r")
				g.kind:SetText((r.kind == 1 and "Major" or "Minor") .. ", changes")
			else
				g.name:SetText(name and (name:gsub("^Glyph of ", "")) or r.enabled and "|cff808080Empty|r" or "|cff808080Locked|r")
			end
		end
	end
end

-----------------------------------------
-- talent sets

local SCOPES = { { key = "c", text = "Character" }, { key = "a", text = "Account" }, { key = "s", text = "Server" } }
local EMPTY = { c = "No sets yet. Save Current keeps your talents, glyphs, and action bars.", a = "No sets on this account for your class.", s = "No sets for your class yet." }
local ROW = 20
local MOST_NAMES = 15 -- of a build in a hover
local PAD = 12 -- between a card's edge and what is in it

local function num(v) return tonumber(v) or 0 end
local function mine(set) return set.id > 0 and set.owner == UnitName("player") end
local function same(a, b) return a and b and a.guid == b.guid and a.id == b.id end
local function serves() return J.serverReady and sets and sets.offered end
-- Text the wire can carry: ':' ends a field, '|' starts a color code.
local function clean(text) return (text:gsub("[:;,|%%%c]", "")) end

-- Where a talent of the class is, by its ID in Talent.dbc: its tree and its place in it, nil for one of another class.
local places
local function placeOf(id)
	if not places then
		places = {}
		for tab = 1, GetNumTalentTabs(false, false) or 0 do
			for i = 1, GetNumTalents(tab, false, false) or 0 do
				local talent = tonumber((GetTalentLink(tab, i, false, false) or ""):match("talent:(%d+)"))
				if talent then places[talent] = { tab = tab, index = i } end
			end
		end
		if not next(places) then places = nil end -- too early
	end
	return places and places[id]
end

-- Asks for a list, and draws when it is here.
loadSets = function (which)
	which = which or scope
	if not J.serverReady then return end
	J.Request("SVCB", { which }, function (result)
		sets = sets or {}
		if not result then
			sets.failed = true
			draw()
			return
		end
		sets.failed = nil
		sets.offered, sets.loadCost, sets.resetCost, sets.equipped = num(result.meta[2]) == 1, num(result.meta[3]), num(result.meta[4]), J.NonEmpty(J.Unescape(result.meta[5]))
		sets.dualCost, sets.dualLevel = tonumber(result.meta[6]) or -1, num(result.meta[7])
		local rows = {}
		for _, r in ipairs(result.rows) do
			if r[1] == "A" then
				if rows[#rows] then table.insert(rows[#rows].others, tostring(J.Unescape(r[4]))) end -- another name of the build before it
			else
				table.insert(rows, { guid = num(r[1]), id = num(r[2]), name = tostring(J.Unescape(r[3])), owner = tostring(J.Unescape(r[4])), level = num(r[5]), trees = { num(r[6]), num(r[7]), num(r[8]) }, points = num(r[6]) .. "/" .. num(r[7]) .. "/" .. num(r[8]), used = num(r[9]) == 1, canDelete = num(r[10]) == 1, others = {} })
			end
		end
		sets[which] = rows
		-- The picked set may be gone, or have another name now.
		if compared and which == scope then
			local still
			for _, set in ipairs(rows) do if same(set, compared) then still = set end end
			if still then compared.name, compared.points = still.name, still.points else compared = nil end
		end
		draw()
	end)
end

-- Lays a set over the trees; again takes it off.
local function compare(set, keep)
	if not keep and same(set, compared) then
		compared = nil
		draw()
		return
	end
	local asked = {}
	for k, v in pairs(set) do asked[k] = v end
	compared = asked
	draw()
	J.Request("SVCD", { set.guid, set.id }, function (result)
		if compared ~= asked or not result then return end
		local ranks, slots, any = { {}, {}, {} }, {}, false
		for _, r in ipairs(result.rows) do
			if r[1] == "T" then
				local place = placeOf(num(r[2]))
				if place then ranks[place.tab][place.index] = num(r[3]) end
			elseif r[1] == "G" then slots[num(r[2])], any = num(r[3]), true end
		end
		asked.ranks, asked.glyphs = ranks, any and slots or nil
		draw()
	end)
end

-- Runs a button; the server answers with a yellow line. The lists are asked for again, also a moment later, when a load has settled.
local function act(...) J.RunService("tofu-talent-sets", function () return panel:IsVisible() end, loadSets, ...) end

-- Points to add and to take off to get from the shown talents to the picked set.
local function difference(v)
	local add, cut = 0, 0
	for tab = 1, 3 do
		local want = wanted(v, tab)
		for i = 1, want and GetNumTalents(tab, false, false) or 0 do
			local has, _, _, _, _, _, _, _, rank = GetTalentInfo(tab, i, false, false, v.group)
			local more = has and (want[i] or 0) - rank or 0
			if more > 0 then add = add + more else cut = cut - more end
		end
	end
	return add, cut
end

-- What a new set is called until the player says otherwise: "Tofu 18/0/53", with a number behind it when that is taken.
local function usualName(taken)
	local parts = {}
	for t = 1, 3 do parts[t] = select(3, GetTalentTabInfo(t, false, false, GetActiveTalentGroup(false, false))) or 0 end
	local base = UnitName("player") .. " " .. table.concat(parts, "/")
	local name, n = base, 1
	local function used() for _, set in ipairs(taken) do if set.name:lower() == name:lower() then return true end end end
	while used() do n = n + 1 name = base .. " " .. n end
	return name
end

local function cost(copper) return copper > 0 and "\n\nCost: " .. J.Money(copper) or "" end
-- Why a second specialization can't be learned now, or nil. The server checks it again.
local function dualProblem()
	if (UnitLevel("player") or 0) < sets.dualLevel then return "It opens at level " .. sets.dualLevel .. "." end
	if (GetMoney() or 0) < sets.dualCost then return "You don't have enough money." end
end
local GOES = "\n\nYour pet and totems are sent away, your own buffs drop, and your mana, rage, energy, or runic power goes to 0."

local function drawRow(r, set)
	local v = picked
	r.set = set
	r.name:SetText(set.used and "|cff40ff40" .. set.name .. "|r" or set.name)
	r.points:SetText(set.points)
	local best = 1
	for tab = 2, 3 do if set.trees[tab] > set.trees[best] then best = tab end end
	r.icon:SetTexture(select(2, GetTalentTabInfo(best, false, false, v.pet and 1 or v.group)) or "Interface\\Icons\\INV_Misc_Book_11")
	J.SetShown(r.selected, same(set, compared))
	if GameTooltip:IsOwned(r) then r:tip() end
end

local function drawSets(v)
	local c = controls
	local rows = sets and sets[scope]
	c.equipped:SetText(not sets and "" or sets.equipped and "Equipped: |cff40ff40" .. sets.equipped .. "|r" or "|cff808080Equipped: no saved set|r")
	for _, s in ipairs(SCOPES) do c.scopes[s.key]:SetSelected(s.key == scope) end
	c.Room(compared ~= nil)
	c.DrawList()
	J.SetShown(c.none, not rows or #rows == 0)
	c.none:SetText(not J.serverReady and J.LoadingText() or sets and sets.failed and "Talent sets couldn't be loaded. Try again in a moment." or not rows and "Loading..." or not sets.offered and "Talent sets are not offered to this character." or EMPTY[scope])

	local ok, active = serves(), isActive(v) and not v.pet
	local set = compared
	local own = set and mine(set)
	J.SetEnabled(c.save, ok and active)
	J.SetEnabled(c.resetAll, ok and active)
	J.SetEnabled(c.load, ok and active and set ~= nil)
	J.SetShown(c.over, own)
	J.SetShown(c.rename, own)
	J.SetShown(c.copy, set and not own)
	J.SetShown(c.delete, set and set.canDelete)
	J.SetEnabled(c.over, ok and active)

	J.SetShown(c.load, set ~= nil)
	J.SetShown(c.pick, set == nil and rows and #rows > 0)

	J.SetShown(c.stop, set ~= nil)
	J.SetShown(c.compare, set and not v.pet)
	if set and not v.pet then
		local add, cut = difference(v)
		c.compare:SetText(not set.ranks and "Loading..." or add + cut == 0 and "|cff40ff40The same talents as yours|r" or "|cff40ff40" .. add .. " to add|r, |cffff4c40" .. cut .. " to take off|r")
	end
end

-- A card of the panel at the right, under the one above it.
local function makeCard(side, above, height)
	local card = J.CreateTitledCard(side)
	if above then card:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 0, -8) else card:SetPoint("TOPLEFT", side, "TOPLEFT", 0, 0) end
	card:SetPoint("RIGHT", side, "RIGHT", 0, 0)
	if height then card:SetHeight(height) else card:SetPoint("BOTTOM", side, "BOTTOM", 0, 0) end
	return card
end

-- A button of a card, y above its bottom: "left", "right", or "all" of a row; with a width, at that end or in the "middle".
local function cardButton(card, key, text, where, y, click, tip, width)
	local b = J.CreateButton(card, text, width or 110, 24)
	if width then
		b:SetPoint("BOTTOM" .. (where == "middle" and "" or where:upper()), card, "BOTTOM" .. (where == "middle" and "" or where:upper()), where == "left" and PAD - 2 or where == "right" and -PAD + 2 or 0, y)
	else
		if where == "right" then b:SetPoint("BOTTOMLEFT", card, "BOTTOM", 3, y) else b:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", PAD - 2, y) end
		if where == "left" then b:SetPoint("RIGHT", card, "CENTER", -3, 0) else b:SetPoint("RIGHT", card, "RIGHT", -PAD + 2, 0) end
	end
	b:SetScript("OnClick", click)
	if b.SetMotionScriptsWhileDisabled then b:SetMotionScriptsWhileDisabled(true) end
	if tip then J.SetTooltip(b, tip) end
	controls[key] = b
	return b
end

local function buildSets(card)
	local function button(...) return cardButton(card, ...) end
	card.title:SetText("Talent Sets")
	local save = button("save", "Save Current", "right", 0, function ()
		J.Request("SVCB", { "c" }, function (result)
			local taken = {}
			for _, r in ipairs(result and result.rows or {}) do table.insert(taken, { name = tostring(J.Unescape(r[3])) }) end
			J.AskText("Name this talent set. Everyone of your class can see it.", "Save", usualName(taken), 24, function (text)
				scope = "c"
				act("setsave", clean(text))
			end)
		end)
	end, "Save the talents you are using now, with your glyphs, action bars, and pet", 112)
	save:ClearAllPoints()
	save:SetPoint("TOPRIGHT", card, "TOPRIGHT", -PAD + 2, -29)
	controls.equipped = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	controls.equipped:SetPoint("TOPLEFT", card, "TOPLEFT", PAD, -35)
	controls.equipped:SetPoint("RIGHT", save, "LEFT", -6, 0)
	controls.equipped:SetHeight(12)
	controls.equipped:SetJustifyH("LEFT")
	local box = J.CreateInset(card)
	box:SetPoint("TOPLEFT", card, "TOPLEFT", PAD - 4, -81)
	-- The list gives way to the buttons of a picked set.
	controls.Room = function (picks) box:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -PAD + 4, picks and 86 or 28) end
	controls.Room(false)
	controls.scopes = {}
	local prev
	for _, s in ipairs(SCOPES) do
		local tab = J.CreateTab(card, s.text, function ()
			scope, compared = s.key, nil
			controls.list.Top()
			draw()
			loadSets()
		end)
		if prev then tab:SetPoint("LEFT", prev, "RIGHT", 0, 0) else tab:SetPoint("BOTTOMLEFT", box, "TOPLEFT", 4, -2) end
		controls.scopes[s.key], prev = tab, tab
	end
	-- Every side is set: the client cuts a line that has no height of its own instead of wrapping it.
	local function text(key, host, left, top, right, bottom)
		local t = host:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		t:SetPoint("TOPLEFT", host, "TOPLEFT", left, top)
		t:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", right, bottom)
		t:SetTextColor(0.65, 0.65, 0.65)
		controls[key] = t
	end
	text("none", box, 20, -16, -20, 16)
	local foot = CreateFrame("Frame", nil, card)
	foot:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 0, -5)
	foot:SetPoint("RIGHT", box, "RIGHT", 0, 0)
	foot:SetHeight(14)
	text("pick", foot, 6, 0, -6, 0)
	controls.compare = foot:CreateFontString(nil, "OVERLAY", "GameFontHighlight") -- what the picked set would change
	controls.compare:SetPoint("CENTER", foot, "CENTER", 0, 0)
	controls.pick:SetText("Click a set to see on the trees what it would change.")
	local list
	function controls.DrawList()
		local rows = sets and sets[scope] or {}
		local count, offset = list.Begin()
		for i = 1, count do
			local set = rows[offset + i]
			J.SetShown(list.rows[i], set ~= nil)
			if set then drawRow(list.rows[i], set) end
		end
		list.Update(#rows)
	end
	list = J.CreateList(box, ROW, function (r)
		r.selected = J.CreateSelected(r)
		J.CreateHighlight(r)
		r.icon = r:CreateTexture(nil, "ARTWORK")
		r.icon:SetSize(16, 16)
		r.icon:SetPoint("LEFT", r, "LEFT", 4, 0)
		r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
		r.points = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		r.points:SetPoint("RIGHT", r, "RIGHT", -6, 0)
		r.name = r:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		r.name:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
		r.name:SetPoint("RIGHT", r.points, "LEFT", -6, 0)
		r.name:SetHeight(13)
		r.name:SetJustifyH("LEFT")
		function r.tip(self)
			local others = self.set.others
			if #others == 0 then GameTooltip:Hide() return end
			local names = table.concat(others, ", ", 1, math.min(#others, MOST_NAMES))
			GameTooltip:SetOwner(self, "ANCHOR_LEFT")
			GameTooltip:SetText(self.set.name, 1, 0.82, 0)
			GameTooltip:AddLine("Also called " .. names .. (#others > MOST_NAMES and ", and " .. #others - MOST_NAMES .. " more" or ""), 1, 1, 1, true)
			GameTooltip:Show()
		end
		r:SetScript("OnEnter", r.tip)
		r:SetScript("OnLeave", function () GameTooltip:Hide() end)
		r:SetScript("OnClick", function (self) compare(self.set) end)
	end, controls.DrawList, { pad = 12 })
	controls.list = list

	button("load", "Load", "left", 37, function ()
		local set = compared
		J.Confirm("Load |cffffd200" .. set.name .. "|r?" .. cost(sets.loadCost) .. (mine(set) and "\n\nYour talents, glyphs, and action bars become the set's." or "\n\nYour talents become the set's. Your glyphs and action bars stay.") .. GOES, "Load", function () act("setload", set.id, set.guid) end)
	end, "Put these talents on, in the specialization in use")
	button("stop", "Stop Comparing", "right", 37, function ()
		compared = nil
		draw()
	end)
	button("over", "Overwrite", "left", 9, function ()
		local set = compared
		J.Confirm("Replace |cffffd200" .. set.name .. "|r with the talents, glyphs, and action bars you are using now?", "Overwrite", function ()
			act("setover", set.id)
			compared = nil
		end)
	end, nil, 94)
	button("rename", "Rename", "middle", 9, function ()
		local set = compared
		J.AskText("New name for this talent set:", ACCEPT or "Accept", set.name, 24, function (text) if clean(text) ~= "" then act("setname", set.id, clean(text)) end end)
	end, nil, 94)
	button("copy", "Save a Copy", "left", 9, function () act("setcopy", compared.id, compared.guid) end, "Keep these talents among your character's own sets, with the glyphs and action bars you have now", 130)
	button("delete", "Delete", "right", 9, function ()
		local set = compared
		J.Confirm("Delete |cffffd200" .. set.name .. "|r" .. (mine(set) and "" or " of " .. set.owner) .. "? Nobody will see it any more.", "Delete", function () act("setdel", set.id, set.guid) end)
	end, nil, 94)
end

-----------------------------------------
-- the page

draw = function ()
	if not (panel and panel:IsVisible()) then return end
	local young = (UnitLevel("player") or 0) < OPEN_AT
	J.SetShown(message, young)
	J.SetShown(controls.card, not young)
	local list = views()
	-- What was picked may be gone (the pet, a specialization).
	local at
	for i, v in ipairs(list) do
		if picked and v.group == picked.group and v.pet == picked.pet then at = i end
	end
	if not at then
		for i, v in ipairs(list) do if not at and not v.pet and isActive(v) then at = i end end
	end
	picked = list[at or 1]
	for i, tab in ipairs(specTabs) do
		local v = list[i]
		J.SetShown(tab, v ~= nil and not young)
		if v then
			tab:SetText(v.name .. " (" .. spentText(v) .. ")" .. (#list > 1 and not v.pet and isActive(v) and (GetNumTalentGroups(false, false) or 1) > 1 and " |cff40ff40in use|r" or ""))
			PanelTemplates_TabResize(tab, 4)
			tab:SetSelected(v == picked)
		end
	end
	local plus = controls.plus
	J.SetShown(plus, not young and serves() and sets.dualCost >= 0 and (GetNumTalentGroups(false, false) or 1) == 1)
	plus:SetPoint("LEFT", specTabs[math.min(#list, #specTabs)], "RIGHT", 0, 0)
	plus:SetSelected(false)
	local count = young and 0 or GetNumTalentTabs(false, picked.pet) or 0
	local points = left(picked)
	for i = 1, 3 do
		if i <= count and not trees[i] then trees[i] = makeTree(i) end
		if trees[i] then
			J.SetShown(trees[i], i <= count)
			if i <= count then drawTree(trees[i], picked) end
		end
	end
	if young then return end
	local planned = GetGroupPreviewTalentPointsSpent(picked.pet, picked.group) or 0
	local active = isActive(picked)
	controls.points:SetText(J.Number(points) .. (points == 1 and " point" or " points") .. " to place" .. (planned > 0 and ", |cff40ff40" .. planned .. " planned|r" or ""))
	J.SetShown(controls.learn, active)
	J.SetShown(controls.reset, active)
	J.SetShown(controls.use, not active)
	J.SetShown(controls.resetAll, active)
	J.SetEnabled(controls.learn, planned > 0)
	J.SetEnabled(controls.reset, planned > 0)
	J.SetEnabled(controls.use, not (TALENT_ACTIVATION_SPELLS and IsCurrentSpell(TALENT_ACTIVATION_SPELLS[picked.group])))
	controls.hint:SetText(not active and "This one is not in use. You can look at it, and place points once you switch." or (points > 0 or planned > 0) and "Left-click plans a point, right-click takes one back.\nHold Ctrl to plan or take back every rank at once.\nNothing is spent until you press Finalize Plan." or "Every point is spent. Unlearn Talents takes them all back.")
	drawGlyphs(picked)
	drawSets(picked)
end

local function build(p)
	panel = p
	message = p:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	message:SetPoint("CENTER", p, "CENTER", 0, 20)
	message:SetText("Talents open at level " .. OPEN_AT .. ".")
	local prev
	for i = 1, 3 do
		local tab = J.CreateTab(p, "", function ()
			picked, found = views()[i], nil
			draw()
		end)
		if prev then tab:SetPoint("LEFT", prev, "RIGHT", 0, 0) else tab:SetPoint("TOPLEFT", p, "TOPLEFT", 6, -2) end
		specTabs[i], prev = tab, tab
	end
	-- Behind them, until the character has it: Dual Talent Specialization, as a class trainer sells it.
	local plus = J.CreateTab(p, "+", function ()
		local why = dualProblem()
		if why then UIErrorsFrame:AddMessage(why, 1, 0.1, 0.1) return end
		J.Confirm("Learn |cffffd200Dual Talent Specialization|r?\n\nIt gives you a second set of talents, glyphs, and action bars, as at a class trainer." .. cost(sets.dualCost), "Learn", function () act("dualspec") end)
	end)
	plus:SetScript("OnEnter", function (self)
		GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
		GameTooltip:SetText("Dual Talent Specialization", 1, 0.82, 0)
		GameTooltip:AddLine("Click to learn a second specialization, as at a class trainer.", 1, 1, 1, true)
		if sets.dualCost > 0 then GameTooltip:AddLine("Cost: " .. J.Money(sets.dualCost), 1, 1, 1) end
		local why = dualProblem()
		if why then GameTooltip:AddLine(why, 1, 0.3, 0.25, true) end
		GameTooltip:Show()
	end)
	plus:SetScript("OnLeave", function () GameTooltip:Hide() end)
	plus:Hide()
	controls.plus = plus

	-- At the right: a card each for the points, the glyphs, and the talent sets.
	local side = CreateFrame("Frame", nil, p)
	side:SetPoint("TOPLEFT", p, "TOPLEFT", 6 + 3 * (TREE_WIDTH + 6), -4)
	side:SetPoint("RIGHT", p, "RIGHT", -6, 0)
	side:SetHeight(28 + HEAD + 11 * STEP_Y + 6)
	controls.card = side
	local card = makeCard(side, nil, 111)
	card.title:SetText("Points")
	controls.points = card.figure
	controls.hint = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	controls.hint:SetPoint("TOPLEFT", card, "TOPLEFT", PAD, -31)
	controls.hint:SetPoint("RIGHT", card, "RIGHT", -PAD, 0)
	controls.hint:SetHeight(39)
	controls.hint:SetJustifyH("LEFT")
	controls.hint:SetJustifyV("TOP")
	local learn = cardButton(card, "learn", "Finalize Plan", "left", 9, function ()
		local v = picked
		local planned = GetGroupPreviewTalentPointsSpent(v.pet, v.group) or 0
		J.Confirm("Spend " .. planned .. (planned == 1 and " point" or " points") .. " as planned?", "Finalize", function () LearnPreviewTalents(v.pet) end)
	end, nil, 112)
	local clear = cardButton(card, "reset", "Clear Plan", "right", 9, function () ResetGroupPreviewTalentPoints(picked.pet, picked.group) end)
	cardButton(card, "use", "Switch to This One", "all", 9, function () SetActiveTalentGroup(picked.group) end)
	local reset = cardButton(card, "resetAll", "Unlearn Talents", "right", 9, function ()
		J.Confirm("Unlearn every talent you are using now? All their points come back." .. cost(sets.resetCost) .. GOES, "Unlearn", function () act("talentreset") end)
	end, nil, 126)
	clear:ClearAllPoints()
	clear:SetPoint("LEFT", learn, "RIGHT", 4, 0)
	clear:SetPoint("RIGHT", reset, "LEFT", -4, 0)

	card = makeCard(side, card, 128)
	card.title:SetText("Glyphs")
	controls.glyphs = card.title
	for i = 1, 6 do
		local g = CreateFrame("Button", nil, card)
		-- Major at the left, minor at the right.
		local y = -32 - (i - 1) % 3 * 31
		if i <= 3 then
			g:SetPoint("TOPLEFT", card, "TOPLEFT", PAD - 4, y)
			g:SetPoint("RIGHT", card, "CENTER", -2, 0)
		else
			g:SetPoint("TOPLEFT", card, "TOP", 2, y)
			g:SetPoint("RIGHT", card, "RIGHT", -PAD + 4, 0)
		end
		g:SetHeight(30)
		g.icon = g:CreateTexture(nil, "ARTWORK")
		g.icon:SetSize(24, 24)
		g.icon:SetPoint("LEFT", g, "LEFT", 4, 0)
		g.name = g:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		g.name:SetPoint("TOPLEFT", g.icon, "TOPRIGHT", 6, 0)
		g.name:SetPoint("RIGHT", g, "RIGHT", -4, 0)
		g.name:SetHeight(12)
		g.name:SetJustifyH("LEFT")
		g.kind = g:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
		g.kind:SetPoint("TOPLEFT", g.name, "BOTTOMLEFT", 0, -1)
		J.CreateHighlight(g)
		g:SetScript("OnEnter", function (self)
			GameTooltip:SetOwner(self, "ANCHOR_LEFT")
			GameTooltip:SetGlyph(self.id, picked.group)
			if self.now then GameTooltip:AddLine("Loading " .. compared.name .. " puts in the glyph shown here. Now: " .. self.now, 0.4, 1, 0.4, true) end
			GameTooltip:AddLine("Use a glyph from your bags to put it in: the game's own glyph window opens for it.", 0.6, 0.6, 0.6, true)
			GameTooltip:Show()
		end)
		g:SetScript("OnLeave", function () GameTooltip:Hide() end)
		g:SetScript("OnClick", function (self)
			local link = IsModifiedClick("CHATLINK") and GetGlyphLink(self.id, picked.group)
			if link then J.LinkInChat(link) end
		end)
		glyphs[i] = g
	end
	buildSets(makeCard(side, card))
	J.Talents = { compare = compare, trees = trees, tabs = specTabs, controls = controls, glyphs = glyphs } -- for the tests
	J.PreviewTalents(p)
	p:HookScript("OnShow", function ()
		draw()
		loadSets()
	end)
	p:HookScript("OnHide", function ()
		found, compared = nil, nil
	end)
	local events = CreateFrame("Frame", nil, p)
	for _, e in ipairs({ "PLAYER_TALENT_UPDATE", "PET_TALENT_UPDATE", "PREVIEW_TALENT_POINTS_CHANGED", "PREVIEW_PET_TALENT_POINTS_CHANGED", "ACTIVE_TALENT_GROUP_CHANGED", "UNIT_PET", "PLAYER_LEVEL_UP", "GLYPH_ADDED", "GLYPH_REMOVED", "GLYPH_UPDATED", "CURRENT_SPELL_CAST_CHANGED" }) do events:RegisterEvent(e) end
	events:SetScript("OnEvent", function (_, event)
		if not p:IsVisible() then return end
		if event == "ACTIVE_TALENT_GROUP_CHANGED" then picked = nil end
		J.Debounce("tofu-talents", 0, draw) -- at the next frame, once for all the events of this one
		-- The name of the equipped set, and what counts as in use.
		if event == "ACTIVE_TALENT_GROUP_CHANGED" or event == "PLAYER_TALENT_UPDATE" then J.Debounce("tofu-talent-sets", 0.7, function () if p:IsVisible() then loadSets() end end) end
	end)
	J.On("READY", function () if p:IsVisible() then loadSets() end end)
end

-- The specialization or the pet, and whose sets are listed.
J.RegisterPlace("talents", {
	get = function () return { pet = picked and picked.pet, group = picked and picked.group, scope = scope } end,
	set = function (p)
		picked, scope, compared, found = p.group and { pet = p.pet, group = p.group } or nil, p.scope, nil, nil
		draw()
		loadSets()
	end,
})

J.On("START_OVER", function () picked, scope = nil, "c" end)

function J.HasTalent(id) return placeOf(id) ~= nil end

-- Opens the page on the specialization in use, with a talent lit up until the page is left.
function J.ShowTalent(id)
	local place = placeOf(id)
	if not place or not J.OpenSection("talents") then return false end
	picked, found = nil, place
	draw()
	return true
end

Journal.TofuTab("talents", { enabled = true, icon = "Interface\\Icons\\Ability_Marksmanship", build = build })

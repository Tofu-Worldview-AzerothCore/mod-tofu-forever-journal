-- Tofu Worldview fork: the Talents page (Character tab, claude/cj/character.md): all three trees side by side, both specializations and the pet's tree, points placed as a plan and learned together, and the glyphs (Chris, 2026-12-29). The client's own data and functions; no server side. A glyph is put in or taken out in the game's own window, which opens by itself when one is used.
--
-- Points are placed with the client's own preview (AddPreviewTalentPoints), which the player may have turned off in the game's options (CVar previewTalents). The page turns it on while it is open and puts it back after.

local J = Journal

local TREE_WIDTH, STEP_X, STEP_Y, ICON = 272, 60, 43, 32
local LEFT, HEAD = 28, 34
local ART_WIDTH, ART_HEIGHT = 300, 331 -- what of the four pieces of a tree's picture the game shows
local ARROWS = { top = { 0, 0.5 }, right = { 1, 0.5 }, left = { 0.5, 1 } }
local OPEN_AT = 10 -- the level talents start at

local panel, message
local trees, specTabs, glyphs, controls = {}, {}, {}, {}
local picked -- the view: { pet =, group = }
local wasPreview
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
local function left(v) return (GetUnspentTalentPoints(false, v.pet, v.group) or 0) - (GetGroupPreviewTalentPointsSpent(v.pet, v.group) or 0) end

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

local function makeTalent(tree)
	local b = CreateFrame("Button", nil, tree)
	b:SetSize(ICON, ICON)
	b:SetFrameLevel(tree:GetFrameLevel() + 3)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b.slot = b:CreateTexture(nil, "BACKGROUND")
	b.slot:SetTexture("Interface\\Buttons\\UI-EmptySlot-White")
	b.slot:SetSize(56, 56)
	b.slot:SetPoint("CENTER", b, "CENTER", 0, -1)
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetAllPoints(b)
	b.border = b:CreateTexture(nil, "OVERLAY")
	b.border:SetTexture("Interface\\TalentFrame\\TalentFrame-RankBorder")
	b.border:SetSize(32, 32)
	b.border:SetPoint("CENTER", b, "BOTTOMRIGHT", 0, 0)
	b.rank = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	b.rank:SetPoint("CENTER", b.border, "CENTER", 0, 0)
	local glow = b:CreateTexture(nil, "HIGHLIGHT")
	glow:SetAllPoints(b)
	glow:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
	glow:SetBlendMode("ADD")
	local function tip(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetTalent(tree.tab, self.index, false, picked.pet, picked.group, true)
		GameTooltip:Show()
	end
	b.tip = tip
	b.found = b:CreateTexture(nil, "OVERLAY")
	b.found:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
	b.found:SetBlendMode("ADD")
	b.found:SetVertexColor(1, 0.82, 0)
	b.found:SetSize(66, 66)
	b.found:SetPoint("CENTER", b, "CENTER", 0, 0)
	b:SetScript("OnEnter", tip)
	b:SetScript("OnLeave", function () GameTooltip:Hide() end)
	b:SetScript("OnClick", function (self, button)
		if IsModifiedClick("CHATLINK") then
			local link = GetTalentLink(tree.tab, self.index, false, picked.pet, picked.group, true)
			if link then ChatEdit_InsertLink(link) end
			return
		end
		if isActive(picked) then AddPreviewTalentPoints(tree.tab, self.index, button == "RightButton" and -1 or 1, picked.pet, picked.group) end
	end)
	return b
end

local function makeTree(i)
	local tree = J.CreateCard(panel)
	tree:SetSize(TREE_WIDTH, HEAD + 11 * STEP_Y + 6)
	tree:SetPoint("TOPLEFT", panel, "TOPLEFT", 6 + (i - 1) * (TREE_WIDTH + 6), -32)
	tree.tab = i
	-- The game's picture of the tree, in its four pieces, cut where the game's own window cuts it.
	tree.art = {}
	local w, h = (TREE_WIDTH - 8) / ART_WIDTH, (HEAD + 11 * STEP_Y - 2) / ART_HEIGHT
	for _, piece in ipairs({ { "TopLeft", 0, 0, 256, 256, 1, 1 }, { "TopRight", 256, 0, 44, 256, 44 / 64, 1 }, { "BottomLeft", 0, 256, 256, 75, 1, 75 / 128 }, { "BottomRight", 256, 256, 44, 75, 44 / 64, 75 / 128 } }) do
		local t = tree:CreateTexture(nil, "BORDER")
		t:SetPoint("TOPLEFT", tree, "TOPLEFT", 4 + piece[2] * w, -4 - piece[3] * h)
		t:SetSize(piece[4] * w, piece[5] * h)
		t:SetTexCoord(0, piece[6], 0, piece[7])
		t:SetAlpha(0.55)
		tree.art[piece[1]] = t
	end
	tree.icon = tree:CreateTexture(nil, "ARTWORK")
	tree.icon:SetSize(20, 20)
	tree.icon:SetPoint("TOPLEFT", tree, "TOPLEFT", 10, -8)
	tree.title = tree:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	tree.title:SetPoint("LEFT", tree.icon, "RIGHT", 6, 0)
	tree.title:SetSize(TREE_WIDTH - 90, 14)
	tree.title:SetJustifyH("LEFT")
	tree.spent = tree:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	tree.spent:SetPoint("TOPRIGHT", tree, "TOPRIGHT", -12, -11)
	tree.talents = J.CreatePool(function () return makeTalent(tree) end)
	tree.lines = J.CreatePool(function () return tree:CreateTexture(nil, "ARTWORK") end)
	local top = CreateFrame("Frame", nil, tree)
	top:SetAllPoints(tree)
	top:SetFrameLevel(tree:GetFrameLevel() + 5)
	tree.heads = J.CreatePool(function ()
		local t = top:CreateTexture(nil, "OVERLAY")
		t:SetTexture("Interface\\TalentFrame\\UI-TalentArrows")
		t:SetSize(28, 28)
		return t
	end)
	return tree
end

-- The middle of a talent's place.
local function middle(tier, column) return LEFT + (column - 1) * STEP_X + ICON / 2, HEAD + (tier - 1) * STEP_Y + ICON / 2 end

-- A line from the talent (fromTier, fromColumn) to the one that needs it, across first and then down as the game draws it, or down first where a talent stands in the way.
local function connect(tree, taken, fromTier, fromColumn, tier, column, met)
	local x1, y1 = middle(fromTier, fromColumn)
	local x2, y2 = middle(tier, column)
	local function line(xa, ya, xb, yb)
		local t = tree.lines:Get()
		if met then t:SetTexture(1, 0.82, 0, 0.9) else t:SetTexture(0.45, 0.45, 0.45, 0.9) end
		t:ClearAllPoints()
		t:SetPoint("TOPLEFT", tree, "TOPLEFT", math.min(xa, xb) - 2, -(math.min(ya, yb) - 2))
		t:SetSize(math.abs(xa - xb) + 4, math.abs(ya - yb) + 4)
	end
	local function head(side, x, y)
		local t = tree.heads:Get()
		local c = ARROWS[side]
		t:SetTexCoord(c[1], c[2], met and 0 or 0.5, met and 0.5 or 1)
		t:ClearAllPoints()
		t:SetPoint("CENTER", tree, "TOPLEFT", x, -y)
	end
	local way = column > fromColumn and 1 or -1
	local acrossFirst = true
	if fromColumn ~= column and fromTier ~= tier then
		for c = fromColumn + way, column, way do if taken[fromTier * 10 + c] then acrossFirst = false end end
	end
	if fromTier == tier or not acrossFirst then
		if fromTier ~= tier then line(x1, y1, x1, y2) end
		line(x1, y2, x2, y2)
		head(way > 0 and "left" or "right", x2 - way * (ICON / 2 + 2), y2)
	else
		if fromColumn ~= column then line(x1, y1, x2, y1) end
		line(x2, y1, x2, y2)
		head("top", x2, y2 - ICON / 2 - 2)
	end
end

local function drawTree(tree, v, points)
	local name, icon, spent, art, planned = GetTalentTabInfo(tree.tab, false, v.pet, v.group)
	local active = isActive(v)
	spent = (spent or 0) + (planned or 0)
	for piece, t in pairs(tree.art) do
		t:SetTexture("Interface\\TalentFrame\\" .. (art or "MageFire") .. "-" .. piece)
		t:SetDesaturated(not active)
	end
	tree.icon:SetTexture(icon)
	tree.title:SetText(name or "")
	tree.spent:SetText(spent)
	tree.talents:Reset()
	tree.lines:Reset()
	tree.heads:Reset()
	local count, taken = GetNumTalents(tree.tab, false, v.pet) or 0, {}
	for i = 1, count do
		local has, _, tier, column = GetTalentInfo(tree.tab, i, false, v.pet, v.group)
		if has then taken[tier * 10 + column] = true end
	end
	for i = 1, count do
		local has, texture, tier, column, _, most, _, _, rank, meets = GetTalentInfo(tree.tab, i, false, v.pet, v.group)
		if has then
			local b = tree.talents:Get()
			b.index = i
			local x, y = middle(tier, column)
			b:ClearAllPoints()
			b:SetPoint("CENTER", tree, "TOPLEFT", x, -y)
			b.icon:SetTexture(texture)
			local open = not ((points <= 0 or not active) and rank == 0) and (tier - 1) * (v.pet and 3 or 5) <= spent
			local needs = { GetTalentPrereqs(tree.tab, i, false, v.pet, v.group) }
			for n = 1, #needs, 4 do if not needs[n + 3] then open = false end end
			for n = 1, #needs, 4 do connect(tree, taken, needs[n], needs[n + 1], tier, column, open) end
			open = open and meets
			b.icon:SetDesaturated(not open)
			if open and rank < most then
				b.slot:SetVertexColor(0.1, 1, 0.1)
				b.rank:SetTextColor(0.1, 1, 0.1)
			elseif open then
				b.slot:SetVertexColor(1, 0.82, 0)
				b.rank:SetTextColor(1, 0.82, 0)
			else
				b.slot:SetVertexColor(0.5, 0.5, 0.5)
				b.rank:SetTextColor(0.5, 0.5, 0.5)
			end
			b.rank:SetText(rank)
			J.SetShown(b.rank, open or rank > 0)
			J.SetShown(b.border, open or rank > 0)
			J.SetShown(b.found, found and active and not v.pet and found.tab == tree.tab and found.index == i)
			if GameTooltip:IsOwned(b) then b:tip() end
		end
	end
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
			g.name:SetText(name and (name:gsub("^Glyph of ", "")) or r.enabled and "|cff808080Empty|r" or "|cff808080Locked|r")
			g.kind:SetText(r.kind == 1 and "Major" or "Minor")
		end
	end
end

-----------------------------------------
-- the page

local function draw()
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
	local count = young and 0 or GetNumTalentTabs(false, picked.pet) or 0
	local points = left(picked)
	for i = 1, 3 do
		if i <= count and not trees[i] then trees[i] = makeTree(i) end
		if trees[i] then
			J.SetShown(trees[i], i <= count)
			if i <= count then drawTree(trees[i], picked, points) end
		end
	end
	if young then return end
	local planned = GetGroupPreviewTalentPointsSpent(picked.pet, picked.group) or 0
	local active = isActive(picked)
	controls.points:SetText(J.Number(points) .. (points == 1 and " point" or " points") .. " to place" .. (planned > 0 and ", |cff40ff40" .. planned .. " planned|r" or ""))
	J.SetShown(controls.learn, active)
	J.SetShown(controls.reset, active)
	J.SetShown(controls.use, not active)
	J.SetEnabled(controls.learn, planned > 0)
	J.SetEnabled(controls.reset, planned > 0)
	J.SetEnabled(controls.use, not (TALENT_ACTIVATION_SPELLS and IsCurrentSpell(TALENT_ACTIVATION_SPELLS[picked.group])))
	controls.hint:SetText(not active and "This one is not in use. You can look at it, and place points once you switch." or points > 0 and "Click a talent to plan a point, right-click to take it back. Nothing is spent until you press Learn." or planned > 0 and "Press Learn to spend the points you planned." or "Every point is spent. A class trainer takes them back for gold.")
	drawGlyphs(picked)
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

	local card = J.CreateCard(p, true)
	card:SetPoint("TOPLEFT", p, "TOPLEFT", 6 + 3 * (TREE_WIDTH + 6), -32)
	card:SetPoint("RIGHT", p, "RIGHT", -6, 0)
	card:SetHeight(HEAD + 11 * STEP_Y + 6)
	controls.card = card
	controls.points = card:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	controls.points:SetPoint("TOPLEFT", card, "TOPLEFT", 14, -14)
	controls.hint = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	controls.hint:SetPoint("TOPLEFT", card, "TOPLEFT", 14, -36)
	controls.hint:SetPoint("RIGHT", card, "RIGHT", -14, 0)
	controls.hint:SetHeight(26)
	controls.hint:SetJustifyH("LEFT")
	controls.hint:SetJustifyV("TOP")
	local function button(key, text, x, width, click)
		local b = J.CreateButton(card, text, width, 24)
		b:SetPoint("TOPLEFT", card, "TOPLEFT", x, -70)
		b:SetScript("OnClick", click)
		controls[key] = b
	end
	button("learn", "Learn", 14, 110, function ()
		local v = picked
		local planned = GetGroupPreviewTalentPointsSpent(v.pet, v.group) or 0
		J.Confirm("Spend " .. planned .. (planned == 1 and " point" or " points") .. " as planned?", "Learn", function () LearnPreviewTalents(v.pet) end)
	end)
	button("reset", "Clear Plan", 128, 110, function () ResetGroupPreviewTalentPoints(picked.pet, picked.group) end)
	button("use", "Switch to This One", 14, 160, function () SetActiveTalentGroup(picked.group) end)

	controls.glyphs = card:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	controls.glyphs:SetPoint("TOPLEFT", card, "TOPLEFT", 14, -116)
	controls.glyphs:SetText("Glyphs")
	for i = 1, 6 do
		local g = CreateFrame("Button", nil, card)
		g:SetPoint("TOPLEFT", card, "TOPLEFT", 10, -134 - (i - 1) * 38)
		g:SetPoint("RIGHT", card, "RIGHT", -10, 0)
		g:SetHeight(36)
		g.icon = g:CreateTexture(nil, "ARTWORK")
		g.icon:SetSize(28, 28)
		g.icon:SetPoint("LEFT", g, "LEFT", 4, 0)
		g.name = g:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		g.name:SetPoint("TOPLEFT", g.icon, "TOPRIGHT", 8, -1)
		g.name:SetPoint("RIGHT", g, "RIGHT", -4, 0)
		g.name:SetHeight(14)
		g.name:SetJustifyH("LEFT")
		g.kind = g:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
		g.kind:SetPoint("TOPLEFT", g.name, "BOTTOMLEFT", 0, -1)
		J.CreateHighlight(g)
		g:SetScript("OnEnter", function (self)
			GameTooltip:SetOwner(self, "ANCHOR_LEFT")
			GameTooltip:SetGlyph(self.id, picked.group)
			GameTooltip:Show()
		end)
		g:SetScript("OnLeave", function () GameTooltip:Hide() end)
		g:SetScript("OnClick", function (self)
			local link = IsModifiedClick("CHATLINK") and GetGlyphLink(self.id, picked.group)
			if link and link ~= "" then ChatEdit_InsertLink(link) end
		end)
		glyphs[i] = g
	end
	local how = card:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	how:SetPoint("TOPLEFT", card, "TOPLEFT", 14, -368)
	how:SetPoint("RIGHT", card, "RIGHT", -14, 0)
	how:SetHeight(26)
	how:SetJustifyH("LEFT")
	how:SetJustifyV("TOP")
	how:SetText("Use a glyph from your bags to put it in: the game's own glyph window opens for it.")

	J.Talents = { trees = trees, tabs = specTabs, controls = controls, glyphs = glyphs } -- for the tests
	p:HookScript("OnShow", function ()
		if wasPreview == nil then wasPreview = GetCVar("previewTalents") or "0" end
		SetCVar("previewTalents", "1")
		draw()
	end)
	p:HookScript("OnHide", function ()
		found = nil
		if wasPreview ~= nil then SetCVar("previewTalents", wasPreview) end
		wasPreview = nil
	end)
	local events = CreateFrame("Frame", nil, p)
	for _, e in ipairs({ "PLAYER_TALENT_UPDATE", "PET_TALENT_UPDATE", "PREVIEW_TALENT_POINTS_CHANGED", "PREVIEW_PET_TALENT_POINTS_CHANGED", "ACTIVE_TALENT_GROUP_CHANGED", "UNIT_PET", "PLAYER_LEVEL_UP", "GLYPH_ADDED", "GLYPH_REMOVED", "GLYPH_UPDATED", "CURRENT_SPELL_CAST_CHANGED" }) do events:RegisterEvent(e) end
	events:SetScript("OnEvent", function (_, event)
		if not p:IsVisible() then return end
		if event == "ACTIVE_TALENT_GROUP_CHANGED" then picked = nil end
		J.Debounce("tofu-talents", 0.05, draw)
	end)
end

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

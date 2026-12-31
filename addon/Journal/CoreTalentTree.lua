-- Tofu Worldview fork: a talent tree, one part for the Talents page (TofuTalents.lua) and the Pet page (TofuCharPet.lua): the game's picture, the talents in their places with their ranks, and the arrows between them. It draws a list of talents, which comes from the client for the character and the pet that is out (J.LiveTalentTree), or from the Journal's own data for any other pet (J.StoredTalentTree, PetTalentData.lua).
--
-- Points are placed with the client's own preview, which works while the CVar previewTalents is on: J.PreviewTalents(frame) turns it on while the frame is shown.

local J = Journal

local STEP_X, STEP_Y, ICON = 60, 43, 32
J.TALENT_STEP_Y = STEP_Y
local ART_WIDTH, ART_HEIGHT = 300, 331 -- what of the four pieces of a tree's picture the game shows
local ARROWS = { top = { 0, 0.5 }, right = { 1, 0.5 }, left = { 0.5, 1 } }

-----------------------------------------
-- the client's trees. v: { pet =, group = }

-- Points that can still be placed.
function J.TalentPointsLeft(v) return (GetUnspentTalentPoints(false, v.pet, v.group) or 0) - (GetGroupPreviewTalentPointsSpent(v.pet, v.group) or 0) end

-- Plans that many points in a talent, or takes them back below 0, one at a time as the game's own window does.
local function plan(tab, index, v, points)
	for _ = 1, math.abs(points) do AddPreviewTalentPoints(tab, index, points < 0 and -1 or 1, v.pet, v.group) end
end

-- A click on a talent of a live tree: a point planned or taken back, or every one it can. False when nothing can be planned there.
function J.PlanTalent(t, v, back, all)
	if not t.live or not t.live.active then return false end
	local _, _, _, _, learned, most, _, _, rank = GetTalentInfo(t.live.tab, t.index, false, v.pet, v.group)
	plan(t.live.tab, t.index, v, back and -(all and rank - learned or 1) or all and math.min(most - rank, J.TalentPointsLeft(v)) or 1)
	return true
end

-- Takes back what is planned in one tree, the lowest row first, because the game keeps a point that another one rests on; again while that frees more.
function J.ClearTalentPlan(tab, v)
	local before
	repeat
		local rows, total = {}, 0
		for i = 1, GetNumTalents(tab, false, v.pet) or 0 do
			local has, _, tier, _, learned, _, _, _, rank = GetTalentInfo(tab, i, false, v.pet, v.group)
			if has and rank > learned then
				table.insert(rows, { index = i, tier = tier, points = rank - learned })
				total = total + rank - learned
			end
		end
		if total == 0 or total == before then break end
		before = total
		table.sort(rows, function (a, b) return a.tier > b.tier end)
		for _, r in ipairs(rows) do plan(tab, r.index, v, -r.points) end
	until false
end

local asked, before = 0, nil
function J.PreviewTalents(frame)
	frame:HookScript("OnShow", function (self)
		if self.previewing then return end
		self.previewing = true
		if asked == 0 then before = GetCVar("previewTalents") or "0" end
		asked = asked + 1
		SetCVar("previewTalents", "1")
	end)
	frame:HookScript("OnHide", function (self)
		if not self.previewing then return end
		self.previewing = nil
		asked = asked - 1
		if asked == 0 then SetCVar("previewTalents", before) end
	end)
end

-- A tree as tree:Set takes it: { tab, name, icon, art, spent, planned, active, talents }, a talent { index, icon, tier, column, rank, most, open, needs = { { tier, column } }, tip(), link() }.
function J.LiveTalentTree(tab, v, active)
	local name, icon, spent, art, planned = GetTalentTabInfo(tab, false, v.pet, v.group)
	local tree = { tab = tab, name = name, icon = icon, art = art, spent = (spent or 0) + (planned or 0), planned = planned or 0, active = active, talents = {} }
	local points = J.TalentPointsLeft(v)
	for i = 1, GetNumTalents(tab, false, v.pet) or 0 do
		local has, texture, tier, column, _, most, _, _, rank, meets = GetTalentInfo(tab, i, false, v.pet, v.group)
		if has then
			local t = { live = tree, index = i, icon = texture, tier = tier, column = column, rank = rank, most = most, needs = {} }
			t.open = not ((points <= 0 or not active) and rank == 0) and (tier - 1) * (v.pet and 3 or 5) <= tree.spent
			local needs = { GetTalentPrereqs(tab, i, false, v.pet, v.group) }
			for n = 1, #needs, 4 do
				if not needs[n + 3] then t.open = false end
				table.insert(t.needs, { needs[n], needs[n + 1] })
			end
			t.met = t.open
			t.open = t.open and meets and true or false
			t.tip = function () GameTooltip:SetTalent(tab, i, false, v.pet, v.group, true) end
			t.link = function () return GetTalentLink(tab, i, false, v.pet, v.group, true) end
			table.insert(tree.talents, t)
		end
	end
	return tree
end

-- The tree of a pet that is away, with what it learned. pet: J.Pets' own.
local ART = { [0] = "HunterPetFerocity", [1] = "HunterPetTenacity", [2] = "HunterPetCunning" }
function J.StoredTalentTree(pet)
	local list, spent, name = J.Pets.TalentsOf(pet)
	if not list then return nil end
	local index = J.Pets.Family(pet.family).tree
	local tree = { name = name, art = ART[index], spent = spent, planned = 0, active = true, talents = {} }
	local byId = {}
	for _, e in ipairs(list) do byId[e.talent.id] = e end
	for i, e in ipairs(list) do
		local spell = e.talent.ranks[math.max(1, e.rank)]
		local _, _, icon = GetSpellInfo(spell)
		local t = { index = i, id = e.talent.id, icon = icon or "Interface\\Icons\\INV_Misc_QuestionMark", tier = e.talent.row + 1, column = e.talent.col + 1, rank = e.rank, most = #e.talent.ranks, open = e.rank > 0, met = e.rank > 0, needs = {} }
		local needs = e.talent.needs and byId[e.talent.needs]
		if needs then table.insert(t.needs, { needs.talent.row + 1, needs.talent.col + 1 }) end
		t.tip = function ()
			GameTooltip:SetHyperlink("spell:" .. spell)
			GameTooltip:AddLine("Rank " .. e.rank .. "/" .. t.most, 1, 1, 1)
			if needs then GameTooltip:AddLine("Needs " .. (GetSpellInfo(needs.talent.ranks[1]) or "another talent"), 0.7, 0.7, 0.7) end
		end
		t.link = function () return GetSpellLink(spell) end
		table.insert(tree.talents, t)
	end
	return tree
end

-----------------------------------------
-- the tree

local function makeTalent(tree, o)
	local b = CreateFrame("Button", nil, tree)
	b:SetSize(ICON, ICON)
	b:SetFrameLevel(tree:GetFrameLevel() + 3)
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
	-- What a set would change: a colored edge, and "2 > 5" on a plate of its own.
	b.plate = b:CreateTexture(nil, "OVERLAY")
	b.plate:SetTexture(0, 0, 0, 0.9)
	b.plate:SetSize(34, 13)
	b.plate:SetPoint("BOTTOM", b, "BOTTOM", 0, -7)
	b.change = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	b.change:SetPoint("CENTER", b.plate, "CENTER", 0, 0)
	b.edge = b:CreateTexture(nil, "OVERLAY")
	b.edge:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
	b.edge:SetBlendMode("ADD")
	b.edge:SetSize(62, 62)
	b.edge:SetPoint("CENTER", b, "CENTER", 0, 0)
	local glow = b:CreateTexture(nil, "HIGHLIGHT")
	glow:SetAllPoints(b)
	glow:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
	glow:SetBlendMode("ADD")
	b.found = b:CreateTexture(nil, "OVERLAY")
	b.found:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
	b.found:SetBlendMode("ADD")
	b.found:SetVertexColor(1, 0.82, 0)
	b.found:SetSize(66, 66)
	b.found:SetPoint("CENTER", b, "CENTER", 0, 0)
	function b.tip(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		self.talent.tip()
		if o.tip then o.tip(self, self.talent) end
		GameTooltip:Show()
	end
	b:SetScript("OnEnter", b.tip)
	b:SetScript("OnLeave", function () GameTooltip:Hide() end)
	-- At the press, not the release: a quick series of clicks loses none.
	b:RegisterForClicks("LeftButtonDown", "RightButtonDown")
	b:SetScript("OnClick", function (self, button)
		if IsModifiedClick("CHATLINK") then
			J.LinkInChat(self.talent.link())
			return
		end
		o.click(self.talent, button == "RightButton", IsControlKeyDown())
	end)
	return b
end

-- o: width, height, left and top: where the first talent stands; head: with the tree's icon, name, and points at the top, and undo(tree) behind the arrow that takes its plan back; tip(b, talent) adds to a hover; click(talent, back, all).
function J.CreateTalentTree(parent, o)
	local tree = o.head and J.CreateCard(parent) or CreateFrame("Frame", nil, parent)
	tree:SetSize(o.width, o.height)
	-- The game's picture of the tree, in its four pieces, cut where the game's own window cuts it.
	tree.art = {}
	local edge = o.head and 4 or 0
	local w, h = (o.width - 2 * edge) / ART_WIDTH, (o.height - 2 * edge) / ART_HEIGHT
	for _, piece in ipairs({ { "TopLeft", 0, 0, 256, 256, 1, 1 }, { "TopRight", 256, 0, 44, 256, 44 / 64, 1 }, { "BottomLeft", 0, 256, 256, 75, 1, 75 / 128 }, { "BottomRight", 256, 256, 44, 75, 44 / 64, 75 / 128 } }) do
		local t = tree:CreateTexture(nil, "BORDER")
		t:SetPoint("TOPLEFT", tree, "TOPLEFT", edge + piece[2] * w, -edge - piece[3] * h)
		t:SetSize(piece[4] * w, piece[5] * h)
		t:SetTexCoord(0, piece[6], 0, piece[7])
		t:SetAlpha(0.55)
		tree.art[piece[1]] = t
	end
	if o.head then
		tree.icon = tree:CreateTexture(nil, "ARTWORK")
		tree.icon:SetSize(20, 20)
		tree.icon:SetPoint("TOPLEFT", tree, "TOPLEFT", 10, -8)
		tree.title = tree:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		tree.title:SetPoint("LEFT", tree.icon, "RIGHT", 6, 0)
		tree.title:SetSize(o.width - 90, 14)
		tree.title:SetJustifyH("LEFT")
		tree.spent = tree:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		tree.spent:SetPoint("TOPRIGHT", tree, "TOPRIGHT", -12, -11)
		tree.undo = CreateFrame("Button", nil, tree)
		tree.undo:SetSize(18, 18)
		tree.undo:SetPoint("RIGHT", tree.spent, "LEFT", -6, 0)
		tree.undo:SetNormalTexture("Interface\\PaperDollInfoFrame\\UI-GearManager-Undo")
		tree.undo:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
		tree.undo:SetScript("OnClick", function () o.undo(tree) end)
		J.SetTooltip(tree.undo, "Clear the plan of this tree")
	end
	tree.talents = J.CreatePool(function () return makeTalent(tree, o) end)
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

	-- The middle of a talent's place.
	local function middle(tier, column) return o.left + (column - 1) * STEP_X + ICON / 2, o.top + (tier - 1) * STEP_Y + ICON / 2 end

	-- A line from the talent (fromTier, fromColumn) to the one that needs it, across first and then down as the game draws it, or down first where a talent stands in the way.
	local function connect(taken, fromTier, fromColumn, tier, column, met)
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

	-- data: a tree of J.LiveTalentTree or J.StoredTalentTree. A page may add wantSpent and each talent's want, the ranks of a set laid over it, and found, for the talent to light up.
	function tree:Set(data)
		for piece, t in pairs(self.art) do
			t:SetTexture("Interface\\TalentFrame\\" .. (data.art or "MageFire") .. "-" .. piece)
			t:SetDesaturated(not data.active)
		end
		if o.head then
			self.icon:SetTexture(data.icon)
			self.title:SetText(data.name or "")
			self.spent:SetText(data.wantSpent and data.wantSpent ~= data.spent and data.spent .. " > |cffffffff" .. data.wantSpent .. "|r" or data.spent)
			J.SetShown(self.undo, data.active and data.planned > 0)
		end
		self.talents.used = 0 -- not Reset: a talent that hides for a moment loses the click and the hover on it
		self.lines:Reset()
		self.heads:Reset()
		local taken = {}
		for _, t in ipairs(data.talents) do taken[t.tier * 10 + t.column] = true end
		for _, t in ipairs(data.talents) do
			local b = self.talents:Get()
			local rank, want, open = t.rank, t.want, t.open
			b.talent, b.index = t, t.index
			local x, y = middle(t.tier, t.column)
			b:ClearAllPoints()
			b:SetPoint("CENTER", self, "TOPLEFT", x, -y)
			b.icon:SetTexture(t.icon)
			for _, n in ipairs(t.needs) do connect(taken, n[1], n[2], t.tier, t.column, t.met) end
			b.icon:SetDesaturated(not open)
			if open and rank < t.most then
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
			local differs = want and want ~= rank
			J.SetShown(b.rank, (open or rank > 0) and (not want or rank > 0 and not differs))
			J.SetShown(b.border, (open or rank > 0) and (not want or rank > 0 and not differs))
			b.want, b.has, b.most = want, rank, t.most
			J.SetShown(b.plate, differs)
			J.SetShown(b.change, differs)
			J.SetShown(b.edge, differs)
			b:SetAlpha(not want and 1 or differs and 1 or rank > 0 and 0.6 or 0.3)
			if want then b.icon:SetDesaturated(rank == 0 and want == 0) end
			if differs then
				local r, g, bl = 0.2, 1, 0.2
				if want < rank then r, g, bl = 1, 0.3, 0.25 end
				b.change:SetText(rank .. " > " .. want)
				b.change:SetTextColor(r, g, bl)
				b.edge:SetVertexColor(r, g, bl)
				b.slot:SetVertexColor(r, g, bl)
			end
			J.SetShown(b.found, t.found)
			if GameTooltip:IsOwned(b) then b:tip() end
		end
		for i = self.talents.used + 1, #self.talents.items do self.talents.items[i]:Hide() end
	end
	return tree
end

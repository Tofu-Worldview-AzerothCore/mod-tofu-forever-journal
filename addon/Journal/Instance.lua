-- An instance's page, in three parts. Left: the way back (Dungeons & Raids > Classic), and a card with the instance's art, its name in the color of the faction whose land its entrance is in, under it whether it is a dungeon or a raid and its levels, how many of its bosses are defeated, and over the name the line with its mode and the number of players; under it the bosses (split into the Dungeon Finder's wings, a check on those killed this lockout, and a yellow one, or one for each faction, on those defeated at least once), its rares, and Generic Drops. A click on the card is the whole instance, a click on a row that boss alone. Middle: the instance's map (TofuInstanceMap.lua, placed as it is) or the picked one's model, large; under it a card with a small model, one sentence of lore, and tips. Right: Overview (Overview.lua), Loot (Loot.lua), and Quests (Quests.lua), always the same three, about what is picked at the left.
--
-- J.view.tab is what the right side shows: "overview", "loot", or "quests". "map" and "abilities" are asked for by pins and links: the first puts the map on the stage and keeps the tab, the second means "overview". J.view.trash = true: Generic Drops is picked. J.view.target = "<instance>:<creature>": a quest mob is picked, one with a name of its own that a quest here wants killed (J.LoadQuestTargets); a pick of anything else drops it. J.view.npc = "<instance>:<C or G><entry>": a quest giver a link asked for, ringed on the map; a pick of a boss, a quest mob, or Generic Drops drops it. JournalCharDB.instanceStage = "model" while the player prefers the model on the stage.
-- J.ctx, for the panes: inst, variant, locked, bosses, boss, trash, target (J.LoadQuestTargets'), status = { inst, value }, scale (J.LoadScale's, or nil), players (how many are looked at when that isn't the group's own number; InstanceScaling.lua), unit (the creature whose model is shown, when it isn't the boss's own).

local J = Journal
local setShown = J.SetShown

local LEFT_WIDTH, RIGHT_WIDTH, PATH_ROW, GAP = 224, 386, 20, 6
local MODEL_WIDTH = 160
local HEADER_HEIGHT = 112
local BOSS_ROW = 30

local page = CreateFrame("Frame", nil, J.pageArea)
page:SetAllPoints(J.pageArea)

-----------------------------------------
-- left: header and boss list

local left = J.CreateInset(page)
left:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -PATH_ROW)
left:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 0, 0)
left:SetWidth(LEFT_WIDTH)

-- The way back: Dungeons & Raids > Classic.
local function pathLink(tip, go)
	local b = CreateFrame("Button", nil, page)
	b:SetHeight(PATH_ROW - 4)
	b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	b.text:SetPoint("LEFT", b, "LEFT", 2, 0)
	J.CreateHighlight(b, 0.3)
	J.SetTooltip(b, tip)
	b:SetScript("OnClick", go)
	function b.Set(text)
		b.text:SetText(text)
		b:SetWidth((b.text:GetStringWidth() or 60) + 4)
	end
	return b
end
local toList = pathLink("Every dungeon and raid.", function () J.OpenDungeonList() end)
toList:SetPoint("TOPLEFT", page, "TOPLEFT", 2, 0)
toList.Set("Dungeons & Raids")
local arrow = page:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
arrow:SetPoint("LEFT", toList, "RIGHT", 3, 0)
arrow:SetText(">")
local expansionOf -- the tier the page is on
local toExpansion = pathLink("The dungeons and raids of this expansion.", function () J.OpenDungeonList(expansionOf) end)
toExpansion:SetPoint("LEFT", arrow, "RIGHT", 3, 0)

local header = CreateFrame("Button", nil, left)
local headerInset = 7 -- the header inside the border of the box
header:SetPoint("TOPLEFT", left, "TOPLEFT", headerInset, -headerInset)
header:SetPoint("TOPRIGHT", left, "TOPRIGHT", -headerInset, -headerInset)
header:SetHeight(HEADER_HEIGHT)
header.art = header:CreateTexture(nil, "BACKGROUND")
header.art:SetAllPoints(header)
header.shade = header:CreateTexture(nil, "BORDER")
header.shade:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT")
header.shade:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT")
header.shade:SetHeight(90)
-- A fade under the line with the mode, the name, the levels, and the bar.
header.shade:SetTexture(0, 0, 0, 1)
header.shade:SetGradientAlpha("VERTICAL", 0, 0, 0, 0.8, 0, 0, 0, 0)
header.crest = header:CreateTexture(nil, "OVERLAY")
header.crest:SetSize(20, 20)
header.crest:SetTexCoord(0, 0.65, 0, 0.62)
header.name = header:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
header.name:SetJustifyH("LEFT") -- a long name takes a second line, upward
header.name:SetShadowOffset(1, -1)
header.kind = header:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall") -- "Raid, level 80"
header.kind:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", 9, 22)
header.kind:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", -8, 22)
header.kind:SetHeight(12)
header.kind:SetJustifyH("LEFT")
header.kind:SetShadowOffset(1, -1)
header.crest:SetPoint("RIGHT", header.name, "LEFT", -3, 0)
header.count = header:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
header.count:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", -8, 7)
header.bar = J.CreateBar(header, 7, true)
header.bar:SetTint(0.25, 0.68, 0.23)
header.bar:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", 9, 9)
header.bar:SetPoint("RIGHT", header.count, "LEFT", -8, 0)
header.lock = J.CreateLock(header, 26)
header.lock:SetPoint("TOPRIGHT", header, "TOPRIGHT", -6, -6)
header:SetScript("OnClick", function ()
	PlaySound("igMainMenuOptionCheckBoxOn")
	J.Show({ boss = false, trash = false, target = false, npc = false })
end)
J.SetTooltip(header, function (tip, self)
	local inst = J.ctx.inst
	if not inst then return end
	tip:SetText(inst.name, 1, 0.82, 0)
	tip:AddLine((inst.raid and "Raid" or "Dungeon") .. ", " .. J.LevelText(inst, J.view.tier):lower(), 1, 1, 1)
	if self.side then tip:AddLine("The entrance is on " .. J.FactionText(self.side) .. " land.", 1, 1, 1) end
	if J.view.boss or J.view.trash or J.view.target then tip:AddLine("Click for the whole " .. (inst.raid and "raid" or "dungeon") .. ".", 0.1, 1, 0.1) end
end)
local modeLine = J.CreateModeLine(header, function (v)
	local inst = J.Instance(J.view.instance)
	JournalCharDB.lastVariant = JournalCharDB.lastVariant or {}
	JournalCharDB.lastVariant[inst.raid and "raid" or "dungeon"] = v.difficulty
	J.Show({ variant = v.id })
end)
do
	local edge = CreateFrame("Frame", nil, header)
	edge:SetPoint("TOPLEFT", header, "TOPLEFT", -2, 2)
	edge:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", 2, -2)
	J.SetBox(edge, 12)
	edge:EnableMouse(false)
	header.edge = edge -- gold while the whole instance is picked
end

local list = J.CreateScrollArea(left)
list:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -6)
list:SetPoint("BOTTOMRIGHT", left, "BOTTOMRIGHT", -26, 6)
list:SetScript("OnMouseWheel", function (self, delta)
	local max = math.max(0, self.content:GetHeight() - self:GetHeight())
	self:SetVerticalScroll(math.max(0, math.min(max, self:GetVerticalScroll() - delta * BOSS_ROW * 2)))
end)

-- The sections: which are closed, by instance and section; and the fights with several bosses that are open, by instance and boss.
local closed, unfolded = {}, {}
J.On("START_OVER", function () wipe(closed) wipe(unfolded) end)
local redrawList
local function makeSection()
	return J.CreateSectionBar(list.content, function (self)
		closed[self.key] = not closed[self.key] or nil
		redrawList()
	end)
end

local function makeBossRow()
	local b = CreateFrame("Button", nil, list.content)
	b:SetHeight(BOSS_ROW)
	b.badge = b:CreateTexture(nil, "ARTWORK")
	b.badge:SetSize(22, 22)
	b.badge:SetPoint("LEFT", b, "LEFT", 4, 0)
	b.num = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	b.num:SetPoint("CENTER", b.badge, "CENTER", 0, 0)
	b.check = b:CreateTexture(nil, "OVERLAY")
	b.check:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
	b.check:SetSize(16, 16)
	b.check:SetPoint("RIGHT", b, "RIGHT", -6, 0)
	b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	b.text:SetPoint("LEFT", b.badge, "RIGHT", 6, 0)
	-- Tofu: defeated at least once: Horde's and Alliance's check on the account view, the view's own on the others.
	b.before = {}
	for i = 1, 2 do
		local t = b:CreateTexture(nil, "OVERLAY")
		t:SetTexture("Interface\\AchievementFrame\\UI-Achievement-Criteria-Check")
		t:SetTexCoord(0, 0.65625, 0, 1)
		t:SetSize(14, 11)
		t:SetPoint("RIGHT", b.check, "LEFT", -2 - (2 - i) * 15, 0)
		b.before[i] = t
	end
	b.tag = J.CreateTag(b) -- Tofu: what sets it apart: Quest, Summoned, Progression, or when it comes
	b.tag:SetPoint("TOPLEFT", b.text, "BOTTOMLEFT", 0, -1)
	b.text:SetPoint("RIGHT", b.before[1], "LEFT", -4, 0)
	b.text:SetHeight(26) -- two lines at most, as many as the row holds
	b.text:SetJustifyH("LEFT")
	b.selected = b:CreateTexture(nil, "BORDER")
	b.selected:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
	b.selected:SetBlendMode("ADD")
	b.selected:SetVertexColor(1, 0.82, 0, 0.8)
	b.selected:SetAllPoints(b)
	J.CreateHighlight(b, 0.35)
	-- Tofu: opens a fight that has several bosses. A click on the row picks the fight and opens it, and a second one closes it.
	b.fold = CreateFrame("Button", nil, b)
	b.fold:SetSize(20, 24)
	b.fold:SetPoint("RIGHT", b, "RIGHT", -1, 0)
	b.fold.caret = b.fold:CreateTexture(nil, "ARTWORK")
	b.fold.caret:SetSize(J.CARET_SIZE, J.CARET_SIZE)
	b.fold.caret:SetPoint("CENTER", b.fold, "CENTER", 0, 0)
	b.fold:SetScript("OnClick", function ()
		PlaySound("igMainMenuOptionCheckBoxOn")
		unfolded[b.foldKey] = not unfolded[b.foldKey] or nil
		redrawList()
	end)
	b.fold:Hide()
	-- key: what unfolded knows the fight by, nil for a row that doesn't open
	function b.SetFold(key)
		b.foldKey = key
		setShown(b.fold, key ~= nil)
		if key then J.SetCaret(b.fold.caret, unfolded[key] or false) end
		b.check:SetPoint("RIGHT", b, "RIGHT", key and -22 or -6, 0)
	end
	b:SetScript("OnEnter", function (self)
		local inst, view = J.Instance(J.view.instance), J.ViewFor("dungeons")
		if self.tip then
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(self.text:GetText() or "")
			GameTooltip:AddLine(self.tip, 1, 1, 1, true)
			GameTooltip:Show()
			return
		end
		if not inst or not self.boss then return end
		local counted = J.BossDefeated(inst, self.boss, "E") ~= nil
		if not counted and not self.boss.how then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(self.boss.name)
		if self.boss.how then GameTooltip:AddLine(self.boss.how, 1, 1, 1, true) end
		local stage, red = J.BossStageText(self.boss), J.LOCK_LINE_COLOR
		if stage then GameTooltip:AddLine(stage, red[1], red[2], red[3]) end
		for _, f in ipairs(not counted and {} or view == "E" and J.BossTwoSided(inst, self.boss) and { "H", "A" } or { view }) do
			local done = J.BossDefeated(inst, self.boss, f)
			GameTooltip:AddDoubleLine(J.FACTION_NAME[f] or f == "E" and "Your account" or "This character", done and "Defeated" or "Not defeated yet", 1, 0.82, 0, done and 0.25 or 0.6, done and 1 or 0.6, done and 0.25 or 0.6)
		end
		if self.check:IsShown() then GameTooltip:AddLine("Killed in the current lockout.", 1, 1, 1) end
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function () GameTooltip:Hide() end)
	J.HoverWhole(b, { b.text })
	b:SetScript("OnClick", function (self)
		PlaySound("igMainMenuOptionCheckBoxOn")
		if self.go then self.go() return end
		local ctx = J.ctx
		local again = ctx.boss == self.boss and not ctx.member
		if self.foldKey then unfolded[self.foldKey] = not (again and unfolded[self.foldKey]) or nil end
		if ctx.member then ctx.member, ctx.unit = nil, nil end
		if again and self.foldKey then redrawList() return end
		J.Show({ boss = self.boss.key, trash = false, target = false })
	end)
	return b
end

local sections = J.CreatePool(makeSection)
local bossRows = J.CreatePool(makeBossRow)

-----------------------------------------
-- right: tabs and their panes

local right = CreateFrame("Frame", nil, page)
right:SetPoint("TOPRIGHT", page, "TOPRIGHT", 0, 0)
right:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, 0)
right:SetWidth(RIGHT_WIDTH)

local TARGET_TABS = { { "overview", "overview" } } -- of a quest mob: no loot of its own is known, and its quests are in Overview
local TABS = { { "overview", "overview" }, { "loot", "loot" }, { "quests", "quests" } }
local NO_QUESTS = { TABS[1], TABS[2] } -- of a boss or an instance that no quest is about (Chris, 2026-12-30)
local tabs = J.CreateBossTabs(right, { overview = "Overview", loot = "Loot", quests = "Quests" }, function (tab) J.Show({ tab = tab }) end)
-- What the tabs are about: the pick's name.
local picked = right:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
picked:SetPoint("TOPRIGHT", right, "TOPRIGHT", -6, -9)
picked:SetWidth(RIGHT_WIDTH - 250)
picked:SetHeight(14)
picked:SetJustifyH("RIGHT")

local paneArea = J.CreateInset(right)
paneArea:SetPoint("TOPLEFT", right, "TOPLEFT", 0, -30)
paneArea:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", 0, 0)
J.paneArea = paneArea

-----------------------------------------
-- middle: the stage

local middle = CreateFrame("Frame", nil, page)
middle:SetPoint("TOPLEFT", page, "TOPLEFT", LEFT_WIDTH + GAP, 0)
middle:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -RIGHT_WIDTH - GAP, 0)
-- The map keeps the shape of the game's own, and what is left under it is the card's.
local stageArea = CreateFrame("Frame", nil, middle)
stageArea:SetPoint("TOPLEFT", middle, "TOPLEFT", 0, 0)
stageArea:SetPoint("TOPRIGHT", middle, "TOPRIGHT", 0, 0)
stageArea:SetHeight(376)
local under = CreateFrame("Frame", nil, middle)
under:SetPoint("TOPLEFT", stageArea, "BOTTOMLEFT", 0, -GAP)
under:SetPoint("BOTTOMRIGHT", middle, "BOTTOMRIGHT", 0, 0)
middle:SetScript("OnSizeChanged", function (_, width, height)
	if not width or width < 100 then return end
	stageArea:SetHeight(math.min(width * J.MAP_HEIGHT / J.MAP_WIDTH, math.max(200, (height or 555) - 130)))
end)

local card = J.CreateCard(under)
card:SetPoint("BOTTOMRIGHT", under, "BOTTOMRIGHT", 0, 0)
card:SetPoint("TOPLEFT", under, "TOPLEFT", 0, 0)
card.model = CreateFrame("Frame", nil, card)
card.model:SetPoint("TOPLEFT", card, "TOPLEFT", 0, 0)
card.model:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 0, 0)
card.model:SetWidth(MODEL_WIDTH)

local stage = J.CreateBossStage(stageArea, {
	card = card.model,
	swap = function ()
		JournalCharDB.instanceStage = JournalCharDB.instanceStage ~= "model" and "model" or nil
		page:Refresh()
	end,
})

-----------------------------------------
-- the card under the map: lore and tips

local notes = J.CreateScrollArea(card)
notes:SetPoint("TOPLEFT", card, "TOPLEFT", MODEL_WIDTH + 8, -8)
notes:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -26, 8)
notes.link = CreateFrame("Button", nil, notes.content)
notes.link:SetSize(84, 14)
notes.link:SetPoint("TOPRIGHT", notes.content, "TOPRIGHT", -2, 0)
notes.link.text = notes.link:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
notes.link.text:SetPoint("RIGHT", notes.link, "RIGHT", -2, 0)
notes.link.text:SetText("Read its lore >")
J.CreateHighlight(notes.link, 0.3)
J.SetTooltip(notes.link, "Opens the lore of this place on Exploration.")
notes.link:SetScript("OnClick", function (self) if self.note then J.OpenLore(self.note.zone, self.note.entry) end end)
notes.name = notes.content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
notes.name:SetPoint("TOPLEFT", notes.content, "TOPLEFT", 0, 0)
notes.name:SetPoint("RIGHT", notes.link, "LEFT", -6, 0)
notes.name:SetHeight(14)
notes.name:SetJustifyH("LEFT")
local function noteText()
	local fs = notes.content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	fs:SetJustifyH("LEFT")
	fs:SetSpacing(2)
	return fs
end
notes.lore = noteText()
local TIPS = { { "bring", "Bring", { 0.5, 0.84, 0.48 } }, { "watch", "Watch", { 1, 0.6, 0.48 } }, { "loot", "Loot", { 0.56, 0.78, 1 } } }
for _, t in ipairs(TIPS) do
	t.name, t.text = noteText(), noteText()
	t.name:SetTextColor(unpack(t[3]))
end

local function drawNotes(inst, variant)
	local note = J.InstanceNote(inst) or {}
	local shown = { bring = note.bring, watch = note.watch }
	local function lay()
		local width, y = math.max(200, (notes:GetWidth() or 340) - 4), 19
		local function put(fs, x, w, text)
			fs:ClearAllPoints()
			fs:SetPoint("TOPLEFT", notes.content, "TOPLEFT", x, -y)
			fs:SetWidth(w)
			fs:SetText(text)
		end
		put(notes.lore, 0, width, note.lore or "")
		if note.lore then y = y + J.TextHeight(notes.lore, width) + 5 end
		for _, t in ipairs(TIPS) do
			local text = shown[t[1]]
			setShown(t.name, text ~= nil)
			setShown(t.text, text ~= nil)
			if text then
				put(t.name, 0, 44, t[2])
				put(t.text, 46, width - 46, text)
				y = y + J.TextHeight(t.text, width - 46) + 4
			end
		end
		notes:SetContentHeight(y)
	end
	notes.name:SetText(inst.name)
	notes.link.note = note.zone and note or nil
	setShown(notes.link, note.zone ~= nil)
	if notes.about ~= inst then
		notes.about = inst
		notes:ScrollToTop()
	end
	lay()
	J.LoadLoot(inst, "all", variant, function (items)
		if J.ctx.inst ~= inst or J.ctx.variant ~= variant then return end
		shown.loot = J.LootTip(items)
		lay()
	end)
end

local panes, mapPane = {}, nil
-- whole = true: the pane has a frame of its own and lies on the area's.
function J.RegisterPane(key, pane, whole)
	local host, pad = key == "map" and stage.host or paneArea, (whole or key == "map") and 0 or 6
	pane:SetParent(host)
	pane:ClearAllPoints()
	pane:SetPoint("TOPLEFT", host, "TOPLEFT", pad, -pad)
	pane:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", -pad, pad)
	pane:Hide()
	if key == "map" then mapPane = pane else panes[key] = pane end
end

-----------------------------------------
-- refresh

local function pickVariant(inst)
	local v = J.view
	local options = J.VariantsFor(inst, v.tier)
	if #options == 0 then options = inst.variants end
	for _, o in ipairs(options) do
		if o.id == v.variant then return o end
	end
	-- The difficulty picked last time for this kind of instance, if open; else the first open one.
	local last = JournalCharDB.lastVariant and JournalCharDB.lastVariant[inst.raid and "raid" or "dungeon"]
	if last then
		for _, o in ipairs(options) do
			if o.difficulty == last and not J.IsLocked(o) then return o end
		end
	end
	for _, o in ipairs(options) do
		if not J.IsLocked(o) then return o end
	end
	return options[1]
end

-- The room of a boss's name, between its badge and the checks at the right.
local function nameRoom(b) return b:GetWidth() - 89 - (b.foldKey and 16 or 0) end

-- Tofu: the word under a boss's name, or nil for none; returns how high the row is with it. The name keeps the row's width, on two lines when it needs them.
local function setTag(b, text)
	setShown(b.tag, text ~= nil)
	J.FitText(b.text, b.text:GetText(), math.huge, GameFontHighlight) -- a member's row before may have made it smaller
	local lines, height = 26, BOSS_ROW
	if text then
		b.tag:Set(text)
		lines = J.TextWidth(b.text:GetText(), GameFontHighlight) > nameRoom(b) and 26 or 14
		height = lines + J.TAG_HEIGHT + 7
	end
	b.text:SetHeight(lines)
	b.text:SetPoint("LEFT", b.badge, "RIGHT", 6, text and (J.TAG_HEIGHT + 1) / 2 or 0)
	b:SetHeight(height)
	return height
end

-- Tofu: which of a boss row's yellow checks show, and their colors.
local function paintBefore(b, inst)
	local view = J.ViewFor("dungeons")
	for i, f in ipairs(view == "E" and J.BossTwoSided(inst, b.boss) and { "H", "A" } or { false, view }) do
		local rgb = J.FACTION_RGB[f]
		b.before[i]:SetVertexColor(rgb and rgb[1] or 1, rgb and rgb[2] or 1, rgb and rgb[3] or 1)
		setShown(b.before[i], f and J.BossDefeated(inst, b.boss, f) or false)
	end
end

local ctx = {}
J.ctx = ctx
local MEMBER_ROW = 22

local trashCount -- how many trash drops the mode has; nil while unknown
local targets -- the quest mobs of the instance and its mode; nil while unknown
local opened -- what was picked at the last draw: a new pick opens its section

local function layoutBosses(inst, bosses, variant, st)
	sections:Reset()
	bossRows:Reset()
	local y = 0
	local width = math.max(100, list:GetWidth() - 4)
	local currentWing, open
	local number = 0
	local killedCount, total = 0, 0
	local pick = (J.view.boss or "") .. ":" .. (J.view.target or "")
	-- The bar of a section, at y; returns whether the section is open. mine: what is picked is in it.
	local function section(key, name, figure, mine)
		local s = sections:Get()
		s.key = inst.id .. ":" .. key
		if mine and pick ~= opened then closed[s.key] = nil end
		s:ClearAllPoints()
		s:SetPoint("TOPLEFT", list.content, "TOPLEFT", 0, -y)
		s:SetWidth(width)
		s:Set(name, figure, not closed[s.key])
		y = y + J.SECTION_BAR + 2
		return not closed[s.key]
	end
	-- A row that isn't a boss: a quest mob, or Generic Drops.
	local function plain(name, icon, note, tip, selected, go, tag)
		local b = bossRows:Get()
		b.boss, b.go, b.tip = nil, go, tip
		b.SetFold(nil)
		b.badge:Show()
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", list.content, "TOPLEFT", 0, -y)
		b:SetWidth(width)
		b.badge:SetTexture(icon)
		b.badge:SetTexCoord(0.07, 0.93, 0.07, 0.93)
		b.badge:SetVertexColor(1, 1, 1)
		b.num:SetText("")
		b.text:SetText(name .. (note and "  |cff9d9d9d" .. note .. "|r" or ""))
		b.text:SetTextColor(1, 1, 1)
		b.check:Hide()
		local height = setTag(b, tag)
		b.before[1]:Hide()
		b.before[2]:Hide()
		setShown(b.selected, selected)
		y = y + height
	end
	-- Tofu: one boss of a fight that has several, under the fight's row. Its loot, its quests, and its kill are the fight's.
	local function member(boss, m, like)
		local b = bossRows:Get()
		b.boss, b.tip = nil, nil
		b.go = function () J.PickMember(boss, m.entry) end
		b.SetFold(nil)
		b.badge:Hide()
		b.num:SetText("")
		b.check:Hide()
		b.before[1]:Hide()
		b.before[2]:Hide()
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", list.content, "TOPLEFT", 0, -y)
		b:SetWidth(width)
		b.text:SetText(m.name)
		b.text:SetTextColor(like:GetTextColor())
		setTag(b, nil)
		J.FitText(b.text, m.name, nameRoom(b) - 8, GameFontHighlight, GameFontHighlightSmall)
		b.text:SetHeight(14)
		b.text:SetPoint("LEFT", b.badge, "RIGHT", 14, 0)
		b:SetHeight(MEMBER_ROW)
		setShown(b.selected, J.view.boss == boss.key and ctx.member == m.entry)
		y = y + MEMBER_ROW
	end
	-- Tofu: what comes for a limited time stands under the rares.
	local order = {}
	for _, limited in ipairs({ false, true }) do
		for _, boss in ipairs(bosses) do if (boss.kind == J.BOSS_KIND.LIMITED) == limited then table.insert(order, boss) end end
	end
	local function sectionOf(boss) return boss.rare and "rares" or boss.kind == J.BOSS_KIND.LIMITED and "limited" or boss.wing end
	local counts, mine = {}, nil
	for _, boss in ipairs(order) do
		if J.BossOnVariant(boss, variant) then
			local key = sectionOf(boss)
			counts[key] = (counts[key] or 0) + 1
			if J.view.boss == boss.key then mine = key end
		end
	end
	for _, boss in ipairs(order) do
		if J.BossOnVariant(boss, variant) then
			local limited = boss.kind == J.BOSS_KIND.LIMITED
			local wingKey = sectionOf(boss)
			if wingKey ~= currentWing then
				currentWing = wingKey
				local wing = not boss.rare and not limited and inst.wings[boss.wing + 1] or nil
				local levels = wing and (wing.minLevel == wing.maxLevel and wing.minLevel or wing.minLevel .. "-" .. wing.maxLevel)
				open = section(wingKey, limited and "Limited Time" or boss.rare and "Rares" or wing and wing.name or "Bosses", (levels and "|cff808080" .. levels .. "|r  " or "") .. counts[wingKey], mine == wingKey)
			end
			if not boss.rare then number, total = number + 1, total + 1 end
			local killed = J.Killed(st, variant, boss)
			if killed then killedCount = killedCount + 1 end
			if open then
				local b = bossRows:Get()
				b.boss, b.go, b.tip = boss, nil, nil
				local fold = boss.members and inst.id .. ":" .. boss.key or nil
				b.SetFold(fold)
				b.badge:Show()
				b.badge:SetTexCoord(0, 1, 0, 1)
				b:ClearAllPoints()
				b:SetPoint("TOPLEFT", list.content, "TOPLEFT", 0, -y)
				b:SetWidth(width)
				if boss.rare then
					b.badge:SetTexture("Interface\\TargetingFrame\\UI-TargetingFrame-Skull")
					b.badge:SetVertexColor(0.75, 0.75, 1)
					b.num:SetText("")
				else
					b.badge:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
					b.badge:SetVertexColor(0.25, 0.18, 0.05)
					b.num:SetText(number)
				end
				b.text:SetText(boss.name)
				local height = setTag(b, limited and "Limited" or J.BossTag(boss))
				if limited then J.WhenEvent(boss.event, function (when, on) if b.boss == boss and when then setTag(b, on and "|cff66ff66On now|r" or when) end end) end
				paintBefore(b, inst)
				setShown(b.check, killed)
				if killed or J.BossStageText(boss) then b.text:SetTextColor(0.6, 0.6, 0.6) else b.text:SetTextColor(1, 1, 1) end
				setShown(b.selected, J.view.boss == boss.key and not ctx.member)
				y = y + height
				for _, m in ipairs(fold and unfolded[fold] and boss.members or {}) do member(boss, m, b.text) end
			end
		end
	end
	local target = J.view.target
	if targets and #targets > 0 and section("quests", "Quests", #targets, target ~= nil) then
		for _, t in ipairs(targets) do
			plain(t.name, "Interface\\Icons\\Ability_DualWield", nil, "A quest wants it killed.", target == inst.id .. ":" .. t.creature, function () J.Show({ boss = false, trash = false, target = inst.id .. ":" .. t.creature, tab = "overview" }) end, t.outside and "Outside" or nil)
		end
	end
	opened = pick
	if (trashCount or 0) > 0 then
		plain("Generic Drops", "Interface\\Icons\\INV_Misc_Bag_10", trashCount, "What only the other creatures in here drop: nothing a boss or a rare of it has, and no world drops.", J.view.trash and true or false, function () J.Show({ boss = false, trash = true, target = false, tab = "loot" }) end)
	end
	list:SetContentHeight(y)
	return killedCount, total
end


-- Whose model is on the card: the picked one's, or with nothing picked the last boss's.
local function modelOf()
	if ctx.boss then return ctx.boss end
	if ctx.target then return { name = ctx.target.name, display = ctx.target.creature } end
	local last
	for _, b in ipairs(ctx.bosses or {}) do if not b.rare and b.kind == 0 and (b.display or 0) > 0 and J.BossOnVariant(b, ctx.variant) then last = b end end
	return last
end

local function refreshStage()
	local who, inst = modelOf(), ctx.inst
	local model = who and (who.display or 0) > 0
	-- the creature of the fight that is looked at
	local onMap = stage.Show({ name = who and who.name, creature = model and (ctx.boss and ctx.unit or who.display) or nil, locked = ctx.locked, map = J.HasInstanceMap(inst), model = JournalCharDB.instanceStage == "model" })
	if mapPane then
		setShown(mapPane, onMap)
		if onMap then mapPane:Refresh(ctx) end
	end
	drawNotes(inst, ctx.variant)
end

-- A click on a creature's name on Overview shows its model.
function J.PickUnit(creature)
	ctx.unit = creature
	page:Refresh()
end

-- Picks one boss of a fight that has several: its model, and it alone in Overview.
function J.PickMember(boss, creature)
	if ctx.boss ~= boss then J.Show({ boss = boss.key, trash = false, target = false }) end
	ctx.member, ctx.unit = creature, creature
	page:Refresh()
end

local function refreshPane()
	local v = J.view
	refreshStage()
	for key, pane in pairs(panes) do
		if key == v.tab then pane:Show() ; if pane.Refresh then pane:Refresh(ctx) end else pane:Hide() end
	end
end

local hasQuests = {} -- by what is picked: whether any quest is about it; nil while unknown

function page:Refresh()
	local v = J.view
	local inst = J.Instance(v.instance)
	if not inst then return end

	local variant = pickVariant(inst)
	if not variant then return end
	v.variant = variant.id

	-- "map" and "abilities" were tabs of their own.
	if v.tab == "map" then
		JournalCharDB.instanceStage = nil
		v.tab = v.side
	end
	if v.target and (v.boss or v.trash or v.target:match("^%d+") ~= tostring(inst.id)) then v.target = nil end
	if v.npc and (v.boss or v.trash or v.target or v.npc:match("^%d+") ~= tostring(inst.id)) then v.npc = nil end
	local about = inst.id .. ":" .. (v.tier or "") .. ":" .. (v.boss or "")
	if v.target or v.tab ~= "loot" and v.tab ~= "quests" or v.tab == "quests" and hasQuests[about] == false then v.tab = "overview" end
	v.side = v.tab

	J.SetInstanceArt(header.art, inst, LEFT_WIDTH - 2 * headerInset, HEADER_HEIGHT)
	expansionOf = v.tier or inst.expansion
	toExpansion.Set(J.EXPANSIONS[expansionOf + 1].name)
	local low, high = J.TierLevels(inst, v.tier)
	header.side = J.InstanceSide(inst)
	local indent = header.side and 32 or 9
	header.name:SetText(inst.name)
	header.name:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", indent, 37)
	header.name:SetWidth(LEFT_WIDTH - 2 * headerInset - indent - 8)
	header.kind:SetText((inst.raid and "Raid" or "Dungeon") .. ", level " .. (low == high and low or low .. "-" .. high))
	setShown(header.crest, header.side ~= nil)
	if header.side then
		header.crest:SetTexture(J.FACTION_CREST[header.side])
		header.name:SetTextColor(unpack(J.FACTION_RGB[header.side]))
	else
		header.name:SetTextColor(1, 0.82, 0)
	end
	local done, total = J.BossCount(inst, J.ViewFor("dungeons"))
	header.count:SetText(done and J.Count(done, total) .. " " .. J.BossCountName(inst):lower() or "")
	setShown(header.bar, done ~= nil)
	header.bar:SetCount(done, total)
	if v.boss or v.trash or v.target then header.edge:SetBackdropBorderColor(0.7, 0.6, 0.35, 1) else header.edge:SetBackdropBorderColor(1, 0.82, 0, 1) end
	J.LoadBossKills(function () end, true)
	-- Gray and padlocked for the character that is looked at alone, as in the list.
	local locked = J.ViewFor("dungeons") == "C" and J.IsLocked(variant)
	setShown(header.lock, locked)
	header.art:SetDesaturated(locked)

	if ctx.inst ~= inst or ctx.variant ~= variant then ctx.scale, ctx.players, trashCount, targets = nil, nil, nil, nil end
	ctx.inst, ctx.variant, ctx.locked, ctx.trash = inst, variant, locked, v.trash and true or nil
	modeLine:SetPoint("BOTTOMLEFT", header.name, "TOPLEFT", 9 - indent, 2) -- over the crest, in line with the levels
	modeLine.Set(inst, variant, v.tier, ctx.scale)
	local function current() return J.view.instance == inst.id and ctx.variant == variant end
	J.LoadBosses(inst, function (bosses)
		if not current() then return end
		bosses = bosses or {}
		ctx.bosses = bosses
		local before = ctx.boss
		ctx.boss = nil
		for _, b in ipairs(bosses) do
			if b.key == v.boss then ctx.boss = b end
		end
		if v.boss and not ctx.boss then v.boss = nil end
		if ctx.boss ~= before then ctx.unit, ctx.member = nil, nil end
		ctx.target = nil
		for _, t in ipairs(v.target and targets or {}) do if inst.id .. ":" .. t.creature == v.target then ctx.target = t end end
		if v.target and targets and not ctx.target then v.target = nil end
		-- Tofu: no Quests tab without a quest. While the answer is awaited it is there only when it is open.
		local function drawTabs()
			local quests = hasQuests[about]
			if quests == nil then quests = v.tab == "quests" end
			tabs.Set(v.target and TARGET_TABS or quests and TABS or NO_QUESTS, v.tab)
		end
		drawTabs()
		local picks = J.view.boss
		if not v.target then
			J.LoadQuestsAbout(inst, v.tier, ctx.boss, function (quests)
				local has = quests == nil or #quests > 0
				if hasQuests[about] == has then return end
				hasQuests[about] = has
				if not current() or J.view.boss ~= picks then return end
				if v.tab == "quests" and not has then page:Refresh() else drawTabs() end
			end)
		end
		local name = ctx.boss and ctx.boss.name
		for _, m in ipairs(ctx.boss and ctx.boss.members or {}) do if m.entry == ctx.member then name = m.name end end
		picked:SetText(ctx.trash and "Generic Drops" or ctx.target and ctx.target.name or name or inst.name)
		local function rows() ctx.killed, ctx.total = layoutBosses(inst, bosses, variant, ctx.status and ctx.status.inst == inst.id and ctx.status.value or nil) end
		redrawList = rows
		rows()
		refreshPane()
		J.LoadStatus(inst, function (st)
			if not current() or not st then return end
			ctx.status = { inst = inst.id, value = st }
			rows()
			J.Fire("STATUS", st)
		end)
		J.LoadScale(inst, variant, function (scale)
			if not current() or not scale or ctx.scale == scale then return end
			ctx.scale = scale
			modeLine.Set(inst, variant, v.tier, scale)
			if v.tab == "overview" and panes.overview then panes.overview:Refresh(ctx) end
		end)
		if not targets then
			J.LoadQuestTargets(inst, variant, function (found)
				if not current() or targets then return end
				targets = found
				if v.target then page:Refresh() else rows() end
			end)
		end
		J.LoadTrash(inst, variant, function (items)
			local n = items and #items or 0
			if not current() or n == trashCount then return end
			trashCount = n
			rows()
		end)
	end)
end

J.On("CACHE_RESET", function () wipe(hasQuests) end)
J.On("PLAYERS", function () if page:IsVisible() and ctx.inst then modeLine.Set(ctx.inst, ctx.variant, J.view.tier, ctx.scale) end end)
J.On("GROUP_SIZE", function () if page:IsVisible() then page:Refresh() end end)
J.On("BOSS_KILLS", function () if page:IsShown() then page:Refresh() end end)
J.On("MASTER_VIEW", function () if page:IsShown() then page:Refresh() end end)
J.On("STATUS_STALE", function () if page:IsShown() then page:Refresh() end end)
J.On("ITEM_INFO", function ()
	if not page:IsVisible() or not ctx.inst then return end
	local pane = panes[J.view.tab]
	if pane and pane.Refresh then pane:Refresh(ctx) end
end)

J.RegisterPage("instance", page)

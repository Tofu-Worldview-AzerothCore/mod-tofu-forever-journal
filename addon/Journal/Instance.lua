-- An instance's page, in three parts. Left: a way back to the list, the instance's art with its name, levels, count, and the button for its mode, over what can be picked: About, the bosses (split into the Dungeon Finder's wings, a check on those killed this lockout, and a yellow one, or one for each faction, on those defeated at least once), its rares, and Trash drops. Middle: the stage, with the instance's map (TofuInstanceMap.lua, placed as it is) or the picked one's model, and a button that swaps them; over the map the model is a small one in the corner. Under it a strip with the fight's phases. Right: About, Fight, or Where (Overview.lua), Loot (Loot.lua), and Quests (Quests.lua), whose list takes the stage's room too.
--
-- J.view.tab is what the right side shows: "overview", "loot", or "quests". "map" and "abilities" are asked for by pins and links, and mean the map on the stage and "overview". J.view.trash = true: Trash drops is picked. JournalCharDB.instanceStage = "model" while the player prefers the model on the stage.
-- J.ctx, for the panes: inst, variant, locked, bosses, boss, trash, status = { inst, value }, scale (J.LoadScale's, or nil), unit (the creature whose model is shown, when it isn't the boss's own), phase (the one picked under the stage).

local J = Journal
local setShown = J.SetShown

local LEFT_WIDTH, RIGHT_WIDTH, BACK_ROW = 236, 346, 24
local HEADER_HEIGHT = 112
local BOSS_ROW = 30
local WING_ROW = 22

local page = CreateFrame("Frame", nil, J.pageArea)
page:SetAllPoints(J.pageArea)

-----------------------------------------
-- left: header and boss list

local left = J.CreateInset(page)
left:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -BACK_ROW - 2)
left:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 0, 0)
left:SetWidth(LEFT_WIDTH)

local toList = J.CreateButton(page, "All dungeons and raids", LEFT_WIDTH, BACK_ROW - 2)
toList:SetPoint("TOPLEFT", page, "TOPLEFT", 0, 0)
toList:SetScript("OnClick", function () J.Show({ page = "home" }) end)

local header = CreateFrame("Button", nil, left)
-- Without DragonUI the options box's border is wider, so the header's own edge sits further in.
local headerInset = J.dragon and 5 or 7
header:SetPoint("TOPLEFT", left, "TOPLEFT", headerInset, -headerInset)
header:SetPoint("TOPRIGHT", left, "TOPRIGHT", -headerInset, -headerInset)
header:SetHeight(HEADER_HEIGHT)
header.art = header:CreateTexture(nil, "BACKGROUND")
header.art:SetAllPoints(header)
header.shade = header:CreateTexture(nil, "BORDER")
header.shade:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT")
header.shade:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT")
header.shade:SetHeight(58)
if J.dragon then
	header.shade:SetTexture(0, 0, 0, 0.72)
else
	-- Without DragonUI only a light fade under the name, so the art shows as it is.
	header.shade:SetTexture(0, 0, 0, 1)
	header.shade:SetGradientAlpha("VERTICAL", 0, 0, 0, 0.5, 0, 0, 0, 0)
end
header.name = header:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
header.name:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", 10, 28)
header.name:SetPoint("RIGHT", header, "RIGHT", -8, 0)
header.name:SetJustifyH("LEFT")
header.name:SetShadowOffset(1, -1)
header.sub = header:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
header.sub:SetPoint("TOPLEFT", header.name, "BOTTOMLEFT", 0, -4)
header.sub:SetPoint("RIGHT", header, "RIGHT", -8, 0)
header.sub:SetJustifyH("LEFT")
header.lock = J.CreateLock(header, 26)
header.lock:SetPoint("TOPRIGHT", header, "TOPRIGHT", -6, -6)
header:SetScript("OnClick", function () J.Show({ boss = false, trash = false, tab = "overview" }) end)
local modeButton = J.CreateModeButton(header, function (v)
	local inst = J.Instance(J.view.instance)
	JournalCharDB.lastVariant = JournalCharDB.lastVariant or {}
	JournalCharDB.lastVariant[inst.raid and "raid" or "dungeon"] = v.difficulty
	J.Show({ variant = v.id })
end)
modeButton:SetPoint("TOPLEFT", header, "TOPLEFT", 5, -5)
do
	local edge = CreateFrame("Frame", nil, header)
	edge:SetPoint("TOPLEFT", header, "TOPLEFT", -2, 2)
	edge:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", 2, -2)
	edge:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12 })
	if J.dragon then edge:SetBackdropBorderColor(0.7, 0.6, 0.35, 1) end
	edge:EnableMouse(false)
end

local list = J.CreateScrollArea(left)
list:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -6)
list:SetPoint("BOTTOMRIGHT", left, "BOTTOMRIGHT", -26, 6)
list:SetScript("OnMouseWheel", function (self, delta)
	local max = math.max(0, self.content:GetHeight() - self:GetHeight())
	self:SetVerticalScroll(math.max(0, math.min(max, self:GetVerticalScroll() - delta * BOSS_ROW * 2)))
end)

local dragon = J.dragon

local function makeWingRow()
	local r = CreateFrame("Frame", nil, list.content)
	r:SetHeight(WING_ROW)
	if dragon then
		r.band = r:CreateTexture(nil, "BACKGROUND")
		r.band:SetAllPoints(r)
		r.band:SetTexture(0.2, 0.14, 0.04, 0.9)
		r.rule = r:CreateTexture(nil, "BORDER")
		r.rule:SetHeight(1)
		r.rule:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT")
		r.rule:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT")
		r.rule:SetTexture(1, 0.82, 0, 0.55)
	else
		J.CreateHeaderBand(r)
	end
	r.text = r:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	r.text:SetPoint("LEFT", r, "LEFT", 6, 0)
	r.extra = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	r.extra:SetPoint("RIGHT", r, "RIGHT", -6, 0)
	return r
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
	b.text:SetPoint("RIGHT", b.before[1], "LEFT", -4, 0)
	b.text:SetHeight(26) -- two lines at most, as many as the row holds
	b.text:SetJustifyH("LEFT")
	b.selected = b:CreateTexture(nil, "BORDER")
	b.selected:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
	b.selected:SetBlendMode("ADD")
	b.selected:SetVertexColor(1, 0.82, 0, 0.8)
	b.selected:SetAllPoints(b)
	J.CreateHighlight(b, 0.35)
	b:SetScript("OnEnter", function (self)
		local inst, view = J.Instance(J.view.instance), J.ViewFor("dungeons")
		if self.tip then
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(self.text:GetText() or "")
			GameTooltip:AddLine(self.tip, 1, 1, 1, true)
			GameTooltip:Show()
			return
		end
		if not inst or not self.boss or J.BossDefeated(inst, self.boss, "E") == nil then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(self.boss.name)
		for _, f in ipairs(view == "E" and J.BossTwoSided(inst, self.boss) and { "H", "A" } or { view }) do
			local done = J.BossDefeated(inst, self.boss, f)
			GameTooltip:AddDoubleLine(J.FACTION_NAME[f] or f == "E" and "Your account" or "This character", done and "Defeated" or "Not defeated yet", 1, 0.82, 0, done and 0.25 or 0.6, done and 1 or 0.6, done and 0.25 or 0.6)
		end
		if self.check:IsShown() then GameTooltip:AddLine("Killed in the current lockout.", 1, 1, 1) end
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function () GameTooltip:Hide() end)
	b:SetScript("OnClick", function (self)
		PlaySound("igMainMenuOptionCheckBoxOn")
		if self.go then self.go() return end
		local tab = J.view.tab
		if tab == "quests" or J.view.trash or not J.view.boss then tab = "overview" end
		J.Show({ boss = self.boss.key, tab = tab })
	end)
	return b
end

local wingRows = J.CreatePool(makeWingRow)
local bossRows = J.CreatePool(makeBossRow)

-----------------------------------------
-- right: tabs and their panes

local right = CreateFrame("Frame", nil, page)
right:SetPoint("TOPRIGHT", page, "TOPRIGHT", 0, 0)
right:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, 0)
right:SetWidth(RIGHT_WIDTH)

-- Which tabs show: { button's key, the tab it opens }.
local TABS_ABOUT = { { "about", "overview" }, { "loot", "loot" }, { "quests", "quests" } }
local TABS_BOSS = { { "fight", "overview" }, { "loot", "loot" }, { "quests", "quests" } }
local TABS_RARE = { { "where", "overview" }, { "loot", "loot" }, { "quests", "quests" } }
local TABS_TRASH = { { "loot", "loot" } }
local tabs = {}
for key, text in pairs({ about = "About", fight = "Fight", where = "Where", loot = "Loot", quests = "Quests" }) do
	tabs[key] = J.CreateTab(right, text, function (self) J.Show({ tab = self.opens }) end)
end
local function showTabs(list)
	for _, tab in pairs(tabs) do tab:Hide() end
	local last
	for _, t in ipairs(list) do
		local tab = tabs[t[1]]
		tab.opens = t[2]
		tab:ClearAllPoints()
		if last then tab:SetPoint("LEFT", last, "RIGHT", dragon and 4 or -14, 0) else tab:SetPoint("TOPLEFT", right, "TOPLEFT", 2, -2) end
		tab:SetSelected(J.view.tab == t[2])
		tab:Show()
		last = tab
	end
end

local paneArea = J.CreateInset(right)
paneArea:SetPoint("TOPLEFT", right, "TOPLEFT", 0, -30)
paneArea:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", 0, 0)
J.paneArea = paneArea

-----------------------------------------
-- middle: the stage

local stageArea = CreateFrame("Frame", nil, page)
stageArea:SetPoint("TOPLEFT", page, "TOPLEFT", LEFT_WIDTH + 8, 0)
stageArea:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -RIGHT_WIDTH - 8, 0)

-- What the stage shows, over the strip with the fight's phases when there is one.
local stage = CreateFrame("Frame", nil, stageArea)
stage:SetPoint("TOPLEFT", stageArea, "TOPLEFT", 0, 0)
stage:SetPoint("BOTTOMRIGHT", stageArea, "BOTTOMRIGHT", 0, 0)
local phaseBar = J.CreatePhaseBar(stageArea, function (phase)
	J.ctx.phase = phase
	J.ctx.unit = phase and phase.creature or nil
	if phase and J.view.tab ~= "overview" then J.Show({ tab = "overview" }) else page:Refresh() end
end)
phaseBar:SetPoint("BOTTOMLEFT", stageArea, "BOTTOMLEFT", 0, 0)
phaseBar:SetPoint("BOTTOMRIGHT", stageArea, "BOTTOMRIGHT", 0, 0)
phaseBar:Hide()

local SMALL_WIDTH, SMALL_HEIGHT = 132, 150
local big = J.CreateBossModel(stage, "panel")
big:SetPoint("TOPLEFT", stage, "TOPLEFT", 0, -28)
big:SetPoint("BOTTOMRIGHT", stage, "BOTTOMRIGHT", 0, 0)
big:Hide()
local small = J.CreateBossModel(stage, "card")
small:SetSize(SMALL_WIDTH, SMALL_HEIGHT)
small:SetPoint("BOTTOMRIGHT", stage, "BOTTOMRIGHT", -4, 4)
small:Hide()
local stageName = stage:CreateFontString(nil, "OVERLAY", "GameFontNormal")
stageName:SetPoint("TOPLEFT", stage, "TOPLEFT", 4, -7)
stageName:SetHeight(14)
stageName:SetJustifyH("LEFT")
-- Over the small model, or beside the name of the one on the stage.
local swap = J.CreateButton(stage, "", 120, 20)
swap:SetFrameLevel(stage:GetFrameLevel() + 40)
swap:SetScript("OnClick", function ()
	JournalCharDB.instanceStage = JournalCharDB.instanceStage ~= "model" and "model" or nil
	page:Refresh()
end)
stageName:SetPoint("RIGHT", stage, "RIGHT", -130, 0)

local panes, mapPane = {}, nil
-- whole = true: the pane has a frame of its own and lies on the area's.
function J.RegisterPane(key, pane, whole)
	local host, pad = key == "map" and stage or paneArea, (whole or key == "map") and 0 or 6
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

-- Tofu: which of a boss row's yellow checks show, and their colors.
local function paintBefore(b, inst)
	local view = J.ViewFor("dungeons")
	for i, f in ipairs(view == "E" and J.BossTwoSided(inst, b.boss) and { "H", "A" } or { false, view }) do
		local rgb = J.FACTION_RGB[f]
		b.before[i]:SetVertexColor(rgb and rgb[1] or 1, rgb and rgb[2] or 1, rgb and rgb[3] or 1)
		setShown(b.before[i], f and J.BossDefeated(inst, b.boss, f) or false)
	end
end

local trashCount -- how many trash drops the mode has; nil while unknown

local function layoutBosses(inst, bosses, variant, st)
	wingRows:Reset()
	bossRows:Reset()
	local y = 0
	local width = math.max(100, list:GetWidth() - 4)
	local currentWing
	local number = 0
	local killedCount, total = 0, 0
	-- A row that isn't a boss: About and Trash drops.
	local function plain(name, icon, note, tip, selected, go)
		local b = bossRows:Get()
		b.boss, b.go, b.tip = nil, go, tip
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
		b.before[1]:Hide()
		b.before[2]:Hide()
		setShown(b.selected, selected)
		y = y + BOSS_ROW
	end
	plain("About the " .. (inst.raid and "raid" or "dungeon"), "Interface\\Icons\\INV_Misc_Book_09", nil, "Its difficulties and your lockouts, what it takes to get in, the way there, and its quests.", not J.view.boss and not J.view.trash, function () J.Show({ boss = false, trash = false, tab = "overview" }) end)
	for _, boss in ipairs(bosses) do
		if J.BossOnVariant(boss, variant) then
			local wingKey = boss.rare and "rares" or boss.wing
			if wingKey ~= currentWing then
				currentWing = wingKey
				local w = wingRows:Get()
				w:ClearAllPoints()
				w:SetPoint("TOPLEFT", list.content, "TOPLEFT", 0, -y)
				w:SetWidth(width)
				if boss.rare then
					w.text:SetText("Rares")
					w.extra:SetText("")
				else
					local wing = inst.wings[boss.wing + 1]
					w.text:SetText(wing and wing.name or "Bosses")
					w.extra:SetText(wing and ((wing.minLevel == wing.maxLevel and wing.minLevel or (wing.minLevel .. "-" .. wing.maxLevel))
						.. ((wing.targetLevel or 0) > 0 and (", best ~" .. wing.targetLevel) or "")) or "")
				end
				y = y + WING_ROW + 2
			end
			local b = bossRows:Get()
			b.boss, b.go, b.tip = boss, nil, nil
			b.badge:SetTexCoord(0, 1, 0, 1)
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", list.content, "TOPLEFT", 0, -y)
			b:SetWidth(width)
			if boss.rare then
				b.badge:SetTexture("Interface\\TargetingFrame\\UI-TargetingFrame-Skull")
				b.badge:SetVertexColor(0.75, 0.75, 1)
				b.num:SetText("")
			else
				number = number + 1
				b.badge:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
				b.badge:SetVertexColor(0.25, 0.18, 0.05)
				b.num:SetText(number)
				total = total + 1
			end
			b.text:SetText(boss.name)
			paintBefore(b, inst)
			local killed = J.Killed(st, variant, boss)
			if killed then killedCount = killedCount + 1 end
			setShown(b.check, killed)
			if killed then b.text:SetTextColor(0.6, 0.6, 0.6) else b.text:SetTextColor(1, 1, 1) end
			setShown(b.selected, J.view.boss == boss.key)
			y = y + BOSS_ROW
		end
	end
	if (trashCount or 0) > 0 then
		plain("Trash drops", "Interface\\Icons\\INV_Misc_Bag_10", trashCount, "What only the other creatures in here drop: nothing a boss or a rare of it has, and no world drops.", J.view.trash and true or false, function () J.Show({ boss = false, trash = true, tab = "loot" }) end)
	end
	list:SetContentHeight(y)
	return killedCount, total
end

local ctx = {}
J.ctx = ctx

-- The strip under the stage, once the boss's abilities and times are there.
local function refreshPhases()
	local inst, variant, boss = ctx.inst, ctx.variant, ctx.boss
	local units, times
	local function draw()
		if ctx.boss ~= boss or ctx.variant ~= variant then return end
		local any = boss and units and times and phaseBar.Set(times, units, ctx.phase) or false
		setShown(phaseBar, any)
		stage:SetPoint("BOTTOMRIGHT", stageArea, "BOTTOMRIGHT", 0, any and J.PHASE_BAR_HEIGHT or 0)
	end
	if not boss then return draw() end
	J.LoadFightTimes("INSF", { inst.id, boss.key, variant.id }, function (value) times = value draw() end)
	J.LoadAbilities(inst, boss, variant, function (value) units = value draw() end)
end

local function refreshStage()
	refreshPhases()
	local boss, inst = ctx.boss, ctx.inst
	local model = boss and (boss.display or 0) > 0
	local hasMap = J.HasInstanceMap(inst)
	local onStage = model and (not hasMap or JournalCharDB.instanceStage == "model")
	-- the creature of the fight that is looked at
	local unit = model and (ctx.unit or boss.display) or nil
	if mapPane then
		setShown(mapPane, hasMap and not onStage)
		if hasMap and not onStage then mapPane:Refresh(ctx) end
	end
	setShown(big, onStage and true or false)
	setShown(small, model and hasMap and not onStage or false)
	stageName:SetText(onStage and boss.name or "")
	setShown(swap, model and hasMap or false)
	swap:ClearAllPoints()
	if onStage then
		swap:SetText("Show the map")
		swap:SetPoint("TOPRIGHT", stage, "TOPRIGHT", 0, -3)
	else
		swap:SetText("Show the model")
		swap:SetPoint("BOTTOM", small, "TOP", 0, 2)
	end
	if model then J.ShowCreature(onStage and big or small, unit, ctx.locked) end
end

-- A click on a creature's name in the Fight tab shows its model.
function J.PickUnit(creature)
	ctx.unit = creature
	page:Refresh()
end

local function refreshPane()
	local v = J.view
	-- The quest list needs the room of the stage too.
	local wide = v.tab == "quests"
	setShown(stageArea, not wide)
	right:SetWidth(wide and math.max(RIGHT_WIDTH, page:GetWidth() - LEFT_WIDTH - 8) or RIGHT_WIDTH)
	if not wide then refreshStage() end
	for key, pane in pairs(panes) do
		if key == v.tab then pane:Show() ; if pane.Refresh then pane:Refresh(ctx) end else pane:Hide() end
	end
	J.RefreshScaling()
end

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
	if v.trash then v.tab = "loot" elseif v.tab ~= "loot" and v.tab ~= "quests" then v.tab = "overview" end
	v.side = v.tab

	J.SetInstanceArt(header.art, inst, LEFT_WIDTH - 2 * headerInset, HEADER_HEIGHT)
	header.name:SetText(inst.name)
	modeButton.Set(inst, variant, v.tier)
	local count = J.BossCountText(inst, J.ViewFor("dungeons"))
	header.sub:SetText(J.LevelText(inst, v.tier) .. (count and "  -  " .. count or ""))
	J.LoadBossKills(function () end, true)
	local locked = J.IsLocked(variant)
	setShown(header.lock, locked)
	header.art:SetDesaturated(locked)

	if ctx.inst ~= inst or ctx.variant ~= variant then ctx.scale, ctx.phase, trashCount = nil, nil, nil end
	ctx.inst, ctx.variant, ctx.locked, ctx.trash = inst, variant, locked, v.trash and true or nil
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
		if ctx.boss ~= before then ctx.unit, ctx.phase = nil, nil end
		showTabs(ctx.trash and TABS_TRASH or not ctx.boss and TABS_ABOUT or ctx.boss.rare and TABS_RARE or TABS_BOSS)
		local function rows() ctx.killed, ctx.total = layoutBosses(inst, bosses, variant, ctx.status and ctx.status.inst == inst.id and ctx.status.value or nil) end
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
			if v.tab == "overview" and panes.overview then panes.overview:Refresh(ctx) end
			J.RefreshScaling()
		end)
		J.LoadTrash(inst, variant, function (items)
			local n = items and #items or 0
			if not current() or n == trashCount then return end
			trashCount = n
			rows()
		end)
	end)
end

page:SetScript("OnHide", J.HideScaling)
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

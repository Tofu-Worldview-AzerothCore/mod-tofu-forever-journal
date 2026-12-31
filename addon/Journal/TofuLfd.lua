-- Tofu Worldview fork: the Dungeon Finder of the page Finder & Progress (TofuFinder.lua), drawn by the Journal with the game's own art so that it fills its card (Chris, 2026-12-31). No server side.
--
-- J.CreateDungeonFinder(host, onStatus): puts the roles, the menu of dungeons, the pane with a random dungeon's rewards or the list of dungeons, and Find Group onto host, which is J.FINDER_WIDTH wide and as high as the page gives it. onStatus(state, details) gets what the queue is doing, as text, once a second and at every change. The stock window (LFDParentFrame) is not touched: the Stock button, the minimap eye, and a gossip open it as ever, and the ready check and role check pop-ups stay the game's. On 3.3.5a no call made here needs a hardware event: only AcceptProposal does, and that is in the ready check pop-up.
--
-- The dungeons and what is ticked, folded, or locked are FrameXML's own lists (LFDDungeonList, LFGEnabledList, LFGCollapseList, LFGLockList, LFGQueuedForList), changed with FrameXML's own functions, so both windows show the same. Only the choice in the menu is this file's.

local J = Journal
local setShown = J.SetShown

J.FINDER_WIDTH = 355
local PANE = J.FINDER_WIDTH - 8 -- the pane's width
local PANE_TOP, PANE_BOTTOM = 118, 34 -- from host's top and bottom
local TEXT = PANE - 50 -- the width of what is in the pane, clear of the scroll bar
local ROW, REWARD = 18, 37
local GOLD, WHITE, GREY = { 1, 0.82, 0 }, { 1, 1, 1 }, { 0.6, 0.6, 0.6 }
local ART = "Interface\\LFGFrame\\UI-LFG-"
local PAPER, HEROIC, WALL = ART .. "BACKGROUND-QUESTPAPER", ART .. "BACKGROUND-HEROIC", ART .. "BACKGROUND-DUNGEONWALL"

-- In the stock window's order. role is GetTexCoordsForRole's name, text the global with its description, and at the place in GetLFGRoles and SetLFGRoles.
local ROLES = {
	{ role = "TANK", at = 2, text = "ROLE_DESCRIPTION2", glow = 0.6 },
	{ role = "HEALER", at = 3, text = "ROLE_DESCRIPTION3", glow = 0.4 },
	{ role = "DAMAGER", at = 4, text = "ROLE_DESCRIPTION1", glow = 0.6 },
	{ role = "GUIDE", at = 1, text = "GUIDE_TOOLTIP" },
}

local MODE_TEXT = {
	rolecheck = "Role check in progress.",
	queued = "You are in the queue.",
	proposal = "Group found: accept it in the pop-up.",
	listed = "You are listed in the Raid Browser.",
	lfgparty = "You are in a Dungeon Finder group.",
	abandonedInDungeon = "You left your Dungeon Finder group.",
}

local holder, note, tell, parts, menu, pane, area, fold, lines, rows, rewards, join, notice
local choice, picked = "specific", false -- "specific", or the id of a random dungeon; and whether the player chose it
local asked -- the client had no name or icon for a reward yet
local stay -- the offer to replace a lost member was hidden

local function minLevel() return SHOW_LFD_LEVEL or 15 end

local function mode() return (GetLFGMode and GetLFGMode()) or "" end

local function info(id, field) return (LFGGetDungeonInfoByID(id) or {})[LFG_RETURN_VALUES[field]] end

local function grouped() return GetNumPartyMembers() > 0 or GetNumRaidMembers() > 0 end

local refresh

local function plural(n, one, many) return n .. " " .. (n == 1 and one or many) end

local function updateStatus()
	local mode = GetLFGMode and GetLFGMode()
	local lines = {}
	if (mode == "queued" or mode == "proposal") and GetLFGQueueStats then
		local hasData, _, tankNeeds, healerNeeds, dpsNeeds, _, instanceName, _, _, _, _, myWait, queuedTime = GetLFGQueueStats()
		if hasData then
			if instanceName and instanceName ~= "" then table.insert(lines, "Dungeon: " .. instanceName) end
			local need = {}
			if (tankNeeds or 0) > 0 then table.insert(need, plural(tankNeeds, "tank", "tanks")) end
			if (healerNeeds or 0) > 0 then table.insert(need, plural(healerNeeds, "healer", "healers")) end
			if (dpsNeeds or 0) > 0 then table.insert(need, plural(dpsNeeds, "damage dealer", "damage dealers")) end
			table.insert(lines, #need > 0 and ("Still needed: " .. table.concat(need, ", ") .. ".") or "Group is full.")
			if queuedTime and queuedTime > 0 then
				local waited = GetTime() - queuedTime
				table.insert(lines, "Time in queue: " .. (waited >= 60 and SecondsToTime(waited) or "less than a minute"))
			end
			if myWait and myWait > 0 then table.insert(lines, "Average wait: " .. SecondsToTime(myWait, false, false, 1)) end
		else
			table.insert(lines, "Waiting for the first queue update.")
		end
	end
	tell(MODE_TEXT[mode or ""] or "You are not in the queue.", table.concat(lines, "\n"))
end

-----------------------------------------
-- the roles

local LOCKED_ROLES = { queued = true, listed = true, rolecheck = true, proposal = true }

local function setRoles()
	local on = {}
	for _, b in ipairs(parts.roles) do on[b.def.at] = b.check:GetChecked() end
	SetLFGRoles(on[1], on[2], on[3], on[4])
end

local function drawRoles()
	local on, can = { GetLFGRoles() }, { true, GetAvailableRoles() }
	can[1] = not grouped() or (GetNumRaidMembers() > 0 and IsRaidLeader() or GetNumRaidMembers() == 0 and IsPartyLeader())
	local locked = LOCKED_ROLES[mode()]
	for _, b in ipairs(parts.roles) do
		b.can = can[b.def.at] and true or false
		b.check:SetChecked(on[b.def.at])
		setShown(b.check, b.can)
		J.SetEnabled(b.check, b.can and not locked)
		b.icon:SetDesaturated(not b.can)
		setShown(b.cover, not b.can or locked)
		b.cover:SetAlpha(b.can and 0.5 or 0.7)
		if b.glow then setShown(b.glow, b.can and not locked) end
		b.name:SetTextColor(unpack(b.can and GOLD or GREY))
	end
end

local function makeRole(def, i)
	local b = CreateFrame("Button", nil, parts)
	b.def = def
	b:SetSize(48, 48)
	b:SetPoint("TOP", parts, "TOPLEFT", 4 + PANE / #ROLES * (i - 0.5), -16)
	if def.glow then
		b.glow = b:CreateTexture(nil, "BACKGROUND")
		b.glow:SetTexture(ART .. "ICONS-ROLEBACKGROUNDS")
		b.glow:SetTexCoord(GetBackgroundTexCoordsForRole(def.role))
		b.glow:SetSize(80, 80)
		b.glow:SetPoint("CENTER", b, "CENTER", 0, 0)
		b.glow:SetAlpha(def.glow)
	end
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetTexture(ART .. "ICON-ROLES")
	b.icon:SetTexCoord(GetTexCoordsForRole(def.role))
	b.icon:SetAllPoints(b)
	b.cover = b:CreateTexture(nil, "OVERLAY")
	b.cover:SetTexture(ART .. "ICON-ROLES")
	b.cover:SetTexCoord(0, 0.2617, 0.5234, 0.7851)
	b.cover:SetAllPoints(b)
	b.name = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	b.name:SetPoint("TOP", b, "BOTTOM", 0, -5)
	b.name:SetText(_G[def.role])
	b.check = J.CreateCheck(b)
	b.check:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", -5, -5)
	b.check:SetScript("OnClick", function (self)
		PlaySound(self:GetChecked() and "igMainMenuOptionCheckBoxOn" or "igMainMenuOptionCheckBoxOff")
		setRoles()
	end)
	b:SetScript("OnClick", function (self) if self.can and self.check:IsEnabled() == 1 then self.check:Click() end end)
	J.SetTooltip(b, function (tip, self)
		tip:SetText(_G[def.role], unpack(GOLD))
		tip:AddLine(_G[def.text], 1, 1, 1, true)
		if not self.can then tip:AddLine(def.role == "GUIDE" and "Only the leader of your group can change it." or YOUR_CLASS_MAY_NOT_PERFORM_ROLE, 1, 0.42, 0.35, true) end
	end)
	return b
end

-----------------------------------------
-- the menu

local function pick(value)
	choice, picked = value, true
	area:ScrollToTop()
	refresh()
end

-- Every random dungeon of this level: { id, name, open }.
local function randoms()
	local out, level = {}, UnitLevel("player")
	for i = 1, GetNumRandomDungeons() do
		local id, name = GetLFGRandomDungeonInfo(i)
		local _, _, least, most, _, _, _, expansion = GetLFGDungeonInfo(id)
		if level >= least and level <= most and EXPANSION_LEVEL >= expansion then table.insert(out, { id = id, name = name, open = IsLFGDungeonJoinable(id) and true or false }) end
	end
	return out
end

-- The stock window's rule: its own choice first, then the best random dungeon that is open, else the list. A choice that closed is made again.
local function settle()
	if picked and choice == "specific" then return end
	local all = randoms()
	local function open(id) for _, r in ipairs(all) do if r.id == id then return r.open end end end
	if open(choice) then return end
	local stock = LFDQueueFrame and LFDQueueFrame.type
	local best = GetRandomDungeonBestChoice and GetRandomDungeonBestChoice()
	choice = open(stock) and stock or open(best) and best or "specific"
end

local function menuItems()
	local items = { { text = SPECIFIC_DUNGEONS, checked = choice == "specific", func = function () pick("specific") end } }
	for _, r in ipairs(randoms()) do
		local item = { text = r.name, checked = choice == r.id, func = function () pick(r.id) end }
		if not r.open then
			item = { text = r.name, disabled = 1, tooltipWhileDisabled = 1, tooltipOnButton = 1, tooltipTitle = YOU_MAY_NOT_QUEUE_FOR_THIS, tooltipText = LFDConstructDeclinedMessage(r.id) }
		end
		table.insert(items, item)
	end
	return items
end

local function menuText()
	for _, r in ipairs(randoms()) do if r.id == choice then return r.name end end
	return SPECIFIC_DUNGEONS
end

-----------------------------------------
-- the pane

-- The game's backgrounds are 512 x 256 with the picture in the left ART_WIDTH columns, drawn for a pane of that size. Here each is cut in nine: the corners, CORNER across, keep their size, and what is between them stretches.
local ART_WIDTH, ART_HEIGHT, CORNER = 330, 256, 32
local function createArt(host)
	local function cuts(length, full) return { 0, CORNER / full, (length - CORNER) / full, length / full } end
	local x, y, tiles = cuts(ART_WIDTH, 512), cuts(ART_HEIGHT, 256), {}
	for row = 1, 3 do
		for column = 1, 3 do
			local t = host:CreateTexture(nil, "BACKGROUND")
			t:SetTexCoord(x[column], x[column + 1], y[row], y[row + 1])
			t:SetPoint("TOPLEFT", host, row == 3 and "BOTTOMLEFT" or "TOPLEFT", column == 1 and 0 or column == 2 and CORNER or PANE - CORNER, row == 1 and 0 or row == 2 and -CORNER or CORNER)
			t:SetPoint("BOTTOMRIGHT", host, row == 1 and "TOPLEFT" or "BOTTOMLEFT", column == 1 and CORNER or column == 2 and PANE - CORNER or PANE, row == 1 and -CORNER or row == 2 and CORNER or 0)
			table.insert(tiles, t)
		end
	end
	local function set(file)
		for _, t in ipairs(tiles) do if not t:SetTexture(file) then return false end end
		return true
	end
	return function (file) return set(file) or set(PAPER) end -- a holiday without a picture of its own
end

local function makeReward()
	local b = J.CreateItemButton(area.content, REWARD)
	b.frame = b:CreateTexture(nil, "BACKGROUND")
	b.frame:SetTexture("Interface\\QuestFrame\\UI-QuestItemNameFrame")
	b.frame:SetSize(128, 64)
	b.frame:SetPoint("LEFT", b, "RIGHT", -10, 0)
	b.name = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	b.name:SetPoint("LEFT", b, "RIGHT", 6, 0)
	b.name:SetSize(92, 36)
	b.name:SetJustifyH("LEFT")
	J.SetTooltip(b, function (tip, self) tip:SetLFGDungeonReward(self.dungeon, self.index) end)
	b:SetScript("OnClick", function (self) J.HandleLinkClick(GetLFGDungeonRewardLink(self.dungeon, self.index)) end)
	return b
end

local function drawRandom()
	local id = choice
	local name, _, _, _, _, _, _, _, _, picture, difficulty, _, description, holiday = GetLFGDungeonInfo(id)
	local done, moneyBase, moneyMore, xpBase, xpMore, count = GetLFGDungeonRewards(id)
	local strangers = 4 - GetNumPartyMembers()
	local money, xp = (moneyBase or 0) + (moneyMore or 0) * strangers, (xpBase or 0) + (xpMore or 0) * strangers
	local scales = (moneyMore or 0) > 0 or (xpMore or 0) > 0
	count, asked = count or 0, false
	pane.SetArt((difficulty or 0) > 0 and HEROIC or holiday and ART .. "HOLIDAY-BACKGROUND-" .. (picture or "") or PAPER)

	local y = 4
	local function put(font, text, color, gap, x)
		local height, fs = lines.Line(font, text or "", x or 0, y, TEXT - (x or 0))
		fs:SetTextColor(unpack(color))
		y = y + height + gap
	end
	put("QuestTitleFontBlackShadow", holiday and name or LFG_TYPE_RANDOM_DUNGEON, GOLD, 5)
	put("QuestFont", holiday and description or LFD_RANDOM_EXPLANATION, WHITE, 12)
	if count > 0 or (not scales and (money > 0 or xp > 0)) then
		put("QuestTitleFontBlackShadow", LFD_REWARDS, GOLD, 5)
		put("QuestFont", holiday and (done and LFD_HOLIDAY_REWARD_EXPLANATION2 or LFD_HOLIDAY_REWARD_EXPLANATION1) or done and LFD_RANDOM_REWARD_EXPLANATION2 or LFD_RANDOM_REWARD_EXPLANATION1, WHITE, 10)
	end
	for i = 1, count do
		local b = rewards:Get()
		local item, texture, number = GetLFGDungeonRewardInfo(id, i)
		b.dungeon, b.index = id, i
		if not texture then asked = true end
		b:SetItem(texture, nil, number)
		b.name:SetText(item or "")
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", area.content, "TOPLEFT", (i - 1) % 2 * TEXT / 2, -y)
		if i % 2 == 0 or i == count then y = y + REWARD + 8 end
	end
	if scales then put("QuestFont", LFD_RANDOM_REWARD_PUG_EXPLANATION, WHITE, 8) end
	if money > 0 then put("QuestFont", MONEY_COLON .. "  " .. J.Money(money), WHITE, 5, 20) end
	if xp > 0 then put("QuestFont", EXPERIENCE_COLON .. "  " .. J.Number(xp), WHITE, 5, 20) end
	area:SetContentHeight(y)
end

-----------------------------------------
-- the list of dungeons

-- What is ticked can't change while a group is looked for, nor by a member of someone else's group.
local function fixed()
	local m = mode()
	return m == "rolecheck" or m == "queued" or m == "listed" or not LFD_IsEmpowered()
end

local function headers()
	local out = {}
	for _, id in ipairs(LFDDungeonList or {}) do if LFGIsIDHeader(id) then table.insert(out, id) end end
	return out
end

local function anyOpen()
	for _, id in ipairs(headers()) do if not LFGCollapseList[id] then return true end end
end

local function tick(b)
	local on = b.check:GetChecked() and true or false
	PlaySound(on and "igMainMenuOptionCheckBoxOn" or "igMainMenuOptionCheckBoxOff")
	if LFGIsIDHeader(b.id) then LFDList_SetHeaderEnabled(b.id, on) else LFDList_SetDungeonEnabled(b.id, on) end
	refresh()
end

local function makeRow()
	local b = CreateFrame("Button", nil, area.content)
	b:SetSize(TEXT, ROW)
	b.check = J.CreateCheck(b)
	b.check:SetSize(20, 20)
	b.check:SetScript("OnClick", function () tick(b) end)
	b.lock = J.CreateLock(b, 14)
	b.lock:SetPoint("CENTER", b.check, "CENTER", 0, 0)
	b.caret = b:CreateTexture(nil, "ARTWORK")
	b.caret:SetSize(J.CARET_SIZE, J.CARET_SIZE)
	b.caret:SetPoint("LEFT", b, "LEFT", 2, 0)
	b.heroic = b:CreateTexture(nil, "ARTWORK")
	b.heroic:SetTexture(ART .. "ICON-HEROIC")
	b.heroic:SetTexCoord(0, 0.5, 0, 0.625)
	b.heroic:SetSize(14, 17)
	b.level = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	b.level:SetPoint("RIGHT", b, "RIGHT", -2, 0)
	b.level:SetJustifyH("RIGHT")
	b.name = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	b.name:SetHeight(14)
	b.name:SetJustifyH("LEFT")
	J.CreateHighlight(b, 0.25)
	J.SetTooltip(b, function (tip, self)
		if self.header then return end
		tip:SetText(self.name:GetText(), unpack(GOLD))
		local why = LFGLockList[self.id] and LFDConstructDeclinedMessage(self.id)
		if LFGLockList[self.id] then tip:AddLine(YOU_MAY_NOT_QUEUE_FOR_DUNGEON, 1, 1, 1, true) end
		if why then tip:AddLine(why, 1, 0.42, 0.35, true) end
	end)
	-- A click on a group folds it, and one on a dungeon ticks it.
	b:SetScript("OnClick", function (self)
		if self.header then
			PlaySound("igMainMenuOptionCheckBoxOn")
			LFDList_SetHeaderCollapsed(self.id, not LFGCollapseList[self.id])
			refresh()
		elseif self.check:IsShown() and self.check:IsEnabled() == 1 then
			self.check:SetChecked(not self.check:GetChecked())
			tick(self)
		end
	end)
	return b
end

local function drawRow(b, id, off)
	local m, header = mode(), LFGIsIDHeader(id)
	b.id, b.header = id, header
	b.check:ClearAllPoints()
	b.check:SetPoint("LEFT", b, "LEFT", header and 16 or 34, 0)
	setShown(b.caret, header)
	local heroic = header and info(id, "typeID") == TYPEID_HEROIC_DIFFICULTY
	setShown(b.heroic, heroic)
	b.heroic:SetPoint("LEFT", b.check, "RIGHT", 2, 0)
	if header then J.SetCaret(b.caret, not LFGCollapseList[id]) end
	b.level:SetText("")
	b.name:SetText(info(id, "name") or "")
	b.name:SetTextColor(unpack(header and GOLD or GREY))
	if not header then
		local least, most = info(id, "minLevel"), info(id, "maxLevel")
		b.level:SetText(least == most and string.format(LFD_LEVEL_FORMAT_SINGLE, least) or string.format(LFD_LEVEL_FORMAT_RANGE, least, most))
		local c = GetQuestDifficultyColor(info(id, "recLevel"))
		b.level:SetTextColor(c.r, c.g, c.b)
		if not off and not LFGLockList[id] then b.name:SetTextColor(c.r, c.g, c.b) end
	end
	b.name:ClearAllPoints()
	b.name:SetPoint("LEFT", b.check, "RIGHT", heroic and 18 or 3, 0)
	b.name:SetPoint("RIGHT", b.level, "LEFT", -6, 0)

	local locked = LFGLockList[id]
	setShown(b.lock, locked)
	setShown(b.check, not locked)
	-- A group's own state: 2 or true for all, 1 for some, 0 or false for none.
	local state = (m == "queued" or m == "listed") and LFGQueuedForList[id]
	if m ~= "queued" and m ~= "listed" then state = LFGEnabledList[id] end
	b.check:SetCheckedTexture(state == 1 and "Interface\\Buttons\\UI-MultiCheck-Up" or "Interface\\Buttons\\UI-CheckBox-Check")
	b.check:SetDisabledCheckedTexture(state == 1 and "Interface\\Buttons\\UI-MultiCheck-Disabled" or "Interface\\Buttons\\UI-CheckBox-Check-Disabled")
	b.check:SetChecked(state and state ~= 0)
	J.SetEnabled(b.check, not off)
end

local function drawList()
	pane.SetArt(WALL)
	local y, off = 0, fixed()
	for _, id in ipairs(LFDDungeonList or {}) do
		local b = rows:Get()
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", area.content, "TOPLEFT", 0, -y)
		drawRow(b, id, off)
		y = y + ROW
	end
	fold:Update()
	area:SetContentHeight(y)
end

-----------------------------------------
-- the notices over the pane

local function drawNotice()
	local text, clock, who, offer
	local m = mode()
	local deserter = GetLFGDeserterExpiration()
	local ends = deserter or GetLFGRandomCooldownExpiration()
	local waiting = ends and ends > GetTime()
	if m == "listed" then
		text = NO_LFD_WHILE_LFR
	elseif CanPartyLFGBackfill() and not stay and m ~= "queued" then
		offer = true
		text = string.format(LFG_OFFER_CONTINUE, "|cffffffff" .. (GetPartyLFGBackfillInfo() or "") .. "|r")
	else
		-- Desertion closes everything, the cooldown random dungeons alone.
		local fled, tired, group = waiting and deserter, waiting, {}
		for i = 1, GetNumPartyMembers() do
			local unit = "party" .. i
			local ran, cooling = UnitHasLFGDeserter(unit), UnitHasLFGRandomCooldown(unit)
			fled, tired = fled or ran, tired or ran or cooling
			table.insert(group, J.ClassColored(UnitName(unit) or "", select(2, UnitClass(unit))) .. ": " .. (ran and "|cffff2020" .. DESERTER or cooling and "|cffff2020" .. ON_COOLDOWN or "|cff20ff20" .. READY) .. "|r")
		end
		if fled or (tired and choice ~= "specific") then
			text = waiting and (deserter and LFG_DESERTER_YOU or LFG_RANDOM_COOLDOWN_YOU) or fled and LFG_DESERTER_OTHER or LFG_RANDOM_COOLDOWN_OTHER
			clock = waiting and SecondsToTime(math.ceil(ends - GetTime()))
			who = #group > 0 and table.concat(group, "\n") or nil
		end
	end
	notice.offer = offer
	setShown(notice, text ~= nil)
	if not text then return end
	local y = 16
	for _, line in ipairs({ { notice.text, text }, { notice.clock, clock }, { notice.who, who } }) do
		line[1]:SetText(line[2] or "")
		line[1]:SetPoint("TOP", notice.box, "TOP", 0, -y)
		if line[2] then y = y + J.TextHeight(line[1], PANE - 70) + 10 end
	end
	setShown(notice.yes, offer)
	setShown(notice.hide, offer)
	notice.box:SetHeight(y + 6 + (offer and 30 or 0))
end

local function createNotice()
	notice = J.CreateCover(pane, PANE - 40, 120, 0, true)
	local function text(font)
		local fs = notice.box:CreateFontString(nil, "OVERLAY", font)
		fs:SetWidth(PANE - 70)
		return fs
	end
	notice.text, notice.clock, notice.who = text("GameFontNormal"), text("GameFontHighlightLarge"), text("GameFontHighlight")
	notice.yes, notice.hide = J.CreateButton(notice.box, YES, 110, 22), J.CreateButton(notice.box, HIDE, 110, 22)
	notice.yes:SetPoint("BOTTOMRIGHT", notice.box, "BOTTOM", -5, 14)
	notice.hide:SetPoint("BOTTOMLEFT", notice.box, "BOTTOM", 5, 14)
	notice.yes:SetScript("OnClick", function ()
		StaticPopup_Hide("LFG_OFFER_CONTINUE")
		PartyLFGStartBackfill()
	end)
	notice.hide:SetScript("OnClick", function ()
		PlaySound("UChatScrollButton")
		stay = true
		refresh()
	end)
	notice:Hide()
end

-----------------------------------------
-- Find Group

local LEAVES = { queued = true, rolecheck = true, proposal = true }

local function drawJoin()
	local m = mode()
	join:SetText(LEAVES[m] and LEAVE_QUEUE or grouped() and JOIN_AS_PARTY or FIND_A_GROUP)
	J.SetEnabled(join, LFD_IsEmpowered() and m ~= "proposal" and m ~= "listed" and (LEAVES[m] or not notice.offer))
end

local function joinQueue()
	if LEAVES[mode()] then return LeaveLFG() end
	ClearAllLFGDungeons()
	if choice == "specific" then
		for _, list in ipairs({ LFDDungeonList or {}, LFDHiddenByCollapseList or {} }) do
			for _, id in ipairs(list) do if not LFGIsIDHeader(id) and LFGEnabledList[id] and not LFGLockList[id] then SetLFGDungeon(id) end end
		end
	else
		SetLFGDungeon(choice)
	end
	JoinLFG()
end

-----------------------------------------

refresh = function ()
	local open = UnitLevel("player") >= minLevel()
	setShown(parts, open)
	setShown(note, not open)
	if open then
		LFDQueueFrame_Update() -- fills FrameXML's lists, which LFG_UpdateFramesIfShown does only while the stock window is open
		settle()
		menu:SetText(menuText())
		drawRoles()
		lines.Reset()
		rows:Reset()
		rewards:Reset()
		local random = type(choice) == "number"
		setShown(fold, not random)
		area:SetPoint("TOPLEFT", pane, "TOPLEFT", 14, random and -14 or -40)
		if random then drawRandom() else drawList() end
		drawNotice()
		drawJoin()
	else
		note:SetText("The Dungeon Finder opens at level " .. minLevel() .. ".")
	end
	updateStatus()
end

local function build(host)
	note = host:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	note:SetPoint("CENTER", host, "CENTER", 0, 0)
	note:SetWidth(J.FINDER_WIDTH - 40)
	parts = CreateFrame("Frame", nil, host)
	parts:SetAllPoints(host)
	parts.roles = {}
	for i, def in ipairs(ROLES) do parts.roles[i] = makeRole(def, i) end

	menu = J.CreateDropdown(parts, PANE, menuItems)
	menu:SetPoint("TOPLEFT", parts, "TOPLEFT", 4, -90)
	pane = CreateFrame("Frame", nil, parts)
	pane:SetPoint("TOPLEFT", parts, "TOPLEFT", 4, -PANE_TOP)
	pane:SetPoint("BOTTOMRIGHT", parts, "BOTTOMRIGHT", -4, PANE_BOTTOM)
	pane.SetArt = createArt(pane)
	area = J.CreateScrollArea(pane)
	area:SetPoint("TOPLEFT", pane, "TOPLEFT", 14, -14)
	area:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", -32, 14)
	fold = J.CreateFoldButton(pane, anyOpen, function (open)
		for _, id in ipairs(headers()) do LFDList_SetHeaderCollapsed(id, not open) end
		refresh()
	end)
	fold:SetPoint("TOPLEFT", pane, "TOPLEFT", 14, -13)
	lines = J.CreateLines(area.content, 1)
	rows, rewards = J.CreatePool(makeRow), J.CreatePool(makeReward)
	createNotice()

	join = J.CreateButton(parts, "", PANE, 24)
	join:SetPoint("BOTTOMLEFT", parts, "BOTTOMLEFT", 4, 5)
	join:SetScript("OnClick", joinQueue)
end

function J.CreateDungeonFinder(host, onStatus)
	holder, tell = host, onStatus
	build(host)
	local function opened()
		stay = nil
		if UnitLevel("player") >= minLevel() then
			RequestLFDPlayerLockInfo()
			RequestLFDPartyLockInfo()
		end
		refresh()
	end
	host:SetScript("OnShow", opened)
	-- Once a second while the page is shown: the time in the queue, and what is left of a cooldown.
	local since = 0
	host:SetScript("OnUpdate", function (_, elapsed)
		since = since + elapsed
		if since < 1 then return end
		since = 0
		updateStatus()
		if not parts:IsShown() then return end
		if asked and choice ~= "specific" then return refresh() end
		drawNotice()
		drawJoin()
	end)
	if host:IsVisible() then opened() end
end

local events = CreateFrame("Frame")
for _, e in ipairs({ "LFG_UPDATE", "LFG_LOCK_INFO_RECEIVED", "PARTY_MEMBERS_CHANGED", "PARTY_LEADER_CHANGED", "LFG_ROLE_UPDATE", "LFG_UPDATE_RANDOM_INFO",
	"LFG_PROPOSAL_SHOW", "LFG_PROPOSAL_FAILED", "LFG_PROPOSAL_SUCCEEDED", "LFG_ROLE_CHECK_SHOW", "LFG_ROLE_CHECK_HIDE", "PLAYER_LEVEL_UP" }) do
	events:RegisterEvent(e)
end
events:SetScript("OnEvent", function ()
	if not (holder and holder:IsVisible()) then return end
	-- After the stock handlers have updated their lists.
	J.Debounce("tofuLfd", 0.1, function () if holder:IsVisible() then refresh() end end)
end)

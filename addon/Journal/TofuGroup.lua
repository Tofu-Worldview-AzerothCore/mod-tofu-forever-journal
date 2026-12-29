-- Tofu Worldview fork: the Group page (Character tab, claude/cj/character.md): the party, or the raid in its eight groups, with who leads, assists, tanks, and is ready, and what a leader can do (Chris, 2026-12-29). The client's own data and functions. Main tank and main assist can be set only from the game's own raid window (Stock), because an addon may not call SetPartyAssignment.

local J = Journal

local GROUPS, SLOTS, SLOT_HEIGHT = 8, 5, 24
local READY = { ready = "Interface\\RaidFrame\\ReadyCheck-Ready", notready = "Interface\\RaidFrame\\ReadyCheck-NotReady", waiting = "Interface\\RaidFrame\\ReadyCheck-Waiting" }
local READY_SHOWN = 10 -- seconds the answers stay after a ready check has ended

local panel, card, picked
local cards, answers = {}, {}
local controls = {}

local function inRaid() return (GetNumRaidMembers() or 0) > 0 end
local function inGroup() return inRaid() or (GetNumPartyMembers() or 0) > 0 end
local function leads() return (inRaid() and IsRaidLeader() or not inRaid() and IsPartyLeader()) and true or false end
local function helps() return leads() or (inRaid() and IsRaidOfficer() and true or false) end
local function restricted()
	if HasLFGRestrictions() then return "The Dungeon Finder made this group." end
	local _, kind = IsInInstance()
	if kind == "pvp" or kind == "arena" then return "Not in a battleground or an arena." end
end

local function units()
	local out = {}
	if inRaid() then
		for i = 1, GetNumRaidMembers() do
			local name, rank, group, level, classText, class, zone, online, dead, role, looter = GetRaidRosterInfo(i)
			if name then table.insert(out, { unit = "raid" .. i, index = i, name = name, leader = rank == 2, assistant = rank == 1, group = group, level = level, classText = classText, class = class, zone = zone, online = online and true or false, dead = dead, role = role, looter = looter }) end
		end
		return out
	end
	local list = { "player" }
	for i = 1, inGroup() and 4 or 0 do if GetPartyMember(i) then table.insert(list, "party" .. i) end end
	for i, unit in ipairs(list) do
		local classText, class = UnitClass(unit)
		table.insert(out, { unit = unit, index = i, name = UnitName(unit), leader = inGroup() and UnitIsPartyLeader(unit) and true or false, group = 1, level = UnitLevel(unit), classText = classText, class = class, online = UnitIsConnected(unit) and true or false, dead = UnitIsDeadOrGhost(unit) })
	end
	return out
end

local function marks(p)
	local out = {}
	if p.leader then table.insert(out, "Leader") end
	if p.assistant then table.insert(out, "Assistant") end
	if p.role == "MAINTANK" then table.insert(out, "Main tank") elseif p.role == "MAINASSIST" then table.insert(out, "Main assist") end
	if p.looter then table.insert(out, "Master looter") end
	return table.concat(out, ", ")
end

local function moveMenu(p, all)
	local count = {}
	for _, q in ipairs(all) do count[q.group] = (count[q.group] or 0) + 1 end
	local items = { { text = "Move " .. p.name .. " to", isTitle = true, notCheckable = true } }
	for g = 1, GROUPS do
		local full = (count[g] or 0) >= SLOTS
		table.insert(items, { text = "Group " .. g .. (g == p.group and " (now)" or full and " (full)" or ""), notCheckable = true, disabled = g == p.group or full, func = function ()
			-- By name, because places in the roster move.
			for _, q in ipairs(units()) do if q.name == p.name then SetRaidSubgroup(q.index, g) end end
		end })
	end
	return items
end

local function cardOf(p, all)
	local own = p.name == UnitName("player")
	local actions = J.PersonActions(p.name, { online = p.online, grouped = true })
	local function add(text, why, run) table.insert(actions, { text = text, why = why, run = run }) end
	if leads() and not own then
		add("Make Leader", restricted() or not p.online and p.name .. " is offline." or nil, function () PromoteToLeader(p.name, 1) end)
		if inRaid() then
			if p.assistant then add("Remove Assistant", nil, function () DemoteAssistant(p.name, 1) end) else add("Make Assistant", nil, function () PromoteToAssistant(p.name, 1) end) end
		end
	end
	if inRaid() and helps() then add("Move to Group...", restricted(), function (button) EasyMenu(moveMenu(p, all), JournalMenu, button, 0, 0, "MENU") end) end
	if not own and inGroup() and (helps() or HasLFGRestrictions()) then
		local lfg = HasLFGRestrictions()
		add(lfg and "Vote to Kick" or "Remove from Group", not lfg and (restricted() or not leads() and (p.leader or p.assistant) and "Only the leader can remove an assistant or the leader.") or nil, function () UninviteUnit(p.name) end)
	end
	return { name = p.name, class = p.class, sub = "Level " .. (p.level or 0) .. " " .. (p.classText or ""), actions = actions, lines = {
		{ "In this group", marks(p) }, { "Zone", p.zone }, { "Status", not p.online and "Offline" or p.dead and "Dead" or "Online" },
	} }
end

local function draw()
	if not (panel and panel:IsVisible()) then return end
	local all, raid, grouped = units(), inRaid(), inGroup()
	local bySlot, found = {}, nil
	for _, p in ipairs(all) do
		bySlot[p.group] = bySlot[p.group] or {}
		table.insert(bySlot[p.group], p)
		if p.name == picked then found = p end
	end
	for g, c in ipairs(cards) do
		J.SetShown(c, raid or g == 1)
		c.title:SetText(raid and "Group " .. g or grouped and "Party" or "You")
		for i, slot in ipairs(c.slots) do
			local p = bySlot[g] and bySlot[g][i]
			slot.person = p
			slot.name:SetText(p and (p.online and J.PersonColored(p.name, p.class) or "|cff808080" .. p.name .. "|r") or "|cff555555Empty|r")
			slot.level:SetText(p and p.level or "")
			J.SetShown(slot.crown, p and (p.leader or p.assistant) or false)
			slot.crown:SetTexture(p and p.leader and "Interface\\GroupFrame\\UI-Group-LeaderIcon" or "Interface\\GroupFrame\\UI-Group-AssistantIcon")
			J.SetShown(slot.role, p and (p.role == "MAINTANK" or p.role == "MAINASSIST") or false)
			slot.role:SetTexture(p and p.role == "MAINTANK" and "Interface\\GroupFrame\\UI-Group-MainTankIcon" or "Interface\\GroupFrame\\UI-Group-MainAssistIcon")
			local answer = p and answers[p.name]
			J.SetShown(slot.ready, answer ~= nil and READY[answer] ~= nil)
			if answer then slot.ready:SetTexture(READY[answer]) end
			J.SetShown(slot.selected, p ~= nil and p == found)
		end
	end
	if not found then picked = nil end
	card.Show(found and cardOf(found, all), grouped and "Click a member for what you can do." or "You are not in a group. Invite somebody to start one.")
	controls.count:SetText(raid and #all .. " in the raid" or grouped and #all .. " in the party" or "Not in a group")
	local why = restricted()
	J.SetEnabled(controls.invite, not why and (not grouped or helps()))
	J.SetEnabled(controls.raid, grouped and not raid and leads() and not why)
	J.SetEnabled(controls.check, grouped and helps())
	J.SetEnabled(controls.leave, grouped)
	J.SetShown(controls.raid, not raid)
end

local function takeAnswers()
	for _, p in ipairs(units()) do answers[p.name] = GetReadyCheckStatus(p.unit) end
end

local function build(p)
	panel = p
	local bar = CreateFrame("Frame", nil, p)
	bar:SetPoint("TOPLEFT", p, "TOPLEFT", 0, 0)
	bar:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, 0)
	bar:SetHeight(30)
	controls.count = bar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	controls.count:SetPoint("LEFT", bar, "LEFT", 8, 0)
	local prev
	local function button(key, text, width, click)
		local b = J.CreateButton(bar, text, width, 22)
		if prev then b:SetPoint("RIGHT", prev, "LEFT", -4, 0) else b:SetPoint("RIGHT", bar, "RIGHT", -4, 0) end
		b:SetScript("OnClick", click)
		prev, controls[key] = b, b
	end
	button("leave", "Leave Group", 110, function () LeaveParty() end)
	button("check", "Ready Check", 110, function () DoReadyCheck() end)
	button("invite", "Invite Player", 110, function () J.AskText("Invite which player to your group?", "Invite", "", 12, function (name) InviteUnit(name) end) end)
	button("raid", "Convert to Raid", 120, function () ConvertToRaid() end)

	local below = CreateFrame("Frame", nil, p)
	below:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, 0)
	below:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 0)
	local left, right = J.CreatePeopleFrames(below)
	card = J.CreatePersonCard(right)
	for g = 1, GROUPS do
		local c = J.CreateCard(left)
		c:SetSize(218, 30 + SLOTS * SLOT_HEIGHT)
		c:SetPoint("TOPLEFT", left, "TOPLEFT", 10 + (g - 1) % 4 * 224, -10 - math.floor((g - 1) / 4) * (40 + SLOTS * SLOT_HEIGHT))
		c.title = c:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		c.title:SetPoint("TOPLEFT", c, "TOPLEFT", 10, -8)
		c.slots = {}
		for i = 1, SLOTS do
			local slot = CreateFrame("Button", nil, c)
			slot:SetSize(206, SLOT_HEIGHT)
			slot:SetPoint("TOPLEFT", c, "TOPLEFT", 6, -24 - (i - 1) * SLOT_HEIGHT)
			slot.selected = J.CreateSelected(slot)
			J.CreateHighlight(slot)
			local function icon(right_)
				local t = slot:CreateTexture(nil, "ARTWORK")
				t:SetSize(14, 14)
				t:SetPoint("RIGHT", slot, "RIGHT", right_, 0)
				return t
			end
			slot.crown, slot.role, slot.ready = icon(-28), icon(-44), icon(-60)
			slot.name = slot:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
			slot.name:SetPoint("LEFT", slot, "LEFT", 6, 0)
			slot.name:SetSize(122, 12)
			slot.name:SetJustifyH("LEFT")
			slot.level = slot:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
			slot.level:SetPoint("RIGHT", slot, "RIGHT", -6, 0)
			slot:SetScript("OnClick", function (self)
				if not self.person then return end
				PlaySound("igMainMenuOptionCheckBoxOn")
				picked = self.person.name
				draw()
			end)
			c.slots[i] = slot
		end
		cards[g] = c
	end
	J.Group = { cards = cards, card = card, controls = controls } -- for the tests
	p:HookScript("OnShow", draw)
end

local round = 0
local events = CreateFrame("Frame")
for _, e in ipairs({ "PARTY_MEMBERS_CHANGED", "PARTY_LEADER_CHANGED", "RAID_ROSTER_UPDATE", "PARTY_LOOT_METHOD_CHANGED", "PARTY_LFG_RESTRICTED", "PLAYER_ENTERING_WORLD", "READY_CHECK", "READY_CHECK_CONFIRM", "READY_CHECK_FINISHED" }) do events:RegisterEvent(e) end
events:SetScript("OnEvent", function (_, event)
	if event == "READY_CHECK" then
		round = round + 1
		answers = {}
		takeAnswers()
	elseif event == "READY_CHECK_CONFIRM" then
		takeAnswers()
	elseif event == "READY_CHECK_FINISHED" then
		-- Whoever has not answered by now counts as not ready.
		for name, answer in pairs(answers) do if answer == "waiting" then answers[name] = "notready" end end
		local mine = round
		J.After(READY_SHOWN, function ()
			if mine ~= round then return end
			answers = {}
			draw()
		end)
	end
	if panel and panel:IsVisible() then J.Debounce("tofu-group", 0.1, draw) end
end)

Journal.TofuTab("group", { enabled = true, icon = "Interface\\Icons\\INV_Misc_GroupLooking", build = build })

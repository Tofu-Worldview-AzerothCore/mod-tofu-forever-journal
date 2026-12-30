-- Tofu Worldview fork: the game's own Dungeon Finder inside the Journal, for the page Finder & Progress (TofuFinder.lua). No server side.
--
-- J.CreateDungeonFinder(host, onStatus): moves the game's queue frame (LFDQueueFrame: roles, random or specific dungeon, the dungeon list, Find Group and Leave Queue) onto host, J.FINDER_WIDTH x J.FINDER_HEIGHT, while host is visible, with its window art hidden. onStatus(state, details) gets what the queue is doing, as text, once a second and at every change. Every button in it runs Blizzard's own code, and on 3.3.5a none of the calls it makes needs a hardware event: only AcceptProposal does, and that is in the ready-check pop-up, which stays where it is (as does the role check pop-up). The frame goes back to the stock window (LFDParentFrame) when host hides, and whenever the stock window opens (minimap eye, a dungeon finder gossip, the Stock button).
--
-- The stock code refreshes the queue frame only while LFDParentFrame is shown (LFG_UpdateFramesIfShown), so this file refreshes it itself on the same events.

local J = Journal

J.FINDER_WIDTH, J.FINDER_HEIGHT = 355, 440 -- LFDParentFrame's size
local HIDDEN = { "LFDQueueFrameLayout", "LFDQueueFrameTitleText", "LFDQueueFrameCancelButton" }

local MODE_TEXT = {
	rolecheck = "Role check in progress.",
	queued = "You are in the queue.",
	proposal = "Group found: accept it in the pop-up.",
	listed = "You are listed in the Raid Browser.",
	lfgparty = "You are in a Dungeon Finder group.",
	abandonedInDungeon = "You left your Dungeon Finder group.",
}

local holder, note, tell
local embedded = false

local function minLevel() return SHOW_LFD_LEVEL or 15 end

local function stockShown() return LFDParentFrame and LFDParentFrame:IsShown() end

local function call(fn, ...)
	if type(fn) == "function" then pcall(fn, ...) end
end

local function refreshQueue()
	if not embedded then return end
	call(LFDQueueFrame_Update)
	call(LFDQueueFrameFindGroupButton_Update)
	if LFDQueueFrameRandom and LFDQueueFrameRandom:IsShown() then call(LFDQueueFrameRandom_UpdateFrame) end
end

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

local function embed()
	if embedded or not (LFDQueueFrame and LFDParentFrame) then return end
	if UnitLevel("player") < minLevel() then
		note:SetText("The Dungeon Finder opens at level " .. minLevel() .. ".")
		note:Show()
		return
	end
	if stockShown() then
		note:SetText("The Dungeon Finder is open in the game's own window.")
		note:Show()
		return
	end
	note:Hide()
	LFDQueueFrame:SetParent(holder)
	LFDQueueFrame:ClearAllPoints()
	LFDQueueFrame:SetAllPoints(holder)
	for _, name in ipairs(HIDDEN) do
		local r = _G[name]
		if r then r:Hide() end
	end
	LFDQueueFrame:Show()
	embedded = true
	call(RequestLFDPlayerLockInfo)
	call(RequestLFDPartyLockInfo)
	refreshQueue()
end

local function release()
	if not embedded then return end
	embedded = false
	LFDQueueFrame:SetParent(LFDParentFrame)
	LFDQueueFrame:ClearAllPoints()
	LFDQueueFrame:SetAllPoints(LFDParentFrame)
	for _, name in ipairs(HIDDEN) do
		local r = _G[name]
		if r then r:Show() end
	end
end

function J.CreateDungeonFinder(host, onStatus)
	holder, tell = host, onStatus
	note = host:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	note:SetPoint("CENTER", host, "CENTER", 0, 0)
	note:SetWidth(J.FINDER_WIDTH - 40)
	note:Hide()

	host:SetScript("OnShow", function ()
		embed()
		updateStatus()
	end)
	host:SetScript("OnHide", release)
	-- Time in queue, once a second while the page is shown.
	local since = 0
	host:SetScript("OnUpdate", function (_, elapsed)
		since = since + elapsed
		if since >= 1 then
			since = 0
			updateStatus()
		end
	end)

	if LFDParentFrame then
		-- The stock window takes its frame back; the page gets it again when the stock window closes.
		LFDParentFrame:HookScript("OnShow", function ()
			release()
			if host:IsVisible() then embed() end
		end)
		LFDParentFrame:HookScript("OnHide", function ()
			if host:IsVisible() then embed() end
		end)
	end
	if host:IsVisible() then
		embed()
		updateStatus()
	end
end

local events = CreateFrame("Frame")
for _, e in ipairs({ "LFG_UPDATE", "LFG_LOCK_INFO_RECEIVED", "PARTY_MEMBERS_CHANGED", "LFG_ROLE_UPDATE", "LFG_UPDATE_RANDOM_INFO",
	"LFG_PROPOSAL_SHOW", "LFG_PROPOSAL_FAILED", "LFG_PROPOSAL_SUCCEEDED", "LFG_ROLE_CHECK_SHOW", "LFG_ROLE_CHECK_HIDE", "PLAYER_LEVEL_UP" }) do
	events:RegisterEvent(e)
end
events:SetScript("OnEvent", function ()
	if not (holder and holder:IsVisible()) then return end
	-- After the stock handlers have updated their lists.
	J.Debounce("tofuLfd", 0.1, function ()
		if not (holder and holder:IsVisible()) then return end
		if not embedded then embed() end
		refreshQueue()
		updateStatus()
	end)
end)

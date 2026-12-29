-- Tofu Worldview fork: the Guild page (Character tab, claude/cj/character.md): the guild's roster with its message of the day and what a rank may do, the friends list, and the ignore list, each a view of its own (Chris, 2026-12-29). Friends and Ignored work without a guild. All of it is the client's own data and functions, as in the game's social window; guild ranks, the event log, and the guild information stay there (Stock).

local J = Journal

local panel
local state = { search = "" }
local views, tabs = {}, {}
local LONG_AGO = 1e9

local function saved()
	JournalCharDB.people = JournalCharDB.people or {}
	return JournalCharDB.people
end

local function shownView()
	local v = saved().view
	if v == "guild" and not IsInGuild() then v = nil end
	return v or (IsInGuild() and "guild" or "friends")
end

-- Which tab of the game's social window stands for the view shown: Friends or Guild (TofuRedirect.lua).
function J.StockSocialTab() return shownView() == "guild" and 3 or 1 end

local function levelLine(p)
	return (p.level or 0) > 0 and "Level " .. p.level .. (p.classText and p.classText ~= "" and " " .. p.classText or "") or nil
end

local function matches(p)
	if state.search == "" then return true end
	for _, text in ipairs({ p.name, p.rank or "", p.zone or "", p.note or "", p.classText or "" }) do
		if text:lower():find(state.search, 1, true) then return true end
	end
	return false
end

local function onlineFirst(a, b)
	if a.online ~= b.online then return a.online end
	if (a.rankIndex or 0) ~= (b.rankIndex or 0) then return (a.rankIndex or 0) < (b.rankIndex or 0) end
	return a.name < b.name
end

local function nameText(p) return p.online == false and p.name or J.PersonColored(p.name, p.class) end
local function statusText(p) return p.status and p.status ~= "" and p.status or "Online" end

-----------------------------------------
-- guild

-- A member's place in the roster, looked up at each use because it moves with every change.
local function rosterIndex(name)
	for i = 1, GetNumGuildMembers() or 0 do if GetGuildRosterInfo(i) == name then return i end end
end

local function guildRows()
	local rows = {}
	local all = GetNumGuildMembers() or 0
	for i = 1, all do
		local name, rank, rankIndex, level, classText, zone, note, officer, online, status, class = GetGuildRosterInfo(i)
		if name then
			local p = { name = name, rank = rank, rankIndex = rankIndex, level = level, classText = classText, zone = zone, note = note, officer = officer, online = online and true or false, status = status, class = class }
			if p.online then
				p.away, p.last = 0, statusText(p)
			else
				local y, m, d, h = GetGuildRosterLastOnline(i)
				p.away = y and ((y * 12 + m) * 30 + d) * 24 + h + 1 or LONG_AGO
				p.last = RecentTimeDate(y, m, d, h)
			end
			if matches(p) then table.insert(rows, p) end
		end
	end
	return rows, all == 0 and "Loading the roster..." or "Nobody matches."
end

local function editNote(p, officer)
	J.AskText((officer and "Officer note for " or "Note for ") .. p.name .. ":", SAVE or "Save", officer and p.officer or p.note, 31, function (text)
		local i = rosterIndex(p.name)
		if not i then return end
		if officer then GuildRosterSetOfficerNote(i, text) else GuildRosterSetPublicNote(i, text) end
	end, true)
end

local function guildCard(p)
	local guild, _, mine = GetGuildInfo("player")
	mine = mine or 99
	local lowest = (GuildControlGetNumRanks() or 1) - 1
	local own = p.name == UnitName("player")
	local actions = J.PersonActions(p.name, { online = p.online, guilded = true })
	local function add(text, why, run) table.insert(actions, { text = text, why = why, run = run }) end
	if CanEditPublicNote() then add("Edit Note", nil, function () editNote(p) end) end
	if CanEditOfficerNote() then add("Edit Officer Note", nil, function () editNote(p, true) end) end
	if not own and CanGuildPromote() then
		add("Promote", not (p.rankIndex > 1 and p.rankIndex > mine + 1) and "You can promote only up to the rank below your own." or nil, function () GuildPromote(p.name) end)
	end
	if not own and CanGuildDemote() then
		add("Demote", p.rankIndex <= mine and "You can demote only ranks below your own." or p.rankIndex >= lowest and "This is the lowest rank." or nil, function () GuildDemote(p.name) end)
	end
	if not own and IsGuildLeader() then
		add("Make Guild Master", nil, function ()
			local dialog = StaticPopup_Show("CONFIRM_GUILD_PROMOTE", p.name)
			if dialog then dialog.data = p.name end
		end)
	end
	if not own and CanGuildRemove() then
		add("Remove from Guild", p.rankIndex <= mine and "You can remove only ranks below your own." or nil, function ()
			J.Confirm("Remove " .. p.name .. " from the guild?", "Remove", function () GuildUninvite(p.name) end)
		end)
	end
	if own then
		add("Leave Guild", IsGuildLeader() and "Make somebody else guild master first." or nil, function () StaticPopup_Show("CONFIRM_GUILD_LEAVE", guild) end)
	end
	return { name = p.name, class = p.class, sub = levelLine(p), actions = actions, lines = {
		{ "Rank", p.rank }, { p.online and "Zone" or "Last zone", p.zone }, { p.online and "Status" or "Last online", p.last },
		{ "Note", p.note }, { "Officer note", CanViewOfficerNote() and p.officer or nil },
	} }
end

local function buildGuild(host)
	local bar = CreateFrame("Frame", nil, host)
	bar:SetPoint("TOPLEFT", host, "TOPLEFT", 0, 0)
	bar:SetPoint("TOPRIGHT", host, "TOPRIGHT", 0, 0)
	bar:SetHeight(46)
	local title = bar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	title:SetPoint("TOPLEFT", bar, "TOPLEFT", 8, -4)
	title:SetSize(560, 14)
	title:SetJustifyH("LEFT")
	local motd = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	motd:SetPoint("TOPLEFT", bar, "TOPLEFT", 8, -20)
	motd:SetSize(780, 24)
	motd:SetJustifyH("LEFT")
	motd:SetJustifyV("TOP")
	local invite = J.CreateButton(bar, "Invite to Guild", 120, 22)
	invite:SetPoint("RIGHT", bar, "RIGHT", -4, 0)
	invite:SetScript("OnClick", function () J.AskText("Invite which player to the guild?", "Invite", "", 12, function (name) GuildInvite(name) end) end)
	local edit = J.CreateButton(bar, "Edit Message", 110, 22)
	edit:SetPoint("RIGHT", invite, "LEFT", -4, 0)
	edit:SetScript("OnClick", function () J.AskText("Message of the day:", SAVE or "Save", GetGuildRosterMOTD() or "", 128, function (text) GuildSetMOTD(text) end, true) end)
	local offline = J.CreateCheck(bar, "Offline")
	offline:SetPoint("RIGHT", edit, "LEFT", -60, 0)
	offline:SetScript("OnClick", function (self)
		SetGuildRosterShowOffline(self:GetChecked())
		GuildRoster()
		views.guild.Draw()
	end)
	J.SetTooltip(offline, "Lists members who are offline too. The game's own guild window follows the same choice.")

	local below = CreateFrame("Frame", nil, host)
	below:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, 0)
	below:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", 0, 0)
	local people = J.CreatePeople(below, {
		hint = "Click a member for their notes and what you can do.",
		before = onlineFirst, rows = guildRows, card = guildCard,
		columns = {
			{ key = "name", name = "Name", left = 4, width = 130, text = nameText, value = function (p) return p.name end },
			{ key = "level", name = "Level", left = 138, width = 40, first = "down", text = function (p) return p.level end, value = function (p) return p.level end },
			{ key = "class", name = "Class", left = 184, width = 90, text = function (p) return p.classText end, value = function (p) return p.classText end },
			{ key = "rank", name = "Rank", left = 278, width = 120, text = function (p) return p.rank end, value = function (p) return p.rankIndex end },
			{ key = "zone", name = "Zone", left = 402, width = 160, text = function (p) return p.zone end, value = function (p) return p.zone end },
			{ key = "note", name = "Note", left = 566, width = 190, text = function (p) return p.note end, value = function (p) return p.note ~= "" and p.note or nil end },
			{ key = "last", name = "Last Online", left = 760, width = 110, text = function (p) return p.last end, value = function (p) return p.away end },
		},
	})
	local draw = people.Draw
	function people.Draw()
		local all, online = GetNumGuildMembers() or 0, 0
		for i = 1, all do if select(9, GetGuildRosterInfo(i)) then online = online + 1 end end
		title:SetText((GetGuildInfo("player") or "") .. "  |cffffffff" .. J.Number(online) .. " online|r")
		local text = GetGuildRosterMOTD() or ""
		motd:SetText(text ~= "" and text or "|cff808080No message of the day.|r")
		J.SetShown(edit, CanEditMOTD())
		J.SetEnabled(invite, CanGuildInvite())
		offline:SetChecked(GetGuildRosterShowOffline())
		draw()
	end
	function people.Ask() GuildRoster() end
	return people
end

-----------------------------------------
-- friends

local function friendRows()
	local rows = {}
	for i = 1, GetNumFriends() or 0 do
		local name, level, classText, zone, online, status, note = GetFriendInfo(i)
		if name then
			local p = { name = name, online = online and true or false, note = note or "", status = status }
			-- The client knows nothing else of a friend who is offline.
			if p.online then p.level, p.classText, p.zone, p.class = level, classText, zone, J.ClassFileOf(classText) end
			p.last = p.online and statusText(p) or "Offline"
			if matches(p) then table.insert(rows, p) end
		end
	end
	return rows, state.search ~= "" and "Nobody matches." or "Your friends list is empty."
end

local function friendCard(p)
	local actions = J.PersonActions(p.name, { online = p.online, friend = true })
	table.insert(actions, { text = "Edit Note", run = function ()
		J.AskText("Note for " .. p.name .. ":", SAVE or "Save", p.note, 48, function (text)
			SetFriendNotes(p.name, text)
			ShowFriends()
		end, true)
	end })
	table.insert(actions, { text = "Remove Friend", run = function () RemoveFriend(p.name) end })
	return { name = p.name, class = p.class, sub = levelLine(p), actions = actions, lines = { { "Zone", p.zone }, { "Status", p.last }, { "Note", p.note } } }
end

-- A view whose bar has one button at the right and what the list is at the left.
local function simpleView(host, text, button, click, spec)
	local label = host:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	label:SetPoint("TOPLEFT", host, "TOPLEFT", 8, -10)
	label:SetText(text)
	local b = J.CreateButton(host, button, 130, 22)
	b:SetPoint("TOPRIGHT", host, "TOPRIGHT", -4, -4)
	b:SetScript("OnClick", click)
	local below = CreateFrame("Frame", nil, host)
	below:SetPoint("TOPLEFT", host, "TOPLEFT", 0, -30)
	below:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", 0, 0)
	return J.CreatePeople(below, spec)
end

local function buildFriends(host)
	local people = simpleView(host, "Characters on your friends list.", "Add Friend", function ()
		J.AskText("Add which player as a friend?", "Add", "", 12, function (name) AddFriend(name) end)
	end, {
		hint = "Click a friend for their note and what you can do.",
		before = onlineFirst, rows = friendRows, card = friendCard,
		columns = {
			{ key = "name", name = "Name", left = 4, width = 140, text = nameText, value = function (p) return p.name end },
			{ key = "level", name = "Level", left = 148, width = 40, first = "down", text = function (p) return p.level end, value = function (p) return p.level end },
			{ key = "class", name = "Class", left = 194, width = 100, text = function (p) return p.classText end, value = function (p) return p.classText end },
			{ key = "zone", name = "Zone", left = 298, width = 180, text = function (p) return p.zone end, value = function (p) return p.zone end },
			{ key = "note", name = "Note", left = 482, width = 280, text = function (p) return p.note end, value = function (p) return p.note ~= "" and p.note or nil end },
			{ key = "last", name = "Status", left = 766, width = 100, text = function (p) return p.last end, value = function (p) return p.last end },
		},
	})
	function people.Ask() ShowFriends() end
	return people
end

-----------------------------------------
-- ignored

local function buildIgnored(host)
	local people = simpleView(host, "You don't see what these characters say, and they can't invite you.", "Ignore Player", function ()
		J.AskText("Ignore which player?", "Ignore", "", 12, function (name) AddIgnore(name) end)
	end, {
		hint = "Click a name to take it off the list.",
		rows = function ()
			local rows = {}
			for i = 1, GetNumIgnores() or 0 do
				local name = GetIgnoreName(i)
				local p = name and { name = name }
				if p and matches(p) then table.insert(rows, p) end
			end
			return rows, state.search ~= "" and "Nobody matches." or "You ignore nobody."
		end,
		card = function (p) return { name = p.name, actions = { { text = "Stop Ignoring", run = function () DelIgnore(p.name) end } } } end,
		columns = { { key = "name", name = "Name", left = 4, width = 300, text = nameText, value = function (p) return p.name end } },
	})
	function people.Ask() ShowFriends() end
	return people
end

-----------------------------------------
-- the page

local VIEWS = {
	{ key = "guild", name = "Guild", build = buildGuild },
	{ key = "friends", name = "Friends", build = buildFriends },
	{ key = "ignored", name = "Ignored", build = buildIgnored },
}

local function show(ask)
	if not (panel and panel:IsVisible()) then return end
	local key = shownView()
	for _, v in ipairs(VIEWS) do
		tabs[v.key]:SetSelected(v.key == key)
		if v.key == "guild" then J.SetEnabled(tabs.guild, IsInGuild()) end
		J.SetShown(v.host, v.key == key)
	end
	if ask then views[key].Ask() end
	views[key].Draw()
end

local function build(p)
	panel = p
	local prev
	for _, v in ipairs(VIEWS) do
		local tab = J.CreateTab(p, v.name, function ()
			saved().view = v.key
			show(true)
		end)
		if prev then tab:SetPoint("LEFT", prev, "RIGHT", 0, 0) else tab:SetPoint("TOPLEFT", p, "TOPLEFT", 4, -2) end
		prev, tabs[v.key] = tab, tab
		v.host = CreateFrame("Frame", nil, p)
		v.host:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -28)
		v.host:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 0)
		views[v.key] = v.build(v.host)
	end
	local search = J.CreateSearch(p, 200, { hint = "Search names, zones, and notes" })
	search:SetPoint("TOPRIGHT", p, "TOPRIGHT", -8, -4)
	search.onText = function (text)
		state.search = text:lower()
		show()
	end
	J.Guild = { views = views, tabs = tabs, search = search } -- for the tests
	p:HookScript("OnShow", function () show(true) end)

	local events = CreateFrame("Frame", nil, p)
	for _, e in ipairs({ "GUILD_ROSTER_UPDATE", "PLAYER_GUILD_UPDATE", "GUILD_MOTD", "FRIENDLIST_UPDATE", "IGNORELIST_UPDATE", "PARTY_MEMBERS_CHANGED" }) do events:RegisterEvent(e) end
	events:SetScript("OnEvent", function (_, event, changed)
		if not p:IsVisible() then return end
		-- The client says so when what it holds of the roster is old.
		if event == "GUILD_ROSTER_UPDATE" and changed then GuildRoster() end
		J.Debounce("tofu-guild", 0.2, function () show() end)
	end)
end

Journal.TofuTab("guild", { enabled = true, icon = "Interface\\Icons\\INV_Shirt_GuildTabard_01", build = build })

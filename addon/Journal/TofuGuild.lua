-- Tofu Worldview fork: the Guild page (Character tab, claude/cj/character.md): the guild's roster with its message of the day and what a rank may do, the friends list, and the ignore list, each a view of its own (Chris, 2026-12-29). Friends and Ignored work without a guild. The lists, notes, and actions are the client's own, as in the game's social window; race, faction, item level, whose account a character is on, and what the client keeps back about somebody offline come from the server (PPL, JournalTofuPeople.cpp), and without its answer those columns stay empty. Guild ranks, the event log, and the guild information stay in the game's window (Stock).

local J = Journal

local panel
local state = { search = "" }
local views, tabs = {}, {}
local HOUR = 3600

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

-- What is known of a character as one line: "Level 80 Orc Warrior".
local function levelLine(p)
	if (p.level or 0) == 0 then return nil end
	local line = "Level " .. p.level
	if J.RACE_NAME[p.race] then line = line .. " " .. J.RACE_NAME[p.race] end
	if p.classText and p.classText ~= "" then line = line .. " " .. p.classText end
	return line
end

-----------------------------------------
-- what the server adds, by view and name

local FRESH, AGAIN = 30, 5 -- seconds before it is asked again at an opening, and for a name it hasn't told yet
local LETTER = { guild = "G", friends = "F", ignored = "I" }
local told = { guild = {}, friends = {}, ignored = {} }
local askedAt = {}
local show

local function askServer(key, wait)
	if askedAt[key] and J.Now() - askedAt[key] < wait then return end
	askedAt[key] = J.Now()
	J.Request("PPL", { LETTER[key] }, function (result)
		if not result then return end
		local list, now = {}, GetTime()
		for _, r in ipairs(result.rows) do
			local flags = tonumber(r[7]) or 0
			list[J.Unescape(tostring(r[9]))] = {
				race = r[1], class = J.CLASS_FILE[r[2]], gender = r[3], level = r[4], itemLevel = r[5], away = r[6], at = now, zone = J.Unescape(tostring(r[8])),
				mine = bit.band(flags, 1) > 0, shared = bit.band(flags, 2) > 0, admin = bit.band(flags, 4) > 0, online = bit.band(flags, 8) > 0,
			}
		end
		told[key] = list
		show()
	end)
end

-- Fills a row with it. What the client itself says stays.
local function complete(p, key)
	local t = told[key][p.name]
	if not t then
		askServer(key, AGAIN)
		return p
	end
	p.known, p.race, p.gender, p.itemLevel, p.mine, p.shared, p.admin = true, t.race, t.gender, t.itemLevel, t.mine, t.shared, t.admin
	p.faction = J.RACE_FACTION[t.race]
	p.class = p.class or t.class
	p.classText = p.classText or J.ClassName(t.class and J.CLASS_ID[t.class])
	p.level = p.level or t.level
	p.zone = p.zone or t.zone
	if p.online == nil then
		p.online = t.online
		if p.online then p.away, p.last = 0, "Online" end
	end
	if not p.online and not p.away and not t.online then
		local hours = math.floor((t.away + GetTime() - t.at) / HOUR)
		p.away = hours + 1
		p.last = RecentTimeDate(math.floor(hours / 8760), math.floor(hours % 8760 / 720), math.floor(hours % 8760 % 720 / 24), hours % 24)
	end
	return p
end

-----------------------------------------
-- the Filter button's menu, one for the three views. What isn't known of somebody never hides them.

local function level(from, to) return function (p) return p.level and p.level >= from and p.level <= to end end
-- Hours since the logout; 0 is online.
local function away(from, to) return function (p) return p.away and p.away > from and p.away <= to end end

local classes = {}
for _, id in ipairs({ 1, 2, 3, 4, 5, 6, 7, 8, 9, 11 }) do
	local file = J.CLASS_FILE[id]
	table.insert(classes, { "class" .. id, J.ClassName(id), function (p) return p.class == file end })
end

J.UseFilter("guild", {
	J.Filters.Choices("Account", {
		{ "mine", "Your characters", function (p) return p.known and p.mine end, nil, "Characters on the account you are playing on. Shift-click lists only them." },
		{ "shared", "Shared with you", function (p) return p.known and p.shared end, nil, "Characters on accounts you have account sharing or an account family with." },
		{ "others", "Other players", function (p) return p.known and not p.mine and not p.shared end },
	}),
	J.Filters.Choices("Role", {
		{ "admin", "Admin characters", function (p) return p.known and p.admin end, nil, "Characters on a game master's account." },
		{ "player", "Player characters", function (p) return p.known and not p.admin end },
	}),
	J.Filters.Choices("Faction", {
		{ "horde", "Horde", function (p) return p.faction == "H" end },
		{ "alliance", "Alliance", function (p) return p.faction == "A" end },
	}),
	J.Filters.Choices("Last online", {
		{ "online", "Online now", away(-1, 0) },
		{ "day", "Within a day", away(0, 24) },
		{ "week", "Within a week", away(24, 168) },
		{ "month", "Within a month", away(168, 720) },
		{ "longer", "Longer ago", away(720, math.huge) },
	}),
	J.Filters.Choices("Level", {
		{ "level80", "80 and above", level(80, 255) },
		{ "level70", "70 to 79", level(70, 79) },
		{ "level60", "60 to 69", level(60, 69) },
		{ "level20", "20 to 59", level(20, 59) },
		{ "level2", "2 to 19", level(2, 19) },
		{ "level1", "1", level(1, 1) },
	}),
	J.Filters.Choices("Class", classes),
})

local function matches(p)
	if state.search == "" then return true end
	for _, text in ipairs({ p.name, p.rank or "", p.zone or "", p.note or "", p.classText or "", J.RACE_NAME[p.race] or "" }) do
		if text:lower():find(state.search, 1, true) then return true end
	end
	return false
end

-- The rows of a view that pass the search and the Filter, and what to say when none does.
local function listed(key, all, empty)
	local passes, rows = J.FilterTest("guild"), {}
	for _, p in ipairs(all) do
		complete(p, key)
		if matches(p) and passes(p) then table.insert(rows, p) end
	end
	return rows, #all == 0 and empty or "Nobody matches the search and the Filter."
end

local function onlineFirst(a, b)
	if (a.online or false) ~= (b.online or false) then return a.online or false end
	if (a.rankIndex or 0) ~= (b.rankIndex or 0) then return (a.rankIndex or 0) < (b.rankIndex or 0) end
	return a.name < b.name
end

local function nameText(p) return J.PersonColored(p.name, p.class, p.online == false) end
local function statusText(p) return p.status and p.status ~= "" and p.status or "Online" end

-- The columns every view starts with, and then its own.
local function columns(own)
	local out = {
		{ key = "race", name = "Race", left = 4, width = 36, text = function (p) return J.RaceIcon(p.race, p.gender, 16) end, value = function (p) return J.RACE_NAME[p.race] end },
		{ key = "class", name = "Class", left = 42, width = 40, text = function (p) return J.ClassIcon(J.CLASS_ID[p.class or ""], 16) end, value = function (p) return p.classText end },
		{ key = "name", name = "Name", left = 86, width = 122, text = nameText, value = function (p) return p.name end },
		{ key = "faction", name = "Faction", left = 212, width = 54, text = function (p) return J.CrestIcon(p.faction, 16) end, value = function (p) return p.faction end },
		{ key = "level", name = "Level", left = 270, width = 42, first = "down", text = function (p) return p.level end, value = function (p) return p.level end },
		{ key = "itemLevel", name = "iLevel", title = "Item level", tip = "The average of what they wear, or wore when they logged out.", left = 316, width = 44, first = "down",
			text = function (p) return p.itemLevel and (p.itemLevel > 0 and p.itemLevel or "-") end, value = function (p) return p.itemLevel end },
	}
	for _, c in ipairs(own) do table.insert(out, c) end
	return out
end
local function zoneColumn(left, width) return { key = "zone", name = "Zone", left = left, width = width, text = function (p) return p.zone end, value = function (p) return p.zone ~= "" and p.zone or nil end } end
local function noteColumn(left, width) return { key = "note", name = "Note", left = left, width = width, text = function (p) return p.note end, value = function (p) return p.note ~= "" and p.note or nil end } end
local function lastColumn(left) return { key = "last", name = "Last Online", left = left, width = 84, text = function (p) return p.last end, value = function (p) return p.away end } end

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
				p.away = y and ((y * 12 + m) * 30 + d) * 24 + h + 1 or nil
				p.last = y and RecentTimeDate(y, m, d, h) or nil
			end
			table.insert(rows, p)
		end
	end
	return listed("guild", rows, "Loading the roster...")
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
	return { name = p.name, class = p.class, sub = levelLine(p), actions = actions, lines = { { "Officer note", CanViewOfficerNote() and p.officer or nil } } }
end

-- What the bar over a view says at its right; online nil where it isn't counted.
local function figure(online, all, shown)
	return (online and J.Number(online) .. " online, " or "") .. J.Number(all) .. " in all" .. (shown < all and ", " .. J.Number(shown) .. " listed" or "")
end

local function buildGuild(host)
	local top, below = J.CreatePeopleTop(host)
	local invite = J.CreateButton(top.body, "Invite to Guild", 120, 22)
	invite:SetPoint("RIGHT", top.body, "RIGHT", -10, 1)
	invite:SetScript("OnClick", function () J.AskText("Invite which player to the guild?", "Invite", "", 12, function (name) GuildInvite(name) end) end)
	local edit = J.CreateButton(top.body, "Edit Message", 110, 22)
	edit:SetPoint("RIGHT", invite, "LEFT", -4, 0)
	edit:SetScript("OnClick", function () J.AskText("Message of the day:", SAVE or "Save", GetGuildRosterMOTD() or "", 128, function (text) GuildSetMOTD(text) end, true) end)
	local head = top.body:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	head:SetPoint("TOPLEFT", top.body, "TOPLEFT", 12, -5)
	head:SetText("Message of the Day")
	local motd = top.body:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	motd:SetPoint("TOPLEFT", top.body, "TOPLEFT", 12, -19)
	motd:SetPoint("RIGHT", edit, "LEFT", -12, 0)
	motd:SetHeight(12)
	motd:SetJustifyH("LEFT")
	local people = J.CreatePeople(below, {
		title = "Members", cardTitle = "Member",
		hint = "Click a member for their notes and what you can do.",
		before = onlineFirst, rows = guildRows, card = guildCard,
		columns = columns({
			{ key = "rank", name = "Rank", left = 364, width = 100, text = function (p) return p.rank end, value = function (p) return p.rankIndex end },
			zoneColumn(468, 136), noteColumn(608, 162), lastColumn(774),
		}),
	})
	local draw = people.Draw
	function people.Draw()
		local all, online = GetNumGuildMembers() or 0, 0
		for i = 1, all do if select(9, GetGuildRosterInfo(i)) then online = online + 1 end end
		local text = GetGuildRosterMOTD() or ""
		motd:SetText(text ~= "" and text or "|cff808080No message of the day.|r")
		J.SetShown(edit, CanEditMOTD())
		J.SetEnabled(invite, CanGuildInvite())
		draw()
		top.title:SetText(GetGuildInfo("player") or "")
		top.figure:SetText(figure(online, all, #people.rows))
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
			if p.online then p.level, p.classText, p.zone, p.class, p.away, p.last = level, classText, zone, J.ClassFileOf(classText), 0, statusText(p) end
			table.insert(rows, p)
		end
	end
	return listed("friends", rows, "Your friends list is empty.")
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
	return { name = p.name, class = p.class, sub = levelLine(p), actions = actions }
end

-- A view whose top card says what the list is and has one button. count() gives how many are online (nil: not counted) and how many there are.
local function simpleView(host, name, text, button, click, count, spec)
	local top, below = J.CreatePeopleTop(host, name)
	local label = top.body:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	label:SetPoint("LEFT", top.body, "LEFT", 12, 1)
	label:SetText(text)
	local b = J.CreateButton(top.body, button, 130, 22)
	b:SetPoint("RIGHT", top.body, "RIGHT", -10, 1)
	b:SetScript("OnClick", click)
	local people = J.CreatePeople(below, spec)
	local draw = people.Draw
	function people.Draw()
		draw()
		local online, all = count()
		top.figure:SetText(figure(online, all, #people.rows))
	end
	return people
end

local function buildFriends(host)
	local people = simpleView(host, "Friends List", "Characters on your friends list.", "Add Friend", function ()
		J.AskText("Add which player as a friend?", "Add", "", 12, function (name) AddFriend(name) end)
	end, function ()
		local online, all = 0, GetNumFriends() or 0
		for i = 1, all do if select(5, GetFriendInfo(i)) then online = online + 1 end end
		return online, all
	end, {
		title = "Friends", cardTitle = "Friend",
		hint = "Click a friend for their note and what you can do.",
		before = onlineFirst, rows = friendRows, card = friendCard,
		columns = columns({ zoneColumn(364, 150), noteColumn(518, 252), lastColumn(774) }),
	})
	function people.Ask() ShowFriends() end
	return people
end

-----------------------------------------
-- ignored

local function buildIgnored(host)
	local people = simpleView(host, "Ignore List", "You don't see what these characters say, and they can't invite you.", "Ignore Player", function ()
		J.AskText("Ignore which player?", "Ignore", "", 12, function (name) AddIgnore(name) end)
	end, function () return nil, GetNumIgnores() or 0 end, {
		title = "Ignored", cardTitle = "Character",
		hint = "Click a name to take it off the list.",
		rows = function ()
			local rows = {}
			for i = 1, GetNumIgnores() or 0 do
				local name = GetIgnoreName(i)
				if name then table.insert(rows, { name = name }) end
			end
			return listed("ignored", rows, "You ignore nobody.")
		end,
		before = onlineFirst,
		card = function (p) return { name = p.name, class = p.class, sub = levelLine(p), actions = { { text = "Stop Ignoring", run = function () DelIgnore(p.name) end } } } end,
		columns = columns({ zoneColumn(364, 200), lastColumn(568) }),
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

function show(ask)
	if not (panel and panel:IsVisible()) then return end
	local key = shownView()
	for _, v in ipairs(VIEWS) do
		tabs[v.key]:SetSelected(v.key == key)
		if v.key == "guild" then J.SetEnabled(tabs.guild, IsInGuild()) end
		J.SetShown(v.host, v.key == key)
	end
	if ask then
		views[key].Ask()
		askServer(key, FRESH)
	end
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
		v.host:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -34)
		v.host:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 0)
		views[v.key] = v.build(v.host)
	end
	local search = J.CreateSearch(p, 200, {})
	search:SetPoint("TOPRIGHT", p, "TOPRIGHT", -8, -4)
	search.onText = function (text)
		state.search = text:lower()
		show()
	end
	J.Guild = { views = views, tabs = tabs, search = search } -- for the tests
	-- The Filter decides who is listed, so the page needs the whole roster. The game's own choice comes back with leaving it.
	local offline
	p:HookScript("OnShow", function ()
		offline = GetGuildRosterShowOffline() and true or false
		if not offline then SetGuildRosterShowOffline(true) end
		show(true)
	end)
	p:HookScript("OnHide", function () if offline == false then SetGuildRosterShowOffline(false) end end)
	J.On("FILTER_CHANGED", function (scope) if scope == "guild" then show() end end)
	J.On("START_OVER", function () state.search = "" end)

	local events = CreateFrame("Frame", nil, p)
	for _, e in ipairs({ "GUILD_ROSTER_UPDATE", "PLAYER_GUILD_UPDATE", "GUILD_MOTD", "FRIENDLIST_UPDATE", "IGNORELIST_UPDATE", "PARTY_MEMBERS_CHANGED" }) do events:RegisterEvent(e) end
	events:SetScript("OnEvent", function (_, event, changed)
		if not p:IsVisible() then return end
		-- The client says so when what it holds of the roster is old.
		if event == "GUILD_ROSTER_UPDATE" and changed then GuildRoster() end
		J.Debounce("tofu-guild", 0.2, function () show() end)
	end)
end

J.RegisterPlace("guild", {
	get = function ()
		local key = shownView()
		local person = views[key] and views[key].picked
		local name = person
		for _, v in ipairs(VIEWS) do if v.key == key and not person then name = v.name end end
		return { view = key, person = person, name = name }
	end,
	set = function (p)
		saved().view = p.view
		if views[p.view] then views[p.view].picked = p.person end
		show(true)
	end,
})

Journal.TofuTab("guild", { enabled = true, icon = "Interface\\Icons\\INV_Shirt_GuildTabard_01", build = build })

-- The Guild, Group, and Who pages (TofuGuild.lua, TofuGroup.lua, TofuWho.lua, shared TofuPeople.lua) on the smoke test's stand-in for the game: the roster, its order, search, and Filter, what the server adds (race, item level, whose account), the game's own offline setting left as it was, what each rank may do, notes with the roster moving under them, friends, the ignore list, a party, a raid with its groups, the settings and resets over them, a member's menu, roles, raid buffs, dragging, and a ready check, and that the game's own Who window stays shut while the page searches and gets its event back afterwards. Run: lua tools/people_test.lua addon/Journal (Lua 5.3 or later); expected: people test OK.
local dir = arg and arg[1] or "addon/Journal"
arg = { dir }
local function read(path) local f = assert(io.open(path)) local s = f:read("*a") f:close() return s end
local source = read("tools/addon_smoke_test.lua")
local first = assert(source:find('\nstep("raids tab', 1, true), "addon_smoke_test.lua no longer has its raids step")
source = source:sub(1, first) .. "\nCHECK({ step = step, tick = tick, find = find, textShown = textShown, fire = fire, popup = function () return popup end, errors = function () return errors end })\n"
date = date or os.date
-- What the server says of each list; nil as an older server that doesn't know the command.
PEOPLE = {
	G = { "5,8,1,12,20,5450000,0,Elwynn Forest,Zed", "2,1,0,80,213,0,9,Dalaran,%s", "1,8,0,80,0,0,10,The Storm Peaks,Abe", "4,1,1,80,187,93600,4,Icecrown,Boss" },
	F = { "1,8,0,70,99,0,8,Shattrath City,Pal", "10,2,1,23,27,61200,1,Ghostlands,Gone" },
	I = { "8,4,0,41,45,864000,0,Tanaris,Spammer" },
}
source = assert(source:gsub('list%("PPL", req, "0", {}%)', 'if PEOPLE then list("PPL", req, "1", PEOPLE[args[3]]) else reply("ERR:" .. req .. ":unknown") end', 1))

-- The Group page's server: a few of the sources, by the real numbers of their categories, spells, and talents, and the members of GROUP.
SOURCES = { "1,15,2,0,14749,5,1,2", "2,15,1,0,1243,5,0,0", "3,31,2,0,7386,1,0,0", "4,13,2,1,20217,2,0,0", "5,16,1,6,469,1,0,0", "6,19,1,1,19742,2,0,0", "7,2,1,6,6673,1,0,0", "8,20,2,0,34914,5,3,1" }
GROUP, MAY = {}, 1
source = assert(source:gsub('list%(cmd, req, "0", {}%)\n\telse\n', [[if cmd == "GRPB" then list(cmd, req, "8", SOURCES) else list(cmd, req, #GROUP .. ":" .. MAY, GROUP) end
	elseif cmd == "GRPC" then
		SET = args[3] .. ":" .. args[4]
		for i, r in ipairs(GROUP) do GROUP[i] = r:gsub("^(M," .. args[3] .. ",.*,)%%d(,[^,]*)$", "%%1" .. args[4] .. "%%2") end
		list(cmd, req, "0", {})
	else
]], 1))

local did = {}
local function record(name) _G[name] = function (...) table.insert(did, name .. "(" .. table.concat((function (...) local o = {} for i = 1, select("#", ...) do o[i] = tostring((select(i, ...))) end return o end)(...), ",") .. ")") end end
local function last() return did[#did] end

function CHECK(t)
	local J, tick, step, fire = Journal, t.tick, t.step, t.fire
	for _, n in ipairs({ "GuildPromote", "GuildDemote", "GuildUninvite", "GuildInvite", "GuildSetMOTD", "GuildRosterSetPublicNote", "GuildRosterSetOfficerNote", "AddFriend", "RemoveFriend", "SetFriendNotes", "AddIgnore", "DelIgnore", "InviteUnit", "UninviteUnit", "PromoteToLeader", "PromoteToAssistant", "DemoteAssistant", "SetRaidSubgroup", "ConvertToRaid", "DoReadyCheck", "LeaveParty", "SendWho", "SetWhoToUI", "ChatFrame_SendTell", "ToggleFriendsFrame" }) do record(n) end
	local ME = UnitName("player")
	PEOPLE.G[2] = PEOPLE.G[2]:format(ME)
	-- name, rank, rankIndex, level, class, zone, note, officer note, online, status, file
	local ROSTER = {
		{ "Zed", "Initiate", 4, 12, "Mage", "Elwynn Forest", "alt of Bob", "watch him", nil, "", "MAGE" },
		{ ME, "Officer", 1, 80, "Warrior", "Dalaran", "", "", 1, "", "WARRIOR" },
		{ "Abe", "Member", 3, 80, "Mage", "The Storm Peaks", "tailor", "", 1, "<AFK>", "MAGE" },
		{ "Boss", "Guild Master", 0, 80, "Warrior", "Icecrown", "", "", nil, "", "WARRIOR" },
	}
	local AWAY = { Zed = { 0, 2, 3, 4 }, Boss = { 0, 0, 1, 2 } }
	local guilded, mine, offline = true, 1, false
	IsInGuild = function () return guilded and 1 or nil end
	GetGuildInfo = function () if guilded then return "Tofu Worldview", "Officer", mine end end
	GetNumGuildMembers = function () return guilded and #ROSTER or 0 end
	GetGuildRosterInfo = function (i) return table.unpack(ROSTER[i] or {}, 1, 11) end
	GetGuildRosterLastOnline = function (i) return table.unpack(AWAY[ROSTER[i][1]]) end
	GetGuildRosterShowOffline = function () return offline or nil end
	SetGuildRosterShowOffline = function (on) offline = on end
	RecentTimeDate = function (y, m, d) return m > 0 and m .. " months" or d .. " days" end
	GetGuildRosterMOTD = function () return "Raid on Friday" end
	GuildControlGetNumRanks = function () return 5 end
	for _, n in ipairs({ "CanGuildPromote", "CanGuildDemote", "CanGuildRemove", "CanGuildInvite", "CanEditPublicNote", "CanEditOfficerNote", "CanViewOfficerNote", "CanEditMOTD" }) do _G[n] = function () return 1 end end
	IsGuildLeader = function () return mine == 0 and 1 or nil end
	local FRIENDS = { { "Pal", 70, "Mage", "Shattrath City", 1, "", "good healer" }, { "Gone", 0, "Unknown", "Unknown", nil, "", nil } }
	GetNumFriends = function () return #FRIENDS end
	GetFriendInfo = function (i) for k, f in ipairs(FRIENDS) do if i == k or i == f[1] then return table.unpack(f, 1, 7) end end end
	local IGNORED = { "Spammer" }
	GetNumIgnores = function () return #IGNORED end
	GetIgnoreName = function (i) return IGNORED[i] end
	IsInInstance = function () return nil, "none" end

	local function names(people) local o = {} for _, p in ipairs(people.rows) do table.insert(o, p.name) end return table.concat(o, " ") end
	local function action(card, text)
		for i = 1, card.buttons.used do local b = card.buttons.items[i] if b:GetText() == text then return b end end
	end
	local function press(card, text)
		local b = assert(action(card, text), "no button " .. text)
		assert(not b.act.why, text .. " is gray: " .. tostring(b.act.why))
		b.__scripts.OnClick(b)
	end
	local function answer(text) t.popup().data.run(text) end

	step("the guild: online first, then by rank; columns, search, and the message of the day", function ()
		assert(J.OpenTab("guild")) tick(1)
		local g = J.Guild.views.guild
		assert(names(g) == ME .. " Abe Boss Zed", names(g))
		assert(t.textShown("Raid on Friday") and t.textShown("2 online") and t.textShown("2 months"), "bar or last online")
		g.order.Click("name") g.Draw()
		assert(names(g):find("^Abe Boss"), "by name: " .. names(g))
		g.order.Click("last") g.Draw()
		assert(names(g):find("Boss Zed$"), "by last online: " .. names(g))
		J.Guild.search:SetText("TAILOR") tick(1)
		assert(names(g) == "Abe", "search: " .. names(g))
		J.Guild.search:SetText("") tick(1)
	end)
	step("the views stand in cards with gaps between them", function ()
		assert(t.textShown("Message of the Day") and t.textShown("Members") and t.textShown("2 online, 4 in all"), "the guild's cards")
		local left, right = J.CreatePeopleFrames(CreateFrame("Frame"), "List", "Card")
		local _, beside, _, x = left:GetPoint()
		assert(beside == right and x == -8 and left.title:GetText() == "List" and right.title:GetText() == "Card", "no gap between the two cards")
	end)
	step("the guild's icons, item levels, and accounts, and what the Filter hides", function ()
		local g = J.Guild.views.guild
		local by = {} for _, p in ipairs(g.rows) do by[p.name] = p end
		assert(by.Zed.race == 5 and by.Zed.faction == "H" and by.Boss.faction == "A" and by[ME].itemLevel == 213, "race, faction, or item level")
		g.order.Click("itemLevel") g.Draw()
		assert(names(g) == ME .. " Boss Zed Abe", "by item level: " .. names(g))
		g.order.Click("race") g.Draw()
		assert(names(g):find("^Abe Boss"), "by race: " .. names(g))
		J.ShowOnly("guild", "mine") tick(0.5)
		assert(names(g) == ME and t.textShown("4 in all, 1 listed"), "only your own: " .. names(g))
		J.ShowOnly("guild", "shared") tick(0.5) assert(names(g) == "Abe", names(g))
		J.ResetFilters("guild") J.SetFilterShown("guild", "admin", false) tick(0.5)
		assert(not names(g):find("Boss") and #g.rows == 3, "no admins: " .. names(g))
		J.ResetFilters("guild") J.ShowOnly("guild", "online") tick(0.5) assert(#g.rows == 2, "online: " .. names(g))
		J.ShowOnly("guild", "longer") tick(0.5) assert(names(g) == "Zed", "longer ago: " .. names(g))
		J.ResetFilters("guild") J.ShowOnly("guild", "level2") tick(0.5) assert(names(g) == "Zed", "levels: " .. names(g))
		J.ResetFilters("guild") J.ShowOnly("guild", "class1") tick(0.5) assert(#g.rows == 2, "warriors: " .. names(g))
		J.ResetFilters("guild") tick(0.5) assert(#g.rows == 4)
		J.Guild.search:SetText("undead") tick(1) assert(names(g) == "Zed", "search by race") J.Guild.search:SetText("") tick(1)
	end)
	step("the page lists the whole roster and gives the game's choice back", function ()
		assert(offline == 1 or offline == true, "the roster isn't whole")
		J.OpenTab("stats") tick(0.5) assert(offline == false, "the game's own choice is changed")
		J.OpenTab("guild") tick(0.5)
	end)
	step("the card's buttons stand in two columns", function ()
		local g = J.Guild.views.guild
		g.Pick("Abe")
		local _, _, _, x1, y1 = g.card.buttons.items[1]:GetPoint(1)
		local _, _, _, x2, y2 = g.card.buttons.items[2]:GetPoint(1)
		local _, _, _, x3, y3 = g.card.buttons.items[3]:GetPoint(1)
		assert(y1 == y2 and x2 > x1 + 100 and x3 == x1 and y3 < y1, "not two columns")
	end)
	step("what an officer may do with each rank", function ()
		local g = J.Guild.views.guild
		g.Pick("Boss")
		assert(action(g.card, "Whisper").act.why and action(g.card, "Demote").act.why and action(g.card, "Remove from Guild").act.why and action(g.card, "Promote").act.why, "the guild master, offline")
		assert(not action(g.card, "Make Guild Master") and not action(g.card, "Invite to Guild"), "too much for an officer")
		g.Pick("Abe")
		press(g.card, "Promote") assert(last() == "GuildPromote(Abe)")
		press(g.card, "Demote") assert(last() == "GuildDemote(Abe)")
		press(g.card, "Whisper") assert(last() == "ChatFrame_SendTell(Abe)")
		press(g.card, "Remove from Guild") assert(last() ~= "GuildUninvite(Abe)", "it doesn't ask first")
		answer() assert(last() == "GuildUninvite(Abe)")
		g.Pick("Zed")
		assert(action(g.card, "Demote").act.why == "This is the lowest rank.")
		assert(t.textShown("watch him"), "officer note")
		press(g.card, "Edit Note")
		table.insert(ROSTER, 1, table.remove(ROSTER)) -- the roster moves while the box is open
		answer("") assert(last() == "GuildRosterSetPublicNote(2,)", last())
		g.Pick(ME)
		assert(action(g.card, "Leave Guild") and not action(g.card, "Whisper") and not action(g.card, "Promote"), "yourself")
	end)
	step("friends and the ignore list, and without a guild", function ()
		J.Guild.tabs.friends.__scripts.OnClick(J.Guild.tabs.friends) tick(0.5)
		local f = J.Guild.views.friends
		assert(names(f) == "Pal Gone", names(f))
		local gone = f.rows[2]
		assert(t.textShown("Friends List") and t.textShown("1 online, 2 in all"), "the friends' cards")
		assert(gone.level == 23 and gone.classText and gone.zone == "Ghostlands" and gone.itemLevel == 27 and gone.last == "0 days" and gone.away == 18, "an offline friend's details")
		f.Pick("Gone") assert(action(f.card, "Invite to Group").act.why, "an offline friend can be invited")
		press(f.card, "Remove Friend") assert(last() == "RemoveFriend(Gone)")
		f.Pick("Pal") assert(not action(f.card, "Add Friend"))
		press(f.card, "Edit Note") answer("tank") assert(did[#did] == "SetFriendNotes(Pal,tank)")
		press(f.card, "Invite to Group") assert(last() == "InviteUnit(Pal)")
		J.Guild.tabs.ignored.__scripts.OnClick(J.Guild.tabs.ignored) tick(0.5)
		local spammer = J.Guild.views.ignored.rows[1]
		assert(spammer.level == 41 and spammer.faction == "H" and spammer.last == "10 days", "an ignored player's details")
		J.Guild.views.ignored.Pick("Spammer")
		press(J.Guild.views.ignored.card, "Stop Ignoring") assert(last() == "DelIgnore(Spammer)")
		J.Guild.tabs.guild.__scripts.OnClick(J.Guild.tabs.guild)
		assert(J.StockSocialTab() == 3)
		guilded = false
		fire("PLAYER_GUILD_UPDATE") tick(1)
		assert(J.StockSocialTab() == 1 and names(f) == "Pal Gone" and t.textShown("Characters on your friends list"), "no friends without a guild")
		guilded = true
	end)

	local party, raid = 0, {}
	GetNumPartyMembers = function () return party end
	GetNumRaidMembers = function () return #raid end
	GetPartyMember = function (i) return i <= party and 1 or nil end
	local lead = 1
	IsPartyLeader = function () return #raid == 0 and lead or nil end
	IsRaidLeader = function () return #raid > 0 and lead or nil end
	IsRaidOfficer = function () return #raid > 0 and lead or nil end
	UnitIsPartyLeader = function (u) return u == "player" and 1 or nil end
	local unitName, unitClass, unitLevel = UnitName, UnitClass, UnitLevel
	UnitName = function (u) return u == "party1" and "Abe" or unitName(u) end
	UnitClass = function (u) if u == "party1" then return "Mage", "MAGE" end return unitClass(u) end
	UnitLevel = function (u) return u == "party1" and 80 or unitLevel(u) end
	UnitIsDeadOrGhost = function () end
	local loot, dungeonMode, raidMode = "group", 1, 2
	GetLootMethod = function () return loot end
	GetLootThreshold = function () return 2 end
	GetDungeonDifficulty = function () return dungeonMode end
	GetRaidDifficulty = function () return raidMode end
	local inside, dynamic = nil, nil
	IsInInstance = function () return inside, inside and "raid" or "none" end
	GetInstanceInfo = function () return "Icecrown Citadel", "raid", raidMode, "", 25, 0, dynamic end
	CanChangePlayerDifficulty = function () return dynamic end
	_GetPlayerDifficultyMenuOptions = function () return 2, "RAID_DIFFICULTY4" end
	HasLFGRestrictions = function () end
	local canReset, resetCount = 1, 0
	CanShowResetInstances, ResetInstances = function () return canReset end, function () resetCount = resetCount + 1 end
	GetRaidTargetIndex = function () end
	CLASS_ICON_TCOORDS = CLASS_ICON_TCOORDS or setmetatable({}, { __index = function () return { 0, 0.25, 0, 0.25 } end })
	for _, n in ipairs({ "SetLootMethod", "SetLootThreshold", "SwapRaidSubgroup", "SetRaidDifficulty", "SetDungeonDifficulty" }) do record(n) end
	local ready = {}
	GetReadyCheckStatus = function (u) return ready[u] end
	local menu
	EasyMenu = function (items) menu = items end
	CloseDropDownMenus = function () end
	-- A line of a menu by the start of its text, in a submenu when two are given.
	local function pick(items, text, inside)
		for _, i in ipairs(items) do
			if i.text:gsub("|T.-|t ?", ""):find(text, 1, true) == 1 then
				if not inside then return i end
				return assert(i.menuList, text .. " doesn't open") and pick(i.menuList, inside)
			end
		end
	end
	local function hover(frame)
		local lines = {}
		local tip = GameTooltip
		local add, double, set = tip.AddLine, tip.AddDoubleLine, tip.SetText
		tip.SetText = function (_, s) table.insert(lines, s) end
		tip.AddLine = function (_, s) table.insert(lines, s) end
		tip.AddDoubleLine = function (_, l, r) table.insert(lines, l .. " = " .. r) end
		frame.__scripts.OnEnter(frame)
		tip.AddLine, tip.AddDoubleLine, tip.SetText = add, double, set
		return (table.concat(lines, "\n"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t ?", ""))
	end
	local function row(name) for _, r in ipairs(J.Group.rows) do if r.category and r.category.name == name then return r end end end

	step("the group: alone, a party, and a raid", function ()
		J.OpenTab("group") tick(0.5)
		local g = J.Group
		assert(g.cards[1]:IsShown() and not g.cards[2]:IsShown() and t.textShown("Not in a group"), "alone")
		local c = g.controls
		assert(c.dungeonMode:IsEnabled() and c.raidMode:IsEnabled() and not c.loot:IsEnabled() and hover(c.loot):find("not in a group", 1, true), "the settings alone")
		assert(c.dungeonMode:GetText() == "Dungeon: Normal" and c.raidMode:GetText() == "Raid: 25 Player", c.raidMode:GetText())
		assert(g.resets.raids:IsShown() and g.resets.raids:GetText() == "Reset Raids: 250g" and g.resets.raids:IsEnabled(), g.resets.raids:GetText())
		J.Confirm = function (text, _, run) ASKED = text run() end
		g.resets.dungeons.__scripts.OnClick(g.resets.dungeons) tick(2)
		assert(resetCount == 1 and ASKED:find("^Reset your dungeons"), "the game's reset")
		canReset = nil tick(0.1) g.resets.Draw()
		assert(not g.resets.dungeons:IsEnabled() and hover(g.resets.dungeons):find("nothing to reset", 1, true), hover(g.resets.dungeons))
		canReset = 1
		party = 1 fire("PARTY_MEMBERS_CHANGED") tick(1)
		local slot = g.cards[1].slots[2]
		assert(slot.person.name == "Abe" and g.cards[1].slots[1].crown:IsShown() and g.controls.raid:IsEnabled(), "the party")
		slot.__scripts.OnClick(slot, "RightButton")
		pick(menu, "Make Leader").func() assert(last() == "PromoteToLeader(Abe,1)")
		pick(menu, "Uninvite").func() assert(last() == "UninviteUnit(Abe)")
		for _, gone in ipairs({ "Whisper", "Inspect", "Trade", "Raid Target Icon", "Move to Group", "Set Main Tank", "Make Master Looter", "Ignore" }) do assert(not pick(menu, gone), gone .. " is in a party member's menu") end
		assert(menu[#menu].text == "Cancel" and #g.menuOf(ME) == 2, "the own menu has more than its name and Cancel before the server answers: " .. #g.menuOf(ME))
		local c = g.controls
		assert(c.loot:IsEnabled() and c.loot:GetText() == "Loot: Group Loot", c.loot:GetText())
		local function open(b) b.__scripts.OnClick(b) return menu end
		pick(open(c.loot), "Free for All").func() assert(last() == "SetLootMethod(freeforall,nil)" or last():find("^SetLootMethod%(freeforall"), last())
		pick(open(c.loot), "Master Looter").func() assert(last() == "SetLootMethod(master," .. ME .. ")", last())
		assert(pick(menu, "Loot Threshold").isTitle and #menu == 10, "the threshold")
		menu[10].func() assert(last() == "SetLootThreshold(4)", last())
		pick(open(c.raidMode), "25 Player (Heroic)").func() assert(last() == "SetRaidDifficulty(4)", last())
		pick(open(c.dungeonMode), "Heroic").func() assert(last() == "SetDungeonDifficulty(2)", last())
		dungeonMode, raidMode, loot = 2, 4, "master" tick(1)
		assert(c.dungeonMode:GetText() == "Dungeon: Heroic" and c.raidMode:GetText() == "Raid: 25 Player (Heroic)" and c.loot:GetText() == "Loot: Master Looter", "a change doesn't show")
		pick(g.menuOf("Abe"), "Make Master Looter").func() assert(last() == "SetLootMethod(master,Abe)", last())
		inside = 1 fire("PLAYER_DIFFICULTY_CHANGED") tick(1)
		assert(not c.dungeonMode:IsEnabled() and not c.raidMode:IsEnabled() and not g.resets.dungeons:IsEnabled() and hover(c.raidMode):find("Not inside", 1, true), "changed from inside")
		dynamic, raidMode = 1, 2 fire("PLAYER_DIFFICULTY_CHANGED") tick(1)
		assert(c.raidMode:IsEnabled() and pick(open(c.raidMode), "10 Player").disabled and not pick(menu, "25 Player (Heroic)").disabled, "Icecrown's switch")
		inside, dynamic = nil, nil
		-- name, rank, group, level, class, file, zone, online, dead, role, looter
		raid = { { ME, 2, 1, 80, "Warrior", "WARRIOR", "Naxxramas", 1 }, { "Abe", 0, 2, 80, "Mage", "MAGE", "Naxxramas", 1, nil, "MAINTANK" }, { "Bea", 1, 2, 0, "Paladin", "PALADIN", "Naxxramas", nil } }
		for i = 1, 5 do table.insert(raid, { "Third" .. i, 0, 3, 80, "Priest", "PRIEST", "Naxxramas", 1 }) end
		GetRaidRosterInfo = function (i) return table.unpack(raid[i] or {}, 1, 11) end
		GROUP = {
			"M,1,1,1,0,80,1,5,3,53,1,0," .. ME, "B,1,31,51,71",
			"M,2,7,8,1,80,1,0,0,0,3,0,Abe",
			"M,3,1,2,1,77,0,51,5,15,2,0,Bea",
			"M,4,1,5,0,80,1,14,57,0,2,0,Third1", "B,4,11,21",
			"M,5,1,2,0,80,1,0,5,60,3,0,Third2", "B,5,41,61",
		}
		fire("RAID_ROSTER_UPDATE") tick(1)
		slot = g.cards[2].slots[1]
		assert(g.cards[8]:IsShown() and slot.role:IsShown() and not g.controls.raid:IsShown() and t.textShown("8 in the raid"), "the raid")
		slot.__scripts.OnClick(slot, "RightButton")
		pick(menu, "Make Assistant").func() assert(last() == "PromoteToAssistant(Abe,1)")
		assert(pick(menu, "Remove Main Tank") and pick(menu, "Set Main Assist"), "main tank and assist")
		table.insert(raid, 2, table.remove(raid)) -- places move
		lead = nil MAY = 0 fire("RAID_ROSTER_UPDATE") tick(1)
		local mine = g.menuOf("Abe")
		assert(not pick(mine, "Make Assistant") and not pick(mine, "Uninvite") and not g.controls.dungeonMode:IsEnabled() and not g.controls.loot:IsEnabled() and not g.resets.dungeons:IsEnabled() and hover(g.controls.loot):find("Only the leader", 1, true) and pick(mine, "Role").disabled and not pick(g.menuOf(ME), "Role").disabled and not g.controls.check:IsEnabled(), "a member leads")
		lead = 1 MAY = 1 fire("RAID_ROSTER_UPDATE") tick(1)
	end)
	step("roles, levels of the offline, and the composition", function ()
		local g = J.Group
		local function slotOf(name) for _, c in ipairs(g.cards) do for _, s in ipairs(c.slots) do if s.person and s.person.name == name then return s end end end end
		assert(slotOf("Bea").person.level == 77 and slotOf(ME).person.role == 1 and slotOf("Bea").person.role == 2 and slotOf("Abe").person.role == 3, "roles by themselves, or an offline level")
		assert(slotOf(ME).part:IsShown() and slotOf(ME).race:IsShown() and slotOf(ME).class:IsShown(), "icons")
		assert(not slotOf("Third5").part:IsShown(), "a role for somebody the server didn't name")
		assert(#g.lower.counts[1].people == 1 and #g.lower.counts[2].people == 2 and #g.lower.counts[3].people == 2, "role counts")
		assert(hover(g.lower.counts[2]):find("Bea = Offline", 1, true), hover(g.lower.counts[2]))
		pick(g.menuOf("Abe"), "Role", "Tank").func() tick(1)
		assert(SET == "2:1" and slotOf("Abe").person.role == 1, "the role isn't set: " .. tostring(SET))
		assert(hover(slotOf("Abe")):find("Role = Tank, set by hand", 1, true), hover(slotOf("Abe")))
		pick(g.menuOf("Abe"), "Role", "Automatic: Damage").func() tick(1)
		assert(SET == "2:0" and slotOf("Abe").person.role == 3, "back to automatic")
		GROUP[3] = "M,2,7,8,1,80,1,0,0,0,3,2,Abe"
		fire("CHAT_MSG_ADDON", J.PREFIX, "GRPN:0:role", "WHISPER", ME) tick(1)
		assert(slotOf("Abe").person.role == 2, "another's change doesn't show")
	end)
	step("raid buffs: full, partial, missing, and one player for two", function ()
		local g = J.Group
		assert(hover(row("Stamina")):find("In this group = Could be stronger", 1, true) and hover(row("Stamina")):find("(1 of 2 points) = Third1", 1, true) and hover(row("Stamina")):find("What makes it stronger", 1, true), hover(row("Stamina")))
		assert(hover(row("Major Armor")):find("Full strength", 1, true), hover(row("Major Armor")))
		assert(hover(row("Replenishment")):find("Nobody online brings it", 1, true) and hover(row("Replenishment")):lower():find("priest, shadow", 1, true), hover(row("Replenishment")))
		assert(row("All Stats %").warn and hover(row("All Stats %")):find("Only Third2 brings this\nThe same is true of Mana Regeneration, and one player keeps up only one blessing", 1, true), hover(row("All Stats %")))
		assert(row("Health").warn and hover(row("Health")):find("one shout", 1, true), "battle and commanding shout at once")
		assert(not row("Major Armor").warn, "a warning without a rival")
		assert(t.textShown("^5 / 23$") and t.textShown("^1 / 15$"), "the counts")
		local slot = g.cards[1].slots[1]
		slot.__scripts.OnClick(slot, "LeftButton")
		assert(row("Major Armor").selected:IsShown() and not row("Stamina").selected:IsShown(), "what the member brings isn't lit")
		assert(hover(slot):find("Protection  5/3/53", 1, true) and hover(slot):find("Raid Leader", 1, true) and hover(slot):find("= Major Armor", 1, true), hover(slot))
		slot.__scripts.OnClick(slot, "LeftButton")
		assert(not row("Major Armor").selected:IsShown(), "a second click")
	end)
	step("dragging a member onto a group, an empty place, and another member", function ()
		local g = J.Group
		local over = {}
		for _, c in ipairs(g.cards) do c.IsMouseOver = function (s) return over[s] end for _, s in ipairs(c.slots) do s.IsMouseOver = function (x) return over[x] end end end
		local function drag(from, card, slot) over = { [card] = true } if slot then over[slot] = true end from.__scripts.OnDragStart(from) from.__scripts.OnDragStop(from) end
		local slot = g.cards[2].slots[1]
		drag(slot, g.cards[5], g.cards[5].slots[3]) assert(last() == "SetRaidSubgroup(3,5)", last())
		drag(slot, g.cards[3], g.cards[3].slots[1]) assert(last() == "SwapRaidSubgroup(3,2)", last())
		local before = #did
		drag(slot, g.cards[2]) assert(#did == before, "moved into its own group")
	end)
	step("a ready check shows each answer, and goes away", function ()
		local slot = J.Group.cards[2].slots[1]
		ready = { raid3 = "waiting" } fire("READY_CHECK", ME) tick(0.5)
		assert(slot.ready:IsShown() and not slot.part:IsShown(), "no mark while waiting")
		ready = { raid3 = "ready" } fire("READY_CHECK_CONFIRM", 3, 1) tick(0.5)
		ready = {} fire("READY_CHECK_FINISHED") tick(1)
		assert(slot.ready:IsShown(), "the answer goes at once")
		tick(11)
		assert(not slot.ready:IsShown() and slot.part:IsShown(), "the answer stays")
	end)

	step("who: the game's window stays shut, and hears again afterwards", function ()
		local hears = true
		FriendsFrame = { RegisterEvent = function (_, e) if e == "WHO_LIST_UPDATE" then hears = true end end, UnregisterEvent = function (_, e) if e == "WHO_LIST_UPDATE" then hears = false end end }
		local WHO = {}
		GetNumWhoResults = function () return #WHO, #WHO == 0 and 0 or 60 end
		GetWhoInfo = function (i) return table.unpack(WHO[i], 1, 7) end
		J.OpenTab("who") tick(0.5)
		assert(not hears and last() == "SetWhoToUI(1)", "the stock window still hears")
		J.Who.search("10-20") assert(last() == "SendWho(10-20)" and t.textShown("Searching"), last())
		WHO = { { "Zoe", "", 12, "Human", "Mage", "Westfall", "MAGE" }, { "Al", "Method", 19, "Orc", "Warrior", "The Barrens", "WARRIOR" } }
		fire("WHO_LIST_UPDATE") tick(0.5)
		assert(names(J.Who.people) == "Al Zoe" and t.textShown("60 found, the first 2 listed"), names(J.Who.people))
		J.Who.people.Pick("Al") assert(not action(J.Who.people.card, "Invite to Guild"), "somebody in a guild can be invited")
		J.Who.people.Pick("Zoe") press(J.Who.people.card, "Invite to Guild") assert(last() == "GuildInvite(Zoe)")
		J.Who.search("nobody")
		J.OpenTab("stats") tick(0.5)
		assert(not hears, "given back while an answer is on its way")
		WHO = {} fire("WHO_LIST_UPDATE") tick(0.5)
		assert(hears and last() == "SetWhoToUI(0)", "not given back")
		J.OpenTab("who") tick(0.5)
		J.Who.search("x") tick(9)
		assert(t.textShown("didn't answer"), "no word about a silent server")
		J.OpenTab("stats") assert(hears)
	end)

	if t.errors() > 0 then error(t.errors() .. " error(s)") end
	print("people test OK")
end

local chunk = assert(load(source, "=smoke"))
chunk()

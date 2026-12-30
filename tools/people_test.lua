-- The Guild, Group, and Who pages (TofuGuild.lua, TofuGroup.lua, TofuWho.lua, shared TofuPeople.lua) on the smoke test's stand-in for the game: the roster, its order, search, and Filter, what the server adds (race, item level, whose account), the game's own offline setting left as it was, what each rank may do, notes with the roster moving under them, friends, the ignore list, a party, a raid with its groups and a ready check, and that the game's own Who window stays shut while the page searches and gets its event back afterwards. Run: lua tools/people_test.lua addon/Journal (Lua 5.3 or later); expected: people test OK.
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
	local ready = {}
	GetReadyCheckStatus = function (u) return ready[u] end

	step("the group: alone, a party, and a raid", function ()
		J.OpenTab("group") tick(0.5)
		local g = J.Group
		assert(g.cards[1]:IsShown() and not g.cards[2]:IsShown() and t.textShown("You are not in a group"), "alone")
		party = 1 fire("PARTY_MEMBERS_CHANGED") tick(0.5)
		local slot = g.cards[1].slots[2]
		assert(slot.person.name == "Abe" and g.cards[1].slots[1].crown:IsShown() and g.controls.raid:IsEnabled(), "the party")
		slot.__scripts.OnClick(slot)
		press(g.card, "Make Leader") assert(last() == "PromoteToLeader(Abe,1)")
		press(g.card, "Remove from Group") assert(last() == "UninviteUnit(Abe)")
		assert(not action(g.card, "Move to Group..."), "groups in a party")
		-- name, rank, group, level, class, file, zone, online, dead, role, looter
		raid = { { ME, 2, 1, 80, "Warrior", "WARRIOR", "Naxxramas", 1 }, { "Abe", 0, 2, 80, "Mage", "MAGE", "Naxxramas", 1, nil, "MAINTANK" }, { "Bea", 1, 2, 80, "Mage", "MAGE", "Naxxramas", nil } }
		for i = 1, 4 do table.insert(raid, { "Third" .. i, 0, 3, 80, "Mage", "MAGE", "Naxxramas", 1 }) end
		table.insert(raid, { "Third5", 0, 3, 80, "Mage", "MAGE", "Naxxramas", 1 })
		GetRaidRosterInfo = function (i) return table.unpack(raid[i], 1, 11) end
		fire("RAID_ROSTER_UPDATE") tick(0.5)
		assert(g.cards[8]:IsShown() and g.cards[2].slots[1].role:IsShown() and not g.controls.raid:IsShown() and t.textShown("8 in the raid"), "the raid")
		slot = g.cards[2].slots[1]
		slot.__scripts.OnClick(slot)
		press(g.card, "Make Assistant") assert(last() == "PromoteToAssistant(Abe,1)")
		local menu
		local stock = EasyMenu
		EasyMenu = function (items) menu = items end
		press(g.card, "Move to Group...")
		EasyMenu = stock
		assert(menu[3].disabled and menu[4].disabled and not menu[5].disabled, "own group or a full one can be picked")
		table.insert(raid, 2, table.remove(raid)) -- places move
		menu[5].func() assert(last() == "SetRaidSubgroup(3,4)", last())
		lead = nil fire("RAID_ROSTER_UPDATE") tick(0.5)
		assert(not action(g.card, "Make Assistant") and not action(g.card, "Remove from Group") and not g.controls.check:IsEnabled(), "a member leads")
		lead = 1
	end)
	step("a ready check shows each answer, and goes away", function ()
		local mark = J.Group.cards[2].slots[1].ready
		ready = { raid3 = "waiting" } fire("READY_CHECK", ME) tick(0.5)
		assert(mark:IsShown(), "no mark while waiting")
		ready = { raid3 = "ready" } fire("READY_CHECK_CONFIRM", 3, 1) tick(0.5)
		ready = {} fire("READY_CHECK_FINISHED") tick(1)
		assert(mark:IsShown(), "the answer goes at once")
		tick(11)
		assert(not mark:IsShown(), "the answer stays")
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

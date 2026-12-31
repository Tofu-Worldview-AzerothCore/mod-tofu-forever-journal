--[[ Tofu Worldview fork: the Group page (Character tab, claude/cj/character.md): the party, or the raid in its eight groups, with a menu on every member as the game's raid window has, the role each is meant to play, the raid by class and role, and at the right which raid buffs and boss debuffs the group can bring (Chris, 2026-12-29).

Who is in the group, who leads, and everything that can be done with somebody are the client's own. Race, talents, roles, what each brings, and the level of somebody offline come from the server (src/JournalTofuGroup.cpp). A role is a label: nothing in the game goes by it, and no bot plays by it.

Main tank and main assist may be set only by a secure button, so one lies over their line of the menu, out of combat (placeSecure).

Released under the MIT License. ]]

local J = Journal

local GROUPS, SLOTS, SLOT_HEIGHT = 8, 5, 24
local CARD_WIDTH, CARD_STEP, CARD_HEIGHT = 215, 220, 30 + SLOTS * SLOT_HEIGHT
local BUFF_WIDTH, BUFF_ROW = 270, 17
local READY = { ready = "Interface\\RaidFrame\\ReadyCheck-Ready", notready = "Interface\\RaidFrame\\ReadyCheck-NotReady", waiting = "Interface\\RaidFrame\\ReadyCheck-Waiting" }
local READY_SHOWN = 10 -- seconds the answers stay after a ready check has ended
local ASK_AGAIN = 15 -- seconds between two looks at talents and pets while the page is open

local TANK, HEALER, DAMAGE = 1, 2, 3
local ROLE_ART = "Interface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES" -- the Dungeon Finder's small yellow icons
local ROLES = {
	[TANK] = { name = "Tank", many = "Tanks", at = { 0, 19, 22, 41 } },
	[HEALER] = { name = "Healer", many = "Healers", at = { 20, 39, 1, 20 } },
	[DAMAGE] = { name = "Damage", many = "Damage", at = { 20, 39, 22, 41 } },
}
local CLASS_ORDER = { 1, 2, 6, 3, 7, 11, 4, 8, 9, 5 }
local TREES = {
	{ "Arms", "Fury", "Protection" }, { "Holy", "Protection", "Retribution" }, { "Beast Mastery", "Marksmanship", "Survival" }, { "Assassination", "Combat", "Subtlety" }, { "Discipline", "Holy", "Shadow" }, { "Blood", "Frost", "Unholy" }, { "Elemental", "Enhancement", "Restoration" }, { "Arcane", "Fire", "Frost" }, { "Affliction", "Demonology", "Destruction" }, [11] = { "Balance", "Feral Combat", "Restoration" },
}

-- By the numbers of SOURCES in src/JournalTofuGroup.cpp, in the order shown.
local CATEGORIES = {
	{ head = "Raid Buffs" },
	{ id = 12, name = "Bloodlust / Heroism", what = "30% haste for everyone, for 40 seconds." },
	{ id = 20, name = "Replenishment", what = "Gives 10 members mana all through the fight." },
	{ id = 13, name = "All Stats %", what = "Raises every attribute by a percentage." },
	{ id = 14, name = "All Stats", what = "Raises every attribute, armor, and resistances." },
	{ id = 15, name = "Stamina", what = "Raises Stamina." },
	{ id = 16, name = "Health", what = "Raises maximum health." },
	{ id = 1, name = "Strength & Agility", what = "Raises Strength and Agility." },
	{ id = 2, name = "Attack Power", what = "Raises attack power." },
	{ id = 3, name = "Attack Power %", what = "Raises attack power by a percentage." },
	{ id = 4, name = "Melee & Ranged Crit", what = "Raises critical strike chance of melee and ranged attacks." },
	{ id = 5, name = "Melee Haste", what = "Raises melee attack speed." },
	{ id = 6, name = "Spell Power", what = "Raises spell power." },
	{ id = 7, name = "Spell Crit", what = "Raises critical strike chance of spells." },
	{ id = 8, name = "Spell Haste", what = "Raises casting speed." },
	{ id = 9, name = "Haste", what = "Raises melee, ranged, and casting speed." },
	{ id = 10, name = "Damage", what = "Raises all damage done." },
	{ id = 11, name = "Hit", what = "Raises the chance to hit with attacks and spells." },
	{ id = 17, name = "Intellect", what = "Raises Intellect." },
	{ id = 18, name = "Spirit", what = "Raises Spirit." },
	{ id = 19, name = "Mana Regeneration", what = "Restores mana every 5 seconds." },
	{ id = 21, name = "Armor for Tanks", what = "Healing crits lower the physical damage their target takes." },
	{ id = 22, name = "Damage Taken", what = "Lowers all damage taken by whoever has it." },
	{ id = 23, name = "Healing Received", what = "Raises the healing everyone receives." },
	{ head = "Boss Debuffs" },
	{ id = 31, name = "Major Armor", what = "Takes a large part of the boss's armor." },
	{ id = 32, name = "Minor Armor", what = "Takes a small part of the boss's armor, on top of Major Armor." },
	{ id = 33, name = "Physical Damage", what = "The boss takes more physical damage." },
	{ id = 34, name = "Bleed Damage", what = "The boss takes more damage from bleeds." },
	{ id = 35, name = "Crit Taken", what = "Every attack and spell crits the boss more often." },
	{ id = 36, name = "Spell Damage", what = "The boss takes more damage from spells." },
	{ id = 37, name = "Spell Crit Taken", what = "Spells crit the boss more often." },
	{ id = 38, name = "Spell Hit Taken", what = "Spells miss the boss less often." },
	{ id = 39, name = "Less Attack Power", what = "The boss hits softer." },
	{ id = 40, name = "Slower Attacks", what = "The boss attacks more slowly." },
	{ id = 41, name = "Less Hit", what = "The boss misses more often." },
	{ id = 42, name = "Slower Casting", what = "The enemy casts more slowly. Most bosses are immune." },
	{ id = 43, name = "Less Healing", what = "The enemy receives less healing." },
	{ id = 44, name = "Health for Attackers", what = "Attacks heal whoever makes them." },
	{ id = 45, name = "Mana for Attackers", what = "Attacks give mana to whoever makes them." },
}
-- Why one character can't do two things at once, by the server's slots.
local LIMITS = { "one blessing on each player", "one air totem", "one earth totem", "one fire totem", "one water totem", "one shout", "one curse on each enemy", "one demon", "one judgement on each enemy" }
-- Two entries of the server's list that are one thing to keep up.
local SAME = { [54037] = 691, [18179] = 702 }
local COMMANDING_PRESENCE = 12318 -- helps two shouts, of which a warrior keeps up one

local panel, picked, dragged
local cards, answers = {}, {}
local controls, lower = {}, {}
local rail
local sources, info, maySet, trouble -- the server's answers: what can bring what; the members by name; whether this player sets anybody's role; why there are none
local coverage = {} -- by category: the best strength, and who brings what
local buffRows = {}

local function me() return (UnitName("player")) end
local function inRaid() return (GetNumRaidMembers() or 0) > 0 end
local function inGroup() return inRaid() or (GetNumPartyMembers() or 0) > 0 end
local function leads() return (inRaid() and IsRaidLeader() or not inRaid() and IsPartyLeader()) and true or false end
local function helps() return leads() or (inRaid() and IsRaidOfficer() and true or false) end
local function restricted()
	if HasLFGRestrictions() then return "The Dungeon Finder made this group." end
	local _, kind = IsInInstance()
	if kind == "pvp" or kind == "arena" then return "Not in a battleground or an arena." end
end

-- The members as the client has them, with the server's part in `more` once it is there.
local function units()
	local out = {}
	if inRaid() then
		for i = 1, GetNumRaidMembers() do
			local name, rank, group, level, classText, class, zone, online, dead, role, looter = GetRaidRosterInfo(i)
			if name then table.insert(out, { unit = "raid" .. i, index = i, name = name, leader = rank == 2, assistant = rank == 1, group = group, level = level, classText = classText, class = class, zone = zone, online = online and true or false, dead = dead, assigned = role, looter = looter }) end
		end
	else
		local list = { "player" }
		for i = 1, inGroup() and 4 or 0 do if GetPartyMember(i) then table.insert(list, "party" .. i) end end
		local method, looter = GetLootMethod()
		for i, unit in ipairs(list) do
			local classText, class = UnitClass(unit)
			table.insert(out, { unit = unit, index = i, name = UnitName(unit), leader = inGroup() and UnitIsPartyLeader(unit) and true or false, group = 1, level = UnitLevel(unit), classText = classText, class = class, online = UnitIsConnected(unit) and true or false, dead = UnitIsDeadOrGhost(unit), looter = inGroup() and method == "master" and looter == i - 1 })
		end
	end
	for _, p in ipairs(out) do
		local more = info and info[p.name]
		p.more = more
		if more then
			-- The client knows no level of a raid member that is offline.
			if (p.level or 0) == 0 then p.level = more.level end
			p.role = more.set > 0 and more.set or more.auto
		end
	end
	return out
end

local function personOf(name)
	for _, p in ipairs(units()) do if p.name == name then return p end end
end

local function tags(p)
	local out = {}
	if p.leader then table.insert(out, inRaid() and "Raid Leader" or "Party Leader") end
	if p.assistant then table.insert(out, "Assistant") end
	if p.assigned == "MAINTANK" then table.insert(out, "Main Tank") elseif p.assigned == "MAINASSIST" then table.insert(out, "Main Assist") end
	if p.looter then table.insert(out, "Master Looter") end
	return table.concat(out, ", ")
end

local function specOf(more)
	local points = more.points
	if points[1] + points[2] + points[3] == 0 then return "No talents yet" end
	local tree = 1
	for i = 2, 3 do if points[i] > points[tree] then tree = i end end
	return (TREES[more.class] or {})[tree] or "", table.concat(points, "/")
end

local function icon(path, size) return "|T" .. path .. ":" .. (size or 14) .. "|t " end
local function spellText(id, color)
	local name, _, art = GetSpellInfo(id)
	return (art and icon(art) or "") .. (color or "|cffffffff") .. (name or "Spell " .. id) .. "|r"
end
local function roleIcon(role, size)
	local c = ROLES[role].at
	return string.format("|T%s:%d:%d:0:0:64:64:%d:%d:%d:%d|t", ROLE_ART, size or 14, size or 14, c[1], c[2], c[3], c[4])
end

-----------------------------------------
-- what the group brings

local GREEN, YELLOW, GRAY = "|cff40d040", "|cffffd200", "|cff808080"

-- A talent without all its points gives less than it could.
local function strengthOf(source, ranks) return source.strength == 2 and source.ranks > 0 and ranks < source.ranks and 1 or source.strength end

local function readCoverage()
	coverage = {}
	if not (sources and info) then return end
	for _, s in ipairs(sources) do coverage[s.category] = coverage[s.category] or { best = 0, by = {} } end
	for name, m in pairs(info) do
		for _, b in ipairs(m.brings) do
			local s = sources[b.source]
			if s then
				local c = coverage[s.category]
				local strength = strengthOf(s, b.ranks)
				c.best = math.max(c.best, strength)
				table.insert(c.by, { name = name, class = m.classFile, source = s, ranks = b.ranks, strength = strength })
			end
		end
	end
	for _, c in pairs(coverage) do
		table.sort(c.by, function (a, b)
			if a.strength ~= b.strength then return a.strength > b.strength end
			if a.source.id ~= b.source.id then return a.source.id < b.source.id end
			return a.name < b.name
		end)
		-- The one member who brings it at its best, if there is only one, and what of theirs it takes.
		local only, how
		for _, b in ipairs(c.by) do
			if b.strength == c.best then
				if only and only ~= b.name then only = false break end
				only, how = b.name, how or b.source
			end
		end
		if only then c.only, c.how = only, how end
	end
end

-- The other categories that rest on the same member, who can't keep up both.
local function rivals(id)
	local mine, out = coverage[id], {}
	if not (mine and mine.only and mine.how.slot > 0) then return out end
	local function act(c, category) return c.how.spell == COMMANDING_PRESENCE and -category or SAME[c.how.spell] or c.how.spell end
	for _, category in ipairs(CATEGORIES) do
		local c = category.id and category.id ~= id and coverage[category.id]
		if c and c.only == mine.only and c.how.slot == mine.how.slot and act(c, category.id) ~= act(mine, id) then table.insert(out, category.name) end
	end
	return out
end

local function whoCan(s)
	if s.class == 0 then return "Draenei racial trait" end
	local tree = s.tree > 0 and (TREES[s.class] or {})[s.tree]
	return J.ClassColored(J.ClassName(s.class), s.class) .. (tree and "|cffb0b0b0, " .. tree .. "|r" or "")
end

local function categoryTip(tip, category)
	local c = coverage[category.id]
	tip:SetText(category.name, 1, 0.82, 0)
	tip:AddLine(category.what, 1, 1, 1, true)
	if not c then
		tip:AddLine(" ")
		tip:AddLine(trouble or J.LoadingText(), 0.6, 0.6, 0.6, true)
		return
	end
	tip:AddLine(" ")
	if #c.by == 0 then
		tip:AddLine("Nobody online brings it", 1, 0.35, 0.3)
	else
		tip:AddDoubleLine("In this group", c.best == 2 and "Full strength" or "Could be stronger", 1, 0.82, 0, c.best == 2 and 0.25 or 1, 0.82, c.best == 2 and 0.25 or 0)
		for _, b in ipairs(c.by) do
			local points = b.source.ranks > 1 and b.ranks < b.source.ranks and "|cffb0b0b0 (" .. b.ranks .. " of " .. b.source.ranks .. " points)|r" or ""
			tip:AddDoubleLine(spellText(b.source.spell, b.strength == 2 and GREEN or YELLOW) .. points, J.PersonColored(b.name, b.class))
		end
	end
	if c.best < 2 then
		tip:AddLine(" ")
		tip:AddLine(#c.by == 0 and "What brings it" or "What makes it stronger", 1, 0.82, 0)
		local shown = {}
		for _, s in ipairs(sources) do
			local name = GetSpellInfo(s.spell) or s.spell
			if s.category == category.id and (s.strength == 2 or #c.by == 0) and not shown[name] then
				shown[name] = true
				tip:AddDoubleLine(spellText(s.spell), whoCan(s))
			end
		end
	end
	local others = rivals(category.id)
	if #others > 0 then
		tip:AddLine(" ")
		tip:AddLine("Only " .. c.only .. " brings this", 1, 0.55, 0.2)
		tip:AddLine("The same is true of " .. table.concat(others, ", ") .. ", and one player keeps up only " .. LIMITS[c.how.slot] .. ".", 0.9, 0.9, 0.9, true)
	end
end

local function personTip(tip, p)
	local m = p.more
	tip:SetText(J.PersonColored(p.name, p.class), 1, 1, 1)
	tip:AddLine("Level " .. (p.level or 0) .. " " .. (m and (J.RACE_NAME[m.race] or "") .. " " or "") .. (p.classText or ""), 1, 1, 1)
	if m then
		local spec, points = specOf(m)
		tip:AddLine(spec .. (points and "  |cffb0b0b0" .. points .. "|r" or ""), 1, 1, 1)
	end
	tip:AddLine(" ")
	if p.role then tip:AddDoubleLine("Role", roleIcon(p.role) .. " " .. ROLES[p.role].name .. (m.set > 0 and "|cffb0b0b0, set by hand|r" or "|cffb0b0b0, automatic|r"), 1, 0.82, 0, 1, 1, 1) end
	local text = tags(p)
	if text ~= "" then tip:AddDoubleLine("In the group", text, 1, 0.82, 0, 1, 1, 1) end
	if p.zone and p.zone ~= "" and p.online then tip:AddDoubleLine("Zone", p.zone, 1, 0.82, 0, 1, 1, 1) end
	tip:AddDoubleLine("Status", not p.online and "Offline" or p.dead and "Dead" or "Online", 1, 0.82, 0, p.online and not p.dead and 0.25 or 0.8, p.online and not p.dead and 0.82 or 0.5, p.online and not p.dead and 0.25 or 0.5)
	if m and sources then
		tip:AddLine(" ")
		if not p.online then
			tip:AddLine("Not counted in Raid Buffs while offline.", 0.6, 0.6, 0.6, true)
		elseif #m.brings == 0 then
			tip:AddLine("Brings no raid buff or boss debuff.", 0.6, 0.6, 0.6, true)
		else
			tip:AddLine("Brings", 1, 0.82, 0)
			local names = {}
			for _, category in ipairs(CATEGORIES) do if category.id then names[category.id] = category.name end end
			for _, b in ipairs(m.brings) do
				local s = sources[b.source]
				if s then tip:AddDoubleLine(spellText(s.spell, strengthOf(s, b.ranks) == 2 and GREEN or YELLOW), names[s.category] or "", 1, 1, 1, 0.8, 0.8, 0.8) end
			end
		end
	end
	tip:AddLine(" ")
	tip:AddLine("Right-click for everything you can do.", 0.5, 0.8, 1)
	if inRaid() and helps() and not restricted() then tip:AddLine("Drag to move to another group.", 0.5, 0.8, 1) end
end

-----------------------------------------
-- the server's part

local draw
local asking, again, asked = false, false, 0

local function askMembers()
	if asking then again = true return end
	asking, asked = true, 0
	J.Request("GRPS", {}, function (result, err)
		asking = false
		if result then
			info, trouble, maySet = {}, nil, result.meta[2] == "1" or result.meta[2] == 1
			local byGuid = {}
			for _, r in ipairs(result.rows) do
				if r[1] == "M" then
					local m = { guid = r[2], race = r[3], class = r[4], classFile = J.CLASS_FILE[r[4]], gender = r[5], level = r[6], online = r[7] == 1, points = { r[8], r[9], r[10] }, auto = ROLES[r[11]] and r[11] or DAMAGE, set = r[12] or 0, brings = {} }
					info[J.Unescape(tostring(r[13]))], byGuid[m.guid] = m, m
				elseif r[1] == "B" and byGuid[r[2]] then
					for i = 3, #r do table.insert(byGuid[r[2]].brings, { source = math.floor(r[i] / 10), ranks = r[i] % 10 }) end
				end
			end
		elseif not info then
			trouble = err == "timeout" and "The server didn't answer." or "The server can't tell this yet."
		end
		draw()
		if again then
			again = false
			askMembers()
		end
	end)
end

local function askSources()
	if sources then return end
	J.Request("GRPB", {}, function (result)
		if not result then return end
		sources = {}
		for _, r in ipairs(result.rows) do sources[r[1]] = { id = r[1], category = r[2], strength = r[3], slot = r[4], spell = r[5], class = r[6], tree = r[7], ranks = r[8] } end
		draw()
	end)
end

local function setRole(name, role)
	local m = info and info[name]
	if not m then return end
	J.Request("GRPC", { m.guid, role }, function (result, err)
		if result then askMembers() else J.Print("the role of " .. name .. " wasn't changed: " .. (err == "not allowed" and "only the leader and assistants set it." or tostring(err) .. ".")) end
	end)
end

-----------------------------------------
-- the menu of a member

local secure
local function hideSecure() if secure and not InCombatLockdown() then secure[1]:Hide() secure[2]:Hide() end end

-- Lays the two secure buttons over the menu's lines of these texts. Placed by numbers, never anchored to the menu: a frame that a secure one hangs on is locked in combat too.
local function placeSecure(lines)
	if InCombatLockdown() then return end
	if not secure then
		secure = {}
		for i, kind in ipairs({ "maintank", "mainassist" }) do
			local b = CreateFrame("Button", "JournalTofuGroup_" .. kind, UIParent, "SecureActionButtonTemplate")
			b:SetFrameStrata("TOOLTIP")
			b:RegisterForClicks("LeftButtonUp")
			b:SetAttribute("type", kind)
			J.CreateHighlight(b)
			b:HookScript("OnClick", function () CloseDropDownMenus() end)
			b:Hide()
			secure[i] = b
		end
		if DropDownList1 then DropDownList1:HookScript("OnHide", hideSecure) end
	end
	hideSecure()
	for i, line in pairs(lines) do
		for n = 1, UIDROPDOWNMENU_MAXBUTTONS or 32 do
			local row = _G["DropDownList1Button" .. n]
			if row and row:IsVisible() and row:GetText() == line.text and row:GetLeft() then
				local b, scale = secure[i], row:GetEffectiveScale() / UIParent:GetEffectiveScale()
				b:SetAttribute("unit", line.unit)
				b:SetAttribute("action", line.action)
				b:ClearAllPoints()
				b:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", row:GetLeft() * scale, row:GetBottom() * scale)
				b:SetSize(row:GetWidth() * scale, row:GetHeight() * scale)
				b:Show()
			end
		end
	end
end

local function line(text, run, why, more)
	local item = { text = text .. (why and " |cff808080(" .. why .. ")|r" or ""), notCheckable = true, disabled = why and true or nil, func = run and function () CloseDropDownMenus() run() end or nil }
	for k, v in pairs(more or {}) do item[k] = v end
	return item
end
local function title(text) return { text = text, isTitle = true, notCheckable = true } end
local function choice(text, on, run, why) return line(text, run, why, { notCheckable = false, checked = on and true or false }) end
local function sub(text, items, why) return line(text, nil, why, not why and { hasArrow = true, menuList = items } or nil) end

local function roleItems(p)
	local m = p.more
	local items = { choice("Automatic: " .. ROLES[m.auto].name, m.set == 0, function () setRole(p.name, 0) end) }
	for role = TANK, DAMAGE do table.insert(items, choice(roleIcon(role) .. " " .. ROLES[role].name, m.set == role, function () setRole(p.name, role) end)) end
	return items
end

local function moveItems(p, all)
	local count, items = {}, {}
	for _, q in ipairs(all) do count[q.group] = (count[q.group] or 0) + 1 end
	for g = 1, GROUPS do
		table.insert(items, line("Group " .. g, function ()
			-- By name, because places in the roster move.
			local q = personOf(p.name)
			if q then SetRaidSubgroup(q.index, g) end
		end, g == p.group and "now" or (count[g] or 0) >= SLOTS and "full" or nil))
	end
	return items
end

local function targetItems(unit)
	local items, now = {}, GetRaidTargetIndex(unit) or 0
	for i = 1, 8 do table.insert(items, choice("|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_" .. i .. ":14|t " .. (_G["RAID_TARGET_" .. i] or i), now == i, function () SetRaidTarget(unit, i) end)) end
	table.insert(items, choice("None", now == 0, function () SetRaidTarget(unit, 0) end))
	return items
end

local function ownItems(p, add)
	local why = inGroup() and not leads() and "leader only" or restricted() and "not in this group" or nil
	if inGroup() then
		local method = GetLootMethod()
		local loot, threshold = {}, {}
		for _, l in ipairs({ { "freeforall", "Free for All" }, { "roundrobin", "Round Robin" }, { "master", "Master Looter" }, { "group", "Group Loot" }, { "needbeforegreed", "Need Before Greed" } }) do table.insert(loot, choice(l[2], method == l[1], function () SetLootMethod(l[1], l[1] == "master" and p.name or nil) end)) end
		for quality = 2, 4 do table.insert(threshold, choice(J.Colored(_G["ITEM_QUALITY" .. quality .. "_DESC"] or quality, J.QualityColor(quality)), GetLootThreshold() == quality, function () SetLootThreshold(quality) end)) end
		add(sub("Loot Method", loot, why))
		add(sub("Loot Threshold", threshold, why))
	end
	local dungeon, raid = {}, {}
	for i, text in ipairs({ "Normal", "Heroic" }) do table.insert(dungeon, choice(text, GetDungeonDifficulty() == i, function () SetDungeonDifficulty(i) end)) end
	for i, text in ipairs({ "10 Player", "25 Player", "10 Player (Heroic)", "25 Player (Heroic)" }) do table.insert(raid, choice(text, GetRaidDifficulty() == i, function () SetRaidDifficulty(i) end)) end
	add(sub("Dungeon Difficulty", dungeon, why))
	add(sub("Raid Difficulty", raid, why))
	add(line("Reset All Instances", function () StaticPopup_Show("CONFIRM_RESET_INSTANCES") end, why))
end

-- The lines of a member's menu, and those that need a secure click: { [1 main tank, 2 main assist] = { text, unit, action } }.
local function menuOf(p, all)
	local own, items, guarded = p.name == me(), { title(p.name) }, {}
	local function add(item) table.insert(items, item) end
	local away = not p.online and "offline" or nil
	local bound = restricted() and "not in this group" or nil
	if p.more then add(sub("Role: " .. ROLES[p.role].name, roleItems(p), not (own or maySet) and "leader and assistants" or nil)) end
	if own then ownItems(p, add) end
	if inGroup() and (not inRaid() or helps()) then add(sub("Raid Target Icon", targetItems(p.unit), away)) end
	if not own then
		local far = function (kind) return away or not CheckInteractDistance(p.unit, kind) and "too far away" or nil end
		add(line("Whisper", function () ChatFrame_SendTell(p.name) end, away))
		add(line("Inspect", function () InspectUnit(p.unit) end, far(1)))
		add(line("Compare Achievements", function () InspectAchievements(p.unit) end, far(1)))
		add(line("Trade", function () InitiateTrade(p.unit) end, far(2)))
		add(line("Follow", function () FollowUnit(p.unit) end, far(4)))
		add(line("Duel", function () StartDuel(p.unit) end, far(3)))
	end
	if inRaid() and helps() then
		add(sub("Move to Group", moveItems(p, all), bound))
		for i, a in ipairs({ { "MAINTANK", "Main Tank" }, { "MAINASSIST", "Main Assist" } }) do
			local on = p.assigned == a[1]
			local item = line((on and "Remove " or "Set ") .. a[2], function () end, InCombatLockdown() and "not in combat" or nil)
			add(item)
			if not item.disabled then guarded[i] = { text = item.text, unit = p.unit, action = on and "clear" or "set" } end
		end
	end
	if leads() and inGroup() then
		if not own then
			add(line("Make Leader", function () PromoteToLeader(p.name, 1) end, away or bound))
			if inRaid() then add(p.assistant and line("Remove Assistant", function () DemoteAssistant(p.name, 1) end) or line("Make Assistant", function () PromoteToAssistant(p.name, 1) end)) end
		end
		if GetLootMethod() == "master" and not p.looter then add(line("Make Master Looter", function () SetLootMethod("master", p.name) end, away)) end
	end
	for _, a in ipairs(J.PersonActions(p.name, { online = p.online, grouped = true })) do
		if a.text ~= "Whisper" then add(line(a.text, a.run, a.why and (away or "not allowed") or nil)) end
	end
	if own then
		if inGroup() then add(line("Leave Group", function () LeaveParty() end)) end
	elseif inGroup() and (helps() or HasLFGRestrictions()) then
		local lfg = HasLFGRestrictions()
		add(line(lfg and "Vote to Kick" or "Remove from Group", function () UninviteUnit(p.name) end, not lfg and (bound or not leads() and (p.leader or p.assistant) and "leader only") or nil))
	end
	add(line("Cancel", function () end))
	return items, guarded
end

local function openMenu(p)
	local items, guarded = menuOf(p, units())
	GameTooltip:Hide()
	EasyMenu(items, JournalMenu, "cursor", 0, 0, "MENU")
	placeSecure(guarded)
end

-----------------------------------------
-- moving by hand

local ghost
local function stopDrag()
	if ghost then ghost:Hide() end
	local name = dragged
	dragged = nil
	if not name then return end
	local p = personOf(name)
	if not p or not inRaid() then return end
	for g, c in ipairs(cards) do
		if c:IsVisible() and c:IsMouseOver() then
			for _, slot in ipairs(c.slots) do
				if slot:IsMouseOver() and slot.person then
					local q = personOf(slot.person.name)
					if q and q.group ~= p.group then SwapRaidSubgroup(p.index, q.index) end
					return
				end
			end
			if g ~= p.group then SetRaidSubgroup(p.index, g) end
			return
		end
	end
end

local function startDrag(p)
	if not (p and inRaid() and helps()) or restricted() then return end
	dragged = p.name
	GameTooltip:Hide()
	if not ghost then
		ghost = CreateFrame("Frame", nil, UIParent)
		ghost:SetFrameStrata("TOOLTIP")
		ghost:SetSize(120, 16)
		ghost.text = ghost:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		ghost.text:SetPoint("LEFT", ghost, "LEFT", 0, 0)
		ghost:SetScript("OnUpdate", function (self)
			local x, y = GetCursorPosition()
			local scale = UIParent:GetEffectiveScale()
			self:ClearAllPoints()
			self:SetPoint("LEFT", UIParent, "BOTTOMLEFT", x / scale + 14, y / scale)
		end)
	end
	ghost.text:SetText(J.PersonColored(p.name, p.class))
	ghost:Show()
end

-----------------------------------------
-- drawing

local function classArt(texture, class)
	local c = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class or ""]
	J.SetShown(texture, c ~= nil)
	if not c then return end
	texture:SetTexture("Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes")
	texture:SetTexCoord(c[1], c[2], c[3], c[4])
end

local function roleArt(texture, role)
	local c = ROLES[role].at
	texture:SetTexture(ROLE_ART)
	texture:SetTexCoord(c[1] / 64, c[2] / 64, c[3] / 64, c[4] / 64)
end

local function drawSlot(slot, p, found)
	slot.person = p
	local m = p and p.more
	slot.name:SetText(p and (p.online and J.PersonColored(p.name, p.class) or GRAY .. p.name .. "|r") or "|cff555555Empty|r")
	slot.level:SetText(p and (p.level or 0) > 0 and (p.online and p.level or GRAY .. p.level .. "|r") or "")
	J.SetShown(slot.race, m ~= nil and J.RACE_ICON[m.race] ~= nil)
	if m and J.RACE_ICON[m.race] then slot.race:SetTexture(J.RaceIconPath(m.race, m.gender)) end
	classArt(slot.class, p and p.class)
	for _, t in ipairs({ slot.race, slot.class }) do
		t:SetDesaturated(p and not p.online or false)
		t:SetAlpha(p and not p.online and 0.6 or 1)
	end
	-- The marks stand from the level leftward, without gaps, and the name takes what is left.
	local answer = p and answers[p.name]
	local right = 26
	local function mark(t, on)
		J.SetShown(t, on and true or false)
		if not on then return end
		t:ClearAllPoints()
		t:SetPoint("RIGHT", slot, "RIGHT", -right, 0)
		right = right + 16
	end
	if p and p.role then
		roleArt(slot.part, p.role)
		slot.part:SetAlpha(p.online and 1 or 0.6)
	end
	mark(slot.ready, answer ~= nil and READY[answer] ~= nil)
	if answer then slot.ready:SetTexture(READY[answer]) end
	mark(slot.part, p and p.role and not (answer and READY[answer]))
	mark(slot.crown, p and (p.leader or p.assistant))
	slot.crown:SetTexture(p and p.leader and "Interface\\GroupFrame\\UI-Group-LeaderIcon" or "Interface\\GroupFrame\\UI-Group-AssistantIcon")
	mark(slot.role, p and (p.assigned == "MAINTANK" or p.assigned == "MAINASSIST"))
	slot.role:SetTexture(p and p.assigned == "MAINTANK" and "Interface\\GroupFrame\\UI-Group-MainTankIcon" or "Interface\\GroupFrame\\UI-Group-MainAssistIcon")
	mark(slot.looter, p and p.looter)
	local left = p and 38 or 6
	slot.name:ClearAllPoints()
	slot.name:SetPoint("LEFT", slot, "LEFT", left, 0)
	slot.name:SetSize(slot:GetWidth() - left - right, 12)
	J.SetShown(slot.selected, p ~= nil and p == found)
end

local function drawLower(all, found)
	local byClass, byRole = {}, {}
	for _, p in ipairs(all) do
		local class = J.CLASS_ID[p.class or ""]
		if class then byClass[class] = byClass[class] or {} table.insert(byClass[class], p) end
		if p.role then byRole[p.role] = byRole[p.role] or {} table.insert(byRole[p.role], p) end
	end
	for _, b in ipairs(lower.counts) do
		b.people = (b.role and byRole[b.role] or b.class and byClass[b.class]) or {}
		b.count:SetText((#b.people == 0 and GRAY or "|cffffffff") .. #b.people .. "|r" .. (b.role and " " .. (#b.people == 1 and ROLES[b.role].name or ROLES[b.role].many) or ""))
		b.art:SetDesaturated(#b.people == 0)
		b.art:SetAlpha(#b.people == 0 and 0.45 or 1)
	end
	local m = found and found.more
	lower.name:SetText(found and J.PersonColored(found.name, found.class) or "|cffffd200No member picked|r")
	local text
	if not found then
		text = "Click a member to light up what they bring at the right. Right-click one for everything you can do."
	else
		local parts = {}
		if m then
			local spec, points = specOf(m)
			table.insert(parts, spec .. (points and " (" .. points .. ")" or ""))
		end
		local own = tags(found)
		if own ~= "" then table.insert(parts, own) end
		if not found.online then
			table.insert(parts, "Offline, so not counted in Raid Buffs")
		elseif m and sources then
			table.insert(parts, #m.brings == 0 and "Brings no raid buff or boss debuff" or "Lit up at the right: what they bring")
		end
		text = table.concat(parts, "\n")
	end
	lower.text:SetText(text)
end

local function drawRail(found)
	local done, total = {}, {}
	local group = 0
	local lit = {}
	if found and found.online and found.more and sources then for _, b in ipairs(found.more.brings) do if sources[b.source] then lit[sources[b.source].category] = true end end end
	for i, category in ipairs(CATEGORIES) do
		local row = buffRows[i]
		if category.head then
			group = group + 1
			done[group], total[group] = 0, 0
		else
			total[group] = total[group] + 1
			local c = coverage[category.id]
			local best = c and c.by[1]
			if best then done[group] = done[group] + 1 end
			local art = best and select(3, GetSpellInfo(best.source.spell))
			J.SetShown(row.art, art ~= nil)
			if art then row.art:SetTexture(art) end
			J.FitText(row.name, (not c and "|cffb0b0b0" or not best and GRAY or c.best == 2 and GREEN or YELLOW) .. category.name .. "|r", 106, GameFontHighlightSmall)
			J.FitText(row.by, not c and "" or not best and "|cff808080Missing|r" or "|cffd0d0d0" .. (GetSpellInfo(best.source.spell) or "") .. "|r", 88, GameFontHighlightSmall)
			row.warn = #rivals(category.id) > 0
			J.SetShown(row.mark, row.warn)
			J.SetShown(row.selected, lit[category.id] or false)
		end
	end
	group = 0
	for i, category in ipairs(CATEGORIES) do
		if category.head then
			group = group + 1
			buffRows[i].name:SetText(category.head)
			buffRows[i].by:SetText(sources and info and J.Count(done[group], total[group]) or "")
		end
	end
	J.SetShown(rail.say, trouble ~= nil and not info)
	rail.say:SetText(trouble or "")
end

draw = function ()
	if not (panel and panel:IsVisible()) then return end
	readCoverage()
	local all, raid, grouped = units(), inRaid(), inGroup()
	local bySlot, found = {}, nil
	for _, p in ipairs(all) do
		bySlot[p.group] = bySlot[p.group] or {}
		table.insert(bySlot[p.group], p)
		if p.name == picked then found = p end
	end
	if not found then picked = nil end
	for g, c in ipairs(cards) do
		J.SetShown(c, raid or g == 1)
		c.title:SetText(raid and "Group " .. g or grouped and "Party" or "You")
		for i, slot in ipairs(c.slots) do drawSlot(slot, bySlot[g] and bySlot[g][i], found) end
	end
	drawLower(all, found)
	drawRail(found)
	controls.count:SetText(raid and #all .. " in the raid" or grouped and #all .. " in the party" or "Not in a group. Invite somebody to start one.")
	local why = restricted()
	J.SetEnabled(controls.invite, not why and (not grouped or helps()))
	J.SetEnabled(controls.raid, grouped and not raid and leads() and not why)
	J.SetEnabled(controls.check, grouped and helps())
	J.SetEnabled(controls.leave, grouped)
	J.SetShown(controls.raid, not raid)
end

local function show(name)
	picked = name
	draw()
end
J.On("START_OVER", function () picked = nil end)
J.RegisterPlace("group", { get = function () return { person = picked, name = picked } end, set = function (p) show(p.person) end })

local function takeAnswers()
	for _, p in ipairs(units()) do answers[p.name] = GetReadyCheckStatus(p.unit) end
end

-----------------------------------------
-- building

local function buildCards(left)
	for g = 1, GROUPS do
		local c = J.CreateCard(left)
		c:SetSize(CARD_WIDTH, CARD_HEIGHT)
		c:SetPoint("TOPLEFT", left, "TOPLEFT", 10 + (g - 1) % 4 * CARD_STEP, -10 - math.floor((g - 1) / 4) * (CARD_HEIGHT + 8))
		c.title = c:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		c.title:SetPoint("TOPLEFT", c, "TOPLEFT", 10, -8)
		c.slots = {}
		for i = 1, SLOTS do
			local slot = CreateFrame("Button", nil, c)
			slot:SetSize(CARD_WIDTH - 12, SLOT_HEIGHT)
			slot:SetPoint("TOPLEFT", c, "TOPLEFT", 6, -24 - (i - 1) * SLOT_HEIGHT)
			slot.selected = J.CreateSelected(slot)
			J.CreateHighlight(slot)
			local function art(x)
				local t = slot:CreateTexture(nil, "ARTWORK")
				t:SetSize(14, 14)
				if x then t:SetPoint("LEFT", slot, "LEFT", x, 0) end
				return t
			end
			slot.race, slot.class = art(4), art(20)
			slot.part, slot.crown, slot.role, slot.looter, slot.ready = art(), art(), art(), art(), art()
			slot.looter:SetTexture("Interface\\GroupFrame\\UI-Group-MasterLooter")
			slot.name = slot:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
			slot.name:SetPoint("LEFT", slot, "LEFT", 38, 0)
			slot.name:SetSize(100, 12)
			slot.name:SetJustifyH("LEFT")
			slot.level = slot:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
			slot.level:SetPoint("RIGHT", slot, "RIGHT", -6, 0)
			slot:RegisterForClicks("LeftButtonUp", "RightButtonUp")
			slot:RegisterForDrag("LeftButton")
			slot:SetScript("OnClick", function (self, button)
				if not self.person then return end
				PlaySound("igMainMenuOptionCheckBoxOn")
				if button == "RightButton" then
					openMenu(self.person)
					return
				end
				J.Step(show, picked ~= self.person.name and self.person.name or nil)
			end)
			slot:SetScript("OnDragStart", function (self) startDrag(self.person) end)
			slot:SetScript("OnDragStop", stopDrag)
			slot:SetScript("OnEnter", function (self)
				if not self.person or dragged then return end
				GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
				personTip(GameTooltip, self.person)
				GameTooltip:Show()
			end)
			slot:SetScript("OnLeave", function () GameTooltip:Hide() end)
			c.slots[i] = slot
		end
		cards[g] = c
	end
end

-- Under the groups: how many of each role and class, and the member picked.
local function buildLower(left)
	local y = -10 - 2 * (CARD_HEIGHT + 8)
	local counts = J.CreateCard(left)
	counts:SetSize(2 * CARD_STEP + CARD_WIDTH, 92)
	counts:SetPoint("TOPLEFT", left, "TOPLEFT", 10, y)
	local head = counts:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	head:SetPoint("TOPLEFT", counts, "TOPLEFT", 10, -8)
	head:SetText("Composition")
	lower.counts = {}
	local function count(x, top, width, o)
		local b = CreateFrame("Frame", nil, counts)
		b:SetSize(width, 20)
		b:SetPoint("TOPLEFT", counts, "TOPLEFT", x, top)
		b:EnableMouse(true)
		b.role, b.class, b.people = o.role, o.class, {}
		b.art = b:CreateTexture(nil, "ARTWORK")
		b.art:SetSize(18, 18)
		b.art:SetPoint("LEFT", b, "LEFT", 0, 0)
		if o.role then roleArt(b.art, o.role) else classArt(b.art, J.CLASS_FILE[o.class]) end
		b.count = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		b.count:SetPoint("LEFT", b, "LEFT", 23, 0)
		J.SetTooltip(b, function (tip, self)
			tip:SetText(self.role and ROLES[self.role].many or J.ClassName(self.class), 1, 0.82, 0)
			if #self.people == 0 then tip:AddLine("Nobody", 0.6, 0.6, 0.6) end
			for _, p in ipairs(self.people) do tip:AddDoubleLine(J.PersonColored(p.name, p.class), p.online and "Group " .. p.group or "Offline", 1, 1, 1, 0.7, 0.7, 0.7) end
		end)
		table.insert(lower.counts, b)
	end
	for role = TANK, DAMAGE do count(10 + (role - 1) * 110, -28, 100, { role = role }) end
	for i, class in ipairs(CLASS_ORDER) do count(10 + (i - 1) * 62, -60, 50, { class = class }) end

	local who = J.CreateCard(left)
	who:SetSize(CARD_WIDTH, 92)
	who:SetPoint("TOPLEFT", left, "TOPLEFT", 10 + 3 * CARD_STEP, y)
	lower.name = who:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	lower.name:SetPoint("TOPLEFT", who, "TOPLEFT", 10, -8)
	lower.name:SetSize(CARD_WIDTH - 20, 12)
	lower.name:SetJustifyH("LEFT")
	lower.text = who:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	lower.text:SetPoint("TOPLEFT", who, "TOPLEFT", 10, -26)
	lower.text:SetSize(CARD_WIDTH - 20, 58)
	lower.text:SetJustifyH("LEFT")
	lower.text:SetJustifyV("TOP")
end

local function buildRail(right)
	rail = J.CreateScrollArea(right)
	rail:SetPoint("TOPLEFT", right, "TOPLEFT", 6, -6)
	rail:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", -26, 6)
	local host, y = rail.content, 0
	for i, category in ipairs(CATEGORIES) do
		local head = category.head ~= nil
		if head and i > 1 then y = y + 8 end
		local row = CreateFrame("Frame", nil, host)
		row:SetSize(BUFF_WIDTH - 38, head and 20 or BUFF_ROW)
		row:SetPoint("TOPLEFT", host, "TOPLEFT", 0, -y)
		row.name = row:CreateFontString(nil, "OVERLAY", head and "GameFontNormal" or "GameFontHighlightSmall")
		row.name:SetPoint("LEFT", row, "LEFT", head and 2 or 20, 0)
		row.name:SetSize(head and 130 or 106, head and 14 or 12)
		row.name:SetJustifyH("LEFT")
		row.by = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		row.by:SetPoint("RIGHT", row, "RIGHT", head and -2 or -14, 0)
		row.by:SetSize(head and 80 or 88, 12)
		row.by:SetJustifyH("RIGHT")
		if not head then
			row:EnableMouse(true)
			row.category = category
			row.selected = J.CreateSelected(row)
			row.selected:Hide()
			J.CreateHighlight(row)
			row.art = row:CreateTexture(nil, "ARTWORK")
			row.art:SetSize(14, 14)
			row.art:SetPoint("LEFT", row, "LEFT", 2, 0)
			row.mark = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
			row.mark:SetPoint("RIGHT", row, "RIGHT", -3, 0)
			row.mark:SetText("|cffff8c33!|r")
			J.SetTooltip(row, function (tip) categoryTip(tip, category) end, "ANCHOR_LEFT")
		end
		buffRows[i] = row
		y = y + (head and 22 or BUFF_ROW)
	end
	rail:SetContentHeight(y + 4)
	rail.say = right:CreateFontString(nil, "OVERLAY", "GameFontDisable")
	rail.say:SetPoint("BOTTOM", right, "BOTTOM", 0, 10)
	rail.say:SetWidth(BUFF_WIDTH - 40)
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
	buildCards(left)
	buildLower(left)
	buildRail(right)
	J.Group = { cards = cards, controls = controls, lower = lower, rows = buffRows, menuOf = function (name) return menuOf(personOf(name), units()) end, startDrag = startDrag, stopDrag = stopDrag } -- for the tests
	p:HookScript("OnShow", function ()
		askSources()
		askMembers()
		draw()
	end)
	p:HookScript("OnHide", function ()
		hideSecure()
		if ghost then ghost:Hide() end
		dragged = nil
	end)
	p:HookScript("OnUpdate", function (_, elapsed)
		asked = asked + elapsed
		if asked >= ASK_AGAIN then askMembers() end
	end)
end

local round = 0
local events = CreateFrame("Frame")
for _, e in ipairs({ "PARTY_MEMBERS_CHANGED", "PARTY_LEADER_CHANGED", "RAID_ROSTER_UPDATE", "PARTY_LOOT_METHOD_CHANGED", "PARTY_LFG_RESTRICTED", "PLAYER_ENTERING_WORLD", "READY_CHECK", "READY_CHECK_CONFIRM", "READY_CHECK_FINISHED", "PLAYER_REGEN_DISABLED", "CHAT_MSG_ADDON" }) do events:RegisterEvent(e) end
events:SetScript("OnEvent", function (_, event, prefix, message)
	if event == "PLAYER_REGEN_DISABLED" then
		-- The last moment a secure button may be hidden.
		if secure and (secure[1]:IsShown() or secure[2]:IsShown()) then
			hideSecure()
			CloseDropDownMenus()
		end
		return
	elseif event == "CHAT_MSG_ADDON" then
		-- Sent unasked: somebody's role was changed.
		if prefix == J.PREFIX and type(message) == "string" and message:find("^GRPN:") and panel and panel:IsVisible() then J.Debounce("tofu-group-ask", 0.3, askMembers) end
		return
	elseif event == "READY_CHECK" then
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
	if panel and panel:IsVisible() then
		J.Debounce("tofu-group", 0.1, draw)
		if not event:find("^READY") then J.Debounce("tofu-group-ask", 0.5, askMembers) end
	end
end)

Journal.TofuTab("group", { enabled = true, icon = "Interface\\Icons\\INV_Misc_GroupLooking", build = build })

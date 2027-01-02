-- Quest lists: each quest with your status on it (to pick up, in your log, ready to turn in,
-- done, too low, needs an earlier quest, not in your era yet; Tofu: a breadcrumb you went past is
-- Missed, a repeatable done before shows "Done before"), who gives it and where, the XP and
-- money it pays you and its reward items, and for a quest in a chain where the chain starts (click
-- it for a map flag on that giver). A click on a quest opens it on the
-- Quests page (Chris, 2026-12-30). J.CreateQuestList makes one, for the instance page's Quests tab (below); the journal's
-- Quests window tab (QuestTab.lua) has a list of its own (TofuQuestLog.lua) with the same look, J.QuestLook. Tofu: a chain's quests are drawn as one group
-- under a header (its name, how many of its quests and breadcrumbs are done, where it starts),
-- collapsed until clicked open; its breadcrumbs come first in the group. Tofu: a quest only some
-- characters can do has its faction's crest and its races' and classes' icons after its name, which is
-- in the faction's color, or in the class's when both factions can do it; the level keeps the
-- difficulty color. Special quests have a tag (Group, Dungeon, Raid, PvP, ...). One that leaves for good
-- (at a later progression stage, near its highest level, or by something the player does) has a violet hourglass.
-- Tofu: on the Account view a quest both factions can do counts once for each; done by one of them only
-- (q.half), it is not done; both crests stand on it, each bright once that faction did it (sidesOf).

local J = Journal
local Q = J.QUEST

local STATE = {
	[Q.AVAILABLE] = { icon = "Interface\\GossipFrame\\AvailableQuestIcon", text = "Available", color = { 1, 0.82, 0 } },
	[Q.ACTIVE] = { icon = "Interface\\GossipFrame\\IncompleteQuestIcon", text = "In your quest log", color = { 0.5, 0.75, 1 } },
	[Q.COMPLETE] = { icon = "Interface\\GossipFrame\\ActiveQuestIcon", text = "Ready to turn in", color = { 0.3, 1, 0.3 } },
	[Q.DONE] = { icon = "Interface\\RaidFrame\\ReadyCheck-Ready", text = "Done", color = { 0.55, 0.55, 0.55 } },
	[Q.LOW_LEVEL] = { icon = "Interface\\GossipFrame\\AvailableQuestIcon", text = "Level too low", color = { 1, 0.35, 0.35 }, grey = true },
	[Q.PREREQ] = { icon = "Interface\\GossipFrame\\AvailableQuestIcon", text = "Needs an earlier quest", color = { 0.8, 0.6, 0.4 }, grey = true },
	[Q.LOCKED] = { icon = "Interface\\GossipFrame\\AvailableQuestIcon", text = "Not available to you now", color = { 0.7, 0.7, 0.7 }, grey = true },
	[Q.ERA] = { icon = J.LOCK_TEXTURE, text = "Later progression stage", color = { 1, 0.33, 0.33 } },
	-- Tofu: gone for good for this character: a breadcrumb gone past, a stage passed, a level range outgrown.
	[Q.MISSED] = { icon = "Interface\\RaidFrame\\ReadyCheck-NotReady", text = "Missed", color = { 1, 0.3, 0.25 } },
}

-- Done by one of the two factions that can do it.
local HALF = "Interface\\RaidFrame\\ReadyCheck-Waiting"

-- Where a row's text starts, right of its two icon columns.
local TEXT_X = 46

-- Tofu: a repeatable turned in before (flag 128 on its Q row).
local function doneBefore(q)
	return bit.band(q.flags or 0, 128) ~= 0
end

-- Tofu: which chain groups are open: JournalCharDB.questGroups[group] true or false, else
-- JournalCharDB.questGroupsOpen (Expand all / Collapse all); closed by default.
local function groupOpen(key)
	local open = JournalCharDB.questGroups and JournalCharDB.questGroups[key]
	if open == nil then open = JournalCharDB.questGroupsOpen and true or false end
	return open
end

local function setGroupOpen(key, open)
	JournalCharDB.questGroups = JournalCharDB.questGroups or {}
	JournalCharDB.questGroups[key] = open
end

-- The sections of the Quests page (Chains, a subzone, a rotation): closed by default, a search's open (Chris, 2026-12-28). JournalCharDB.questSections[key] true or false where the player chose otherwise, else JournalCharDB.questSectionsOpen (Expand all).
local function sectionDefault(key)
	return JournalCharDB.questSectionsOpen or key:match("^search:") ~= nil
end

local function sectionOpen(key)
	local open = JournalCharDB.questSections and JournalCharDB.questSections[key]
	if open == nil then open = sectionDefault(key) end
	return open
end

local function setSectionOpen(key, open)
	JournalCharDB.questSections = JournalCharDB.questSections or {}
	if open == sectionDefault(key) then open = nil end
	JournalCharDB.questSections[key] = open
end

function J.SetAllQuestSections(open)
	JournalCharDB.questSections = {}
	JournalCharDB.questSectionsOpen = open or nil
end

-- Every chain and every section.
function J.SetAllQuestGroups(open)
	JournalCharDB.questGroups = {}
	JournalCharDB.questGroupsOpen = open or nil
	J.SetAllQuestSections(open)
end

-- Tofu: a quest that counts once for each faction (the Account view, bit 16 of the V row): { A, H }, whether each did it; nil for any other.
local function sidesOf(q)
	local bits = q.bits or 0
	if q.reset or bit.band(bits, 16) == 0 or (q.unobtainable or 0) > 0 then return nil end
	return { A = bit.band(bits, 32) ~= 0, H = bit.band(bits, 64) ~= 0 }
end

-- Tofu: a quest or breadcrumb that counts as done in its group.
local function memberDone(m)
	local sides = sidesOf(m)
	if sides then return sides.A and sides.H end
	return m.state == Q.DONE and not m.half or doneBefore(m)
end

-- What it adds to a count, as the server's for a zone (CountHeading): done, total.
local function countOf(m)
	local sides = sidesOf(m)
	if sides then return (sides.A and 1 or 0) + (sides.H and 1 or 0), 2 end
	return memberDone(m) and 1 or 0, 1
end
J.QUEST_STATES = STATE

-----------------------------------------
-- Tofu: who can do a quest, when it leaves, and what kind it is (the V row, Data.lua)

local TIMED = { available = "Interface\\AddOns\\Journal\\Art\\QuestTimedAvailable", turnIn = "Interface\\AddOns\\Journal\\Art\\QuestTimedTurnIn" }
local DAILY = { available = "Interface\\GossipFrame\\DailyQuestIcon", turnIn = "Interface\\GossipFrame\\DailyActiveQuestIcon" }
local VIOLET = { 0.76, 0.6, 1 }
local TEAM = {
	A = { name = "Alliance", color = { 0.45, 0.68, 1 }, crest = "Interface\\TargetingFrame\\UI-PVP-Alliance" },
	H = { name = "Horde", color = { 1, 0.4, 0.33 }, crest = "Interface\\TargetingFrame\\UI-PVP-Horde" },
}
J.QUEST_TEAM_COLOR = { A = TEAM.A.color, H = TEAM.H.color }
local RACES = { 1, 3, 4, 7, 11, 2, 5, 6, 8, 10 }
local CLASSES = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 11 }
local TYPES = { [1] = "Group", [41] = "PvP", [62] = "Raid", [81] = "Dungeon", [82] = "World event", [84] = "Escort", [85] = "Heroic",
	[88] = "Raid 10", [89] = "Raid 25", [1001] = "Dungeon Finder", [1002] = "Dungeon Finder", [1003] = "Dungeon Finder" }

local function has(q, bitValue)
	return bit.band(q.bits or 0, bitValue) ~= 0
end

local function idsOf(mask, all)
	local out = {}
	if not mask or mask == 0 then return out end
	for _, id in ipairs(all) do
		if bit.band(mask, 2 ^ (id - 1)) ~= 0 then table.insert(out, id) end
	end
	return out
end

local function namesOf(ids, nameOf, word)
	word = word or "or"
	local names = {}
	for _, id in ipairs(ids) do table.insert(names, nameOf(id) or "?") end
	if #names < 3 then return table.concat(names, " " .. word .. " ") end
	return table.concat(names, ", ", 1, #names - 1) .. ", " .. word .. " " .. names[#names]
end

local function raceName(id) return J.RACE_NAME[id] end
local function raceNames(q) return namesOf(idsOf(q.races, RACES), raceName) end
local function classNames(q) return namesOf(idsOf(q.classes, CLASSES), J.ClassName) end

-- Who a quest is limited to in the fewest names: the races or classes that can do it, or, when more than three can, those that can't. Returns the ids and whether they are the ones left out. No quest of the game needs more than three of either (counted 2026-12-27).
local MOST = 3
local function shortest(mask, all)
	local can = idsOf(mask, all)
	if #can <= MOST then return can, false end
	local cannot = {}
	for _, id in ipairs(all) do if bit.band(mask, 2 ^ (id - 1)) == 0 then table.insert(cannot, id) end end
	return cannot, #cannot > 0
end
local TEAM_RACES = { A = { 1, 3, 4, 7, 11 }, H = { 2, 5, 6, 8, 10 } }
local function raceLimit(q) return shortest(q.races, TEAM_RACES[q.team or ""] or RACES) end
local function classLimit(q) return shortest(q.classes, CLASSES) end

-- The progression stages something is there for: "Stages 6-12", "Stage 18". ends: the stage it goes away at, 0 or nil for never.
local LAST_STAGE = 18
local function stagesText(from, ends)
	from = from or 0
	local last = (ends or 0) > 0 and math.max(from, ends - 1) or LAST_STAGE
	return from == last and "Stage " .. from or "Stages " .. from .. "-" .. last
end

-- The same for a quest that is only there in some stages, or that has another version in others; else nil.
local function stagesOf(q)
	if not J.Has(J.HELLO_PROGRESSION) or ((q.endStage or 0) == 0 and not q.versions) then return nil end
	return stagesText(q.era, q.endStage)
end

local function an(word)
	return (word:match("^[AEIOU]") and "an " or "a ") .. word
end

-- What a quest this character can't do needs: "Needs an Orc or Troll", "Needs an Alliance character".
local function needText(q, view)
	local own = J.OwnFaction and J.OwnFaction()
	local races, notRaces = raceLimit(q)
	local class = J.PlayerClass()
	local classes, notClasses = classLimit(q)
	if notRaces and (not q.team or q.team == own) and not (J.PlayerRaceId and bit.band(q.races, 2 ^ (J.PlayerRaceId() - 1)) ~= 0) then return "Can't be done by " .. an(namesOf(races, raceName)) end
	if notClasses and class ~= 0 and bit.band(q.classes, 2 ^ (class - 1)) == 0 and (not q.team or q.team == own) then return "Can't be done by " .. an(namesOf(classes, J.ClassName)) end
	local who = notRaces and "" or raceNames(q)
	if who == "" then
		local team = q.team or ((view == "A" or view == "H") and view) or nil
		if team and team ~= own then who = TEAM[team].name end
	end
	if not notClasses and (q.classes or 0) ~= 0 and (class == 0 or bit.band(q.classes, 2 ^ (class - 1)) == 0) then
		who = (who ~= "" and (who .. " ") or "") .. classNames(q)
	elseif who == "Alliance" or who == "Horde" then
		who = who .. " character"
	end
	return who ~= "" and ("Needs " .. an(who)) or "Not for this character"
end

-- Whether a quest is about to be gone for this character: at a later progression stage, or within two
-- levels of the highest it can be done at. The text says when.
local function leaving(q)
	if q.state == Q.DONE or q.state == Q.MISSED or has(q, 1) or has(q, 2) then return nil end
	if (q.endStage or 0) > 0 and J.Has(J.HELLO_PROGRESSION) and (J.state or 18) < q.endStage then
		return "Leaves at stage " .. q.endStage
	end
	local level = UnitLevel("player") or 0
	if (q.endLevel or 0) > 0 and level <= q.endLevel and level >= q.endLevel - 1 then
		return "Leaves after level " .. q.endLevel
	end
	return nil
end

-- Whether something else ends a quest, and hasn't yet for this character: a quest turned in or taken, or a standing with a faction (TofuQuestDetails.lua says what).
local function limited(q)
	return q.state ~= Q.DONE and q.state ~= Q.MISSED and has(q, 128) and not (has(q, 1) or has(q, 2) or has(q, 256))
end

-- A quest's icon, and whether it is drawn gray.
local function iconOf(q)
	-- Weekly Progress: the ! when this character can take it now, its check only in its own view (elsewhere each character's is beside its name), and nothing otherwise; the hover and the pane say why.
	if q.reset then
		-- A rotation is done as a whole: a bright check on the quest that was done, a dim one on the rest (their third value).
		if q.reset.cover and q.state ~= Q.ACTIVE and q.state ~= Q.COMPLETE then return STATE[Q.DONE].icon, false, true end
		if q.reset.set and #q.reset.did > 0 then return STATE[Q.DONE].icon, false end
		if q.state == Q.AVAILABLE then return DAILY.available, false end
		if q.state == Q.DONE and q.reset.own then return STATE[Q.DONE].icon, false end
		return nil, false
	end
	if q.half and q.state == Q.DONE then return HALF, false end
	if (q.unobtainable or 0) > 0 and q.state == Q.LOCKED then return "Interface\\RaidFrame\\ReadyCheck-NotReady", true end
	local st = STATE[q.state] or STATE[Q.LOCKED]
	local open = q.state == Q.AVAILABLE or q.state == Q.LOW_LEVEL or q.state == Q.PREREQ or q.state == Q.LOCKED
	if leaving(q) or limited(q) then
		if q.state == Q.COMPLETE then return TIMED.turnIn, false end
		if open then return TIMED.available, false end
	end
	if bit.band(q.flags or 0, 7) ~= 0 then
		if q.state == Q.COMPLETE then return DAILY.turnIn, false end
		-- as over the giver's head: blue ! for a daily or weekly one, blue ? for one that can be turned in again and again
		if q.state == Q.AVAILABLE then return bit.band(q.flags, 3) == 0 and DAILY.turnIn or DAILY.available, false end
	end
	return st.icon, st.grey and true or false
end

-- A quest's icon split over a row's two columns: what was done (its icon or nil, and whether it is dim), then what can be done now (its icon or nil, and whether it is gray).
local function columnsOf(q)
	local icon, grey, dim = iconOf(q)
	if icon == STATE[Q.DONE].icon or icon == HALF then return icon, dim, nil, false end
	return not q.reset and doneBefore(q) and STATE[Q.DONE].icon or nil, false, icon, grey
end

-- The same for a breadcrumb, which has only a state.
local function crumbColumns(cr)
	local st = STATE[cr.state] or STATE[Q.LOCKED]
	if cr.state == Q.DONE then return st.icon, false, nil, false end
	return nil, false, st.icon, st.grey and true or false
end

local function paintColumns(check, icon, done, dim, now, grey)
	check:SetTexture(done)
	check:SetAlpha(dim and 0.5 or 1)
	J.SetShown(check, done ~= nil)
	icon:SetTexture(now)
	icon:SetDesaturated(grey and true or false)
	icon:SetAlpha(1)
end

local function statusOf(q, view)
	local st = STATE[q.state] or STATE[Q.LOCKED]
	local text, color = st.text, st.color
	if q.reset and q.state == Q.DONE then return (q.reset.weekly and "Done this week" or "Done today") .. (q.reset.own and "" or " by this character"), { 0.3, 1, 0.3 } end
	if q.reset and q.reset.cover then return (q.reset.weekly and "Done this week" or "Done today") .. " with " .. q.reset.cover, { 0.5, 0.8, 0.5 } end
	if q.half and q.state == Q.DONE then return "To do on " .. TEAM[q.half == "A" and "H" or "A"].name, { 1, 0.82, 0 } end
	if q.state == Q.DONE then return text, color end
	if (q.unobtainable or 0) > 0 and q.state == Q.LOCKED then return "Unobtainable", { 0.65, 0.6, 0.6 } end
	if has(q, 1) and q.state == Q.LOCKED then return needText(q, view), color end
	if has(q, 2) then return "Missed here", color end
	if has(q, 8) and q.state == Q.LOCKED then return "Not offered today", color end
	if q.state == Q.LOW_LEVEL then text = "Needs level " .. (q.minLevel or "?") end
	if q.state == Q.ERA and q.era and q.era > 0 then text = J.StageName(q.era) end
	if q.state == Q.AVAILABLE then
		local soon = leaving(q)
		if soon then return soon, VIOLET end
		if doneBefore(q) then text = "Done before, can repeat" end
	end
	return text, color
end

-- The color of a quest's name: its faction's, else its class's when only one class can do it.
local function nameColor(q)
	if q.team then return unpack(TEAM[q.team].color) end
	local classes = idsOf(q.classes, CLASSES)
	local file = #classes == 1 and J.CLASS_FILE[classes[1]]
	local c = file and RAID_CLASS_COLORS and RAID_CLASS_COLORS[file]
	if c then return c.r, c.g, c.b end
	return 0.95, 0.92, 0.87
end

-- What kind of quest it is, for its tags.
local function tagsOf(q)
	local tags = {}
	local flags = q.flags or 0
	local name = TYPES[q.type or 0]
	if not name and not q.type then
		name = bit.band(flags, 16) ~= 0 and "Heroic" or bit.band(flags, 32) ~= 0 and "Raid" or bit.band(flags, 8) ~= 0 and "Group" or nil
	end
	if name then table.insert(tags, name) end
	if has(q, 4) and name ~= "World event" then table.insert(tags, "World event") end
	if bit.band(flags, 1) ~= 0 and (q.type or 0) < 1001 then table.insert(tags, "Daily")
	elseif bit.band(flags, 2) ~= 0 then table.insert(tags, "Weekly")
	elseif bit.band(flags, 4) ~= 0 then table.insert(tags, "Repeatable") end
	if q.leadsTo then table.insert(tags, "Breadcrumb") end
	if J.IsProgression(q.era, q.endStage, has(q, 4)) then table.insert(tags, J.PROGRESSION_TAG) end
	if leaving(q) or limited(q) then table.insert(tags, "|cffc299ffLimited|r") end
	if (q.unobtainable or 0) > 0 then table.insert(tags, "Unobtainable") end
	return tags
end

-- Who can do a quest: "Orc or Troll, Warrior only", "Horde only, every class but Druid", "Every class but Death Knight", or nil for everyone.
local function whoOf(q)
	local only, but = {}, {}
	local races, notRaces = raceLimit(q)
	local classes, notClasses = classLimit(q)
	if notRaces then table.insert(but, "every " .. (q.team and (TEAM[q.team].name .. " ") or "") .. "race but " .. namesOf(races, raceName, "and"))
	elseif #races > 0 then table.insert(only, namesOf(races, raceName))
	elseif q.team then table.insert(only, TEAM[q.team].name) end
	if notClasses then table.insert(but, "every class but " .. namesOf(classes, J.ClassName, "and"))
	elseif #classes > 0 then table.insert(only, namesOf(classes, J.ClassName)) end
	local out = {}
	if #only > 0 then table.insert(out, table.concat(only, ", ") .. " only") end
	for _, text in ipairs(but) do table.insert(out, text) end
	if #out == 0 then return nil end
	local text = table.concat(out, ", ")
	return text:sub(1, 1):upper() .. text:sub(2)
end

-- Where a quest that counts once for each faction still is to do, or nil for any other.
local function sidesText(q)
	local sides = sidesOf(q)
	if not sides then return nil end
	if sides.A and sides.H then return "Done on both factions." end
	if not sides.A and not sides.H then return "Counts once for each faction." end
	return "Done on " .. TEAM[sides.A and "A" or "H"].name .. ". Still to do on " .. TEAM[sides.A and "H" or "A"].name .. "."
end

-- Who has done a quest, a line each. What ends it and what it asks for is in J.QuestDetails.
local function notesOf(q, view)
	local lines = {}
	local function add(label, text) table.insert(lines, "|cffffd200" .. label .. ":|r " .. text) end
	if q.half then table.insert(lines, sidesText(q)) end
	if view and view ~= "C" and not q.reset then
		if (q.doneCount or 0) > 0 and q.doneBy then
			add("Done by", q.doneBy .. (q.doneCount > 1 and (" and " .. (q.doneCount - 1) .. " more") or ""))
		elseif q.doneCount and (q.unobtainable or 0) == 0 then
			table.insert(lines, "|cff9d9d9dNobody has done it yet.|r")
		end
	end
	if (q.unobtainable or 0) > 0 then table.insert(lines, "Nobody can do it, so it counts in no total.") end
	return lines
end

-----------------------------------------
-- rows

local function makeRewardButton(parent)
	local b = J.CreateItemButton(parent, 24)
	b:SetScript("OnEnter", function (self)
		if self.entry then
			J.ShowItemTooltip(self, self.entry)
			if self.choice then GameTooltip:AddLine("One of these rewards, your choice.", 0.8, 0.8, 0.8) end
			J.AddCurrencyLine(GameTooltip, self.entry)
			GameTooltip:Show()
		end
	end)
	b:SetScript("OnLeave", function () GameTooltip:Hide() end)
	b:SetScript("OnClick", function (self)
		if self.entry then J.CurrencyClick(self.entry, GetItemInfo(self.entry), select(3, GetItemInfo(self.entry))) end
	end)
	return b
end

local function makeRow(c)
	local r = CreateFrame("Button", nil, c)
	r.icon = r:CreateTexture(nil, "ARTWORK")
	r.icon:SetSize(18, 18)
	r.icon:SetPoint("TOPLEFT", r, "TOPLEFT", 23, -5)
	r.check = r:CreateTexture(nil, "ARTWORK")
	r.check:SetSize(16, 16)
	r.check:SetPoint("TOPLEFT", r, "TOPLEFT", 4, -6)
	r.name = r:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	r.name:SetPoint("TOPLEFT", r, "TOPLEFT", TEXT_X, -6)
	r.name:SetJustifyH("LEFT")
	r.marks, r.tags = {}, {} -- Tofu: restriction icons and type tags after the name
	r.pay = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	r.pay:SetPoint("TOPRIGHT", r, "TOPRIGHT", -6, -6)
	r.pay:SetJustifyH("RIGHT")
	r.giver = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	r.giver:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -3)
	r.giver:SetJustifyH("LEFT")
	r.giver:SetHeight(12) -- one line, also in a narrow pane
	r.giver:SetTextColor(0.75, 0.75, 0.75)
	r.status = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	r.status:SetPoint("TOPRIGHT", r.pay, "BOTTOMRIGHT", 0, -3)
	r.status:SetJustifyH("RIGHT")
	r.rewards = {}
	r.chain = CreateFrame("Button", nil, r)
	r.chain:SetHeight(14)
	r.chain.text = r.chain:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	r.chain.text:SetAllPoints(r.chain)
	r.chain.text:SetJustifyH("LEFT")
	r.chain.text:SetTextColor(0.75, 0.75, 0.75)
	r.chain:SetScript("OnClick", function (self)
		local q = self:GetParent().quest
		if q and q.start and self.pin then J.ShowOnMap("Q", q.start.id) end
	end)
	r.chain:SetScript("OnEnter", function (self)
		local q = self:GetParent().quest
		if not (q and q.start) then return end
		GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
		GameTooltip:SetText(q.start.name, 1, 0.82, 0)
		GameTooltip:AddLine("The first of the " .. q.steps .. " quests in this chain.", 1, 1, 1, true)
		if self.pin then GameTooltip:AddLine("Click to flag " .. q.start.giver .. " on your map.", 0.5, 0.85, 1, true) end
		GameTooltip:Show()
	end)
	r.chain:SetScript("OnLeave", function () GameTooltip:Hide() end)
	J.CreateHighlight(r, 0.15)
	r.band = r:CreateTexture(nil, "BACKGROUND")
	r.band:SetAllPoints(r)
	r.band:SetTexture(1, 1, 1, 0.04)
	r:SetScript("OnClick", function (self)
		local q = self.quest
		if not q then return end
		if IsModifiedClick("CHATLINK") then
			J.LinkInChat(string.format("|cffffff00|Hquest:%d:%d|h[%s]|h|r", q.id, q.level or 0, q.name))
			return
		end
		Journal.OpenQuest(q.id)
	end)
	J.HoverWhole(r, { r.name, r.giver })
	return r
end

-- Tofu: the n-th restriction icon of a row, 16 x 16, with its text on hover. A click on it is a
-- click on the row.
local function markOf(r, n)
	local m = r.marks[n]
	if m then return m end
	m = CreateFrame("Button", nil, r)
	m:SetSize(16, 16)
	m.icon = m:CreateTexture(nil, "ARTWORK")
	m.icon:SetAllPoints(m)
	m.slash = m:CreateTexture(nil, "OVERLAY")
	m.slash:SetAllPoints(m)
	m:SetScript("OnEnter", function (self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(self.tip or "", 1, 1, 1)
		GameTooltip:Show()
	end)
	m:SetScript("OnLeave", function () GameTooltip:Hide() end)
	m:SetScript("OnClick", function (self, ...)
		local row = self:GetParent()
		local click = row:GetScript("OnClick")
		if click then click(row, ...) end
	end)
	r.marks[n] = m
	return m
end

-- The icons of who a quest is limited to: the faction's crest, or both for a quest that counts once for each, then its races and classes as raceLimit and classLimit have them. Each { path, l, r, t, b, no = left out, drawn with a red slash, dim = this faction still has it to do }.
local SLASH = "Interface\\AddOns\\Journal\\Art\\QuestExcept"
local function marksOf(q)
	local out = {}
	local sides = sidesOf(q)
	if q.team then table.insert(out, { TEAM[q.team].crest, 0, 0.62, 0, 0.62 }) end
	if sides then for _, team in ipairs({ "H", "A" }) do table.insert(out, { TEAM[team].crest, 0, 0.62, 0, 0.62, dim = not sides[team] }) end end
	local races, notRaces = raceLimit(q)
	for _, id in ipairs(races) do table.insert(out, { J.RaceIconPath(id), 0.07, 0.93, 0.07, 0.93, no = notRaces }) end
	local classes, notClasses = classLimit(q)
	for _, id in ipairs(classes) do
		local c = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[J.CLASS_FILE[id]] or { 0, 1, 0, 1 }
		table.insert(out, { "Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes", c[1], c[2], c[3], c[4], no = notClasses })
	end
	return out
end
local function paintMark(icon, slash, mark)
	icon:SetTexture(mark[1])
	icon:SetTexCoord(mark[2], mark[3], mark[4], mark[5])
	icon:SetVertexColor(mark.no and 0.6 or 1, mark.no and 0.6 or 1, mark.no and 0.6 or 1)
	icon:SetDesaturated(mark.dim and true or false)
	icon:SetAlpha(mark.dim and 0.4 or 1)
	icon:Show()
	slash:SetTexture(SLASH)
	J.SetShown(slash, mark.no and true or false)
end

local function tagOf(r, n)
	local t = r.tags[n]
	if t then return t end
	t = J.CreateTag(r)
	r.tags[n] = t
	return t
end

-- Fills a row's icons and tags, and places them after its name, which gets what is left of width. left: where the name starts, TEXT_X unless given.
local function placeMarks(r, q, width, left)
	local marks, tags, who = marksOf(q), tagsOf(q), whoOf(q) or sidesText(q)
	local taken = #marks * 18
	for n, text in ipairs(tags) do
		taken = taken + tagOf(r, n):Set(text) + 4
	end
	local nameWidth = math.max(60, math.min(J.TextWidth(r.name:GetText(), GameFontNormalSmall), width - taken - 6))
	J.FitText(r.name, r.name:GetText(), nameWidth, GameFontNormalSmall)
	r.name:SetWidth(nameWidth)
	r.name:SetHeight(14)
	local x = (left or TEXT_X) + nameWidth + 4
	for n, mark in ipairs(marks) do
		local m = markOf(r, n)
		m.tip = who
		paintMark(m.icon, m.slash, mark)
		m:ClearAllPoints()
		m:SetPoint("TOPLEFT", r, "TOPLEFT", x, -5)
		m:Show()
		x = x + 18
	end
	for n = #marks + 1, #r.marks do r.marks[n]:Hide() end
	for n = 1, #tags do
		local t = r.tags[n]
		t:ClearAllPoints()
		t:SetPoint("TOPLEFT", r, "TOPLEFT", x, -6)
		t:Show()
		x = x + t:GetWidth() + 4
	end
	for n = #tags + 1, #r.tags do r.tags[n]:Hide() end
end

-- Tofu: a breadcrumb of a chain group that isn't in the list itself (another zone's): icon,
-- name, giver and where, state; click flags its giver.
local function makeCrumbRow(c)
	local b = CreateFrame("Button", nil, c)
	b:SetHeight(30)
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetSize(16, 16)
	b.icon:SetPoint("TOPLEFT", b, "TOPLEFT", 24, -5)
	b.check = b:CreateTexture(nil, "ARTWORK")
	b.check:SetSize(16, 16)
	b.check:SetPoint("TOPLEFT", b, "TOPLEFT", 4, -5)
	b.name = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	b.name:SetPoint("TOPLEFT", b, "TOPLEFT", TEXT_X, -5)
	b.name:SetJustifyH("LEFT")
	b.name:SetHeight(14)
	b.giver = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	b.giver:SetPoint("TOPLEFT", b.name, "BOTTOMLEFT", 0, -2)
	b.giver:SetJustifyH("LEFT")
	b.giver:SetHeight(12)
	b.giver:SetTextColor(0.75, 0.75, 0.75)
	b.status = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	b.status:SetPoint("TOPRIGHT", b, "TOPRIGHT", -6, -6)
	b.status:SetJustifyH("RIGHT")
	b.band = b:CreateTexture(nil, "BACKGROUND")
	b.band:SetAllPoints(b)
	b.band:SetTexture(1, 1, 1, 0.03)
	J.CreateHighlight(b, 0.15)
	b:SetScript("OnClick", function (self)
		if self.crumb then Journal.OpenQuest(self.crumb.id) end
	end)
	b:SetScript("OnEnter", function (self)
		local cr = self.crumb
		if not cr then return end
		local st = STATE[cr.state] or STATE[Q.LOCKED]
		GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
		GameTooltip:SetText(cr.name, 1, 0.82, 0)
		GameTooltip:AddLine("A breadcrumb: an optional quest that sends you to this chain. It counts as a quest.", 1, 1, 1, true)
		GameTooltip:AddLine(st.text, st.color[1], st.color[2], st.color[3])
		if cr.state == Q.MISSED then
			GameTooltip:AddLine("You took the quest it leads to first, so it can't be taken anymore.", 0.8, 0.8, 0.8, true)
		elseif cr.state ~= Q.DONE then
			GameTooltip:AddLine("Take it before the quest it leads to, or it is missed.", 0.8, 0.8, 0.8, true)
		end
		GameTooltip:AddLine("Click to open this quest.", 0.5, 0.85, 1, true)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function () GameTooltip:Hide() end)
	return b
end

-- Tofu: a chain group's header: open or closed, the chain's name, done of total, level range,
-- the next step's state, and where the chain starts when its first quest is elsewhere.
local GROUP_X = 5 + J.CARET_SIZE + 22 + 16 + 6 -- where the chain's name starts
local function makeGroupRow(c, list)
	local g = CreateFrame("Button", nil, c)
	g.toggle = g:CreateTexture(nil, "ARTWORK")
	g.toggle:SetSize(J.CARET_SIZE, J.CARET_SIZE)
	g.toggle:SetPoint("TOPLEFT", g, "TOPLEFT", 5, -7)
	g.icon = g:CreateTexture(nil, "ARTWORK")
	g.icon:SetSize(16, 16)
	g.icon:SetPoint("LEFT", g.toggle, "RIGHT", 22, 0)
	g.check = g:CreateTexture(nil, "ARTWORK")
	g.check:SetSize(16, 16)
	g.check:SetPoint("LEFT", g.toggle, "RIGHT", 3, 0)
	g.marks, g.tags = {}, {}
	g.name = g:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	g.name:SetPoint("LEFT", g.icon, "RIGHT", 6, 0)
	g.name:SetJustifyH("LEFT")
	g.name:SetHeight(14)
	g.count = g:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	g.count:SetPoint("TOPRIGHT", g, "TOPRIGHT", -6, -7)
	g.count:SetJustifyH("RIGHT")
	g.start = g:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	g.start:SetPoint("TOPLEFT", g, "TOPLEFT", TEXT_X + 16, -24)
	g.start:SetJustifyH("LEFT")
	g.start:SetHeight(12)
	g.start:SetTextColor(0.75, 0.75, 0.75)
	g.band = g:CreateTexture(nil, "BACKGROUND")
	g.band:SetAllPoints(g)
	g.band:SetTexture(1, 0.82, 0, 0.08)
	J.CreateHighlight(g, 0.15)
	g:SetScript("OnClick", function (self)
		if not self.key then return end
		setGroupOpen(self.key, not self.open)
		list:Render(list.quests, list.all)
	end)
	return g
end

-- Tofu: the list as items in the order given: { quest = q } for a quest in no chain, else one
-- { group = key, quests = {...}, crumbs = {...} } per chain where its first quest in the list is.
-- A breadcrumb that's in the list itself goes into its chain's group, first. all: every quest of
-- the heading, filtered or not, for the groups' done counts.
local function groupKey(q)
	if q.group then return q.group end
	if q.breadcrumbs and #q.breadcrumbs > 0 then return q.id end
	return nil
end

local function buildItems(quests, all)
	local crumbGroup = {}
	for _, q in ipairs(all) do
		local key = groupKey(q)
		if key then
			for _, b in ipairs(q.breadcrumbs or {}) do crumbGroup[b.id] = crumbGroup[b.id] or key end
		end
	end
	local items, groups = {}, {}
	local function groupFor(key)
		local g = groups[key]
		if not g then
			g = { group = key, quests = {}, crumbs = {}, seen = {}, counted = {}, total = 0, done = 0, half = 0, countDone = 0, countTotal = 0 }
			groups[key] = g
			table.insert(items, g)
		end
		return g
	end
	for _, q in ipairs(quests) do
		local key = groupKey(q) or crumbGroup[q.id]
		if key then
			local g = groupFor(key)
			if crumbGroup[q.id] == key and not q.group then
				table.insert(g.crumbs, q)      -- a breadcrumb in the list itself: a full row, first
			else
				table.insert(g.quests, q)
			end
			g.seen[q.id] = true
		else
			table.insert(items, { quest = q })
		end
	end
	-- Breadcrumbs from other zones (B rows), and the counts over every quest of the heading.
	for _, q in ipairs(all) do
		local key = groupKey(q) or crumbGroup[q.id]
		local g = key and groups[key]
		if g then
			if not g.counted[q.id] then
				g.counted[q.id] = true
				g.total = g.total + 1
				local did, of = countOf(q)
				g.countDone, g.countTotal = g.countDone + did, g.countTotal + of
				if memberDone(q) then g.done = g.done + 1 elseif did > 0 then g.half = g.half + 1 end
			end
			for _, b in ipairs(q.breadcrumbs or {}) do
				if not g.counted[b.id] then
					g.counted[b.id] = true
					g.total = g.total + 1
					g.countTotal = g.countTotal + 1
					if b.state == Q.DONE then g.done, g.countDone = g.done + 1, g.countDone + 1 end
				end
				if not g.seen[b.id] then
					g.seen[b.id] = true
					table.insert(g.crumbs, { crumb = b })
				end
			end
		end
	end
	-- A group shows when one of its quests passed the filters.
	local out = {}
	for _, item in ipairs(items) do
		if item.quest or #item.quests > 0 then table.insert(out, item) end
	end
	return out
end

-- Who a whole chain is limited to, as a quest's own fields: only what holds for every quest of it in the list, filtered or not. Races and classes are those that can do any of them; a quest open to all of them leaves none. A breadcrumb of another heading comes without them and isn't looked at.
local function chainLimit(item, all)
	local limit
	for _, q in ipairs(all) do
		if item.counted[q.id] then
			local races, classes = q.races or 0, q.classes or 0
			if not limit then
				limit = { team = q.team, races = races, classes = classes }
			else
				limit.races = limit.team == q.team and limit.races ~= 0 and races ~= 0 and bit.bor(limit.races, races) or 0
				limit.classes = limit.classes ~= 0 and classes ~= 0 and bit.bor(limit.classes, classes) or 0
				if limit.team ~= q.team then limit.team = nil end
			end
		end
	end
	return limit
end

-- A chain's two icons, as columnsOf's: a check once all of it was done, and its next step: the first quest left to do that can be done now, else a repeatable that can be done again, else the first one left.
local function chainColumns(item)
	local best, rank
	for _, list in ipairs({ item.crumbs, item.quests }) do
		for _, m in ipairs(list) do
			local st = m.crumb and m.crumb.state or m.state
			local did = m.crumb and st == Q.DONE or not m.crumb and memberDone(m)
			local open = st == Q.AVAILABLE or st == Q.ACTIVE or st == Q.COMPLETE
			local r = open and (did and 2 or 1) or not did and 3 or nil
			if r and (not rank or r < rank) then best, rank = m, r end
		end
	end
	local done, dim, now, grey
	if best and best.crumb then done, dim, now, grey = crumbColumns(best.crumb) elseif best then done, dim, now, grey = columnsOf(best) end
	if item.done >= item.total then done = STATE[Q.DONE].icon elseif done ~= HALF then done = nil end
	return done, dim, now, grey
end

local function payText(q)
	local parts = {}
	if q.xp and q.xp > 0 then table.insert(parts, J.Number(q.xp) .. " XP") end
	if q.money and q.money > 0 then table.insert(parts, J.Money(q.money)) end
	return table.concat(parts, "  ")
end

local function giverText(q)
	local text = ""
	if q.giverKind == "I" then
		text = "Starts from " .. (GetItemInfo(q.giverEntry) or q.giver) .. (q.where ~= "" and (", " .. q.where:lower()) or "")
	elseif q.type == 1001 then
		text = "Queue for this random dungeon in the Dungeon Finder and finish it"
	elseif q.type == 1002 then
		text = "Finish another random dungeon on the same day"
	elseif q.type == 1003 then
		text = "Queue for this boss in the Dungeon Finder during its holiday"
	elseif q.giver ~= "" then
		text = q.giver .. (q.where ~= "" and ("  -  " .. q.where) or "")
	end
	if q.note and q.note ~= "" then
		text = text ~= "" and (text .. "  |cff808080(" .. q.note .. ")|r") or ("|cff808080" .. q.note .. "|r")
	end
	return text
end

-- Where the chain a quest is part of starts: the first quest, who gives it and where.
local function chainText(q)
	local s = q.start
	local text = "Chain starts with |cffffd200" .. s.name .. "|r"
	if s.giverKind == "I" then
		text = text .. ", from " .. s.giver
	elseif s.giver ~= "" then
		text = text .. "  -  " .. s.giver .. (s.where ~= "" and (", " .. s.where) or "")
	end
	return text
end

local function flagText(q)
	if (q.steps or 0) > 1 then
		return " |cff9d9d9d(Part " .. ((q.step or 0) + 1) .. " of " .. q.steps .. ")|r"
	elseif q.step and q.step > 0 then
		return " |cff9d9d9d(Part " .. (q.step + 1) .. ")|r"
	end
	return ""
end

local function placeRewards(r, q, width, y, lazy)
	local left = TEXT_X
	for _, b in ipairs(r.rewards) do b:Hide() end
	local list = {}
	for _, it in ipairs(q.rewards) do table.insert(list, { id = it.id, n = it.n }) end
	for _, it in ipairs(q.choices) do table.insert(list, { id = it.id, n = it.n, choice = true }) end
	if #list == 0 then return y end
	local x = left
	for i, it in ipairs(list) do
		local b = r.rewards[i]
		if not b then
			b = makeRewardButton(r)
			r.rewards[i] = b
		end
		local _, _, quality = GetItemInfo(it.id)
		if not quality and not lazy then J.QueryItem(it.id) end
		b.entry = it.id
		b.choice = it.choice
		b:SetItem(J.ItemIcon(it.id), quality, it.n)
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", r, "TOPLEFT", x, -y)
		b:Show()
		x = x + 28
		if x > width - 28 and list[i + 1] then
			x = left
			y = y + 28
		end
	end
	return y + 28
end

-- The short word at the right of a line of the Quests page (TofuQuestLog.lua): its kind. Which faction still has it to do, its crests say.
local SHORT = { ["World event"] = "Event", ["Dungeon Finder"] = "Finder" }
local function sideText(q)
	local stages = stagesOf(q)
	if stages then return "|cffc299ff" .. stages .. "|r" end
	if leaving(q) then return "|cffc299ffLeaves soon|r" end
	local tag = tagsOf(q)[1]
	return tag and tag ~= "Unobtainable" and ("|cffb8a77c" .. (SHORT[tag] or tag) .. "|r") or ""
end

-----------------------------------------
-- Tofu: Weekly Progress (the Quests page's other record, TofuQuestResets.lua)

local CHECK = "|TInterface\\RaidFrame\\ReadyCheck-Ready:12:12:0:0|t"
local CROSS = "|TInterface\\RaidFrame\\ReadyCheck-NotReady:12:12:0:0|t"
local CHECK_WIDTH, MAX_NAMES = 14, 3

local function coloredName(c)
	local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[J.CLASS_FILE[c.class] or ""]
	return color and string.format("|cff%02x%02x%02x%s|r", math.floor(color.r * 255), math.floor(color.g * 255), math.floor(color.b * 255), c.name) or c.name
end

-- Whether a character's faction, race, and class can do a quest.
local function canEver(q, c)
	if q.team and q.team ~= c.team then return false end
	if (q.races or 0) ~= 0 and bit.band(q.races, 2 ^ (c.race - 1)) == 0 then return false end
	return (q.classes or 0) == 0 or bit.band(q.classes, 2 ^ (c.class - 1)) ~= 0
end

-- The quest done in place of another since the last reset, or nil: one of a set the two share (record.sets), done by one of the view's characters, or by guid's. Being in a set with a quest isn't passed on: A with B, and B with C, says nothing of A and C.
function J.QuestDoneInstead(record, id, guid)
	for _, set in ipairs(record.setsOf[id] or {}) do
		for _, other in ipairs(record.sets[set]) do
			local by = other ~= id and record.done[other]
			if by and (not guid or by[guid]) then return other end
		end
	end
	return nil
end

-- The quests of a list that the record (J.LoadQuestResets) has, as copies: their state is this character's own since the last reset, and q.reset = { own = the character's own view, weekly, did = the characters that did it, instead = { character, quest name } for those that did another of its rotation, notDone = those that can and didn't, never = those that can't, set = the first set it is in, size = that set's quests, cover = the name of the quest that was done in its place, when nobody did this one, at = GetTime() of the next reset }.
function J.QuestsSinceReset(quests, record, view)
	local out = {}
	for _, q in ipairs(quests or {}) do
		local state = record.state[q.id]
		if state then
			local copy = {}
			for k, v in pairs(q) do copy[k] = v end
			local by = record.done[q.id] or {}
			-- Done before says nothing about this reset: the server's Done means only that it can't be taken now.
			copy.state = by[record.me] and Q.DONE or state == Q.DONE and Q.LOCKED or state
			copy.half = nil
			if doneBefore(q) then copy.flags = q.flags - 128 end
			local reset = { own = view == "C", weekly = bit.band(q.flags or 0, 3) == 2, did = {}, instead = {}, notDone = {}, never = {} }
			local function nameOf(other) return record.names[other] or "another quest of its rotation" end
			for _, c in ipairs(record.characters) do
				local other = not by[c.guid] and J.QuestDoneInstead(record, q.id, c.guid)
				if other then table.insert(reset.instead, { c, nameOf(other) })
				else table.insert(by[c.guid] and reset.did or canEver(q, c) and reset.notDone or reset.never, c) end
			end
			reset.set = (record.setsOf[q.id] or {})[1]
			reset.size = reset.set and #record.sets[reset.set]
			reset.at = reset.weekly and record.weeklyAt or record.dailyAt
			local other = #reset.did == 0 and J.QuestDoneInstead(record, q.id)
			reset.cover = other and nameOf(other) or nil
			copy.reset = reset
			table.insert(out, copy)
		end
	end
	return out
end

-- Who did it, for a row: a check and a name for each of the first three that fit, then "+n". measure: a hidden font string of the row's font.
local function whoDid(q, width, measure)
	local did, best = q.reset.did, ""
	for shown = 1, math.min(#did, MAX_NAMES) do
		local names, more = {}, #did - shown
		for i = 1, shown do table.insert(names, did[i].name) end
		measure:SetText(table.concat(names, "  ") .. (more > 0 and ("  +" .. more) or ""))
		if shown > 1 and (measure:GetStringWidth() or 0) + shown * CHECK_WIDTH > width then break end
		for i = 1, shown do names[i] = CHECK .. coloredName(did[i]) end
		best = table.concat(names, "  ") .. (more > 0 and ("  |cffc8c8c8+" .. more .. "|r") or "")
	end
	return best
end

-- Every character of the view, a line each, for the pane.
local function resetLines(q)
	local lines = {}
	for _, c in ipairs(q.reset.did) do table.insert(lines, CHECK .. " " .. coloredName(c)) end
	for _, d in ipairs(q.reset.instead) do table.insert(lines, CHECK .. " " .. coloredName(d[1]) .. " |cff7fae7fdid " .. d[2] .. "|r") end
	for _, c in ipairs(q.reset.notDone) do table.insert(lines, CROSS .. " " .. coloredName(c) .. " |cff9d9d9dnot done|r") end
	for _, c in ipairs(q.reset.never) do table.insert(lines, CROSS .. " " .. coloredName(c) .. " |cff9d9d9dnot done, can't do it|r") end
	return lines
end

-- "One of 5 each day"
local function oneOf(q)
	return "One of " .. q.reset.size .. " each " .. (q.reset.weekly and "week" or "day")
end

local function linkOf(q)
	return string.format("|cffffff00|Hquest:%d:%d|h[%s]|h|r", q.id, q.level or 0, q.name)
end
-- Puts a quest's link in the chat box when the click asks for one; whether it did.
local function linkClick(q)
	if not IsModifiedClick("CHATLINK") then return false end
	J.LinkInChat(linkOf(q))
	return true
end

-- What hovering a quest's row says under its name.
local function hoverOf(tip, q, view)
	local status, color = statusOf(q, view)
	tip:AddLine(status, color[1], color[2], color[3])
	local tags = tagsOf(q)
	if #tags > 0 then tip:AddLine(table.concat(tags, ", "), 0.94, 0.86, 0.66) end
	local who = whoOf(q) or not q.half and sidesText(q)
	if who then tip:AddLine(who, 1, 1, 1, true) end
	local from = giverText(q)
	if from ~= "" then tip:AddLine(from, 0.75, 0.75, 0.75, true) end
	if q.reset and q.reset.set then tip:AddLine(oneOf(q) .. ".", 0.75, 0.75, 0.75) end
	if q.reset and not q.reset.own then
		tip:AddLine(" ")
		for _, str in ipairs(resetLines(q)) do tip:AddLine(str, 1, 1, 1) end
	end
	J.AddLimitLines(tip, q)
end

-- A quest named anywhere else than in its own lists, as text: its !, its name in its color, and the icons of the faction, race, or class it is for, never those words. Whoever shows it as something to click opens it with Journal.OpenQuest(id). q: { name, team (A, H, or nil), races, classes (masks, 0 for all), repeats, plain (in the color of the line it stands in), bare (without the !, for a row with an icon of its own) }.
function J.QuestText(q, size)
	size = size or 14
	local r, g, b = nameColor(q)
	local out = (q.bare and "" or "|T" .. J.QuestIcon(q.repeats) .. ":" .. size .. ":" .. size .. ":0:0|t ") .. (q.plain and q.name or ("|cff%02x%02x%02x"):format(math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5)) .. q.name .. "|r")
	if q.team then out = out .. " " .. J.CrestIcon(q.team, size) end
	-- Those left out have a slash on the Quests page, which text can't draw: the hover says who.
	local races, notRaces = raceLimit(q)
	if not notRaces then for _, id in ipairs(races) do out = out .. " |T" .. J.RaceIconPath(id) .. ":" .. size .. ":" .. size .. ":0:0:64:64:4:60:4:60|t" end end
	local classes, notClasses = classLimit(q)
	if not notClasses then for _, id in ipairs(classes) do out = out .. " " .. J.ClassIcon(id, size) end end
	return out
end

-- Who a quest is for, from the three fields the server's Quests::WhoFields puts at the end of a row (at: the first of them); from an older server, everyone. Fills q, for J.QuestText, and returns it.
function J.QuestWho(q, r, at)
	q.team = ({ "A", "H" })[tonumber(r[at]) or 0]
	q.races, q.classes = tonumber(r[at + 1]) or 0, tonumber(r[at + 2]) or 0
	return q
end

-- The ! of a quest as a picture, for a row that shows it in place of an icon.
function J.QuestIcon(repeats) return "Interface\\GossipFrame\\" .. (repeats and "DailyQuestIcon" or "AvailableQuestIcon") end

-- What the Quests page's own lists and pane share with this one.
J.QuestLook = {
	hoverOf = hoverOf, linkClick = linkClick,
	statusOf = statusOf, iconOf = iconOf, columnsOf = columnsOf, crumbColumns = crumbColumns, chainColumns = chainColumns, chainLimit = chainLimit, paintColumns = paintColumns, nameColor = nameColor, tagsOf = tagsOf, whoOf = whoOf, notesOf = notesOf,
	sideText = sideText, marksOf = marksOf, paintMark = paintMark, sectionOpen = sectionOpen, setSectionOpen = setSectionOpen,
	doneBefore = doneBefore, memberDone = memberDone, countOf = countOf, sidesText = sidesText, groupOpen = groupOpen, setGroupOpen = setGroupOpen, buildItems = buildItems,
	whoDid = whoDid, resetLines = resetLines, oneOf = oneOf,
	stagesText = stagesText, stagesOf = stagesOf, leaving = leaving, limited = limited,
	payText = payText, giverText = giverText, chainText = chainText,
}

-----------------------------------------
-- the list

-- A scrolling list of quests on parent: list.scroll is the scroll frame to anchor,
-- list:Render(quests) shows them (in the order given), list.view (Tofu) is the view they were asked
-- for, for their texts (nil: the character's own), list:Reset()
-- scrolls back to the top, list.highlight marks a quest and list:ScrollTo(id) brings it in view. lazyItems: don't ask the server for reward items the client hasn't
-- seen (a long list would ask for hundreds at once); their tooltips still ask on hover.
function J.CreateQuestList(parent, lazyItems)
	local list = {}
	local scroll = J.CreateScrollArea(parent)
	scroll:SetScript("OnMouseWheel", function (self, delta)
		local max = math.max(0, self.content:GetHeight() - self:GetHeight())
		self:SetVerticalScroll(math.max(0, math.min(max, self:GetVerticalScroll() - delta * 60)))
	end)
	list.scroll = scroll
	local c = scroll.content
	local rows = J.CreatePool(function () return makeRow(c) end)
	local crumbRows = J.CreatePool(function () return makeCrumbRow(c) end)    -- Tofu
	local groupRows = J.CreatePool(function () return makeGroupRow(c, list) end) -- Tofu

	function list:Reset()
		self.highlight = nil
		scroll:ScrollToTop()
	end

	function list:ScrollTo(id)
		local y = self.rowY and self.rowY[id]
		if not y then return false end
		local max = math.max(0, c:GetHeight() - scroll:GetHeight())
		scroll:SetVerticalScroll(math.max(0, math.min(max, y)))
		return true
	end

	function list:Render(quests, all)
		self.quests = quests or {}
		self.all = all or self.quests
		rows:Reset()
		crumbRows:Reset()
		groupRows:Reset()
		local full = math.max(200, scroll:GetWidth() - 8)
		local y = 0
		self.rowY = {}

		local function placeQuest(q, x, width, inGroup)
			local r = rows:Get()
			r.quest = q
			r:ClearAllPoints()
			r:SetPoint("TOPLEFT", c, "TOPLEFT", x, -y)
			r:SetWidth(width)
			self.rowY[q.id] = y
			if q.id == list.highlight then r.band:SetTexture(1, 0.82, 0, 0.18) else r.band:SetTexture(1, 1, 1, 0.04) end
			paintColumns(r.check, r.icon, columnsOf(q))

			local level = q.level and q.level > 0 and q.level or q.minLevel
			local color = GetQuestDifficultyColor and GetQuestDifficultyColor(level) or { r = 1, g = 0.82, b = 0 }
			r.name:SetText(string.format("|cff%02x%02x%02x[%d]|r %s", color.r * 255, color.g * 255, color.b * 255, level or 0, q.name) .. flagText(q))
			r.name:SetTextColor(nameColor(q))
			r.pay:SetText(payText(q))
			placeMarks(r, q, width - TEXT_X - J.TextWidth(r.pay:GetText()) - 16)
			local status, statusColor = statusOf(q, list.view)
			r.status:SetText(status)
			r.status:SetTextColor(statusColor[1], statusColor[2], statusColor[3])
			local room = math.max(80, width - TEXT_X - J.TextWidth(status) - 16)
			local more = J.FitLines(r.giver, giverText(q), room, 3, 12, GameFontHighlightSmall) - 12 -- a long line goes on under itself, and moves the rest down
			r.giver:SetWidth(room)

			local top = 42 + more
			if not inGroup and q.start and (q.step or 0) > 0 then
				r.chain.text:SetText(chainText(q))
				r.chain.pin = q.start.giverKind ~= "I" and q.start.giver ~= "" and J.Has(J.HELLO_MAP_PINS)
				r.chain:ClearAllPoints()
				r.chain:SetPoint("TOPLEFT", r, "TOPLEFT", TEXT_X, -38 - more)
				r.chain:SetWidth(width - TEXT_X - 12)
				r.chain:Show()
				top = 54 + more
			else
				r.chain:Hide()
			end
			local h = placeRewards(r, q, width, top, lazyItems)
			r:SetHeight(h + 4)
			return h + 8
		end

		local function placeCrumb(cr, x, width)
			local st = STATE[cr.state] or STATE[Q.LOCKED]
			local b = crumbRows:Get()
			b.crumb = cr
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", c, "TOPLEFT", x, -y)
			b:SetWidth(width)
			paintColumns(b.check, b.icon, crumbColumns(cr))
			b.name:SetText(cr.name .. " |cff9d9d9d(Breadcrumb, optional)|r")
			b.name:SetWidth(width - TEXT_X - 134)
			b.giver:SetText(cr.giverKind == "I" and ("Starts from " .. cr.giver) or (cr.giver ~= "" and (cr.giver .. (cr.where ~= "" and ("  -  " .. cr.where) or "")) or ""))
			b.giver:SetWidth(width - TEXT_X - 14)
			b.status:SetText(st.text)
			b.status:SetTextColor(st.color[1], st.color[2], st.color[3])
			self.rowY[cr.id] = self.rowY[cr.id] or y
			return 34
		end

		local function placeGroup(item)
			local first = item.quests[1]
			local members = {}
			for _, m in ipairs(item.crumbs) do table.insert(members, m) end
			for _, m in ipairs(item.quests) do table.insert(members, m) end
			local open = groupOpen(item.group)
			local low, high
			for _, m in ipairs(members) do
				if not m.crumb then
					local level = m.level and m.level > 0 and m.level or m.minLevel or 0
					if level > 0 then
						low = math.min(low or level, level)
						high = math.max(high or level, level)
					end
				end
			end
			local g = groupRows:Get()
			g.key, g.open = item.group, open
			g:ClearAllPoints()
			g:SetPoint("TOPLEFT", c, "TOPLEFT", 0, -y)
			g:SetWidth(full)
			J.SetCaret(g.toggle, open)
			paintColumns(g.check, g.icon, chainColumns(item))
			local levels = low and (low == high and (" [" .. low .. "]") or (" [" .. low .. "-" .. high .. "]")) or ""
			g.name:SetText((first.chainName or first.name) .. "|cff9d9d9d" .. levels .. "|r")
			placeMarks(g, chainLimit(item, self.all) or {}, full - 179, GROUP_X)
			local text = item.countDone .. "/" .. item.countTotal .. " done"
			g.count:SetText(item.done >= item.total and ("|cff40ff40" .. text .. "|r") or text)
			-- where the chain starts, when its first quest isn't in this group
			local startHere = false
			for _, m in ipairs(item.quests) do
				if first.start and m.id == first.start.id then startHere = true end
			end
			local h = 26
			if first.start and not startHere then
				g.start:SetText(chainText(first))
				g.start:SetWidth(full - 60)
				g.start:Show()
				h = 40
			else
				g.start:Hide()
			end
			g:SetHeight(h)
			y = y + h + 4
			if open then
				for _, m in ipairs(members) do
					if m.crumb then
						y = y + placeCrumb(m.crumb, 16, full - 16)
					else
						y = y + placeQuest(m, 16, full - 16, true)
					end
				end
			end
		end

		for _, item in ipairs(buildItems(self.quests, self.all)) do
			if item.quest then
				y = y + placeQuest(item.quest, 0, full, false)
			else
				placeGroup(item)
			end
		end
		scroll:SetContentHeight(y)
	end

	return list
end

-----------------------------------------
-- the instance page's Quests tab: the instance's quests, or the picked boss's

local pane = CreateFrame("Frame")

local filterCheck = J.CreateCheck(pane, "Hide quests I've done")
filterCheck:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, 2)
filterCheck:SetScript("OnClick", function (self)
	JournalCharDB.hideDoneQuests = self:GetChecked() and true or nil
	pane:Refresh(J.ctx)
end)

local countText = pane:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
countText:SetPoint("TOPRIGHT", pane, "TOPRIGHT", -4, -6)
countText:SetJustifyH("RIGHT")

local list = J.CreateQuestList(pane)
list.scroll:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, -28)
list.scroll:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", -22, 0)

local empty = pane:CreateFontString(nil, "OVERLAY", "GameFontDisable")
empty:SetPoint("TOP", pane, "TOP", 0, -80)
empty:SetWidth(320)

local serial = 0

-- What the pane lists for what is picked: the quests of the instance on the tier's tab, or those about its boss (Tofu: the server says which, src/JournalIndex.cpp, QuestBosses). done(list), or done(nil) when they couldn't be loaded. For the page too, which has no Quests tab without any.
function J.LoadQuestsAbout(inst, tier, boss, done)
	J.LoadQuests(inst, function (quests)
		quests = J.QuestsForTier(inst, tier, quests)
		if not quests or not boss then done(quests) return end
		local list = {}
		for _, q in ipairs(quests) do if q.bosses and q.bosses[boss.key] then table.insert(list, q) end end
		done(list)
	end)
end

function pane:Refresh(ctx)
	serial = serial + 1
	local mine = serial
	filterCheck:SetChecked(JournalCharDB.hideDoneQuests and true or false)
	local about = ctx.inst.id .. ":" .. (ctx.boss and ctx.boss.key or "")
	if pane.about ~= about then
		pane.about = about
		list:Reset()
	end
	local function show(quests)
		if mine ~= serial then return end
		local shown, done = {}, 0
		for _, q in ipairs(quests or {}) do
			-- Tofu: a repeatable done before counts as done, as in the Quests tab's heading counts.
			if q.state == Q.DONE or doneBefore(q) then done = done + 1 end
			if not (JournalCharDB.hideDoneQuests and q.state == Q.DONE) then table.insert(shown, q) end
		end
		list:Render(shown, quests)
		countText:SetText(quests and (#quests .. " quests, " .. done .. " done") or "")
		if not quests then
			empty:SetText("The quests couldn't be loaded.")
			empty:Show()
		elseif #shown == 0 then
			empty:SetText(#quests == 0 and (ctx.boss and "No quest asks for this boss." or "No quests for this instance.") or "You've done every quest here.")
			empty:Show()
		else
			empty:Hide()
		end
	end
	J.LoadQuestsAbout(ctx.inst, J.view.tier, ctx.boss, show)
end

J.On("QUESTS_STALE", function () if pane:IsShown() and J.ctx then pane:Refresh(J.ctx) end end)

J.RegisterPane("quests", pane)

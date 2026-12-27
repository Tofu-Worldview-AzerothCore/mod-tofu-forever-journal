-- Tofu Worldview fork: the Challenges and Progression sub-tab of Accomplishments (key challenges; claude/cj/achievements.md): one board for mod-challenge-modes' challenges and the progression mode. Shared parts: TofuAccomplish.lua. Server prefix CHL (src/JournalTofuChallenges.cpp).
--
-- Left: a table, a row per class. Its columns are the challenges, Lord of Azeroth (every challenge on one character), and the expansions of progression, so each cell is one achievement: green with a check when done, yellow while in progress, else the level, count, or tier of the furthest character, X for one that died. Under it the classes done with the achievement for all of them, a row per faction in the view, and Making the Impossible Possible with, at its right, the achievements for doing that with every class.
-- Right: this character. While it may still choose (the server says so) each goal it does not hold has a check box; a click on its card ticks it, one on its icon opens its achievement, and Take asks once for all that are ticked (CHLT, one after another). The challenges stand together; Progression, which is none, stands under a violet divider in a card of its own. The hovers hold the short rules, the question of Take the full ones.
-- Everything else lights up under the mouse and opens its achievement.
-- Also here: the lists under the status buffs Oathbound and Oathkeeper (CHLB).
-- A challenge done on a paladin counts for the paladin's set only. Names, rules, rewards, and tier names are the server's, and the table takes as many challenges as it sends.

local J = Journal
local A = J.Accomplish

local KEY = "challenges"
local PROGRESSION = 10 -- mod-challenge-modes' index of Progression
local ICONS = "Interface\\Icons\\"

J.RegisterViews(KEY, { E = true, H = true, A = true })

local CLASSES = { { 1, "WARRIOR" }, { 2, "PALADIN" }, { 3, "HUNTER" }, { 4, "ROGUE" }, { 5, "PRIEST" }, { 6, "DEATHKNIGHT" }, { 7, "SHAMAN" }, { 8, "MAGE" }, { 9, "WARLOCK" }, { 11, "DRUID" } }
local CLASS_ART = "Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes"
local DEATH_KNIGHT = 6

-- The expansions of progression by the tier that ends each (claude/cj/achievements.md, Specs, A21).
local EXPANSIONS = { { name = "Classic", last = 7, goal = 6, icon = "Achievement_Zone_EasternKingdoms_01" }, { name = "Outland", last = 13, goal = 7, icon = "Achievement_Zone_Outland_01" }, { name = "Northrend", last = 18, goal = 8, icon = "Achievement_Zone_Northrend_01" } }

-- The achievements for a class: 60100 + 100 for the Horde + 11 x goal + the class's place in CLASSES; Exiled's 60300 + 11 for the Horde + the place (src/JournalTofuGoals.h). GOAL_OF: a challenge's goal by its index; a challenge without one opens its own achievement.
local GOAL_OF = { [0] = 0, [2] = 1, [3] = 2, [9] = 3, [6] = 4, [14] = 9 }
local LORD_GOAL, EXILED_GOAL = 5, 9
local ALL_CLASSES = 10 -- the place of the achievement for every class
local IMPOSSIBLE = 60299 -- Making the Impossible Possible
-- The same on many characters (src/JournalTofuFullRuns.cpp), in the order shown: with every class, with every class of a faction (team), and with every class of both.
local FULL_RUNS = { { id = 60590, of = 10 }, { id = 60591, of = 10, team = "A" }, { id = 60592, of = 10, team = "H" }, { id = 60593, of = 20 } }
local FIRST_RUNS, LAST_RUNS = 60590, 60593
local SO_IT_BEGINS = 60513 -- the first challenge taken
local FIRST_GOAL, LAST_GOAL, FIRST_EXILED = 60100, 60321, 60300

local COLORS = { done = { 0.25, 1, 0.25 }, active = { 1, 0.85, 0.3 }, dead = { 1, 0.4, 0.35 }, none = { 0.6, 0.57, 0.52 } }
-- The shade behind a cell or a card by state, as everywhere in the Journal: green done, yellow in progress; blue is a card ticked but not taken yet.
local CELL_SHADES = { done = { 0.1, 0.5, 0.16, 0.8 }, active = { 1, 0.82, 0, 0.2 } }
local CARD_SHADES = { done = { 0.25, 0.8, 0.25, 0.2 }, active = { 1, 0.82, 0, 0.16 }, ticked = { 0.4, 0.6, 1, 0.25 } }
local TEAM_COLOR = { H = "|cffff5555", A = "|cff6699ff" }

local function has(mask, index) return bit.band(mask or 0, 2 ^ index) ~= 0 end

-----------------------------------------
-- data

local function loadChallenges(done)
	J.Request("CHL", nil, function (result)
		if not result then done(nil) return end
		local meta = result.meta
		local out = { on = tonumber(meta[2]) == 1, master = tonumber(meta[3]) or 0, masterGold = tonumber(meta[4]) or 0, canTake = (tonumber(meta[6]) or 0) >= 1, undecided = tonumber(meta[6]) == 2,
			list = {}, byIndex = {}, tiers = {}, characters = {} }
		for _, r in ipairs(result.rows) do
			local kind, index = r[1], tonumber(r[2]) or -1
			local c = out.byIndex[index]
			if kind == "C" then
				c = { index = index, endLevel = tonumber(r[3]) or 0, talents = tonumber(r[4]) or 0, gold = tonumber(r[5]) or 0, achievement = tonumber(r[6]) or 0,
					name = J.Unescape(tostring(r[8] or "-")), title = J.Unescape(tostring(r[9] or "-")), rules = "", short = {}, items = {}, codes = {} }
				out.byIndex[index] = c
				if index ~= PROGRESSION then table.insert(out.list, c) end
			elseif kind == "R" and c then
				c.rules = c.rules .. J.Unescape(tostring(r[3] or "-"))
			elseif kind == "B" and c then
				local n = tonumber(r[3]) or 1
				c.short[n] = c.short[n] or { kind = r[4], text = "" }
				c.short[n].text = c.short[n].text .. J.Unescape(tostring(r[5] or "-"))
			elseif kind == "I" and c then
				table.insert(c.items, { item = tonumber(r[3]) or 0, count = tonumber(r[4]) or 1 })
			elseif kind == "K" and c then
				table.insert(c.codes, J.Unescape(tostring(r[3] or "-")))
			elseif kind == "T" then
				table.insert(out.tiers, { tier = index, name = J.Unescape(tostring(r[3] or "-")), next = J.Unescape(tostring(r[4] or "-")) })
			elseif kind == "S" then
				table.insert(out.characters, { guid = index, name = J.Unescape(tostring(r[3] or "-")), team = tonumber(r[4]) == 1 and "H" or "A", class = tonumber(r[5]) or 0, level = tonumber(r[6]) or 0,
					active = tonumber(r[7]) or 0, completed = tonumber(r[8]) or 0, dead = tonumber(r[9]) == 1, master = tonumber(r[10]) == 1, tier = tonumber(r[11]) or -1 })
			end
		end
		out.lastTier = out.tiers[#out.tiers] and out.tiers[#out.tiers].tier or 18
		done(out)
	end)
end

-- Who has each challenge's own achievement, and when; asked for the challenges somebody can have. A character on progression has it from the challenge's last level on, while the challenge itself runs until the final raid. done() after every answer.
local function loadEarned(data, done)
	for _, c in ipairs(data.list) do
		local possible = false
		for _, who in ipairs(data.characters) do possible = possible or has(who.completed, c.index) or has(who.active, c.index) and c.endLevel > 0 and who.level >= c.endLevel end
		if possible and c.achievement > 0 then
			J.Account.Who("A", c.achievement, function (list)
				c.earned = {}
				for _, w in ipairs(list or {}) do c.earned[w.guid] = w.date or 0 end
				done()
			end)
		end
	end
end

local function finished(who, c) return has(who.completed, c.index) or c.earned and c.earned[who.guid] ~= nil or false end

local function countFinished(data, who)
	local n = 0
	for _, c in ipairs(data.list) do if finished(who, c) then n = n + 1 end end
	return n
end

-- The table's columns: { name, goal (its number in src/JournalTofuGoals.h), and one of c (a challenge), lord, or last and from (an expansion: the tiers after from up to last) }.
local function columnsOf(data)
	local out = {}
	for _, c in ipairs(data.list) do table.insert(out, { name = c.name, goal = GOAL_OF[c.index], c = c }) end
	if #data.list > 0 then table.insert(out, { name = "Lord of Azeroth", goal = LORD_GOAL, lord = true }) end
	if data.byIndex[PROGRESSION] then
		local from = 0
		for _, e in ipairs(EXPANSIONS) do
			table.insert(out, { name = e.name, goal = e.goal, last = e.last, from = from, icon = e.icon })
			from = e.last
		end
	end
	return out
end

-- Death knights start progression past Classic, so there is nothing for them to earn there.
local function applies(col, class) return not (class == DEATH_KNIGHT and col.last and col.from == 0) end

-- One character at one column: nil when it isn't at it, else { who, state, rank, date, short (the cell's text) }.
local function standingOf(data, who, col)
	local state, rank, short, date
	if col.c then
		if finished(who, col.c) then
			local earned = col.c.earned and col.c.earned[who.guid] or 0
			state, rank, date = "done", 0, earned > 0 and earned or nil
		elseif has(who.active, col.c.index) then
			state, rank, short = who.dead and "dead" or "active", who.level, tostring(who.level)
		end
	elseif col.lord then
		local n = countFinished(data, who)
		if who.master or n == #data.list then
			state, rank = "done", 0
		elseif n > 0 then
			state, rank, short = "active", n, n .. "/" .. #data.list
		end
	elseif who.tier >= col.last then
		state, rank = "done", 0
	elseif who.tier >= col.from then
		state, rank, short = who.dead and "dead" or "active", who.tier, "T" .. who.tier
	end
	if not state then return nil end
	return { who = who, state = state, rank = rank + (state == "done" and 2000 or state == "active" and 1000 or 0), date = date, short = short }
end

-- Everyone of a class in a view who is at a column or finished it, the furthest first. On a tie the earlier date, one without a date after those with one, then the name.
local function standings(data, view, class, col)
	local out = {}
	if not applies(col, class) then return out end
	for _, who in ipairs(data.characters) do
		if who.class == class and (view == "E" or who.team == view) then
			local s = standingOf(data, who, col)
			if s then table.insert(out, s) end
		end
	end
	table.sort(out, function (a, b)
		if a.rank ~= b.rank then return a.rank > b.rank end
		if a.date ~= b.date then return (a.date or math.huge) < (b.date or math.huge) end
		return a.who.name < b.who.name
	end)
	return out
end

-- How many classes a faction finished a column on, and how many there are.
local function classesDone(data, team, col)
	local done, of = 0, 0
	for _, c in ipairs(CLASSES) do
		if applies(col, c[1]) then
			of = of + 1
			local top = standings(data, team, c[1], col)[1]
			if top and top.state == "done" then done = done + 1 end
		end
	end
	return done, of
end

-- The tier a number stands for; one the server has no name for is the one below it.
local function tierAt(data, number)
	local out
	for _, t in ipairs(data.tiers) do if t.tier <= number then out = t end end
	return out
end

-- The achievement of a goal at a place (a class's in CLASSES, or ALL_CLASSES) for a faction, or nil when the server has none.
local function achievementAt(goal, place, team)
	if not goal then return nil end
	local id = goal == EXILED_GOAL and FIRST_EXILED + (team == "H" and 11 or 0) + place or FIRST_GOAL + (team == "H" and 100 or 0) + 11 * goal + place
	return A.byId and A.byId[id] and id or nil
end

local function achievementOf(col, class, team)
	for slot, c in ipairs(CLASSES) do
		if c[1] == class and applies(col, class) then
			local own = col.c and col.c.achievement or 0
			return achievementAt(col.goal, slot - 1, team) or (own > 0 and own or nil)
		end
	end
end

local function opener(id)
	return id and function () Journal.OpenAchievement(id) end or nil
end

-----------------------------------------
-- the sub-tab's label: every achievement of Challenges and Progression in the view, those for all classes included

local function report()
	local list = {}
	for _, e in ipairs(A.entries or {}) do if e.id >= FIRST_GOAL and e.id <= LAST_GOAL or e.id == SO_IT_BEGINS or e.id >= FIRST_RUNS and e.id <= LAST_RUNS then table.insert(list, e) end end
	A.ReportList(KEY, list, J.ViewFor(KEY), "Achievements for challenges and progression: each class has its own, and so has each faction.")
end

J.ProvideProgress(KEY, function ()
	if A.entries then report() else A.Load(function (ok) if ok then report() end end) end
end)

-----------------------------------------
-- hovers

local OPENS = "Click to open its achievement."

local function whoText(s)
	return (TEAM_COLOR[s.who.team] or "") .. s.who.name .. "|r"
end

local function stateText(s)
	if s.state == "done" then return "Completed" .. (s.date and (" " .. J.FormatDate(s.date)) or "") end
	if s.state == "dead" then return "Died at level " .. s.who.level end
	if s.short:find("/") then return s.short:gsub("/", " / ") .. " challenges" end
	return "Level " .. s.who.level .. (s.short:find("^T") and (", tier " .. s.who.tier) or "")
end

local function addStandings(tip, list)
	tip:AddLine(" ")
	if #list == 0 then tip:AddLine("None of your characters is on it.", 0.7, 0.7, 0.7) end
	for _, s in ipairs(list) do
		local c = COLORS[s.state]
		tip:AddDoubleLine(whoText(s), (stateText(s)), 1, 1, 1, c[1], c[2], c[3])
	end
end

local function titleLine(title) return "Title: " .. (title:gsub("%%s", (UnitName("player")))) end

-- What a challenge itself pays, as lines.
local function challengeRewards(c)
	local out = {}
	if c.talents > 0 then table.insert(out, "+" .. c.talents .. " talent point" .. (c.talents == 1 and "" or "s")) end
	if c.title ~= "" then table.insert(out, titleLine(c.title)) end
	if c.gold > 0 then table.insert(out, J.Money(c.gold)) end
	for _, it in ipairs(c.items) do table.insert(out, A.ExtrasText({ it })) end
	for _, code in ipairs(c.codes) do table.insert(out, "Redemption code: " .. code) end
	return out
end

-- The same in one short line, for a row.
local function shortRewards(c)
	local out = {}
	if c.talents > 0 then table.insert(out, "+" .. c.talents .. (c.talents == 1 and " talent" or " talents")) end
	if c.title ~= "" then table.insert(out, (c.title:gsub("%%s[,%s]*", ""))) end
	if c.gold > 0 then table.insert(out, J.Money(c.gold)) end
	for _, it in ipairs(c.items) do table.insert(out, A.ExtrasText({ it })) end
	for _, code in ipairs(c.codes) do table.insert(out, code) end
	return table.concat(out, ", ")
end

-- What an achievement pays, as lines added to out.
local function achievementRewards(id, out)
	out = out or {}
	if not id then return out end
	local reward = A.RewardOf(id)
	if reward then
		if reward.title then table.insert(out, titleLine(reward.title)) end
		if reward.item then table.insert(out, reward.itemName) end
		for _, x in ipairs(reward.extras or {}) do table.insert(out, A.ExtrasText({ x })) end
		if reward.buff then table.insert(out, "Permanent buff: " .. reward.buffName) end
	end
	local points = A.Info(id).points
	if points > 0 then table.insert(out, points .. " achievement points") end
	return out
end

local function addRewards(tip, heading, lines)
	if #lines == 0 then return end
	tip:AddLine(" ")
	tip:AddLine(heading, 1, 0.82, 0)
	for _, line in ipairs(lines) do tip:AddLine(line, 1, 1, 1, true) end
end

local function atLevel(c) return "Rewards" .. (c.endLevel > 0 and (" at level " .. c.endLevel) or "") end

-- What a column asks for and pays a class.
local function addColumn(tip, data, col, class, team)
	local id = achievementOf(col, class, team)
	if col.c then
		A.ChallengeCards.Body(tip, data, col.c, class, team)
	elseif col.lord then
		tip:AddLine("Finish all " .. #data.list .. " challenges on one character.", 1, 1, 1, true)
		local lines = achievementRewards(id ~= data.master and id or nil)
		if data.masterGold > 0 then table.insert(lines, J.Money(data.masterGold)) end
		addRewards(tip, "Rewards", data.master > 0 and achievementRewards(data.master, lines) or lines)
	else
		tip:AddLine("Finish " .. col.name .. " in Progression, tier " .. col.last .. ".", 1, 1, 1, true)
		A.ChallengeCards.Rules(tip, data.byIndex[PROGRESSION])
		addRewards(tip, "Rewards", achievementRewards(id))
	end
	return id
end

-- The raid tiers of an expansion, those a character has done with a check.
local function addTiers(tip, data, col, tier)
	tip:AddLine(" ")
	tip:AddLine("Raid tiers", 1, 0.82, 0)
	for _, t in ipairs(data.tiers) do
		if t.tier > col.from and t.tier <= col.last then
			local c = COLORS[t.tier <= tier and "done" or "none"]
			tip:AddLine(t.tier .. ". " .. t.name, c[1], c[2], c[3], true)
		end
	end
end

-----------------------------------------
-- taking a challenge

-- Takes the challenges one after another and stops at the first refusal, which it shows. done(taken) with the ones taken, by index.
local function takeAll(list, done)
	local taken = {}
	local function nextOne(i)
		local c = list[i]
		if not c then done(taken) return end
		J.Request("CHLT", { c.index }, function (result)
			if result and tostring(result.meta[1] or "") == "ok" then
				taken[c.index] = true
				nextOne(i + 1)
				return
			end
			local reason = result and J.Unescape(tostring(result.meta[2] or "-")) or ""
			UIErrorsFrame:AddMessage(c.name .. ": " .. (reason ~= "" and reason or "it couldn't be taken. Try again in a moment."), 1, 0.1, 0.1)
			done(taken)
		end)
	end
	nextOne(1)
end

-- A box over the whole page that keeps clicks from it: cover.box.
local function createCover(host, width, height)
	local cover = CreateFrame("Frame", nil, host)
	cover:SetAllPoints(host)
	cover:SetFrameLevel(host:GetFrameLevel() + 30)
	cover:EnableMouse(true)
	cover:EnableMouseWheel(true)
	cover:SetScript("OnMouseWheel", function () end)
	local dim = cover:CreateTexture(nil, "BACKGROUND")
	dim:SetAllPoints(cover)
	dim:SetTexture(0, 0, 0, 0.65)
	local box = CreateFrame("Frame", nil, cover)
	box:SetSize(width, height)
	box:SetPoint("CENTER", cover, "CENTER", 0, 0)
	box:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background", edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", tile = true, tileSize = 32, edgeSize = 32, insets = { left = 11, right = 12, top = 12, bottom = 11 } })
	cover.box = box
	return cover
end

-- The question before that, over the whole page: every ticked challenge with its full rules and rewards, in a list that scrolls. ask:Open(list, rewardsOf, accept, final); final: it is a new character's one answer.
local function createQuestion(host)
	local cover = createCover(host, 520, 430)
	local box = cover.box
	local title = box:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	title:SetPoint("TOP", box, "TOP", 0, -22)
	local area = J.CreateScrollArea(box)
	area:SetPoint("TOPLEFT", box, "TOPLEFT", 24, -48)
	area:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -44, 84)
	local text = area.content:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	text:SetPoint("TOPLEFT", area.content, "TOPLEFT", 0, 0)
	text:SetWidth(440)
	text:SetJustifyH("LEFT")
	local warning = box:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	warning:SetPoint("BOTTOM", box, "BOTTOM", 0, 56)
	warning:SetWidth(460)
	local accept = J.CreateButton(box, ACCEPT or "Accept", 120, 24)
	accept:SetPoint("BOTTOMRIGHT", box, "BOTTOM", -6, 22)
	local cancel = J.CreateButton(box, CANCEL or "Cancel", 120, 24)
	cancel:SetPoint("BOTTOMLEFT", box, "BOTTOM", 6, 22)
	cancel:SetScript("OnClick", function () cover:Hide() end)
	accept:SetScript("OnClick", function ()
		cover:Hide()
		cover.accepted()
	end)
	cover.text, cover.accept, cover.cancel = text, accept, cancel
	function cover:Open(list, rewardsOf, onAccept, final)
		local parts = {}
		for _, c in ipairs(list) do
			local rewards = rewardsOf(c)
			table.insert(parts, "|cffffd200" .. c.name .. "|r\n" .. c.rules .. (#rewards > 0 and ("\n|cffffd200" .. atLevel(c) .. ":|r " .. table.concat(rewards, ", ")) or ""))
		end
		title:SetText(#list == 1 and "Take this challenge?" or ("Take these " .. #list .. " challenges?"))
		text:SetText(table.concat(parts, "\n\n"))
		warning:SetText(UnitName("player") .. (#list == 1 and " takes it" or " takes them") .. " for good. This cannot be undone." .. (final and " What you leave out can't be taken later." or ""))
		self.accepted = onAccept
		self:Show()
		area:SetContentHeight((text:GetStringHeight() or 0) + 8)
		area:ScrollToTop()
	end
	cover:Hide()
	return cover
end

-----------------------------------------
-- the status buffs with a list (mod-challenge-modes, ChallengeStatusBuff): under its own text, Oathbound's tooltip gets what that character is on, Oathkeeper's the challenges it finished, on anyone's buff bar or target frame. The client can't fill a buff's text from the server by itself.

local LISTED_BUFFS = { [900080] = true, [900084] = true }
local STATUS_FRESH = 15 -- seconds an answer is used
local statusOf, shownBuff = {}, nil

local function addStatusLines(tip, unit, index, filter)
	local spell = select(11, UnitAura(unit, index, filter))
	if not spell or not LISTED_BUFFS[spell] then return end
	local id = UnitGUID(unit)
	local guid = id and tonumber(id:sub(-8), 16)
	if not guid then return end
	local key = guid .. ":" .. spell
	shownBuff = { tip = tip, owner = tip:GetOwner(), unit = unit, index = index, filter = filter, key = key }
	local known = statusOf[key]
	if known and known.lines and #known.lines > 0 then
		tip:AddLine(" ") -- a blank line between the buff's text and its list
		for _, line in ipairs(known.lines) do tip:AddLine(line, 1, 1, 1) end
		tip:Show()
	end
	if known and GetTime() - known.at < STATUS_FRESH then return end
	statusOf[key] = { at = GetTime(), lines = known and known.lines }
	J.Request("CHLB", { guid, spell }, function (result)
		if not result then return end
		local lines = {}
		for _, r in ipairs(result.rows) do table.insert(lines, J.Unescape(tostring(r[2] or "-"))) end
		statusOf[key] = { at = GetTime(), lines = lines }
		local s = shownBuff
		if s and s.key == key and s.tip:IsShown() and s.owner and s.tip:IsOwned(s.owner) then s.tip:SetUnitAura(s.unit, s.index, s.filter) end
	end)
end

if hooksecurefunc then
	hooksecurefunc(GameTooltip, "SetUnitAura", addStatusLines)
	hooksecurefunc(GameTooltip, "SetUnitBuff", function (tip, unit, index, filter) addStatusLines(tip, unit, index, filter and ("HELPFUL|" .. filter) or "HELPFUL") end)
	GameTooltip:HookScript("OnTooltipCleared", function () shownBuff = nil end)
end

-----------------------------------------
-- the page

local CHECK = "Interface\\RaidFrame\\ReadyCheck-Ready"
local LEFT, NAME_WIDTH, LORD_WIDTH, TIER_WIDTH, HEAD = 528, 126, 42, 42, 44
local TOTAL_HEIGHT, STRIP_HEIGHT, FOOT = 48, 40, 48
local TEAM_NAME = { H = "Horde", A = "Alliance" }

-- The rules' first sentence; the hover has them all.
local function firstSentence(text)
	return text:match("^(.-%.)%s") or text
end

local function challengeIcon(c)
	return c.achievement > 0 and A.Info(c.achievement).icon or ICONS .. "INV_Misc_QuestionMark"
end

-- A button that lights up under the mouse, runs self.click, and shows self.tip(tooltip). Its look is the caller's.
local function createSpot(parent)
	local b = CreateFrame("Button", nil, parent)
	local hl = b:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints(b)
	hl:SetTexture(1, 0.82, 0, 0.25)
	b:SetScript("OnClick", function (self) if self.click then self.click() end end)
	J.SetTooltip(b, function (tip, self) if self.tip then self.tip(tip) end end)
	return b
end

local function addIcon(b, size)
	local t = b:CreateTexture(nil, "ARTWORK")
	t:SetSize(size, size)
	t:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	return t
end

local function shade(t, c)
	J.SetShown(t, c ~= nil)
	if c then t:SetTexture(c[1], c[2], c[3], c[4]) end
end

local function setIcon(t, file, lit)
	t:SetTexture(file)
	t:SetDesaturated(not lit)
	local v = lit and 1 or 0.6
	t:SetVertexColor(v, v, v)
end

-----------------------------------------
-- the full run on many characters: the icons at the right of the strip. In A.FullRuns, because the client allows a function 60 upvalues and build is at that.

local Runs = {}
A.FullRuns = Runs

-- Who has a full run (60299), into data.runs by guid.
function Runs.Load(data, done)
	J.Account.Who("A", IMPOSSIBLE, function (list)
		data.runs = {}
		for _, w in ipairs(list or {}) do data.runs[w.guid] = true end
		done()
	end)
end

-- How many of a FULL_RUNS entry's classes (and factions) have a full run. data.runs is who has 60299 (Runs.Load).
local function runsDone(data, run)
	local seen, n = {}, 0
	for _, c in ipairs(data.characters) do
		if data.runs and data.runs[c.guid] and (not run.team or c.team == run.team) then
			local key = run.of == 20 and c.team .. c.class or c.class
			if not seen[key] then seen[key], n = true, n + 1 end
		end
	end
	return n
end

local function createRunIcon(strip)
	local b = createSpot(strip)
	b:SetSize(30, 30)
	b.frame = b:CreateTexture(nil, "BORDER")
	b.frame:SetSize(28, 28)
	b.frame:SetPoint("CENTER", b, "CENTER", 0, 0)
	b.icon = addIcon(b, 24)
	b.icon:SetPoint("CENTER", b, "CENTER", 0, 0)
	return b
end

function Runs.Draw(strip, data, view)
	strip.runs = strip.runs or J.CreatePool(function () return createRunIcon(strip) end)
	strip.runs:Reset()
	local shown = {}
	for _, run in ipairs(FULL_RUNS) do
		if A.byId[run.id] and (not run.team or view == "E" or view == run.team) then table.insert(shown, run) end
	end
	for i, run in ipairs(shown) do
		local b = strip.runs:Get()
		b:ClearAllPoints()
		b:SetPoint("RIGHT", strip, "RIGHT", -6 - (#shown - i) * 34, 0)
		local won = J.DoneIn(A.byId[run.id], run.team or view)
		-- The client has neither name nor icon for the other faction's: the name comes from the server, the icon is this character's own faction's.
		local own = run.team and run.team ~= J.OwnFaction() and (run.team == "A" and 60592 or 60591) or run.id
		setIcon(b.icon, A.Info(own).icon, won)
		if won then b.frame:SetTexture(1, 0.82, 0, 1) else b.frame:SetTexture(0.35, 0.3, 0.2, 1) end
		b.click = opener(run.id)
		b.tip = function (tip)
			local done = runsDone(data, run)
			local c = COLORS[won and "done" or done > 0 and "active" or "none"]
			tip:AddLine(A.Info(run.id).name, 1, 0.82, 0)
			tip:AddLine("Earn " .. A.Info(IMPOSSIBLE).name .. " with every class" .. (run.team and " on " .. TEAM_NAME[run.team] .. " characters" or run.of == 20 and " in the Alliance and every class in the Horde, on twenty characters at once" or ", whatever the faction") .. ".", 1, 1, 1, true)
			tip:AddLine(" ")
			tip:AddLine(won and "Completed" or (done .. " / " .. run.of .. (run.of == 20 and " characters" or " classes")), c[1], c[2], c[3])
			tip:AddLine(A.SHARED_NOTE, A.SHARED_COLOR[1], A.SHARED_COLOR[2], A.SHARED_COLOR[3], true)
			addRewards(tip, "Rewards", achievementRewards(run.id))
			tip:AddLine(OPENS, 0.4, 1, 0.4)
		end
	end
end

-- Asks for the names of the pets in the letters, so that the first hover has them.
function Runs.Ask()
	for _, run in ipairs(FULL_RUNS) do
		local reward = A.RewardOf(run.id)
		if reward and reward.extras then A.ExtrasText(reward.extras) end
	end
end

-----------------------------------------
-- a goal in short, and this character's choices: the page's right side. In A.ChallengeCards, because the client allows a function 60 upvalues and build is near that.

local Cards = {}
A.ChallengeCards = Cards

local WAYFARER, POCKET_PORTAL = 6, 900000
local RULE_COLORS = { W = { 1, 1, 1 }, R = { 1, 0.38, 0.33 }, G = { 0.62, 0.62, 0.62 } }
local VIOLET = { 0.64, 0.42, 0.95 }
local PATH_LINE = "Not a challenge: a different path through the whole game."
-- Words of the short rules in the color of the item quality they name.
local WORDS = { { "uncommon%-quality", "1eff00" }, { "rare%-quality", "0070dd" }, { "Heirlooms", "e6cc80" }, { "Pocket Portal", "e6cc80" } }

local function bullet(tip, text, c) tip:AddLine("\226\128\162 " .. text, c[1], c[2], c[3], true) end

-- The Pocket Portal's own tooltip beside Wayfarer's, as gear comparison does: the client can't hover inside a tooltip.
local portal
local function showPortal(tip)
	if not GetItemInfo(POCKET_PORTAL) then J.QueryItem(POCKET_PORTAL) return end
	if not portal then
		portal = CreateFrame("GameTooltip", "JournalPocketPortalTooltip", UIParent, "GameTooltipTemplate")
		tip:HookScript("OnHide", function () portal:Hide() end)
		tip:HookScript("OnTooltipCleared", function () portal:Hide() end)
	end
	portal:SetOwner(tip, "ANCHOR_NONE")
	portal:ClearAllPoints()
	portal:SetPoint("TOPLEFT", tip, "TOPRIGHT", 0, 0)
	portal:SetHyperlink("item:" .. POCKET_PORTAL)
	portal:Show()
	-- Its place is known once both are laid out.
	J.After(0, function ()
		if not portal:IsShown() or (portal:GetRight() or 0) <= (UIParent:GetRight() or 0) then return end
		portal:ClearAllPoints()
		portal:SetPoint("TOPRIGHT", tip, "TOPLEFT", 0, 0)
	end)
end

-- The short rules, or the full text of a server without them.
function Cards.Rules(tip, c)
	tip:AddLine(" ")
	tip:AddLine("Rules & Restrictions", 1, 0.82, 0)
	if #c.short == 0 then tip:AddLine(c.rules, 1, 1, 1, true) end
	for _, rule in ipairs(c.short) do
		local text = rule.text
		for _, w in ipairs(WORDS) do text = text:gsub(w[1], "|cff" .. w[2] .. "%0|r") end
		if c.index == WAYFARER then text = text:gsub("|cffe6cc80Pocket Portal", "|T" .. J.ItemIcon(POCKET_PORTAL) .. ":14|t %0") end
		bullet(tip, text, RULE_COLORS[rule.kind] or RULE_COLORS.W)
	end
	if c.index == WAYFARER then showPortal(tip) end
end

-- What an achievement gives besides points: its title into titles, its items into items. Returns its points.
local function paid(id, titles, items)
	if not id then return 0 end
	local reward = A.RewardOf(id)
	if reward then
		if reward.title then table.insert(titles, reward.title) end
		if reward.item then table.insert(items, reward.itemName) end
		for _, x in ipairs(reward.extras or {}) do table.insert(items, A.ExtrasText({ x })) end
	end
	return A.Info(id).points
end

local function shortTitle(title) return 'title "' .. (title:gsub("%%s[,%s]*", "")) .. '"' end

-- What a class of a faction gets for a goal, as a few lines: a challenge's own rewards and its class's achievement, or progression's by expansion.
function Cards.Rewards(data, c, class, team)
	local out = {}
	local points, buff = 0, "Oathkeeper"
	if c.index == PROGRESSION then
		buff = "Witness of the Ages"
		for _, col in ipairs(columnsOf(data)) do
			if col.last and applies(col, class) then
				local titles, items = {}, {}
				points = points + paid(achievementOf(col, class, team), titles, items)
				for _, title in ipairs(titles) do table.insert(items, shortTitle(title)) end
				if #items > 0 then table.insert(out, col.name .. ": " .. table.concat(items, ", ")) end
			end
		end
		if c.gold > 0 then table.insert(out, J.Money(c.gold)) end
	else
		local titles, items, first = { c.title ~= "" and c.title or nil }, {}, {}
		local id
		for _, col in ipairs(columnsOf(data)) do if col.c == c then id = achievementOf(col, class, team) end end
		if c.achievement > 0 then points = A.Info(c.achievement).points end
		for _, it in ipairs(c.items) do table.insert(items, A.ExtrasText({ it })) end
		for _, code in ipairs(c.codes) do table.insert(items, "Redemption code: " .. code) end
		if id and id ~= c.achievement then points = points + paid(id, titles, items) end
		if c.talents > 0 then table.insert(first, "+" .. c.talents .. " talent point" .. (c.talents == 1 and "" or "s")) end
		for _, title in ipairs(titles) do table.insert(first, shortTitle(title)) end
		if c.gold > 0 then table.insert(first, J.Money(c.gold)) end
		if #first > 0 then table.insert(out, table.concat(first, ", ")) end
		if #items > 0 then table.insert(out, table.concat(items, ", ")) end
	end
	table.insert(out, buff .. " buff" .. (points > 0 and (", " .. points .. " achievement points") or ""))
	return out
end

-- The rules and rewards of a goal, under its name.
function Cards.Body(tip, data, c, class, team)
	Cards.Rules(tip, c)
	tip:AddLine(" ")
	tip:AddLine("Rewards", 1, 0.82, 0)
	for _, line in ipairs(Cards.Rewards(data, c, class, team)) do bullet(tip, line, RULE_COLORS.W) end
end

-- A card: its box to tick it, its icon that opens its achievement, and its lines.
local function createCard(right, ctx, iconSize)
	local b = createSpot(right)
	b.back = b:CreateTexture(nil, "BACKGROUND")
	b.back:SetPoint("TOPLEFT", b, "TOPLEFT", 0, -1)
	b.back:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
	b.box = J.CreateCheck(b, "")
	b.box:SetPoint("LEFT", b, "LEFT", 2, 0)
	function b:SetTicked(on)
		ctx.ticked[self.pick.index] = on or nil
		self.box:SetChecked(on)
		shade(self.back, CARD_SHADES[on and "ticked" or self.state])
		ctx.changed()
	end
	b.box:SetScript("OnClick", function (self) b:SetTicked(self:GetChecked() and true or false) end)
	-- The box has the card's hover, so its rules show there too.
	J.SetTooltip(b.box, function (tip) b.tip(tip) end)
	b.open = createSpot(b)
	b.open:SetSize(iconSize + 6, iconSize + 6)
	b.open:SetPoint("LEFT", b, "LEFT", 27, 0)
	b.icon = addIcon(b.open, iconSize)
	b.icon:SetPoint("CENTER", b.open, "CENTER", 0, 0)
	b.status = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	b.name = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	b.text:SetPoint("TOPLEFT", b.name, "BOTTOMLEFT", 0, -2)
	b.text:SetPoint("RIGHT", b, "RIGHT", -6, 0)
	b.text:SetHeight(12)
	b.text:SetJustifyH("LEFT")
	b.rewards = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	b.rewards:SetPoint("TOPLEFT", b.text, "BOTTOMLEFT", 0, -2)
	b.rewards:SetPoint("RIGHT", b, "RIGHT", -6, 0)
	b.rewards:SetHeight(12)
	b.rewards:SetJustifyH("LEFT")
	return b
end

-- Progression's card: a violet frame, a larger icon, and a bar of a segment for each tier, in a group for each expansion.
local function createPathCard(right, ctx)
	local b = createCard(right, ctx, 46)
	b.status:SetPoint("TOPRIGHT", b, "TOPRIGHT", -9, -9)
	b.name:SetPoint("TOPLEFT", b, "TOPLEFT", 84, -8)
	for _, side in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
		local t = b:CreateTexture(nil, "BORDER")
		t:SetTexture(VIOLET[1], VIOLET[2], VIOLET[3], 0.9)
		t:SetPoint(side[1], b, side[1], 0, 0)
		t:SetPoint(side[2], b, side[2], 0, 0)
		if side[1]:sub(1, 3) == side[2]:sub(1, 3) then t:SetHeight(2) else t:SetWidth(2) end
	end
	b.segments = J.CreatePool(function () return b:CreateTexture(nil, "ARTWORK") end)
	b.labels = J.CreatePool(function () return b:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall") end)
	-- tier: -1 for a character that is not on it.
	function b:SetTier(last, tier, width)
		self.segments:Reset()
		self.labels:Reset()
		local gap, groupGap = 2, 8
		local each = math.max(2, (width - 84 - 10 - groupGap * (#EXPANSIONS - 1) - gap * (last - #EXPANSIONS)) / last)
		local x, from = 84, 0
		for _, e in ipairs(EXPANSIONS) do
			local start = x
			for t = from + 1, e.last do
				local s = self.segments:Get()
				s:ClearAllPoints()
				s:SetPoint("BOTTOMLEFT", self, "BOTTOMLEFT", x, 19)
				s:SetSize(each, 9)
				s.done = t <= tier
				if s.done then s:SetTexture(VIOLET[1], VIOLET[2], VIOLET[3], 1) else s:SetTexture(0.25, 0.22, 0.3, 0.9) end
				x = x + each + gap
			end
			local label = self.labels:Get()
			label:ClearAllPoints()
			label:SetPoint("BOTTOMLEFT", self, "BOTTOMLEFT", start, 6)
			label:SetText(e.name)
			x, from = x - gap + groupGap, e.last
		end
	end
	return b
end

local TITLE, DIVIDER, PATH_HEIGHT = 24, 44, 92

-- Cards.Create(right, ctx) once, then Draw(data, me). ctx: ticked (the goals ticked, by index), and changed() when that changes.
function Cards.Create(right, ctx)
	local self = {}
	local title = right:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	title:SetPoint("TOPLEFT", right, "TOPLEFT", 14, -HEAD - 6)
	title:SetText("Challenges")
	local titleNote = right:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	titleNote:SetPoint("LEFT", title, "RIGHT", 8, 0)
	titleNote:SetText("Optional rules for this character. Take any mix.")
	local pool = J.CreatePool(function ()
		local b = createCard(right, ctx, 34)
		local line = b:CreateTexture(nil, "BORDER")
		line:SetTexture(0.45, 0.36, 0.2, 0.5)
		line:SetHeight(1)
		line:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
		line:SetPoint("TOPRIGHT", b, "TOPRIGHT", 0, 0)
		b.status:SetPoint("TOPRIGHT", b, "TOPRIGHT", -6, -4)
		b.name:SetPoint("TOPLEFT", b, "TOPLEFT", 72, -3)
		return b
	end)
	local divider = CreateFrame("Frame", nil, right)
	divider:SetHeight(DIVIDER)
	divider.name = divider:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	divider.name:SetPoint("TOP", divider, "TOP", 0, -10)
	divider.name:SetTextColor(VIOLET[1], VIOLET[2], VIOLET[3])
	divider.lines = {}
	for _, side in ipairs({ "LEFT", "RIGHT" }) do
		local line = divider:CreateTexture(nil, "ARTWORK")
		line:SetTexture(VIOLET[1], VIOLET[2], VIOLET[3], 0.8)
		line:SetHeight(2)
		line:SetPoint(side == "LEFT" and "RIGHT" or "LEFT", divider.name, side, side == "LEFT" and -8 or 8, 0)
		table.insert(divider.lines, line)
	end
	divider.note = divider:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	divider.note:SetPoint("TOP", divider.name, "BOTTOM", 0, -4)
	divider.note:SetText(PATH_LINE)
	local path = createPathCard(right, ctx)

	local function fill(b, data, me, c)
		local run = c.index == PROGRESSION
		-- The column it stands for: its own, or for progression the expansion the character is in.
		local col
		for _, k in ipairs(columnsOf(data)) do
			if k.c == c or run and k.last and applies(k, me.class) and (not col or col.last <= me.tier) then col = k end
		end
		local s = col and standingOf(data, me, col)
		local state = s and s.state or "none"
		local open = data.canTake and state == "none"
		if not open then ctx.ticked[c.index] = nil end
		b.pick, b.state = c, state
		J.SetShown(b.box, open)
		b:SetTicked(ctx.ticked[c.index] and true or false)
		setIcon(b.icon, run and ICONS .. "Achievement_Boss_LichKing" or challengeIcon(c), open or state ~= "none")
		local color = COLORS[state]
		b.status:SetText(s and (stateText(s)) or open and "" or "Not taken")
		b.status:SetTextColor(color[1], color[2], color[3])
		b.name:SetText(c.name)
		b.text:SetText(firstSentence(c.rules))
		b.rewards:SetText(run and "" or shortRewards(c))
		local id = col and achievementOf(col, me.class, me.team)
		b.open.click = opener(id)
		b.click = open and function () b:SetTicked(not ctx.ticked[c.index]) end or b.open.click
		local function describe(tip)
			tip:AddLine(c.name, 1, 0.82, 0)
			Cards.Body(tip, data, c, me.class, me.team)
			tip:AddLine(" ")
			tip:AddLine("This challenge is " .. (state == "done" and "completed" or s and "enabled" or "not enabled") .. " for " .. UnitName("player") .. ".", 0.62, 0.62, 0.62, true)
		end
		b.tip = function (tip)
			describe(tip)
			if open then tip:AddLine("Click to choose it." .. (id and " Click its icon to open its achievement." or ""), 0.4, 1, 0.4, true) elseif id then tip:AddLine(OPENS, 0.4, 1, 0.4) end
		end
		b.open.tip = function (tip)
			describe(tip)
			if id then tip:AddLine(OPENS, 0.4, 1, 0.4) end
		end
	end

	function self:Draw(data, me)
		local run = data.byIndex[PROGRESSION]
		local height, width = right:GetHeight() or 0, (right:GetWidth() or 0) - 16
		if height < 200 then height = 520 end
		if width < 200 then width = 420 end
		local rowHeight = math.max(42, math.min(60, math.floor((height - HEAD - FOOT - TITLE - (run and DIVIDER + PATH_HEIGHT + 4 or 0) - 4) / math.max(1, #data.list))))
		J.SetShown(title, #data.list > 0)
		J.SetShown(titleNote, #data.list > 0)
		local y = HEAD + (#data.list > 0 and TITLE or 0)
		pool:Reset()
		for _, c in ipairs(data.list) do
			local b = pool:Get()
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", right, "TOPLEFT", 8, -y)
			b:SetPoint("RIGHT", right, "RIGHT", -8, 0)
			b:SetHeight(rowHeight)
			fill(b, data, me, c)
			y = y + rowHeight
		end
		J.SetShown(divider, run ~= nil)
		J.SetShown(path, run ~= nil)
		if not run then return end
		divider:ClearAllPoints()
		divider:SetPoint("TOPLEFT", right, "TOPLEFT", 8, -y)
		divider:SetPoint("RIGHT", right, "RIGHT", -8, 0)
		divider.name:SetText(run.name)
		for _, line in ipairs(divider.lines) do line:SetWidth(math.max(10, (width - (divider.name:GetStringWidth() or 0)) / 2 - 8)) end
		path:ClearAllPoints()
		path:SetPoint("TOPLEFT", right, "TOPLEFT", 8, -y - DIVIDER)
		path:SetPoint("RIGHT", right, "RIGHT", -8, 0)
		path:SetHeight(PATH_HEIGHT)
		fill(path, data, me, run)
		local now = me.tier >= 0 and tierAt(data, me.tier)
		path.name:SetText(me.tier >= 0 and ("Tier " .. me.tier .. " of " .. data.lastTier) or run.name)
		if now then path.text:SetText(me.tier < data.lastTier and ("Next: " .. now.next .. ".") or now.name .. ".") end
		path:SetTier(data.lastTier, me.tier, width)
	end
	return self
end

-----------------------------------------
-- a new character's first question (mod-challenge-modes, ChallengeModes.FirstLoginChoice.Enable): whether it takes challenges at all. Until it has answered the server keeps it from groups, trade, mail, auctions, and the guild bank, and this page comes back whenever it is closed, except in combat. "No" is for good; "Yes" leads to the board, where what is taken with one press of Take is the answer. In A.ChallengeChoice for build's upvalues.

local Choice = { open = false, picking = false } -- open: this character has not answered; picking: it said yes and is at the board
A.ChallengeChoice = Choice

local function mayStillChoose() return UnitLevel("player") <= (select(2, UnitClass("player")) == "DEATHKNIGHT" and 55 or 1) end

-- Answers for good with these goals, or none for never. done(answered).
function Choice.Answer(list, done)
	local indexes = {}
	for _, c in ipairs(list) do table.insert(indexes, c.index) end
	J.Request("CHLA", { #indexes > 0 and table.concat(indexes, ".") or "none" }, function (result)
		local ok = result and tostring(result.meta[1] or "") == "ok"
		local reason = result and J.Unescape(tostring(result.meta[2] or "-")) or ""
		if ok then Choice.open, Choice.picking = false, false end
		if not ok or reason ~= "" then UIErrorsFrame:AddMessage(reason ~= "" and reason or "That couldn't be saved. Try again in a moment.", 1, 0.1, 0.1) end
		done(ok or false)
	end)
end

-- The question over the page. Choice.Create(host, answered) once; answered() after a "No".
function Choice.Create(host, answered)
	local cover = createCover(host, 470, 300)
	local box = cover.box
	local title = box:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	title:SetPoint("TOP", box, "TOP", 0, -24)
	local text = box:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	text:SetPoint("TOP", title, "BOTTOM", 0, -14)
	text:SetWidth(410)
	text:SetJustifyH("LEFT")
	local first, second = J.CreateButton(box, "", 200, 26), J.CreateButton(box, "", 200, 26)
	first:SetPoint("BOTTOMRIGHT", box, "BOTTOM", -6, 24)
	second:SetPoint("BOTTOMLEFT", box, "BOTTOM", 6, 24)
	cover.yes, cover.no = first, second
	local sure = false
	function cover:Refresh()
		J.SetShown(self, Choice.open and not Choice.picking)
		if not Choice.open or Choice.picking then sure = false return end
		local name = UnitName("player")
		if sure then
			title:SetText("No challenges, ever?")
			text:SetText(name .. " will never be able to take a challenge or Progression. This cannot be undone. Your other characters are not affected.")
			first:SetText("Yes, never")
			second:SetText("Back")
		else
			title:SetText("Does " .. name .. " take challenges?")
			text:SetText("Challenges are optional rules for one character, with rewards at the end. Progression opens the game raid tier by raid tier, starting in Classic. Both can only be taken now, at the very start.\n\nUntil you answer, " .. name .. " can't group, trade, take items or gold from mail, bid at auction, or use the guild bank. That way nothing reaches a challenge character before its run begins.")
			first:SetText("Yes, I want challenges")
			second:SetText("No, I never want any")
		end
	end
	first:SetScript("OnClick", function ()
		if not sure then
			Choice.picking = true
			cover:Refresh()
			answered()
			return
		end
		J.SetEnabled(first, false)
		Choice.Answer({}, function ()
			J.SetEnabled(first, true)
			sure = false
			cover:Refresh()
			answered()
		end)
	end)
	second:SetScript("OnClick", function ()
		sure = not sure
		cover:Refresh()
	end)
	-- From the board, after a "Yes": the "never" question.
	function cover:AskNever()
		sure, Choice.picking = true, false
		self:Refresh()
	end
	cover:Refresh()
	Choice.cover = cover
	return cover
end

-- Brings the page back while the question is open.
local keeper = CreateFrame("Frame")
keeper:Hide()
keeper.wait = 0
keeper:SetScript("OnUpdate", function (self, elapsed)
	self.wait = self.wait - elapsed
	if self.wait > 0 then return end
	self.wait = 1
	if not Choice.open or not mayStillChoose() then
		Choice.Set(false)
		if Choice.cover then Choice.cover:Refresh() end
		return
	end
	if InCombatLockdown() or not UIParent:IsVisible() or (J.frame:IsShown() and J.view.section == KEY) then return end
	J.OpenSection(KEY)
end)

function Choice.Set(open)
	Choice.open = open
	if not open then Choice.picking = false end
	J.SetShown(keeper, open)
end

J.On("READY", function ()
	if not mayStillChoose() then return end
	J.After(1, function ()
		J.Request("CHLQ", nil, function (result) if result then Choice.Set(tonumber(result.meta[2]) == 1) end end)
	end)
end)

local function build(panel)
	local page = A.CreatePage(panel)
	local body = page.body
	local data, render
	local ticked, sending = {}, false -- the challenges ticked, by index; true while they are being taken

	local left = J.CreateInset(body)
	left:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 0)
	left:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", 0, 0)
	left:SetWidth(LEFT)
	local heading = left:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	heading:SetPoint("LEFT", left, "TOPLEFT", 14, -HEAD / 2 - 4)
	heading:SetText("Classes")

	local right = J.CreateInset(body)
	right:SetPoint("TOPLEFT", left, "TOPRIGHT", 4, 0)
	right:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, 0)
	local classIcon = right:CreateTexture(nil, "ARTWORK")
	classIcon:SetTexture(CLASS_ART)
	classIcon:SetSize(30, 30)
	classIcon:SetPoint("LEFT", right, "TOPLEFT", 12, -HEAD / 2 - 4)
	local who = right:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	who:SetPoint("LEFT", classIcon, "RIGHT", 9, 0)
	local note = right:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	note:SetHeight(FOOT - 12) -- room for a second line
	note:SetJustifyV("MIDDLE")
	note:SetJustifyH("LEFT")
	local take = J.CreateButton(right, "Take", 100, 24)
	take:SetPoint("RIGHT", right, "BOTTOMRIGHT", -14, FOOT / 2)
	local question = createQuestion(panel)
	local choice = A.ChallengeChoice.Create(panel, function () panel.Load() end)
	local never = J.CreateButton(right, "Take none", 100, 24)
	never:SetPoint("RIGHT", take, "LEFT", -6, 0)
	never:SetScript("OnClick", function () choice:AskNever() end)

	-- A column's place in a row.
	local function place(i)
		local n = #data.list
		local fixed = data.byIndex[PROGRESSION] and TIER_WIDTH * #EXPANSIONS or 0
		local step = math.min(38, (LEFT - 16 - NAME_WIDTH - LORD_WIDTH - fixed) / math.max(1, n))
		if i <= n then return NAME_WIDTH + step * (i - 1), step end
		if i == n + 1 and n > 0 then return NAME_WIDTH + step * n, LORD_WIDTH end
		local before = n > 0 and n + 1 or 0
		return NAME_WIDTH + step * n + (n > 0 and LORD_WIDTH or 0) + TIER_WIDTH * (i - before - 1), TIER_WIDTH
	end

	local function columnIcon(col)
		return col.c and challengeIcon(col.c) or col.lord and ICONS .. "INV_Crown_02" or ICONS .. col.icon
	end

	-- An achievement for every class: its text, how far each faction shown is, and what it pays.
	local function metaTip(tip, col, team)
		local id = achievementAt(col.goal, ALL_CLASSES, team)
		if not id then return end
		local done, of = classesDone(data, team, col)
		local won = J.DoneIn(A.byId[id], team)
		tip:AddLine(A.Info(id).name, 1, 0.82, 0)
		tip:AddLine((col.lord and "Earn Lord of Azeroth" or "Finish " .. col.name) .. " with every class" .. (applies(col, DEATH_KNIGHT) and "" or " but death knights, who start past it") .. ", on " .. TEAM_NAME[team] .. " characters of your account.", 1, 1, 1, true)
		local c = COLORS[won and "done" or done > 0 and "active" or "none"]
		tip:AddLine(" ")
		tip:AddLine(won and "Completed" or (done .. " / " .. of .. " classes"), c[1], c[2], c[3])
		if done == of and not won then tip:AddLine("It comes when one of them logs in next.", 1, 1, 1, true) end
		addRewards(tip, "Rewards", achievementRewards(id))
	end

	-- The table: heads, a row of cells per class, the totals, and the strip.
	local heads = J.CreatePool(function ()
		local b = createSpot(left)
		b.icon = addIcon(b, 26)
		b.icon:SetPoint("CENTER", b, "CENTER", 0, 0)
		return b
	end)
	local function createCell(parent)
		local b = createSpot(parent)
		b.back = b:CreateTexture(nil, "BORDER")
		b.back:SetPoint("TOPLEFT", b, "TOPLEFT", 1, -1)
		b.back:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -1, 1)
		b.check = b:CreateTexture(nil, "ARTWORK")
		b.check:SetTexture(CHECK)
		b.check:SetSize(18, 18)
		b.check:SetPoint("CENTER", b, "CENTER", 0, 0)
		b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		b.text:SetPoint("CENTER", b, "CENTER", 0, 0)
		return b
	end
	local rows = {}
	for i, c in ipairs(CLASSES) do
		local row = CreateFrame("Frame", nil, left)
		row.class = c[1]
		row.back = row:CreateTexture(nil, "BACKGROUND")
		row.back:SetAllPoints(row)
		local coords = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[c[2]] or { 0, 0.25, 0, 0.25 }
		local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[c[2]] or { r = 1, g = 1, b = 1 }
		row.look = { coords = coords, color = color, name = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[c[2]] or J.ClassName(c[1]) }
		row.name = createSpot(row)
		row.name:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
		row.name:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
		row.name:SetWidth(NAME_WIDTH - 4)
		local icon = row.name:CreateTexture(nil, "ARTWORK")
		icon:SetTexture(CLASS_ART)
		icon:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
		icon:SetSize(24, 24)
		icon:SetPoint("LEFT", row.name, "LEFT", 5, 0)
		local text = row.name:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		text:SetPoint("LEFT", icon, "RIGHT", 6, 0)
		text:SetText(row.look.name)
		text:SetTextColor(color.r, color.g, color.b)
		row.cells = J.CreatePool(function () return createCell(row) end)
		rows[i] = row
	end
	local totals = J.CreatePool(function ()
		local f = CreateFrame("Frame", nil, left)
		f:SetHeight(TOTAL_HEIGHT)
		local line = f:CreateTexture(nil, "BACKGROUND")
		line:SetTexture(0.45, 0.36, 0.2, 0.7)
		line:SetHeight(1)
		line:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
		line:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
		f.name = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		f.name:SetPoint("LEFT", f, "LEFT", 6, 0)
		f.name:SetJustifyH("LEFT")
		f.metas = J.CreatePool(function ()
			local b = createSpot(f)
			b.count = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
			b.count:SetPoint("TOP", b, "TOP", 0, -4)
			b.frame = b:CreateTexture(nil, "BORDER")
			b.frame:SetSize(28, 28)
			b.frame:SetPoint("BOTTOM", b, "BOTTOM", 0, 1)
			b.icon = addIcon(b, 24)
			b.icon:SetPoint("CENTER", b.frame, "CENTER", 0, 0)
			return b
		end)
		return f
	end)
	local strip = createSpot(left)
	strip:SetHeight(STRIP_HEIGHT)
	strip:SetPoint("BOTTOMLEFT", left, "BOTTOMLEFT", 8, 6)
	strip:SetPoint("BOTTOMRIGHT", left, "BOTTOMRIGHT", -8, 6)
	strip.back = strip:CreateTexture(nil, "BACKGROUND")
	strip.back:SetAllPoints(strip)
	strip.icon = addIcon(strip, 30)
	strip.icon:SetPoint("LEFT", strip, "LEFT", 6, 0)
	strip.name = strip:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	strip.name:SetPoint("TOPLEFT", strip.icon, "TOPRIGHT", 9, -1)
	strip.text = strip:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	strip.text:SetPoint("TOPLEFT", strip.name, "BOTTOMLEFT", 0, -3)

	local function drawHeads(cols, team)
		heads:Reset()
		for i, col in ipairs(cols) do
			local x, w = place(i)
			local b = heads:Get()
			b.col = col
			b:ClearAllPoints()
			b:SetPoint("CENTER", left, "TOPLEFT", 8 + x + w / 2, -HEAD / 2 - 4)
			b:SetSize(w - 2, 34)
			b.icon:SetTexture(columnIcon(col))
			local meta = achievementAt(col.goal, ALL_CLASSES, team)
			b.click = opener(meta or col.c and col.c.achievement > 0 and col.c.achievement or nil)
			b.tip = function (tip)
				tip:AddLine(col.name, 1, 0.82, 0)
				if col.c then
					A.ChallengeCards.Body(tip, data, col.c, data.characters[1] and data.characters[1].class or 0, team)
				elseif col.lord then
					tip:AddLine("Finish all " .. #data.list .. " challenges on one character.", 1, 1, 1, true)
					addRewards(tip, "Rewards, with a mount for the class", data.master > 0 and achievementRewards(data.master) or {})
				else
					A.ChallengeCards.Rules(tip, data.byIndex[PROGRESSION])
					addTiers(tip, data, col, -1)
				end
				if meta then
					tip:AddLine(" ")
					metaTip(tip, col, team)
				end
				if b.click then tip:AddLine(OPENS, 0.4, 1, 0.4) end
			end
		end
	end

	local function drawRow(row, r, cols, view, own, rowHeight)
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", left, "TOPLEFT", 8, -HEAD - 4 - (r - 1) * rowHeight)
		row:SetPoint("RIGHT", left, "RIGHT", -8, 0)
		row:SetHeight(rowHeight)
		if row.class == own then row.back:SetTexture(1, 0.82, 0, 0.14) elseif r % 2 == 1 then row.back:SetTexture(1, 1, 1, 0.05) else row.back:SetTexture(0, 0, 0, 0) end
		row.cells:Reset()
		local tops = {}
		for i, col in ipairs(cols) do
			local x, w = place(i)
			local b = row.cells:Get()
			b:ClearAllPoints()
			b:SetPoint("LEFT", row, "LEFT", x, 0)
			b:SetSize(w, rowHeight)
			local all = standings(data, view, row.class, col)
			local top = all[1]
			local team = top and top.who.team or view ~= "E" and view or J.OwnFaction()
			local state = top and top.state or "none"
			tops[i] = top
			b.col, b.standings = col, all
			shade(b.back, CELL_SHADES[state])
			J.SetShown(b.check, state == "done")
			b.text:SetText(state == "done" and "" or state == "none" and (applies(col, row.class) and "-" or "") or state == "dead" and "X" or top.short)
			local c = COLORS[state]
			b.text:SetTextColor(c[1], c[2], c[3])
			local id = achievementOf(col, row.class, team)
			b.click = opener(id)
			b.tip = function (tip)
				tip:AddLine(row.look.name .. ": " .. col.name, 1, 0.82, 0)
				if not applies(col, row.class) then
					tip:AddLine("Death knights start Progression past " .. col.name .. ", so there is nothing to earn here.", 1, 1, 1, true)
					return
				end
				addColumn(tip, data, col, row.class, team)
				if col.last then addTiers(tip, data, col, top and top.who.tier or -1) end
				addStandings(tip, all)
				if id then tip:AddLine(OPENS, 0.4, 1, 0.4) end
			end
			if col.lord then row.name.click = b.click end
		end
		row.name.tip = function (tip)
			tip:AddLine(row.look.name, row.look.color.r, row.look.color.g, row.look.color.b)
			for i, col in ipairs(cols) do
				if applies(col, row.class) then
					local top = tops[i]
					local c = COLORS[top and top.state or "none"]
					tip:AddDoubleLine(col.name, top and (whoText(top) .. "  " .. (stateText(top))) or "Not taken", 1, 1, 1, c[1], c[2], c[3])
				end
			end
			if row.name.click then tip:AddLine("Click to open its Lord of Azeroth.", 0.4, 1, 0.4) end
		end
	end

	local function drawTotals(cols, teams, top)
		totals:Reset()
		for n, team in ipairs(teams) do
			local f = totals:Get()
			f.team = team
			f:ClearAllPoints()
			f:SetPoint("TOPLEFT", left, "TOPLEFT", 8, -top - (n - 1) * TOTAL_HEIGHT)
			f:SetPoint("RIGHT", left, "RIGHT", -8, 0)
			f.name:SetText((TEAM_COLOR[team] or "") .. TEAM_NAME[team] .. "|r\n|cffffffffclasses done|r")
			f.metas:Reset()
			for i, col in ipairs(cols) do
				local x, w = place(i)
				local b = f.metas:Get()
				b.col = col
				b:ClearAllPoints()
				b:SetPoint("TOPLEFT", f, "TOPLEFT", x + 1, -1)
				b:SetSize(w - 2, TOTAL_HEIGHT - 2)
				local done, of = classesDone(data, team, col)
				local id = achievementAt(col.goal, ALL_CLASSES, team)
				local won = id and J.DoneIn(A.byId[id], team) or false
				local c = COLORS[(won or done == of) and "done" or done > 0 and "active" or "none"]
				b.won = won
				b.count:SetText(done .. "/" .. of)
				b.count:SetTextColor(c[1], c[2], c[3])
				J.SetShown(b.icon, id ~= nil)
				J.SetShown(b.frame, id ~= nil)
				if id then
					-- The client has no icon for the other faction's version; this character's own shows for both.
					setIcon(b.icon, A.Info(achievementAt(col.goal, ALL_CLASSES, J.OwnFaction()) or id).icon, won)
					if won then b.frame:SetTexture(1, 0.82, 0, 1) else b.frame:SetTexture(0.35, 0.3, 0.2, 1) end
				end
				b.click = opener(id)
				b.tip = function (tip)
					if not id then tip:AddLine(col.name, 1, 0.82, 0) return end
					metaTip(tip, col, team)
					tip:AddLine(OPENS, 0.4, 1, 0.4)
				end
			end
		end
	end

	-- Every challenge and the whole of progression on one character: the furthest in the view; and the achievements for doing that with every class.
	local function drawStrip(view)
		local entry = A.byId and A.byId[IMPOSSIBLE]
		J.SetShown(strip, entry ~= nil)
		if not entry then return end
		local won = J.DoneIn(entry, view)
		local best, bestScore
		for _, c in ipairs(data.characters) do
			if view == "E" or c.team == view then
				local score = countFinished(data, c) / math.max(1, #data.list) + math.max(0, c.tier) / data.lastTier
				if score > 0 and (not best or score > bestScore) then best, bestScore = c, score end
			end
		end
		strip.name:SetText(A.Info(IMPOSSIBLE).name)
		strip.text:SetText(won and "Completed" or best and ("Furthest: " .. best.name .. ", " .. countFinished(data, best) .. " / " .. #data.list .. " challenges, tier " .. math.max(0, best.tier) .. " / " .. data.lastTier) or "No character has a part of it yet.")
		setIcon(strip.icon, A.Info(IMPOSSIBLE).icon, won)
		if won then strip.back:SetTexture(0.1, 0.5, 0.16, 0.6) else strip.back:SetTexture(1, 1, 1, 0.05) end
		strip.click = opener(IMPOSSIBLE)
		strip.tip = function (tip)
			tip:AddLine(A.Info(IMPOSSIBLE).name, 1, 0.82, 0)
			tip:AddLine("Finish all " .. #data.list .. " challenges and every tier of Progression on one character. They can only be taken at the start of a character.", 1, 1, 1, true)
			tip:AddLine(" ")
			tip:AddLine(strip.text:GetText(), 0.7, 0.7, 0.7, true)
			addRewards(tip, "Rewards", achievementRewards(IMPOSSIBLE))
			tip:AddLine(OPENS, 0.4, 1, 0.4)
		end
		A.FullRuns.Draw(strip, data, view)
	end

	local cards = A.ChallengeCards.Create(right, { ticked = ticked, changed = function () panel.UpdateTake() end })

	-- What the character gets for a goal: a challenge's own rewards, or progression's by expansion.
	local function rewardsFor(c, me)
		if c.index ~= PROGRESSION then return challengeRewards(c) end
		local out = challengeRewards(c)
		for _, col in ipairs(columnsOf(data)) do
			local id = col.last and achievementOf(col, me.class, me.team)
			local lines = achievementRewards(id)
			if #lines > 0 then table.insert(out, col.name .. ": " .. table.concat(lines, ", ")) end
		end
		return out
	end

	local function tickedList()
		local out = {}
		for _, c in ipairs(data.list) do if ticked[c.index] then table.insert(out, c) end end
		if ticked[PROGRESSION] and data.byIndex[PROGRESSION] then table.insert(out, data.byIndex[PROGRESSION]) end
		return out
	end

	panel.UpdateTake = function ()
		local n = data and #tickedList() or 0
		take:SetText(n > 0 and ("Take " .. n) or "Take")
		J.SetEnabled(take, n > 0 and not sending)
	end

	take:SetScript("OnClick", function ()
		local list, me = tickedList(), data.characters[1]
		if #list == 0 or sending then return end
		question:Open(list, function (c) return rewardsFor(c, me) end, function ()
			sending = true
			panel.UpdateTake()
			local function after(taken)
				sending = false
				for index in pairs(taken) do ticked[index] = nil end
				panel.UpdateTake()
				panel.Load()
			end
			if not data.undecided then takeAll(list, after) return end
			A.ChallengeChoice.Answer(list, function (ok)
				if ok then for index in pairs(ticked) do ticked[index] = nil end end
				after({})
			end)
		end, data.undecided)
	end)

	render = function ()
		if not page.Ready() then return end
		if not data then page.Say("Loading challenges...") return end
		if not data.on or not next(data.byIndex) then page.Say(data.on and "No challenges are offered on this server." or "Challenges are off on this server.") return end
		page.Show()
		report()
		local view = J.ViewFor(KEY)
		local own = J.OwnFaction()
		local cols, me = columnsOf(data), data.characters[1]
		local teams = view == "E" and { own, own == "H" and "A" or "H" } or { view }
		local height = left:GetHeight() or 0
		if height < 200 then height = 520 end
		local rowHeight = math.max(24, math.min(40, math.floor((height - HEAD - 4 - #teams * TOTAL_HEIGHT - STRIP_HEIGHT - 14) / #CLASSES)))
		drawHeads(cols, teams[1])
		for r, row in ipairs(rows) do drawRow(row, r, cols, view, me and me.class, rowHeight) end
		drawTotals(cols, teams, HEAD + 4 + #CLASSES * rowHeight + 2)
		drawStrip(view)

		J.SetShown(right, me ~= nil)
		if not me then return end
		local look
		for _, row in ipairs(rows) do if row.class == me.class then look = row.look end end
		if look then
			classIcon:SetTexCoord(look.coords[1], look.coords[2], look.coords[3], look.coords[4])
			who:SetTextColor(look.color.r, look.color.g, look.color.b)
		end
		who:SetText(me.name .. " |cffffffff(level " .. me.level .. ")|r")
		cards:Draw(data, me)
		note:SetText(data.undecided and "This is your one choice: what you leave out can't be taken later." or data.canTake and (me.class == DEATH_KNIGHT and "Choose by level 55. What you take is for good." or "Choose before level 2. What you take is for good.") or "Challenges available only to level 1 or, if Death Knight, level 55.")
		-- The Take button's room is the note's while the button is hidden.
		note:ClearAllPoints()
		note:SetPoint("LEFT", right, "BOTTOMLEFT", 14, FOOT / 2)
		note:SetPoint("RIGHT", right, "BOTTOMRIGHT", data.undecided and -230 or data.canTake and -124 or -14, FOOT / 2)
		J.SetShown(never, data.undecided)
		J.SetShown(take, data.canTake)
		panel.UpdateTake()
	end

	-- The names of the items the letters carry, so that the first hover has them.
	local function askItems()
		for _, col in ipairs(columnsOf(data)) do
			for _, team in ipairs({ "A", "H" }) do
				for at = 0, ALL_CLASSES do
					local id = achievementAt(col.goal, at, team)
					local reward = id and A.RewardOf(id)
					if reward and reward.extras then A.ExtrasText(reward.extras) end
				end
			end
		end
		A.FullRuns.Ask()
	end

	panel.Load = function ()
		if not page.Ready() then return end
		render()
		local function redraw() if panel:IsVisible() then render() end end
		if not A.entries then A.Load(function (ok) if ok then redraw() end end) end
		loadChallenges(function (d)
			if not d then
				if not data then page.Say("The challenges couldn't be loaded. Try again in a moment.") end
				return
			end
			data = d
			A.ChallengeChoice.Set(d.undecided)
			choice:Refresh()
			redraw()
			loadEarned(d, function () if data == d then redraw() end end)
			A.FullRuns.Load(d, function () if data == d then redraw() end end)
			A.LoadRewards(function () if data == d then askItems() end end)
		end)
	end
	panel.CloseQuestion = function () question:Hide() end
	J.On("READY", function () if panel:IsVisible() then panel.Load() end end)
	J.On("MASTER_VIEW", function () if panel:IsVisible() then render() end end)
end

Journal.TofuTab(KEY, {
	enabled = true,
	name = "Challenges and Progression",
	icon = ICONS .. "INV_Misc_Bone_HumanSkull_01",
	build = build,
	onShow = function (p) if p.Load then p.Load() end end,
	onHide = function (p) if p.CloseQuestion then p.CloseQuestion() end end,
})

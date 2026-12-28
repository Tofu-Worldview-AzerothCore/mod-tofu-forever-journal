-- Tofu Worldview fork: two subtabs of Professions (Chris, 2026-12-26; claude/cj/professions/overview.md). Server prefix CRF, command CRFO (src/JournalTofuCrafting.cpp).
--
-- Overview (profoverview): left, the characters of the view in a table whose column heads sort it (CoreColumns.lua): name, level, bonuses, and a mark for each profession daily, with the primary professions under the name: a green check when that character did it since the last reset, a blue ! when it has the profession and didn't. Right, the character picked: its professions with their skill, whether every bonus only its professions give is in use, and today's profession dailies. The character view lists this character alone. Another character's gear is that of its last save.
--
-- Leveling Path (profpath): not built; the page says what it is for.

local J = Journal
local setShown = J.SetShown
local Unescape = J.Unescape

local KEY = "profoverview"
local LIST_WIDTH = 330
local ROW = 52
local TICK = "Interface\\RaidFrame\\ReadyCheck-Ready"
local TODO = "Interface\\GossipFrame\\DailyQuestIcon"

local NAMES = { [171] = "Alchemy", [164] = "Blacksmithing", [333] = "Enchanting", [202] = "Engineering", [182] = "Herbalism", [773] = "Inscription", [755] = "Jewelcrafting", [165] = "Leatherworking", [186] = "Mining", [393] = "Skinning", [197] = "Tailoring", [185] = "Cooking", [129] = "First Aid", [356] = "Fishing" }
local SECONDARY = { [185] = true, [129] = true, [356] = true }
-- The professions with dailies in 3.3.5a, and the lowest skill and level one of them asks for (quest_template and quest_template_addon).
local DAILIES = { { skill = 755, value = 375, level = 65 }, { skill = 185, value = 275, level = 70 }, { skill = 356, value = 1, level = 70 } }

local SLOTS = { "head", "neck", "shoulders", "shirt", "chest", "belt", "legs", "boots", "bracers", "gloves", "first ring", "second ring", "first trinket", "second trinket", "cloak" }

-- By the server's numbers (enum Bonus in JournalTofuCrafting.cpp). rank: grows with the skill by itself.
local BONUSES = {
	{ skill = 755, name = "Dragon's Eyes", tip = "Jewelcrafters can wear up to three gems of their own, cut from Dragon's Eyes and stronger than any other." },
	{ skill = 164, name = "Extra sockets", tip = "Blacksmiths can add a socket to their bracers and another to their gloves." },
	{ skill = 333, name = "Ring enchants", tip = "Enchanters can enchant both of their own rings." },
	{ skill = 202, name = "Tinkers", tip = "Engineers can build gadgets into their cloak, gloves, belt, and boots. A tinker takes the place of an enchant, so a full set is not always the best choice." },
	{ skill = 773, name = "Master's inscription", tip = "Scribes have shoulder inscriptions of their own, stronger than those of the Sons of Hodir." },
	{ skill = 165, name = "Fur lining", tip = "Leatherworkers can line their own bracers with fur, stronger than any bracer enchant." },
	{ skill = 165, name = "Leg armor", tip = "Leg armor of any kind. The leatherworker's own is no stronger than the one everyone can buy, only cheaper." },
	{ skill = 197, name = "Embroidery", tip = "Tailors can embroider their own cloak." },
	{ skill = 171, name = "Mixology", tip = "Alchemists get stronger and longer effects from the elixirs and flasks they can make. Always on." },
	{ skill = 186, name = "Toughness", rank = true, tip = "Mining gives stamina, more with each rank. Always on." },
	{ skill = 393, name = "Master of Anatomy", rank = true, tip = "Skinning gives critical strike rating, more with each rank. Always on." },
	{ skill = 182, name = "Lifeblood", rank = true, tip = "Herbalism gives a healing spell, stronger with each rank." },
}

J.RegisterViews(KEY, { E = true, H = true, A = true, C = true })

local D -- the last answer: { chars, slots, reset, at }

local function numbers(text)
	local out = {}
	for n in tostring(text or "-"):gmatch("%d+") do table.insert(out, tonumber(n)) end
	return out
end

local function parse(result)
	local d = { chars = {}, slots = tonumber(result.meta[2]) or 2, reset = tonumber(result.meta[3]) or 0, at = GetTime() }
	local titles = {}
	for _, r in ipairs(result.rows) do
		local c = d.chars[tonumber(r[2]) or 0]
		if r[1] == "C" then
			table.insert(d.chars, { guid = tonumber(r[2]) or 0, name = Unescape(tostring(r[3])), class = tonumber(r[4]) or 0, team = tostring(r[5]), level = tonumber(r[6]) or 0, me = #d.chars == 0, skills = {}, primary = {}, bonuses = {}, dailies = {} })
		elseif r[1] == "P" and c then
			local p = { id = tonumber(r[3]) or 0, value = tonumber(r[4]) or 0, max = tonumber(r[5]) or 0 }
			c.skills[p.id] = p
			if not SECONDARY[p.id] then table.insert(c.primary, p) end
		elseif r[1] == "B" and c then
			table.insert(c.bonuses, { id = tonumber(r[3]) or 0, have = tonumber(r[4]) or 0, of = tonumber(r[5]) or 0, needs = tonumber(r[6]) or 0, without = numbers(r[7]) })
		elseif r[1] == "D" and c then
			c.dailies[tonumber(r[3]) or 0] = numbers(r[4])
		elseif r[1] == "Q" then
			titles[tonumber(r[2]) or 0] = Unescape(tostring(r[3]))
		end
	end
	for _, c in ipairs(d.chars) do
		table.sort(c.primary, function (a, b) return (NAMES[a.id] or "") < (NAMES[b.id] or "") end)
		for _, list in pairs(c.dailies) do
			for i, quest in ipairs(list) do list[i] = { id = quest, name = titles[quest] or ("Quest " .. quest) } end
		end
	end
	return d
end

-- Bonuses in use and all of them; one the skill is too low for doesn't count, nor one that grows by itself.
local function bonusCount(c)
	local have, of = 0, 0
	for _, b in ipairs(c.bonuses) do
		local def, p = BONUSES[b.id], nil
		p = def and c.skills[def.skill]
		if def and not def.rank and p and p.value >= b.needs then
			of = of + 1
			if b.have >= b.of then have = have + 1 end
		end
	end
	return have, of
end

-- "done", "todo", or nil for a daily the character can't take yet.
local function dailyState(c, daily)
	if c.dailies[daily.skill] then return "done" end
	local p = c.skills[daily.skill]
	return p and p.value >= daily.value and c.level >= daily.level and "todo" or nil
end

local function duration(seconds)
	local h, m = math.floor(seconds / 3600), math.floor(seconds / 60) % 60
	return h > 0 and (h .. " h " .. m .. " min") or (m .. " min")
end

local function build(panel)
	local shell = J.CreatePageBody(panel)
	local body = shell.body

	local picked, render -- picked: a character's guid
	local function view() return J.ViewFor(KEY) end

	local function shown()
		local out, v = {}, view()
		for _, c in ipairs(D and D.chars or {}) do
			if v == "E" or (v == "C" and c.me) or c.team == v then table.insert(out, c) end
		end
		return out
	end

	-- left: the characters
	local left = J.CreateInset(body)
	left:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 0)
	left:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", 0, 0)
	left:SetWidth(LIST_WIDTH)
	local list = J.CreateScrollArea(left)
	list:SetPoint("TOPLEFT", left, "TOPLEFT", 6, -6 - J.COLUMN_HEAD)

	-- The rows' own places, from the right end of the row; the heads are 28 px wider for the scroll bar.
	local BONUS_AT = 14 + #DAILIES * 27
	local columns = {
		{ key = "name", name = "Character", left = 12, width = 104, value = function (c) return c.name end },
		{ key = "level", name = "Level", first = "down", left = 128, width = 48, value = function (c) return c.level end },
		{ key = "bonus", name = "Bonuses", title = "Profession bonuses in full use", first = "down", right = 28 + BONUS_AT, width = 62, value = function (c)
			local have, of = bonusCount(c)
			return of > 0 and have / of or nil
		end },
	}
	for i, daily in ipairs(DAILIES) do
		table.insert(columns, { key = "daily" .. daily.skill, name = NAMES[daily.skill] .. " daily", tip = "The first click puts the ones still to do on top.", icon = J.NameIcon(NAMES[daily.skill]), right = 28 + 8 + (#DAILIES - i) * 27 - 2, width = 24, value = function (c)
			local state = dailyState(c, daily)
			return state == "todo" and 1 or state == "done" and 2 or nil
		end })
	end
	local order = J.CreateOrder(columns)
	local heads = J.CreateColumnHeads(left, order, function () render() end)
	heads:SetPoint("TOPLEFT", left, "TOPLEFT", 0, -5)
	heads:SetPoint("RIGHT", left, "RIGHT", 0, 0)
	list:SetPoint("BOTTOMRIGHT", left, "BOTTOMRIGHT", -28, 6)

	local function icon(parent, size)
		local b = CreateFrame("Button", nil, parent)
		b:SetSize(size, size)
		b.icon = b:CreateTexture(nil, "ARTWORK")
		b.icon:SetAllPoints(b)
		b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
		b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		b.mark = b:CreateTexture(nil, "OVERLAY")
		b.mark:SetSize(14, 14)
		b.mark:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 5, -4)
		b:SetScript("OnLeave", function () GameTooltip:Hide() end)
		b:SetScript("OnClick", function () parent:GetScript("OnClick")(parent) end)
		return b
	end

	local function mark(texture, state)
		setShown(texture, state ~= nil)
		if state then texture:SetTexture(state == "done" and TICK or TODO) end
	end

	local rows = J.CreatePool(function ()
		local f = CreateFrame("Button", nil, list.content)
		f:SetHeight(ROW)
		f.chosen = f:CreateTexture(nil, "BACKGROUND")
		f.chosen:SetAllPoints(f)
		f.chosen:SetTexture("Interface\\QuestFrame\\UI-QuestLogTitleHighlight")
		f.chosen:SetBlendMode("ADD")
		f.chosen:SetVertexColor(1, 0.82, 0, 0.4)
		J.CreateHighlight(f)
		f.name = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		f.name:SetPoint("TOPLEFT", f, "TOPLEFT", 6, -4)
		f.bonus = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		f.bonus:SetPoint("TOPRIGHT", f, "TOPRIGHT", -BONUS_AT, -6)
		f.level = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		f.level:SetPoint("TOPLEFT", f, "TOPLEFT", 122, -4)
		f.name:SetPoint("RIGHT", f.level, "LEFT", -4, 0)
		f.name:SetHeight(14)
		f.name:SetJustifyH("LEFT")
		f.skills, f.dailies = {}, {}
		for i = 1, 5 do
			f.skills[i] = icon(f, 20)
			f.skills[i]:SetPoint("TOPLEFT", f, "TOPLEFT", 6 + (i - 1) * 42, -24)
			f.skills[i].text:SetPoint("LEFT", f.skills[i], "RIGHT", 2, 0)
			f.skills[i].mark:Hide()
		end
		for i in ipairs(DAILIES) do
			f.dailies[i] = icon(f, 20)
			f.dailies[i]:SetPoint("RIGHT", f, "RIGHT", -8 - (#DAILIES - i) * 27, 0)
		end
		f:SetScript("OnClick", function (self)
			picked = self.guid
			render()
		end)
		return f
	end)

	-- right: the character picked
	local right = J.CreateInset(body)
	right:SetPoint("TOPLEFT", left, "TOPRIGHT", 6, 0)
	right:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, 0)
	local area = J.CreateScrollArea(right)
	area:SetPoint("TOPLEFT", right, "TOPLEFT", 12, -10)
	area:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", -30, 8)

	local lines = J.CreatePool(function ()
		local f = CreateFrame("Button", nil, area.content)
		f.icon = f:CreateTexture(nil, "ARTWORK")
		f.icon:SetSize(20, 20)
		f.icon:SetPoint("LEFT", f, "LEFT", 0, 0)
		f.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
		f.text = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		f.text:SetJustifyH("LEFT")
		f.value = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		f.value:SetPoint("RIGHT", f, "RIGHT", -2, 0)
		f.value:SetJustifyH("RIGHT")
		f.mark = f:CreateTexture(nil, "OVERLAY")
		f.mark:SetSize(16, 16)
		f.mark:SetPoint("RIGHT", f.value, "LEFT", -4, 0)
		f:SetScript("OnLeave", function () GameTooltip:Hide() end)
		return f
	end)

	local y
	-- opts: icon, value, mark (dailyState's answer), tip, font, click
	local function addLine(text, opts)
		opts = opts or {}
		local f = lines:Get()
		f:ClearAllPoints()
		f:SetPoint("TOPLEFT", area.content, "TOPLEFT", 0, -y)
		f:SetPoint("RIGHT", area.content, "RIGHT", 0, 0)
		f.text:SetFontObject(opts.font or GameFontHighlight)
		f.text:ClearAllPoints()
		f.text:SetPoint("LEFT", f, "LEFT", opts.icon and 26 or 0, 0)
		f.text:SetText(text)
		f.value:SetText(opts.value or "")
		setShown(f.icon, opts.icon ~= nil)
		if opts.icon then f.icon:SetTexture(opts.icon) end
		mark(f.mark, opts.mark)
		if opts.tip then J.SetTooltip(f, opts.tip) else f:SetScript("OnEnter", nil) end
		f:SetScript("OnClick", opts.click)
		f:SetHeight(opts.font and 26 or 24)
		y = y + (opts.font and 26 or 24)
		return f
	end

	local function renderCharacter(c)
		lines:Reset()
		y = 0
		if not c then
			addLine("No character in this view.")
			area:SetContentHeight(y)
			return
		end
		addLine(J.ClassColored(c.name, c.class) .. "  |cffffffff" .. "level " .. c.level .. "|r", { font = GameFontNormalLarge })
		y = y + 4
		addLine("Primary professions: " .. #c.primary .. " of " .. D.slots, { font = GameFontNormal })
		for _, p in ipairs(c.primary) do addLine(NAMES[p.id] or "?", { icon = J.NameIcon(NAMES[p.id] or ""), value = J.Count(p.value, p.max) }) end
		if #c.primary < D.slots then addLine("|cff999999Room for " .. (D.slots - #c.primary) .. " more|r") end
		y = y + 8
		addLine("Secondary professions", { font = GameFontNormal })
		for _, id in ipairs({ 185, 129, 356 }) do
			local p = c.skills[id]
			addLine(p and NAMES[id] or "|cff999999" .. NAMES[id] .. "|r", { icon = J.NameIcon(NAMES[id]), value = p and J.Count(p.value, p.max) or "|cff999999not trained|r" })
		end
		y = y + 8
		local have, of = bonusCount(c)
		addLine("Profession bonuses" .. (of > 0 and ": " .. have .. " of " .. of .. " in full use" or ""), { font = GameFontNormal })
		for _, b in ipairs(c.bonuses) do
			local def = BONUSES[b.id]
			if def then
				local p, value = c.skills[def.skill], nil
				if p and p.value < b.needs then
					value = "|cff999999from skill " .. b.needs .. "|r"
				elseif def.rank then
					value = "|cff66ff66rank " .. J.Count(b.have, b.of) .. "|r"
				elseif b.have >= b.of then
					value = "|cff66ff66" .. (b.of > 1 and J.Count(b.have, b.of) or "in use") .. "|r"
				else
					local names = {}
					for _, slot in ipairs(b.without) do table.insert(names, SLOTS[slot] or "?") end
					value = "|cffff9933" .. (b.of > 1 and J.Count(b.have, b.of) or "missing") .. (#names > 0 and ": " .. table.concat(names, ", ") or "") .. "|r"
				end
				addLine(NAMES[def.skill] .. ": " .. def.name, { icon = J.NameIcon(NAMES[def.skill]), value = value, tip = def.tip })
			end
		end
		if #c.bonuses == 0 then addLine("|cff999999None: no primary profession trained.|r") end
		y = y + 8
		local left_ = math.max(0, D.reset - (GetTime() - D.at))
		addLine("Profession dailies, new ones in " .. duration(left_), { font = GameFontNormal })
		for _, daily in ipairs(DAILIES) do
			local state, name = dailyState(c, daily), NAMES[daily.skill]
			local names = {}
			for _, q in ipairs(c.dailies[daily.skill] or {}) do table.insert(names, q.name) end
			local first = c.dailies[daily.skill] and c.dailies[daily.skill][1]
			addLine(name .. (#names > 0 and ": " .. table.concat(names, ", ") or ""), { icon = J.NameIcon(name), mark = state, value = state == "done" and "|cff66ff66done today|r" or state == "todo" and "to do" or "|cff999999from skill " .. daily.value .. ", level " .. daily.level .. "|r",
				click = first and Journal.OpenQuest and function () Journal.OpenQuest(first.id) end or nil, tip = first and "Click to open it in Quests." or nil })
		end
		if not c.me then
			y = y + 6
			addLine("|cff999999Gear and dailies as of this character's last save.|r")
		end
		area:SetContentHeight(y)
	end

	render = function ()
		if not D then return end
		shell.Show()
		rows:Reset()
		local all, chosen, at = shown(), nil, {}
		for i, c in ipairs(all) do at[c] = i end
		order.Sort(all, function (a, b) return at[a] < at[b] end)
		for _, c in ipairs(all) do if c.guid == picked then chosen = c end end
		chosen = chosen or all[1]
		for i, c in ipairs(all) do
			local f = rows:Get()
			f.guid = c.guid
			f:ClearAllPoints()
			f:SetPoint("TOPLEFT", list.content, "TOPLEFT", 0, -(i - 1) * (ROW + 2))
			f:SetPoint("RIGHT", list.content, "RIGHT", 0, 0)
			f.name:SetText(J.ClassColored(c.name, c.class))
			f.level:SetText(c.level)
			local have, of = bonusCount(c)
			f.bonus:SetText(of > 0 and (have == of and "|cff66ff66" or "|cffff9933") .. J.Count(have, of) .. "|r" or "")
			setShown(f.chosen, c == chosen)
			for n, b in ipairs(f.skills) do
				local p = c.primary[n]
				setShown(b, p ~= nil)
				if p then
					b.icon:SetTexture(J.NameIcon(NAMES[p.id] or "") or "Interface\\Icons\\INV_Misc_QuestionMark")
					b.text:SetText(p.value)
					J.SetTooltip(b, (NAMES[p.id] or "?") .. " " .. J.Count(p.value, p.max))
				end
			end
			for n, b in ipairs(f.dailies) do
				local daily = DAILIES[n]
				local state = dailyState(c, daily)
				setShown(b, state ~= nil)
				b.icon:SetTexture(J.NameIcon(NAMES[daily.skill]))
				mark(b.mark, state)
				J.SetTooltip(b, NAMES[daily.skill] .. " daily: " .. (state == "done" and "done today" or "to do"))
			end
		end
		list:SetContentHeight(#all * (ROW + 2))
		renderCharacter(chosen)
	end

	local function load()
		if not shell.Ready() then return end
		if D then
			render()
			if GetTime() - D.at < 5 then return end
		else
			shell.Say("Loading...")
		end
		J.Request("CRFO", nil, function (result)
			if result then D = parse(result) end
			if not panel:IsVisible() then return end
			if D then render() else shell.Say("The overview couldn't be loaded. Try again in a moment.") end
		end)
	end

	panel.Opened = load
	J.On("READY", function () if panel:IsVisible() then load() end end)
	J.On("MASTER_VIEW", function () if panel:IsVisible() then render() end end)
	-- A daily turned in, or gear changed: ask again.
	J.On("QUESTS_CHANGED", function () if panel:IsVisible() then J.Debounce("prof-overview", 2, load) end end)
end

Journal.TofuTab(KEY, {
	enabled = true,
	icon = "Interface\\Icons\\INV_Misc_Note_01",
	build = build,
	onShow = function (panel) panel.Opened() end,
})

-----------------------------------------
-- Leveling Path

Journal.TofuTab("profpath", {
	enabled = true,
	icon = "Interface\\Icons\\INV_Misc_Map_01",
	build = function (panel)
		local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
		title:SetPoint("TOP", panel, "TOP", 0, -90)
		title:SetText("Leveling Path")
		local work = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		work:SetPoint("TOP", title, "BOTTOM", 0, -10)
		work:SetText("|cffff9933Work in Progress|r")
		local text = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		text:SetPoint("TOP", work, "BOTTOM", 0, -24)
		text:SetWidth(560)
		text:SetJustifyH("LEFT")
		text:SetSpacing(4)
		text:SetText("This page will take a profession from its first point to 450 the easy way. None of it works yet.\n\n"
			.. "Crafting professions: which recipe to make next at your skill, how many times, where to learn it, and one shopping list for the whole way.\n\n"
			.. "Herbalism, Mining, Skinning, and Fishing: where to gather at your skill, zone by zone, and what grows, lies, or swims there.\n\n"
			.. "Until then, Primary and Secondary list every recipe with the skill it is learned at. Organize them by skill to see them rank by rank.")
	end,
})

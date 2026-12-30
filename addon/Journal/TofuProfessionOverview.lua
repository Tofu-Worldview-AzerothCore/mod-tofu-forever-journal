-- Tofu Worldview fork: two subtabs of Professions (Chris, 2026-12-26; claude/cj/professions/overview.md). Server prefix CRF, command CRFO (src/JournalTofuCrafting.cpp).
--
-- Overview (profoverview): left, the characters of the view in a wide table whose column heads sort it (CoreColumns.lua): faction, race, class, name, level, the primary professions with their skill, and a mark for each profession daily: a green check when that character did it since the last reset, a blue ! when it has the profession and didn't. A profession's icon is gray while the character uses nothing only that profession gives (Chris, 2026-12-28). Right, narrow, the character picked: its primary and secondary professions, and a card for each bonus with whether it is in full use and everything there is to choose from. The Character view has the picked one alone over the whole page, with its dailies.
--
-- A bonus is one or more sets: so many of any of these (three Dragon's Eyes, two ring enchants), or one for each place (a socket in the bracers, one in the gloves). Each set shows what there is to choose from, linked to the recipes; the server works the choices out from its own recipes.
--
-- Leveling Path (profpath): not built; the page says what it is for.

local J = Journal
local setShown = J.SetShown
local Unescape = J.Unescape

local KEY = "profoverview"
local PANEL_WIDTH = 322
local ROW = 32
local PRIMARIES = 4 -- columns for them
local TICK = "Interface\\RaidFrame\\ReadyCheck-Ready"
local TODO = "Interface\\GossipFrame\\DailyQuestIcon"

local NAMES = { [171] = "Alchemy", [164] = "Blacksmithing", [333] = "Enchanting", [202] = "Engineering", [182] = "Herbalism", [773] = "Inscription", [755] = "Jewelcrafting", [165] = "Leatherworking", [186] = "Mining", [393] = "Skinning", [197] = "Tailoring", [185] = "Cooking", [129] = "First Aid", [356] = "Fishing" }
local SECONDARY = { [185] = true, [129] = true, [356] = true }
-- The professions with dailies in 3.3.5a, and the lowest skill and level one of them asks for (quest_template and quest_template_addon).
local DAILIES = { { skill = 755, value = 375, level = 65 }, { skill = 185, value = 275, level = 70 }, { skill = 356, value = 1, level = 70 } }

local SLOTS = { "head", "neck", "shoulders", "shirt", "chest", "belt", "legs", "boots", "bracers", "gloves", "first ring", "second ring", "first trinket", "second trinket", "cloak" }

-- By the server's numbers (enum Bonus in JournalTofuCrafting.cpp). any: everyone can have it, so it says nothing about the profession. sets: the equipment slots each one looks at, numbered as SLOTS; of: how many of it there can be, for one no slot holds. ranks: the spell of each rank, which grows with the skill by itself; spell: one without ranks.
local BONUSES = {
	{ skill = 755, tip = "Jewelcrafters can wear up to three gems of their own, cut from Dragon's Eyes and stronger than any other.", sets = { { name = "Dragon's Eyes", of = 3 } } },
	{ skill = 164, tip = "Blacksmiths can add a socket to their bracers and another to their gloves.", sets = { { name = "Bracer socket", slots = { 9 } }, { name = "Glove socket", slots = { 10 } } } },
	{ skill = 333, tip = "Enchanters can enchant both of their own rings.", sets = { { name = "Ring enchants", slots = { 11, 12 } } } },
	{ skill = 202, tip = "Engineers can build gadgets into their cloak, gloves, belt, and boots. A tinker takes the place of an enchant, so a full set is not always the best choice.", sets = { { name = "Cloak tinker", slots = { 15 } }, { name = "Glove tinker", slots = { 10 } }, { name = "Belt tinker", slots = { 6 } }, { name = "Boot tinker", slots = { 8 } } } },
	{ skill = 773, tip = "Scribes have shoulder inscriptions of their own, stronger than those of the Sons of Hodir.", sets = { { name = "Master's inscription", slots = { 3 } } } },
	{ skill = 165, tip = "Leatherworkers can line their own bracers with fur, stronger than any bracer enchant.", sets = { { name = "Fur lining", slots = { 9 } } } },
	{ skill = 165, any = true, tip = "Leg armor of any kind counts. The leatherworker's own is no stronger than the one everyone can buy, only cheaper.", sets = { { name = "Leg armor", slots = { 7 } } } },
	{ skill = 197, tip = "Tailors can embroider their own cloak.", sets = { { name = "Cloak embroidery", slots = { 15 } } } },
	{ skill = 171, name = "Mixology", spell = 53042 },
	{ skill = 186, name = "Toughness", ranks = { 53120, 53121, 53122, 53123, 53124, 53040 } },
	{ skill = 393, name = "Master of Anatomy", ranks = { 53125, 53662, 53663, 53664, 53665, 53666 } },
	{ skill = 182, name = "Lifeblood", ranks = { 55428, 55480, 55500, 55501, 55502, 55503 } },
}

J.RegisterViews(KEY, { E = true, H = true, A = true, C = true })

local D -- the last answer: { chars, slots, reset, at }

local function numbers(text)
	local out = {}
	for n in tostring(text or "-"):gmatch("%d+") do table.insert(out, tonumber(n)) end
	return out
end

local function parse(result)
	local d = { chars = {}, slots = tonumber(result.meta[2]) or 2, reset = tonumber(result.meta[3]) or 0, at = J.Now(), choices = {} }
	local titles = {}
	for _, r in ipairs(result.rows) do
		local c = d.chars[tonumber(r[2]) or 0]
		if r[1] == "C" then
			table.insert(d.chars, { guid = tonumber(r[2]) or 0, name = Unescape(tostring(r[3])), class = tonumber(r[4]) or 0, team = tostring(r[5]), level = tonumber(r[6]) or 0, race = tonumber(r[7]) or 0, gender = tonumber(r[8]) or 0, me = #d.chars == 0, skills = {}, primary = {}, bonuses = {}, dailies = {} })
		elseif r[1] == "P" and c then
			local p = { id = tonumber(r[3]) or 0, value = tonumber(r[4]) or 0, max = tonumber(r[5]) or 0 }
			c.skills[p.id] = p
			if not SECONDARY[p.id] then table.insert(c.primary, p) end
		elseif r[1] == "B" and c then
			table.insert(c.bonuses, { id = tonumber(r[3]) or 0, have = tonumber(r[4]) or 0, of = tonumber(r[5]) or 0, needs = tonumber(r[6]) or 0, without = numbers(r[7]), used = numbers(r[8]) })
		elseif r[1] == "D" and c then
			c.dailies[tonumber(r[3]) or 0] = numbers(r[4])
		elseif r[1] == "O" then
			local bonus = tonumber(r[2]) or 0
			d.choices[bonus] = d.choices[bonus] or {}
			table.insert(d.choices[bonus], { slot = tonumber(r[3]) or 0, spell = tonumber(r[4]) or 0, item = tonumber(r[5]) or 0, enchant = tonumber(r[6]) or 0, learnAt = tonumber(r[7]) or 0, does = Unescape(tostring(r[8] or "-")) })
		elseif r[1] == "Q" then
			titles[tonumber(r[2]) or 0] = Unescape(tostring(r[3]))
		end
	end
	for _, list in pairs(d.choices) do
		table.sort(list, function (a, b) if a.learnAt ~= b.learnAt then return a.learnAt > b.learnAt end return a.spell > b.spell end)
	end
	for _, c in ipairs(d.chars) do
		table.sort(c.primary, function (a, b) return (NAMES[a.id] or "") < (NAMES[b.id] or "") end)
		for _, list in pairs(c.dailies) do
			for i, quest in ipairs(list) do list[i] = { id = quest, name = titles[quest] or ("Quest " .. quest) } end
		end
	end
	return d
end

-- How much of a set is in use, how much there can be, and whether there can be any yet.
local function setCount(c, b, set)
	local p = c.skills[BONUSES[b.id].skill]
	local ready = p ~= nil and p.value >= b.needs
	if not set.slots then return math.min(b.have, set.of), set.of, ready end
	local have = #set.slots
	for _, slot in ipairs(set.slots) do
		for _, bare in ipairs(b.without) do if bare == slot then have = have - 1 end end
	end
	return have, #set.slots, ready
end

-- Whether the character uses anything only this profession gives: the color of the profession's icon.
local function usesBonus(c, skill)
	for _, b in ipairs(c.bonuses) do
		local def = BONUSES[b.id]
		if def and def.skill == skill and not def.any and (def.sets and #b.used > 0 or not def.sets and b.have > 0) then return true end
	end
	return false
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
	local function pick(guid)
		picked = guid
		if D then render() end
	end
	J.RegisterPlace(KEY, {
		get = function ()
			local name
			for _, c in ipairs(D and D.chars or {}) do if c.guid == picked then name = c.name end end
			return { guid = picked, name = name }
		end,
		set = function (p) pick(p.guid) end,
	})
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
	left:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", -PANEL_WIDTH - 6, 0)
	local list = J.CreateScrollArea(left)
	list:SetPoint("TOPLEFT", left, "TOPLEFT", 6, -8 - J.COLUMN_HEAD)
	list:SetPoint("BOTTOMRIGHT", left, "BOTTOMRIGHT", -28, 6)

	-- From the table's left edge; a row starts 6 px in.
	local NAME_AT, LEVEL_AT, SKILL_AT, SKILL_WIDTH = 150, 262, 310, 92
	local DAILY_AT = SKILL_AT + PRIMARIES * SKILL_WIDTH + 6
	local columns = {
		{ key = "team", name = "Faction", left = 8, width = 48, center = true, value = function (c) return c.team end },
		{ key = "race", name = "Race", left = 58, width = 40, center = true, value = function (c) return J.RACE_NAME[c.race] end },
		{ key = "class", name = "Class", left = 100, width = 40, center = true, value = function (c) return J.ClassName(c.class) end },
		{ key = "name", name = "Character", left = NAME_AT, width = 104, value = function (c) return c.name end },
		{ key = "level", name = "Level", first = "down", left = LEVEL_AT, width = 40, center = true, value = function (c) return c.level end },
	}
	for i = 1, PRIMARIES do
		table.insert(columns, { key = "primary" .. i, name = "Primary " .. i, tip = "By profession, then by skill. A gray icon: the character uses nothing that only this profession gives.", left = SKILL_AT + (i - 1) * SKILL_WIDTH, width = SKILL_WIDTH - 6, value = function (c)
			local p = c.primary[i]
			return p and (NAMES[p.id] or "?") .. string.format("%05d", p.value) or nil
		end })
	end
	for i, daily in ipairs(DAILIES) do
		table.insert(columns, { key = "daily" .. daily.skill, name = NAMES[daily.skill] .. " daily", tip = "The first click puts the ones still to do on top.", icon = J.NameIcon(NAMES[daily.skill]), left = DAILY_AT + (i - 1) * 36, width = 30, value = function (c)
			local state = dailyState(c, daily)
			return state == "todo" and 1 or state == "done" and 2 or nil
		end })
	end
	local order = J.CreateOrder(columns)
	local heads = J.CreateColumnHeads(left, order, function () render() end)
	heads:SetPoint("TOPLEFT", left, "TOPLEFT", 0, -6)
	heads:SetPoint("RIGHT", left, "RIGHT", 0, 0)

	local function mark(texture, state)
		setShown(texture, state ~= nil)
		if state then texture:SetTexture(state == "done" and TICK or TODO) end
	end

	-- A profession's icon, gray while nothing only it gives is in use.
	local function skillIcon(texture, c, id)
		local lit = SECONDARY[id] and c.skills[id] ~= nil or usesBonus(c, id)
		texture:SetTexture(J.NameIcon(NAMES[id] or "") or "Interface\\Icons\\INV_Misc_QuestionMark")
		texture:SetDesaturated(not lit)
		texture:SetAlpha(lit and 1 or 0.6)
		return lit
	end

	local rows = J.CreatePool(function ()
		local f = CreateFrame("Button", nil, list.content)
		f:SetHeight(ROW)
		f.chosen = J.CreateSelected(f)
		J.CreateHighlight(f)
		local function cell(left_, width, click)
			local b = CreateFrame("Button", nil, f)
			b:SetSize(width, ROW)
			b:SetPoint("LEFT", f, "LEFT", left_ - 6, 0)
			b:SetScript("OnLeave", function () GameTooltip:Hide() end)
			b:SetScript("OnClick", click or function () f:GetScript("OnClick")(f) end)
			return b
		end
		local function texture(b, size, at)
			local t = b:CreateTexture(nil, "ARTWORK")
			t:SetSize(size, size)
			t:SetPoint(at and "LEFT" or "CENTER", b, at and "LEFT" or "CENTER", at or 0, 0)
			return t
		end
		f.team = cell(8, 48)
		f.team.icon = texture(f.team, 20)
		f.race = cell(58, 40)
		f.race.icon = texture(f.race, 20)
		f.race.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
		f.class = cell(100, 40)
		f.class.icon = texture(f.class, 20)
		f.name = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		f.name:SetPoint("LEFT", f, "LEFT", NAME_AT - 6, 0)
		f.name:SetSize(LEVEL_AT - NAME_AT - 4, 14)
		f.name:SetJustifyH("LEFT")
		f.level = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		f.level:SetPoint("CENTER", f, "LEFT", LEVEL_AT - 6 + 20, 0)
		f.skills, f.dailies = {}, {}
		for i = 1, PRIMARIES do
			local b = cell(SKILL_AT + (i - 1) * SKILL_WIDTH, SKILL_WIDTH - 4, function (self) Journal.OpenRecipe(self.skill) end)
			b.icon = texture(b, 22, 0)
			b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
			b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
			b.text:SetPoint("LEFT", b.icon, "RIGHT", 6, 0)
			f.skills[i] = b
		end
		for i in ipairs(DAILIES) do
			local b = cell(DAILY_AT + (i - 1) * 36, 30)
			b.mark = texture(b, 18)
			b.none = b:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
			b.none:SetPoint("CENTER", b, "CENTER", 0, 0)
			b.none:SetText("-")
			f.dailies[i] = b
		end
		f:SetScript("OnClick", function (self)
			J.Step(pick, self.guid)
		end)
		return f
	end)

	-- right: the character picked
	local right = J.CreateInset(body)
	local area = J.CreateScrollArea(right)
	area:SetPoint("TOPLEFT", right, "TOPLEFT", 10, -10)
	area:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", -28, 8)
	local content = area.content

	local y, column = 0, nil -- column: 1 or 2 in the Character view, nil for the whole width
	local function width()
		local w = area:GetWidth() or 0
		if w < 100 then w = PANEL_WIDTH - 38 end
		return column and w / 2 - 10 or w
	end
	local function place(f, height)
		f:ClearAllPoints()
		f:SetPoint("TOPLEFT", content, column == 2 and "TOP" or "TOPLEFT", column == 2 and 10 or 0, -y)
		f:SetPoint("TOPRIGHT", content, column == 1 and "TOP" or "TOPRIGHT", column == 1 and -10 or 0, -y)
		f:SetHeight(height)
	end

	-- A line: an icon, a name, a figure at the right, and a bar under both when it has one.
	local lines = J.CreatePool(function ()
		local f = CreateFrame("Button", nil, content)
		f.icon = f:CreateTexture(nil, "ARTWORK")
		f.icon:SetSize(22, 22)
		f.icon:SetPoint("LEFT", f, "LEFT", 0, 0)
		f.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
		f.value = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		f.value:SetJustifyH("RIGHT")
		f.text = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		f.text:SetJustifyH("LEFT")
		f.text:SetHeight(16)
		f.mark = f:CreateTexture(nil, "OVERLAY")
		f.mark:SetSize(16, 16)
		f.mark:SetPoint("RIGHT", f.value, "LEFT", -4, 0)
		f.bar = J.CreateBar(f, 5)
		f.bar:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 29, 3)
		f.bar:SetPoint("RIGHT", f, "RIGHT", 0, 0)
		J.CreateHighlight(f, 0.3)
		f:SetScript("OnLeave", function () GameTooltip:Hide() end)
		return f
	end)
	-- opts: icon (a texture, or a function that fills it), value, count { value, max }, mark (dailyState's answer), tip, font, click
	local function addLine(text, opts)
		opts = opts or {}
		local f, up = lines:Get(), opts.count and 5 or 0
		place(f, opts.font and 24 or 28)
		setShown(f.icon, opts.icon ~= nil)
		f.icon:SetDesaturated(false)
		f.icon:SetAlpha(1)
		if type(opts.icon) == "function" then opts.icon(f.icon) elseif opts.icon then f.icon:SetTexture(opts.icon) end
		f.value:SetPoint("RIGHT", f, "RIGHT", 0, up)
		f.value:SetText(opts.value or "")
		f.text:SetFontObject(opts.font or GameFontHighlight)
		f.text:SetPoint("LEFT", f, "LEFT", opts.icon and 29 or 0, up)
		f.text:SetPoint("RIGHT", f.value, "LEFT", opts.mark and -24 or -6, 0)
		f.text:SetText(text)
		mark(f.mark, opts.mark)
		setShown(f.bar, opts.count ~= nil)
		if opts.count then f.bar:SetCount(opts.count[1], opts.count[2]) end
		if opts.tip then J.SetTooltip(f, opts.tip) else f:SetScript("OnEnter", nil) end
		f:SetScript("OnClick", opts.click)
		f:EnableMouse(opts.click ~= nil or opts.tip ~= nil)
		y = y + (opts.font and 24 or 30)
	end

	local function professionLine(c, id)
		local p = c.skills[id]
		addLine(p and NAMES[id] or "|cff999999" .. NAMES[id] .. "|r", { icon = function (t) skillIcon(t, c, id) end, value = p and J.Count(p.value, p.max) or "|cff999999not trained|r", count = { p and p.value or 0, p and p.max or 1 }, tip = "Click to open it.", click = function () Journal.OpenRecipe(id) end })
	end

	-- The bonuses, a card each: all of the same make, so that everything in them stands in line.
	local cards = J.CreatePool(function ()
		local f = J.CreateCard(content)
		f.icon = f:CreateTexture(nil, "ARTWORK")
		f.icon:SetSize(22, 22)
		f.icon:SetPoint("TOPLEFT", f, "TOPLEFT", 8, -8)
		f.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
		f.state = f:CreateTexture(nil, "OVERLAY")
		f.state:SetSize(18, 18)
		f.state:SetPoint("TOPRIGHT", f, "TOPRIGHT", -8, -10)
		f.value = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		f.value:SetPoint("RIGHT", f.state, "LEFT", -5, 0)
		f.text = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		f.text:SetPoint("LEFT", f.icon, "RIGHT", 7, 0)
		f.text:SetPoint("RIGHT", f.value, "LEFT", -6, 0)
		f.text:SetHeight(16)
		f.text:SetJustifyH("LEFT")
		f:EnableMouse(true)
		f:SetScript("OnLeave", function () GameTooltip:Hide() end)
		return f
	end)
	local choices = J.CreatePool(function () return J.CreateItemSlot(content, 28) end)

	local function addCard(c, def, name, value, full, tip)
		local f = cards:Get()
		place(f, 38)
		f.text:SetText(name)
		f.value:SetText(value)
		f.state:SetTexture(full and TICK or "Interface\\RaidFrame\\ReadyCheck-NotReady")
		skillIcon(f.icon, c, def.skill)
		J.SetTooltip(f, tip)
		f:SetScript("OnMouseUp", nil)
		return f
	end

	-- What the profession itself gives: the spell, as the game shows it.
	local function spellCard(c, b, def)
		local spell = def.ranks and def.ranks[math.max(1, b.have)] or def.spell
		local on = b.have > 0
		local f = addCard(c, def, def.name, not on and "|cff999999from skill " .. b.needs .. "|r" or "|cff66ff66" .. (def.ranks and "rank " .. J.Count(b.have, b.of) or "always on") .. "|r", on, function (tip)
			tip:SetHyperlink("spell:" .. spell)
			tip:AddLine("Click to keep it open, shift-click to link it in chat.", 0.6, 0.8, 1, true)
		end)
		f.icon:SetTexture(select(3, GetSpellInfo(spell)) or J.NameIcon(NAMES[def.skill]))
		f:SetScript("OnMouseUp", function ()
			local link = GetSpellLink and GetSpellLink(spell)
			if IsModifiedClick("CHATLINK") then
				if link and not ChatEdit_InsertLink(link) then ChatFrame_OpenChat(link) end
			elseif SetItemRef then
				SetItemRef("spell:" .. spell, link or "", "LeftButton")
			end
		end)
		y = y + 42
	end

	-- One set of a bonus with its count and everything there is to choose from; the ones in use are lit.
	local function setCard(c, b, def, set)
		local n, all, ready = setCount(c, b, set)
		local bare = {}
		if #(set.slots or {}) > 1 then
			for _, slot in ipairs(b.without) do table.insert(bare, SLOTS[slot] or "?") end
		end
		local f = addCard(c, def, set.name, not ready and "|cff999999from skill " .. b.needs .. "|r" or (n >= all and "|cff66ff66" or "|cffff9933") .. J.Count(n, all) .. "|r", ready and n >= all, function (tip)
			tip:AddLine(NAMES[def.skill] .. ": " .. set.name)
			tip:AddLine(def.tip, 1, 1, 1, true)
			if #bare > 0 and ready then tip:AddLine("Without: " .. table.concat(bare, ", "), 1, 0.6, 0.2) end
		end)
		local per, i = math.max(1, math.floor((width() - 40) / 31)), 0
		for _, o in ipairs(D.choices[b.id] or {}) do
			if o.slot == (set.slots and set.slots[1] or 0) then
				local worn = 0
				for _, enchant in ipairs(b.used) do if enchant == o.enchant then worn = worn + 1 end end
				local s = choices:Get()
				s:ClearAllPoints()
				s:SetPoint("TOPLEFT", f, "TOPLEFT", 36 + (i % per) * 31, -36 - math.floor(i / per) * 31)
				s:SetFrameLevel(f:GetFrameLevel() + 2)
				s.choice = o
				s:Set(o.item > 0 and J.ItemIcon(o.item) or select(3, GetSpellInfo(o.spell)) or J.NameIcon(NAMES[def.skill]), worn > 0 and "in" or nil)
				if worn == 0 then s.icon:SetAlpha(0.55) end
				J.SetTooltip(s, function (tip)
					tip:SetHyperlink("enchant:" .. o.spell)
					if o.does ~= "-" then tip:AddLine(o.does, 0.4, 1, 0.4, true) end
					if worn > 0 then tip:AddLine(worn > 1 and "In use " .. worn .. " times." or "In use.", 0.4, 1, 0.4) end
					tip:AddLine("Learned at " .. o.learnAt .. ". Click to open the recipe.", 0.6, 0.8, 1)
				end)
				s:SetScript("OnClick", function () Journal.OpenRecipe(def.skill, o.spell) end)
				i = i + 1
			end
		end
		local height = i > 0 and 42 + math.ceil(i / per) * 31 or 38
		f:SetHeight(height)
		y = y + height + 4
	end

	local function renderCharacter(c, whole)
		lines:Reset()
		cards:Reset()
		choices:Reset()
		y, column = 0, nil
		if not c then
			addLine("No character in this view.")
			area:SetContentHeight(y)
			return
		end
		addLine(J.ClassColored(c.name, c.class) .. "  |cffffffff" .. c.level .. "|r", { font = GameFontNormalLarge })
		y = y + 4
		local top = y
		if whole then column = 1 end
		addLine("Primary professions: " .. #c.primary .. " of " .. D.slots, { font = GameFontNormal })
		for _, p in ipairs(c.primary) do professionLine(c, p.id) end
		y = y + 6
		addLine("Secondary professions", { font = GameFontNormal })
		for _, id in ipairs({ 185, 129, 356 }) do professionLine(c, id) end
		y = y + 6
		if whole then
			addLine("Profession dailies, new ones in " .. duration(math.max(0, D.reset - (GetTime() - D.at))), { font = GameFontNormal })
			for _, daily in ipairs(DAILIES) do
				local state, name, names = dailyState(c, daily), NAMES[daily.skill], {}
				for _, q in ipairs(c.dailies[daily.skill] or {}) do table.insert(names, q.name) end
				local first = c.dailies[daily.skill] and c.dailies[daily.skill][1]
				addLine(name .. (#names > 0 and ": " .. table.concat(names, ", ") or ""), { icon = J.NameIcon(name), mark = state, value = state == "done" and "|cff66ff66done today|r" or state == "todo" and "to do" or "|cff999999from skill " .. daily.value .. ", level " .. daily.level .. "|r",
					click = first and Journal.OpenQuest and function () Journal.OpenQuest(first.id) end or nil, tip = first and "Click to open it in Quests." or nil })
			end
		end
		local under = y
		if whole then y, column = top, 2 end
		addLine("Profession bonuses", { font = GameFontNormal })
		for _, b in ipairs(c.bonuses) do
			local def = BONUSES[b.id]
			for _, set in ipairs(def and def.sets or {}) do setCard(c, b, def, set) end
			if def and not def.sets then spellCard(c, b, def) end
		end
		if #c.bonuses == 0 then addLine("|cff999999None: no primary profession trained.|r") end
		if not c.me then addLine("|cff999999Gear and dailies as of the last save.|r") end
		area:SetContentHeight(math.max(y, under))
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
			setShown(f.chosen, c == chosen)
			f.team.icon:SetTexture(J.FACTION_CREST[c.team])
			f.team.icon:SetTexCoord(unpack(J.FACTION_CREST_COORDS))
			J.SetTooltip(f.team, J.FACTION_NAME[c.team] or "?")
			setShown(f.race, J.RACE_ICON[c.race] ~= nil)
			if J.RACE_ICON[c.race] then
				f.race.icon:SetTexture(J.RaceIconPath(c.race, c.gender))
				J.SetTooltip(f.race, J.RACE_NAME[c.race])
			end
			local coords = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[J.CLASS_FILE[c.class] or ""]
			setShown(f.class, coords ~= nil)
			if coords then
				f.class.icon:SetTexture("Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes")
				f.class.icon:SetTexCoord(unpack(coords))
				J.SetTooltip(f.class, J.ClassName(c.class) or "?")
			end
			f.name:SetText(J.ClassColored(c.name, c.class))
			f.level:SetText(c.level)
			for n, b in ipairs(f.skills) do
				local p = c.primary[n]
				setShown(b, p ~= nil)
				if p then
					b.skill = p.id
					b.lit = skillIcon(b.icon, c, p.id)
					b.text:SetText(p.value)
					J.SetTooltip(b, function (tip)
						tip:AddLine((NAMES[p.id] or "?") .. " " .. J.Count(p.value, p.max))
						if not usesBonus(c, p.id) then tip:AddLine("Uses nothing that only this profession gives.", 1, 0.6, 0.2, true) end
						tip:AddLine("Click to open it.", 0.6, 0.8, 1)
					end)
				end
			end
			for n, b in ipairs(f.dailies) do
				local daily = DAILIES[n]
				local state = dailyState(c, daily)
				mark(b.mark, state)
				setShown(b.none, state == nil)
				J.SetTooltip(b, function (tip)
					tip:AddLine(NAMES[daily.skill] .. " daily")
					tip:AddLine(state == "done" and "Done today:" or state == "todo" and "To do" or "From skill " .. daily.value .. " and level " .. daily.level, 1, 1, 1)
					for _, q in ipairs(c.dailies[daily.skill] or {}) do tip:AddLine(q.name, 0.4, 1, 0.4) end
					tip:AddLine("New ones in " .. duration(math.max(0, D.reset - (GetTime() - D.at))), 0.8, 0.8, 0.8)
				end)
			end
		end
		list:SetContentHeight(#all * (ROW + 2))
		-- The Character view has one character: no list, and the whole page for it.
		local whole = view() == "C"
		setShown(left, not whole)
		right:ClearAllPoints()
		right:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, 0)
		if whole then right:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 0) else right:SetPoint("TOPLEFT", body, "TOPRIGHT", -PANEL_WIDTH, 0) end
		renderCharacter(chosen, whole)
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
	J.On("START_OVER", function () picked = nil end)
	J.On("READY", function () if panel:IsVisible() then load() end end)
	J.On("MASTER_VIEW", function () if panel:IsVisible() then render() end end)
	-- The queue goes on here too: the skills it raises.
	J.On("TOFU_PROFESSIONS_SKILL", function () if panel:IsVisible() then J.Debounce("prof-overview-skill", 2, load) end end)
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

-- Tofu Worldview fork: the Skills card of the Attributes page (TofuStats.lua): everything the game's own Skills window lists, a group for each of its headings (Chris, 2026-12-29). The client's own data; no server side.
--
-- J.CreateSkillsCard(host, changed): card:Draw(width, top) lays it out and returns its height, card:Open() unfolds it for the next drawing; changed() is called when that has to happen again (a skill was learned or raised, or the card was folded).
--
-- Unlearning a profession stays in the game's own window.

local J = Journal

local COLUMNS, GAP = 3, 18
local LANGUAGES = "Languages" -- its heading: every language is known in full, so its number says nothing
local GREEN, RED, GRAY = "ff40ff40", "ffff5a5a", "ff9d9d9d"
-- The skills with a page on the Professions tab, by the name the client gives them.
local PROFESSION = {
	Alchemy = 171, Blacksmithing = 164, Cooking = 185, Enchanting = 333, Engineering = 202, ["First Aid"] = 129, Fishing = 356, Herbalism = 182, Inscription = 773, Jewelcrafting = 755, Leatherworking = 165, Mining = 186, Skinning = 393, Tailoring = 197,
}

-- The groups in the game's order: { name, skills = { { name, rank, most, bonus, tip, plain } } }. The client leaves out what is under a folded heading of its own window, so those are opened first, and stay open: folding them again would tell every listener that the skills changed, each time.
local function readSkills()
	local i = 1
	while i <= (GetNumSkillLines() or 0) do
		local _, header, open = GetSkillLineInfo(i)
		if header and not open then ExpandSkillHeader(i) end
		i = i + 1
	end
	local groups = {}
	for at = 1, GetNumSkillLines() or 0 do
		local name, header, _, rank, extra, bonus, most, _, _, _, _, _, tip = GetSkillLineInfo(at)
		if header then
			table.insert(groups, { name = name, skills = {} })
		elseif name and #groups > 0 then
			local group = groups[#groups]
			table.insert(group.skills, { name = name, rank = (rank or 0) + (extra or 0), bonus = bonus or 0, most = most or 0, tip = tip, plain = (most or 0) <= 1 or group.name == LANGUAGES })
		end
	end
	for at = #groups, 1, -1 do if #groups[at].skills == 0 then table.remove(groups, at) end end
	return groups
end
J.ReadSkills = readSkills -- tools/skills_test.lua

local function amount(s)
	if s.plain then return "" end
	local bonus = s.bonus ~= 0 and " |c" .. (s.bonus > 0 and GREEN .. "(+" or RED .. "(") .. s.bonus .. ")|r" or ""
	return s.rank .. bonus .. " |c" .. GRAY .. "/ " .. s.most .. "|r"
end

local function hover(self)
	local s = self.skill
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	GameTooltip:SetText(s.name, 1, 0.82, 0)
	if s.tip and s.tip ~= "" then GameTooltip:AddLine(s.tip, 1, 1, 1, 1) end
	if not s.plain then GameTooltip:AddDoubleLine("Skill", amount(s), 0.8, 0.8, 0.8, 1, 1, 1) end
	if PROFESSION[s.name] then GameTooltip:AddLine("Click to open it on the Professions tab.", 0.6, 0.6, 0.6) end
	GameTooltip:Show()
end

function J.CreateSkillsCard(host, changed)
	local card = CreateFrame("Frame", nil, host)
	card:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
	card:SetBackdropBorderColor(0.75, 0.62, 0.35, 1)
	local function saved()
		JournalCharDB.skills = JournalCharDB.skills or {}
		return JournalCharDB.skills
	end

	local head = CreateFrame("Button", nil, card)
	head:SetPoint("TOPLEFT", card, "TOPLEFT", 6, -6)
	head:SetPoint("RIGHT", card, "RIGHT", -6, 0)
	head:SetHeight(22)
	head.caret = head:CreateTexture(nil, "ARTWORK")
	head.caret:SetSize(J.CARET_SIZE, J.CARET_SIZE)
	head.caret:SetPoint("LEFT", head, "LEFT", 4, 0)
	head.title = head:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	head.title:SetPoint("LEFT", head.caret, "RIGHT", 6, 0)
	head.title:SetText("Skills")
	J.CreateHighlight(head)
	head:SetScript("OnClick", function ()
		PlaySound("igMainMenuOptionCheckBoxOn")
		saved().folded = not saved().folded or nil
		changed()
	end)

	local names = J.CreatePool(function ()
		local t = card:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		t:SetJustifyH("LEFT")
		t.rule = card:CreateTexture(nil, "ARTWORK")
		t.rule:SetTexture(0.75, 0.62, 0.35, 0.3)
		t.rule:SetHeight(1)
		t:SetHeight(12)
		return t
	end)
	local cells = J.CreatePool(function ()
		local b = CreateFrame("Button", nil, card)
		b.amount = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		b.amount:SetPoint("TOPRIGHT", b, "TOPRIGHT", -2, -3)
		b.name = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		b.name:SetPoint("TOPLEFT", b, "TOPLEFT", 2, -3)
		b.name:SetHeight(12)
		b.name:SetJustifyH("LEFT")
		b.bar = J.CreateBar(b, 5)
		b.bar:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 2, 3)
		b.bar:SetPoint("RIGHT", b, "RIGHT", -2, 0)
		J.CreateHighlight(b)
		b:SetScript("OnEnter", hover)
		b:SetScript("OnLeave", function () GameTooltip:Hide() end)
		b:SetScript("OnClick", function (self)
			local skill = PROFESSION[self.skill.name]
			if skill then
				GameTooltip:Hide()
				Journal.OpenRecipe(skill)
			end
		end)
		return b
	end)

	function card:IsOpen() return not saved().folded end
	function card:Open() saved().folded = nil end

	local groups -- what was read last
	function card:Draw(width, top)
		self:ClearAllPoints()
		self:SetPoint("TOPLEFT", host, "TOPLEFT", 0, -top)
		self.top = top
		-- With the game's own Skills window open, its folds are the player's.
		if not groups or not (SkillFrame and SkillFrame:IsVisible()) then groups = readSkills() end
		names:Reset()
		cells:Reset()
		for _, t in ipairs(names.items) do t.rule:Hide() end
		local open, y = not saved().folded, 32
		J.SetCaret(head.caret, open)
		local each = math.floor((width - 24 - GAP * (COLUMNS - 1)) / COLUMNS)
		for _, group in ipairs(open and groups or {}) do
			local t = names:Get()
			t.rule:Show()
			t.rule:ClearAllPoints()
			t.rule:SetPoint("TOPLEFT", card, "TOPLEFT", 12, -y)
			t.rule:SetPoint("RIGHT", card, "RIGHT", -12, 0)
			t:ClearAllPoints()
			t:SetPoint("TOPLEFT", card, "TOPLEFT", 12, -(y + 6))
			t:SetText(group.name)
			y = y + 22
			for first = 1, #group.skills, COLUMNS do
				local tall = 0
				for i = 0, COLUMNS - 1 do
					local s = group.skills[first + i]
					if s then
						local b = cells:Get()
						b.skill = s
						b:ClearAllPoints()
						b:SetPoint("TOPLEFT", card, "TOPLEFT", 12 + i * (each + GAP), -y)
						b:SetSize(each, s.plain and 18 or 26)
						b.amount:SetText(amount(s))
						b.name:SetText(s.name)
						b.name:SetWidth(math.max(40, each - 12 - (b.amount:GetStringWidth() or 0)))
						J.SetShown(b.bar, not s.plain)
						b.bar:SetCount(s.rank, s.most)
						tall = math.max(tall, s.plain and 18 or 26)
					end
				end
				y = y + tall
			end
			y = y + 6
		end
		local height = open and y + 6 or 34
		self:SetSize(width, height)
		return height
	end

	local watch = CreateFrame("Frame", nil, card)
	watch:RegisterEvent("SKILL_LINES_CHANGED")
	watch:SetScript("OnEvent", function () if card:IsVisible() then J.Debounce("tofu-skills", 0.3, function () if card:IsVisible() then changed() end end) end end)
	return card
end

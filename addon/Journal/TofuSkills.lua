-- Tofu Worldview fork: the Skills card of the Attributes page (TofuStats.lua): everything the game's own Skills window lists, a group for each of its headings (Chris, 2026-12-29). The client's own data; no server side.
--
-- J.CreateSkillsCard(host, changed): card:Draw(width, top) lays it out and returns its height, card:Unfold() opens it for the next drawing; changed() is called when that has to happen again (a skill was learned or raised, or the card was folded).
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
	local groups -- what was read last
	local card = J.CreateListCard(host, "All Skills", {
		saved = function ()
			JournalCharDB.skills = JournalCharDB.skills or {}
			return JournalCharDB.skills
		end,
		names = function ()
			local names = {}
			for i, group in ipairs(groups or {}) do names[i] = group.name end
			return names
		end,
		changed = changed, tip = "Search your skills by name.",
	})
	local content = card.content

	local cells = J.CreatePool(function ()
		local b = CreateFrame("Button", nil, content)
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

	function card:Draw(width, top)
		self:ClearAllPoints()
		self:SetPoint("TOPLEFT", host, "TOPLEFT", 0, -top)
		self.top = top
		-- With the game's own Skills window open, its folds are the player's.
		if not groups or not (SkillFrame and SkillFrame:IsVisible()) then groups = readSkills() end
		cells:Reset()
		local open, y = self:Begin(width)
		local want, listed, all = open and self:Want() or "", 0, 0
		local each = math.floor((width - 24 - GAP * (COLUMNS - 1)) / COLUMNS)
		for _, group in ipairs(groups) do
			local found = {}
			for _, s in ipairs(group.skills) do
				all = all + 1
				if want == "" or (s.name .. " " .. group.name):lower():find(want, 1, true) then table.insert(found, s) end
			end
			listed = listed + #found
			local shown = false
			if open and #found > 0 then shown, y = self:Section(group.name, #found, y + 4) end
			for first = 1, shown and #found or 0, COLUMNS do
				local tall = 0
				for i = 0, COLUMNS - 1 do
					local s = found[first + i]
					if s then
						local b = cells:Get()
						b.skill = s
						b:ClearAllPoints()
						b:SetPoint("TOPLEFT", content, "TOPLEFT", 4 + i * (each + GAP), -y)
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
		end
		return self:Finish(y, listed .. " of " .. all)
	end

	local watch = CreateFrame("Frame", nil, card)
	watch:RegisterEvent("SKILL_LINES_CHANGED")
	watch:SetScript("OnEvent", function () if card:IsVisible() then J.Debounce("tofu-skills", 0.3, function () if card:IsVisible() then changed() end end) end end)
	return card
end

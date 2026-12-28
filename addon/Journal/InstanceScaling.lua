-- Tofu Worldview fork: the modes of an instance's page: the short label of each, the button beside the instance's name with its menu, and the pop-up that says what the number of players does to the enemies (mod-dynamic-scaling, read from the server with INSG).
--
-- J.ModeLabel(inst, variant): "5-10M" for a dungeon that is made for 5 and lets in 10, "1-25M" for a raid, with "HC" for a heroic one.
-- J.ScaleNow(scale): what the numbers are multiplied with for the group as it is, as J.CreateBossView takes it; nil where nothing changes them.
-- J.CreateModeButton(parent, pick) has button.Set(inst, variant, tier); pick(variant) runs when another mode is chosen. J.ToggleScaling() opens and closes the pop-up, which reads J.ctx.

local J = Journal

local WIDTH, HEIGHT, PLOT = 372, 292, 80
local BAR_COLOR, NOW_COLOR = { 0.45, 0.36, 0.2 }, { 1, 0.82, 0 }

local function isHeroic(inst, variant)
	return variant.id < 100 and variant.difficulty >= (inst.raid and 2 or 1)
end

function J.ModeLabel(inst, variant)
	local most = variant.players or 0
	if most == 0 then return variant.label end
	local raid = inst.raid and most ~= 15 -- Upper Blackrock Spire is a raid here, on a dungeon's map
	return (not raid and most > 5 and "5" or "1") .. "-" .. most .. "M" .. (isHeroic(inst, variant) and " HC" or "")
end

function J.ScaleNow(scale)
	if not scale then return nil end
	local players = math.max(1, math.min(scale.now, scale.most))
	local row = scale.rows[players]
	return row and { players = players, madeFor = scale.madeFor, health = row.health, damage = row.damage, mana = row.mana } or nil
end

-----------------------------------------
-- the pop-up

local pop = CreateFrame("Frame", "JournalScalingFrame", J.pageArea)
pop:SetFrameStrata("DIALOG")
pop:SetSize(WIDTH, HEIGHT)
pop:EnableMouse(true)
pop:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark", edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", tile = true, tileSize = 32, edgeSize = 24, insets = { left = 6, right = 6, top = 6, bottom = 6 } })
pop:Hide()
local title = pop:CreateFontString(nil, "OVERLAY", "GameFontNormal")
title:SetPoint("TOPLEFT", pop, "TOPLEFT", 16, -16)
title:SetPoint("RIGHT", pop, "RIGHT", -36, 0)
title:SetHeight(14)
title:SetJustifyH("LEFT")
local close = CreateFrame("Button", nil, pop, "UIPanelCloseButton")
close:SetPoint("TOPRIGHT", pop, "TOPRIGHT", -4, -4)
close:SetScript("OnClick", function () pop:Hide() end)

local function percent(x) return math.floor(100 * x + 0.5) .. "%" end -- own: a multiplier, no completion

local fight -- the picked boss's numbers, or nil
local function bossLine(tip, factors)
	local ctx = J.ctx
	if not fight or not ctx.boss then return end
	local names = {}
	for _, n in pairs(fight) do if not n.add then table.insert(names, n) end end
	table.sort(names, function (a, b) return a.name < b.name end)
	if #names == 0 then return end
	tip:AddLine(" ")
	for _, n in ipairs(names) do
		tip:AddDoubleLine(n.name, J.Number(n.health * factors.health) .. " health", 1, 0.82, 0, 1, 1, 1)
		if n.hitHigh > 0 then tip:AddDoubleLine("Auto Attack", J.FightHits(n, factors.damage), 0.8, 0.8, 0.8, 1, 1, 1) end
	end
end

local lines = J.CreatePool(function ()
	local r = CreateFrame("Frame", nil, pop)
	r:SetSize(WIDTH - 28, 18)
	r:EnableMouse(true)
	r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	r.name:SetPoint("LEFT", r, "LEFT", 4, 0)
	r.name:SetTextColor(0.8, 0.8, 0.8)
	r.value = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	r.value:SetPoint("RIGHT", r, "RIGHT", -4, 0)
	J.CreateHighlight(r, 0.15)
	J.SetTooltip(r, function (tip, self)
		tip:SetText(self.title, 1, 0.82, 0)
		tip:AddLine(self.tip, 1, 1, 1, true)
		if self.factors then bossLine(tip, self.factors) end
	end)
	return r
end)

local plotTitle = pop:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
plotTitle:SetPoint("BOTTOMLEFT", pop, "BOTTOMLEFT", 18, 36 + PLOT)
local bars = J.CreatePool(function ()
	local b = CreateFrame("Frame", nil, pop)
	b:SetHeight(PLOT + 14)
	b:EnableMouse(true)
	b.fill = b:CreateTexture(nil, "ARTWORK")
	b.fill:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 1, 14)
	b.fill:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -1, 14)
	b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	b.text:SetPoint("BOTTOM", b, "BOTTOM", 0, 0)
	J.CreateHighlight(b, 0.15)
	J.SetTooltip(b, function (tip, self)
		tip:SetText(self.players .. (self.players == 1 and " player" or " players"), 1, 0.82, 0)
		tip:AddDoubleLine("Enemy health", percent(self.factors.health), 1, 1, 1, 1, 1, 1)
		tip:AddDoubleLine("Enemy damage", percent(self.factors.damage), 1, 1, 1, 1, 1, 1)
		bossLine(tip, self.factors)
	end)
	return b
end)

local STOCK = { health = 1, damage = 1, mana = 1 }

local function draw()
	local ctx, y = J.ctx, -40
	local inst, variant, scale = ctx.inst, ctx.variant, ctx.scale
	if not inst or not variant then return end
	title:SetText(inst.name .. ", " .. J.ModeLabel(inst, variant))
	lines:Reset()
	bars:Reset()
	plotTitle:SetText("")
	local function line(name, value, tip, factors)
		local r = lines:Get()
		r.title, r.tip, r.factors = name, tip, factors
		r.name:SetText(name)
		r.value:SetText(value)
		r:SetPoint("TOPLEFT", pop, "TOPLEFT", 14, y)
		y = y - 18
	end
	if not scale then
		line("Loading...", "", "The server hasn't answered yet.")
		return
	end
	local now = J.ScaleNow(scale)
	local players = math.max(1, math.min(scale.now, scale.most))
	line("Made for", scale.madeFor .. " players", now and "With this many, enemies are as strong as the game made them." or "How many players the game made it for.", STOCK)
	line("Open to", "1 to " .. scale.most .. " players", "How many can be inside at once.")
	line("Your group now", scale.now .. (scale.now == 1 and " player" or " players"), (scale.inside and "Everyone inside with you." or "The members of your group who are online. Once you are inside, everyone in there counts.") .. " Bots count, game masters don't.", now or STOCK)
	if now then
		local green = function (x) return x == 1 and percent(x) or "|cff40ff40" .. percent(x) .. "|r" end
		line("Enemy health", green(now.health), "For your group as it is now, against the players it was made for.", now)
		line("Enemy damage", green(now.damage), "Hits, spells, and damage over time, for your group as it is now. Damage that is a share of your health stays the same.", now)
		line("Enemy mana", green(now.mana), "For your group as it is now.", now)
		line("Levels and armor", "never change", "The number of players changes only health, mana, and damage.")
		local top = 0
		for _, f in pairs(scale.rows) do top = math.max(top, f.health) end
		plotTitle:SetText("Enemy health by number of players")
		local each = (WIDTH - 36) / scale.most
		for n = 1, scale.most do
			local f = scale.rows[n]
			if f then
				local b = bars:Get()
				b.players, b.factors = n, f
				b:SetWidth(each)
				b:SetPoint("BOTTOMLEFT", pop, "BOTTOMLEFT", 18 + (n - 1) * each, 16)
				b.fill:SetHeight(math.max(2, PLOT * f.health / top))
				b.fill:SetTexture(unpack(n == players and NOW_COLOR or BAR_COLOR))
				b.text:SetText((scale.most <= 15 or n == 1 or n % 5 == 0) and n or "")
			end
		end
	else
		line("Enemies", "always the same", inst.raid and "Raids don't change with the number of players." or "This dungeon doesn't change with the number of players.", STOCK)
	end
	pop:SetHeight(now and HEIGHT or 40 - y + 16 - 40)
end

-- Draws it again when it is open, after J.ctx changed.
function J.RefreshScaling()
	if not pop:IsShown() then return end
	local ctx = J.ctx
	local inst, boss, variant = ctx.inst, ctx.boss, ctx.variant
	fight = nil
	if boss and inst and variant then
		J.LoadFight("INSN", { inst.id, boss.key, variant.id }, function (result)
			if J.ctx.boss == boss and J.ctx.variant == variant then fight = result end
		end)
	end
	draw()
end

function J.ToggleScaling(anchor)
	if pop:IsShown() then pop:Hide() return end
	pop:ClearAllPoints()
	pop:SetPoint("TOPLEFT", anchor or J.pageArea, "TOPRIGHT", anchor and 10 or 0, 0)
	pop:Show()
	J.RefreshScaling()
end
function J.HideScaling() pop:Hide() end

-----------------------------------------
-- the button beside the name

function J.CreateModeButton(parent, pick)
	local host = CreateFrame("Frame", nil, parent)
	host:SetSize(96, 22)
	local inst, variant, tier
	local one = J.CreateButton(host, "", 96, 22)
	one:SetPoint("TOPLEFT", host, "TOPLEFT", 0, 0)
	one:SetScript("OnClick", function () J.ToggleScaling(parent) end)
	local many = J.CreateDropdown(host, 96, function ()
		local items = {}
		for _, v in ipairs(J.VariantsFor(inst, tier)) do
			table.insert(items, { text = J.ModeLabel(inst, v) .. "  |cffb0b0b0" .. v.label .. "|r" .. (J.IsLocked(v) and "  " .. J.StageTag(v.reqState) or ""), checked = v.id == variant.id, func = function () pick(v) end })
		end
		table.insert(items, { text = "What the number of players does", notCheckable = true, func = function () J.HideScaling() J.ToggleScaling(parent) end })
		return items
	end)
	many:SetPoint("TOPLEFT", host, "TOPLEFT", 0, 0)
	for _, b in ipairs({ one, many }) do
		J.SetTooltip(b, function (tip)
			tip:SetText(variant.label, 1, 0.82, 0)
			tip:AddLine(b == one and "Click to see what the number of players does." or "Click to pick a difficulty, or to see what the number of players does.", 1, 1, 1, true)
		end)
	end
	function host.Set(i, v, t)
		inst, variant, tier = i, v, t
		local several = #J.VariantsFor(inst, tier) > 1
		J.SetShown(one, not several)
		J.SetShown(many, several)
		local b = several and many or one
		b:SetText(J.ModeLabel(inst, variant))
	end
	return host
end

-- The group changed: what is on screen asks again.
local watcher = CreateFrame("Frame")
for _, event in ipairs({ "PARTY_MEMBERS_CHANGED", "RAID_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD" }) do watcher:RegisterEvent(event) end
watcher:SetScript("OnEvent", function () J.Debounce("scaling", 4, function () J.Fire("GROUP_SIZE") end) end)

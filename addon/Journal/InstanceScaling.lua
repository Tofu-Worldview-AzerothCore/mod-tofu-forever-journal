-- Tofu Worldview fork: the modes of an instance's page and what the number of players does to its enemies (mod-dynamic-scaling, read from the server with INSG): the short label of each mode, the button on the instance's card with its menu, and the ramp with a slider, which is on Overview and in the button's pop-up.
--
-- J.ModeLabel(inst, variant): "1-10M" for a dungeon that lets in 10, "1-25M" for a raid, with "HC" for a heroic one.
-- J.Players(scale): the number of players looked at (J.ctx.players, or the group's own), and the group's own. J.LookAtPlayers(n) picks one and fires PLAYERS; nil goes back to the group's.
-- J.ScaleNow(scale): what the numbers are multiplied with for the players looked at, as J.CreateBossView takes it; nil where nothing changes them.
-- J.CreateRamp(parent, width): enemy health by number of players, green for the group's own number and yellow for another one that is looked at, with a dashed line at the number the game made it for. ramp:Draw(scale) draws it; J.RAMP_HEIGHT is its height.
-- J.CreateModeButton(parent, pick) has button.Set(inst, variant, tier, scale); pick(variant) runs when another mode is chosen. J.ToggleScaling() opens and closes the pop-up, which reads J.ctx; J.RefreshScaling() draws it again, J.HideScaling() closes it.

local J = Journal

local GREEN, YELLOW, GROUND = { 0.25, 1, 0.25 }, { 1, 0.82, 0 }, { 0.23, 0.19, 0.13 }
local FULL_STRENGTH = "always at full strength, however many players are inside."

local function isHeroic(inst, variant)
	return variant.id < 100 and variant.difficulty >= (inst.raid and 2 or 1)
end

function J.ModeLabel(inst, variant)
	local most = variant.players or 0
	if most == 0 then return variant.label end
	return "1-" .. most .. "M" .. (isHeroic(inst, variant) and " HC" or "")
end

function J.PlayersText(n) return n .. (n == 1 and " player" or " players") end

function J.Players(scale)
	local own = math.max(1, math.min(scale.now, scale.most))
	return math.max(1, math.min(J.ctx.players or own, scale.most)), own
end

function J.LookAtPlayers(n)
	if J.ctx.players == n then return end
	J.ctx.players = n
	J.Fire("PLAYERS")
end

function J.ScaleNow(scale)
	if not scale then return nil end
	local players, own = J.Players(scale)
	local row = scale.rows[players]
	return row and { players = players, own = players == own, madeFor = scale.madeFor, health = row.health, damage = row.damage, mana = row.mana } or nil
end

-- What a mode that doesn't change says in place of the ramp.
function J.FullStrengthText(inst)
	return (inst.raid and "Raids are " or "This dungeon is ") .. FULL_STRENGTH
end

-----------------------------------------
-- the ramp

J.RAMP_HEIGHT = 112
local PLOT, PLOT_TOP, COLUMNS, SIDE = 42, 24, 60, 16 -- SIDE: the slider's knob stops this far from its ends

function J.CreateRamp(parent, width)
	local ramp = CreateFrame("Frame", nil, parent)
	ramp:SetSize(width, J.RAMP_HEIGHT)
	local room = width - 2 * SIDE
	local head = CreateFrame("Frame", nil, ramp)
	head:SetPoint("TOPLEFT", ramp, "TOPLEFT", 0, 0)
	head:SetSize(width, PLOT_TOP + PLOT)
	head:EnableMouse(true)
	local who = head:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	who:SetPoint("TOPLEFT", head, "TOPLEFT", 4, -4)
	local percent = head:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	percent:SetPoint("TOPRIGHT", head, "TOPRIGHT", -4, -2)
	J.SetTooltip(head, function (tip)
		local s = J.ScaleNow(ramp.scale)
		if not s then return end
		local function part(x) return math.floor(100 * x + 0.5) .. "%" end -- own: a multiplier, no completion
		tip:SetText("Enemies for " .. J.PlayersText(s.players), 1, 0.82, 0)
		tip:AddDoubleLine("Health", part(s.health), 1, 1, 1, 1, 1, 1)
		tip:AddDoubleLine("Damage", part(s.damage), 1, 1, 1, 1, 1, 1)
		tip:AddDoubleLine("Mana", part(s.mana), 1, 1, 1, 1, 1, 1)
		tip:AddLine("Of what the game made for " .. J.PlayersText(s.madeFor) .. ". Bots count as players, game masters don't. Levels, armor, and damage that is a share of your health never change.", 0.8, 0.8, 0.8, true)
	end)

	local columns = {}
	for i = 1, COLUMNS do
		local t = head:CreateTexture(nil, "ARTWORK")
		t:SetPoint("BOTTOMLEFT", head, "BOTTOMLEFT", SIDE + (i - 1) * room / COLUMNS, 0)
		t:SetWidth(room / COLUMNS)
		columns[i] = t
	end
	local dashes = {}
	for i = 1, 6 do
		dashes[i] = head:CreateTexture(nil, "OVERLAY")
		dashes[i]:SetTexture(0.85, 0.8, 0.7, 0.9)
		dashes[i]:SetSize(1, 4)
	end
	local function post(color)
		local t = head:CreateTexture(nil, "OVERLAY")
		t:SetTexture(color[1], color[2], color[3], 1)
		t:SetSize(3, PLOT)
		return t
	end
	local home, picked = post(GREEN), post(YELLOW)

	local slider = CreateFrame("Slider", J.UniqueName("Slider"), ramp, "OptionsSliderTemplate")
	slider:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -4)
	slider:SetSize(width, 17)
	slider:SetValueStep(1)
	for _, part in ipairs({ "Text", "Low", "High" }) do
		local fs = _G[slider:GetName() .. part]
		if fs then fs:SetText("") end
	end
	local setting = false
	slider:SetScript("OnValueChanged", function (_, value)
		if setting or not ramp.scale then return end
		local n = math.floor(value + 0.5)
		local _, own = J.Players(ramp.scale)
		J.LookAtPlayers(n ~= own and n or nil)
	end)
	ramp.slider = slider
	local marks = J.CreatePool(function ()
		local b = CreateFrame("Button", nil, ramp)
		b:SetSize(22, 14)
		b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		b.text:SetPoint("CENTER", b, "CENTER", 0, 0)
		b:SetScript("OnClick", function (self) slider:SetValue(self.players) end)
		return b
	end)

	function ramp:Draw(scale)
		self.scale = scale
		local players, own = J.Players(scale)
		local most, top = scale.most, 0
		for _, f in pairs(scale.rows) do top = math.max(top, f.health) end
		local function healthAt(x)
			local a = math.max(1, math.min(most, math.floor(x)))
			local b = math.min(most, a + 1)
			local low, high = scale.rows[a], scale.rows[b]
			return low and high and low.health + (high.health - low.health) * (x - a) or 0
		end
		local function placeOf(n) return SIDE + (n - 1) / math.max(1, most - 1) * room end
		local color = players == own and GREEN or YELLOW
		for i, t in ipairs(columns) do
			local n = 1 + (most - 1) * (i - 0.5) / COLUMNS
			t:SetHeight(math.max(1, PLOT * healthAt(n) / math.max(0.001, top)))
			if n <= players then t:SetTexture(color[1] * 0.55, color[2] * 0.55, color[3] * 0.55, 1) else t:SetTexture(GROUND[1], GROUND[2], GROUND[3], 1) end
		end
		local function stand(t, n, up)
			t:ClearAllPoints()
			t:SetPoint("BOTTOM", head, "BOTTOMLEFT", placeOf(n), up or 0)
		end
		for i, t in ipairs(dashes) do stand(t, math.min(scale.madeFor, most), (i - 1) * 7) end
		stand(home, own)
		stand(picked, players)
		J.SetShown(picked, players ~= own)
		who:SetText(J.PlayersText(players))
		who:SetTextColor(unpack(color))
		local row = scale.rows[players]
		percent:SetText(row and math.floor(100 * row.health + 0.5) .. "%" or "") -- own: a multiplier, no completion
		percent:SetTextColor(unpack(color))
		setting = true
		slider:SetMinMaxValues(1, most)
		if slider:GetValue() ~= players then slider:SetValue(players) end
		setting = false
		marks:Reset()
		local step = most <= 10 and 1 or 5
		for n = 1, most do
			if n == 1 or n % step == 0 then
				local b = marks:Get()
				b.players = n
				b:ClearAllPoints()
				b:SetPoint("TOP", ramp, "TOPLEFT", placeOf(n), -PLOT_TOP - PLOT - 22)
				b.text:SetText(n)
				if n == players then b.text:SetTextColor(unpack(color)) elseif n == own then b.text:SetTextColor(unpack(GREEN)) else b.text:SetTextColor(0.73, 0.68, 0.59) end
			end
		end
	end
	return ramp
end

-----------------------------------------
-- the pop-up

local WIDTH = 380
local pop = CreateFrame("Frame", "JournalScalingFrame", J.pageArea)
pop:SetFrameStrata("DIALOG")
pop:SetWidth(WIDTH)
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
local note = pop:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
note:SetPoint("TOPLEFT", pop, "TOPLEFT", 16, -40)
note:SetWidth(WIDTH - 32)
note:SetJustifyH("LEFT")
local ramp = J.CreateRamp(pop, WIDTH - 32)
ramp:SetPoint("TOPLEFT", pop, "TOPLEFT", 16, -40)

function J.RefreshScaling()
	if not pop:IsShown() then return end
	local inst, variant, scale = J.ctx.inst, J.ctx.variant, J.ctx.scale
	if not inst or not variant then return end
	title:SetText(inst.name .. ", " .. J.ModeLabel(inst, variant))
	local scales = scale and next(scale.rows) ~= nil or false
	J.SetShown(ramp, scales)
	note:SetText(scales and "" or scale and J.FullStrengthText(inst) or J.LoadingText())
	if scales then ramp:Draw(scale) end
	pop:SetHeight(scales and 40 + J.RAMP_HEIGHT + 14 or 86)
end

function J.ToggleScaling(anchor)
	if pop:IsShown() then pop:Hide() return end
	pop:ClearAllPoints()
	pop:SetPoint("TOPLEFT", anchor or J.pageArea, anchor and "TOPRIGHT" or "TOPLEFT", anchor and 10 or 0, 0)
	pop:Show()
	J.RefreshScaling()
end
function J.HideScaling() pop:Hide() end

-----------------------------------------
-- the button on the card

local BUTTON = 122

function J.CreateModeButton(parent, pick)
	local host = CreateFrame("Frame", nil, parent)
	host:SetSize(BUTTON, 22)
	local inst, variant, tier
	local one = J.CreateButton(host, "", BUTTON, 22)
	one:SetPoint("TOPLEFT", host, "TOPLEFT", 0, 0)
	one:SetScript("OnClick", function () J.ToggleScaling(parent) end)
	local many = J.CreateDropdown(host, BUTTON, function ()
		local items = {}
		for _, v in ipairs(J.VariantsFor(inst, tier)) do
			table.insert(items, { text = J.ModeLabel(inst, v) .. "  |cffb0b0b0" .. v.label .. "|r" .. (J.IsLocked(v) and "  " .. J.StageTag(v.reqState) or ""), checked = v.id == variant.id, func = function () pick(v) end })
		end
		table.insert(items, { text = "Scaling", notCheckable = true, func = function () J.HideScaling() J.ToggleScaling(parent) end })
		return items
	end)
	many:SetPoint("TOPLEFT", host, "TOPLEFT", 0, 0)
	for _, b in ipairs({ one, many }) do
		J.SetTooltip(b, function (tip)
			tip:SetText(variant.label, 1, 0.82, 0)
			tip:AddLine(b == one and "Click for the scaling." or "Click to pick a difficulty, or for the scaling.", 1, 1, 1, true)
		end)
	end
	function host.Set(i, v, t, scale)
		inst, variant, tier = i, v, t
		local several = #J.VariantsFor(inst, tier) > 1
		J.SetShown(one, not several)
		J.SetShown(many, several)
		local scales = scale and next(scale.rows) ~= nil
		local text = J.ModeLabel(inst, variant) .. (scales and ", " .. J.PlayersText((J.Players(scale))) or "")
		local b, width = several and many or one, BUTTON
		b:SetText(text)
		local fs = b:GetFontString()
		if fs then width = math.max(72, (fs:GetStringWidth() or 90) + (several and 34 or 22)) end
		b:SetWidth(width)
		host:SetWidth(width)
	end
	return host
end

J.On("PLAYERS", function () J.RefreshScaling() end)

-- The group changed: what is on screen asks again.
local watcher = CreateFrame("Frame")
for _, event in ipairs({ "PARTY_MEMBERS_CHANGED", "RAID_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD" }) do watcher:RegisterEvent(event) end
watcher:SetScript("OnEvent", function () J.Debounce("scaling", 4, function () J.Fire("GROUP_SIZE") end) end)

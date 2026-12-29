-- The Journal's core: what a fight is, for every page that has a boss: its own defenses, its melee hit and abilities with their numbers, and the creatures that come with it. The instance page (Instance.lua, Overview.lua) and World Bosses (TofuBounty.lua) use it. The numbers come from the server (INSN and INSC, src/JournalTofuInstance.cpp), always for the players the mode is made for, and the page says what to multiply them with (INSG).
--
-- J.CreateBossView(parent) fills parent with a detail panel (CoreDetail.lua). view.Show(spec) draws it:
--   key       what it is about: another one starts at the top
--   title (or nil), notes = { { text, color }, ... }     over everything
--   before(d)  draws more of the page's own under the notes, with the panel's calls and view.Fact(name, value, tip(tooltip), color, go()): a row as Health and Armor have, gold and with a click when go is given
--   units     what J.LoadAbilities gave, or nil while it loads; failed = true: it couldn't be loaded
--   fight     what J.LoadFight gave, or nil without numbers
--   times     what J.LoadFightTimes gave, or nil
--   phase     one of its phases, picked: of that creature only what it does then is listed
--   scale     { players, own, madeFor, health, damage, mana }, or nil: the numbers as they are. own: this is how many the group has, and the changed numbers are green; yellow for another number that is looked at
--   pick(creature), picked       a click on a creature's name, for its model, and the one that is shown
-- J.CreatePhaseBar(parent, pick) is the strip for a fight's phases, or, for a boss without any, its health with a mark where it does something. bar.Set(times, units, picked) draws it and says whether there is anything to show; pick(phase or nil) runs at a click.
-- J.CreateBossStage(parent, o) fills parent with the middle of such a page: the model or a map, a button that swaps them, and the strip under them. o = { pick(phase or nil), swap(), small = a frame of the page's own in the corner beside the model (without one the corner is empty) }. stage.host is the frame a page's map lies on.
--   o.card = a frame under the stage that the small model fills, always, with a button on it in place of the corner's; o.under, o.laid(any) = the frame at whose top the strip lies then, and what runs when it comes or goes
--   stage.Show({ name, creature (nil: no model), locked, map = there is a map, model = the model is wanted large })   returns whether the page's map shows
--   stage.Phases(times, units, picked)                              draws the strip, or takes it away without anything to show
-- J.CreateSwitch(parent, pick): a few choices side by side, of which one is on. switch:Set({ { key, text, tip }, ... }, on) shows them; pick(key) runs at a click.
-- J.CreateBossTabs(parent, names, open): the tabs over the right side; names = { [button's key] = text }. tabs.Set(list, selected) shows some: list = { { button's key, what it opens } }; open(what) runs at a click.
-- J.FightHits(unit, factor) and J.FightAmount(from, to, factor) write a hit as the view does, for a hover.

local J = Journal
local TAG = J.TAG

local GREY, GOLD = { 0.62, 0.62, 0.62 }, { 1, 0.82, 0 }
local GREEN, YELLOW, ENRAGE = "|cff40ff40", "|cffffd200", "|cffff5020"
local LABEL = 74 -- the width of a defense's name

-- Tag text and color, in the order they're shown.
local TAGS = {
	{ TAG.DEADLY, "Deadly", { 1, 0.2, 0.2 } }, { TAG.IMPORTANT, "Important", { 1, 0.82, 0 } }, { TAG.TANK, "Tank", { 0.6, 0.75, 1 } }, { TAG.HEALER, "Healer", { 0.45, 1, 0.45 } }, { TAG.DAMAGE, "Damage dealer", { 1, 0.6, 0.6 } },
	{ TAG.INTERRUPT, "Interruptible", { 0.4, 0.8, 1 } }, { TAG.MAGIC, "Magic", { 0.2, 0.6, 1 } }, { TAG.CURSE, "Curse", { 0.6, 0, 1 } }, { TAG.POISON, "Poison", { 0, 0.6, 0 } }, { TAG.DISEASE, "Disease", { 0.6, 0.4, 0 } },
	{ TAG.ENRAGE, "Enrage", { 1, 0.35, 0.2 } }, { TAG.AOE, "Area", { 1, 0.6, 0.2 } }, { TAG.CC, "Crowd control", { 1, 0.45, 0.8 } }, { TAG.KNOCKBACK, "Knockback", { 0.9, 0.9, 0.5 } }, { TAG.HEAL, "Heal", { 0.3, 1, 0.3 } },
	{ TAG.SUMMON, "Summon", { 0.8, 0.7, 1 } }, { TAG.BUFF, "Buff", { 0.7, 0.9, 0.7 } },
}
local SCHOOLS = { [0] = "physical", "Holy", "Fire", "Nature", "Frost", "Shadow", "Arcane" }
-- What a creature can be immune to, what matters most first: { "m", bit of the server's mechanics } or { "o", bit of its other kinds }.
local IMMUNE = {
	{ "o", 0, "taunt" }, { "o", 3, "interrupts" }, { "m", 12, "stuns" }, { "m", 9, "silence" }, { "m", 5, "fear" }, { "m", 11, "slows" }, { "m", 7, "roots" }, { "m", 17, "polymorph" }, { "m", 3, "disarm" }, { "m", 15, "bleeds" }, { "m", 2, "disorient" }, { "m", 14, "knockout" }, { "m", 10, "sleep" }, { "m", 13, "freeze" },
	{ "m", 1, "charm" }, { "m", 18, "banish" }, { "m", 20, "shackle" }, { "m", 23, "turn" }, { "m", 24, "horror" }, { "m", 30, "sap" }, { "m", 6, "grip" }, { "m", 8, "slowed attacks" }, { "m", 27, "daze" }, { "m", 4, "distract" }, { "o", 1, "knockback" }, { "o", 2, "pulls" }, { "o", 4, "area damage" },
}
local MOST_IMMUNE = 6
local RANKS = { [1] = "Elite", [2] = "Rare Elite", [3] = "Boss", [4] = "Rare" }

local function has(mask, i) return math.floor((mask or 0) / 2 ^ i) % 2 == 1 end

local function schoolText(mask)
	local names = {}
	for i = 0, 6 do if has(mask, i) then table.insert(names, SCHOOLS[i]) end end
	return #names > 0 and #names < 4 and table.concat(names, " and ") or #names > 0 and "all schools" or "physical"
end

local function seconds(ms)
	return (string.format("%.1f", (ms or 0) / 1000):gsub("%.0$", "")) .. " sec"
end

function J.FightAmount(from, to, factor)
	from, to = math.floor(from * (factor or 1) + 0.5), math.floor(to * (factor or 1) + 0.5)
	return from == to and J.Number(from) or J.Number(from) .. " to " .. J.Number(to)
end
function J.FightHits(unit, factor)
	return J.FightAmount(unit.hitLow, unit.hitHigh, factor)
end

-- "First after 10 sec, then every 15 to 20 sec", as far as it is known.
local function timerText(t)
	if not t then return nil end
	local function span(from, to) return from == to and seconds(from) or (seconds(from):gsub(" sec$", "")) .. " to " .. seconds(to) end
	local first = t.first and (t.first == 0 and "At the start" or "First after " .. span(t.first, t.firstTo))
	local again = t.again and (t.again == 0 and "only once" or "every " .. span(t.again, t.againTo))
	if first and again then return first .. (t.again == 0 and ", " or ", then ") .. again end
	return first or again and again:sub(1, 1):upper() .. again:sub(2) or nil
end

local function spellNames(spells)
	local names = {}
	for _, id in ipairs(spells) do table.insert(names, (GetSpellInfo(id))) end
	return table.concat(names, ", ")
end

-- A number as it is for these players, colored when that isn't the stock one.
local function shown(from, to, factor, scale)
	local text = J.FightAmount(from, to, factor)
	return factor and factor ~= 1 and (scale.own and GREEN or YELLOW) .. text .. "|r" or text
end

-- What one part of an ability does; kinds as in src/JournalTofuInstance.cpp.
local function partText(p, factor, scale)
	if p.kind == "k" then return "Kills at once" end
	local k = p.follows and factor or 1
	local percent = p.kind == "p" or p.kind == "q"
	local text = percent and J.FightAmount(p.from, p.to) .. "% of maximum health" or shown(p.from, p.to, k, scale)
	if p.kind == "h" or p.kind == "i" then text = "Heals " .. text
	elseif p.kind == "w" then text = text .. " weapon damage"
	elseif not percent then text = text .. " " .. schoolText(p.school) .. " damage" end
	if p.kind == "s" then text = text .. " to whoever hits it" end
	if (p.kind == "t" or p.kind == "q" or p.kind == "i") and p.every > 0 then text = text .. " every " .. seconds(p.every) end
	if (p.kind == "t" or p.kind == "q" or p.kind == "i") and p.lasts > 0 then text = text .. ", for " .. seconds(p.lasts) end
	if p.radius > 0 then text = text .. ", within " .. p.radius .. " yards" end
	return text
end

local function tagText(tags)
	local parts = {}
	for _, t in ipairs(TAGS) do
		if bit.band(tags or 0, t[1]) ~= 0 then table.insert(parts, J.Colored(t[2], t[3][1], t[3][2], t[3][3])) end
	end
	return table.concat(parts, "  ")
end

-- "581 for 1 player (2,905 default)"
local function defaultLine(tip, scale, now, stock)
	tip:AddLine(now .. " for " .. scale.players .. (scale.players == 1 and " player" or " players") .. " |cffb0b0b0(" .. stock .. " default)|r", 1, 1, 1, true)
end

-- How much less a weapon hit of this character does against an armor, in hundredths (Unit::CalcArmorReducedDamage).
local function armorStops(armor)
	local level = UnitLevel("player") or 80
	if level > 59 then level = level + 4.5 * (level - 59) end
	local part = 0.1 * armor / (8.5 * level + 40)
	return math.min(75, math.floor(100 * part / (1 + part) + 0.5)) -- own: a share of damage, no completion
end

function J.CreateBossView(parent)
	local view = {}
	local d = J.CreateDetailPanel(parent)
	view.panel = d

	local heads = d.Pool(function ()
		local b = CreateFrame("Button", nil, d.content)
		b:SetHeight(24)
		b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		b.text:SetPoint("LEFT", b, "LEFT", 4, 0)
		b.text:SetPoint("RIGHT", b, "RIGHT", -4, 0)
		b.text:SetHeight(14)
		b.text:SetJustifyH("LEFT")
		J.CreateHighlight(b, 0.15)
		local rule = b:CreateTexture(nil, "ARTWORK")
		rule:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
		rule:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
		rule:SetHeight(1)
		rule:SetTexture(1, 0.82, 0, 0.35)
		b:SetScript("OnClick", function (self) if self.showModel then self.showModel() end end)
		J.SetTooltip(b, function (tip, self)
			tip:SetText(self.name, 1, 0.82, 0)
			if self.showModel then tip:AddLine("Click to show the model.", 1, 1, 1) end
		end)
		return b
	end)

	local stats = d.Pool(function ()
		local r = CreateFrame("Frame", nil, d.content)
		r:EnableMouse(true)
		r:SetScript("OnMouseUp", function (self) if self.go then self.go() end end)
		r.label = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		r.label:SetPoint("TOPLEFT", r, "TOPLEFT", 4, -2)
		r.label:SetWidth(LABEL - 6)
		r.label:SetJustifyH("LEFT")
		r.label:SetTextColor(unpack(GREY))
		r.value = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		r.value:SetPoint("TOPLEFT", r, "TOPLEFT", LABEL, -2)
		r.value:SetJustifyH("LEFT")
		J.CreateHighlight(r, 0.1)
		J.SetTooltip(r, function (tip, self)
			tip:SetText(self.name, 1, 0.82, 0)
			if self.tip then self.tip(tip) end
		end)
		return r
	end)
	local function stat(name, value, tip, color, go)
		local r = stats:Get()
		r.name, r.tip, r.go = name, tip, go
		r.value:SetTextColor(unpack(color or go and GOLD or { 1, 1, 1 }))
		r:SetWidth(d.width)
		r.label:SetText(name)
		r.value:SetWidth(d.width - LABEL - 4)
		r.value:SetText(value)
		r:SetHeight(r.value:GetStringHeight() + 5)
		d.Put(r, 0, r:GetHeight())
	end

	view.Fact = stat

	local rows = d.Pool(function ()
		local r = CreateFrame("Button", nil, d.content)
		r.icon = r:CreateTexture(nil, "ARTWORK")
		r.icon:SetSize(26, 26)
		r.icon:SetPoint("TOPLEFT", r, "TOPLEFT", 4, -4)
		r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
		r.cast = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		r.cast:SetPoint("TOPRIGHT", r, "TOPRIGHT", -4, -5)
		r.name = r:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 6, 0)
		r.name:SetPoint("RIGHT", r.cast, "LEFT", -6, 0)
		r.name:SetHeight(14)
		r.name:SetJustifyH("LEFT")
		r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		r.text:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -2)
		r.text:SetJustifyH("LEFT")
		r.text:SetSpacing(2)
		r.text:SetTextColor(0.85, 0.85, 0.85)
		J.CreateHighlight(r, 0.15)
		J.SetTooltip(r, function (tip, self)
			-- the client's text of an attack is about the player's own
			if self.plain then tip:SetText(self.plain, 1, 0.82, 0) else tip:SetHyperlink("spell:" .. self.spell) end
			if self.serverText then tip:AddLine(self.serverText, 1, 0.82, 0, true) end
			if self.note then tip:AddLine(self.note, 0.5, 0.75, 1, true) end
			if self.stock then defaultLine(tip, self.scale, self.current, self.stock) end
			if self.learned then tip:AddLine("Seen in combat on this realm.", 0.6, 0.6, 0.6) end
		end)
		r:SetScript("OnClick", function (self)
			local link = IsModifiedClick("CHATLINK") and GetSpellLink and GetSpellLink(self.spell)
			if link then ChatEdit_InsertLink(link) end
		end)
		return r
	end)
	-- a: spell, icon, name, cast, lines, and what the hover needs.
	local function ability(a)
		local r = rows:Get()
		r.spell, r.plain, r.serverText, r.note, r.current, r.stock, r.scale, r.learned = a.spell, a.plain, a.serverText, a.note, a.current, a.stock, a.scale, a.learned
		r:SetWidth(d.width)
		r.icon:SetTexture(a.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
		r.cast:SetText(a.cast or "")
		r.name:SetText(a.name)
		r.text:SetWidth(d.width - 40)
		r.text:SetText(table.concat(a.lines, "\n"))
		r:SetHeight(math.max(36, 22 + r.text:GetStringHeight() + 8))
		d.Put(r, 0, r:GetHeight() + 2)
	end

	local function defenses(n, scale)
		if n.health > 0 then
			stat("Health", shown(n.health, n.health, scale and scale.health, scale), function (tip)
				if scale and scale.health ~= 1 then
					defaultLine(tip, scale, J.FightAmount(n.health, n.health, scale.health), J.Number(n.health))
				else
					tip:AddLine("At its highest level.", 1, 1, 1)
				end
			end)
		end
		if n.mana > 0 then
			stat("Mana", shown(n.mana, n.mana, scale and scale.mana, scale), function (tip)
				if scale and scale.mana ~= 1 then defaultLine(tip, scale, J.FightAmount(n.mana, n.mana, scale.mana), J.Number(n.mana)) else tip:AddLine("At its highest level.", 1, 1, 1) end
			end)
		end
		if n.armor > 0 then
			stat("Armor", J.Number(n.armor), function (tip)
				tip:AddLine("Your weapon hits do " .. armorStops(n.armor) .. "% less damage to it.", 1, 1, 1, true)
				tip:AddLine("Armor penetration and effects that lower armor aren't counted.", 0.6, 0.6, 0.6, true)
			end)
		end
		if #n.resists > 0 then
			local parts = {}
			for _, r in ipairs(n.resists) do table.insert(parts, (SCHOOLS[r.school] or "?") .. " " .. r.value) end
			stat("Resistance", table.concat(parts, ", "), function (tip) tip:AddLine("Spells of these schools can do less damage to it.", 1, 1, 1, true) end)
		end
		if n.immune then
			local names = {}
			if n.immune.schools > 0 then table.insert(names, schoolText(n.immune.schools) .. " damage") end
			for _, i in ipairs(IMMUNE) do
				if has(i[1] == "m" and n.immune.mechanics or n.immune.others, i[2]) then table.insert(names, i[3]) end
			end
			if #names > 0 then
				local first = {}
				for i = 1, math.min(MOST_IMMUNE, #names) do first[i] = names[i] end
				stat("Immune to", table.concat(first, ", ") .. (#names > MOST_IMMUNE and ", and " .. (#names - MOST_IMMUNE) .. " more" or ""), function (tip) tip:AddLine(table.concat(names, ", "), 1, 1, 1, true) end)
			end
		end
	end

	local function autoAttack(n, scale)
		local factor = scale and scale.damage
		local text = shown(n.hitLow, n.hitHigh, factor, scale) .. " " .. schoolText(n.school) .. " damage every " .. seconds(n.every) .. (n.offHand and ", and more with the off hand" or "")
		ability({ spell = 6603, plain = "Auto Attack", current = J.FightHits(n, factor), icon = "Interface\\Icons\\INV_Sword_04", name = "Auto Attack", lines = { text, "|cff9d9d9dBefore armor.|r" }, scale = scale, stock = factor and factor ~= 1 and J.FightHits(n) or nil })
	end

	local function spellRow(s, u, n, scale, times)
		local name, _, icon = GetSpellInfo(s.spell)
		local own = J.SpellDescription(s.spell)
		local text = own or s.text
		local parts = n and n.parts[s.spell]
		if not name or not (text or s.note or parts) then return false end
		local enrage = u.enrage and (u.enrage.spell == s.spell or name == GetSpellInfo(u.enrage.spell)) and u.enrage
		local learned = bit.band(s.tags or 0, TAG.LEARNED) ~= 0
		local lines, current, stock = {}, nil, nil
		local tags = tagText(s.tags)
		if tags ~= "" then table.insert(lines, tags) end
		if enrage then table.insert(lines, ENRAGE .. "Enrage timer: " .. J.EnrageTime(enrage.seconds) .. "|r") end
		local when = times and timerText(times.timers[s.spell])
		if when then table.insert(lines, "|cffe0c080" .. when .. "|r") end
		for _, m in ipairs(times and times.marks or {}) do
			for _, id in ipairs(m.spells) do
				if id == s.spell then table.insert(lines, "|cffe0c080At " .. m.health .. "% health|r") end
			end
		end
		for _, p in ipairs(parts or {}) do
			table.insert(lines, "|cffffffff" .. partText(p, scale and scale.damage, scale):gsub("|r", "|r|cffffffff") .. "|r")
			if p.follows and scale and scale.damage ~= 1 then
				current = (current and current .. "; " or "") .. J.FightAmount(p.from, p.to, scale.damage)
				stock = (stock and stock .. "; " or "") .. J.FightAmount(p.from, p.to)
			end
		end
		if text then table.insert(lines, text) end
		if s.note then table.insert(lines, "|cff80c0ff" .. s.note .. "|r") end
		if learned then table.insert(lines, "|cff9d9d9dseen in combat|r") end
		ability({ spell = s.spell, icon = icon, name = name, cast = (s.castMs or 0) > 0 and seconds(s.castMs) or "Instant", lines = lines, serverText = not own and s.text or nil, note = s.note, learned = learned, scale = scale, current = current, stock = stock })
		return true, enrage and true or false
	end

	function view.Show(spec)
		if view.key ~= spec.key then
			view.key = spec.key
			d.area:ScrollToTop()
		end
		d.Begin()
		if spec.title then d.Line(spec.title, GOLD[1], GOLD[2], GOLD[3], "GameFontNormalLarge") end
		for _, n in ipairs(spec.notes or {}) do d.Line(n[1], unpack(n[2] or { 1, 1, 1 })) end
		if spec.before then spec.before(d) end
		if not spec.units then
			d.Note(spec.failed and "The abilities couldn't be loaded." or "Loading...")
			return d.End()
		end
		local mains = 0
		for _, u in ipairs(spec.units) do if not u.add then mains = mains + 1 end end
		for _, u in ipairs(spec.units) do
			local n = spec.fight and spec.fight[u.entry]
			d.Gap(6)
			local h = heads:Get()
			h.name = u.name
			h.showModel = spec.pick and spec.picked ~= u.entry and #spec.units > 1 and function () spec.pick(u.entry) end or nil
			local level = u.rank == 3 and "Level ??" or "Level " .. (u.level or "?")
			h.text:SetText((u.add and "Add: " or "") .. u.name .. "  |cffb0b0b0" .. level .. (RANKS[u.rank] and " " .. RANKS[u.rank] or "") .. "|r")
			h:SetWidth(d.width)
			d.Put(h, 0, 27)
			if n then defenses(n, spec.scale) elseif (u.health or 0) > 0 then
				stat("Health", J.Number(u.health), function (tip) tip:AddLine("At its highest level.", 1, 1, 1) end)
			end
			d.Gap(4)
			if n and n.hitHigh > 0 and not (spec.phase and spec.phase.creature == u.entry) then autoAttack(n, spec.scale) end
			local any, timer = false, false
			local phase = spec.phase and spec.phase.creature == u.entry and spec.phase
			local only = phase and {}
			for _, id in ipairs(phase and phase.spells or {}) do only[id] = true end
			if phase then
				d.Line("Phase " .. phase.number .. ": " .. phase.name, GOLD[1], GOLD[2], GOLD[3])
				if phase.note then d.Line(phase.note .. ".") end
				if #phase.spells == 0 then d.Note("No ability of its own in this phase.") end
			end
			for _, s in ipairs(u.spells) do
				if not only or only[s.spell] then
					local drawn, enrages = spellRow(s, u, n, spec.scale, spec.times and spec.times[u.entry])
					any, timer = any or drawn, timer or enrages
				end
			end
			if phase then any, timer = true, true end
			-- The enrage timer gets a row of its own when its spell isn't listed.
			if u.enrage and not timer then
				local name, _, icon = GetSpellInfo(u.enrage.spell)
				ability({ spell = u.enrage.spell, icon = icon, name = name or "Enrage", lines = { ENRAGE .. "Cast " .. J.EnrageTime(u.enrage.seconds) .. " into the fight.|r" } })
				any = true
			end
			if not any and not u.add then
				d.Note(J.Has(J.HELLO_LEARNING) and "No special abilities known. The Journal learns them as this creature is fought." or "No special abilities known.")
			end
		end
		if #spec.units == 0 then d.Note("This encounter has no creature the Journal knows.") end
		if spec.units.rewards and #spec.units.rewards > 0 then
			d.Gap(6)
			d.Heading("Also rewards")
			for _, r in ipairs(spec.units.rewards) do d.Line(r) end
		end
		d.End()
	end
	return view
end

-----------------------------------------
-- the strip under the model or the map

J.PHASE_BAR_HEIGHT = 52
local STRIP, HEALTH_COLOR = 30, { 0.55, 0.1, 0.08 }

function J.CreatePhaseBar(parent, pick)
	local bar = CreateFrame("Frame", nil, parent)
	bar:SetHeight(J.PHASE_BAR_HEIGHT)
	local title = bar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	title:SetPoint("TOPLEFT", bar, "TOPLEFT", 4, -3)
	local help = bar:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	help:SetPoint("TOPRIGHT", bar, "TOPRIGHT", -4, -3)
	local health = bar:CreateTexture(nil, "BACKGROUND")
	health:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 0, 14)
	health:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 0, 14)
	health:SetHeight(12)
	health:SetTexture(unpack(HEALTH_COLOR))

	local phases = J.CreatePool(function ()
		local b = CreateFrame("Button", nil, bar)
		b:SetHeight(STRIP)
		b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10, insets = { left = 2, right = 2, top = 2, bottom = 2 } })
		b.name = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		b.name:SetPoint("TOPLEFT", b, "TOPLEFT", 6, -5)
		b.name:SetPoint("RIGHT", b, "RIGHT", -6, 0)
		b.name:SetHeight(11)
		b.name:SetJustifyH("LEFT")
		b.at = b:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
		b.at:SetPoint("TOPLEFT", b.name, "BOTTOMLEFT", 0, 0)
		b.at:SetPoint("RIGHT", b, "RIGHT", -6, 0)
		b.at:SetHeight(11)
		b.at:SetJustifyH("LEFT")
		J.CreateHighlight(b, 0.15)
		J.SetTooltip(b, function (tip, self)
			local p = self.phase
			tip:SetText("Phase " .. p.number .. ": " .. p.name, 1, 0.82, 0)
			if p.health and p.health < 100 then tip:AddLine("Starts at " .. p.health .. "% health.", 1, 1, 1) end
			if p.note then tip:AddLine(p.note .. ".", 1, 1, 1, true) end
			if #p.spells > 0 then tip:AddLine(spellNames(p.spells), 0.8, 0.8, 0.8, true) end
			tip:AddLine(self.picked and "Click to show the whole fight." or "Click to show what it does then.", 0.1, 1, 0.1)
		end, "ANCHOR_TOP")
		b:SetScript("OnClick", function (self)
			PlaySound("igMainMenuOptionCheckBoxOn")
			pick(not self.picked and self.phase or nil)
		end)
		return b
	end)
	local marks = J.CreatePool(function ()
		local m = CreateFrame("Frame", nil, bar)
		m:SetSize(26, 28)
		m:EnableMouse(true)
		m.line = m:CreateTexture(nil, "OVERLAY")
		m.line:SetTexture(1, 0.82, 0, 1)
		m.line:SetSize(2, 16)
		m.line:SetPoint("TOP", m, "TOP", 0, 0)
		m.text = m:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		m.text:SetPoint("BOTTOM", m, "BOTTOM", 0, 0)
		J.SetTooltip(m, function (tip, self)
			tip:SetText(self.who .. " at " .. self.mark.health .. "% health", 1, 0.82, 0)
			tip:AddLine(#self.mark.spells > 0 and spellNames(self.mark.spells) or "Something changes in the fight.", 1, 1, 1, true)
		end, "ANCHOR_TOP")
		return m
	end)

	function bar.Set(times, units, picked)
		phases:Reset()
		marks:Reset()
		health:Hide()
		if not times or not units then return false end
		local list, points = {}, {}
		for _, u in ipairs(units) do
			local t = times[u.entry]
			if t and not u.add then
				for _, p in ipairs(t.phases) do table.insert(list, p) end
				for _, m in ipairs(t.marks) do table.insert(points, { mark = m, who = u.name }) end
			end
		end
		local width = math.max(100, bar:GetWidth())
		if #list > 0 then
			title:SetText("The fight, phase by phase")
			help:SetText("Click a phase")
			local each = width / #list
			for i, p in ipairs(list) do
				local b = phases:Get()
				b.phase, b.picked = p, p == picked
				b:SetWidth(each - 2)
				b:ClearAllPoints()
				b:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", (i - 1) * each, 2)
				b.name:SetText(p.number .. ". " .. p.name)
				b.at:SetText(p.health and "from " .. p.health .. "%" or "")
				b:SetBackdropColor(0.05, 0.04, 0.03, 0.85)
				if b.picked then b:SetBackdropBorderColor(1, 0.82, 0, 1) else b:SetBackdropBorderColor(0.4, 0.4, 0.4, 1) end
			end
			return true
		end
		if #points == 0 then return false end
		title:SetText("The fight, along its health")
		help:SetText("Point at a mark")
		health:Show()
		table.sort(points, function (a, b) return a.mark.health > b.mark.health end)
		-- from full health at the left to none at the right; marks too close to the last one leave their number out
		local last
		for _, p in ipairs(points) do
			local m = marks:Get()
			m.mark, m.who = p.mark, p.who
			local x = math.max(13, math.min(width - 13, width * (100 - p.mark.health) / 100))
			m:ClearAllPoints()
			m:SetPoint("BOTTOM", bar, "BOTTOMLEFT", x, 0)
			m.text:SetText((not last or x - last >= 26) and p.mark.health .. "%" or "")
			if m.text:GetText() ~= "" then last = x end
		end
		return true
	end
	return bar
end

-----------------------------------------
-- the stage and the tabs

local SMALL_WIDTH, SMALL_HEIGHT = 132, 150

function J.CreateBossStage(parent, o)
	local stage = {}
	local host = CreateFrame("Frame", nil, parent)
	host:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
	host:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 0, 0)
	stage.host = host
	local strip = J.CreatePhaseBar(o.under or parent, o.pick)
	local edge = o.under and "TOP" or "BOTTOM"
	strip:SetPoint(edge .. "LEFT", o.under or parent, edge .. "LEFT", 0, 0)
	strip:SetPoint(edge .. "RIGHT", o.under or parent, edge .. "RIGHT", 0, 0)
	strip:Hide()

	local big = J.CreateModelView(host, "panel")
	big:SetPoint("TOPLEFT", host, "TOPLEFT", 0, o.card and 0 or -28)
	big:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", 0, 0)
	big:Hide()
	local small = J.CreateModelView(o.card or host, "card")
	if o.card then
		small:SetPoint("TOPLEFT", o.card, "TOPLEFT", 3, -3)
		small:SetPoint("BOTTOMRIGHT", o.card, "BOTTOMRIGHT", -3, 3)
	else
		small:SetSize(SMALL_WIDTH, SMALL_HEIGHT)
		small:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", -4, 4)
	end
	small:Hide()
	-- Over the small model, or beside the name of the one on the stage; on a card at its corner, for both.
	local swap = J.CreateButton(o.card or host, "", o.card and 58 or 120, 20)
	swap:SetFrameLevel((o.card or host):GetFrameLevel() + 40)
	if o.card then
		swap:SetPoint("TOPRIGHT", o.card, "TOPRIGHT", -4, -4)
		J.SetTooltip(swap, function (tip) tip:SetText(stage.large and "Show the map again" or "Show the model in place of the map", 1, 1, 1) end)
	end
	swap:SetScript("OnClick", function () o.swap() end)
	local name = host:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	name:SetPoint("TOPLEFT", host, "TOPLEFT", 4, -7)
	name:SetPoint("RIGHT", host, "RIGHT", -130, 0)
	name:SetHeight(14)
	name:SetJustifyH("LEFT")

	function stage.Show(s)
		local model = s.creature ~= nil
		local large = model and (not s.map or s.model) or false
		stage.large = large
		J.SetShown(big, large)
		J.SetShown(small, model and (o.card ~= nil or not large))
		if o.small then J.SetShown(o.small, large and s.map) end
		name:SetText(large and not o.card and s.name or "")
		J.SetShown(swap, model and s.map)
		if o.card then
			swap:SetText(large and "Map" or "Enlarge")
			if model then J.ShowCreature(small, s.creature, s.locked) end
			if large then J.ShowCreature(big, s.creature, s.locked) end
			return s.map and not large or false
		end
		swap:ClearAllPoints()
		if large then
			swap:SetText("Show the map")
			swap:SetPoint("TOPRIGHT", host, "TOPRIGHT", 0, -3)
		else
			swap:SetText("Show the model")
			swap:SetPoint("BOTTOM", small, "TOP", 0, 2)
		end
		if model then J.ShowCreature(large and big or small, s.creature, s.locked) end
		return s.map and not large or false
	end

	function stage.Phases(times, units, picked)
		local any = units and times and strip.Set(times, units, picked) or false
		J.SetShown(strip, any)
		if o.under then o.laid(any) return end
		host:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 0, any and J.PHASE_BAR_HEIGHT or 0)
	end
	return stage
end

local SWITCH_ON, SWITCH_OFF = { 0.42, 0.07, 0.06, 1 }, { 0.05, 0.04, 0.03, 0.9 }
function J.CreateSwitch(parent, pick)
	local switch = CreateFrame("Frame", nil, parent)
	switch:SetHeight(22)
	local parts = J.CreatePool(function ()
		local b = CreateFrame("Button", nil, switch)
		b:SetHeight(22)
		b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10, insets = { left = 2, right = 2, top = 2, bottom = 2 } })
		b:SetBackdropBorderColor(0.66, 0.52, 0.18, 1)
		b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		b.text:SetPoint("CENTER", b, "CENTER", 0, 0)
		J.CreateHighlight(b, 0.25)
		J.SetTooltip(b, function (tip, self) if self.tip then tip:SetText(self.tip, 1, 1, 1, 1, true) end end)
		b:SetScript("OnClick", function (self)
			PlaySound("igMainMenuOptionCheckBoxOn")
			pick(self.key)
		end)
		return b
	end)
	function switch:Set(list, on)
		parts:Reset()
		local x = 0
		for _, part in ipairs(list) do
			local b = parts:Get()
			b.key, b.tip, b.on = part[1], part[3], part[1] == on
			b.text:SetText(part[2])
			if b.on then b.text:SetTextColor(1, 1, 1) else b.text:SetTextColor(1, 0.82, 0) end
			b:SetBackdropColor(unpack(b.on and SWITCH_ON or SWITCH_OFF))
			local width = (b.text:GetStringWidth() or 30) + 20
			b:SetWidth(width)
			b:ClearAllPoints()
			b:SetPoint("LEFT", switch, "LEFT", x, 0)
			x = x + width - 2
		end
		self:SetWidth(x + 2)
	end
	return switch
end

function J.CreateBossTabs(parent, names, open)
	local tabs, buttons = {}, {}
	for key, text in pairs(names) do buttons[key] = J.CreateTab(parent, text, function (self) open(self.opens) end) end
	function tabs.Set(list, selected)
		for _, b in pairs(buttons) do b:Hide() end
		local last
		for _, t in ipairs(list) do
			local b = buttons[t[1]]
			b.opens = t[2]
			b:ClearAllPoints()
			if last then b:SetPoint("LEFT", last, "RIGHT", -2, 0) else b:SetPoint("TOPLEFT", parent, "TOPLEFT", 2, -2) end
			b:SetSelected(t[2] == selected)
			b:Show()
			last = b
		end
	end
	return tabs
end

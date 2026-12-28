-- The Journal's core: what a fight is, for every page that has a boss: its own defenses, its melee hit and abilities with their numbers, and the creatures that come with it. The instance page (Overview.lua) uses it; World Bosses can. The numbers come from the server (INSN and INSC, src/JournalTofuInstance.cpp), always for the players the mode is made for, and the page says what to multiply them with (INSG).
--
-- J.CreateBossView(parent) fills parent with a detail panel (CoreDetail.lua). view.Show(spec) draws it:
--   key       what it is about: another one starts at the top
--   title, notes = { { text, color }, ... }     over everything
--   before(d)  draws more of the page's own under the notes, with the panel's calls
--   units     what J.LoadAbilities gave, or nil while it loads; failed = true: it couldn't be loaded
--   fight     what J.LoadFight gave, or nil without numbers
--   scale     { players, madeFor, health, damage, mana }, or nil: the numbers as they are
--   pick(creature), picked       a click on a creature's name, for its model, and the one that is shown
-- J.CreateBossModel(parent, kind) is the viewer for it, one of J.MODEL_KINDS.
-- J.FightHits(unit, factor) and J.FightAmount(from, to, factor) write a hit as the view does, for a hover.

local J = Journal
local TAG = J.TAG

local GREY, GOLD = { 0.62, 0.62, 0.62 }, { 1, 0.82, 0 }
local GREEN, ENRAGE = "|cff40ff40", "|cffff5020"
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

-- A number as it is for these players, green when that isn't the stock one.
local function shown(from, to, factor)
	local text = J.FightAmount(from, to, factor)
	return factor and factor ~= 1 and GREEN .. text .. "|r" or text
end

-- What one part of an ability does; kinds as in src/JournalTofuInstance.cpp.
local function partText(p, factor)
	if p.kind == "k" then return "Kills at once" end
	local k = p.follows and factor or 1
	local percent = p.kind == "p" or p.kind == "q"
	local text = percent and J.FightAmount(p.from, p.to) .. "% of maximum health" or shown(p.from, p.to, k)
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

local function madeForLine(tip, scale, text)
	tip:AddLine("Made for " .. scale.madeFor .. " players: " .. text, 0.8, 0.8, 0.8, true)
end

-- How much less a weapon hit of this character does against an armor, in hundredths (Unit::CalcArmorReducedDamage).
local function armorStops(armor)
	local level = UnitLevel("player") or 80
	if level > 59 then level = level + 4.5 * (level - 59) end
	local part = 0.1 * armor / (8.5 * level + 40)
	return math.min(75, math.floor(100 * part / (1 + part) + 0.5)) -- own: a share of damage, no completion
end

function J.CreateBossModel(parent, kind) return J.CreateModelView(parent, kind) end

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
			self.tip(tip)
		end)
		return r
	end)
	local function stat(name, value, tip)
		local r = stats:Get()
		r.name, r.tip = name, tip
		r:SetWidth(d.width)
		r.label:SetText(name)
		r.value:SetWidth(d.width - LABEL - 4)
		r.value:SetText(value)
		r:SetHeight(r.value:GetStringHeight() + 5)
		d.Put(r, 0, r:GetHeight())
	end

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
			tip:SetHyperlink("spell:" .. self.spell)
			if self.serverText then tip:AddLine(self.serverText, 1, 0.82, 0, true) end
			if self.note then tip:AddLine(self.note, 0.5, 0.75, 1, true) end
			if self.stock then madeForLine(tip, self.scale, self.stock) end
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
		r.spell, r.serverText, r.note, r.stock, r.scale, r.learned = a.spell, a.serverText, a.note, a.stock, a.scale, a.learned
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
			stat("Health", shown(n.health, n.health, scale and scale.health), function (tip)
				if scale and scale.health ~= 1 then
					tip:AddLine("For " .. scale.players .. (scale.players == 1 and " player." or " players."), 1, 1, 1)
					madeForLine(tip, scale, J.Number(n.health))
				else
					tip:AddLine("At its highest level.", 1, 1, 1)
				end
			end)
		end
		if n.mana > 0 then
			stat("Mana", shown(n.mana, n.mana, scale and scale.mana), function (tip)
				if scale and scale.mana ~= 1 then madeForLine(tip, scale, J.Number(n.mana)) else tip:AddLine("At its highest level.", 1, 1, 1) end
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
		local text = shown(n.hitLow, n.hitHigh, factor) .. " " .. schoolText(n.school) .. " damage every " .. seconds(n.every) .. (n.offHand and ", and more with the off hand" or "")
		ability({ spell = 6603, icon = "Interface\\Icons\\INV_Sword_04", name = "Auto Attack", lines = { text, "|cff9d9d9dBefore armor.|r" }, scale = scale, stock = factor and factor ~= 1 and J.FightHits(n) or nil })
	end

	local function spellRow(s, u, n, scale)
		local name, _, icon = GetSpellInfo(s.spell)
		local own = J.SpellDescription(s.spell)
		local text = own or s.text
		local parts = n and n.parts[s.spell]
		if not name or not (text or s.note or parts) then return false end
		local enrage = u.enrage and (u.enrage.spell == s.spell or name == GetSpellInfo(u.enrage.spell)) and u.enrage
		local learned = bit.band(s.tags or 0, TAG.LEARNED) ~= 0
		local lines, stock = {}, nil
		local tags = tagText(s.tags)
		if tags ~= "" then table.insert(lines, tags) end
		if enrage then table.insert(lines, ENRAGE .. "Enrage timer: " .. J.EnrageTime(enrage.seconds) .. "|r") end
		for _, p in ipairs(parts or {}) do
			table.insert(lines, "|cffffffff" .. partText(p, scale and scale.damage):gsub("|r", "|r|cffffffff") .. "|r")
			if p.follows and scale and scale.damage ~= 1 then stock = (stock and stock .. "; " or "") .. partText(p) end
		end
		if text then table.insert(lines, text) end
		if s.note then table.insert(lines, "|cff80c0ff" .. s.note .. "|r") end
		if learned then table.insert(lines, "|cff9d9d9dseen in combat|r") end
		ability({ spell = s.spell, icon = icon, name = name, cast = (s.castMs or 0) > 0 and seconds(s.castMs) or "Instant", lines = lines, serverText = not own and s.text or nil, note = s.note, learned = learned, scale = scale, stock = stock })
		return true, enrage and true or false
	end

	function view.Show(spec)
		if view.key ~= spec.key then
			view.key = spec.key
			d.area:ScrollToTop()
		end
		d.Begin()
		d.Line(spec.title, GOLD[1], GOLD[2], GOLD[3], "GameFontNormalLarge")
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
			if n and n.hitHigh > 0 then autoAttack(n, spec.scale) end
			local any, timer = false, false
			for _, s in ipairs(u.spells) do
				local drawn, enrages = spellRow(s, u, n, spec.scale)
				any, timer = any or drawn, timer or enrages
			end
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
		if spec.scale and spec.scale.health ~= 1 then
			d.Gap(6)
			d.Note("Green numbers are for " .. spec.scale.players .. (spec.scale.players == 1 and " player." or " players.") .. " Point at them for the ones it was made with.")
		end
		d.End()
	end
	return view
end

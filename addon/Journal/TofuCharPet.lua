-- Tofu Worldview fork: the Pet page (Character tab, claude/cj/character.md). One pet at a time: its model, how it is, what it can use, its stats, its talents, and its spells. In the Pet view it is the pet with this character, out or dismissed; a hunter's is known while it is away, a warlock's demon and the like only while it is out. In the Stable view it is the one picked in the Stables (TofuPetStable.lua), which every hunter of the account has.
--
-- Where things come from: the client for the pet that is out (its spells and talents); the server for its stats (CSTA, CSTE, src/JournalTofuStats.cpp), for how a pet is that is away, and for the food in the bags (STB, STBF, src/JournalTofuCollectStable.cpp). The core keeps no stats of a pet that is away, so the page shows the last it saw of it, kept in JournalCharDB.petStats.
--
-- Calling, dismissing, reviving, feeding, and casting go through secure buttons (CoreSecure.lua), out of combat only. Food dropped on the model goes the way it does on the game's own pet frame. No addon may turn a spell's autocast on by itself, so a spell dragged to Active Spells is the server's to turn on (STBA).

local J = Journal
local P = J.Pets
local setShown = J.SetShown

local KEY = "charpet"
local LEFT, RIGHT, GAP = 290, 340, 6
local TALENTS = 340 -- the height of the Talents card
local CELL = 34
local FOOT, HEAD, BAR, LINE = 38, 22, 28, 22 -- of the pet's card, from the bottom: its buttons, the heading of Active Spells, a bar, and the line with the name
local ROWS = 3 -- of Active Spells at the least, so that the model keeps its size from pet to pet
local LEAST = 150 -- the height the model keeps
local CALL, DISMISS, REVIVE, FEED = 883, 2641, 982, 6991
local PET = { pet = true, group = 1 } -- of J.LiveTalentTree

StaticPopupDialogs["JOURNAL_NO_PET"] = {
	text = "No pet is with you. Take one out of your stable, or tame a new one.",
	button1 = "Go to Stables",
	button2 = CLOSE or "Close",
	OnAccept = function () if J.CharPet then J.Step(J.CharPet.show, "stable") end end,
	timeout = 0,
	whileDead = 1,
	hideOnEscape = 1,
}

-----------------------------------------
-- the stats

-- The list, by the server's keys. The keys of the rows begin with "pet.", so that nothing of the character's own stats (caps, pins, limits) is taken for the pet's. adds: its parts add up to the total, so what is left over is the pet's own base. always: listed at 0 too.
local LIST = {}
local function group(name) table.insert(LIST, { group = name, rows = {} }) end
local function stat(key, name, kind, tip, opts)
	local r = J.Derive(opts or {}, {}) -- a table of its own: several stats share their options
	r.stat, r.key, r.name, r.kind, r.tip = key, "pet." .. key, name, kind, tip
	table.insert(LIST[#LIST].rows, r)
end
local ALWAYS, ADDS = { always = true }, { adds = true, always = true }
group("Attributes")
stat("str", "Strength", "n", "Two points of attack power each.", ADDS)
stat("agi", "Agility", "n", "Armor and dodge.", ADDS)
stat("sta", "Stamina", "n", "Health.", ADDS)
stat("int", "Intellect", "n", "Mana, for a pet that has it.", ADDS)
stat("spi", "Spirit", "n", "How fast it gets health back out of a fight.", ADDS)
stat("hp", "Health", "n", "How much damage it can take.", ALWAYS)
stat("power", "Mana", "n", "The most it can hold of what its abilities use.", { always = true, title = function (v) return v.powerType and v.powerType[1] == 2 and "Focus" or v.powerType and v.powerType[1] == 3 and "Energy" or "Mana" end })
group("Attack")
stat("ap", "Attack Power", "n", "Adds damage to its attacks: 14 points are 1 damage per second. Most of its abilities grow with it too.", ADDS)
stat("mhDmg", "Damage", "range", "What one attack does before the target's armor.", ALWAYS)
stat("mhSpeed", "Attack Speed", "sec", "Seconds between its attacks, haste counted.", ALWAYS)
stat("mhaste", "Haste", "p", "How much faster it attacks.")
stat("mhit", "Hit", "p", "Takes away from its chance to miss. It has a share of yours.", ADDS)
stat("expMh", "Expertise", "n", "Each point takes 0.25% off the target's chance to dodge and to parry. It comes from your chance to hit.", ADDS)
stat("mcrit", "Crit", "p", "Its chance for double damage.", ADDS)
stat("critDmg", "Critical Strike Damage", "s", "On top of the double damage of a normal crit.")
stat("done_phys", "Physical Damage Done", "s", "Multiplies its physical damage.")
group("Magic")
stat("sp", "Spell Power", "n", "Added to its magic abilities, each by its own share.", { adds = true })
stat("shit", "Spell Hit", "p", "Takes away from its chance to miss with magic.", ADDS)
stat("scrit", "Spell Crit", "p", "Its chance for a critical hit with magic.", { adds = true })
for _, s in ipairs({ "holy", "fire", "nature", "frost", "shadow", "arcane" }) do
	stat("done_" .. s, s:sub(1, 1):upper() .. s:sub(2) .. " Damage Done", "s", "Multiplies its " .. s .. " damage.")
end
group("Defense")
stat("armor", "Armor", "n", "Stops a part of physical damage.", ADDS)
stat("dodge", "Dodge", "p", "Its chance to dodge a melee attack.", ADDS)
stat("parry", "Parry", "p", "Its chance to parry a melee attack from the front.", { adds = true })
for _, s in ipairs({ "holy", "fire", "nature", "frost", "shadow", "arcane" }) do
	stat("res_" .. s, "Resistance, " .. s:sub(1, 1):upper() .. s:sub(2), "n", "Stops a part of " .. s .. " damage.", { adds = true })
end
for _, s in ipairs({ "phys", "holy", "fire", "nature", "frost", "shadow", "arcane" }) do
	stat("taken_" .. s, (s == "phys" and "Physical" or s:sub(1, 1):upper() .. s:sub(2)) .. " Damage Taken", "s", "Multiplies the " .. (s == "phys" and "physical" or s) .. " damage it takes.")
end
stat("aoeAvoid", "Area Damage Taken", "s", "Multiplies the damage it takes from area attacks.")
stat("healTaken", "Healing Received", "s", "Multiplies the healing it gets.")
group("Movement")
stat("run", "Ground Speed", "speed", "100% is the game's original running speed.", ALWAYS)

-- Where a stat comes from (CSTE): the colors are the character's own groups' (TofuStats.lua, loaded before this page).
local FROM = {
	{ id = 9, name = "From You", rgb = { 0.9, 0.7, 0.1 }, icon = "Interface\\Icons\\Ability_Hunter_BeastCall", tip = "What it has of your own stats, and what your talents give it." },
	{ id = 2, name = "Its Talents", rgb = { 0.3, 0.55, 0.9 }, icon = "Interface\\Icons\\Ability_Marksmanship", tip = "The talents it has learned." },
	{ id = 10, name = "Happiness", rgb = { 0.45, 0.75, 0.3 }, icon = "Interface\\Icons\\Ability_Hunter_BeastSoothe", tip = "A happy pet does 25% more damage, an unhappy one 25% less." },
	{ id = 3, name = "Buffs on It", rgb = { 0.18, 0.71, 0.6 }, icon = "Interface\\Icons\\Spell_Holy_WordFortitude", tip = "Everything helpful on it now that runs out or can be taken off." },
	{ id = 4, name = "Debuffs on It", rgb = { 0.85, 0.3, 0.25 }, icon = "Interface\\Icons\\Spell_Shadow_CurseOfMannoroth", tip = "Everything harmful on it now." },
	{ id = 6, name = "Its Own", rgb = { 0.55, 0.55, 0.55 }, icon = "Interface\\Icons\\INV_Misc_Book_09", tip = "What it has by its level and kind, and what its attributes add." },
}
for _, g in ipairs(LIST) do for _, r in ipairs(g.rows) do r.from = FROM end end

-- What reaching a cap means, for the hover.
local CAPS = { mhit = { "%", "its attacks never miss a raid boss" }, expMh = { "", "a raid boss can't dodge it" }, shit = { "%", "its magic never misses a raid boss" } }

-----------------------------------------
-- the diet

-- item_template.FoodType has raw meat and raw fish apart; the page doesn't. item: whose picture stands for the kind.
local FOODS = {
	{ name = "Meat", item = 117, kinds = { 1, 7 } }, { name = "Fish", item = 787, kinds = { 2, 8 } }, { name = "Cheese", item = 2070, kinds = { 3 } },
	{ name = "Bread", item = 4540, kinds = { 4 } }, { name = "Fungus", item = 4604, kinds = { 5 } }, { name = "Fruit", item = 4536, kinds = { 6 } },
}
local function has(mask, kind) return math.floor((mask or 0) / 2 ^ (kind - 1)) % 2 == 1 end
local GAIN = { [35000] = { "Full happiness", 0.5, 0.83, 0.35 }, [17000] = { "Half happiness", 1, 0.83, 0.35 }, [8000] = { "A little happiness", 1, 0.64, 0.35 }, [0] = { "Too low for its level", 0.76, 0.73, 0.66 } }

-----------------------------------------
-- the page

local function small(host, font, side)
	local t = host:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
	t:SetJustifyH(side or "LEFT")
	t:SetHeight(12)
	return t
end

local STANCE = { PET_ACTION_FOLLOW = "Following", PET_ACTION_WAIT = "Staying", PET_ACTION_ATTACK = "Attacking", PET_MODE_AGGRESSIVE = "Aggressive", PET_MODE_DEFENSIVE = "Defensive", PET_MODE_PASSIVE = "Passive" }
local function stance()
	local out = {}
	for i = 1, NUM_PET_ACTION_SLOTS or 10 do
		local name, _, _, token, active = GetPetActionInfo(i)
		if token and active and STANCE[name or ""] then table.insert(out, STANCE[name]) end
	end
	return table.concat(out, ", ")
end

-- The game's own commands and stances, by the names it shows.
local COMMANDS = {}
for token, name in pairs({ PET_ACTION_ATTACK = "Attack", PET_ACTION_FOLLOW = "Follow", PET_ACTION_WAIT = "Stay", PET_MODE_PASSIVE = "Passive", PET_MODE_AGGRESSIVE = "Aggressive", PET_MODE_DEFENSIVE = "Defensive" }) do COMMANDS[_G[token] or name] = true end

local function complain(why) UIErrorsFrame:AddMessage(why, 1, 0.1, 0.1) end

-- A pet of the character's own that is out: not a mind-controlled creature or a vehicle.
local function isOut() return UnitExists("pet") and HasPetUI() and true or false end

local function build(panel)
	local S = J.StatsShared
	local db = JournalCharDB.tofuPet or {}
	JournalCharDB.tofuPet = db
	db.view = db.view or "pet"
	JournalCharDB.petStats = JournalCharDB.petStats or {} -- by the pet's number: { at, stats }
	local hunter = select(2, UnitClass("player")) == "HUNTER"

	-- live: what the server said of the pet that is out: { number, creature, happiness, most, stats }. sources: by stat, asked again after every change.
	local state = { live = nil, asked = 0, failed = false, sources = {}, opened = {}, listed = {}, unfolded = {}, closed = {}, food = nil, warned = false }
	local renderAll, renderStats, renderCard, renderSpells, renderTalents, renderFood, refresh, show, loadLive, loadFood, stables

	local shell = J.CreatePageBody(panel)
	local body = shell.body

	-- What the page shows: p, a pet of J.Pets or nil, and what is known of any: { p, out, name, level, family, creature, dead }; nil for no pet.
	local function current()
		local stable = db.view == "stable"
		local out = isOut()
		local p
		if stable then p = stables.Pet() elseif hunter then p = P.WithMe() end
		if p then
			local mine = P.WithMe()
			local here = out and p == mine
			return { p = p, out = here, mine = p == mine, name = here and UnitName("pet") or p.name, level = here and UnitLevel("pet") or p.level, kind = P.Family(p.family).name, creature = p.creature, dead = here and UnitIsDead("pet") or not here and p.health == 0 }
		end
		if stable or not out then return nil end
		return { out = true, mine = true, name = UnitName("pet"), level = UnitLevel("pet"), kind = UnitCreatureFamily("pet") or UnitCreatureType("pet"), creature = state.live and state.live.creature, dead = UnitIsDead("pet") }
	end

	-----------------------------------------
	-- left: the pet

	local card = J.CreateTitledCard(body, "")
	card:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 0)
	card:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", 0, 0)
	card:SetWidth(LEFT)
	card.title:SetPoint("RIGHT", card.figure, "LEFT", -6, 0)
	card.title:SetHeight(14)
	card.title:SetJustifyH("LEFT")
	local model = J.CreateModelView(card, "panel") -- own: the pet is the page, with its bars and buttons under it, not an entry of a list with a detail panel
	model:SetPoint("TOPLEFT", card, "TOPLEFT", 8, -28)
	-- Food dropped on it, or clicked on it while on the cursor, as on the game's own pet frame: whether the pet eats it, the game says. Such a click doesn't turn the model.
	local function feed()
		if not CursorHasItem() then return end
		local c = current()
		local why = not (c and c.out) and "Call your pet to feed it." or not IsSpellKnown(FEED) and "This character hasn't learned Feed Pet." or c.dead and "Revive your pet to feed it." or (InCombatLockdown() or J.inCombat) and "Your pet can't be fed in combat."
		if why then complain(why) else DropItemOnUnit("pet") end
	end
	local grab = model:GetScript("OnMouseDown")
	model:SetScript("OnMouseDown", function (self, button) if not CursorHasItem() then grab(self, button) end end)
	model:HookScript("OnMouseUp", function (_, button) if button == "LeftButton" then feed() end end)
	model:SetScript("OnReceiveDrag", feed)
	local over = CreateFrame("Frame", nil, card)
	over:SetAllPoints(model)
	over:SetFrameLevel(model:GetFrameLevel() + 6)
	local views = J.CreateSwitch(over, function (view) J.Step(show, view) end, 120)
	views:SetPoint("TOPLEFT", over, "TOPLEFT", 4, -4)
	local tag = J.SetBox(CreateFrame("Frame", nil, over), 10, 2, true, { 1, 1, 1, 1 })
	tag:SetHeight(20)
	tag:SetPoint("TOPRIGHT", over, "TOPRIGHT", -4, -5)
	tag.text = small(tag)
	tag.text:SetPoint("CENTER", tag, "CENTER", 0, 0)
	J.SetTooltip(tag, function (tip) tip:SetText(tag.tip, 1, 1, 1, 1, true) end)
	local called = small(card, "GameFontHighlight")
	called:SetWidth(130)
	local status = small(card, nil, "RIGHT")
	status:SetPoint("RIGHT", card, "RIGHT", -12, 0)
	status:SetPoint("LEFT", called, "RIGHT", 4, 0)

	-- Happiness and Experience, from the top down. The marks of Happiness are where Content and Happy start.
	local bars = {}
	for i = 1, 2 do
		local f = CreateFrame("Frame", nil, card)
		f:SetPoint("RIGHT", card, "RIGHT", -12, 0)
		f:SetHeight(26)
		f:EnableMouse(true)
		f.name = small(f, "GameFontNormalSmall")
		f.name:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
		f.value = small(f, nil, "RIGHT")
		f.value:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
		f.bar = J.CreateBar(f, 9, true)
		f.bar:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 1, 2)
		f.bar:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 2)
		f.marks = {}
		for n = 1, 2 do
			local m = f.bar:CreateTexture(nil, "OVERLAY")
			m:SetTexture(0, 0, 0, 0.8)
			m:SetSize(2, 9)
			m:SetPoint("LEFT", f.bar, "LEFT", (LEFT - 26) * n / 3 - 1, 0)
			f.marks[n] = m
		end
		J.SetTooltip(f, function (tip) tip:SetText(f.name:GetText(), 1, 0.82, 0) tip:AddLine(f.tip, 1, 1, 1, true) end)
		bars[i] = f
	end

	-- Under the bars: every spell the pet can use.
	local active = CreateFrame("Frame", nil, card)
	active:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 2, FOOT)
	active:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -2, FOOT)
	active:EnableMouse(true)
	local activeHead = J.CreateHeadRow(active, 0, 18, HEAD, 10)
	J.CreateHeaderBand(activeHead)
	activeHead.name:SetText("Active Spells")
	activeHead.figure:SetPoint("RIGHT", activeHead, "RIGHT", -10, 0)
	J.SetTooltip(active, function (tip)
		tip:SetText("Active Spells", 1, 0.82, 0)
		tip:AddLine("These spells are all active: your pet can use every one of them, even those that aren't on the game's own pet bar above your toolbars.", 1, 1, 1, true)
		tip:AddLine("Drag a spell here from the Spellbook card to turn its autocast on.", 0.6, 0.6, 0.6, true)
	end)
	-- Lies over the cells while a spell is dragged: what casts can't be dropped on.
	local drop = CreateFrame("Frame", nil, active)
	drop:SetAllPoints(active)
	drop:EnableMouse(true)
	drop:Hide()
	local shade = drop:CreateTexture(nil, "BACKGROUND")
	shade:SetAllPoints(drop)
	shade:SetTexture(0.05, 0.12, 0.04, 0.92)
	local dropHint = small(drop, "GameFontNormal", "CENTER")
	dropHint:SetPoint("CENTER", drop, "CENTER", 0, 0)
	dropHint:SetText("Drop it here to turn autocast on")
	local dragged -- the spell on the cursor, and what the client calls it there
	local function held()
		if not dragged then return false end
		local kind, slot, book = GetCursorInfo()
		return (kind ~= nil or CursorHasSpell() ~= nil) and kind == dragged.at[1] and slot == dragged.at[2] and book == dragged.at[3]
	end
	local function drag(s)
		if not s.slot then return end
		local link = GetSpellLink(s.slot, BOOKTYPE_PET)
		PickupSpell(s.slot, BOOKTYPE_PET)
		dragged = { spell = s, id = link and link:match("spell:(%d+)"), at = { GetCursorInfo() } }
		if not held() then dragged = nil return end
		GameTooltip:Hide()
		drop:SetFrameLevel(active:GetFrameLevel() + 20)
		drop:Show()
	end
	local function take()
		if not held() then return end
		local s, id = dragged.spell, dragged.id
		dragged = nil
		ClearCursor()
		drop:Hide()
		if not s.can or not id then complain(s.name .. " can't be cast automatically.") return end
		-- It only turns it on: one that is on stays on.
		P.Order("STBA", { id }, function (ok, said) if not ok then complain(said or "That didn't work. Try again in a moment.") end end)
	end
	drop:SetScript("OnReceiveDrag", take)
	drop:SetScript("OnMouseUp", take)
	drop:SetScript("OnUpdate", function (self) if not held() then dragged = nil self:Hide() end end)
	drop:SetScript("OnHide", function (self) self:Hide() end)

	-- Places all of it for so many bars and rows of Active Spells; the model has the rest.
	local laid
	local function layout(barCount, rows)
		if laid == barCount .. "/" .. rows then return end
		laid = barCount .. "/" .. rows
		local y = FOOT + HEAD + rows * CELL
		active:SetHeight(y - FOOT)
		y = y + 2
		for i, f in ipairs(bars) do f:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 12, y + math.max(0, barCount - i) * BAR) end
		y = y + barCount * BAR
		called:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 12, y + 2)
		-- Another size: the model is fitted to its frame when it loads.
		J.ShowCreature(model, nil)
		model:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -8, y + LINE)
	end
	layout(2, ROWS)

	local diet = J.CreateSettingButton(card, "Diet", 84, 22)
	diet:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 12, 10)
	local call = J.CreateButton(card, "", 92, 22)
	call:SetPoint("LEFT", diet, "RIGHT", 3, 0)
	call.pressed = true
	J.MakeCaster(call)
	local rename = J.CreateButton(card, "Rename", 84, 22)
	rename:SetPoint("LEFT", call, "RIGHT", 3, 0)
	rename:SetScript("OnClick", function () StaticPopup_Show("RENAME_PET") end)
	J.SetTooltip(rename, "A pet can be given a name once.")
	J.SetTooltip(call, function (tip)
		tip:SetText(call.tip or "", 1, 1, 1, 1, true)
	end)
	call:SetScript("OnClick", function () if call.run then call.run() end end)

	local XP = { 0.45, 0.26, 0.66 }
	local MOODS = { { "Unhappy", "75% damage", 0.68, 0.22, 0.14 }, { "Content", "100% damage", 0.7, 0.53, 0.13 }, { "Happy", "125% damage", 0.27, 0.6, 0.2 } }
	local function drawBars(c)
		local n = 0
		local function bar(name, now, most, tint, value, tip, marks)
			n = n + 1
			local f = bars[n]
			f:Show()
			f.name:SetText(name)
			f.value:SetText(value)
			f.bar:SetTint(tint[1], tint[2], tint[3])
			f.bar:SetCount(now, most)
			f.tip = tip
			for _, m in ipairs(f.marks) do setShown(m, marks) end
		end
		local p, out = c and c.p, c and c.out
		if p and p.happiness then
			local now = out and state.live and state.live.number == p.number and state.live.happiness or p.happiness
			local mood = MOODS[out and GetPetHappiness() or math.min(3, math.floor(now / P.HAPPY) + 1)]
			bar("Happiness", now, 3 * P.HAPPY, { mood[3], mood[4], mood[5] }, mood[1] .. ", " .. mood[2], "It falls over time, and when the pet dies. Food raises it. The marks are where Content and Happy start.", true)
		end
		if p and p.xpNext then
			local now, most = p.xp, p.xpNext
			if out then
				local x, y = GetPetExperience()
				if (y or 0) > 0 then now, most = x, y end
			end
			local owner = p.owner and p.owner.level or UnitLevel("player")
			local full = c.level >= owner
			bar("Experience", full and 1 or now, full and 1 or math.max(1, most), XP, full and (p.other and "At its owner's level" or "At your level") or math.floor(now / math.max(1, most) * 100) .. "% to level " .. (c.level + 1), "A pet earns experience from kills until it has its hunter's level.")
		end
		for i = n + 1, #bars do bars[i]:Hide() end
	end

	-- A card's cells, two in a row: an icon with the spell's name. It shows whether the pet casts the spell by itself; a click uses it, a right-click turns that on or off. drags: a spell can be dragged from here to Active Spells.
	local function spellCells(parent, width, drags) return J.CreatePool(function ()
		local b = CreateFrame("Button", nil, parent)
		if drags then b.drag = function () drag(b.spell) end end
		b:SetSize(width, CELL - 2)
		b.item = J.CreateItemButton(b, 26)
		b.item:SetPoint("LEFT", b, "LEFT", 4, 0)
		b.item:EnableMouse(false)
		b.item.border:SetVertexColor(1, 0.82, 0)
		b.name = small(b, "GameFontNormalSmall")
		b.name:SetPoint("TOPLEFT", b.item, "TOPRIGHT", 6, -1)
		b.name:SetPoint("RIGHT", b, "RIGHT", -2, 0)
		b.sub = small(b, "GameFontDisableSmall")
		b.sub:SetPoint("BOTTOMLEFT", b.item, "BOTTOMRIGHT", 6, 1)
		b.sub:SetPoint("RIGHT", b, "RIGHT", -2, 0)
		J.CreateHighlight(b)
		b:SetScript("OnEnter", function (self)
			local s = self.spell
			GameTooltip:SetOwner(self, "ANCHOR_LEFT")
			if s.slot then GameTooltip:SetSpell(s.slot, BOOKTYPE_PET) else GameTooltip:SetHyperlink("spell:" .. s.id) end
			local word = s.passive and "" or not s.slot and "Call it to use this." or (InCombatLockdown() or J.inCombat) and "In combat, use the pet bar." or "Click to use it" .. (s.can and ", right-click to turn autocast " .. (s.auto and "off" or "on") or "") .. (b.drag and s.can and not s.auto and ", or drag it to Active Spells to turn it on" or "") .. "."
			if word ~= "" then GameTooltip:AddLine(word, 0.6, 0.6, 0.6, true) end
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", function () GameTooltip:Hide() end)
		b:RegisterForClicks("LeftButtonUp")
		b:SetScript("OnClick", function (self) if IsModifiedClick("CHATLINK") then J.LinkInChat(self.link()) end end)
		b.link = function () return b.spell.slot and GetSpellLink(b.spell.slot, BOOKTYPE_PET) or GetSpellLink(b.spell.id) end
		J.MakeCaster(b)
		return b
	end) end

	-- Draws as many of the spells as there is room for, from top down in two columns.
	local function drawCells(cells, parent, c, spells, room, left, top, width)
		cells:Reset()
		local fight = InCombatLockdown() or J.inCombat
		for i, s in ipairs(spells) do
			if i > room then break end
			local b = cells:Get()
			b.spell = s
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", parent, "TOPLEFT", left + (i - 1) % 2 * width, -top - math.floor((i - 1) / 2) * CELL)
			b.item.icon:SetTexture(s.icon)
			b.item.icon:SetDesaturated(not c.out or fight and not s.passive or false)
			setShown(b.item.border, s.auto)
			b.name:SetText(s.name)
			if s.passive then b.name:SetTextColor(0.6, 0.6, 0.6) else b.name:SetTextColor(1, 0.82, 0) end
			b.sub:SetText(s.passive and "Passive" or s.auto and "Autocast" or s.rank)
			b.casts = s.slot and not s.passive and not fight and { type1 = "macro", macrotext1 = "/cast " .. s.name, type2 = s.can and "macro" or nil, macrotext2 = s.can and "/petautocasttoggle " .. s.name or nil } or nil
		end
	end
	local function spellCount(spells, room) return #spells > 0 and (#spells > room and room .. " of " .. #spells .. ", the rest on Spellbook" or tostring(#spells)) or "" end

	-- What the pet can do: from the client for the one that is out, else as the server has it.
	local function spellsOf(c)
		local out = {}
		if not c then return out end
		if c.out then
			for slot = 1, HasPetSpells() or 0 do
				local name, rank = GetSpellName(slot, BOOKTYPE_PET)
				if name then
					local can, auto = GetSpellAutocast(slot, BOOKTYPE_PET)
					table.insert(out, { slot = slot, name = name, rank = rank or "", icon = GetSpellTexture(slot, BOOKTYPE_PET), passive = IsPassiveSpell(slot, BOOKTYPE_PET) and true or false, can = can, auto = auto and true or false })
				end
			end
		else
			for _, a in ipairs(c.p and c.p.abilities or {}) do
				local name, rank, icon = GetSpellInfo(a.id)
				if name then table.insert(out, { id = a.id, name = name, rank = rank or "", icon = icon, auto = a.auto }) end
			end
		end
		table.sort(out, function (a, b)
			if (a.passive or false) ~= (b.passive or false) then return not a.passive end
			return a.name < b.name
		end)
		return out
	end

	-- What the Active Spells of the pet's card list: all it can use. The commands and stances are no spells of the pet book, but one that came with them would be left out too.
	local function activesOf(c)
		local out = {}
		for _, s in ipairs(spellsOf(c)) do if not s.passive and not COMMANDS[s.name] then table.insert(out, s) end end
		return out
	end

	local activeCells = spellCells(active, (LEFT - 20) / 2)

	local function renderActives(c)
		-- A pet that isn't a hunter's has neither bar.
		local spells = activesOf(c)
		local barCount = c and not c.p and 0 or 2
		local most = math.max(ROWS, math.floor(((card:GetHeight() or 0) - 28 - LEAST - FOOT - HEAD - barCount * BAR - 2 - LINE) / CELL))
		layout(barCount, math.max(ROWS, math.min(most, math.ceil(#spells / 2))))
		drawCells(activeCells, active, c, spells, most * 2, 8, HEAD, (LEFT - 20) / 2)
		activeHead.figure:SetText(spellCount(spells, most * 2))
	end

	renderCard = function (c)
		local stable = db.view == "stable"
		views:Set({ { "pet", "Pet", "The pet with this character." }, { "stable", "Stable", "Every pet of your hunters." } }, db.view)
		local p = c and c.p
		card.title:SetText(c and c.name or stable and "No Pet Picked" or "No Pet Active")
		card.figure:SetText(c and "Level " .. c.level or "")
		J.ShowCreature(model, c and c.creature or nil, false)
		-- Gray while it isn't out.
		model:SetAlpha(c and c.mine and not c.out and 0.6 or 1)
		setShown(tag, c ~= nil and c.mine)
		if c and c.mine then
			tag.text:SetText(c.out and "Summoned" or "Not summoned")
			tag:SetWidth(J.TextWidth(tag.text:GetText()) + 16)
			if c.out then tag:SetBackdropColor(0.14, 0.32, 0.1, 0.95) tag:SetBackdropBorderColor(0.44, 0.68, 0.31) tag.text:SetTextColor(0.85, 0.97, 0.77) else tag:SetBackdropColor(0.35, 0.23, 0.07, 0.95) tag:SetBackdropBorderColor(0.72, 0.54, 0.25) tag.text:SetTextColor(1, 0.88, 0.69) end
			tag.tip = c.out and "It is out in the world with you." or "It is the pet you have with you, and waits to be called."
		end
		called:SetText(c and c.name or "")
		local where = ""
		if c then
			if c.dead then where = "|cffff6655Dead|r"
			elseif c.out then where = stance()
			elseif c.mine then where = "Dismissed"
			else where = (p.owner and not p.owner.me and p.owner.name .. "'s, " or "") .. P.WhereIs(p) end
		end
		status:SetText(where)
		drawBars(c)

		local fight = InCombatLockdown() and true or J.inCombat or false
		setShown(diet, c ~= nil and c.mine and p ~= nil)
		setShown(call, c ~= nil and c.mine)
		setShown(rename, c ~= nil and c.mine and p ~= nil)
		call.casts, call.run = nil, nil
		if c and c.mine then
			if p then
				local spell = c.dead and REVIVE or c.out and DISMISS or CALL
				local name = GetSpellInfo(spell)
				local known = IsSpellKnown(spell)
				call:SetText(c.dead and "Revive Pet" or c.out and "Dismiss" or "Call Pet")
				J.SetEnabled(call, known and not fight)
				call.tip = fight and "Not in combat: the game lets no addon do this then." or not known and "This character hasn't learned " .. (name or "this") .. "." or c.dead and "Brings it back to life." or c.out and "Sends it away. It stays your pet, and Call Pet brings it back." or "Calls it to your side."
				if known and not fight then call.casts = { type1 = "spell", spell1 = name } end
			else
				local can = PetCanBeDismissed == nil or PetCanBeDismissed()
				call:SetText("Dismiss")
				J.SetEnabled(call, can and not fight)
				call.tip = "Sends it away for good. Summon it again with its spell."
				call.run = function () PetDismiss() end
			end
			J.SetEnabled(rename, c.out and not c.dead and PetCanBeRenamed() and true or false)
		end
		J.CastersChanged()
		if db.diet and not (c and c.mine and p) then db.diet = nil end
	end

	-----------------------------------------
	-- middle: the stats, or the Stables

	local middle = CreateFrame("Frame", nil, body)
	middle:SetPoint("TOPLEFT", card, "TOPRIGHT", GAP, 0)
	middle:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", -RIGHT - GAP, 0)
	local stats = J.CreateTitledCard(middle, "Stats")
	stats:SetAllPoints(middle)
	local area = J.CreateScrollArea(stats)
	area:SetPoint("TOPLEFT", stats, "TOPLEFT", 8, -30)
	area:SetPoint("BOTTOMRIGHT", stats, "BOTTOMRIGHT", -10, 8)
	local empty = stats:CreateFontString(nil, "OVERLAY", "GameFontDisable")
	empty:SetPoint("CENTER", stats, "CENTER", 0, 0)
	empty:SetWidth(320)
	local host = CreateFrame("Frame", nil, middle)
	host:SetAllPoints(middle)

	-- The numbers shown: of the pet that is out, else the last ones seen.
	local function numbers(c)
		if not c then return nil end
		if c.out then return state.live and (not c.p or state.live.number == c.p.number) and state.live.stats or nil end
		local kept = c.p and JournalCharDB.petStats[c.p.number]
		return kept and kept.stats, kept and kept.at
	end
	local shown -- what numbers gave last, for the caps and the titles
	local function capOf(r) return CAPS[r.stat] and shown and shown["cap_" .. r.stat] or nil end
	local function capWords(r, cap)
		local reached = cap[1] >= cap[2] - 0.005
		return "|cff" .. (reached and "40ff40" or "9d9d9d") .. S.outOf(CAPS[r.stat][1], cap[1], cap[2]) .. "|r", reached
	end
	local function titleOf(r) return r.title and r.title(shown or {}) or r.name end

	local function loadSources(key, done)
		if state.sources[key] ~= nil then return end
		local sources = state.sources
		sources[key] = false
		J.Request("CSTE", { (key:gsub("^pet%.", "")) }, function (result)
			sources[key] = result and result.rows or nil
			if result and state.sources == sources then done() end
		end)
	end
	local function loadOpened()
		local c = current()
		if c and c.out then J.LoadOpenedStats(state, loadSources, renderStats) end
	end

	local function hover(row)
		local r = row.r
		local function tell()
			local c = current()
			GameTooltip:SetOwner(row, "ANCHOR_CURSOR")
			GameTooltip:SetText(titleOf(r), 1, 0.82, 0)
			GameTooltip:AddLine(r.tip, 1, 1, 1, 1)
			GameTooltip:AddDoubleLine("Total", S.total(r, row.v), 0.8, 0.8, 0.8, 1, 1, 1)
			local cap = capOf(r)
			if cap then
				local _, reached = capWords(r, cap)
				GameTooltip:AddLine("At " .. S.num(cap[2], 2) .. CAPS[r.stat][1] .. ", " .. CAPS[r.stat][2] .. ".", reached and 0.25 or 0.6, reached and 1 or 0.6, reached and 0.25 or 0.6, 1)
			end
			local list = c and c.out and state.sources[r.key]
			if type(list) == "table" then
				local groups, amount = S.breakdown(r, row.v, list)
				if #groups > 0 then GameTooltip:AddLine(" ") end
				for _, g in ipairs(groups) do GameTooltip:AddDoubleLine("|T" .. g.is.icon .. ":12|t " .. g.is.name, amount(g), 1, 0.82, 0, 1, 1, 1) end
			end
			GameTooltip:AddLine(state.opened[r.key] and "Click to close what it comes from." or "Click to list what it comes from.", 0.6, 0.6, 0.6, 1)
			GameTooltip:Show()
			return c and c.out
		end
		if tell() then loadSources(r.key, function () if row:IsVisible() and row.r == r and GameTooltip:IsOwned(row) then tell() end end) end
	end

	local list = J.CreateStatList(area.content, {
		nameAt = 24, redraw = function () renderStats() end,
		opened = function () return state.opened end, unfolded = function () return state.unfolded end, closed = function () return state.closed end,
		listed = function (key)
			local c = current()
			if not (c and c.out) then return "Call the pet to see this." end
			return state.listed[key]
		end,
		breakdown = S.breakdown, icon = function (g) return g.icon end,
		title = titleOf, total = S.total, lit = S.has,
		cap = capOf, bar = function (row) return J.CreateBar(row, 7, true) end,
		showCap = function (bar, cap, width)
			bar:SetCount(math.min(cap[1], cap[2]), cap[2])
			for key in pairs(CAPS) do if shown["cap_" .. key] == cap then return (capWords({ stat = key }, cap)) end end
		end,
		hover = hover,
		toggled = function (key)
			state.listed[key] = state.sources[key] or nil
			loadOpened()
		end,
	})

	renderStats = function ()
		if not stats:IsVisible() then return end
		local c = current()
		local values, at = numbers(c)
		shown = values
		list.Begin()
		stats.figure:SetText(c and values and not c.out and "When last summoned, " .. J.FormatDate(at) or "")
		local message
		if not c then
			message = hunter and not P.mine and J.serverReady and "Loading..." or "No pet is with you, so there is nothing to show here."
		elseif not values then
			message = c.out and (state.failed and "The stats couldn't be loaded. Try again in a moment." or "Loading...") or "Its stats show here once you have called it with this page open."
		end
		empty:SetText(message or "")
		local width, y = area:GetWidth() - 14, 0
		y = list.Titles(width, y, message == nil)
		for _, g in ipairs(message and {} or LIST) do
			local rows = {}
			for _, r in ipairs(g.rows) do
				local v = values[r.stat]
				if v and #v > 0 and (r.always or S.has(r, v)) then table.insert(rows, { r = r, v = v }) end
			end
			if #rows > 0 then
				local open = not state.closed[g.group]
				y = list.Section(width, y, g.group, nil, open)
				for _, f in ipairs(open and rows or {}) do y = list.Stat(width, y, f.r, f.v) end
			end
		end
		area:SetContentHeight(y + 8)
	end

	-----------------------------------------
	-- right: the talents and the spells

	local side = CreateFrame("Frame", nil, body)
	side:SetPoint("TOPRIGHT", body, "TOPRIGHT", 0, 0)
	side:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, 0)
	side:SetWidth(RIGHT)
	local talents = J.CreateTitledCard(side, "Talents")
	talents:SetPoint("TOPLEFT", side, "TOPLEFT", 0, 0)
	talents:SetPoint("TOPRIGHT", side, "TOPRIGHT", 0, 0)
	talents:SetHeight(TALENTS)
	local book = J.CreateTitledCard(side, "Spellbook")
	book:SetPoint("TOPLEFT", talents, "BOTTOMLEFT", 0, -8)
	book:SetPoint("BOTTOMRIGHT", side, "BOTTOMRIGHT", 0, 0)
	local none = small(book, "GameFontDisableSmall", "CENTER")
	none:SetPoint("CENTER", book, "CENTER", 0, -8)

	local cells = spellCells(book, (RIGHT - 20) / 2, true)

	renderSpells = function (c)
		local spells = spellsOf(c)
		local room = math.floor(((book:GetHeight() or 200) - 34) / CELL) * 2
		drawCells(cells, book, c, spells, room, 10, 30, (RIGHT - 20) / 2)
		book.figure:SetText(spellCount(spells, room))
		none:SetText(#spells == 0 and (c and "It has no abilities." or "") or "")
		J.CastersChanged()
	end

	local width = 3 * 60 + 32
	local tree = J.CreateTalentTree(talents, { width = RIGHT - 16, height = 262, left = (RIGHT - 16 - width) / 2, top = 8, click = function (t, back, all) if J.PlanTalent(t, PET, back, all) then renderTalents(current()) end end })
	tree:SetPoint("TOPLEFT", talents, "TOPLEFT", 8, -28)
	local points = small(talents)
	local learn = J.CreateButton(talents, "Finalize Plan", 100, 22)
	learn:SetPoint("BOTTOMLEFT", talents, "BOTTOMLEFT", 10, 9)
	learn:SetScript("OnClick", function ()
		local planned = GetGroupPreviewTalentPointsSpent(true, 1) or 0
		J.Confirm("Spend " .. planned .. (planned == 1 and " point" or " points") .. " as planned?", "Finalize", function () LearnPreviewTalents(true) end)
	end)
	local clear = J.CreateButton(talents, "Clear Plan", 88, 22)
	clear:SetPoint("LEFT", learn, "RIGHT", 4, 0)
	clear:SetScript("OnClick", function () ResetGroupPreviewTalentPoints(true, 1) end)
	local reset = J.CreateButton(talents, "Unlearn Talents", 122, 22)
	reset:SetPoint("BOTTOMRIGHT", talents, "BOTTOMRIGHT", -10, 9)
	reset:SetScript("OnClick", function ()
		J.Confirm("Unlearn every talent of |cffffd200" .. (UnitName("pet") or "your pet") .. "|r? All the points come back, and it is free.", "Unlearn", function ()
			P.Order("STBU", nil, function (ok, said)
				if not ok then complain(said or "That didn't work. Try again in a moment.") return end
				ResetGroupPreviewTalentPoints(true, 1) -- a plan went on from what is gone
				refresh(true)
			end)
		end)
	end)
	local untaught = small(talents, "GameFontDisableSmall", "CENTER")
	untaught:SetPoint("CENTER", talents, "CENTER", 0, 0)
	J.PreviewTalents(panel)

	renderTalents = function (c)
		local live = c and c.out and (GetNumTalentTabs(false, true) or 0) > 0
		local data = live and J.LiveTalentTree(1, PET, true) or c and c.p and J.StoredTalentTree(c.p) or nil
		setShown(tree, data ~= nil)
		if data then tree:Set(data) end
		talents.figure:SetText(data and (data.name or "") .. ", " .. data.spent .. (data.spent == 1 and " point" or " points") or "")
		untaught:SetText(data and "" or c and "This pet has no talents." or "")
		setShown(learn, live)
		setShown(clear, live)
		setShown(reset, live)
		points:ClearAllPoints()
		points:SetPoint("BOTTOMLEFT", talents, "BOTTOMLEFT", 12, live and 34 or 14)
		points:SetPoint("RIGHT", talents, "RIGHT", -12, 0)
		points:SetText("")
		if live then
			local left = J.TalentPointsLeft(PET)
			points:SetText(left .. " to place" .. (data.planned > 0 and ", |cff40ff40" .. data.planned .. " planned|r" or ""))
			J.SetEnabled(learn, data.planned > 0)
			J.SetEnabled(clear, data.planned > 0)
			J.SetEnabled(reset, data.spent > data.planned and not c.dead and not (InCombatLockdown() or J.inCombat))
		elseif data then
			points:SetText(c.mine and "Call it to change its talents." or "")
		end
	end

	-----------------------------------------
	-- the diet, over the stats

	local pop = J.SetBox(CreateFrame("Frame", nil, body), 12, 3, { 0.06, 0.05, 0.04, 0.98 }, { 0.75, 0.62, 0.35, 1 })
	pop:SetFrameLevel(body:GetFrameLevel() + 40)
	pop:SetPoint("BOTTOMLEFT", card, "BOTTOMRIGHT", GAP, 0)
	pop:SetSize(330, 344)
	pop:EnableMouse(true)
	pop:Hide()
	local head = pop:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	head:SetPoint("TOPLEFT", pop, "TOPLEFT", 12, -11)
	head:SetPoint("RIGHT", pop, "RIGHT", -30, 0)
	head:SetHeight(14)
	head:SetJustifyH("LEFT")
	local shut = CreateFrame("Button", nil, pop, "UIPanelCloseButton")
	shut:SetSize(26, 26)
	shut:SetPoint("TOPRIGHT", pop, "TOPRIGHT", -2, -3)
	shut:SetScript("OnClick", function () db.diet = nil renderFood() end)
	local kinds = {}
	for i, f in ipairs(FOODS) do
		local b = CreateFrame("Frame", nil, pop)
		b:SetSize(50, 50)
		b:SetPoint("TOPLEFT", pop, "TOPLEFT", 12 + (i - 1) * 51, -34)
		b:EnableMouse(true)
		b.icon = b:CreateTexture(nil, "ARTWORK")
		b.icon:SetSize(30, 30)
		b.icon:SetPoint("TOP", b, "TOP", 0, 0)
		b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
		b.cross = b:CreateTexture(nil, "OVERLAY")
		b.cross:SetTexture("Interface\\RaidFrame\\ReadyCheck-NotReady")
		b.cross:SetSize(22, 22)
		b.cross:SetPoint("CENTER", b.icon, "CENTER", 0, 0)
		b.name = small(b, nil, "CENTER")
		b.name:SetPoint("BOTTOM", b, "BOTTOM", 0, 2)
		b.name:SetText(f.name)
		J.SetTooltip(b, function (tip) tip:SetText(b.tip, 1, 1, 1, 1, true) end)
		kinds[i] = b
	end
	local under = small(pop, "GameFontNormalSmall")
	under:SetPoint("TOPLEFT", pop, "TOPLEFT", 12, -90)
	under:SetText("In Your Bags")
	local inset = J.CreateInset(pop)
	inset:SetPoint("TOPLEFT", pop, "TOPLEFT", 8, -104)
	inset:SetPoint("BOTTOMRIGHT", pop, "BOTTOMRIGHT", -8, 38)
	local hint = small(pop, "GameFontDisableSmall")
	hint:SetPoint("BOTTOMLEFT", pop, "BOTTOMLEFT", 12, 8)
	hint:SetPoint("RIGHT", pop, "RIGHT", -12, 0)
	hint:SetHeight(26)
	local foods
	local function drawFood()
		if not foods then return end
		local count, offset = foods.Begin()
		local rows = state.food and state.food.rows or {}
		local c = current()
		local can = c and c.out and not c.dead and IsSpellKnown(FEED) and not InCombatLockdown() and not J.inCombat
		for i = 1, count do
			local b, r = foods.rows[i], rows[offset + i]
			b.food = r
			setShown(b, r ~= nil)
			b.casts = nil
			if r then
				local name, _, quality = GetItemInfo(r.item)
				if not name then J.QueryItem(r.item) end
				local g = GAIN[r.gain] or GAIN[0]
				b.icon:SetTexture(J.ItemIcon(r.item))
				b.name:SetText((name or "Loading...") .. " |cff999999x" .. r.count .. "|r")
				b.gain:SetText(g[1])
				b.gain:SetTextColor(g[2], g[3], g[4])
				b.icon:SetDesaturated(not can or r.gain == 0)
				if can and name and r.gain > 0 then b.casts = { type1 = "macro", macrotext1 = "/cast " .. GetSpellInfo(FEED) .. "\n/use " .. name } end
			end
		end
		foods.Update(#rows, not state.food and "Loading..." or #rows == 0 and "Nothing in your bags is food for it." or nil)
		hint:SetText(not (c and c.out) and "Call it to feed it." or c.dead and "Revive it to feed it." or not can and not IsSpellKnown(FEED) and "This character hasn't learned Feed Pet." or not can and "It can't be fed in combat." or "Click a food to feed it, or drop it on the pet's picture. It eats for 20 seconds, and stops when a fight starts.")
		J.CastersChanged()
	end
	foods = J.CreateList(inset, 26, function (b)
		b.icon = b:CreateTexture(nil, "ARTWORK")
		b.icon:SetSize(20, 20)
		b.icon:SetPoint("LEFT", b, "LEFT", 4, 0)
		b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
		b.gain = small(b, nil, "RIGHT")
		b.gain:SetPoint("RIGHT", b, "RIGHT", -4, 0)
		b.name = small(b)
		b.name:SetPoint("LEFT", b.icon, "RIGHT", 6, 0)
		b.name:SetPoint("RIGHT", b.gain, "LEFT", -6, 0)
		J.CreateHighlight(b)
		b:SetScript("OnEnter", function (self) if self.food then J.ShowItemTooltip(self, self.food.item) end end)
		b:SetScript("OnLeave", function () GameTooltip:Hide() end)
		b.link = function () return b.food and select(2, GetItemInfo(b.food.item)) end
		b:SetScript("OnClick", function (self) if self.food and IsModifiedClick() then J.HandleItemClick(self.food.item, GetItemInfo(self.food.item), 1) end end)
		J.MakeCaster(b)
	end, drawFood)

	renderFood = function ()
		local c = current()
		local open = db.diet and c ~= nil and c.mine and c.p ~= nil or false
		setShown(pop, open)
		if not open then return end
		head:SetText("What " .. c.name .. " Eats")
		for i, f in ipairs(FOODS) do
			local b, eats = kinds[i], false
			for _, k in ipairs(f.kinds) do eats = eats or has(state.food and state.food.mask, k) end
			b.icon:SetTexture(J.ItemIcon(f.item))
			b.icon:SetDesaturated(not eats)
			b.icon:SetAlpha(eats and 1 or 0.45)
			setShown(b.cross, state.food ~= nil and not eats)
			if eats then b.name:SetTextColor(1, 1, 1) else b.name:SetTextColor(0.5, 0.5, 0.5) end
			b.tip = eats and "It eats " .. f.name:lower() .. "." or "It doesn't eat " .. f.name:lower() .. "."
		end
		drawFood()
	end
	diet:SetScript("OnClick", function ()
		db.diet = not db.diet or nil
		if db.diet then loadFood() end
		renderFood()
	end)
	J.SetTooltip(diet, "What it eats, and the food you have for it.")

	-----------------------------------------
	-- all of it

	-- Draws what goes by the pet shown; the Stables draw themselves and call this.
	local function drawPet()
		local c = current()
		renderActives(c) -- first: it says how much room the model has
		renderCard(c)
		renderSpells(c)
		renderTalents(c)
		renderFood()
		renderStats()
	end
	stables = J.CreateStables(host, { picked = function () drawPet() end, refresh = function () refresh(true) end })

	-- At every visit that finds no pet, and only once the server has said so.
	local function warnNoPet()
		if state.warned or db.view ~= "pet" or not panel:IsVisible() or J.NoticeShown() then return end
		if hunter and not P.mine then return end
		state.warned = true
		if not current() then StaticPopup_Show("JOURNAL_NO_PET") end
	end

	renderAll = function (keep)
		if not shell.Ready() then return end
		shell.Show()
		local stable = db.view == "stable"
		setShown(stats, not stable)
		setShown(host, stable)
		if stable then stables.Render(keep) else drawPet() end
		if current() then StaticPopup_Hide("JOURNAL_NO_PET") end
	end

	loadLive = function ()
		if not isOut() or not J.serverReady then
			state.live = nil
			return
		end
		state.asked = state.asked + 1
		local mine = state.asked
		J.Request("CSTA", nil, function (result)
			if state.asked ~= mine then return end
			state.failed = result == nil
			local by = result and S.byKey(result.rows) or {}
			local pet = by.pet
			state.live, state.sources = nil, {}
			if pet then
				by.pet = nil
				state.live = { number = pet[1], happiness = pet[2], most = pet[3], creature = pet[4], stats = by }
				-- Only a hunter's pet is known by its number when it is away.
				if hunter then JournalCharDB.petStats[pet[1]] = { at = time(), stats = by } end
			end
			if panel:IsVisible() then drawPet() loadOpened() end
		end)
	end
	loadFood = function ()
		if not hunter then return end
		J.Request("STBF", nil, function (result)
			if not result then return end
			local rows = {}
			for _, r in ipairs(result.rows) do table.insert(rows, { item = r[1], count = r[2], kind = r[3], gain = r[4] }) end
			table.sort(rows, function (a, b) if a.gain ~= b.gain then return a.gain > b.gain end return a.item < b.item end)
			state.food = { rows = rows, mask = tonumber(result.meta[2]) or 0 }
			if panel:IsVisible() then renderFood() end
		end)
	end
	refresh = function (keep)
		loadLive()
		if db.diet then loadFood() end
		P.Load(function (m)
			if not m then return end
			-- What is kept of a pet that is gone goes too.
			for number in pairs(JournalCharDB.petStats) do if hunter and m.hunter and not m.byNumber[number] then JournalCharDB.petStats[number] = nil end end
			if panel:IsVisible() then
				renderAll(keep)
				warnNoPet()
			end
		end)
		if db.view == "stable" and not P.looks then P.LoadLooks(function () if panel:IsVisible() and db.view == "stable" then renderAll(true) end end) end
	end

	show = function (view)
		if db.view == view then return end
		db.view, db.diet = view, nil
		state.warned = view ~= "pet"
		renderAll()
		if view == "stable" and not P.looks then P.LoadLooks(function () if panel:IsVisible() then renderAll(true) end end) end
		if view == "stable" then stables.Warn() else StaticPopup_Hide("JOURNAL_STABLE_NOT_HUNTER") warnNoPet() end
	end

	function panel.Render()
		state.warned = false
		renderAll()
		if J.serverReady then refresh() end
		if db.view == "stable" then stables.Warn() end
	end
	J.CharPet = { show = show, state = state, current = current, stables = stables, tree = tree, cells = cells, actives = activeCells, drop = drop, model = model, foods = foods, pop = pop, card = card, stats = stats, call = call, diet = diet, LIST = LIST, refresh = refresh } -- the pop-up, and tools/char_pet_test.lua

	J.On("READY", function () if panel:IsVisible() then panel.Render() end end)
	J.On("NOTICE_CLOSED", function () if panel:IsVisible() then warnNoPet() end end)
	J.On("MASTER_VIEW", function () if panel:IsVisible() and db.view == "stable" then renderAll() stables.Warn() end end)
	J.On("COLLECTION_PINS", function (key) if key == P.PINS and panel:IsVisible() then renderAll(true) end end)
	J.On("COMBAT", function () if panel:IsVisible() then drawPet() end end)
	J.On("ITEM_INFO", function () if pop:IsVisible() then drawFood() end end)
	J.On("CACHE_RESET", function ()
		state.live, state.food, state.sources, state.listed = nil, nil, {}, {}
	end)
	J.On("START_OVER", function ()
		db.view, db.diet = "pet", nil
		state.opened, state.unfolded, state.closed, state.listed = {}, {}, {}, {}
		stables.StartOver()
	end)
	panel:HookScript("OnHide", function () StaticPopup_Hide("JOURNAL_NO_PET") StaticPopup_Hide("JOURNAL_STABLE_NOT_HUNTER") end)

	-- What changes while the page is open. Whether it lives, its name, happiness, and experience are drawn at once, the rest asks the server, once for all the events of a moment.
	local events = CreateFrame("Frame", nil, panel)
	for _, e in ipairs({ "UNIT_PET", "UNIT_HEALTH", "UNIT_HAPPINESS", "UNIT_PET_EXPERIENCE", "UNIT_LEVEL", "UNIT_NAME_UPDATE", "UNIT_AURA", "UNIT_ATTACK_POWER", "UNIT_STATS", "PET_BAR_UPDATE", "SPELLS_CHANGED", "PET_TALENT_UPDATE", "PREVIEW_PET_TALENT_POINTS_CHANGED", "PET_STABLE_SHOW", "PET_STABLE_UPDATE", "PET_STABLE_CLOSED", "BAG_UPDATE" }) do events:RegisterEvent(e) end
	local LIVE = { UNIT_HEALTH = true, UNIT_HAPPINESS = true, UNIT_PET_EXPERIENCE = true, UNIT_NAME_UPDATE = true }
	local ASKS = { UNIT_LEVEL = true, UNIT_AURA = true, UNIT_ATTACK_POWER = true, UNIT_STATS = true, PET_TALENT_UPDATE = true, UNIT_HAPPINESS = true }
	local WHOLE = { UNIT_PET = true, PET_STABLE_SHOW = true, PET_STABLE_UPDATE = true, PET_STABLE_CLOSED = true }
	events:SetScript("OnEvent", function (_, event, unit)
		if not panel:IsVisible() or not J.serverReady then return end
		if WHOLE[event] then
			if event == "UNIT_PET" and unit ~= "player" then return end
			-- The client knows at once whether a pet is out; the server's list follows.
			J.Debounce("charpet-draw", 0, function () if panel:IsVisible() then drawPet() end end)
			J.Debounce("charpet", 1, function () if panel:IsVisible() and J.serverReady and not stables.Busy() then refresh(true) end end)
			return
		end
		if event == "BAG_UPDATE" then
			if db.diet then J.Debounce("charpet-food", 0.5, function () if panel:IsVisible() then loadFood() end end) end
			return
		end
		if event:find("^UNIT_") and unit ~= "pet" and not (unit == "player" and ASKS[event]) then return end
		if LIVE[event] then
			J.Debounce("charpet-bars", 0.1, function () if panel:IsVisible() then renderCard(current()) end end)
		elseif not ASKS[event] then
			J.Debounce("charpet-draw", 0, function () if panel:IsVisible() then drawPet() end end)
		end
		if ASKS[event] and isOut() then J.Debounce("charpet-stats", 1.5, function () if panel:IsVisible() then loadLive() end end) end
	end)

	J.RegisterPlace(KEY, {
		get = function ()
			if db.view ~= "stable" then return { view = db.view, name = "Pet" } end
			local group, pet = stables.Get()
			return { view = "stable", group = group, id = pet and pet.number, name = pet and pet.name or "Stables" }
		end,
		same = function (a, b) return a.view == b.view and a.id == b.id end,
		set = function (p)
			db.view = p.view
			if p.view == "stable" then stables.Set(p.group, p.id) end
			renderAll(true)
		end,
	})
	renderAll()
end

Journal.TofuTab(KEY, {
	enabled = true,
	icon = "Interface\\Icons\\Ability_Hunter_BeastCall",
	build = build,
	onShow = function (p) if p.Render then p.Render() end end,
})

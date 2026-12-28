-- Dungeons & Raids: the list. Core's catalog page (CorePage.lua) with a wall of tiles in place of its rows and panel: each instance with its Dungeon Finder art, name, levels, and bosses defeated. Over the tiles, for a character that is still progressing, the raid tier that is open now, the next one with what opens it, and the one after. A search also finds instances by their acronyms, and bosses and loot, which the server looks for (F).
--
-- Entries: an instance for each expansion it has a version in, so 40 player Onyxia and Naxxramas stand beside the ones of Wrath. { id, inst, tier (0 Classic, 1 The Burning Crusade, 2 Wrath of the Lich King), name, era (the stage it opens at), low, high, best (levels), short (acronyms) }.

local J = Journal
local setShown = J.SetShown
local KEY = "dungeons"

-- Raids in the order they're usually done (map ids), after their progression stage.
local RAID_ORDER = {
	409, 249, 309, 469, 509, 531, 533,          -- Molten Core, Onyxia, Zul'Gurub, Blackwing Lair, Ahn'Qiraj, Naxxramas
	532, 565, 544, 568, 548, 550, 534, 564, 580, -- Karazhan, Gruul, Magtheridon, Zul'Aman, Serpentshrine, Tempest Keep,
	                                             -- Hyjal, Black Temple, Sunwell
	615, 616, 624, 603, 649, 631, 724,          -- Obsidian Sanctum, Eye of Eternity, Archavon, Ulduar, Crusader,
	                                             -- Icecrown Citadel, Ruby Sanctum
}
local raidRank = {}
raidRank[229] = 0 -- Upper Blackrock Spire, before Molten Core
for i, map in ipairs(RAID_ORDER) do raidRank[map] = raidRank[map] or i end

local BLACKROCK_SPIRE = 229 -- one map with a dungeon and a raid
-- What players call them, by map. The first one is the usual one.
local ACRONYMS = {
	[389] = "RFC", [36] = "DM, VC", [43] = "WC", [33] = "SFK", [48] = "BFD", [34] = "Stocks", [47] = "RFK", [90] = "Gnomer", [189] = "SM", [129] = "RFD", [70] = "Ulda",
	[209] = "ZF", [349] = "Mara", [109] = "ST", [230] = "BRD", [429] = "DM", [289] = "Scholo", [329] = "Strat",
	[409] = "MC", [249] = "Ony", [469] = "BWL", [309] = "ZG", [509] = "AQ20", [531] = "AQ40", [533] = "Naxx",
	[543] = "Ramps", [542] = "BF", [547] = "SP", [546] = "UB", [557] = "MT", [558] = "AC", [560] = "OHF, OHB", [556] = "SH, Seth", [545] = "SV", [540] = "SH", [555] = "SL, Slabs", [269] = "BM", [554] = "Mech", [553] = "Bota", [552] = "Arc", [585] = "MGT",
	[532] = "Kara", [565] = "GL", [544] = "Mag", [548] = "SSC", [550] = "TK", [534] = "MH", [564] = "BT", [568] = "ZA", [580] = "SWP",
	[574] = "UK", [576] = "Nex", [601] = "AN", [619] = "OK", [600] = "DTK", [608] = "VH", [604] = "GD", [599] = "HoS", [602] = "HoL", [578] = "Occ", [595] = "CoS", [575] = "UP", [650] = "ToC", [632] = "FoS", [658] = "PoS", [668] = "HoR",
	[615] = "OS", [616] = "EoE", [624] = "VoA", [603] = "Uld", [649] = "ToC, ToGC", [631] = "ICC", [724] = "RS",
}
-- What brings a character to a stage (mod-individual-progression: checkKillProgression, and three quests).
J.STAGE_OPENED_BY = { -- for the instance's page too
	[1] = "Defeat Ragnaros in Molten Core", [3] = "Defeat Nefarian in Blackwing Lair", [4] = "Complete the quest Bang a Gong!", [6] = "Defeat C'Thun in Temple of Ahn'Qiraj",
	[8] = "Complete the quest Into the Breach", [9] = "Defeat Prince Malchezaar in Karazhan", [10] = "Defeat Kael'thas Sunstrider in Tempest Keep", [12] = "Defeat Illidan Stormrage in Black Temple",
	[13] = "Defeat Kil'jaeden in Sunwell Plateau", [14] = "Defeat Kel'Thuzad in Naxxramas", [15] = "Defeat Yogg-Saron in Ulduar", [16] = "Defeat Anub'arak in Trial of the Crusader",
	[17] = "Defeat The Lich King in Icecrown Citadel",
}

local COLUMNS, TILE_HEIGHT, ART_HEIGHT, GAP = 4, 128, 84, 8
local BAR_HEIGHT, RESULT_ROW = 56, 30
local LEAST_ASKED = 3 -- letters the server's search needs

local home = CreateFrame("Frame", nil, J.pageArea)
home:SetAllPoints(J.pageArea)

-----------------------------------------
-- entries

local entries

local function buildEntries(list)
	local out = {}
	for _, inst in ipairs(list) do
		for tier in pairs(inst.tiers) do
			local era = 99
			for _, v in ipairs(J.VariantsFor(inst, tier)) do era = math.min(era, v.reqState or 0) end
			local low, high = J.TierLevels(inst, tier)
			local best = not inst.raid and (inst.targetLevel or 0) > 0 and inst.targetLevel or (low + high) / 2
			local short = inst.map == BLACKROCK_SPIRE and (inst.raid and "UBRS" or "LBRS") or ACRONYMS[inst.map]
			local words = { inst.name:lower() }
			for word in (short or ""):gmatch("[^, ]+") do table.insert(words, word:lower()) end
			table.insert(out, { id = inst.id * 10 + tier, inst = inst, tier = tier, name = inst.name, era = J.Has(J.HELLO_PROGRESSION) and era or 0, low = low, high = high, best = best, short = short, words = words })
		end
	end
	table.sort(out, function (a, b)
		if a.era ~= b.era then return a.era < b.era end
		if a.inst.raid ~= b.inst.raid then return not a.inst.raid end
		local x, y = a.inst.raid and raidRank[a.inst.map] or a.best, b.inst.raid and raidRank[b.inst.map] or b.best
		if (x or 99) ~= (y or 99) then return (x or 99) < (y or 99) end
		return a.name < b.name
	end)
	return out
end

local function count(e) return J.BossCount(e.inst, J.ViewFor(KEY)) end
local function cleared(e, view)
	local done, total = J.BossCount(e.inst, view)
	return done ~= nil and total > 0 and done >= total
end
local function started(e, view)
	local done = J.BossCount(e.inst, view) or 0
	return done > 0 and not cleared(e, view)
end

-- The name whole or in part, or the start of an acronym.
local function matches(e, text)
	if e.words[1]:find(text, 1, true) then return true end
	for i = 2, #e.words do if e.words[i]:sub(1, #text) == text then return true end end
	return false
end

J.UseFilter(KEY, {
	J.Filters.Progress(cleared, { "cleared", "All bosses defeated" }, { "untouched", "No boss defeated" }, { "started", "Some bosses defeated", started }),
	J.Filters.Locked(cleared),
})

-----------------------------------------
-- Organize

local ICONS = "Interface\\Icons\\"
local DUNGEONS = { id = "D", order = 1, name = "Dungeons", icon = ICONS .. "Achievement_Boss_EdwinVancleef" }
local RAIDS = { id = "R", order = 2, name = "Raids", icon = ICONS .. "INV_Misc_Bone_HumanSkull_01" }
local CONTINENTS = { ek = 1, kal = 2, out = 3, nor = 4 }
local LEVELS = { { 30, "Level 15 to 29", 20 }, { 45, "Level 30 to 44", 40 }, { 60.5, "Level 45 to 60", 60 }, { 70.5, "Level 61 to 70", 70 }, { 999, "Level 71 to 80", 80 } }

local function kindNode(e) return e.inst.raid and RAIDS or DUNGEONS end
local function expansionNode(e) return J.EXPANSIONS[e.tier + 1] end
local function under(top, node) return { top, J.Derive(node, { id = top.id .. "/" .. node.id }) } end

local continentOf -- [zone's name] = its continent's row
local function continentNode(e)
	if not continentOf then
		local rows = {}
		for _, c in ipairs(J.WORLD_CONTINENTS) do rows[c.key] = { id = c.key, order = CONTINENTS[c.key] or 9, name = c.name, icon = J.NameIcon(c.name) } end
		continentOf = { [""] = { id = "elsewhere", order = 10, name = "Elsewhere", icon = J.NameIcon("Dalaran") } }
		for _, z in pairs(J.WORLD_ZONES) do continentOf[z.name] = rows[z.continent] end
	end
	return continentOf[e.inst.zone] or continentOf[""]
end
local function levelNode(e)
	for i, l in ipairs(LEVELS) do if e.best < l[1] then return { id = "l" .. i, order = i, name = l[2], icon = ICONS .. "Achievement_Level_" .. l[3] } end end
end
local function stageNode(e)
	return { id = "s" .. e.era, order = e.era, name = "Stage " .. e.era, icon = J.FACETS.expansion:of(e).icon, tip = J.TIER_NAMES[e.era] }
end

local ORDERS = {
	{ key = "expansion", name = "By expansion", tip = "Each expansion's dungeons and raids.", path = function (e) return under(expansionNode(e), kindNode(e)) end },
	{ key = "kind", name = "By type", tip = "Dungeons, then raids, each by expansion.", path = function (e) return under(kindNode(e), expansionNode(e)) end },
	{ key = "zone", name = "By zone", tip = "Where the entrance is.", path = function (e)
		local zone = e.inst.zone ~= "" and e.inst.zone or "Unknown"
		return under(continentNode(e), { id = zone, name = zone, icon = J.NameIcon(zone) })
	end },
	{ key = "level", name = "By level", tip = "The level each one is best done at.", path = function (e) return under(levelNode(e), kindNode(e)) end },
	{ key = "stage", name = "By progression stage", tip = "The stage that opens each one.", when = function () return J.Has(J.HELLO_PROGRESSION) end, path = function (e) return under(stageNode(e), kindNode(e)) end },
}

-----------------------------------------
-- the raid tiers

-- { stage, raids = { entries }, also = { names of dungeons it opens beside them } }, by stage. Upper Blackrock Spire is no tier's raid.
local function raidTiers()
	local byStage, out = {}, {}
	for _, e in ipairs(entries) do
		if e.inst.raid and e.inst.map ~= BLACKROCK_SPIRE then
			local t = byStage[e.era]
			if not t then
				t = { stage = e.era, raids = {}, also = {} }
				byStage[e.era] = t
				table.insert(out, t)
			end
			table.insert(t.raids, e)
		end
	end
	for _, e in ipairs(entries) do if not e.inst.raid and byStage[e.era] then table.insert(byStage[e.era].also, e.name) end end
	table.sort(out, function (a, b) return a.stage < b.stage end)
	return out
end

local function namesOf(tier)
	local names = {}
	for _, e in ipairs(tier.raids) do table.insert(names, e.name) end
	if #names < 3 then return table.concat(names, " and ") end
	names[#names] = "and " .. names[#names]
	return table.concat(names, ", ")
end

-- The open tier, and the two after it. nil for a character that isn't progressing, or is done with it.
local function currentTiers()
	if not J.Has(J.HELLO_PROGRESSION) or (J.state or 18) >= 18 then return nil end
	local all, at = raidTiers(), 0
	for i, t in ipairs(all) do if not J.StageLocked(t.stage) then at = i end end
	return all[at], all[at + 1], all[at + 2]
end

local function createTierBar(parent, page)
	local bar = J.CreateInset(parent)
	bar:SetHeight(BAR_HEIGHT)
	bar.cells = {}
	for i = 1, 3 do
		local c = CreateFrame("Button", nil, bar)
		c.title = c:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		c.name = c:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		c.how = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		for n, fs in ipairs({ c.title, c.name, c.how }) do
			fs:SetPoint("TOPLEFT", c, "TOPLEFT", 8, 6 - n * 14)
			fs:SetPoint("RIGHT", c, "RIGHT", -8, 0)
			fs:SetHeight(n == 2 and 14 or 12)
			fs:SetJustifyH("LEFT")
		end
		c.how:SetTextColor(0.75, 0.75, 0.75)
		J.CreateHighlight(c, 0.2)
		J.SetTooltip(c, function (tip, self)
			local t = self.tier
			if not t then return end
			tip:AddLine(self.title:GetText())
			tip:AddLine(namesOf(t), 1, 1, 1, true)
			if #t.also > 0 then tip:AddLine("Dungeons of this stage: " .. table.concat(t.also, ", ") .. ".", 0.8, 0.8, 0.8, true) end
			if self.howText then tip:AddLine(self.howText .. ".", 0.8, 0.8, 0.8, true) end
			tip:AddLine("Click to list what this stage opens.", 0.5, 1, 0.5)
		end)
		c:SetScript("OnClick", function (self)
			if self.tier then page.OpenAt("stage", "s" .. self.tier.stage) end
		end)
		bar.cells[i] = c
	end
	function bar:Update(width)
		local open, second, third = currentTiers()
		setShown(self, open ~= nil)
		if not open then return false end
		local each = (width - 8) / 3
		for i, t in ipairs({ open, second or false, third or false }) do
			local c = self.cells[i]
			setShown(c, t and true or false)
			c.tier = t or nil
			if t then
				c:ClearAllPoints()
				c:SetPoint("TOPLEFT", self, "TOPLEFT", 4 + (i - 1) * each, -4)
				c:SetSize(each, BAR_HEIGHT - 8)
				c.title:SetText((i == 1 and "Your raid tier" or i == 2 and "Next" or "After that") .. ", stage " .. t.stage)
				c.name:SetText(namesOf(t))
				c.howText = i > 1 and J.STAGE_OPENED_BY[t.stage] or nil
				if i == 1 then
					-- The stage is this character's own, and so is the count.
					local done, total = 0, 0
					for _, e in ipairs(t.raids) do
						local d, n = J.BossCount(e.inst, "C")
						done, total = done + (d or 0), total + (n or 0)
					end
					c.how:SetText(total > 0 and J.Count(done, total) .. " bosses defeated by this character" or "")
				else
					c.how:SetText(c.howText or "")
				end
			end
		end
		return true
	end
	return bar
end

-----------------------------------------
-- a tile

local GENERIC_BG = "Interface\\LFGFrame\\UI-LFG-BACKGROUND-QUESTPAPER"

-- The Dungeon Finder's art of an instance on a texture of its own shape, cropped to it: across is how much of the art's width shows. For the instance's page too.
function J.SetInstanceArt(texture, inst, width, height)
	if inst.texture and texture:SetTexture("Interface\\LFGFrame\\UI-LFG-BACKGROUND-" .. inst.texture) then
		-- The picture fills 0.03 to 0.66 across and 0.05 to 0.62 down of its file, which is twice as wide as high.
		local down = math.min(0.57, 0.63 * 2 * height / width)
		local top = 0.05 + (0.57 - down) / 2
		texture:SetTexCoord(0.03, 0.66, top, top + down)
		texture:SetVertexColor(1, 1, 1)
	else
		texture:SetTexture(GENERIC_BG)
		texture:SetTexCoord(0, 0.6, 0, 0.6 * height / width)
		texture:SetVertexColor(0.5, 0.45, 0.4)
	end
end

local function levelsText(e) return e.low == e.high and "Level " .. e.low or "Level " .. e.low .. "-" .. e.high end

local function tileTip(self)
	local e = self.entry
	if not e then return end
	local inst, view = e.inst, J.ViewFor(KEY)
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	GameTooltip:SetText(e.name)
	GameTooltip:AddLine((inst.raid and "Raid" or "Dungeon") .. ", " .. J.LevelText(inst, e.tier):lower(), 1, 1, 1)
	if e.short then GameTooltip:AddLine("Also called " .. e.short, 0.8, 0.8, 0.8) end
	for _, v in ipairs(J.VariantsFor(inst, e.tier)) do
		local locked = J.IsLocked(v)
		GameTooltip:AddDoubleLine(v.label, locked and J.StageName(v.reqState) or v.players .. " players", 1, 0.82, 0, locked and 1 or 0.8, locked and 0.3 or 0.8, locked and 0.3 or 0.8)
	end
	if #inst.wings > 0 then
		local names = {}
		for _, w in ipairs(inst.wings) do table.insert(names, w.name) end
		GameTooltip:AddLine("Wings: " .. table.concat(names, ", "), 0.8, 0.8, 0.8, true)
	end
	local text = J.BossCountText(inst, view)
	if text then GameTooltip:AddDoubleLine((J.FACTION_NAME[view] or view == "E" and "Your account" or "This character") .. ": bosses defeated", text, 1, 0.82, 0, 1, 1, 1) end
	if inst.zone ~= "" then GameTooltip:AddLine("Entrance: " .. inst.zone, 0.8, 0.8, 0.8) end
	J.AddLockLine(GameTooltip, e.era)
	GameTooltip:Show()
end

local function makeTile(parent)
	local t = CreateFrame("Button", nil, parent)
	t:SetHeight(TILE_HEIGHT)
	t.art = t:CreateTexture(nil, "BACKGROUND")
	t.art:SetPoint("TOPLEFT", t, "TOPLEFT", 3, -3)
	t.art:SetPoint("TOPRIGHT", t, "TOPRIGHT", -3, -3)
	t.art:SetHeight(ART_HEIGHT)
	t.strip = t:CreateTexture(nil, "BACKGROUND")
	t.strip:SetTexture(0.08, 0.06, 0.03, 1)
	t.strip:SetPoint("TOPLEFT", t.art, "BOTTOMLEFT")
	t.strip:SetPoint("BOTTOMRIGHT", t, "BOTTOMRIGHT", -3, 3)
	t.icon = t:CreateTexture(nil, "ARTWORK")
	t.icon:SetSize(36, 36)
	t.icon:SetPoint("TOPLEFT", t, "TOPLEFT", 9, -9)
	t.name = t:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	t.name:SetPoint("TOPLEFT", t.art, "BOTTOMLEFT", 7, -4)
	t.name:SetPoint("RIGHT", t, "RIGHT", -8, 0)
	t.name:SetHeight(14)
	t.name:SetJustifyH("LEFT")
	t.bosses = t:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	t.bosses:SetPoint("TOPRIGHT", t.name, "BOTTOMRIGHT", 0, -3)
	t.sub = t:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	t.sub:SetPoint("TOPLEFT", t.name, "BOTTOMLEFT", 0, -3)
	t.sub:SetPoint("RIGHT", t.bosses, "LEFT", -4, 0)
	t.sub:SetHeight(12)
	t.sub:SetJustifyH("LEFT")
	t.sub:SetTextColor(0.83, 0.78, 0.66)
	t.lock = J.CreateLock(t, 22)
	t.lock:SetPoint("TOPRIGHT", t, "TOPRIGHT", -8, -8)
	t.opens = t:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	t.opens:SetPoint("BOTTOM", t.art, "BOTTOM", 0, 6)
	t.opens:SetShadowOffset(1, -1)
	t.yours = J.CreateTag(t)
	t.yours:SetPoint("TOPRIGHT", t, "TOPRIGHT", -8, -8)
	t.yours.back = t.yours:CreateTexture(nil, "BACKGROUND")
	t.yours.back:SetTexture(0.1, 0.3, 0.42, 0.95)
	t.yours.back:SetAllPoints(t.yours)
	t.yours:Set("Your tier")
	t.border = CreateFrame("Frame", nil, t)
	t.border:SetAllPoints(t)
	t.border:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14 })
	t.border:EnableMouse(false)
	function t:PaintBorder(hover)
		if hover then self.border:SetBackdropBorderColor(1, 0.82, 0, 1)
		elseif self.complete then self.border:SetBackdropBorderColor(0.25, 1, 0.25, 1)
		elseif J.dragon then self.border:SetBackdropBorderColor(0.6, 0.5, 0.3, 1)
		else self.border:SetBackdropBorderColor(1, 1, 1, 1) end
	end
	t:SetScript("OnEnter", function (self) self:PaintBorder(true) tileTip(self) end)
	t:SetScript("OnLeave", function (self) self:PaintBorder() GameTooltip:Hide() end)
	t:SetScript("OnClick", function (self)
		if self.entry then J.OpenInstance(self.entry.inst.id, { tier = self.entry.tier }) end
	end)
	return t
end

local function drawTile(t, e, width, yours)
	t.entry = e
	t:SetWidth(width)
	J.SetInstanceArt(t.art, e.inst, width - 6, ART_HEIGHT)
	local icon = e.inst.texture and "Interface\\LFGFrame\\LFGIcon-" .. e.inst.texture
	if icon and t.icon:SetTexture(icon) then
		J.SetPortrait(t.icon, icon)
		t.icon:Show()
	else
		t.icon:Hide()
	end
	local locked = J.StageLocked(e.era)
	t.art:SetDesaturated(locked)
	setShown(t.lock, locked)
	t.opens:SetText(locked and J.StageTag(e.era) or "")
	setShown(t.yours, yours and not locked)
	t.name:SetText(e.name)
	t.sub:SetText(levelsText(e))
	local text, complete = J.BossCountText(e.inst, J.ViewFor(KEY))
	t.bosses:SetText(text or "")
	t.complete = text ~= nil and complete
	if t.complete then t.name:SetTextColor(0.25, 1, 0.25) elseif locked then t.name:SetTextColor(0.6, 0.6, 0.6) else t.name:SetTextColor(1, 0.82, 0) end
	t:PaintBorder()
end

-----------------------------------------
-- a boss or an item the search found

local function makeResult(parent)
	local b = CreateFrame("Button", nil, parent)
	b:SetHeight(RESULT_ROW)
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetSize(24, 24)
	b.icon:SetPoint("LEFT", b, "LEFT", 4, 0)
	b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	b.text:SetPoint("TOPLEFT", b.icon, "TOPRIGHT", 6, 1)
	b.text:SetPoint("RIGHT", b, "RIGHT", -4, 0)
	b.text:SetHeight(14)
	b.text:SetJustifyH("LEFT")
	b.sub = b:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	b.sub:SetPoint("TOPLEFT", b.text, "BOTTOMLEFT", 0, -1)
	b.sub:SetPoint("RIGHT", b, "RIGHT", -4, 0)
	b.sub:SetHeight(12)
	b.sub:SetJustifyH("LEFT")
	J.CreateHighlight(b)
	b:SetScript("OnClick", function (self)
		local r = self.found
		J.OpenInstance(r.instance, r.kind == "L" and { boss = r.boss, variant = r.variant, tab = "loot" } or { boss = r.boss })
	end)
	b:SetScript("OnEnter", function (self) if self.item then J.ShowItemTooltip(self, self.item) end end)
	b:SetScript("OnLeave", function () GameTooltip:Hide() end)
	return b
end

local function drawResult(b, r, inst)
	b.found, b.item = r, r.item
	local function bossName(set)
		J.LoadBosses(inst, function (bosses)
			if b.found ~= r then return end
			for _, boss in ipairs(bosses or {}) do if boss.key == r.boss then set(boss.name) end end
		end)
	end
	if r.kind == "B" then
		b.icon:SetTexture("Interface\\TargetingFrame\\UI-TargetingFrame-Skull")
		b.icon:SetTexCoord(0, 1, 0, 1)
		b.text:SetText("Boss")
		b.text:SetTextColor(1, 1, 1)
		b.sub:SetText(inst.name)
		bossName(function (name) b.text:SetText(name) end)
	else
		b.icon:SetTexture(J.ItemIcon(r.item))
		b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
		local name = GetItemInfo(r.item)
		if not name then J.QueryItem(r.item) end
		b.text:SetText(name or "Item " .. r.item)
		b.text:SetTextColor(J.QualityColor(r.quality))
		b.sub:SetText(J.Chance(r.chance) .. " - " .. inst.name)
		bossName(function (boss) b.sub:SetText(J.Chance(r.chance) .. " - " .. boss .. ", " .. inst.name) end)
	end
end

-----------------------------------------
-- the wall: the tier bar, the tiles, and what else a search found

local wall = {}

local function buildWall(frame, page)
	wall.frame = frame
	wall.bar = createTierBar(frame, page)
	wall.bar:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
	wall.bar:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
	wall.pane = J.CreateInset(frame)
	wall.pane:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
	wall.area = J.CreateScrollArea(wall.pane)
	wall.area:SetPoint("TOPLEFT", wall.pane, "TOPLEFT", 8, -8)
	wall.area:SetPoint("BOTTOMRIGHT", wall.pane, "BOTTOMRIGHT", -28, 8)
	wall.area:SetScript("OnMouseWheel", function (self, delta)
		local most = math.max(0, self.content:GetHeight() - self:GetHeight())
		self:SetVerticalScroll(math.max(0, math.min(most, self:GetVerticalScroll() - delta * 68)))
	end)
	local content = wall.area.content
	wall.tiles = J.CreatePool(function () return makeTile(content) end)
	wall.results = J.CreatePool(function () return makeResult(content) end)
	wall.heads = J.CreatePool(function ()
		local fs = content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		fs:SetJustifyH("LEFT")
		return fs
	end)
	wall.empty = wall.pane:CreateFontString(nil, "OVERLAY", "GameFontDisableLarge")
	wall.empty:SetPoint("CENTER", wall.pane, "CENTER")
	wall.area:HookScript("OnSizeChanged", function () if page.data and home:IsVisible() then page.DrawList() end end)
end

-- What the server finds beside the instances, asked once for each text.
local function lookUp(page)
	local text = page.search:Text():lower()
	if text == "" or #text < LEAST_ASKED then
		wall.asked, wall.found = nil, nil
		return
	end
	if wall.asked == text then return end
	wall.asked, wall.found = text, nil
	J.Search(text, function (list)
		if wall.asked ~= text then return end
		wall.found = list or {}
		if home:IsVisible() then page.DrawList() end
	end)
end

local function drawWall(_, page)
	lookUp(page)
	local bar = wall.bar:Update(wall.frame:GetWidth() or 0)
	wall.pane:SetPoint("TOPLEFT", wall.frame, "TOPLEFT", 0, bar and -BAR_HEIGHT - 4 or 0)
	wall.tiles:Reset()
	wall.results:Reset()
	wall.heads:Reset()
	local open = currentTiers()
	local content, width = wall.area.content, math.max(200, (wall.area:GetWidth() or 0) - 4)
	local each, y = math.floor((width - GAP * (COLUMNS - 1)) / COLUMNS), 0
	for i, e in ipairs(page.entries) do
		local t = wall.tiles:Get()
		local column, row = (i - 1) % COLUMNS, math.floor((i - 1) / COLUMNS)
		t:ClearAllPoints()
		t:SetPoint("TOPLEFT", content, "TOPLEFT", column * (each + GAP), -row * (TILE_HEIGHT + GAP))
		drawTile(t, e, each, open and e.inst.raid and e.inst.map ~= BLACKROCK_SPIRE and e.era == open.stage)
		y = (row + 1) * (TILE_HEIGHT + GAP)
	end
	local found = 0
	for _, kind in ipairs({ { "B", "Bosses" }, { "L", "Loot" } }) do
		local n, half = 0, math.floor((width - GAP) / 2)
		for _, r in ipairs(wall.found or {}) do
			local inst = r.kind == kind[1] and J.Instance(r.instance)
			if inst then
				if n == 0 then
					local h = wall.heads:Get()
					h:ClearAllPoints()
					h:SetPoint("TOPLEFT", content, "TOPLEFT", 2, -y - 4)
					h:SetText(kind[2])
					y = y + 24
				end
				local b = wall.results:Get()
				b:ClearAllPoints()
				b:SetPoint("TOPLEFT", content, "TOPLEFT", n % 2 * (half + GAP), -y - math.floor(n / 2) * RESULT_ROW)
				b:SetWidth(half)
				drawResult(b, r, inst)
				n = n + 1
			end
		end
		y = y + math.ceil(n / 2) * RESULT_ROW
		found = found + n
	end
	wall.area:SetContentHeight(y)
	local waiting = wall.asked and not wall.found
	wall.empty:SetText(found == 0 and #page.entries == 0 and (waiting and "Searching..." or page.message) or "")
	local shown = page.org.Order() .. ":" .. tostring(page.org.Row()) .. ":" .. page.search:Text()
	if wall.shown ~= shown then
		wall.shown = shown
		wall.area:ScrollToTop()
	end
end

-----------------------------------------
-- the page

local asked = -100
local page -- once it was opened
local wanted -- a search asked for before the page is there

local function saved()
	JournalCharDB.dungeonList = JournalCharDB.dungeonList or {}
	return JournalCharDB.dungeonList
end

local function build()
	page = J.CreateCatalogPage(home, {
		key = KEY, saved = saved, loading = "Loading the dungeons and raids...", itemInfo = true,
		data = {
			peek = function () return entries end,
			load = function (_, done)
				asked = GetTime()
				J.LoadInstances(function (_, list)
					if not list then done(nil) return end
					entries = entries or buildEntries(list)
					J.LoadBossKills(function () done(entries) end, true)
				end)
			end,
			outdated = function () return GetTime() - asked > 5 end,
			items = function (data) return data end,
			report = function () end, -- the count comes with the bosses defeated (Data.lua)
		},
		organize = {
			orders = ORDERS, tops = true,
			count = function (e)
				local done, total = count(e)
				return done or 0, total or 0
			end,
		},
		search = { hint = "Search, or UBRS, SFK", least = 2, delay = 0.35, match = matches },
		list = { width = 10 },
		detail = {},
		scene = { build = buildWall, mode = function () return "full" end, draw = drawWall },
	})
	J.searchBox = page.search
end

local function search(text)
	page.search:SetText(text)
	page.search:SetFocus()
end

function home:Refresh()
	if not page then
		J.LoadInstances(function (_, list) entries = list and buildEntries(list) or nil end)
		build()
		J.LoadBossKills(function () end, true)
	else
		page.Open()
	end
	if wanted then
		local text = wanted
		wanted = nil
		search(text)
	end
end

J.On("SEARCH", function (text)
	wanted = text or ""
	if J.view.section ~= KEY or J.view.page ~= "home" then J.OpenSection(KEY, true) end
	if wanted and page and home:IsVisible() then
		wanted = nil
		search(text or "")
	end
end)
J.On("CACHE_RESET", function () entries = nil end)
J.On("BOSS_KILLS", function () if page and page.data and home:IsVisible() then page.Draw() end end)

J.ProvideProgress(KEY, function (fresh) if J.Has(J.HELLO_JOURNAL) then J.LoadBossKills(function () end, fresh) end end)
J.RegisterPage("home", home)

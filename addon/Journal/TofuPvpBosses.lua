-- Tofu Worldview fork: the PvP top tab's Cities sub-tab (key pvpbosses; Chris, 2026-12-24; Faction Bosses before). Shared code: TofuPvp.lua. Server: PVPL (the bosses), PVPA (achievement boxes LEADERS and CITIES), PVPY bosses (Sync), and BTYW (where a boss stands, J.OpenCreatureSpot in TofuBounty.lua). Docs: claude/cj/pvp.md, Cities.
--
-- Views (the master view): Account, Horde, and Alliance. A card per enemy faction, the Horde's targets first on the account view: its five city leaders side by side, each led by its race's symbol and its name, then its model and the Info and Map buttons, then the achievements for killing them. Whether, when, and by whom it was killed and its city are in the card's hover. Info opens a row of icons under that leader, one at a time: its auto attack with the damage of a swing, then the spells it casts in combat, each with the spell's own tooltip. Then City Raids and Defense: the achievements for fighting in the cities. Last, a to-do card for the bot raids still to come. A boss counts once a character of the faction killed it; killed ones are green.
-- Kills are never synced; the Sync row copies the achievements.
-- J.OpenLeader(creature entry) opens the page on one leader and lights its card until the page is left (Reputations).

local J = Journal
local P = J.Pvp

local KEY = "pvpbosses"
local PER_ROW = 5
local GAP = 8
local MODEL_HEIGHT = 96
-- the race's symbol and the leader's name, above the model
local HEAD_HEIGHT = 48
local SYMBOL = 30
-- the buttons, under it
local FOOT_HEIGHT = 30
local CARD_HEIGHT = HEAD_HEIGHT + MODEL_HEIGHT + FOOT_HEIGHT
-- the icons Info opens
local ICON = 24
local ICON_GAP = 4
-- what marks a leader on its city's map
local SKULL = "Interface\\TargetingFrame\\UI-TargetingFrame-Skull"

-- The tint of a killed leader's card: the green of an earned achievement (A.CreateCell in TofuAccomplish.lua).
local KILLED = { 0.25, 0.8, 0.25, 0.12 }
-- and of the one another page asked for
local LIT = { 1, 0.82, 0, 0.3 }
local lit, target -- that leader, and the same until the page has scrolled to it

-- The race of each leader, by creature entry, as the client names its tournament symbols.
local RACE = {
	[29611] = "human", [2784] = "dwarf", [7999] = "nightelf", [17468] = "draenei", [7937] = "gnome",
	[4949] = "orc", [3057] = "tauren", [10181] = "scourge", [16802] = "bloodelf", [10540] = "troll",
}

-- Which faction hunts each.
local HUNTER = {}
for _, entry in ipairs({ 29611, 2784, 7999, 17468, 7937 }) do HUNTER[entry] = "H" end
for _, entry in ipairs({ 4949, 3057, 10181, 16802, 10540 }) do HUNTER[entry] = "A" end

-- The card of the bosses a faction hunts: its title and icon.
local TARGETS = {
	H = { title = "Alliance Leaders", icon = "leadersA" },
	A = { title = "Horde Leaders", icon = "leadersH" },
}

P.NEEDS[KEY] = function ()
	local names = P.BoxNames(P.BoxView(KEY))
	for _, f in ipairs(P.FactionsShown(KEY)) do table.insert(names, "bosses:" .. f) end
	return names
end

local function build(panel)
	P.bossesPanel = panel -- for tools/addon_smoke_test.lua
	local pg = P.Page(panel)
	local bosses, ach = {}, nil   -- what the page draws from, set at each draw; bosses[faction]: what it hunts
	local render
	-- a leader's Info stays open until it is clicked again, each on its own (pg:IsOpened)
	local function infoKey(b) return "boss-" .. b.entry end

	local function view() return P.BoxView(KEY) end
	local function factions() return P.FactionsShown(KEY) end

	-----------------------------------------
	-- The models lie on the panel, not in the scroll area, where the 3.3.5a client draws a model in the wrong place (Overview.lua). Each is pinned to its card and hidden while its card is not wholly in sight.

	local shown = {}   -- the models of this draw: { model, x, top, w, boss }
	local models = J.CreatePool(function ()
		-- the wheel scrolls the page, not the model
		return J.CreateModelView(panel, "card")
	end)

	local function placeModels()
		local offset, height = pg.area:GetVerticalScroll() or 0, pg.area:GetHeight() or 0
		for _, s in ipairs(shown) do
			-- how far the model's top is below the top of what is in sight; the page's text starts 8 below the scroll child's top
			local below = 8 - s.top - offset
			local inSight = panel:IsVisible() and below >= 0 and below + MODEL_HEIGHT <= height
			J.SetShown(s.model, inSight)
			if inSight then J.ShowCreature(s.model, s.boss.entry, J.StageLocked(s.boss.stage)) end
		end
	end
	pg.area:HookScript("OnVerticalScroll", placeModels)

	local function clearModels()
		models:Reset()
		shown = {}
	end

	-- To the leader another page asked for, once its card is drawn and the page knows its height.
	local function reach()
		if not target then return end
		for _, s in ipairs(shown) do
			if s.boss.entry == target then
				target = nil
				local top = -s.top - HEAD_HEIGHT -- of the card
				J.After(0, function ()
					if panel:IsVisible() then pg.area:SetVerticalScroll(math.max(0, math.min(top - 20, pg.area:GetVerticalScrollRange() or 0))) end
				end)
				return
			end
		end
	end

	-----------------------------------------
	-- the pieces of a card

	local function times(count) return count .. (count == 1 and " time" or " times") end

	local function bossTip(b)
		return function (tip)
			tip:AddLine(b.name)
			tip:AddLine(b.zone, 0.85, 0.77, 0.56)
			if b.killed then
				local d = P.Date(b.first)
				tip:AddLine((d and "First killed " .. d or "Killed") .. " by " .. b.firstBy .. ".", 0.25, 1, 0.25, true)
				if b.most > 0 then
					tip:AddLine(string.format("%s has killed it %s, the most of these characters. A group shares each kill, so characters are not added up.", b.mostBy, times(b.most)), 1, 1, 1, true)
				end
			else
				tip:AddLine("Not killed yet. Everyone in the group near the kill gets credit.", 0.7, 0.7, 0.7, true)
			end
			if J.StageLocked(b.stage) then tip:AddLine(J.LockLine(b.stage), 1, 0.4, 0.3, true) end
		end
	end

	-- The row of icons Info opens under a leader's card, at x from top, w wide. Returns its height.
	local function abilities(b, x, top, w)
		local across = math.max(1, math.floor((w - 12 + ICON_GAP) / (ICON + ICON_GAP)))
		local height = math.ceil((#b.spells + 1) / across) * (ICON + ICON_GAP) - ICON_GAP + 12
		pg:CellCard(x, top, w, height, { complete = b.killed, tint = b.killed and KILLED or nil })
		local left = x + math.floor((w - math.min(across, #b.spells + 1) * (ICON + ICON_GAP) + ICON_GAP) / 2)
		local function icon(i, texture, tip, onClick)
			local ix, iy = left + (i % across) * (ICON + ICON_GAP), top - 6 - math.floor(i / across) * (ICON + ICON_GAP)
			pg:Texture(texture, ix, iy, ICON, ICON, { 0.07, 0.93, 0.07, 0.93 })
			local hover = pg:Link("", nil, onClick, tip, { ix, iy, ICON })
			hover:SetWidth(ICON)
			hover:SetHeight(ICON)
		end
		local m = b.melee
		icon(0, "Interface\\Icons\\INV_Sword_04", function (tip)
			tip:AddLine("Auto Attack", 1, 1, 1)
			tip:AddDoubleLine("Melee Range", string.format("%.4g sec speed", m.speed / 1000), 1, 1, 1, 1, 1, 1)
			tip:AddLine(string.format("Strikes its target for %s to %s Physical damage, before armor.", J.Number(m.min), J.Number(m.max)), 1, 0.82, 0, true)
		end)
		for i, spell in ipairs(b.spells) do
			icon(i, select(3, GetSpellInfo(spell)) or "Interface\\Icons\\INV_Misc_QuestionMark", function (tip) tip:SetHyperlink("spell:" .. spell) end, function ()
				local link = IsModifiedClick("CHATLINK") and GetSpellLink and GetSpellLink(spell)
				if link then ChatEdit_InsertLink(link) end
			end)
		end
		return height
	end

	local function bossCell(b, x, top, w)
		pg:CellCard(x, top, w, CARD_HEIGHT, { complete = b.killed, tint = b.entry == lit and LIT or b.killed and KILLED or nil })
		local tx = x + 10
		if RACE[b.entry] then
			pg:FramedIcon("Interface\\Icons\\INV_Misc_Tournaments_symbol_" .. RACE[b.entry], tx, top - 10, SYMBOL)
			tx = tx + SYMBOL + 7
		end
		-- up to three lines, in the middle beside the symbol; the page's texts are pooled, so each use sets its height again
		local _, name = pg:Cell(b.name, tx, top - 8, x + w - 5 - tx, GameFontNormalSmall)
		name:SetJustifyH("LEFT")
		name:SetHeight(0)
		name:ClearAllPoints()
		name:SetPoint("TOPLEFT", pg.content, "TOPLEFT", tx, top - 10 - math.max(-6, (SYMBOL - name:GetStringHeight()) / 2))

		-- its level is the viewer's own (kind card): lower, its backdrop hides it
		local m = models:Get()
		m:ClearAllPoints()
		m:SetPoint("TOPLEFT", pg.content, "TOPLEFT", x + 4, top - HEAD_HEIGHT)
		m:SetSize(w - 8, MODEL_HEIGHT - 4)
		table.insert(shown, { model = m, top = top - HEAD_HEIGHT, boss = b })

		local hover = pg:Link("", nil, nil, bossTip(b), { x + 4, top - 4, w - 8 })
		hover:SetWidth(w - 8)
		hover:SetHeight(CARD_HEIGHT - 8)
		-- the model lies over the page and would take the mouse from the card
		m:SetScript("OnEnter", function (self) GameTooltip:SetOwner(self, "ANCHOR_RIGHT") bossTip(b)(GameTooltip) GameTooltip:Show() end)
		m:SetScript("OnLeave", function () GameTooltip:Hide() end)

		local bw, by = math.floor((w - 20) / 2), top - HEAD_HEIGHT - MODEL_HEIGHT - 2
		local melee = b.melee
		pg:Button("Info", x + 8, by, bw, function ()
			pg:SetOpened(infoKey(b), not pg:IsOpened(infoKey(b)))
			render()
		end, melee and string.format("Level %d, %s health. Click to %s its abilities.", melee.level, J.Number(melee.health), pg:IsOpened(infoKey(b)) and "hide" or "show") or "No abilities listed.", melee ~= nil)
		pg:Button("Map", x + w - 8 - bw, by, bw, function ()
			J.OpenCreatureSpot(b.entry, b.name, SKULL, function () return Journal.IsTabShown(KEY) end)
		end, "Shows where " .. b.name .. " stands on the map of " .. b.zone .. ", in Exploration.")
	end

	-- What a faction hunts.
	local function targets(f)
		local start, list = pg.y, bosses[f]
		local title, _, open = pg:FoldHeader("bosses-" .. f, TARGETS[f].title, TARGETS[f].icon, render, "The city leaders your " .. P.NAME[f] .. " characters hunt.", pg.width - 130)
		title:SetJustifyH("LEFT")
		title:SetHeight(0) -- a pooled text a cell may have cut to one line
		local done = 0
		for _, b in ipairs(list) do if b.killed then done = done + 1 end end
		local count = pg:Link(P.Icon("kills") .. " " .. J.FactionText(f, J.Count(done, #list)), nil, nil, function (tip)
			tip:AddLine("Killed")
			tip:AddLine("Leaders killed at least once by your " .. P.NAME[f] .. " characters.", 1, 1, 1, true)
		end, { 0, start - 4, 120 })
		count:ClearAllPoints()
		count:SetPoint("TOPRIGHT", pg.content, "TOPLEFT", pg.width, start - 4)

		if not open then
			pg:Box(start, { complete = #list > 0 and done == #list })
			return
		end

		local w = math.floor((pg.width - GAP * (PER_ROW - 1)) / PER_ROW)
		local extra = 0   -- what the tallest open Info adds under this row
		for i, b in ipairs(list) do
			local column = (i - 1) % PER_ROW
			if i > 1 and column == 0 then
				pg.y = pg.y - CARD_HEIGHT - extra - GAP
				extra = 0
			end
			local x = column * (w + GAP)
			bossCell(b, x, pg.y, w)
			if b.melee and pg:IsOpened(infoKey(b)) then extra = math.max(extra, abilities(b, x, pg.y - CARD_HEIGHT - 2, w) + 2) end
		end
		pg.y = pg.y - CARD_HEIGHT - extra - 6

		-- this faction's achievements; on the account view each card has its own
		local entries = {}
		for _, e in ipairs(ach.entries("LEADERS")) do
			if not e.faction or e.faction == f then table.insert(entries, e) end
		end
		pg:AchBox(KEY .. "-" .. f, "Achievements", entries, f, 0, render)
		pg:Box(start, { complete = #list > 0 and done == #list })
	end

	-- The achievements for fighting in the cities.
	local function raids()
		if #ach.entries("CITIES") == 0 then return end
		local start = pg.y
		local title, _, open = pg:FoldHeader("bosses-cities", "City Raids and Defense", "cities", render, "The achievements for fighting in the cities.")
		title:SetJustifyH("LEFT")
		title:SetHeight(0)
		if open then pg:AchBox(KEY .. "-CITIES", "Achievements", ach.entries("CITIES"), ach.view, 0, render) end
		pg:Box(start)
	end

	P.CreateSyncRow(panel, pg, {
		tab = "bosses", what = "city achievement",
		entries = function () return ach and P.EntriesOf(ach, { "LEADERS", "CITIES" }) end,
		gives = "city", extra = "titles, mounts, and rewards", stays = "Kills",
	})

	-----------------------------------------
	-- loading and drawing

	local page = P.Loader(panel, pg, {
		key = KEY, loading = "Loading Cities...", failed = "Cities couldn't be loaded. Try again in a moment.",
		clear = clearModels,
		placed = function ()
			placeModels()
			reach()
		end,
		draw = function ()
			bosses, ach = { H = P.Held("bosses:H"), A = P.Held("bosses:A") }, P.HeldAchievements(view())
			for _, f in ipairs(factions()) do targets(f) end
			raids()
			pg:WorkCard("cities", "City Raids to Come", "cities", {
				"Bot raids that march on the enemy capitals and go for their leaders.",
				"Enemy bots that raid your own cities, for you to drive back.",
			}, "City raids aren't running yet. Bot armies that attack and defend the capitals are still being built.")
		end,
	})
	render = page.Render
	panel.Render = page.Refresh
end

Journal.TofuTab(KEY, {
	enabled = true,
	name = "Cities",
	icon = "Interface\\Icons\\INV_Misc_Head_Human_01",
	build = build,
	onShow = function (p)
		P.OnShow(KEY)
		if p.Render then p.Render() end
	end,
	onHide = function ()
		lit, target = nil, nil
		P.OnHide(KEY)
	end,
})

function J.OpenLeader(entry)
	local hunter = HUNTER[entry]
	if not hunter then return false end
	J.RememberPlace(KEY)
	-- a view that would hide it gives way, and so does its card when it was closed
	local v = P.BoxView(KEY)
	if v ~= "E" and v ~= hunter then J.SetMasterView("E") end
	if JournalCharDB and JournalCharDB.pvpClosed then JournalCharDB.pvpClosed["bosses-" .. hunter] = nil end
	lit, target = entry, entry
	J.OpenSection(KEY)
	return true
end

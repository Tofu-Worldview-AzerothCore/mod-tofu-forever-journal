-- Tofu Worldview fork: the Stable sub-tab of Collections (C16; claude/cj/collections/stable.md). Server prefix STB (src/JournalTofuCollectStable.cpp). Families and talent trees: PetTalentData.lua.
--
-- Two views. My Stable: every pet with its model and talents. On Account, Horde, and Alliance it lists every hunter of the account with the pets each has, to look at. On Character it is this hunter's own stable, the five pets of the stock stable and any number in the Journal stable, and the pets its other hunters stored; at a stable master they can be stored, taken out, and swapped, which is how a pet passes from one hunter to another. Looks: every look a tameable beast can have, collected while a hunter of the account has a pet with it. Organize sorts the sidebar of both; a silver eagle marks a look only rares have, a gold one a look no beast below elite has.
--
-- Nothing here decides anything: the server checks every move again, and after each one the page asks for the list anew.

local J = Journal
local setShown = J.SetShown

local KEY = "stable"
local ROW = 24
local LIST_WIDTH = 290
local FREE_SLOT = 5 -- STBT: the first free stable slot
local TALENT, TALENT_STEP, TALENT_ROW = 26, 46, 31

local function text(v) return J.Unescape(tostring(v or "-")) end
local function num(v) return tonumber(v) or 0 end

local HOMES = {
	{ key = "out", name = "With Me", icon = "Interface\\Icons\\Ability_Hunter_BeastCall", homes = { A = true, D = true } },
	{ key = "slots", name = "Stable Slots", icon = "Interface\\Icons\\Ability_Hunter_BeastTaming", homes = { S = true } },
	{ key = "stored", name = "Journal Stable", icon = "Interface\\Icons\\INV_Misc_Book_09", homes = { J = true } },
	-- What the account's other hunters stored; only their Journal stable is within reach of this one.
	{ key = "others", name = "Other Hunters", head = "Stored by Your Other Hunters", icon = "Interface\\Icons\\INV_Misc_GroupLooking", homes = {}, others = true },
}
local function inHome(h, p) if p.other then return h.others or false end return h.homes[p.home] or false end

-- Where a pet of any hunter is, in one or two words.
local function whereIs(p)
	if p.home == "A" then return "Summoned" elseif p.home == "D" then return "Dismissed" elseif p.home == "S" then return "Slot " .. p.slot end
	return "Journal Stable"
end

StaticPopupDialogs["JOURNAL_STABLE_NOT_HUNTER"] = {
	text = "You can't use the stable because this character isn't a hunter. You can still look around.",
	button1 = "View Account",
	button2 = OKAY or "Okay",
	OnAccept = function () J.SetMasterView("E", KEY) end,
	timeout = 0,
	whileDead = 1,
	hideOnEscape = 1,
}

-- The three talent trees (J.PET_TALENTS), in the order of the client's own list.
local GROUPS = {
	{ tree = 0, icon = "Interface\\Icons\\Ability_Druid_Swipe" },
	{ tree = 1, icon = "Interface\\Icons\\Ability_Hunter_Pet_Bear" },
	{ tree = 2, icon = "Interface\\Icons\\Ability_Hunter_CombatExperience" },
}

local CONTINENTS = {
	{ key = "E", name = "Eastern Kingdoms" }, { key = "K", name = "Kalimdor" }, { key = "O", name = "Outland" }, { key = "N", name = "Northrend" },
	{ key = "I", name = "Dungeons and Raids", icon = "Interface\\Icons\\Achievement_Boss_EdwinVancleef" },
}

-- By the first progression stage of each expansion, as CollectionTree.lua has them.
local EXPANSIONS = {
	{ key = "0", name = "Classic", icon = "Interface\\Icons\\INV_Misc_Map_01" },
	{ key = "8", name = "The Burning Crusade", icon = "Interface\\Icons\\Achievement_Zone_Outland_01" },
	{ key = "13", name = "Wrath of the Lich King", icon = "Interface\\Icons\\Achievement_Zone_Northrend_01" },
}

-- What Organize offers. mine: on My Stable too.
local ORDERS = {
	{ key = "family", name = "By family", tip = "Wolves, cats, bears, and the rest.", mine = true },
	{ key = "group", name = "By group", tip = "Ferocity, Tenacity, and Cunning: the talents a pet gets.", mine = true },
	{ key = "place", name = "By place", tip = "Where a beast with the look lives. A look found in several places is listed in each of them." },
	{ key = "expansion", name = "By expansion", tip = "Which part of the progression opens each look on this server." },
}

-- Who has a look (STBL): the server's number, the eagle's color, and what it means. The eagle is the client's own nameplate mark for elites, gray for silver.
local SCARCE = {
	[1] = { silver = true, text = "Only rare beasts have this look." },
	[2] = { text = "Only elite beasts have this look." },
	[3] = { text = "No ordinary beast has this look, only elites and rares." },
}
local EAGLE = "Interface\\Tooltips\\EliteNameplateIcon"
local EAGLE_RIGHT, EAGLE_BOTTOM = 37 / 64, 27 / 32

local function drawEagle(texture, scarce)
	local s = SCARCE[scarce or 0]
	setShown(texture, s ~= nil)
	if s then texture:SetDesaturated(s.silver or false) end
end

local function newEagle(parent, width)
	local t = parent:CreateTexture(nil, "OVERLAY")
	t:SetTexture(EAGLE)
	t:SetTexCoord(0, EAGLE_RIGHT, 0, EAGLE_BOTTOM)
	t:SetSize(width, width * 27 / 37)
	t:Hide()
	return t
end

local function family(id) return J.PET_FAMILIES[id] or { name = "Unknown", icon = "Interface\\Icons\\Ability_Hunter_BeastTaming" } end

-----------------------------------------
-- the server's lists

local mine  -- { hunter, atMaster, slots, exotic, why, pets: this hunter's, others: the other hunters' (other = true, owner), hunters: { guid, name, team, level, me, may: a challenge doesn't stop a swap, pets }, byNumber: of all }
local looks -- { list, byId, places = { { key, continent, name } }, scarce: whether the server says who has a look }

local HOME_ORDER = { A = 1, D = 2, S = 3, J = 4 }

local function loadMine(done)
	J.Request("STB", nil, function (result)
		if result then
			local m = { hunter = num(result.meta[2]) == 1, atMaster = num(result.meta[3]) == 1, slots = num(result.meta[4]), exotic = num(result.meta[5]) == 1, why = J.NonEmpty(text(result.meta[6])), pets = {}, others = {}, hunters = {}, byNumber = {} }
			local ownerOf = {}
			for _, r in ipairs(result.rows) do
				if r[1] == "P" or r[1] == "Q" then
					-- A Q row has the owner before the same fields.
					local at = r[1] == "Q" and 1 or 0
					local p = { number = num(r[2 + at]), home = tostring(r[3 + at]), slot = num(r[4 + at]), creature = num(r[5 + at]), look = num(r[6 + at]), family = num(r[7 + at]), level = num(r[8 + at]), exotic = num(r[9 + at]) == 1, stored = num(r[10 + at]), name = text(r[11 + at]), spells = {}, other = at == 1 }
					if p.other then ownerOf[p] = num(r[2]) end
					table.insert(p.other and m.others or m.pets, p)
					m.byNumber[p.number] = p
				elseif r[1] == "H" then
					table.insert(m.hunters, { guid = num(r[2]), team = tostring(r[3]), level = num(r[4]), me = num(r[5]) == 1, may = num(r[6]) == 1, name = text(r[7]), pets = {} })
				elseif r[1] == "T" and m.byNumber[num(r[2])] then
					for spell in tostring(r[3]):gmatch("%d+") do m.byNumber[num(r[2])].spells[tonumber(spell)] = true end
				end
			end
			-- A server from before the H rows sends this hunter's pets alone.
			if m.hunter and #m.hunters == 0 then m.hunters[1] = { guid = 0, team = UnitFactionGroup("player") == "Alliance" and "A" or "H", level = UnitLevel("player"), me = true, may = true, name = UnitName("player"), pets = {} } end
			local function sorted(a, b)
				if a.home ~= b.home then return (HOME_ORDER[a.home] or 9) < (HOME_ORDER[b.home] or 9) end
				if a.slot ~= b.slot then return a.slot < b.slot end
				if a.family ~= b.family then return family(a.family).name < family(b.family).name end
				if a.name ~= b.name then return a.name < b.name end
				return a.number < b.number
			end
			table.sort(m.pets, sorted)
			table.sort(m.others, sorted)
			for _, h in ipairs(m.hunters) do
				if h.me then h.pets = m.pets else for _, p in ipairs(m.others) do if ownerOf[p] == h.guid then table.insert(h.pets, p) end end end
				for _, p in ipairs(h.pets) do p.owner = h end
			end
			mine = m
		end
		done(result and mine or nil)
	end)
end

-- A look is also a core entry (Widgets.lua): account scope, done while someone of the view has a pet with it. Only hunters can have one, so the Character view of anyone else lists none.
local function loadLooks(done)
	J.Request("STBL", nil, function (result)
		if result then
			local l = { list = {}, byId = {}, places = {}, scarce = false }
			local placeOf = {}
			local me = UnitName("player")
			for _, r in ipairs(result.rows) do
				if r[1] == "L" then
					local e = { id = num(r[2]), family = num(r[3]), era = num(r[4]), exotic = num(r[5]) == 1, listed = num(r[6]) == 1, creature = num(r[7]), name = text(r[8]), scarce = num(r[9]), places = {}, classMask = 4, owners = {}, by = {} }
					if r[9] ~= nil then l.scarce = true end
					table.insert(l.list, e)
					l.byId[e.id] = e
				elseif r[1] == "O" and l.byId[num(r[2])] then
					local e = l.byId[num(r[2])]
					local o = { guid = num(r[3]), date = 0, team = tostring(r[4]), name = text(r[5]), pet = text(r[6]) }
					table.insert(e.owners, o)
					e.first = e.first or o
					e.by[o.team] = e.by[o.team] or o
					if o.name == me then e.doneHere = true end
				elseif r[1] == "Z" then
					local key = tostring(r[2]) .. tostring(r[3])
					if not placeOf[key] then
						placeOf[key] = { key = key, continent = tostring(r[2]), name = text(r[4]) }
						table.insert(l.places, placeOf[key])
					end
					for id in tostring(r[5]):gmatch("%d+") do
						local e = l.byId[tonumber(id)]
						if e then e.places[key] = true e.places[placeOf[key].continent] = true end
					end
				end
			end
			table.sort(l.list, function (a, b)
				if a.family ~= b.family then return family(a.family).name < family(b.family).name end
				return a.name < b.name
			end)
			table.sort(l.places, function (a, b) return a.name < b.name end)
			looks = l
		end
		done(result and looks or nil)
	end)
end

-- test: which looks to count, every one without it.
local function countLooks(view, test)
	local done, total = 0, 0
	for _, e in ipairs(looks and looks.list or {}) do
		if not test or test(e) then
			local d, t = J.CountIn(e, view)
			done, total = done + d, total + t
		end
	end
	return done, total
end

local function report()
	local view = J.ViewFor(KEY)
	local done, total = countLooks(view)
	local hd, ht = countLooks("H")
	local ad, at = countLooks("A")
	J.ReportProgress(KEY, view, done, total, "Looks of hunter pets collected. One counts while a hunter has a pet with it, stored ones included.", { H = { done = hd, total = ht }, A = { done = ad, total = at } })
end

J.RegisterViews(KEY, { E = true, H = true, A = true, C = true })
J.ProvideProgress(KEY, function (fresh)
	if looks and not fresh then report() return end
	loadLooks(function (l) if l then report() end end)
end)

local function inLooks() return not JournalCharDB.tofuStable or JournalCharDB.tofuStable.view == "looks" end
local function hasScarce() return inLooks() and looks ~= nil and looks.scarce end
local function collected(e, view) return J.DoneIn(e, view or J.ViewFor(KEY)) end
J.RegisterFilter(KEY, {
	{ key = "collected", section = "Progress", text = "Collected", when = inLooks, test = function (e, view) return collected(e, view) end },
	{ key = "missing", section = "Progress", text = "Not collected", when = inLooks, test = function (e, view) return not collected(e, view) end },
	{ key = "locked", section = "Availability", text = "Locked by a later stage", when = function () return inLooks() and J.Has(J.HELLO_PROGRESSION) end, test = function (e, view) return J.StageLocked(e.era) and not collected(e, view) end },
	-- A look nothing in the world has (listed only once owned) is in none of these three, and always shows.
	{ key = "common", section = "Found on", any = true, text = "Ordinary beasts", when = hasScarce, test = function (e) return e.listed and e.scarce == 0 end },
	{ key = "rares", section = "Found on", any = true, text = "Only rares (silver eagle)", when = hasScarce, test = function (e) return e.scarce == 1 end },
	{ key = "elites", section = "Found on", any = true, text = "Only elites (gold eagle)", when = hasScarce, test = function (e) return e.scarce >= 2 end },
	{ key = "ferocity", section = "Pet group", any = true, text = "Ferocity", when = inLooks, test = function (e) return family(e.family).tree == 0 end },
	{ key = "tenacity", section = "Pet group", any = true, text = "Tenacity", when = inLooks, test = function (e) return family(e.family).tree == 1 end },
	{ key = "cunning", section = "Pet group", any = true, text = "Cunning", when = inLooks, test = function (e) return family(e.family).tree == 2 end },
	{ key = "exotic", section = "Beast Mastery", text = "Exotic", when = inLooks, test = function (e) return e.exotic end },
	{ key = "ordinary", section = "Beast Mastery", text = "Not exotic", when = inLooks, test = function (e) return not e.exotic end },
})

-----------------------------------------
-- categories: a sidebar row's id and what it lists

-- "f<family>", "g<talent tree>", "c<continent>", "p<place>", "x<stage>" and "x<stage>:<family>", "none" for looks nothing in the world has; anything else lists all.
local function expansionOf(e) return e.era >= 13 and "13" or e.era >= 8 and "8" or "0" end
local function categoryTest(id)
	local kind, rest = id:sub(1, 1), id:sub(2)
	if id == "none" then return function (e) return next(e.places) == nil end end
	if kind == "f" and tonumber(rest) then local f = tonumber(rest) return function (e) return e.family == f end end
	if kind == "g" then local g = tonumber(rest) return function (e) return family(e.family).tree == g end end
	if kind == "c" or kind == "p" then return function (e) return e.places[rest] == true end end
	if kind == "x" then
		local stage, f = rest:match("^(%d+):?(%d*)$")
		f = tonumber(f)
		return function (e) return next(e.places) ~= nil and expansionOf(e) == stage and (not f or e.family == f) end
	end
	return function () return true end
end

-- Whether a search finds a look or a pet. query: lower case.
local function matches(query, ...)
	for i = 1, select("#", ...) do
		local s = select(i, ...)
		if s and s:lower():find(query, 1, true) then return true end
	end
	return false
end

-----------------------------------------
-- talents

-- The tree of a pet: its talents with the rank it has, by id, and the points spent. Two talents can share a place in the tree (Dash and Dive); each family has one of them.
local function talentsOf(pet)
	local tree = J.PET_TALENTS[family(pet.family).tree or -1]
	if not tree then return nil end
	local out, spent = {}, 0
	for _, t in ipairs(tree.talents) do
		if not t.families or t.families[pet.family] then
			local rank = 0
			for i, spell in ipairs(t.ranks) do if pet.spells[spell] then rank = i end end
			spent = spent + rank
			table.insert(out, { talent = t, rank = rank })
		end
	end
	return out, spent, tree.name
end
J.PetTalentsOf = talentsOf

-----------------------------------------
-- the tab

local function build(panel)
	local db = JournalCharDB.tofuStable or {}
	JournalCharDB.tofuStable = db
	local _, class = UnitClass("player")
	local hunter = class == "HUNTER"
	if not db.view then db.view = hunter and "mine" or "looks" end

	-- picks: the category picked in each order of Looks. query: what the search box holds, lower case, or nil.
	local state = { group = "all", picks = {}, query = nil, pet = nil, look = nil, where = nil, rows = {}, busy = false, note = nil }

	local status = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	status:SetPoint("CENTER", panel, "CENTER", 0, 20)
	status:SetWidth(520)
	local body = CreateFrame("Frame", nil, panel)
	body:SetAllPoints(panel)

	local renderAll, renderRail, renderList, renderDetail, refresh, choose

	-- My Stable is this character's own on Character; on the other views it shows every hunter of the view, and nothing can be moved, because no hunter is meant.
	local function own() return J.ViewFor(KEY) == "C" end
	local function huntersShown()
		local out, view = {}, J.ViewFor(KEY)
		for _, h in ipairs(mine and mine.hunters or {}) do if view == "E" or h.team == view then table.insert(out, h) end end
		return out
	end
	local function petsShown()
		local out = {}
		if own() then
			for _, p in ipairs(mine and mine.hunter and mine.pets or {}) do table.insert(out, p) end
			if mine and mine.hunter then for _, h in ipairs(mine.hunters) do if not h.me then for _, p in ipairs(h.pets) do if p.home == "J" then table.insert(out, p) end end end end end
		else
			for _, h in ipairs(huntersShown()) do for _, p in ipairs(h.pets) do table.insert(out, p) end end
		end
		return out
	end
	-- Said at every visit on Character, and at every change to it.
	local function warn()
		if own() and not hunter then StaticPopup_Show("JOURNAL_STABLE_NOT_HUNTER") else StaticPopup_Hide("JOURNAL_STABLE_NOT_HUNTER") end
	end

	-- The order of the view shown. Where a look can be tamed and what opens it come from the server, so an older one has fewer orders.
	local function offered(o)
		if db.view == "mine" then return o.mine end
		if o.key == "place" then return looks ~= nil and #looks.places > 0 end
		if o.key == "expansion" then return J.Has(J.HELLO_PROGRESSION) and looks ~= nil and #looks.places > 0 end
		return true
	end
	local function orderKey() return db.view == "mine" and "mineOrder" or "order" end
	local function order()
		for _, o in ipairs(ORDERS) do if o.key == db[orderKey()] and offered(o) then return o end end
		return ORDERS[1]
	end
	local function picked() return state.picks[order().key] or "all" end

	-- left: the two views, search, Organize, and the categories

	local left = CreateFrame("Frame", nil, body)
	left:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 0)
	left:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", 0, 0)
	left:SetWidth(J.RAIL_WIDTH)
	local tabMine, tabLooks, clearSearch

	local function show(view)
		if db.view == view then return end
		J.RememberPlace(KEY)
		db.view = view
		state.note = nil
		clearSearch()
		J.UpdateFilterButton()
		renderAll()
	end
	tabMine = J.CreateButton(left, "My Stable", J.RAIL_WIDTH / 2 - 2, 22)
	tabMine:SetPoint("TOPLEFT", left, "TOPLEFT", 0, -2)
	tabMine:SetScript("OnClick", function () show("mine") end)
	tabLooks = J.CreateButton(left, "Looks", J.RAIL_WIDTH / 2 - 2, 22)
	tabLooks:SetPoint("LEFT", tabMine, "RIGHT", 4, 0)
	tabLooks:SetScript("OnClick", function () show("looks") end)

	local search = J.CreateEditBox(left, J.RAIL_WIDTH - 110)
	search:SetPoint("TOPLEFT", left, "TOPLEFT", 8, -30)
	search.hint = search:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	search.hint:SetPoint("LEFT", search, "LEFT", 2, 0)
	search.hint:SetTextColor(0.6, 0.6, 0.6)
	search:SetScript("OnTextChanged", function (self)
		local typed = self:GetText() or ""
		setShown(self.hint, typed == "" and not self:HasFocus())
		local query = J.NonEmpty(typed:lower():match("^%s*(.-)%s*$"))
		if query == state.query then return end
		state.query = query
		J.Debounce("stable-search", 0.2, function ()
			if not panel:IsVisible() then return end
			renderRail()
			renderList(true)
		end)
	end)
	search:SetScript("OnEditFocusGained", function (self) self.hint:Hide() end)
	search:SetScript("OnEditFocusLost", function (self) setShown(self.hint, (self:GetText() or "") == "") end)
	clearSearch = function ()
		state.query = nil
		search:SetText("")
		search:ClearFocus()
	end

	local organize = J.CreateDropdown(left, 92, function ()
		local items = {}
		for _, o in ipairs(ORDERS) do
			if offered(o) then
				table.insert(items, { text = o.name, checked = order() == o, tooltipTitle = o.name, tooltipText = o.tip,
					func = function ()
						CloseDropDownMenus()
						if order() == o then return end
						db[orderKey()] = o.key
						clearSearch()
						renderRail(true)
						renderList(true)
					end })
			end
		end
		return items
	end)
	organize:SetPoint("TOPRIGHT", left, "TOPRIGHT", 0, -29)
	organize:SetText("Organize")
	J.SetTooltip(organize, function (tip)
		tip:SetText("Organize: " .. order().name, 1, 0.82, 0)
		tip:AddLine(order().tip, 1, 1, 1, true)
	end)

	-- A category ends a search, which looks through all of them.
	local rail = J.CreateRail(left, function (id)
		clearSearch()
		if db.view == "mine" then state.group = id else state.picks[order().key] = id end
		renderRail()
		renderList(true)
	end, { top = 56, width = J.RAIL_WIDTH })

	-- middle: the pets, or the looks

	local middle = J.CreateInset(body)
	middle:SetPoint("TOPLEFT", left, "TOPRIGHT", 6, 0)
	middle:SetPoint("BOTTOMLEFT", left, "BOTTOMRIGHT", 6, 0)
	middle:SetWidth(LIST_WIDTH)
	local scrollName = J.UniqueName("TofuStableScroll")
	local scroll = CreateFrame("ScrollFrame", scrollName, middle, "FauxScrollFrameTemplate")
	scroll:SetPoint("TOPLEFT", middle, "TOPLEFT", 4, -4)
	scroll:SetPoint("BOTTOMRIGHT", middle, "BOTTOMRIGHT", -26, 4)
	J.SkinScrollBar(scroll, scrollName)
	local empty = middle:CreateFontString(nil, "OVERLAY", "GameFontDisable")
	empty:SetPoint("TOP", middle, "TOP", 0, -60)
	empty:SetWidth(250)

	local rows = {}
	local function makeRow(i)
		local b = CreateFrame("Button", nil, middle)
		b:SetHeight(ROW)
		b:SetPoint("TOPLEFT", middle, "TOPLEFT", 6, -6 - (i - 1) * ROW)
		b:SetPoint("RIGHT", scroll, "RIGHT", 0, 0)
		b.icon = b:CreateTexture(nil, "ARTWORK")
		b.icon:SetSize(18, 18)
		b.icon:SetPoint("LEFT", b, "LEFT", 2, 0)
		b.side = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		b.side:SetPoint("RIGHT", b, "RIGHT", -4, 0)
		b.side:SetTextColor(0.7, 0.7, 0.7)
		b.eagle = newEagle(b, 22)
		b.eagle:SetPoint("RIGHT", b, "RIGHT", -4, 0)
		b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		b.label:SetPoint("LEFT", b, "LEFT", 26, 0)
		b.label:SetPoint("RIGHT", b.side, "LEFT", -4, 0)
		b.label:SetHeight(14)
		b.label:SetJustifyH("LEFT")
		b.selectedBg = b:CreateTexture(nil, "BACKGROUND")
		b.selectedBg:SetAllPoints(b)
		b.selectedBg:SetTexture("Interface\\QuestFrame\\UI-QuestLogTitleHighlight")
		b.selectedBg:SetBlendMode("ADD")
		b.selectedBg:SetVertexColor(1, 0.82, 0, 0.5)
		local hl = b:CreateTexture(nil, "HIGHLIGHT")
		hl:SetAllPoints(b)
		hl:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
		hl:SetBlendMode("ADD")
		b:SetScript("OnClick", function (self) if self.row and not self.row.head then choose(self.row) end end)
		b:SetScript("OnEnter", function (self)
			local s = self.row and self.row.look and SCARCE[self.row.look.scarce]
			if not s then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(self.row.look.name, 1, 1, 1)
			GameTooltip:AddLine(s.text, 1, 0.82, 0, true)
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", function () GameTooltip:Hide() end)
		return b
	end

	-- right: the picked one

	local right = J.CreateInset(body)
	right:SetPoint("TOPLEFT", middle, "TOPRIGHT", 6, 0)
	right:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, 0)
	local title = right:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	title:SetPoint("TOPLEFT", right, "TOPLEFT", 12, -10)
	title:SetPoint("RIGHT", right, "RIGHT", -52, 0)
	title:SetHeight(18)
	title:SetJustifyH("LEFT")
	local eagle = newEagle(right, 34)
	eagle:SetPoint("TOPRIGHT", right, "TOPRIGHT", -12, -9)
	local info = right:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	info:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -3)
	info:SetPoint("RIGHT", right, "RIGHT", -12, 0)
	info:SetHeight(12)
	info:SetJustifyH("LEFT")
	local model = J.CreateModelView(right)
	model:SetPoint("TOPLEFT", right, "TOPLEFT", 8, -46)
	model:SetPoint("TOPRIGHT", right, "TOPRIGHT", -8, -46)
	model:SetHeight(190)

	-- My Stable, under the model: the moves, a line that says why not, and the talents
	local moves = CreateFrame("Frame", nil, right)
	moves:SetPoint("TOPLEFT", model, "BOTTOMLEFT", 0, -6)
	moves:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", -8, 8)
	local store = J.CreateButton(moves, "Put in Journal Stable", 160, 22)
	store:SetPoint("TOPLEFT", moves, "TOPLEFT", 0, 0)
	local take = J.CreateButton(moves, "Take Out", 130, 22)
	take:SetPoint("TOPLEFT", moves, "TOPLEFT", 0, 0)
	local toSlot = J.CreateButton(moves, "To a Stable Slot", 120, 22)
	toSlot:SetPoint("LEFT", take, "RIGHT", 4, 0)
	local note = moves:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	note:SetPoint("TOPLEFT", moves, "TOPLEFT", 4, -26)
	note:SetPoint("RIGHT", moves, "RIGHT", -4, 0)
	note:SetHeight(24)
	note:SetJustifyH("LEFT")

	local function send(command, fields)
		if state.busy then return end
		state.busy, state.note = true, nil
		renderDetail()
		J.Request(command, fields, function (result, err)
			state.busy = false
			local ok = result and tostring(result.meta[2]) == "ok"
			local said = result and J.NonEmpty(text(result.meta[3]))
			state.note = said and { ok = ok, text = said } or not ok and { text = err == "timeout" and "The server didn't answer. The list shows where each pet is." or "That didn't work. The list shows where each pet is." } or nil
			if ok and PetStableFrame and PetStableFrame:IsShown() then ClosePetStables() end -- it still shows the pets from before
			refresh(true)
		end)
	end

	local function outside()
		for _, p in ipairs(mine and mine.pets or {}) do if p.home == "A" or p.home == "D" then return p end end
	end
	local function slotted()
		local list = {}
		for _, p in ipairs(mine and mine.pets or {}) do if p.home == "S" then table.insert(list, p) end end
		return list
	end

	local swap = J.CreateDropdown(moves, 130, function ()
		local list = { { text = "Swap with", isTitle = 1, notCheckable = 1 } }
		local stored = state.pet
		local function add(p, where)
			table.insert(list, { text = p.name .. " |cff808080" .. where .. "|r", notCheckable = 1, func = function () if stored then send("STBX", { tostring(stored.number), tostring(p.number) }) end end })
		end
		local out = outside()
		if out then add(out, "with you") end
		for _, p in ipairs(slotted()) do add(p, "slot " .. p.slot) end
		return list
	end)
	swap:SetText("Swap With...")
	swap:SetPoint("LEFT", toSlot, "RIGHT", 4, 0)

	store:SetScript("OnClick", function () if state.pet then send("STBS", { tostring(state.pet.number) }) end end)
	take:SetScript("OnClick", function ()
		local p, out = state.pet, outside()
		if not p then return end
		if out then send("STBX", { tostring(p.number), tostring(out.number) }) else send("STBT", { tostring(p.number), "0" }) end
	end)
	toSlot:SetScript("OnClick", function () if state.pet then send("STBT", { tostring(state.pet.number), tostring(FREE_SLOT) }) end end)

	local spent = moves:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	spent:SetPoint("TOPLEFT", moves, "TOPLEFT", 4, -54)
	local talents = J.CreatePool(function ()
		local b = J.CreateItemButton(moves, TALENT)
		b.rank = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
		b.rank:SetPoint("BOTTOMLEFT", b, "BOTTOMRIGHT", 2, 0)
		b:SetScript("OnEnter", function (self)
			local t = self.entry
			if not t then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetHyperlink("spell:" .. t.talent.ranks[math.max(1, t.rank)])
			GameTooltip:AddLine("Rank " .. t.rank .. "/" .. #t.talent.ranks, 1, 1, 1)
			if self.needs then GameTooltip:AddLine("Needs " .. self.needs, 0.7, 0.7, 0.7) end
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", function () GameTooltip:Hide() end)
		return b
	end)

	-- Looks, under the model: who has it, and where to tame it
	local detail = J.CreateScrollArea(right)
	detail:SetPoint("TOPLEFT", model, "BOTTOMLEFT", 4, -6)
	detail:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", -28, 8)
	local dc = detail.content
	local texts = J.CreatePool(function ()
		local fs = dc:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		fs:SetJustifyH("LEFT")
		return fs
	end)
	local maps = J.CreatePool(function ()
		local b = J.CreateButton(dc, "Map", 44, 18)
		b:SetScript("OnClick", function (self)
			J.Request("STBM", { tostring(self.look), tostring(self.index) }, function (result)
				local ok = result and tostring(result.meta[2]) == "ok"
				J.Print(ok and text(result.meta[3]) or "that place isn't on any map the Journal knows.")
			end)
		end)
		return b
	end)

	-----------------------------------------
	-- drawing

	local function groupOf(id)
		for _, h in ipairs(HOMES) do if h.key == id then return function (p) return inHome(h, p) end end end
		if id:match("^h%d+$") then return function (p) return p.owner and "h" .. p.owner.guid == id end end
		return categoryTest(id)
	end

	local function inTree(tree, id)
		for _, row in ipairs(tree) do if row.id == id or row.children and inTree(row.children, id) then return true end end
		return false
	end

	renderRail = function (reveal)
		local tree = {}
		if db.view == "mine" then
			local pets = petsShown()
			local function count(test) local n = 0 for _, p in ipairs(pets) do if test(p) then n = n + 1 end end return n end
			table.insert(tree, { id = "all", name = "All Pets", icon = "Interface\\Icons\\Ability_Hunter_BeastSoothe", note = tostring(#pets) })
			if not own() then
				for _, h in ipairs(huntersShown()) do table.insert(tree, { id = "h" .. h.guid, name = h.name, icon = "Interface\\Icons\\INV_Weapon_Bow_07", note = tostring(#h.pets), tip = "Level " .. h.level .. (h.team == "A" and " Alliance" or " Horde") .. " hunter" }) end
			end
			for _, h in ipairs(own() and HOMES or {}) do
				local n = count(groupOf(h.key))
				if not h.others or n > 0 then table.insert(tree, { id = h.key, name = h.name, icon = h.icon, note = h.key == "slots" and (n .. "/" .. (mine and mine.slots or 0)) or tostring(n) }) end
			end
			local seen, families = {}, {}
			for _, p in ipairs(pets) do if not seen[p.family] then seen[p.family] = true table.insert(families, p.family) end end
			table.sort(families, function (a, b) return family(a).name < family(b).name end)
			local function familyRow(f) return { id = "f" .. f, name = family(f).name, icon = family(f).icon, note = tostring(count(groupOf("f" .. f))) } end
			if order().key == "group" then
				for _, g in ipairs(GROUPS) do
					local row = { id = "g" .. g.tree, name = J.PET_TALENTS[g.tree].name, icon = g.icon, note = tostring(count(groupOf("g" .. g.tree))), children = {} }
					for _, f in ipairs(families) do if family(f).tree == g.tree then table.insert(row.children, familyRow(f)) end end
					if #row.children > 0 then table.insert(tree, row) end
				end
			else
				for _, f in ipairs(families) do table.insert(tree, familyRow(f)) end
			end
			if not inTree(tree, state.group) then state.group = "all" end
			rail:Set(tree, not state.query and state.group or nil, reveal)
			return
		end
		local view = J.ViewFor(KEY)
		-- The row of a category, nil when the view has nothing in it.
		local function row(id, name, icon, tip, children)
			local done, total = countLooks(view, categoryTest(id))
			if total == 0 then return nil end
			return { id = id, name = name, icon = icon, done = done, total = total, tip = tip, children = children }
		end
		-- The families in what test lists, each with the id prefix .. family.
		local function familyRows(out, prefix, test)
			local last
			for _, e in ipairs(looks and looks.list or {}) do
				if e.family ~= last and (not test or test(e)) then
					last = e.family
					local f = family(last)
					table.insert(out, row(prefix .. last, f.name, f.icon, f.tree and J.PET_TALENTS[f.tree].name or nil))
				end
			end
			return out
		end
		local by = order().key
		table.insert(tree, row("all", "All Looks", "Interface\\Icons\\Ability_Hunter_BeastSoothe") or { id = "all", name = "All Looks", icon = "Interface\\Icons\\Ability_Hunter_BeastSoothe", done = 0, total = 0 })
		if by == "group" then
			for _, g in ipairs(GROUPS) do
				local id = "g" .. g.tree
				table.insert(tree, row(id, J.PET_TALENTS[g.tree].name, g.icon, nil, familyRows({}, "f", categoryTest(id))))
			end
		elseif by == "place" then
			for _, c in ipairs(CONTINENTS) do
				local places = {}
				for _, p in ipairs(looks.places) do
					if p.continent == c.key then table.insert(places, row("p" .. p.key, p.name, J.NameIcon(p.name))) end
				end
				table.insert(tree, row("c" .. c.key, c.name, c.icon or J.NameIcon(c.name), "A look found in several places is in each of them, so these add up to more than All Looks.", places))
			end
		elseif by == "expansion" then
			for _, x in ipairs(EXPANSIONS) do
				local id = "x" .. x.key
				table.insert(tree, row(id, x.name, x.icon, "By the progression stage that opens it here.", familyRows({}, id .. ":", categoryTest(id))))
			end
		else
			familyRows(tree, "f")
		end
		if by == "place" or by == "expansion" then table.insert(tree, row("none", "No Known Place", "Interface\\Icons\\INV_Misc_QuestionMark", "Looks your pets have that no beast in the world has.")) end
		if looks and not inTree(tree, picked()) then state.picks[by] = "all" end
		rail:Set(tree, not state.query and picked() or nil, reveal)
	end

	local function buildRows()
		local out = {}
		if db.view == "mine" then
			local test, last = groupOf(state.group), nil
			if state.query then
				test = function (p)
					local look = looks and looks.byId[p.look]
					return matches(state.query, p.name, family(p.family).name, look and look.name, (p.other or not own()) and p.owner and p.owner.name or nil)
				end
			end
			if not own() then
				for _, h in ipairs(huntersShown()) do
					local all = not state.query and state.group == "all"
					local first = #out + 1
					for _, p in ipairs(h.pets) do if test(p) then table.insert(out, { pet = p }) end end
					if #out >= first or all or state.group == "h" .. h.guid and not state.query then
						table.insert(out, first, { head = h.name .. ", level " .. h.level .. (#h.pets == 0 and " |cff808080(no pets)|r" or "") })
					end
				end
				return out
			end
			for _, p in ipairs(petsShown()) do
				if test(p) then
					for _, h in ipairs(HOMES) do
						if inHome(h, p) and last ~= h then
							last = h
							table.insert(out, { head = h.key == "slots" and ("Stable Slots (" .. #slotted() .. "/" .. mine.slots .. ")") or h.head or h.name })
						end
					end
					table.insert(out, { pet = p })
				end
			end
			return out
		end
		local list, last, test = {}, nil, categoryTest(picked())
		if state.query then test = function (e) return matches(state.query, e.name, family(e.family).name) end end
		for _, e in ipairs(looks and looks.list or {}) do if test(e) then table.insert(list, e) end end
		for _, e in ipairs(J.FilterEntries(list, KEY, nil, J.ViewFor(KEY))) do
			if e.family ~= last then
				last = e.family
				local d, t = countLooks(J.ViewFor(KEY), function (x) return x.family == e.family and test(x) end)
				table.insert(out, { head = family(last).name .. " (" .. d .. "/" .. t .. ")" })
			end
			table.insert(out, { look = e })
		end
		return out
	end

	local function drawList()
		local offset = FauxScrollFrame_GetOffset(scroll)
		local count = J.FitRows(rows, middle, ROW, makeRow, function () renderList() end)
		local view = J.ViewFor(KEY)
		for i = 1, count do
			local b = rows[i]
			local r = state.rows[offset + i]
			b.row = r
			setShown(b, r ~= nil)
			if r then
				setShown(b.icon, not r.head)
				b.icon:SetDesaturated(false)
				b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
				b.side:SetText("")
				b.label:SetPoint("LEFT", b, "LEFT", r.head and 4 or 26, 0)
				drawEagle(b.eagle, r.look and r.look.scarce)
				b.label:SetPoint("RIGHT", b.eagle:IsShown() and b.eagle or b.side, "LEFT", -4, 0)
				if r.head then
					b.label:SetText(r.head)
					b.label:SetTextColor(1, 0.82, 0)
				elseif r.pet then
					local p = r.pet
					local cannot = own() and p.exotic and not mine.exotic
					b.icon:SetTexture(family(p.family).icon)
					b.icon:SetDesaturated(cannot)
					b.label:SetText(p.name)
					b.label:SetTextColor(cannot and 0.6 or 1, cannot and 0.6 or 1, cannot and 0.6 or 1)
					b.side:SetText(not own() and whereIs(p) or p.other and p.owner and p.owner.name or family(p.family).name .. " " .. p.level)
				else
					local e = r.look
					local got = collected(e, view)
					b.icon:SetTexture(got and "Interface\\RaidFrame\\ReadyCheck-Ready" or family(e.family).icon)
					b.icon:SetTexCoord(got and 0 or 0.07, got and 1 or 0.93, got and 0 or 0.07, got and 1 or 0.93)
					b.icon:SetDesaturated(not got)
					b.label:SetText(e.name)
					if got then b.label:SetTextColor(0.4, 1, 0.4) else b.label:SetTextColor(0.8, 0.8, 0.8) end
				end
				J.SetLocked(b, r.look and J.StageLocked(r.look.era) and not collected(r.look, view) or own() and r.pet and r.pet.exotic and not mine.exotic or false, { size = 12, point = { "CENTER", b.icon, "BOTTOMRIGHT", -2, 4 } })
				setShown(b.selectedBg, r.pet ~= nil and r.pet == state.pet or r.look ~= nil and r.look == state.look)
			end
		end
		FauxScrollFrame_Update(scroll, #state.rows, count, ROW)
		local message
		if db.view == "mine" then
			if not mine then message = "Loading..."
			elseif own() and not mine.hunter then message = "This character isn't a hunter. Switch the view to Account to see the pets of your hunters."
			elseif not own() and #huntersShown() == 0 then message = "There are no hunters here."
			elseif #state.rows == 0 then message = state.query and "No pet matches the search." or "No pets here." end
		elseif not looks then message = "Loading..."
		elseif #state.rows == 0 then message = #looks.list > 0 and (state.query and "Nothing matches the search, the filter, and the view." or "Nothing here matches the filter or the view.") or "The server sent no looks." end
		empty:SetText(message or "")
		setShown(empty, message ~= nil)
	end

	renderList = function (top)
		if top then
			FauxScrollFrame_SetOffset(scroll, 0)
			local bar = _G[scrollName .. "ScrollBar"]
			if bar then bar:SetValue(0) end
		end
		-- The view changed, or the pet did: one that isn't shown here is not picked.
		if state.pet then
			local here = false
			for _, p in ipairs(petsShown()) do here = here or p == state.pet end
			if not here then state.pet = nil end
		end
		state.rows = buildRows()
		drawList()
	end
	scroll:SetScript("OnVerticalScroll", function (self, offset) FauxScrollFrame_OnVerticalScroll(self, offset, ROW, drawList) end)

	local function drawPet(p)
		local f = family(p.family)
		local list, points, tree = talentsOf(p)
		title:SetText(p.name)
		local parts = { f.name, "level " .. p.level }
		if p.owner and (p.other or not own()) then table.insert(parts, 1, p.owner.name .. "'s") end
		if tree then table.insert(parts, tree) end
		local look = looks and looks.byId[p.look]
		if look then table.insert(parts, look.name) end
		if p.stored > 0 then table.insert(parts, "stored " .. J.FormatDate(p.stored)) end
		info:SetText(table.concat(parts, "  |cff808080-|r  "))
		J.ShowCreature(model, p.creature, false)

		local stored = p.home == "J"
		local why = mine.why
		if state.busy then why = "Moving..." end
		local out, slots = outside(), slotted()
		local moving = own() and mine.hunter
		setShown(store, moving and not stored)
		setShown(take, moving and stored)
		setShown(toSlot, moving and stored)
		setShown(swap, moving and stored)
		-- What keeps another hunter's pet from this one; the server checks the same.
		local barred
		if not moving then
			why = hunter and "To move pets, switch the view to Character." or "To move pets, switch the view to Character on a hunter."
		elseif p.other and not p.owner.may then
			barred = "Challenge characters can only swap pets with other challenge characters."
		elseif p.other and p.level > UnitLevel("player") then
			barred = "You have to be at least level " .. p.level .. " to take this pet from " .. p.owner.name .. "."
		end
		local able = why == nil and not barred
		local noBeast = p.exotic and not mine.exotic
		J.SetEnabled(store, able)
		J.SetEnabled(take, able and not noBeast)
		take:SetText(out and "Swap With Mine" or "Take Out")
		J.SetEnabled(toSlot, able and #slots < mine.slots)
		J.SetEnabled(swap, able and (out ~= nil or #slots > 0))
		local said = state.note
		if why then note:SetText(why) note:SetTextColor(1, 0.82, 0)
		elseif barred then note:SetText(barred) note:SetTextColor(1, 0.4, 0.3)
		elseif said then note:SetText(said.text) note:SetTextColor(said.ok and 0.4 or 1, said.ok and 1 or 0.4, 0.3)
		elseif stored and noBeast then note:SetText("Exotic: it needs the Beast Mastery talent to come with you. It can wait in a stable slot.") note:SetTextColor(0.8, 0.8, 0.8)
		elseif p.other then note:SetText("Stored by " .. p.owner.name .. ". Take it out and it's yours.") note:SetTextColor(0.8, 0.8, 0.8)
		else note:SetText("") end

		spent:SetText(tree and (tree .. " Talents: " .. points .. (points == 1 and " point" or " points") .. " spent") or "No talents")
		local byId = {}
		for _, t in ipairs(list or {}) do byId[t.talent.id] = t end
		for _, t in ipairs(list or {}) do
			local b = talents:Get()
			b.entry = t
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", moves, "TOPLEFT", 40 + t.talent.col * (TALENT + TALENT_STEP), -74 - t.talent.row * TALENT_ROW)
			local _, _, icon = GetSpellInfo(t.talent.ranks[math.max(1, t.rank)])
			b.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
			b.icon:SetDesaturated(t.rank == 0)
			b.icon:SetAlpha(t.rank == 0 and 0.5 or 1)
			b.rank:SetText(t.rank .. "/" .. #t.talent.ranks)
			if t.rank == 0 then b.rank:SetTextColor(0.5, 0.5, 0.5) elseif t.rank == #t.talent.ranks then b.rank:SetTextColor(1, 0.82, 0) else b.rank:SetTextColor(0.1, 1, 0.1) end
			local needs = t.talent.needs and byId[t.talent.needs]
			b.needs = needs and GetSpellInfo(needs.talent.ranks[1]) or nil
		end
	end

	local function drawLook(e)
		local view = J.ViewFor(KEY)
		title:SetText(e.name)
		info:SetText(family(e.family).name .. (e.exotic and "  |cff808080-|r  exotic, needs Beast Mastery" or ""))
		J.ShowCreature(model, e.creature, J.StageLocked(e.era) and not collected(e, view))
		local width = math.max(200, dc:GetWidth() - 4)
		local y = 0
		local function line(value, r, g, b, font, x)
			local fs = texts:Get()
			fs:SetFontObject(_G[font or "GameFontHighlightSmall"])
			fs:SetWidth(width - (x or 0))
			fs:ClearAllPoints()
			fs:SetPoint("TOPLEFT", dc, "TOPLEFT", x or 0, -y)
			fs:SetText(value)
			fs:SetTextColor(r or 1, g or 1, b or 1)
			return fs:GetStringHeight()
		end
		if #e.owners > 0 then
			y = y + line("Collected", 0.4, 1, 0.4, "GameFontNormal") + 3
			for _, o in ipairs(e.owners) do y = y + line(o.pet .. ", " .. o.name .. "'s") + 2 end
		else
			y = y + line("Not collected yet", 1, 0.4, 0.4, "GameFontNormal") + 3
		end
		if J.StageLocked(e.era) then y = y + line(J.LockLine(e.era), 1, 0.4, 0.3) + 2 end
		if SCARCE[e.scarce] then y = y + line(SCARCE[e.scarce].text, 1, 0.82, 0) + 2 end
		y = y + 8
		y = y + line("Where to tame it", 1, 0.82, 0, "GameFontNormal") + 4
		if not state.where then
			y = y + line("Loading...", 0.6, 0.6, 0.6)
		elseif #state.where == 0 then
			y = y + line("No beast with this look stands anywhere in the world.", 0.6, 0.6, 0.6)
		end
		for _, w in ipairs(state.where or {}) do
			local b = maps:Get()
			b.look, b.index = e.id, w.index
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", dc, "TOPLEFT", 0, -y)
			setShown(b, not w.inside)
			local level = w.low == w.high and w.low or (w.low .. "-" .. w.high)
			local rank = (w.rank == 1 or w.rank == 2) and " elite" or ""
			local rare = (w.rank == 2 or w.rank == 4) and " rare" or ""
			local locked = J.StageLocked(w.era)
			y = y - 3
			local h = line(w.name .. "  |cff808080" .. level .. rare .. rank .. "|r  " .. w.place .. (locked and "  |cffff6655(stage " .. w.era .. ")|r" or ""), 0.9, 0.9, 0.9, nil, 50)
			y = y + 3 + math.max(20, h + 6)
		end
		detail:SetContentHeight(y + 10)
	end

	renderDetail = function ()
		talents:Reset()
		texts:Reset()
		maps:Reset()
		local pet = db.view == "mine" and state.pet or nil
		local look = db.view == "looks" and state.look or nil
		setShown(moves, pet ~= nil)
		setShown(detail, look ~= nil)
		setShown(model, pet ~= nil or look ~= nil)
		drawEagle(eagle, look and look.scarce)
		if pet then drawPet(pet) return end
		if look then drawLook(look) return end
		J.ShowCreature(model, nil)
		title:SetText("")
		info:SetText("")
	end

	choose = function (row)
		if row.pet then
			state.pet, state.note = row.pet, nil
		else
			local e = row.look
			state.look, state.where = e, nil
			J.Request("STBW", { tostring(e.id) }, function (result)
				if state.look ~= e then return end
				state.where = {}
				for _, r in ipairs(result and result.rows or {}) do
					if r[1] == "C" then
						local place = text(r[9])
						table.insert(state.where, { index = num(r[2]), creature = num(r[3]), low = num(r[4]), high = num(r[5]), rank = num(r[6]), era = num(r[7]), name = text(r[8]), place = place, inside = num(r[10]) == 1 })
					end
				end
				renderDetail()
			end)
		end
		drawList()
		renderDetail()
	end

	-- The first pet or look of the list, when none is picked.
	local function pickFirst()
		if db.view == "mine" and state.pet or db.view == "looks" and state.look then return end
		for _, r in ipairs(state.rows) do if not r.head then choose(r) return end end
	end

	renderAll = function ()
		if not J.serverReady then
			body:Hide()
			status:SetText("Waiting for the server...")
			status:Show()
			return
		end
		status:Hide()
		body:Show()
		tabMine:SetText((db.view == "mine" and "|cffffffff" or "|cffb0b0b0") .. "My Stable|r")
		search.hint:SetText(db.view == "mine" and "Search pets" or "Search looks")
		tabLooks:SetText((db.view == "looks" and "|cffffffff" or "|cffb0b0b0") .. "Looks|r")
		if looks then report() end
		renderRail(true)
		renderList(true)
		pickFirst()
		renderDetail()
	end

	-- Asks for both lists again. keep: only the pets moved, the page stays where it is.
	refresh = function (keep)
		loadMine(function (m)
			if not m then return end
			state.pet = state.pet and m.byNumber[state.pet.number] or nil
			if db.view == "mine" and panel:IsVisible() then
				renderRail()
				renderList(not keep)
				pickFirst()
				renderDetail()
			end
		end)
		loadLooks(function (l)
			if not l then return end
			state.look = state.look and l.byId[state.look.id] or nil
			report()
			if db.view == "looks" and panel:IsVisible() then
				renderRail()
				renderList(not keep)
				pickFirst()
			end
			if panel:IsVisible() then renderDetail() end
		end)
	end

	function panel.Render()
		state.note = nil
		renderAll()
		if J.serverReady then refresh(true) end
	end
	panel.Warn = warn

	J.On("READY", function () if panel:IsVisible() then panel.Render() end end)
	J.On("MASTER_VIEW", function ()
		if not panel:IsVisible() then return end
		state.note = nil
		renderAll()
		warn()
	end)
	panel:HookScript("OnHide", function () StaticPopup_Hide("JOURNAL_STABLE_NOT_HUNTER") end)
	J.On("FILTER_CHANGED", function (scope) if scope == KEY and panel:IsVisible() then renderList(true) end end)
	J.On("CACHE_RESET", function ()
		mine, looks = nil, nil
		state.pet, state.look, state.where = nil, nil, nil
	end)

	-- A pet called, tamed, or dismissed while the page is open, and the stock stable opened or closed (its moves, and coming to or leaving a stable master).
	local events = CreateFrame("Frame", nil, panel)
	events:RegisterEvent("UNIT_PET")
	events:RegisterEvent("PET_STABLE_SHOW")
	events:RegisterEvent("PET_STABLE_UPDATE")
	events:RegisterEvent("PET_STABLE_CLOSED")
	events:SetScript("OnEvent", function (_, event, unit)
		if event == "UNIT_PET" and unit ~= "player" then return end
		J.Debounce("stable", 1, function () if panel:IsVisible() and J.serverReady and not state.busy then refresh(true) end end)
	end)

	J.RegisterPlace(KEY, {
		get = function ()
			local shown = db.view == "mine" and state.pet or db.view == "looks" and state.look or nil
			return { view = db.view, order = order().key, category = db.view == "mine" and state.group or picked(), id = shown and (shown.number or shown.id) or nil, name = shown and shown.name or nil }
		end,
		set = function (p)
			clearSearch()
			db.view = p.view
			db[orderKey()] = p.order
			if p.view == "mine" then state.group = p.category else state.picks[p.order] = p.category end
			if p.view == "mine" then state.pet = mine and mine.byNumber[p.id] or nil else state.look = looks and looks.byId[p.id] or nil end
			J.UpdateFilterButton()
			renderAll()
			if p.view == "looks" and state.look then choose({ look = state.look }) end
		end,
	})

	renderAll()
end

Journal.TofuTab(KEY, {
	enabled = true,
	icon = "Interface\\Icons\\Ability_Hunter_BeastTaming",
	build = build,
	onShow = function (p)
		if p.Render then p.Render() end
		if p.Warn then p.Warn() end
	end,
})

-- The stock stable window keeps working for its own slots, and has a button that opens this page.
local stock = CreateFrame("Frame")
stock:RegisterEvent("PET_STABLE_SHOW")
stock:SetScript("OnEvent", function (self)
	if self.button or not PetStableFrame then return end
	self.button = J.CreateButton(PetStableFrame, "Journal", 70, 20)
	self.button:SetPoint("TOPRIGHT", PetStableFrame, "TOPRIGHT", -46, -46)
	self.button:SetFrameLevel(PetStableFrame:GetFrameLevel() + 5)
	self.button:SetScript("OnClick", function ()
		if J.view.section == KEY and J.frame and J.frame:IsShown() then return end
		if JournalCharDB.tofuStable then JournalCharDB.tofuStable.view = "mine" end
		Journal.OpenTab(KEY)
	end)
	J.SetTooltip(self.button, "Every pet you have, in the Journal: any number of them, their talents, and the looks you collected.")
end)

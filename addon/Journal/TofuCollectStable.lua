-- Tofu Worldview fork: the Stable sub-tab of Collections (C16; claude/cj/collections/stable.md). Server prefix STB (src/JournalTofuCollectStable.cpp). Families and talent trees: PetTalentData.lua.
--
-- Two views. Stables: every pet with its model and talents. On Account, Horde, and Alliance it lists every hunter of the account with the pets each has, to look at. On Character it is this hunter's own stable, the five pets of the stock stable and any number in the Journal stable, and the pets its other hunters stored; at a stable master they can be stored, taken out, and swapped, which is how a pet passes from one hunter to another. Bestiary: every look a tameable beast can have, collected while a hunter of the account has a pet with it. A look is a kind and a color ("Bat: brown"), and the list has a row for each kind that opens to its colors, and under each color the places where a beast with it lives, a click from Exploration's map. A silver eagle marks a look only rares have, a gold one a look no beast below elite has; the Beast Mastery icon marks an exotic pet.
--
-- Nothing here decides anything: the server checks every move again, and after each one the page asks for the list anew.

local J = Journal
local setShown = J.SetShown

local KEY = "stable"
local PET_PINS = "stablePets" -- pinned pets, by number; pinned looks are under KEY
local PET_ROW, LOOK_ROW = 24, 36 -- a look's as high as the eagle around its icon
local LIST_WIDTH = 290
local FREE_SLOT = 5 -- STBT: the first free stable slot
local TALENT, TALENT_STEP, TALENT_ROW = 26, 32, 40
local MOVES_WIDTH = 240 -- of the column beside a pet's model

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

-- What Organize offers in the Bestiary; the Stables are always by group.
local ORDERS = {
	{ key = "group", name = "By group", tip = "Ferocity, Tenacity, and Cunning: the talents a pet gets." },
	{ key = "expansion", name = "By expansion", tip = "Which part of the progression opens each look on this server." },
}

-- Who has a look (STBL): the server's number, the eagle's color, and what it means. The eagle is the client's own nameplate mark for elites, gray for silver.
local SCARCE = {
	[1] = { silver = true, text = "Only rare beasts have this look." },
	[2] = { text = "Only elite beasts have this look." },
	[3] = { text = "No ordinary beast has this look, only elites and rares." },
}
-- The art curls around what is at its left; mirrored, around what is at its right. A pet's icon sits in the middle of the curl.
local EAGLE = "Interface\\Tooltips\\EliteNameplateIcon"
local EAGLE_RIGHT, EAGLE_BOTTOM = 37 / 64, 27 / 32
local EAGLE_WIDTH, EAGLE_HEIGHT, EAGLE_X, EAGLE_Y = 46, 33.5, -3.7, -1
local EXOTIC_ICON = "Interface\\Icons\\Ability_Hunter_BeastMastery"
local EXOTIC_TEXT = "Exotic: only a hunter with the Beast Mastery talent can tame this pet or have it out. Without the talent, it can still wait in the stable."
local ICON, EXOTIC, MARK_GAP = 18, 16, 14

local function drawEagle(texture, scarce)
	local s = SCARCE[scarce or 0]
	setShown(texture, s ~= nil)
	if s then texture:SetDesaturated(s.silver or false) end
end

-- A pet's icon, the eagle around it, and the Beast Mastery icon in a column of its own, which stays empty for an ordinary pet.
local function newBadge(parent)
	local icon = parent:CreateTexture(nil, "ARTWORK")
	icon:SetSize(ICON, ICON)
	icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	local eagle = parent:CreateTexture(nil, "OVERLAY")
	eagle:SetTexture(EAGLE)
	eagle:SetTexCoord(EAGLE_RIGHT, 0, 0, EAGLE_BOTTOM)
	eagle:SetSize(EAGLE_WIDTH, EAGLE_HEIGHT)
	eagle:SetPoint("CENTER", icon, "CENTER", EAGLE_X, EAGLE_Y)
	eagle:Hide()
	local exotic = parent:CreateTexture(nil, "ARTWORK")
	exotic:SetSize(EXOTIC, EXOTIC)
	exotic:SetPoint("LEFT", icon, "RIGHT", MARK_GAP, 0)
	exotic:SetTexture(EXOTIC_ICON)
	exotic:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	exotic:Hide()
	return icon, eagle, exotic
end
local NAME_X = ICON + MARK_GAP + EXOTIC + 6 -- from the icon's left to the name's
-- In the Bestiary, from the row's left: the arrow and icon of a kind, those of a color, and the cell of a place.
local KIND_CARET, KIND_X, COLOR_CARET, COLOR_X, PLACE_X = 6, 38, 24, 58, 44

-- The hover's lines on what the two marks mean; false when there is none.
local function addMarks(tip, scarce, exotic)
	local s = SCARCE[scarce or 0]
	if s then tip:AddLine(s.text, 1, 0.82, 0, true) end
	if exotic then tip:AddLine(EXOTIC_TEXT, 1, 0.82, 0, true) end
	return s ~= nil or exotic
end

local function family(id) return J.PET_FAMILIES[id] or { name = "Unknown", icon = "Interface\\Icons\\Ability_Hunter_BeastTaming" } end

-----------------------------------------
-- the server's lists

local mine  -- { hunter, atMaster, slots, exotic, why, pets: this hunter's, others: the other hunters' (other = true, owner), hunters: { guid, name, team, level, me, may: a challenge doesn't stop a swap, pets }, byNumber: of all }
local looks -- { list, byId, kinds: the eagle all looks of a kind have, 0 for none, placed: whether the server sent places, scarce: whether it says who has a look }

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
			local l = { list = {}, byId = {}, kinds = {}, placed = false, scarce = false }
			local me = UnitName("player")
			for _, r in ipairs(result.rows) do
				if r[1] == "L" then
					local e = { id = num(r[2]), family = num(r[3]), era = num(r[4]), exotic = num(r[5]) == 1, listed = num(r[6]) == 1, creature = num(r[7]), name = text(r[8]), scarce = num(r[9]), places = {}, classMask = 4, owners = {}, by = {} }
					-- "Owl: black" is a kind and a color; "Kurken" a kind of one.
					local kind, color = e.name:match("^(.-): (.+)$")
					e.kindName = kind or e.name
					e.color = color and color:sub(1, 1):upper() .. color:sub(2) or e.name
					e.kind = e.family .. ":" .. e.kindName
					-- A kind has an eagle when each of its looks has one of that color.
					local all = l.kinds[e.kind]
					l.kinds[e.kind] = (all == nil or all == e.scarce) and e.scarce or all >= 2 and e.scarce >= 2 and 3 or 0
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
					l.placed = true
					local place = text(r[4])
					for id in tostring(r[5]):gmatch("%d+") do
						local e = l.byId[tonumber(id)]
						if e then table.insert(e.places, place) end
					end
				end
			end
			table.sort(l.list, function (a, b)
				if a.family ~= b.family then return family(a.family).name < family(b.family).name end
				if a.kindName ~= b.kindName then return a.kindName < b.kindName end
				return a.name < b.name
			end)
			looks = l
		end
		done(result and looks or nil)
	end)
end

-- test: which looks to count, every one without it.
local function countLooks(view, test) return J.SumCounts(looks and looks.list, test, function (e) return J.CountIn(e, view) end) end

local function report()
	local view = J.ViewFor(KEY)
	local done, total = countLooks(view)
	J.ReportProgress(KEY, view, done, total, "Looks of hunter pets collected. One counts while a hunter has a pet with it, stored ones included.")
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
	{ key = "exotic", section = "Beast Mastery", text = "Exotic", when = inLooks, test = function (e) return e.exotic end },
	{ key = "ordinary", section = "Beast Mastery", text = "Not exotic", when = inLooks, test = function (e) return not e.exotic end },
})

-----------------------------------------
-- categories: a sidebar row's id and what it lists

-- "pinned", "f<family>", "g<talent tree>", "x<stage>" and "x<stage>:<family>", "none" for looks nothing in the world has; anything else lists all.
local function categoryTest(id)
	local kind, rest = id:sub(1, 1), id:sub(2)
	if id == "none" then return function (e) return #e.places == 0 end end
	if id == "pinned" then return function (e) return J.IsPinned(KEY, e.id) end end
	if kind == "f" and tonumber(rest) then local f = tonumber(rest) return function (e) return e.family == f end end
	if kind == "g" then local g = tonumber(rest) return function (e) return family(e.family).tree == g end end
	if kind == "x" then
		local stage, f = rest:match("^(%d+):?(%d*)$")
		f = tonumber(f)
		return function (e) return #e.places > 0 and J.ExpansionStage(e.era) == tonumber(stage) and (not f or e.family == f) end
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

-- What a search lists in the Bestiary: by name and family, and only when none has such a name, by the zone or instance a beast with the look lives in ("black" is a color before it is Blackrock).
local function searchTest(query)
	local function named(e) return matches(query, e.name, family(e.family).name) end
	for _, e in ipairs(looks and looks.list or {}) do if named(e) then return named end end
	return function (e) return matches(query, unpack(e.places)) end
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
	local function firstView() db.view = hunter and "mine" or "looks" end
	if not db.view then firstView() end

	-- picks: the category picked in each order of the Bestiary. open: the kinds the player opened or closed (true, false), by e.kind; found: the same during a search. spread: the looks opened to their places, by id. places: what the server said of a look's places, by id: { list }, { failed = true }, or { } while it is asked. query: what the search box holds, lower case, or nil.
	local state = { group = "", picks = {}, open = {}, found = {}, spread = {}, closed = {}, places = {}, query = nil, pet = nil, look = nil, rows = {}, busy = false, note = nil }

	local shell = J.CreatePageBody(panel)
	local body = shell.body

	local renderAll, renderRail, renderList, renderDetail, refresh, choose, reveal, list, loadPlaces, openPlace

	-- The Stables are this character's own on Character; on the other views they show every hunter of the view, and nothing can be moved, because no hunter is meant.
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

	-- What opens a look comes from the server, so an older one has one order.
	local function offered(o) return o.key ~= "expansion" or J.Has(J.HELLO_PROGRESSION) and looks ~= nil and looks.placed end
	local function order()
		for _, o in ipairs(ORDERS) do if db.view == "looks" and o.key == db.order and offered(o) then return o end end
		return ORDERS[1]
	end
	local function picked() return state.picks[order().key] or "" end
	-- The row that lists a pet, or a look.
	local function rowOfPet(p)
		if not own() then return p.owner and "h" .. p.owner.guid or "" end
		for _, h in ipairs(HOMES) do if inHome(h, p) then return h.key end end
		return ""
	end
	local function rowOfLook(e)
		if order().key ~= "expansion" then return "f" .. e.family end
		return #e.places == 0 and "none" or "x" .. J.ExpansionStage(e.era) .. ":" .. e.family
	end

	-- left: the two views, search, Organize, and the categories

	local left = J.CreateSide(body, J.RAIL_WIDE)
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
	tabMine = J.CreateButton(left, "Stables", J.RAIL_WIDE / 2 - 2, 22)
	tabMine:SetPoint("TOPLEFT", left, "TOPLEFT", 0, -2)
	tabMine:SetScript("OnClick", function () show("mine") end)
	tabLooks = J.CreateButton(left, "Bestiary", J.RAIL_WIDE / 2 - 2, 22)
	tabLooks:SetPoint("LEFT", tabMine, "RIGHT", 4, 0)
	tabLooks:SetScript("OnClick", function () show("looks") end)

	-- From here on the side is as on every page of Collections, 28 lower.
	local search = J.CreateSearch(left, J.RAIL_WIDE - 110, { delay = 0.2 })
	search:SetPoint("TOPLEFT", left, "TOPLEFT", 8, -32)
	search.onText = function (typed)
		state.query, state.found = J.NonEmpty(typed:lower():match("^%s*(.-)%s*$")), {}
		if not panel:IsVisible() then return end
		renderRail()
		renderList(true)
	end
	clearSearch = function ()
		state.query = nil
		search:Clear()
	end

	local organize = J.CreateOrganize(left, 96, {
		orders = function ()
			local out = {}
			for _, o in ipairs(ORDERS) do if offered(o) then table.insert(out, o) end end
			return out
		end,
		current = function () return order().key end,
		pick = function (key)
			db.order = key
			clearSearch()
			renderRail(true)
			renderList(true)
		end,
	})
	organize:SetPoint("TOPRIGHT", left, "TOPRIGHT", 0, -31)

	-- A category ends a search, which looks through all of them.
	local rail = J.CreateRail(left, function (id)
		clearSearch()
		if db.view == "mine" then state.group = id else state.picks[order().key] = id end
		renderRail()
		renderList(true)
	end, { top = 58, width = J.RAIL_WIDE, folders = true })

	-- middle: the pets, or the looks

	local column = CreateFrame("Frame", nil, body)
	column:SetPoint("TOPLEFT", left, "TOPRIGHT", 6, 0)
	column:SetPoint("BOTTOMLEFT", left, "BOTTOMRIGHT", 6, 0)
	column:SetWidth(LIST_WIDTH)

	-- A pet's number grows with every pet tamed, so the highest is the newest; the game keeps no date.
	local function newestPets(n)
		local list = {}
		for _, p in ipairs(petsShown()) do if not own() or not p.other then table.insert(list, p) end end
		return J.Newest(list, n, function (p) return p.number end)
	end
	-- The newest pet of the view with each look.
	local function lookAges()
		local out = {}
		for _, p in ipairs(petsShown()) do if not own() or not p.other then out[p.look] = math.max(out[p.look] or 0, p.number) end end
		return out
	end
	local head = J.CreateListHead(column, {
		key = KEY, name = "Family", had = "Tamed", title = "Recent pets", none = "The next pet you tame shows here.",
		tip = "By when the pet was tamed.",
		newest = newestPets,
		icon = function (p) return family(p.family).icon end,
		click = function (p)
			local look = looks and looks.byId[p.look]
			J.RememberPlace(KEY)
			clearSearch()
			if db.view == "mine" then state.group = rowOfPet(p) choose({ pet = p }) elseif look then state.picks[order().key] = rowOfLook(look) state.open[look.kind] = true choose({ look = look }) end
			renderRail(true)
			renderList(true)
			reveal()
		end,
		tooltip = function (tip, p)
			tip:SetText(p.name, 1, 1, 1)
			tip:AddLine(family(p.family).name .. ", level " .. p.level .. (p.owner and ", " .. p.owner.name .. "'s" or ""), 1, 0.82, 0)
			tip:AddLine("Click to show it.", 0.6, 0.8, 1)
		end,
	})

	local middle = J.CreateInset(column)
	middle:SetPoint("TOPLEFT", column, "TOPLEFT", 0, -head.height)
	middle:SetPoint("BOTTOMRIGHT", column, "BOTTOMRIGHT", 0, 0)

	local function makeRow(b)
		b.fill = b:CreateTexture(nil, "BACKGROUND")
		b.fill:SetPoint("TOPLEFT", b, "TOPLEFT", 0, -1)
		b.fill:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 1)
		b.fill:SetTexture(0.13, 0.36, 0.12, 0.85)
		b.selectedBg = J.CreateSelected(b)
		J.CreateHighlight(b)
		b.caret = b:CreateTexture(nil, "ARTWORK")
		b.caret:SetSize(J.CARET_SIZE, J.CARET_SIZE)
		b.caret:SetPoint("LEFT", b, "LEFT", 6, 0)
		b.icon, b.eagle, b.exotic = newBadge(b)
		b.check = b:CreateTexture(nil, "OVERLAY")
		b.check:SetSize(14, 14)
		b.check:SetPoint("CENTER", b.icon, "BOTTOMRIGHT", -2, 3)
		b.check:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
		b.side = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		b.side:SetPoint("RIGHT", b, "RIGHT", -6, 0)
		b.side:SetHeight(12)
		b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		b.label:SetPoint("RIGHT", b.side, "LEFT", -4, 0)
		b.label:SetHeight(14)
		b.label:SetJustifyH("LEFT")
		-- A place under a look: a cell with the beast's name over the zone's.
		b.cell = b:CreateTexture(nil, "BACKGROUND")
		b.cell:SetPoint("TOPLEFT", b, "TOPLEFT", PLACE_X, -1)
		b.cell:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 1)
		b.cell:SetTexture(1, 1, 1, 0.06)
		b.beast = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		b.beast:SetPoint("TOPLEFT", b, "TOPLEFT", PLACE_X + 8, -5)
		b.beast:SetPoint("RIGHT", b.side, "LEFT", -4, 0)
		b.zone = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		b.zone:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", PLACE_X + 8, 5)
		b.zone:SetPoint("RIGHT", b, "RIGHT", -6, 0)
		b.zone:SetTextColor(0.65, 0.62, 0.57)
		for _, fs in ipairs({ b.beast, b.zone }) do
			fs:SetHeight(12)
			fs:SetJustifyH("LEFT")
		end
		b.section = J.CreateSectionBar(b, function ()
			state.closed[b.row.section] = not state.closed[b.row.section] or nil
			renderList()
		end)
		b.section:SetPoint("LEFT", b, "LEFT", 0, 0)
		b.section:SetPoint("RIGHT", b, "RIGHT", 0, 0)
		b:SetScript("OnClick", function (self)
			local r = self.row
			if not r or r.head or r.wait then return end
			if r.place then J.Step(openPlace, r) return end
			if r.kind then
				local kept = state.query and state.found or state.open
				kept[r.kind] = not r.open
				renderList()
				return
			end
			-- The first click on a look shows it with its places, the next puts them away.
			if r.look then
				local open = not (state.look == r.look and state.spread[r.look.id])
				state.spread[r.look.id] = open or nil
				if open then loadPlaces(r.look) end
				J.Step(choose, r)
				renderList()
				return
			end
			J.Step(choose, r)
		end)
		b:SetScript("OnEnter", function (self)
			local r = self.row
			if not r or r.head or r.wait then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			local w = r.place
			if w then
				GameTooltip:SetText(w.name, 1, 1, 1)
				GameTooltip:AddLine(w.place .. (w.count and ", " .. w.count .. (w.count == 1 and " place" or " places") or ""), 0.75, 0.75, 0.75)
				if J.StageLocked(w.era) then GameTooltip:AddLine(J.LockLine(w.era), 1, 0.4, 0.3, true) end
				if w.at then GameTooltip:AddLine(w.inside and "Click to open its page" or "Click to reveal in map", 0.5, 0.9, 0.5) end
				GameTooltip:Show()
				return
			end
			GameTooltip:SetText(r.pet and r.pet.name or r.name or r.look.name, 1, 1, 1)
			if addMarks(GameTooltip, r.scarce, r.exotic) then GameTooltip:Show() else GameTooltip:Hide() end
		end)
		b:SetScript("OnLeave", function () GameTooltip:Hide() end)
	end

	-- right: the picked one

	local right = J.CreateInset(body)
	right:SetPoint("TOPLEFT", column, "TOPRIGHT", 6, 0)
	right:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, 0)
	local title = right:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	local pins = { mine = J.CreatePinButton(right, PET_PINS), looks = J.CreatePinButton(right, KEY) }
	for _, b in pairs(pins) do
		b:SetHeight(22)
		b:SetPoint("TOPRIGHT", right, "TOPRIGHT", -8, -7)
	end
	title:SetPoint("RIGHT", right, "RIGHT", -68, 0)
	title:SetHeight(18)
	title:SetJustifyH("LEFT")
	-- As on a row of the list, and with the same hover.
	local badge = CreateFrame("Frame", nil, right)
	badge:SetPoint("TOPLEFT", right, "TOPLEFT", 6, -5)
	badge:SetSize(24 + NAME_X, 36)
	badge:EnableMouse(true)
	badge.icon, badge.eagle, badge.exotic = newBadge(badge)
	badge.icon:SetPoint("LEFT", badge, "LEFT", 20, 0)
	J.SetTooltip(badge, function (tip)
		if not badge.name or not (SCARCE[badge.scarce or 0] or badge.isExotic) then return end
		tip:SetText(badge.name, 1, 1, 1)
		addMarks(tip, badge.scarce, badge.isExotic)
	end)
	local info = right:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	info:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -3)
	info:SetPoint("RIGHT", right, "RIGHT", -12, 0)
	info:SetHeight(12)
	info:SetJustifyH("LEFT")
	-- Every pet with the look, since the line has room for one.
	local owners = CreateFrame("Frame", nil, right)
	owners:SetPoint("TOPLEFT", info, "TOPLEFT", 0, 2)
	owners:SetPoint("BOTTOMRIGHT", info, "BOTTOMRIGHT", 0, -2)
	owners:EnableMouse(true)
	J.SetTooltip(owners, function (tip)
		local e = db.view == "looks" and state.look
		if not e or #e.owners == 0 then return end
		tip:SetText("Collected", 0.4, 1, 0.4)
		for _, o in ipairs(e.owners) do tip:AddLine(o.pet .. ", " .. o.name .. "'s", 1, 1, 1) end
	end)
	J.HoverWhole(owners, { info })
	local model = J.CreateModelView(right)
	-- The model fills the pane, as on Mounts and Pets; beside a pet's stand its moves and talents.
	local function layPane(pet)
		model:ClearAllPoints()
		model:SetPoint("TOPLEFT", right, "TOPLEFT", 8, -46)
		model:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", pet and -MOVES_WIDTH - 16 or -8, 8)
	end
	layPane(false)

	-- The Stables, beside the model: the moves, a line that says why not, and the talents
	local moves = CreateFrame("Frame", nil, right)
	moves:SetPoint("TOPRIGHT", right, "TOPRIGHT", -8, -46)
	moves:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", -8, 8)
	moves:SetWidth(MOVES_WIDTH)
	local store = J.CreateButton(moves, "Put in Journal Stable", MOVES_WIDTH, 22)
	store:SetPoint("TOPLEFT", moves, "TOPLEFT", 0, 0)
	local take = J.CreateButton(moves, "Take Out", MOVES_WIDTH, 22)
	take:SetPoint("TOPLEFT", moves, "TOPLEFT", 0, 0)
	local toSlot = J.CreateButton(moves, "To a Stable Slot", MOVES_WIDTH / 2 - 2, 22)
	toSlot:SetPoint("TOPLEFT", take, "BOTTOMLEFT", 0, -4)
	local note = moves:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	note:SetPoint("TOPLEFT", moves, "TOPLEFT", 4, -54)
	note:SetPoint("RIGHT", moves, "RIGHT", -4, 0)
	note:SetHeight(48)
	note:SetJustifyH("LEFT")
	note:SetJustifyV("TOP")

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

	local swap = J.CreateDropdown(moves, MOVES_WIDTH / 2 - 2, function ()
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
	spent:SetPoint("TOPLEFT", moves, "TOPLEFT", 4, -108)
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

	-----------------------------------------
	-- drawing

	local function groupOf(id)
		if id == "pinned" then return function (p) return J.IsPinned(PET_PINS, p.number) end end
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
			local pinned = count(groupOf("pinned"))
			if pinned > 0 then table.insert(tree, { id = "pinned", name = J.PINNED.name, icon = J.PINNED.icon, note = tostring(pinned), tip = J.PINNED.tip }) end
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
			for _, g in ipairs(GROUPS) do
				local row = { id = "g" .. g.tree, name = J.PET_TALENTS[g.tree].name, icon = g.icon, note = tostring(count(groupOf("g" .. g.tree))), children = {} }
				for _, f in ipairs(families) do if family(f).tree == g.tree then table.insert(row.children, familyRow(f)) end end
				if #row.children > 0 then table.insert(tree, row) end
			end
			if not inTree(tree, state.group) then
				-- The first place that has a pet.
				local first = J.FirstCategory(tree)
				state.group = first and first.id or ""
				for _, h in ipairs(own() and HOMES or {}) do if inTree(tree, h.key) and count(groupOf(h.key)) > 0 then state.group = h.key break end end
				reveal = true
			end
			rail:Set(tree, not state.query and state.group or nil, reveal)
			return
		end
		local view = J.ViewFor(KEY)
		local passing = J.FilterEntries(looks and looks.list or {}, KEY, nil, view)
		-- The row of a category, nil when the view and the Filter leave nothing in it; its bar counts the view.
		local function row(id, name, icon, tip, children)
			local test, here = categoryTest(id), false
			for _, e in ipairs(passing) do if test(e) then here = true break end end
			local done, total = countLooks(view, test)
			if not here or total == 0 then return nil end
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
		table.insert(tree, row("pinned", J.PINNED.name, J.PINNED.icon, J.PINNED.tip))
		if by == "expansion" then
			for _, x in ipairs(J.EXPANSIONS) do
				local id = "x" .. x.stage
				table.insert(tree, row(id, x.name, x.icon, "By the progression stage that opens it here.", familyRows({}, id .. ":", categoryTest(id))))
			end
			table.insert(tree, row("none", "No Known Place", "Interface\\Icons\\INV_Misc_QuestionMark", "Looks your pets have that no beast in the world has."))
		else
			for _, g in ipairs(GROUPS) do
				local id = "g" .. g.tree
				table.insert(tree, row(id, J.PET_TALENTS[g.tree].name, g.icon, nil, familyRows({}, "f", categoryTest(id))))
			end
		end
		if looks and not inTree(tree, picked()) then
			local first = J.FirstCategory(tree)
			state.picks[by], reveal = first and first.id or "", true
		end
		rail:Set(tree, not state.query and picked() or nil, reveal)
	end

	-- By when it was tamed: without headings and kinds, by the pet, or for a look by its newest pet; looks without one come last. By family backwards: heading by heading, each with its rows after it.
	local function byAge(rows)
		local sort, ages = J.CollectionSort(KEY), nil
		if not sort then return rows end
		if sort == "za" then
			local parts, out, heads = {}, {}, false
			for _, r in ipairs(rows) do heads = heads or r.head ~= nil end
			for _, r in ipairs(rows) do
				if heads and r.head or not heads and not r.indent or #parts == 0 then table.insert(parts, {}) end
				table.insert(parts[#parts], r)
			end
			for i = #parts, 1, -1 do for _, r in ipairs(parts[i]) do table.insert(out, r) end end
			return out
		end
		local flat, place = {}, {}
		for i, r in ipairs(rows) do if not r.head then table.insert(flat, r) place[r] = i end end
		if db.view == "looks" then ages = lookAges() end
		local function age(r) return r.pet and r.pet.number or ages[r.look.id] end
		return J.SortByDate(flat, sort, function (r) return age(r) ~= nil end, age, function (a, b) return place[a] < place[b] end)
	end

	local function levelOf(w)
		return (w.low == w.high and w.low or w.low .. "-" .. w.high) .. ((w.rank == 2 or w.rank == 4) and " rare" or "") .. ((w.rank == 1 or w.rank == 2) and " elite" or "")
	end

	local function petRow(p)
		return { pet = p, label = p.name, exotic = p.exotic }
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
					local first = #out + 1
					for _, p in ipairs(h.pets) do if test(p) then table.insert(out, petRow(p)) end end
					if #out >= first or state.group == "h" .. h.guid and not state.query then
						table.insert(out, first, { head = h.name .. ", level " .. h.level, count = tostring(#h.pets), section = "h" .. h.guid })
					end
				end
				return out
			end
			for _, p in ipairs(petsShown()) do
				if test(p) then
					for _, h in ipairs(HOMES) do
						if inHome(h, p) and last ~= h then
							last = h
							table.insert(out, { head = h.key == "slots" and "Stable Slots" or h.head or h.name, count = h.key == "slots" and #slotted() .. "/" .. mine.slots or nil, section = h.key })
						end
					end
					table.insert(out, petRow(p))
				end
			end
			return out
		end
		local list, test, view = {}, state.query and searchTest(state.query) or categoryTest(picked()), J.ViewFor(KEY)
		for _, e in ipairs(looks and looks.list or {}) do if test(e) then table.insert(list, e) end end
		local function lookRow(e, name, indent)
			return { look = e, name = e.name, label = name, indent = indent, scarce = e.scarce, exotic = e.exotic, done = collected(e, view) }
		end
		list = J.FilterEntries(list, KEY, nil, view)
		if J.CollectionDated(KEY) then
			for _, e in ipairs(list) do table.insert(out, lookRow(e, e.name)) end
			return out
		end
		local only = true
		for _, e in ipairs(list) do only = only and e.kind == list[1].kind end
		local last
		for _, e in ipairs(list) do
			if not last or last.kind ~= e.kind then
				local done, total = countLooks(view, function (x) return x.kind == e.kind and test(x) end)
				local open
				if state.query then open = state.found[e.kind] else open = state.open[e.kind] end
				-- A search opens what it finds, and a kind with the list to itself is open from the start.
				if open == nil then open = only or state.query ~= nil end
				last = { kind = e.kind, name = e.kindName, label = e.kindName, family = e.family, open = open, scarce = looks.kinds[e.kind], exotic = true, locked = true, count = done .. "/" .. total, full = total > 0 and done == total, looks = {} }
				table.insert(out, last)
			end
			last.looks[e] = true
			last.exotic = last.exotic and e.exotic
			last.locked = last.locked and J.StageLocked(e.era) and not collected(e, view)
			if last.open then table.insert(out, lookRow(e, e.color, true)) end
		end
		return out
	end

	-- Without the pets of the sections that are closed; a search looks into those too. A section without a count of its own gets the number of its pets.
	local function withSections(rows)
		local out, head = {}, nil
		for _, r in ipairs(rows) do
			if r.head then
				head = r
				r.open = state.query ~= nil or not state.closed[r.section]
				r.counts = r.count == nil
				table.insert(out, r)
			else
				if head and head.counts then head.count = tostring((tonumber(head.count) or 0) + 1) end
				if not head or head.open then table.insert(out, r) end
			end
		end
		return out
	end

	-- The rows with the places of each look that is open, last because a sort moves a look with them.
	local function withPlaces(rows)
		local out = {}
		for _, r in ipairs(rows) do
			table.insert(out, r)
			if r.look and state.spread[r.look.id] then
				r.open = true
				local known = state.places[r.look.id] or {}
				for _, w in ipairs(known.list or {}) do table.insert(out, { place = w, of = r.look }) end
				if not known.list then
					table.insert(out, { wait = known.failed and "Its places couldn't be loaded." or "Loading..." })
				elseif #known.list == 0 then
					table.insert(out, { wait = "Nothing in the world has this look." })
				end
			end
		end
		return out
	end

	local function drawList()
		if not list then return end
		local count, offset = list.Begin()
		local view = J.ViewFor(KEY)
		for i = 1, count do
			local b = list.rows[i]
			local r = state.rows[offset + i]
			b.row = r
			setShown(b, r ~= nil)
			if r then
				local e, p = r.look, r.pet
				local cannot = p and own() and p.exotic and not mine.exotic or false
				-- A pet has no eagle here (the pane shows it), so its marks stand closer.
				local x, gap = p and 6 or r.indent and COLOR_X or KIND_X, p and 5 or MARK_GAP
				local w = r.place
				local cell = w or r.wait
				setShown(b.section, r.head ~= nil)
				if r.head then b.section:Set(r.head, r.count, r.open) end
				setShown(b.icon, not r.head and not cell)
				setShown(b.cell, cell ~= nil)
				setShown(b.label, not cell)
				b.beast:SetText(w and w.name or r.wait or "")
				b.zone:SetText(w and w.place .. (J.StageLocked(w.era) and "  |cffff6655(stage " .. w.era .. ")|r" or "") or "")
				b.icon:SetPoint("LEFT", b, "LEFT", x, 0)
				if not r.head and not cell then b.icon:SetTexture(family(p and p.family or e and e.family or r.family).icon) end
				b.icon:SetDesaturated(cannot)
				b.label:SetPoint("LEFT", b, "LEFT", x + NAME_X - MARK_GAP + gap, 0)
				b.exotic:SetPoint("LEFT", b.icon, "RIGHT", gap, 0)
				b.label:SetText(r.label or "")
				-- A place's level stands beside the beast's name, so that the zone has the line under it to itself.
				b.side:ClearAllPoints()
				if w then b.side:SetPoint("TOPRIGHT", b, "TOPRIGHT", -6, -5) else b.side:SetPoint("RIGHT", b, "RIGHT", -6, 0) end
				b.side:SetText(not r.head and r.count or w and levelOf(w) or p and (not own() and whereIs(p) or p.other and p.owner and p.owner.name or family(p.family).name .. " " .. p.level) or "")
				local done = r.done or r.full
				if done then b.label:SetTextColor(0.4, 1, 0.4) elseif r.kind then b.label:SetTextColor(1, 0.82, 0) elseif cannot then b.label:SetTextColor(0.6, 0.6, 0.6) else b.label:SetTextColor(1, 1, 1) end
				if r.full then b.side:SetTextColor(0.4, 1, 0.4) else b.side:SetTextColor(0.7, 0.7, 0.7) end
				setShown(b.fill, done or false)
				setShown(b.check, r.full or false)
				setShown(b.caret, r.kind ~= nil or e ~= nil)
				if r.kind or e then
					J.SetCaret(b.caret, r.open)
					b.caret:SetPoint("LEFT", b, "LEFT", r.indent and COLOR_CARET or KIND_CARET, 0)
				end
				drawEagle(b.eagle, r.scarce)
				setShown(b.exotic, r.exotic or false)
				J.SetLocked(b, e and J.StageLocked(e.era) and not r.done or r.kind and r.locked or cannot, { size = 12, point = { "CENTER", b.icon, "BOTTOMRIGHT", -2, 4 } })
				-- A closed kind stands for the picked look inside it.
				setShown(b.selectedBg, p ~= nil and p == state.pet or e ~= nil and e == state.look or r.kind ~= nil and not r.open and state.look ~= nil and r.looks[state.look] or false)
			end
		end
		local message
		if db.view == "mine" then
			if not mine then message = "Loading..."
			elseif own() and not mine.hunter then message = "This character isn't a hunter. Switch the view to Account to see the pets of your hunters."
			elseif not own() and #huntersShown() == 0 then message = "There are no hunters here."
			elseif #state.rows == 0 then message = state.query and "No pet matches the search." or "No pets here." end
		elseif not looks then message = "Loading..."
		elseif #state.rows == 0 then message = #looks.list > 0 and (state.query and "Nothing matches the search, the filter, and the view." or "Nothing here matches the filter or the view.") or "The server sent no looks." end
		list.Update(#state.rows, message)
		if db.view == "mine" then
			head.Set("Pets", #petsShown())
		else
			local done, total = countLooks(view, state.query and searchTest(state.query) or categoryTest(picked()))
			head.Set("Collected", done, total)
		end
	end
	-- One list for each view, because a list's rows are all of one height.
	local lists = {}
	for view, height in pairs({ mine = PET_ROW, looks = LOOK_ROW }) do
		local host = CreateFrame("Frame", nil, middle)
		host:SetAllPoints(middle)
		host:Hide()
		lists[view] = J.CreateList(host, height, makeRow, drawList)
		lists[view].host = host
	end
	-- Scrolls to what is picked.
	reveal = function ()
		if db.view == "looks" and state.look and not state.open[state.look.kind] then
			state.open[state.look.kind] = true
			renderList()
		end
		for i, r in ipairs(state.rows) do if r.pet and r.pet == state.pet or r.look and r.look == state.look then list.Reveal(i, #state.rows) return end end
	end

	renderList = function (top)
		list = lists[db.view]
		for _, l in pairs(lists) do setShown(l.host, l == list) end
		if top then list.Top() end
		-- The view changed, or the pet did: one that isn't shown here is not picked.
		if state.pet then
			local here = false
			for _, p in ipairs(petsShown()) do here = here or p == state.pet end
			if not here then state.pet = nil end
		end
		state.rows = withPlaces(withSections(byAge(buildRows())))
		drawList()
	end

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
		J.FitText(info, table.concat(parts, "  |cff808080-|r  "), right:GetWidth() - NAME_X - 40, GameFontHighlightSmall)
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
			b:SetPoint("TOPLEFT", moves, "TOPLEFT", 6 + t.talent.col * (TALENT + TALENT_STEP), -130 - t.talent.row * TALENT_ROW)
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
		local parts = { family(e.family).name }
		if e.exotic then table.insert(parts, "exotic, needs Beast Mastery") end
		local first, more = e.owners[1], #e.owners - 1
		table.insert(parts, first and "|cff66ff66Collected: " .. first.pet .. ", " .. first.name .. "'s" .. (more > 0 and " and " .. more .. " more" or "") .. "|r" or "|cffff6666Not collected yet|r")
		if J.StageLocked(e.era) then table.insert(parts, J.StageTag(e.era)) end
		J.FitText(info, table.concat(parts, "  |cff808080-|r  "), right:GetWidth() - NAME_X - 40, GameFontHighlightSmall)
		J.ShowCreature(model, e.creature, J.StageLocked(e.era) and not collected(e, view))
	end

	renderDetail = function ()
		talents:Reset()
		local pet = db.view == "mine" and state.pet or nil
		local look = db.view == "looks" and state.look or nil
		setShown(moves, pet ~= nil)
		-- Another size: the model is fitted to its frame when it loads.
		if state.beside ~= (pet ~= nil) then
			state.beside = pet ~= nil
			J.ShowCreature(model, nil)
			layPane(state.beside)
		end
		setShown(model, pet ~= nil or look ~= nil)
		setShown(badge, pet ~= nil or look ~= nil)
		if pet or look then
			local of = look or looks and looks.byId[pet.look]
			badge.name, badge.scarce, badge.isExotic = pet and pet.name or look.name, of and of.scarce, (pet or look).exotic
			badge.icon:SetTexture(family((pet or look).family).icon)
			drawEagle(badge.eagle, badge.scarce)
			setShown(badge.exotic, badge.isExotic)
			setShown(pins.mine, pet ~= nil)
			setShown(pins.looks, look ~= nil)
			if pet then pins.mine:SetEntry(pet.number) else pins.looks:SetEntry(look.id) end
			title:SetPoint("TOPLEFT", right, "TOPLEFT", 26 + (badge.isExotic and NAME_X or ICON + 16), -10)
		end
		if pet then drawPet(pet) return end
		if look then drawLook(look) return end
		pins.mine:Hide()
		pins.looks:Hide()
		J.ShowCreature(model, nil)
		title:SetText("")
		info:SetText("")
	end

	choose = function (row)
		if row.pet then
			state.pet, state.note = row.pet, nil
		else
			state.look = row.look
		end
		drawList()
		renderDetail()
	end

	loadPlaces = function (e)
		local known = state.places[e.id]
		if known and not known.failed then return end
		local asked = {}
		state.places[e.id] = asked
		J.Request("STBW", { tostring(e.id) }, function (result)
			if state.places[e.id] ~= asked then return end
			if result then asked.list = {} else asked.failed = true end
			for _, r in ipairs(result and result.rows or {}) do
				if r[1] == "C" then
					local at = num(r[11])
					table.insert(asked.list, { index = num(r[2]), low = num(r[4]), high = num(r[5]), rank = num(r[6]), era = num(r[7]), name = text(r[8]), place = text(r[9]), inside = num(r[10]) == 1, at = at > 0 and at or nil, count = r[12] and num(r[12]) })
				end
			end
			if db.view == "looks" and panel:IsVisible() then renderList() end
		end)
	end

	-- A click on a place: its ground on Exploration, or the page of the dungeon or raid it is in.
	openPlace = function (r)
		local e, w = r.of, r.place
		if not w.at then return end
		if state.look ~= e then choose({ look = e }) end
		if w.inside then J.OpenInstance(w.at) return end
		local asked = {}
		state.asked = asked
		J.Request("STBP", { tostring(e.id), tostring(w.index) }, function (result)
			-- Gone elsewhere meanwhile, or another place clicked.
			if state.asked ~= asked or not panel:IsVisible() then return end
			local ground = {}
			for _, row in ipairs(result and result.rows or {}) do
				for x, y in tostring(row[1]):gmatch("(%d+)_(%d+)") do table.insert(ground, { x / 1000, y / 1000 }) end
			end
			if not result then J.Print(w.name .. ": its places couldn't be loaded. Try again in a moment.") return end
			if #ground == 0 or not J.WORLD_ZONES[w.at] then J.Print(w.name .. ": " .. w.place .. " isn't on any map the Journal has.") return end
			J.OpenExploreSpot(w.at, { name = w.name .. ", level " .. levelOf(w), ground = ground })
		end)
	end

	-- The first pet or look of the list, when none is picked.
	local function pickFirst()
		if db.view == "mine" and state.pet or db.view == "looks" and state.look then return end
		for _, r in ipairs(state.rows) do
			if r.pet or r.look then choose(r) return end
			-- A closed kind shows its first look.
			if r.kind and not r.open then
				for _, e in ipairs(looks.list) do if r.looks[e] then choose({ look = e }) return end end
			end
		end
	end

	renderAll = function ()
		if not shell.Ready() then return end
		shell.Show()
		tabMine:SetText((db.view == "mine" and "|cffffffff" or "|cffb0b0b0") .. "Stables|r")
		setShown(organize, db.view == "looks")
		tabLooks:SetText((db.view == "looks" and "|cffffffff" or "|cffb0b0b0") .. "Bestiary|r")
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
			-- A pet that was moved is followed to its new place.
			if state.pet and own() then
				for _, h in ipairs(HOMES) do if h.key == state.group and not inHome(h, state.pet) then state.group = rowOfPet(state.pet) break end end
			end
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
	J.On("FILTER_CHANGED", function (scope) if scope == KEY and panel:IsVisible() then renderRail() renderList(true) end end)
	J.On("COLLECTION_PINS", function (key) if (key == KEY or key == PET_PINS) and panel:IsVisible() then renderRail() renderList() renderDetail() end end)
	J.On("COLLECTION_SORT", function (key) if key == KEY and panel:IsVisible() then renderList(true) end end)
	J.On("START_OVER", function ()
		firstView()
		state.group, state.picks, state.open, state.found, state.spread, state.closed = "", {}, {}, {}, {}, {}
		state.query, state.pet, state.look, state.note = nil, nil, nil, nil
	end)
	J.On("CACHE_RESET", function ()
		mine, looks = nil, nil
		state.pet, state.look = nil, nil
		state.spread, state.places = {}, {}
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
		same = function (a, b) return a.view == b.view and a.id == b.id and (a.order ~= b.order or a.category == b.category) end,
		set = function (p)
			clearSearch()
			db.view = p.view
			local look = p.view == "looks" and looks and looks.byId[p.id]
			-- The order is the player's choice: in another one a look is shown in its own category there.
			if p.view == "mine" then state.group = p.category elseif p.order == order().key then state.picks[p.order] = p.category elseif look then state.picks[order().key] = rowOfLook(look) end
			if p.view == "mine" then state.pet = mine and mine.byNumber[p.id] or nil else state.look = looks and looks.byId[p.id] or nil end
			J.UpdateFilterButton()
			renderAll()
			if p.view == "looks" and state.look then choose({ look = state.look }) reveal() end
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

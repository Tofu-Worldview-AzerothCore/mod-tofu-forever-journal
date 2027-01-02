-- Tofu Worldview fork: the Mounts & Companions page (Character tab, claude/cj/character.md): the mounts and pets this character uses, as the game's own window has them, but only the newest and the favorites (Chris, 2026-12-31). Everything here is learned by the character played; the whole collection is Collections' Mounts and Pets.
--
-- Three cards side by side: mounts, the model of the one picked, and pets. A side card has the five newest over the favorites, as icons that work like spells: a click shows one, a right-click summons it, a drag puts it on an action bar, and Shift-click links it. Favorites are the account's (J.TogglePin); those this character hasn't learned are only counted.

local J = Journal

local SIDE_WIDTH = 312
local ICON, GAP, COLUMNS = 44, 10, 5
local ROOM = COLUMNS * ICON + (COLUMNS - 1) * GAP

local state = { data = {} } -- data[kind] = { catalog, learned = { entry, ... }, byId, recent, favorites, others }; kind, id: the one picked
local panel, shell, cards, middle

local function entryOf(kind, id)
	return state.data[kind] and state.data[kind].byId[id]
end

-- What the page lists of a kind, from its catalog and the client's own list of what the character has.
local function read(kind, catalog)
	local d = { catalog = catalog, learned = {}, byId = {}, favorites = {}, others = 0 }
	J.EachListed(kind, catalog, function (e, mine)
		if not mine then return end
		table.insert(d.learned, e)
		d.byId[e.id] = e
		if J.IsPinned(kind, e.id) then table.insert(d.favorites, e) end
	end, "C")
	table.sort(d.favorites, function (a, b)
		local x, y = J.EntryName(kind, a) or "", J.EntryName(kind, b) or ""
		if x ~= y then return x < y end
		return a.id < b.id
	end)
	d.recent = J.RecentEntries(kind, catalog, COLUMNS)
	for id in pairs(JournalDB.pins and JournalDB.pins[kind] or {}) do if not d.byId[id] then d.others = d.others + 1 end end
	state.data[kind] = d
end

local draw

local function pick(kind, id)
	state.kind, state.id = kind, id
	draw()
end

-- The one shown while nothing is picked: a favorite, else the newest.
local function shownOne()
	local e = state.kind and entryOf(state.kind, state.id)
	if e then return state.kind, e end
	for _, list in ipairs({ "favorites", "recent" }) do
		for _, kind in ipairs({ "mounts", "pets" }) do
			if state.data[kind][list][1] then return kind, state.data[kind][list][1] end
		end
	end
end

local function makeIcon(parent, kind)
	local b = J.CreateItemButton(parent, ICON)
	b.on = b:CreateTexture(nil, "OVERLAY")
	b.on:SetAllPoints(b)
	b.on:SetTexture("Interface\\Buttons\\CheckButtonHilight")
	b.on:SetBlendMode("ADD")
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b:RegisterForDrag("LeftButton")
	b:SetScript("OnClick", function (self, button) if not J.CompanionClick(kind, self.entry, button) then J.Step(pick, kind, self.entry.id) end end)
	b:SetScript("OnDragStart", function (self) J.PickupCompanion(kind, self.entry) end)
	J.SetTooltip(b, function (tip, self)
		tip:SetHyperlink("spell:" .. self.entry.id)
		local at = J.AcquiredAt(kind, self.entry) or 0
		if at > 0 then tip:AddLine("Collected on " .. J.FormatDate(at) .. ".", 1, 1, 1) end
		tip:AddLine("Click to show it, right-click to summon it, or drag it to an action bar.", 0.6, 0.8, 1, true)
	end)
	return b
end

local function buildSide(kind)
	local info = J.KINDS[kind]
	local card = J.CreateTitledCard(shell.body, info.name)
	card:SetWidth(SIDE_WIDTH)
	local body = card.body
	local scroll = J.CreateScrollArea(body)
	scroll:SetPoint("TOPLEFT", body, "TOPLEFT", 12, -4)
	scroll:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", -30, 42)
	local rows = { content = scroll.content }
	J.CreatePanelRows(rows, {
		page = "companions", redraw = function () draw() end,
		folds = function ()
			JournalCharDB.companions = JournalCharDB.companions or {}
			JournalCharDB.companions[kind] = JournalCharDB.companions[kind] or {}
			return JournalCharDB.companions[kind]
		end,
	})
	local icons = J.CreatePool(function () return makeIcon(scroll.content, kind) end)

	local add = J.CreateButton(body, "Choose Favorites", 150, 24)
	add:SetPoint("BOTTOM", body, "BOTTOM", 0, 12)
	add:SetScript("OnClick", function () J.OpenSection(kind) end)
	J.SetTooltip(add, function (tip)
		tip:SetText("Choose Favorites", 1, 1, 1)
		tip:AddLine("Opens Collections, " .. info.name .. ". Pick a " .. info.noun .. " you have there and press Favorite: it appears here, on every character that has learned it.", 1, 0.82, 0, true)
	end, "ANCHOR_TOP")

	-- The icons of a section in rows of COLUMNS, or what it says while it is empty.
	local function put(list, picked, empty)
		if #list == 0 then rows.Text(empty, 0.6, 0.6, 0.6) return end
		for i, e in ipairs(list) do
			local b = icons:Get()
			b.entry = e
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", scroll.content, "TOPLEFT", (i - 1) % COLUMNS * (ICON + GAP), -rows.y - 2 - math.floor((i - 1) / COLUMNS) * (ICON + GAP))
			b:SetItem(J.EntryIcon(kind, e), e.quality)
			J.SetShown(b.on, picked == e)
		end
		rows.y = rows.y + math.ceil(#list / COLUMNS) * (ICON + GAP)
	end

	function card.Draw(picked)
		local d = state.data[kind]
		card.figure:SetText(J.Number(#d.learned) .. " learned")
		icons:Reset()
		rows.Reset()
		rows.y, rows.width = 0, ROOM
		if rows.Fold("recent", "Recent") then put(d.recent, picked, "The next one you collect shows here.") end
		if rows.Fold("favorites", "Favorites", #d.favorites > 0 and J.Number(#d.favorites) or nil) then
			put(d.favorites, picked, "No favorites yet. Pick a recent one and press Favorite, or choose from all your " .. info.name:lower() .. " with the button below.")
			if d.others > 0 then rows.Text(J.Number(d.others) .. (d.others == 1 and " more favorite isn't" or " more favorites aren't") .. " learned by this character.", 0.6, 0.6, 0.6) end
		end
		scroll:SetContentHeight(rows.y)
	end
	return card
end

local function buildMiddle()
	local card = J.CreateTitledCard(shell.body)
	local body = card.body
	local model = J.CreateModelView(body, "panel") -- own: it fills a card of its own, with no text under it that a detail panel would write
	model:SetPoint("TOPLEFT", body, "TOPLEFT", 8, -8)
	model:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", -8, 42)
	local hint = body:CreateFontString(nil, "OVERLAY", "GameFontDisable")
	hint:SetPoint("CENTER", body, "CENTER", 0, 20)
	hint:SetWidth(320)
	hint:SetText("Pick a mount or a pet to see it here.")

	local kind, e
	local summon = J.CreateButton(body, "Summon", 100, 24)
	local favorite = J.CreateFavoriteButton(body, true)
	local view = J.CreateButton(body, "View in Collections", 150, 24)
	favorite:SetPoint("BOTTOM", body, "BOTTOM", -25, 12)
	summon:SetPoint("RIGHT", favorite, "LEFT", -6, 0)
	view:SetPoint("LEFT", favorite, "RIGHT", 6, 0)
	summon:SetScript("OnClick", function () J.SummonCompanion(kind, e) end)
	view:SetScript("OnClick", function () Journal.ShowCollection(kind, e.id) end)
	J.SetTooltip(view, function (tip)
		tip:SetText("View in Collections", 1, 1, 1)
		tip:AddLine("Opens it on Collections, " .. J.KINDS[kind].name .. ", with where it comes from.", 1, 0.82, 0, true)
	end, "ANCHOR_TOP")

	function card.Draw(k, entry)
		kind, e = k, entry
		for _, b in ipairs({ summon, favorite, view }) do J.SetShown(b, e ~= nil) end
		J.SetShown(hint, e == nil)
		J.SetShown(model, e ~= nil)
		card.figure:SetText(e and (kind == "mounts" and "Mount" or "Pet") or "")
		if not e then
			card.title:SetText("")
			return
		end
		card.title:SetText(kind == "pets" and J.CompanionCustomName(e) or J.EntryName(kind, e) or "")
		summon:SetText(kind == "mounts" and "Mount" or "Summon")
		favorite:SetEntry(kind, e)
		J.ShowCreature(model, e.creature)
	end
	return card
end

draw = function ()
	if not (panel and panel:IsVisible()) then return end
	local problem, sub = J.ServerStatus()
	if not problem and not J.Has(J.HELLO_COLLECTIONS) then
		problem, sub = "This realm doesn't list mounts and pets yet", "Stock opens the game's own window."
	end
	if problem then shell.Say(problem, sub) return end
	if not (state.data.mounts and state.data.pets) then shell.Wait() return end
	shell.Show()
	local kind, e = shownOne()
	for _, card in ipairs(cards) do card.Draw(e) end
	middle.Draw(kind, e)
end

-- Reads a kind again when what it lists may have changed.
local function reread(kind)
	if state.data[kind] and panel and panel:IsVisible() then
		read(kind, state.data[kind].catalog)
		draw()
	end
end

local function load()
	draw()
	if J.ServerStatus() or not J.Has(J.HELLO_COLLECTIONS) then return end
	J.Fire("COMPANIONS")
	for _, kind in ipairs({ "mounts", "pets" }) do
		J.RefreshOwners(kind) -- brings when each was first had, which Recent goes by
		J.LoadCatalog(kind, function (catalog)
			if not catalog then
				if not state.data[kind] then shell.Say("Your " .. J.KINDS[kind].name:lower() .. " couldn't be loaded", "Try again in a moment with /journal refresh.") end
				return
			end
			read(kind, catalog)
			draw()
		end)
	end
end

local function build(p)
	panel = p
	shell = J.CreatePageBody(p)
	local mounts, pets = buildSide("mounts"), buildSide("pets")
	middle = buildMiddle()
	mounts:SetPoint("TOPLEFT", shell.body, "TOPLEFT", 0, 0)
	mounts:SetPoint("BOTTOMLEFT", shell.body, "BOTTOMLEFT", 0, 0)
	pets:SetPoint("TOPRIGHT", shell.body, "TOPRIGHT", 0, 0)
	pets:SetPoint("BOTTOMRIGHT", shell.body, "BOTTOMRIGHT", 0, 0)
	middle:SetPoint("TOPLEFT", mounts, "TOPRIGHT", 8, 0)
	middle:SetPoint("BOTTOMRIGHT", pets, "BOTTOMLEFT", -8, 0)
	cards = { mounts, pets }

	J.On("COLLECTION_OWNED", reread)
	J.On("COLLECTION_PINS", reread)
	J.On("COMPANION_AURAS", draw)
	J.On("CACHE_RESET", function ()
		state.data = {}
		if panel:IsVisible() then load() end
	end)
	J.On("SECTION_SERVER", function () if panel:IsVisible() then load() end end)
	J.On("START_OVER", function () state.kind, state.id = nil, nil end)
	J.RegisterPlace("companions", {
		get = function ()
			if not (state.data.mounts and state.data.pets) then return nil end
			local kind, e = shownOne()
			return e and { kind = kind, id = e.id, name = J.EntryName(kind, e) }
		end,
		set = function (place) pick(place.kind, place.id) end,
	})
end

Journal.TofuTab("companions", { enabled = true, icon = "Interface\\Icons\\Ability_Mount_RidingHorse", build = build, onShow = load })

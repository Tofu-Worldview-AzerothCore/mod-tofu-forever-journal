-- Tofu Worldview fork: the Stables, the view of the Pet page (TofuCharPet.lua) that lists every pet (claude/cj/collections/stable.md). On Account, Horde, and Alliance it lists every hunter of the account with the pets each has, to look at. On Character it is this hunter's own stable, the one with it, the slots of the stock stable (Active Stable), any number on the Stable Shelf, and the pets its other hunters stored; at a stable master they can be stored, taken out, and swapped, which is how a pet passes from one hunter to another.
--
-- Nothing here decides anything: the server checks every move again (STBS, STBT, STBX), and after each one the page asks for the list anew.

local J = Journal
local P = J.Pets
local setShown = J.SetShown

local KEY = "charpet"
local ROW = 24
local RAIL = 190
local FOOT = 118 -- of the card with the moves
local FREE_SLOT = 5 -- STBT: the first free stable slot
local STABLE_MASTERS = 11 -- the Directory's number for them (DirectoryTab.lua)
local SLOTS = 5 -- rows of the Active Stable, its heading and the four slots: the stable masters stand under them
local MASTER = "Interface\\Minimap\\Tracking\\StableMaster"
local FAMILY_X, FAMILY_WIDTH = 154, 136

StaticPopupDialogs["JOURNAL_STABLE_NOT_HUNTER"] = {
	text = "You can't use the stable because this character isn't a hunter. You can still look around.",
	button1 = "View Account",
	button2 = OKAY or "Okay",
	OnAccept = function () J.SetMasterView("E", KEY) end,
	timeout = 0,
	whileDead = 1,
	hideOnEscape = 1,
}

J.RegisterViews(KEY, { E = true, H = true, A = true, C = true })

-- host: the frame it fills. o.picked(pet): a pet was picked, or nil; o.refresh(): asks the server again, and calls stables.Render when the answer is in. Returns { Render(keep), Pet(), Pick(pet), Warn(), Get(), Set(place), StartOver() }.
function J.CreateStables(host, o)
	local _, class = UnitClass("player")
	local hunter = class == "HUNTER"
	local state = { group = nil, closed = {}, query = nil, pet = nil, rows = {}, busy = false, note = nil, masters = false, near = nil }
	local stables = {}
	local renderRail, renderList, renderMoves, renderMasters, choose, list

	-- The Stables are this character's own on Character; on the other views they show every hunter of the view, and nothing can be moved, because no hunter is meant.
	local function own() return J.ViewFor(KEY) == "C" end
	local function huntersShown()
		local out, view = {}, J.ViewFor(KEY)
		for _, h in ipairs(P.mine and P.mine.hunters or {}) do if view == "E" or h.team == view then table.insert(out, h) end end
		return out
	end
	local function petsShown()
		local out, mine = {}, P.mine
		if own() then
			for _, p in ipairs(mine and mine.hunter and mine.pets or {}) do table.insert(out, p) end
			if mine and mine.hunter then for _, h in ipairs(mine.hunters) do if not h.me then for _, p in ipairs(h.pets) do if p.home == "J" then table.insert(out, p) end end end end end
		else
			for _, h in ipairs(huntersShown()) do for _, p in ipairs(h.pets) do table.insert(out, p) end end
		end
		return out
	end
	local function outside()
		for _, p in ipairs(P.mine and P.mine.pets or {}) do if p.home == "A" or p.home == "D" then return p end end
	end
	local function slotted()
		local out = {}
		for _, p in ipairs(P.mine and P.mine.pets or {}) do if p.home == "S" then table.insert(out, p) end end
		return out
	end

	-- left: the search and the categories

	local left = J.CreateSide(host, RAIL)
	local search = J.CreateSearch(left, RAIL - 16, { delay = 0.2 })
	search:SetPoint("TOPLEFT", left, "TOPLEFT", 8, -4)
	search.onText = function (typed)
		state.query = J.NonEmpty(typed:lower():match("^%s*(.-)%s*$"))
		if not host:IsVisible() then return end
		renderRail()
		renderList(true)
	end
	local function clearSearch()
		state.query = nil
		search:Clear()
	end
	-- A category ends a search, which looks through all the pets.
	local rail = J.CreateRail(left, function (id) -- own: a view inside the Pet page, between its cards, not a page
		clearSearch()
		state.group = id
		renderRail()
		renderList(true)
	end, { top = 30, width = RAIL, folders = true })

	-- the list

	local card = J.CreateTitledCard(host, "Stables")
	card:SetPoint("TOPLEFT", left, "TOPRIGHT", 6, 0)
	card:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", 0, FOOT + 8)
	local order = J.CreateOrder({
		{ key = "name", name = "Name", left = 34, width = 120, value = function (r) return r.pet.name:lower() end },
		{ key = "family", name = "Family", left = FAMILY_X, width = 100, value = function (r) return P.Family(r.pet.family).name end },
		{ key = "level", name = "Level", first = "down", right = 28, width = 60, value = function (r) return r.pet.level end },
	})
	local heads = J.CreateColumnHeads(card.body, order, function () renderList(true) end)
	heads:SetPoint("TOPLEFT", card.body, "TOPLEFT", 4, -2)
	heads:SetPoint("RIGHT", card.body, "RIGHT", -4, 0)
	local pane = CreateFrame("Frame", nil, card.body)
	pane:SetPoint("TOPLEFT", card.body, "TOPLEFT", 0, -J.COLUMN_HEAD - 2)
	pane:SetPoint("BOTTOMRIGHT", card.body, "BOTTOMRIGHT", 0, 2)

	local function makeRow(b)
		J.CreateOpeningRow(b, { mark = P.EXOTIC_ICON, fold = function (row)
			state.closed[row.row.section] = not state.closed[row.row.section] or nil
			renderList()
		end })
		J.SetTooltip(b.section, function (tip)
			local r = b.row
			if not r or not r.tip then return end
			tip:SetText(r.head, 1, 0.82, 0)
			tip:AddLine(r.tip, 1, 1, 1, true)
		end)
		b.kind = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		b.kind:SetPoint("LEFT", b, "LEFT", FAMILY_X - 2, 0)
		b.kind:SetSize(FAMILY_WIDTH, 12)
		b.kind:SetJustifyH("LEFT")
		b.label:SetPoint("RIGHT", b, "LEFT", FAMILY_X - 6, 0)
		b:SetScript("OnClick", function (self) if self.row and self.row.pet then J.Step(choose, self.row.pet) end end)
		b:SetScript("OnEnter", function (self)
			local p = self.row and self.row.pet
			if not p then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(p.name, 1, 1, 1)
			local look = P.looks and P.looks.byId[p.look]
			GameTooltip:AddLine(P.Family(p.family).name .. ", level " .. p.level, 1, 0.82, 0)
			if look then GameTooltip:AddLine("Look: " .. look.name, 0.8, 0.8, 0.8) end
			GameTooltip:AddLine((p.owner and p.owner.name .. "'s, " or "") .. P.WhereIs(p) .. (p.stored > 0 and ", since " .. J.FormatDate(p.stored) or ""), 0.8, 0.8, 0.8)
			P.AddMarks(GameTooltip, look and look.scarce, p.exotic)
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", function () GameTooltip:Hide() end)
	end

	local function drawList()
		local count, offset = list.Begin()
		local mine = P.mine
		for i = 1, count do
			local b = list.rows[i]
			local r = state.rows[offset + i]
			b.row = r
			setShown(b, r ~= nil)
			setShown(b.kind, r and r.pet)
			if r and r.head then
				b:Fill({ section = r.head, figure = r.count, open = r.open })
			elseif r then
				local p = r.pet
				local cannot = own() and p.exotic and not mine.exotic or false
				b:Fill({ label = p.name, icon = P.Family(p.family).icon, near = true, mark = p.exotic, gray = cannot, locked = cannot, color = cannot and { 0.6, 0.6, 0.6 } or nil, picked = p == state.pet, side = tostring(p.level) })
				b.kind:SetText(P.Family(p.family).name .. "  |cff8a8478" .. ((not own() or p.home == "S") and P.WhereIs(p) or p.other and p.owner and p.owner.name or "") .. "|r")
			end
		end
		local message
		if not mine then message = "Loading..."
		elseif own() and not mine.hunter then message = "This character isn't a hunter. Switch the view to Account to see the pets of your hunters."
		elseif not own() and #huntersShown() == 0 then message = "There are no hunters here."
		elseif #state.rows == 0 then message = state.query and "No pet matches the search." or "No pets here." end
		list.Update(#state.rows, message)
		heads.Draw()
		card.figure:SetText(#petsShown() .. (#petsShown() == 1 and " pet" or " pets"))
	end
	list = J.CreateList(pane, ROW, makeRow, function () if list then drawList() end end)

	-- the nearest stable masters, under the Active Stable

	local under = CreateFrame("Frame", nil, card.body)
	under:SetPoint("TOPLEFT", card.body, "TOPLEFT", 8, -J.COLUMN_HEAD - 16 - SLOTS * ROW)
	under:SetPoint("BOTTOMRIGHT", card.body, "BOTTOMRIGHT", -8, 8)
	local open = J.CreateSettingButton(under, "Stable Masters", 130, 22, true)
	open:SetPoint("TOPLEFT", under, "TOPLEFT", 0, 0)
	J.SetTooltip(open, "The stable masters nearest to you. Click a name to see it on the map.")
	local area = J.CreateScrollArea(under)
	area:SetPoint("TOPLEFT", open, "BOTTOMLEFT", 0, -4)
	area:SetPoint("BOTTOMRIGHT", under, "BOTTOMRIGHT", -2, 0)
	local masters = { content = area.content }
	J.CreatePanelRows(masters, { page = KEY, folds = function () return {} end, redraw = function () renderMasters() end })

	local zoneIds
	-- Opens Exploration where a stable master stands; where the Journal has no map, the game's own gets a flag.
	local function goTo(m)
		if not zoneIds then
			zoneIds = {}
			for id, z in pairs(J.WORLD_ZONES) do zoneIds[z.name] = id end
		end
		local zone = zoneIds[m.zone]
		if zone and m.x >= 0 and m.y >= 0 then
			-- the server sends tenths of a percent
			J.OpenExploreSpot(zone, { x = m.x / 1000, y = m.y / 1000, name = m.name, place = m.zone, icon = MASTER })
			return
		end
		J.ShowDirectoryPlace(m, function (line) J.Print(line and line .. "." or m.name .. " can't be found right now.") end)
	end
	local function masterRow(m)
		local near = m.yards >= 0 and J.Number(m.yards) .. " yards away" or m.continent
		return J.VendorRow(nil, nil, { name = m.name, zone = m.zone }, nil, { icon = MASTER, desc = (m.area ~= "" and m.area ~= m.zone and m.area .. ", " or "") .. near, click = function () goTo(m) end })
	end
	-- The distances are from where the character stands, so every opening asks anew.
	local asked = 0
	local function loadMasters()
		state.near = nil
		asked = asked + 1
		local mine = asked
		J.DirectoryCategory(STABLE_MASTERS, function (list)
			if mine ~= asked then return end
			state.near = list or false
			if host:IsVisible() then renderMasters() end
		end)
	end
	open:SetScript("OnClick", function ()
		PlaySound("igMainMenuOptionCheckBoxOn")
		state.masters = not state.masters
		if state.masters then loadMasters() end
		renderMasters()
	end)

	renderMasters = function ()
		local shown = own() and hunter and state.group == "slots" and not state.query and J.Has(J.HELLO_DIRECTORY)
		setShown(under, shown)
		-- The list ends above them.
		pane:SetPoint("BOTTOMRIGHT", shown and under or card.body, shown and "TOPRIGHT" or "BOTTOMRIGHT", shown and 8 or 0, 2)
		J.SetCaret(open.caret, state.masters)
		setShown(area, shown and state.masters)
		masters.Reset()
		if not shown or not state.masters then return end
		masters.y, masters.width = 0, math.max(200, (area:GetWidth() or 0) - 14)
		for _, m in ipairs(state.near or {}) do masters.Row(masterRow(m)) end
		if masters.y == 0 then masters.Text(state.near == nil and "Loading..." or state.near and "There is no stable master you can use." or "The stable masters couldn't be loaded. Try again in a moment.", 0.6, 0.6, 0.6, 4) end
		area:SetContentHeight(masters.y)
	end

	-- the moves, under the list

	local foot = J.CreateTitledCard(host, "Move")
	foot:SetPoint("TOPLEFT", card, "BOTTOMLEFT", 0, -8)
	foot:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", 0, 0)
	foot.title:SetPoint("RIGHT", foot, "RIGHT", -18, 0)
	foot.title:SetHeight(14)
	foot.title:SetJustifyH("LEFT")
	local function button(make, label, where)
		local b = make
		b:SetHeight(22)
		if where[1] == "left" then b:SetPoint("TOPLEFT", foot, "TOPLEFT", 10, where[2]) b:SetPoint("RIGHT", foot, "CENTER", -3, 0) else b:SetPoint("TOPLEFT", foot, "TOP", 3, where[2]) b:SetPoint("RIGHT", foot, "RIGHT", -10, 0) end
		b:SetText(label)
		return b
	end
	local store = button(J.CreateButton(foot, "", 100, 22), "Put on Stable Shelf", { "left", -31 })
	local take = button(J.CreateButton(foot, "", 100, 22), "Take Out", { "left", -31 })
	local toSlot = button(J.CreateButton(foot, "", 100, 22), "To Active Stable", { "right", -31 })
	J.SetTooltip(store, "Room there is unlimited and free, and every hunter of your account can take the pet out.")
	J.SetTooltip(toSlot, "The game's own stable, which Call Stabled Pet reaches.")

	local function send(command, fields)
		if state.busy then return end
		state.busy, state.note = true, nil
		renderMoves()
		P.Order(command, fields, function (ok, said, err)
			state.busy = false
			state.note = said and { ok = ok, text = said } or not ok and { text = err == "timeout" and "The server didn't answer. The list shows where each pet is." or "That didn't work. The list shows where each pet is." } or nil
			if ok and PetStableFrame and PetStableFrame:IsShown() then ClosePetStables() end -- it still shows the pets from before
			o.refresh()
		end)
	end
	stables.Busy = function () return state.busy end

	local swap = button(J.CreateDropdown(foot, 100, function ()
		local menu = { { text = "Swap with", isTitle = 1, notCheckable = 1 } }
		local stored = state.pet
		local function add(p, where)
			table.insert(menu, { text = p.name .. " |cff808080" .. where .. "|r", notCheckable = 1, func = function () if stored then send("STBX", { tostring(stored.number), tostring(p.number) }) end end })
		end
		local out = outside()
		if out then add(out, "with you") end
		for _, p in ipairs(slotted()) do add(p, "slot " .. p.slot) end
		return menu
	end, true), "Swap With...", { "left", -57 })

	store:SetScript("OnClick", function () if state.pet then send("STBS", { tostring(state.pet.number) }) end end)
	take:SetScript("OnClick", function ()
		local p, out = state.pet, outside()
		if not p then return end
		if out then send("STBX", { tostring(p.number), tostring(out.number) }) else send("STBT", { tostring(p.number), "0" }) end
	end)
	toSlot:SetScript("OnClick", function () if state.pet then send("STBT", { tostring(state.pet.number), tostring(FREE_SLOT) }) end end)
	local pin = J.CreatePinButton(foot, P.PINS)
	pin:SetHeight(22)
	pin:SetPoint("TOPRIGHT", foot, "TOPRIGHT", -10, -57)
	local note = foot:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	note:SetPoint("BOTTOMLEFT", foot, "BOTTOMLEFT", 12, 8)
	note:SetPoint("RIGHT", foot, "RIGHT", -12, 0)
	note:SetHeight(26)
	note:SetJustifyH("LEFT")
	note:SetJustifyV("MIDDLE")

	renderMoves = function ()
		local p, mine = state.pet, P.mine
		foot.title:SetText(p and "Move " .. p.name or "Move")
		local moving = p ~= nil and own() and mine ~= nil and mine.hunter
		local stored = p and p.home == "J"
		setShown(store, moving and not stored)
		setShown(take, moving and stored)
		setShown(toSlot, moving and stored)
		setShown(swap, moving and stored)
		note:SetText("")
		setShown(pin, p ~= nil)
		if not p or not mine then return end
		pin:SetEntry(p.number)
		local why = state.busy and "Moving..." or mine.why
		-- What keeps another hunter's pet from this one; the server checks the same.
		local barred
		if not moving then
			why = hunter and "To move pets, switch the view to Character." or "To move pets, switch the view to Character on a hunter."
		elseif p.other and not p.owner.may then
			barred = "Challenge characters can only swap pets with other challenge characters."
		elseif p.other and p.level > UnitLevel("player") then
			barred = "You have to be at least level " .. p.level .. " to take this pet from " .. p.owner.name .. "."
		end
		local out, slots = outside(), slotted()
		local able = why == nil and not barred
		local noBeast = p.exotic and not mine.exotic
		J.SetEnabled(store, able)
		J.SetEnabled(take, able and not noBeast)
		take:SetText(out and "Swap With Mine" or "Take Out")
		J.SetEnabled(toSlot, able and #slots < mine.slots)
		J.SetEnabled(swap, able and (out ~= nil or #slots > 0))
		local said = state.note
		local function say(what, r, g, b) note:SetText(what) note:SetTextColor(r, g, b) end
		if why then say(why, 1, 0.82, 0)
		elseif barred then say(barred, 1, 0.4, 0.3)
		elseif said then say(said.text, said.ok and 0.4 or 1, said.ok and 1 or 0.4, 0.3)
		elseif stored and noBeast then say("Exotic: it needs the Beast Mastery talent to come with you. It can wait in your Active Stable.", 0.8, 0.8, 0.8)
		elseif p.other then say("Stored by " .. p.owner.name .. ". Take it out and it's yours.", 0.8, 0.8, 0.8) end
	end

	-- drawing

	-- "pinned", a key of HOMES, "h<hunter>", "g<talent tree>", "f<family>".
	local function groupTest(id)
		if not id then return function () return false end end
		if id == "pinned" then return function (p) return J.IsPinned(P.PINS, p.number) end end
		for _, h in ipairs(P.HOMES) do if h.key == id then return function (p) return P.InHome(h, p) end end end
		local kind, n = id:sub(1, 1), tonumber(id:sub(2))
		if kind == "h" then return function (p) return p.owner and p.owner.guid == n end end
		if kind == "g" then return function (p) return P.Family(p.family).tree == n end end
		return function (p) return p.family == n end
	end
	local function inTree(tree, id)
		for _, row in ipairs(tree) do if row.id == id or row.children and inTree(row.children, id) then return true end end
		return false
	end

	-- What the view opens on, and goes back to when the category picked is gone: the pet with this hunter, or the next place that has one; on the views of several hunters this one, or the first that has pets.
	local function firstGroup(tree)
		local places, first = {}, nil
		for _, r in ipairs(tree) do
			places[r.id] = r
			if not first and r.count > 0 and r.id ~= "pinned" then first = r.id end
		end
		if own() then return first or P.HOMES[1].key end
		for _, h in ipairs(huntersShown()) do if h.me and places["h" .. h.guid].count > 0 then return "h" .. h.guid end end
		return first or tree[1] and tree[1].id
	end

	renderRail = function (reveal)
		local tree, pets = {}, petsShown()
		local function row(id, name, icon, more)
			local n = 0
			for _, p in ipairs(pets) do if groupTest(id)(p) then n = n + 1 end end
			local r = { id = id, name = name, icon = icon, note = tostring(n), count = n }
			for k, v in pairs(more or {}) do r[k] = v end
			return r
		end
		local pinned = row("pinned", J.PINNED.name, J.PINNED.icon, { tip = J.PINNED.tip })
		if pinned.count > 0 then table.insert(tree, pinned) end
		for _, h in ipairs(own() and {} or huntersShown()) do table.insert(tree, row("h" .. h.guid, h.name, "Interface\\Icons\\INV_Weapon_Bow_07", { tip = "Level " .. h.level .. (h.team == "A" and " Alliance" or " Horde") .. " hunter" })) end
		for _, h in ipairs(own() and P.HOMES or {}) do
			local r = row(h.key, h.name, h.icon, { tip = h.tip })
			if h.key == "slots" then r.note = r.count .. "/" .. (P.mine and P.mine.slots or 0) end
			if not h.others or r.count > 0 then table.insert(tree, r) end
		end
		local seen, families = {}, {}
		for _, p in ipairs(pets) do if not seen[p.family] then seen[p.family] = true table.insert(families, p.family) end end
		table.sort(families, function (a, b) return P.Family(a).name < P.Family(b).name end)
		for _, g in ipairs(P.GROUPS) do
			local r = row("g" .. g.tree, J.PET_TALENTS[g.tree].name, g.icon, { children = {} })
			for _, f in ipairs(families) do if P.Family(f).tree == g.tree then table.insert(r.children, row("f" .. f, P.Family(f).name, P.Family(f).icon)) end end
			if #r.children > 0 then table.insert(tree, r) end
		end
		if not inTree(tree, state.group) and P.mine then state.group, reveal = firstGroup(tree), true end -- before the answer nothing is known to be gone
		rail:Set(tree, not state.query and state.group or nil, reveal)
	end

	local function buildRows()
		local out, test = {}, groupTest(state.group)
		if state.query then
			test = function (p)
				local look = P.looks and P.looks.byId[p.look]
				return P.Matches(state.query, p.name, P.Family(p.family).name, look and look.name, (p.other or not own()) and p.owner and p.owner.name or nil)
			end
		end
		-- A section with those of its pets that are listed, and all of them as its figure.
		local function section(key, name, pets, figure, always, tip)
			local rows = {}
			for _, p in ipairs(pets) do if test(p) then table.insert(rows, { pet = p }) end end
			if #rows == 0 and not always then return end
			local places = {}
			for i, r in ipairs(rows) do places[r] = i end
			order.Sort(rows, function (a, b) return places[a] < places[b] end)
			-- A search looks into closed sections too.
			local open = state.query ~= nil or not state.closed[key]
			table.insert(out, { head = name, count = figure or tostring(#rows), section = key, open = open, tip = tip })
			for _, r in ipairs(open and rows or {}) do table.insert(out, r) end
		end
		if not own() then
			for _, h in ipairs(huntersShown()) do section("h" .. h.guid, h.name .. ", level " .. h.level, h.pets, nil, state.group == "h" .. h.guid and not state.query) end
			return out
		end
		local pets = petsShown()
		for _, h in ipairs(P.HOMES) do
			local here = {}
			for _, p in ipairs(pets) do if P.InHome(h, p) then table.insert(here, p) end end
			section(h.key, h.head or h.name, here, h.key == "slots" and #slotted() .. "/" .. P.mine.slots or nil, nil, h.tip)
		end
		return out
	end

	renderList = function (top)
		if top then list.Top() end
		-- The view changed, or the pet did: one that isn't shown here is not picked.
		if state.pet then
			local here = false
			for _, p in ipairs(petsShown()) do here = here or p == state.pet end
			if not here then state.pet = nil end
		end
		state.rows = buildRows()
		renderMasters()
		drawList()
	end

	choose = function (p)
		state.pet, state.note = p, nil
		drawList()
		renderMoves()
		o.picked(p)
	end

	-- keep: the pets moved, the list stays where it is.
	function stables.Render(keep)
		if not host:IsVisible() then return end
		if state.pet then
			state.pet = P.mine and P.mine.byNumber[state.pet.number] or nil
			-- A pet that was moved is followed to its new place.
			if state.pet and own() then for _, h in ipairs(P.HOMES) do if h.key == state.group and not P.InHome(h, state.pet) then state.group = P.HomeOf(state.pet) break end end end
		end
		if not keep then state.note = nil end
		renderRail(not keep)
		renderList(not keep)
		if not state.pet then
			-- The hunter's own pet first, else the first of the list.
			local mine = own() and outside()
			for _, r in ipairs(state.rows) do if r.pet and (not mine or r.pet == mine) then state.pet = r.pet break end end
			if not state.pet then for _, r in ipairs(state.rows) do if r.pet then state.pet = r.pet break end end end
			drawList()
		end
		renderMoves()
		o.picked(state.pet)
	end
	function stables.Pet() return state.pet end
	-- Said at every visit on Character, and at every change to it.
	function stables.Warn()
		if own() and not hunter and host:IsVisible() then StaticPopup_Show("JOURNAL_STABLE_NOT_HUNTER") else StaticPopup_Hide("JOURNAL_STABLE_NOT_HUNTER") end
	end
	function stables.Get() return state.group, state.pet end
	function stables.Set(group, number)
		clearSearch()
		state.group = group
		state.pet = P.mine and P.mine.byNumber[number or 0] or nil
	end
	function stables.StartOver()
		state.group, state.closed, state.query, state.pet, state.note, state.masters, state.near = nil, {}, nil, nil, nil, false, nil
		order.Clear()
	end
	return stables
end

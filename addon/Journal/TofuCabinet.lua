-- Tofu: the item pages of Collections (Toys, Consumables, Wardrobe, Curiosities, Treasures) as a cabinet: at the left the sidebar, the only thing that sorts it; in the middle a place for each item of the category picked, with no headings of its own; at the right one panel, in this order: the item's slot beside its name, the slots of a chain, how it looks, what it does, and the buttons Source and Use (claude/cj/collections.md, The cabinet). It is core's catalog page (CorePage.lua) with a scene in place of the list's rows.
--
--   J.CreateCabinet(kind, panel)       builds a page; returns what opens it
--   J.CreateShelfCell, J.CreateShelves the middle's parts, which the Armory's weapons use too
-- What left the page with its item still in the slot stands in the sidebar's row Removed until it is taken out (J.EachListed: entry.removed), and in no count.
--
--   J.PlaceCount(kind, catalog)        the places filled and all of them, in the view shown: a chain is one, filled when every slot of it is
--
-- A place stands for one entry of the catalog, or for a chain of them (CollectionChains.lua): { id, name, entries (all of them), slots (those the view lists), have (how many of those are collected), chain }, and what core reads of an entry: quality, era, faction, classMask, category, and home of its first one.

local J = Journal
local setShown = J.SetShown
local band = bit.band

local CELL_WIDTH, CELL_HEIGHT, ICON = 94, 108, 44 -- room for a name of four lines under the icon, and the pips
J.SHELF_CELL_WIDTH, J.SHELF_CELL_HEIGHT = CELL_WIDTH, CELL_HEIGHT -- the Compendium's places are the same
local MINI = 28
local EFFECT = 92 -- the least room for what an item does
-- Five places to a row in a window of 980; a wider one gives most of the rest to more of them.
local ACROSS = math.floor((400 + math.max(0, (J.frame:GetWidth() or 980) - 980) * 0.7) / CELL_WIDTH)

-- Tofu: how an item shows as a 3D model. A weapon, a shield, or a held thing is by itself (WeaponModels.lua); what else can be seen when worn is put on the player's character; one that summons or turns you into a creature shows that creature (item:creature, the first one its spells name in the server's Spell.dbc; the ones the client draws nothing for are left out, and of the figurines all but the boars); the rest has only its icon.
local WORN = {}
for loc in ("HEAD SHOULDER BODY CHEST ROBE WAIST LEGS FEET WRIST HAND CLOAK WEAPON 2HWEAPON WEAPONMAINHAND WEAPONOFFHAND HOLDABLE SHIELD RANGED RANGEDRIGHT TABARD"):gmatch("%S+") do WORN["INVTYPE_" .. loc] = true end
local ITEM_CREATURES = {}
for item, creature in ("1187:10656 3456:6867 4366:2673 4388:1211 4391:2676 4396:2678 5218:3570 5332:3619 9197:7863 10455:8506 10576:8615 10719:2675 13382:11199 13508:4277 14022:11637 14023:11636 15778:12257 16022:12473 16023:12426 17712:13636 18297:14362 18606:14465 18607:14466 18645:14434 19045:14752 19046:14751 20410:1554 20411:531 20414:3681 20503:15304 20534:1860 21039:11811 21325:15721 21326:15720 21579:15901 21763:15935 22261:16111 22728:19405 23379:17003 23767:17299 24124:17706 25498:18372 25880:18734 25881:18735 25882:18736 25883:18737 25884:18738 28455:19644 31122:21981 31337:441 31518:22226 31666:19405 32694:23320 32695:23320 32782:23423 32864:23320 34029:24529 34686:25305 34850:25518 35694:26238 37254:1108 37464:27434 37490:27866 37492:27870 37494:27908 37495:27958 37497:27867 37900:27866 37902:27870 37904:27908 37905:27958 37907:27867 37925:27865 38291:27998 38294:28000 40110:29238 40492:29337 40593:29401 40601:29443 42418:30568 43499:29370 44481:32345 44482:32233 44599:32247 44601:32248 44719:32584 44792:14886 44812:32820 44817:16372 44844:32956 45047:33357 45057:33404 46029:34068 46780:34632 48933:35646 49040:35642 49116:36024 49118:36021 49704:17258 52201:39089 52253:39048 54212:40246 54343:40281"):gmatch("(%d+):(%d+)") do ITEM_CREATURES[tonumber(item)] = tonumber(creature) end

-- "worn" and the item's slot, "creature" and its entry, or nil for an icon alone.
local function itemModel(e)
	local name, _, _, _, _, _, _, _, loc = GetItemInfo(e.id)
	if not name then J.QueryItem(e.id) end -- ITEM_INFO draws the page again
	if WORN[loc or ""] or J.WEAPON_MODELS[e.id] then return "worn", loc end
	if ITEM_CREATURES[e.id] then return "creature", ITEM_CREATURES[e.id] end
end

-- What an item does when used: the green "Use:" lines of its tooltip.
function J.ItemUseText(item)
	return J.TooltipText("item:" .. item, function (r, g, b) return g > 0.9 and r < 0.2 and b < 0.2 end)
end

-----------------------------------------
-- places

local function placesOf(kind, catalog)
	if catalog.places then return catalog.places end
	local list, byChain, placeOf = {}, {}, {}
	for _, e in ipairs(catalog.list) do
		local chain = J.CHAIN_OF[e.id]
		local p = chain and byChain[chain]
		if not p then
			p = { entries = {}, slots = {}, have = 0, chain = chain }
			table.insert(list, p)
			if chain then byChain[chain] = p end
		end
		table.insert(p.entries, e)
		placeOf[e.id] = p
	end
	for _, p in ipairs(list) do
		if p.chain then
			local at = {}
			for i, id in ipairs(p.chain.items) do at[id] = i end
			table.sort(p.entries, function (a, b) return at[a.id] < at[b.id] end)
			if #p.entries == 1 then p.chain = nil end
		end
		local first = p.entries[1]
		p.id, p.category, p.home, p.sources, p.quality, p.era, p.faction, p.classMask = first.id, first.category, first.home, first.sources, first.quality, first.era, first.faction, first.classMask
		for _, e in ipairs(p.entries) do
			p.quality, p.era = math.max(p.quality, e.quality), math.min(p.era, e.era)
			if e.faction ~= p.faction then p.faction = nil end
			if e.classMask ~= p.classMask then p.classMask = 0 end
		end
	end
	catalog.places, catalog.placeOf = list, placeOf
	return list
end

-- The place of an item that left the page: always the same one, so that it stays picked.
local function removedPlace(kind, e)
	e.place = e.place or { id = -e.id, entries = { e }, slots = { e }, have = 1, need = 0, era = 0, classMask = 0, removed = true }
	e.place.name, e.place.quality = J.EntryName(kind, e) or "item " .. e.id, e.quality
	return e.place
end

-- Fills in each place's slots for a view and returns the places that have any.
local function scan(kind, catalog, view)
	local out, places = {}, placesOf(kind, catalog)
	for _, p in ipairs(places) do p.slots, p.have, p.need = {}, 0, 0 end
	local listed = {}
	J.EachListed(kind, catalog, function (e, mine, counts)
		e.mine, e.here = mine and true or false, J.Owned(kind, e) and true or false
		if e.removed then table.insert(out, removedPlace(kind, e)) return end
		e.half = J.KINDS[kind].consumable and not mine and (J.Trophy(e) ~= nil or J.UsedIn(e, view)) or nil -- stored or used, not both
		listed[e] = counts and 1 or 0
	end, view)
	for _, p in ipairs(places) do
		for _, e in ipairs(p.entries) do
			if listed[e] then
				table.insert(p.slots, e)
				p.need = p.need + listed[e]
				if e.mine then p.have = p.have + 1 end
			end
		end
		if #p.slots > 0 then
			p.name = p.chain and p.chain.name or J.EntryName(kind, p.slots[1]) or "item " .. p.slots[1].id
			table.insert(out, p)
		end
	end
	return out
end

-- A slot nothing can fill isn't asked for, and a place with no other is in no count.
local function complete(p) return p.need > 0 and p.have == p.need end
local function full(p) return p.removed or complete(p) end

-- Whether the Filter leaves anything of a place. What left the page is never hidden.
local function passing(kind)
	local test = J.FilterTest(kind)
	return function (p, view)
		if p.removed then return true end
		for _, e in ipairs(p.slots) do if test(e, view or J.ViewFor(kind)) then return true end end
		return false
	end
end

function J.PlaceCount(kind, catalog)
	local have, total = 0, 0
	for _, p in ipairs(scan(kind, catalog, J.ViewFor(kind))) do
		if complete(p) then have = have + 1 end
		if p.need > 0 then total = total + 1 end
	end
	return have, total
end

-- Whether an item goes in a slot and stays there: all but a key and a fishing book (once had).
local function hasSlot(kind, e) return J.KINDS[kind].trophy and not J.HadKind(e) end
local function inBags(kind, e) return hasSlot(kind, e) and (J.FindInBags(e.id) or J.ItemInBags(kind, e)) and true or false end

-- Whether its slot is filled. For all but a consumable that is what collects it.
local function stored(kind, e)
	if J.KINDS[kind].consumable then return J.Trophy(e) ~= nil end
	return e.mine
end

-- What an item slot shows (b:Set of J.CreateItemSlot).
local function slotState(kind, e) return stored(kind, e) and "in" or inBags(kind, e) and "have" or nil end

-- An item picked up from the bags, to drop on its slot or an action bar.
local function pickup(kind, e)
	local bag, slot = J.FindInBags(e.id)
	if bag then PickupContainerItem(bag, slot) end
end

-- What the cursor holds goes in the slot that takes it, or the first one says what it takes.
local function drop(kind, slots)
	local item = J.CursorItem()
	if not item or not J.KINDS[kind].trophy then return false end
	local to = slots[1]
	for _, e in ipairs(slots) do if e.id == item then to = e end end
	J.TrophyDeposit(kind, to)
	return true
end

-- Where one that isn't collected is, or how the one that is came to be.
local function stateText(kind, e, who)
	local info = J.KINDS[kind]
	if e.removed then
		local by = J.Trophy(e) and J.Trophy(e).by or ""
		return "No longer on this page." .. (by ~= "" and " Put in by " .. by .. "." or "")
	end
	if not hasSlot(kind, e) then
		return e.mine and "|cff66ff66Collected|r (one of your characters has had it)" or "|cff9d9d9dNot collected|r (get one on any character)"
	end
	local t = J.Trophy(e)
	if info.consumable then
		local held = t and "" or inBags(kind, e) and " (in your bags)" or (GetItemCount(e.id, true) or 0) > 0 and " (in your bank)" or ""
		return (t and "|cff66ff66Stored|r" .. (t.by ~= "" and " (put in by " .. t.by .. ")" or "") or "|cff9d9d9dNot stored|r" .. held)
			.. "\n" .. (J.UsedIn(e, J.ViewFor(kind)) and "|cff66ff66Used|r" .. (who and " (" .. who .. ")" or "") or "|cff9d9d9dNot used|r")
	end
	if t then return "|cff66ff66Collected|r (in its trophy slot" .. (t.by ~= "" and ", put in by " .. t.by or "") .. ")" end
	local held, owner
	if inBags(kind, e) then held = 1 elseif info.held then held, owner = J.ToyState(e) elseif (GetItemCount(e.id, true) or 0) > 0 then held = 0 end
	local where = held == 1 and "in your bags: drag it to its trophy slot" or held == 0 and "in your bank: drag it to its trophy slot" or held == 2 and (owner or "another character") .. " has one"
	return "|cff9d9d9dNot collected|r" .. (where and " (" .. where .. ")" or "")
end

local function slotTip(tip, kind, e)
	tip:SetHyperlink("item:" .. e.id)
	tip:AddLine(" ")
	tip:AddLine(stateText(kind, e), 1, 1, 1, true)
	local t = hasSlot(kind, e) and J.Trophy(e)
	if t and t.at > 0 then tip:AddLine("Put in on " .. J.FormatDate(t.at) .. ".", 1, 1, 1) end
	if t and J.OnlyInside(t.inside) then tip:AddLine(J.OnlyInside(t.inside), 1, 0.33, 0.33, true) end
	if J.LeaveNote(e.ends) then
		local c = J.PROGRESSION_COLOR
		tip:AddLine(J.LeaveNote(e.ends), c[1], c[2], c[3], true)
	end
end

-----------------------------------------
-- the middle: a place for each

-- A place on a shelf, for the Armory too: an item's slot, its name under it, a padlock, and pips. b:Look({ icon, state (b:Set of J.CreateItemSlot), started, name, quality, bright, locked, picked }); b:Pips(n, filled(i)) shows n of them, none for one or less.
function J.CreateShelfCell(row)
	local b = CreateFrame("Button", nil, row)
	b:SetSize(CELL_WIDTH - 4, CELL_HEIGHT - 4)
	b.selectedBg = J.CreateSelected(b)
	J.CreateHighlight(b, 0.4)
	b.slot = J.CreateItemSlot(b, ICON)
	b.slot:EnableMouse(false)
	b.slot:SetPoint("TOP", b, "TOP", 0, -5)
	b.lock = J.CreateLock(b.slot, 14)
	b.lock:SetPoint("TOPRIGHT", b.slot, "TOPRIGHT", 5, 5)
	b.name = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	b.name:SetPoint("TOP", b.slot, "BOTTOM", 0, -3)
	b.name:SetWidth(CELL_WIDTH - 4) -- as high as it needs: a name is never cut
	b.name:SetJustifyV("TOP")
	b.pips = {}
	function b:Look(o)
		self.slot:Set(o.icon, o.state)
		if o.started then
			self.slot.icon:SetDesaturated(false)
			self.slot.icon:SetAlpha(0.8)
		end
		local r, g, bl = J.QualityColor(o.quality)
		self.name:SetText(o.name)
		self.name:SetTextColor(o.bright and r or 0.6, o.bright and g or 0.6, o.bright and bl or 0.6)
		setShown(self.lock, o.locked)
		setShown(self.selectedBg, o.picked)
	end
	function b:Pips(n, filled)
		n = n > 1 and n or 0
		local step = n > 0 and math.min(8, math.floor((CELL_WIDTH - 10) / n)) or 0
		for i = 1, math.max(n, #self.pips) do
			local pip = self.pips[i]
			if not pip then
				pip = self:CreateTexture(nil, "ARTWORK")
				self.pips[i] = pip
			end
			setShown(pip, i <= n)
			if i <= n then
				pip:SetSize(step - 1, 4)
				pip:ClearAllPoints()
				pip:SetPoint("BOTTOMLEFT", self, "BOTTOM", (i - 1) * step - n * step / 2, 3)
				if filled(i) then pip:SetTexture(0.4, 1, 0.4, 1) else pip:SetTexture(0.35, 0.3, 0.22, 1) end
			end
		end
	end
	return b
end

-- The shelves of a page: its entries in rows of ACROSS, each in a place that make(row) gives (J.CreateShelfCell with b:Fill(entry)). host.Draw(), host.list; host.reveal, an entry brought into sight once.
function J.CreateShelves(host, page, make)
	local pane = J.CreateInset(host)
	pane:SetAllPoints(host)
	local list
	local across = ACROSS
	function host.Draw()
		local entries = page.entries
		local rows = math.ceil(#entries / across)
		if host.reveal then
			for i, p in ipairs(entries) do if p == host.reveal then host.reveal = nil list.Reveal(math.ceil(i / across), rows) return end end
		end
		local count, offset = list.Begin()
		for i = 1, count do
			local row = list.rows[i]
			local first = (offset + i - 1) * across
			setShown(row, entries[first + 1] ~= nil)
			for n = 1, across do
				local p = entries[first + n]
				local b = row.cells[n]
				if p and not b then
					b = make(row)
					b:SetPoint("TOPLEFT", row, "TOPLEFT", (n - 1) * CELL_WIDTH, 0)
					row.cells[n] = b
				end
				if b then
					setShown(b, p ~= nil)
					if p then b:Fill(p) end
				end
			end
		end
		list.Update(rows, page.message)
	end
	list = J.CreateList(pane, CELL_HEIGHT, function (row) row.cells = {} end, host.Draw, { frame = "Frame" })
	host.list = list
end
J.SHELF_WIDTH = ACROSS * CELL_WIDTH + 34 -- and the scroll bar

local function makeCell(row, kind, page)
	local b = J.CreateShelfCell(row)
	b:SetScript("OnClick", function (self)
		local p = self.entry
		if drop(kind, p.slots) then return end
		if IsModifiedClick("CHATLINK") then
			local e = p.slots[1]
			local link = J.ItemLink(e.id, J.EntryName(kind, e), e.quality)
			J.LinkInChat(link)
			return
		end
		page.Select(p)
	end)
	b:SetScript("OnReceiveDrag", function (self) drop(kind, self.entry.slots) end)
	b:RegisterForDrag("LeftButton")
	b:SetScript("OnDragStart", function (self)
		for _, e in ipairs(self.entry.slots) do if J.ItemInBags(kind, e) then pickup(kind, e) return end end
	end)
	J.SetTooltip(b, function (tip, self)
		local p = self.entry
		if not p.chain then slotTip(tip, kind, p.slots[1]) return end
		tip:SetText(p.name, 1, 0.82, 0)
		for _, e in ipairs(p.slots) do
			local r, g, bl = J.QualityColor(e.quality)
			tip:AddDoubleLine(J.EntryName(kind, e) or "item " .. e.id, e.mine and "In its slot" or inBags(kind, e) and "In your bags" or "Missing", r, g, bl, e.mine and 0.4 or 0.6, e.mine and 1 or 0.6, e.mine and 0.4 or 0.6)
		end
	end, "ANCHOR_RIGHT")
	function b:Fill(p)
		self.entry = p
		local shown, ready, started = p.slots[1], false, p.have > 0
		for i = #p.slots, 1, -1 do if p.slots[i].mine then shown = p.slots[i] end end
		for _, e in ipairs(p.slots) do ready, started = ready or not stored(kind, e) and inBags(kind, e), started or e.half end
		self:Look({ icon = J.EntryIcon(kind, shown), state = full(p) and "in" or ready and "have" or nil, started = started and not complete(p), name = p.name, quality = p.quality, bright = started,
			locked = J.StageLocked(p.era) and not complete(p), picked = page.picked == p })
		-- A consumable has two marks: stored, and used.
		if J.KINDS[kind].consumable and not p.chain and not p.removed then
			local e = p.slots[1]
			self:Pips(2, function (i) if i == 1 then return stored(kind, e) end return J.UsedIn(e, J.ViewFor(kind)) end)
		else
			self:Pips(p.chain and #p.slots or 0, function (i) return p.slots[i].mine end)
		end
	end
	return b
end

-----------------------------------------
-- the panel

-- A secure button makes every frame it sits in protected, and the journal would then be blocked from closing or switching tabs in combat. So it sits on UIParent, over the panel, and is only moved, shown, or hidden out of combat; in combat it isn't there. use.Sync(entry or nil).
local function createUse(kind, panel, host)
	local use = CreateFrame("Button", J.UniqueName("ToyUse"), UIParent, "SecureActionButtonTemplate,UIPanelButtonTemplate")
	use:SetSize(94, 24)
	use:SetFrameStrata("DIALOG")
	use:SetAttribute("type", "item")
	use:Hide()
	J.RideAlong(use)
	local e
	local function hide()
		use:Hide()
		use:ClearAllPoints()
	end
	local function sync()
		if InCombatLockdown() then return end
		if not (e and J.ItemInBags(kind, e) and panel:IsVisible() and host:IsVisible()) or J.NoticeShown() then hide() return end
		use:SetAttribute("item", "item:" .. e.id)
		-- A trinket (Orb of Deception) is put on first: using it from the bags equips it.
		use:SetText(IsEquippableItem(e.id) and not IsEquippedItem(e.id) and "Equip" or "Use")
		use:ClearAllPoints()
		use:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", 0, 0)
		use:Show()
	end
	function use.Sync(entry)
		e = entry
		sync()
	end
	local combat = CreateFrame("Frame")
	combat:RegisterEvent("PLAYER_REGEN_DISABLED")
	combat:RegisterEvent("PLAYER_REGEN_ENABLED")
	-- REGEN_DISABLED comes just before the lockdown starts: the last chance to let go of the journal.
	combat:SetScript("OnEvent", function (_, event) if event == "PLAYER_REGEN_DISABLED" then hide() else sync() end end)
	panel:HookScript("OnHide", sync)
	J.frame:HookScript("OnHide", sync)
	-- It draws above the window, so it waits for the Work in Progress notice to close.
	J.On("NOTICE_CLOSED", sync)
	return use
end

local function buildPanel(d, page, kind, panel)
	local info = J.KINDS[kind]
	local host = CreateFrame("Frame", nil, d.frame)
	host:SetPoint("TOPLEFT", d.frame, "TOPLEFT", 12, -12)
	host:SetPoint("BOTTOMRIGHT", d.frame, "BOTTOMRIGHT", -12, 10)
	d.host, d.rules = host, J.CreateDividers(host) -- own: the model takes all the room the rest leaves, so nothing here folds

	-- The slot shown: the item itself, or the one picked of a chain.
	local slot = J.CreateItemSlot(host, 48)
	d.slot = slot
	slot:SetPoint("TOPLEFT", host, "TOPLEFT", 0, 0)
	slot:RegisterForDrag("LeftButton")
	slot:SetScript("OnDragStart", function () pickup(kind, page.slot) end)
	slot:SetScript("OnReceiveDrag", function () drop(kind, page.picked.slots) end)
	slot:SetScript("OnClick", function ()
		local e = page.slot
		if drop(kind, page.picked.slots) then return end
		if hasSlot(kind, e) and J.Trophy(e) then J.TrophyWithdraw(kind, e) end
	end)
	J.SetTooltip(slot, function (tip)
		local e = page.slot
		slotTip(tip, kind, e)
		if not hasSlot(kind, e) then return end
		if J.Trophy(e) then
			tip:AddLine("Click to take it out into your bags." .. (e.removed and "" or " It stops counting as collected."), 0.6, 0.8, 1, true)
		else
			tip:AddLine("Drag it here from your bags, bank, character, or the guild bank. It stays here for the whole account, and any of your characters that can use it can take it out." .. (info.consumable and " It counts once one is stored and one was used." or ""), 0.6, 0.8, 1, true)
		end
	end, "ANCHOR_LEFT")

	d.name = host:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	d.name:SetPoint("TOPLEFT", slot, "TOPRIGHT", 10, -2)
	d.name:SetJustifyH("LEFT")
	d.sub = host:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	d.sub:SetPoint("TOPLEFT", d.name, "BOTTOMLEFT", 0, -3)
	d.sub:SetJustifyH("LEFT")

	d.minis = d.Pool(function ()
		local b = J.CreateItemSlot(host, MINI)
		b.mark = b:CreateTexture(nil, "OVERLAY")
		b.mark:SetTexture("Interface\\Buttons\\CheckButtonHilight")
		b.mark:SetBlendMode("ADD")
		b.mark:SetAllPoints(b)
		b:SetScript("OnClick", function (self)
			if drop(kind, page.picked.slots) then return end
			page.slot = self.entry
			page.DrawDetail()
		end)
		b:SetScript("OnReceiveDrag", function () drop(kind, page.picked.slots) end)
		J.SetTooltip(b, function (tip, self)
			slotTip(tip, kind, self.entry)
			tip:AddLine("Click to show it above.", 0.6, 0.8, 1)
		end, "ANCHOR_TOP")
		return b
	end)

	d.source = J.CreateSourceButton(host, kind)
	d.source:SetSize(70, 24)
	d.source:SetPoint("BOTTOMLEFT", host, "BOTTOMLEFT", 0, 0)
	-- A book that can be read stands in the Library too, with this same slot.
	d.library = J.CreateButton(host, "Library", 74, 24)
	d.library:SetPoint("LEFT", d.source, "RIGHT", 4, 0)
	d.library:SetScript("OnClick", function (self) J.OpenLibrary(self.book) end)
	J.SetTooltip(d.library, "It can be read, so it is on the Library's Loose Leaf too. Both pages show the same slot. Click to open it there.")
	d.library:Hide()
	d.use = createUse(kind, panel, host)
	d.frame:HookScript("OnHide", function () d.use.Sync(nil) end)

	-- The foot of clothing, and of what left the page, takes the item out of its slot.
	d.out = J.CreateButton(host, "Take out", 80, 24)
	d.out:SetPoint("BOTTOMLEFT", host, "BOTTOMLEFT", 0, 0)
	d.out:SetScript("OnClick", function () if page.slot and J.Trophy(page.slot) then J.TrophyWithdraw(kind, page.slot) end end)
	J.SetTooltip(d.out, function (tip)
		tip:AddLine("Takes it out of its slot into your bags." .. (page.slot.removed and "" or " It stops counting as collected."), 1, 1, 1, true)
	end)
	d.out:Hide()
	-- Clothing has no head: its shelf already shows the item and whether it is in.
	if kind == "appearance" then
		d.slot:Hide()
		d.name:Hide()
		d.sub:Hide()
		d.source:Hide()
	end
	-- The Wardrobe writes every source in the panel, and so does Treasures for a Darkmoon Deck.
	if kind == "appearance" or kind == "fish" then J.CreatePanelRows(d, { page = kind, redraw = function () page.DrawDetail() end }) end

	-- The names of the view's characters that used a consumable, asked once.
	local usedBy = J.Account.Holders(kind, "U", function (e) if page.slot == e and panel:IsVisible() then page.DrawDetail() end end)
	function d.Holders(e)
		if not info.consumable or not J.UsedIn(e, J.ViewFor(kind)) or J.UsedIn(e, "C") then return nil end
		return usedBy(e)
	end
end

-- The slot a chain opens on: one that can be put in, else the first missing, else the first.
local function firstSlot(kind, p)
	local missing
	for _, e in ipairs(p.slots) do
		if not e.mine then
			if inBags(kind, e) then return e end
			missing = missing or e
		end
	end
	return missing or p.slots[1]
end

-- Draws how the item looks. What is worn or held is on the player's character with nothing else on; clothes only once they are collected.
local function drawLook(model, kind, e, how, what)
	if how == "creature" then
		J.ShowCreature(model, what)
		return
	end
	local bare = kind == "appearance" and not e.mine
	if not bare and J.ShowWeapon(model, e.id) then return end
	local key = bare and "undressed" or "item:" .. e.id
	-- Drawn again for every bag change: the character is only loaded for another item, or after it was hidden.
	if model.playerKey == key and model.mvEntry then return end
	J.ShowPlayer(model, key, function (m)
		m:Undress()
		if not bare then m:TryOn("item:" .. e.id) end
	end, what == "INVTYPE_CLOAK" and 0.5 + math.pi or nil)
end

-- Who can wear it, where on the body, and when: the About of a piece of clothing.
local function aboutClothing(d, e, loc, subtype)
	local where = loc and loc ~= "" and _G[loc]
	if where then d.Line("Worn: " .. where .. (subtype and subtype ~= "" and subtype ~= "Miscellaneous" and " (" .. subtype .. ")" or "")) end
	local who = {}
	for _, r in ipairs(J.Restrictions(e)) do table.insert(who, r.kind == "faction" and J.FactionText(r.id, r.text) or r.text) end
	local level = select(5, GetItemInfo(e.id)) or 0
	if level > 1 then table.insert(who, "level " .. level .. " or higher") end
	d.Line("Who can wear it: " .. (#who > 0 and table.concat(who, ", ") or "anyone") .. ".")
	if band(e.flags, J.ENTRY.UNOBTAINABLE) ~= 0 and not e.mine then
		d.Line("|cff9d9d9dUnobtainable.|r Nothing on this server gives it: no creature, vendor, quest, achievement, or recipe. Blizzard never released it, or took it away before 3.3.5a.")
	elseif J.EntryLocked(e) then
		d.Line("When: " .. J.StageTag(e.reqState))
	else
		d.Line("When: available now.")
	end
	local leaves = J.LeaveNote(e.ends)
	if leaves then
		local c = J.PROGRESSION_COLOR
		d.Line(leaves, c[1], c[2], c[3])
	end
end

-- A finished Darkmoon Deck, which is tracked instead of its cards: how it is made, over the list of them.
local RANKS = { Ace = 1, Two = 2, Three = 3, Four = 4, Five = 5, Six = 6, Seven = 7, Eight = 8 }
local SUMMONS = { ["Rogues Deck"] = true, ["Swords Deck"] = true, ["Mages Deck"] = true, ["Demons Deck"] = true } -- their quest ends at a Darkmoon Fortune Teller the player summons, not at the Faire
local function rankOf(row) return RANKS[(row.text or ""):match("(%a+) of ")] or 9 end
local function isDeck(kind, e) return kind == "fish" and e.category == "deck" and (J.EntryName(kind, e) or ""):find(" Deck$") ~= nil end

local function deckSources(d, page, p, kind, e)
	local name = J.EntryName(kind, e)
	d.Heading("How to get it")
	if name == "Lords Deck" then
		d.Line("It is made from eight cards, Ace to Eight of Lords. They were never released, so nothing on this server gives them.")
	else
		d.Line("1. Collect the cards under Sources. Click one to see where it comes from.")
		d.Line("2. Use any one of them. The deck appears in your bags.")
		d.Line(SUMMONS[name] and "3. To trade it in, right-click the deck and take its quest, then use the deck to summon a Darkmoon Fortune Teller and give it to her." or "3. To trade it in, right-click the deck, take its quest, and turn it in at the Darkmoon Faire. This uses up the deck.")
		if name == "Rogues Deck" then d.Note("The Ace, Two, and Three of Rogues are enough.") end
	end
	page.sources = page.sources or {}
	page.sources.names, page.sources.order, page.sources.all = { I = "Cards" }, { I = rankOf }, page.sources.all or {}
	page.sources.all.I = true
	J.SourceSection(d, J.KINDS[kind].letter, e.id, "Sources", page.sources, function () if page.picked == p then page.DrawDetail() end end, "Nothing on this server gives its cards.")
end

local function drawPanel(d, p, page, kind, catalog)
	local listed
	for _, e in ipairs(p.slots) do listed = listed or e == page.slot end
	if not listed then page.slot = firstSlot(kind, p) end
	local e, host = page.slot, d.host
	local width, height = host:GetWidth() or 0, host:GetHeight() or 0
	if width < 100 then width, height = 250, 480 end -- not laid out yet
	d.rules:Reset()

	-- the head
	local own = J.EntryName(kind, e) or "item " .. e.id
	local clothing = kind == "appearance"
	d.slot:Set(J.EntryIcon(kind, e), slotState(kind, e))
	d.name:SetText(own)
	d.name:SetTextColor(J.QualityColor(e.quality))
	local bits = { stateText(kind, e, d.Holders(e)) }
	for _, r in ipairs(J.Restrictions(e)) do table.insert(bits, r.kind == "faction" and J.FactionText(r.id, r.text) or r.text) end
	if J.EntryLocked(e) then table.insert(bits, J.StageTag(e.reqState)) end
	if J.LeaveTag(e.ends, e.mine) then table.insert(bits, J.LeaveTag(e.ends, e.mine)) end
	if band(e.flags, J.ENTRY.UNOBTAINABLE) ~= 0 then table.insert(bits, "|cff9d9d9dUnobtainable|r") end
	d.sub:SetText(table.concat(bits, "\n"))
	local y = clothing and 0 or math.max(48, J.TextHeight(d.name, width - 58) + J.TextHeight(d.sub, width - 58) + 6)

	-- the slots of a chain
	if #p.slots > 1 then
		y = d.rules:Put(p.name .. ": " .. J.Count(p.have, #p.slots), y, width)
		local across = p.chain.row or math.floor((width + 5) / (MINI + 5))
		for i, x in ipairs(p.slots) do
			local b = d.minis:Get()
			b.entry = x
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", host, "TOPLEFT", (i - 1) % across * (MINI + 5), -y - math.floor((i - 1) / across) * (MINI + 5))
			b:Set(J.EntryIcon(kind, x), slotState(kind, x))
			setShown(b.mark, x == e)
		end
		y = y + math.ceil(#p.slots / across) * (MINI + 5)
	end

	-- how it looks: all the room the rest leaves it
	local how, what = itemModel(e)
	local deck = isDeck(kind, e)
	local foot = 32
	if how then
		y = d.rules:Put("Look", y, width)
		-- Clothing and a Darkmoon Deck share the room with their sources.
		local tall = math.max(110, (clothing or deck) and math.floor((height - y - foot) * 0.5) or height - y - foot - EFFECT - 24)
		d.model:ClearAllPoints()
		d.model:SetPoint("TOPLEFT", host, "TOPLEFT", 0, -y)
		d.model:SetPoint("RIGHT", host, "RIGHT", 0, 0)
		d.model:SetHeight(tall)
		drawLook(d.model, kind, e, how, what)
		y = y + tall
	else
		d.model:Hide()
	end

	-- what it does
	local does = J.ItemUseText(e.id)
	y = d.rules:Put(does and "Effect" or "About", y, width)
	d.area:ClearAllPoints()
	d.area:SetPoint("TOPLEFT", host, "TOPLEFT", 0, -y)
	d.area:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", -20, foot)
	d.width = width - 28 -- the area is placed only now
	local trophy = hasSlot(kind, e) and J.Trophy(e)
	local only = trophy and J.OnlyInside(trophy.inside)
	setShown(d.out, trophy and (clothing or e.removed) and true or false)
	if e.removed then
		if clothing then d.Line(stateText(kind, e)) end
		if does then d.Line(does) end
		if only then d.Note(only) end
		d.source:Hide()
		d.library:Hide()
		d.use.Sync(nil)
		return
	end
	if clothing then
		if does then d.Line(does) end
		local _, _, _, _, _, _, subtype, _, loc = GetItemInfo(e.id)
		aboutClothing(d, e, loc, subtype)
		if only then d.Note(only) end
		if not e.mine then d.Note("Drag it to its slot on the shelf to collect it. Your character shows it once it is in.") end
		page.sources = page.sources or {} -- what was unfolded in them, until the page starts over
		J.SourceSection(d, J.KINDS[kind].letter, e.id, "Sources", page.sources, function () if page.picked == p then page.DrawDetail() end end)
		d.library:Hide()
		d.use.Sync(e)
		return
	end
	if does then d.Line(does) end
	if kind == "appearance" and not e.mine then d.Note("Your character shows it once it is in its slot.") end
	if hasSlot(kind, e) then d.Note(only and "In its trophy slot. " .. only or trophy and "In its trophy slot. Click it above to take it out." or J.KINDS[kind].consumable and "It counts once one is in the slot here and one was used." or "Drag it to the slot here to collect it.") end
	local home, faction = J.HomeText(catalog, e), J.HomeFaction(e)
	local link = faction and J.ReputationLink and J.ReputationLink(faction)
	if deck then deckSources(d, page, p, kind, e)
	elseif link then d.Row(link) elseif home ~= "" then d.Note(home) end

	-- the foot
	d.source:SetEntry(e)
	setShown(d.source, not deck)
	d.library.book = J.LibraryBook(e.id)
	setShown(d.library, d.library.book ~= nil)
	d.use.Sync(e)
end

-----------------------------------------
-- the page

function J.CreateCabinet(kind, panel)
	local info = J.KINDS[kind]
	local catalog, asked, page

	local function open(id)
		local p = catalog and placesOf(kind, catalog) and catalog.placeOf[id]
		if not p then return end
		local entry
		for _, e in ipairs(p.entries) do if e.id == id then entry = e end end
		-- A view that would hide it gives way; the filters do in page.ShowEntry.
		if not J.InView(entry, J.ViewFor(kind)) and not (J.Owned(kind, entry) and J.ViewFor(kind) == "C") then J.SetMasterView("E") end
		if band(entry.flags, J.ENTRY.UNOBTAINABLE) ~= 0 and not J.Owned(kind, entry) then J.SetFilterShown(kind, "unobtainable", true) end
		scan(kind, catalog, J.ViewFor(kind))
		page.scene.reveal = p
		page.ShowEntry(p)
		page.slot = entry
		page.DrawDetail()
	end

	-- What the player holds may have changed while the page was closed; each answer that changed anything draws it again (COLLECTION_OWNED).
	local function refresh()
		J.RefreshToys()
		if info.trophy then
			J.RefreshTrophies()
			J.LoadShelves(function (all) if all and page and page.picked and panel:IsVisible() then page.DrawDetail() end end) -- which of them the Library has too
		end
		J.RefreshOwners(kind)
	end

	page = J.CreateCatalogPage(panel, {
		key = kind, loading = "Loading " .. info.name:lower() .. "...", itemInfo = true,
		saved = function ()
			JournalCharDB.cabinet = JournalCharDB.cabinet or {}
			JournalCharDB.cabinet[kind] = JournalCharDB.cabinet[kind] or {}
			return JournalCharDB.cabinet[kind]
		end,
		data = {
			peek = function () return catalog end,
			load = function (_, done)
				refresh()
				J.LoadCatalog(kind, function (answer)
					catalog = answer
					done(answer)
					local id = asked
					asked = nil
					if id then open(id) end
				end)
			end,
			outdated = function () return true end,
			items = function (data) return scan(kind, data, J.ViewFor(kind)) end,
			report = function (data) J.ReportCollection(kind, J.PlaceCount(kind, data)) end,
		},
		passes = function () return passing(kind) end,
		organize = {
			orders = J.CollectionOrdersOf(kind, function () return catalog end),
			filter = function () return passing(kind) end,
			keep = function (p) return #p.slots > 0 end,
			count = function (p) return complete(p) and 1 or 0, p.need > 0 and 1 or 0 end,
		},
		search = {
			least = 1, delay = 0,
			match = function (p, text)
				if p.name:lower():find(text, 1, true) then return true end
				for _, e in ipairs(p.slots) do if (J.EntryName(kind, e) or ""):lower():find(text, 1, true) then return true end end
				return false
			end,
		},
		list = {
			width = J.SHELF_WIDTH,
			sort = function (list)
				local sort = J.CollectionSort(kind)
				local function byName(a, b)
					if a.name ~= b.name then return a.name < b.name end
					return a.id < b.id
				end
				-- By name a place stays where it is when its item goes in.
				if not sort then table.sort(list, byName) return end
				if sort == "za" then table.sort(list, function (a, b) return byName(b, a) end) return end
				J.SortByDate(list, sort, function (p) return p.have > 0 end, function (p)
					local at = 0
					for _, e in ipairs(p.slots) do if e.mine then at = math.max(at, J.AcquiredAt(kind, e) or 0) end end
					return at
				end, byName)
			end,
			head = {
				key = kind, label = info.have or "Collected", title = info.recent or "Recent " .. info.name:lower(),
				had = info.consumable and "Stored or used" or nil, tip = info.consumable and "By when it was stored or used, whichever came last." or "By when it went into its slot.",
				newest = function (n) return catalog and J.RecentEntries(kind, catalog, n) or {} end,
				icon = function (e) return J.EntryIcon(kind, e) end,
				click = function (e) Journal.ShowCollection(kind, e.id) end,
				tooltip = function (tip, e)
					tip:SetHyperlink("item:" .. e.id)
					tip:AddLine((info.have or "Collected") .. " on " .. J.FormatDate(J.AcquiredAt(kind, e)) .. ".", 1, 1, 1)
					tip:AddLine("Click to show it.", 0.6, 0.8, 1)
				end,
			},
		},
		detail = {
			model = 150,
			build = function (d, page) buildPanel(d, page, kind, panel) end,
			draw = function (d, p, _, page) drawPanel(d, p, page, kind, catalog) end,
			start = function (_, page) page.slot, page.sources = nil, nil end,
			default = function (page) return page.entries[1] end, -- there is always one to look at
		},
		scene = {
			build = function (scene, page) J.CreateShelves(scene, page, function (row) return makeCell(row, kind, page) end) end,
			mode = function () return "list" end,
			draw = function (_, page)
				setShown(page.detail.host, page.picked ~= nil)
				page.scene.Draw()
			end,
		},
	})

	local function redraw() if panel:IsVisible() and page.data then page.Draw() end end
	J.On("COLLECTION_OWNED", function (k) if k == kind then redraw() end end)
	J.On("LOCKOUTS_CHANGED", redraw)
	J.On("CACHE_RESET", function () catalog = nil end)
	-- A link and the newest five open the page on one entry.
	J.On("COLLECTION_SELECT", function (k, id)
		if k ~= kind then return end
		if page.data and catalog then open(id) else asked = id end
	end)
	return page.Open
end

-- Tofu Worldview fork: Professions' Compendium (key profcatalog; Chris, 2026-12-26; claude/cj/professions.md): one of every trade good, each the real item in a slot of its own, on a map of how materials turn into each other. Server prefix CMP (src/JournalTofuCompendium.cpp, whose header has every message); the slots are the account's.
--
-- Left: a search box, Organize, and core's sidebar, by material or by level. Right: a card per expansion (by level: per material) that folds, with a bar for each range of levels, and under it that range's map, read left to right: a slot, an arrow, and what it is made into. The small icons over an arrow are what else goes in; an arrow with nothing before it starts with something of lower levels. What nothing leads to or from stands in rows under it. A search shows the slots it finds on every page. The levels are those of the gear made from an item (SetLevels in the rules).
--
-- A slot: in color when filled; gold when it is empty and this character has one (a click puts it in, from the bags or the bank); gray when it is missing. A click on any other slot, and a right click on every slot, opens its card: who put it in, Take out, what it is made from and into, and where to get it. An item dropped anywhere on the page goes into its own slot. Put in all does it for everything the character has, after a question that names the items.

local J = Journal
local setShown = J.SetShown
local Unescape = J.Unescape

local KEY = "profcatalog"
local ALL = 0 -- the sidebar's first row: what this character could put in, from every page

-- The pages and headings by the server's numbers (src/JournalTofuCompendiumRules.h).
local PAGES = {
	{ id = 1, name = "Ore and Bars", icon = "Interface\\Icons\\INV_Ingot_02" },
	{ id = 2, name = "Stone", icon = "Interface\\Icons\\INV_Stone_06" },
	{ id = 3, name = "Herbs and Inks", icon = "Interface\\Icons\\INV_Misc_Flower_02" },
	{ id = 4, name = "Cloth", icon = "Interface\\Icons\\INV_Fabric_Linen_01" },
	{ id = 5, name = "Leather", icon = "Interface\\Icons\\INV_Misc_LeatherScrap_03" },
	{ id = 6, name = "Raw Gems", icon = "Interface\\Icons\\INV_Misc_Gem_01" },
	{ id = 7, name = "Fish", icon = "Interface\\Icons\\INV_Misc_Fish_02" },
	{ id = 8, name = "Meat", icon = "Interface\\Icons\\INV_Misc_Food_14" },
	{ id = 9, name = "Elementals", icon = "Interface\\Icons\\Spell_Fire_Fire" },
	{ id = 10, name = "Enchanting", icon = "Interface\\Icons\\Trade_Engraving" },
	{ id = 11, name = "Parts", icon = "Interface\\Icons\\INV_Gizmo_02" },
}
-- By level: a page's id is BAND and the band's number, as the server's CMPA wants it. icon: the item whose icon it has.
local BAND = 100
local BANDS = {
	{ id = 1, name = "Levels 1 to 10", icon = 2840 },
	{ id = 2, name = "Levels 11 to 20", icon = 2841 },
	{ id = 3, name = "Levels 21 to 30", icon = 3575 },
	{ id = 4, name = "Levels 31 to 40", icon = 3859 },
	{ id = 5, name = "Levels 41 to 50", icon = 3860 },
	{ id = 6, name = "Levels 51 to 60", icon = 12359 },
	{ id = 7, name = "Levels 58 to 70", icon = 23445 },
	{ id = 8, name = "Levels 68 to 80", icon = 36916 },
	{ id = 0, name = "Any Level", icon = 814 },
}
local EXPANSIONS = { "Classic", "The Burning Crusade", "Wrath of the Lich King" }
local SKILLS = { [129] = "First Aid", [164] = "Blacksmithing", [165] = "Leatherworking", [171] = "Alchemy", [185] = "Cooking", [186] = "Mining", [197] = "Tailoring", [202] = "Engineering", [333] = "Enchanting", [755] = "Jewelcrafting", [773] = "Inscription", [776] = "Runeforging" }
-- What a corpse is worked with, by skill line, and what that is called.
local CORPSE = { [393] = "Skinned from", [182] = "Picked from the corpses of", [186] = "Mined from the corpses of", [202] = "Salvaged from the remains of" }

local SLOT_W, SLOT_H, ICON = 134, 44, 30
local INSET = 10 -- from a card's side to its slots
local ARROW_W = 44
local COLUMNS = 4 -- the longest line of a row; what follows goes on in the next line
local CARD_W = 300
local GOLD, GREEN = { 1, 0.82, 0 }, { 0.3, 1, 0.3 }
local LOCK = "Interface\\LFGFrame\\UI-LFG-ICON-LOCK"

-----------------------------------------
-- data

-- What is in the Compendium, the same for everyone; kept in JournalDB.tofuCompendium until the server's stamp changes.
local D
-- The account's slots, and what this character has for the empty ones.
local S = { filled = {}, held = {}, holders = {}, count = 0, challenges = "", at = nil, holdersAt = nil }

local function parse(rows)
	local d = { list = {}, byId = {}, children = {}, madeBy = {}, into = {}, gives = {}, givenBy = {} }
	local function add(t, key, value)
		t[key] = t[key] or {}
		table.insert(t[key], value)
	end
	for _, row in ipairs(rows) do
		local f = {}
		for part in row:gmatch("[^,]+") do table.insert(f, part) end
		if f[1] == "I" then
			local e = { id = tonumber(f[2]), page = tonumber(f[3]), expansion = tonumber(f[4]), group = tonumber(f[5]), quality = tonumber(f[6]), era = tonumber(f[7]), uses = tonumber(f[8]), parent = tonumber(f[9]), set = tonumber(f[10]), low = tonumber(f[11]) or 0, high = tonumber(f[12]) or 0, band = tonumber(f[13]) or 0, name = Unescape(f[14] or f[11] or "-") }
			table.insert(d.list, e)
			d.byId[e.id] = e
		elseif f[1] == "W" then
			local w = { via = f[2], skill = tonumber(f[3]), out = tonumber(f[4]), count = tonumber(f[5]), parts = {} }
			for id, count in f[6]:gmatch("(%d+)%*(%d+)") do table.insert(w.parts, { id = tonumber(id), count = tonumber(count) }) end
			add(d.madeBy, w.out, w)
			for _, p in ipairs(w.parts) do add(d.into, p.id, w) end
		elseif f[1] == "L" then
			local l = { via = f[2], from = tonumber(f[3]), out = {} }
			for id in f[4]:gmatch("%d+") do
				table.insert(l.out, tonumber(id))
				add(d.givenBy, tonumber(id), l)
			end
			d.gives[l.from] = l
		end
	end
	-- A row goes on within a range of levels; what is for later levels starts a row of its own there, with an arrow from the item it is made from.
	for _, e in ipairs(d.list) do
		local parent = e.parent > 0 and d.byId[e.parent]
		if parent and parent.band == e.band then
			add(d.children, parent.id, e)
			e.behind = true
		elseif parent then
			e.from = parent
		end
	end
	return d
end

-- Whether an item is on a page of the sidebar: a material's, a range of levels, or all.
local function on(e, page)
	if page == ALL then return true end
	if page >= BAND then return e.band == page - BAND end
	return e.page == page
end

local function levelText(e)
	if e.low == 0 then return nil end
	return e.low == e.high and ("level " .. e.low) or ("levels " .. e.low .. " to " .. e.high)
end

local function count(page)
	local done, total = 0, 0
	for _, e in ipairs(D and D.list or {}) do
		if on(e, page) then
			total = total + 1
			if S.filled[e.id] then done = done + 1 end
		end
	end
	return done, total
end

local function report()
	if not D then return end
	local done, total = count(ALL)
	Journal.SetTabProgress(KEY, done, total, "Trade goods in their slots. The slots are the account's: a trade good counts while one is in its slot, whoever put it in.")
end

local waiters
-- Asks for the account's slots, and for the items when the server's list is another one than the one kept; done(ok). Answers of the last seconds do, unless forced.
local function refresh(done, force)
	done = done or function () end
	if waiters then
		table.insert(waiters, done)
		return
	end
	if D and S.at and not force and GetTime() - S.at < 3 then done(true) return end
	waiters = { done }
	local function finish(ok)
		local list = waiters
		waiters = nil
		if ok then
			S.at = GetTime()
			report()
			J.Fire("TOFU_COMPENDIUM")
		end
		for _, fn in ipairs(list) do fn(ok) end
	end
	J.Request("CMPL", nil, function (result)
		if not result then finish(false) return end
		S.filled, S.held = {}, {}
		local me = UnitName("player")
		for _, r in ipairs(result.rows) do
			local id = tonumber(r[2])
			if r[1] == "F" then
				local by = Unescape(tostring(r[4] or "-"))
				S.filled[id] = { by = by, mine = by == me, at = tonumber(r[5]) or 0 }
			elseif r[1] == "H" then
				S.held[id] = { count = tonumber(r[3]) or 1, bank = r[4] == "K" }
			end
		end
		S.challenges = tonumber(result.meta[2]) == 1 and Unescape(tostring(result.meta[3] or "-")) or ""
		local stamp = tostring(result.meta[4] or "")
		local kept = JournalDB.tofuCompendium
		if D and D.stamp == stamp then finish(true) return end
		if kept and kept.stamp == stamp and kept.rows and #kept.rows > 0 then
			D = parse(kept.rows)
			D.stamp = stamp
			finish(true)
			return
		end
		J.Request("CMPI", nil, function (items)
			if not items or #items.rows == 0 then finish(false) return end
			local rows = {}
			for _, r in ipairs(items.rows) do table.insert(rows, r[1]) end
			D = parse(rows)
			D.stamp = stamp
			JournalDB.tofuCompendium = { stamp = stamp, rows = rows }
			finish(true)
		end, true)
	end)
end

-- Which other character has what is missing, at most once a minute.
local function refreshHolders()
	if S.holdersAt and GetTime() - S.holdersAt < 60 then return end
	S.holdersAt = GetTime()
	J.Request("CMPH", nil, function (result)
		if not result then S.holdersAt = nil return end
		S.holders = {}
		for _, r in ipairs(result.rows) do S.holders[tonumber(r[2])] = Unescape(tostring(r[3] or "-")) end
	end)
end

-----------------------------------------
-- putting in and taking out

local function complain(text) UIErrorsFrame:AddMessage(text, 1, 0.1, 0.1) end

-- Sends a command that answers ok or an error message.
local function act(command, fields, done)
	J.Request(command, fields, function (result, err)
		local ok = result and result.meta[2] == "ok"
		local message = result and Unescape(tostring(result.meta[3] or "-")) or ""
		if ok then
			PlaySound("igBackPackCoinSelect")
		else
			complain(message ~= "" and message or ("That didn't work" .. (err and (" (" .. err .. ")") or "") .. "."))
		end
		if done then done(ok, message) end
		refresh(nil, true)
	end)
end

-- Runs fn, after a question on a challenge character, who can't take items out again.
local function asked(fn)
	if S.challenges == "" then fn() return end
	StaticPopup_Show("JOURNAL_COMPENDIUM_CHALLENGE", S.challenges, nil, fn)
end

local function putIn(id) asked(function () act("CMPP", { tostring(id) }) end) end

StaticPopupDialogs["JOURNAL_COMPENDIUM_CHALLENGE"] = {
	text = "You're on a challenge (%s). This character can't take items out of the Compendium until it finishes the challenge. Put it in anyway?",
	button1 = YES or "Yes",
	button2 = NO or "No",
	OnAccept = function (_, fn) if fn then fn() end end,
	timeout = 0,
	whileDead = 1,
	hideOnEscape = 1,
}

StaticPopupDialogs["JOURNAL_COMPENDIUM_ALL"] = {
	text = "%s",
	button1 = YES or "Yes",
	button2 = NO or "No",
	OnAccept = function (_, data)
		if not data then return end
		act("CMPA", { tostring(data.page), data.spares and "1" or "0" }, function (ok, message)
			if ok then J.Print("put " .. message .. (message == "1" and " item" or " items") .. " in the Compendium.") end
		end)
	end,
	timeout = 0,
	whileDead = 1,
	hideOnEscape = 1,
}

local function onlySpares() return JournalCharDB.compendiumSpares ~= false end

-- What Put in all would take, of a page or of all.
local function candidates(page)
	local out = {}
	for _, e in ipairs(D and D.list or {}) do
		local held = S.held[e.id]
		if held and on(e, page) and (held.count > 1 or not onlySpares()) then table.insert(out, e) end
	end
	return out
end

local function putAll(page)
	refresh(function (ok)
		local list = ok and candidates(page) or {}
		if #list == 0 then complain("You have nothing to put in.") return end
		local names = {}
		for i = 1, math.min(#list, 15) do table.insert(names, list[i].name) end
		local text = "Put one of each in the Compendium?\n\n" .. table.concat(names, ", ") .. (#list > 15 and (", and " .. (#list - 15) .. " more") or "") .. "."
		if S.challenges ~= "" then text = text .. "\n\n|cffff4040You're on a challenge (" .. S.challenges .. "): this character can't take them out until it finishes.|r" end
		StaticPopup_Show("JOURNAL_COMPENDIUM_ALL", text, nil, { page = page, spares = onlySpares() })
	end, true)
end

-- The guild bank slot the cursor's item was picked up from, or nil when it came from elsewhere.
local guildFrom
if hooksecurefunc then
	hooksecurefunc("PickupContainerItem", function () guildFrom = nil end)
	hooksecurefunc("PickupInventoryItem", function () guildFrom = nil end)
	if PickupGuildBankItem then hooksecurefunc("PickupGuildBankItem", function (tab, slot) guildFrom = { tab = tab, slot = slot } end) end
end

-- An empty slot of an ordinary bag.
local function emptySlot()
	for bag = 0, NUM_BAG_SLOTS do
		local free, kind = GetContainerNumFreeSlots(bag)
		if (free or 0) > 0 and (kind or 0) == 0 then
			for slot = 1, GetContainerNumSlots(bag) do
				if not GetContainerItemLink(bag, slot) then return bag, slot end
			end
		end
	end
	return nil
end

-- One item out of a guild bank slot into the bags (the guild's permissions and limits apply), then into its slot here.
local function fromGuildBank(id, from)
	if not (GuildBankFrame and GuildBankFrame:IsShown()) then complain("Open the guild bank first.") return end
	local bag, slot = emptySlot()
	if not bag then complain("You need a free bag slot for a moment.") return end
	local before = GetItemCount(id) or 0
	-- The bank slot is locked for a moment after the item left the cursor.
	J.After(0.4, function ()
		local _, stack = GetGuildBankItemInfo(from.tab, from.slot)
		if (stack or 0) > 1 then SplitGuildBankItem(from.tab, from.slot, 1) else PickupGuildBankItem(from.tab, from.slot) end
		PickupContainerItem(bag, slot)
		local tries = 0
		local function look()
			tries = tries + 1
			if (GetItemCount(id) or 0) > before then
				act("CMPP", { tostring(id) })
			elseif tries < 10 then
				J.After(0.5, look)
			else
				ClearCursor()
				complain("It didn't come out of the guild bank (permissions, today's limit, or full bags).")
			end
		end
		J.After(0.5, look)
	end)
end

-- Puts the cursor's item in its slot, wherever on the page it was dropped; false when there is none.
local function drop()
	local id = J.CursorItem()
	if not id then return false end
	local from = guildFrom
	ClearCursor()
	if not D or not D.byId[id] then complain("That item has no slot in the Compendium.") return true end
	if S.filled[id] then complain("Its slot already holds one.") return true end
	if from then asked(function () fromGuildBank(id, from) end) else putIn(id) end
	return true
end

-----------------------------------------
-- texts

local function itemName(id)
	local e = D.byId[id]
	return e and e.name or GetItemInfo(id) or ("item " .. id)
end

local function wayText(w)
	local parts = {}
	for _, p in ipairs(w.parts) do table.insert(parts, p.count .. " " .. itemName(p.id)) end
	return (w.via == "U" and "Combine" or w.via == "T" and "Transmute" or SKILLS[w.skill] or "Craft") .. ": " .. table.concat(parts, " + ") .. " = " .. w.count .. " " .. itemName(w.out)
end

-- The way from an item to the one behind it, the one with the fewest other parts first.
local function wayBetween(from, to)
	local best
	for _, w in ipairs(D.madeBy[to] or {}) do
		for _, p in ipairs(w.parts) do
			if p.id == from and (not best or #w.parts < #best.parts) then best = w end
		end
	end
	return best
end

local function slotTooltip(owner, e)
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	GameTooltip:SetHyperlink("item:" .. e.id)
	local filled, held = S.filled[e.id], S.held[e.id]
	GameTooltip:AddLine(" ")
	if filled then
		local when = J.FormatDate(filled.at)
		GameTooltip:AddLine("Put in by " .. filled.by .. (when and (" on " .. when) or "") .. ".", GREEN[1], GREEN[2], GREEN[3], true)
		GameTooltip:AddLine("Click for more, or to take it out.", 0.7, 0.7, 0.7, true)
	elseif held then
		GameTooltip:AddLine("Missing. You have " .. held.count .. (held.bank and ", in your bank" or "") .. ": click to put one in.", GOLD[1], GOLD[2], GOLD[3], true)
		GameTooltip:AddLine("Right-click for more.", 0.7, 0.7, 0.7, true)
	else
		GameTooltip:AddLine("Missing." .. (S.holders[e.id] and (" " .. S.holders[e.id] .. " has one.") or ""), GOLD[1], GOLD[2], GOLD[3], true)
		GameTooltip:AddLine("Click to see where to get it.", 0.7, 0.7, 0.7, true)
	end
	if levelText(e) then GameTooltip:AddLine("Used at " .. levelText(e) .. ".", 1, 1, 1, true) end
	J.AddLockLine(GameTooltip, e.era)
	GameTooltip:Show()
end

-- Every item tooltip of a trade good says whether the Compendium still needs it.
local function itemTooltip(tip)
	if not D or not tip.GetItem or (tip.GetOwner and tip:GetOwner() and tip:GetOwner().compendium) then return end
	local _, link = tip:GetItem()
	local id = link and tonumber(link:match("item:(%d+)"))
	if not id or not D.byId[id] then return end
	if S.filled[id] then
		tip:AddLine("Compendium: in its slot", GREEN[1], GREEN[2], GREEN[3])
	else
		tip:AddLine("Compendium: missing", GOLD[1], GOLD[2], GOLD[3])
	end
	local levels = levelText(D.byId[id])
	if levels then tip:AddLine("Used at " .. levels, 0.7, 0.7, 0.7) end
end
for _, tip in ipairs({ GameTooltip, ItemRefTooltip }) do
	if tip and tip.HookScript then tip:HookScript("OnTooltipSetItem", itemTooltip) end
end

-----------------------------------------
-- the page

J.RegisterViews(KEY, { E = true })
J.ProvideProgress(KEY, function (fresh) if fresh or not D then refresh() else report() end end)
-- For the tooltips, once the login's own requests are through.
J.On("READY", function () J.After(15, function () refresh() end) end)

local function build(panel)
	local page, picked, query = 1, nil, ""
	local draw, drawCard

	local body = CreateFrame("Frame", nil, panel)
	body:SetAllPoints(panel)
	local status = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	status:SetPoint("CENTER", panel, "CENTER", 0, 0)

	local left = CreateFrame("Frame", nil, body)
	left:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 0)
	left:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", 0, 0)
	left:SetWidth(J.RAIL_WIDTH)
	local search = J.CreateEditBox(left, J.RAIL_WIDTH - 112)
	search:SetPoint("TOPLEFT", left, "TOPLEFT", 10, -5)
	J.SetTooltip(search, "Search every page by name")
	local area
	local rail = J.CreateRail(left, function (id)
		page, picked, query = id, nil, ""
		JournalCharDB.compendiumPage = id
		search:SetText("")
		search:ClearFocus()
		area:ScrollToTop()
		draw()
	end, { top = 30 })
	local function byLevel() return JournalCharDB.compendiumByLevel == true end
	local organize = J.CreateDropdown(left, 96, function ()
		local items = {}
		for _, o in ipairs({ { "By material", "A page for each kind of material." }, { "By level", "Everything that is used at the same levels, of every material." } }) do
			local levels = o[1] == "By level"
			table.insert(items, { text = o[1], checked = byLevel() == levels, tooltipTitle = o[1], tooltipText = o[2],
				func = function ()
					CloseDropDownMenus()
					if byLevel() == levels then return end
					JournalCharDB.compendiumByLevel = levels
					-- On to the page of the item picked, or the first.
					page = page == ALL and ALL or levels and BAND + (picked and picked.band or 1) or picked and picked.page or 1
					JournalCharDB.compendiumPage = page
					area:ScrollToTop()
					draw()
				end })
		end
		return items
	end)
	organize:SetPoint("TOPRIGHT", left, "TOPRIGHT", 0, -3)
	organize:SetText("Organize")
	J.SetTooltip(organize, function (tip)
		tip:SetText("Organize: " .. (byLevel() and "By level" or "By material"), 1, 0.82, 0)
		tip:AddLine("An item's levels are those of the gear made from it.", 1, 1, 1, true)
	end)

	local title = body:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	title:SetPoint("TOPLEFT", left, "TOPRIGHT", 12, -8)
	local all = J.CreateButton(body, "Put in all", 150, 22)
	all:SetPoint("TOPRIGHT", body, "TOPRIGHT", -8, -5)
	all:SetScript("OnClick", function () putAll(page) end)
	J.SetTooltip(all, function (tip)
		tip:SetText(page == ALL and "Put in all, every page" or "Put in all, this page", 1, 0.82, 0)
		tip:AddLine("One of everything this page still misses and you have, from your bags and your bank, wherever you are. You see the list first.", 1, 1, 1, true)
	end, "ANCHOR_LEFT")
	local spares = J.CreateCheck(body, "Only spares")
	spares:SetPoint("RIGHT", all, "LEFT", -76, 0)
	spares:SetScript("OnClick", function (self)
		JournalCharDB.compendiumSpares = self:GetChecked() and true or false
		draw()
	end)
	J.SetTooltip(spares, "Put in all takes only what you have two of or more, bags and bank together.", "ANCHOR_LEFT")

	area = J.CreateScrollArea(body)
	area:SetPoint("TOPLEFT", left, "TOPRIGHT", 10, -34)
	area:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", -28, 6)
	local content = area.content
	area:EnableMouse(true)
	area:SetScript("OnReceiveDrag", drop)
	area:SetScript("OnMouseUp", function () drop() end)

	-- One slot, with the item's name at its right.
	local slots = J.CreatePool(function ()
		local b = CreateFrame("Button", nil, content)
		b:SetSize(SLOT_W - 4, SLOT_H - 4)
		b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		b.compendium = true
		b.back = b:CreateTexture(nil, "BACKGROUND")
		b.back:SetTexture(0, 0, 0, 0.5)
		b.back:SetSize(ICON + 2, ICON + 2)
		b.back:SetPoint("LEFT", b, "LEFT", 1, 0)
		b.icon = b:CreateTexture(nil, "ARTWORK")
		b.icon:SetSize(ICON, ICON)
		b.icon:SetPoint("LEFT", b, "LEFT", 2, 0)
		b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
		b.glow = b:CreateTexture(nil, "OVERLAY")
		b.glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
		b.glow:SetBlendMode("ADD")
		b.glow:SetSize(ICON * 1.9, ICON * 1.9)
		b.glow:SetPoint("CENTER", b.icon, "CENTER", 0, 0)
		b.lock = b:CreateTexture(nil, "OVERLAY")
		b.lock:SetTexture(LOCK)
		b.lock:SetSize(14, 14)
		b.lock:SetPoint("BOTTOMRIGHT", b.icon, "BOTTOMRIGHT", 3, -3)
		b.name = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		b.name:SetPoint("LEFT", b.icon, "RIGHT", 5, 0)
		b.name:SetSize(SLOT_W - ICON - 14, SLOT_H - 6)
		b.name:SetJustifyH("LEFT")
		b.name:SetJustifyV("MIDDLE")
		local light = b:CreateTexture(nil, "HIGHLIGHT")
		light:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
		light:SetBlendMode("ADD")
		light:SetAllPoints(b)
		b:SetScript("OnEnter", function (self) if self.entry then slotTooltip(self, self.entry) end end)
		b:SetScript("OnLeave", function () GameTooltip:Hide() end)
		b:SetScript("OnReceiveDrag", drop)
		b:SetScript("OnClick", function (self, button)
			local e = self.entry
			if not e or drop() then return end
			if IsModifiedClick() and J.HandleItemClick(e.id, e.name, e.quality) then return end
			if self.leads then -- an item of another page, at the start of a row
				rail.pick(e)
			elseif button ~= "RightButton" and S.held[e.id] and not S.filled[e.id] then
				putIn(e.id)
			else
				picked = picked ~= e and e or nil
				drawCard()
			end
		end)
		return b
	end)
	rail.pick = function (e)
		page, picked, query = byLevel() and BAND + e.band or e.page, e, ""
		local closed = JournalCharDB.compendiumClosed
		if closed and byLevel() then
			closed["page" .. e.page] = nil
		elseif closed then
			closed["expansion" .. e.expansion] = nil
			closed["expansion" .. e.expansion .. "-band" .. e.band] = nil
		end
		JournalCharDB.compendiumPage = page
		search:SetText("")
		area:ScrollToTop()
		draw()
	end

	-- A line with a point, and over it what else goes in.
	local arrows = J.CreatePool(function ()
		local f = CreateFrame("Frame", nil, content)
		f:SetSize(ARROW_W, SLOT_H - 4)
		f:EnableMouse(true)
		f.line = f:CreateTexture(nil, "ARTWORK")
		f.line:SetTexture(1, 0.82, 0, 0.6)
		f.line:SetHeight(2)
		f.line:SetPoint("LEFT", f, "LEFT", 2, 0)
		f.line:SetPoint("RIGHT", f, "RIGHT", -14, 0)
		f.point = f:CreateTexture(nil, "ARTWORK")
		f.point:SetSize(J.CARET_SIZE, J.CARET_SIZE)
		f.point:SetPoint("RIGHT", f, "RIGHT", -3, 0)
		J.SetCaret(f.point, false)
		f.parts = {}
		for i = 1, 3 do
			local t = f:CreateTexture(nil, "OVERLAY")
			t:SetSize(12, 12)
			t:SetPoint("BOTTOMLEFT", f.line, "TOPLEFT", (i - 1) * 13, 2)
			t:SetTexCoord(0.07, 0.93, 0.07, 0.93)
			f.parts[i] = t
		end
		J.SetTooltip(f, function (tip) tip:SetText(f.text or "", 1, 1, 1, 1, true) end)
		return f
	end)

	-- What is folded, by key: cards ("expansion1", "page1") and the level bars in them ("expansion1-band2", the same on every page).
	local function isOpen(key) return not (key and JournalCharDB.compendiumClosed and JournalCharDB.compendiumClosed[key]) end
	local function fold(key)
		PlaySound("igMainMenuOptionCheckBoxOn")
		local closed = JournalCharDB.compendiumClosed or {}
		JournalCharDB.compendiumClosed = closed
		closed[key] = not closed[key] or nil
		draw()
	end

	-- A card: an expansion, or by level a material, with its count; a click on its head folds it.
	local boxes = J.CreatePool(function ()
		local f = CreateFrame("Frame", nil, content)
		f:SetBackdrop({ bgFile = "Interface\\ChatFrame\\ChatFrameBackground", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", tile = true, tileSize = 16, edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
		f:SetBackdropColor(0.06, 0.05, 0.04, 0.6)
		f:SetBackdropBorderColor(0.6, 0.5, 0.2, 0.9)
		local head = CreateFrame("Button", nil, f)
		f.head = head
		head:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -4)
		head:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)
		head:SetHeight(22)
		head.caret = head:CreateTexture(nil, "ARTWORK")
		head.caret:SetSize(J.CARET_SIZE, J.CARET_SIZE)
		head.caret:SetPoint("LEFT", head, "LEFT", 5, 0)
		head.text = head:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		head.count = head:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		head.count:SetPoint("RIGHT", head, "RIGHT", -8, 0)
		local light = head:CreateTexture(nil, "HIGHLIGHT")
		light:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
		light:SetBlendMode("ADD")
		light:SetAllPoints(head)
		head:SetScript("OnReceiveDrag", drop)
		head:SetScript("OnClick", function (self)
			if drop() or not self.key then return end
			fold(self.key)
		end)
		return f
	end)

	-- A range of levels in a card: how much of it is in its slots; a click folds it.
	local bars = J.CreatePool(function ()
		local f = CreateFrame("StatusBar", nil, content)
		f:SetHeight(18)
		f:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
		f:SetStatusBarColor(0.1, 0.5, 0.1, 0.9)
		local track = f:CreateTexture(nil, "BACKGROUND")
		track:SetAllPoints(f)
		track:SetTexture(0.2, 0.165, 0.125, 1)
		f.caret = f:CreateTexture(nil, "OVERLAY")
		f.caret:SetSize(J.CARET_SIZE, J.CARET_SIZE)
		f.caret:SetPoint("LEFT", f, "LEFT", 5, 0)
		f.text = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		f.text:SetPoint("LEFT", f, "LEFT", 9 + J.CARET_SIZE, 0)
		f.click = CreateFrame("Button", nil, f)
		f.click:SetAllPoints(f)
		local light = f.click:CreateTexture(nil, "HIGHLIGHT")
		light:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
		light:SetBlendMode("ADD")
		light:SetAllPoints(f.click)
		f.click:SetScript("OnReceiveDrag", drop)
		f.click:SetScript("OnClick", function (self) if not drop() then fold(self.bar) end end)
		f.count = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		f.count:SetPoint("RIGHT", f, "RIGHT", -8, 0)
		return f
	end)

	local function filledOf(list)
		local n = 0
		for _, e in ipairs(list) do if S.filled[e.id] then n = n + 1 end end
		return n
	end

	-- Draws a card at y with what fill(y) draws in it (it returns the y under that); key: what it is remembered by when folded, nil for one that doesn't fold. Returns the y for the next one.
	local function box(key, name, list, y, fill)
		local f = boxes:Get()
		f:ClearAllPoints()
		f:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
		f:SetPoint("RIGHT", content, "RIGHT", -2, 0)
		f:SetFrameLevel(content:GetFrameLevel() + 1)
		f.head:SetFrameLevel(content:GetFrameLevel() + 3)
		local open = isOpen(key)
		f.head.key = key
		setShown(f.head.caret, key)
		J.SetCaret(f.head.caret, open)
		f.head.text:ClearAllPoints()
		f.head.text:SetPoint("LEFT", f.head, "LEFT", key and 9 + J.CARET_SIZE or 6, 0)
		f.head.text:SetText(name)
		f.head.count:SetText(key and (filledOf(list) .. " / " .. #list) or tostring(#list))
		local bottom = open and fill(y + 32) + 4 or y + 30
		f:SetHeight(bottom - y)
		return bottom + 8
	end

	-- Returns the y under the bar, and whether what is under it shows.
	local function bar(key, name, list, y)
		local f = bars:Get()
		f:ClearAllPoints()
		f:SetPoint("TOPLEFT", content, "TOPLEFT", INSET, -y)
		f:SetPoint("RIGHT", content, "RIGHT", -INSET, 0)
		f:SetFrameLevel(content:GetFrameLevel() + 2)
		f.click:SetFrameLevel(content:GetFrameLevel() + 3)
		f.click.bar = key
		J.SetCaret(f.caret, isOpen(key))
		local done = filledOf(list)
		f:SetMinMaxValues(0, #list)
		f:SetValue(done)
		f.text:SetText(name)
		f.count:SetText(done .. " / " .. #list)
		return y + 22, isOpen(key)
	end

	-- leads: the item belongs to another page and only starts a row here.
	local function slot(e, x, y, leads)
		local b = slots:Get()
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", content, "TOPLEFT", INSET + x, -y)
		b:SetFrameLevel(content:GetFrameLevel() + 3)
		b.entry, b.leads = e, leads
		local filled, held = S.filled[e.id], S.held[e.id]
		b.icon:SetTexture(J.ItemIcon(e.id))
		b.icon:SetDesaturated(not filled)
		b.icon:SetAlpha(filled and 1 or held and 0.8 or 0.4)
		setShown(b.glow, held and not filled and not leads)
		b.glow:SetVertexColor(GOLD[1], GOLD[2], GOLD[3])
		setShown(b.lock, not filled and J.StageLocked(e.era))
		b.name:SetText(e.low > 0 and (e.name .. "\n|cff9a9a9a" .. (e.low == e.high and ("Level " .. e.low) or (e.low .. " to " .. e.high)) .. "|r") or e.name)
		if filled then
			b.name:SetTextColor(J.QualityColor(e.quality))
		elseif held and not leads then
			b.name:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
		else
			b.name:SetTextColor(0.55, 0.55, 0.55)
		end
	end

	local function arrow(x, y, text, parts)
		local f = arrows:Get()
		f:ClearAllPoints()
		f:SetPoint("TOPLEFT", content, "TOPLEFT", INSET + x, -y)
		f:SetFrameLevel(content:GetFrameLevel() + 3)
		f.text = text
		for i, t in ipairs(f.parts) do
			setShown(t, parts and parts[i])
			if parts and parts[i] then t:SetTexture(J.ItemIcon(parts[i])) end
		end
	end

	-- starts: nothing stands before the arrow, so it shows what it comes from too.
	local function arrowBetween(from, to, x, y, starts)
		local w = wayBetween(from.id, to.id)
		local others = starts and { from.id } or {}
		for _, p in ipairs(w and w.parts or {}) do if p.id ~= from.id then table.insert(others, p.id) end end
		arrow(x, y, w and wayText(w) or "", others)
	end

	-- An item with everything behind it; returns the y under them.
	local function chain(e, column, x, y)
		slot(e, x, y)
		local kids = D.children[e.id]
		if not kids then return y + SLOT_H end
		if column < COLUMNS then
			for _, kid in ipairs(kids) do
				arrowBetween(e, kid, x + SLOT_W, y)
				y = chain(kid, column + 1, x + SLOT_W + ARROW_W, y)
			end
			return y
		end
		y = y + SLOT_H
		for _, kid in ipairs(kids) do
			arrowBetween(e, kid, 0, y)
			y = chain(kid, 2, ARROW_W, y)
		end
		return y
	end

	-- Items in lines of n from x on.
	local function grid(list, x, y, n)
		for i, e in ipairs(list) do slot(e, x + ((i - 1) % n) * SLOT_W, y + math.floor((i - 1) / n) * SLOT_H) end
		return y + math.ceil(#list / n) * SLOT_H
	end

	-- What starts rows here: the ones with something behind them as rows, the others together.
	local function rows(list, column, x, y, n)
		local loose = {}
		for _, e in ipairs(list) do
			if e.from and column == 1 then
				arrowBetween(e.from, e, x, y, true)
				y = chain(e, 2, x + ARROW_W, y)
			elseif D.children[e.id] then y = chain(e, column, x, y) else table.insert(loose, e) end
		end
		return grid(loose, x, y, n)
	end

	-- What milling or prospecting gives: the herbs, or the ore, and behind them their pigments or gems.
	local function yields(set, list, y)
		local from, out = {}, {}
		for _, e in ipairs(list) do table.insert(D.gives[e.id] and D.gives[e.id].via == "M" and from or out, e) end
		if #from == 0 then
			local ore = D.byId[set]
			if not ore or not D.gives[set] then return rows(out, 1, 0, y, 5) end
			slot(ore, 0, y, true)
			arrow(SLOT_W, y, "Prospecting: 5 " .. ore.name)
			return rows(out, 2, SLOT_W + ARROW_W, y, 4 - 1)
		end
		local under = grid(from, 0, y, 2)
		if #out == 0 then return under end
		arrow(2 * SLOT_W, y, "Milling: 5 of any of these herbs")
		return math.max(under, rows(out, 3, 2 * SLOT_W + ARROW_W, y, 1))
	end

	local function section(list, y, wide)
		local sets, order, rest = {}, {}, {}
		for _, e in ipairs(list) do
			if e.behind then -- its row draws it
			elseif e.set > 0 then
				if not sets[e.set] then
					sets[e.set] = {}
					table.insert(order, e.set)
				end
				table.insert(sets[e.set], e)
			else
				table.insert(rest, e)
			end
		end
		for _, set in ipairs(order) do y = yields(set, sets[set], y) + 8 end
		return rows(rest, 1, 0, y, wide)
	end

	-- card: over the right of the map
	local card = CreateFrame("Frame", nil, body)
	card:SetPoint("TOPRIGHT", body, "TOPRIGHT", -4, -32)
	card:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", -4, 4)
	card:SetWidth(CARD_W)
	card:SetFrameLevel(area:GetFrameLevel() + 12)
	card:EnableMouse(true)
	card:EnableMouseWheel(true)
	card:SetBackdrop({ bgFile = "Interface\\ChatFrame\\ChatFrameBackground", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", tile = true, tileSize = 16, edgeSize = 16, insets = { left = 4, right = 4, top = 4, bottom = 4 } })
	card:SetBackdropColor(0.05, 0.05, 0.07, 0.97)
	card:SetBackdropBorderColor(0.6, 0.5, 0.2, 1)
	card:Hide()
	local close = CreateFrame("Button", nil, card, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", card, "TOPRIGHT", 0, 0)
	close:SetScript("OnClick", function () picked = nil drawCard() end)
	local cardIcon = CreateFrame("Button", nil, card)
	cardIcon:SetSize(36, 36)
	cardIcon:SetPoint("TOPLEFT", card, "TOPLEFT", 12, -12)
	cardIcon.compendium = true
	cardIcon.icon = cardIcon:CreateTexture(nil, "ARTWORK")
	cardIcon.icon:SetAllPoints(cardIcon)
	cardIcon:SetScript("OnEnter", function (self) if picked then slotTooltip(self, picked) end end)
	cardIcon:SetScript("OnLeave", function () GameTooltip:Hide() end)
	cardIcon:SetScript("OnClick", function () if picked then J.HandleItemClick(picked.id, picked.name, picked.quality) end end)
	local cardName = card:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	cardName:SetPoint("TOPLEFT", cardIcon, "TOPRIGHT", 8, -2)
	cardName:SetWidth(CARD_W - 90)
	cardName:SetJustifyH("LEFT")
	local cardState = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	cardState:SetPoint("TOPLEFT", cardIcon, "BOTTOMLEFT", 0, -8)
	cardState:SetWidth(CARD_W - 24)
	cardState:SetHeight(28)
	cardState:SetJustifyH("LEFT")
	cardState:SetJustifyV("TOP")
	local move = J.CreateButton(card, "Put in", 120, 22)
	move:SetPoint("TOPLEFT", cardState, "BOTTOMLEFT", 0, -4)
	move:SetScript("OnClick", function ()
		if not picked then return end
		if S.filled[picked.id] then act("CMPW", { tostring(picked.id) }) else putIn(picked.id) end
	end)
	local cardArea = J.CreateScrollArea(card)
	cardArea:SetPoint("TOPLEFT", move, "BOTTOMLEFT", 0, -8)
	cardArea:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -30, 10)
	local lines = J.CreatePool(function ()
		local f = CreateFrame("Button", nil, cardArea.content)
		f.icon = f:CreateTexture(nil, "ARTWORK")
		f.icon:SetSize(16, 16)
		f.icon:SetPoint("TOPLEFT", f, "TOPLEFT", 2, -1)
		f.text = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		f.text:SetJustifyH("LEFT")
		return f
	end)
	local cardY = 0
	local LINE_W = CARD_W - 46
	local function line(text, opts)
		opts = opts or {}
		local f = lines:Get()
		f:ClearAllPoints()
		cardY = cardY + (opts.gap or 0)
		f:SetPoint("TOPLEFT", cardArea.content, "TOPLEFT", 0, -cardY)
		local x = opts.icon and 22 or opts.title and 0 or 4
		f.icon:SetTexture(opts.icon)
		setShown(f.icon, opts.icon ~= nil)
		f.text:ClearAllPoints()
		f.text:SetPoint("TOPLEFT", f, "TOPLEFT", x, -2)
		f.text:SetFontObject(opts.title and GameFontNormal or GameFontHighlightSmall)
		f.text:SetWidth(LINE_W - x)
		f.text:SetText(text)
		local h = math.max(opts.icon and 19 or 0, (f.text:GetStringHeight() or 12) + 4)
		f:SetSize(LINE_W, h)
		f:EnableMouse(opts.click ~= nil)
		f:SetScript("OnClick", opts.click)
		if opts.tip then
			J.SetTooltip(f, opts.tip, "ANCHOR_LEFT")
		else
			f:SetScript("OnEnter", nil)
			f:SetScript("OnLeave", nil)
		end
		cardY = cardY + h
	end

	-- A link to another item: its page, with its card open.
	local function link(id, text)
		local e = D.byId[id]
		line(text or itemName(id), { icon = J.ItemIcon(id), tip = "Click to open " .. itemName(id) .. ".", click = e and function ()
			J.RememberPlace(KEY)
			rail.pick(e)
		end })
	end

	local cardFor, cardShows = 0, nil
	local otherSources = {} -- item -> the CMPS rows, for the session
	drawCard = function ()
		local e = picked
		setShown(card, e)
		cardFor = cardFor + 1
		if not e then cardShows = nil return end
		local token = cardFor
		local filled, held = S.filled[e.id], S.held[e.id]
		cardIcon.icon:SetTexture(J.ItemIcon(e.id))
		cardIcon.icon:SetDesaturated(not filled)
		cardName:SetText(e.name)
		cardName:SetTextColor(J.QualityColor(e.quality))
		local state
		if filled then
			local when = J.FormatDate(filled.at)
			state = "|cff40ff40In its slot.|r Put in by " .. filled.by .. (when and (" on " .. when) or "") .. "."
			if S.challenges ~= "" then state = state .. " This character can't take it out on a challenge." end
		elseif held then
			state = "|cffffd200Missing.|r You have " .. held.count .. (held.bank and ", in your bank." or ".")
		else
			state = "|cffffd200Missing.|r" .. (S.holders[e.id] and (" " .. S.holders[e.id] .. " has one.") or "")
		end
		if levelText(e) then state = state .. " Used at " .. levelText(e) .. "." end
		if J.StageLocked(e.era) then state = state .. " |cffff4040" .. J.EraName(e.era) .. "|r" end
		cardState:SetText(state)
		move:SetText(filled and "Take out" or "Put in")
		J.SetEnabled(move, (filled and S.challenges == "") or (not filled and held ~= nil))

		local function base()
			lines:Reset()
			cardY = 0
			local made, by, into, gives = D.madeBy[e.id], D.givenBy[e.id], D.into[e.id], D.gives[e.id]
			if made or by then
				line("Made from", { title = true })
				for _, w in ipairs(made or {}) do link(w.parts[1].id, wayText(w)) end
				for _, l in ipairs(by or {}) do link(l.from, (l.via == "M" and "Milling: " or "Prospecting: ") .. itemName(l.from)) end
			end
			if into or gives or e.uses > 0 then
				line("Turns into", { title = true, gap = cardY > 0 and 8 or 0 })
				for _, w in ipairs(into or {}) do link(w.out, wayText(w)) end
				for _, id in ipairs(gives and gives.out or {}) do link(id, (gives.via == "M" and "Milling: " or "Prospecting: ") .. itemName(id)) end
				if e.uses > 0 then line((into or gives) and ("And used by " .. e.uses .. (e.uses == 1 and " recipe" or " recipes") .. " for finished goods.") or ("Used by " .. e.uses .. (e.uses == 1 and " recipe" or " recipes") .. " for finished goods.")) end
			end
			line("Where to get it", { title = true, gap = cardY > 0 and 8 or 0 })
		end
		base()
		line("Loading...")
		cardArea:SetContentHeight(cardY)
		if cardShows ~= e.id then cardArea:ScrollToTop() end
		cardShows = e.id

		local sources, extra
		local function show()
			if token ~= cardFor or not sources or not extra then return end
			base()
			local any = false
			for _, r in ipairs(extra) do
				any = true
				if r[1] == "K" then
					local kinds = tonumber(r[3]) or 0
					line((CORPSE[tonumber(r[2])] or CORPSE[393]) .. " " .. kinds .. (kinds == 1 and " kind" or " kinds") .. " of creature, level " .. (r[4] == r[5] and r[4] or (r[4] .. " to " .. r[5])) .. ", such as " .. Unescape(tostring(r[6] or "-")) .. ".", { icon = "Interface\\Icons\\INV_Misc_Pelt_Wolf_01" })
				elseif r[1] == "D" then
					local quality = tonumber(r[2]) or 2
					line("Disenchant " .. (_G["ITEM_QUALITY" .. quality .. "_DESC"] or "") .. " armor and weapons, item level " .. (r[3] == r[4] and r[3] or (r[3] .. " to " .. r[4])) .. ".", { icon = "Interface\\Icons\\INV_Enchant_Disenchant" })
				end
			end
			for _, src in ipairs(sources) do
				if src.kind ~= "C" then -- the recipes are under Made from
					any = true
					local name, detail, icon = J.DescribeSource(src)
					local text = (name or "?") .. (detail and detail ~= "" and ("\n|cffb0b0b0" .. detail .. "|r") or "")
					if src.kind == "+" or src.kind == "N" or src.kind == "R" then
						line(text, { icon = icon })
					else
						line(text, { icon = icon, tip = "Click to flag it on your map.", click = function ()
							J.Request("M", { "S", "I", tostring(e.id), tostring(src.index) }, function (result, err)
								local where = result and result[2] and Unescape(result[2])
								if where and where ~= "" then J.Print("flagged on your map: " .. where) elseif err then J.Print("no map flag for that one.") end
							end)
						end })
					end
				end
			end
			if not any then line((D.madeBy[e.id] or D.givenBy[e.id]) and "Only as above." or "No source found.") end
			cardArea:SetContentHeight(cardY)
		end
		J.LoadItemSources(e.id, function (list) sources = list or {} show() end)
		if otherSources[e.id] then
			extra = otherSources[e.id]
			show()
		else
			J.Request("CMPS", { tostring(e.id) }, function (result)
				if result then otherSources[e.id] = result.rows end
				extra = result and result.rows or {}
				show()
			end)
		end
	end

	local function railTree()
		local ready = 0
		for id in pairs(S.held) do if D.byId[id] then ready = ready + 1 end end
		local done, total = count(ALL)
		local tree = { { id = ALL, name = "Ready to Put In", icon = "Interface\\Icons\\INV_Crate_04", done = done, total = total, note = ready > 0 and tostring(ready) or nil, tip = "Every empty slot you have an item for. The bar is the whole Compendium." } }
		for _, p in ipairs(byLevel() and BANDS or PAGES) do
			local id = byLevel() and BAND + p.id or p.id
			local d, t = count(id)
			if t > 0 then table.insert(tree, { id = id, name = p.name, icon = type(p.icon) == "number" and J.ItemIcon(p.icon) or p.icon, done = d, total = t }) end
		end
		return tree
	end

	draw = function ()
		if not D then return end
		slots:Reset() arrows:Reset() boxes:Reset() bars:Reset()
		local searching = #query >= 2
		rail:Set(railTree(), not searching and page or nil)
		spares:SetChecked(onlySpares())
		local ready = #candidates(page)
		all:SetText(ready > 0 and ("Put in all (" .. ready .. ")") or "Put in all")
		J.SetEnabled(all, ready > 0)
		setShown(all, not searching)
		setShown(spares, not searching)
		local wide = area:GetWidth() or 0
		local width = wide < 2 * SLOT_W and 5 or math.floor((wide - 2 * INSET) / SLOT_W) -- before the first layout: what the window has room for
		local y = 0
		if searching or page == ALL then
			local found = 0
			for _, p in ipairs(PAGES) do
				local list = {}
				for _, e in ipairs(D.list) do
					if e.page == p.id and ((searching and e.name:lower():find(query, 1, true)) or (not searching and S.held[e.id])) then table.insert(list, e) end
				end
				if #list > 0 then
					found = found + #list
					y = box(nil, p.name, list, y, function (top) return grid(list, 0, top, width) end)
				end
			end
			title:SetText(searching and ("Found: " .. found) or "Ready to Put In")
			status:SetText(found == 0 and (searching and "Nothing by that name." or "You have nothing the Compendium still needs.") or "")
		else
			local done, total = count(page)
			for _, p in ipairs(page >= BAND and BANDS or PAGES) do if p.id == page % BAND then title:SetText(p.name .. "  |cffffffff" .. done .. " / " .. total .. "|r") end end
			status:SetText("")
			if page >= BAND then
				for _, p in ipairs(PAGES) do
					local list = {}
					for _, e in ipairs(D.list) do if e.page == p.id and on(e, page) then table.insert(list, e) end end
					if #list > 0 then y = box("page" .. p.id, p.name, list, y, function (top) return section(list, top, width) end) end
				end
			else
				for expansion, name in ipairs(EXPANSIONS) do
					local list = {}
					for _, e in ipairs(D.list) do if e.page == page and e.expansion == expansion then table.insert(list, e) end end
					if #list > 0 then
						y = box("expansion" .. expansion, name, list, y, function (top)
							for _, b in ipairs(BANDS) do
								local inBand = {}
								for _, e in ipairs(list) do if e.band == b.id then table.insert(inBand, e) end end
								if #inBand > 0 then
									local under, open = bar("expansion" .. expansion .. "-band" .. b.id, b.name, inBand, top)
									top = open and section(inBand, under, width) + 6 or under + 2
								end
							end
							return top
						end)
					end
				end
			end
		end
		area:SetContentHeight(y + 6)
		drawCard()
	end

	search:SetScript("OnTextChanged", function (self)
		local text = (self:GetText() or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
		if text == query then return end
		query, picked = text, nil
		J.Debounce("compendium-search", 0.2, function () if panel:IsVisible() then draw() end end)
	end)

	J.RegisterPlace(KEY, {
		get = function () return { page = page, item = picked and picked.id or nil, name = picked and picked.name or nil } end,
		set = function (pick)
			page = pick.page or page
			if page ~= ALL then JournalCharDB.compendiumByLevel = page >= BAND end
			picked = pick.item and D and D.byId[pick.item] or nil
			if D and panel:IsVisible() then draw() end
		end,
	})

	panel.Opened = function ()
		page = JournalCharDB.compendiumPage or page
		setShown(body, D)
		status:SetText(D and "" or "Loading the Compendium...")
		if D then draw() end
		refresh(function (ok)
			if not panel:IsVisible() then return end
			if not D then status:SetText(ok and "" or "The Compendium couldn't be loaded. Try again in a moment.") end
			if ok then refreshHolders() end
		end)
	end

	J.On("TOFU_COMPENDIUM", function ()
		if not panel:IsVisible() then return end
		setShown(body, true)
		draw()
	end)
	-- What the character has changed: ask again, but not for every item of a loot.
	J.On("BAGS", function ()
		if panel:IsVisible() and D then J.Debounce("compendium-bags", 1.5, function () if panel:IsVisible() then refresh(nil, true) end end) end
	end)
	J.On("READY", function () if panel:IsVisible() then panel.Opened() end end)
end

Journal.TofuTab(KEY, {
	enabled = true,
	icon = "Interface\\Icons\\INV_Crate_04",
	build = build,
	onShow = function (panel) if panel.Opened then panel.Opened() end end,
})

-- Tofu Worldview fork: the Try Gear page (Server tab). A paper doll that starts with what is worn. A click on a slot lists everything from the bags and the bank that fits; what is tried shows in gray on the doll, and the table beside it compares its damage, effective health, caps, and stats with those of the worn gear. The buttons at the top let the server look for the best set. Nothing here equips, moves, or binds an item: the page has no call that could.
--
-- Server side: the Try Gear part of src/JournalTofuStats.cpp (CSTI, CSTG, CSTM; the wire is at its top). The target, the abilities, and how a stat is written are the Character Stats page's (J.StatsShared in TofuStats.lua).

local J = Journal
local S = J.StatsShared
local GRAY, GREEN, RED = "ff9d9d9d", "ff40c040", "ffff6060"
local WHITE = "Interface\\Buttons\\WHITE8X8"
local BAGS, BANK = "ff7fb8ff", "ffffb35c" -- where an item is

local function color(code, text) return "|c" .. code .. text .. "|r" end
local function text(parent, font, justify)
	local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
	fs:SetJustifyH(justify or "LEFT")
	return fs
end

-- id: the server's number of the slot; the client's is one more. side: where on the doll.
local SLOTS = {
	{ id = 0, name = "Head", side = "left" }, { id = 1, name = "Neck", side = "left" }, { id = 2, name = "Shoulder", side = "left" }, { id = 14, name = "Back", side = "left" },
	{ id = 4, name = "Chest", side = "left" }, { id = 8, name = "Wrist", side = "left" }, { id = 9, name = "Hands", side = "left" },
	{ id = 5, name = "Waist", side = "right" }, { id = 6, name = "Legs", side = "right" }, { id = 7, name = "Feet", side = "right" }, { id = 10, name = "Ring 1", side = "right" },
	{ id = 11, name = "Ring 2", side = "right" }, { id = 12, name = "Trinket 1", side = "right" }, { id = 13, name = "Trinket 2", side = "right" },
	{ id = 15, name = "Main Hand", side = "bottom" }, { id = 16, name = "Off Hand", side = "bottom" }, { id = 17, name = "Ranged", side = "bottom" },
}
local MAIN, OFF = 15, 16
local BY_ID = {}
for _, s in ipairs(SLOTS) do BY_ID[s.id] = s end

local GOALS = {
	{ key = "M", name = "Melee", what = "melee damage per second", tip = "The most damage per second from white swings with both hands." },
	{ key = "R", name = "Ranged", what = "ranged damage per second", tip = "The most damage per second from white shots." },
	{ key = "A", name = "Ability", what = "the ability", tip = "The most from the ability in the slot at the right, used as often as it can be." },
	{ key = "P", name = "Physical", what = "physical effective health", tip = "The most physical damage it takes to kill you: health and armor." },
	{ key = "S", name = "Magic", what = "magic effective health", tip = "The most damage it takes to kill you from the school you resist least." },
	{ key = "B", name = "Balanced", what = "balanced effective health", tip = "The most damage it takes to kill you when half is physical and half is from the school you resist least." },
}
local WHY = {
	combat = "Not in combat or in an arena.", dead = "Not while you are dead.", later = "Not right now: finish your cast, trade, duel, or ride first, or let the charges of your trinket or weapon run out. Then change something here.", off = "Try Gear is turned off on the server right now.",
	none = "Target a player or a creature you can see, or pick another target at the top right.", unknown = "You don't know that ability any more. Pick another.", together = "Those can't be worn at the same time.", gone = "One of those items isn't where it was. The list was read again.",
}

-- items: by ID, all that could be worn. worn: slot -> ID. tried: slot -> ID, or "0" for an empty slot; only slots that differ from what is worn. locked: slot -> true. figures: the server's answer for the tried set. note: a line under the buttons. search: the goal looked for now.
local state = { items = nil, worn = {}, tried = {}, locked = {}, figures = nil, note = nil, search = nil }
local page, renderAll, loadFigures
local turn = 0 -- goes up whenever the set changes, so that an older answer doesn't count

local function on(slot)
	local id = state.tried[slot] or state.worn[slot]
	return id and id ~= "0" and state.items and state.items[id] or nil
end

-- The set as the server reads it: "=", then the slots that differ.
local LETTER = "ABCDEFGHIJKLMNOPQRS"
local function writeSet(tried)
	local out = {}
	for _, s in ipairs(SLOTS) do if tried[s.id] then table.insert(out, LETTER:sub(s.id + 1, s.id + 1) .. tried[s.id]) end end
	return "=" .. table.concat(out, ".")
end
local function readSet(set)
	local out = {}
	for slot, id in tostring(set):gmatch("([A-S])(%w+)") do out[LETTER:find(slot, 1, true) - 1] = id end
	return out
end

local function fits(item, slot) return math.floor(item.slots / 2 ^ slot) % 2 == 1 end

-- Puts an item in a slot of the doll. id nil: what is worn there. The hands and an item that was in another slot give way.
local function try(slot, id)
	local before = state.tried[slot] or state.worn[slot] or "0"
	local function set(at, value)
		if value == (state.worn[at] or "0") then value = nil end
		state.tried[at] = value
	end
	id = id or state.worn[slot] or "0"
	for _, s in ipairs(SLOTS) do
		if s.id ~= slot and id ~= "0" and (state.tried[s.id] or state.worn[s.id]) == id then
			-- They change places. With nothing to give back, that slot gets what is worn there.
			local worn = state.worn[s.id]
			set(s.id, before ~= "0" and fits(state.items[before], s.id) and before or worn and worn ~= id and worn or "0")
		end
	end
	set(slot, id)
	local main, off = on(MAIN), on(OFF)
	if main and off and main.alone then
		if slot == MAIN then set(OFF, "0") else
			local worn = state.items[state.worn[MAIN] or "0"]
			set(MAIN, worn and not worn.alone and worn ~= off and state.worn[MAIN] or "0")
		end
	end
end

local function stopSearch() state.search = nil turn = turn + 1 end

local function changed()
	stopSearch()
	state.note = nil
	loadFigures()
	renderAll()
end

-- What an item is called, in its quality's color, and its level.
local function nameOf(item)
	local name, _, quality, level = GetItemInfo(item.link)
	if not name then name, _, quality, level = GetItemInfo(item.entry) end
	if not name then J.QueryItem(item.entry) return "Loading...", 1, 0 end
	return name, quality or 1, level or 0
end
local function colored(item)
	local name, quality = nameOf(item)
	local r, g, b = J.QualityColor(quality)
	return ("|cff%02x%02x%02x%s|r"):format(r * 255, g * 255, b * 255, name)
end
local function placeOf(item)
	if item.where == "E" then return color(GRAY, "Worn") end
	return item.where == "B" and color(BAGS, "In your bags") or color(BANK, "In your bank")
end
local function placeInFull(item)
	if item.where == "E" then return "You are wearing it." end
	if item.where == "B" then return item.bag == 0 and "In your backpack." or "In your bags, bag " .. item.bag .. "." end
	return item.bag == 0 and "In your bank." or "In your bank, bank bag " .. item.bag .. "."
end

local function itemTooltip(owner, item, more)
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	GameTooltip:SetHyperlink(item.link)
	GameTooltip:AddLine(" ")
	GameTooltip:AddLine(placeInFull(item), item.where == "K" and 1 or 0.5, 0.72, item.where == "K" and 0.36 or 1)
	if item.bound == 1 then GameTooltip:AddLine("Bound to you.", 1, 1, 1)
	elseif item.bound == 2 then GameTooltip:AddLine("Not bound yet. Equipping it for real would bind it; trying it here does not.", 0.25, 1, 0.25, 1)
	else GameTooltip:AddLine("Does not bind.", 1, 1, 1) end
	if more then GameTooltip:AddLine(more, 0.6, 0.6, 0.6, 1) end
	GameTooltip:Show()
end

-----------------------------------------
-- requests

local function ability()
	local s = S.saved()
	return s.tryAbility or s.spell or s.weapon or s.ranged
end

local function goalFields()
	local target, behind, armor, resilience = S.targetFields()
	local a = ability()
	return target, behind, armor, resilience, a and tostring(a.id) or "0", a and a.mode or "D"
end

local function refused(err)
	if err == "unknown" then S.saved().tryAbility = nil end
	state.note = color(RED, WHY[err] or "The server didn't answer. Try again in a moment.")
end

local loadItems
loadFigures = function (quiet)
	if not state.items then return end
	turn = turn + 1
	local mine = turn
	J.Request("CSTG", { writeSet(state.tried), goalFields() }, function (result, err)
		if mine ~= turn then return end
		if not result then
			refused(err)
			state.figures = nil
			if err == "gone" and not quiet then loadItems() end
			if err == "together" and state.good then state.tried = readSet(writeSet(state.good)) loadFigures(true) end
		else
			state.good = readSet(writeSet(state.tried))
			state.figures = {}
			for _, r in ipairs(result.rows) do state.figures[r[1]] = { r[2], r[3] } end
		end
		renderAll()
	end)
end

loadItems = function ()
	if not J.serverReady then return end
	J.Request("CSTI", nil, function (result)
		if not result then
			state.note = color(RED, "Your items couldn't be read. Try again in a moment.")
			renderAll()
			return
		end
		local items, worn = {}, {}
		for _, r in ipairs(result.rows) do
			local id = tostring(r[1]):sub(2)
			items[id] = {
				id = id, entry = r[2], slots = r[3], where = r[4], bag = r[5], bound = r[6], alone = r[13] == 1,
				link = ("item:%d:%d:%d:%d:%d:0:%d:%s:%d"):format(r[2], r[7], r[8], r[9], r[10], r[11], tostring(r[12]), UnitLevel("player") or 80),
			}
			if r[4] == "E" then worn[r[5]] = id end
		end
		state.items = items
		state.worn = worn
		for slot, id in pairs(state.tried) do
			if id ~= "0" and not items[id] or id == (worn[slot] or "0") then state.tried[slot] = nil end
		end
		stopSearch()
		loadFigures(true)
		renderAll()
	end)
end

-- Lets the server look for the best set: it does a little with each request, and gives back how far it got. Slots that are not locked start from what is worn, so the same button always finds the same set.
local MOST_ASKED = 150
local function findBest(goal)
	if not state.items then return end
	stopSearch()
	local mine, asked = turn, 0
	state.search, state.note = goal, nil
	local start, mask = {}, 0
	for _, s in ipairs(SLOTS) do
		if state.locked[s.id] then
			mask = mask + 2 ^ s.id
			start[s.id] = state.tried[s.id]
		end
	end
	-- The off hand may have been emptied for a weapon that is not kept, and the other way around.
	if start[MAIN] and state.locked[MAIN] and on(MAIN) and on(MAIN).alone then start[OFF] = state.worn[OFF] and "0" or nil end
	if state.locked[OFF] and on(OFF) and not state.locked[MAIN] then
		local worn = state.items[state.worn[MAIN] or ""]
		if worn and (worn.alone or worn == on(OFF)) then start[MAIN] = "0" end
	end
	local function ask(set, at, idle)
		asked = asked + 1
		J.Request("CSTM", { goal.key, S.saved().keepCaps == false and "0" or "1", ("%d"):format(mask), tostring(at), tostring(idle), set, goalFields() }, function (result, err)
			if mine ~= turn then return end
			if not result then
				state.search = nil
				refused(err)
				renderAll()
				return
			end
			local r = {}
			for _, row in ipairs(result.rows) do r[row[1]] = row[2] end
			state.tried = readSet(r.set)
			if r.more == 1 and asked < MOST_ASKED then
				renderAll()
				ask(tostring(r.set), r.at, r.idle)
				return
			end
			state.search = nil
			local n = 0
			for _ in pairs(state.tried) do n = n + 1 end
			state.note = n == 0 and "What you wear is the best found for " .. goal.what .. "." or "Best found for " .. goal.what .. "."
			loadFigures()
			renderAll()
		end)
	end
	ask(writeSet(start), 0, 0)
	renderAll()
end

-----------------------------------------
-- the list that opens at a slot: items, or abilities

local picker
local function openPicker(owner, title, rows)
	if picker and picker:IsShown() and picker.owner == owner then picker:Hide() return end
	if not picker then
		picker = CreateFrame("Frame", "JournalTryGearPicker", UIParent)
		picker:SetFrameStrata("DIALOG")
		picker:SetSize(400, 340)
		picker:SetClampedToScreen(true)
		picker:EnableMouse(true)
		picker:SetBackdrop({ bgFile = WHITE, edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
		picker:SetBackdropColor(0.04, 0.04, 0.04, 0.98)
		picker:SetBackdropBorderColor(0.75, 0.62, 0.35, 1)
		picker.title = text(picker, "GameFontNormal")
		picker.title:SetPoint("TOPLEFT", picker, "TOPLEFT", 12, -10)
		picker.empty = text(picker, "GameFontDisable", "CENTER")
		picker.empty:SetPoint("CENTER", picker, "CENTER", 0, 0)
		picker.empty:SetWidth(320)
		picker.area = J.CreateScrollArea(picker)
		picker.area:SetPoint("TOPLEFT", picker, "TOPLEFT", 8, -30)
		picker.area:SetPoint("BOTTOMRIGHT", picker, "BOTTOMRIGHT", -28, 8)
		picker.rows = J.CreatePool(function ()
			local b = CreateFrame("Button", nil, picker.area.content)
			b:SetSize(356, 24)
			b.icon = b:CreateTexture(nil, "ARTWORK")
			b.icon:SetSize(20, 20)
			b.icon:SetPoint("LEFT", b, "LEFT", 2, 0)
			b.lock = J.CreateLock(b, 12)
			b.lock:SetPoint("LEFT", b, "LEFT", 26, 0)
			b.boe = text(b)
			b.boe:SetPoint("LEFT", b, "LEFT", 25, 0)
			b.boe:SetText(color(GREEN, "BoE"))
			b.name = text(b)
			b.name:SetPoint("LEFT", b, "LEFT", 50, 0)
			b.name:SetHeight(12)
			b.side = text(b, nil, "RIGHT")
			b.side:SetPoint("RIGHT", b, "RIGHT", -4, 0)
			b.name:SetPoint("RIGHT", b.side, "LEFT", -6, 0)
			b.on, b.pickRow = J.CreateSelected(b), true
			b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
			b:SetScript("OnLeave", function () GameTooltip:Hide() end)
			return b
		end)
		table.insert(UISpecialFrames, "JournalTryGearPicker")
	end
	picker.owner = owner
	picker:ClearAllPoints()
	picker:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, -4)
	picker:Show()
	picker.title:SetText(title)
	picker.fill = function ()
		picker.rows:Reset()
		local list, empty = rows()
		for i, r in ipairs(list) do
			local b = picker.rows:Get()
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", picker.area.content, "TOPLEFT", 0, -(i - 1) * 24)
			b.icon:SetTexture(r.icon)
			b.name:SetText(r.name)
			b.side:SetText(r.side or "")
			J.SetShown(b.lock, r.bound == 1)
			J.SetShown(b.boe, r.bound == 2)
			J.SetShown(b.on, r.on and true or false)
			b:SetScript("OnEnter", function (self) r.tip(self) end)
			b:SetScript("OnClick", function ()
				PlaySound("igMainMenuOptionCheckBoxOn")
				picker:Hide()
				r.pick()
			end)
		end
		picker.empty:SetText(#list == 0 and empty or "")
		picker.area:SetContentHeight(#list * 24 + 4)
	end
	picker.fill()
	picker.area:ScrollToTop()
end

local function pickItem(owner, slot)
	openPicker(owner, slot.name, function ()
		local list, now = {}, on(slot.id)
		for id, item in pairs(state.items or {}) do
			if fits(item, slot.id) then
				local _, _, level = nameOf(item)
				local worn = state.worn[slot.id] == id
				table.insert(list, {
					icon = GetItemIcon(item.entry), name = colored(item), side = color(GRAY, "iLvl " .. level .. "   ") .. (item.where == "E" and not worn and color(GRAY, "Worn, other slot") or placeOf(item)), bound = item.bound, on = now == item, level = level, worn = worn, id = id,
					tip = function (b) itemTooltip(b, item) end,
					pick = function () try(slot.id, id) changed() end,
				})
			end
		end
		table.sort(list, function (a, b)
			if a.worn ~= b.worn then return a.worn end
			if a.level ~= b.level then return a.level > b.level end
			return a.id < b.id
		end)
		return list, "Nothing in your bags or your bank fits here."
	end)
end

local function pickAbility(owner, done)
	if not S.abilities() then S.loadAbilities() end
	openPicker(owner, "Ability", function ()
		local list, all, now = {}, S.abilities(), ability()
		for _, card in ipairs({ "weapon", "ranged", "spell" }) do
			for _, a in ipairs(all and all[card] or {}) do
				if a.mode ~= "U" then
					table.insert(list, {
						icon = a.icon, name = a.name, side = color(GRAY, a.mode == "H" and "Healing" or "Damage"), on = now and now.id == a.id and now.mode == a.mode,
						tip = function (b) GameTooltip:SetOwner(b, "ANCHOR_RIGHT") GameTooltip:SetHyperlink("spell:" .. a.id) GameTooltip:Show() end,
						pick = function ()
							S.saved().tryAbility = { id = a.id, mode = a.mode }
							changed()
							if done then done() end
						end,
					})
				end
			end
		end
		return list, all and "You know no ability that can be worked out." or "Loading..."
	end)
end

-----------------------------------------
-- the doll

local SIZE, MARGIN = 37, 10
local function createSlot(body, slot)
	local b = CreateFrame("Button", nil, body)
	b:SetSize(SIZE, SIZE)
	b.slot = slot
	b.under = b:CreateTexture(nil, "BACKGROUND")
	b.under:SetAllPoints(b)
	b.icon = b:CreateTexture(nil, "BORDER")
	b.icon:SetAllPoints(b)
	b.icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
	b.edge = b:CreateTexture(nil, "OVERLAY")
	b.edge:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
	b.edge:SetBlendMode("ADD")
	b.edge:SetSize(SIZE * 1.8, SIZE * 1.8)
	b.edge:SetPoint("CENTER", b, "CENTER", 0, 0)
	b.lock = J.CreateLock(b, 14)
	b.lock:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 1, -1)
	b.boe = text(b, "NumberFontNormalSmall", "RIGHT")
	b.boe:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 1)
	b.boe:SetText(color(GREEN, "BoE"))
	b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	local justify = slot.side == "right" and "RIGHT" or "LEFT"
	b.name, b.place = text(b, nil, justify), text(b, nil, justify)
	b.name:SetSize(150, 12)
	b.place:SetSize(150, 12)
	b.keep = J.CreateCheck(b)
	b.keep:SetSize(20, 20)
	if slot.side == "right" then
		b.keep:SetPoint("LEFT", b, "RIGHT", 2, 0)
		b.name:SetPoint("TOPRIGHT", b, "TOPLEFT", -8, -5)
		b.place:SetPoint("TOPRIGHT", b.name, "BOTTOMRIGHT", 0, -3)
	else
		b.keep:SetPoint("RIGHT", b, "LEFT", -2, 0)
		b.name:SetPoint("TOPLEFT", b, "TOPRIGHT", 8, -5)
		b.place:SetPoint("TOPLEFT", b.name, "BOTTOMLEFT", 0, -3)
	end
	J.SetTooltip(b.keep, function (tooltip)
		tooltip:SetText("Lock " .. slot.name, 1, 0.82, 0)
		tooltip:AddLine("The Best buttons never change a locked slot.", 1, 1, 1, 1)
	end)
	b.keep:SetScript("OnClick", function (self)
		PlaySound(self:GetChecked() and "igMainMenuOptionCheckBoxOn" or "igMainMenuOptionCheckBoxOff")
		state.locked[slot.id] = self:GetChecked() and true or nil
	end)
	b:SetScript("OnClick", function (self, button)
		if not state.items then return end
		local item = on(slot.id)
		if item and button ~= "RightButton" and IsModifiedClick("CHATLINK") then
			local _, link = GetItemInfo(item.link)
			if link and not ChatEdit_InsertLink(link) then ChatFrame_OpenChat(link) end
			return
		end
		PlaySound("igMainMenuOptionCheckBoxOn")
		GameTooltip:Hide()
		if button == "RightButton" then
			if picker then picker:Hide() end
			if state.tried[slot.id] then try(slot.id, nil) changed() end
		else
			pickItem(self, slot)
		end
	end)
	b:SetScript("OnEnter", function (self)
		local item = on(slot.id)
		local how = state.tried[slot.id] and "Click to try another. Right-click for what you wear." or "Click to try another."
		if item then itemTooltip(self, item, how) return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(slot.name, 1, 0.82, 0)
		GameTooltip:AddLine(how, 1, 1, 1, 1)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function () GameTooltip:Hide() end)
	return b
end

local EMPTY = { [0] = "Head", [1] = "Neck", [2] = "Shoulder", [4] = "Chest", [5] = "Waist", [6] = "Legs", [7] = "Feet", [8] = "Wrists", [9] = "Hands", [10] = "Finger", [11] = "Finger", [12] = "Trinket", [13] = "Trinket", [14] = "Chest", [15] = "MainHand", [16] = "SecondaryHand", [17] = "Ranged" }
local function drawSlot(b)
	local slot, item = b.slot, on(b.slot.id)
	local tried = state.tried[slot.id] ~= nil
	b.under:SetTexture("Interface\\PaperDoll\\UI-PaperDoll-Slot-" .. EMPTY[slot.id])
	b.icon:SetTexture(item and GetItemIcon(item.entry) or nil)
	b.icon:SetDesaturated(tried)
	b.keep:SetChecked(state.locked[slot.id] and true or false)
	J.SetShown(b.lock, item ~= nil and item.bound == 1)
	J.SetShown(b.boe, item ~= nil and item.bound == 2)
	J.SetShown(b.edge, item ~= nil and not tried)
	if item then
		local _, quality = nameOf(item)
		b.edge:SetVertexColor(J.QualityColor(quality))
	end
	b.name:SetText(item and colored(item) or color(GRAY, slot.name))
	b.place:SetText(item and (item.where == "E" and tried and color(GRAY, "Worn, other slot") or placeOf(item)) or color(GRAY, tried and "Left empty" or "Empty"))
end

-----------------------------------------
-- the table: worn, tried, and the change

local function lines()
	local f, out = state.figures, {}
	local function head(name) table.insert(out, { head = name }) end
	-- better: 1 when more is better, -1 when less is, 0 when neither.
	local function row(name, was, is, show, better, tip)
		local diff = is - was
		local flat = math.abs(diff) < 0.005
		local change = flat and color(GRAY, "-") or color(better == 0 and "ffffffff" or diff * better > 0 and GREEN or RED, (diff > 0 and "+" or "-") .. show(math.abs(diff)))
		table.insert(out, { name = name, was = show(was), is = show(is), change = change, tip = tip })
	end
	local function goal(key, name, tip, show)
		local g = f["g_" .. key]
		if g and (g[1] > 0 or g[2] > 0) then row(name, g[1], g[2], show or S.num, 1, tip) end
	end
	head("Damage per Second")
	goal("M", "Melee", "White swings of both hands together, against the target at the top right.")
	if f.g_oh and (f.g_oh[1] > 0 or f.g_oh[2] > 0) then
		goal("mh", "   Main Hand")
		goal("oh", "   Off Hand")
	end
	goal("R", "Ranged", "White shots.")
	local a = ability()
	local spell = a and GetSpellInfo(a.id)
	if spell then
		goal("A", spell, "Used as often as it can be, on one target.")
		goal("U", "   One use", "What one use does on average. Misses and crits counted.")
	end
	head("Effective Health")
	goal("P", "Physical", "How much physical damage it takes to kill you.")
	goal("S", "Magic", "How much damage it takes to kill you from the school you resist least.")
	goal("B", "Balanced", "How much it takes when half is physical and half is from the school you resist least.")
	goal("avoid", "Attacks Avoided", "Misses, dodges, and parries from the front. Not counted in effective health.", S.pct)
	local caps = {}
	for key, c in pairs(S.caps) do
		local v = f["c_" .. c[1]]
		if v then table.insert(caps, { name = S.stat(key).name, v = v }) end
	end
	if #caps > 0 then
		table.sort(caps, function (x, y) return x.name < y.name end)
		head("Caps")
		for _, c in ipairs(caps) do
			local function show(v) return v <= 0 and "Reached" or S.num(v) .. " short" end
			table.insert(out, { name = c.name, was = show(c.v[1]), is = show(c.v[2]), change = c.v[2] <= 0 and color(GREEN, "Reached") or color(RED, "Lost"), tip = "Short: the rating that is missing." })
		end
	end
	local stats = {}
	for _, g in ipairs(J.StatsList) do
		for _, r in ipairs(g.rows) do
			local v = f["s_" .. r.key]
			if v and r.kind ~= "range" and r.kind ~= "speed" and r.kind ~= "yes" then table.insert(stats, { r = r, v = v }) end
		end
	end
	if #stats > 0 then head("Stats") end
	for _, s in ipairs(stats) do
		local key = s.r.key
		local better = (s.r.kind == "sec" or key == "size" or key == "reach" or key:find("^threat")) and 0 or (key:find("^taken") or key:find("^critTaken") or key:find("^dur") or key == "costPct" or key == "slow" or key == "enemyDodge") and -1 or 1
		row(s.r.name, s.v[1], s.v[2], function (value) return (S.show(s.r, value):gsub("^%+", "")) end, better, s.r.tip)
	end
	return out
end

-----------------------------------------
-- the page

local function build(p)
	page = p
	local shell = J.CreatePageBody(p)
	local body = shell.body

	local count = text(body, "GameFontHighlight")
	count:SetPoint("TOPLEFT", body, "TOPLEFT", 10, -9)
	local back = J.CreateButton(body, "Back to Worn", 110)
	back:SetPoint("LEFT", count, "RIGHT", 12, 0)
	J.SetTooltip(back, "Puts everything you wear back in its slot on this page.")
	back:SetScript("OnClick", function ()
		PlaySound("igMainMenuOptionCheckBoxOn")
		state.tried = {}
		changed()
	end)
	local against = J.CreateDropdown(body, 240, function () return S.targetMenu(changed) end)
	against:SetPoint("TOPRIGHT", body, "TOPRIGHT", -4, -4)

	-- The Best buttons.
	local label = text(body, "GameFontNormal")
	label:SetPoint("TOPLEFT", body, "TOPLEFT", 10, -41)
	label:SetText("Find the Best")
	local last, buttons = label, {}
	local pick
	for i, g in ipairs(GOALS) do
		local b = J.CreateButton(body, g.name, 84)
		b:SetPoint("LEFT", last, "RIGHT", i == 1 and 10 or (last == pick and 12 or 4), 0)
		J.SetTooltip(b, function (tooltip)
			tooltip:SetText("Best: " .. g.name, 1, 0.82, 0)
			tooltip:AddLine(g.tip, 1, 1, 1, 1)
			tooltip:AddLine("Looks through your worn gear, your bags, and your bank, and shows the best set it finds. It changes one slot at a time, and weapons, rings, and trinkets in twos, so a rare combination can be missed. Effects that only go off sometimes are not counted. Nothing is equipped.", 0.7, 0.7, 0.7, 1)
		end)
		b:SetScript("OnClick", function ()
			PlaySound("igMainMenuOptionCheckBoxOn")
			if picker then picker:Hide() end
			if g.key == "A" and not ability() then pickAbility(pick, function () findBest(g) end) return end
			findBest(g)
		end)
		buttons[i], last = b, b
		if g.key == "A" then
			pick = CreateFrame("Button", nil, body)
			pick:SetSize(22, 22)
			pick:SetPoint("LEFT", b, "RIGHT", 4, 0)
			pick.icon = pick:CreateTexture(nil, "ARTWORK")
			pick.icon:SetAllPoints(pick)
			pick:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
			J.SetTooltip(pick, function (tooltip)
				local a = ability()
				if a then tooltip:SetHyperlink("spell:" .. a.id) else tooltip:SetText("Ability", 1, 0.82, 0) end
				tooltip:AddLine("Click to pick the ability to compare.", 0.25, 1, 0.25, 1)
			end)
			pick:SetScript("OnClick", function (self) pickAbility(self) end)
			last = pick
		end
	end
	local keep = J.CreateCheck(body, "Keep My Caps")
	keep:SetPoint("LEFT", last, "RIGHT", 10, 0)
	keep:SetScript("OnClick", function (self)
		PlaySound(self:GetChecked() and "igMainMenuOptionCheckBoxOn" or "igMainMenuOptionCheckBoxOff")
		S.saved().keepCaps = self:GetChecked() and true or false
	end)
	J.SetTooltip(keep, function (tooltip)
		tooltip:SetText("Keep My Caps", 1, 0.82, 0)
		tooltip:AddLine("A cap that your worn gear reaches against this target stays reached in the set that is found: hit, expertise, armor penetration, and defense.", 1, 1, 1, 1)
	end)
	local note = text(body, "GameFontHighlightSmall")
	note:SetPoint("TOPLEFT", body, "TOPLEFT", 10, -64)
	note:SetHeight(12)

	local slots = {}
	for i, slot in ipairs(SLOTS) do slots[i] = createSlot(body, slot) end

	-- The table between the two sides of the doll.
	local card = J.CreateInset(body)
	local titles = {}
	for i, name in ipairs({ "Worn", "Tried", "Change" }) do
		titles[i] = text(card, "GameFontNormalSmall", "RIGHT")
		titles[i]:SetText(name)
	end
	local area = J.CreateScrollArea(card)
	area:SetPoint("TOPLEFT", card, "TOPLEFT", 6, -24)
	area:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -28, 6)
	local rows = J.CreatePool(function ()
		local f = CreateFrame("Frame", nil, area.content)
		f:SetHeight(17)
		f:EnableMouse(true)
		f.name = text(f)
		f.name:SetPoint("LEFT", f, "LEFT", 6, 0)
		f.cells = { text(f, nil, "RIGHT"), text(f, nil, "RIGHT"), text(f, nil, "RIGHT") }
		f:SetScript("OnEnter", function (self)
			if not self.tip then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(self.title, 1, 0.82, 0)
			GameTooltip:AddLine(self.tip, 1, 1, 1, 1)
			GameTooltip:Show()
		end)
		f:SetScript("OnLeave", function () GameTooltip:Hide() end)
		return f
	end)

	local function layout()
		local width, height = body:GetWidth() or 0, body:GetHeight() or 0
		if width < 100 then width = 1180 end
		if height < 100 then height = 540 end
		local top, bottom = 84, 52
		local step = math.min(54, (height - top - bottom) / 7)
		local at = { left = 0, right = 0, bottom = 0 }
		for _, b in ipairs(slots) do
			local side = b.slot.side
			local n = at[side]
			at[side] = n + 1
			b:ClearAllPoints()
			if side == "left" then b:SetPoint("TOPLEFT", body, "TOPLEFT", MARGIN + 22, -(top + n * step))
			elseif side == "right" then b:SetPoint("TOPRIGHT", body, "TOPRIGHT", -(MARGIN + 22), -(top + n * step))
			else b:SetPoint("BOTTOMLEFT", body, "BOTTOM", (n - 1.5) * 224 + 24, 8) end
		end
		local side = MARGIN + 22 + SIZE + 8 + 150 + 10
		card:ClearAllPoints()
		card:SetPoint("TOPLEFT", body, "TOPLEFT", side, -top)
		card:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", -side, bottom)
		note:SetWidth(width - 20)
		return width - 2 * side - 38
	end

	local function drawTable(width)
		rows:Reset()
		local edges = { width * 0.62, width * 0.8, width - 4 }
		for i, t in ipairs(titles) do
			t:ClearAllPoints()
			t:SetPoint("TOPRIGHT", card, "TOPLEFT", 6 + edges[i], -8)
		end
		local y = 0
		for _, line in ipairs(state.figures and lines() or {}) do
			local f = rows:Get()
			if line.head and y > 0 then y = y + 6 end
			f:ClearAllPoints()
			f:SetPoint("TOPLEFT", area.content, "TOPLEFT", 0, -y)
			f:SetWidth(width)
			f.name:SetText(line.head and "|cffffd100" .. line.head .. "|r" or line.name)
			f.name:SetWidth(line.head and width - 10 or width * 0.44)
			f.name:SetHeight(12)
			f.title, f.tip = line.name, line.tip
			for i, key in ipairs({ "was", "is", "change" }) do
				f.cells[i]:ClearAllPoints()
				f.cells[i]:SetPoint("RIGHT", f, "LEFT", edges[i], 0)
				f.cells[i]:SetText(line[key] or "")
			end
			y = y + 17
		end
		area:SetContentHeight(y + 4)
	end

	renderAll = function ()
		if not p:IsVisible() then return end
		if not shell.Ready() then return end
		if not state.items then
			if state.note then shell.Say(state.note) else shell.Wait() end
			return
		end
		shell.Show()
		local n, loose = 0, 0
		for slot, id in pairs(state.tried) do
			if id ~= "0" then
				n = n + 1
				if state.items[id] and state.items[id].bound == 2 then loose = loose + 1 end
			end
		end
		count:SetText(n == 0 and "Your worn gear" or n .. (n == 1 and " item tried" or " items tried") .. (loose > 0 and ", " .. color(GREEN, loose .. " not bound yet") or ""))
		J.SetEnabled(back, next(state.tried) ~= nil)
		against:SetText(S.targetText())
		keep:SetChecked(S.saved().keepCaps ~= false)
		local a = ability()
		local _, _, icon = GetSpellInfo(a and a.id or 0)
		pick.icon:SetTexture(a and icon or "Interface\\Buttons\\UI-Quickslot2")
		for _, b in ipairs(buttons) do J.SetEnabled(b, state.search == nil) end
		local ammo = state.figures and state.figures.ammo
		note:SetText(state.search and "Looking for the best " .. state.search.what .. "..." or state.note or ammo and ammo[1] == 0 and "You have no ammunition for this weapon in your bags, so its damage is counted without any." or "Click a slot to try something from your bags or your bank. Tried items are gray. Nothing is equipped.")
		local width = layout()
		for _, b in ipairs(slots) do drawSlot(b) end
		drawTable(width)
		if picker and picker:IsShown() then picker.fill() end
	end

	-- Working out tried gear makes the client hear of the passive effects of items again, so buffs and gear only count when they really differ.
	local seen = {}
	local function same(kind)
		local now = {}
		if kind == "gear" then
			for i = 1, 18 do now[i] = GetInventoryItemLink("player", i) or "-" end
		else
			for _, filter in ipairs({ "HELPFUL", "HARMFUL" }) do
				for i = 1, 40 do
					local name, _, _, count = UnitAura("player", i, filter)
					if not name then break end
					table.insert(now, name .. (count or 0))
				end
			end
			table.sort(now)
		end
		now = table.concat(now, ";")
		if seen[kind] == now then return true end
		seen[kind] = now
	end

	p.Open = function ()
		state.tried, state.locked, state.figures, state.good, state.note = {}, {}, nil, nil, nil
		same("gear")
		same("auras")
		loadItems()
		if J.serverReady and not S.abilities() then S.loadAbilities() end
		renderAll()
	end
	J.On("ITEM_INFO", function () if p:IsVisible() then J.Debounce("tofu-trygear-items", 0.3, renderAll) end end)
	J.On("STATS_ABILITIES", function () if p:IsVisible() then renderAll() end end)

	-- The bags, the bank, the worn gear, and what the numbers rest on. A buff that comes or goes changes both columns.
	local watch = CreateFrame("Frame", nil, p)
	for _, event in ipairs({ "BAG_UPDATE", "PLAYERBANKSLOTS_CHANGED", "UNIT_INVENTORY_CHANGED", "UNIT_AURA", "PLAYER_REGEN_ENABLED", "PLAYER_TALENT_UPDATE", "ACTIVE_TALENT_GROUP_CHANGED", "UPDATE_SHAPESHIFT_FORM", "PLAYER_LEVEL_UP", "SPELLS_CHANGED", "PLAYER_TARGET_CHANGED" }) do watch:RegisterEvent(event) end
	watch:SetScript("OnEvent", function (_, event, unit)
		if event == "SPELLS_CHANGED" or event == "PLAYER_TALENT_UPDATE" or event == "ACTIVE_TALENT_GROUP_CHANGED" then S.forgetAbilities() end
		if not p:IsVisible() or not J.serverReady then return end
		if event:find("^UNIT_") and (unit ~= "player" or same(event == "UNIT_AURA" and "auras" or "gear")) then return end
		if event == "PLAYER_TARGET_CHANGED" and S.saved().target ~= "T" then return end
		if event ~= "PLAYER_REGEN_ENABLED" and InCombatLockdown() then return end
		if event == "BAG_UPDATE" or event == "PLAYERBANKSLOTS_CHANGED" or event == "UNIT_INVENTORY_CHANGED" then
			J.Debounce("tofu-trygear-bags", 0.7, function () if p:IsVisible() then loadItems() end end)
		else
			J.Debounce("tofu-trygear-numbers", 0.7, function ()
				if not p:IsVisible() or state.search then return end
				if not S.abilities() then S.loadAbilities() end
				state.note = nil
				loadFigures()
			end)
		end
	end)
	J.TryGear = { state = state, find = findBest, goals = GOALS, slots = slots, writeSet = writeSet, readSet = readSet } -- tools/try_gear_test.lua
end

Journal.TofuTab("trygear", {
	enabled = true,
	icon = "Interface\\Icons\\INV_Chest_Plate04",
	build = build,
	onShow = function (p) if p.Open then p.Open() end end,
	onHide = function ()
		stopSearch()
		if picker then picker:Hide() end
	end,
})

-- Tofu Worldview fork: the Try Gear page (Character tab), a dressing room. The character stands between its slots in what is tried, starting with what is worn; at the right, what that comes to for the goal picked at the top. Find Best lets the server look for the best set for the goal in the worn gear, the bags, and the bank. A click on a slot lists everything that fits it there, the best first, with what each would change. Tried items are gray in the slots. Nothing here equips, moves, or binds an item: the page has no call that could.
--
-- Server side: the Try Gear part of src/JournalTofuStats.cpp (CSTI, CSTG, CSTO, CSTM; the wire is at its top). The target, the abilities, and how a stat is written are the Character Stats page's (J.StatsShared in TofuStats.lua).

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

-- unit: what the number is. A's name is the ability's.
local GOALS = {
	{ key = "M", name = "Melee Damage", what = "melee damage per second", unit = "damage per second", tip = "White swings with both hands." },
	{ key = "R", name = "Ranged Damage", what = "ranged damage per second", unit = "damage per second", tip = "White shots." },
	{ key = "A", name = "An Ability", what = "the ability", unit = "per second", tip = "One ability of your own, used as often as it can be." },
	{ key = "P", name = "Physical Survival", what = "physical survival", unit = "physical damage to kill you", tip = "Health and armor." },
	{ key = "S", name = "Magic Survival", what = "magic survival", unit = "magic damage to kill you", tip = "Health and resistance, against the school you resist least." },
	{ key = "B", name = "Balanced Survival", what = "balanced survival", unit = "mixed damage to kill you", tip = "Half physical damage, half from the school you resist least." },
}
local GOAL_OF = {}
for _, g in ipairs(GOALS) do GOAL_OF[g.key] = g end
local WHY = {
	timeout = "The server took too long to answer. Try again in a moment.", busy = "The server is busy. Try again in a moment.", bad = "This page and the server don't match. Start WoW through the launcher.",
	combat = "Not in combat or in an arena.", dead = "Not while you are dead.", later = "Not right now: finish your cast, trade, duel, or ride first, or let the charges of your trinket or weapon run out. Then change something here.", off = "Try Gear is turned off on the server right now.",
	none = "Target a player or a creature you can see, or pick another target at the top right.", unknown = "You don't know that ability any more. Pick another.", together = "Those can't be worn at the same time.", gone = "One of those items isn't where it was. The list was read again.",
}

-- open: the slot whose items the panel lists. ranks: for that slot, what the goal comes to with each item. failed: the last request was refused.
-- items: by ID, all that could be worn. worn: slot -> ID. tried: slot -> ID, or "0" for an empty slot; only slots that differ from what is worn. locked: slot -> true. figures: the server's answer for the tried set. note: a line under the buttons. search: the goal looked for now.
local state = { items = nil, worn = {}, tried = {}, locked = {}, figures = nil, note = nil, search = nil, open = nil, ranks = nil, failed = nil }
local renderAll, loadFigures, loadRanks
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
	loadRanks()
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

local function goal()
	return GOAL_OF[S.saved().tryGoal] or GOALS[1]
end
local function goalName(g)
	local a = g.key == "A" and ability()
	return a and GetSpellInfo(a.id) or g.name
end

local function refused(err)
	state.failed = true
	if err == "unknown" then S.saved().tryAbility = nil end
	state.note = color(RED, WHY[err] or "The server refused (" .. tostring(err) .. "). Try again in a moment.")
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
			if err == "together" and state.good then state.tried = readSet(writeSet(state.good)) loadFigures(true) loadRanks() end
		else
			state.failed = nil
			state.good = readSet(writeSet(state.tried))
			state.figures = {}
			for _, r in ipairs(result.rows) do state.figures[r[1]] = { r[2], r[3] } end
		end
		renderAll()
	end)
end

-- What the goal comes to with each item for the slot that is open.
loadRanks = function ()
	local slot = state.open
	state.ranks = nil
	if not slot or not state.items or goal().key == "A" and not ability() then return end
	local mine, set = turn, writeSet(state.tried)
	J.Request("CSTO", { goal().key, tostring(slot), set, goalFields() }, function (result)
		if mine ~= turn or state.open ~= slot or not result then return end
		local ranks = { values = {}, lost = {} }
		for _, r in ipairs(result.rows) do
			if r[1] == "now" then ranks.now = r[2] else
				local id = tostring(r[1]):sub(2)
				ranks.values[id], ranks.lost[id] = r[2], r[3]
			end
		end
		state.ranks = ranks
		renderAll()
	end)
end

loadItems = function ()
	if not J.serverReady then return end
	J.Request("CSTI", nil, function (result)
		if not result then
			state.failed = true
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
		loadRanks()
		renderAll()
	end)
end

-- Lets the server look for the best set: it does a little with each request, and gives back how far it got. Slots that are not locked start from what is worn, so the same button always finds the same set.
local MOST_ASKED = 150
local function findBest(goal)
	if not state.items then return end
	stopSearch()
	state.open, state.ranks, state.failed = nil, nil, nil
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
			state.note = n == 0 and "What you wear is the best found." or "Best found."
			loadFigures()
			renderAll()
		end)
	end
	ask(writeSet(start), 0, 0)
	renderAll()
end

-----------------------------------------
-- the list of abilities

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
			b.name = text(b)
			b.name:SetPoint("LEFT", b, "LEFT", 28, 0)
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

local function pickAbility(owner)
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
							S.saved().tryGoal = "A"
							changed()
						end,
					})
				end
			end
		end
		return list, all and "You know no ability that can be worked out." or "Loading..."
	end)
end

-----------------------------------------
-- the slots around the character

-- The marks at an icon's corner: a lock for bound, "BoE" for what would bind. mark(item) sets them.
local function createMarks(host)
	local lock = J.CreateLock(host, 14)
	lock:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", 1, -1)
	local boe = text(host, "NumberFontNormalSmall", "RIGHT")
	boe:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", 0, 1)
	boe:SetText(color(GREEN, "BoE"))
	return function (item)
		J.SetShown(lock, item ~= nil and item.bound == 1)
		J.SetShown(boe, item ~= nil and item.bound == 2)
	end
end

local SIZE, WORDS, EDGE = 37, 150, 12
local function createSlot(parent, slot)
	local b = CreateFrame("Button", nil, parent)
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
	b.mark = createMarks(b)
	b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	local right = slot.side == "right"
	b.name, b.place = text(b, nil, right and "RIGHT" or "LEFT"), text(b, nil, right and "RIGHT" or "LEFT")
	b.name:SetSize(WORDS, 12)
	b.place:SetSize(WORDS, 12)
	if right then
		b.name:SetPoint("TOPRIGHT", b, "TOPLEFT", -8, -5)
		b.place:SetPoint("TOPRIGHT", b.name, "BOTTOMRIGHT", 0, -3)
	else
		b.name:SetPoint("TOPLEFT", b, "TOPRIGHT", 8, -5)
		b.place:SetPoint("TOPLEFT", b.name, "BOTTOMLEFT", 0, -3)
	end
	b:SetScript("OnClick", function (_, button)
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
			if state.tried[slot.id] then try(slot.id, nil) changed() end
			return
		end
		state.open = state.open ~= slot.id and slot.id or nil
		loadRanks()
		renderAll()
	end)
	b:SetScript("OnEnter", function (self)
		local item = on(slot.id)
		local how = state.tried[slot.id] and "Click to see what fits here. Right-click for what you wear." or "Click to see what fits here."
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
	local tried, open = state.tried[slot.id] ~= nil, state.open == slot.id
	b.under:SetTexture("Interface\\PaperDoll\\UI-PaperDoll-Slot-" .. EMPTY[slot.id])
	b.icon:SetTexture(item and GetItemIcon(item.entry) or nil)
	b.icon:SetDesaturated(tried)
	b.mark(item)
	-- The edge is gold on the slot that is open, else the color of the worn item's rarity.
	J.SetShown(b.edge, open or item ~= nil and not tried)
	if open then b.edge:SetVertexColor(1, 0.82, 0)
	elseif item then
		local _, quality = nameOf(item)
		b.edge:SetVertexColor(J.QualityColor(quality))
	end
	b.name:SetText(item and colored(item) or color(GRAY, slot.name))
	local place = item and (item.where == "E" and tried and color(GRAY, "Worn, other slot") or placeOf(item)) or color(GRAY, tried and "Left empty" or "Empty")
	b.place:SetText(place .. (state.locked[slot.id] and color("ffffd100", ", locked") or ""))
end

-- What the character on the page wears: everything with a look. The client shows a ranged weapon in place of the others, so it is left out unless the goal is about it.
local function look()
	local out = {}
	local ranged = goal().key == "R" and on(17)
	for _, s in ipairs(SLOTS) do
		local item = on(s.id)
		local hand = s.id == MAIN or s.id == OFF
		if item and s.id ~= 1 and (s.id < 10 or s.id > 13) and (s.id ~= 17 or ranged) and not (hand and ranged) then table.insert(out, item.entry) end
	end
	-- The shirt and the tabard can't be tried, but they show.
	for _, slot in ipairs({ 4, 19 }) do
		local id = GetInventoryItemID("player", slot)
		if id then table.insert(out, 1, id) end
	end
	return out
end

-----------------------------------------
-- the panel: what the set comes to

local function signed(diff, show) return (diff > 0 and "+" or "-") .. show(math.abs(diff)) end
-- better: 1 when more is better, -1 when less is, 0 when neither.
local function change(was, is, show, better)
	local diff = is - was
	if math.abs(diff) < 0.005 then return "" end
	return color(better == 0 and "ffffffff" or diff * better > 0 and GREEN or RED, signed(diff, show))
end

local SPEEDS = { range = true, speed = true, yes = true }
local function betterOf(r)
	local key = r.key
	if r.kind == "sec" or key == "size" or key == "reach" or key:find("^threat") then return 0 end
	return (key:find("^taken") or key:find("^critTaken") or key:find("^dur") or key == "costPct" or key == "slow" or key == "enemyDodge") and -1 or 1
end

-- The lines under the big number: { head } or { name, value, change, tip, icon, item, slot }.
local function lines()
	local f, out = state.figures, {}
	local function head(name) table.insert(out, { head = name }) end
	local function row(name, was, is, show, better, tip)
		table.insert(out, { name = name, value = show(is), change = change(was, is, show, better), tip = (tip and tip .. "\n" or "") .. "Worn " .. show(was) .. ", tried " .. show(is) .. "." })
	end
	local function figure(key, name, tip, show)
		local g = f["g_" .. key]
		if g and (g[1] > 0 or g[2] > 0) then row(name, g[1], g[2], show or S.num, 1, tip) end
	end

	-- What to fetch, by where it is.
	local fetch = {}
	for _, s in ipairs(SLOTS) do
		local item = state.tried[s.id] and on(s.id)
		if item and item.where ~= "E" then table.insert(fetch, { slot = s, item = item }) end
	end
	for _, where in ipairs({ "B", "K" }) do
		local first = true
		for _, x in ipairs(fetch) do
			if x.item.where == where then
				if first then head(where == "B" and "Take from Your Bags" or "Take from Your Bank") first = false end
				table.insert(out, { name = colored(x.item), change = color(GRAY, x.slot.name), icon = GetItemIcon(x.item.entry), item = x.item, slot = x.slot.id })
			end
		end
	end

	local mine = goal().key
	head("Damage per Second")
	if mine ~= "M" then figure("M", "Melee", "White swings of both hands together.") end
	if f.g_oh and (f.g_oh[1] > 0 or f.g_oh[2] > 0) then
		figure("mh", "Main Hand")
		figure("oh", "Off Hand")
	end
	if mine ~= "R" then figure("R", "Ranged", "White shots.") end
	local a = ability()
	local spell = a and GetSpellInfo(a.id)
	if spell then
		if mine ~= "A" then figure("A", spell, "Used as often as it can be, on one target.") end
		figure("U", spell .. ", one use", "The average, misses and crits counted.")
	end
	head("Survival")
	if mine ~= "P" then figure("P", "Physical", "How much physical damage it takes to kill you.") end
	if mine ~= "S" then figure("S", "Magic", "How much damage it takes to kill you from the school you resist least.") end
	if mine ~= "B" then figure("B", "Balanced", "How much it takes when half is physical and half is from the school you resist least.") end
	figure("avoid", "Attacks Avoided", "Misses, dodges, and parries from the front. Not counted in survival.", S.pct)

	local caps = {}
	for key, c in pairs(S.caps) do
		local v = f["c_" .. c[1]]
		if v then table.insert(caps, { name = S.stat(key).name, v = v }) end
	end
	if #caps > 0 then
		table.sort(caps, function (x, y) return x.name < y.name end)
		head("Caps")
		for _, c in ipairs(caps) do
			local reached = c.v[2] <= 0
			table.insert(out, { name = c.name, value = reached and "" or S.num(c.v[2]) .. " short", change = reached and color(GREEN, "Reached") or color(RED, "Lost"), tip = reached and "Your worn gear is " .. S.num(c.v[1]) .. " rating short of it." or "Your worn gear reaches it." })
		end
	end

	local any
	for _, g in ipairs(J.StatsList) do
		for _, r in ipairs(g.rows) do
			local v = f["s_" .. r.key]
			if v and not SPEEDS[r.kind] then
				if not any then head("Stats That Change") any = true end
				row(r.name, v[1], v[2], function (value) return (S.show(r, value):gsub("^%+", "")) end, betterOf(r), r.tip)
			end
		end
	end
	-- A heading with nothing under it goes.
	for i = #out, 1, -1 do
		if out[i].head and (not out[i + 1] or out[i + 1].head) then table.remove(out, i) end
	end
	return out
end

-- The items for the slot that is open, the best for the goal first.
local function options()
	local slot, list, ranks = state.open, {}, state.ranks
	for id, item in pairs(state.items or {}) do
		if fits(item, slot) then
			local _, _, level = nameOf(item)
			table.insert(list, { id = id, item = item, level = level, value = ranks and tonumber(ranks.values[id]) or nil, clash = ranks and ranks.values[id] == "-", lost = ranks and ranks.lost[id] or 0 })
		end
	end
	table.sort(list, function (a, b)
		if (a.value or -1) ~= (b.value or -1) then return (a.value or -1) > (b.value or -1) end
		if a.level ~= b.level then return a.level > b.level end
		return a.id < b.id
	end)
	return list
end

local function createPanel(parent)
	local panel = J.CreateInset(parent)
	local PAD = 14
	local top = text(panel, "GameFontHighlightSmall")
	top:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD, -12)
	top:SetPoint("RIGHT", panel, "RIGHT", -PAD - 90, 0)
	top:SetHeight(12)
	local big = text(panel, "GameFontHighlightLarge")
	big:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD, -28)
	do
		local font, _, flags = big:GetFont()
		if font then big:SetFont(font, 26, flags) end
	end
	local more = text(panel, "GameFontNormal")
	more:SetPoint("BOTTOMLEFT", big, "BOTTOMRIGHT", 10, 3)
	local note = text(panel, "GameFontHighlightSmall")
	note:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD, -60)
	note:SetPoint("RIGHT", panel, "RIGHT", -PAD, 0)
	note:SetHeight(26)
	note:SetJustifyV("TOP")
	local close = J.CreateButton(panel, "Done", 80, 22)
	close:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -PAD, -10)
	close:SetScript("OnClick", function ()
		PlaySound("igMainMenuOptionCheckBoxOn")
		state.open, state.ranks = nil, nil
		renderAll()
	end)
	local again = J.CreateButton(panel, "Try Again", 80, 22)
	again:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -PAD, -10)
	again:SetScript("OnClick", function ()
		PlaySound("igMainMenuOptionCheckBoxOn")
		state.failed, state.note = nil, nil
		loadItems()
		renderAll()
	end)
	local lock = J.CreateCheck(panel, "Lock this slot")
	lock:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD - 4, -56)
	J.SetTooltip(lock, "Find Best leaves a locked slot as it is.")
	lock:SetScript("OnClick", function (self)
		PlaySound(self:GetChecked() and "igMainMenuOptionCheckBoxOn" or "igMainMenuOptionCheckBoxOff")
		state.locked[state.open] = self:GetChecked() and true or nil
		renderAll()
	end)

	local area = J.CreateScrollArea(panel)
	area:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD, -88)
	area:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -30, 8)
	local dividers = J.CreateDividers(area.content)
	local rows = J.CreatePool(function ()
		local f = CreateFrame("Button", nil, area.content)
		f:SetHeight(18)
		f.icon = f:CreateTexture(nil, "ARTWORK")
		f.icon:SetSize(16, 16)
		f.icon:SetPoint("LEFT", f, "LEFT", 0, 0)
		f.name, f.value, f.change = text(f), text(f, nil, "RIGHT"), text(f, nil, "RIGHT")
		f.change:SetPoint("RIGHT", f, "RIGHT", 0, 0)
		f.name:SetHeight(12)
		f:SetScript("OnEnter", function (self)
			if self.item then itemTooltip(self, self.item, "Click to see what else fits there.") return end
			if not self.tip then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(self.title, 1, 0.82, 0)
			GameTooltip:AddLine(self.tip, 1, 1, 1, 1)
			GameTooltip:Show()
		end)
		f:SetScript("OnLeave", function () GameTooltip:Hide() end)
		f:SetScript("OnClick", function (self)
			if not self.slot then return end
			PlaySound("igMainMenuOptionCheckBoxOn")
			state.open = self.slot
			loadRanks()
			renderAll()
		end)
		return f
	end)
	local cards = J.CreatePool(function ()
		local b = CreateFrame("Button", nil, area.content)
		b:SetHeight(38)
		b.pickRow = true
		b.on = J.CreateSelected(b)
		b.square = CreateFrame("Frame", nil, b)
		b.square:SetSize(32, 32)
		b.square:SetPoint("LEFT", b, "LEFT", 3, 0)
		b.icon = b.square:CreateTexture(nil, "ARTWORK")
		b.icon:SetAllPoints(b.square)
		b.mark = createMarks(b.square)
		b.side = text(b, "GameFontHighlight", "RIGHT")
		b.side:SetPoint("RIGHT", b, "RIGHT", -6, 0)
		b.name, b.place = text(b), text(b)
		b.name:SetPoint("TOPLEFT", b.square, "TOPRIGHT", 8, -3)
		b.name:SetPoint("RIGHT", b.side, "LEFT", -8, 0)
		b.name:SetHeight(12)
		b.place:SetPoint("TOPLEFT", b.name, "BOTTOMLEFT", 0, -3)
		b.place:SetPoint("RIGHT", b.side, "LEFT", -8, 0)
		b.place:SetHeight(12)
		b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
		b:SetScript("OnEnter", function (self) itemTooltip(self, self.item, "Click to try it.") end)
		b:SetScript("OnLeave", function () GameTooltip:Hide() end)
		b:SetScript("OnClick", function (self)
			PlaySound("igMainMenuOptionCheckBoxOn")
			GameTooltip:Hide()
			try(state.open, self.item.id)
			changed()
		end)
		return b
	end)
	local empty = text(panel, "GameFontDisable", "CENTER")
	empty:SetPoint("CENTER", area, "CENTER", 0, 0)
	empty:SetWidth(300)

	local function drawSet(width)
		local g = goal()
		local f = state.figures and state.figures["g_" .. g.key]
		local blank = g.key == "A" and not ability()
		top:SetText(goalName(g))
		big:SetText(f and not blank and S.num(f[2]) or "")
		local diff = f and not blank and math.abs(f[2] - f[1]) >= 0.05 and f[2] - f[1]
		more:SetText(diff and color(diff > 0 and GREEN or RED, signed(diff, S.num) .. (f[1] > 0 and (" (%d%%)"):format(math.floor(math.abs(diff) / f[1] * 100 + 0.5)) or "")) or f and not blank and color(GRAY, g.unit) or "")
		local n, loose = 0, 0
		for slot, id in pairs(state.tried) do
			local item = id ~= "0" and state.items[id]
			if item then
				n = n + 1
				if item.bound == 2 then loose = loose + 1 end
			end
		end
		local ammo = state.figures and state.figures.ammo
		local said = state.search and "Looking through your gear, bags, and bank..." or state.note
		if not state.failed and not state.search then
			said = (said and said .. " " or "") .. (n == 0 and (said and "" or "What you wear now.") or n .. (n == 1 and " item changes" or " items change") .. (loose > 0 and ", " .. color(GREEN, loose .. " not bound yet") or "") .. ".")
			if ammo and ammo[1] == 0 then said = said .. " No ammunition in your bags fits this weapon, so none is counted." end
			if blank then said = "Pick an ability in the Goal menu." end
		end
		note:SetText(said or "")
		local y = 0
		for _, line in ipairs(state.figures and lines() or {}) do
			if line.head then
				y = dividers:Put(line.head, y == 0 and -6 or y, width)
			else
				local r = rows:Get()
				r:ClearAllPoints()
				r:SetPoint("TOPLEFT", area.content, "TOPLEFT", 0, -y)
				r:SetWidth(width)
				J.SetShown(r.icon, line.icon ~= nil)
				r.icon:SetTexture(line.icon)
				r.name:ClearAllPoints()
				r.name:SetPoint("LEFT", r, "LEFT", line.icon and 22 or 0, 0)
				r.name:SetWidth(line.item and width - 22 - 80 or width * 0.5)
				r.name:SetText(line.name)
				r.value:ClearAllPoints()
				r.value:SetPoint("RIGHT", r, "LEFT", width * 0.76, 0)
				r.value:SetText(line.value or "")
				r.change:SetText(line.change or "")
				r.title, r.tip, r.item, r.slot = line.name, line.tip, line.item, line.slot
				y = y + 18
			end
		end
		empty:SetText("")
		area:SetContentHeight(y + 6)
	end

	local function drawOptions(width)
		local list, ranks, now = options(), state.ranks, on(state.open)
		top:SetText("What fits this slot")
		big:SetText(BY_ID[state.open].name)
		more:SetText("")
		note:SetText("")
		lock:SetChecked(state.locked[state.open] and true or false)
		for i, o in ipairs(list) do
			local b = cards:Get()
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", area.content, "TOPLEFT", 0, -(i - 1) * 40)
			b:SetWidth(width)
			b.item = o.item
			b.icon:SetTexture(GetItemIcon(o.item.entry))
			b.mark(o.item)
			b.name:SetText(colored(o.item))
			J.SetShown(b.on, o.item == now)
			b.place:SetText(placeOf(o.item) .. color(GRAY, "   iLvl " .. o.level) .. (o.lost > 0 and o.item ~= now and "   " .. color(RED, "loses a cap") or ""))
			local diff = o.value and ranks.now and o.value - ranks.now
			b.side:SetText(o.item == now and color("ffffd100", "On") or o.clash and color(GRAY, "Can't join") or diff and (math.abs(diff) < 0.05 and color(GRAY, "Same") or color(diff > 0 and GREEN or RED, signed(diff, S.num))) or "")
		end
		empty:SetText(#list == 0 and "Nothing you wear or carry fits here." or "")
		area:SetContentHeight(#list * 40 + 4)
	end

	function panel.Draw(width)
		dividers:Reset()
		rows:Reset()
		cards:Reset()
		J.SetShown(close, state.open ~= nil)
		J.SetShown(lock, state.open ~= nil)
		J.SetShown(again, state.failed ~= nil and state.open == nil)
		local shown = state.open or "set"
		if panel.shown ~= shown then panel.shown = shown area:ScrollToTop() end
		if state.open then drawOptions(width - PAD - 34) else drawSet(width - PAD - 34) end
	end
	return panel
end

-----------------------------------------
-- the page

local function build(p)
	local shell = J.CreatePageBody(p)
	local body = shell.body

	-- One row: the goal, the search, and what it is worked out against.
	local label = text(body, "GameFontNormal")
	label:SetPoint("TOPLEFT", body, "TOPLEFT", 10, -10)
	label:SetText("Goal")
	local pickGoal
	pickGoal = J.CreateDropdown(body, 190, function ()
		local function entry(g)
			return { text = goalName(g), checked = goal() == g, tooltipTitle = goalName(g), tooltipText = g.tip, func = function ()
				if g.key == "A" and not ability() then pickAbility(pickGoal) return end
				S.saved().tryGoal = g.key
				changed()
			end }
		end
		local menu = { { text = "Damage", isTitle = true, notCheckable = true }, entry(GOAL_OF.M), entry(GOAL_OF.R), entry(GOAL_OF.A) }
		if ability() then table.insert(menu, { text = "Another Ability...", notCheckable = true, func = function () pickAbility(pickGoal) end }) end
		for _, m in ipairs({ { text = "Survival", isTitle = true, notCheckable = true }, entry(GOAL_OF.P), entry(GOAL_OF.S), entry(GOAL_OF.B) }) do table.insert(menu, m) end
		return menu
	end)
	pickGoal:SetPoint("LEFT", label, "RIGHT", 8, 0)
	local find = J.CreateButton(body, "Find Best", 110, 24)
	find:SetPoint("LEFT", pickGoal, "RIGHT", 8, 0)
	J.SetTooltip(find, function (tooltip)
		tooltip:SetText("Find Best", 1, 0.82, 0)
		tooltip:AddLine("Looks through your worn gear, your bags, and your bank for the best set you can wear for this goal, and shows it. Nothing is equipped.", 1, 1, 1, 1)
		tooltip:AddLine("It changes one slot at a time, and weapons, rings, and trinkets in twos, so a rare combination can be missed. Effects that only go off sometimes are not counted.", 0.7, 0.7, 0.7, 1)
	end)
	find:SetScript("OnClick", function ()
		PlaySound("igMainMenuOptionCheckBoxOn")
		if goal().key == "A" and not ability() then pickAbility(pickGoal) return end
		findBest(goal())
	end)
	local back = J.CreateButton(body, "Back to Worn", 110, 24)
	back:SetPoint("LEFT", find, "RIGHT", 4, 0)
	J.SetTooltip(back, "Shows what you wear again.")
	back:SetScript("OnClick", function ()
		PlaySound("igMainMenuOptionCheckBoxOn")
		state.tried = {}
		changed()
	end)
	local keep = J.CreateCheck(body, "Keep My Caps")
	keep:SetPoint("LEFT", back, "RIGHT", 12, 0)
	keep:SetScript("OnClick", function (self)
		PlaySound(self:GetChecked() and "igMainMenuOptionCheckBoxOn" or "igMainMenuOptionCheckBoxOff")
		S.saved().keepCaps = self:GetChecked() and true or false
	end)
	J.SetTooltip(keep, function (tooltip)
		tooltip:SetText("Keep My Caps", 1, 0.82, 0)
		tooltip:AddLine("Find Best keeps every cap that your worn gear reaches against this target: hit, expertise, armor penetration, and defense.", 1, 1, 1, 1)
	end)
	local against = J.CreateDropdown(body, 240, function () return S.targetMenu(changed) end)
	against:SetPoint("TOPRIGHT", body, "TOPRIGHT", -4, -4)

	-- The character between its slots, the weapons under it.
	local doll = J.CreateInset(body)
	local stage = CreateFrame("Frame", nil, doll)
	local room = J.CreateDressingRoom(stage)
	local model = J.CreateStand(stage, "scene")
	model:SetPoint("TOPLEFT", stage, "TOPLEFT", 6, -6)
	model:SetPoint("BOTTOMRIGHT", stage, "BOTTOMRIGHT", -6, 6)
	local slots = {}
	for i, slot in ipairs(SLOTS) do slots[i] = createSlot(doll, slot) end
	local panel = createPanel(body)

	-- Returns the panel's width.
	local function layout()
		local width, height = body:GetWidth() or 0, body:GetHeight() or 0
		if width < 100 then width = 1180 end
		if height < 100 then height = 540 end
		local TOP, FOOT = 36, 58
		local left = math.floor(width * 0.6)
		doll:ClearAllPoints()
		doll:SetPoint("TOPLEFT", body, "TOPLEFT", 2, -TOP)
		doll:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", 2, 2)
		doll:SetWidth(left)
		panel:ClearAllPoints()
		panel:SetPoint("TOPLEFT", doll, "TOPRIGHT", 6, 0)
		panel:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", -2, 2)
		local tall = height - TOP - 2
		local step = math.min(64, (tall - FOOT - EDGE) / 7)
		local side = EDGE + SIZE + 8 + WORDS + 6
		stage:ClearAllPoints()
		stage:SetPoint("TOPLEFT", doll, "TOPLEFT", side, -EDGE)
		stage:SetPoint("BOTTOMRIGHT", doll, "BOTTOMRIGHT", -side, FOOT)
		room()
		local at, third = { left = 0, right = 0, bottom = 0 }, (left - 2 * EDGE) / 3
		for _, b in ipairs(slots) do
			local where = b.slot.side
			local n = at[where]
			at[where] = n + 1
			b:ClearAllPoints()
			if where == "left" then b:SetPoint("TOPLEFT", doll, "TOPLEFT", EDGE, -(EDGE + n * step))
			elseif where == "right" then b:SetPoint("TOPRIGHT", doll, "TOPRIGHT", -EDGE, -(EDGE + n * step))
			else b:SetPoint("BOTTOMLEFT", doll, "BOTTOMLEFT", EDGE + n * third + (third - SIZE - 8 - WORDS) / 2, 11) end
		end
		return width - left - 10
	end

	renderAll = function ()
		if not p:IsVisible() then return end
		if not shell.Ready() then return end
		if not state.items then
			if state.note then shell.Say(state.note) else shell.Wait() end
			return
		end
		shell.Show()
		J.SetEnabled(back, next(state.tried) ~= nil and state.search == nil)
		J.SetEnabled(find, state.search == nil)
		find:SetText(state.search and "Looking..." or "Find Best")
		pickGoal:SetText(goalName(goal()))
		against:SetText(S.targetText())
		keep:SetChecked(S.saved().keepCaps ~= false)
		local width = layout()
		for _, b in ipairs(slots) do drawSlot(b) end
		model.Wear("trygear", look())
		panel.Draw(width)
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
		state.tried, state.locked, state.figures, state.good, state.note, state.open, state.ranks, state.failed = {}, {}, nil, nil, nil, nil, nil, nil
		same("gear")
		same("auras")
		loadItems()
		if J.serverReady and not S.abilities() then S.loadAbilities() end
		renderAll()
	end
	J.On("ITEM_INFO", function () if p:IsVisible() then J.Debounce("tofu-trygear-items", 0.3, renderAll) end end)
	J.On("STATS_ABILITIES", function () if p:IsVisible() then renderAll() end end)

	-- The bags, the bank, the worn gear, and what the numbers rest on. A buff that comes or goes changes both sides of the comparison.
	local watch = CreateFrame("Frame", nil, p)
	for _, event in ipairs({ "BAG_UPDATE", "PLAYERBANKSLOTS_CHANGED", "UNIT_INVENTORY_CHANGED", "UNIT_AURA", "PLAYER_REGEN_ENABLED", "PLAYER_TALENT_UPDATE", "ACTIVE_TALENT_GROUP_CHANGED", "UPDATE_SHAPESHIFT_FORM", "PLAYER_LEVEL_UP", "SPELLS_CHANGED", "PLAYER_TARGET_CHANGED" }) do watch:RegisterEvent(event) end
	watch:SetScript("OnEvent", function (_, event, unit)
		if event == "SPELLS_CHANGED" or event == "PLAYER_TALENT_UPDATE" or event == "ACTIVE_TALENT_GROUP_CHANGED" then S.forgetAbilities() end
		if not p:IsVisible() or not J.serverReady then return end
		if event:find("^UNIT_") and (unit ~= "player" or same(event == "UNIT_AURA" and "auras" or "gear")) then return end
		if event == "PLAYER_TARGET_CHANGED" and S.saved().target ~= "T" then return end
		if event ~= "PLAYER_REGEN_ENABLED" and InCombatLockdown() then return end
		-- A new level can open items that were out of reach.
		if event == "BAG_UPDATE" or event == "PLAYERBANKSLOTS_CHANGED" or event == "UNIT_INVENTORY_CHANGED" or event == "PLAYER_LEVEL_UP" or event == "SPELLS_CHANGED" then
			J.Debounce("tofu-trygear-bags", 0.7, function () if p:IsVisible() then loadItems() end end)
		else
			J.Debounce("tofu-trygear-numbers", 0.7, function ()
				if not p:IsVisible() or state.search then return end
				if not S.abilities() then S.loadAbilities() end
				state.note = nil
				loadFigures()
				loadRanks()
			end)
		end
	end)
	J.TryGear = { state = state, slots = slots, model = model, writeSet = writeSet, pickGoal = pickGoal } -- tools/try_gear_test.lua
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

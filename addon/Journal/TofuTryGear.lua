-- Tofu Worldview fork: the Equipment page (Character tab), the game's character pane with more in it. The slots around the character work as the game's own: a click or a drag picks an item up or puts one on, a right-click uses it. The arrow at a slot lists everything that fits there, the best for the goal first. The server looks for the best set for the goal by itself, in the worn gear, the bags, and the bank; Show Suggestions puts it on the character without equipping it, with a pink edge around each slot that changes, and Equip Set equips it for real. Under the character are the game's equipment sets. The Damage, Effective Health, and Favorite Stats cards are TofuStats.lua's and show what is worn.
-- A switch in the picture's corner makes the right side show the numbers, the character's currencies (TofuCurrencies.lua), or its titles (TofuTitleView.lua); it opens on the numbers.
--
-- Server side: the Try Gear part of src/JournalTofuStats.cpp (CSTI, CSTG, CSTO, CSTM; the wire is at its top). The server never equips anything: that is the client's own calls here, as in the game's window.

local J = Journal
local S = J.StatsShared
local GRAY, GREEN, RED, GOLD = "ff9d9d9d", "ff40c040", "ffff6060", "ffffd100"
local PINK = { 1, 0.35, 0.75 } -- the edge of a slot that shows something that isn't worn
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
	{ id = 4, name = "Chest", side = "left" }, { id = 8, name = "Wrist", side = "left", at = 7 }, { id = 9, name = "Hands", side = "right" }, { id = 5, name = "Waist", side = "right" },
	{ id = 6, name = "Legs", side = "right" }, { id = 7, name = "Feet", side = "right" }, { id = 10, name = "Ring 1", side = "right" }, { id = 11, name = "Ring 2", side = "right" },
	{ id = 12, name = "Trinket 1", side = "right" }, { id = 13, name = "Trinket 2", side = "right" },
	{ id = 15, name = "Main Hand", side = "bottom" }, { id = 16, name = "Off Hand", side = "bottom" }, { id = 17, name = "Ranged", side = "bottom" },
}
-- What has no numbers: only worn, never suggested. at: its place in its column, from 0.
local EXTRAS = { { id = 3, name = "Shirt", side = "left", at = 5, plain = true }, { id = 18, name = "Tabard", side = "left", at = 6, plain = true }, { id = -1, name = "Ammo", side = "bottom", at = 3, plain = true } }
local MAIN, OFF = 15, 16

-- unit: what the number is; Healing's comes from its time (healUnit). group: its heading in the menu. avoids: how often attacks are avoided stands beside it. tank: the stance counts.
local GOALS = {
	{ key = "M", group = "Damage", name = "Melee Damage", unit = "damage per second", tip = "White swings with both hands." },
	{ key = "R", group = "Damage", name = "Ranged Damage", unit = "damage per second", tip = "White shots." },
	{ key = "D", group = "Damage", name = "Spell Damage", unit = "damage per second", tip = "The average of your five strongest damage spells, each used as often as it can be on one target. Spell power, hit, crit, haste, and your talents all count. Mana does not. A hunter's spells are the magic shots." },
	{ key = "H", group = "Support", name = "Healing", nocaps = true, tip = "The most healing on one target in the time you pick, with your own heals. Mana does not count." },
	{ key = "T", group = "Tanking", name = "Tank", unit = "mixed damage to kill you", tip = "First no critical hits from your target, or as close as your gear gets. Warriors and paladins hold a shield if they have one. Then the most damage it takes to kill you, half of it physical and half from the school you resist least.", avoids = true, tank = true },
	{ key = "P", group = "Tanking", name = "Tank: Physical", unit = "physical damage to kill you", tip = "As Tank, but only physical damage counts: health and armor.", avoids = true, tank = true },
	{ key = "S", group = "Tanking", name = "Tank: Magic", unit = "magic damage to kill you", tip = "Health and resistance, against the school you resist least. Shields and defense are not looked at, because they don't stop spells." },
	{ key = "G", group = "Recovery", name = "Health Regen", unit = "health every 5 seconds out of combat", nocaps = true, tip = "The most health you get back while standing out of combat, from spirit and health regeneration on your gear. Food and bandages are not counted, nor are enchants of health regeneration." },
	{ key = "N", group = "Recovery", name = "Mana Regen", unit = "mana every 5 seconds without casting", nocaps = true, tip = "The most mana you get back while you cast nothing, from spirit, intellect, and mana regeneration on your gear. Drinking is not counted." },
}
-- How long the healing lasts, in seconds; 0 is the biggest single heal.
local TIMES = { 0, 5, 10, 15, 30 }
local TIME = 10
-- What a tank stands in: its spells, any of which will do.
local STANCES = { WARRIOR = { 71 }, DRUID = { 9634, 5487 }, DEATHKNIGHT = { 48263 } }
local GOAL_OF = {}
for _, g in ipairs(GOALS) do GOAL_OF[g.key] = g end
local WHY = {
	moving = "Your gear is changing.",
	timeout = "The server took too long to answer. Try again in a moment.", busy = "The server is busy. Try again in a moment.", bad = "This page and the server don't match. Start WoW through the launcher.",
	combat = "Not in combat or in an arena.", dead = "Not while you are dead.", later = "Not right now: finish your cast, trade, duel, or ride first, or let the charges of your trinket or weapon run out. Then try again.", off = "Suggestions are turned off on the server right now.",
	none = "Target a player or a creature you can see, or pick another target at the top.", unknown = "You know no spell for this goal. Pick another.", together = "Those can't be worn at the same time.", gone = "One of those items isn't where it was. The list was read again.",
}

-- items: by ID, all that could be worn. worn: slot -> ID. tried: what the character shows and doesn't wear: slot -> ID, or "0" for an empty slot. best: the set found, in the same way, nil until the search is over; bestKey: what it was found for. locked: slot -> true.
-- figures: the server's answer for the set the card is about: what is tried, else the best. note, failed: a line in the card, and that the last request was refused. search: the goal looked for now. open: the slot whose list is open. ranged: whether the character holds its ranged weapon, nil while the goal decides. ranks: for that slot, what the goal comes to with each item.
local state = { items = nil, worn = {}, tried = {}, locked = {}, best = nil, bestKey = nil, figures = nil, note = nil, search = nil, open = nil, ranks = nil, failed = nil }
local renderAll, loadFigures, loadRanks, suggest
local hunt = 0 -- goes up when a search starts or stops
local turn = 0 -- goes up whenever the set changes, so that an older answer doesn't count

local function on(slot)
	local id = state.tried[slot] or state.worn[slot]
	return id and id ~= "0" and state.items and state.items[id] or nil
end

-- The set as the server reads it: "=", then the slots that differ.
-- The ammunition is the slot -1, and its ID is its letter there and its entry: "T41586".
local LETTER, AMMO = "ABCDEFGHIJKLMNOPQRS", -1
local function writeSet(tried)
	local out = {}
	for _, s in ipairs(SLOTS) do if tried[s.id] then table.insert(out, LETTER:sub(s.id + 1, s.id + 1) .. tried[s.id]) end end
	table.insert(out, tried[AMMO])
	return "=" .. table.concat(out, ".")
end
local function readSet(set)
	local out = {}
	for slot, id in tostring(set):gmatch("([A-T])(%w+)") do
		if slot == "T" then out[AMMO] = slot .. id else out[LETTER:find(slot, 1, true) - 1] = id end
	end
	return out
end

local function set() return next(state.tried) and state.tried or state.best or {} end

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

-- Which of the switch's views is on: stats, currencies, or titles. EQUIPMENT_VIEW is fired when it changes.
local view = "stats"
function J.EquipmentView() return view end
function J.ShowEquipmentView(key)
	if key == view then return end
	view = key
	J.Fire("EQUIPMENT_VIEW")
	J.Fire("STOCK_CHANGED")
end
local VIEW_NAMES = { currencies = "Currencies", titles = "Titles" }
J.RegisterPlace("trygear", {
	get = function () return { view = view, name = VIEW_NAMES[view] } end,
	set = function (p) J.ShowEquipmentView(p.view or "stats") end,
})
J.On("START_OVER", function () view = "stats" end)

J.On("START_OVER", function () state.best, state.bestKey, state.wanted = nil, nil, nil end) -- the goal and the target start over too
local function stopSearch() state.search = nil hunt = hunt + 1 end

-- The suggestion goes on the character by itself once it is found, when another page asked for it (J.ShowSuggestedSet).
local function showWanted()
	if not state.wanted or not state.best or state.search then return end
	state.wanted = nil
	if next(state.tried) or not next(state.best) then return end
	state.tried, state.showing = readSet(writeSet(state.best)), true
end
function J.ShowSuggestedSet()
	state.wanted = true
	J.ShowEquipmentView("stats")
	J.OpenTab("trygear")
end

local function changed()
	state.note, state.failed = nil, nil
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
local function placeInFull(item)
	if item.where == "E" then return "You are wearing it." end
	if item.ammo then return "In your bags." end
	if item.where == "B" then return item.bag == 0 and "In your backpack." or "In your bags, bag " .. item.bag .. "." end
	return item.bag == 0 and "In your bank." or "In your bank, bank bag " .. item.bag .. "."
end

local function itemTooltip(owner, item, more)
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	GameTooltip:SetHyperlink(item.link)
	GameTooltip:AddLine(" ")
	GameTooltip:AddLine(placeInFull(item), item.where == "K" and 1 or 0.5, 0.72, item.where == "K" and 0.36 or 1)
	if item.bound == 1 then GameTooltip:AddLine("Bound to you.", 1, 1, 1)
	elseif item.bound == 2 then GameTooltip:AddLine("Not bound yet. Equipping it binds it to you.", 0.25, 1, 0.25, 1)
	else GameTooltip:AddLine("Does not bind.", 1, 1, 1) end
	if more then GameTooltip:AddLine(more, 0.6, 0.6, 0.6, 1) end
	GameTooltip:Show()
end

-----------------------------------------
-- requests

local function healTime()
	local saved = S.saved().healTime
	for _, seconds in ipairs(TIMES) do if seconds == saved then return seconds end end
	return TIME
end
local function healUnit()
	return healTime() == 0 and "from one heal" or "healing per second over " .. healTime() .. " seconds"
end

local function goalFields()
	local target, behind, armor, resilience = J.Target.Fields()
	return target, behind, armor, resilience, tostring(healTime()), S.saved().raid and "1" or "0"
end

-- Whether the character can use a goal, as the server says. True until it has.
local function has(g)
	local goals = S.goals()
	return not goals or goals:find(g.key, 1, true) ~= nil
end

-- The picked goal, or the first one where the character can't use it.
local function goal()
	local picked = GOAL_OF[S.saved().tryGoal]
	return picked and has(picked) and picked or GOALS[1]
end-- The stance a tank is not in, or nil.
local function missingStance()
	local want
	for _, id in ipairs(STANCES[select(2, UnitClass("player"))] or {}) do
		local name = GetSpellInfo(id)
		for i = 1, GetNumShapeshiftForms() or 0 do
			local _, form, active = GetShapeshiftFormInfo(i)
			if form and form == name then
				if active then return nil end
				want = want or name
			end
		end
	end
	return want
end

local function refused(err)
	state.failed = true
	state.wanted = nil
	state.note = color(RED, WHY[err] or "The server refused (" .. tostring(err) .. "). Try again in a moment.")
end

-- The cards show the same set as the slots, with the same buffs. They are asked for only when one of the two changed.
local cards
local function loadCards()
	local now = writeSet(state.tried) .. (S.saved().raid and "+" or "")
	if now == cards then return end
	cards = now
	S.loadCards()
end

local loadItems
loadFigures = function (quiet)
	if not state.items then return end
	loadCards()
	turn = turn + 1
	local mine = turn
	local asked, key = writeSet(set()), goal().key
	J.Request("CSTG", { key, asked, goalFields() }, function (result, err)
		if mine ~= turn then return end
		if not result then
			refused(err)
			state.figures = nil
			if err == "gone" and not quiet then loadItems() end
			if err == "together" and next(state.tried) then state.tried = readSet(state.good or "=") loadFigures(true) loadRanks() end
		else
			if state.best then state.failed, state.note = nil, nil end
			if next(state.tried) then state.good = asked end
			state.figures = { goal = key }
			for _, r in ipairs(result.rows) do state.figures[r[1]] = { r[2], r[3] } end
		end
		renderAll()
	end)
end

-- What the goal comes to with each item for the slot that is open.
loadRanks = function ()
	local slot = state.open
	state.ranks = nil
	if not slot or not state.items then return end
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
				id = id, entry = r[2], slots = r[3], where = r[4], bag = r[5], bound = r[6], ammo = id:sub(1, 1) == "T", alone = r[13] == 1,
				link = ("item:%d:%d:%d:%d:%d:0:%d:%s:%d"):format(r[2], r[7], r[8], r[9], r[10], r[11], tostring(r[12]), UnitLevel("player") or 80),
			}
			if r[4] == "E" then worn[r[5]] = id end
		end
		state.items = items
		state.worn = worn
		for slot, id in pairs(state.tried) do
			if id ~= "0" and not items[id] or id == (worn[slot] or "0") then state.tried[slot] = nil end
		end
		if not next(state.tried) then state.showing = nil end -- all of it is worn now
		suggest()
		showWanted()
		loadFigures(true)
		loadRanks()
		renderAll()
	end)
end

-- Lets the server look for the best set, unless it is known: it does a little with each request, and gives back how far it got. Slots that are not locked start from what is worn, so the same gear always gives the same set. again: also when nothing changed.
local MOST_ASKED = 150
local busy -- while items are being equipped
suggest = function (again)
	if not state.items or busy or not J.serverReady then return end
	local goal = goal()
	local start, mask, have = {}, 0, {}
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
	for id, item in pairs(state.items) do table.insert(have, id .. item.link .. (item.where == "E" and item.bag or "")) end
	table.sort(have)
	local key = table.concat({ goal.key, S.saved().keepCaps == false and "0" or "1", ("%d"):format(mask), writeSet(start), table.concat(have, ";"), tostring(state.talents or 0), S.saved().target == "T" and UnitGUID("target") or "", goal.tank and GetShapeshiftForm() or "", goalFields() }, "|")
	if not again and state.bestKey == key and (state.best or state.search) then return end
	stopSearch()
	state.best, state.bestKey, state.failed, state.note, state.search = nil, key, nil, nil, goal
	local mine, asked = hunt, 0
	local function ask(set, at, idle)
		asked = asked + 1
		J.Request("CSTM", { goal.key, S.saved().keepCaps == false and "0" or "1", ("%d"):format(mask), tostring(at), tostring(idle), set, goalFields() }, function (result, err)
			if mine ~= hunt then return end
			if not result then
				state.search, state.bestKey = nil, nil
				refused(err)
				renderAll()
				return
			end
			local r = {}
			for _, row in ipairs(result.rows) do r[row[1]] = row[2] end
			if r.more == 1 and asked < MOST_ASKED then ask(tostring(r.set), r.at, r.idle) return end
			state.search = nil
			state.best = readSet(r.set)
			-- Suggestions that are shown follow the new set.
			if state.showing then state.tried = readSet(r.set) state.showing = next(state.tried) ~= nil end
			showWanted()
			loadFigures()
			loadRanks()
			renderAll()
		end)
	end
	ask(writeSet(start), 0, 0)
end

-----------------------------------------
-- equipping

-- Where in the bags or the bank an item is: its container and place there, or nil. The bag the server named comes first; a twin elsewhere will do.
local atBank = false
local bank = CreateFrame("Frame")
bank:RegisterEvent("BANKFRAME_OPENED")
bank:RegisterEvent("BANKFRAME_CLOSED")
bank:SetScript("OnEvent", function (_, event) atBank = event == "BANKFRAME_OPENED" end)
local function linkOf(link)
	local n = {}
	for v in tostring(link):match("item:([%-%d:]+)"):gmatch("%-?%d+") do table.insert(n, v) end
	return table.concat({ n[1], n[2], n[3], n[4], n[5], n[7] }, ":")
end
local function find(item)
	local bags = {}
	if item.where == "B" then
		bags[1] = item.bag
		for bag = 0, NUM_BAG_SLOTS do table.insert(bags, bag) end
	elseif atBank then
		bags[1] = item.bag == 0 and BANK_CONTAINER or NUM_BAG_SLOTS + item.bag
		table.insert(bags, BANK_CONTAINER)
		for bag = NUM_BAG_SLOTS + 1, NUM_BAG_SLOTS + NUM_BANKBAGSLOTS do table.insert(bags, bag) end
	end
	local want = linkOf(item.link)
	for _, bag in ipairs(bags) do
		for place = 1, GetContainerNumSlots(bag) or 0 do
			local link = GetContainerItemLink(bag, place)
			if link and link:find("item:", 1, true) and linkOf(link) == want then return bag, place end
		end
	end
end

-- One item into its slot. True when the game took it, false when it has to wait, nil when it can't be done.
local function wear(slot, id)
	local inv = slot + 1
	if IsInventoryItemLocked(inv) then return false end
	ClearCursor()
	if id == "0" then
		local action = EquipmentManager_UnequipItemInSlot(inv)
		return not action or EquipmentManager_RunAction(action) or nil
	end
	local item = state.items[id]
	if not item then return nil end
	if item.where == "E" then
		-- Two that change places are both there after the first.
		local there = GetInventoryItemLink("player", inv)
		if there and linkOf(there) == linkOf(item.link) then return true end
		if IsInventoryItemLocked(item.bag + 1) then return false end
		PickupInventoryItem(item.bag + 1)
	else
		local bag, place = find(item)
		if not bag then return nil end
		if select(3, GetContainerItemInfo(bag, place)) then return false end
		PickupContainerItem(bag, place)
	end
	if not CursorHasItem() then return nil end
	PickupInventoryItem(inv)
	return true
end

-- A whole set, one item after the other: first what comes off, then what changes places, the main hand before the off hand, and the ammunition last, when its weapon is there. The question about binding was asked for all of them, so the game's own for each is answered here.
local binder = CreateFrame("Frame")
binder:SetScript("OnEvent", function (_, _, slot) if busy then EquipPendingItem(slot) end end)
local function equipAll(list)
	if #list == 0 or busy then return end
	busy = true
	stopSearch()
	for _, event in ipairs({ "EQUIP_BIND_CONFIRM", "AUTOEQUIP_BIND_CONFIRM" }) do
		UIParent:UnregisterEvent(event)
		binder:RegisterEvent(event)
	end
	-- What only moves to another slot goes before what would push it into the bags.
	local function rank(x) return x.slot == AMMO and 3 or x.id == "0" and 0 or state.items[x.id] and state.items[x.id].where == "E" and 1 or 2 end
	table.sort(list, function (a, b)
		if rank(a) ~= rank(b) then return rank(a) < rank(b) end
		return a.slot < b.slot
	end)
	local at, waited, missed = 1, 0, 0
	local function finish()
		for _, event in ipairs({ "EQUIP_BIND_CONFIRM", "AUTOEQUIP_BIND_CONFIRM" }) do
			binder:UnregisterEvent(event)
			UIParent:RegisterEvent(event)
		end
		busy = nil
		if CursorHasItem() then ClearCursor() end
		if missed > 0 then J.Print(missed .. (missed == 1 and " item" or " items") .. " could not be equipped.") end
		loadItems()
	end
	local function step()
		local x = list[at]
		if not x or InCombatLockdown() then
			missed = missed + #list - at + 1
			J.After(0.7, finish) -- the answers to the last ones
			return
		end
		local done = wear(x.slot, x.id)
		if done == false and waited < 40 then waited = waited + 1
		else
			if not done then missed = missed + 1 end
			at, waited = at + 1, 0
		end
		J.After(0.1, step)
	end
	step()
	renderAll()
end

-- Asks once when something would bind.
local function equipSet(changes)
	if InCombatLockdown() then J.Print("Not in combat.") return end
	local list, binds, bank = {}, {}, 0
	for slot, id in pairs(changes) do
		local item = id ~= "0" and state.items[id]
		if item and item.where == "K" and not atBank then bank = bank + 1 else
			table.insert(list, { slot = slot, id = id })
			if item and item.bound == 2 then table.insert(binds, colored(item)) end
		end
	end
	if bank > 0 then J.Print(bank .. (bank == 1 and " item is" or " items are") .. " in your bank and can only be equipped while it is open.") end
	if #list == 0 then return end
	if #binds == 0 then equipAll(list) return end
	J.Confirm("Equipping this binds to you:\n" .. table.concat(binds, "\n"), "Equip", function () equipAll(list) end)
end

-----------------------------------------
-- a list to pick from

local picker
local function openPicker(owner, title, rows)
	if picker and picker:IsShown() and picker.owner == owner then picker:Hide() return end
	if not picker then
		picker = CreateFrame("Frame", "JournalTryGearPicker", UIParent)
		picker:SetFrameStrata("DIALOG")
		picker:SetSize(400, 340)
		picker:SetClampedToScreen(true)
		picker:EnableMouse(true)
		J.SetBox(picker, 14, 3, { 0.04, 0.04, 0.04, 0.98 }, { 0.75, 0.62, 0.35, 1 })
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
			b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
			b:SetScript("OnLeave", function () GameTooltip:Hide() end)
			return b
		end)
		picker:SetScript("OnHide", function () state.open, state.ranks = nil, nil end)
		table.insert(UISpecialFrames, "JournalTryGearPicker")
	end
	if picker:IsShown() then picker:Hide() end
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
			b:SetScript("OnClick", function (_, button)
				PlaySound("igMainMenuOptionCheckBoxOn")
				GameTooltip:Hide()
				picker:Hide()
				if button == "RightButton" and r.try then r.try() else r.pick() end
			end)
		end
		picker.empty:SetText(#list == 0 and empty or "")
		picker.area:SetContentHeight(#list * 24 + 4)
	end
	picker.fill()
	picker.area:ScrollToTop()
end

-----------------------------------------
-- a slot's list

-- The items for a slot, the best for the goal first.
local function options(slot)
	local list, ranks = {}, state.ranks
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

-- A difference with as many decimals as it takes to see it.
local function fine(diff) diff = math.abs(diff) return S.num(diff, diff < 1 and 2 or diff < 10 and 1 or 0) end
-- " (5%)": how much that is of what is worn, nothing when it is under half a percent of it.
local function share(diff, was)
	local percent = was > 0 and math.floor(math.abs(diff) / was * 100 + 0.5) or 0
	return percent > 0 and " (" .. percent .. "%)" or ""
end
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


local function plainTip(title, words)
	return function (b)
		GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
		GameTooltip:SetText(title, 1, 0.82, 0)
		GameTooltip:AddLine(words, 1, 1, 1, 1)
		GameTooltip:Show()
	end
end

local function openList(owner, slot)
	openPicker(owner, slot.name, function ()
		local out, now = {}, on(slot.id)
		for _, o in ipairs(options(slot.id)) do
			local diff = o.value and state.ranks.now and o.value - state.ranks.now
			local gain = o.item == now and "" or o.clash and color(GRAY, "Can't join") or diff and (math.abs(diff) < 0.005 and color(GRAY, "Same") or color(diff > 0 and GREEN or RED, signed(diff, fine))) or ""
			local where = o.item.where == "E" and "Worn" or color(o.item.where == "B" and BAGS or BANK, o.item.where == "B" and "Bags" or "Bank")
			table.insert(out, {
				icon = GetItemIcon(o.item.entry), name = colored(o.item), on = o.item == now,
				side = (o.item.bound == 2 and color(GREEN, "BoE  ") or "") .. (o.lost > 0 and o.item ~= now and color(RED, "loses a cap  ") or "") .. where .. (gain ~= "" and "   " .. gain or ""),
				tip = function (b) itemTooltip(b, o.item, "Click to equip it. Right-click to only try it on.") end,
				pick = function () if state.worn[slot.id] ~= o.id then equipSet({ [slot.id] = o.id }) end end,
				try = function () try(slot.id, o.id) state.showing = nil changed() end,
			})
		end
		if state.worn[slot.id] then
			table.insert(out, { icon = "Interface\\PaperDollInfoFrame\\UI-GearManager-ItemIntoBag", name = "Take it off", tip = plainTip("Take It Off", "Puts what you wear here into your bags."), pick = function () equipSet({ [slot.id] = "0" }) end })
		end
		table.insert(out, {
			icon = "Interface\\Icons\\INV_Misc_Key_03", name = state.locked[slot.id] and "Unlock this slot" or "Lock this slot", on = state.locked[slot.id],
			tip = plainTip("Lock This Slot", "Suggestions leave a locked slot as it is."),
			pick = function ()
				state.locked[slot.id] = not state.locked[slot.id] or nil
				suggest()
				renderAll()
			end,
		})
		return out, ""
	end)
	if picker:IsShown() then
		state.open = slot.id
		loadRanks()
	end
end

-----------------------------------------
-- the slots around the character

local SIZE, EDGE, GAP = 37, 12, 10
local NARROWEST, WIDEST = 240, 300 -- the character's picture
local FLYOUT = "Interface\\PaperDollInfoFrame\\UI-GearManager-FlyoutButton"
local NUDE = { [-1] = "Ammo", [0] = "Head", [1] = "Neck", [2] = "Shoulder", [3] = "Shirt", [4] = "Chest", [5] = "Waist", [6] = "Legs", [7] = "Feet", [8] = "Wrists", [9] = "Hands", [10] = "Finger", [11] = "Finger", [12] = "Trinket", [13] = "Trinket", [14] = "Chest", [15] = "MainHand", [16] = "SecondaryHand", [17] = "Ranged", [18] = "Tabard" }

local function createSlot(parent, slot)
	local b = CreateFrame("Button", nil, parent)
	local inv = slot.id + 1 -- the client's number of the slot
	b:SetSize(SIZE, SIZE)
	b.slot, b.inv = slot, inv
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
	b.count = text(b, "NumberFontNormal", "RIGHT")
	b.count:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -2, 2)
	b.lock = J.CreateLock(b, 14)
	b.lock:SetPoint("TOPRIGHT", b, "TOPRIGHT", 2, 2)
	b.cooldown = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
	b.cooldown:SetAllPoints(b)
	b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b:RegisterForDrag("LeftButton")
	-- As the game's own slots (PaperDollItemSlotButton_OnClick and _OnModifiedClick). A slot that shows a suggestion takes it or drops it.
	b:SetScript("OnClick", function (_, button)
		local suggested = state.tried[slot.id]
		local item = suggested and on(slot.id)
		if IsModifiedClick() then
			local link = item and select(2, GetItemInfo(item.link)) or not suggested and GetInventoryItemLink("player", inv)
			if J.HandleLinkClick(link) then return end
			if not suggested and IsModifiedClick("SOCKETITEM") then SocketInventoryItem(inv) end
			return
		end
		GameTooltip:Hide()
		if suggested and not CursorHasItem() then
			PlaySound("igMainMenuOptionCheckBoxOn")
			if button == "RightButton" then try(slot.id, nil) changed() else equipSet({ [slot.id] = suggested }) end
		elseif button == "RightButton" then UseInventoryItem(inv)
		else PickupInventoryItem(inv) end
	end)
	b:SetScript("OnDragStart", function () if not state.tried[slot.id] then PickupInventoryItem(inv) end end)
	b:SetScript("OnReceiveDrag", function () PickupInventoryItem(inv) end)
	b:SetScript("OnEnter", function (self)
		local item = state.tried[slot.id] and on(slot.id)
		if item then itemTooltip(self, item, "You are not wearing this. Click to equip it, or right-click to drop the suggestion.") return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		if state.tried[slot.id] then
			GameTooltip:SetText(slot.name, 1, 0.82, 0)
			GameTooltip:AddLine("Left empty by this set. Click to take off what you wear, or right-click to keep it.", 1, 1, 1, 1)
		elseif not GameTooltip:SetInventoryItem("player", inv) then GameTooltip:SetText(slot.name, 1, 0.82, 0) end
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function () GameTooltip:Hide() ResetCursor() end)
	if not slot.plain then
		-- The game's own arrow, at the side of the character.
		local a = CreateFrame("Button", nil, b)
		a:SetFrameLevel(b:GetFrameLevel() + 3)
		local normal, lit = a:CreateTexture(nil, "ARTWORK"), a:CreateTexture(nil, "HIGHLIGHT")
		local down, right = slot.side == "bottom", slot.side == "right"
		for t, from in pairs({ [normal] = 0, [lit] = 0.5 }) do
			t:SetTexture(FLYOUT)
			t:SetAllPoints(a)
			local near, far = from + 0.5, from
			if down then t:SetTexCoord(0.15625, 0.84375, near, far)
			elseif right then t:SetTexCoord(0.15625, far, 0.84375, far, 0.15625, near, 0.84375, near)
			else t:SetTexCoord(0.15625, near, 0.84375, near, 0.15625, far, 0.84375, far) end
		end
		if down then
			a:SetSize(SIZE, 14)
			a:SetPoint("TOP", b, "BOTTOM", 0, 3)
		else
			a:SetSize(14, SIZE)
			if right then a:SetPoint("RIGHT", b, "LEFT", 5, 0) else a:SetPoint("LEFT", b, "RIGHT", -5, 0) end
		end
		a:SetScript("OnClick", function () if state.items then openList(b, slot) end end)
		J.SetTooltip(a, "Everything you own that fits here, the best for your goal first.")
		b.arrow = a
	end
	return b
end

local function drawSlot(b)
	local slot, inv = b.slot, b.inv
	if slot.id == -1 then J.SetShown(b, not UnitHasRelicSlot("player")) end
	local tried = state.tried[slot.id] ~= nil
	local item = tried and on(slot.id)
	local link = not tried and GetInventoryItemLink("player", inv)
	local icon
	if tried then icon = item and GetItemIcon(item.entry) else icon = GetInventoryItemTexture("player", inv) end
	b.under:SetTexture("Interface\\PaperDoll\\UI-PaperDoll-Slot-" .. (slot.id == 17 and UnitHasRelicSlot("player") and "Relic" or NUDE[slot.id]))
	b.icon:SetTexture(icon)
	b.icon:SetDesaturated(not tried and IsInventoryItemLocked(inv) and true or false)
	local broken = not tried and GetInventoryItemBroken("player", inv)
	b.icon:SetVertexColor(broken and 0.9 or 1, broken and 0 or 1, broken and 0 or 1)
	local n = not tried and icon and GetInventoryItemCount("player", inv) or 0
	b.count:SetText(n > 1 and n or "")
	J.SetShown(b.lock, state.locked[slot.id] == true)
	local start, length, enable
	if icon and not tried then start, length, enable = GetInventoryItemCooldown("player", inv) end
	CooldownFrame_SetTimer(b.cooldown, start or 0, length or 0, enable or 0)
	-- Pink: not worn. Else the color of the item's rarity.
	local quality = link and select(3, GetItemInfo(link))
	J.SetShown(b.edge, tried or quality ~= nil and quality > 1)
	if tried then b.edge:SetVertexColor(PINK[1], PINK[2], PINK[3]) elseif quality then b.edge:SetVertexColor(J.QualityColor(quality)) end
end

-- What the ranged slot holds, when it has a look: a relic has none.
local function rangedItem()
	local item = on(17)
	if item and select(9, GetItemInfo(item.entry)) ~= "INVTYPE_RELIC" then return item end
end

-- Whether the character holds its ranged weapon: as the button on it says, else as the goal needs. The client shows one or the other, never both.
local function showsRanged()
	if not rangedItem() then return false end
	if state.ranged ~= nil then return state.ranged end
	return goal().key == "R"
end

-- What the character on the page wears, everything with a look, as model.Wear takes it: the list, then both hands when both hold something.
local function look()
	local out = {}
	local ranged = showsRanged()
	local main, off = on(MAIN), on(OFF)
	local both = not ranged and main and off
	for _, s in ipairs(SLOTS) do
		local item = on(s.id)
		local hand = s.id == MAIN or s.id == OFF
		if item and s.id ~= 1 and (s.id < 10 or s.id > 13) and (s.id ~= 17 or ranged) and not (hand and (ranged or both)) then table.insert(out, item.entry) end
	end
	-- The shirt and the tabard can't be tried, but they show.
	for _, slot in ipairs({ 4, 19 }) do
		local id = GetInventoryItemID("player", slot)
		if id then table.insert(out, 1, id) end
	end
	if both then return out, nil, main.entry, off.entry end
	return out
end


-----------------------------------------
-- the game's equipment sets, under the character

local SHOWN_SETS = 6 -- of the 10 the game keeps (Chris, 2026-12-31); Stock has the rest
-- What SaveEquipmentSet takes for an icon: a worn slot as a negative number, or a macro icon's number.
local function iconNumber(texture)
	for inv = 1, 19 do if GetInventoryItemTexture("player", inv) == texture then return -inv end end
	for i = 1, GetNumMacroIcons() do if GetMacroIconInfo(i) == texture then return i end end
	for inv = 1, 19 do if GetInventoryItemTexture("player", inv) then return -inv end end
	return 1
end

local function createSets(parent)
	local f = CreateFrame("Frame", nil, parent)
	f:SetHeight(84)
	local title = text(f, "GameFontNormal")
	title:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
	title:SetText("Equipment Manager")
	local name = text(f, nil, "RIGHT")
	name:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, -1)
	name:SetPoint("LEFT", title, "RIGHT", 10, 0)
	name:SetHeight(12)
	local picked
	local buttons = {}
	for i = 1, SHOWN_SETS do
		local b = CreateFrame("Button", nil, f)
		b:SetSize(32, 32)
		local under = b:CreateTexture(nil, "BACKGROUND")
		under:SetAllPoints(b)
		under:SetTexture("Interface\\PaperDoll\\UI-Backpack-EmptySlot")
		b.icon = b:CreateTexture(nil, "ARTWORK")
		b.icon:SetAllPoints(b)
		b.on = b:CreateTexture(nil, "OVERLAY")
		b.on:SetTexture("Interface\\Buttons\\CheckButtonHilight")
		b.on:SetBlendMode("ADD")
		b.on:SetAllPoints(b)
		b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
		b:SetScript("OnClick", function (self)
			if not self.set then return end
			PlaySound("igMainMenuOptionCheckBoxOn")
			picked = self.set
			f.Draw()
		end)
		b:SetScript("OnDoubleClick", function (self) if self.set then EquipmentManager_EquipSet(self.set) end end)
		b:SetScript("OnEnter", function (self)
			if not self.set then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetEquipmentSet(self.set)
			GameTooltip:AddLine("Double-click to equip it. Drag it to an action bar.", 0.6, 0.6, 0.6, 1)
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", function () GameTooltip:Hide() end)
		b:RegisterForDrag("LeftButton")
		b:SetScript("OnDragStart", function (self) if self.set then PickupEquipmentSetByName(self.set) end end)
		buttons[i] = b
	end
	local function button(label, tip, click)
		local b = J.CreateButton(f, label, 86, 20)
		b:SetScript("OnClick", function () PlaySound("igMainMenuOptionCheckBoxOn") click() end)
		J.SetTooltip(b, tip)
		return b
	end
	-- ignored: a set whose slots left alone stay so.
	local function save(set, icon, ignored)
		EquipmentManagerClearIgnoredSlotsForSave()
		for slot, item in ipairs(ignored and GetEquipmentSetItemIDs(ignored) or {}) do
			if item == EQUIPMENT_SET_IGNORED_SLOT then EquipmentManagerIgnoreSlotForSave(slot) end
		end
		SaveEquipmentSet(set, icon)
		EquipmentManagerClearIgnoredSlotsForSave()
		picked = set
	end
	local equip = button("Equip", "Equips the picked set.", function () if picked then EquipmentManager_EquipSet(picked) end end)
	local update = button("Save", "Makes the picked set what you wear now.", function ()
		local set = picked
		local texture = set and GetEquipmentSetInfoByName(set)
		if set then J.Confirm("Save what you wear now as \"" .. set .. "\"?", "Save", function () save(set, iconNumber(texture), set) end) end
	end)
	local new
	new = button("New Set", "Saves what you wear now as a new set. Pick its icon first, then its name.", function ()
		if GetNumEquipmentSets() >= SHOWN_SETS then J.Print("This page has room for " .. SHOWN_SETS .. " sets. The game's own window, behind Stock, keeps up to 10.") return end
		openPicker(new, "Icon of the New Set", function ()
			local rows = {}
			for _, b in ipairs(f.slots) do
				local texture = b.inv > 0 and GetInventoryItemTexture("player", b.inv)
				if texture then
					local inv = b.inv
					table.insert(rows, { icon = texture, name = b.slot.name, tip = function (row) GameTooltip:SetOwner(row, "ANCHOR_RIGHT") GameTooltip:SetInventoryItem("player", inv) GameTooltip:Show() end, pick = function ()
						J.AskText("Name of the new equipment set:", "Save", "", 16, function (typed)
							typed = strtrim(typed or "")
							if typed == "" then return end
							if GetEquipmentSetInfoByName(typed) then J.Print("You already have a set of that name.") return end
							save(typed, -inv)
						end)
					end })
				end
			end
			return rows, "You wear nothing to save."
		end)
	end)
	local delete = button("Delete", "Deletes the picked set. Its items stay where they are.", function ()
		local set = picked
		if set then J.Confirm("Delete the equipment set \"" .. set .. "\"?", "Delete", function () DeleteEquipmentSet(set) end) end
	end)
	local row = { equip, update, new, delete }

	function f.Draw()
		local width = f:GetWidth() or 0
		if width < 100 then width = 400 end
		local n, found = GetNumEquipmentSets() or 0, false
		for i, b in ipairs(buttons) do
			local set, texture
			if i <= n then set, texture = GetEquipmentSetInfo(i) end
			b.set = set
			b.icon:SetTexture(set and (texture or "Interface\\Icons\\INV_Misc_QuestionMark") or nil)
			J.SetShown(b.on, set ~= nil and set == picked)
			found = found or set ~= nil and set == picked
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", f, "TOPLEFT", (i - 1) * (width - 32) / (SHOWN_SETS - 1), -20)
		end
		if not found then picked = nil end
		name:SetText(picked or color(GRAY, n == 0 and "No sets yet" or "Pick a set"))
		local each = (width - 3 * 6) / 4
		for i, b in ipairs(row) do
			b:SetWidth(each)
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", f, "TOPLEFT", (i - 1) * (each + 6), -58)
		end
		for _, b in ipairs({ equip, update, delete }) do J.SetEnabled(b, picked ~= nil) end
	end
	function f.Pick(set) picked = set f.Draw() end
	return f
end

-----------------------------------------
-- the Suggested Set card: the goal, what the best set comes to, and, while it is shown, all that changes

-- The items that change, then the caps and the stats: { name, value, icon, item, slot, tip }.
local function changes()
	local f, items, stats = state.figures, {}, {}
	local now = set()
	for _, s in ipairs(SLOTS) do
		local id = now[s.id]
		local item = id and id ~= "0" and state.items[id]
		if item then table.insert(items, { name = colored(item), value = item.where == "K" and color(BANK, "Bank") or item.where == "B" and color(BAGS, "Bags") or color(GRAY, "Worn"), icon = GetItemIcon(item.entry), item = item })
		elseif id then table.insert(items, { name = color(GRAY, s.name .. " left empty"), value = "" }) end
	end
	local ammo = now[AMMO] and state.items[now[AMMO]]
	if ammo then table.insert(items, { name = colored(ammo), value = color(BAGS, "Bags"), icon = GetItemIcon(ammo.entry), item = ammo }) end
	if not f then return items, stats end
	local mine = goal()
	-- at: its place in the list, last without one. always: it stands there also when it stays the same.
	local function figure(key, name, tip, show, at, always)
		show = show or S.num
		local g = f["g_" .. key]
		local diff = g and change(g[1], g[2], show == S.num and fine or show, 1) or ""
		if diff == "" and not (g and always) then return end
		local value = diff == "" and color(GRAY, "Same") or diff .. (show == S.num and color(GRAY, share(g[2] - g[1], g[1])) or "")
		table.insert(stats, at or #stats + 1, { name = name, value = value, tip = tip .. "\nWorn " .. show(g[1]) .. ", with this set " .. show(g[2]) .. "." })
	end
	for key, c in pairs(S.caps) do
		local v = f["c_" .. c[1]]
		if v then
			local reached = v[2] <= 0
			table.insert(stats, { cap = true, name = S.stat(key).name .. " cap", value = reached and color(GREEN, "Reached") or color(RED, "Lost"), tip = reached and "Your worn gear is " .. S.num(v[1]) .. " rating short of it." or "This set is " .. S.num(v[2]) .. " rating short of it. Your worn gear reaches it." })
		end
	end
	table.sort(stats, function (a, b) return a.name < b.name end)
	local figures = {
		M = { "Melee DPS", "White swings of both hands together." },
		R = { "Ranged DPS", "White shots." },
		D = { "Spell Damage", "The average of your five strongest damage spells." },
		H = { healTime() == 0 and "Biggest Heal" or "Healing per Second", "On one target, " .. healUnit() .. "." },
		P = { "Physical Survival", "How much physical damage it takes to kill you." },
		S = { "Magic Survival", "How much damage it takes to kill you from the school you resist least." },
		G = { "Health Regen", "Every 5 seconds, standing out of combat." },
		N = { "Mana Regen", "Every 5 seconds while you cast nothing." },
	}
	-- What the set is for comes first, before the caps, and beside one kind of weapon the other.
	local own = figures[mine.key] or { mine.name, mine.tip }
	local other = mine.key == "R" and "M" or mine.key == "M" and "R" or nil
	figure(mine.key, own[1], own[2], nil, 1, true)
	if other then figure(other, figures[other][1], figures[other][2], nil, 2, true) end
	for _, key in ipairs({ "M", "R", "D", "H", "P", "S" }) do
		if key ~= mine.key and key ~= other then figure(key, figures[key][1], figures[key][2]) end
	end
	figure("avoid", "Attacks Avoided", "Misses, dodges, and parries from the front. Not counted in survival.", S.pct)
	for _, g in ipairs(J.StatsList) do
		for _, r in ipairs(g.rows) do
			local v = f["s_" .. r.key]
			-- A regeneration goal stands first already.
			if v and not SPEEDS[r.kind] and not (mine.key == "G" and r.key == "hpRegen" or mine.key == "N" and r.key == "mana5") then
				local function show(value) return (S.show(r, value):gsub("^%+", "")) end
				-- The list writes what is taken off with a minus: more of it goes down.
				local down = r.kind == "less"
				local diff = change(down and -v[1] or v[1], down and -v[2] or v[2], down and S.pct or show, down and -1 or betterOf(r))
				if diff ~= "" then table.insert(stats, { name = r.name, value = diff, tip = (r.tip and r.tip .. "\n" or "") .. "Worn " .. show(v[1]) .. ", with this set " .. show(v[2]) .. "." }) end
			end
		end
	end
	return items, stats
end

-- The settings that Equipment and Attributes & Skills share, in one row: whom the numbers are against, the goal, what the set keeps (for Healing the time), and the raid buffs. STATS_SETTINGS (what changed) fires after every change but the target's, which has its own (CoreTarget.lua). f:Draw() after anything they show changes; the page places f.
local ROW = 38
function J.CreateGearSettings(host)
	local f = CreateFrame("Frame", nil, host)
	local against = J.CreateTargetMenu(f, 152, true)
	against:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
	local pickGoal
	pickGoal = J.CreateDropdown(f, 126, function ()
		local menu, group = {}, nil
		for _, g in ipairs(GOALS) do
			if g.group ~= group then
				group = g.group
				table.insert(menu, { text = group, isTitle = true, notCheckable = true })
			end
			table.insert(menu, { text = g.name, checked = goal() == g, disabled = not has(g) or nil, tooltipTitle = g.name, tooltipText = g.tip, func = function ()
				S.saved().tryGoal = g.key
				J.Fire("STATS_SETTINGS", "goal")
			end })
		end
		return menu
	end)
	pickGoal:SetPoint("LEFT", against, "RIGHT", 5, 0)
	J.SetTooltip(pickGoal, function (tooltip)
		tooltip:SetText("Goal: " .. goal().name, 1, 0.82, 0)
		tooltip:AddLine(goal().tip, 1, 1, 1, 1)
	end)
	local function createCheck(title, key, ...)
		local lines = { ... }
		local check = J.CreateCheck(f, title)
		check:SetScript("OnClick", function (self)
			PlaySound(self:GetChecked() and "igMainMenuOptionCheckBoxOn" or "igMainMenuOptionCheckBoxOff")
			S.saved()[key] = self:GetChecked() and true or false
			J.Fire("STATS_SETTINGS", key)
		end)
		J.SetTooltip(check, function (tooltip)
			tooltip:SetText(title, 1, 0.82, 0)
			for _, line in ipairs(lines) do tooltip:AddLine(line, 1, 1, 1, 1) end
		end)
		return check
	end
	local keep = createCheck("Keep My Caps", "keepCaps", "The suggested set keeps every cap that your worn gear reaches against this target: hit, expertise, armor penetration, and defense. For Spell Damage only spell hit counts, or ranged hit for a hunter.")
	keep:SetPoint("LEFT", pickGoal, "RIGHT", 4, 0)
	local raid = createCheck("Assume Raid Buffs", "raid", "Counts the buffs that other players in a full raid would give you, and what they would put on the boss, where you don't have it yet. The suggestions and cards on Equipment and the caps on Attributes & Skills use it. The other numbers there stay as they are now.", "Flasks, food, and Bloodlust are not counted.")
	raid:SetPoint("LEFT", pickGoal, "RIGHT", 104, 0)
	-- Healing has no caps: its time stands there.
	local sliderName = J.UniqueName("HealTime")
	local slider = CreateFrame("Slider", sliderName, f, "OptionsSliderTemplate")
	slider:SetPoint("LEFT", pickGoal, "RIGHT", 8, 0)
	slider:SetSize(60, 16)
	slider:SetMinMaxValues(1, #TIMES)
	slider:SetValueStep(1)
	for _, part in ipairs({ "Low", "High", "Text" }) do _G[sliderName .. part]:SetText("") end
	slider.label = text(slider)
	slider.label:SetPoint("LEFT", slider, "RIGHT", 4, 0)
	slider:SetScript("OnValueChanged", function (_, value)
		local seconds = TIMES[math.floor(value + 0.5)]
		if slider.drawing or not seconds or seconds == healTime() then return end
		S.saved().healTime = seconds
		J.Fire("STATS_SETTINGS", "time")
	end)
	J.SetTooltip(slider, function (tooltip)
		tooltip:SetText("Time to Heal", 1, 0.82, 0)
		tooltip:AddLine("Burst is your biggest single heal. 5 seconds favors fast heals, 10 big ones cast again and again, and 30 gives heals over time their full length.", 1, 1, 1, 1)
		tooltip:AddLine("Mana does not count, so the set may run dry in a long fight.", 0.6, 0.6, 0.6, 1)
	end)
	f:SetSize(152 + 5 + 126 + 104 + 26 + J.TextWidth("Assume Raid Buffs"), 22)
	f.pickGoal, f.time = pickGoal, slider

	function f:Draw()
		local g = goal()
		pickGoal:SetText(g.name)
		keep:SetChecked(S.saved().keepCaps ~= false)
		raid:SetChecked(S.saved().raid == true)
		J.SetShown(keep, not g.nocaps)
		J.SetShown(slider, g.key == "H")
		slider.drawing = true
		for i, seconds in ipairs(TIMES) do if seconds == healTime() then slider:SetValue(i) end end
		slider.drawing = nil
		slider.label:SetText(healTime() == 0 and "Burst" or healTime() .. "s")
	end
	return f
end

-- Returns draw(width), which gives the card's height. One row: the settings, and the button, whose hover says what the set comes to. Under it, while a set is shown, all that changes.
local function createCard(content)
	local card = J.CreateInset(content)
	card:SetBackdropBorderColor(0.75, 0.62, 0.35, 1)
	card:SetPoint("TOPLEFT", content, "TOPLEFT", 0, 0)
	local settings = J.CreateGearSettings(card)
	settings:SetPoint("TOPLEFT", card, "TOPLEFT", 8, -8)
	card.pickGoal, card.time = settings.pickGoal, settings.time

	-- What the number rests on, or what stands beside it.
	local function beside(g)
		local f = state.figures
		if not f or f.goal ~= g.key then return {} end
		if g.avoids and f.g_avoid then
			local diff = change(f.g_avoid[1], f.g_avoid[2], S.pct, 1)
			return { "Avoids " .. S.pct(f.g_avoid[2]) .. " of attacks" .. (diff ~= "" and " (" .. diff .. ")" or "") .. color(GRAY, "  not counted in the number above") }
		end
		local names = {}
		while f["by_" .. #names + 1] do
			local by = f["by_" .. #names + 1]
			table.insert(names, (GetSpellInfo(by[1]) or "?") .. (g.key == "H" and healTime() > 0 and " x" .. by[2] or ""))
		end
		if #names == 0 then return {} end
		local mana = g.key == "H" and f.s_mana5c
		return { color(GRAY, g.key == "D" and "Average of " or "With ") .. table.concat(names, ", "), mana and color(GRAY, "Mana while casting ") .. change(mana[1], mana[2], S.num, 1) .. color(GRAY, " every 5 seconds") or nil }
	end
	-- What the set is, in words, and how many slots it changes.
	local function describe()
		local g, now = goal(), set()
		local n, loose, bank = 0, 0, 0
		for _, id in pairs(now) do
			local item = id ~= "0" and state.items[id]
			n = n + 1
			if item and item.bound == 2 then loose = loose + 1 end
			if item and item.where == "K" then bank = bank + 1 end
		end
		local said
		if busy then said = WHY.moving
		elseif state.note then said = state.note
		elseif state.search and not next(state.tried) then said = "Looking through your gear, bags, and bank..."
		elseif n == 0 then said = "What you wear is the best found."
		else said = n .. (n == 1 and " slot changes" or " slots change") .. (bank > 0 and ", " .. color(BANK, bank .. " from your bank") or "") .. (loose > 0 and ", " .. color(GREEN, loose .. " would bind to you") or "") .. "." end
		local ammo = state.figures and state.figures.ammo
		if n > 0 and ammo and ammo[1] == 0 then said = said .. " No ammunition in your bags fits this weapon, so none is counted." end
		local stance = g.tank and missingStance()
		if stance then said = said .. " " .. color(RED, "The numbers are too low until you use " .. stance .. ".") end
		local short = state.figures and state.figures.goal == g.key and state.figures.short
		if short and not state.search then said = said .. " " .. color(RED, "Your target can still crit you: " .. S.num(short[1]) .. " defense rating short.") end
		return said, n
	end

	local show = J.CreateButton(card, "Show Suggestions", 122, 22)
	show:SetPoint("TOPRIGHT", card, "TOPRIGHT", -8, -8)
	if show.SetMotionScriptsWhileDisabled then show:SetMotionScriptsWhileDisabled(true) end
	show:SetScript("OnClick", function ()
		PlaySound("igMainMenuOptionCheckBoxOn")
		if next(state.tried) then
			state.tried, state.showing = {}, nil
			changed()
			suggest() -- the last search may have been refused
		elseif state.failed then
			state.failed, state.note = nil, nil
			loadItems()
			renderAll()
		else
			state.tried, state.showing = readSet(writeSet(state.best or {})), true
			changed()
		end
	end)
	J.SetTooltip(show, function (tooltip)
		local g = goal()
		local f = state.figures and state.figures.goal == g.key and state.figures["g_" .. g.key]
		tooltip:SetText("Suggested Set: " .. g.name, 1, 0.82, 0)
		if f and not (state.search and not next(state.tried)) then
			tooltip:AddLine(S.num(f[2]) .. " " .. (g.unit or healUnit()), 1, 1, 1, 1)
			local diff = f[2] - f[1]
			if math.abs(diff) >= 0.005 then tooltip:AddLine(color(diff > 0 and GREEN or RED, signed(diff, fine) .. share(diff, f[1])) .. " compared with what you wear", 1, 1, 1, 1) end
			for _, line in ipairs(beside(g)) do tooltip:AddLine(line, 1, 1, 1, 1) end
		end
		tooltip:AddLine((describe()), 1, 1, 1, 1)
		if next(state.tried) then tooltip:AddLine("Click to go back to what you wear.", 0.6, 0.6, 0.6, 1)
		elseif state.failed then tooltip:AddLine("Click to try again.", 0.6, 0.6, 0.6, 1)
		elseif next(state.best or {}) then tooltip:AddLine("Click to see it on your character. Nothing is equipped yet, and slots with a pink edge hold what you are not wearing.", 0.6, 0.6, 0.6, 1) end
	end)
	card.show = show

	local equip = J.CreateButton(card, "Equip Suggested", 150, 24)
	J.SetTooltip(equip, "Equips the set. You are asked first if an item would bind to you. Items in your bank need your bank to be open.")
	equip:SetScript("OnClick", function ()
		PlaySound("igMainMenuOptionCheckBoxOn")
		equipSet(set())
	end)
	local note = text(card)
	local line = card:CreateTexture(nil, "ARTWORK")
	line:SetTexture(0.75, 0.62, 0.35, 0.35)
	line:SetHeight(1)
	line:SetPoint("TOPLEFT", card, "TOPLEFT", 10, -ROW)
	line:SetPoint("TOPRIGHT", card, "TOPRIGHT", -10, -ROW)
	local rows = J.CreatePool(function ()
		local f = CreateFrame("Frame", nil, card)
		f:SetHeight(18)
		f:EnableMouse(true)
		f.icon = f:CreateTexture(nil, "ARTWORK")
		f.icon:SetSize(16, 16)
		f.icon:SetPoint("LEFT", f, "LEFT", 0, 0)
		f.name, f.value = text(f), text(f, nil, "RIGHT")
		f.value:SetPoint("RIGHT", f, "RIGHT", 0, 0)
		f.name:SetHeight(12)
		f:SetScript("OnEnter", function (self)
			if self.row.item then itemTooltip(self, self.row.item) return end
			if self.row.tip then plainTip(self.row.name, self.row.tip)(self) end
		end)
		f:SetScript("OnLeave", function () GameTooltip:Hide() end)
		return f
	end)

	return card, function (width)
		local shown = next(state.tried) ~= nil
		local said, n = describe()
		settings:Draw()
		show:SetText(shown and "Cancel" or state.failed and "Try Again" or state.search and "Searching..." or "Show Suggestions")
		J.SetEnabled(show, not busy and (shown or state.failed or not state.search and n > 0) and true or false)
		if GameTooltip:IsOwned(show) then show:GetScript("OnEnter")(show) end
		rows:Reset()
		J.SetShown(line, shown)
		J.SetShown(note, shown)
		J.SetShown(equip, shown)
		local y = ROW
		if shown then
			y = y + 7
			local items, stats = changes()
			for _, part in ipairs({ { items, 2 }, { stats, width < 620 and 2 or 3 } }) do
				local list, columns = part[1], part[2]
				local each = math.floor((width - 24 - (columns - 1) * 14) / columns)
				local tall = math.ceil(#list / columns)
				for i, entry in ipairs(list) do
					local r = rows:Get()
					r.row = entry
					r:ClearAllPoints()
					r:SetPoint("TOPLEFT", card, "TOPLEFT", 12 + math.floor((i - 1) / tall) * (each + 14), -y - (i - 1) % tall * 18)
					r:SetWidth(each)
					J.SetShown(r.icon, entry.icon ~= nil)
					r.icon:SetTexture(entry.icon)
					r.value:SetText(entry.value)
					r.name:ClearAllPoints()
					r.name:SetPoint("LEFT", r, "LEFT", entry.icon and 20 or 0, 0)
					r.name:SetPoint("RIGHT", r.value, "LEFT", -6, 0)
					r.name:SetText(entry.name)
				end
				y = y + tall * 18 + (tall > 0 and 6 or 0)
			end
			note:SetText(said)
			note:ClearAllPoints()
			note:SetPoint("TOPLEFT", card, "TOPLEFT", 12, -y)
			note:SetPoint("RIGHT", card, "RIGHT", -12, 0)
			y = y + math.max(12, note:GetStringHeight() or 12) + 8
			equip:ClearAllPoints()
			equip:SetPoint("TOP", card, "TOP", 0, -y)
			J.SetEnabled(equip, not busy and not InCombatLockdown())
			y = y + 24 + 8
		end
		card:SetWidth(width)
		card:SetHeight(y)
		return y
	end
end

-----------------------------------------
-- the page

local function build(p)
	local shell = J.CreatePageBody(p)
	local body = shell.body

	-- The character between its slots, the weapons under it, then the equipment sets.
	local doll = J.CreateInset(body)
	local stage = CreateFrame("Frame", nil, doll)
	local room = J.CreateDressingRoom(stage, true)
	local model = J.CreateStand(stage, "scene")
	model:SetPoint("TOPLEFT", stage, "TOPLEFT", 4, -4)
	model:SetPoint("BOTTOMRIGHT", stage, "BOTTOMRIGHT", -4, 4)
	local slots = {}
	for _, list in ipairs({ SLOTS, EXTRAS }) do
		for _, slot in ipairs(list) do table.insert(slots, createSlot(doll, slot)) end
	end
	local corner = J.CreateGearScoreCorner(stage, model, 6, function () return "player" end, function ()
		if not next(state.tried) then return nil end
		local links = {}
		for inv = 1, 18 do if inv ~= 4 then links[inv] = GetInventoryItemLink("player", inv) end end
		for slot in pairs(state.tried) do if slot ~= AMMO then links[slot + 1] = on(slot) and on(slot).link or nil end end
		return links
	end, true)
	-- Swaps the weapons in the picture, never the gear.
	local swap = model.bar:Add(function (tip)
		tip:SetText(showsRanged() and "Show your melee weapons" or "Show your ranged weapon", 1, 0.82, 0)
		tip:AddLine("Changes only this picture. What you wear stays the same.", 1, 1, 1, true)
	end, function ()
		PlaySound("igMainMenuOptionCheckBoxOn")
		state.ranged = not showsRanged()
		renderAll()
	end)
	local sets = createSets(doll)
	sets.slots = slots

	local area = J.CreateScrollArea(body)
	local card, drawCard = createCard(area.content)
	local drawCards, drawPins = S.buildCards(area.content), S.buildPins(area.content)
	-- What the right side shows: the numbers, the character's currencies (TofuCurrencies.lua), or its titles (TofuTitleView.lua).
	local side = CreateFrame("Frame", nil, body)
	local switch = J.CreateSwitch(stage, function (key) J.Step(J.ShowEquipmentView, key) end)
	switch:SetFrameLevel(model:GetFrameLevel() + 4)
	switch:SetPoint("TOPLEFT", model, "TOPLEFT", 4, -4)
	local others = { currencies = J.CreateCurrencyView(side), titles = J.CreateTitleView(side) }
	for _, v in pairs(others) do v:SetAllPoints(side) end
	local VIEWS = { { "stats", "Stats", "The suggested set, your damage, your effective health, and your favorite stats." }, { "currencies", "Currencies", "Every badge, emblem, mark, token, and point: how many you have, where they come from, and who takes them." }, { "titles", "Titles", "Your newest titles and your favorites: put one on, or see where it comes from." } }

	local function layout()
		local height = body:GetHeight() or 0
		if height < 100 then height = 540 end
		-- The height decides how large the character is, and its race how wide the picture has to be for that; the stats get the rest.
		local FOOT, SETS = 60, 92
		local step = math.max(SIZE + 2, math.min(48, math.floor((height - 4 - EDGE - FOOT - SETS + 6) / 8)))
		local tall = 7 * step + SIZE
		local wide = math.floor(math.max(NARROWEST, math.min(WIDEST, tall * ModelViewLib.PlayerShape() + 8)))
		local width = 2 * (EDGE + SIZE + GAP) + wide
		doll:ClearAllPoints()
		doll:SetPoint("TOPLEFT", body, "TOPLEFT", 2, -2)
		doll:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", 2, 2)
		doll:SetWidth(width)
		stage:ClearAllPoints()
		stage:SetPoint("TOPLEFT", doll, "TOPLEFT", EDGE + SIZE + GAP, -EDGE)
		stage:SetSize(wide, tall)
		room(nil, wide, tall)
		local at = { left = 0, right = 0, bottom = 0 }
		local across = (width - 4 * SIZE - 3 * 12) / 2
		for _, b in ipairs(slots) do
			local where = b.slot.side
			local n = b.slot.at or at[where]
			at[where] = at[where] + 1
			b:ClearAllPoints()
			if where == "left" then b:SetPoint("TOPLEFT", doll, "TOPLEFT", EDGE, -(EDGE + n * step))
			elseif where == "right" then b:SetPoint("TOPRIGHT", doll, "TOPRIGHT", -EDGE, -(EDGE + n * step))
			else b:SetPoint("TOPLEFT", doll, "TOPLEFT", across + n * (SIZE + 12), -(EDGE + tall + 8)) end
		end
		sets:ClearAllPoints()
		sets:SetPoint("BOTTOMLEFT", doll, "BOTTOMLEFT", EDGE, 6)
		sets:SetWidth(width - 2 * EDGE)
		area:ClearAllPoints()
		side:ClearAllPoints()
		side:SetPoint("TOPLEFT", doll, "TOPRIGHT", 6, 0)
		side:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", -2, 2)
		area:SetPoint("TOPLEFT", side, "TOPLEFT", 0, 0)
		area:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", -26, 2)
		local all = body:GetWidth() or 0
		if all < 100 then all = 1180 end
		return all - width - 6 - 26 - 6
	end

	renderAll = function ()
		if not p:IsVisible() then return end
		if not shell.Ready() then return end
		-- Only the numbers wait for the items.
		local stats = view == "stats"
		if not state.items and stats then
			if state.note then shell.Say(state.note) else shell.Wait() end
			return
		end
		shell.Show()
		local width = layout()
		for _, b in ipairs(slots) do drawSlot(b) end
		model.Wear("trygear", look())
		-- The icon is what a click puts in its hands.
		local shown = showsRanged() and (on(MAIN) or on(OFF)) or rangedItem()
		swap:SetIcon(rangedItem() and (shown and GetItemIcon(shown.entry) or "Interface\\Icons\\INV_Misc_QuestionMark"))
		corner:Update()
		sets.Draw()
		switch:Set(VIEWS, view)
		J.SetShown(area, stats)
		for key, v in pairs(others) do J.SetShown(v, key == view) end
		if picker and picker:IsShown() then picker.fill() end
		if not stats then return end
		local y = drawCard(width) + 8
		y = y + drawCards(width, y) + 8
		area:SetContentHeight(y + drawPins(width, y) + 6)
	end
	S.addPage(p, function () renderAll() end)
	S.setDress({
		on = function () if not p:IsVisible() then return "0", "=" end return S.saved().raid and "1" or "0", writeSet(state.tried) end,
		item = function (inv) if state.tried[inv - 1] and p:IsVisible() then local item = on(inv - 1) return item and item.link or false end end,
	})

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
		state.tried, state.showing, state.locked, state.figures, state.good, state.note, state.failed = {}, nil, {}, nil, nil, nil, nil
		state.ranged = nil
		same("gear")
		same("auras")
		loadItems()
		cards = writeSet(state.tried) .. (S.saved().raid and "+" or "")
		if J.serverReady then S.loadAll() end
		S.tellPin()
		renderAll()
	end
	J.On("ITEM_INFO", function () if p:IsVisible() then J.Debounce("tofu-trygear-items", 0.3, renderAll) end end)
	J.On("EQUIPMENT_VIEW", function () renderAll() end)
	J.On("STATS_ABILITIES", function () if p:IsVisible() then renderAll() end end)
	local function chosen()
		if not p:IsVisible() then return end
		changed()
		suggest()
		renderAll()
	end
	J.On("STATS_TARGET", chosen)
	J.On("STATS_SETTINGS", function (what)
		if what == "goal" then state.ranged = nil end
		chosen()
	end)

	-- What only changes how a slot looks: at once, without the server.
	local eyes = CreateFrame("Frame", nil, p)
	for _, event in ipairs({ "UNIT_INVENTORY_CHANGED", "ITEM_LOCK_CHANGED", "BAG_UPDATE_COOLDOWN", "CURSOR_UPDATE", "UPDATE_INVENTORY_ALERTS", "EQUIPMENT_SETS_CHANGED", "EQUIPMENT_SWAP_FINISHED" }) do eyes:RegisterEvent(event) end
	eyes:SetScript("OnEvent", function (_, event, done, set)
		if not p:IsVisible() then return end
		if event == "CURSOR_UPDATE" then
			for _, b in ipairs(slots) do if CursorCanGoInSlot(b.inv) then b:LockHighlight() else b:UnlockHighlight() end end
		elseif event == "EQUIPMENT_SETS_CHANGED" then sets.Draw()
		elseif event == "EQUIPMENT_SWAP_FINISHED" then if done then sets.Pick(set) end
		elseif event ~= "UNIT_INVENTORY_CHANGED" or done == "player" then
			for _, b in ipairs(slots) do drawSlot(b) end
		end
	end)

	-- The bags, the bank, the worn gear, and what the numbers rest on. A buff that comes or goes changes both sides of the comparison.
	local watch = CreateFrame("Frame", nil, p)
	for _, event in ipairs({ "BAG_UPDATE", "PLAYERBANKSLOTS_CHANGED", "UNIT_INVENTORY_CHANGED", "UNIT_AURA", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_TALENT_UPDATE", "ACTIVE_TALENT_GROUP_CHANGED", "GLYPH_ADDED", "GLYPH_REMOVED", "GLYPH_UPDATED", "UPDATE_SHAPESHIFT_FORM", "PLAYER_LEVEL_UP", "SPELLS_CHANGED", "PLAYER_TARGET_CHANGED" }) do watch:RegisterEvent(event) end
	watch:SetScript("OnEvent", function (_, event, unit)
		if event == "SPELLS_CHANGED" or event == "PLAYER_TALENT_UPDATE" or event == "ACTIVE_TALENT_GROUP_CHANGED" or event == "PLAYER_LEVEL_UP" then
			S.forgetAbilities()
			state.talents = (state.talents or 0) + 1 -- the best set may be another now
		end
		if not p:IsVisible() or not J.serverReady then return end
		if event == "PLAYER_REGEN_DISABLED" then renderAll() return end
		if event:find("^UNIT_") and (unit ~= "player" or same(event == "UNIT_AURA" and "auras" or "gear")) then return end
		if event == "PLAYER_TARGET_CHANGED" and S.saved().target ~= "T" then return end
		-- What is worn has its cards, in a fight too; the bags alone don't change them.
		if event ~= "BAG_UPDATE" and event ~= "PLAYERBANKSLOTS_CHANGED" then
			J.Debounce("tofu-trygear-cards", InCombatLockdown() and 2 or 0.5, function () if p:IsVisible() then S.loadAll() end end)
		end
		if event ~= "PLAYER_REGEN_ENABLED" and InCombatLockdown() or busy then return end
		-- A new level can open items that were out of reach.
		if event == "BAG_UPDATE" or event == "PLAYERBANKSLOTS_CHANGED" or event == "UNIT_INVENTORY_CHANGED" or event == "PLAYER_LEVEL_UP" or event == "SPELLS_CHANGED" or event == "PLAYER_REGEN_ENABLED" then
			J.Debounce("tofu-trygear-bags", 0.7, function ()
				if not p:IsVisible() or busy then return end
				state.note, state.failed = nil, nil
				loadItems()
			end)
		else
			J.Debounce("tofu-trygear-numbers", 0.7, function ()
				if not p:IsVisible() or busy then return end
				state.note, state.failed = nil, nil
				loadFigures()
				loadRanks()
				suggest()
				renderAll()
			end)
		end
	end)
	J.On("READY", function () if p:IsVisible() then p.Open() end end)
	J.TryGear = { state = state, slots = slots, model = model, swap = swap, writeSet = writeSet, pickGoal = card.pickGoal, show = card.show, time = card.time, sets = sets } -- tools/try_gear_test.lua
end

Journal.TofuTab("trygear", {
	enabled = true,
	icon = "Interface\\Icons\\INV_Chest_Plate04",
	build = build,
	onShow = function (p) if p.Open then p.Open() end end,
	onHide = function ()
		stopSearch()
		state.wanted = nil
		state.bestKey = state.best and state.bestKey or nil
		if picker then picker:Hide() end
		S.leave()
	end,
})

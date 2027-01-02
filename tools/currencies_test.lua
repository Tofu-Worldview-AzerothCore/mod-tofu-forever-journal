-- Equipment's Currencies view (TofuCurrencies.lua) on the smoke test's stand-in for the game with a client's currency list: the switch, the columns, closed headings, the backpack and its limit of three, where a currency comes from and who takes it, honor and arena points, and every link that leads here. Run: lua tools/currencies_test.lua addon/Journal
local dir = arg and arg[1] or "addon/Journal"
arg = { dir }
local function read(path) local f = assert(io.open(path)) local s = f:read("*a") f:close() return s end
local source = read("tools/addon_smoke_test.lua")
local function put(old, new)
	local a, b = source:find(old, 1, true)
	assert(a, "addon_smoke_test.lua no longer has: " .. old)
	source = source:sub(1, a - 1) .. new .. source:sub(b + 1)
end
put('\telseif cmd:find("^CST") then', '\telseif cmd == "CSTI" or cmd == "VND" or cmd == "VNDM" or cmd == "EMB" then\n\t\tCURRENCY(cmd, req, args, list)\n\telseif cmd:find("^CST") then')
local first = assert(source:find('\nstep("raids tab', 1, true), "addon_smoke_test.lua no longer has its raids step")
source = source:sub(1, first) .. [==[
CHECK({ step = step, tick = tick, find = find, findAll = findAll, textShown = textShown, buttonShown = buttonShown, fire = fire, errors = function () return errors end })
]==]
date = date or os.date
local asked = {}
function CURRENCY(cmd, req, args, list)
	asked[cmd] = table.concat(args, ":", 3)
	if REFUSE then return end
	if cmd == "CSTI" then list(cmd, req, "0", {}) return end
	if cmd == "VNDM" then list(cmd, req, "ok:Dalaran (40%2C 35):" .. (NOMAP and "0:0:0" or "4395:401:352"), {}) return end
	list(cmd, req, "1", cmd == "VND" and { "V,1,35494,15,1,Dalaran,Arcanist Miluria,Emblem of Triumph Quartermaster", "G,47729,47241,4,4,0,11,245,80,0,0,0,15,47241*35,0,0,0,0,0,1,0,Bloodshed Band", "G,47730,47241,4,4,0,11,245,80,0,0,0,15,47241*35,0,0,0,0,0,1,0,Other Band" }
		or { "I,47241,650,255,3,9,9,15,255,-,Trial of the Champion", "I,47241,649,255,5,3,3,15,255,-,Trial of the Crusader", "Q,47241,24789,2,D,0,Daily Heroic Random (Nth)", "Q,47241,24790,2,D,0,Another Daily", "Q,47241,24580,5,W,0,A Weekly" })
end

-- The client's list, as GetCurrencyListInfo gives it: what is under a closed heading is not in it.
local LIST = {
	{ header = "Dungeon and Raid", open = true }, { item = 47241, count = 40 }, { item = 40752, count = 3 },
	{ header = "Player vs. Player", open = false }, { points = 2, item = 43308, count = 1200 }, { points = 1, item = 43307, count = 7 }, { item = 20558, count = 5 },
}
local function shown()
	local out, open = {}, true
	for _, x in ipairs(LIST) do
		if x.header then open = x.open table.insert(out, x) elseif open then table.insert(out, x) end
	end
	return out
end
local bars, said, linked = 0, nil, nil

function CHECK(t)
	local J, tick, find, textShown = Journal, t.tick, t.find, t.textShown
	function GetCurrencyListSize() return #shown() end
	function GetCurrencyListInfo(i)
		local x = shown()[i]
		return x.header or "x", x.header and 1 or nil, x.open and 1 or nil, x.unused, x.watched, x.count, x.points or 0, "icon", x.item
	end
	function ExpandCurrencyList(i, on) shown()[i].open = on == 1 end
	function SetCurrencyBackpack(i, on) shown()[i].watched = on == 1 and 1 or nil end
	function SetCurrencyUnused(i, on) shown()[i].unused = on == 1 and 1 or nil end
	function GetHonorCurrency() return 1200 end
	function GetArenaCurrency() return 7 end
	function BackpackTokenFrame_Update() bars = bars + 1 end
	function ManageBackpackTokenFrame() end
	-- the character beside the view, with nothing on
	EQUIPMENT_SET_IGNORED_SLOT = 1
	for _, name in ipairs({ "GetInventoryItemLink", "GetInventoryItemTexture", "GetInventoryItemBroken", "IsInventoryItemLocked", "CooldownFrame_SetTimer", "ResetCursor", "CursorHasItem", "GetEquipmentSetInfo", "GetEquipmentSetInfoByName" }) do _G[name] = function () end end
	GetInventoryItemCount = function () return 0 end
	GetInventoryItemCooldown = function () return 0, 0, 1 end
	UnitHasRelicSlot = function () return false end
	GetNumEquipmentSets = function () return 0 end
	TOO_MANY_WATCHED_TOKENS = "You may only watch %d currencies at a time."
	UIErrorsFrame = { AddMessage = function (_, text) said = text end }
	local shift, chat = false, false
	function IsModifiedClick() return shift end
	function ChatEdit_GetActiveWindow() return chat or nil end
	function ChatEdit_InsertLink(link) linked = link return true end
	local bag = { [47241] = 40, [40752] = 3, [20558] = 5 }
	GetItemCount = function (item) return bag[item] or 0 end
	local function eq(got, want) assert(got == want, "got: " .. tostring(got) .. "\nwant: " .. tostring(want)) end
	local function entry(item) return J.CurrencyOf(item) end
	local function rows() local out = {} for _, b in ipairs(t.findAll(function (f) return rawget(f, "watch") and rawget(f, "entry") and f:IsVisible() end)) do table.insert(out, b) end return out end
	local function row(item) return find(function (f) return rawget(f, "watch") and rawget(f, "entry") == entry(item) and f:IsVisible() end) end
	local function tick3(item, on) local b = row(item) b.watch:SetChecked(on) b.watch:GetScript("OnClick")(b.watch) end
	local function press(b) assert(b, "no such control") b:GetScript("OnClick")(b) tick(1) end
	local function open(item) return row(item) and row(item).band:IsShown() and true or false end
	local function there() return J.view.section == "trygear" and J.CurrenciesShown() and #rows() == 25 end
	local function on(item) return J.OpenCurrency(item) and (tick(1) or true) and there() and open(item) end
	local function line(name) return find(function (f) local o = rawget(f, "line") return type(o) == "table" and tostring(o.name):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub(" ?|T.-|t", "") == name and f:IsVisible() end) end
	local function fold(key) return find(function (f) return rawget(f, "fold") == key and f:IsVisible() end) end
	local function head(key) return find(function (f) local c = rawget(f, "column") return type(c) == "table" and c.key == key and f:IsVisible() end) end
	local function part(key) return find(function (f) return rawget(f, "key") == key and rawget(f, "text") and f:IsVisible() and f.on ~= nil end) end
	-- the order the list stands in, by where each row was put
	local function order()
		local list = rows()
		local function y(b) local _, _, _, _, v = b:GetPoint(1) return v or 0 end
		table.sort(list, function (a, b) return y(a) > y(b) end)
		return list
	end

	local made, makeRow = {}, J.CreateEntryRow
	function J.CreateEntryRow(b) made[b] = (made[b] or 0) + 1 return makeRow(b) end

	t.step("Equipment opens on the numbers, and the switch shows the currencies", function ()
		J.state = 18
		J.OpenSection("trygear") tick(1)
		assert(not J.CurrenciesShown() and #rows() == 0, "it opened on the currencies")
		assert(not J.OpenSection("currencies"), "the sub-tab is still there")
		J.ShowCurrencies(true) tick(1)
		assert(there(), "the list isn't there")
		press(part("stats"))
		assert(#rows() == 0 and not J.CurrenciesShown(), "the numbers didn't come back")
		press(part("currencies"))
		assert(there())
		Journal.Back() tick(1)
		assert(not J.CurrenciesShown(), "Back doesn't lead to the numbers")
		Journal.Forward() tick(1)
		assert(there(), "Forward doesn't lead to the currencies")
	end)
	t.step("every currency, with what the client has under a closed heading", function ()
		assert(on(47241), "it didn't open on the Emblem of Triumph")
		eq(asked.EMB, "47241") eq(asked.VND, "T:47241")
		assert(entry(43308).known and entry(20558).known and entry(40752).known, "what was under the closed heading is unknown")
		assert(not entry(49426).known and entry(49426).count == 0, "an emblem never had")
		eq(entry(43308).count, 1200) eq(entry(47241).count, 40)
		eq(entry(37742), nil)
		for _, item in ipairs({ 47241, 43308 }) do assert(row(item).watch:IsEnabled() ~= false and row(item).watch:IsEnabled() ~= 0, "gray") end
		local off = row(49426).watch:IsEnabled()
		assert(not off or off == 0, "the box of one never had can be ticked")
	end)
	t.step("each row is made once, and a padlock shows only for a stage", function ()
		for b, n in pairs(made) do
			eq(n, 1)
			local e = rawget(b, "entry")
			if e then eq(b.lock:IsShown() and true or false, J.StageLocked(e.era) and true or false) end
		end
		assert(made[row(47241)], "the list's rows aren't core's")
	end)
	t.step("the columns sort", function ()
		local last = 0
		for _, b in ipairs(order()) do assert(b.entry.source.order >= last, "not by source") last = b.entry.source.order end
		eq(row(44990).from:GetText(), "PvE") eq(row(20558).from:GetText(), "PvP") eq(row(43016).from:GetText(), "Other")
		press(head("amount"))
		eq(order()[1].entry, entry(43308)) eq(order()[2].entry, entry(47241))
		press(head("amount"))
		eq(order()[1].entry.count, 0)
		press(head("name"))
		eq(order()[1].entry.name, "Arena Points")
		for _, item in ipairs({ 20558, 20559, 20560, 29024, 42425, 47395, 43589 }) do assert(entry(item).name:find("^Mark of Honor: "), entry(item).name) end
		eq(entry(24579).name, "Mark of Honor Hold")
		press(head("earned"))
		eq(order()[1].entry, entry(43308)) eq(order()[2].entry, entry(47241))
		eq(row(47241).earned:GetText(), J.FormatDate(1767000000))
		assert(row(20558).earned:GetText():find("-", 1, true), "a date for one never seen coming in")
		press(head("source"))
	end)
	t.step("the backpack shows three at most, through the game's own setting", function ()
		tick3(47241, true) tick3(43308, true) tick3(20558, true)
		eq(LIST[2].watched, 1) eq(LIST[5].watched, 1) eq(LIST[7].watched, 1)
		assert(bars == 3, "the backpack wasn't drawn again")
		local function counted(text)
			local h, said = head("backpack"), ""
			local add = GameTooltip.AddLine
			GameTooltip.AddLine = function (_, text) said = said .. tostring(text) end
			h:GetScript("OnEnter")(h)
			GameTooltip.AddLine = add
			assert(said:find(text, 1, true), "the count: " .. said)
		end
		counted("3 of 3")
		tick3(40752, true)
		eq(said, "You may only watch 3 currencies at a time.")
		eq(LIST[3].watched, nil)
		assert(not row(40752).watch:GetChecked(), "the refused box stays ticked")
		press(head("backpack"))
		for i = 1, 3 do assert(order()[i].entry.watched, "the shown ones aren't first") end
		press(head("source"))
		tick3(20558, false)
		eq(LIST[7].watched, nil)
		counted("2 of 3")
	end)
	t.step("shift: the backpack, or a link while a chat line is open", function ()
		shift = true
		press(row(40752))
		eq(LIST[3].watched, 1)
		chat, linked = true, nil
		press(row(40752))
		assert(linked, "no link") eq(LIST[3].watched, 1)
		assert(not open(40752), "Shift opened it")
		shift, chat = false, false
		tick3(40752, false)
	end)
	t.step("a click opens and closes one, and several stay open", function ()
		press(row(40752))
		assert(open(40752) and open(47241), "both should be open")
		press(row(40752))
		assert(not open(40752) and open(47241))
	end)
	t.step("the sources by kind, and where each leads", function ()
		local known = J.Instance
		J.Instance = function (id) return id == 649 and { raid = true } or known(id) end
		assert(on(47241))
		assert(fold("47241/from") and fold("47241/vendors"), "no Sources or Vendors")
		for _, kind in ipairs({ "Daily Quests", "Weekly Quests", "Dungeons", "Raids" }) do assert(line(kind), "no " .. kind) end
		assert(not line("Monthly Quests") and not line("Another Daily"), "a kind without any, or one that starts open")
		press(line("Daily Quests"))
		assert(line("Another Daily") and line("Daily Heroic Random (Nth)") and not line("A Weekly"))
		local went
		local quest, inst = Journal.OpenQuest, J.OpenInstance
		Journal.OpenQuest = function (id) went = id end
		press(line("Another Daily")) eq(went, 24790)
		Journal.OpenQuest = quest
		press(line("Raids")) press(line("Dungeons"))
		J.OpenInstance = function (id) went = id end
		press(line("Trial of the Crusader")) eq(went, 649)
		press(line("Trial of the Champion")) eq(went, 650)
		J.OpenInstance = inst
		press(line("Daily Quests"))
		assert(not line("Another Daily"), "it doesn't close")
		press(fold("47241/from"))
		assert(not line("Raids"), "Sources doesn't close")
		press(fold("47241/from"))
		press(line("Everything it buys"))
		eq(J.view.section, "emblems")
		J.Instance = known
		Journal.Back() tick(1)
		assert(there() and open(47241), "Back doesn't lead to the open currency")
	end)
	t.step("a vendor opens the map where it stands", function ()
		local spot
		local real = J.OpenExploreSpot
		J.OpenExploreSpot = function (zone, s) spot = s spot.zone = zone end
		press(line("Arcanist Miluria"))
		eq(asked.VNDM, "T:47241:35494:Dalaran")
		eq(spot.zone, 4395) eq(spot.x, 0.401) eq(spot.y, 0.352) eq(spot.name, "Arcanist Miluria")
		spot, NOMAP = nil, true
		press(line("Arcanist Miluria"))
		eq(spot, nil)
		NOMAP = nil
		J.OpenExploreSpot = real
	end)
	t.step("every vendor shows with its state, and the view picks the side", function ()
		local function plain(s) return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
		local function why(v) return table.concat(J.VendorWhy(v), " ") end
		local horde = { why = 0, faction = "H", talk = true, reason = "vb*2*2", zone = "Grizzly Hills", name = "Purkom", era = 0, ends = 0 }
		local alliance = { why = 1, faction = "A", talk = false, reason = "vb*1*2", zone = "Grizzly Hills", name = "Adams", era = 0, ends = 0 }
		local never = { why = 3, talk = true, reason = "never", zone = "", name = "Nobody", era = 0, ends = 0 }
		eq(plain(J.VendorTag(horde)), "There now") eq(plain(J.VendorTag(alliance)), "Not there now") eq(plain(J.VendorTag(never)), "Unreachable")
		eq(plain(J.VendorTag({ why = 2, reason = "season*5*8" })), "Gone") eq(plain(J.VendorTag({ why = 2, reason = "-", ends = 13 })), "Gone since stage 13")
		eq(why(alliance), "Only there while the Alliance holds Venture Bay. The Horde holds it now.")
		eq(why(never), "Never placed: it was never added to the game.")
		eq(why({ why = 2, reason = "season*5*8" }), "Arena season 5 is over. Season 8 is running.")
		eq(J.VendorRow("T", 37836, never).click, nil) assert(J.VendorRow("T", 37836, alliance).click)
		local chosen = J.MasterView()
		assert(on(37836))
		assert(J.ViewsOf("trygear"), "no view button on Currencies")
		for view, shows in pairs({ E = "111", H = "101", A = "011", C = "101" }) do
			J.SetMasterView(view) tick(1)
			local got = ""
			for _, v in ipairs({ horde, alliance, never }) do got = got .. (J.VendorShown(v, "trygear") and "1" or "0") end
			eq(view .. got, view .. shows)
		end
		J.SetMasterView(chosen) tick(1)
		J.ShowCurrencies(false) tick(1)
		assert(not J.ViewsOf("trygear"), "the numbers have one view")
		J.ShowCurrencies(true) tick(1)
	end)
	t.step("a token the game keeps in the bags", function ()
		asked = {}
		assert(on(28558))
		eq(asked.EMB, nil) eq(asked.VND, "T:28558")
		assert(textShown("Bosses in Auchindoun"), "where it comes from")
		local b = row(28558).watch:IsEnabled()
		assert(not b or b == 0, "it can be ticked")
	end)
	t.step("honor and arena points: the cap, and their own vendors", function ()
		asked = {}
		assert(on(J.HONOR))
		eq(asked.EMB, nil) eq(asked.VND, nil)
		assert(textShown("Raider Bork") and textShown("The most you can hold"), "honor's vendors or cap")
		press(line("Raider Bork")) -- the stand-in sends no place: it says where in chat
		assert(on(J.ARENA))
		assert(textShown("Nargle Lashcord"), "arena's vendors")
	end)
	t.step("a server that doesn't answer is asked again", function ()
		REFUSE = true
		assert(on(29434)) tick(40)
		REFUSE = false
		assert(textShown("couldn't be loaded"), "it doesn't say so")
		asked = {}
		press(row(29434)) press(row(29434))
		eq(asked.VND, "T:29434")
		assert(not textShown("couldn't be loaded"))
		asked = {}
		J.state = 17
		on(47241)
		assert(asked.VND, "a new stage doesn't ask again")
		J.state = 18
	end)
	t.step("links from everywhere", function ()
		local link = J.CollectionLink(44990)
		assert(link and link.tip:find("Currencies", 1, true))
		link.open() tick(1)
		assert(there() and open(44990))
		J.OpenSection("dungeons", true) tick(1)
		assert(J.CurrencyClick(20558)) tick(1)
		assert(there() and open(20558))
		assert(not J.CurrencyClick(47729), "an item that is no currency")
		J.OpenSection("dungeons", true)
		J.Pvp.OpenCurrency(J.ARENA)() tick(1)
		assert(there() and open(J.ARENA))
		-- the backpack's own buttons, once the game has loaded their code
		J.frame:Hide() tick(1)
		assert(not J.CurrenciesShown(), "it doesn't start over")
		BackpackTokenButton_OnClick = BackpackTokenButton_OnClick or function () end
		t.fire("ADDON_LOADED", "Blizzard_TokenUI")
		BackpackTokenButton_OnClick({ itemID = 47241, extraCurrencyType = 0 }, "LeftButton") tick(1)
		assert(J.frame:IsShown() and there() and open(47241), "the backpack's button")
		assert(not open(44990), "what was open before the Journal closed still is")
		J.frame:Hide() shift = true
		BackpackTokenButton_OnClick({ itemID = 47241 }, "LeftButton") tick(1)
		assert(not J.frame:IsShown(), "Shift opened it")
		shift = false
	end)
	t.step("the Currency key and the Stock button", function ()
		J.TofuRedirectOpen("currency") tick(1)
		assert(there(), "the key")
		J.TofuRedirectOpen("currency")
		assert(not J.frame:IsShown(), "the key doesn't close it")
		local opens
		CharacterFrame = CharacterFrame or CreateFrame("Frame")
		TokenFrame = CreateFrame("Frame") TokenFrame:Hide()
		PaperDollFrame = CreateFrame("Frame") PaperDollFrame:Hide()
		local old = ToggleCharacter
		ToggleCharacter = function (tab) opens = tab end
		on(47241)
		press(t.buttonShown("Stock"))
		eq(opens, "TokenFrame")
		J.OpenSection("trygear") tick(1)
		press(t.buttonShown("Stock"))
		eq(opens, "PaperDollFrame")
		ToggleCharacter = old
	end)
	print(t.errors() == 0 and "currencies test OK" or "currencies test FAILED")
end
assert(load(source, "addon_smoke_test.lua"))()

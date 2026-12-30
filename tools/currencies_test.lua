-- Currencies (TofuCurrencies.lua) on the smoke test's stand-in for the game with a client's currency list: what is held, closed headings, the backpack and its limit of three, unused, where a currency comes from and who takes it, honor and arena points, and every link that leads here. Run: lua tools/currencies_test.lua addon/Journal
local dir = arg and arg[1] or "addon/Journal"
arg = { dir }
local function read(path) local f = assert(io.open(path)) local s = f:read("*a") f:close() return s end
local source = read("tools/addon_smoke_test.lua")
local function put(old, new)
	local a, b = source:find(old, 1, true)
	assert(a, "addon_smoke_test.lua no longer has: " .. old)
	source = source:sub(1, a - 1) .. new .. source:sub(b + 1)
end
put('\telseif cmd == "GEAR" then', '\telseif cmd == "VND" or cmd == "VNDM" or cmd == "EMB" then\n\t\tCURRENCY(cmd, req, args, list)\n\telseif cmd == "GEAR" then')
local first = assert(source:find('\nstep("raids tab', 1, true), "addon_smoke_test.lua no longer has its raids step")
source = source:sub(1, first) .. [==[
CHECK({ step = step, tick = tick, find = find, findAll = findAll, textShown = textShown, buttonShown = buttonShown, fire = fire, errors = function () return errors end })
]==]
date = date or os.date
local asked = {}
function CURRENCY(cmd, req, args, list)
	asked[cmd] = table.concat(args, ":", 3)
	if REFUSE then return end
	if cmd == "VNDM" then list(cmd, req, "ok:Dalaran (40%2C 35)", {}) return end
	list(cmd, req, "1", cmd == "VND" and { "V,1,35494,15,1,Dalaran,Arcanist Miluria,Emblem of Triumph Quartermaster", "G,47729,47241,4,4,0,11,245,80,0,0,0,15,47241*35,0,0,0,0,0,1,0,Bloodshed Band", "G,47730,47241,4,4,0,11,245,80,0,0,0,15,47241*35,0,0,0,0,0,1,0,Other Band" }
		or { "I,47241,650,255,3,9,9,15,255,-,Trial of the Crusader", "Q,47241,24789,2,D,0,Daily Heroic Random (Nth)" })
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
	TOO_MANY_WATCHED_TOKENS = "You may only watch %d currencies at a time."
	UIErrorsFrame = { AddMessage = function (_, text) said = text end }
	local shift, chat = false, false
	function IsModifiedClick() return shift end
	function ChatEdit_GetActiveWindow() return chat or nil end
	function ChatEdit_InsertLink(link) linked = link return true end
	local bag = { [47241] = 40, [40752] = 3, [20558] = 5 }
	GetItemCount = function (item) return bag[item] or 0 end
	local function page() return find(function (f) return type(rawget(f, "Page")) == "table" and f.Page.key == "currencies" end).Page end
	local function eq(got, want) assert(got == want, "got: " .. tostring(got) .. "\nwant: " .. tostring(want)) end
	local function entry(item) return J.CurrencyOf(item) end
	local function row(item) return find(function (f) return rawget(f, "watch") and rawget(f, "entry") == entry(item) and f:IsVisible() end) end
	local function tick3(item, on) local b = row(item) b.watch:SetChecked(on) b.watch:GetScript("OnClick")(b.watch) end
	local function on(item) return J.OpenCurrency(item) and (tick(1) or true) and J.view.section == "currencies" and page().picked == entry(item) end

	local made, makeRow = {}, J.CreateEntryRow
	function J.CreateEntryRow(b) made[b] = (made[b] or 0) + 1 return makeRow(b) end

	t.step("every currency, with what the client has under a closed heading", function ()
		J.state = 18
		assert(on(47241), "it didn't open on the Emblem of Triumph")
		eq(asked.EMB, "47241") eq(asked.VND, "T:47241")
		page().OpenRow("all") tick(1)
		eq(#page().entries, 25)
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
	t.step("the backpack shows three at most, through the game's own setting", function ()
		tick3(47241, true) tick3(43308, true) tick3(20558, true)
		eq(LIST[2].watched, 1) eq(LIST[5].watched, 1) eq(LIST[7].watched, 1)
		assert(bars == 3, "the backpack wasn't drawn again")
		assert(textShown("3 of 3"), "the strip")
		tick3(40752, true)
		eq(said, "You may only watch 3 currencies at a time.")
		eq(LIST[3].watched, nil)
		assert(not row(40752).watch:GetChecked(), "the refused box stays ticked")
		tick3(20558, false)
		eq(LIST[7].watched, nil)
		assert(textShown("2 of 3"), "the strip after one went")
	end)
	t.step("shift: the backpack, or a link while a chat line is open", function ()
		shift = true
		row(40752):GetScript("OnClick")(row(40752))
		eq(LIST[3].watched, 1)
		chat, linked = true, nil
		row(40752):GetScript("OnClick")(row(40752))
		assert(linked, "no link") eq(LIST[3].watched, 1)
		shift, chat = false, false
		tick3(40752, false)
	end)
	t.step("unused ones stand apart", function ()
		page().ShowEntry(entry(40752)) tick(1)
		local c = find(function (f) return rawget(f, "set") and f.label and f.label:GetText() == "Unused" and f:IsVisible() end)
		c:SetChecked(true) c:GetScript("OnClick")(c) tick(1)
		eq(LIST[3].unused, 1)
		page().OpenAt("kind", "unused") tick(1)
		eq(#page().entries, 1) eq(page().entries[1], entry(40752))
		SetCurrencyUnused(3, 0)
	end)
	t.step("where it comes from and who takes it", function ()
		assert(on(47241))
		for _, text in ipairs({ "Trial of the Crusader", "Daily quest", "Arcanist Miluria", "Emblem of Triumph Quartermaster", "Dalaran" }) do assert(textShown(text), "not there: " .. text) end
		eq(#t.findAll(function (f) return f.__kind == "Button" and f.__text == "Map" and f:IsVisible() end), 0)
		local function link(name) return find(function (f) local o = rawget(f, "line") return type(o) == "table" and o.name == name and f:IsVisible() end) end
		asked.VNDM = nil
		link("Arcanist Miluria"):GetScript("OnClick")(link("Arcanist Miluria")) tick(1)
		eq(asked.VNDM, "T:47241:35494")
		local b = link("Trial of the Crusader")
		local went
		local old = J.OpenInstance
		J.OpenInstance = function (id) went = id end
		b:GetScript("OnClick")(b)
		J.OpenInstance = old
		eq(went, 650)
		b = link("Everything it buys")
		b:GetScript("OnClick")(b) tick(1)
		eq(J.view.section, "emblems")
	end)
	t.step("a token the game keeps in the bags", function ()
		asked = {}
		assert(on(28558))
		eq(asked.EMB, nil) eq(asked.VND, "T:28558")
		assert(textShown("in your bags as an item") and textShown("Bosses in Auchindoun"), "why it can't go on the backpack")
	end)
	t.step("honor and arena points: the cap, and their own vendors", function ()
		asked = {}
		assert(on(J.HONOR))
		eq(asked.EMB, nil) eq(asked.VND, nil)
		assert(textShown("Raider Bork") and textShown("1,200 / "), "honor's vendors or cap")
		assert(on(J.ARENA))
		assert(textShown("Nargle Lashcord"), "arena's vendors")
	end)
	t.step("a server that doesn't answer is asked again", function ()
		REFUSE = true
		assert(on(29434)) tick(40)
		REFUSE = false
		assert(textShown("couldn't be loaded"), "it doesn't say so")
		asked = {}
		on(40753) on(29434)
		eq(asked.VND, "T:29434")
		J.state = 17
		page().Open() on(40753)
		eq(asked.VND, "T:40753")
		J.state = 18
	end)
	t.step("the Filter, the search, and the other order", function ()
		page().OpenAt("expansion", "e3") tick(1)
		for _, e in ipairs(page().entries) do eq(e.expansion, 3) end
		page().OpenRow("all")
		J.SetFilterShown("currencies", "none", false) tick(1)
		eq(#page().entries, 5)
		assert(on(49426), "a link to one the Filter hides")
		J.ResetFilters("currencies")
	end)
	t.step("links from everywhere", function ()
		local link = J.CollectionLink(44990)
		assert(link and link.tip:find("Currencies", 1, true))
		link.open() tick(1)
		eq(page().picked, entry(44990))
		J.OpenSection("dungeons", true) tick(1)
		assert(J.CurrencyClick(20558)) tick(1)
		eq(page().picked, entry(20558))
		assert(not J.CurrencyClick(47729), "an item that is no currency")
		J.OpenSection("dungeons", true)
		J.Pvp.OpenCurrency(J.ARENA)() tick(1)
		eq(page().picked, entry(J.ARENA))
		-- the backpack's own buttons, once the game has loaded their code
		linked = nil
		J.frame:Hide()
		BackpackTokenButton_OnClick = BackpackTokenButton_OnClick or function () end
		t.fire("ADDON_LOADED", "Blizzard_TokenUI")
		BackpackTokenButton_OnClick({ itemID = 47241, extraCurrencyType = 0 }, "LeftButton") tick(1)
		assert(J.frame:IsShown() and page().picked == entry(47241), "the backpack's button")
		J.frame:Hide() shift = true
		BackpackTokenButton_OnClick({ itemID = 47241 }, "LeftButton") tick(1)
		assert(not J.frame:IsShown(), "Shift opened it")
		shift = false
	end)
	t.step("the Currency key and the Stock button", function ()
		J.TofuRedirectOpen("currency") tick(1)
		eq(J.view.section, "currencies")
		J.TofuRedirectOpen("currency")
		assert(not J.frame:IsShown(), "the key doesn't close it")
		local opened
		CharacterFrame = CharacterFrame or CreateFrame("Frame")
		TokenFrame = CreateFrame("Frame") TokenFrame:Hide()
		local old = ToggleCharacter
		ToggleCharacter = function (tab) opened = tab end
		on(47241)
		local b = t.buttonShown("Stock")
		b:GetScript("OnClick")(b)
		eq(opened, "TokenFrame")
		ToggleCharacter = old
	end)
	print(t.errors() == 0 and "currencies test OK" or "currencies test FAILED")
end
assert(load(source, "addon_smoke_test.lua"))()

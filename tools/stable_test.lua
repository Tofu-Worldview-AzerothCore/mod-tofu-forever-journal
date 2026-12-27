-- The Stable sub-tab (TofuCollectStable.lua) on the smoke test's stand-in for the game, as a hunter: every hunter of the account on the views that show them and what each lets you do, the message for a character that is no hunter, a pet taken from another hunter and what bars it, the five stock pets and the stored ones, every move's message and what the page does with its answer, talents by family, why a move is refused, the looks in each view, every order of Organize, the search, the filter, the eagles, an older server without them, and Back. Its own fake server keeps the pets, so a move changes the next list. Run: lua tools/stable_test.lua addon/Journal (Lua 5.3 or later); expected: stable test OK.
local dir = arg and arg[1] or "addon/Journal"
arg = { dir }
local function read(path) local f = assert(io.open(path)) local s = f:read("*a") f:close() return s end
local source = read("tools/addon_smoke_test.lua")
-- Its own answers in place of the smoke test's.
local a = assert(source:find('\n\telseif cmd == "STB" then', 1, true), "addon_smoke_test.lua no longer answers STB")
local b = assert(source:find('\n\telseif cmd == "BTY" then', a, true), "addon_smoke_test.lua no longer answers BTY after STB")
source = source:sub(1, a) .. [==[
	elseif cmd:sub(1, 3) == "STB" then
		STABLE(cmd, req, args, list, reply)]==] .. source:sub(b)
local plain = source
source = source:gsub('function UnitClass%(%) return "Warrior", "WARRIOR" end', 'function UnitClass() return "Hunter", "HUNTER" end', 1)
local first = assert(source:find('\nstep("raids tab', 1, true), "addon_smoke_test.lua no longer has its raids step")
local tail = [==[
function UnitLevel() return 80 end
CHECK({ popup = function () return popup end, popups = function () return StaticPopupDialogs end, step = step, tick = tick, find = find, textShown = textShown, buttonShown = buttonShown, menu = function () return lastMenu end, errors = function () return errors end })
]==]
source = source:sub(1, first) .. tail

date = date or os.date

-- number = { home, slot, creature, look, family, level, exotic, stored, name, talents }
local pets = {
	[1] = { "A", 0, 308, 1000001, 1, 80, 0, 0, "Biscuit", "61682/61683/61684" },
	[2] = { "S", 1, 308, 2000001, 2, 80, 0, 0, "Mochi", "" },
	[3] = { "S", 2, 308, 7000001, 7, 70, 0, 0, "Beaky", "23145" },
	[11] = { "J", 0, 308, 2000002, 2, 80, 0, 1766700000, "Noodle", "61682" },
	[12] = { "J", 0, 308, 39000001, 39, 80, 1, 1766700000, "Rexy", "" },
}
local server = { slots = 2, exotic = 0, why = "-", sent = {}, fail = nil }

-- The other hunters: a Horde one that may swap, one a challenge keeps apart, and one without pets. number = { owner, home, slot, creature, look, family, level, exotic, stored, name }
local hunters = { "H,1,A,80,1,1,Tester", "H,2,H,74,0,1,Zhaal", "H,3,A,60,0,0,Grimm", "H,4,H,12,0,1,Newbie" }
local theirs = {
	[21] = { 2, "A", 0, 308, 1000001, 1, 74, 0, 0, "Rex" },
	[22] = { 2, "S", 3, 308, 1000001, 1, 74, 0, 0, "Fang" },
	[23] = { 2, "J", 0, 308, 1000001, 1, 74, 0, 1766700000, "Howler" },
	[24] = { 2, "J", 0, 308, 2000001, 2, 81, 0, 1766700000, "Giant" },
	[31] = { 3, "J", 0, 308, 2000001, 2, 60, 0, 1766700000, "Oathcat" },
}

function STABLE(cmd, req, args, list, reply)
	if cmd == "STB" and server.nohunter then
		list("STB", req, "2:0:0:0:0:-", { "Q,2,21,A,0,308,1000001,1,74,0,0,Rex", "H,2,H,74,0,1,Zhaal" })
	elseif cmd == "STB" then
		local rows = {}
		if not server.old then
			for n, p in pairs(theirs) do table.insert(rows, "Q," .. p[1] .. "," .. n .. "," .. table.concat(p, ",", 2)) end
			table.insert(rows, "T,23,61682")
			for _, h in ipairs(hunters) do table.insert(rows, h) end
		end
		for n, p in pairs(pets) do
			table.insert(rows, table.concat({ "P", n, p[1], p[2], p[3], p[4], p[5], p[6], p[7], p[8], p[9] }, ","))
			if p[10] ~= "" then table.insert(rows, "T," .. n .. "," .. p[10]) end
		end
		table.sort(rows)
		list("STB", req, #rows .. ":1:1:" .. server.slots .. ":" .. server.exotic .. ":" .. server.why, rows)
	elseif cmd == "STBL" then
		list("STBL", req, nil, server.old and { "L,2000001,2,0,0,1,308,Tiger%3A black", "L,39000001,39,13,1,1,308,Devilsaur%3A white" } or { "L,2000001,2,0,0,1,308,Tiger%3A black,0", "L,2000002,2,0,0,1,308,Tiger%3A white,1", "L,1000001,1,0,0,1,308,Wolf%3A timber,3", "L,39000001,39,13,1,1,308,Devilsaur%3A white,2", "L,3000009,3,0,0,0,308,Odd spider,0",
			"Z,K,618,Winterspring,2000001/2000002", "Z,K,618,Winterspring,1000001", "Z,E,33,Stranglethorn Vale,2000001", "Z,I,309,Zul'Gurub,39000001",
			"O,2000001,1,A,Tester,Mochi", "O,2000002,1,A,Tester,Noodle", "O,1000001,2,H,Zhaal,Rex", "O,3000009,1,A,Tester,Webs" })
	elseif cmd == "STBW" then
		list("STBW", req, args[3], { "C,0,308,20,21,2,0,Frostsaber,Winterspring,0", "C,1,308,80,80,1,13,Cave Cat,Zul'Gurub,1" })
	elseif cmd == "STBM" then
		reply("STBMR:" .. req .. ":0:ok:Winterspring (50%2C 20)")
		reply("STBME:" .. req)
	else
		table.insert(server.sent, cmd .. ":" .. table.concat(args, ":", 3))
		local x, y = tonumber(args[3]), tonumber(args[4])
		if server.fail then
			reply(cmd .. "R:" .. req .. ":0:err:" .. server.fail)
		else
			if cmd == "STBS" then pets[x][1], pets[x][2] = "J", 0
			elseif theirs[x] then
				-- Another hunter's pet becomes this one's.
				local p = theirs[x]
				pets[x], theirs[x] = { cmd == "STBX" and pets[y][1] or y == 0 and "A" or "S", cmd == "STBX" and pets[y][2] or y == 0 and 0 or 2, p[4], p[5], p[6], p[7], p[8], 0, p[10], "61682" }, nil
				if cmd == "STBX" then pets[y][1], pets[y][2] = "J", 0 end
			elseif cmd == "STBT" then pets[x][1], pets[x][2] = y == 0 and "A" or "S", y == 0 and 0 or 2
			else pets[x][1], pets[x][2], pets[y][1], pets[y][2] = pets[y][1], pets[y][2], "J", 0 end
			reply(cmd .. "R:" .. req .. ":0:ok:-")
		end
		reply(cmd .. "E:" .. req)
	end
end

function CHECK(t)
	local J, tick, find, textShown, buttonShown = Journal, t.tick, t.find, t.textShown, t.buttonShown
	local function row(name)
		return find(function (f) return f.__kind == "Button" and rawget(f, "label") and rawget(f, "side") and f.label.__text == name and f:IsVisible() end)
	end
	local function press(b) assert(b, "nothing to press").__scripts.OnClick(b) tick(1.5) end
	local function last() return server.sent[#server.sent] end
	local function talentShown(rank) return find(function (f) return f.__kind == "FontString" and f.__text == rank and f:IsVisible() end) end

	t.step("Stable", function ()
		ClosePetStables = function () error("closed a stock window that is not open") end
		J.OpenSection("stable", true)
		tick(3)
		if J.NoticeShown() then buttonShown("Okay").__scripts.OnClick() end
		-- Account: every hunter with its pets, and nothing to move them with.
		assert(textShown("^Tester, level 80$") and textShown("^Zhaal, level 74$") and textShown("^Grimm, level 60$") and textShown("^Newbie, level 12"), "the hunters of the account")
		assert(row("Biscuit").side.__text == "Summoned" and row("Mochi").side.__text == "Slot 1" and row("Noodle").side.__text == "Journal Stable" and row("Rex").side.__text == "Summoned" and row("Fang").side.__text == "Slot 3", "where each hunter's pets are")
		press(row("Fang"))
		assert(textShown("^Zhaal's") and textShown("switch the view to Character") and not buttonShown("Swap With Mine") and not buttonShown("Put in Journal Stable") and not buttonShown("Swap With..."), "a pet can be moved on Account")
		press(row("Noodle"))
		assert(not buttonShown("Swap With Mine") and not buttonShown("Take Out"), "this hunter's own pet can be moved on Account")
		J.SetMasterView("H")
		tick(1)
		assert(textShown("^Zhaal, level 74$") and not row("Biscuit") and not textShown("^Tester, level"), "the Horde's hunters")
		J.SetMasterView("A")
		tick(1)
		assert(row("Biscuit") and row("Oathcat") and not row("Rex"), "the Alliance's hunters")
		assert(not t.popup(), "the message on a view that is no character's")
		J.SetMasterView("C")
		tick(1)
		assert(not t.popup(), "a hunter is told it is none")
		assert(textShown("^Stored by Your Other Hunters$") and row("Howler").side.__text == "Zhaal" and not row("Rex") and not row("Fang"), "what this hunter can reach of the others' pets")
		press(row("Giant"))
		assert(textShown("at least level 81") and not buttonShown("Swap With Mine"):IsEnabled() and not buttonShown("Swap With..."):IsEnabled() and not buttonShown("To a Stable Slot"):IsEnabled(), "a pet above the hunter's level")
		press(row("Oathcat"))
		assert(textShown("^Challenge characters can only swap") and not buttonShown("Swap With Mine"):IsEnabled(), "a pet across the challenge line")
		press(row("Biscuit"))
		assert(textShown("^With Me$") and textShown("^Stable Slots %(2/2%)$") and textShown("^Journal Stable$"), "the three groups")
		assert(row("Biscuit") and row("Mochi") and row("Noodle") and row("Rexy"), "the pets")
		-- The pet with the hunter: its talents, and the one move it has.
		assert(textShown("^Ferocity Talents: 3 points spent$") and talentShown("2/2") and talentShown("1/1"), "Biscuit's talents")
		assert(buttonShown("Put in Journal Stable") and not buttonShown("Take Out") and not buttonShown("Swap With Mine"), "Biscuit's moves")
		-- A bird has Dive where a wolf has Dash.
		press(row("Beaky"))
		assert(textShown("^Ferocity Talents: 1 point spent$"), "Beaky's talents")
		for _, x in ipairs(J.PetTalentsOf({ family = 7, spells = { [23145] = true } })) do assert(x.talent.id ~= 2109, "a bird has a wolf's talent") end
		for id, f in pairs(J.PET_FAMILIES) do
			local places = {}
			for _, x in ipairs(J.PetTalentsOf({ family = id, spells = {} })) do
				local place = x.talent.row .. "," .. x.talent.col
				assert(not places[place], f.name .. " has two talents at " .. place)
				places[place] = true
			end
		end
		-- A stored pet, with a pet out and the slots full.
		press(row("Noodle"))
		local swapMine = assert(buttonShown("Swap With Mine"), "no swap")
		assert(swapMine:IsEnabled() and not buttonShown("To a Stable Slot"):IsEnabled(), "a full stable takes another pet")
		press(swapMine)
		assert(last() == "STBX:11:1" and pets[11][1] == "A" and pets[1][1] == "J", "the swap: " .. tostring(last()))
		assert(buttonShown("Put in Journal Stable"), "Noodle isn't shown where it is now")
		-- Swapping with a pet in a slot, from the menu.
		press(row("Biscuit"))
		press(buttonShown("Swap With..."))
		local menu = t.menu()
		assert(#menu == 4 and menu[3].text:find("Mochi") and menu[4].text:find("Beaky"), "the swap menu")
		menu[3].func()
		tick(1.5)
		assert(last() == "STBX:1:2" and pets[1][1] == "S" and pets[1][2] == 1, "the swap with a slot")
		-- Storing one, then taking one out to the free slot and one to go along.
		press(row("Beaky"))
		press(buttonShown("Put in Journal Stable"))
		assert(last() == "STBS:3" and textShown("^Stable Slots %(1/2%)$"), "storing")
		press(buttonShown("To a Stable Slot"))
		assert(last() == "STBT:3:5" and textShown("^Stable Slots %(2/2%)$"), "to a free slot")
		press(row("Noodle"))
		press(buttonShown("Put in Journal Stable"))
		press(buttonShown("Take Out"))
		assert(last() == "STBT:11:0" and pets[11][1] == "A", "taking out")
		-- An exotic pet without Beast Mastery.
		press(row("Rexy"))
		assert(not buttonShown("Swap With Mine"):IsEnabled() and buttonShown("Swap With..."):IsEnabled() and textShown("Beast Mastery"), "an exotic pet")
		-- Another hunter's pet: it comes, and is this one's from then on.
		press(row("Howler"))
		assert(textShown("^Stored by Zhaal") and buttonShown("Swap With Mine"):IsEnabled(), "another hunter's pet can't be taken")
		press(buttonShown("Swap With Mine"))
		assert(last() == "STBX:23:11" and pets[23][1] == "A" and pets[11][1] == "J" and row("Howler").side.__text == "Wolf 74" and buttonShown("Put in Journal Stable"), "a pet from another hunter: " .. tostring(last()))
		-- The server refuses, and its words show; the list is asked for again.
		press(row("Mochi"))
		server.fail = "Your last move isn't done yet."
		press(buttonShown("Swap With Mine"))
		assert(textShown("^Your last move isn't done yet%.$") and pets[2][1] == "J" and row("Mochi"), "a refusal")
		server.fail = nil
		-- Away from a stable master: everything shows, nothing moves.
		server.why = "Visit a stable master to move pets."
		J.OpenSection("mounts", true)
		tick(1)
		J.OpenSection("stable", true)
		tick(1.5)
		if J.NoticeShown() then buttonShown("Okay").__scripts.OnClick() end
		press(row("Mochi"))
		assert(textShown("^Visit a stable master") and not buttonShown("Swap With Mine"):IsEnabled() and not buttonShown("Swap With..."):IsEnabled(), "away from a stable master")

		-- Looks.
		J.SetMasterView("E")
		tick(1)
		press(find(function (f) return f.__kind == "Button" and f.__text and f.__text:find("^|c%x+Looks|r$") and f:IsVisible() end))
		assert(textShown("^Cat %(2/2%)$") and textShown("^Wolf %(1/1%)$") and textShown("^Devilsaur %(0/1%)$"), "the looks of the account")
		press(row("Tiger: white"))
		assert(textShown("^Noodle, Tester's$") and textShown("Frostsaber.*20%-21 rare elite.*Winterspring"), "who has a look and where it lives")
		local maps = 0
		find(function (f) if f.__kind == "Button" and f.__text == "Map" and f:IsVisible() then maps = maps + 1 end end)
		assert(maps == 1, "a map button for a place inside an instance: " .. maps)
		J.SetMasterView("H")
		tick(1)
		assert(textShown("^Cat %(0/2%)$") and textShown("^Wolf %(1/1%)$"), "the Horde view")
		J.SetMasterView("C")
		tick(1)
		assert(textShown("^Cat %(2/2%)$") and textShown("^Wolf %(0/1%)$"), "the character view")
		J.SetMasterView("E")
		tick(1)
		-- the newest five pets, a click on one, and Sort by
		local tiles = {}
		find(function (f) if f.__kind == "Button" and type(rawget(f, "recent")) == "table" and f:IsVisible() then table.insert(tiles, f) end end)
		assert(textShown("^Recent pets$") and #tiles > 1 and tiles[1].recent.number > tiles[2].recent.number, "Recent pets: " .. #tiles)
		local look = tiles[1].recent.look
		tiles[1].__scripts.OnClick(tiles[1], "LeftButton")
		tick(1)
		assert(find(function (f) return type(rawget(f, "row")) == "table" and f.row.look and f.row.look.id == look and f:IsVisible() end), "a click on a new pet doesn't show its look")
		Journal.Back() -- where it was before the click
		tick(1.5)
		J.SetCollectionSort("stable", "newest")
		tick(1)
		assert(not textShown("^Cat %(") and buttonShown("Newest"), "newest first still has a heading for each family")
		J.SetCollectionSort("stable", nil)
		tick(1)
		-- Organize: each order's rows, what a row lists, and the search, which looks through all of them.
		local function railRow(name) return find(function (f) return f.__kind == "Button" and f:IsVisible() and not rawget(f, "side") and find(function (x) return x.__kind == "FontString" and x.__parent == f and x.__text == name and x:IsVisible() end) end) end
		local function organize(name)
			press(buttonShown("Organize"))
			for _, item in ipairs(t.menu()) do if item.text == name then item.func() tick(1) return item end end
			error("Organize has no " .. name)
		end
		organize("By group")
		assert(railRow("Ferocity") and railRow("Cunning") and not railRow("Tenacity"), "the groups")
		press(railRow("Ferocity"))
		assert(row("Tiger: white") and row("Devilsaur: white") and not row("Odd spider"), "Ferocity's looks")
		press(railRow("Devilsaur"))
		assert(row("Devilsaur: white") and not row("Tiger: white"), "a family inside its group")
		organize("By place")
		assert(railRow("Kalimdor") and railRow("Eastern Kingdoms") and railRow("Dungeons and Raids") and railRow("No Known Place") and not railRow("Outland"), "the continents")
		press(railRow("Kalimdor"))
		press(railRow("Winterspring"))
		assert(row("Tiger: black") and row("Wolf: timber") and not row("Devilsaur: white"), "Winterspring's looks, sent in two rows")
		press(railRow("Eastern Kingdoms"))
		assert(row("Tiger: black") and not row("Tiger: white") and textShown("^Cat %(1/1%)$"), "Eastern Kingdoms' looks, counted within it")
		press(railRow("No Known Place"))
		assert(row("Odd spider") and not row("Tiger: black"), "a look nothing in the world has")
		organize("By expansion")
		press(railRow("Wrath of the Lich King"))
		assert(row("Devilsaur: white") and not row("Tiger: black"), "Wrath's looks")
		local box = find(function (f) return f.__kind == "EditBox" and rawget(f, "hint") and f.hint.__text == "Search looks" and f:IsVisible() end)
		assert(box, "no search box")
		box:SetText("tiger")
		box.__scripts.OnTextChanged(box)
		tick(1)
		assert(row("Tiger: black") and row("Tiger: white") and not row("Devilsaur: white"), "the search")
		press(railRow("Wrath of the Lich King"))
		assert(row("Devilsaur: white") and not row("Tiger: white") and box:GetText() == "", "a category ends the search")
		organize("By family")
		assert(row("Tiger: white") and row("Devilsaur: white"), "By family lists every look")
		-- Eagles: silver for only rares, gold for only elites and for the mixed ones, none for the rest.
		-- The stand-in keeps no desaturation, so the rows' eagles note it themselves.
		find(function (f) local e = rawget(f, "eagle") if e then e.SetDesaturated = function (self, on) self.__desaturated = on end end end)
		organize("By group") organize("By family")
		local function eagle(name) local e = row(name).eagle return e:IsShown() and (e.__desaturated and "silver" or "gold") or nil end
		assert(eagle("Tiger: black") == nil and eagle("Odd spider") == nil, "an eagle on an ordinary look")
		assert(eagle("Tiger: white") == "silver" and eagle("Devilsaur: white") == "gold" and eagle("Wolf: timber") == "gold", "the eagles' colors")
		press(row("Devilsaur: white"))
		assert(textShown("^Only elite beasts have this look%.$"), "what the eagle means")
		J.SetFilterShown("stable", "elites", false)
		assert(not row("Devilsaur: white") and row("Tiger: white") and row("Odd spider"), "the filter of elites")
		J.ResetFilters("stable")
		J.SetFilterShown("stable", "ferocity", false)
		assert(not row("Tiger: white") and row("Odd spider"), "the filter of pet groups")
		J.ResetFilters("stable")
		J.SetFilterShown("stable", "collected", false)
		assert(not row("Tiger: white") and row("Devilsaur: white"), "the filter")
		J.ResetFilters("stable")
		-- Back: to the look, then to My Stable.
		organize("By place")
		press(railRow("Kalimdor"))
		press(row("Tiger: black"))
		J.OpenSection("mounts", true)
		tick(1)
		Journal.Back()
		tick(1.5)
		assert(textShown("^Mochi, Tester's$"), "Back to the look")
		assert(railRow("Winterspring") and not row("Devilsaur: white"), "Back to the category")
		Journal.Back()
		tick(1.5)
		assert(J.view.section == "stable" and textShown("^Tester, level 80$"), "Back to My Stable")
		J.SetMasterView("C")
		tick(1)
		assert(textShown("^Journal Stable$"), "My Stable of this character")
		-- My Stable has two orders of its own, and keeps its three homes in both.
		organize("By group")
		assert(#t.menu() == 2 and railRow("With Me") and railRow("Ferocity"), "My Stable by group")
		press(railRow("Ferocity"))
		assert(row("Mochi") and row("Rexy"), "the pets of a group")
		-- A server from before the eagles and the places.
		server.old = true
		press(find(function (f) return f.__kind == "Button" and f.__text and f.__text:find("^|c%x+Looks|r$") and f:IsVisible() end))
		J.OpenSection("mounts", true) tick(1) J.OpenSection("stable", true) tick(3)
		press(buttonShown("Organize"))
		assert(#t.menu() == 2 and row("Tiger: black") and not row("Tiger: black").eagle:IsShown(), "an older server")
		press(find(function (f) return f.__kind == "Button" and f.__text and f.__text:find("^|c%x+My Stable|r$") and f:IsVisible() end))
		assert(row("Biscuit") and row("Rexy") and not textShown("Other Hunters"), "an older server's stable")
		J.SetMasterView("E")
		tick(1)
		assert(row("Biscuit") and textShown(", level 80$"), "an older server's hunters")
		HUNTER_OK = t.errors() == 0
	end)
end

-- The same page for a character that is no hunter.
function CHECKOTHER(t)
	local J = Journal
	t.step("Stable, not a hunter", function ()
		server.nohunter = true
		JournalCharDB.tofuStable = { view = "mine" }
		J.OpenSection("stable", true)
		t.tick(3)
		assert(t.textShown("^Zhaal, level 74$") and t.textShown("^Rex$") and t.textShown("Character on a hunter") and not t.popup(), "the hunters of the account")
		J.SetMasterView("C")
		t.tick(1)
		assert(t.popup() and t.popup().which == "JOURNAL_STABLE_NOT_HUNTER" and t.textShown("^This character isn't a hunter") and not t.textShown("^Rex$"), "no message at the change to Character")
		J.OpenSection("mounts", true)
		t.tick(1)
		assert(not t.popup(), "the message stays on another page")
		J.OpenSection("stable", true)
		t.tick(2)
		assert(t.popup(), "no message at the next visit")
		t.popups()["JOURNAL_STABLE_NOT_HUNTER"].OnAccept()
		t.tick(1)
		assert(J.MasterView() == "E" and t.textShown("^Rex$"), "View Account")
		if t.errors() == 0 and HUNTER_OK then print("stable test OK") end
	end)
end

-- The second run gets the globals as they were before the first.
local before = {}
for k, v in pairs(_G) do before[k] = v end
assert(load(source, "smoke"))()
local ok = HUNTER_OK
for k in pairs(_G) do if before[k] == nil then _G[k] = nil end end
for k, v in pairs(before) do _G[k] = v end
HUNTER_OK = ok
local first2 = plain:find('\nstep("raids tab', 1, true)
assert(load(plain:sub(1, first2) .. tail:gsub("CHECK%(", "CHECKOTHER(", 1), "smoke"))()

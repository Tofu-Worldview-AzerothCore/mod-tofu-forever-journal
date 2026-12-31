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
		list("STBW", req, args[3], server.old and { "C,0,308,20,21,2,0,Frostsaber,Winterspring,0" } or { "C,0,308,20,21,2,0,Frostsaber,Winterspring,0,618,9", "C,1,308,80,80,1,13,Cave Cat,Zul'Gurub,1,309,1" })
	elseif cmd == "STBP" then
		server.asked = args[3] .. ":" .. args[4]
		list("STBP", req, args[3], { "500_200_520_210", "900_800" })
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
	-- a section's bar and its figure
	local function bar(name, figure) return find(function (f) return rawget(f, "caret") and type(rawget(f, "figure")) == "table" and type(rawget(f, "text")) == "table" and f.text.__text == name and (not figure or f.figure.__text == figure) and f:IsVisible() end) end
	local function row(name)
		return find(function (f) 
			local r = f.__kind == "Button" and rawget(f, "label") and rawget(f, "side") and rawget(f, "row")
			return r and not r.kind and (r.pet and r.pet.name or r.name) == name and f:IsVisible()
		end)
	end
	-- A kind's row, and one opened to its colors.
	local function kind(name) return find(function (f) local r = f.__kind == "Button" and rawget(f, "side") and rawget(f, "row") return r and r.kind and r.name == name and f:IsVisible() end) end
	local function open(name) local k = assert(kind(name), "no kind " .. name) if not k.row.open then k.__scripts.OnClick(k) tick(1.5) end return kind(name) end
	local function press(b) assert(b, "nothing to press").__scripts.OnClick(b) tick(1.5) end
	local function railRow(name) return find(function (f) return f.__kind == "Button" and f:IsVisible() and not rawget(f, "side") and not rawget(f, "figure") and find(function (x) return x.__kind == "FontString" and x.__parent == f and x.__text == name and x:IsVisible() end) end) end
	-- The place a pet is in on Character: goes there first.
	local function at(place, name) press(assert(railRow(place), "no row " .. place)) return assert(row(name), name .. " is not under " .. place) end
	-- A family of the Bestiary, under Ferocity but for the wide ones.
	local function family(name) if not railRow(name) then press(railRow("Ferocity")) end if not railRow(name) then press(railRow("Cunning")) end press(railRow(name)) end
	local function last() return server.sent[#server.sent] end
	local function talentShown(rank) return find(function (f) return f.__kind == "FontString" and f.__text == rank and f:IsVisible() end) end

	t.step("Stable", function ()
		ClosePetStables = function () error("closed a stock window that is not open") end
		J.OpenSection("stable", true)
		tick(3)
		if J.NoticeShown() then buttonShown("Okay").__scripts.OnClick() end
		-- Account: every hunter with its pets, and nothing to move them with.
		assert(railRow("Tester") and railRow("Zhaal") and railRow("Grimm") and railRow("Newbie") and not railRow("Everything") and not railRow("Pinned") and textShown("^Tester, level 80$") and not textShown("^Zhaal, level 74$"), "the hunters of the account, the first one open")
		assert(row("Biscuit").side.__text == "Summoned" and row("Mochi").side.__text == "Slot 1" and row("Noodle").side.__text == "Journal Stable" and at("Zhaal", "Rex").side.__text == "Summoned" and row("Fang").side.__text == "Slot 3", "where each hunter's pets are")
		press(row("Fang"))
		assert(textShown("^Zhaal's") and textShown("switch the view to Character") and not buttonShown("Swap With Mine") and not buttonShown("Put in Journal Stable") and not buttonShown("Swap With..."), "a pet can be moved on Account")
		-- Pinned: first, for looks and pets apart, and gone with the last one.
		press(buttonShown("Pin"))
		assert(railRow("Pinned") and JournalDB.pins.stablePets[22] and not JournalDB.pins.stable, "a pinned pet")
		press(railRow("Pinned"))
		assert(row("Fang") and not row("Rex"), "Pinned doesn't list it alone")
		press(buttonShown("Unpin"))
		assert(not railRow("Pinned") and row("Biscuit"), "unpinned, and back to the first hunter")
		press(row("Noodle"))
		assert(not buttonShown("Swap With Mine") and not buttonShown("Take Out"), "this hunter's own pet can be moved on Account")
		J.SetMasterView("H")
		tick(1)
		assert(textShown("^Zhaal, level 74$") and not row("Biscuit") and not textShown("^Tester, level"), "the Horde's hunters")
		J.SetMasterView("A")
		tick(1)
		assert(row("Biscuit") and at("Grimm", "Oathcat") and not railRow("Zhaal"), "the Alliance's hunters")
		assert(not t.popup(), "the message on a view that is no character's")
		J.SetMasterView("C")
		tick(1)
		assert(not t.popup(), "a hunter is told it is none")
		assert(railRow("With Me") and row("Biscuit") and at("Other Hunters", "Howler") and textShown("^Stored by Your Other Hunters$") and row("Howler").side.__text == "Zhaal" and not row("Rex") and not row("Fang"), "what this hunter can reach of the others' pets")
		press(row("Giant"))
		assert(textShown("at least level 81") and not buttonShown("Swap With Mine"):IsEnabled() and not buttonShown("Swap With..."):IsEnabled() and not buttonShown("To a Stable Slot"):IsEnabled(), "a pet above the hunter's level")
		press(row("Oathcat"))
		assert(textShown("^Challenge characters can only swap") and not buttonShown("Swap With Mine"):IsEnabled(), "a pet across the challenge line")
		assert(at("Stable Slots", "Mochi") and bar("Stable Slots", "2/2") and at("Journal Stable", "Noodle") and row("Rexy") and not row("Mochi"), "the three groups")
		press(at("Stable Slots", "Beaky"))
		press(bar("Stable Slots"))
		assert(bar("Stable Slots", "2/2") and not row("Beaky"), "a closed section keeps its pets")
		press(bar("Stable Slots"))
		assert(row("Beaky"), "a section opened again")
		press(at("With Me", "Biscuit"))
		-- The pet with the hunter: its talents, and the one move it has.
		assert(textShown("^Ferocity Talents: 3 points spent$") and talentShown("2/2") and talentShown("1/1"), "Biscuit's talents")
		assert(buttonShown("Put in Journal Stable") and not buttonShown("Take Out") and not buttonShown("Swap With Mine"), "Biscuit's moves")
		-- A bird has Dive where a wolf has Dash.
		press(at("Stable Slots", "Beaky"))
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
		press(at("Journal Stable", "Noodle"))
		local swapMine = assert(buttonShown("Swap With Mine"), "no swap")
		assert(swapMine:IsEnabled() and not buttonShown("To a Stable Slot"):IsEnabled(), "a full stable takes another pet")
		press(swapMine)
		assert(last() == "STBX:11:1" and pets[11][1] == "A" and pets[1][1] == "J", "the swap: " .. tostring(last()))
		assert(buttonShown("Put in Journal Stable") and row("Noodle") and not row("Rexy"), "Noodle isn't followed to where it is now")
		-- Swapping with a pet in a slot, from the menu.
		press(at("Journal Stable", "Biscuit"))
		press(buttonShown("Swap With..."))
		local menu = t.menu()
		assert(#menu == 4 and menu[3].text:find("Mochi") and menu[4].text:find("Beaky"), "the swap menu")
		menu[3].func()
		tick(1.5)
		assert(last() == "STBX:1:2" and pets[1][1] == "S" and pets[1][2] == 1, "the swap with a slot")
		-- Storing one, then taking one out to the free slot and one to go along.
		press(at("Stable Slots", "Beaky"))
		press(buttonShown("Put in Journal Stable"))
		assert(last() == "STBS:3" and railRow("Stable Slots") and row("Beaky") and row("Rexy"), "storing")
		press(buttonShown("To a Stable Slot"))
		assert(last() == "STBT:3:5" and bar("Stable Slots", "2/2"), "to a free slot")
		press(at("With Me", "Noodle"))
		press(buttonShown("Put in Journal Stable"))
		press(buttonShown("Take Out"))
		assert(last() == "STBT:11:0" and pets[11][1] == "A", "taking out")
		-- An exotic pet without Beast Mastery.
		press(at("Journal Stable", "Rexy"))
		assert(not buttonShown("Swap With Mine"):IsEnabled() and buttonShown("Swap With..."):IsEnabled() and textShown("Beast Mastery"), "an exotic pet")
		-- Another hunter's pet: it comes, and is this one's from then on.
		press(at("Other Hunters", "Howler"))
		assert(textShown("^Stored by Zhaal") and buttonShown("Swap With Mine"):IsEnabled(), "another hunter's pet can't be taken")
		press(buttonShown("Swap With Mine"))
		assert(last() == "STBX:23:11" and pets[23][1] == "A" and pets[11][1] == "J" and at("With Me", "Howler").side.__text == "Wolf 74" and buttonShown("Put in Journal Stable"), "a pet from another hunter: " .. tostring(last()))
		-- The server refuses, and its words show; the list is asked for again.
		press(at("Journal Stable", "Mochi"))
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
		press(find(function (f) return f.__kind == "Button" and rawget(f, "key") == "looks" and type(rawget(f, "text")) == "table" and f:IsVisible() end))
		-- A kind is one row that opens to its colors, whether it has one or more.
		local tiger = kind("Tiger")
		assert(tiger and tiger.row.open and railRow("Cat") and not railRow("Everything") and not row("Wolf: timber"), "it opens on the first family, whose one kind is open")
		press(tiger)
		tiger = kind("Tiger")
		assert(tiger and not tiger.row.open and tiger.side.__text == "2/2" and tiger.fill:IsShown() and tiger.check:IsShown() and tiger.caret:IsShown() and not row("Tiger: white"), "a finished kind, closed")
		press(buttonShown("Pin"))
		assert(railRow("Pinned") and next(JournalDB.pins.stable) and next(JournalDB.pins.stablePets) == nil, "a pinned look")
		press(buttonShown("Unpin"))
		assert(not railRow("Pinned"), "an unpinned look")
		family("Wolf")
		local wolf = kind("Wolf")
		assert(wolf and wolf.side.__text == "1/1" and wolf.check:IsShown() and wolf.eagle:IsShown() and row("Wolf: timber").label.__text == "Timber" and row("Wolf: timber").fill:IsShown(), "a kind with one look")
		family("Devilsaur")
		assert(not row("Devilsaur: white").fill:IsShown() and row("Devilsaur: white").mark:IsShown(), "the exotic mark")
		family("Cat")
		tiger = kind("Tiger")
		press(tiger) press(row("Tiger: black")) press(kind("Tiger"))
		tiger = kind("Tiger")
		assert(textShown("Collected: Mochi, Tester's") and not tiger.eagle:IsShown() and tiger.selectedBg:IsShown(), "a closed kind's first look isn't the one shown")
		tiger = open("Tiger")
		assert(row("Tiger: white").label.__text == "White" and row("Tiger: black").label.__text == "Black" and row("Tiger: white").fill:IsShown() and not row("Tiger: white").check:IsShown(), "the colors of a kind")
		assert(not tiger.selectedBg:IsShown() and row("Tiger: black").selectedBg:IsShown(), "the picked look of an open kind")
		-- The Beast Mastery icon, in its column, and what it means.
		assert(not tiger.mark:IsShown() and not row("Tiger: black").mark:IsShown(), "the exotic mark on what is not")
		-- A look opens to its places at the first click and closes at the next; they count nothing.
		local function place(name) return find(function (f) local r = f.__kind == "Button" and rawget(f, "side") and rawget(f, "row") return r and r.place and r.place.name == name and f:IsVisible() end) end
		press(row("Tiger: black")) -- opened above
		assert(row("Tiger: white").caret:IsShown() and not row("Tiger: white").row.open and not place("Frostsaber"), "places before a click")
		press(row("Tiger: white"))
		local frost = assert(place("Frostsaber"), "no places")
		assert(textShown("Collected: Noodle, Tester's") and frost.beast.__text == "Frostsaber" and frost.zone.__text == "Winterspring" and frost.side.__text == "20-21 rare elite" and frost.cell:IsShown() and not frost.fill:IsShown() and not frost.icon:IsShown() and not frost.caret:IsShown() and not frost.label:IsShown(), "a place's row")
		assert(row("Tiger: white").row.open and place("Cave Cat").zone.__text:find("stage 13") and kind("Tiger").side.__text == "2/2" and not row("Tiger: white").beast:GetText():find("%a"), "the rows around it")
		frost.__scripts.OnEnter(frost)
		frost.__scripts.OnLeave(frost)
		press(row("Tiger: black"))
		assert(place("Frostsaber") and row("Tiger: white").row.open and row("Tiger: black").row.open, "one look closes another")
		press(row("Tiger: black"))
		assert(not row("Tiger: black").row.open and row("Tiger: white").row.open and row("Tiger: black").selectedBg:IsShown(), "the second click")
		-- A click on a place: its ground on Exploration, and Back to the same rows.
		press(place("Frostsaber"))
		local ex = find(function (f) return type(f.Explore) == "table" and f.Explore.spotMark end).Explore
		assert(server.asked == "2000002:0" and Journal.IsTabShown("explore") and ex.state.page == 618 and ex.map.groundName:IsVisible() and ex.map.groundName:GetText() == "Frostsaber, level 20-21 rare elite" and not ex.spotMark:IsShown(), "Exploration: " .. tostring(server.asked) .. " " .. tostring(ex.state.page))
		local used, edges, scale = ex.map.ground.used, 0, ex.map.scale
		assert(used > 20 and used < 1500, "strips: " .. used)
		-- Nothing outside the reach of a place, and the two near ones are one ground.
		local spots, runs = { { 501, 133.6 }, { 521.04, 140.28 }, { 901.8, 534.4 } }, {}
		for n = 1, used do
			local st = ex.map.ground.items[n]
			local _, _, _, x, y = st:GetPoint()
			local w, h = st:GetWidth(), st:GetHeight()
			for _, px in ipairs({ x, x + w }) do
				local near = false
				for _, c in ipairs(spots) do near = near or ((px / scale - c[1]) ^ 2 + ((-y + h / 2) / scale - c[2]) ^ 2) ^ 0.5 < 34 end
				assert(near, "a strip off the ground")
			end
			assert(x >= 0 and x + w <= ex.map.width + 0.01 and -y >= 0 and -y + h <= ex.map.height + 0.01, "a strip off the map")
			runs[y] = (runs[y] or 0) + 1
		end
		for _, n in pairs(runs) do assert(n <= 3, "a seam between two near places: " .. n) end
		ex.open(12) tick(1)
		assert(not ex.map.groundName:IsShown() and ex.map.ground.used == 0, "the ground stayed on another map")
		Journal.Back() tick(1.5)
		if J.view.section ~= "stable" then Journal.Back() tick(1.5) end
		assert(J.view.section == "stable" and place("Frostsaber") and row("Tiger: white").selectedBg:IsShown(), "Back to the places")
		local opened
		local openInstance = J.OpenInstance
		J.OpenInstance = function (id) opened = id end
		press(place("Cave Cat"))
		J.OpenInstance = openInstance
		assert(opened == 309 and server.asked == "2000002:0", "a place inside an instance")
		-- A sort keeps the places under their look.
		J.SetCollectionSort("stable", "newest") tick(1)
		local order, at = {}, nil
		find(function (f) local r = f.__kind == "Button" and rawget(f, "side") and rawget(f, "row") if r and f:IsVisible() then table.insert(order, r) end end)
		for n, r in ipairs(order) do if r.name == "Tiger: white" then at = n end end
		assert(at and order[at + 1].place.name == "Frostsaber" and order[at + 2].place.name == "Cave Cat", "the places left their look")
		J.SetCollectionSort("stable", nil) tick(1)
		press(row("Tiger: white"))
		assert(not place("Frostsaber"), "closed again")
		J.SetMasterView("H")
		tick(1)
		assert(kind("Tiger").side.__text == "0/2" and not kind("Tiger").fill:IsShown(), "the Horde view")
		J.SetMasterView("C")
		tick(1)
		assert(kind("Tiger").side.__text == "2/2", "the character view")
		J.SetMasterView("E")
		tick(1)
		-- the newest five pets, a click on one, and the column heads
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
		assert(not kind("Tiger") and row("Tiger: white").label.__text == "Tiger: white", "newest first still has kinds")
		J.SetCollectionSort("stable", nil)
		tick(1)
		-- Organize: each order's rows, what a row lists, and the search, which looks through all of them.
		local function organize(name)
			press(buttonShown("Organize"))
			for _, item in ipairs(t.menu()) do if item.text == name then item.func() tick(1) return item end end
			error("Organize has no " .. name)
		end
		organize("By group")
		assert(not railRow("Everything") and railRow("Ferocity") and railRow("Cunning") and not railRow("Tenacity"), "the groups")
		family("Devilsaur")
		assert(row("Devilsaur: white") and not kind("Tiger"), "a family inside its group")
		family("Cat")
		assert(kind("Tiger") and not row("Devilsaur: white"), "another family")
		organize("By expansion")
		if not railRow("Devilsaur") then press(railRow("Wrath of the Lich King")) end
		press(railRow("Devilsaur"))
		assert(row("Devilsaur: white") and not kind("Tiger"), "Wrath's looks")
		press(railRow("No Known Place"))
		assert(row("Odd spider") and not kind("Tiger"), "a look nothing in the world has")
		local box = find(function (f) return f.__kind == "EditBox" and rawget(f, "hint") and f.hint.__text == "Search" and f:IsVisible() end)
		assert(box, "no search box")
		box:SetText("tiger")
		box.__scripts.OnTextChanged(box)
		tick(1)
		assert(row("Tiger: black") and row("Tiger: white") and not row("Devilsaur: white"), "the search")
		press(kind("Tiger"))
		assert(kind("Tiger") and not row("Tiger: black"), "a found kind doesn't close")
		-- A zone's name finds what lives there, and a color comes before a zone.
		box:SetText("winterspring")
		box.__scripts.OnTextChanged(box)
		tick(1)
		assert(row("Tiger: black") and row("Wolf: timber") and not row("Devilsaur: white"), "the search for a zone, sent in two rows")
		press(railRow("Devilsaur"))
		assert(row("Devilsaur: white") and box:GetText() == "", "a category ends the search")
		-- Eagles: silver for only rares, gold for only elites and for the mixed ones, none for the rest.
		-- The stand-in keeps no desaturation, so the rows' eagles note it themselves.
		find(function (f) local e = rawget(f, "eagle") if e then e.SetDesaturated = function (self, on) self.__desaturated = on end end end)
		organize("By group") family("Cat") open("Tiger")
		local function eagle(name, under) if under then family(under) end local e = row(name).eagle return e:IsShown() and (e.__desaturated and "silver" or "gold") or nil end
		assert(eagle("Tiger: black") == nil and eagle("Odd spider", "Spider") == nil, "an eagle on an ordinary look")
		assert(eagle("Tiger: white", "Cat") == "silver" and eagle("Wolf: timber", "Wolf") == "gold" and eagle("Devilsaur: white", "Devilsaur") == "gold", "the eagles' colors")
		press(row("Devilsaur: white"))
		assert(textShown("Not collected yet"), "a look nobody has")
		J.SetFilterShown("stable", "elites", false)
		assert(not row("Devilsaur: white") and not railRow("Devilsaur") and railRow("Cat"), "the filter of elites")
		J.ResetFilters("stable")
		J.SetFilterShown("stable", "collected", false)
		assert(not railRow("Cat") and railRow("Devilsaur"), "the filter")
		J.ResetFilters("stable")
		-- Back: to the look, then to the Stables.
		family("Cat") open("Tiger")
		press(row("Tiger: black"))
		J.OpenSection("mounts", true)
		tick(1)
		Journal.Back()
		tick(1.5)
		assert(textShown("Collected: Mochi, Tester's"), "Back to the look")
		assert(railRow("Cat") and row("Tiger: black") and not row("Devilsaur: white"), "Back to the category")
		-- Every look and category picked since is a step; a filter, a search, and Organize are none.
		local back = 0
		while not textShown("^Tester, level 80$") and back < 60 and Journal.Back() do
			back = back + 1
			tick(0.5)
		end
		assert(J.view.section == "stable" and back > 1 and textShown("^Tester, level 80$"), "Back to the Stables")
		J.SetMasterView("C")
		tick(1)
		assert(railRow("Journal Stable"), "the Stables of this character")
		-- The Stables have one order, by group under the homes, and so no Organize.
		assert(not buttonShown("Organize") and railRow("With Me") and railRow("Ferocity"), "the Stables by group")
		if not railRow("Cat") then press(railRow("Ferocity")) end
		press(railRow("Cat"))
		assert(row("Mochi") and not row("Rexy"), "the pets of a family")
		press(railRow("Journal Stable"))
		assert(row("Rexy").mark:IsShown() and not row("Mochi").mark:IsShown(), "an exotic pet's mark")
		-- A server from before the eagles and the places.
		server.old = true
		press(find(function (f) return f.__kind == "Button" and rawget(f, "key") == "looks" and type(rawget(f, "text")) == "table" and f:IsVisible() end))
		J.OpenSection("mounts", true) tick(1) J.OpenSection("stable", true) tick(3)
		press(buttonShown("Organize"))
		family("Cat")
		assert(#t.menu() == 1 and row("Tiger: black") and not row("Tiger: black").eagle:IsShown(), "an older server")
		press(find(function (f) return f.__kind == "Button" and rawget(f, "key") == "mine" and type(rawget(f, "text")) == "table" and f:IsVisible() end))
		assert(railRow("Journal Stable") and not railRow("Other Hunters"), "an older server's stable")
		press(railRow("Journal Stable"))
		assert(row("Rexy"), "an older server's pets")
		J.SetMasterView("E")
		tick(1)
		assert(textShown(", level 80$") and row("Rexy"), "an older server's hunters")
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

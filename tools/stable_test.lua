-- The Stable sub-tab, the Bestiary (TofuCollectStable.lua), on the smoke test's stand-in for the game, as a hunter. The pets themselves: tools/char_pet_test.lua. Run from the module's root: lua5.4 tools/stable_test.lua addon/Journal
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
		list("STBL", req, nil, server.old and { "L,2000001,2,0,0,1,308,Tiger%3A black", "L,39000001,39,13,1,1,308,Devilsaur%3A white" } or { "L,2000001,2,0,0,1,308,Tiger%3A black,0", "L,2000002,2,0,0,1,308,Tiger%3A white,1", "L,1000001,1,0,0,1,308,Wolf%3A timber,3,-", "L,26006298,26,0,0,0,308,Owl%3A blue,0,Not tameable%3A Jia", "L,39000001,39,13,1,1,308,Devilsaur%3A white,2", "L,3000009,3,0,0,0,308,Odd spider,0",
			"Z,K,618,Winterspring,2000001/2000002", "Z,K,618,Winterspring,1000001", "Z,E,33,Stranglethorn Vale,2000001", "Z,I,309,Zul'Gurub,39000001",
			"O,2000001,1,A,Tester,Mochi", "O,2000002,1,A,Tester,Noodle", "O,1000001,2,H,Zhaal,Rex", "O,3000009,1,A,Tester,Webs" })
	elseif cmd == "STBW" then
		list("STBW", req, args[3], server.old and { "C,0,308,20,21,2,0,Frostsaber,Winterspring,0" } or { "C,0,308,20,21,2,0,Frostsaber,Winterspring,0,618,9", "C,1,308,80,80,1,13,Cave Cat,Zul'Gurub,1,309,1,-", "C,2,308,16,16,0,0,Echeyakee,The Barrens,0,17,1,Quest%3A Echeyakee" })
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
		assert(railRow("Cat") and railRow("Wolf") and textShown("^Bestiary$") and not railRow("With Me"), "the Bestiary alone")
		-- Looks.
		J.SetMasterView("E")
		tick(1)
		-- A kind is one row that opens to its colors, whether it has one or more.
		local tiger = kind("Tiger")
		assert(tiger and tiger.row.open and railRow("Cat") and not railRow("Everything") and not row("Wolf: timber"), "it opens on the first family, whose one kind is open")
		press(tiger)
		tiger = kind("Tiger")
		assert(tiger and not tiger.row.open and tiger.side.__text == "2/2" and tiger.fill:IsShown() and tiger.check:IsShown() and tiger.caret:IsShown() and not row("Tiger: white"), "a finished kind, closed")
		assert(not buttonShown("Favorite") and not railRow("Favorites"), "a look can be a favorite")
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
		assert(place("Echeyakee").zone.__text:find("Quest: Echeyakee", 1, true) and not place("Frostsaber").zone.__text:find("Quest"), "what calls a beast")
		press(row("Tiger: white"))
		assert(not place("Frostsaber"), "closed again")
		-- What nobody can get: a row of its own, gray, with the reason, and in no total.
		assert(not railRow("Bird of Prey") and railRow("Unobtainable"), "Unobtainable's row")
		press(railRow("Unobtainable"))
		if not railRow("Bird of Prey") then press(railRow("Unobtainable")) end
		press(railRow("Bird of Prey"))
		local owl = open("Owl")
		assert(owl.side.__text == "" and not owl.check:IsShown() and not row("Owl: blue").fill:IsShown(), "it counts: " .. tostring(owl.side.__text))
		press(row("Owl: blue"))
		assert(textShown("Unobtainable. Not tameable: Jia"), "the reason in the pane")
		J.SetFilterShown("stable", "unobtainable", false) tick(1)
		assert(not railRow("Unobtainable"), "the Filter's Unobtainable")
		J.ResetFilters("stable") tick(1)
		family("Cat")
		open("Tiger")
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
		-- A server from before the eagles and the places.
		server.old = true
		J.OpenSection("mounts", true) tick(1) J.OpenSection("stable", true) tick(3)
		press(buttonShown("Organize"))
		family("Cat")
		assert(#t.menu() == 1 and row("Tiger: black") and not row("Tiger: black").eagle:IsShown(), "an older server")
		if t.errors() == 0 then print("stable test OK") end
	end)
end

assert(load(source, "smoke"))()

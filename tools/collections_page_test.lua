-- The Collections pages (Collections.lua, CollectionData.lua, CollectionTree.lua) on the smoke test's stand-in for the game: the headings and homes of the catalog, the three orders, the type filter, a link and Back, everything a source can say, where a container comes from, a key, and an older server without homes. Run: lua tools/collections_page_test.lua addon/Journal (Lua 5.3 or later); expected: collections page test OK.
local dir = arg and arg[1] or "addon/Journal"
arg = { dir }
local function read(path) local f = assert(io.open(path)) local s = f:read("*a") f:close() return s end
local source = read("tools/addon_smoke_test.lua")
-- Its own answers in place of the smoke test's.
local a = assert(source:find('\n\telseif cmd == "C" then', 1, true), "addon_smoke_test.lua no longer answers C")
local b = assert(source:find('\n\telseif cmd == "QSTI" then', a, true), "addon_smoke_test.lua no longer answers QSTI after C and W")
source = source:sub(1, a) .. [==[
	elseif cmd == "C" then
		local rows = {
			M = { "458,284,5656,1,1,0,1,0,horse", "470,308,2411,1,1,0,1,0,wolf", "32244,22720,25475,3,6,0,1,8,windrider",
				"99999,1,1,1,0,0,1,0", -- 99999: a spell the client doesn't have
				"90615,1,90615,4,20,0,0,0", -- nothing gives it (unobtainable): hidden unless asked for
				TEMPORARY and "472,23952,33176,3,256,0,64,0,carpet" or FORM and "472,6573,0,1,3080,1024,32,0,cat" or nil }, -- an item for a time, by the name of Pinto here
			P = { "10673,7385,8485,1,0,0,1,0", "10674,7384,8486,1,0,0,3,0" },
			T = { "1973,0,1973,3,0,0,2,0", "13379,0,13379,3,0,0,2,0" },
			A = { "5976,0,5976,1,0,0,1,0", "45,0,45,1,0,0,1,0" },
			K = { "159,0,159,1,0,0,1,0", "33447,0,33447,1,0,0,2,13" },
			U = { "4984,0,4984,3,0,0,2,0,movement", "38233,0,38233,1,64,0,64,13,cosmetic", "46779,0,46779,1,64,0,64,13,cosmetic" },
			F = { "6292,0,6292,1,0,0,128,0,held", "43627,0,43627,1,0,0,128,13,coin-gold", "7146,0,7146,1,128,0,2,0,key" },
		}
		local got = rows[args[3]] or {} -- a kind without rows here is an empty list
		if args[4] == "2" and not OLD_SERVER then -- with where each is listed by source, and the headings
			local homes = { M = { [458] = "1-1", [470] = "64-54218", [32244] = "1-4" }, T = { [1973] = "2-1", [13379] = "2-2" }, U = { [4984] = "2-1", [38233] = "256-17", [46779] = "256-9" }, F = { [6292] = "128-0", [43627] = "128-0", [7146] = "2-2" } }
			local names = { M = { "N,1-1,0,City Mounts", "N,1-4,0,Other Vendors", "N,64-54218,0,Landro's Gift Box" }, T = { "N,2-1,0,Raids", "N,2-2,0,Dungeons" }, U = { "N,2-1,0,Raids", "N,256-9,0,Hallow's End", "N,256-17,0,Winter Veil" }, F = { "N,2-2,0,Dungeons", "N,128-0,0,-" } }
			local out = {}
			for _, row in ipairs(names[args[3]] or {}) do table.insert(out, row) end
			if RIDES and args[3] == "M" then for i, name in ipairs({ "Water Walking", "Parachute", "Slow Fall", "Leaves a Trail" }) do table.insert(out, "N,ability-" .. i .. ",Spell_Frost_WindWalkOn," .. name) end end
			for _, row in ipairs(got) do
				local _, commas = row:gsub(",", "")
				table.insert(out, row .. (commas == 7 and ",-" or "") .. "," .. (homes[args[3]] and homes[args[3]][tonumber(row:match("^%d+"))] or "0-0") .. ((ENDS or RIDES) and args[3] == "M" and "," .. (ENDS and row:match("^458,") and 2 or 0) or "") .. (RIDES and args[3] == "M" and "," .. (RIDES[tonumber(row:match("^%d+"))] or "0-0-0-0-0") or ""))
			end
			got = out
		end
		list("C", req, args[3] .. ":" .. #got, got)
	elseif cmd == "W" and args[3] == "I" and args[4] == "54218" then
		list("W", req, "I:54218:2", { "V,0,900084,80000000,0,0,-,0,1,Meezlo Coinwhistle,GM Island,-,-,0,0,0,0,0", "H,1" })
	elseif cmd == "W" and args[3] == "M" and args[4] == "32244" then
		list("W", req, "M:32244:6", {
			"V,0,13217,0,50000,0,-,0,1,Thanthaldis Snowgleam,Alterac Mountains,-,Stormpike Guard,7,11,0,2,1",
			"D,1,1,0,0,0,0,1,0,Somebody,Westfall,255,-,1,42,1,0,-", "Q,2,7,80,0,1,0,World Event Dungeon - Coren Direbrew,-,-,2,1000000,-,0,0,Brewfest,1",
			"G,3,180662,50,0,0,0,1,Highland Mixed School,Terokkar Forest,255,-,5000,0,0,-,1", "I,4,54218,45,4490,0,-", "H,5",
		})
	elseif cmd == "W" then
		list("W", req, args[3] .. ":" .. args[4] .. ":3", {
			"V,0,384,1000000,0,0,-,0,1,Katie Hunter,Elwynn Forest,-",
			"D,1,30639,150,6,6,0,1,0,Edwin VanCleef,The Deadmines,0,-,639",
			"D,8,15954,100,159,3,0,1,0,Noth the Plaguebringer,Naxxramas,101,40 Player",
			"Q,2,166,22,9,1,1,The Defias Brotherhood,Gryan Stoutmantle,Westfall",
			"Q,2,9166,22,9,1,2,The Defias Brotherhood,Horde Giver,Orgrimmar", -- the Horde's version: one line
			"A,3,1234", "C,4,9999,202,250,Engineering,0,0,0", "T,5,2,20,0,0,1,12,Lord Grayson,Stormwind City",
			"N,6,Ask a GM%2C nicely.", "S,7,222,180,0", "B,8,5,60000000,0,1,Mister Chu,Booty Bay,Landro Longshot",
			"U,9,20,7,10000000,1,0,1,4,Mirabel Ashford,Stormwind City", "+,10,V,3",
		})]==] .. source:sub(b)
local first = assert(source:find('\nstep("raids tab', 1, true), "addon_smoke_test.lua no longer has its raids step")
source = source:sub(1, first) .. [==[
step("the Collections sidebar: by source, a category's list and count, a link into another, Back, the other orders, the type filter, and what a source says", function ()
	J.OpenSection("mounts", true)
	tick(1)
	local function listed()
		return #findAll(function (f) return f.__kind == "Button" and type(rawget(f, "entry")) == "table" and rawget(f, "marks") and f:IsVisible() end)
	end
	everyMount()
	local all = listed()
	everyMount(false)
	assert(all > 1 and not railRow("all") and listed() < all, "a row lists everything")
	-- A group only opens: Vendor holds two, Container one, which takes the group's name.
	assert(railRow("S:g1").category.total == 2 and railRow("S:64-54218").category.name == "Container" and not railRow("S:g64"), "by source")
	if not railRow("S:1-1") then railRow("S:g1").__scripts.OnClick(railRow("S:g1")) end -- open when the page starts in it
	tick(0.2)
	local city = railRow("S:1-1")
	assert(city.category.name == "City Mounts", "a heading's name")
	city.__scripts.OnClick(city)
	tick(0.5)
	assert(listed() == 1 and textShown("^Brown Horse$") and textShown("^Vendor: City Mounts$") and not textShown("^Blue Wind Rider$"), "City Mounts lists " .. listed())
	assert(textShown("Collected: |cffffffff0 / 1|r"), "the category's count")
	local tree = JournalCharDB.collectionTree.mounts
	Journal.ShowCollection("mounts", 32244)
	tick(0.5)
	assert(textShown("^Blue Wind Rider$") and tree.S == "S:1-4", "a link didn't open its mount's category: " .. tostring(tree.S))
	Journal.Back()
	tick(0.5)
	assert(textShown("^Brown Horse$") and tree.S == "S:1-1", "Back didn't return to City Mounts: " .. tostring(tree.S))
	for order, id in pairs({ R = "R:g3", E = "E:g0" }) do
		tree.order = order
		J.Fire("COLLECTION_OWNED", "mounts")
		tick(0.2)
		assert((railRow(id) or railRow(order .. ":3-1")) and not railRow("S:g1") and listed() >= 1 and listed() < all, "in the order " .. order)
	end
	tree.order, tree.S = nil, nil
	everyMount()
	J.SetFilterShown("mounts", "type-horse", false)
	tick(0.2)
	assert(listed() == all - 1 and not textShown("^Brown Horse$"), "the type filter")
	J.SetFilterShown("mounts", "type-horse", true)
	tick(0.2)
	everyMount(false)
	-- Every new thing a source says.
	Journal.ShowCollection("mounts", 32244)
	tick(1)
	tick(4)
	local source, said = sourceHover()
	assert(not textShown("^Where to get it$"), "the list is in the hover alone")
	local function says(...) for _, t in ipairs({ ... }) do assert(said:find(t), t .. " is not in:\n" .. said) end end
	says("Exalted with Stormpike Guard", "PvP rank 11", "only before progression stage 2")
	says("under 0.01%%", "only on the hard version", "Dungeon Finder: Coren Direbrew\n", "once a day, |cff66ccffDuring Brewfest")
	says("Fishing: Highland Mixed School", "Auction House\n", "0.45%%\n|cffc0c0c0To get that:|r Vendor: Meezlo Coinwhistle %- GM Island")
	assert(not said:find("about 1 in"), "a chance is a percentage alone")
	local best, does = J.LikeliestSource({ { kind = "H" }, { kind = "D", placed = true, name = "Somebody", ppm = 20000, zones = { { zone = 12, map = 0, count = 1 } } }, { kind = "D", placed = true, name = "Another", ppm = 50000, zones = { { zone = 12, map = 0, count = 1 } } }, { kind = "D", placed = true, name = "On no map", ppm = 90000 } }, "M", 470)
	assert(best.name == "Another" and does == "Click to see Another on Exploration.", "the likeliest drop")
	-- A creature in a dungeon opens the dungeon, never a flag on the map.
	do
		local open, id, opts = J.OpenInstance
		J.OpenInstance = function (i, o) id, opts = i, o end
		local inside = { kind = "D", placed = true, name = "Somebody", ppm = 20000, inside = 47 }
		local _, line = J.LikeliestSource({ inside })
		assert(line == "Click to open its dungeon.", tostring(line))
		select(3, J.LikeliestSource({ inside }, "M", 470))()
		assert(id == 47 and opts.trash == true, "the Source button opens the dungeon of a creature in it")
		J.OpenInstance = open
	end
	assert(J.LikeliestSource({ { kind = "H" }, { kind = "R" } }) == nil, "the auction house opens nothing")
	best, does = J.LikeliestSource({ { kind = "I", item = 54218, ppm = 4490, from = { kind = "V", placed = true, name = "Meezlo" } }, { kind = "A", achievement = 1234 } })
	assert(best.kind == "A" and does == "Click to open the achievement.", "an achievement before a box")
	source.__scripts.OnClick(source)
end)

step("a key: collected by having had it, with no slot", function ()
	JournalCharDB.cabinet = { fish = { organize = "source", at = { source = "S:2-2" } } } -- Treasures opens by kind
	J.OpenSection("fish", true)
	tick(4)
	local b = find(function (f) return f.__kind == "Button" and type(rawget(f, "entry")) == "table" and f.entry.id == 7146 and f:IsVisible() end)
	b.__scripts.OnClick(b)
	tick(0.3)
	assert(textShown("get one on any character") and not textShown("here to collect it"), "a key's line, or it has a slot")
	assert(railRow("S:2-2").category.name == "Drop" and railRow("S:128-0").category.total == 2, "Treasures by source")
end)

step("what leaves at a stage", function ()
	ENDS = true
	local has, stage = J.Has, J.state
	J.Has = function (f) return f == J.HELLO_PROGRESSION or has(f) end
	J.Fire("CACHE_RESET")
	J.Cache().collections = nil
	J.OpenSection("mounts", true)
	tick(3)
	local horse
	J.LoadCatalog("mounts", function (c) horse = c.byId[458] end)
	assert(horse.ends == 2, "the end of an entry wasn't read")
	for _, case in ipairs({ { 1, "leaves", "Progression: before stage 2" }, { 2, "gone", "Gone since stage 2" }, { 18, "gone", "Gone since stage 2" } }) do
		J.state = case[1]
		assert(J.LeaveState(2, false) == case[2] and J.LeaveTag(2, false):find(case[3], 1, true) and J.LeaveState(2, true) == "had" and not J.LeaveTag(0) and not J.LeaveTag(nil), "the mark at stage " .. case[1])
	end
	J.state = 1
	J.OpenSection("toys", true) tick(1)
	J.OpenSection("mounts", true) tick(3)
	everyMount()
	assert(textShown("Progression: before stage 2"), "no mark in the list")
	J.Has, J.state, ENDS = has, stage, nil
	J.OpenSection("fish", true)
	tick(1)
end)

step("mounts by function and by best", function ()
	RIDES = { [458] = "60-0-0-0-8", [470] = "100-0-0-1-0", [32244] = "100-280-0-2-0", [90615] = "100-280-0-0-0", [99999] = "130-310-280-31-0" }
	J.Fire("CACHE_RESET")
	J.Cache().collections = nil
	J.SetMasterView("E")
	J.OpenSection("mounts", true)
	tick(3)
	assert(J.HasRides(), "the speeds weren't read")
	local choice = JournalCharDB.collectionTree.mounts
	local function redraw() J.Fire("COLLECTION_OWNED", "mounts") tick(0.2) end
	choice.order = "F"
	redraw()
	assert(railRow("F:gground") and not railRow("F:gswimming") and not railRow("S:g1"), "by function")
	assert(not find(function (f) return f.__text == "Best Mounts" and f:IsVisible() end), "the Best Mounts button is still there")
	choice.order = "B"
	redraw()
	local function rows()
		local out = {}
		for _, f in ipairs(findAll(function (f) return f.__kind == "Button" and type(rawget(f, "entry")) == "table" and rawget(f, "marks") and f:IsVisible() end)) do table.insert(out, f.entry.id) end
		return out
	end
	local function open(id) local r = railRow(id) if r and not railRow((id:gsub("^B:g", "B:")) .. "-" .. (id == "B:gnoskill" and "land" or id == "B:gabilities" and "waterwalk" or "ground")) then r.__scripts.OnClick(r) tick(0.2) end end
	local function go(id) open((id:gsub("^B:(%a+)-.*$", "B:g%1"))) local r = assert(railRow(id), "no category " .. id) r.__scripts.OnClick(r) tick(0.2) end
	local function named(id) return railRow(id) and railRow(id).category.name end
	go("B:speeds-ground")
	assert(railRow("B:gspeeds") and railRow("B:gabilities") and railRow("B:gnoskill") and not railRow("S:g1"), "by best: the folders")
	assert(named("B:speeds-ground") == "Ground +100%" and named("B:speeds-flight") == "Flying +280%" and not railRow("B:speeds-swim"), "the speeds: " .. tostring(named("B:speeds-ground")))
	assert(#rows() == 3, "every tie on the ground: " .. #rows())
	assert(find(function (f) return f.__text == "Source" and f:IsVisible() end) and find(function (f) return f.__kind == "Button" and f.__text == "Organize" and f:IsVisible() end), "the usual page")
	go("B:speeds-flight")
	assert(#rows() == 2, "the fastest in the air: " .. #rows())
	go("B:noskill-land")
	assert(#rows() == 1 and rows()[1] == 458 and not railRow("B:noskill-water"), "no riding skill")
	-- The Filter comes before the best is picked, and the view decides whose.
	go("B:speeds-ground")
	J.SetFilterShown("mounts", "missing", false)
	tick(0.2)
	assert(#rows() == 1 and named("B:speeds-ground") == "Ground +100%" and not railRow("B:speeds-flight"), "only collected")
	J.SetFilterShown("mounts", "missing", true)
	J.SetMasterView("C")
	tick(0.3)
	assert(#rows() == 1 and not railRow("B:speeds-flight"), "this character's")
	J.SetFilterShown("mounts", "collected", false)
	tick(0.2)
	assert(railRow("B:speeds-flight"), "what this character lacks")
	J.SetFilterShown("mounts", "collected", true)
	J.SetMasterView("E")
	tick(0.3)
	-- A row picks its mount; a link to one that isn't listed goes to its source, and Back returns.
	go("B:speeds-flight")
	local row = find(function (f) return f.__kind == "Button" and type(rawget(f, "entry")) == "table" and rawget(f, "marks") and f.entry.id == 32244 and f:IsVisible() end)
	row.__scripts.OnClick(row, "LeftButton")
	tick(0.3)
	assert(textShown("Flying mount") and railRow("B:gspeeds"), "a click on a row")
	Journal.ShowCollection("mounts", 458)
	tick(0.5)
	assert(railRow("S:g1") and textShown("Ground mount"), "a link stayed in the order by best")
	Journal.Back()
	tick(0.5)
	assert(railRow("B:gspeeds") and textShown("Flying mount"), "Back didn't return to the order by best")
	choice.order = nil
	redraw()
	RIDES = nil
	J.OpenSection("fish", true)
	tick(1)
end)

step("a temporary mount: collected once ridden, never summoned from the page, and no favorite; and one whose achievement only begins before a stage", function ()
	RIDES, TEMPORARY = { [458] = "60-0-0-0-8", [472] = "60-150-0-0-8" }, true
	J.Fire("CACHE_RESET")
	J.Cache().collections = nil
	J.SetMasterView("E")
	J.OpenSection("mounts", true)
	tick(3)
	local e
	J.LoadCatalog("mounts", function (c) e = c.byId[472] end)
	assert(e and e.temporary and J.MountFunction(e) == "temporary" and not J.CanFavorite("mounts", e), "not temporary")
	assert(#J.BestMounts({ e }, { abilities = {} })[1].sections[2].list == 0, "the best is one that is gone in some days")
	local request = J.Request
	local who = 0
	J.Request = function (cmd, args, done) if cmd == "OWN" then done({ rows = { { "472", tostring(who) } }, meta = {} }) return end return request(cmd, args, done) end
	local function seen(value)
		who = value
		J.Fire("CACHE_RESET")
		J.RefreshOwners("mounts")
		local out = {}
		for _, view in ipairs({ "E", "H", "A", "C" }) do table.insert(out, J.OwnedIn("mounts", e, view) and view or "-") end
		return table.concat(out)
	end
	assert(seen(0) == "----" and seen(4) == "E-A-" and seen(3) == "EH-C", "who has ridden it")
	assert(not J.Owned("mounts", e), "it can be summoned from the page")
	J.Request = request
	-- Of three stages: before the end, and after it with and without a part that can still be finished.
	local state = J.state
	J.state = 5
	assert(J.LeaveState(8, false, true) == "leaves" and J.LeaveState(8, false) == "leaves", "before the stage")
	J.state = 10
	assert(J.LeaveState(8, false, true) == "begun" and J.LeaveState(8, false) == "gone" and J.LeaveState(8, true, true) == "had", "after the stage")
	assert(not J.LeaveTag(8, false, true):find("Gone") and J.LeaveNote(8, true):find("the rest can be done later"), "it says gone")
	J.state = state
	RIDES, TEMPORARY = nil, nil
	J.OpenSection("fish", true)
	tick(1)
end)

step("a druid's form: learned as a spell, dragged from the spellbook, and cast by its button", function ()
	RIDES, FORM = { [472] = "0-0-0-0-0" }, true
	J.Fire("CACHE_RESET")
	J.Cache().collections = nil
	J.SetMasterView("E")
	local known, name, link, pickup = IsSpellKnown, GetSpellName, GetSpellLink, PickupSpell
	local has, book, got = false, true, nil
	IsSpellKnown = function (id) return has and id == 472 end
	GetSpellName = function (slot) if slot == 1 then return "Attack" elseif slot == 2 and book then return "Pinto" end end
	GetSpellLink = function (slot, kind) if kind == BOOKTYPE_SPELL then return "|cff71d5ff|Hspell:" .. (slot == 2 and 472 or 6603) .. "|h[x]|h|r" end return "|cff71d5ff|Hspell:" .. slot .. "|h[x]|h|r" end
	PickupSpell = function (slot) got = slot end
	J.OpenSection("mounts", true)
	tick(3)
	local e
	J.LoadCatalog("mounts", function (c) e = c.byId[472] end)
	assert(e and e.form and e.shapeshift and J.MountFunction(e) == "shapeshift", "not a form")
	J.PickupCompanion("mounts", e)
	assert(not J.Owned("mounts", e) and not J.FormSlot(e) and not got, "one it doesn't know is dragged")
	has = true
	J.PickupCompanion("mounts", e)
	assert(J.Owned("mounts", e) and J.FormSlot(e) == 2 and got == 2, "it isn't dragged from the spellbook")
	J.Fire("COMPANIONS")
	tick(1)
	book = false -- a better form took its place there
	assert(J.Owned("mounts", e) and not J.FormSlot(e), "one that left the spellbook is dragged")
	IsSpellKnown, GetSpellName, GetSpellLink, PickupSpell = known, name, link, pickup
	RIDES, FORM = nil, nil
	J.OpenSection("fish", true)
	tick(1)
end)

step("a server without homes", function ()
	OLD_SERVER = true
	J.Fire("CACHE_RESET")
	J.Cache().collections = nil
	J.OpenSection("mounts", true)
	tick(3)
	everyMount(false)
	for _, o in ipairs(J.CollectionOrders("mounts")) do assert(o.key ~= "B" and o.key ~= "F", "an order by speed without speeds") end
	assert(railRow("S:1-0") and railRow("S:1-0").category.name == "Vendor", "the sources stand in for the homes")
end)
print(errors == 0 and "collections page test OK" or errors .. " error(s)")
]==]
assert(load(source, "@collections_page_test"))()

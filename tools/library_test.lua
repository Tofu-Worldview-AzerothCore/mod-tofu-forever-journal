-- The Library (TofuLibrary.lua) on the smoke test's stand-in for the game, beyond what addon_smoke_test.lua walks through: Organize, counting and views, where a book stands, the shapes and pieces of what is on the shelves, the Loose Leaf's slots, sources, and drops, and Back over both views. Runs addon_smoke_test.lua with its own server answers (field order as src/JournalTofuLibrary.cpp sends them) and steps. Run: lua tools/library_test.lua addon/Journal (Lua 5.3 or later); expected: library test OK.
local dir = arg and arg[1] or "addon/Journal"
arg = { dir }
local function read(path) local f = assert(io.open(path)) local s = f:read("*a") f:close() return s end
local source = read("tools/addon_smoke_test.lua")
local function put(old, new)
	local a, b = source:find(old, 1, true)
	assert(a, "addon_smoke_test.lua no longer has: " .. old)
	source = source:sub(1, a - 1) .. new .. source:sub(b + 1)
end
put('\telseif cmd == "LIBS" then', '\telseif cmd == "LIBL" or cmd == "LIBP" or cmd == "LIBT" or cmd == "LIBH" then\n\t\tSLOTS(cmd, req, args, list, reply)\n\telseif cmd == "LIBS" then')
-- three papers a quest takes back: one missing, one in the bags, one handed in unread; and one that Treasures has too
put('"L,778,4004,1,2,0,1,Q,Horde Orders,p12,0" })', '"L,778,4004,1,2,0,1,Q,Horde Orders,p12,0", "L,801,8001,1,0,0,1,Q,Deed to the Farm,p1519,1", "L,802,8002,1,0,0,1,Q,Sealed Report,p1519,1", "L,803,8003,1,0,0,1,Q,Love Letter,p1519,1", "L,6292,8004,1,0,0,1,C,Fishing Guide,p200036,2" })')
put('{ "1001,1700000000,Tester", "2002,1700000100,Altchar" }', 'READS()')
local first = assert(source:find('\nstep("raids tab', 1, true), "addon_smoke_test.lua no longer has its raids step")
source = source:sub(1, first) .. [==[
CHECK({ step = step, tick = tick, find = find, findAll = findAll, textShown = textShown, buttonShown = buttonShown, clickRail = clickRail, railRow = railRow, fire = fire, sent = sent, menu = function () return lastMenu end, tip = function () return tipLines end, errors = function () return errors end, cursor = function (item) cursorItem = item end })
]==]

date = date or os.date

local asked, kept, carried = {}, {}, { [777] = true, [778] = true, [802] = true, [6292] = true }
local filed = false
function READS()
	local rows = { "1001,1700000000,Tester", "2002,1700000100,Altchar" }
	table.insert(rows, filed and "8003,1700000200,Tester" or "H,803,Altchar")
	return rows
end
function SLOTS(cmd, req, args, list, reply)
	asked[cmd] = (asked[cmd] or 0) + 1
	if cmd == "LIBL" then
		local rows = {}
		for _, l in ipairs({ { 777, 2002 }, { 778, 4004 }, { 801, 8001 }, { 802, 8002 }, { 803, 8003 }, { 6292, 8004 } }) do table.insert(rows, l[1] .. "," .. l[2] .. "," .. (kept[l[1]] and 1 or 0) .. "," .. (carried[l[1]] and 1 or 0) .. "," .. (kept[l[1]] or "-") .. "," .. (kept[l[1]] and 1700000000 or 0)) end
		list(cmd, req, tostring(#rows), rows)
		return
	end
	local id = tonumber(args[3])
	if FULL then list(cmd, req, "0:err:Your bags are full.", {}) return end
	if cmd == "LIBH" then filed = true list(cmd, req, "0:ok:-", {}) return end
	if cmd == "LIBP" then kept[id], carried[id] = "Tester", nil else kept[id], carried[id] = nil, true end
	list(cmd, req, "0:ok:-", {})
end

function CHECK(t)
	local J, tick, find, textShown = Journal, t.tick, t.find, t.textShown
	local function click(b) b.__scripts.OnClick(b, "LeftButton") tick(1) end
	local function entry(name) return find(function (f) local e = rawget(f, "entry") return type(e) == "table" and e.name == name and e.book and f:IsVisible() end) end
	local function slot() return assert(find(function (f) local l = rawget(f, "line") return type(l) == "table" and l.drop and f:IsVisible() end), "no slot in the panel") end
	local function view(text) click(assert(find(function (f) return f.__kind == "Button" and rawget(f, "text") and type(f.text) == "table" and f.text.__text == text and rawget(f, "key") and f:IsVisible() end), "no switch " .. text)) end
	local function row(text) return find(function (f) return f.__kind == "Button" and rawget(f, "line") and rawget(f, "name") and f.name.__text and f.name.__text:find(text) and f:IsVisible() end) end

	t.step("the Archive's sidebar is Exploration's, and a book counts once in a continent", function ()
		J.SetMasterView("E")
		J.OpenSection("library", true) tick(2)
		local e = assert(t.railRow("E"), "no Eastern Kingdoms").category
		assert(e.done == 1 and e.total == 4 and t.railRow("D").category.total == 1, "counts " .. e.done .. " / " .. e.total)
		assert(not textShown("^Every shelf$") and not textShown("^Letters$") and not textShown("^Carried$"), "an old row is still there")
		t.clickRail(12)
		assert(textShown("^1 of 3 read$"), "the case's count")
		local done, total = J.CountBooks("E", nil)
		assert(total == 11, "all of the Library: " .. total)
		done, total = J.CountBooks("A", nil)
		assert(total == 10, "without the Horde's own: " .. total)
	end)
	t.step("every thing in the shape of what it is, its pieces inside their sheets", function ()
		for name, p in pairs(J.BOOK_ART) do assert(p[1] + p[3] <= 1024 and p[2] + p[4] <= 512, name .. " runs off its sheet") end
		for name, p in pairs(J.BOOK_TITLES) do
			assert(p[2] + p[4] <= 1024 and p[3] + J.BOOK_TITLE_HIGH <= 1024 and p[5] >= 1 and p[5] <= 3, name)
			assert(p[4] <= J.BOOK_ART["leather" .. p[5]][3], name .. " is wider than its spine")
		end
		assert(J.BOOK_TITLE_HIGH + 4 * 13 <= J.BOOK_ART.leather1[4], "a title reaches into the metal")
		local grave, scroll, book = entry("Old Gravestone"), entry("First History Scroll"), entry("The Kaldorei and the Well of Eternity")
		assert(grave.art:IsShown() and not grave.mat:IsShown() and scroll.mat:IsShown() and not scroll.art:IsShown() and book.art:IsShown() and book.over:IsShown(), "the layers")
		for _, a in ipairs({ grave, scroll, book }) do for _, b in ipairs({ grave, scroll, book }) do assert(a == b or a:GetParent() ~= b:GetParent() or select(4, a:GetPoint()) ~= select(4, b:GetPoint()), "two things in one spot") end end
	end)
	t.step("where a book stands", function ()
		click(entry("The Kaldorei and the Well of Eternity"))
		local here = assert(row("^Stormwind City$"), "no Stormwind")
		here.__scripts.OnEnter(here)
		local lines = table.concat(t.tip(), "\n")
		assert(lines:find("120 yards", 1, true) and lines:find("Exploration", 1, true), lines)
		assert(assert(row("^Elwynn Forest$")).figure.__text == "2 copies", "the copies")
		click(row("^Elwynn Forest$"))
		assert(J.view.section == "explore", "a zone didn't open Exploration")
		Journal.Back() tick(1)
		assert(J.view.section == "library" and textShown("^Where to read it$"), "Back to the book")
	end)
	t.step("Organize: by expansion, and by kind without repeats", function ()
		local page = J.libraryTab.pages.archive
		page.OpenAt("kind", "books") tick(1)
		local n = 0
		for _, f in ipairs(t.findAll(function (f) local e = rawget(f, "entry") return type(e) == "table" and e.book and e.book.id == 1001 and f:IsVisible() end)) do n = n + 1 end
		assert(n == 1 and t.railRow("graves").category.total == 1 and t.railRow("books").category.total == 2, "by kind")
		assert(not t.railRow("curios"), "a kind with nothing in it")
		page.OpenAt("place", 12) tick(1)
	end)
	t.step("the Loose Leaf: a slot for each paper", function ()
		view("Loose Leaf")
		assert(t.railRow("anywhere") and t.railRow("E").category.total == 4 and textShown("^0 of 1 filled$"), "its sidebar")
		t.clickRail("anywhere")
		click(entry("A Letter"))
		assert(textShown("Missing.|r You have one") and textShown("^Where to get it$"), "the panel")
		click(slot())
		assert(asked.LIBP == 1 and textShown("In its slot.|r Kept by Tester") and textShown("^1 of 1 filled$") and t.railRow("anywhere").category.done == 1, "putting in")
		FULL = true click(slot()) FULL = nil
		assert(textShown("^1 of 1 filled$"), "a refusal changed the slot")
		click(slot())
		assert(asked.LIBT == 2 and textShown("^0 of 1 filled$"), "taking out")
		-- dropped on it
		t.cursor(778) slot().__scripts.OnReceiveDrag(slot()) tick(1)
		assert(asked.LIBP == 1, "another item was put in")
		t.cursor(777) slot().__scripts.OnReceiveDrag(slot()) t.cursor(nil) tick(1)
		assert(asked.LIBP == 2 and textShown("^1 of 1 filled$"), "a drop")
		click(slot())
	end)
	t.step("a paper a quest hands out: read first, and its source is the quest", function ()
		t.clickRail("E")
		if not t.railRow(12) then t.clickRail("E") end
		t.clickRail(12)
		click(entry("Horde Orders"))
		local before = asked.LIBP
		click(slot())
		assert(asked.LIBP == before, "a paper not read yet was put in")
		local group = assert(row("Quests"), "no group Quests")
		if not row("Oh Brother") then click(group) end
		local quest = assert(row("Oh Brother"), "the quest isn't named")
		quest.__scripts.OnEnter(quest)
		assert(table.concat(t.tip(), "\n"):find("open this quest", 1, true), "the quest doesn't open")
		J.SetMasterView("A") tick(1)
		assert(not entry("Horde Orders") and not t.railRow(12), "the Horde's own paper on Alliance")
		J.SetMasterView("E") tick(1)
	end)
	t.step("papers a quest takes back: recorded by reading, in the bags or from the Library's copy", function ()
		if not t.railRow(1519) then t.clickRail("E") end
		t.clickRail(1519)
		assert(textShown("^0 of 3 filled$"), "the three of Stormwind")
		local puts = asked.LIBP
		click(entry("Deed to the Farm"))
		assert(textShown("Missing.|r A quest takes it back") and t.buttonShown("Read").why:IsShown(), "one nobody had")
		click(entry("Sealed Report"))
		assert(textShown("You have it: right.click it in your bags") and t.buttonShown("Read").why:IsShown(), "one in the bags")
		click(slot())
		t.cursor(802) slot().__scripts.OnReceiveDrag(slot()) t.cursor(nil) tick(1)
		assert(asked.LIBP == puts, "a paper a quest needs was put in a slot")
		click(entry("Love Letter"))
		assert(textShown("Handed in by Altchar, not read yet") and not textShown("^Not read yet") and not t.buttonShown("Read").why:IsShown(), "one handed in unread")
		click(t.buttonShown("Read"))
		assert(asked.LIBH == 1, "not asked") assert(t.buttonShown("Back to the shelf"), "its text isn't open") assert(textShown("Recorded.|r"), "not recorded")
		click(t.buttonShown("Back to the shelf"))
		assert(textShown("^1 of 3 filled$"), "the count after it")
		J.LoadBooksRead("E", function () end, true) tick(1)
		click(t.buttonShown("Read"))
		assert(asked.LIBH == 1 and t.buttonShown("Back to the shelf"), "a second time it is only opened")
		click(t.buttonShown("Back to the shelf"))
	end)
	t.step("a book that Treasures has too: one slot, a link each way", function ()
		t.clickRail("D")
		if not t.railRow(200036) then t.clickRail("D") end
		t.clickRail(200036)
		click(entry("Fishing Guide"))
		local link = assert(row("^Also on Treasures$"), "no link to Treasures")
		click(link)
		assert(J.view.section == "fish", "Treasures didn't open: " .. tostring(J.view.section))
		local back = assert(t.buttonShown("Library"), "no button to the Library")
		click(back)
		assert(J.view.section == "library" and textShown("^Also on Treasures$"), "the Library didn't open on it")
		Journal.ShowCollection("fish", 43627) tick(1)
		assert(not t.buttonShown("Library"), "a thing with no text has the button")
		J.OpenSection("library", true) tick(1)
	end)
	t.step("Back over the two views, and the text that was open", function ()
		J.OpenLibrary(1001) tick(1)
		assert(t.buttonShown("Back to the shelf"), "the text")
		view("Loose Leaf")
		assert(not t.buttonShown("Back to the shelf"), "the text over the other view")
		Journal.Back() tick(1)
		assert(t.buttonShown("Back to the shelf"), "Back to the text")
		J.OpenShelf(200036) tick(1)
		assert(entry("Mine Ledger") and textShown("^The Deadmines$"), "a dungeon's shelf")
		-- what the Library no longer has opens it and nothing else
		J.OpenLibrary(987654) tick(1)
		assert(J.view.section == "library", "an unknown book")
		J.StartOver()
		J.OpenSection("library", true) tick(1)
		assert(t.railRow("E") and not textShown("filled$"), "it didn't start over on the Archive")
	end)
	assert(t.errors() == 0, "errors in the steps above")
	print("library test OK")
end

assert(load(source, "addon_smoke_test.lua"))()

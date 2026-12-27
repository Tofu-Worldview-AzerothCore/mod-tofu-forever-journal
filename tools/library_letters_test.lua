-- The Library's slots for letters (TofuLibrary.lua) on the smoke test's stand-in for the game: the rack and its count, putting in and taking out, a letter not read yet, a challenge's question, and the slot on an open letter (addon_smoke_test.lua itself is a server without them). Runs addon_smoke_test.lua with its own server answers (field order as src/JournalTofuLibrary.cpp sends them) and steps. Run: lua tools/library_letters_test.lua addon/Journal (Lua 5.3 or later); expected: library letters test OK.
local dir = arg and arg[1] or "addon/Journal"
arg = { dir }
local function read(path) local f = assert(io.open(path)) local s = f:read("*a") f:close() return s end
local source = read("tools/addon_smoke_test.lua")
local function put(old, new)
	local a, b = source:find(old, 1, true)
	assert(a, "addon_smoke_test.lua no longer has: " .. old)
	source = source:sub(1, a - 1) .. new .. source:sub(b + 1)
end
put('\telseif cmd == "LIBS" then', '\telseif cmd == "LIBL" or cmd == "LIBP" or cmd == "LIBT" then\n\t\tLETTERS(cmd, req, args, list, reply)\n\telseif cmd == "LIBS" then')
local first = assert(source:find('\nstep("raids tab', 1, true), "addon_smoke_test.lua no longer has its raids step")
source = source:sub(1, first) .. [==[
CHECK({ step = step, tick = tick, find = find, textShown = textShown, buttonShown = buttonShown, clickRail = clickRail, fire = fire, menu = function () return lastMenu end, tip = function () return tipLines end, errors = function () return errors end })
]==]

date = date or os.date

local asked, kept, carried = {}, {}, { [777] = true, [778] = true }
function LETTERS(cmd, req, args, list, reply)
	asked[cmd] = (asked[cmd] or 0) + 1
	if cmd == "LIBL" then
		local rows = {}
		for _, l in ipairs({ { 777, 2002 }, { 778, 4004 } }) do table.insert(rows, l[1] .. "," .. l[2] .. "," .. (kept[l[1]] and 1 or 0) .. "," .. (carried[l[1]] and 1 or 0) .. "," .. (kept[l[1]] or "-") .. "," .. (kept[l[1]] and 1700000000 or 0)) end
		list(cmd, req, #rows .. ":" .. (CHALLENGE and "1:Hardcore" or "0:-"), rows)
		return
	end
	local id = tonumber(args[3])
	if FULL then list(cmd, req, "0:err:Your bags are full.", {}) return end
	if cmd == "LIBP" then kept[id], carried[id] = "Tester", nil else kept[id], carried[id] = nil, true end
	list(cmd, req, "0:ok:-", {})
end

function CHECK(t)
	local J, tick, find, textShown = Journal, t.tick, t.find, t.textShown
	local function slot(item) return find(function (f) return f.__kind == "Button" and rawget(f, "letter") and f.letter.item == item and f:IsVisible() end) end
	local function row(id) return find(function (f) return f.__kind == "Button" and rawget(f, "category") and f.category.id == id and f:IsVisible() end) end
	local function pick(id) local b = assert(row(id), "no sidebar row " .. id) b.__scripts.OnClick(b) tick(1) end
	local function click(item) local b = assert(slot(item), "no slot for " .. item) b.__scripts.OnClick(b) tick(1) end
	t.step("the rack", function ()
		J.SetMasterView("E")
		J.OpenSection("library", true) tick(2)
		local r = assert(row("letters"), "no row Letters")
		assert(r.category.done == 0 and r.category.total == 2, "its count")
		pick("letters")
		assert(textShown("^0 of 2 kept$") and slot(777) and slot(778) and textShown("^A Letter$") and textShown("^You have it: click the slot to keep it$") and textShown("^You have it: read it first$"), "the rack")
	end)
	t.step("putting in and taking out", function ()
		click(778)
		assert(not asked.LIBP, "a letter not read yet was put in")
		click(777)
		assert(asked.LIBP == 1 and textShown("^1 of 2 kept$") and textShown("^Kept by Tester$") and row("letters").category.done == 1, "putting in")
		FULL = true click(777) FULL = nil
		assert(textShown("^1 of 2 kept$"), "a refusal changed the rack")
		click(777)
		assert(asked.LIBT == 2 and textShown("^0 of 2 kept$"), "taking out")
	end)
	t.step("a challenge asks first", function ()
		CHALLENGE = true
		t.fire("BAG_UPDATE", 0) tick(2)
		local old, shown = StaticPopup_Show, nil
		StaticPopup_Show = function (which, text, _, fn) shown = { which, text, fn } end
		local before = asked.LIBP
		click(777)
		assert(shown and shown[1] == "JOURNAL_LETTER_CHALLENGE" and shown[2] == "Hardcore" and asked.LIBP == before, "no question")
		StaticPopupDialogs.JOURNAL_LETTER_CHALLENGE.OnAccept(nil, shown[3]) tick(1)
		assert(asked.LIBP == before + 1 and textShown("^1 of 2 kept$"), "Yes didn't put it in")
		StaticPopup_Show, CHALLENGE = old, nil
	end)
	t.step("an open letter has its slot, another book none", function ()
		local name = assert(find(function (f) return f.__kind == "Button" and rawget(f, "slot") and rawget(f, "book") and f.book.id == 2002 and f:IsVisible() end), "no row for the letter")
		name.__scripts.OnClick(name) tick(1)
		assert(t.buttonShown("Back to the shelf") and slot(777), "no slot on the open letter")
		click(777)
		assert(carried[777] and t.buttonShown("Back to the shelf"), "its slot doesn't take it out")
		local back = t.buttonShown("Back to the shelf") back.__scripts.OnClick(back) tick(1)
		assert(textShown("^0 of 2 kept$"), "back to the rack")
		pick("all")
		assert(not textShown("kept$") and textShown("of %d+ read$"), "the shelves after the rack")
		J.libraryTarget = { book = 1001 } J.Fire("LIBRARY_TARGET") tick(1)
		assert(t.buttonShown("Back to the shelf") and not slot(777), "a slot on a book that isn't a letter")
	end)
	assert(t.errors() == 0, "errors in the steps above")
	print("library letters test OK")
end

assert(load(source, "addon_smoke_test.lua"))()

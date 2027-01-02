-- The item pages of Collections (TofuCabinet.lua, CollectionChains.lua) on the smoke test's stand-in for the game: the lists of chains against tools/item_pages.tsv, By effect first and no row for everything, a chain as one place that is collected once every slot is, its slots in the panel, a drop on it, Pinned, the search and the Filter through a chain, a link to one of a chain, by source, a consumable, clothes on the bare character, a held thing by itself, what left a page with its item still in the slot, and a slot that opens in one place only. Run: lua tools/cabinet_test.lua addon/Journal (Lua 5.3 or later); expected: cabinet test OK.
local dir = arg and arg[1] or "addon/Journal"
arg = { dir }
local function read(path) local f = assert(io.open(path)) local s = f:read("*a") f:close() return s end

-- The chains: every item is on an item page, all of a chain on the same one, and none in two.
Journal = {}
assert(loadfile(dir .. "/CollectionChains.lua"))()
local pages, seen = {}, {}
for page, item in read(dir .. "/../../tools/item_pages.tsv"):gmatch("([%a]+)\t[%w%-]+\t(%d+)\t") do pages[tonumber(item)] = page end
for _, c in ipairs(Journal.COLLECTION_CHAINS) do
	local page, n
	for id in c[2]:gmatch("%d+") do
		id = tonumber(id)
		assert(pages[id], c[1] .. ": " .. id .. " is on no page")
		assert(not page or page == pages[id], c[1] .. ": on two pages")
		assert(not seen[id], id .. " is in two chains")
		page, seen[id], n = pages[id], true, (n or 0) + 1
	end
	assert(n > 1, c[1] .. " has one item")
end
Journal = nil

local source = read("tools/addon_smoke_test.lua")
local function put(old, new)
	local a, b = source:find(old, 1, true)
	assert(a, "addon_smoke_test.lua no longer has: " .. old)
	source = source:sub(1, a - 1) .. new .. source:sub(b + 1)
end
-- Five runes with the third in its slot and the second in the bags, one faction's callers, an item alone, a drink, and two shirts, one in its slot.
put('\telseif cmd == "C" then', [==[
	elseif cmd == "C" then
		local rows = {
			U = { "46081,0,46081,3,0,0,1,0,ward,-,1-1", "46082,0,46082,3,0,0,1,0,ward,-,1-1", "46083,0,46083,3,0,0,1,0,ward,-,1-1", "46084,0,46084,3,0,0,1,0,ward,-,1-1", "46085,0,46085,3,0,0,1,0,ward,-,1-1",
				"14022,0,14022,3,2,0,4,0,summon,-,4-1", "14023,0,14023,3,1,0,4,0,summon,-,4-1", "1973,0,1973,3,0,0,2,0,movement,-,2-1" },
			K = { "159,0,159,1,0,0,1,0,water,-,1-1", "2593,0,2593,1,0,0,1,0,alcohol,-,1-1", "25884,0,25884,1,16,0,0,0,water,-,0-0" }, -- the last: nothing gives it
			A = { "45,0,45,1,0,0,1,0,shirt-city,-,1-1", "53,0,53,1,0,0,1,0,shirt-city,-,1-1", "2105,0,2105,1,16,0,0,0,shirt-city,-,0-0" }, -- the last: nothing gives it
			F = { "19228,0,19228,3,0,0,1,0,deck,-,1-1", "42953,0,42953,3,16,0,0,0,deck,-,0-0" }, -- a deck, and an envelope nothing gives
		}
		local out = { "N,1-1,0,Other Vendors", "N,2-1,0,Raids", "N,4-1,0,Quest Chains" }
		for _, r in ipairs(rows[args[3]] or {}) do
			local head, home = r:match("^(.*),%-,([%d%-]+)$")
			table.insert(out, head .. "," .. home)
		end
		list("C", req, args[3] .. ":" .. #out, out)
	elseif cmd == "TRPL" then
		local out = { "46083,12,Altchar,1700000000,0" .. (INSIDE and ",Tempest Keep,-" or ""), "53,12,Altchar,1700000000,0,-,-" }
		for item, letter in pairs(LEFT or {}) do table.insert(out, item .. ",12,Altchar,1700000200,0,-," .. letter) end
		for item in pairs(PUT or {}) do table.insert(out, item .. ",11,Tester,1700000100,1") end
		list("TRPL", req, tostring(#out), out)
	elseif cmd == "TRPW" then
		LEFT[tonumber(args[3])] = nil
		list("TRPW", req, "0:ok:", {})
	elseif cmd == "TRPD" then
		PUT = PUT or {}
		PUT[tonumber(args[3])] = true
		list("TRPD", req, "0:ok:", {})
	elseif cmd == "O" and USED then
		list("O", req, "1", { "159,4" })
	elseif cmd == "C-old" then]==])
put('function GetContainerItemLink(bag, slot)', 'function GetContainerItemLink(bag, slot) if bag == 0 and slot == 2 then return "|Hitem:46082:0|h[Rune]|h" end')
put('function PickupContainerItem(bag, slot)', 'function PickupContainerItem(bag, slot) if slot == 2 then cursorItem = 46082 return end')
local first = assert(source:find('\nstep("raids tab', 1, true), "addon_smoke_test.lua no longer has its raids step")
source = source:sub(1, first) .. [==[
local function cell(id) return find(function (f) return f.__kind == "Button" and rawget(f, "pips") and type(rawget(f, "entry")) == "table" and f.entry.id == id and f:IsVisible() end) end
local function click(b) b.__scripts.OnClick(b) tick(0.3) end
local function minis() return findAll(function (f) return f.__kind == "Button" and rawget(f, "mark") and f:IsVisible() end) end

step("Curiosities: by effect, no row for everything, and a chain as one place", function ()
	J.OpenSection("curiosities", true) tick(4)
	assert(not railRow("all") and railRow("T:g-bottle"), "the first row lists everything, or it isn't by effect")
	if not railRow("T:ward") then click(railRow("T:g-bottle")) end
	assert(railRow("T:ward") and railRow("T:summon"), "the sidebar isn't by effect, or lists everything")
	assert(railRow("T:ward").category.total == 1 and railRow("T:ward").category.done == 0, "the runes aren't one place")
	assert(railRow("T:summon").category.total == 1, "the two callers aren't one place")
	click(railRow("T:ward"))
	assert(textShown("Collected: |cffffffff0 / 1|r"), "a chain with one of five counts")
	local runes = cell(46081)
	assert(runes and not cell(46082) and runes.name:GetText() == "Titan-Forged Runes", "the place of the chain")
	assert(#runes.pips == 5, "a pip for each slot: " .. #runes.pips)
	click(runes)
	assert(#minis() == 5 and textShown("^Titan%-Forged Runes: .*1.*5"), "the slots in the panel: " .. #minis())
	-- It opens on the one in the bags.
	assert(textShown("in your bags: drag it to its trophy slot"), "the slot to fill next isn't shown")
end)

step("a drop on the chain goes in the slot that takes it", function ()
	PickupContainerItem(0, 2)
	local b = cell(46081)
	b.__scripts.OnReceiveDrag(b)
	tick(1.5)
	assert(PUT and PUT[46082] and not PUT[46081], "the drop went elsewhere")
	assert(cell(46081).entry.have == 2, "the chain's count: " .. cell(46081).entry.have)
	for _, id in ipairs({ 46081, 46084, 46085 }) do PUT[id] = true end
	tick(4)
	J.RefreshTrophies(nil, true) tick(1)
	assert(railRow("T:ward").category.done == 1 and textShown("Collected: |cffffffff1 / 1|r"), "five of five isn't collected")
	PUT = {}
	J.RefreshTrophies(nil, true) tick(1)
end)

step("no Favorite, no goal, and no row for either", function ()
	assert(not buttonShown("Favorite") and not buttonShown("Set as goal") and buttonShown("Source") and not railRow("pinned"), "a button that is gone")
end)

step("the Filter, a link, and the other faction's half", function ()
	click(railRow("T:ward"))
	J.SetFilterShown("curiosities", "missing", false) tick(0.5)
	assert(cell(46081), "a chain with one collected isn't among the collected")
	J.SetFilterShown("curiosities", "missing", true)
	J.SetFilterShown("curiosities", "collected", false) tick(0.5)
	assert(cell(46081), "a chain with four missing isn't among the missing")
	J.SetFilterShown("curiosities", "collected", true)
	Journal.ShowCollection("curiosities", 14022) tick(1)
	assert(cell(14023) and #minis() == 2 and textShown("Horde only"), "a link to one of a chain")
	J.SetMasterView("A") tick(0.5)
	assert(railRow("T:summon").category.total == 1, "the Alliance's view lacks its caller")
	click(railRow("T:summon"))
	assert(#minis() == 0 and not textShown("Horde only"), "the Alliance's view shows the Horde's slot")
	J.SetMasterView("E") tick(0.5)
	-- An entry that comes from a reputation has a row that leads to it, on a page that writes no list of sources.
	local faction, link = J.HomeFaction, J.ReputationLink
	J.HomeFaction = function (e) if e.id == 14022 or e.id == 14023 then return 1106 end end
	J.ReputationLink = function () return { text = "Reputation: Argent Crusade", icon = "Interface\\Icons\\X", click = function () end } end
	click(railRow("T:summon"))
	click(cell(14022) or cell(14023))
	assert(textShown("^Reputation: Argent Crusade"), "no reputation row in the panel")
	J.HomeFaction, J.ReputationLink = faction, link
end)

step("by source", function ()
	JournalCharDB.cabinet.curiosities.organize = "source"
	J.OpenSection("toys", true) tick(1)
	J.OpenSection("curiosities", true) tick(1)
	assert(railRow("S:1-1").category.name == "Vendor" and railRow("S:1-1").category.total == 1 and railRow("S:4-1").category.name == "Quest", "a theme with one subcategory is that one")
	for _, order in ipairs({ "rarity", "expansion" }) do
		JournalCharDB.cabinet.curiosities.organize = order
		J.OpenSection("toys", true) tick(1)
		J.OpenSection("curiosities", true) tick(1)
		assert(not railRow("S:1-1"), "the order " .. order)
	end
end)

step("Consumables: one stored and one used", function ()
	J.OpenSection("consumables", true) tick(4)
	if not railRow("T:water") then click(railRow("T:g-drink")) end
	click(railRow("T:water"))
	assert(cell(159) and cell(25884) and railRow("T:water").category.total == 1, "what nothing gives isn't listed, or counts")
	J.SetFilterShown("consumables", "unobtainable", false) tick(0.3)
	assert(cell(159) and not cell(25884), "Unobtainable unticked")
	J.SetFilterShown("consumables", "unobtainable", true) tick(0.3)
	click(cell(159))
	local function marks() return J.OwnedIn("consumables", { id = 159 }, "E"), cell(159).entry.slots[1].half, cell(159).pips[1]:IsShown() end
	assert(textShown("Not stored") and textShown("Not used") and marks() == false and #cell(159).pips == 2, "a drink that is neither")
	assert(not buttonShown("Set as goal"), "a drink as a goal")
	PUT = { [159] = true }
	J.RefreshTrophies(nil, true) tick(1)
	local got, half = marks()
	assert(textShown("|cff66ff66Stored|r") and textShown("Not used") and not got and half and railRow("T:water").category.done == 0, "one stored is half of it")
	J.SetFilterShown("consumables", "started", false) tick(0.3)
	assert(not cell(159) and cell(25884), "the Filter's half done")
	J.SetFilterShown("consumables", "started", true) tick(0.3)
	USED = true
	tick(6) J.Fire("BAGS") tick(6) J.RefreshToys() tick(1)
	click(cell(159))
	assert(marks() == true and textShown("|cff66ff66Used|r") and railRow("T:water").category.done == 1, "stored and used isn't collected")
	PUT = {}
	J.RefreshTrophies(nil, true) tick(1)
	got, half = marks()
	assert(not got and half and railRow("T:water").category.done == 0, "taken out, it still counts")
end)

step("Wardrobe: the bare character, and in a shirt once it is in its slot", function ()
	local info, wore = GetItemInfo, {}
	function GetItemInfo(item) return "Shirt " .. item, "item:" .. item, 1, 1, 1, "Armor", "Miscellaneous", 1, "INVTYPE_BODY", "Interface\\Icons\\X", 100 end
	methods.SetUnit = function (self) self.__creature = nil end
	methods.Undress = function () wore = { "undressed" } end
	methods.TryOn = function (_, link) table.insert(wore, link) end
	J.OpenSection("appearance", true) tick(4)
	if not railRow("T:shirt-city") then click(railRow("T:g-shirt")) end
	click(railRow("T:shirt-city"))
	click(cell(45))
	assert(#wore == 1 and wore[1] == "undressed", "clothes that aren't collected are worn: " .. table.concat(wore, " "))
	click(cell(53))
	assert(#wore == 2 and wore[2] == "item:53", "collected clothes aren't worn, or something else is too: " .. table.concat(wore, " "))
	-- As if both were flowers of display 7: by itself once it is collected.
	local loaded, get = {}, methods.GetModel
	J.WEAPON_MODELS[45], J.WEAPON_MODELS[53] = 7, 7
	methods.SetModel = function (self, name) table.insert(loaded, name) self.__model = name end
	methods.GetModel = function (self) return rawget(self, "__model") or get(self) end
	wore = {}
	click(cell(45))
	assert(#loaded == 0 and wore[1] == "undressed", "a held thing that isn't collected shows")
	wore = {}
	click(cell(53))
	assert(#loaded == 1 and loaded[1] == "Interface\\TofuWeapons\\7.m2" and #wore == 0, "a held thing isn't by itself: " .. table.concat(loaded, " "))
	click(cell(45))
	assert(wore[1] == "undressed", "the character doesn't come back after it")
	J.WEAPON_MODELS[45], J.WEAPON_MODELS[53], methods.SetModel, methods.GetModel = nil, nil, nil, get
	GetItemInfo, methods.SetUnit, methods.Undress, methods.TryOn = info, nil, nil, nil
end)
step("Wardrobe: what nothing gives stands last, and the panel says who can wear one and where it comes from", function ()
	J.OpenSection("appearance", true) tick(4)
	assert(railRow("U") and railRow("U").category.total == 0, "no row for what nothing gives, or it counts")
	if not railRow("T:shirt-city") then click(railRow("T:g-shirt")) end
	click(railRow("T:shirt-city"))
	assert(not cell(2105), "what nothing gives stands among the shirts too")
	click(cell(45))
	assert(textShown("^Who can wear it:") and textShown("^Sources"), "no About, or no sources")
	click(railRow("U"))
	click(cell(2105))
	assert(textShown("Unobtainable%.|r Nothing on this server gives it"), "it doesn't say why")
end)
step("Treasures: a Darkmoon Deck says how it is made, and what nothing gives stands last", function ()
	local info = GetItemInfo
	function GetItemInfo(item) local id = tonumber(item) or tonumber(tostring(item):match("item:(%d+)")) return id == 19228 and "Beasts Deck" or "Strange Envelope", "item:" .. id, 3, 1, 1, "Quest", "Quest", 1, "", "Interface\\Icons\\X", 0 end
	J.OpenSection("fish", true) tick(4)
	assert(railRow("U") and railRow("T:deck"), "no deck row, or none for what nothing gives")
	click(railRow("T:deck"))
	assert(cell(19228) and not cell(42953), "the envelope stands among the decks")
	click(cell(19228))
	assert(textShown("^Details") and textShown("^1%. Collect the cards") and textShown("^Sources"), "the deck's panel lacks its steps")
	assert(not buttonShown("Source"), "the deck's panel has the Source button too")
	local lines = J.SourceLines({ { key = "I", name = "Containers", rows = { { text = "Two of Beasts" }, { text = "Ace of Beasts" } } } }, { names = { I = "Cards" }, order = { I = function (r) return r.text:find("^Ace") and 1 or 2 end }, all = { I = true } }, function () end)
	assert(lines[1].text == "Cards" and lines[2].text == "Ace of Beasts" and lines[3].text == "Two of Beasts", "the cards aren't headed Cards, Ace first")
	GetItemInfo = info
end)
step("Removed: what left a page stays until it is taken out, and counts nowhere", function ()
	LEFT = { [5173] = "F", [7808] = "K", [31279] = "A" }
	J.RefreshTrophies(nil, true) tick(1)
	J.LoadCatalog("fish", function (catalog)
		local have, total = J.PlaceCount("fish", catalog)
		assert(have == 0 and total == 1, "it counts in the page's label: " .. have .. " / " .. total)
		for _, e in ipairs(J.RecentEntries("fish", catalog, 5)) do assert(e.id ~= 5173, "it is among the recent") end
	end)
	assert(not J.CollectionLink(5173), "its tooltip has a page")
	J.OpenSection("fish", true) tick(4)
	local row = railRow("removed")
	assert(row and row.category.name == "Removed" and row.category.total == 1 and row.category.done == 1, "no row Removed with its count")
	click(row)
	assert(cell(-5173) and not cell(19228) and textShown("^No longer on this page%.") and buttonShown("Take out") and not buttonShown("Source"), "the panel of a removed one")
	for _, key in ipairs({ "collected", "unobtainable" }) do J.SetFilterShown("fish", key, false) end
	tick(0.3)
	assert(cell(-5173), "the Filter hides it")
	for _, key in ipairs({ "collected", "unobtainable" }) do J.SetFilterShown("fish", key, true) end
	for _, order in ipairs({ "source", "rarity", "type" }) do
		JournalCharDB.cabinet.fish.organize = order
		J.OpenSection("toys", true) tick(1)
		assert(not railRow("removed"), "another page's stand on Toys")
		J.OpenSection("fish", true) tick(1)
		assert(railRow("removed"), "no row in the order " .. order)
	end
	click(railRow("removed"))
	click(buttonShown("Take out")) tick(1)
	assert(not LEFT[5173] and not railRow("removed") and not buttonShown("Take out"), "taken out, it still stands there")
	for _, page in ipairs({ { "consumables", 7808 }, { "appearance", 31279 } }) do
		J.OpenSection(page[1], true) tick(4)
		click(railRow("removed"))
		assert(#cell(-page[2]).pips == 0 or not cell(-page[2]).pips[1]:IsShown(), "a mark of use on a removed one")
		assert(textShown("^No longer on this page%.") and buttonShown("Take out"), "the panel on " .. page[1])
	end
	LEFT = nil
	J.RefreshTrophies(nil, true) tick(1)
end)
step("a slot whose item comes out in one place only says so", function ()
	INSIDE = true
	JournalCharDB.cabinet.curiosities.organize = nil
	J.RefreshTrophies(nil, true) tick(1)
	J.OpenSection("curiosities", true) tick(4)
	Journal.ShowCollection("curiosities", 46083) tick(1)
	assert(textShown("In its trophy slot%. Only inside Tempest Keep can this be taken out%."), "the panel doesn't say it")
	assert(not buttonShown("Take out"), "a button of the removed ones")
end)
print(errors == 0 and "cabinet test OK" or errors .. " error(s)")
]==]
assert(load(source, "@cabinet_test"))()

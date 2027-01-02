-- The Compendium (TofuCompendium.lua) on the smoke test's stand-in for the game: the map's rows, slots, and arrows, putting in and taking out, Deposit spares, the panel with its links to recipes, the search, and the count on the sub-tab. Runs addon_smoke_test.lua with its own server answers (field order as src/JournalTofuCompendium.cpp sends it) and its own step in place of the others. Run: lua tools/compendium_test.lua addon/Journal (Lua 5.3 or later); expected: compendium test OK.
local dir = arg and arg[1] or "addon/Journal"
arg = { dir }
local function read(path) local f = assert(io.open(path)) local s = f:read("*a") f:close() return s end
local source = read("tools/addon_smoke_test.lua")
local b = assert(source:find('\n\telse\n\t\tprint("  !! unknown command', 1, true), "addon_smoke_test.lua no longer has its last branch")
source = source:sub(1, b) .. [==[
	elseif cmd:sub(1, 3) == "CMP" then
		COMPENDIUM(cmd, req, args, list)]==] .. source:sub(b)
local first = assert(source:find('\nstep("raids tab', 1, true), "addon_smoke_test.lua no longer has its raids step")
source = source:sub(1, first) .. [==[
CHECK({ step = step, tick = tick, find = find, textShown = textShown, buttonShown = buttonShown, clickRail = clickRail, errors = function () return errors end })
]==]

date = date or os.date

local ITEMS = COMPENDIUM_ROWS or {
	"I,2770,1,1,0,1,0,0,0,0,5,13,1,Copper Ore", "I,2771,1,1,0,1,0,0,0,0,17,21,2,Tin Ore", "I,2840,1,1,0,1,0,35,2770,0,5,13,1,Copper Bar", "I,3576,1,1,0,1,0,0,2771,0,17,21,2,Tin Bar", "I,2841,1,1,0,1,0,36,3576,0,17,21,2,Bronze Bar", "I,3857,1,1,0,1,0,0,0,0,32,35,4,Coal", "I,3575,1,1,0,1,0,9,0,0,26,30,3,Iron Bar", "I,3859,1,1,0,1,0,9,3575,0,32,35,4,Steel Bar", "I,814,11,1,0,1,0,1,0,0,0,0,0,Flask of Oil", "I,36914,1,4,0,1,0,0,0,0,0,0,8,Azurite Bar", "I,40248,9,4,0,3,0,0,0,0,0,0,8,Eternal Might", "I,23424,1,2,0,1,8,0,0,0,61,70,7,Fel Iron Ore",
	"I,765,3,1,0,1,0,3,0,39151,1,2,1,Silverleaf", "I,2447,3,1,0,1,0,3,0,39151,1,5,1,Peacebloom", "I,39151,3,1,0,1,0,0,0,39151,1,1,1,Alabaster Pigment", "I,39469,3,1,0,1,0,5,39151,0,1,1,1,Moonglow Ink", "I,3371,3,1,10,1,0,9,0,0,2,10,1,Empty Vial",
	"I,159,8,1,31,1,0,9,0,0,5,20,2,Refreshing Spring Water", "I,769,8,1,0,1,0,4,0,0,1,5,1,Chunk of Boar Meat", "I,20520,13,1,35,2,0,8,0,0,58,58,6,Dark Rune", "I,929,13,1,34,1,0,1,0,0,25,25,3,Healing Potion", "I,5373,13,1,0,1,0,2,0,0,21,23,3,Lucky Charm",
	"I,6217,12,1,4,1,0,1,0,0,5,5,1,Copper Rod", "I,6219,12,1,29,1,0,1,0,0,10,10,1,Arclight Spanner", "I,2901,12,1,30,1,0,1,0,0,4,4,1,Mining Pick", "I,774,6,1,0,2,0,7,0,2770,10,15,2,Malachite", "I,818,6,1,0,2,0,7,0,2770,13,15,2,Tigerseye",
	"W,S,186,2840,1,2770*1", "W,S,186,3576,1,2771*1", "W,S,186,2841,2,2840*1/3576*1,2659", "W,S,773,39469,1,39151*1", "W,S,186,3859,1,3575*1/3857*1,3569,3575", "L,M,765,39151", "L,M,2447,39151", "L,P,2770,774/818",
}
local filled = { [2770] = "Zhaal" }
local held = { [2840] = { 1, "B" }, [2841] = { 20, "K" }, [774] = { 3, "B" } }
local asked = {}

function COMPENDIUM(cmd, req, args, list)
	asked[cmd] = (asked[cmd] or 0) + 1
	asked.last = table.concat(args, ":")
	if cmd == "CMPI" then
		list(cmd, req, #ITEMS .. ":77", ITEMS)
	elseif cmd == "CMPL" then
		local rows = {}
		for id, by in pairs(filled) do table.insert(rows, "F," .. id .. ",5," .. by .. ",1700000000") end
		for id, h in pairs(held) do if not filled[id] then table.insert(rows, "H," .. id .. "," .. h[1] .. "," .. h[2]) end end
		list(cmd, req, #rows .. ":77", rows)
	elseif cmd == "CMPH" then
		list(cmd, req, "1", { "H,3857,Selwyn" })
	elseif cmd == "CMPU" then
		list(cmd, req, "3", { "U,202,3922,4359,1,30,-", "U,164,2741,2870,6,20,Zhaal/Selwyn", "U,164,2663,2853,2,1,-" })
	elseif cmd == "CMPS" then
		list(cmd, req, "1", { "D,2,16,20" })
	else
		local id = tonumber(args[3])
		local message = "-"
		if cmd == "CMPP" then filled[id] = "Tester" held[id] = nil
		elseif cmd == "CMPW" then filled[id] = nil
		elseif cmd == "CMPA" then
			asked.spares = args[3] .. ":" .. args[4]
			local pages = {}
			for _, r in ipairs(ITEMS) do local item, page = r:match("^I,(%d+),(%d+)") if item then pages[tonumber(item)] = page end end
			local n = 0
			for item, h in pairs(held) do if (tonumber(args[3]) > 99 or pages[item] == args[3]) and (args[4] == "0" or h[1] > 1) then filled[item] = "Tester" held[item] = nil n = n + 1 end end
			message = tostring(n)
		end
		list(cmd, req, "0:ok:" .. message, {})
	end
end

function CHECK(t)
	local J, tick, find, textShown, buttonShown = Journal, t.tick, t.find, t.textShown, t.buttonShown
	local function slot(name)
		return find(function (f) return f.__kind == "Button" and rawget(f, "compendium") and rawget(f, "entry") and f.entry.name == name and f:IsVisible() end)
	end
	t.step("the Compendium", function ()
		J.OpenSection("profcatalog", true)
		tick(3)
		if J.NoticeShown() then buttonShown("Okay").__scripts.OnClick() end
		if COMPENDIUM_LOOK then COMPENDIUM_LOOK(t) return end
		local tab = assert(find(function (f) return f.__kind == "Button" and f.__text and f.__text:find("^Compendium") and f:IsVisible() end), "no sub-tab Compendium")
		assert(tab.__text:find("1/25", 1, true), "its label: " .. tab.__text)
		assert(asked.CMPI == 1 and JournalDB.tofuCompendium.stamp == "77", "the items weren't asked once and kept")
		for _, name in ipairs({ "Copper Ore", "Copper Bar", "Tin Ore", "Tin Bar", "Bronze Bar", "Coal", "Fel Iron Ore" }) do assert(slot(name), "no slot for " .. name) end
		assert(not slot("Silverleaf") and textShown("^Classic$") and textShown("^The Burning Crusade$") and textShown("^Ore and Bars"), "the page's headings")
		assert(not textShown("^Levels 1 to 10$"), "the bars of levels are still there")
		assert(not textShown("Ready to Put In") and not textShown("Only spares"), "what is gone is still there")
		-- Every ingredient in a slot of its own, on the line of what it goes into, with an arrow that leads to the recipe; the levels under the names.
		local function at(name, y) return find(function (f) return f.__kind == "Button" and rawget(f, "compendium") and rawget(f, "entry") and f.entry.name == name and f:IsVisible() and (not y or f.__point[5] == y) end) end
		local function arrowTo(name) return find(function (f) return rawget(f, "point") and type(rawget(f, "text")) == "string" and f:IsVisible() and f.text:find("= %d+ " .. name) end) end
		local steel = at("Steel Bar").__point
		local coal = assert(at("Coal", steel[5]), "no slot for Coal beside Steel Bar").__point
		local iron = assert(at("Iron Bar", steel[5]), "no slot for Iron Bar beside Steel Bar").__point
		assert(iron[4] < coal[4] and coal[4] < steel[4], "Steel Bar's line")
		assert(at("Steel Bar").name.__text:find("Steel Bar\n", 1, true) and at("Copper Ore").name.__text:find("(5-13)", 1, true), "the levels under a name: " .. tostring(at("Copper Ore").name.__text))
		local opened
		local open = Journal.OpenRecipe
		Journal.OpenRecipe = function (skill, spell) opened = skill .. ":" .. tostring(spell) end
		local arrow = assert(arrowTo("Steel Bar"), "no arrow to Steel Bar")
		arrow.__scripts.OnClick(arrow)
		assert(opened == "186:3569", "an arrow's recipe: " .. tostring(opened))
		Journal.OpenRecipe = open
		-- What was never released: a card of its own on its page, in no count.
		assert(slot("Azurite Bar") and textShown("Never Released") and textShown("1 / 9") and not slot("Eternal Might"), "Never Released on Ore and Bars")
		J.SetFilterShown("profcatalog", "unobtainable", false)
		assert(not slot("Azurite Bar") and not textShown("Never Released") and textShown("1 / 9"), "Unobtainable unticked")
		J.SetFilterShown("profcatalog", "unobtainable", true)
		slot("Azurite Bar").__scripts.OnClick(slot("Azurite Bar"), "LeftButton")
		tick(1)
		assert(textShown("Never released"), "its card")
		slot("Azurite Bar").__scripts.OnClick(slot("Azurite Bar"), "LeftButton")
		-- A card folds and opens again.
		local function head(key) return find(function (f) return rawget(f, "key") == key and rawget(f, "caret") and f:IsVisible() end) end
		head("expansion1").__scripts.OnClick(head("expansion1"))
		assert(not slot("Copper Ore") and slot("Fel Iron Ore") and JournalCharDB.compendiumClosed.expansion1, "the card didn't fold")
		head("expansion1").__scripts.OnClick(head("expansion1"))
		assert(slot("Copper Ore"), "the card didn't open again")
		-- A link to an item in a folded card opens it.
		slot("Copper Bar").__scripts.OnClick(slot("Copper Bar"), "LeftButton")
		tick(1)
		head("expansion1").__scripts.OnClick(head("expansion1"))
		assert(not slot("Tin Bar"), "the card didn't fold")
		local link = assert(find(function (f) return f.__kind == "Button" and type(rawget(f, "text")) == "table" and f.text.__text == "Bronze Bar" and rawget(f, "line") and f.figure.__text == "" and f:IsVisible() end), "no link to Bronze Bar")
		link.__scripts.OnClick(link)
		tick(1)
		assert(slot("Tin Bar"), "a link didn't open the folded card")
		arrow = assert(arrowTo("Bronze Bar"), "no arrow to Bronze Bar")
		assert(arrow.text == "Mining: 1 Copper Bar + 1 Tin Bar = 2 Bronze Bar", arrow.text)
		-- Coal goes into Steel Bar and doesn't turn into it.
		slot("Coal").__scripts.OnClick(slot("Coal"), "LeftButton")
		tick(1)
		assert(not textShown("^Products$"), "Coal turns into Steel Bar")
		-- A click picks an item and never puts it in; dragged onto its slot at the right it goes in, and a click there takes it out.
		slot("Copper Bar").__scripts.OnClick(slot("Copper Bar"), "LeftButton")
		tick(1)
		assert(not asked.CMPP and not filled[2840] and textShown("drag one here"), "a click put it in")
		local big = assert(find(function (f) return rawget(f, "compendium") and not rawget(f, "entry") and f:IsVisible() end), "no slot in the panel")
		big.__scripts.OnClick(big)
		assert(not asked.CMPP and not asked.CMPW, "a click on the empty slot did something")
		GetCursorInfo = function () return "item", 2840 end
		big.__scripts.OnReceiveDrag(big)
		GetCursorInfo = function () return nil end
		tick(1)
		assert(asked.CMPP == 1 and filled[2840] and textShown("2 / 9"), "dragging onto the slot didn't put it in")
		assert(textShown("In its slot") and textShown("^Sources$") and textShown("^Ingredients$") and textShown("^Products$") and find(function (f) return rawget(f, "fold") == "uses" and f:IsVisible() end).figure.__text == "1 / 3" and textShown("Disenchant .*item level 16 to 20"), "the panel")
		-- Uses: closed by profession, the one with the most first; it opens into recipes that lead to their page.
		local function row(text) return find(function (f) return f.__kind == "Button" and type(rawget(f, "text")) == "table" and f.text.__text == text and f:IsVisible() end) end
		Journal.OpenRecipe = function (skill, spell) opened = skill .. ":" .. tostring(spell) end
		assert(row("Blacksmithing").side.__text == "1 / 2" and row("Engineering").side.__text == "0 / 1" and not textShown("^x6$"), "the professions it is a reagent for")
		row("Blacksmithing").__scripts.OnClick(row("Blacksmithing"))
		assert(textShown("^x6$") and textShown("^x2$") and not textShown("^x1$"), "Blacksmithing didn't open")
		local first = find(function (f) return rawget(f, "side") and type(f.side) == "table" and f.side.__text == "x6" and f:IsVisible() end)
		local other = find(function (f) return rawget(f, "side") and type(f.side) == "table" and f.side.__text == "x2" and f:IsVisible() end)
		assert(not first.line.dim and other.line.dim, "an unknown recipe is gray, a known one is not")
		first.__scripts.OnClick(first)
		assert(opened == "164:2741", "a recipe's link: " .. tostring(opened))
		row("Blacksmithing").__scripts.OnClick(row("Blacksmithing"))
		assert(not textShown("^x6$"), "Blacksmithing didn't close")
		-- Products names the recipe.
		local smelt = assert(find(function (f) return type(rawget(f, "side")) == "table" and f.side.__text == "Mining" and rawget(f, "caret") and f:IsVisible() and f.__scripts.OnClick end), "no recipe under Ingredients or Products")
		smelt.__scripts.OnClick(smelt)
		assert(opened and opened:find("^186:"), "the way's recipe: " .. tostring(opened))
		Journal.OpenRecipe = open
		big.__scripts.OnClick(big)
		tick(1)
		assert(asked.CMPW == 1 and not filled[2840], "a click on the filled slot didn't take it out")
		-- A missing one's card says who has it.
		tick(1)
		slot("Coal").__scripts.OnClick(slot("Coal"), "LeftButton")
		tick(1)
		assert(textShown("Selwyn has one"), "who has one")
		-- Deposit spares: this page only, never the last one, with no question; the chat says what went in.
		held[2840] = { 1, "B" }
		held[2771] = { 4, "B" }
		held[23424] = { 1, "B" }
		StaticPopup_Show = function () error("Deposit spares asked") end
		local said = {}
		local print_ = J.Print
		J.Print = function (text) table.insert(said, text) end
		J.Fire("BAGS")
		tick(3)
		local all = assert(buttonShown("Deposit spares (2)"), "Deposit spares doesn't count the spares")
		all.__scripts.OnClick(all)
		tick(2)
		assert(asked.CMPA == 1 and asked.spares == "1:1" and filled[2841] and filled[2771] and not filled[2840] and not filled[774], "what Deposit spares took, or its page: " .. tostring(asked.spares))
		assert(said[1] and said[1]:find("2 items", 1, true) and said[1]:find("Bronze Bar", 1, true) and said[1]:find("Tin Ore", 1, true), "what the chat says: " .. tostring(said[1]))
		-- Dropping an item anywhere on the page.
		GetCursorInfo = function () return "item", 2840 end
		slot("Coal").__scripts.OnReceiveDrag(slot("Coal"))
		GetCursorInfo = function () return nil end
		tick(1)
		assert(filled[2840], "a dropped item didn't go in its own slot")
		-- The other pages: herbs before their pigment, gems behind their ore.
		t.clickRail(3)
		tick(1)
		assert(slot("Silverleaf") and slot("Peacebloom") and slot("Alabaster Pigment") and slot("Moonglow Ink"), "Herbs and Inks")
		-- Sections: herbs and vials apart, each with its count and folded by itself; a card of one kind has none.
		assert(head("expansion1:0") and head("expansion1:10") and head("expansion1:10").figure.__text == "0 / 1" and textShown("^Vials"), "the sections of Herbs and Inks")
		head("expansion1:10").__scripts.OnClick(head("expansion1:10"))
		assert(not slot("Empty Vial") and slot("Silverleaf"), "the section didn't fold by itself")
		assert(JournalCharDB.compendiumClosed["expansion1:10"], "the fold isn't kept")
		head("expansion1:10").__scripts.OnClick(head("expansion1:10"))
		assert(slot("Empty Vial"), "the section didn't open again")
		t.clickRail(6)
		tick(1)
		assert(not head("expansion1:0"), "a card of one kind has a section")
		-- Every profession's tools on one page.
		t.clickRail(12)
		tick(1)
		assert(textShown("^Profession Tools") and slot("Copper Rod") and slot("Arclight Spanner") and slot("Mining Pick") and head("expansion1:4") and head("expansion1:29") and head("expansion1:30"), "Profession Tools")
		-- What recipes take that is no trade good: bought, with the profession's things; else on a page of its own.
		t.clickRail(8)
		tick(1)
		assert(slot("Refreshing Spring Water") and head("expansion1:31") and textShown("^Drinks"), "what Cooking buys")
		t.clickRail(13)
		tick(1)
		assert(textShown("^Crafting Supplies") and slot("Dark Rune") and slot("Healing Potion") and head("expansion1:34") and head("expansion1:35") and textShown("^Rare Finds"), "Crafting Supplies")
		-- From another page: the item's own page with it picked, and Back to where the link was.
		assert(Journal.InCompendium(2841) and Journal.InCompendium(999) == false and Journal.OpenCompendium(999) == false, "what has a slot")
		J.OpenSection("profoverview", true)
		tick(1)
		if J.NoticeShown() then buttonShown("Okay").__scripts.OnClick() end
		assert(Journal.OpenCompendium(2841), "OpenCompendium")
		tick(1)
		assert(slot("Tin Bar") and textShown("^Bronze Bar$") and textShown("^Ore and Bars"), "the item it opened")
		assert(Journal.OpenCompendium(20520) and slot("Dark Rune"), "OpenCompendium from the Compendium itself")
		assert(Journal.Back() and slot("Tin Bar"), "Back to the item before")
		Journal.Back()
		tick(1)
		assert(J.view.section == "profoverview", "Back to the page of the link")
		J.OpenSection("profcatalog", true)
		t.clickRail(6)
		tick(1)
		assert(slot("Malachite") and slot("Copper Ore"), "Raw Gems with their ore")
		slot("Copper Ore").__scripts.OnClick(slot("Copper Ore"), "LeftButton")
		tick(1)
		assert(slot("Tin Bar"), "the ore didn't open its own page")
		-- By level: one page for a range, with every material.
		JournalCharDB.compendiumByLevel = true
		Journal.OpenSection("profcatalog", true)
		J.Fire("TOFU_COMPENDIUM")
		t.clickRail(101)
		tick(1)
		assert(slot("Copper Ore") and slot("Silverleaf") and slot("Empty Vial") and not slot("Tin Bar") and textShown("^Cloth$") == nil, "Levels 1 to 10")
		assert(JournalCharDB.compendiumPage == 101, "the page isn't kept")
		t.clickRail(100)
		tick(1)
		assert(slot("Flask of Oil"), "Any Level")
		t.clickRail(107)
		tick(1)
		assert(slot("Fel Iron Ore") and not slot("Azurite Bar"), "Levels 58 to 70")
		held[3576] = { 4, "B" }
		J.Fire("BAGS")
		tick(3)
		t.clickRail(102)
		tick(1)
		local put = assert(buttonShown("Deposit spares (2)"), "no Deposit spares by level")
		put.__scripts.OnClick(put)
		tick(2)
		assert(asked.spares == "102:1", "Deposit spares' page by level: " .. tostring(asked.spares))
		J.Print = print_
		if t.errors() == 0 then print("compendium test OK") end
	end)
end

local run = assert(load(source, "smoke"))
run()

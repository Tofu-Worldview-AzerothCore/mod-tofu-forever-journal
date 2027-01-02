-- The Professions sub-tabs but the Compendium (TofuProfessions.lua, TofuProfessionOverview.lua) on the smoke test's stand-in for the game: the counts of the sub-tabs, every profession in every view with its highest skill and specializations, Organize, the column heads, the filters and Has materials, the search over the page and the one over the list, the cards of a recipe with its tools, materials that link to the Compendium, how many can be made with parts of several ways and with items that turn into others, crafting with this character's and another one's recipes, enchanting, making and buying poisons, the recipes nobody can learn with their notice, the queue that builds itself, stopping and going on, parts crafted first, and the Overview. Runs addon_smoke_test.lua with its own server answers (field order as src/JournalTofuProfessions.cpp and src/JournalTofuCrafting.cpp send it) and its own steps in place of that file's; run like it.
local dir = arg and arg[1] or "addon/Journal"
arg = { dir }
local function read(path) local f = assert(io.open(path)) local s = f:read("*a") f:close() return s end
local source = read("tools/addon_smoke_test.lua")
-- Its own answers of these two commands go, whatever they are.
local a = assert(source:find('\n\telseif cmd == "PROF" then', 1, true), "addon_smoke_test.lua no longer answers PROF")
local b = assert(source:find('\n\telse\n\t\tprint("  !! unknown command', a, true), "addon_smoke_test.lua no longer has its last branch")
source = source:sub(1, a) .. [==[
	elseif cmd == "PROF" then
		list("PROF", req, "40:13", { "C,1,Tester,8,A,80", "C,2,Zhaal,7,H,80", "C,3,Selwyn,4,A,20", "S,182,1,0,0,Herbalism", "S,393,1,0,0,Skinning", "S,356,2,0,0,Fishing",
			"S,171,1,120,150,Alchemy", "V,171,C,1,3,0,0,0,0", "V,171,E,2,3,1,1,0,1", "V,171,A,1,3,0,0,0,1", "V,171,H,1,3,1,1,0,0", "S,197,1,0,0,Tailoring", "V,197,E,0,0,0,0,0,0", "S,333,1,0,0,Enchanting", "V,333,E,1,1,0,0,0,0", "S,185,2,0,0,Cooking", "V,185,E,0,1,0,0,0,0", "V,185,A,0,1,0,0,0,0", "V,185,H,0,1,0,0,0,0",
			"S,40,3,0,0,Poisons", "V,40,E,1,2,0,0,0,0", "X,171,28672,2", "X,171,28677,-", "X,171,28675,1", "U,5", "L,171,1,120,150", "L,171,2,300,300", "L,182,2,410,450", "L,333,2,400,450" })
	elseif cmd == "PROFL" then
		list("PROFL", req, args[3], ({
			["171"] = { "C,1,Tester,8,A,120,150", "C,2,Zhaal,7,H,300,300", "P,Trainers", "P,Westfall", "R,2330,118,1,1,55,95,5,0,0,2447*1,-,1/2,-,i/0/1/0,0,0,-", "R,2337,858,1,55,85,125,0,0,34,118*1,-,2,1/2,i/0/1/0,0,663,c12", "R,28590,22861,1,335,350,370,2,8,2,22786*3,-,-,2,i/0/3/0,1,0,-", "R,60866,41508,1,450,480,490,18,0,1,-,H,2,-,i/15/5/0,2,0,-", "R,60867,44413,1,450,480,490,0,0,1,-,A,-,-,i/15/5/0,2,0,-" },
			["197"] = (function ()
				local out = { "C,2,Zhaal,7,H,300,300", "H,32-0,0,-", "H,2-1,0,Raids", "H,2-6,0,World%20Drops" }
				for i = 1, 13 do
					table.insert(out, "R," .. (900 + i) .. "," .. (9000 + i) .. ",1,1,55,95," .. (i == 1 and 4 or 0) .. ",0,34,2447*1,-," .. (i == 1 and "1" or "-") .. ",-,i/4/1/" .. (i <= 5 and 5 or i <= 9 and 10 or 16) .. ",0,0,-," .. (i <= 5 and "32-0" or i <= 9 and "2-1" or "2-6") .. "," .. (i <= 9 and 4 or 2) .. ",0")
				end
				return out
			end)(),
			-- 9001 takes two of what 9002 and 9003 make, and one of what ten of 5006 turn into (CONVERSIONS).
			["185"] = { "C,1,Tester,8,A,120,150", "R,2538,2679,1,1,45,85,0,0,32,2672*1,-,-,1,i/0/5/0,0,4,-", "R,9001,5001,1,50,60,70,1,0,32,5002*2/5003*1,-,1,-,i/0/5/0,0,4,-", "R,9002,5002,1,10,60,70,1,0,32,5004*1,-,1,-,i/0/5/0,0,4,-", "R,9003,5002,1,20,60,70,1,0,32,5005*3,-,1,-,i/0/5/0,0,4,-" },
			["333"] = { "C,2,Zhaal,7,H,400,450", "R,7418,0,1,1,70,110,32,0,32,10940*1,-,1,-,e/9,0,0,c6" },
			["40"] = { "C,3,Selwyn,4,A,20,0", "O,6947,20,0,1,1,Instant Poison,25,2928*1/3371*1", "O,2892,20,0,1,1,Deadly Poison,100,-", "O,43233,80,13,1,-,Deadly Poison IX,5000,-" },
			["0"] = { "M,2336,171,2460,1,2,-,-", "M,53857,755,40001,2,1,-,-", "M,60975,197,44557,3,3,-,-", "M,0,129,8546,4,1,-,Powerful%20Smelling%20Salts", "M,48534,0,37312,3,1,-,-" },
		})[args[3]] or {})
	elseif cmd == "CRF" then
		CRAFTS = CRAFTS or {}
		table.insert(CRAFTS, table.concat(args, ":", 3))
		if MADE then MADE(CRAFTS[#CRAFTS]) end
		local function answer(text)
			reply("CRFR:" .. req .. ":" .. (text or CRAFT_ANSWER or "ok:-"))
			reply("CRFE:" .. req)
		end
		if HOLD then HELD = answer else answer() end
	elseif cmd == "CRFW" then
		ASKED = table.concat(args, ":", 3)
		reply("CRFWR:" .. req .. ":ok:" .. (CRAFTER or "Zhaal:0") .. ":" .. (ASKED:sub(-1) == "i" and "i" or "o") .. ":112:150:28677:325:" .. (TOOLS or "c1"))
		reply("CRFWE:" .. req)
	elseif cmd == "CRFX" then
		STOPPED = (STOPPED or 0) + 1
		reply("CRFXR:" .. req .. ":ok")
		reply("CRFXE:" .. req)
	elseif cmd == "CRFU" then
		CRAFTS = CRAFTS or {}
		table.insert(CRAFTS, "U:" .. args[3])
		if MADE then MADE(CRAFTS[#CRAFTS]) end
		reply("CRFUR:" .. req .. ":ok:-:0:0:0:0")
		reply("CRFUE:" .. req)
	elseif cmd == "CMPL" then
		list("CMPL", req, "1:77", { "F,118,2,Zhaal,1700000000" })
	elseif cmd == "CMPI" then
		list("CMPI", req, "2:77", { "I,118,13,1,34,1,0,0,0,0,3,3,1,Minor Healing Potion", "I,2447,3,1,0,1,0,0,0,0,1,5,1,Peacebloom" })
	elseif cmd == "CMPH" or cmd == "CMPU" or cmd == "CMPS" then
		list(cmd, req, "0", {})
	elseif cmd == "CRFP" then
		CRAFTS = CRAFTS or {}
		table.insert(CRAFTS, "P:" .. table.concat(args, ":", 3))
		reply("CRFPR:" .. req .. ":ok:made")
		reply("CRFPE:" .. req)
	elseif cmd == "CRFO" then
		list("CRFO", req, "26:4:3600", { "O,1,0,56056,42152,3730,370,%2B51%20Stamina", "O,1,0,56049,42142,3732,370,%2B34%20Strength", "O,2,9,55628,0,3717,400,Socket", "O,2,10,55641,0,3723,400,Socket",  "C,1,Tester,8,A,80,1,0", "C,2,Zhaal,7,H,80,2,1", "P,1,755,400,450", "P,1,164,450,450", "P,1,185,450,450", "B,1,1,1,3,350,-,3730", "B,1,2,1,2,400,9,3723", "D,1,755,12958", "P,2,186,410,450", "P,2,755,390,450", "B,2,10,5,6,75,-,-", "B,2,1,3,3,350,-,3730/3730/3732", "Q,12958,Shipment: Blood Jade Amulet" })]==] .. source:sub(b)
-- The login and the opening of the window stay; the page's own steps replace the rest.
local first = assert(source:find('\nstep("raids tab', 1, true), "addon_smoke_test.lua no longer has its raids step")
source = source:sub(1, first) .. [==[
CHECK({ step = step, tick = tick, find = find, textShown = textShown, buttonShown = buttonShown, clickRail = clickRail, errors = function () return errors end, menu = function () return lastMenu or {} end })
]==]

date = date or os.date
CONVERSIONS = { "C,5006,10,5003,1", "C,5007,3,10940,1" }

function CHECK(t)
	local J, tick, find, textShown, buttonShown, clickRail = Journal, t.tick, t.find, t.textShown, t.buttonShown, t.clickRail
	local function label(name)
		local b = find(function (f) return f.__kind == "Button" and f.__text and (f.__text:gsub("|c%x%x%x%x%x%x%x%x", "")):find("^" .. name .. " %(") and f:IsVisible() end)
		return b and b.__text or "none"
	end
	t.step("Professions", function ()
		local names = { [2330] = "Minor Healing", [2337] = "Lesser Healing", [28590] = "Fel Mana" }
		local base = GetSpellInfo
		GetSpellInfo = function (id) if names[id] then return names[id], "", "Interface\\Icons\\X" end return base(id) end
		J.OpenSection("professions", true)
		tick(3)
		if J.NoticeShown() then buttonShown("Okay").__scripts.OnClick() end
		assert(label("Primary"):find("4/6, 66%%", 1) and not label("Primary"):find("|cffff5a4a", 1, true) and label("Secondary"):find("0%", 1, true) and label("Other"):find("50%", 1, true), "labels: " .. label("Primary") .. "; " .. label("Secondary") .. "; " .. label("Other"))
		local function click(b) b.__scripts.OnClick(b) tick(0.2) end
		assert(buttonShown("Compendium"), "no Compendium")
		local function row(id) return find(function (f) return type(rawget(f, "category")) == "table" and f.category.id == id and f:IsVisible() end) end
		assert(row(333).caret:IsShown() and not row(182).caret:IsShown(), "the arrow before a profession's recipes are here, and none on one without recipes")
		assert(textShown("^Minor Healing$") and textShown("^Lesser Healing$") and textShown("^Fel Mana$"), "the list")
		-- The highest skill is on top, and the second search looks through this profession alone.
		local skills = {}
		find(function (f) if rawget(f, "recipe") and rawget(f, "make") and f:IsVisible() then table.insert(skills, f.recipe.learnAt) end return false end)
		assert(#skills == 5 and skills[1] == 450 and skills[3] == 335 and skills[5] == 1, "the order at first: " .. table.concat(skills, " "))
		local function searchBoxes() local out = {} find(function (f) if f.__kind == "EditBox" and rawget(f, "hint") and f.hint.__text == "Search" and f:IsVisible() then table.insert(out, f) end return false end) return out end
		local function type_(b, text) b:SetText(text) b.__scripts.OnTextChanged(b) tick(0.5) end
		local both = searchBoxes()
		assert(#both == 2, "search boxes: " .. #both)
		type_(both[2], "fel")
		assert(textShown("^Fel Mana$") and not textShown("^Lesser Healing$") and textShown("^Enchanting$"), "the search of one profession")
		type_(both[1], "healing")
		assert(#searchBoxes() == 1 and textShown("^Lesser Healing$") and not textShown("^Fel Mana$"), "the page's search goes before it")
		type_(both[1], "")
		assert(#searchBoxes() == 2 and not textShown("^Lesser Healing$"), "the search of one profession came back")
		clickRail(333) tick(0.5)
		clickRail(171) tick(0.5)
		assert(both[2]:GetText() == "" and textShown("^Lesser Healing$"), "its text outlived the profession")
		J.SetFilterShown("professions", "vendor", false)
		assert(textShown("^Lesser Healing$") and textShown("^Fel Mana$"), "a recipe hid while one of its sources is ticked")
		J.SetFilterShown("professions", "drop", false)
		assert(textShown("^Lesser Healing$") and not textShown("^Fel Mana$"), "Drop")
		J.ResetFilters("professions")
		J.SetFilterShown("professions", "known", false)
		assert(not textShown("^Minor Healing$") and textShown("^Fel Mana$"), "Known")
		J.ResetFilters("professions")
		-- The views, the lists, who knows a recipe, Other's rows, and the notice of the recipes nobody can learn.
		local function press(name)
			local b = assert(find(function (f) return f.__kind == "Button" and type(rawget(f, "name")) == "table" and rawget(f, "caret") and rawget(f, "side") and (f.name.__text == name or tostring(f.name.__text):sub(1, #name + 3) == name .. " |c") and f:IsVisible() end), "no row " .. name)
			b.__scripts.OnClick(b)
			tick(0.5)
		end
		for id, name in pairs({ [2336] = "Tongues", [53857] = "Mystic Sun", [60866] = "Horde Hog", [60867] = "Alliance Hog" }) do names[id] = name end
		J.OpenSection("mounts", true) J.OpenSection("professions", true)
		tick(0.5)
		if J.NoticeShown() then buttonShown("Okay").__scripts.OnClick() end
		assert(textShown("^Horde Hog$") and textShown("^Alliance Hog$") and textShown("^3 / 5 known$") and textShown("^1 / 1$") and textShown("^Highest skill 300 / 300   .*Zhaal"), "both factions' recipes on Account")
		J.SetMasterView("A")
		tick(0.5)
		assert(not textShown("^Horde Hog$") and textShown("^Alliance Hog$") and textShown("^1 / 4 known$"), "the Alliance view")
		J.SetMasterView("C")
		tick(0.5)
		assert(not textShown("^Horde Hog$") and textShown("^1 / 3 known$"), "the character view")
		J.SetMasterView("E")
		tick(0.5)
		press("Lesser Healing")
		tick(0.5)
		assert(textShown("^Materials$") and textShown("^Sources$") and textShown("^Skill%-up$") and not textShown("^Known by$"), "the cards of a recipe")
		-- Sources: a drop-down for each kind of source (CoreSources.lua).
		local function learned(text) return find(function (f) return rawget(f, "line") and f.name.__text == text and f:IsVisible() end) end
		assert(learned("Vendors") and learned("Vendors").figure.__text:find("1", 1, true) and not learned("Katie Hunter"), "Sources isn't grouped")
		learned("Vendors").__scripts.OnClick(learned("Vendors"))
		assert(learned("Katie Hunter") and learned("Katie Hunter").desc.__text:find("Elwynn Forest", 1, true), "the vendors didn't open")
		learned("Vendors").__scripts.OnClick(learned("Vendors"))
		assert(not learned("Katie Hunter"), "the vendors didn't close")
		-- Every profession in every view, and one without recipes.
		J.SetMasterView("C")
		tick(0.5)
		assert(textShown("^Herbalism$") and textShown("^Tailoring$") and textShown("^Skinning$"), "an untrained profession is missing from the character view")
		clickRail(197)
		tick(0.5)
		assert(textShown("^Not trained$") and textShown("^Not trained on this character$"), "an untrained profession")
		J.SetMasterView("E")
		clickRail(182)
		tick(0.5)
		assert(textShown("Herbalism has no recipes") and textShown("^Highest skill 410 / 450"), "Herbalism")
		clickRail(171)
		tick(0.5)
		-- Specializations: lit by the view.
		local function lit()
			local n = 0
			local seen = {}
			find(function (f) if rawget(f, "spec") and rawget(f, "ring") and f:IsVisible() and not seen[f] then seen[f] = true if f.ring:IsShown() then n = n + 1 end end return false end)
			return n
		end
		assert(lit() == 2, "specializations of the account: " .. lit())
		J.SetMasterView("C")
		tick(0.5)
		assert(lit() == 1, "specializations of the character: " .. lit())
		J.SetMasterView("E")
		tick(0.5)
		-- Organize: the groups under the profession, and the list of one.
		clickRail(197)
		tick(0.5)
		assert(textShown("^Cloth Armor$") and textShown("^Cloaks$"), "the groups by type")
		clickRail("197:Cloth Armor")
		tick(0.5)
		assert(textShown("^Chest$") and textShown("^Hands$") and textShown("^1 / 9 known$"), "a group and its parts")
		clickRail("197:Cloth Armor/Chest")
		tick(0.5)
		assert(textShown("^Cloth Armor: Chest$") and textShown("^1 / 5 known$"), "a part's list")
		J.SetFilterShown("professions", "slotHands", false)
		assert(not textShown("^Hands$") and textShown("^Chest$"), "a group the Filter empties stayed")
		J.ResetFilters("professions")
		J.SetFilterShown("professions", "quality2", false)
		assert(not textShown("^Cloaks$"), "the rarity filter")
		J.ResetFilters("professions")
		for key, name in pairs({ source = "^Drop$", expansion = "^Apprentice", rarity = "^Epic$", slot = "^Back$", place = "^Cloaks$" }) do
			JournalCharDB.tofuProfessions.organize = key
			clickRail(171)
			clickRail(197)
			tick(0.5)
			if key ~= "expansion" then assert(textShown(name), "organized by " .. key) end
		end
		JournalCharDB.tofuProfessions.organize = nil
		clickRail(197)
		clickRail(171)
		tick(0.5)
		-- The search looks through every profession of the page.
		names[7418] = "Bracer Health"
		local box = assert(find(function (f) return f.__kind == "EditBox" and rawget(f, "hint") and f.hint.__text == "Search" and f:IsVisible() end), "no search box")
		box:SetText("bracer")
		box.__scripts.OnTextChanged(box)
		tick(1)
		assert(textShown("^Bracer Health$") and textShown("^Enchanting$") and not textShown("^Fel Mana$"), "the search over the page")
		box:SetText("")
		box.__scripts.OnTextChanged(box)
		tick(0.5)
		local function starts(text) return find(function (f) return f.__kind == "Button" and tostring(f.__text or ""):find(text) and f:IsVisible() end) end
		-- Crafting: this character's recipe, then another's, which the character view refuses.
		local count = GetItemCount
		GetItemCount = function () return 3 end
		J.Fire("BAGS")
		press("Minor Healing")
		local all = assert(starts("^Craft all"), "no Craft all")
		all.__scripts.OnClick(all)
		tick(2)
		assert(#CRAFTS == 3 and CRAFTS[1] == "2330:Ed", "Craft all sent " .. #CRAFTS .. ": " .. tostring(CRAFTS[1]))
		press("Lesser Healing")
		assert(starts("^Zhaal$") and textShown("^Skill%-up$") and textShown("Zhaal.*32%.5%%") and textShown("^Zhaal 112 / 150$") and textShown("32.5%%") and ASKED == "2337:Ed", "who crafts: " .. tostring(ASKED))
		JournalCharDB.tofuProfessions.credit = "i"
		J.Fire("BAGS")
		tick(0.5)
		assert(ASKED == "2337:Ei" and starts("^Zhaal$"), "the choice of most items: " .. tostring(ASKED))
		JournalCharDB.tofuProfessions.credit = nil
		-- One character by name, for the profession and until the window closes; this character's own recipe asks too.
		local pick = find(function (f) return f.__kind == "Button" and tostring(f.__text):find("^Zhaal$") and f:IsVisible() end)
		pick.__scripts.OnClick(pick)
		local one
		local menu = t.menu()
		assert(menu[1].text == "Crafted by" and menu[2].text == "This character first" and menu[2].checked and menu[3].text == "First to learn" and menu[4].text == "Most skill-ups" and menu[5].text == "Most items" and menu[6].disabled and #menu == 7, "the list of who crafts")
		for _, item in ipairs(menu) do if tostring(item.text):find("Zhaal.*300 / 300") then one = item end end
		assert(one, "Zhaal isn't offered with its skill")
		one.func()
		tick(0.5)
		assert(ASKED == "2337:E=Zhaal", "the character picked: " .. tostring(ASKED))
		press("Minor Healing")
		assert(ASKED == "2330:E=Zhaal", "the pick is the profession's: " .. tostring(ASKED))
		J.frame:Hide() J.frame:Show()
		tick(3)
		press("Lesser Healing")
		assert(ASKED == "2337:Ed", "the pick outlived the window: " .. tostring(ASKED))
		-- The column heads, and Has materials with the Filter's choice.
		local function columnHead(name) return assert(find(function (f) return rawget(f, "column") and f.column.name == name and f:IsVisible() end), "no column " .. name) end
		local function firstRow() return find(function (f) return rawget(f, "recipe") and rawget(f, "make") and f:IsVisible() end).recipe.spell end
		click(columnHead("Recipe"))
		local top = firstRow()
		click(columnHead("Recipe"))
		assert(top ~= firstRow() and JournalCharDB.tofuProfessions.sort == "name" and JournalCharDB.tofuProfessions.sortDown, "the Recipe column doesn't turn around")
		GetItemCount = function (id) return 0 end
		J.Fire("BAGS")
		click(columnHead("Can make"))
		local box2 = assert(find(function (f) return f.__kind == "CheckButton" and rawget(f, "label") and f.label.__text == "Has materials" and f:IsVisible() end), "no Has materials")
		box2:SetChecked(true)
		click(box2)
		assert(not J.FilterShown("professions", "lackMats") and textShown("^Nothing here matches"), "Has materials")
		J.ResetFilters("professions")
		assert(not box2:GetChecked() and textShown("^Lesser Healing$"), "Has materials doesn't follow the Filter")
		click(columnHead("Skill"))
		GetItemCount = function () return 3 end
		J.Fire("BAGS")
		press("Lesser Healing")
		local link
		local set = GameTooltip.SetHyperlink
		GameTooltip.SetHyperlink = function (_, l) link = l end
		local head = find(function (f) return rawget(f, "edge") and rawget(f, "sub") and f.text.__text == "Lesser Healing" and f:IsVisible() end)
		head.__scripts.OnEnter(head)
		assert(link == "enchant:2337", "the heading's tooltip: " .. tostring(link))
		GameTooltip.SetHyperlink = set
		press("Minor Healing")
		CRAFTS, CRAFT_ANSWER = {}, "err:You are not at the right crafting station."
		press("Lesser Healing")
		local function needs()
			local tips, add = {}, GameTooltip.AddLine
			GameTooltip.AddLine = function (_, text) table.insert(tips, text) end
			find(function (f) if rawget(f, "edge") and rawget(f, "sub") and f:IsVisible() and f.__scripts.OnEnter then f.__scripts.OnEnter(f) end return false end)
			GameTooltip.AddLine = add
			return table.concat(tips, "; ")
		end
		local function marked() return find(function (f) return rawget(f, "edge") and type(rawget(f, "mark")) == "table" and f.mark:IsShown() and f:IsVisible() end) end
		local tips = needs()
		assert(tips:find("Alchemy Lab") and tips:find("Tool: Philosopher's Stone") and tips:find("Checked in Zhaal's bags, who is crafting this.", 1, true) and tips:find("Zhaal has it.", 1, true) and marked(), "station and tool: " .. tips)
		-- Whose tools count follows who crafts.
		local function crafter(who, tools)
			CRAFTER, TOOLS = who, tools
			J.Fire("BAGS")
			tick(0.5)
			return needs()
		end
		tips = crafter("Zhaal:0", "c0")
		assert(tips:find("Zhaal doesn't have it.", 1, true), "the crafter lacks the tool: " .. tips)
		tips = crafter("Zhaal:0", "m0")
		assert(tips:find("Zhaal is crafting this with your tools.", 1, true) and tips:find("You don't have it.", 1, true), "a server that looks at this character's tools: " .. tips)
		tips = crafter("Tester:1", "m1")
		assert(tips:find("Checked in your bags: this character is crafting it.", 1, true) and tips:find("You have it.", 1, true), "this character crafts: " .. tips)
		crafter()
		-- A material leads to its slot in the Compendium, and Back to the recipe.
		local function material(name) return find(function (f) return rawget(f, "line") and f.line.item and f.line.click and f.name.__text == name and f:IsVisible() end) end
		tick(1)
		local potion = assert(material("Loading..."), "no row for the material")
		potion.__scripts.OnClick(potion)
		tick(1)
		assert(J.view.section == "profcatalog" and textShown("^Minor Healing Potion$") and textShown("Put in by Zhaal"), "the material's slot")
		assert(Journal.Back(), "no way back")
		tick(1)
		assert(J.view.section == "professions" and textShown("^Lesser Healing$") and textShown("^Skill%-up$"), "Back to the recipe")
		GetItemCount = function (id) return id == 118 and 3 or 0 end -- no herb to make more of its part with
		J.Fire("BAGS")
		all.__scripts.OnClick(all)
		GetItemCount = function () return 3 end
		tick(2)
		local line = JournalCharDB.tofuProfessions.line
		assert(#CRAFTS == 1 and #line == 1 and line[1].count == 3 and buttonShown("Resume") and textShown("right crafting station"), "a failed craft went on: " .. #CRAFTS)
		-- The queue builds itself: Craft on a second recipe while the first is under way, Escape, Resume, and an entry taken off.
		CRAFTS, CRAFT_ANSWER, HOLD = {}, nil, true
		click(buttonShown("Resume"))
		assert(#CRAFTS == 1 and buttonShown("Stop"), "Resume")
		press("Minor Healing")
		click(buttonShown("Craft"))
		click(buttonShown("Craft"))
		assert(#CRAFTS == 1 and #line == 2 and line[2].spell == 2330 and line[2].count == 2, "the second recipe isn't in the queue")
		JournalTofuStopCraft.__scripts.OnClick(JournalTofuStopCraft)
		tick(0.2)
		assert(STOPPED == 1, "Escape doesn't stop the cast")
		HELD("err:The craft was interrupted.")
		tick(1)
		assert(#CRAFTS == 1 and #line == 2 and buttonShown("Resume") and textShown("^|cffffd200Stopped|r$"), "the queue went on after Escape")
		click(buttonShown("Resume"))
		local waiting = assert(find(function (f) return rawget(f, "SetItem") and f:IsVisible() and tonumber(f.count.__text) == 2 end), "no picture of the next entry")
		click(waiting)
		assert(#line == 1, "a click doesn't take it off")
		HOLD = nil
		HELD("ok:-")
		tick(3)
		assert(#line == 0 and not buttonShown("Stop") and not buttonShown("Resume"), "the queue isn't done: " .. #line)
		-- The crafter's new skill is on the page after each craft, the queue's too, with who made it on the card.
		press("Lesser Healing")
		CRAFTS, CRAFT_ANSWER, HOLD = {}, nil, true
		click(buttonShown("Craft"))
		click(buttonShown("Craft"))
		local asked = ASKED
		ASKED = nil
		HELD("ok:Zhaal:0:301:375:1000")
		tick(0.3)
		assert(#CRAFTS == 2 and not ASKED, "the second craft of two, and nobody asked who crafts meanwhile")
		assert(textShown("^Highest skill 301 / 375   .*Zhaal") and textShown("^Zhaal 301 / 375$") and textShown("100%%"), "the crafter's new skill")
		HOLD = nil
		HELD("ok:Zhaal:0:375:375:0")
		tick(1)
		assert(textShown("^Highest skill 375 / 375") and ASKED == asked, "the last craft's skill, and who is next")
		-- Not enough of a material that nobody can make.
		GetItemCount = function () return 0 end
		J.Fire("BAGS")
		tick(1)
		assert(buttonShown("Craft") and not buttonShown("Craft"):IsEnabled(), "Craft without materials")
		GetItemCount = function () return 3 end
		J.Fire("BAGS")
		press("Lesser Healing")
		CRAFTS, CRAFT_ANSWER = {}, nil
		J.SetMasterView("C")
		tick(0.5)
		press("Lesser Healing")
		assert(textShown("Another character's: switch to Account"), "why the character view can't craft it")
		J.SetMasterView("E")
		clickRail(333)
		tick(0.5)
		press("Bracer Health")
		assert(buttonShown("Enchant") and not starts("^Craft all"), "an enchant's buttons")
		-- An enchant whose material another item turns into.
		GetItemCount = function (id) return id == 5007 and 3 or 0 end
		J.Fire("BAGS")
		tick(0.5)
		assert(buttonShown("Enchant"):IsEnabled(), "a material that is turned into first doesn't count for an enchant")
		GetItemCount = function () return 0 end
		J.Fire("BAGS")
		tick(0.5)
		assert(not buttonShown("Enchant"):IsEnabled(), "Enchant without materials")
		-- Craft all counts through the parts, by every way to make them and by what turns into them: 3 parts of one recipe, 3 of another, and 2 conversions make 2.
		for id, name in pairs({ [9001] = "Stew", [9002] = "Broth", [9003] = "Thick Broth" }) do names[id] = name end
		J.OpenSection("profsecondary", true)
		tick(0.5)
		if J.NoticeShown() then buttonShown("Okay").__scripts.OnClick() end
		local bags = { [5004] = 3, [5005] = 9, [5006] = 25 }
		GetItemCount = function (id) return bags[id] or 0 end
		J.Fire("BAGS")
		tick(0.5)
		press("Stew")
		local every = assert(starts("^Craft all %(2%)$"), "Craft all doesn't count through the parts: " .. tostring((starts("^Craft all") or {}).__text))
		assert(every:IsEnabled() and textShown("crafted first"), "its parts")
		J.SetFilterShown("profsecondary", "lackMats", false)
		assert(textShown("^Stew$") and textShown("^Broth$") and not textShown("^Recipe 2538$"), "Has materials doesn't agree")
		J.ResetFilters("profsecondary")
		bags[5006] = 9
		J.Fire("BAGS")
		tick(0.5)
		assert(not starts("^Craft all$"):IsEnabled() and not buttonShown("Craft"):IsEnabled(), "9 of 10 to turn into one were enough")
		bags[5006] = 25
		J.Fire("BAGS")
		tick(0.5)
		CRAFTS, CRAFT_ANSWER, HOLD = {}, nil, nil
		MADE = function (what)
			for id, n in pairs(({ ["U:5006"] = { [5006] = -10, [5003] = 1 }, ["9002:Ed"] = { [5004] = -1, [5002] = 1 }, ["9003:Ed"] = { [5005] = -3, [5002] = 1 }, ["9001:Ed"] = { [5002] = -2, [5003] = -1 } })[what]) do
				bags[id] = (bags[id] or 0) + n
				assert(bags[id] >= 0, what .. " without its materials")
			end
		end
		click(starts("^Craft all %(2%)$"))
		tick(3)
		MADE = nil
		assert(table.concat(CRAFTS, " ") == "U:5006 U:5006 9002:Ed 9002:Ed 9002:Ed 9003:Ed 9001:Ed 9001:Ed", "the steps: " .. table.concat(CRAFTS, " "))
		GetItemCount = function () return 3 end
		J.Fire("BAGS")
		CRAFTS = {}
		J.OpenSection("profother", true)
		tick(0.5)
		if J.NoticeShown() then buttonShown("Okay").__scripts.OnClick() end
		assert(textShown("^Instant Poison$") and textShown("^1 / 2 usable$"), "Poisons")
		press("Instant Poison")
		assert(textShown("^Materials$") and textShown("from materials"), "a poison to make")
		local make = assert(buttonShown("Craft"), "no Craft on a poison")
		make.__scripts.OnClick(make)
		tick(1)
		press("Deadly Poison")
		make = assert(buttonShown("Buy"), "no Buy on a poison")
		make.__scripts.OnClick(make)
		tick(1)
		assert(CRAFTS[1] == "P:6947:1:E" and CRAFTS[2] == "P:2892:1:E", "poisons: " .. tostring(CRAFTS[1]) .. ", " .. tostring(CRAFTS[2]))
		GetItemCount = count
		clickRail(0)
		tick(0.5)
		assert(textShown("^Tongues$") and textShown("^Mystic Sun$") and textShown("^5 recipes, not counted$") and textShown("^Work in Progress$"), "Unobtainable and its notice")
		buttonShown("Okay").__scripts.OnClick()
		assert(not textShown("^Work in Progress$"), "its notice stayed")
		J.SetFilterShown("profother", "unobtainable", false) tick(0.5)
		assert(not textShown("^5 recipes, not counted$"), "Unobtainable unticked")
		for _, c in ipairs(J.FilterOf("professions")) do assert(c.key ~= "unobtainable", "a filter for nothing") end
		J.SetFilterShown("profother", "unobtainable", true) tick(0.5)
		clickRail(0) tick(0.5)
		buttonShown("Okay").__scripts.OnClick()
		press("Tongues")
		assert(textShown("The elixir has no effect") and textShown("No trainer, item, or quest") and textShown("^|cffb9b2a6Does nothing|r$"), "why it can't be learned, and its state")
		assert(textShown("^State$") and not textShown("^Can make$"), "the State column")
		assert(textShown("^|cffff9933Faulty|r$") and textShown("^|cff66ff66Finished|r$") and textShown("^|cffff6655No craft|r$"), "each state in the list")
		press("Powerful Smelling Salts")
		assert(textShown("no craft for it any more") and textShown("the craft that made it is gone"), "an item without a craft")
		-- A part this character can make itself comes first: Lesser Healing takes a Minor Healing.
		J.OpenSection("professions", true)
		tick(3)
		if J.NoticeShown() then buttonShown("Okay").__scripts.OnClick() end
		clickRail(171)
		GetItemCount = function (id) return id == 2447 and 5 or 0 end
		J.Fire("BAGS")
		CRAFTS, HOLD = {}, true
		press("Lesser Healing")
		tick(3)
		click(assert(buttonShown("Craft"), "no Craft for a recipe whose part can be made"))
		tick(1)
		local parts = JournalCharDB.tofuProfessions.line
		assert(#parts == 2 and parts[1].spell == 2330 and parts[2].spell == 2337 and CRAFTS[1] == "2330:Ed", "the part isn't first")
		HOLD = nil
		table.remove(parts)
		HELD("ok:-")
		tick(1)
		GetItemCount = count
		GetSpellInfo = base
		-- The Overview: each view's characters, what isn't in full use, and the dailies.
		J.OpenSection("profoverview", true)
		tick(1)
		if J.NoticeShown() then buttonShown("Okay").__scripts.OnClick() end
		assert(textShown("Tester") and textShown("Zhaal") and textShown("^Primary professions: 2 of 4$"), "the overview's characters")
		assert(textShown("^Bracer socket$") and textShown("^Glove socket$") and textShown("0 / 1") and textShown("1 / 1") and textShown("^Dragon's Eyes$") and textShown("1 / 3"), "the bonuses of a character")
		-- Every choice of a set shows, the ones in use lit, and leads to its recipe.
		local seen, lit_ = 0, 0
		find(function (f) if rawget(f, "choice") and f:IsVisible() then seen = seen + 1 if f.glow:IsShown() then lit_ = lit_ + 1 end end return false end)
		assert(seen == 4 and lit_ == 2, "choices: " .. seen .. ", in use " .. lit_)
		-- A profession's icon is gray while nothing only it gives is in use.
		local function person(guid) return find(function (f) return rawget(f, "guid") == guid and rawget(f, "dailies") and f:IsVisible() end) end
		local me = person(1)
		assert(me.skills[1].skill == 164 and me.skills[1].lit and me.skills[2].lit and not me.skills[3]:IsShown(), "the professions of a row")
		assert(me.dailies[1].mark:IsShown() and me.race:IsShown(), "a row's marks")
		for _, name in ipairs({ "Faction", "Race", "Class", "Primary 1", "Primary 4", "Jewelcrafting daily" }) do click(columnHead(name)) end
		click(columnHead("Character"))
		click(columnHead("Level"))
		J.SetMasterView("H")
		tick(0.5)
		assert(not textShown("Tester") and textShown("rank 5 / 6"), "the overview of the Horde")
		J.SetMasterView("C")
		tick(0.5)
		assert(textShown("Tester.*80") and not textShown("Zhaal") and textShown("Shipment: Blood Jade Amulet") and textShown("done today") and not textShown("^Faction$"), "the overview of the character still has its list")
		J.SetMasterView("E")
		-- A link to a recipe: its page, profession, and the recipe, on a view that lists it.
		J.SetMasterView("A")
		names = { [60866] = "Horde Hog", [2538] = "Charred Wolf Meat" }
		GetSpellInfo = function (id) if names[id] then return names[id], "", "Interface\\Icons\\X" end return base(id) end
		assert(Journal.OpenRecipe(171, 60866), "OpenRecipe")
		tick(2)
		assert(Journal.IsTabShown("professions") and textShown("^Skill%-up$") and J.ViewFor("professions") == "E", "the recipe it opened")
		assert(Journal.OpenRecipe(185, 2538), "OpenRecipe on Secondary")
		tick(2)
		assert(Journal.IsTabShown("profsecondary") and textShown("^Skill%-up$"), "the dish it opened")
		GetSpellInfo = base
		J.OpenSection("profpath", true)
		tick(0.5)
		if J.NoticeShown() then buttonShown("Okay").__scripts.OnClick() end
		assert(textShown("Work in Progress") and textShown("^Leveling Path$"), "Leveling Path")
		if t.errors() == 0 then print("professions test OK") end
	end)
end

local run = assert(load(source, "smoke"))
run()

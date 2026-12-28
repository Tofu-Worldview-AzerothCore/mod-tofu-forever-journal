-- The Professions sub-tabs but the Compendium (TofuProfessions.lua, TofuProfessionOverview.lua) on the smoke test's stand-in for the game: the counts of the sub-tabs, every profession in every view with its highest skill and specializations, Organize, the column heads, the filters and Has materials, the search over the page, who knows a recipe, crafting with this character's and another one's recipes, enchanting, making and buying poisons, the recipes nobody can learn with their notice, the crafting queue, and the Overview. Runs addon_smoke_test.lua with its own server answers (field order as src/JournalTofuProfessions.cpp and src/JournalTofuCrafting.cpp send it) and its own steps in place of that file's; run like it.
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
			"S,40,3,0,0,Poisons", "V,40,E,1,2,0,0,0,0", "X,171,28672,2", "X,171,28677,-", "X,171,28675,1", "U,2", "L,171,1,120,150", "L,171,2,300,300", "L,182,2,410,450", "L,333,2,400,450" })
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
			["185"] = { "R,2538,2679,1,1,45,85,0,0,32,2672*1,-,-,1,i/0/5/0,0,4,-" },
			["333"] = { "C,2,Zhaal,7,H,400,450", "R,7418,0,1,1,70,110,32,0,32,10940*1,-,1,-,e/9,0,0,c6" },
			["40"] = { "C,3,Selwyn,4,A,20,0", "O,6947,20,0,1,1,Instant Poison,25,2928*1/3371*1", "O,2892,20,0,1,1,Deadly Poison,100,-", "O,43233,80,13,1,-,Deadly Poison IX,5000,-" },
			["0"] = { "M,2336,171,2460,1,2,-", "M,53857,755,40001,2,1,-" },
		})[args[3]] or {})
	elseif cmd == "CRF" then
		CRAFTS = CRAFTS or {}
		table.insert(CRAFTS, table.concat(args, ":", 3))
		reply("CRFR:" .. req .. ":" .. (CRAFT_ANSWER or "ok:-"))
		reply("CRFE:" .. req)
	elseif cmd == "CRFW" then
		ASKED = table.concat(args, ":", 3)
		reply("CRFWR:" .. req .. ":ok:Zhaal:0:" .. (ASKED:sub(-1) == "i" and "i" or "o") .. ":112:150:28677")
		reply("CRFWE:" .. req)
	elseif cmd == "CRFP" then
		CRAFTS = CRAFTS or {}
		table.insert(CRAFTS, "P:" .. table.concat(args, ":", 3))
		reply("CRFPR:" .. req .. ":ok:made")
		reply("CRFPE:" .. req)
	elseif cmd == "CRFO" then
		list("CRFO", req, "26:4:3600", { "O,1,0,56056,42152,3730,370,%2B51%20Stamina", "O,1,0,56049,42142,3732,370,%2B34%20Strength", "O,2,9,55628,0,3717,400,Socket", "O,2,10,55641,0,3723,400,Socket",  "C,1,Tester,8,A,80", "C,2,Zhaal,7,H,80", "P,1,755,400,450", "P,1,164,450,450", "P,1,185,450,450", "B,1,1,1,3,350,-,3730", "B,1,2,1,2,400,9,3723", "D,1,755,12958", "P,2,186,410,450", "P,2,755,390,450", "B,2,10,5,6,75,-,-", "B,2,1,3,3,350,-,3730/3730/3732", "Q,12958,Shipment: Blood Jade Amulet" })]==] .. source:sub(b)
-- The login and the opening of the window stay; the page's own steps replace the rest.
local first = assert(source:find('\nstep("raids tab', 1, true), "addon_smoke_test.lua no longer has its raids step")
source = source:sub(1, first) .. [==[
CHECK({ step = step, tick = tick, find = find, textShown = textShown, buttonShown = buttonShown, clickRail = clickRail, errors = function () return errors end, menu = function () return lastMenu or {} end })
]==]

date = date or os.date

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
		assert(buttonShown("Compendium"), "no Compendium")
		assert(textShown("^Minor Healing$") and textShown("^Lesser Healing$") and textShown("^Fel Mana$"), "the list")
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
		assert(textShown("^Known by$") and textShown("Zhaal.*Alchemy 300") and textShown("^Reagents$"), "who knows a recipe")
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
		local function row(id) return find(function (f) return type(rawget(f, "category")) == "table" and f.category.id == id and f:IsVisible() end) end
		assert(row(333).caret:IsShown() and not row(182).caret:IsShown(), "the arrow before a profession's recipes are here, and none on one without recipes")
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
		local all = assert(buttonShown("Craft all"), "no Craft all")
		all.__scripts.OnClick(all)
		tick(2)
		assert(#CRAFTS == 3 and CRAFTS[1] == "2330:Es", "Craft all sent " .. #CRAFTS .. ": " .. tostring(CRAFTS[1]))
		press("Lesser Healing")
		assert(textShown("^can gain skill, 112 / 150$") and starts("^Most skill%-ups: .*Zhaal") and ASKED == "2337:Es", "who crafts: " .. tostring(ASKED))
		JournalCharDB.tofuProfessions.credit = "i"
		J.Fire("BAGS")
		tick(0.5)
		assert(not textShown("can gain skill") and ASKED == "2337:Ei" and starts("^Most items: .*Zhaal"), "the choice of most items: " .. tostring(ASKED))
		JournalCharDB.tofuProfessions.credit = nil
		-- One character by name, for the profession and until the window closes; this character's own recipe asks too.
		local pick = find(function (f) return f.__kind == "Button" and tostring(f.__text):find("^Most items") and f:IsVisible() end)
		pick.__scripts.OnClick(pick)
		local one
		for _, item in ipairs(t.menu()) do if tostring(item.text):find("Zhaal.*300 / 300") then one = item end end
		assert(one, "Zhaal isn't offered with its skill")
		one.func()
		tick(0.5)
		assert(ASKED == "2337:E=Zhaal", "the character picked: " .. tostring(ASKED))
		press("Minor Healing")
		assert(ASKED == "2330:E=Zhaal", "the pick is the profession's: " .. tostring(ASKED))
		J.frame:Hide() J.frame:Show()
		tick(3)
		press("Lesser Healing")
		assert(ASKED == "2337:Es", "the pick outlived the window: " .. tostring(ASKED))
		-- The column heads, and Has materials with the Filter's choice.
		local function columnHead(name) return assert(find(function (f) return rawget(f, "column") and f.column.name == name and f:IsVisible() end), "no column " .. name) end
		local function firstRow() return find(function (f) return rawget(f, "recipe") and rawget(f, "make") and f:IsVisible() end).recipe.spell end
		local function click(b) b.__scripts.OnClick(b) tick(0.2) end
		click(columnHead("Recipe"))
		local top = firstRow()
		click(columnHead("Recipe"))
		assert(top ~= firstRow() and JournalCharDB.tofuProfessions.sort == "name" and JournalCharDB.tofuProfessions.sortDown, "the Recipe column doesn't turn around")
		GetItemCount = function (id) return 0 end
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
		local head = find(function (f) return rawget(f, "remove") and rawget(f, "sub") and f.text.__text == "Lesser Healing" and f:IsVisible() end)
		head.__scripts.OnEnter(head)
		assert(link == "enchant:2337", "the heading's tooltip: " .. tostring(link))
		GameTooltip.SetHyperlink = set
		press("Minor Healing")
		CRAFTS, CRAFT_ANSWER = {}, "err:You are not at the right crafting station."
		press("Lesser Healing")
		assert(textShown("Alchemy Lab") and textShown("Philosopher's Stone"), "station and tool")
		all.__scripts.OnClick(all)
		tick(2)
		assert(#CRAFTS == 1, "a failed craft went on: " .. #CRAFTS)
		CRAFTS, CRAFT_ANSWER = {}, nil
		J.SetMasterView("C")
		tick(0.5)
		press("Lesser Healing")
		assert(textShown("^Another character's: switch to Account$"), "why the character view can't craft it")
		J.SetMasterView("E")
		clickRail(333)
		tick(0.5)
		press("Bracer Health")
		assert(buttonShown("Enchant") and not buttonShown("Craft all"), "an enchant's buttons")
		J.OpenSection("profother", true)
		tick(0.5)
		if J.NoticeShown() then buttonShown("Okay").__scripts.OnClick() end
		assert(textShown("^Instant Poison$") and textShown("^1 / 2 usable$"), "Poisons")
		press("Instant Poison")
		assert(textShown("^Reagents$") and textShown("from materials"), "a poison to make")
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
		assert(textShown("^Tongues$") and textShown("^Mystic Sun$") and textShown("^2 recipes, not counted$") and textShown("^Work in Progress$"), "Unobtainable and its notice")
		buttonShown("Okay").__scripts.OnClick()
		assert(not textShown("^Work in Progress$"), "its notice stayed")
		J.SetFilterShown("profother", "unobtainable", false) tick(0.5)
		assert(not textShown("^2 recipes, not counted$"), "Unobtainable unticked")
		for _, c in ipairs(J.FilterOf("professions")) do assert(c.key ~= "unobtainable", "a filter for nothing") end
		J.SetFilterShown("profother", "unobtainable", true) tick(0.5)
		clickRail(0) tick(0.5)
		buttonShown("Okay").__scripts.OnClick()
		press("Tongues")
		assert(textShown("it does nothing") and textShown("No trainer, item, or quest"), "why it can't be learned")
		-- The queue: a known recipe goes in, and the button counts it.
		J.OpenSection("professions", true)
		tick(3)
		if J.NoticeShown() then buttonShown("Okay").__scripts.OnClick() end
		clickRail(171)
		press("Minor Healing")
		local add = assert(buttonShown("Add to queue"), "no Add to queue")
		add.__scripts.OnClick(add)
		tick(2)
		assert(textShown("^Queue: 1 entry$"), "the queue's count")
		local queue = assert(buttonShown("Show"), "no Show on the queue")
		queue.__scripts.OnClick(queue)
		tick(2)
		assert(textShown("^Missing materials$") and buttonShown("Craft next"), "the queue's page")
		GetSpellInfo = base
		-- The Overview: each view's characters, what isn't in full use, and the dailies.
		J.OpenSection("profoverview", true)
		tick(1)
		if J.NoticeShown() then buttonShown("Okay").__scripts.OnClick() end
		assert(textShown("Tester.*80") and textShown("Zhaal") and textShown("^Primary professions: 2 of 4$"), "the overview's characters")
		assert(textShown("in full use$") and textShown("1 / 3") and textShown("^Blacksmithing: Bracer socket$") and textShown("^Blacksmithing: Glove socket$") and textShown("0 / 1") and textShown("1 / 1") and textShown("^Profession bonuses: 1 of 3 in full use$") and textShown("Shipment: Blood Jade Amulet") and textShown("done today") and textShown("^to do$"), "the overview of a character")
		-- A set opens into its choices, which lead to their recipes; the ones in use have a check mark.
		local function line(text) return assert(find(function (f) return f.__kind == "Button" and type(rawget(f, "text")) == "table" and f.text.__text == text and f:IsVisible() end), "no line " .. text) end
		local function named(id) return GetSpellInfo(id) or ("Recipe " .. id) end
		click(line("Jewelcrafting: Dragon's Eyes"))
		assert(textShown("51 Stamina") and textShown("34 Strength") and not textShown("^Socket$"), "the Dragon's Eyes")
		local function choice(text) return find(function (f) return type(rawget(f, "value")) == "table" and tostring(f.value.__text):find(text, 1, true) and f:IsVisible() end) end
		assert(choice("51 Stamina").mark:IsShown() and not choice("34 Strength").mark:IsShown(), "which are in use")
		click(line("Blacksmithing: Bracer socket"))
		local sockets = 0
		find(function (f) if type(rawget(f, "value")) == "table" and f.value.__text == "Socket" and f:IsVisible() then sockets = sockets + 1 end end)
		assert(sockets == 1, "the bracers' one choice: " .. sockets)
		click(columnHead("Character"))
		click(columnHead("Level"))
		J.SetMasterView("H")
		tick(0.5)
		assert(not textShown("Tester.*80") and textShown("rank 5 / 6"), "the overview of the Horde")
		J.SetMasterView("C")
		tick(0.5)
		assert(textShown("Tester.*80") and not textShown("Zhaal") and not textShown("^Bonuses$"), "the overview of the character still has its list")
		J.SetMasterView("E")
		-- A link to a recipe: its page, profession, and the recipe, on a view that lists it.
		J.SetMasterView("A")
		names = { [60866] = "Horde Hog", [2538] = "Charred Wolf Meat" }
		GetSpellInfo = function (id) if names[id] then return names[id], "", "Interface\\Icons\\X" end return base(id) end
		assert(Journal.OpenRecipe(171, 60866), "OpenRecipe")
		tick(2)
		assert(Journal.IsTabShown("professions") and textShown("^Learn at 450") and J.ViewFor("professions") == "E", "the recipe it opened")
		assert(Journal.OpenRecipe(185, 2538), "OpenRecipe on Secondary")
		tick(2)
		assert(Journal.IsTabShown("profsecondary") and textShown("^Learn at 1 "), "the dish it opened")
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

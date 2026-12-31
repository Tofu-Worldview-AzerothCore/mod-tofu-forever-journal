-- The Journal's master systems (CoreFacets.lua, CoreFilter.lua, CoreOrganize.lua, CoreDetail.lua, CorePage.lua) and the Stock button (TofuRedirect.lua), on the smoke test's stand-in for the game, through the pages built on them. Run: lua tools/catalog_page_test.lua addon/Journal
local dir = arg and arg[1] or "addon/Journal"
arg = { dir }
local file = assert(io.open("tools/addon_smoke_test.lua"))
local source = file:read("*a")
file:close()
local function put(old, new)
	local a, b = source:find(old, 1, true)
	assert(a, "addon_smoke_test.lua no longer has: " .. old)
	source = source:sub(1, a - 1) .. new .. source:sub(b + 1)
end
put('\telseif cmd == "BTY" then', '\telseif cmd == "BTY" or cmd == "BTYG" or cmd == "BTYF" or cmd == "BTYW" or cmd == "BTYB" then\n\t\tCREATURES(cmd, req, args, list)\n\telseif cmd == "BTY" then')
local first = assert(source:find('\nstep("raids tab', 1, true), "addon_smoke_test.lua no longer has its raids step")
source = source:sub(1, first) .. [==[
CHECK({ step = step, tick = tick, find = find, findAll = findAll, textShown = textShown, menu = function () return lastMenu end, tip = function () return tipLines end, errors = function () return errors end })
]==]
date = os.date

-- G,id,section,where,place,era,total,killed,loved,label,parent
local GROUPS = {
	"G,1,R,O,40,0,2,2,0,Westfall,Eastern Kingdoms", "G,4,R,O,10,0,1,0,0,Duskwood,Eastern Kingdoms", "G,5,R,O,3483,8,1,0,0,Hellfire Peninsula,Outland", "G,6,R,I,33,0,1,1,0,Shadowfang Keep,Dungeons and raids",
	"G,2,C,O,12,0,2,1,1,Elwynn Forest,Eastern Kingdoms", "G,3,W,O,16,0,1,1,0,Azshara,Kalimdor",
}
-- group,entry,rank,min,max,era,state,kills,last,love,here,all,summoned,name,areas,by,at,lovedBy,lovedAt
local ROWS = {
	["1"] = { "1,519,4,15,15,0,1,3,1766200000,0,1,3,0,Slark,-,Altchar,1766100000,-,0", "1,520,2,20,20,0,1,0,0,0,1,1,0,Brack,-,Altchar,1766100000,-,0" },
	["4"] = { "4,521,4,25,25,0,0,0,0,0,1,1,0,Lupos,-,-,0,-,0" },
	["5"] = { "5,18679,2,60,63,8,0,0,0,0,1,1,0,Vorakem Doomspeaker,-,-,0,-,0" },
	["6"] = { "6,12433,1,20,20,0,1,1,1766200000,0,1,1,0,Krethis,-,Altchar,1766100000,-,0" },
	["2"] = { "2,721,0,1,1,0,5,1,0,1766000000,1,1,0,Rabbit,-,Altchar,1766100000,Altchar,1766000000", "2,883,0,5,5,0,0,0,0,0,1,1,0,Deer,-,-,0,-,0" },
	W = { "3,6109,3,60,60,0,1,1,1766200000,0,1,1,0,Azuregos,-,Altchar,1766100000,-,0" },
}
local asked = {}
function CREATURES(cmd, req, args, list)
	asked[cmd] = (asked[cmd] or 0) + 1
	if cmd == "BTY" then list("BTY", req, "5:3:1:0:0:2:1:1:1:1", GROUPS)
	elseif cmd == "BTYG" then list("BTYG", req, args[3], ROWS[args[3]] or {})
	elseif cmd == "BTYB" and args[4] == "R" then
		local all = {}
		for _, g in ipairs({ "1", "4", "5", "6" }) do for _, row in ipairs(ROWS[g]) do table.insert(all, row .. "," .. (g == "5" and "8" or "0") .. ",0") end end
		list("BTYB", req, nil, all)
	elseif cmd == "BTYB" then list("BTYB", req, nil, ROWS.W)
	elseif cmd == "BTYF" then list("BTYF", req, "1", args[3]:find("lup") and ROWS["4"] or {})
	else list("BTYW", req, args[3] .. ":1:-", { "0,0,500,500,Westfall,-" }) end
end

function CHECK(t)
	local J, tick, find, textShown = Journal, t.tick, t.find, t.textShown
	local function row(id) return find(function (f) return f.__kind == "Button" and rawget(f, "category") and f.category.id == id and f:IsVisible() end) end
	local function press(b, ...) assert(b, "nothing to press").__scripts.OnClick(b, ...) tick(1) end
	local function open(id, group) if not row(id) then press(row(group)) end press(row(id)) end
	local function button(text) return find(function (f) return f.__kind == "Button" and f.__text == text and f:IsVisible() end) end
	local function entry(name) return find(function (f) return f.__kind == "Button" and type(rawget(f, "entry")) == "table" and f.entry.name == name and f:IsVisible() end) end
	local function organize(name)
		press(button("Organize"))
		for _, o in ipairs(t.menu()) do if o.text == name then o.func() tick(1) return end end
		error("Organize has no " .. name)
	end
	local function hover(b) b.__scripts.OnEnter(b) local out = table.concat(t.tip(), "\n") b.__scripts.OnLeave(b) return out end

	-- A rare's row: its group and its entry (TofuBounty.lua, ZONE_ID).
	local function rare(group, entry) return (group + 1) * 10000000 + entry end
	t.step("a page of entries under their places: what was saved, and the page of one", function ()
		JournalCharDB.tofuCreatures = { rares = { group = 4 } } -- as saved before Organize
		J.SetMasterView("E")
		J.OpenSection("rares", true) tick(2)
		assert(row("R:Eastern Kingdoms") and find(function (f) return rawget(f, "Page") and f.Page.key == "rares" end).Page.picked, "a place saved by an older version leaves nothing open")
		if not row("g1") then press(row("R:Eastern Kingdoms")) end
		open(rare(1, 519), "g1")
		assert(textShown("^Slark$") and textShown("^By Altchar") and textShown("^Westfall$"), "the page of a rare")
	end)
	t.step("Organize keeps the entry that is open, and each order its own", function ()
		organize("By expansion")
		assert(row("e1") and row("e2") and not row("e3") and row("e1/g1") and row("e1/g6") and not row("R:Eastern Kingdoms"), "the expansions, open on the picked creature's place")
		assert(row(rare(1, 519)) and textShown("^Slark$"), "the picked creature was dropped")
		assert(row("e1").category.done == 3 and row("e1").category.total == 4, "Classic's count")
		press(row("e2")) open(rare(5, 18679), "e2/g5")
		assert(textShown("^Vorakem Doomspeaker$"), "a rare under its expansion")
		organize("By place")
		assert(row(rare(1, 519)) or row(rare(5, 18679)), "By place lost its row")
	end)
	t.step("the Filter hides the rows it empties, and the bars go on counting everything", function ()
		if not row("g4") then press(row("R:Eastern Kingdoms")) end
		open(rare(4, 521), "g4")
		J.SetFilterShown("rares", "killed", false) tick(1)
		assert(row("g4") and not row("g1") and not row("R:Dungeons and raids"), "a place with every creature killed stayed")
		assert(row("R:Eastern Kingdoms").category.done == 2 and row("R:Eastern Kingdoms").category.total == 3, "the bar follows the Filter")
		J.ResetFilters("rares") tick(1)
		assert(row("R:Dungeons and raids"), "the Filter didn't clear")
		J.SetFilterShown("rares", "notKilled", false) tick(1)
		assert(not row("g4") and textShown("^Slark$"), "the row that was open is gone: the one beside it opens")
		J.ResetFilters("rares") tick(1)
	end)
	t.step("locked things show until the player hides them", function ()
		assert(J.FilterShown("rares", "locked") and row("R:Outland"), "locked is hidden by default")
		press(row("R:Outland")) open(rare(5, 18679), "g5")
		assert(textShown("^From stage 8 on") and row(rare(5, 18679)).category.locked, "no lock")
		J.SetFilterShown("rares", "locked", false) tick(1)
		assert(not row("R:Outland") and not textShown("^Vorakem Doomspeaker$"), "Locked")
		J.ResetFilters("rares") tick(1)
	end)
	t.step("the search", function ()
		local box = find(function (f) return f.__kind == "EditBox" and rawget(f, "hint") and f.hint.__text == "Search" and f:IsVisible() end)
		local function type_(text) box:SetText(text) box.__scripts.OnTextChanged(box) tick(1) end
		type_("lupos")
		assert(entry("Lupos") and textShown("Duskwood: "), "the result, with its place")
		type_("nobody")
		assert(textShown("^Nothing matches the search%.$"), "no word on a search without a result")
		type_("")
		assert(button("Overview"), "the page didn't come back")
	end)
	t.step("the same options, words, and order on every page's Filter", function ()
		local words = {}
		for _, key in ipairs({ "rares", "critters", "bosses", "gear", "mounts", "toys", "achievements", "titles", "library", "quests" }) do
			local last = 0
			for _, c in ipairs(assert(J.FilterOf(key), key .. " has no Filter")) do
				local at = 99
				for i, name in ipairs(J.FILTER_SECTIONS) do if name == c.section then at = i end end
				assert(at >= last, key .. ": section " .. c.section .. " out of order")
				last = at
				if c.key == "locked" or c.key == "unobtainable" then
					words[c.key] = words[c.key] or c.text .. c.section
					assert(words[c.key] == c.text .. c.section, key .. " words " .. c.key .. " its own way")
				end
			end
		end
		assert(words.locked == "Locked by a later stageAvailability", "the locked option")
	end)
	t.step("the Stock button on every page", function ()
		local shown = {}
		CharacterFrame, PaperDollFrame, PetPaperDollFrame, QuestLogFrame, WorldMapFrame = CreateFrame("Frame"), CreateFrame("Frame"), CreateFrame("Frame"), CreateFrame("Frame"), CreateFrame("Frame")
		CharacterFrame:Hide()
		ShowUIPanel = function (f) shown.panel = f end
		ToggleCharacter = function (tab) shown.tab = tab end
		PetPaperDollFrame_SetTab = function (n) shown.page = n end
		local fighting, companions = false, 2
		local combat, count = InCombatLockdown, GetNumCompanions
		InCombatLockdown = function () return fighting end
		GetNumCompanions = function () return companions end
		local function stock(key)
			J.frame:Show()
			J.OpenSection(key, true) tick(1)
			return assert(find(function (f) return f.__kind == "Button" and f.__text == "Stock" and f:IsVisible() end), "no Stock on " .. key)
		end
		J.OpenSection("professions", true) -- before the server has said which professions there are
		assert(hover(find(function (f) return f.__kind == "Button" and f.__text == "Stock" and f:IsVisible() end)):find("Pick a profession first"), "Professions doesn't ask for a profession")
		for _, top in ipairs(J.TOP_TABS) do for _, key in ipairs(top.subs) do if J.SectionName(key) then stock(key) end end end
		press(stock("quests")) assert(shown.panel == QuestLogFrame and not J.frame:IsShown(), "the quest log")
		press(stock("mounts")) assert(shown.tab == "PetPaperDollFrame" and shown.page == 3, "the mounts")
		press(stock("pets")) assert(shown.page == 2, "the companions")
		press(stock("companions")) assert(shown.page == 3, "Mounts & Companions opens the mounts")
		local petUI = HasPetUI
		HasPetUI = function () return nil end
		local pet = stock("charpet")
		press(pet) assert(J.frame:IsShown() and hover(pet):find("has a pet out"), "the pet window without a pet")
		HasPetUI = function () return 1 end
		press(stock("charpet")) assert(shown.page == 1 and not J.frame:IsShown(), "the pet window")
		HasPetUI = petUI
		assert(stock("report"):IsEnabled() and hover(stock("report")):find("Help Request"), "Report an Issue doesn't open the Help window")
		companions = 0
		local b = stock("pets")
		press(b) assert(J.frame:IsShown() and hover(b):find("until this character has one"), "companions of a character without any")
		companions = 2
		press(stock("explore")) assert(shown.panel == WorldMapFrame, "the map")
		fighting, shown.panel = true, nil
		press(stock("explore")) assert(shown.panel == nil and J.frame:IsShown(), "the map in combat")
		fighting = false
		b = stock("rares")
		assert(not b:IsEnabled() and hover(b):find("no window of its own"), "a page without one isn't gray: " .. hover(b))
		local spell = GetSpellInfo
		GetSpellInfo = function (id) if id == 2259 then return "Alchemy" end return spell(id) end
		local said = hover(stock("professions"))
		GetSpellInfo = spell
		assert(said:find("the game's own Alchemy window", 1, true), "Professions doesn't say what Stock opens: " .. said)
		assert(stock("achievements"):IsEnabled() and hover(stock("titles")):find("Achievements"), "the pages that had it")
		InCombatLockdown, GetNumCompanions = combat, count
	end)
	assert(t.errors() == 0, "errors in the steps above")
	print("catalog page test OK")
end

assert(load(source, "addon_smoke_test.lua"))()

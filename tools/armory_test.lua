-- The Armory (TofuGear.lua) on the smoke test's stand-in for the game: Final Boss Weapons and Famous Weapons with the reason each is collected, Organize, the Kind filter, a weapon made from others, a saved group that is gone, and a server without the new fields. Runs addon_smoke_test.lua with its own server answers (field order as src/JournalTofuGear.cpp sends them) and steps. Run: lua tools/armory_test.lua addon/Journal (Lua 5.3 or later); expected: armory test OK.
local dir = arg and arg[1] or "addon/Journal"
arg = { dir }
local function read(path) local f = assert(io.open(path)) local s = f:read("*a") f:close() return s end
local source = read("tools/addon_smoke_test.lua")
local function put(old, new)
	local a, b = source:find(old, 1, true)
	assert(a, "addon_smoke_test.lua no longer has: " .. old)
	source = source:sub(1, a - 1) .. new .. source:sub(b + 1)
end
put('\telseif cmd == "GEAR" then', '\telseif cmd == "GEAR" or cmd == "GEARC" then\n\t\tARMORY(cmd, req, args, list)\n\telseif cmd == "GEAR" then')
local first = assert(source:find('\nstep("raids tab', 1, true), "addon_smoke_test.lua no longer has its raids step")
source = source:sub(1, first) .. [==[
CHECK({ step = step, tick = tick, find = find, findAll = findAll, textShown = textShown, buttonShown = buttonShown, clickRail = clickRail, fire = fire, menu = function () return lastMenu end, tip = function () return tipLines end, errors = function () return errors end })
]==]

date = date or os.date

-- C,id,group,sort,faction,classes,era,slots,have,variants,tier,name, then slots and have for the account, the Horde, and the Alliance, quality, kinds
local CARDS = {
	"C,1,R,1,0,1,0,8,8,1,Tier 1,Battlegear of Might,8,8,8,0,8,8,4,1",
	"C,2,L,1,0,0,0,1,0,1,Classic,Thunderfury,1,0,1,0,1,0,5,2",
	"C,3,B,1,0,0,0,1,1,1,Molten Core,Perdition's Blade,1,1,1,1,1,0,4,16",
	"C,4,B,23,0,0,16,1,0,4,Icecrown Citadel,Heaven's Fall%2C Kryss of a Thousand Lies,1,0,1,0,1,0,4,16",
	"C,5,F,1,0,0,0,1,0,1,Quests,Benediction and Anathema,1,0,1,0,1,0,4,128",
	"C,6,F,3,0,0,0,1,0,1,Classic Dungeons,Smite's Mighty Hammer,1,0,1,0,1,0,3,8",
	"C,7,B,22,2,0,15,1,0,1,Argent Crusade Tribute Chest,A Horde Sword,1,0,1,0,1,0,4,2",
	"C,8,H,1,0,0,13,1,0,1,Weapons,Bloodied Arcanite Reaper,1,0,1,0,1,0,7,4",
}
local OLD = {}
for i, row in ipairs(CARDS) do OLD[i] = row:match("^(.*),%d+,%d+$") end
-- N,view,card,item,date: the newest piece of a card the viewer (C), the Horde, or the Alliance has
for _, row in ipairs({ "N,C,1,16866,1766000000", "N,H,3,18816,1766100000", "N,A,1,16866,1766000000" }) do table.insert(CARDS, row) end

function ARMORY(cmd, req, args, list)
	if cmd == "GEAR" then list(cmd, req, #CARDS .. ":1", OLDSERVER and OLD or CARDS) return end
	local id = args[3]
	if id == "5" then
		list(cmd, req, id .. ":1", { "V,0,75,4,-", "P,0,17,18608,0,0,0,0,18659.18665,0", "W,The priest's epic quest staff%2C and back." })
	elseif id == "3" and not OLDSERVER then
		list(cmd, req, id .. ":1", { "V,0,66,4,Level 60", "P,0,13,18816,1,0,2,0,-,7", "W,Dropped by Ragnaros the Firelord." })
	else
		list(cmd, req, id .. ":1", { "V,0,66,4,-", "P,0,1,16866,1,0,2,1,-,7" })
	end
end

function CHECK(t)
	local J, tick, find, textShown = Journal, t.tick, t.find, t.textShown
	local function card(name) return find(function (f) return f.__kind == "Button" and rawget(f, "entry") and type(f.entry) == "table" and f.entry.name == name and f:IsVisible() end) end
	local function row(id) return find(function (f) return f.__kind == "Button" and rawget(f, "category") and f.category.id == id and f:IsVisible() end) end
	local function pick(id) local b = assert(row(id), "no sidebar row " .. id) b.__scripts.OnClick(b) tick(1) end
	local function open(name) local b = assert(card(name), "no card " .. name) b.__scripts.OnClick(b) tick(1) end
	local function organize(name)
		local b = assert(find(function (f) return f.__kind == "Button" and f.__text == "Organize" and f:IsVisible() end), "no Organize")
		b.__scripts.OnClick(b)
		for _, o in ipairs(t.menu()) do if o.text == name then o.func() tick(1) return true end end
		return false
	end
	t.step("the new groups, and why each card is collected", function ()
		JournalCharDB.tofuGear = { group = "W", tiers = { W = "Epics" } } -- saved before Showpiece Weapons went
		J.SetMasterView("E")
		J.OpenSection("gear", true) tick(2)
		assert(card("Battlegear of Might") and row("R:Tier 1"), "a saved group that is gone doesn't open Raid Tiers")
		assert(row("B") and row("F") and not row("W") and textShown("^Raid Tiers$") and textShown("The armor each class earned"), "the groups, or the group's words with nothing picked")
		open("Battlegear of Might")
		assert(textShown("^Why it's collected$") and textShown("The armor each class earned"), "no reason on a set")
		pick("B") assert(row("B:Molten Core"), "the group didn't open")
		pick("B:Molten Core")
		assert(textShown("^Final Boss Weapons$") and textShown("proof that the raid was finished"), "the boss group's words")
		assert(textShown("^Dagger$"), "no kind on a card")
		open("Perdition's Blade")
		assert(textShown("^Dropped by Ragnaros the Firelord%.$") and textShown("Collected 1 of 1   item level 66   Level 60"), "the reason or the version")
		assert(not textShown("proof that the raid was finished"), "the group's words over the card's")
	end)
	t.step("the newest pieces, Sort by, and every group in one list", function ()
		J.SetMasterView("E")
		J.OpenSection("mounts", true) J.OpenSection("gear", true) tick(2)
		local function tiles() return t.findAll(function (f) return f.__kind == "Button" and type(rawget(f, "recent")) == "table" and f:IsVisible() end) end
		assert(textShown("^Recent pieces$"), "no Recent pieces")
		local all = tiles()
		assert(#all == 2 and all[1].recent.name == "Perdition's Blade" and all[2].recent.name == "Battlegear of Might", "the newest of both factions: " .. #all)
		J.SetMasterView("A") tick(1)
		assert(#tiles() == 1 and tiles()[1].recent.name == "Battlegear of Might", "the Alliance's newest")
		J.SetMasterView("E") tick(1)
		pick("all")
		local function first() return find(function (f) return f.__kind == "Button" and type(rawget(f, "entry")) == "table" and f:IsVisible() end).entry.name end
		J.SetCollectionSort("gear", "newest") tick(1)
		assert(first() == "Perdition's Blade", "newest first: " .. first())
		J.SetCollectionSort("gear", "oldest") tick(1)
		assert(first() ~= "Perdition's Blade", "oldest first: " .. first())
		J.SetCollectionSort("gear", nil) tick(1)
		tiles()[1].__scripts.OnClick(tiles()[1], "LeftButton") tick(1)
		assert(textShown("^Dropped by Ragnaros the Firelord%.$"), "a click on a new piece doesn't show its card")
	end)
	t.step("a weapon made from others", function ()
		Journal.OpenGear("F", "Quests") tick(1)
		open("Benediction and Anathema")
		assert(textShown("^The priest's epic quest staff, and back%.$"), "the reason")
		assert(not textShown("no source on this realm"), "said to have no source")
	end)
	t.step("Organize", function ()
		assert(organize("By rarity"), "no By rarity")
		assert(row("q4") and row("q4/F") and row("q4/F:Quests") and row("q3") and row("q5") and row("q7"), "the rarities, or not on the row of the picked card")
		assert(card("Benediction and Anathema") and not card("Smite's Mighty Hammer") and textShown("^The priest's epic"), "the cards under it, or the picked card was dropped")
		pick("q3") pick("q3/F") pick("q3/F:Classic Dungeons")
		assert(card("Smite's Mighty Hammer") and not card("Benediction and Anathema"), "the rare weapons")
		assert(textShown("^Famous Weapons$") and textShown("A hundred weapons"), "the group's words when organized by rarity")
		if organize("By expansion") then
			assert(row("e1") and row("e3") and not row("e2"), "the expansions")
			pick("e3") pick("e3/B") pick("e3/B:Icecrown Citadel")
			assert(card("Heaven's Fall, Kryss of a Thousand Lies"), "Icecrown under Wrath")
		else
			assert(not J.Has(J.HELLO_PROGRESSION), "no By expansion")
		end
		Journal.OpenGear("R", "Tier 1") tick(1)
		assert(card("Battlegear of Might") and row("R:Tier 1"), "OpenGear doesn't go back to the groups")
	end)
	t.step("the Kind filter", function ()
		Journal.OpenGear("B", "Molten Core") tick(1)
		for _, c in ipairs(J.FilterOf("gear")) do if c.section == "Kind" and c.key ~= "kind2" then J.SetFilterShown("gear", c.key, false) end end
		tick(1)
		assert(not row("B:Molten Core") and row("B:Argent Crusade Tribute Chest") and card("A Horde Sword") and not row("R"), "only swords are left")
		for _, c in ipairs(J.FilterOf("gear")) do J.SetFilterShown("gear", c.key, true) end
		tick(1)
		assert(row("R") and row("B:Molten Core"), "the filter didn't clear")
	end)
	t.step("a server without quality and kinds", function ()
		OLDSERVER = true
		J.LoadGearCatalog(function () end) tick(1)
		J.SetFilterShown("gear", "kind1", false)
		Journal.OpenGear("L", "Classic") tick(1)
		assert(card("Thunderfury"), "a card without kinds is hidden by the Kind filter")
		J.SetFilterShown("gear", "kind1", true)
		open("Thunderfury")
		assert(textShown("^Why it's collected$") and textShown("The orange weapons"), "no reason on a legendary")
	end)
	assert(t.errors() == 0, "errors in the steps above")
	print("armory test OK")
end

assert(load(source, "addon_smoke_test.lua"))()

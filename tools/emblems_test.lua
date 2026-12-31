-- Badges and Emblems (TofuEmblems.lua) and core's goods (CoreVendorGoods.lua) on the smoke test's stand-in for the game: the two orders, prices and what is carried, the views, the Filter, the search, who sells it with Map, where a currency comes from with its links, stages, links to a currency, and no answer. Run: lua tools/emblems_test.lua addon/Journal (Lua 5.3 or later); expected: emblems test OK.
local dir = arg and arg[1] or "addon/Journal"
arg = { dir }
local function read(path) local f = assert(io.open(path)) local s = f:read("*a") f:close() return s end
local source = read("tools/addon_smoke_test.lua")
local function put(old, new)
	local a, b = source:find(old, 1, true)
	assert(a, "addon_smoke_test.lua no longer has: " .. old)
	source = source:sub(1, a - 1) .. new .. source:sub(b + 1)
end
put('\telseif cmd == "GEAR" then', '\telseif cmd == "VND" or cmd == "VNDM" or cmd == "EMB" then\n\t\tEMBLEMS(cmd, req, args, list)\n\telseif cmd == "GEAR" then')
local first = assert(source:find('\nstep("raids tab', 1, true), "addon_smoke_test.lua no longer has its raids step")
source = source:sub(1, first) .. [==[
CHECK({ step = step, tick = tick, find = find, findAll = findAll, textShown = textShown, buttonShown = buttonShown, fire = fire, menu = function () return lastMenu end, errors = function () return errors end })
]==]
date = date or os.date

-- As src/JournalTofuVendorGoods.cpp and src/JournalTofuEmblems.cpp send them.
local GOODS = {
	"V,0,32172,13,0,Dalaran,Harold Winston,Jewelry Vendor", "V,1,35494,15,1,Dalaran,Arcanist Miluria,Emblem of Triumph Quartermaster", "V,2,35495,15,2,Dalaran,Magistrix Vesara,Emblem of Triumph Quartermaster", "V,3,18525,8,0,Shattrath City,G'eras,-", "V,4,35577,15,1,Icecrown,Valiant Laradia,Triumphant Armor Vendor",
	"G,47729,47241,4,4,0,11,245,80,0,0,0,15,47241*35,0,0,0,0,0,0/1/2,0,Bloodshed Band",
	"G,47734,47241,4,4,0,12,245,80,0,0,0,15,47241*50,0,0,0,0,0,1/2,0,Mark of Supremacy",
	"G,48642,47241,4,4,4,1,245,80,1,0,1,15,47241*45/47242*1,0,0,0,0,0,4,0,Conqueror's Greathelm",
	"G,45624,47241,4,10,0,0,1,0,0,0,0,15,47241*1,0,0,0,0,0,1/2,0,Emblem of Conquest",
	"V,10,25046,12,0,Isle of Quel'Danas,Smith Hauthaa,Weapons & Armorsmith",
	"G,23572,29434,3,7,0,0,70,0,0,0,0,8,29434*10,0,0,0,0,0,3/10,0,Primal Nether",
}
local SOURCES = {
	"I,47241,650,255,3,9,9,15,255,-,Trial of the Crusader", "I,47241,574,1,3,3,3,16,255,Heroic,Utgarde Keep", "I,40752,574,1,3,3,3,13,14,Heroic,Utgarde Keep",
	"Q,47241,24789,2,D,0,Daily Heroic Random (Nth)", "Q,44990,13789,2,D,13,Taking Battle To The Enemy,2,0,0",
}
local asked = {}
function EMBLEMS(cmd, req, args, list)
	asked[cmd] = table.concat(args, ":", 3)
	if REFUSE then return end
	if cmd == "VNDM" then list(cmd, req, args[5] == "32172" and "ok:Dalaran (40%2C 35)" or "none:-", {}) return end
	list(cmd, req, "1", cmd == "VND" and GOODS or SOURCES)
end

function CHECK(t)
	local J, tick, find, textShown = Journal, t.tick, t.find, t.textShown
	local purse = { [47241] = 40, [47242] = 0, [29434] = 12 }
	GetItemCount = function (item) return purse[item] or 0 end
	local function page() return find(function (f) return type(rawget(f, "Page")) == "table" and f.Page.key == "emblems" end).Page end
	local function pick(id) page().OpenRow(id) tick(1) end
	local function names() local out = {} for _, e in ipairs(page().entries) do table.insert(out, e.name) end return table.concat(out, "; ") end
	local function open(name) for _, e in ipairs(page().entries) do if e.name == name then page().Select(e) tick(1) return end end error("no entry " .. name .. " in " .. names()) end
	local function eq(got, want) assert(got == want, "got: " .. tostring(got) .. "\nwant: " .. want) end
	local function row(id) return find(function (f) return f.__kind == "Button" and rawget(f, "category") and f.category.id == id and f:IsVisible() end) end

	t.step("both orders, and what is asked", function ()
		J.state = 18
		J.SetMasterView("E")
		J.OpenBadge(47241)
		tick(1)
		eq(page().org.Row():match("^c%d+"), "c47241")
		assert(asked.VND == "T:29434.40752.40753.45624.47241.49426.44990", asked.VND)
		assert(asked.EMB == "29434.40752.40753.45624.47241.49426.44990", asked.EMB)
		pick("c47241/s11")
		eq(names(), "Bloodshed Band")
		assert(row("c47241").category.note == "40", "no amount in the sidebar")
		assert(textShown("You have 40"), "nothing about the currency while nothing is picked")
		page().OpenAt("slot", "s12/c47241")
		tick(1)
		eq(names(), "Mark of Supremacy")
		page().OpenAt("currency", "c47241/s16")
		tick(1)
		eq(names(), "Emblem of Conquest")
	end)
	t.step("price, what is carried, who sells it, and Map", function ()
		pick("c47241/s12")
		open("Mark of Supremacy")
		assert(textShown("You have 40, 10 short"), "not short")
		purse[47241] = 60
		t.fire("BAG_UPDATE", 0)
		tick(1)
		assert(textShown("You have 60%."), "not drawn again")
		pick("c47241/s11")
		open("Bloodshed Band")
		assert(textShown("Harold Winston") and textShown("Arcanist Miluria") and textShown("Magistrix Vesara"), "a vendor is missing")
		eq(page().picked.vendors[1].faction == nil and "neutral" or page().picked.vendors[1].faction, page().picked.vendors[1].name == "Harold Winston" and "neutral" or J.OwnFaction())
		local map = assert(find(function (f) return rawget(f, "line") and f.line.name == "Harold Winston" and f:IsVisible() end), "no row for the vendor")
		map.__scripts.OnClick(map)
		tick(1)
		eq(asked.VNDM, "T:47241:32172:Dalaran")
	end)
	t.step("views, the Filter, and the search", function ()
		J.SetMasterView("H")
		tick(1)
		pick("c47241/s1")
		assert(not names():find("Greathelm"), "an Alliance helm in Horde's view")
		J.SetMasterView("E")
		tick(1)
		pick("c47241/s1")
		eq(names(), "Conqueror's Greathelm")
		open("Conqueror's Greathelm")
		assert(textShown("1 item 47242") or textShown("Trophy"), "the second cost is missing")
		J.SetFilterShown("emblems", "short", false)
		tick(1)
		assert(not names():find("Greathelm"), "can't be paid, still listed")
		J.ResetFilters("emblems")
		tick(1)
		page().search:Fill("nether")
		page().search.onText("nether")
		tick(1)
		eq(names(), "Primal Nether")
		assert(#page().entries[1].vendors == 2, "a vendor numbered 10 is lost")
		page().search.onText("")
		page().search:Clear()
	end)
	t.step("where it comes from, and stages", function ()
		pick("c47241/from")
		eq(names(), "Trial of the Crusader; Utgarde Keep; Daily Heroic Random (Nth)")
		open("Utgarde Keep")
		assert(textShown("3 Emblem of Triumph from 3 bosses") and find(function (f) return rawget(f, "line") and f.line.name == "Utgarde Keep" and f:IsVisible() end), "the instance's panel")
		open("Daily Heroic Random (Nth)")
		assert(textShown("Gives 2 Emblem of Triumph") and find(function (f) return rawget(f, "line") and f.name:GetText():find("Daily Heroic Random (Nth)", 1, true) and f:IsVisible() end), "the quest's panel")
		for _, e in ipairs(page().data.list) do assert(e.asked ~= 40752, "a drop that is gone is listed") end
		local has = J.Has
		J.Has = function (flag) return flag == J.HELLO_PROGRESSION or has(flag) end
		J.state = 13
		page().Open()
		tick(1)
		pick("c40752/from")
		eq(names(), "Utgarde Keep")
		assert(textShown("before stage 14"), "not when it leaves")
		pick("c47241/s12")
		assert(textShown("Opens at progression stage 15"), "not locked")
		J.SetFilterShown("emblems", "locked", false)
		tick(1)
		assert(not row("c47241"), "a locked currency stays with Locked unticked")
		J.ResetFilters("emblems")
		J.Has, J.state = has, 18
	end)
	t.step("a quest has its faction's icon and color", function ()
		pick("c44990/from")
		local e = page().entries[1]
		eq(e.team, "H")
		assert(textShown("|cff%x+Taking Battle To The Enemy|r |T.-UI%-PVP%-Horde"), "no crest in the list")
		page().Select(e)
		tick(1)
		assert(textShown("^|T.-DailyQuestIcon.-|cff%x+Taking Battle To The Enemy|r |T.-Horde"), "no quest in the panel")
	end)
	t.step("a link opens the currency it asked for, also from another page", function ()
		local function at() return page().org.Row():match("^c%d+") end
		pick("c29434/from")
		J.OpenBadge(47241)
		tick(1)
		eq(at(), "c47241")
		J.OpenSection("lfd", true)
		tick(1)
		J.OpenBadge(29434)
		tick(1)
		eq(J.view.section, "emblems")
		eq(at(), "c29434")
	end)
	print(t.errors() == 0 and "emblems test OK" or "emblems test FAILED")
end
assert(load(source, "addon_smoke_test.lua"))()

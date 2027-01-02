-- The Gear Vault (TofuGear.lua) on the smoke test's stand-in for the game: a set's slots (putting in, taking out, dropping, all at once, one that is full), a tier's room for each class with a rack for each of its sets, crafted ones by armor type, one question for a room and an older server that takes one card, the views Armory and Arsenal, a weapon's one slot and large model, the reason each card is collected, Organize and its order by stage, the Kind filter, a weapon made from others, an older server, and what leaves at a stage. Expected: armory test OK.
local dir = arg and arg[1] or "addon/Journal"
arg = { dir }
local function read(path) local f = assert(io.open(path)) local s = f:read("*a") f:close() return s end
local source = read("tools/addon_smoke_test.lua")
local function put(old, new)
	local a, b = source:find(old, 1, true)
	assert(a, "addon_smoke_test.lua no longer has: " .. old)
	source = source:sub(1, a - 1) .. new .. source:sub(b + 1)
end
put('\telseif cmd == "GEAR" then', '\telseif cmd:sub(1, 4) == "GEAR" then\n\t\tARMORY(cmd, req, args, list, reply)\n\telseif cmd == "GEAR" then')
local first = assert(source:find('\nstep("raids tab', 1, true), "addon_smoke_test.lua no longer has its raids step")
source = source:sub(1, first) .. [==[
METHODS = methods
CHECK({ step = step, tick = tick, find = find, findAll = findAll, textShown = textShown, buttonShown = buttonShown, clickRail = clickRail, fire = fire, menu = function () return lastMenu end, tip = function () return tipLines end, errors = function () return errors end })
]==]

date = date or os.date

-- C,id,group,sort,faction,classes,era,slots,have,variants,tier,name, then slots and have three times more, quality, kinds, item
local CARDS = {
	"C,1,R,1,0,1,0,3,1,1,Tier 1,Battlegear of Might,3,1,3,1,3,1,4,1,16866",
	"C,2,L,1,0,0,0,1,0,1,Classic,Thunderfury,1,0,1,0,1,0,5,2,19019",
	"C,3,B,1,0,0,0,1,1,1,Molten Core,Perdition's Blade,1,1,1,1,1,1,4,16,18816",
	"C,4,B,23,0,0,16,1,0,4,Icecrown Citadel,Heaven's Fall%2C Kryss of a Thousand Lies,1,0,1,0,1,0,4,16,50736",
	"C,5,F,1,0,0,0,1,0,1,Quests,Benediction and Anathema,1,0,1,0,1,0,4,128,18608",
	"C,6,F,3,0,0,0,1,0,1,Classic Dungeons,Smite's Mighty Hammer,1,0,1,0,1,0,3,8,7230",
	"C,7,B,22,2,0,15,1,0,1,Argent Crusade Tribute Chest,A Horde Sword,1,0,1,0,1,0,4,2,48693",
	"C,8,H,1,0,0,13,1,0,1,PvE Weapons,Bloodied Arcanite Reaper,1,0,1,0,1,0,7,4,42943",
	"C,9,R,1,0,64,0,3,0,1,Tier 1,The Earthfury,3,0,3,0,3,0,4,1,16842",
	"C,10,R,1,0,1,0,3,0,1,Tier 1,Might of the Other,3,0,3,0,3,0,4,1,16866",
}
-- A tier of crafted sets, which are for no class.
local CRAFTED = { "Arcanoweave Vestments", "Battlecast Garb", "Imbued Netherweave", "Netherweave Vestments", "Primal Mooncloth", "Shadow's Embrace", "Soulcloth Embrace", "Spellstrike Infusion", "The Unyielding", "Whitemend Wisdom", "Wrath of Spellfire" }
for _, name in ipairs(CRAFTED) do table.insert(CARDS, "C," .. #CARDS + 1 .. ",C,20,0,0,0,3,0,1,Burning Crusade: Cloth," .. name .. ",3,0,3,0,3,0,4,1,16866") end
table.insert(CARDS, "C," .. #CARDS + 1 .. ",S,11,0,8,0,1,0,1,Ruins of Ahn'Qiraj,Dagger of Veiled Shadows,1,0,1,0,1,0,4,16,21404")
table.insert(CARDS, "C," .. #CARDS + 1 .. ",S,11,0,1,0,1,0,1,Ruins of Ahn'Qiraj,Sickle of Unyielding Strength,1,0,1,0,1,0,4,4,21392")
table.insert(CARDS, "C," .. #CARDS + 1 .. ",H,2,0,0,13,1,0,1,PvE: Plate,Polished Spaulders of Valor,1,0,1,0,1,0,7,4096,42949")
table.insert(CARDS, "C," .. #CARDS + 1 .. ",C,21,0,0,0,3,0,1,Burning Crusade: Leather,Fel Skin,3,0,3,0,3,0,4,1,16866")
table.insert(CARDS, "C," .. #CARDS + 1 .. ",A,2,0,0,8,1,1,1,The Burning Crusade,Phaseshift Bulwark,1,1,1,1,1,1,5,1024,30314")
local BULWARK = tostring(#CARDS)
-- What nothing gives (the last field) and jewelry.
table.insert(CARDS, "C," .. #CARDS + 1 .. ",W,6,0,0,8,1,0,1,Brutal (S4),Brutal Gladiator's Greatsword,1,0,1,0,1,0,4,2,35015,0,8,0")
table.insert(CARDS, "C," .. #CARDS + 1 .. ",W,6,0,0,8,1,0,1,Brutal (S4),Brutal Gladiator's Blade of Alacrity,1,0,1,0,1,0,4,2,37739,0,8,1")
table.insert(CARDS, "C," .. #CARDS + 1 .. ",J,10,0,0,0,2,0,1,Zul'Gurub,Zanzil's Concentration,2,0,2,0,2,0,3,1,19893,0,4,0")
table.insert(CARDS, "C," .. #CARDS + 1 .. ",P,70,0,1,8,5,0,1,Chancellor's (never released),Chancellor's Plate,5,0,5,0,5,0,4,1,32165,0,8,1")
table.insert(CARDS, "C," .. #CARDS + 1 .. ",H,2,0,0,13,1,0,1,PvE: Jewelry,Dread Pirate Ring,1,0,1,0,1,0,7,4096,50255")
table.insert(CARDS, "C," .. #CARDS + 1 .. ",E,23,0,0,16,1,0,1,Icecrown Citadel,A Last Boss's Band,1,0,1,0,1,0,4,4096,50255")
table.insert(CARDS, "C," .. #CARDS + 1 .. ",N,2,0,0,0,1,0,1,Rings,A Gladiator's Band,1,0,1,0,1,0,4,4096,50255")
local OLD = {}
for i, row in ipairs(CARDS) do OLD[i] = row:match("^" .. ("[^,]*,"):rep(17) .. "[^,]*") end
-- N,E,card,item,date: the piece of a card put in last
for _, row in ipairs({ "S,1,0,16866", "S,3,0,18816", "N,E,1,16866,1766000000", "N,E,3,18816,1766100000" }) do table.insert(CARDS, row) end

-- Card 1: the head in its slot, two makes of the chest (one carried), and the legs had before.
local chest, asked = false, {}
function ARMORY(cmd, req, args, list, reply)
	asked[cmd] = table.concat(args, ":", 3)
	if cmd == "GEAR" then list(cmd, req, #CARDS .. ":1", OLDSERVER and OLD or CARDS) return end
	if cmd == "GEARP" or cmd == "GEART" or cmd == "GEARA" then
		if REFUSE then list(cmd, req, "0:err:Your bags are full.", {}) return end
		chest = cmd ~= "GEART"
		list(cmd, req, "0:ok:" .. (cmd == "GEARA" and "1" or "-"), {})
		return
	end
	if args[3]:find(".", 1, true) then
		if ONECARD then reply("ERR:" .. req .. ":card") return end
		local rows, header = {}, args[3] .. ":1"
		for id in args[3]:gmatch("%d+") do
			table.insert(rows, "C," .. id)
			ARMORY(cmd, req, { args[1], args[2], id }, function (_, _, _, more) for _, row in ipairs(more) do table.insert(rows, row) end end)
		end
		asked[cmd] = args[3]
		list(cmd, req, header, rows)
		return
	end
	local id = args[3]
	if id == "5" then
		list(cmd, req, id .. ":3", { "V,0,75,4,-", "P,0,17,18608,0,0,0,0,18659.18665,0,-", "W,The priest's epic quest staff%2C and back.", "Q,0,7622,60,18646*1,The Balance of Light and Shadow,0,0,16", "Q,1,7633,60,-,An Introduction,2,0,0" })
	elseif id == "3" and not OLDSERVER then
		list(cmd, req, id .. ":1", { "V,0,66,4,Level 60", "P,0,13,18816,1,0,2,0,-,7,-", "K,18816,Zhaal,1766100000", "W,Dropped by Ragnaros the Firelord." })
	elseif id == BULWARK then
		list(cmd, req, id .. ":1", { "V,0,175,5,-", "P,0,14,30314,1,8,2,0,-,7,-,0,Tempest Keep", "K,30314,Zhaal,1766100000", "W,The shield among the weapons of Kael'thas." })
	else
		list(cmd, req, id .. ":1", { "V,0,66,4,-", "P,0,1,16866,1,0,2,1,-,7,-", "K,16866,Zhaal,1766000000", "P,0,5,16864,0,0,2,1,-,0,-", "P,0,5,16865," .. (chest and 1 or 0) .. ",0,2,1,-,1," .. (chest and "-" or "B"), "P,0,7,16867,0,0,2,1,-,2,-" .. (ENDS and ",8" or "") })
	end
end

function CHECK(t)
	local methods = METHODS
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
	local function button(text) return assert(t.buttonShown(text), "no button " .. text) end
	local function page() return find(function (f) return type(rawget(f, "Page")) == "table" and f.Page.key == "gear" end).Page end
	local function slot(item) return assert(find(function (f) return f.__kind == "Button" and type(rawget(f, "piece")) == "table" and f.piece.item == item and f.card == page().picked and f:IsVisible() end), "no slot for " .. item) end
	local function click(b, which) b.__scripts.OnClick(b, which or "LeftButton") tick(1) end
	local function colored(text, class)
		local c, r, g, b = RAID_CLASS_COLORS[class] or { r = 1, g = 0.82, b = 0 }, text:GetTextColor()
		return r == c.r and g == c.g and b == c.b
	end
	local function view(name)
		local b = assert(find(function (f) return f.__kind == "Button" and (rawget(f, "key") == "armor" or rawget(f, "key") == "arms") and f.text.__text == name and f:IsVisible() end), "no view " .. name)
		b.__scripts.OnClick(b) tick(1)
	end
	local function choice(text) return find(function (f) return f.__kind == "Button" and f:IsVisible() and type(rawget(f, "text")) == "table" and tostring(f.text.__text or ""):find(text, 1, true) and rawget(f, "key") ~= nil end) end
	local function room(name)
		return find(function (f)
			return f.__kind == "Button" and rawget(f, "entry") and type(f.entry) == "table" and f.entry.holds and f:IsVisible() and f.entry.name:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):upper() == name:upper() and f:IsVisible()
		end)
	end
	local function rooms() return #t.findAll(function (f) return f.__kind == "Button" and type(rawget(f, "entry")) == "table" and f.entry.holds and f:IsVisible() end) end
	local function rack(name) return find(function (f) return f.__kind == "Button" and type(rawget(f, "card")) == "table" and rawget(f, "slots") and f.card.name == name and f:IsVisible() end) end
	local function hidden(text) return not find(function (f) return f.__kind == "Button" and f.__text == text and f:IsVisible() end) end
	local function stand(name) local b = rack(name) return b and b.lit:IsShown() and page().picked.name == name end
	local function count(name, text) return rack(name).figure.__text == text end
	local function dressed(kind) return find(function (f) return f.__kind == "DressUpModel" and f:IsVisible() and (rawget(f, "worn") or ""):find(kind) end) end
	t.step("the groups, a stand, the shelves, and why each card is collected", function ()
		JournalCharDB.tofuGear = { group = "W", tiers = { W = "Epics" } } -- saved before Showpiece Weapons went
		J.SetMasterView("E")
		J.OpenSection("gear", true) tick(2)
		assert(row("R:Tier 1") and stand("Battlegear of Might"), "a saved group that is gone doesn't open Raid Tiers on a set of the character's class")
		assert(row("H") and not row("B") and not row("F") and not row("S") and not row("W") and not row("all"), "the groups of Armory, or a row for everything")
		assert(not textShown("^Recent pieces$") and textShown("^Complete: "), "Recent pieces, or no count")
		assert(dressed("^1=:16866"), "the stand doesn't wear what is in its slots")
		assert(rooms() == 2 and room("Warrior").selectedBg:IsShown() and not room("Shaman").selectedBg:IsShown() and room("Warrior").figure.__text:find("0 / 2") and textShown("1 / 6 pieces"), "a room for each class, the character's open")
		assert(rack("Battlegear of Might") and rack("Might of the Other") and not rack("The Earthfury") and not card("Battlegear of Might"), "the class's sets")
		assert(asked.GEARC == "1.10", "the room isn't asked about in one go, the picked set first: " .. tostring(asked.GEARC))
		assert(colored(rack("Battlegear of Might").name, "WARRIOR") and room("Warrior").entry.name:find("|cffc69b6d", 1, true), "a set or its room isn't in the class's color")
		assert(count("Battlegear of Might", "1 / 3"), "a rack's count")
		assert(not textShown("Not found yet") and not textShown("in their slots") and not textShown("^Head") and hidden("Pin") and not textShown("Item level 66"), "words the room has no need of")
		click(rack("Might of the Other"))
		assert(stand("Might of the Other") and room("Warrior").selectedBg:IsShown(), "the other set")
		click(room("Shaman"))
		assert(stand("The Earthfury") and not rack("Battlegear of Might") and dressed("^9=:16866"), "another class's room")
		click(room("Warrior"))
		assert(stand("Battlegear of Might"), "back to the first class")
		view("Arsenal")
		assert(row("L") and row("B") and row("F") and row("S") and row("H") and not row("R") and not row("C"), "the groups of Arsenal")
		pick("H") assert(row("H:PvE Weapons") and not row("H:PvE"), "heirlooms that are held")
		pick("B") assert(row("B:Molten Core"), "the group didn't open")
		pick("B:Molten Core")
		assert(card("Perdition's Blade") and rooms() == 0, "the weapons, or none is picked by itself")
		assert(#t.findAll(function (f) return f.__kind == "Button" and type(rawget(f, "piece")) == "table" and f:IsVisible() end) == 1, "a weapon has one slot")
		assert(hidden("Put in what I carry") and not choice("Full set"), "a set's buttons on a weapon")
		-- it takes the room: more than half of the window
		local model = page().detail.model
		assert(model:GetWidth() >= 400 and model:GetHeight() >= 300, "the model is small: " .. model:GetWidth() .. " x " .. model:GetHeight())
		assert(textShown("^Dropped by Ragnaros the Firelord%.$") and textShown("Item level 66   Level 60   |cff%x+In its slot|r") and not textShown("Molten Core   Item"), "the reason or the version")
		assert(not textShown("proof that the raid was finished"), "the group's words over the card's")
	end)
	t.step("Legendary Armor is in Armory, and its slot says where the piece comes out", function ()
		view("Armory")
		pick("A") pick("A:The Burning Crusade")
		open("Phaseshift Bulwark")
		local b = slot(30314)
		b.__scripts.OnEnter(b)
		local words = table.concat(t.tip(), "\n")
		assert(b.state == "in" and words:find("Only inside Tempest Keep can this be taken out.", 1, true) and not words:find("Click to take it out", 1, true), "its hover: " .. words)
		assert(page().detail.model:IsShown(), "the shield has no look")
		click(row("R"))
	end)
	t.step("a set's slots", function ()
		view("Armory")
		pick("R:Tier 1")
		assert(slot(16866).state == "in" and slot(16865).state == "have" and slot(16867).state == "had" and count("Battlegear of Might", "1 / 3"), "the states of the slots")
		REFUSE = true click(slot(16865)) REFUSE = nil
		assert(count("Battlegear of Might", "1 / 3"), "a refusal changed a slot")
		click(slot(16865))
		assert(asked.GEARP == "16865" and count("Battlegear of Might", "2 / 3") and dressed("^1=:16866%??:16865"), "putting in, or the character didn't put it on")
		click(slot(16865), "RightButton")
		assert(chest, "a right-click took it out")
		click(slot(16865))
		assert(asked.GEART == "16865" and count("Battlegear of Might", "1 / 3"), "taking out")
		click(slot(16867))
		assert(asked.GEARP == "16865", "something not found was put in")
		click(choice("Full set"))
		assert(dressed("^1=:16866%??:16865%??:16867"), "the full set")
		click(rack("Might of the Other"))
		assert(dressed("^10=:16866%??:16865%??:16867"), "the full set of the room's other set")
		click(rack("Battlegear of Might"))
		click(choice("In slots"))
		assert(dressed("^1=:16866") and not dressed("16867"), "what is in its slots again")
		-- everything carried, after a question
		local shown, old = nil, StaticPopup_Show
		StaticPopup_Show = function (which, names, _, data) shown = { which, names, data } end
		click(button("Put in what I carry"))
		assert(shown and shown[1] == "JOURNAL_ARMORY_ALL" and not asked.GEARA, "no question")
		StaticPopupDialogs.JOURNAL_ARMORY_ALL.OnAccept(nil, shown[3]) tick(1)
		assert(asked.GEARA == "1:0" and count("Battlegear of Might", "2 / 3"), "all at once")
		assert(hidden("Put in what I carry"), "the button stays with nothing to put in")
		StaticPopup_Show = old
		-- dropped from the bags on a slot
		local cursor = GetCursorInfo
		GetCursorInfo = function () return "item", 16867 end
		PickupContainerItem(1, 4)
		slot(16867).__scripts.OnReceiveDrag(slot(16867)) tick(1)
		GetCursorInfo = cursor
		assert(asked.GEARP == "16867:P:1:4", "the place it was dropped from: " .. tostring(asked.GEARP))
		assert(button("Source"), "no Source")
		-- a slot of another set of the room puts that set on the character
		local other = find(function (f) return f.__kind == "Button" and type(rawget(f, "piece")) == "table" and f.piece.item == 16867 and f.card.name == "Might of the Other" and f:IsVisible() end)
		click(other)
		assert(stand("Might of the Other") and page().item == 16867, "a piece of the other set")
		click(rack("Battlegear of Might"))
	end)
	t.step("crafted sets, for no class", function ()
		assert(Journal.OpenGear("C", "Burning Crusade: Cloth")) tick(1)
		assert(row("C:Burning Crusade") and not row("C:Burning Crusade: Cloth") and stand("Fel Skin") == nil and stand(CRAFTED[1]), "one row for an expansion, on the armor type asked for")
		assert(rooms() == 2 and room("Cloth").selectedBg:IsShown() and room("Leather"), "a room for each armor type")
		for _, name in ipairs(CRAFTED) do assert(rack(name), "no rack for " .. name) end
		click(rack("Primal Mooncloth"))
		assert(stand("Primal Mooncloth"), "another crafted set")
		assert(Journal.OpenGear("C", "Burning Crusade: Leather")) tick(1)
		assert(stand("Fel Skin") and room("Leather").selectedBg:IsShown() and not room("Cloth").selectedBg:IsShown(), "a link to the leather ones")
		Journal.OpenGear("R", "Tier 1") tick(1)
		assert(room("Warrior").selectedBg:IsShown() and stand("Battlegear of Might"), "a tier again")
	end)
	t.step("a search", function ()
		J.SetMasterView("E")
		J.OpenSection("mounts", true) J.OpenSection("gear", true) tick(2)
		local box = find(function (f) return f.__kind == "EditBox" and rawget(f, "hint") and f.hint.__text == "Search" and f:IsVisible() end)
		box:SetText("might") box.__scripts.OnTextChanged(box, true) tick(1)
		assert(card("Battlegear of Might") and card("Smite's Mighty Hammer") and not card("Thunderfury") and rooms() == 0, "a search through every group")
		open("Battlegear of Might")
		assert(stand("Battlegear of Might") and card("Smite's Mighty Hammer"), "a set found by a search shows, and the search stays")
		assert(rack("Might of the Other") and not row("pinned"), "its room, or Pinned")
	end)
	t.step("a weapon by itself, and in the hand where the client has no model of it", function ()
		local shown, tries = nil, 0
		methods.SetUnit = function (self) self.__player = true self.__model = nil end
		-- The client dresses whatever is loaded in a frame that ever showed the player as him.
		methods.SetModel = function (self, name) tries = tries + 1 assert(not rawget(self, "__player"), "a weapon in a frame that showed the player") if NOFILE then error("Invalid model file: " .. name) end shown = name self.__model = name self.__creature = nil end
		local get = methods.GetModel
		methods.GetModel = function (self) return rawget(self, "__model") or get(self) end
		Journal.OpenGear("R", "Tier 1") tick(1)
		click(rack("Might of the Other"))
		assert(find(function (f) return rawget(f, "__player") and f:IsVisible() end), "no character on the stand")
		Journal.OpenGear("F", "Quests") tick(1)
		assert(shown == "Interface\\TofuWeapons\\31347.m2" and not dressed("18608"), "Benediction isn't by itself: " .. tostring(shown))
		local model = find(function (f) return f.__kind == "DressUpModel" and rawget(f, "shownWeapon") and f:IsVisible() end)
		assert(model.shownWeapon and model:GetFrameLevel() > page().detail.model:GetFrameLevel(), "the weapon isn't over the page's viewer")
		Journal.OpenGear("R", "Tier 1") tick(1)
		assert(not model:IsShown() and dressed("^1=") and not model.shownWeapon, "the weapon lies over the character")
		Journal.OpenGear("F", "Quests") tick(1)
		assert(model:IsShown() and model.shownWeapon, "the weapon doesn't come back")
		J.OpenSection("mounts", true) tick(1)
		model.__scripts.OnHide(model) -- the client runs it
		shown = nil
		J.OpenSection("gear", true) tick(1)
		assert(shown, "it isn't loaded again after another page")
		J.OpenSection("mounts", true) tick(1)
		model.__scripts.OnHide(model)
		NOFILE, tries = true, 0
		J.OpenSection("gear", true) tick(1)
		assert(dressed("^5=:18608") and tries == 1, "without the file it isn't in the hand: " .. tries)
		methods.SetModel, methods.GetModel, methods.SetUnit, NOFILE = nil, get, nil, nil
	end)
	t.step("a weapon made from others", function ()
		Journal.OpenGear("F", "Quests") tick(1)
		open("Benediction and Anathema")
		assert(textShown("^The priest's epic quest staff, and back%.$"), "the reason")
		do
			assert(textShown("^1%. |T.-|cff%x+The Balance of Light and Shadow|r") and textShown("^2%. |T.-|cff%x+An Introduction|r |T.-UI%-PVP%-Horde"), "the chain's quests")
			local real, went = Journal.OpenQuest, nil
			Journal.OpenQuest = function (id) went = id end
			local b = find(function (f) return rawget(f, "line") and f.line.name == "An Introduction" and f:IsVisible() end)
			b.__scripts.OnClick(b)
			Journal.OpenQuest = real
			assert(went == 7633, "a click on a quest of the chain")
		end
		local parts = t.findAll(function (f) return f.__kind == "Button" and (rawget(f, "item") == 18659 or rawget(f, "item") == 18665) and f:IsVisible() end)
		assert(#parts == 2, "what it is made of: " .. #parts)
		assert(not textShown("no source on this realm"), "said to have no source")
	end)
	t.step("the two views", function ()
		Journal.OpenGear("S", "Ruins of Ahn'Qiraj") tick(1)
		assert(card("Dagger of Veiled Shadows") and rooms() == 0 and textShown("^|cffc69b6dWarrior|r, Axe") and textShown("^R%a+, Dagger$"), "the sets' weapons with their classes")
		assert(page().picked.name == "Sickle of Unyielding Strength", "the character's class first")
		view("Armory")
		assert(row("R") and stand("Battlegear of Might") and not row("S"), "Armory as it was left")
		pick("H") assert(row("H:PvE") and not row("H:PvE Weapons"), "heirlooms that are worn")
		pick("H:PvE") assert(room("Plate") and room("Jewelry") and stand("Polished Spaulders of Valor"), "the rooms of heirlooms")
		click(room("Jewelry")) tick(1)
		assert(stand("Dread Pirate Ring"), "the room of jewelry")
		click(room("Plate")) tick(1)
		view("Arsenal")
		assert(card("Sickle of Unyielding Strength"), "Arsenal as it was left")
		Journal.Back() tick(1)
		assert(row("R") and rack("Polished Spaulders of Valor"), "Back doesn't go to the view before")
		page().search:SetText("sickle") tick(1)
		assert(card("Sickle of Unyielding Strength"), "a search from Armory doesn't find a weapon")
		page().search:SetText("") tick(1)
		Journal.OpenGear("H", "PvE Weapons") tick(1)
		assert(card("Bloodied Arcanite Reaper"), "a link to the held heirlooms")
		J.Fire("START_OVER") J.OpenSection("mounts", true) tick(1) J.OpenSection("gear", true) tick(1)
		assert(row("R") and not row("B"), "it doesn't start over on Armory")
	end)
	t.step("the jewelry of final bosses and of PvP", function ()
		Journal.OpenGear("E", "Icecrown Citadel") tick(1)
		assert(row("E:Icecrown Citadel") and card("A Last Boss's Band"), "the final bosses' jewelry")
		Journal.OpenGear("P") tick(1)
		assert(row("P:Jewelry") and not row("N"), "PvP jewelry stands under PvP")
		pick("P:Jewelry") assert(card("A Gladiator's Band"), "the card of PvP jewelry")
	end)
	t.step("what nothing gives, and jewelry", function ()
		Journal.OpenGear("W", "Brutal (S4)") tick(1)
		assert(row("W:Brutal (S4)") and card("Brutal Gladiator's Greatsword") and not card("Brutal Gladiator's Blade of Alacrity"), "what nothing gives is among the season's weapons")
		assert(textShown("^Complete: |cffffffff0 / 1|r$") and row("U"), "the season's count, or no row Unobtainable")
		pick("U") pick("U:W:Brutal (S4)")
		assert(card("Brutal Gladiator's Blade of Alacrity") and not card("Brutal Gladiator's Greatsword"), "the row Unobtainable's weapons")
		assert(textShown("^Complete: |cffffffff0 / 0|r$") and textShown("^Sword, |cff9d9d9dunobtainable|r$"), "it is in a total, or the row doesn't say so")
		open("Brutal Gladiator's Blade of Alacrity")
		assert(textShown("Unobtainable: nothing on this server gives it"), "the panel doesn't say so")
		J.SetFilterShown("gear", "unobtainable", false) tick(1)
		assert(not row("U"), "the filter Unobtainable leaves its row")
		J.SetFilterShown("gear", "unobtainable", true) tick(1)
		Journal.OpenGear("J", "Zul'Gurub") tick(1)
		assert(stand("Zanzil's Concentration") and not page().detail.model:IsShown() and not choice("Full set"), "jewelry has a model")
		view("Armory")
		assert(row("U"), "no row Unobtainable in Armory")
		pick("U") pick("U:P:Chancellor's (never released)")
		assert(stand("Chancellor's Plate") and textShown("^Complete: |cffffffff0 / 0|r$") and page().detail.model:IsShown(), "the sets nothing gives")
	end)
	t.step("Organize", function ()
		Journal.OpenGear("F", "Quests") tick(1)
		assert(organize("By rarity"), "no By rarity")
		assert(row("q4") and row("q4/F") and row("q4/F:Quests") and row("q3") and row("q5") and row("q7"), "the rarities, or not on the row of the picked card")
		assert(card("Benediction and Anathema") and not card("Smite's Mighty Hammer") and textShown("^The priest's epic"), "the cards under it, or the picked card was dropped")
		pick("q3") pick("q3/F") pick("q3/F:Classic Dungeons")
		assert(card("Smite's Mighty Hammer") and not card("Benediction and Anathema"), "the rare weapons")
		assert(textShown("Weapons that players remember"), "the group's words when organized by rarity")
		if organize("By expansion") then
			assert(row("e1") and row("e2") and row("e3"), "the expansions")
			pick("e3") pick("e3/B") pick("e3/B:Icecrown Citadel")
			assert(card("Heaven's Fall, Kryss of a Thousand Lies"), "Icecrown under Wrath")
		else
			assert(not J.Has(J.HELLO_PROGRESSION), "no By expansion")
		end
		if organize("By progression stage") then
			assert(row("s0") and row("s16") and row("s15") and not row("s13/H"), "the stages of Arsenal")
			assert(row("s16/B:Icecrown Citadel"), "the picked card's row")
			assert(card("Heaven's Fall, Kryss of a Thousand Lies"), "Icecrown at its stage")
		else
			assert(not J.Has(J.HELLO_PROGRESSION), "no By progression stage")
		end
		-- a raid stands by its stage before its order, and by its order at the same one
		local org = J.CreateOrganizer({ saved = function () return {} end, count = function () return 0, 1 end, orders = { { key = "a", path = function (c) return { { id = c.id, name = c.id, order = c.sort, staged = true } } end } } })
		local tree = org.Build({ { id = "late", sort = 1, era = 9 }, { id = "raid", sort = 2, era = 0, stage = 4 }, { id = "b", sort = 4, era = 4 }, { id = "a", sort = 9, era = 0 } })
		assert(tree[1].id == "a" and tree[2].id == "raid" and tree[3].id == "b" and tree[4].id == "late", "the order by stage")
		Journal.OpenGear("R", "Tier 1") tick(1)
		assert(stand("Battlegear of Might") and row("R:Tier 1"), "OpenGear doesn't go back to the groups")
	end)
	t.step("the Kind filter", function ()
		Journal.OpenGear("B", "Molten Core") tick(1)
		for _, c in ipairs(J.FilterOf("gear")) do if c.section == "Kind" and c.key ~= "kind2" then J.SetFilterShown("gear", c.key, false) end end
		tick(1)
		assert(not row("B:Molten Core") and row("B:Argent Crusade Tribute Chest") and card("A Horde Sword") and not row("F"), "only swords are left")
		for _, c in ipairs(J.FilterOf("gear")) do J.SetFilterShown("gear", c.key, true) end
		tick(1)
		assert(row("F") and row("B:Molten Core"), "the filter didn't clear")
	end)
	t.step("a server without quality and kinds", function ()
		OLDSERVER = true
		J.LoadGearCatalog(function () end) tick(1)
		J.SetFilterShown("gear", "kind1", false)
		Journal.OpenGear("L", "Classic") tick(1)
		assert(card("Thunderfury"), "a card without kinds is hidden by the Kind filter")
		J.SetFilterShown("gear", "kind1", true)
		open("Thunderfury")
		assert(textShown("The orange weapons"), "no reason on a legendary")
	end)
	t.step("a server that takes one card at a time", function ()
		ONECARD = true
		J.Fire("CACHE_RESET") J.OpenSection("mounts", true) tick(1)
		Journal.OpenGear("R", "Tier 1") tick(3)
		assert(stand("Battlegear of Might") and slot(16866).full and rack("Might of the Other").figure.__text == rack("Battlegear of Might").figure.__text, "the picked set, or the other one's count")
		ONECARD = nil
		J.Fire("CACHE_RESET")
	end)
	t.step("what leaves at a stage", function ()
		OLDSERVER, ENDS = false, true
		local has, stage = J.Has, J.state
		J.Has = function (f) return f == J.HELLO_PROGRESSION or has(f) end
		CARDS[1] = CARDS[1] .. ",8"
		for _, case in ipairs({ { 3, nil, "leaves" }, { 9, nil, "passed" } }) do
			J.state = case[1]
			J.LoadGearCatalog(function () end) tick(1) J.OpenSection("mounts", true) tick(1) J.Fire("CACHE_RESET")
			Journal.OpenGear("R", "Tier 1") tick(3)
			J.SetFilterShown("gear", case[3], false) tick(1)
			local hidden = true
			for _, c in ipairs(J.FilterOf("gear")) do if c.key == case[3] then hidden = c.test({ ends = 8, have = 0, slots = 3 }, "E") and not c.test({ ends = 8, have = 3, slots = 3 }, "E") and not c.test({ have = 0, slots = 3 }, "E") end end
			assert(hidden, "the Filter entry " .. case[3])
			J.SetFilterShown("gear", case[3], true)
			tick(1) click(rack("Battlegear of Might")) -- the class's other set took its place while it was hidden
			tick(1)
			assert(textShown("Progression: only a Progression character can get this, and only before stage 8/18"), "no note on the card at stage " .. case[1])
			local b = slot(16867)
			b.__scripts.OnEnter(b)
			assert(table.concat(t.tip(), "\n"):find("before stage 8/18", 1, true), "nothing on a missing piece at stage " .. case[1])
		end
		J.Has, J.state = has, stage
	end)
	assert(t.errors() == 0, "errors in the steps above")
	print("armory test OK")
end

assert(load(source, "addon_smoke_test.lua"))()

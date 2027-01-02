-- The Attributes page and the Equipment page's cards (TofuStats.lua), GearScore (TofuGearScore.lua), and Inspect for enemies (TofuInspect.lua) on the smoke test's stand-in for the game: every stat of the page is one the server sends, the Damage table, the slots, the favorite stats, the caps, the Filter, folding, more than 10 enemies, scores that match GearScoreLite's, the menu's line, and the character window's buttons. Runs addon_smoke_test.lua with its own server answers and its own steps in place of the others. Run: lua tools/stats_test.lua addon/Journal (Lua 5.3 or later); expected: stats test OK.
local dir = arg and arg[1] or "addon/Journal"
arg = { dir }
local function read(path) local f = assert(io.open(path)) local s = f:read("*a") f:close() return s end
local source = read("tools/addon_smoke_test.lua")
local function swap(find, with)
	local a, b = source:find(find, 1, true)
	assert(a, "addon_smoke_test.lua no longer has: " .. find)
	source = source:sub(1, a - 1) .. with .. source:sub(b + 1)
end

SERVER = read("src/JournalTofuStats.cpp")
swap('	elseif cmd == "SVCS" then', [==[
	elseif cmd:find("^CST") and CST[cmd] then
		local meta, rows = CST[cmd](args)
		if rows then list(cmd, req, #rows .. (meta ~= "" and ":" .. meta or ""), rows) else reply("ERR:" .. req .. ":" .. meta) end
	elseif cmd == "SVCS" then]==])
-- The login and the opening of the window stay; the page's own steps replace the rest.
local first = assert(source:find('\nstep("raids tab', 1, true), "addon_smoke_test.lua no longer has its raids step")
source = source:sub(1, first) .. [==[
CHECK({ step = step, tick = tick, find = find, sent = sent, errors = function () return errors end, tips = function () return tipLines end, fire = fire })
]==]

CST = {
	CSTS = function ()
		return "", { "str,1200", "strPct,0", "hp,30000", "power,130", "powerType,6", "mhDmg,1000,1500", "ohDmg,0,0", "mhit,8,164,5,3", "shit,8,210,8,0", "expMh,20,123,15,5", "arp,2.43,34,2.43,0", "defense,400,0,0,400", "shaste,10,0,0,10", "armor,16200", "ap,3192,120.5", "hpRegen,240", "xp,-100", "rep,150", "resilience,0", "missMelee,1", "run,9.1,130", "size,100", "reach,1.5", "water,0" }
	end,
	CSTD = function (args)
		if args[3] == "T" and not HAS_TARGET then return "none" end
		return "", { "target,83,10643,0,0", "mh,0,6.5,0,0,24,20,49.5,1250,2.5,500,300,43", "oh,0,6.5,0,0,24,20,49.5,600,2.5,240,140,43", "rw,8,0,0,0,0,20,72,400,2,200,110,43", "mhHit,600,900,420,720,1200,1800,1500,2", "ohHit,300,450,210,360,600,900,750,2", "rwHit,500,700,0,0,1000,1400,1200,2",
			"capMelee,8,8,0,0,0", "by_capMelee_1,48263,3,0,0,0,0,-1,0,3", "gr_capMelee,164,0,0,0", "maxDual,8,27,624,0,624", "capSpell,11,17,158,3,79", "by_capSpell_1,15328,3,1,463,2,5,2,1,2", "gr_capSpell,170,0,40,0", "as_capSpell_1_1,33193,3,1,1816,2,5,2,5", "as_capSpell_1_2,33602,3,1,1785,2,11,0,5", "hitSpell,8092",
			"capDodge,28,25.8,-18,0,-18", "by_capDodge_1,20505,8,1,134,1,1,0,1,2", "maxParry,20,56,296,0,296", "capArp,2.43,100,1366,0,1366", "maxArp,9092.67,10643", "maxHaste,10,50,1200,8.97,860", "as_maxHaste_1_1,3738,5,0,0,0,7,-1,3", "as_maxHaste_2_1,53648,3,1,2148,2,2,2,3", "as_maxHaste_2_2,48396,3,1,1912,2,11,0,3",
			"maxArmor,49905", "maxResist,1519.5", "maxCrit,61.8,104.8", "maxCritRanged,104.8", "maxCritSpell,102.1", "maxResilience,1415,4714", "maxAvoid,88.13,47,16", "spell,9,10,5,95,1.5", "avoid,5,10,5,0",
			"ehp_phys,60000,49.98", "ehp_holy,30000,0", "ehp_fire,31000,3", "ehp_nature,30000,0", "ehp_frost,40000,25", "ehp_shadow,30000,0", "ehp_arcane,30000,0" }
	end,
	CSTI = function () return "", {} end,
	CSTG = function () return "", {} end,
	CSTM = function () return "", { "more,0", "at,0", "idle,0", "value,0", "set,=" } end,
	CSTL = function () return "", { "49909,S,D", "49930,W,D", "49052,R,D", "48785,S,H", "48505,S,U" } end,
	CSTB = function (args)
		local area = args[3] == "49909" and 1 or 0
		return "", { "direct,1000", "over,0", "paperDirect,1500", "paperOver,0", "miss,8", "crit,20", "stopped,0", "area," .. area, "sharesDirect," .. area, "sharesOver,0", "most," .. (area == 1 and 0 or 1), "chain,1", "duration,0", "cast,0", "cooldown,0", "every,2", "perSecond,500", "notes,2", "hitLeast,900", "hitMost,1100", "critLeast,1350", "critMost,1650", "critAverage,1500", "critTimes,1.5" }
	end,
	CSTH = function (args)
		if args[3] == "armor" then return "", { "0,9000,f,I,50675,0,1,10,0,-", "20217,20,p,S,0,0,3,0,0,-" } end
		if args[3] == "xp" then return "", { "0,400,p,S,0,0,8,0,0,Your Experience Rate%2C x5", "0,-100,p,S,0,0,8,0,0,Challenge: Wayfarer" } end
		if args[3] == "rep" then return "", { "0,150,p,S,0,0,7,0,0,-" } end
		if args[3] == "run" then return "", { "0,30,p,S,0,0,7,0,0,-", "48263,10,f,S,0,0,3,0,0,-" } end
		if args[3] == "shit" then return "", {} end
		-- 71 on the gloves: their own 36, a gem, and an enchant; 52 on a ring; a talent; a buff
		if args[3] == "expMh" then return "", { "0,36,r,I,50675,0,1,10,0,-", "0,20,r,I,40118,0,1,10,3,-", "0,15,r,I,50675,0,1,10,1,+15 Expertise Rating", "0,52,r,I,50657,0,1,11,0,-", "12345,3,f,T,1862,2,2,0,0,-", "48263,2,f,S,0,0,3,0,0,-" } end
		if args[3] == "str" then return "", { "0,900,f,I,50675,0,1,10,0,-", "64938,30,f,S,0,0,1,0,7,Scourgelord's Battlegear", "20217,10,p,S,0,0,3,0,0,-" } end
		return "", { "48263,10,p,S,0,0,3,0,0,-", "12345,3,f,T,1862,2,2,0,0,-" }
	end,
}

date = date or os.date
GetNumSkillLines = function () return 3 end
GetSkillLineInfo = function (i) if i == 1 then return "Secondary Skills", 1, 1 elseif i == 2 then return "Riding", nil, nil, 300, 0, 0, 300 end return "Cooking", nil, nil, 210, 0, 0, 300 end
local function spellName(id) return "Spell " .. tostring(id), "Rank 1", "Interface\\Icons\\S" end
function CHECK(t)
	GetSpellInfo = spellName
	GetInventoryItemTexture = function () return "Interface\\Icons\\W" end
	-- What the Equipment page asks the game for besides; its own test is try_gear_test.lua.
	for name, value in pairs({ IsInventoryItemLocked = false, GetInventoryItemBroken = false, GetInventoryItemCount = 1, GetInventoryItemCooldown = 0, UnitHasRelicSlot = false, CooldownFrame_SetTimer = false, CursorCanGoInSlot = false, GetNumEquipmentSets = 0, UnitAura = false, UnitGUID = false }) do _G[name] = function () return value end end
	local J = Journal
	local function texts() -- everything written on the page
		local out = {}
		t.find(function (f)
			if f.__kind == "FontString" and f:IsVisible() and f.__text ~= "" then table.insert(out, (f.__text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))) end
		end)
		return "\n" .. table.concat(out, "\n") .. "\n"
	end
	local function shows(what) local all = texts() assert(all:find("\n" .. what .. "\n", 1, true), "not on the page: " .. what .. "\n" .. all) end
	local function hides(what) assert(not texts():find("\n" .. what .. "\n", 1, true), "still on the page: " .. what) end
	local function button(label) return assert(t.find(function (f) return f.__kind == "Button" and f:IsVisible() and f:GetText() == label end), "no button " .. label) end
	local function click(label) local b = button(label) b.__scripts.OnClick(b) t.tick(1) end

	t.step("every stat of the page comes from the server", function ()
		local n, seen = 0, {}
		for _, g in ipairs(J.StatsList) do
			for _, r in ipairs(g.rows) do
				n = n + 1
				assert(not seen[r.key], "twice in the list: " .. r.key)
				seen[r.key] = true
				local head, tail = r.key:match("^(%a+)_(%a+)$")
				local hand, part = r.key:match("^([mor][hw])(%u%a+)$")
				local ok = SERVER:find('"' .. r.key .. '"', 1, true) or (head and SERVER:find('"' .. head .. '_"', 1, true) and SERVER:find('"' .. tail .. '"', 1, true)) or (hand and SERVER:find('"' .. hand .. '"', 1, true) and SERVER:find('"' .. part .. '"', 1, true)) or (hand and SERVER:find('"' .. part .. ',"', 1, true)) or (r.key:match("^%l%l%lPct$") and SERVER:find('"Pct"', 1, true))
				assert(ok, "the server never sends " .. r.key)
			end
		end
		assert(n > 130, "only " .. n .. " stats")
	end)
	t.step("the cards", function ()
		assert(J.OpenTab("trygear"))
		t.tick(1)
		shows("Damage") shows("Melee") shows("440") shows("White DPS, Both Weapons") -- both hands, each in its column
		shows("Main Hand") shows("300") shows("600-900") shows("420-720") shows("1,200-1,800") shows("1,500")
		shows("Off Hand") shows("140") shows("300-450") shows("750") shows("Glancing Hit") shows("Dodge, Parry") shows("6.5%")
		shows("Ranged") shows("White DPS") shows("110") shows("500-700") shows("2 sec") shows("55%")
		shows("Spell") shows("95%") shows("Gets Through") shows("1.5x") shows("Effective Health") shows("60,000")
		hides("On Paper") hides("Over Time") hides("Block")
		local head = t.find(function (f) return f.__kind == "Frame" and f:IsVisible() and f.__scripts.OnEnter and f.__height == 34 end)
		head.__scripts.OnEnter(head)
		local tip = table.concat(t.tips(), "\n")
		assert(tip:find("On Paper | 740", 1, true) and tip:find("if every swing landed", 1, true), tip)
		local flame = t.find(function (f) return f.key == "spell" and f.__kind == "Button" and f:IsVisible() end)
		flame.__scripts.OnClick(flame) t.tick(0.5)
		shows("Holy, your lowest")
		button("Raid Boss, Behind")
		assert(J.OpenTab("stats")) t.tick(1)
		hides("Damage") hides("Effective Health") hides("Favorite Stats") hides("White DPS")
	end)
	t.step("caps, the Filter, and folding", function ()
		shows("11% / 17% (-158 rating)") shows("8% / 8%") shows("28 / 25.8 (+18 rating)") shows("2.43% / 100% (-1,366 rating)") hides("Rating") hides("Other")
for _, c in ipairs({ { -48, "ffff6060", " (+48 rating)" }, { -6, "ffff6060", " (+6 rating)" }, { -5, "ff40ff40", " (+5 rating)" }, { 0, "ff40ff40", "" }, { 5, "ff40ff40", " (-5 rating)" }, { 53, "ff9d9d9d", " (-53 rating)" } }) do
			local words = J.StatsCapText({ "capDodge", "" }, { 31.74, 25.8, c[1], 0, c[1] })
			assert(words == "|c" .. c[2] .. "31.7 / 25.8" .. c[3] .. "|r", words)
		end
		shows("Max: 50%") shows("Max: 75% (49,905)") shows("130% (9.1 yd/sec)") shows("49.98% (16,200)") shows("+120.5 DPS (3,192)") shows("0.16% per sec (240 HP5)") shows("+150%") hides("With Two Weapons, White Swings") hides("Against Parry")
		shows("Strength") shows("Runic Power") hides("Off Hand Damage")
		J.SetFilterShown("stats", "zero", true) t.tick(0.5)
		shows("Off Hand Damage") shows("Water Breathing") hides("Water Breathing *") shows("Favorite")
		J.ResetFilters("stats") t.tick(0.5)
		local melee = t.find(function (f) return f.group == "Melee" and f:IsVisible() end)
		melee.__scripts.OnClick(melee) t.tick(0.5)
		hides("Melee Hit") shows("Strength")
		assert(JournalCharDB.stats.closed.Melee, "the fold isn't kept")
		click("   Expand all") shows("Melee Hit")
		click("   Collapse all") hides("Strength") shows("Primary Stats")
		click("   Expand all") shows("Strength")
		local function card(name) return assert(t.find(function (f) return f.__kind == "Button" and f.caret and f.title and f.title:GetText() == name and f:IsVisible() end), "no card " .. name) end
		local head = card("All Stats")
		head.__scripts.OnClick(head) t.tick(0.5)
		hides("Strength") hides("Favorite") hides("Primary Stats") shows("All Stats") shows("All Skills") shows("Riding")
		head.__scripts.OnClick(head) t.tick(0.5)
		shows("Strength") shows("Favorite")
	end)
	t.step("the header has Equipment's settings, the same on both pages", function ()
		local asked
		local answer = CST.CSTD
		CST.CSTD = function (args)
			asked = asked or {}
			table.insert(asked, table.concat(args, ",", 3, 4))
			local meta, rows = answer(args)
			if rows and args[3] == "D" then for i, r in ipairs(rows) do if r:find("^capMelee") then rows[i] = "capMelee,8,6,-66,0,-66" end end end
			return meta, rows
		end
		local function box(label) return assert(t.find(function (f) return f.__kind == "CheckButton" and f.label and f:IsVisible() and f.label:GetText() == label end), "no box " .. label) end
		local function tick(label, on) local b = box(label) b:SetChecked(on) b.__scripts.OnClick(b) t.tick(1) end
		button("Raid Boss, Behind") button("Melee Damage") button("Show Suggestions")
		JournalCharDB.stats.target = "D" J.Fire("STATS_TARGET") t.tick(1)
		button("Dungeon Boss, Behind") shows("8% / 6% (+66 rating)")
		assert(#asked == 1 and asked[1] == "D,1", "asked " .. table.concat(asked, " "))
		JournalCharDB.stats.target, JournalCharDB.stats.behind = "R", false J.Fire("STATS_TARGET") t.tick(1)
		button("Raid Boss, Front") shows("20 / 56 (-296 rating)") hides("28 / 25.8 (+18 rating)")
		local row = t.find(function (f) return f.pin and f.r and f.r.key == "expMh" and f:IsVisible() end)
		row.__scripts.OnEnter(row) t.tick(1)
		local tip = table.concat(t.tips(), "\n")
		assert(tip:find("At 56, the target can't dodge or parry you.", 1, true) and not tip:find("Maximum", 1, true) and not tip:find("toward the cap", 1, true), tip)
		tick("Assume Raid Buffs", true) tick("Keep My Caps", false)
		J.OpenTab("trygear") t.tick(1)
		button("Raid Boss, Front")
		assert(box("Assume Raid Buffs"):GetChecked() and not box("Keep My Caps"):GetChecked(), "Equipment doesn't have what was picked on Attributes")
		tick("Assume Raid Buffs", false) tick("Keep My Caps", true)
		JournalCharDB.stats.behind = true J.Fire("STATS_TARGET") t.tick(1)
		J.OpenTab("stats") t.tick(1)
		button("Raid Boss, Behind") shows("28 / 25.8 (+18 rating)")
		assert(not box("Assume Raid Buffs"):GetChecked() and box("Keep My Caps"):GetChecked(), "Attributes doesn't have what was picked on Equipment")
		JournalCharDB.stats.target = "T" J.Fire("STATS_TARGET") t.tick(1)
		shows("Cap   Target a creature or a player to see your caps.") hides("8% / 8%")
		JournalCharDB.stats.target = "R" J.Fire("STATS_TARGET") t.tick(1)
		shows("Cap") shows("8% / 8%")
		CST.CSTD = answer
	end)
	t.step("favorite stats", function ()
		J.OpenTab("trygear") t.tick(1) shows("Tick a stat in Attributes & Skills to make it a favorite.") J.OpenTab("stats") t.tick(1)
		local function pin(key)
			local row = t.find(function (f) return f.pin and f.r and f.r.key == key and f.pin:IsVisible() end)
			row.pin:SetChecked(not JournalCharDB.stats.pins[key])
			row.pin.__scripts.OnClick(row.pin) t.tick(0.5)
		end
		local function pinned(key) return t.find(function (f) return f.words and f.r and f.r.key == key and f:IsVisible() end) end
		pin("shit") pin("str")
		J.OpenTab("trygear") t.tick(1)
		hides("Tick a stat in Attributes & Skills to make it a favorite.")
		assert(pinned("str") and pinned("shit") and pinned("shit").bar:IsVisible() and not pinned("str").bar:IsVisible(), "no favorite, or without its cap")
		J.SetFilterShown("stats", "group1", false) t.tick(0.5)
		assert(pinned("str"), "the Filter hides a favorite stat")
		J.ResetFilters("stats") t.tick(0.5)
		J.OpenTab("stats") t.tick(1) pin("shit") J.OpenTab("trygear") t.tick(1)
		assert(not pinned("shit") and pinned("str"), "still a favorite")
		local row = pinned("str")
		row.__scripts.OnEnter(row) t.tick(1)
		assert(table.concat(t.tips(), "\n"):find("Right-click to unfavorite.", 1, true))
		row.__scripts.OnClick(row, "RightButton") t.tick(0.5)
		assert(not pinned("str") and next(JournalCharDB.stats.pins) == nil, "right-click doesn't take it out")
		J.OpenTab("stats") t.tick(1)
	end)
	t.step("a stat's hover", function ()
		local row = t.find(function (f) return f.r and f.r.key == "mhit" and f:IsVisible() end)
		row.__scripts.OnEnter(row) t.tick(1)
		local tip = table.concat(t.tips(), "\n")
		assert(tip:find("Talents and racials | +3%", 1, true) and tip:find("Buffs on you | +10%", 1, true), tip)
		assert(tip:find("At 8%, your abilities never miss.", 1, true), tip)
		row = t.find(function (f) return f.r and f.r.key == "run" and f:IsVisible() end)
		row.__scripts.OnEnter(row) t.tick(1)
		tip = table.concat(t.tips(), "\n")
		assert(tip:find("Server Adjustment | +30%", 1, true) and tip:find("Now 130% of it: 9.1 yards per second.", 1, true), tip)
	end)
	t.step("the maximum in the hover", function ()
		local function hover(key)
			local row = t.find(function (f) return f.pin and f.r and f.r.key == key and f:IsVisible() end)
			row.__scripts.OnEnter(row) t.tick(1)
			return table.concat(t.tips(), "\n")
		end
		local tip = hover("mhit")
		assert(tip:find("Maximum", 1, true) and tip:find("27%: white swings with two weapons never miss", 1, true) and tip:find("624 more rating.", 1, true), tip)
		tip = hover("expMh")
		assert(tip:find("56: the target can't parry you", 1, true) and tip:find("296 more rating.", 1, true), tip)
		assert(hover("arp"):find("ignores 9,093 of the target's 10,643 armor", 1, true))
		assert(hover("hpRegen"):find("You get back 0.16% of your maximum health every second. HP5 is health per 5 seconds: you get 240 every 5 seconds.", 1, true), hover("hpRegen"))
		assert(hover("armor"):find("Stops 49.98% of the physical damage from an attacker of level 83.", 1, true), hover("armor"))
		assert(hover("armor"):find("A limit, not a goal.", 1, true) and not hover("mhit"):find("A limit, not a goal.", 1, true))
		assert(hover("ap"):find("Adds 120.5 damage per second", 1, true))
		assert(hover("armor"):find("49,905: stops 75% of physical damage", 1, true))
		assert(hover("shaste"):find("You have 10%, 1,200 more rating.", 1, true))
		tip = hover("shit")
		assert(tip:find("At 17%, your spells never miss.", 1, true) and tip:find("Counts your talents for Spell 8092.", 1, true), tip)
	end)
	t.step("raid buffs, and what each part of a bar is made of", function ()
		local function part(key, name) return t.find(function (f) return f.part == name and f.bar and f.bar.cap and f.bar.cap[1][1] == key and f:IsVisible() end) end
		local function panel() -- the panel's names and words
			local out = {}
			t.find(function (f)
				local up = f.__parent
				if f.__kind == "FontString" and f:IsVisible() and (up == JournalStatsParts or up and up.__parent == JournalStatsParts) then table.insert(out, (f.__text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))) end
			end)
			table.sort(out)
			return table.concat(out, ";")
		end
		local function over(b) b.__scripts.OnEnter(b) return panel() end
		assert(not part("capSpell", 5), "raid buffs without the tick")
		assert(over(part("capSpell", 2)):find("Spell 15328", 1, true), "no own talent: " .. panel())
		assert(over(part("capDodge", 2)):find("+8", 1, true), panel())
		assert(over(part("capSpell", 1)) == "+6.48% (170 rating);Gear:", panel())
		assert(over(part("capSpell", 3)) == "+1.52% (40 rating);Buffs on you:", panel())
		local box = t.find(function (f) return f.__kind == "CheckButton" and f.label and f:IsVisible() and f.label:GetText() == "Assume Raid Buffs" end)
		box:SetChecked(true) box.__scripts.OnClick(box) t.tick(0.5)
		assert(JournalCharDB.stats.raid == true)
		shows("14% / 17% (-79 rating)") shows("8% / 8%")
		local words = over(part("capSpell", 5))
		assert(words == "+3%;+3% assumed;/;Debuffs on target:;Spell 33193;Spell 33602", words)
		local link, added
		GameTooltip.SetHyperlink = function (_, what) link = what end
		local add = GameTooltip.AddLine
		GameTooltip.AddLine = function (self, what, ...) added = what return add and add(self, what, ...) end
		local misery = t.find(function (f) return f.from and f.__parent == JournalStatsParts and f:IsVisible() and f.name:GetText():find("33193", 1, true) end)
		misery.__scripts.OnEnter(misery)
		assert(link == "talent:1816:2" and added == "Priest talent, Shadow", tostring(link) .. ", " .. tostring(added))
		GameTooltip.AddLine = nil
		box:SetChecked(false) box.__scripts.OnClick(box) t.tick(0.5)
		assert(not JournalStatsParts:IsVisible())
		shows("11% / 17% (-158 rating)")
	end)
	t.step("only the color of a bar answers the mouse", function ()
		local part = t.find(function (f) return f.part == 1 and f.bar and f.bar.cap and f:IsVisible() end)
		assert(part.__height == part.bar.__height and part.__height < 9, "the bar's hover is taller than the bar: " .. tostring(part.__height))
	end)
	t.step("sources have the unit of their stat's total", function ()
		local percent = { p = true, s = true, less = true, speed = true }
		for _, g in ipairs(J.StatsList) do
			for _, r in ipairs(g.rows) do
				local groups, amount = J.StatsBreakdown(r, { 2, 2 }, { { 20579, 2, "f", "S", 0, 0, 2, 0, 0, "-" } })
				local text
				for _, found in ipairs(groups) do if found.is.id == 2 then text = amount(found):match("^[^,]+") end end
				if J.StatsTotal(r, { 2, 2 }):find("(", 1, true) and r.kind ~= "speed" then text = "+2" .. (r.unit or "") end -- worth something else: the next step has those
				assert(text == "+2" .. (percent[r.kind] and "%" or r.unit or ""), r.key .. " reads " .. tostring(text))
			end
		end
	end)
	t.step("the Skills card, and its key", function ()
		shows("Riding") shows("300 / 300") shows("Secondary Skills")
		JournalCharDB.skills.folded = true
		J.frame:Hide() t.tick(0.5)
		J.TofuRedirectOpen("skills") t.tick(1)
		assert(J.frame:IsShown() and J.IsTabShown("stats") and not JournalCharDB.skills.folded, "the key doesn't open the card")
		shows("Riding")
		J.TofuRedirectOpen("skills") t.tick(0.5)
		assert(not J.frame:IsShown(), "a second press doesn't close it")
		J.OpenTab("stats") t.tick(1)
		local toggled, toggle = nil, ToggleCharacter
		ToggleCharacter = function (what) toggled = what end
		CharacterFrame = CharacterFrame or CreateFrame("Frame", "CharacterFrame")
		SkillFrame = SkillFrame or CreateFrame("Frame", "SkillFrame")
		CharacterFrame:Hide()
		Journal.TofuStockWindow("skills")
		ToggleCharacter = toggle
		assert(toggled == "SkillFrame", "Stock opens " .. tostring(toggled))
		SkillFrame:Hide()
		J.OpenTab("stats") t.tick(1)
	end)
	t.step("a stat's sources open under it", function ()
		local function row(key) return t.find(function (f) return f.pin and f.r and f.r.key == key and f.pin:IsVisible() end) end
		local function press(b) b.__scripts.OnClick(b, "LeftButton") t.tick(1) end
		local function line(fold) return assert(t.find(function (f) return f.fold == fold and f:IsVisible() end), "no line " .. fold) end
		local function named(what) return assert(t.find(function (f) return f.amount and f:IsVisible() and f.name:GetText():find(what, 1, true) end), "no line named " .. what) end
		local function amount(b) return (b.amount:GetText():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
		press(row("expMh"))
		-- 20 in all: 123 rating worth 15, 3 of a talent, and 2 of a buff leave nothing for the base.
		assert(amount(line("expMh/1")) == "+15 (123 rating)" and amount(line("expMh/2")) == "+3, +8 toward the cap" and amount(line("expMh/3")) == "+2", amount(line("expMh/1")))
		hides("Base and attributes")
		shows("Gear") hides("On the item itself") hides("Spell 12345")
		press(line("expMh/1"))
		assert(amount(line("expMh/1/10")) == "+8.66 (71 rating)", amount(line("expMh/1/10")))
		assert(not t.find(function (f) return f.fold == "expMh/1/11" and f:IsVisible() end), "a ring with nothing inside opens")
		press(line("expMh/1/10"))
		shows("On the item itself") shows("Enchant: +15 Expertise Rating") shows("+1.83 (15 rating)")
		local link, worn
		GameTooltip.SetHyperlink = function (_, what) link = what end
		GameTooltip.SetInventoryItem = function (_, _, slot) worn = slot end
		local gem = t.find(function (f) return f.amount and f:IsVisible() and amount(f) == "+2.44 (20 rating)" end)
		gem.__scripts.OnEnter(gem)
		assert(link == "item:40118", "not the gem: " .. tostring(link))
		local gloves = line("expMh/1/10") gloves.__scripts.OnEnter(gloves)
		assert(worn == 10, "not the worn gloves")
		press(line("expMh/2"))
		local talent = named("Spell 12345") talent.__scripts.OnEnter(talent)
		assert(link == "talent:1862:2" and talent.name:GetText():find("|cff4e96f7", 1, true), "not the talent: " .. tostring(link))
		-- A click goes to the Talents page, a click with Shift links it in the chat.
		local asked, show = nil, J.ShowTalent
		J.ShowTalent = function (id) asked = id end
		talent.__scripts.OnClick(talent, "LeftButton")
		J.ShowTalent = show
		assert(asked == 1862, "the click doesn't open the talent")
		t.fire("UNIT_AURA", "player") t.tick(2)
		shows("Spell 12345") -- asked again and still open
		press(row("expMh")) hides("Spell 12345")
		-- (930 + base) * 1.1 = 1,200
		press(row("str"))
		assert(amount(line("str/1")) == "+930" and amount(line("str/3")) == "+10%" and amount(named("Base and attributes")) == "+160.91", amount(named("Base and attributes")))
		press(line("str/1")) shows("Set bonus: Scourgelord's Battlegear")
		press(row("str"))
		-- 16,200 armor stops 49.98%: (9,000 + base 4,500) * 1.2, each with its share of the whole.
		press(row("armor"))
		local sum = 0
		for _, l in ipairs({ line("armor/1"), line("armor/3"), (named("Base and attributes")) }) do sum = sum + tonumber(amount(l):match("^%+([%d.]+)%%")) end
		assert(math.abs(sum - 49.98) < 0.02, "the shares add up to " .. sum)
		assert(amount(line("armor/1")) == "+27.77% (9,000)" and amount(line("armor/3")) == "+8.33% (x1.2)" and amount(named("Base and attributes")) == "+13.88% (4,500)", amount(line("armor/1")) .. ", " .. amount(line("armor/3")))
		assert(line("armor/1").icon:IsVisible() and line("armor/1").swatch:IsVisible(), "no icon and color at a group")
		press(row("armor"))
		press(row("rep"))
		local server = named("Server Adjustment")
		assert(amount(server) == "+150%" and not server.swatch:IsVisible())
		press(row("rep"))
		press(row("run")) assert(amount(named("Server Adjustment")) == "+30%") hides("Tofu Worldview (everyone)")
		press(row("run"))
		press(row("xp"))
		assert(amount(named("Your Experience Rate, x5")) == "+400%" and amount(named("Challenge: Wayfarer")) == "-100%")
		press(row("xp"))
		press(row("shit"))
		assert(amount(line("shit/2")) == "+3% toward the cap", amount(line("shit/2")))
		hides("Debuffs on target")
		JournalCharDB.stats.raid = true t.fire("UNIT_AURA", "player") t.tick(2)
		press(line("shit/5"))
		shows("Spell 33193") shows("+3% assumed") shows("Spell 33602") shows("or this instead")
		JournalCharDB.stats.raid = false
		press(row("shit"))
	end)
end

local function run(text) local f = assert(load(text, "smoke")) f() end
local before = source:find("for line in io.lines(dir", 1, true)
source = source:sub(1, before - 1) .. 'for _, n in ipairs({ "PaperDollFrame", "CharacterModelFrame", "MagicResFrame5", "PlayerTitleFrame", "DropDownList1", "DropDownList1Button1", "DropDownList1Button2", "DropDownList1Button3", "DropDownList1Button4" }) do CreateFrame("Frame", n) end\nGEAR_SETUP()\n' .. source:sub(before)
-- What the game has for the gear and the menu. Four items: an enchanted epic head of level 264, an epic ring of 251, heirloom shoulders of 80 and a legendary two-hander of 277, both without an enchant.
local ITEMS = { { 4, 264, "INVTYPE_HEAD", 3817 }, { 4, 251, "INVTYPE_FINGER", 0 }, { 7, 80, "INVTYPE_SHOULDER", 0 }, { 5, 277, "INVTYPE_2HWEAPON", 0 } }
local WORN = { [1] = 1, [11] = 2, [3] = 3, [16] = 4 }
GEAR_EXPECT = 0 -- GearScoreLite's formula, written out
for _, part in ipairs({ { (264 - 91.45) / 0.65 * 1.8618, 1 }, { (251 - 91.45) / 0.65 * 0.5625 * 1.8618, 1 }, { (187.05 - 81.375) / 0.8125 * 0.75 * 1.8618, 0.985 }, { (277 - 91.45) / 0.65 * 2 * 1.8618 * 1.3, 0.96 } }) do GEAR_EXPECT = GEAR_EXPECT + math.floor(math.floor(part[1]) * part[2]) end
function GEAR_SETUP()
	local info = GetItemInfo
	GetItemInfo = function (link)
		local id = tonumber(tostring(link):match("|Hitem:(%d+)"))
		local it = id and ITEMS[id]
		if not it then return info(link) end
		return "Item " .. id, link, it[1], it[2], 80, "", "", 1, it[3], ""
	end
	GetInventoryItemLink = function (_, slot) local id = WORN[slot] return id and "|cffffffff|Hitem:" .. id .. ":" .. ITEMS[id][4] .. ":0:0:0:0:0:0:80|h[x]|h|r" or nil end
	UnitIsPlayer = function () return true end
	UnitIsUnit = function (a, b) return a == b end
	INSPECT, UIDROPDOWNMENU_BUTTON_HEIGHT, UIDROPDOWNMENU_BORDER_HEIGHT, UIDROPDOWNMENU_MENU_LEVEL = "Inspect", 16, 15, 1
	UnitPopupMenus = { PLAYER = { "SET_FOCUS", "WHISPER", "INSPECT", "CANCEL" }, OTHER = { "CANCEL" } }
	UnitPopup_ShowMenu = function () end
	UIDropDownMenu_Initialize = function () end
	UIDropDownMenu_StopCounting, UIDropDownMenu_StartCounting = function () end, function () end
	InspectUnit = function (unit) INSPECTED = unit end
	for i = 1, 4 do
		local b = _G["DropDownList1Button" .. i]
		function b:SetPoint(...) self.__at = { ... } end
		function b:GetPoint() return table.unpack(self.__at) end
	end
	local create = CreateFrame
	CreateFrame = function (kind, name, parent, ...)
		local f = create(kind, name, parent, ...)
		if parent == DropDownList1 then function f:SetPoint(p, _, _, _, y) if p == "TOPLEFT" then self.__top = y end end end
		return f
	end
end
local OLD = CHECK
function CHECK(t)
	OLD(t)
	local J, s = Journal, JournalCharDB.stats
	local function visible(kind, test) return t.find(function (f) return f.__kind == kind and f:IsVisible() and test(f) end) end
	local function written(what) return visible("FontString", function (f) return f.__text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") == what end) end
	t.step("an area ability in the spell slot, and more than 10 enemies", function ()
		s.spell = { id = 49909, mode = "D" }
		J.OpenSection("dungeons", true) t.tick(1) J.OpenTab("trygear") t.tick(1)
		assert(written("DPS, Spell 49909") and written("500") and written("900-1,100") and written("1,350-1,650"), "no spell in the table")
		local slider = assert(visible("Slider", function (f) return f.__name == "JournalStatsEnemiesspell" end), "no slider")
		slider.__scripts.OnValueChanged(slider, 20) t.tick(1)
		assert(written("5,000"), "20 enemies do not share the damage of 10") -- 500 a second on one: 10 full shares
		assert(written("450-550") and written("Enemies Hit: 20"), "a hit isn't split among 20")
		assert(slider.notch:IsVisible() and slider.mark:GetText() == "10" and slider:GetWidth() == 224, "no notch at 10")
	end)
	t.step("a melee ability in place of both hands, a shot moved to its own slot, and back", function ()
		s.weapon = { id = 49930, mode = "D" }
		J.OpenSection("dungeons", true) t.tick(1) J.OpenTab("trygear") t.tick(1)
		assert(written("DPS, Spell 49930") and not written("Main Hand"), "the ability isn't in the table")
		s.weapon = { id = 49052, mode = "D" }
		t.fire("SPELLS_CHANGED") t.tick(2)
		assert(s.ranged and s.ranged.id == 49052 and not s.weapon and written("DPS, Spell 49052") and written("Main Hand"), "the shot didn't move")
		local bow = visible("Button", function (f) return f.hand and f.hand.key == "rw" end)
		bow.__scripts.OnClick(bow, "LeftButton") t.tick(1)
		assert(not s.ranged and written("500-700"), "the bow doesn't bring white damage back")
	end)
	t.step("the picker: an ability that can't be worked out is gray", function ()
		local slot = visible("Button", function (f) return f.card == "spell" end)
		slot.__scripts.OnClick(slot, "LeftButton") t.tick(0.5)
		local note = assert(written("Can't be worked out"), "not marked")
		note.__parent.__scripts.OnClick(note.__parent)
		assert(s.spell.id == 49909, "it went into the slot")
		local heal = assert(written("Healing")).__parent
		heal.__scripts.OnClick(heal) t.tick(1)
		assert(s.spell.id == 48785 and s.spell.mode == "H" and written("HPS, Spell 48785"), "the healing spell didn't go in")
	end)
	t.step("the damage of many enemies", function ()
		local work = { direct = 1000, over = 200, sharesDirect = 1, sharesOver = 0, area = 1, most = 0, chain = 1, perSecond = 600 }
		local n, each, all, dps = J.StatsToEnemies(work, 20)
		assert(n == 20 and each == 700 and all == 14000 and dps == 7000, n .. " " .. each .. " " .. all .. " " .. dps)
		work.most = 2
		n, each, all = J.StatsToEnemies(work, 20)
		assert(n == 2 and each == 1200 and all == 2400)
		n, each, all = J.StatsToEnemies({ direct = 100, over = 0, sharesDirect = 0, sharesOver = 0, area = 0, most = 3, chain = 0.5, perSecond = 10 }, 3)
		assert(n == 3 and each == 100 and all == 175)
	end)
	t.step("no target, then one", function ()
		s.target = "T"
		J.OpenSection("dungeons", true) t.tick(1) J.OpenTab("trygear") t.tick(1)
		assert(written("Target a player or a creature you can see, or pick another target above."), "no word on the missing target")
		HAS_TARGET = true
		t.fire("PLAYER_TARGET_CHANGED") t.tick(1.5)
		assert(written("White DPS, Both Weapons"), "the target didn't load")
	end)
	t.step("GearScore: the addon's scores", function ()
		local score, level, known = J.GearScore("player")
		assert(score == GEAR_EXPECT and known, "GearScore " .. score .. ", not " .. GEAR_EXPECT)
		assert(math.abs(level - (264 + 251 + 80 + 277) / 4) < 0.01, "item level " .. level)
		local plain = J.GearScoreText("player"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
		assert(plain == "GS " .. J.Number(score) .. "   iLvl 218.0", plain)
	end)
	t.step("the menu has Inspect for an enemy, in its place", function ()
		local function top(b) return b.__at[5] end
		for i, value in ipairs({ "Foe", "SET_FOCUS", "WHISPER", "CANCEL" }) do
			local b = _G["DropDownList1Button" .. i]
			b.value = value
			b:SetPoint("TOPLEFT", DropDownList1, "TOPLEFT", 15, -(i - 1) * 16 - 15)
		end
		DropDownList1.numButtons = 4
		local function open(enemy, which)
			UnitCanAttack = function () return enemy end
			UnitPopup_ShowMenu({}, which or "PLAYER", "target")
			UIDropDownMenu_Initialize({})
		end
		local function line() return t.find(function (f) return f.unit == "target" and f.__parent == DropDownList1 and f:IsVisible() end) end
		open(false)
		assert(not line(), "a second Inspect for a friend")
		open(true)
		local l = assert(line(), "no Inspect for an enemy")
		assert(l.__top == -63 and top(DropDownList1Button4) == -79 and top(DropDownList1Button3) == -47, "Inspect isn't after Whisper")
		l.__scripts.OnClick(l)
		assert(INSPECTED == "target")
		open(true, "OTHER")
		assert(not line(), "Inspect stays on another menu")
	end)
	t.step("the character window's buttons", function ()
		assert(JournalStatsButton and JournalTitlesButton)
		JournalTitlesButton.__scripts.OnClick(JournalTitlesButton) t.tick(1)
		assert(J.view.section == "titles", "Titles opened " .. tostring(J.view.section))
		JournalStatsButton.__scripts.OnClick(JournalStatsButton) t.tick(1)
		assert(J.view.section == "stats")
	end)
	print(t.errors() == 0 and "stats test OK" or t.errors() .. " error(s)")
end
run(source)

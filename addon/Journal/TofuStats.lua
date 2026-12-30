-- Tofu Worldview fork: the Attributes tab, and the Stats and Titles buttons on the game's character window. Server prefix CST (src/JournalTofuStats.cpp).
--
-- The page lists every stat with its rating, what the rating is worth, everything else, and its cap: a bar for the one worth reaching, or a gray Max for what is only a limit, with every limit in the hover. What depends on an enemy is worked out against a raid boss. This file also has the cards of the Equipment page (TofuTryGear.lua): Damage, a table of what each weapon, an ability, and spells do to the target picked in it, Effective Health, and the stats the player pinned. The title bar's Filter picks the stats and the sections. The server works every number out; nothing is measured in a fight. GearScore and the average item level are TofuGearScore.lua's; inspecting enemies is TofuInspect.lua's.

local J = Journal

local ICONS = "Interface\\Icons\\"
local EMPTY_SLOT = "Interface\\PaperDoll\\UI-Backpack-EmptySlot"
local WHITE = "Interface\\Buttons\\WHITE8X8"
local GOLD, GRAY, GREEN, RED = "ffffd200", "ff9d9d9d", "ff40ff40", "ffff6060"
local TALENT_BLUE = "ff4e96f7" -- the color of a talent's link in chat
local SLOT = 36

local SCHOOLS = { "holy", "fire", "nature", "frost", "shadow", "arcane" }
local SCHOOL_NAME = { phys = "Physical", holy = "Holy", fire = "Fire", nature = "Nature", frost = "Frost", shadow = "Shadow", arcane = "Arcane" }
local TARGETS = {
	{ key = "S", text = "Same Level", tip = "A creature of your own level." },
	{ key = "D", text = "Dungeon Boss", tip = "A creature 2 levels above you, as heroic dungeon bosses are at level 80." },
	{ key = "R", text = "Raid Boss", tip = "A boss 3 levels above you, as raid bosses are at level 80." },
	{ key = "P", text = "Arena and PvP", tip = "A player of your own level, with the armor and resilience you type in." },
	{ key = "T", text = "My Target", tip = "What you have targeted, friend or enemy, with its real armor, resilience, avoidance, and buffs." },
}
local POWER = { [0] = "Mana", [1] = "Rage", [2] = "Focus", [3] = "Energy", [6] = "Runic Power" }

local function color(code, text) return "|c" .. code .. text .. "|r" end

-- A number with commas and at most n decimals, without trailing zeros.
local function num(value, n)
	value = tonumber(value) or 0
	local text = string.format("%." .. (n or 0) .. "f", value)
	if text:find("%.") then text = text:gsub("0+$", ""):gsub("%.$", "") end
	local sign, whole, rest = text:match("^(%-?)(%d+)(.*)$")
	whole = whole:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
	if whole == "0" and rest == "" then sign = "" end
	return sign .. whole .. rest
end
local function pct(value) return num(value, 2) .. "%" end
local function signed(value) return (value > 0 and "+" or "") .. pct(value) end

-----------------------------------------
-- the list of every stat
--
-- key: the server's. show(v) turns its numbers into the Total text; without one it is a number (kind "n"), a percent ("p"), or a percent that adds to or takes from what is normal ("s"). hidden: the game's own character window does not show it. always: listed without "Stats you don't have" even at its normal value. rating: the row has the rating columns.

local LIST = {}
local function group(name) table.insert(LIST, { group = name, rows = {} }) end
local function stat(key, name, kind, tip, opts)
	local r = opts or {}
	r.key, r.name, r.kind, r.tip = key, name, kind, tip
	table.insert(LIST[#LIST].rows, r)
end
local H = { hidden = true }
local function hidden(extra)
	local r = { hidden = true }
	for k, v in pairs(extra or {}) do r[k] = v end
	return r
end

group("Primary Stats")
stat("str", "Strength", "n", "Raises attack power for classes that fight in melee, and how much a shield blocks.")
stat("agi", "Agility", "n", "Raises crit and dodge chance and armor, and attack power for some classes.")
stat("sta", "Stamina", "n", "Raises health.")
stat("int", "Intellect", "n", "Raises mana and spell crit chance.")
stat("spi", "Spirit", "n", "Raises health and mana regeneration.")
for _, a in ipairs({ { "str", "Strength" }, { "agi", "Agility" }, { "sta", "Stamina" }, { "int", "Intellect" }, { "spi", "Spirit" } }) do
	stat(a[1] .. "Pct", a[2] .. " Bonus", "s", "Multiplies your " .. a[2]:lower() .. " after gear and buffs.", hidden())
end
stat("hp", "Health", "n", "How much damage you can take.")
stat("hpPct", "Health Bonus", "s", "Multiplies your health.", hidden())
stat("power", "Mana, Rage, or Energy", "n", "The most you can hold of what your abilities use.", { always = true, title = function (s) return POWER[s.powerType and s.powerType[1] or 0] end })

group("Melee")
stat("ap", "Attack Power", "n", "Adds damage to your weapon swings, and to many abilities.")
stat("apPct", "Attack Power Bonus", "s", "Multiplies your attack power.", hidden())
stat("mhDmg", "Main Hand Damage", "range", "What one swing does before the target's armor.")
stat("mhSpeed", "Main Hand Speed", "sec", "Seconds between swings, haste counted.")
stat("ohDmg", "Off Hand Damage", "range", "What one swing does before the target's armor, the off hand penalty counted.")
stat("ohSpeed", "Off Hand Speed", "sec", "Seconds between swings, haste counted.")
stat("ohPenalty", "Off Hand Penalty", "s", "What your off hand's damage loses. Talents make it smaller.", hidden())
stat("mhit", "Melee Hit", "p", "Takes away from your chance to miss. Includes hit from talents and buffs.", { rating = true })
stat("mcrit", "Melee Crit", "p", "Your chance for double damage, before the target's defense.", { rating = true })
stat("mhaste", "Melee Haste", "p", "How much faster you swing.", { rating = true })
stat("expMh", "Expertise, Main Hand", "n", "Each point takes 0.25% off the target's chance to dodge and to parry.", { rating = true, points = true })
stat("expOh", "Expertise, Off Hand", "n", "Each point takes 0.25% off the target's chance to dodge and to parry.", { rating = true, points = true })
stat("arp", "Armor Penetration", "p", "How much of the target's armor you ignore, up to a limit set by its level.", { rating = true })
stat("critDmg", "Critical Strike Damage", "s", "On top of the double damage of a normal crit.", hidden())
stat("done_phys", "Physical Damage Done", "s", "Multiplies your physical damage.", hidden())
stat("mhSkill", "Weapon Skill, Main Hand", "n", "Below 5 times your level you miss and glance more.", hidden())
stat("ohSkill", "Weapon Skill, Off Hand", "n", "Below 5 times your level you miss and glance more.", hidden())
stat("enemyDodge", "Enemy Dodge", "s", "Changes the target's chance to dodge you.", hidden())
stat("rage", "Rage from Damage Dealt", "s", "How much more rage your swings give.", hidden())

group("Ranged")
stat("rap", "Ranged Attack Power", "n", "Adds damage to your shots, and to many abilities.")
stat("rapPct", "Ranged Attack Power Bonus", "s", "Multiplies your ranged attack power.", hidden())
stat("rwDmg", "Ranged Damage", "range", "What one shot does before the target's armor.")
stat("rwSpeed", "Ranged Speed", "sec", "Seconds between shots, haste counted.")
stat("rhit", "Ranged Hit", "p", "Takes away from your chance to miss with ranged attacks.", { rating = true })
stat("rcrit", "Ranged Crit", "p", "Your chance for double damage with ranged attacks, before the target's defense.", { rating = true })
stat("rhaste", "Ranged Haste", "p", "How much faster you shoot.", { rating = true })
stat("ammo", "Ammunition Damage", "n", "Damage per second your arrows or bullets add.", hidden({ decimals = 1 }))
stat("rwSkill", "Weapon Skill, Ranged", "n", "Below 5 times your level you miss more.", hidden())

group("Spells and Healing")
for _, s in ipairs(SCHOOLS) do stat("sp_" .. s, "Spell Power, " .. SCHOOL_NAME[s], "n", "Added to your " .. s .. " spells, each by its own share.") end
stat("heal", "Healing Power", "n", "Added to your healing spells, each by its own share.")
stat("shit", "Spell Hit", "p", "Takes away from your chance to miss with spells. The same rating is worth more here than for melee.", { rating = true })
for _, s in ipairs(SCHOOLS) do stat("scrit_" .. s, "Spell Crit, " .. SCHOOL_NAME[s], "p", "Your chance for a critical " .. s .. " spell.", { rating = true }) end
stat("shaste", "Spell Haste", "p", "How much faster you cast.", { rating = true })
stat("spen", "Spell Penetration", "n", "Takes away from the target's magic resistances.")
stat("critDmgSpell", "Critical Spell Damage", "s", "On top of the 1.5 times damage of a normal spell crit.", hidden())
stat("critHeal", "Critical Healing", "s", "On top of the 1.5 times healing of a normal crit.", hidden())
stat("healPct", "Healing Done", "s", "Multiplies your healing.", hidden())
for _, s in ipairs(SCHOOLS) do stat("done_" .. s, SCHOOL_NAME[s] .. " Damage Done", "s", "Multiplies your " .. s .. " damage.", hidden()) end
stat("costPct", "Ability Cost", "s", "Changes what your abilities cost.", hidden())

group("Against Certain Enemies")
stat("dmgVs", "Damage", "s", "Only against some kinds of creatures. The hover lists where it comes from.", hidden())
stat("dmgVsFlat", "Weapon Damage", "n", "Only against some kinds of creatures.", hidden())
stat("apVs", "Attack Power", "n", "Only against some kinds of creatures.", hidden())
stat("rapVs", "Ranged Attack Power", "n", "Only against some kinds of creatures.", hidden())
stat("spVs", "Spell Power", "n", "Only against some kinds of creatures.", hidden())
stat("critVs", "Critical Damage", "s", "Only against some kinds of creatures.", hidden())

group("Avoiding Attacks")
stat("missMelee", "Enemy Melee Miss Chance", "s", "Added to the 5% every enemy has to miss you. This is not dodge: the attack never reaches you. Defense and some talents and racials give it, such as Frigid Dreadplate and Quickness.", hidden())
stat("missRanged", "Enemy Ranged Miss Chance", "s", "Added to the 5% every enemy has to miss you with ranged attacks.", hidden())
stat("missSpell", "Enemy Spell Miss Chance", "s", "Added to the chance of enemy spells to miss you.", hidden())
stat("dodge", "Dodge", "p", "Your chance to dodge a melee attack. The more you have, the less each point adds; that is counted.", { rating = true })
stat("parry", "Parry", "p", "Your chance to parry a melee attack from the front. The more you have, the less each point adds; that is counted.", { rating = true })
stat("block", "Block", "p", "Your chance to block an attack from the front. Needs a shield.", { rating = true })
stat("blockValue", "Block Value", "n", "Damage a block stops.")
stat("blockPct", "Block Value Bonus", "s", "Multiplies your block value.", hidden())
stat("blockCrit", "Critical Block", "p", "Your chance to block twice as much.", hidden())
stat("defense", "Defense", "n", "Each point above 5 times your level adds 0.04% to miss, dodge, parry, and block, and takes 0.04% off enemy crits.", { rating = true, points = true })
stat("reflect", "Spell Reflect", "p", "Your chance to send a spell back.", hidden())
stat("deflect", "Spell Deflect", "p", "Your chance to deflect a spell from the front.", hidden())

group("Taking Damage")
stat("armor", "Armor", "n", "Stops a part of physical damage. How much depends on the attacker's level.")
stat("resilience", "Resilience", "n", "Takes a part off everything other players and their pets do to you.")
stat("resilCritCut", "Crit Damage from Players", "less", "What resilience takes off the damage of a player's crit, before the cut above.", hidden())
stat("critTakenMelee", "Enemy Melee Crit Chance", "s", "Changes the chance of melee attacks to crit you, defense not counted.", hidden())
stat("critTakenRanged", "Enemy Ranged Crit Chance", "s", "Changes the chance of ranged attacks to crit you, defense not counted.", hidden())
stat("critTakenSpell", "Enemy Spell Crit Chance", "s", "Changes the chance of spells to crit you.", hidden())
for _, s in ipairs({ "phys", "holy", "fire", "nature", "frost", "shadow", "arcane" }) do stat("taken_" .. s, SCHOOL_NAME[s] .. " Damage Taken", "s", "Multiplies the " .. SCHOOL_NAME[s]:lower() .. " damage you take.", hidden()) end
for _, s in ipairs({ "phys", "holy", "fire", "nature", "frost", "shadow", "arcane" }) do stat("takenFlat_" .. s, SCHOOL_NAME[s] .. " Damage Taken, Each Hit", "n", "Added to every " .. SCHOOL_NAME[s]:lower() .. " hit you take.", hidden()) end
stat("takenMelee", "Melee Damage Taken", "s", "Multiplies the melee damage you take.", hidden())
stat("takenRanged", "Ranged Damage Taken", "s", "Multiplies the ranged damage you take.", hidden())
stat("takenMeleeFlat", "Melee Damage Taken, Each Hit", "n", "Added to every melee hit you take.", hidden())
stat("takenRangedFlat", "Ranged Damage Taken, Each Hit", "n", "Added to every ranged hit you take.", hidden())
stat("takenBleed", "Bleed Damage Taken", "s", "Multiplies the damage bleeds do to you.", hidden())
stat("aoeAvoid", "Area Damage Taken", "s", "Multiplies the damage you take from area attacks.", hidden())
for _, s in ipairs(SCHOOLS) do stat("res_" .. s, "Resistance, " .. SCHOOL_NAME[s], "n", "Stops a part of " .. s .. " damage. How much depends on the caster's level.") end
stat("absorb", "Absorb Shields", "n", "Damage your shields still take in.", hidden())
stat("thorns", "Damage to Attackers", "n", "What each melee attacker takes when it hits you.", hidden())
stat("healTaken", "Healing Received", "s", "Multiplies the healing you get.", hidden())

group("Regeneration")
stat("hpRegen", "Health, Out of Combat", "n", "The health you get back while standing. Sitting gives a third more from spirit.", hidden({ decimals = 1, unit = " HP5" }))
stat("hpRegenCombat", "Health, In Combat", "n", "The health you get back in a fight.", hidden({ decimals = 1, unit = " HP5" }))
stat("regenCombat", "Health Kept in Combat", "p", "How much of your health regeneration from spirit goes on in combat.", hidden())
stat("mana5", "Mana, Not Casting", "n", "The mana you get back once you have not cast for 5 seconds.", { unit = " MP5" })
stat("mana5c", "Mana, While Casting", "n", "The mana you get back within 5 seconds of a cast.", { unit = " MP5" })
stat("regenCast", "Mana Kept While Casting", "p", "How much of your mana regeneration from spirit goes on while you cast.", hidden())
stat("energy", "Energy", "n", "Energy per second.", hidden({ decimals = 1, unit = " per sec" }))

group("Movement")
stat("run", "Ground Speed", "speed", "Your speed on foot, or on your mount while you ride. 100% is the game's original running speed.", hidden({ always = true }))
stat("fly", "Flying Speed", "speed", "Your speed in the air. 100% is the game's original running speed.", hidden({ always = true }))
stat("swim", "Swimming Speed", "speed", "100% is the game's original swimming speed.", hidden({ always = true }))
stat("slow", "Strongest Slow", "s", "The strongest slow on you now.", hidden())
stat("minSpeed", "Slowest You Can Get", "p", "Slows cannot take you below this.", hidden())
stat("safeFall", "Safe Fall", "n", "Yards you can fall further without being hurt.", hidden({ unit = " yd" }))

group("Resisting Effects")
for _, r in ipairs({ { "Stun", "stuns" }, { "Fear", "fears" }, { "Charm", "charms" }, { "Poly", "polymorphs" }, { "Root", "roots" }, { "Snare", "slows" }, { "Silence", "silences" }, { "Interrupt", "interrupts" }, { "Disarm", "disarms" }, { "Bleed", "bleeds" }, { "Magic", "magic effects" }, { "Curse", "curses" }, { "Disease", "diseases" }, { "Poison", "poisons" } }) do
	stat("res" .. r[1], "Resist " .. r[2]:gsub("^%l", string.upper):gsub(" %l", string.upper), "p", "Your chance to resist " .. r[2] .. " outright.", hidden())
end
for _, r in ipairs({ { "Stun", "Stun" }, { "Fear", "Fear" }, { "Root", "Root" }, { "Snare", "Slow" }, { "Silence", "Silence" }, { "Interrupt", "Interrupt" }, { "Disarm", "Disarm" }, { "Magic", "Magic Effect" }, { "Curse", "Curse" }, { "Disease", "Disease" }, { "Poison", "Poison" } }) do
	stat("dur" .. r[1], r[2] .. " Duration", "s", "How much longer or shorter these last on you.", hidden())
end
stat("dispel", "Dispel Resistance", "p", "The chance of your effects to resist being dispelled.", hidden())

group("Threat and Stealth")
for _, s in ipairs({ "phys", "holy", "fire", "nature", "frost", "shadow", "arcane" }) do stat("threat_" .. s, "Threat, " .. SCHOOL_NAME[s], "s", "Multiplies the threat of your " .. SCHOOL_NAME[s]:lower() .. " damage.", hidden()) end
stat("threatCrit", "Threat of Crits", "s", "Multiplies the threat of your critical hits.", hidden())
stat("stealth", "Stealth", "n", "Makes you harder to notice while you sneak.", hidden())
stat("stealthDet", "Stealth Detection", "n", "Helps you notice others who sneak.", hidden())
stat("invisDet", "Invisibility Detection", "n", "Helps you see the invisible.", hidden())
stat("notice", "Notice Distance", "n", "Changes how far away creatures notice you.", hidden({ unit = " yd" }))

group("Appearance and Rewards")
stat("size", "Character Size", "p", "The size of your model, with every buff that grows or shrinks it.", hidden({ always = true }))
stat("reach", "Reach", "n", "How far your body reaches in melee, in yards. It grows with your size.", hidden({ always = true, decimals = 2, unit = " yd" }))
stat("water", "Water Breathing", "yes", "Whether you can breathe under water.", hidden())
stat("breath", "Breath under Water", "s", "How much longer you can hold your breath.", hidden())
stat("petDmg", "Pet Damage", "s", "Multiplies your pet's damage.", hidden())
stat("xp", "Experience from Kills", "s", "Against what the original game gives, rested experience not counted.", hidden())
stat("xpQuest", "Experience from Quests", "s", "Against what the original game gives.", hidden())
stat("xpExplore", "Experience from Exploration", "s", "Against what the original game gives.", hidden())
stat("rep", "Reputation Gained", "s", "Against what the original game gives.", hidden())
stat("honor", "Honor Gained", "s", "Against what the original game gives.", hidden())
stat("arena", "Arena Points Gained", "s", "Against what the original game gives.", hidden())

local SHOW = {
	n = function (r, v) return num(v[1], r.decimals or (r.points and 1 or 0)) .. (r.unit or "") end,
	p = function (_, v) return pct(v[1]) end,
	s = function (_, v) return signed(v[1]) end,
	less = function (_, v) return v[1] > 0 and "-" .. pct(v[1]) or "0%" end,
	range = function (_, v) return (v[2] or 0) > 0 and num(v[1]) .. "-" .. num(v[2]) or "None" end,
	sec = function (_, v) return v[1] > 0 and num(v[1], 2) .. " sec" or "None" end,
	speed = function (_, v) return num(v[2]) .. "% (" .. num(v[1], 1) .. " yd/sec)" end,
	yes = function (_, v) return v[1] ~= 0 and "Yes" or "No" end,
}

-- Whether a stat goes in Only What I Have.
local function has(r, v)
	if r.always then return true end
	if r.kind == "range" then return (v[2] or 0) > 0 end
	return math.abs(v[1] or 0) >= 0.005
end
J.StatsList, J.StatsHas = LIST, has -- tools/stats_test.lua

-----------------------------------------
-- state and requests

-- target: the figures against the target of the cards (the Equipment page). caps: those against a raid boss, which the caps and the percents of the list and the pins rest on, whatever the cards are set to.
-- sources: by stat, for the hovers, asked again after every change. opened: the stats whose sources stand under their row. listed: what stands there now, kept until the new answer is in. unfolded: the groups and pieces of gear that are open in them, as "<stat>/<group>[/<slot>]".
local state = { stats = nil, target = nil, caps = nil, abilities = nil, work = {}, sources = {}, opened = {}, listed = {}, unfolded = {} }
-- What draws from this state: the Attributes page and the cards of the Equipment page. Each has a frame and a draw().
local pages = {}
local function renderAll()
	for _, page in ipairs(pages) do if page.frame:IsVisible() then page.draw() end end
end

-- The player's choices, kept per character.
local function saved()
	JournalCharDB.stats = JournalCharDB.stats or {}
	local s = JournalCharDB.stats
	s.target = s.target or "R"
	if s.behind == nil then s.behind = true end
	s.armor = s.armor or 5000
	s.resilience = s.resilience or 500
	s.pins = s.pins or {} -- the stats ticked in the list, by key
	s.closed = s.closed or {} -- the sections folded in the list
	if s.raid == nil then s.raid = false end -- caps with the raid buffs the character is missing
	s.every, s.hands = nil, nil -- from older versions of the page
	return s
end

-- The server learns that a stat is pinned, for an achievement; once a session is enough.
local pinTold = false
local function tellPin()
	if pinTold or not J.serverReady or next(saved().pins) == nil then return end
	pinTold = true
	J.Request("CSTP")
end

local function targetFields()
	local s = saved()
	return s.target, s.behind and "1" or "0", tostring(s.armor), tostring(s.resilience)
end

-- Rows of numbers by their first value.
local function byKey(rows)
	local out = {}
	for _, r in ipairs(rows) do
		local values = {}
		for i = 2, #r do values[i - 1] = tonumber(r[i]) or 0 end
		out[tostring(r[1])] = values
	end
	return out
end

-- An answer counts only when nothing newer was asked for under the same name.
local asked = {}
local function ask(name, cmd, fields, done)
	asked[name] = (asked[name] or 0) + 1
	local mine = asked[name]
	J.Request(cmd, fields, function (result, err)
		if asked[name] ~= mine then return end
		done(result, err)
		renderAll()
	end)
end

-- Asks where a stat comes from, once until the stats change. done() when the answer is new.
local function loadSources(key, done)
	local sources = state.sources
	if sources[key] ~= nil then return end
	sources[key] = false
	J.Request("CSTH", { key }, function (result)
		if not result then sources[key] = nil return end
		sources[key] = result.rows
		if state.sources == sources then done() end
	end)
end

-- The sources of the opened stats, one after the other so that the server isn't asked for all at once.
local function loadOpened()
	for key in pairs(state.opened) do
		if state.sources[key] == nil then
			loadSources(key, function ()
				state.listed[key] = state.sources[key]
				renderAll()
				loadOpened()
			end)
			return
		elseif state.sources[key] then
			state.listed[key] = state.sources[key]
		end
	end
end

local function loadStats()
	ask("stats", "CSTS", nil, function (result, err)
		state.sources = {}
		J.After(0, loadOpened)
		state.stats, state.failed = result and byKey(result.rows) or nil, err
	end)
end

local function loadTarget()
	local t, behind, armor, resilience = targetFields()
	local s = saved()
	local spell = s.spell and s.spell.mode == "D" and tostring(s.spell.id) or "0" -- its own talents count for the spell hit cap
	local same = t == "R" and s.behind
	if not same then
		ask("caps", "CSTD", { "R", "1", armor, resilience, spell }, function (result) state.caps = result and byKey(result.rows) or nil end)
	end
	ask("target", "CSTD", { t, behind, armor, resilience, spell }, function (result, err)
		state.target = result and byKey(result.rows) or nil
		state.noTarget = err == "none"
		if same then
			asked.caps = (asked.caps or 0) + 1
			state.caps = state.target
		end
	end)
end

local function loadAbility(card)
	local pick = saved()[card]
	if not pick then
		asked[card] = (asked[card] or 0) + 1
		state.work[card] = nil
		return
	end
	local t, behind, armor, resilience = targetFields()
	ask(card, "CSTB", { tostring(pick.id), pick.mode, t, behind, armor, resilience }, function (result, err)
		if err == "unknown" then -- not known any more: a respec or a higher rank
			saved()[card] = nil
			if card == "spell" then loadTarget() end
		end
		local work = result and byKey(result.rows) or nil
		if work then for k, v in pairs(work) do work[k] = v[1] end end
		state.work[card] = work
	end)
end

local SLOT_OF = { W = "weapon", R = "ranged", S = "spell" } -- the server's letter for where an ability goes
local function loadAbilities()
	ask("abilities", "CSTL", nil, function (result)
		if not result then return end
		state.abilities = { weapon = {}, ranged = {}, spell = {} }
		for _, r in ipairs(result.rows) do
			local name, rank, icon = GetSpellInfo(r[1])
			if name then
				table.insert(state.abilities[SLOT_OF[r[2]] or "spell"], { id = r[1], mode = r[3], name = name, rank = rank or "", icon = icon })
			end
		end
		-- A shot picked while melee and ranged abilities shared a slot goes to its own.
		local s = saved()
		for _, a in ipairs(s.weapon and state.abilities.ranged or {}) do
			if a.id == s.weapon.id then
				s.ranged, s.weapon = s.ranged or s.weapon, nil
				loadAbility("weapon")
				loadAbility("ranged")
				break
			end
		end
		for _, list in pairs(state.abilities) do
			table.sort(list, function (a, b)
				if a.mode ~= b.mode then return a.mode < b.mode end -- damage, healing, and what can't be worked out
				if a.name ~= b.name then return a.name < b.name end
				return a.id < b.id
			end)
		end
		J.Fire("STATS_ABILITIES")
	end)
end

local function loadAll()
	if not J.serverReady then return end
	loadStats()
	loadTarget()
	for _, slot in pairs(SLOT_OF) do loadAbility(slot) end
	if not state.abilities then loadAbilities() end
end

-----------------------------------------
-- what one ability comes to

-- What an ability does to n enemies: each one's average, and all of them together. The core splits the damage of an area ability that hits more than 10; a chain's next target takes a part of the one before.
local function toEnemies(work, n)
	if work.most > 0 then n = math.min(n, work.most) end
	n = math.max(1, n)
	local share = n > 10 and 10 / n or 1
	local direct = work.direct * (work.sharesDirect == 1 and share or 1)
	local over = work.over * (work.sharesOver == 1 and share or 1)
	local count = n
	if work.area ~= 1 and work.chain ~= 1 then
		count = 0
		for i = 0, n - 1 do count = count + work.chain ^ i end
	end
	local base = work.direct + work.over
	local each = direct + over
	return n, each, each * count, base > 0 and work.perSecond * each * count / base or 0
end
J.StatsToEnemies = toEnemies -- tools/stats_test.lua

local NOTES = {
	{ 0x01, "Worked out with 5 combo points." },
	{ 0x04, "Worked out with 30 rage." },
	{ 0x40, "Worked out with 5 doses of Deadly Poison on the target." },
	{ 0x20, "Does more when your diseases are on the target. They count for My Target." },
	{ 0x08, "Takes the place of your next white swing." },
	{ 0x02, "The game gives this ability special rules. Some may be missing here." },
}

-----------------------------------------
-- small pieces of the page

local function text(parent, font, justify)
	local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
	fs:SetJustifyH(justify or "LEFT")
	return fs
end

-- A card: a border, a title, and lines that are made once and used again. Everything is on the card itself, so nothing is drawn behind it.
local function createCard(parent, title)
	local card = CreateFrame("Frame", nil, parent)
	card:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
	card:SetBackdropBorderColor(0.75, 0.62, 0.35, 1)
	card.title = text(card, "GameFontNormal")
	card.title:SetPoint("TOPLEFT", card, "TOPLEFT", 12, -10)
	card.title:SetText(title or "")
	card.lines = J.CreatePool(function ()
		local l = CreateFrame("Frame", nil, card)
		l:SetHeight(16)
		l:EnableMouse(true)
		l.left = text(l)
		l.left:SetPoint("LEFT", l, "LEFT", 0, 0)
		l.right = text(l, nil, "RIGHT")
		l.right:SetPoint("RIGHT", l, "RIGHT", 0, 0)
		return l
	end)
	function card:Begin(y)
		self.lines:Reset()
		self.y = y or 28
	end
	function card:Line(left, right, tip)
		local l = self.lines:Get()
		l:ClearAllPoints()
		l:SetPoint("TOPLEFT", self, "TOPLEFT", 12, -self.y)
		l:SetPoint("RIGHT", self, "RIGHT", -12, 0)
		l.left:SetText(left)
		l.right:SetText(right or "")
		if tip then J.SetTooltip(l, tip) else l:SetScript("OnEnter", nil) l:SetScript("OnLeave", nil) end
		self.y = self.y + 16
		return l
	end
	function card:Finish()
		self:SetHeight(self.y + 10)
		return self.y + 10
	end
	return card
end

-- Where a stat comes from, in the order of the list and of a cap's bar. id: the server's enum Group.
local function spellIcon(id) return function () return (select(3, GetSpellInfo(id))) end end
local FROM = {
	{ id = 1, name = "Gear", rgb = { 0.9, 0.7, 0.1 }, icon = ICONS .. "INV_Chest_Plate16", tip = "What you wear, with its gems and enchants." },
	{ id = 2, name = "Talents and racials", rgb = { 0.3, 0.55, 0.9 }, icon = ICONS .. "Ability_Marksmanship", tip = "Your talents, your race, and what your class always has." },
	{ id = 3, name = "Buffs on you", rgb = { 0.18, 0.71, 0.6 }, icon = spellIcon(1243), tip = "Everything helpful on you now that runs out or can be taken off." },
	{ id = 4, name = "Debuffs on you", rgb = { 0.85, 0.3, 0.25 }, icon = spellIcon(702), tip = "Everything harmful on you now." },
	{ id = 5, name = "Debuffs on target", rgb = { 0.65, 0.45, 0.95 }, icon = spellIcon(1130), tip = "What is on your target and helps you." },
	{ id = 6, name = "Base and attributes", rgb = { 0.55, 0.55, 0.55 }, icon = ICONS .. "INV_Misc_Book_09", tip = "What your class and level start with, and what your attributes add. For dodge and parry, also what is lost because each point adds less than the one before." },
}
local function groupIcon(g) return type(g.icon) == "function" and g.icon() or g.icon end
local FROM_BY_ID = {}
for _, g in ipairs(FROM) do FROM_BY_ID[g.id] = g end
-- Not in a cap's bar: 7 a rate of the server's config, 8 the character's own rate, its challenges, and what stops all of its experience.
local SERVER_ICON, OWN_ICON = ICONS .. "INV_Misc_Gear_01", ICONS .. "INV_Misc_PocketWatch_01"
local SERVER_CHANGES = { run = "all movement speed", swim = "all movement speed", fly = "all movement speed", xp = "experience from kills", xpQuest = "experience from quests", xpExplore = "experience from exploration", rep = "reputation gained", honor = "honor gained", arena = "arena points", hpRegen = "health regeneration", mana5 = "mana regeneration", mana5c = "mana regeneration", energy = "energy regeneration" }
local function serverTip(key, up) return up and "A server-wide buff to " .. (SERVER_CHANGES[key] or "this stat") .. "." or "A server-wide reduction of " .. (SERVER_CHANGES[key] or "this stat") .. "." end

-- A cap's bar: a part for each group that fills it. Only the colored part itself answers the mouse. showParts(part) opens what it is made of; click is the row's own.
local BAR_HEIGHT = 7
local showParts
local function createBar(parent, click)
	local bar = CreateFrame("Frame", nil, parent)
	bar:SetHeight(BAR_HEIGHT)
	local bg = bar:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints(bar)
	bg:SetTexture(0.15, 0.15, 0.15, 1)
	bar.parts = {}
	for i, group in ipairs(FROM) do
		local b = CreateFrame("Button", nil, bar)
		b.part, b.bar = group.id, bar
		b.fill = b:CreateTexture(nil, "ARTWORK")
		b.fill:SetTexture(group.rgb[1], group.rgb[2], group.rgb[3], 1)
		b.fill:SetAllPoints(b)
		b:SetHeight(BAR_HEIGHT)
		b:RegisterForClicks(click)
		b:SetScript("OnEnter", function (self)
			parent:LockHighlight()
			showParts(self)
		end)
		b:SetScript("OnLeave", function () parent:UnlockHighlight() end)
		b:SetScript("OnClick", function (_, button) parent:GetScript("OnClick")(parent, button) end)
		bar.parts[i] = b
	end
	return bar
end

-- An action bar slot.
local function createSlot(parent)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(SLOT, SLOT)
	b.icon = b:CreateTexture(nil, "BORDER")
	b.icon:SetAllPoints(b)
	local ring = b:CreateTexture(nil, "ARTWORK")
	ring:SetTexture("Interface\\Buttons\\UI-Quickslot2")
	ring:SetSize(SLOT * 64 / 37, SLOT * 64 / 37)
	ring:SetPoint("CENTER", b, "CENTER", 0, -1)
	b.on = b:CreateTexture(nil, "OVERLAY")
	b.on:SetTexture("Interface\\Buttons\\CheckButtonHilight")
	b.on:SetBlendMode("ADD")
	b.on:SetAllPoints(b)
	b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	return b
end

-----------------------------------------
-- the picker: the abilities that can go in a slot

local picker
local function showPicker(owner, card)
	if picker and picker:IsShown() and picker.owner == owner then
		picker:Hide()
		return
	end
	if not picker then
		picker = CreateFrame("Frame", "JournalStatsPicker", UIParent)
		picker:SetFrameStrata("DIALOG")
		picker:SetSize(270, 330)
		picker:SetClampedToScreen(true)
		picker:EnableMouse(true)
		picker:SetBackdrop({ bgFile = WHITE, edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
		picker:SetBackdropColor(0.04, 0.04, 0.04, 0.98)
		picker:SetBackdropBorderColor(0.75, 0.62, 0.35, 1)
		picker.empty = text(picker, "GameFontDisable", "CENTER")
		picker.empty:SetPoint("CENTER", picker, "CENTER", 0, 0)
		picker.empty:SetWidth(220)
		picker.area = J.CreateScrollArea(picker)
		picker.area:SetPoint("TOPLEFT", picker, "TOPLEFT", 8, -8)
		picker.area:SetPoint("BOTTOMRIGHT", picker, "BOTTOMRIGHT", -28, 8)
		picker.rows = J.CreatePool(function ()
			local b = CreateFrame("Button", nil, picker.area.content)
			b:SetSize(230, 22)
			b.icon = b:CreateTexture(nil, "ARTWORK")
			b.icon:SetSize(18, 18)
			b.icon:SetPoint("LEFT", b, "LEFT", 2, 0)
			b.name = text(b, "GameFontHighlightSmall")
			b.name:SetPoint("LEFT", b.icon, "RIGHT", 6, 0)
			b.kind = text(b, "GameFontDisableSmall", "RIGHT")
			b.kind:SetPoint("RIGHT", b, "RIGHT", -4, 0)
			b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
			return b
		end)
		table.insert(UISpecialFrames, "JournalStatsPicker")
	end
	picker.owner = owner
	picker:ClearAllPoints()
	picker:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, -4)
	picker:Show()
	picker.rows:Reset()
	local list = state.abilities and state.abilities[card] or {}
	for i, a in ipairs(list) do
		local b = picker.rows:Get()
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", picker.area.content, "TOPLEFT", 0, -(i - 1) * 22)
		b.icon:SetTexture(a.icon)
		b.name:SetText(a.mode == "U" and color(GRAY, a.name) or a.name)
		b.icon:SetDesaturated(a.mode == "U")
		b.kind:SetText(a.mode == "H" and "Healing" or a.mode == "U" and "Can't be worked out" or "")
		b:SetScript("OnClick", function ()
			if a.mode == "U" then return end
			PlaySound("igMainMenuOptionCheckBoxOn")
			saved()[card] = { id = a.id, mode = a.mode }
			state.work[card], state.enemies = nil, state.enemies or {}
			state.enemies[card] = 1
			picker:Hide()
			loadAbility(card)
			if card == "spell" then loadTarget() end
			renderAll()
		end)
		b:SetScript("OnEnter", function (self)
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetHyperlink("spell:" .. a.id)
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", function () GameTooltip:Hide() end)
	end
	picker.area:SetContentHeight(#list * 22 + 4)
	picker.area:ScrollToTop()
	picker.empty:SetText(#list > 0 and "" or (state.abilities and "You know no ability that fits here." or "Loading..."))
end

-- A spell dragged from the spellbook onto a slot. True when the cursor held one.
local function dropSpell(card)
	local kind, slot, book = GetCursorInfo()
	if kind ~= "spell" then return false end
	ClearCursor()
	local link = GetSpellLink(slot, book)
	local id = link and tonumber(link:match("spell:(%d+)"))
	local name = id and GetSpellInfo(id)
	for _, a in ipairs(state.abilities and state.abilities[card] or {}) do
		if a.mode ~= "U" and (a.id == id or a.name == name) then
			saved()[card] = { id = a.id, mode = a.mode }
			state.enemies = state.enemies or {}
			state.enemies[card] = 1
			loadAbility(card)
			renderAll()
			return true
		end
	end
	J.Print((name or "That") .. " can't go there: " .. (card == "weapon" and "this slot takes attacks made with a melee weapon." or card == "ranged" and "this slot takes attacks made with a ranged weapon." or "this slot takes spells that do damage or heal."))
	return true
end

-----------------------------------------
-- the cards of the Equipment page: Damage, a table with a column for each weapon and one for spells, and Effective Health

local HANDS = { { key = "mh", slot = 16, name = "Main Hand" }, { key = "oh", slot = 17, name = "Off Hand" }, { key = "rw", slot = 18, name = "Ranged" } }
local ON_PAPER = "On paper: what you would do each second if every swing landed, none were crits, and the target had no armor."

-- The table's rows. A row without always stands only while a column has something in it.
local ROWS = {
	{ key = "dps", name = "DPS", always = true, tip = "Damage per second against the target picked above. Misses, glancing blows, crits, and armor or resistance counted." },
	{ key = "hit", name = "Normal Hit", always = true, tip = "The least and the most one hit does when it lands and is no crit, after the target's armor or resistance." },
	{ key = "glance", name = "Glancing Hit", tip = "A white swing against a creature of your level or higher can glance and do less. Nothing prevents it." },
	{ key = "crit", name = "Critical Hit", always = true, tip = "The least and the most a crit does, after the target's armor or resistance." },
	{ key = "critAvg", name = "Average Crit", always = true, tip = "What a crit does on average." },
	{ key = "over", name = "Over Time", tip = "What the over time part does on average, and how long it runs." },
	{ key = "use", name = "Average per Use", tip = "What one use does to one target on average, over time part included. Misses and crits counted." },
	{ key = "all", name = "All Together", tip = "The same for every target hit." },
	{ key = "times", name = "Crit Damage", always = true, tip = "How many times a normal hit a crit does, your bonuses counted." },
	{ key = "chance", name = "Crit Chance", always = true, tip = "Against this target. For spells in general, the best of your schools." },
	{ key = "miss", name = "Miss", always = true, tip = "White swings with two weapons miss more often. For an ability, dodges and parries are counted in it too." },
	{ key = "avoid", name = "Dodge, Parry", tip = "The target's chance to dodge and to parry. Expertise takes away from both, and nothing parries from behind." },
	{ key = "block", name = "Block", tip = "The target's chance to block a part of the damage. Only from the front." },
	{ key = "stopped", name = "Stopped", always = true, tip = "What armor takes off your weapons, and resistance off your spells." },
	{ key = "through", name = "Gets Through", always = true, tip = "What reaches the target, out of what you do on paper. Above 100% your crits make up for more than misses and armor or resistance take away." },
	{ key = "speed", name = "Speed", always = true, tip = "Seconds between two swings or shots, haste counted. For an ability, how often it can be used: its cast time, the global cooldown, or its cooldown, whichever is longest." },
}

local function range(least, most)
	if not most or most <= 0 then return nil end
	local a, b = num(least), num(most)
	return a == b and a or a .. "-" .. b
end
local function times(value) return value and num(value, 2) .. "x" or nil end

-- A column's texts by row: a white swing, spells in general, or an ability with n enemies hit.
local function swingCells(row, land)
	land = land or {}
	return {
		dps = num(row[11]), hit = range(land[1], land[2]), glance = range(land[3], land[4]), crit = range(land[5], land[6]), critAvg = land[7] and num(land[7]), times = times(land[8]),
		chance = pct(row[6]), miss = pct(row[1]), avoid = row[2] + row[3] > 0 and pct(row[2] + row[3]) or nil, block = row[4] > 0 and pct(row[4]) or nil, stopped = pct(row[12]),
		through = row[10] > 0 and num(row[11] / row[10] * 100, 1) .. "%" or nil, speed = num(row[9], 2) .. " sec",
	}
end
local function spellCells(r)
	return { times = times(r[5]), chance = pct(r[2]), miss = pct(r[1]), stopped = pct(r[3]), through = num(r[4], 1) .. "%" }
end
local function abilityCells(work, healing, enemies)
	local n, each, all, perSecond = toEnemies(work, enemies)
	local share = n > 10 and work.sharesDirect == 1 and 10 / n or 1
	local paper = work.paperDirect + work.paperOver
	local function part(key) return work[key] and work[key] * share end
	return {
		dps = num(perSecond), hit = range(part("hitLeast"), part("hitMost")), crit = range(part("critLeast"), part("critMost")), critAvg = work.critAverage and num(part("critAverage")), times = times(work.critTimes),
		over = work.over > 0 and num(work.over * (n > 10 and work.sharesOver == 1 and 10 / n or 1)) .. " in " .. num(work.duration, 1) .. " sec" or nil, use = num(each), all = work.most ~= 1 and num(all) or nil,
		chance = pct(work.crit), miss = not healing and pct(work.miss) or nil, stopped = not healing and pct(work.stopped) or nil, through = paper > 0 and num((work.direct + work.over) / paper * 100, 1) .. "%" or nil, speed = num(work.every, 2) .. " sec",
	}, n, perSecond
end

local LABEL_WIDTH, ROW_HEIGHT = 96, 16
local HEAD = 28 -- the line at the top of the Damage card, with its title and the Against menu
local targetMenu, targetText
local ENEMIES, FULL_DAMAGE, SLIDER_WIDTH = 40, 10, 224 -- the slider's end, and up to how many enemies the core gives each the full damage
local GROUPS = { { key = "weapon", name = "Melee", hands = { 1, 2 } }, { key = "ranged", name = "Ranged", hands = { 3 } }, { key = "spell", name = "Spell", hands = {} } }

-- content: the frame the cards stand on. Returns draw(width, top), which gives the height they take.
local function buildCards(content)
	local damage, health = createCard(content, "Damage"), createCard(content, "Effective Health")
	-- What the two cards are worked out against, and from which side.
	local function retarget()
		loadTarget()
		for _, slot in pairs(SLOT_OF) do loadAbility(slot) end
		renderAll()
		J.Fire("STATS_TARGET")
	end
	local against = J.CreateDropdown(damage, 210, function () return targetMenu(retarget) end)
	against:SetPoint("TOPRIGHT", damage, "TOPRIGHT", -8, -6)
	local boxes = {}
	for i, spec in ipairs({ { "resilience", "Resilience", 3000 }, { "armor", "Armor", 60000 } }) do
		local box = J.CreateEditBox(damage, 40, true)
		box:SetMaxLetters(5)
		box:SetPoint("RIGHT", i == 1 and against or boxes[1].label, "LEFT", -8, 0)
		local label = text(damage, "GameFontNormalSmall")
		label:SetText(spec[2])
		label:SetPoint("RIGHT", box, "LEFT", -7, 0)
		box:SetScript("OnTextChanged", function (self)
			local value = math.min(spec[3], tonumber(self:GetText()) or 0)
			if value == saved()[spec[1]] then return end
			saved()[spec[1]] = value
			J.Debounce("tofu-stats-boxes", 0.5, function () if damage:IsVisible() then retarget() end end)
		end)
		boxes[i] = { label = label, box = box, key = spec[1] }
	end
	local message = text(damage)
	message:SetPoint("TOPLEFT", damage, "TOPLEFT", 12, -HEAD - 12)
	message:SetPoint("RIGHT", damage, "RIGHT", -12, 0)
	health.big = text(health, "GameFontHighlightLarge")
	health.big:SetPoint("TOPLEFT", health, "TOPLEFT", 12, -72)
	health.note = text(health, "GameFontDisableSmall")
	health.note:SetPoint("LEFT", health.big, "RIGHT", 6, -1)

	local function clear(name)
		if not saved()[name] then return end
		PlaySound("igMainMenuOptionCheckBoxOn")
		saved()[name] = nil
		if name == "spell" then loadTarget() end
		loadAbility(name)
		renderAll()
	end

	-- Each group's head: its title, its weapons, its ability slot, and what they come to.
	local groups = {}
	for i, spec in ipairs(GROUPS) do
		local g = { spec = spec, name = spec.key, icons = {}, heads = {} }
		groups[i] = g
		g.title = text(damage, "GameFontNormal", "CENTER")
		g.title:SetText(spec.name)
		g.big = text(damage, "GameFontHighlightLarge", "CENTER")
		g.note = text(damage, "GameFontDisableSmall", "CENTER")
		g.note:SetHeight(12)
		g.line = damage:CreateTexture(nil, "ARTWORK")
		g.line:SetTexture(0.75, 0.62, 0.35, 0.35)
		g.line:SetWidth(1)
		g.hover = CreateFrame("Frame", nil, damage)
		g.hover:EnableMouse(true)
		g.hover:SetHeight(34)
		J.SetTooltip(g.hover, function (tooltip) if g.tip then g.tip(tooltip) end end)
		for _, index in ipairs(spec.hands) do
			local h = HANDS[index]
			local b = createSlot(damage)
			b.hand = h
			b:SetScript("OnClick", function () if not dropSpell(g.name) then clear(g.name) end end)
			b:SetScript("OnReceiveDrag", function () dropSpell(g.name) end)
			b:SetScript("OnEnter", function (self)
				GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
				if not GameTooltip:SetInventoryItem("player", h.slot) then GameTooltip:SetText(h.key == "mh" and "Bare Hands" or h.name) end
				if saved()[g.name] then GameTooltip:AddLine("Click to go back to white damage.", 0.6, 0.6, 0.6, 1) end
				GameTooltip:Show()
			end)
			b:SetScript("OnLeave", function () GameTooltip:Hide() end)
			table.insert(g.icons, b)
			local head = text(damage, "GameFontNormalSmall", "CENTER")
			head:SetText(h.name)
			table.insert(g.heads, head)
		end
		g.pick = createSlot(damage)
		g.pick.card = g.name
		g.pick:SetScript("OnClick", function (self, button)
			if dropSpell(g.name) then return end
			if button == "RightButton" then clear(g.name) else showPicker(self, g.name) end
		end)
		g.pick:SetScript("OnReceiveDrag", function () dropSpell(g.name) end)
		g.pick:SetScript("OnEnter", function (self)
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			local pick = saved()[g.name]
			if pick then
				GameTooltip:SetHyperlink("spell:" .. pick.id)
				GameTooltip:AddLine("Click to pick another ability. Right-click to empty the slot.", 0.6, 0.6, 0.6, 1)
			else
				GameTooltip:SetText("Empty Slot", 1, 0.82, 0)
				GameTooltip:AddLine("Click to pick an ability, or drag one here from your spellbook.", 1, 1, 1, 1)
			end
			GameTooltip:Show()
		end)
		g.pick:SetScript("OnLeave", function () GameTooltip:Hide() end)

		local slider = CreateFrame("Slider", "JournalStatsEnemies" .. g.name, damage, "OptionsSliderTemplate")
		slider:SetHeight(16)
		slider:SetValueStep(1)
		slider:SetMinMaxValues(1, ENEMIES)
		_G[slider:GetName() .. "Low"]:SetText("")
		_G[slider:GetName() .. "High"]:SetText("")
		slider:SetScript("OnValueChanged", function (_, value)
			value = math.floor(value + 0.5)
			state.enemies = state.enemies or {}
			if state.enemies[g.name] == value or g.drawing then return end
			state.enemies[g.name] = value
			renderAll()
		end)
		J.SetTooltip(slider, "Up to 10 enemies each take full damage. Past 10 the damage is split, so each takes less.")
		-- The notch where the damage starts to be split.
		slider.notch = slider:CreateTexture(nil, "OVERLAY")
		slider.notch:SetTexture(1, 0.82, 0, 1)
		slider.notch:SetSize(2, 12)
		slider.mark = text(slider, "GameFontNormalSmall", "CENTER")
		slider.mark:SetText(tostring(FULL_DAMAGE))
		slider.mark:SetPoint("TOP", slider.notch, "BOTTOM", 0, -2)
		slider:Hide()
		g.slider = slider
	end

	local rows = J.CreatePool(function ()
		local f = CreateFrame("Frame", nil, damage)
		f:SetHeight(ROW_HEIGHT)
		f:EnableMouse(true)
		f.line = f:CreateTexture(nil, "BACKGROUND")
		f.line:SetTexture(1, 1, 1, 0.08)
		f.line:SetHeight(1)
		f.line:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
		f.line:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
		f.name = text(f, "GameFontNormalSmall")
		f.name:SetPoint("LEFT", f, "LEFT", 0, 0)
		f.cells = {}
		for i = 1, 4 do f.cells[i] = text(f, nil, "CENTER") end
		J.SetTooltip(f, function (tooltip, self)
			tooltip:SetText(self.row.name, 1, 0.82, 0)
			tooltip:AddLine(self.row.tip, 1, 1, 1, 1)
		end)
		return f
	end)

	for i, k in ipairs({ { key = "phys", icon = "INV_Shield_06", tip = "Effective health against physical damage." }, { key = "spell", icon = "Spell_Fire_FireBolt02", tip = "Effective health against the school of magic you resist least." } }) do
		local b = createSlot(health)
		b.icon:SetTexture(ICONS .. k.icon)
		b:SetPoint("TOPLEFT", health, "TOPLEFT", 12 + (i - 1) * (SLOT + 8), -30)
		b:SetScript("OnClick", function ()
			PlaySound("igMainMenuOptionCheckBoxOn")
			saved().health = k.key
			renderAll()
		end)
		J.SetTooltip(b, k.tip)
		b.key = k.key
		health.slots = health.slots or {}
		health.slots[i] = b
	end

	-- What a group shows now: columns of cells, the number and the words of its head, and its hover.
	local function fillGroup(g, d)
		local pick = saved()[g.name]
		g.columns, g.n, g.tip = {}, nil, nil
		if pick then
			local work, name = state.work[g.name], GetSpellInfo(pick.id) or ""
			local healing = pick.mode == "H"
			if not work then
				g.columns[1] = {}
				g.big:SetText("")
				g.note:SetText("Loading...")
				return
			end
			local cells, n, perSecond = abilityCells(work, healing, state.enemies and state.enemies[g.name] or 1)
			g.columns[1] = cells
			g.n, g.most = work.most ~= 1 and n or nil, work.most > 0 and work.most or ENEMIES
			g.splits = (work.sharesDirect == 1 or work.sharesOver == 1) and g.most > FULL_DAMAGE
			g.big:SetText(num(perSecond))
			g.note:SetText((healing and "HPS, " or "DPS, ") .. name)
			g.tip = function (tooltip)
				tooltip:SetText(name, 1, 0.82, 0)
				tooltip:AddDoubleLine(healing and "Healing per Second" or "DPS on This Target", num(perSecond), 0.8, 0.8, 0.8, 1, 1, 1)
				tooltip:AddDoubleLine("One Use on Paper", num(work.paperDirect + work.paperOver), 0.8, 0.8, 0.8, 1, 1, 1)
				tooltip:AddLine(healing and "On paper: with no crits." or "On paper: if it landed, was no crit, and the target had no armor or resistance.", 1, 1, 1, 1)
				tooltip:AddLine("Used as often as its cast time, the global cooldown, and its cooldown allow. What it costs is not counted.", 1, 1, 1, 1)
				for _, note in ipairs(NOTES) do
					if math.floor(work.notes / note[1]) % 2 == 1 then tooltip:AddLine(note[2], 0.6, 0.6, 0.6, 1) end
				end
			end
			return
		end
		if g.name == "spell" then
			g.columns[1] = spellCells(d.spell)
			g.big:SetText(num(d.spell[4], 1) .. "%")
			g.note:SetText("Gets Through")
			g.tip = function (tooltip)
				tooltip:SetText("Any Spell", 1, 0.82, 0)
				tooltip:AddLine("How much of a spell's damage reaches the target on average: 1,000 damage becomes " .. num(d.spell[4] * 10) .. ". Misses, crits, and resistance counted.", 1, 1, 1, 1)
				tooltip:AddLine("Pick a spell for its damage and DPS.", 0.6, 0.6, 0.6, 1)
			end
			return
		end
		local dps, paper, hands = 0, 0, {}
		for _, b in ipairs(g.icons) do
			local row = d[b.hand.key]
			if row then
				table.insert(g.columns, swingCells(row, d[b.hand.key .. "Hit"]))
				table.insert(hands, { b.hand.name, row })
				dps, paper = dps + row[11], paper + row[10]
			end
		end
		g.big:SetText(num(dps))
		g.note:SetText(#hands > 1 and "White DPS, Both Weapons" or "White DPS")
		g.tip = function (tooltip)
			tooltip:SetText("White DPS", 1, 0.82, 0)
			if #hands > 1 then for _, h in ipairs(hands) do tooltip:AddDoubleLine(h[1], num(h[2][11]), 0.8, 0.8, 0.8, 1, 1, 1) end end
			tooltip:AddDoubleLine("On This Target", num(dps), 0.8, 0.8, 0.8, 1, 1, 1)
			tooltip:AddDoubleLine("On Paper", num(paper), 0.8, 0.8, 0.8, 1, 1, 1)
			tooltip:AddLine(ON_PAPER, 1, 1, 1, 1)
		end
	end

	local function drawDamage(d, width)
		local s = saved()
		local columns, split, slides = {}, false, false
		for _, g in ipairs(groups) do
			g.shown = g.name ~= "ranged" or d.rw ~= nil
			if g.shown then
				fillGroup(g, d)
				g.first = #columns
				for _, cells in ipairs(g.columns) do table.insert(columns, cells) end
				split = split or #g.columns > 1
				slides = slides or g.n ~= nil
			end
		end
		local each = math.floor((width - 12 - LABEL_WIDTH - 8) / #columns)
		local function left(column) return 12 + LABEL_WIDTH + column * each end
		local top = HEAD + (split and 122 or 106)
		for _, g in ipairs(groups) do
			local wide = g.shown and #g.columns * each or 0
			for _, region in ipairs({ g.title, g.big, g.note, g.line, g.hover, g.pick }) do J.SetShown(region, g.shown) end
			for _, b in ipairs(g.icons) do J.SetShown(b, g.shown and d[b.hand.key] ~= nil) end
			for i, head in ipairs(g.heads) do
				J.SetShown(head, g.shown and #g.columns > 1)
				head:ClearAllPoints()
				if g.shown then head:SetPoint("TOP", damage, "TOPLEFT", left(g.first + i - 1) + each / 2, -HEAD - 106) end
			end
			J.SetShown(g.slider, g.shown and g.n ~= nil)
			if g.shown then
				local x, middle = left(g.first), left(g.first) + wide / 2
				for region, y in pairs({ [g.title] = -HEAD - 10, [g.big] = -HEAD - 70, [g.note] = -HEAD - 90 }) do
					region:ClearAllPoints()
					region:SetPoint("TOP", damage, "TOPLEFT", middle, y)
				end
				g.note:SetWidth(wide - 6)
				g.hover:ClearAllPoints()
				g.hover:SetPoint("TOP", damage, "TOPLEFT", middle, -HEAD - 68)
				g.hover:SetWidth(wide - 6)
				g.line:ClearAllPoints()
				g.line:SetPoint("TOPLEFT", damage, "TOPLEFT", x, -HEAD - 10)
				local slots = {}
				for _, b in ipairs(g.icons) do
					if d[b.hand.key] then
						b.icon:SetTexture(GetInventoryItemTexture("player", b.hand.slot) or ICONS .. "INV_Gauntlets_04")
						J.SetShown(b.on, not s[g.name])
						table.insert(slots, b)
					end
				end
				local _, _, icon = GetSpellInfo(s[g.name] and s[g.name].id or 0)
				g.pick.icon:SetTexture(icon or EMPTY_SLOT)
				J.SetShown(g.pick.on, s[g.name] ~= nil)
				table.insert(slots, g.pick)
				local start = middle - (#slots * SLOT + (#slots - 1) * 8) / 2
				for i, b in ipairs(slots) do
					b:ClearAllPoints()
					b:SetPoint("TOPLEFT", damage, "TOPLEFT", start + (i - 1) * (SLOT + 8), -HEAD - 28)
				end
			end
		end
		rows:Reset()
		local y = top
		for _, row in ipairs(ROWS) do
			local any = row.always
			for _, cells in ipairs(columns) do any = any or cells[row.key] ~= nil end
			if any then
				local f = rows:Get()
				f.row = row
				f:ClearAllPoints()
				f:SetPoint("TOPLEFT", damage, "TOPLEFT", 12, -y)
				f:SetWidth(width - 20)
				f.name:SetText(row.name)
				for i, cell in ipairs(f.cells) do
					cell:ClearAllPoints()
					cell:SetPoint("CENTER", f, "LEFT", LABEL_WIDTH + (i - 0.5) * each, 0)
					cell:SetText(columns[i] and (columns[i][row.key] or color(GRAY, "-")) or "")
				end
				y = y + ROW_HEIGHT
			end
		end
		local function middleOf(g) return left(g.first) + #g.columns * each / 2 end
		for _, g in ipairs(groups) do
			if g.shown then g.line:SetHeight(y - HEAD - 10) end
			if g.shown and g.n then
				g.drawing = true
				g.slider:SetMinMaxValues(1, g.most)
				g.slider:SetValue(g.n)
				g.drawing = false
				_G[g.slider:GetName() .. "Text"]:SetText((s[g.name].mode == "H" and "Targets: " or "Enemies Hit: ") .. g.n)
				-- Wider than its column where nothing is in the way: another slider or the card's edge.
				local wide = SLIDER_WIDTH
				for _, o in ipairs(groups) do
					if o ~= g and o.shown and o.n then wide = math.min(wide, math.abs(middleOf(o) - middleOf(g)) - 16) end
				end
				wide = math.max(wide, 60)
				g.slider:ClearAllPoints()
				g.slider:SetPoint("TOP", damage, "TOPLEFT", math.max(12 + wide / 2, math.min(width - 12 - wide / 2, middleOf(g))), -(y + 18))
				g.slider:SetWidth(wide)
				J.SetShown(g.slider.notch, g.splits)
				J.SetShown(g.slider.mark, g.splits)
				-- The handle is 32 wide, so its middle goes from 16 to 16 before the end.
				g.slider.notch:ClearAllPoints()
				g.slider.notch:SetPoint("CENTER", g.slider, "LEFT", 16 + (FULL_DAMAGE - 1) / math.max(1, g.most - 1) * (wide - 32), 0)
			end
		end
		damage.y = y + (slides and 48 or 0)
	end

	local function drawHealth(d)
		local worst, school
		for _, s in ipairs(SCHOOLS) do
			local v = d["ehp_" .. s][1]
			if v > 0 and (not worst or v < worst) then worst, school = v, s end
		end
		local magic = saved().health == "spell"
		for _, b in ipairs(health.slots) do J.SetShown(b.on, (b.key == "spell") == magic) end
		local shown = magic and (worst or 0) or d.ehp_phys[1]
		health.big:SetText(shown > 0 and num(shown) or "Immune")
		health.note:SetText(not magic and "Physical" or school and SCHOOL_NAME[school] .. ", your lowest" or "Spells")
		health:Begin(98)
		health:Line("Health", num(state.stats and state.stats.hp and state.stats.hp[1] or 0))
		for _, s in ipairs({ "phys", "holy", "fire", "nature", "frost", "shadow", "arcane" }) do
			local r = d["ehp_" .. s]
			health:Line(SCHOOL_NAME[s] .. (r[2] >= 0.05 and color(GRAY, "  " .. num(r[2], 1) .. "% stopped") or ""), r[1] > 0 and num(r[1]) or "Immune", "How much " .. SCHOOL_NAME[s]:lower() .. " damage it takes to kill you: your health with " .. (s == "phys" and "armor" or "resistance") .. ", damage reduction, and against players resilience counted. Dodging and other luck is not.")
		end
		local a = d.avoid
		health:Line("Front Attacks Avoided", pct(math.min(100, a[1] + a[2] + a[3])), "Miss " .. pct(a[1]) .. ", dodge " .. pct(a[2]) .. ", and parry " .. pct(a[3]) .. " against an attacker of this level. Not counted in effective health. Block: " .. pct(a[4]) .. ".")
	end

	return function (width, top)
		local d, s = not state.failed and state.target or nil, saved()
		against:SetText(targetText())
		for _, b in ipairs(boxes) do
			J.SetShown(b.label, s.target == "P")
			J.SetShown(b.box, s.target == "P")
			if not b.box:HasFocus() and tonumber(b.box:GetText()) ~= s[b.key] then b.box:SetText(tostring(s[b.key])) end
		end
		damage:ClearAllPoints()
		damage:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -top)
		J.SetShown(health, d ~= nil)
		message:SetText(state.failed and color(RED, "The stats couldn't be loaded. Try again in a moment.") or not d and (state.noTarget and "Target a player or a creature you can see, or pick another target above." or "Loading...") or "")
		if not d then
			-- The menu stays, so that another target can be picked.
			rows:Reset()
			for _, g in ipairs(groups) do
				for _, region in ipairs({ g.title, g.big, g.note, g.line, g.hover, g.pick, g.slider }) do region:Hide() end
				for _, b in ipairs(g.icons) do b:Hide() end
				for _, head in ipairs(g.heads) do head:Hide() end
			end
			damage:SetWidth(width)
			damage:SetHeight(HEAD + 36)
			return HEAD + 36
		end
		local side = math.floor(width * 0.31)
		damage:SetWidth(width - side - 8)
		health:ClearAllPoints()
		health:SetPoint("TOPLEFT", content, "TOPLEFT", width - side, -top)
		health:SetWidth(side)
		drawDamage(d, width - side - 8)
		drawHealth(d)
		local tall = math.max(damage:Finish(), health:Finish())
		damage:SetHeight(tall)
		health:SetHeight(tall)
		return tall
	end
end

-----------------------------------------
-- the list of every stat, with the caps

local COLUMNS = { 0, 0.44, 0.66 }
local SOURCE_HEIGHT = 18
local NAME_AT = 42 -- where a stat's name begins, after its check box and its arrow

-- The cap of a stat that is worth reaching: the server's key, the unit, what is so once it is reached, and whether only those who gather the stat see it.
local CAPS = {
	mhit = { "capMelee", "%", "your abilities never miss" },
	rhit = { "capRanged", "%", "your shots never miss" },
	shit = { "capSpell", "%", "your spells never miss" },
	expMh = { "capDodge", "", "the target can't dodge you" },
	expOh = { "capDodgeOff", "", "the target can't dodge you" },
	arp = { "capArp", "%", "more does nothing", true },
	defense = { "capDefense", "", "enemies can't crit you in melee", true },
}

-- What a cap comes to, with the raid buffs when they are assumed: what the stat has, what is needed, the rating still missing (negative when over), and the part of the buffs. nums: the server's have, need, missing, what raid buffs add, and missing with them.
local function capNumbers(nums)
	local raid = saved().raid and nums[4] or 0
	return nums[1] + raid, nums[2], raid > 0 and nums[5] or nums[3], raid
end

-- "31.7 / 25.8": what the stat has, out of what the cap needs.
local function outOf(unit, have, need)
	local n = unit == "%" and 2 or 1
	return num(have, n) .. unit .. " / " .. num(need, n) .. unit
end

-- A cap in words, and whether it is reached. The server says so, by the rolls the game makes: 7.99% of 8% can be enough. Gray is short of it, green within a few points of rating, red more than it needs.
local CLOSE = 5
local function capText(c, nums)
	local have, need, missing = capNumbers(nums)
	local tint = math.abs(missing) <= CLOSE and GREEN or missing > 0 and GRAY or RED
	return color(tint, outOf(c[2], have, need) .. (missing ~= 0 and " (" .. (missing > 0 and "-" or "+") .. num(math.abs(missing)) .. " rating)" or "")), missing <= 0
end
J.StatsCapText = capText -- tools/stats_test.lua

-- The cap of a stat against a raid boss: { its CAPS entry, the server's numbers, the stat's own numbers }, or nil.
local function capOf(r, v)
	local c = CAPS[r.key]
	local nums = c and state.caps and state.caps[c[1]]
	if nums and (not c[4] or (v[2] or 0) > 0) then return { c, nums, v } end
end

-- The limits of a stat, for the hover, and for the Cap column of a stat with no cap worth reaching. Each: maximum(d, v, r) gives the short text of the column and the hover's lines, { what is so, a remark }. d: the server's answer to CSTD.
local function further(nums, remark)
	local _, _, missing = capNumbers(nums)
	return (missing > 0 and num(missing) .. " more rating. " or "You have it. ") .. remark
end
local function parryLimit(key)
	return function (d)
		local n = d[key]
		if n then return nil, { { num(n[2], 1) .. ": the target can't parry you", further(n, "Only matters from the front.") } } end
	end
end
local function critLimit(key, what)
	return function (d) return "Max: " .. pct(d[key][1]), { { pct(d[key][1]) .. ": more adds nothing to " .. what } } end
end
local function addedLimit(i, what)
	return function (d)
		local most = d.maxAvoid[i]
		if most > 0 then return "Max: +" .. num(most, 1) .. "%", { { what .. " can never add more than " .. pct(most), "Each point adds less than the one before." } } end
	end
end
local MAXIMUM = {
	mhit = function (d)
		if d.maxDual then return nil, { { pct(d.maxDual[2]) .. ": white swings with two weapons never miss", further(d.maxDual, "Costs too much of your other stats.") } } end
	end,
	expMh = parryLimit("maxParry"),
	expOh = parryLimit("maxParryOff"),
	arp = function (d) if d.maxArp[2] > 0 then return nil, { { "100%: ignores " .. num(d.maxArp[1]) .. " of the target's " .. num(d.maxArp[2]) .. " armor" } } end end,
	armor = function (d) return "Max: 75% (" .. num(d.maxArmor[1]) .. ")", { { num(d.maxArmor[1]) .. ": stops 75% of physical damage", "Not a goal for most characters." } } end,
	shaste = function (d)
		local have, need, missing = capNumbers(d.maxHaste)
		return "Max: " .. pct(need), { { pct(need) .. ": the global cooldown is 1 second, as short as it gets", (missing > 0 and "You have " .. pct(have) .. ", " .. num(missing) .. " more rating. " or "You have it. ") .. "Longer casts still get faster." } }
	end,
	mcrit = function (d) return "Max: " .. pct(d.maxCrit[1]), { { pct(d.maxCrit[1]) .. ": more adds nothing to white swings" }, { pct(d.maxCrit[2]) .. ": more adds nothing to abilities" } } end,
	rcrit = critLimit("maxCritRanged", "shots"),
	dodge = addedLimit(1, "Agility, rating, and defense"),
	parry = addedLimit(2, "Rating and defense"),
	missMelee = addedLimit(3, "Defense rating"),
	missRanged = addedLimit(3, "Defense rating"),
	resilience = function (d)
		local n = d.maxResilience
		if n then return "Max: " .. num(n[1]), { { num(n[1]) .. ": the most it takes off a player's crit damage", "Only matters in PvP." }, { num(n[2]) .. ": players can't hurt you at all", "Out of reach." } } end
	end,
}
for _, school in ipairs(SCHOOLS) do
	MAXIMUM["scrit_" .. school] = critLimit("maxCritSpell", "spells")
	MAXIMUM["res_" .. school] = function (d) return "Max: 75% (" .. num(d.maxResist[1]) .. ")", { { num(d.maxResist[1]) .. ": stops 75% on average", "Not a goal outside of special fights." } } end
end
local function maximumOf(r, v)
	local f = state.caps and MAXIMUM[r.key]
	if f then return f(state.caps, v, r) end
end

-- Stats that are worth more as something else: worth(v) gives the total as that (nil until it is known, and the plain number stands), unit what follows it, flat what follows the plain number in parentheses, sign whether the total is an addition, and tell(worth, v) the hover's explanation.
local function stopped(key, what)
	return {
		unit = "%", flat = "",
		worth = function () local row = state.caps and state.caps["ehp_" .. key] return row and row[2] end,
		tell = function (worth, v) return "Stops " .. pct(worth) .. " of the " .. SCHOOL_NAME[key]:lower() .. " damage from an attacker of level " .. num(state.caps.target[1]) .. (key == "phys" and "" or ", on average") .. ". The number in parentheses is your " .. what .. ": " .. num(v[1]) .. ". Each point stops a little less than the one before, so every source is shown with its share of the whole." end,
	}
end
local function regained(name, short, most)
	return {
		unit = "% per sec", flat = " " .. short,
		worth = function (v) local all = state.stats and state.stats[most] return all and all[1] > 0 and v[1] / 5 / all[1] * 100 or nil end,
		tell = function (worth, v) return "You get back " .. pct(worth) .. " of your maximum " .. name .. " every second. " .. short .. " is " .. name .. " per 5 seconds: you get " .. num(v[1], 1) .. " every 5 seconds." end,
	}
end
local function harder(hands)
	return {
		unit = " DPS", flat = "", sign = true,
		worth = function (v) return v[2] end,
		tell = function (worth, v) return "Adds " .. num(worth, 1) .. " damage per second to " .. hands .. " with the weapons, haste, and damage bonuses you have now, before the target's armor, misses, and crits. The number in parentheses is your attack power: " .. num(v[1]) .. "." end,
	}
end
local WORTH = {
	armor = stopped("phys", "armor"),
	resilience = {
		unit = "%", flat = " rating", less = true,
		worth = function () local cut = state.stats and state.stats.resilCut return cut and cut[1] end,
		tell = function (worth, v) return "Takes " .. pct(worth) .. " off the damage players do to you. The number in parentheses is your resilience rating: " .. num(v[1]) .. "." end,
	},
	hpRegen = regained("health", "HP5", "hp"),
	hpRegenCombat = regained("health", "HP5", "hp"),
	mana5 = regained("mana", "MP5", "manaMax"),
	mana5c = regained("mana", "MP5", "manaMax"),
	ap = harder("your white swings"),
	rap = harder("your shots"),
}
for _, school in ipairs(SCHOOLS) do WORTH["res_" .. school] = stopped(school, "resistance") end

-- A stat's worth in its own unit, or nil for one that is only its number.
local function worthOf(r, v)
	local w = WORTH[r.key]
	local worth = w and v[1] and math.abs(v[1]) >= 0.005 and w.worth(v)
	if worth then return worth, w end
end
local function plus(value) return value > 0 and "+" or "" end
-- "+1.61% (74 rating)": worth in its unit, then the plain number.
local function both(worth, w, flat, sign)
	return (sign and plus(worth) or "") .. num(worth, w.unit == " DPS" and 1 or 2) .. w.unit .. " " .. color(GRAY, "(" .. num(flat, w.flat == "" and 0 or 1) .. w.flat .. ")")
end
-- The total of a stat, as the list, the pins, and the hover write it.
local function total(r, v)
	local worth, w = worthOf(r, v)
	return worth and both(worth, w, v[1], w.sign) or SHOW[r.kind](r, v)
end
J.StatsTotal = total -- tools/stats_test.lua

local CLASSES = {
	{ "Warrior", "Arms", "Fury", "Protection" }, { "Paladin", "Holy", "Protection", "Retribution" }, { "Hunter", "Beast Mastery", "Marksmanship", "Survival" }, { "Rogue", "Assassination", "Combat", "Subtlety" }, { "Priest", "Discipline", "Holy", "Shadow" }, { "Death Knight", "Blood", "Frost", "Unholy" }, { "Shaman", "Elemental", "Enhancement", "Restoration" }, { "Mage", "Arcane", "Fire", "Frost" }, { "Warlock", "Affliction", "Demonology", "Destruction" }, [11] = { "Druid", "Balance", "Feral Combat", "Restoration" },
}
-- What a source is: its icon, its name in its color, its amount, the hover of the real thing, and its link for the chat. s: a row of the server's answer to CSTH; a class and a tree after it add "Priest talent, Shadow" to the hover.
local function sourceOf(s)
	local spell, kind, id, rank = s[1], s[4], s[5], s[6]
	local name, _, icon = GetSpellInfo(spell)
	local out = { icon = icon or ICONS .. "INV_Misc_QuestionMark", name = name or ("Spell " .. spell) }
	if kind == "I" then
		local itemName, link, quality = GetItemInfo(id)
		if not itemName then J.QueryItem(id) end
		local _, _, _, hex = J.QualityColor(quality or 1)
		out.icon, out.name, out.link = J.ItemIcon(id), hex .. (itemName or out.name) .. "|r", link
		out.tip = function (owner) J.ShowItemTooltip(owner, id) end
		out.click = function () J.HandleItemClick(id, itemName, quality or 1) end
		return out
	end
	local target
	if kind == "T" then
		target = "talent:" .. id .. ":" .. rank
		out.link = color(TALENT_BLUE, "|H" .. target .. "|h[" .. out.name .. "]|h")
		out.name = color(TALENT_BLUE, out.name)
	elseif spell ~= 0 then
		target = "spell:" .. spell
		out.link = GetSpellLink(spell)
	end
	out.tip = function (owner)
		GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
		if target then
			GameTooltip:SetHyperlink(target)
			local class = CLASSES[s[7]]
			if class then GameTooltip:AddLine(class[1] .. (kind == "T" and " talent, " .. (class[(s[8] or 0) + 2] or "") or " spell"), 0.6, 0.6, 0.6) end
			if kind == "T" and J.HasTalent(id) then GameTooltip:AddLine("Click to see it on the Talents page.", 0.6, 0.6, 0.6) end
		end
		GameTooltip:Show()
	end
	out.click = function ()
		if IsModifiedClick("CHATLINK") then
			if out.link and not ChatEdit_InsertLink(out.link) then ChatFrame_OpenChat(out.link) end
		elseif kind == "T" then
			GameTooltip:Hide()
			J.ShowTalent(id)
		end
	end
	return out
end

-- What the parts of a cap come from. A line is { its sources (one or more that do the same), or a plain text, the amount }.
local KIND = { [0] = "S", "T", "I" }
local function sourceRow(n, unit) return { n[1], n[2], unit == "%" and "p" or "f", KIND[n[3]], n[4], n[5], n[6], n[7] } end
local function groupOf(n) return n[9] or n[3] == 1 and 2 or n[3] == 2 and 1 or 3 end
-- group: only what belongs to it, or nil for all.
local function ownLines(key, unit, group)
	local lines = {}
	for i = 1, 60 do
		local n = state.caps["by_" .. key .. "_" .. i]
		if not n then break end
		local amount = (n[2] > 0 and "+" or "") .. num(n[2], 2) .. unit
		if group and groupOf(n) ~= group then
			-- another part's
		elseif n[3] > 2 then
			table.insert(lines, { n[3] == 3 and "Defense skill" or "Resilience", amount, value = n[2], extra = n[3] == 4, group = groupOf(n) })
		else
			table.insert(lines, { { sourceOf(sourceRow(n, unit)) }, amount, value = n[2], extra = n[8] % 2 == 1, others = n[8] >= 2, group = groupOf(n) })
		end
	end
	return lines
end
-- The raid buffs that are assumed, none while the box is not ticked. A line has every buff that would do.
local function raidLines(key, unit, group)
	local lines = {}
	if not saved().raid or not state.caps then return lines end
	for i = 1, 4 do
		local line
		for k = 1, 4 do
			local n = state.caps["as_" .. key .. "_" .. i .. "_" .. k]
			if not n then break end
			line = line or { {}, "+" .. num(n[2], 2) .. unit, value = n[2], assumed = true, group = n[8] or 3 }
			table.insert(line[1], sourceOf(sourceRow(n, unit)))
		end
		if not line then break end
		if not group or line.group == group then table.insert(lines, line) end
	end
	return lines
end
J.StatsRaidLines = raidLines -- tools/stats_test.lua

-- The panel under a bar: what the part under the mouse is made of, a line each. Unlike a tooltip it stays while the mouse is on the part or on the panel, so each name in it has the hover of the real talent, item, or spell.
local partsPanel
local function createPartsPanel()
	local f = CreateFrame("Frame", "JournalStatsParts", UIParent)
	f:SetFrameStrata("DIALOG")
	f:SetClampedToScreen(true)
	f:EnableMouse(true)
	f:SetBackdrop({ bgFile = WHITE, edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
	f:SetBackdropColor(0.04, 0.04, 0.04, 0.98)
	f:SetBackdropBorderColor(0.75, 0.62, 0.35, 1)
	f.items = J.CreatePool(function ()
		local b = CreateFrame("Button", nil, f)
		b:SetHeight(18)
		b.icon = b:CreateTexture(nil, "ARTWORK")
		b.icon:SetSize(14, 14)
		b.icon:SetPoint("LEFT", b, "LEFT", 0, 0)
		b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		b.name = text(b)
		b.name:SetPoint("LEFT", b, "LEFT", 18, 0)
		b.glow = J.CreateHighlight(b)
		b:SetScript("OnEnter", function (self) self.from.tip(self) end)
		b:SetScript("OnLeave", function () GameTooltip:Hide() end)
		b:SetScript("OnClick", function (self) self.from.click() end)
		return b
	end)
	f.words = J.CreatePool(function () return text(f) end)
	f:SetScript("OnUpdate", function (self, elapsed)
		if not self.owner:IsVisible() then return self:Hide() end
		self.away = (self.owner:IsMouseOver() or self:IsMouseOver()) and 0 or self.away + elapsed
		if self.away > 0.25 then self:Hide() end
	end)
	return f
end

-- lines: as ownLines gives them. owner: what the mouse is on.
local function openParts(owner, lines)
	partsPanel = partsPanel or createPartsPanel()
	local f = partsPanel
	f.items:Reset()
	f.words:Reset()
	local wide = 0
	local function word(x, y, what)
		local w = f.words:Get()
		w:ClearAllPoints()
		w:SetPoint("LEFT", f, "TOPLEFT", x, -y - 9)
		w:SetText(what)
		return x + (w:GetStringWidth() or 0)
	end
	for i, line in ipairs(lines) do
		local x, y = 10, 6 + (i - 1) * 18
		if type(line[1]) == "string" then
			x = word(x, y, line[1])
		else
			for k, from in ipairs(line[1]) do
				if k > 1 then x = word(x + 6, y, color(GRAY, "/")) + 6 end
				local b = f.items:Get()
				b.from = from
				b.icon:SetTexture(from.icon)
				b.name:SetText(from.name)
				b:SetWidth(20 + (b.name:GetStringWidth() or 0))
				b:ClearAllPoints()
				b:SetPoint("TOPLEFT", f, "TOPLEFT", x, -y)
				x = x + 20 + (b.name:GetStringWidth() or 0)
			end
		end
		x = word(x + 10, y, line[2] .. (line.assumed and color(GRAY, " assumed") or line.others and color(GRAY, " active now") or ""))
		wide = math.max(wide, x)
	end
	f:SetSize(wide + 12, 12 + #lines * 18)
	f:ClearAllPoints()
	f:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, 2)
	f.owner, f.away = owner, 0
	f:Show()
end

-- How much of a cap each group fills, by its id, with the raid buffs that are assumed; what no group explains is the base. Also the rating of each group and what a point of it is worth.
local function capShares(cap)
	local key, unit, v = cap[1][1], cap[1][2], cap[3]
	local worth = (v[2] or 0) > 0 and (v[3] or 0) / v[2] or 0
	local rating = state.caps["gr_" .. key] or { v[2] or 0 }
	local shares, sum = {}, 0
	for _, g in ipairs(FROM) do shares[g.id] = (rating[g.id] or 0) * worth end
	for _, lines in ipairs({ ownLines(key, unit), raidLines(key, unit) }) do
		for _, line in ipairs(lines) do shares[line.group] = shares[line.group] + line.value end
	end
	for _, share in pairs(shares) do sum = sum + share end
	shares[6] = shares[6] + math.max(0, (capNumbers(cap[2])) - sum)
	return shares, rating, worth
end

function showParts(b)
	local cap = b.bar.cap
	if not cap or not state.caps then return end
	GameTooltip:Hide()
	local key, unit = cap[1][1], cap[1][2]
	local shares, rating = capShares(cap)
	-- First the group and all of it, then what it is made of. Gear stops there: its pieces are in the list.
	local g, points = FROM_BY_ID[b.part], rating[b.part] or 0
	local function nothing() end
	local lines = { { { { icon = groupIcon(g), name = g.name .. ":", click = nothing, tip = function (owner)
		GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
		GameTooltip:SetText(g.name, 1, 0.82, 0)
		GameTooltip:AddLine(g.tip, 1, 1, 1, 1)
		GameTooltip:Show()
	end } }, "+" .. num(shares[b.part], 2) .. unit .. (points > 0 and color(GRAY, " (" .. num(points) .. " rating)") or "") } }
	for _, more in ipairs({ ownLines(key, unit, b.part), raidLines(key, unit, b.part) }) do
		for _, line in ipairs(more) do table.insert(lines, line) end
	end
	openParts(b, lines)
end

-- What a stat comes from, sorted into the groups of FROM. Each group, piece of gear, and line is a sum { flat, rating, times }: what is added, how much rating, and what percents multiply by.
local function newSum(t) t.flat, t.rating, t.times = 0, 0, 1 return t end
local function addTo(sum, s)
	if s[3] == "p" then sum.times = sum.times * (1 + s[2] / 100) elseif s[3] == "r" then sum.rating = sum.rating + s[2] else sum.flat = sum.flat + s[2] end
end

-- The stats whose parts add up to the total (times the percents), so that what is left over is the base.
local ADDS_UP = {}
for _, key in ipairs({ "str", "agi", "sta", "int", "spi", "hp", "power", "ap", "rap", "mhit", "rhit", "shit", "mcrit", "rcrit", "expMh", "expOh", "arp", "spen", "heal", "dodge", "parry", "block", "blockValue", "defense", "armor", "resilience", "hpRegen", "hpRegenCombat", "mana5", "mana5c" }) do ADDS_UP[key] = true end
for _, school in ipairs(SCHOOLS) do for _, head in ipairs({ "sp_", "res_", "scrit_" }) do ADDS_UP[head .. school] = true end end

local ENCHANT_ICON = ICONS .. "Trade_Engraving"
-- The words of the parts of a piece, by the server's enum Part; its item stats, gems, and equip effects have their own.
local PART_NAME = { [1] = "Enchant: ", [2] = "Temporary: ", [5] = "Suffix: ", [7] = "Set bonus: " }
local function partOf(s)
	local spell, id, part, words = s[1], s[5], s[9] or 0, s[10] and J.Unescape(tostring(s[10])) or "-"
	if part == 0 and s[7] == 1 then return { name = "On the item itself" } end
	if part == 4 then return { name = "Socket bonus" } end
	if part == 3 then return sourceOf({ 0, s[2], s[3], "I", id, 0 }) end
	local from = spell ~= 0 and sourceOf({ spell, s[2], s[3], "S", 0, 0 }) or { icon = part == 1 and ENCHANT_ICON or nil }
	if part == 6 then from.name = "Equip: " .. from.name else from.name = PART_NAME[part] .. (words ~= "-" and words or from.name or "") end
	return from
end

-- The piece worn in a slot, as sourceOf gives a source.
local function pieceOf(slot, item)
	local from = sourceOf({ 0, 0, "f", "I", item, 0 })
	local link = GetInventoryItemLink("player", slot)
	from.icon = GetInventoryItemTexture("player", slot) or from.icon
	from.tip = function (owner)
		GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
		GameTooltip:SetInventoryItem("player", slot)
		GameTooltip:Show()
	end
	from.click = function () if link and IsModifiedClick() then HandleModifiedItemClick(link) end end
	return from
end

-- The kinds of stat whose total is a percent, so that everything they come from is one too.
local PERCENT = { p = true, s = true, less = true, speed = true }

-- list: the server's rows. Returns the groups that have something, in order, and text(sum) for an amount.
local function breakdown(r, v, list)
	local rated = r.rating and #v >= 4
	local unit = PERCENT[r.kind] and "%" or r.unit or ""
	local worth = rated and v[2] > 0 and v[3] / v[2] or 0
	local groups, whole = {}, newSum({})
	local function group(id)
		groups[id] = groups[id] or newSum({ id = id, lines = {}, pieces = {} })
		return groups[id]
	end
	local own = {}
	for _, s in ipairs(list) do
		local id = s[7] or s[4] == "T" and 2 or s[4] == "I" and 1 or 3
		if id >= 7 then
			local up = s[2] > 0
			local words = J.Unescape(tostring(s[10]))
			local line = newSum({ id = id, lines = {}, sorted = {}, is = id == 7 and { id = 7, name = "Server Adjustment", icon = SERVER_ICON, tip = serverTip(r.key, up) } or { id = 8, name = words, icon = OWN_ICON, tip = up and "Raises what this character gets." or "Lowers what this character gets." } })
			addTo(line, s) addTo(whole, s)
			table.insert(own, line)
		else
			local g, slot = group(id), s[8] or 0
			local line = newSum({ from = (id == 1 and s[7]) and partOf(s) or sourceOf({ s[1], s[2], s[3], s[4], s[5], s[6] }), itself = (s[9] or 0) == 0 })
			addTo(line, s) addTo(g, s) addTo(whole, s)
			if slot > 0 then
				local piece = g.pieces[slot]
				if not piece then
					piece = newSum({ slot = slot, lines = {} })
					g.pieces[slot] = piece
				end
				if s[9] ~= 3 then piece.item = s[5] end
				addTo(piece, s)
				table.insert(piece.lines, line)
			else
				table.insert(g.lines, line)
			end
		end
	end
	if ADDS_UP[r.key] then
		local left = v[1] / math.max(0.01, whole.times) - whole.flat - whole.rating * worth
		if math.abs(left) >= math.max(unit == "%" and 0.05 or 0.5, math.abs(v[1]) * 0.002) then
			local g = group(6)
			g.flat = g.flat + left
		end
	end
	-- What counts for the cap alone, and the raid buffs that are assumed.
	local cap = capOf(r, v)
	local key = cap and cap[1][1] or r.key == "shaste" and "maxHaste"
	if key and state.caps then
		local capUnit = cap and cap[1][2] or "%"
		for _, more in ipairs({ cap and ownLines(key, capUnit) or {}, raidLines(key, capUnit) }) do
			for _, line in ipairs(more) do
				if line.extra or line.assumed then
					local g = group(line.group)
					g.toward = (g.toward or 0) + line.value
					line.unit = capUnit
					table.insert(g.lines, line)
				end
			end
		end
	end
	local out = {}
	for _, f in ipairs(FROM) do
		local g = groups[f.id]
		if g then
			g.is, g.sorted = f, {}
			for _, piece in pairs(g.pieces) do table.insert(g.sorted, piece) end
			local function size(p) return p.flat + p.rating * (worth > 0 and worth or 1) + (p.times - 1) * 100 end
			table.sort(g.sorted, function (a, b) if size(a) ~= size(b) then return size(a) > size(b) end return a.slot < b.slot end)
			table.insert(out, g)
		end
	end
	for _, line in ipairs(own) do table.insert(out, line) end
	-- A stat with a worth: each source has its share of it, by its plain number. What multiplies the rest shares what multiplying added, so that all of them add up to the total.
	local is, w = worthOf(r, v)
	local each = is and is / v[1]
	return out, function (sum)
		local words, added = {}, sum.flat + sum.rating * worth
		local rating = sum.rating > 0 and color(GRAY, " (" .. num(sum.rating) .. " rating)") or ""
		if math.abs(added) >= 0.005 then table.insert(words, each and both(added * each, w, added, true) or plus(added) .. num(added, 2) .. unit .. rating) end
		local percent = (sum.times - 1) * 100
		if math.abs(percent) >= 0.005 then
			if each and sum.times > 0 and whole.times > 0 and math.abs(math.log(whole.times)) > 0.0001 then
				local part = (v[1] - v[1] / whole.times) * math.log(sum.times) / math.log(whole.times) * each
				table.insert(words, plus(part) .. num(part, w.unit == " DPS" and 1 or 2) .. w.unit .. color(GRAY, " (x" .. num(sum.times, 2) .. ")"))
			else
				table.insert(words, plus(percent) .. num(percent, 2) .. "%")
			end
		end
		if sum.toward then table.insert(words, plus(sum.toward) .. num(sum.toward, 2) .. (cap and cap[1][2] or "%") .. color(GRAY, " toward the cap")) end
		return table.concat(words, ", ")
	end
end
J.StatsBreakdown = breakdown -- tools/stats_test.lua

local function statTooltip(row, r, v)
	GameTooltip:SetOwner(row, "ANCHOR_CURSOR")
	GameTooltip:SetText(r.title and r.title(state.stats) or r.name, 1, 0.82, 0)
	GameTooltip:AddLine(r.tip, 1, 1, 1, 1)
	local worth, w = worthOf(r, v)
	if worth then GameTooltip:AddLine(w.tell(worth, v), 1, 1, 1, 1) end
	if r.rating and not r.points and (v[2] or 0) > 0 then GameTooltip:AddLine(num(v[2]) .. " rating of yours is worth " .. pct(v[3]) .. ".", 1, 1, 1, 1) end
	if r.kind == "speed" then GameTooltip:AddLine("Now " .. num(v[2]) .. "% of it: " .. num(v[1], 1) .. " yards per second.", 1, 1, 1, 1) end
	GameTooltip:AddDoubleLine("Total", total(r, v), 0.8, 0.8, 0.8, 1, 1, 1)
	local cap = capOf(r, v)
	if cap then
		local _, done = capText(cap[1], cap[2])
		GameTooltip:AddLine("At " .. num(cap[2][2], cap[1][2] == "%" and 2 or 1) .. cap[1][2] .. ", " .. cap[1][3] .. ".", done and 0.25 or 0.6, done and 1 or 0.6, done and 0.25 or 0.6, 1)
		if r.key == "shit" and state.caps.hitSpell then GameTooltip:AddLine("Counts your talents for " .. (GetSpellInfo(state.caps.hitSpell[1]) or "your spells") .. ".", 0.6, 0.6, 0.6, 1) end
	end
	local _, most = maximumOf(r, v)
	if most then
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine("Maximum", 1, 0.82, 0)
		for _, line in ipairs(most) do
			GameTooltip:AddLine(line[1], 1, 1, 1, 1)
			if line[2] then GameTooltip:AddLine(line[2], 0.6, 0.6, 0.6, 1) end
		end
	end
	local list = state.sources[r.key]
	if type(list) == "table" then
		local groups, amount = breakdown(r, v, list)
		if #groups > 0 then GameTooltip:AddLine(" ") end
		for _, g in ipairs(groups) do
			GameTooltip:AddDoubleLine("|T" .. (groupIcon(g.is) or "") .. ":12|t " .. g.is.name, amount(g), 1, 0.82, 0, 1, 1, 1)
		end
	end
	GameTooltip:Show()
end

-- Fills a bar of that width and gives its words. A cap that is passed fills the whole bar, with its parts in proportion.
local function showCap(bar, cap, width)
	bar.cap = cap
	local _, need = capNumbers(cap[2])
	local shares, sum = capShares(cap), 0
	for _, g in ipairs(FROM) do sum = sum + math.max(0, shares[g.id]) end
	local full, x = math.max(sum, need, 0.01), 0
	for i, b in ipairs(bar.parts) do
		local w = math.max(0, shares[b.part]) / full * width
		J.SetShown(b, w >= 0.5)
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", bar, "TOPLEFT", x, 0)
		b:SetWidth(math.max(1, w))
		x = x + w
	end
	return (capText(cap[1], cap[2]))
end

-- Hovering a stat's row (row.r, row.v) shows its numbers, and where they come from once the server has said so.
local function hoverStat(row, extra)
	local r = row.r
	local function show()
		statTooltip(row, r, row.v)
		if extra then
			GameTooltip:AddLine(extra, 0.6, 0.6, 0.6, 1)
			GameTooltip:Show()
		end
	end
	show()
	loadSources(r.key, function () if row:IsVisible() and row.r == r and GameTooltip:IsOwned(row) then show() end end)
end

-----------------------------------------
-- the pinned stats: those ticked in the list, whatever the Filter hides (on the Equipment page)

-- Returns draw(width, top), which gives the card's height.
local function buildPins(content)
	local card = createCard(content, "Pinned Stats")
	local empty = text(card, "GameFontDisableSmall")
	empty:SetPoint("TOPLEFT", card, "TOPLEFT", 12, -30)
	empty:SetText("Tick a stat in Attributes to pin it here.")
	local all = J.CreateButton(card, "All Attributes", 110, 20)
	all:SetPoint("TOPRIGHT", card, "TOPRIGHT", -8, -6)
	all:SetScript("OnClick", function ()
		PlaySound("igMainMenuOptionCheckBoxOn")
		J.OpenTab("stats")
	end)
	J.SetTooltip(all, "Every stat of your character, and where each comes from. Tick one there to pin it here.")
	local cells = J.CreatePool(function ()
		local b = CreateFrame("Button", nil, card)
		b.name = text(b)
		b.name:SetPoint("TOPLEFT", b, "TOPLEFT", 4, -3)
		b.value = text(b, nil, "RIGHT")
		b.value:SetPoint("TOPRIGHT", b, "TOPRIGHT", -4, -3)
		b.bar = createBar(b, "RightButtonUp")
		b.bar:SetPoint("TOPLEFT", b, "TOPLEFT", 4, -18)
		b.bar:SetPoint("RIGHT", b, "RIGHT", -4, 0)
		b.words = text(b)
		b.words:SetPoint("TOPLEFT", b, "TOPLEFT", 4, -26)
		b.words:SetHeight(12)
		b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
		b:RegisterForClicks("RightButtonUp")
		b:SetScript("OnClick", function (self)
			PlaySound("igMainMenuOptionCheckBoxOff")
			GameTooltip:Hide()
			saved().pins[self.r.key] = nil
			renderAll()
		end)
		b:SetScript("OnEnter", function (self) hoverStat(self, "Right-click to unpin.") end)
		b:SetScript("OnLeave", function () GameTooltip:Hide() end)
		return b
	end)
	return function (width, top)
		cells:Reset()
		local pinned = {}
		for _, g in ipairs(LIST) do
			for _, r in ipairs(g.rows) do
				local v = saved().pins[r.key] and state.stats and state.stats[r.key]
				if v and #v > 0 then table.insert(pinned, { r = r, v = v, cap = capOf(r, v), name = (r.title and r.title(state.stats) or r.name) .. (g.group == "Against Certain Enemies" and ", Certain Enemies" or "") }) end
			end
		end
		J.SetShown(empty, next(saved().pins) == nil)
		local columns = width < 780 and 2 or 3
		local each, y = math.floor((width - 16) / columns), 30
		for first = 1, #pinned, columns do
			local tall = 18
			for i = 0, columns - 1 do
				local p = pinned[first + i]
				if p then
					local b = cells:Get()
					b.r, b.v = p.r, p.v
					b:ClearAllPoints()
					b:SetPoint("TOPLEFT", card, "TOPLEFT", 8 + i * each, -y)
					b:SetSize(each - 8, p.cap and 40 or 18)
					b.name:SetText(p.name)
					b.value:SetText(total(p.r, p.v))
					b.name:SetWidth(math.max(40, each - 28 - (b.value:GetStringWidth() or 0)))
					b.name:SetHeight(12)
					b.words:SetWidth(each - 16)
					J.SetShown(b.bar, p.cap ~= nil)
					b.words:SetText(p.cap and showCap(b.bar, p.cap, each - 16) or "")
					if p.cap then tall = 40 end
				end
			end
			y = y + tall
		end
		card.y = math.max(y, 42)
		card:ClearAllPoints()
		card:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -top)
		card:SetWidth(width)
		return card:Finish()
	end
end

-- The title bar's Filter: which stats and which sections. An entry is { stat, its values, its section }.
local cats = {
	{ key = "zero", text = "Stats you don't have", section = "Show", default = false, test = function (e) return not has(e.r, e.v) end, tip = "Every stat there is, also those you have nothing in." },
	{ key = "stock", text = "Stats the game shows", section = "Show", test = function (e) return not e.r.hidden end },
	{ key = "hidden", text = "Stats the game hides", section = "Show", test = function (e) return e.r.hidden end },
}
for i, g in ipairs(LIST) do table.insert(cats, { key = "group" .. i, text = g.group, section = "Sections", test = function (e) return e.group == g end }) end
J.UseFilter("stats", cats)

-- parent: the frame the list's card stands on. Returns draw(width, top), which gives where the card ends.
local function buildList(parent)
	local card = createCard(parent)
	local content = CreateFrame("Frame", nil, card)
	content:SetPoint("TOPLEFT", card, "TOPLEFT", 8, -6)
	content:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -8, 6)
	local title = text(content, "GameFontNormalLarge")
	title:SetText("All Stats")
	local count = text(content, "GameFontDisableSmall")
	count:SetPoint("LEFT", title, "RIGHT", 10, -1)
	local search = J.CreateEditBox(content, 150)
	search:SetScript("OnTextChanged", function () J.Debounce("tofu-stats-search", 0.15, renderAll) end)
	J.SetTooltip(search, "Search the stats by name.")
	local function closed() return saved().closed end
	local fold = J.CreateFoldButton(content, function () return next(closed()) == nil end, function (open)
		saved().closed = {}
		if not open then for _, g in ipairs(LIST) do saved().closed[g.group] = true end end
		renderAll()
	end)
	local titles = {}
	for i, label in ipairs({ "Stat", "Total", "Cap" }) do
		titles[i] = text(content, "GameFontNormalSmall")
		titles[i]:SetText(label)
	end
	local legend = text(content, "GameFontDisableSmall")
	legend:SetText(color(GOLD, "*") .. " not in the game's own character window. Tick a stat to pin it above. Click it for what it comes from. A gray Max is a limit, not a goal.")

	local heads = J.CreatePool(function ()
		local b = CreateFrame("Button", nil, content)
		b:SetHeight(22)
		b.caret = b:CreateTexture(nil, "ARTWORK")
		b.caret:SetSize(J.CARET_SIZE, J.CARET_SIZE)
		b.caret:SetPoint("LEFT", b, "LEFT", 2, 0)
		b.name = text(b, "GameFontNormal")
		b.name:SetPoint("LEFT", b.caret, "RIGHT", 5, 0)
		b.count = text(b, "GameFontDisableSmall")
		b.count:SetPoint("LEFT", b.name, "RIGHT", 8, 0)
		b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
		b:SetScript("OnClick", function (self)
			PlaySound("igMainMenuOptionCheckBoxOn")
			closed()[self.group] = not closed()[self.group] or nil
			renderAll()
		end)
		return b
	end)
	local rows = J.CreatePool(function ()
		local b = CreateFrame("Button", nil, content)
		b.cells = {}
		for i = 1, 3 do b.cells[i] = text(b) end
		b.caret = b:CreateTexture(nil, "ARTWORK")
		b.caret:SetSize(J.CARET_SIZE, J.CARET_SIZE)
		b.caret:SetPoint("LEFT", b, "LEFT", 25, 0)
		b.bar = createBar(b, "LeftButtonUp")
		b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
		b:SetScript("OnEnter", function (self) hoverStat(self, state.opened[self.r.key] and "Click to close what it comes from." or "Click to list what it comes from.") end)
		b:SetScript("OnClick", function (self)
			local key = self.r.key
			PlaySound("igMainMenuOptionCheckBoxOn")
			state.opened[key] = not state.opened[key] or nil
			state.listed[key] = state.sources[key] or nil
			loadOpened()
			renderAll()
		end)
		b.pin = J.CreateCheck(b)
		b.pin:SetSize(20, 20)
		b.pin:SetPoint("LEFT", b, "LEFT", 2, 0)
		b.pin:SetScript("OnClick", function (self)
			PlaySound(self:GetChecked() and "igMainMenuOptionCheckBoxOn" or "igMainMenuOptionCheckBoxOff")
			saved().pins[b.r.key] = self:GetChecked() and true or nil
			tellPin()
			renderAll()
		end)
		J.SetTooltip(b.pin, "Shows this stat in Pinned Stats, on the Equipment page.")
		b:SetScript("OnLeave", function () GameTooltip:Hide() end)
		return b
	end)

	-- What an opened stat comes from: a line for each group, and under an opened one its pieces of gear, talents, and buffs, each with the hover of the real thing.
	local lines = J.CreatePool(function ()
		local b = CreateFrame("Button", nil, content)
		b:SetHeight(SOURCE_HEIGHT)
		b.rule = b:CreateTexture(nil, "BACKGROUND")
		b.rule:SetTexture(0.75, 0.62, 0.35, 0.3)
		b.rule:SetHeight(1)
		b.rule:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
		b.rule:SetPoint("TOPRIGHT", b, "TOPRIGHT", 0, 0)
		b.caret = b:CreateTexture(nil, "ARTWORK")
		b.caret:SetSize(J.CARET_SIZE, J.CARET_SIZE)
		b.caret:SetPoint("LEFT", b, "LEFT", 2, 0)
		b.swatch = b:CreateTexture(nil, "ARTWORK")
		b.swatch:SetSize(8, 8)
		b.swatch:SetPoint("LEFT", b, "LEFT", 37, 0)
		b.icon = b:CreateTexture(nil, "ARTWORK")
		b.icon:SetSize(14, 14)
		b.icon:SetPoint("LEFT", b, "LEFT", 18, 0)
		b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		b.name = text(b)
		b.name:SetHeight(12)
		b.amount = text(b)
		b.amount:SetHeight(12)
		b.glow = J.CreateHighlight(b)
		b:SetScript("OnEnter", function (self) if self.tip then self.tip(self) end end)
		b:SetScript("OnLeave", function () GameTooltip:Hide() end)
		b:SetScript("OnClick", function (self)
			if self.fold and not IsModifiedClick() then
				PlaySound("igMainMenuOptionCheckBoxOn")
				state.unfolded[self.fold] = not state.unfolded[self.fold] or nil
				GameTooltip:Hide()
				renderAll()
			elseif self.click then
				self.click()
			end
		end)
		return b
	end)
	-- l: { name, amount, indent, fold = its key in state.unfolded, rgb = a group's color in the caps' bars, icon, tip, click, rule }.
	local function drawLine(width, y, l)
		local b = lines:Get()
		b.fold, b.tip, b.click = l.fold, l.tip, l.click
		local x = NAME_AT + (l.indent or 0) * 18
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", content, "TOPLEFT", x, -y)
		b:SetWidth(width - x)
		J.SetShown(b.rule, l.rule)
		J.SetShown(b.caret, l.fold ~= nil)
		if l.fold then J.SetCaret(b.caret, state.unfolded[l.fold]) end
		J.SetShown(b.swatch, l.rgb ~= nil)
		if l.rgb then b.swatch:SetTexture(l.rgb[1], l.rgb[2], l.rgb[3], 1) end
		J.SetShown(b.icon, l.icon ~= nil)
		if l.icon then b.icon:SetTexture(l.icon) end
		local at, amount = l.rgb and 50 or l.icon and 37 or 19, 6 + COLUMNS[2] * width - x
		b.name:ClearAllPoints()
		b.name:SetPoint("LEFT", b, "LEFT", at, 0)
		b.name:SetWidth(amount - at - 8)
		b.name:SetText(l.name)
		b.amount:ClearAllPoints()
		b.amount:SetPoint("LEFT", b, "LEFT", amount, 0)
		b.amount:SetWidth(width - x - amount - 4)
		b.amount:SetText(l.amount or "")
		local live = l.fold ~= nil or l.tip ~= nil
		J.SetShown(b.glow, live)
		b:EnableMouse(live)
		return y + SOURCE_HEIGHT
	end
	-- A talent, a buff, or a part of a piece; a line of the caps can name several buffs of which one is enough.
	local function drawSource(width, y, indent, line, amount)
		if line.from then
			local from = line.from
			return drawLine(width, y, { name = from.name, amount = amount(line), indent = indent, icon = from.icon, tip = from.tip, click = from.click })
		end
		if type(line[1]) == "string" then return drawLine(width, y, { name = line[1], amount = line[2] .. color(GRAY, " toward the cap"), indent = indent }) end
		for k, from in ipairs(line[1]) do
			y = drawLine(width, y, { name = from.name, amount = k > 1 and color(GRAY, "or this instead") or line[2] .. color(GRAY, line.assumed and " assumed" or line.others and " active now" or " toward the cap"), indent = indent, icon = from.icon, tip = from.tip, click = from.click })
		end
		return y
	end
	local function drawSources(width, y, r, v)
		local list = state.listed[r.key]
		if not list then return drawLine(width, y, { name = color(GRAY, "Loading...") }) + 4 end
		local groups, amount = breakdown(r, v, list)
		for _, g in ipairs(groups) do
			local key = r.key .. "/" .. g.id
			local more = #g.lines + #g.sorted > 0
			y = drawLine(width, y, { name = g.is.name, amount = amount(g), fold = more and key or nil, icon = groupIcon(g.is), rgb = g.is.rgb, rule = true, tip = g.is.tip and function (owner)
				GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
				GameTooltip:SetText(g.is.name, 1, 0.82, 0)
				GameTooltip:AddLine(g.is.tip, 1, 1, 1, 1)
				GameTooltip:Show()
			end })
			if more and state.unfolded[key] then
				for _, piece in ipairs(g.sorted) do
					local from, inside = pieceOf(piece.slot, piece.item), key .. "/" .. piece.slot
					local parts = #piece.lines > 1 or not piece.lines[1].itself
					y = drawLine(width, y, { name = from.name, amount = amount(piece), indent = 1, fold = parts and inside or nil, icon = from.icon, tip = from.tip, click = from.click })
					if parts and state.unfolded[inside] then
						for _, line in ipairs(piece.lines) do y = drawSource(width, y, 2, line, amount) end
					end
				end
				for _, line in ipairs(g.lines) do y = drawSource(width, y, 1, line, amount) end
			end
		end
		if #groups == 0 then y = drawLine(width, y, { name = color(GRAY, "Nothing adds to it.") }) end
		return y + 4
	end

	-- One row: the stat's cells, and its cap when it has one, else its limit.
	local function drawRow(width, y, r, v)
		local cap = capOf(r, v)
		local b = rows:Get()
		b.r, b.v = r, v
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
		b:SetWidth(width)
		local name = r.title and r.title(state.stats) or r.name
		local cells = { name .. (r.hidden and color(GOLD, " *") or ""), total(r, v) }
		local bar = b.bar
		J.SetShown(bar, cap ~= nil)
		b.pin:SetChecked(saved().pins[r.key] and true or false)
		local tall = cap and 28 or 18
		b:SetHeight(tall)
		if cap then
			cells[3] = showCap(bar, cap, width - 14 - COLUMNS[3] * width)
			bar:ClearAllPoints()
			bar:SetPoint("TOPLEFT", b, "TOPLEFT", 6 + COLUMNS[3] * width, -4)
			bar:SetPoint("RIGHT", b, "RIGHT", -8, 0)
		else
			local most = maximumOf(r, v)
			cells[3] = most and color(GRAY, most) or nil
		end
		J.SetCaret(b.caret, state.opened[r.key])
		local lit = has(r, v)
		for i, cell in ipairs(b.cells) do
			cell:ClearAllPoints()
			if i == 3 then cell:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 6 + COLUMNS[3] * width, 2) else cell:SetPoint("LEFT", b, "LEFT", (i == 1 and NAME_AT or 6) + COLUMNS[i] * width, 0) end
			cell:SetWidth(((COLUMNS[i + 1] or 1) - COLUMNS[i]) * width - (i == 1 and NAME_AT or i == 3 and 14 or 6))
			cell:SetHeight(12)
			cell:SetText(cells[i] or "")
			if lit then cell:SetTextColor(1, 1, 1) else cell:SetTextColor(0.5, 0.5, 0.5) end
		end
		return y + tall
	end

	return function (outer, top)
		local width, y = outer - 16, 0
		heads:Reset()
		rows:Reset()
		lines:Reset()
		title:ClearAllPoints()
		title:SetPoint("TOPLEFT", content, "TOPLEFT", 4, -(y + 5))
		fold:ClearAllPoints()
		fold:SetPoint("TOPRIGHT", content, "TOPRIGHT", -4, -y)
		fold:Update()
		search:ClearAllPoints()
		search:SetPoint("RIGHT", fold, "LEFT", -8, 0)
		y = y + 30
		for i, t in ipairs(titles) do
			t:ClearAllPoints()
			t:SetPoint("TOPLEFT", content, "TOPLEFT", (i == 1 and NAME_AT or 6) + COLUMNS[i] * width, -y)
		end
		y = y + 16
		local shown, total = 0, 0
		if state.stats then
			local want = (search:GetText() or ""):lower()
			local passes = J.FilterTest("stats")
			for _, g in ipairs(LIST) do
				local found = {}
				for _, r in ipairs(g.rows) do
					local v = state.stats[r.key]
					if v and #v > 0 then
						total = total + 1
						local name = r.title and r.title(state.stats) or r.name
						if passes({ r = r, v = v, group = g }) and (want == "" or (name .. " " .. g.group):lower():find(want, 1, true)) then table.insert(found, { r = r, v = v }) end
					end
				end
				if #found > 0 then
					shown = shown + #found
					-- A search looks into closed sections too.
					local open = want ~= "" or not closed()[g.group]
					local h = heads:Get()
					h.group = g.group
					h:ClearAllPoints()
					h:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -(y + 4))
					h:SetWidth(width)
					h.name:SetText(g.group)
					h.count:SetText(open and "" or #found .. (#found == 1 and " stat" or " stats"))
					J.SetCaret(h.caret, open)
					y = y + 28
					for _, f in ipairs(open and found or {}) do
						y = drawRow(width, y, f.r, f.v)
						if state.opened[f.r.key] then y = drawSources(width, y, f.r, f.v) end
					end
				end
			end
		end
		count:SetText(state.stats and shown .. " of " .. total or "")
		J.SetShown(legend, shown > 0)
		legend:ClearAllPoints()
		legend:SetPoint("TOPLEFT", content, "TOPLEFT", 6, -(y + 10))
		legend:SetWidth(width - 12)
		card:ClearAllPoints()
		card:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -top)
		card:SetSize(outer, y + 40)
		return top + y + 44
	end
end

-----------------------------------------
-- the page

-- The menu of what the numbers are worked out against, and from which side. changed(): something else was picked.
function targetMenu(changed)
	local s = saved()
	local items = { { text = "Against", isTitle = true, notCheckable = true } }
	for _, t in ipairs(TARGETS) do
		table.insert(items, { text = t.text, checked = s.target == t.key, tooltipTitle = t.text, tooltipText = t.tip, func = function ()
			s.target = t.key
			CloseDropDownMenus()
			changed()
		end })
	end
	table.insert(items, { text = "Attacking From", isTitle = true, notCheckable = true })
	for _, side in ipairs({ { true, "Behind", "Nothing can parry or block, and players can't dodge." }, { false, "Front", "Creatures and players can also parry and block." } }) do
		table.insert(items, { text = side[2], checked = s.behind == side[1], tooltipTitle = side[2], tooltipText = side[3], func = function ()
			s.behind = side[1]
			CloseDropDownMenus()
			changed()
		end })
	end
	return items
end
function targetText()
	local s, name = saved(), ""
	for _, t in ipairs(TARGETS) do if t.key == s.target then name = t.text end end
	return "Against: " .. name .. ", " .. (s.behind and "Behind" or "Front")
end

-- What the Equipment page (TofuTryGear.lua) takes from here: the cards, the pins, the target, the abilities, and how a stat is written.
local statByKey = {}
for _, g in ipairs(LIST) do for _, r in ipairs(g.rows) do statByKey[r.key] = r end end
J.StatsShared = {
	buildCards = buildCards, buildPins = buildPins, loadAll = loadAll, loadTarget = loadTarget, tellPin = tellPin,
	addPage = function (frame, draw) table.insert(pages, { frame = frame, draw = draw }) end, -- draw() at every change, while frame is on the screen
	leave = function () if picker then picker:Hide() end if partsPanel then partsPanel:Hide() end end,
	saved = saved, targetFields = targetFields, targetMenu = targetMenu, targetText = targetText, caps = CAPS, num = num, pct = pct,
	abilities = function () return state.abilities end, -- nil until loadAbilities is answered
	loadAbilities = loadAbilities, -- fires STATS_ABILITIES
	forgetAbilities = function () state.abilities = nil end,
	stat = function (key) return statByKey[key] end,
	show = function (r, value) return SHOW[r.kind](r, { value }) end,
}

local function build(p)
	local body = CreateFrame("Frame", nil, p)
	body:SetAllPoints(p)
	local status = text(p, "GameFontNormalLarge", "CENTER")
	status:SetPoint("CENTER", p, "CENTER", 0, 20)
	status:SetWidth(560)

	local who = text(body, "GameFontHighlight")
	who:SetHeight(14)
	who:SetPoint("TOPLEFT", body, "TOPLEFT", 8, -8)
	local gear = CreateFrame("Frame", nil, body)
	gear:SetPoint("LEFT", who, "RIGHT", 14, 0)
	gear:SetHeight(16)
	gear:EnableMouse(true)
	gear.text = text(gear)
	gear.text:SetPoint("LEFT", gear, "LEFT", 0, 0)
	J.SetTooltip(gear, J.GearScoreTooltip)

	local about = text(body, "GameFontDisableSmall", "RIGHT")
	about:SetPoint("TOPRIGHT", body, "TOPRIGHT", -8, -9)
	about:SetText("Caps are for a raid boss")
	local raid = J.CreateCheck(body, "Assume Raid Buffs")
	raid:SetPoint("RIGHT", about, "LEFT", -128, 0)
	raid:SetScript("OnClick", function (self)
		PlaySound(self:GetChecked() and "igMainMenuOptionCheckBoxOn" or "igMainMenuOptionCheckBoxOff")
		saved().raid = self:GetChecked() and true or false
		if partsPanel then partsPanel:Hide() end
		renderAll()
	end)
	J.SetTooltip(raid, function (tooltip)
		tooltip:SetText("Assume Raid Buffs", 1, 0.82, 0)
		tooltip:AddLine("Caps count the raid buffs you are missing. Your other numbers stay as they are now.", 1, 1, 1, 1)
	end)

	local area = J.CreateScrollArea(body)
	area:SetPoint("TOPLEFT", body, "TOPLEFT", 4, -34)
	area:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", -26, 4)
	local content = area.content
	local note = text(content, "GameFontHighlight")
	note:SetPoint("TOPLEFT", content, "TOPLEFT", 8, -14)
	local drawList = buildList(content)

	local function draw()
		if not J.serverReady then
			body:Hide()
			status:SetText(J.noServer and "The Journal's server part isn't answering." or "Loading...")
			status:Show()
			return
		end
		status:Hide()
		body:Show()
		who:SetText((UnitPVPName and UnitPVPName("player") or UnitName("player")) or "")
		gear.text:SetText(J.GearScoreText("player"))
		gear:SetWidth(math.max(10, gear.text:GetStringWidth() or 10))
		-- A long title gives way to the scores and the controls at the right.
		who:SetWidth(0)
		who:SetWidth(math.min((who:GetStringWidth() or 0) + 2, math.max(80, body:GetWidth() - gear:GetWidth() - 360)))
		raid:SetChecked(saved().raid)
		local width = math.max(300, content:GetWidth())
		note:SetText(state.failed and color(RED, "The stats couldn't be loaded. Try again in a moment.") or "")
		area:SetContentHeight(drawList(width, state.failed and 34 or 0))
		-- New numbers for the panel that is open, unless the mouse is in it.
		if partsPanel and partsPanel:IsShown() and not partsPanel:IsMouseOver() and partsPanel.owner:IsVisible() then partsPanel.owner:GetScript("OnEnter")(partsPanel.owner) end
	end
	table.insert(pages, { frame = p, draw = draw })

	p.Open = function ()
		loadAll()
		renderAll()
		tellPin()
	end
	J.On("FILTER_CHANGED", function (scope) if scope == "stats" and p:IsVisible() then renderAll() end end)
	J.On("ITEM_INFO", function () if p:IsVisible() then J.Debounce("tofu-stats-items", 0.3, renderAll) end end)

	-- Everything the numbers depend on, while the page is open.
	local watch = CreateFrame("Frame", nil, p)
	for _, event in ipairs({ "UNIT_AURA", "UNIT_STATS", "UNIT_INVENTORY_CHANGED", "UNIT_ATTACK_POWER", "UNIT_RANGED_ATTACK_POWER", "UNIT_ATTACK_SPEED", "UNIT_MAXHEALTH", "COMBAT_RATING_UPDATE", "PLAYER_TALENT_UPDATE", "ACTIVE_TALENT_GROUP_CHANGED", "GLYPH_ADDED", "GLYPH_REMOVED", "GLYPH_UPDATED", "UPDATE_SHAPESHIFT_FORM", "PLAYER_LEVEL_UP", "SKILL_LINES_CHANGED", "SPELLS_CHANGED" }) do watch:RegisterEvent(event) end
	watch:SetScript("OnEvent", function (_, event, unit)
		if event == "SPELLS_CHANGED" or event == "PLAYER_TALENT_UPDATE" or event == "ACTIVE_TALENT_GROUP_CHANGED" then state.abilities = nil end
		if not p:IsVisible() or not J.serverReady then return end
		if event:find("^UNIT_") and unit ~= "player" then return end
		-- Buffs come and go all the time in a fight: ask less often there.
		if watch.waiting then return end
		watch.waiting = true
		J.After(InCombatLockdown() and 2 or 0.5, function ()
			watch.waiting = nil
			if p:IsVisible() and J.serverReady then
				loadAll()
				renderAll()
			end
		end)
	end)

	J.On("READY", function () if p:IsVisible() then p.Open() end end)
	J.On("NO_SERVER", function () if p:IsVisible() then renderAll() end end)
end

Journal.TofuTab("stats", {
	enabled = true,
	icon = ICONS .. "INV_Misc_Spyglass_02",
	build = build,
	onShow = function (p) if p.Open then p.Open() end end,
	onHide = function ()
		J.StatsShared.leave()
	end,
})

-----------------------------------------
-- the buttons on the game's character window

local function windowButton(name, parent, size, icon, title, tip, key)
	local b = CreateFrame("Button", name, parent)
	b:SetSize(size, size)
	b:SetFrameLevel(parent:GetFrameLevel() + 5)
	local t = b:CreateTexture(nil, "ARTWORK")
	t:SetPoint("TOPLEFT", b, "TOPLEFT", 2, -2)
	t:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -2, 2)
	t:SetTexture(ICONS .. icon)
	t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	b:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 8 })
	b:SetBackdropBorderColor(0.75, 0.62, 0.35, 1)
	b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
	b:SetScript("OnClick", function ()
		PlaySound("igCharacterInfoTab")
		J.ToggleSection(key)
	end)
	J.SetTooltip(b, function (tooltip)
		tooltip:SetText(title, 1, 0.82, 0)
		tooltip:AddLine(tip, 1, 1, 1, 1)
	end)
	return b
end

if PaperDollFrame and MagicResFrame5 then
	windowButton("JournalStatsButton", PaperDollFrame, 28, "INV_Misc_Spyglass_02", "Attributes", "Opens every stat of your character in the Journal, with its caps and where it comes from.", "stats"):SetPoint("TOP", MagicResFrame5, "BOTTOM", 0, -14)
end
if PlayerTitleFrame then
	-- At the left end of the title dropdown (its art starts 16 pixels in), so it hides with it when the character has no title.
	windowButton("JournalTitlesButton", PlayerTitleFrame, 16, "INV_Scroll_11", "Titles", "Opens the Titles page of the Journal.", "titles"):SetPoint("RIGHT", PlayerTitleFrame, "LEFT", 15, 9)
end

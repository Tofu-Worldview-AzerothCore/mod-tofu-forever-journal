-- What each spell of a class is for and how it works, and the level it is first learned at, for the Spellbook page (TofuSpells.lua, claude/cj/character.md; the cards are Chris's, 2026-12-31). A spell stands on one card, or on two when it is truly two things: Holy Nova hurts and heals. Its level is the same on both. A spell that isn't here stands on Passives & Other, without a level. To move a spell, move its "Name=level" to another line of its class.
--
-- The lines, "<card>.<how>": a card is what the spell is for (J.SPELL_TYPES), and how is one of J.SPELL_WAYS. A buff that lasts five minutes or less is a cooldown, and so is a summon that goes again; Pets has only those that stay. Taunts are defensive casts, and what stops, slows, weakens, or knocks back an enemy is utility.control.
--
--   J.SPELL_TYPES, J.SPELL_WAYS    { key, name, icon, tip }, in the order shown
--   J.SpellPlaces(name, class)     where it stands, a list of { type's key, way's key }, and its level; nil for a spell not listed
--   J.SpellForm(name, class)       cat or bear, for what a druid can use in that form alone (J.SPELL_FORMS)
--   J.GeneralGroup(name, rank)     the card of the General tab it stands on: standard, professions, riding, or racials (other, for the status buffs, and basic are TofuSpells.lua's own)

local J = Journal

local ICONS = "Interface\\Icons\\"
J.SPELL_TYPES = {
	{ key = "offensive", name = "Offensive", icon = ICONS .. "INV_Sword_04", tip = "Does damage, or makes you or your friends do more of it." },
	{ key = "defensive", name = "Defensive", icon = ICONS .. "INV_Shield_06", tip = "Keeps you or your friends from harm. Taunts are here too." },
	{ key = "healing", name = "Healing", icon = ICONS .. "Spell_Holy_FlashHeal", tip = "Heals, makes heals stronger, and brings back the dead." },
	{ key = "utility", name = "Utility", icon = ICONS .. "Ability_Rogue_Sprint", tip = "Movement, travel, supplies, getting mana back, taking harmful effects away, and holding or weakening enemies." },
	{ key = "pets", name = "Pets", icon = ICONS .. "Ability_Hunter_BeastCall", tip = "Pets and demons that stay with you. One that goes again is a cooldown." },
	{ key = "other", name = "Passives & Other", icon = ICONS .. "INV_Misc_Book_09", tip = "What always works, and the rest." },
}
J.SPELL_WAYS = {
	{ key = "casts", name = "Casts", icon = ICONS .. "Spell_Fire_FlameBolt" },
	{ key = "cooldowns", name = "Cooldowns", icon = ICONS .. "INV_Misc_PocketWatch_01", tip = "Used now and then: long cooldowns, summons that go again, and buffs of five minutes or less." },
	{ key = "buffs", name = "Buffs", icon = ICONS .. "Spell_Holy_WordFortitude", tip = "Lasts longer than five minutes, or until you end it." },
	{ key = "control", name = "Control & Debuffs", icon = ICONS .. "Spell_Nature_Polymorph", tip = "Stops, slows, weakens, or knocks back an enemy." },
	{ key = "other", name = "Other", icon = ICONS .. "INV_Misc_Book_09" },
	{ key = "passives", name = "Passives", icon = ICONS .. "INV_Misc_Book_11", tip = "Always works." },
}
J.SPELL_FORMS = {
	cat = { order = 1, name = "Cat Form", icon = ICONS .. "Ability_Druid_CatForm", tip = "What you can use only as a cat." },
	bear = { order = 2, name = "Bear Form", icon = ICONS .. "Ability_Racial_BearForm", tip = "What you can use only as a bear." },
}

local SPELLS = {
	MAGE = {
		["offensive.casts"] = "Arcane Barrage=60|Arcane Blast=64|Arcane Explosion=14|Arcane Missiles=8|Blizzard=20|Cone of Cold=26|Fire Blast=6|Fireball=1|Flamestrike=16|Frostbolt=4|Frostfire Bolt=75|Ice Lance=66|Living Bomb=60|Pyroblast=20|Scorch=22",
		["offensive.cooldowns"] = "Arcane Power=40|Combustion=40|Icy Veins=20|Mirror Image=80|Presence of Mind=30|Summon Water Elemental=50",
		["offensive.buffs"] = "Arcane Brilliance=56|Arcane Intellect=1|Dalaran Brilliance=80|Dalaran Intellect=80|Focus Magic=20|Molten Armor=62",
		["defensive.cooldowns"] = "Fire Ward=20|Frost Ward=22|Ice Barrier=40|Ice Block=30|Invisibility=68|Mana Shield=20",
		["defensive.buffs"] = "Amplify Magic=18|Dampen Magic=12|Frost Armor=1|Ice Armor=30|Mage Armor=34",
		["utility.casts"] = "Blink=20|Conjure Food=6|Conjure Mana Gem=28|Conjure Refreshment=75|Conjure Water=4|Portal: Dalaran=74|Portal: Darnassus=50|Portal: Exodar=40|Portal: Ironforge=40|Portal: Orgrimmar=40|Portal: Shattrath=65|Portal: Silvermoon=40|Portal: Stonard=35|Portal: Stormwind=40|Portal: Theramore=35|Portal: Thunder Bluff=50|Portal: Undercity=40|Remove Curse=18|Ritual of Refreshment=70|Spellsteal=70|Teleport: Dalaran=71|Teleport: Darnassus=30|Teleport: Exodar=20|Teleport: Ironforge=20|Teleport: Orgrimmar=20|Teleport: Shattrath=60|Teleport: Silvermoon=20|Teleport: Stonard=20|Teleport: Stormwind=20|Teleport: Theramore=20|Teleport: Thunder Bluff=30|Teleport: Undercity=20",
		["utility.cooldowns"] = "Cold Snap=30|Evocation=20|Slow Fall=12",
		["utility.buffs"] = "Mage Armor=34",
		["utility.control"] = "Blast Wave=30|Cone of Cold=26|Counterspell=24|Deep Freeze=60|Dragon's Breath=50|Frost Nova=10|Polymorph=8|Slow=50",
	},
	WARRIOR = {
		["offensive.casts"] = "Bloodthirst=40|Cleave=20|Devastate=50|Execute=24|Heroic Strike=1|Heroic Throw=80|Mortal Strike=40|Overpower=12|Rend=4|Revenge=14|Shield Slam=40|Slam=30|Thunder Clap=6|Victory Rush=6|Whirlwind=36",
		["offensive.cooldowns"] = "Battle Shout=1|Bladestorm=60|Death Wish=30|Recklessness=50|Retaliation=20|Shattering Throw=71|Sweeping Strikes=30",
		["offensive.buffs"] = "Battle Stance=1|Berserker Stance=30",
		["defensive.casts"] = "Challenging Shout=26|Intervene=70|Mocking Blow=16|Taunt=10",
		["defensive.cooldowns"] = "Commanding Shout=68|Shield Block=16|Shield Wall=28|Spell Reflection=64",
		["defensive.buffs"] = "Defensive Stance=10|Vigilance=40",
		["healing.cooldowns"] = "Enraged Regeneration=75|Last Stand=20",
		["utility.casts"] = "Charge=4|Heroic Fury=50|Intercept=30|Intervene=70",
		["utility.cooldowns"] = "Berserker Rage=32|Bloodrage=10",
		["utility.control"] = "Concussion Blow=30|Demoralizing Shout=14|Disarm=18|Hamstring=8|Intimidating Shout=22|Piercing Howl=20|Pummel=38|Shield Bash=12|Shockwave=60|Sunder Armor=10|Thunder Clap=6",
	},
	ROGUE = {
		["offensive.casts"] = "Ambush=18|Backstab=4|Deadly Throw=64|Envenom=62|Eviscerate=1|Fan of Knives=80|Garrote=14|Ghostly Strike=20|Hemorrhage=30|Mutilate=50|Riposte=20|Rupture=20|Shiv=70|Sinister Strike=1",
		["offensive.cooldowns"] = "Adrenaline Rush=40|Blade Flurry=30|Cold Blood=30|Hunger For Blood=60|Killing Spree=60|Premeditation=40|Shadow Dance=60|Slice and Dice=10",
		["defensive.casts"] = "Feint=16",
		["defensive.cooldowns"] = "Cloak of Shadows=66|Evasion=8|Vanish=22",
		["utility.casts"] = "Disarm Trap=30|Distract=22|Pick Lock=16|Pick Pocket=4|Shadowstep=50",
		["utility.cooldowns"] = "Preparation=30|Sprint=10|Tricks of the Trade=75",
		["utility.buffs"] = "Stealth=1",
		["utility.control"] = "Blind=34|Cheap Shot=26|Dismantle=20|Expose Armor=14|Gouge=6|Kick=12|Kidney Shot=30|Sap=10",
	},
	HUNTER = {
		["offensive.casts"] = "Aimed Shot=20|Arcane Shot=6|Auto Shot=1|Black Arrow=50|Chimera Shot=60|Explosive Shot=60|Explosive Trap=34|Immolation Trap=16|Kill Command=66|Kill Shot=71|Mongoose Bite=16|Multi-Shot=18|Raptor Strike=1|Serpent Sting=4|Steady Shot=50|Volley=40",
		["offensive.cooldowns"] = "Bestial Wrath=40|Rapid Fire=26|Snake Trap=68",
		["offensive.buffs"] = "Aspect of the Beast=30|Aspect of the Dragonhawk=74|Aspect of the Hawk=10|Trueshot Aura=40",
		["defensive.casts"] = "Distracting Shot=12|Feign Death=30",
		["defensive.cooldowns"] = "Deterrence=60",
		["defensive.buffs"] = "Aspect of the Dragonhawk=74|Aspect of the Monkey=4|Aspect of the Wild=46",
		["healing.casts"] = "Mend Pet=12",
		["utility.casts"] = "Beast Lore=24|Disengage=20|Eagle Eye=14|Flare=32|Tranquilizing Shot=60",
		["utility.cooldowns"] = "Master's Call=75|Misdirection=70|Readiness=30",
		["utility.buffs"] = "Aspect of the Cheetah=16|Aspect of the Pack=40|Aspect of the Viper=20|Track Beasts=2|Track Demons=32|Track Dragonkin=50|Track Elementals=26|Track Giants=40|Track Hidden=24|Track Humanoids=10|Track Undead=18",
		["utility.control"] = "Concussive Shot=8|Counterattack=30|Freezing Arrow=60|Freezing Trap=20|Frost Trap=28|Hunter's Mark=6|Intimidation=30|Scare Beast=14|Scatter Shot=20|Scorpid Sting=22|Silencing Shot=50|Viper Sting=36|Wing Clip=12|Wyvern Sting=40",
		["pets.casts"] = "Call Pet=10|Call Stabled Pet=80|Dismiss Pet=10|Eyes of the Beast=14|Feed Pet=10|Revive Pet=10|Tame Beast=10",
	},
	PRIEST = {
		["offensive.casts"] = "Devouring Plague=20|Holy Fire=20|Holy Nova=20|Mana Burn=24|Mind Blast=10|Mind Flay=20|Mind Sear=75|Penance=60|Shadow Word: Death=62|Shadow Word: Pain=4|Smite=1|Vampiric Touch=50",
		["offensive.cooldowns"] = "Power Infusion=40|Shadowfiend=66",
		["offensive.buffs"] = "Divine Spirit=30|Inner Fire=12|Prayer of Spirit=60|Shadowform=40",
		["defensive.cooldowns"] = "Dispersion=60|Fade=8|Fear Ward=20|Guardian Spirit=60|Pain Suppression=50|Power Word: Shield=6",
		["defensive.buffs"] = "Inner Fire=12|Power Word: Fortitude=1|Prayer of Fortitude=48|Prayer of Shadow Protection=56|Shadow Protection=30",
		["healing.casts"] = "Binding Heal=64|Circle of Healing=50|Flash Heal=20|Greater Heal=40|Heal=16|Holy Nova=20|Lesser Heal=1|Penance=60|Prayer of Healing=30|Prayer of Mending=68|Renew=8|Resurrection=10",
		["healing.cooldowns"] = "Desperate Prayer=20|Divine Hymn=80|Guardian Spirit=60|Inner Focus=20|Lightwell=40|Power Infusion=40",
		["healing.buffs"] = "Vampiric Embrace=30",
		["utility.casts"] = "Abolish Disease=32|Cure Disease=14|Dispel Magic=18|Mass Dispel=70|Mind Soothe=20|Mind Vision=22",
		["utility.cooldowns"] = "Dispersion=60|Hymn of Hope=80|Levitate=34|Shadowfiend=66",
		["utility.control"] = "Mind Control=30|Psychic Horror=50|Psychic Scream=14|Shackle Undead=20|Silence=30",
	},
	DRUID = {
		["offensive.casts"] = "Claw=20|Ferocious Bite=32|Hurricane=40|Insect Swarm=30|Lacerate=66|Mangle (Bear)=50|Mangle (Cat)=50|Maul=10|Moonfire=4|Rake=24|Ravage=32|Rip=20|Shred=22|Starfire=20|Swipe (Bear)=16|Swipe (Cat)=71|Wrath=1",
		["offensive.cooldowns"] = "Berserk=60|Force of Nature=50|Nature's Swiftness=30|Savage Roar=75|Starfall=60|Tiger's Fury=24",
		["offensive.buffs"] = "Cat Form=20|Gift of the Wild=50|Mark of the Wild=1|Moonkin Form=40|Thorns=6",
		["defensive.casts"] = "Challenging Roar=28|Cower=28|Growl=10",
		["defensive.cooldowns"] = "Barkskin=44",
		["defensive.buffs"] = "Bear Form=10|Dire Bear Form=40|Gift of the Wild=50|Mark of the Wild=1",
		["healing.casts"] = "Healing Touch=1|Lifebloom=64|Nourish=80|Regrowth=12|Rejuvenation=4|Revive=12|Swiftmend=40|Wild Growth=60",
		["healing.cooldowns"] = "Frenzied Regeneration=36|Nature's Swiftness=30|Rebirth=20|Survival Instincts=15|Tranquility=30",
		["healing.buffs"] = "Tree of Life=50",
		["utility.casts"] = "Abolish Poison=26|Cure Poison=14|Feral Charge - Bear=20|Feral Charge - Cat=20|Remove Curse=24|Soothe Animal=22|Teleport: Moonglade=10",
		["utility.cooldowns"] = "Dash=26|Enrage=25|Innervate=40",
		["utility.buffs"] = "Aquatic Form=16|Flight Form=60|Prowl=20|Swift Flight Form=71|Track Humanoids=32|Travel Form=16",
		["utility.control"] = "Bash=14|Cyclone=70|Demoralizing Roar=10|Entangling Roots=8|Faerie Fire=18|Faerie Fire (Feral)=18|Hibernate=18|Maim=62|Nature's Grasp=10|Pounce=36|Typhoon=50",
	},
	PALADIN = {
		["offensive.casts"] = "Avenger's Shield=50|Consecration=20|Crusader Strike=50|Divine Storm=60|Exorcism=20|Hammer of Wrath=44|Hammer of the Righteous=60|Holy Shock=40|Holy Wrath=50|Judgement of Light=4|Judgement of Wisdom=12|Shield of Righteousness=75",
		["offensive.cooldowns"] = "Avenging Wrath=70",
		["offensive.buffs"] = "Blessing of Kings=20|Blessing of Might=4|Greater Blessing of Kings=60|Greater Blessing of Might=52|Retribution Aura=16|Seal of Command=20|Seal of Corruption=66|Seal of Righteousness=1|Seal of Vengeance=64",
		["defensive.casts"] = "Hand of Reckoning=16|Righteous Defense=14",
		["defensive.cooldowns"] = "Aura Mastery=20|Divine Intervention=30|Divine Protection=6|Divine Sacrifice=20|Divine Shield=34|Hand of Protection=10|Hand of Sacrifice=46|Hand of Salvation=26|Holy Shield=40|Sacred Shield=80",
		["defensive.buffs"] = "Blessing of Kings=20|Blessing of Sanctuary=30|Concentration Aura=22|Devotion Aura=1|Fire Resistance Aura=36|Frost Resistance Aura=32|Greater Blessing of Kings=60|Greater Blessing of Sanctuary=60|Righteous Fury=16|Shadow Resistance Aura=28",
		["healing.casts"] = "Flash of Light=20|Holy Light=1|Holy Shock=40|Judgement of Light=4|Redemption=12",
		["healing.cooldowns"] = "Avenging Wrath=70|Beacon of Light=60|Divine Favor=30|Divine Illumination=50|Lay on Hands=10",
		["healing.buffs"] = "Seal of Light=30",
		["utility.casts"] = "Cleanse=42|Judgement of Wisdom=12|Purify=8",
		["utility.cooldowns"] = "Divine Plea=71|Hand of Freedom=18",
		["utility.buffs"] = "Blessing of Wisdom=14|Crusader Aura=62|Greater Blessing of Wisdom=54|Seal of Justice=22|Seal of Wisdom=38|Sense Undead=20",
		["utility.control"] = "Hammer of Justice=8|Judgement of Justice=22|Repentance=40|Turn Evil=24",
	},
	WARLOCK = {
		["offensive.casts"] = "Chaos Bolt=60|Conflagrate=40|Corruption=4|Curse of Agony=8|Curse of Doom=60|Drain Life=14|Drain Soul=10|Haunt=60|Hellfire=30|Immolate=3|Immolation Aura=60|Incinerate=64|Rain of Fire=20|Searing Pain=18|Seed of Corruption=70|Shadow Bolt=1|Shadow Cleave=60|Shadowburn=20|Shadowflame=75|Soul Fire=48|Unstable Affliction=50",
		["offensive.cooldowns"] = "Demonic Empowerment=40|Inferno=50|Metamorphosis=60|Ritual of Doom=60",
		["offensive.buffs"] = "Fel Armor=62",
		["defensive.casts"] = "Challenging Howl=60",
		["defensive.cooldowns"] = "Metamorphosis=60|Shadow Ward=32|Soulshatter=66",
		["defensive.buffs"] = "Demon Armor=20|Demon Skin=1|Soul Link=20",
		["healing.casts"] = "Drain Life=14|Health Funnel=12",
		["healing.buffs"] = "Fel Armor=62",
		["utility.casts"] = "Create Firestone=28|Create Healthstone=10|Create Soulstone=18|Create Spellstone=36|Dark Pact=40|Demon Charge=60|Demonic Circle: Summon=80|Demonic Circle: Teleport=80|Drain Mana=24|Eye of Kilrogg=22|Life Tap=6|Ritual of Souls=68|Ritual of Summoning=20",
		["utility.buffs"] = "Detect Invisibility=26|Sense Demons=24|Unending Breath=16",
		["utility.control"] = "Banish=28|Curse of Exhaustion=30|Curse of Tongues=26|Curse of Weakness=4|Curse of the Elements=32|Death Coil=42|Enslave Demon=30|Fear=8|Howl of Terror=40|Shadowfury=50",
		["pets.casts"] = "Summon Felguard=50|Summon Felhunter=30|Summon Imp=1|Summon Succubus=20|Summon Voidwalker=10",
		["pets.cooldowns"] = "Fel Domination=20",
	},
	SHAMAN = {
		["offensive.casts"] = "Chain Lightning=32|Earth Shock=4|Fire Nova=12|Flame Shock=10|Frost Shock=20|Lava Burst=75|Lava Lash=45|Lightning Bolt=1|Magma Totem=26|Searing Totem=10|Stormstrike=40",
		["offensive.cooldowns"] = "Bloodlust=70|Elemental Mastery=40|Feral Spirit=60|Fire Elemental Totem=68|Flametongue Totem=28|Heroism=70|Nature's Swiftness=30|Strength of Earth Totem=10|Totem of Wrath=50|Windfury Totem=32|Wrath of Air Totem=64",
		["offensive.buffs"] = "Flametongue Weapon=10|Frostbrand Weapon=20|Lightning Shield=8|Rockbiter Weapon=1|Windfury Weapon=30",
		["defensive.cooldowns"] = "Earth Elemental Totem=66|Fire Resistance Totem=28|Frost Resistance Totem=24|Grounding Totem=30|Nature Resistance Totem=30|Shamanistic Rage=50|Stoneclaw Totem=8|Stoneskin Totem=4",
		["healing.casts"] = "Ancestral Spirit=12|Chain Heal=40|Healing Stream Totem=20|Healing Wave=1|Lesser Healing Wave=20|Riptide=60",
		["healing.cooldowns"] = "Nature's Swiftness=30|Reincarnation=30|Tidal Force=20",
		["healing.buffs"] = "Earth Shield=50|Earthliving Weapon=30",
		["utility.casts"] = "Astral Recall=30|Call of the Ancestors=40|Call of the Elements=30|Call of the Spirits=50|Cleanse Spirit=40|Cleansing Totem=38|Cure Toxins=16|Far Sight=26|Purge=12|Sentry Totem=34|Totemic Recall=30|Tremor Totem=18",
		["utility.cooldowns"] = "Mana Spring Totem=26|Mana Tide Totem=40|Shamanistic Rage=50",
		["utility.buffs"] = "Ghost Wolf=16|Water Breathing=22|Water Shield=20|Water Walking=28",
		["utility.control"] = "Earthbind Totem=6|Frost Shock=20|Hex=80|Thunderstorm=60|Wind Shear=16",
	},
	DEATHKNIGHT = {
		["offensive.casts"] = "Blood Boil=58|Blood Strike=55|Corpse Explosion=55|Death Coil=55|Death Strike=56|Death and Decay=60|Frost Strike=55|Heart Strike=55|Howling Blast=60|Icy Touch=55|Obliterate=61|Pestilence=56|Plague Strike=55|Rune Strike=67|Scourge Strike=55|Unholy Blight=55",
		["offensive.cooldowns"] = "Army of the Dead=80|Dancing Rune Weapon=60|Deathchill=55|Ghoul Frenzy=55|Horn of Winter=65|Hysteria=55|Raise Dead=56|Summon Gargoyle=60|Unbreakable Armor=55",
		["offensive.buffs"] = "Blood Presence=55|Unholy Presence=70",
		["defensive.casts"] = "Dark Command=65|Death Grip=55",
		["defensive.cooldowns"] = "Anti-Magic Shell=68|Anti-Magic Zone=55|Bone Shield=55|Icebound Fortitude=62|Lichborne=55|Unbreakable Armor=55",
		["defensive.buffs"] = "Frost Presence=57",
		["healing.casts"] = "Death Strike=56",
		["healing.cooldowns"] = "Death Pact=66|Mark of Blood=55|Rune Tap=55|Vampiric Blood=55",
		["healing.buffs"] = "Blood Presence=55",
		["utility.casts"] = "Death Gate=55",
		["utility.cooldowns"] = "Blood Tap=64|Empower Rune Weapon=75|Raise Ally=72",
		["utility.buffs"] = "Path of Frost=61",
		["utility.control"] = "Chains of Ice=58|Hungering Cold=55|Mind Freeze=57|Strangulate=59",
	},
}
-- What a race gives, whatever the class. Its passives aren't listed.
local RACIALS = {
	["offensive.cooldowns"] = "Berserking|Blood Fury", ["defensive.cooldowns"] = "Stoneform|Will of the Forsaken", ["healing.cooldowns"] = "Cannibalize|Gift of the Naaru",
	["utility.control"] = "Arcane Torrent|War Stomp", ["utility.casts"] = "Escape Artist|Every Man for Himself", ["utility.buffs"] = "Shadowmeld",
}
-- By the forms Spell.dbc asks for (ShapeshiftMask 0x1 cat, 0x90 bear and dire bear); Dash, Savage Roar, and the two passives, Feline Grace and Savage Defense, say it only in their text.
local FORMS = {
	cat = "Claw|Cower|Dash|Feline Grace|Feral Charge - Cat|Ferocious Bite|Maim|Mangle (Cat)|Pounce|Prowl|Rake|Ravage|Rip|Savage Roar|Shred|Swipe (Cat)|Tiger's Fury|Track Humanoids",
	bear = "Bash|Challenging Roar|Demoralizing Roar|Enrage|Feral Charge - Bear|Frenzied Regeneration|Growl|Lacerate|Mangle (Bear)|Maul|Savage Defense|Swipe (Bear)",
}

-- The cards of the General tab. A race's own say so in their rank.
local PROFESSIONS = "Alchemy|Blacksmithing|Enchanting|Engineering|Herbalism|Inscription|Jewelcrafting|Leatherworking|Mining|Skinning|Tailoring|Cooking|First Aid|Fishing|Smelting|Disenchant|Prospecting|Milling|Runeforging|Basic Campfire|Find Herbs|Find Minerals|Find Fish|Herb Gathering|Lifeblood|Toughness|Master of Anatomy"
	.. "|Armorsmith|Weaponsmith|Master Hammersmith|Master Swordsmith|Master Axesmith|Dragonscale Leatherworking|Elemental Leatherworking|Tribal Leatherworking|Gnomish Engineer|Goblin Engineer|Gnomish Engineering|Goblin Engineering|Mooncloth Tailoring|Shadoweave Tailoring|Spellfire Tailoring|Potion Master|Elixir Master|Transmutation Master|Northern Cloth Scavenging|Auto-Fishing|Mixology|Gem Perfection|Wormhole: Gadgetzan|Pick Lock|Poisons"
local RIDING = { ["Random Mount"] = 20, ["Random Ground Mount"] = 20, ["Apprentice Riding"] = 20, ["Journeyman Riding"] = 40, ["Expert Riding"] = 60, ["Artisan Riding"] = 70, ["Homeland Flying"] = 60, ["Cold Weather Flying"] = 77,
	["Summon Warhorse"] = 20, ["Summon Charger"] = 40, ["Warhorse"] = 20, ["Charger"] = 40, ["Felsteed"] = 20, ["Dreadsteed"] = 40, ["Acherus Deathcharger"] = 55 }

local byClass, professions, forms = {}, {}, {}
for name in PROFESSIONS:gmatch("[^|]+") do professions[name] = true end
for form, names in pairs(FORMS) do for name in names:gmatch("[^|]+") do forms[name] = form end end

-- The places stand in the order of J.SPELL_TYPES: a spell's first one is where it stands on a page without cards.
local function listOf(class)
	local list = byClass[class]
	if list then return list end
	list = {}
	for _, from in ipairs({ RACIALS, SPELLS[class] or {} }) do
		for _, kind in ipairs(J.SPELL_TYPES) do
			for _, way in ipairs(J.SPELL_WAYS) do
				for entry in (from[kind.key .. "." .. way.key] or ""):gmatch("[^|]+") do
					local name, level = entry:match("^(.-)=(%d+)$")
					name = name or entry
					local s = list[name] or { places = {}, level = tonumber(level) }
					list[name] = s
					table.insert(s.places, { kind.key, way.key })
				end
			end
		end
	end
	byClass[class] = list
	return list
end

function J.SpellPlaces(name, class)
	local found = listOf(class)[name]
	if found then return found.places, found.level end
	return nil, RIDING[name]
end

function J.SpellForm(name, class) return class == "DRUID" and forms[name] or nil end

function J.GeneralGroup(name, rank)
	if (rank or ""):find("^Racial") then return "racials" end
	if RIDING[name] then return "riding" end
	return professions[name] and "professions" or "standard"
end

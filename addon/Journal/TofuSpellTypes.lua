-- What each spell of a class is mainly used for, and the level it is first learned at, for the Spellbook page (TofuSpells.lua, claude/cj/character.md). One type a spell, by its main use (Chris, 2026-12-29): Charge does damage and stuns, but closes a gap, so it is Utility. A spell that isn't here is Other, without a level. To move a spell, move its "Name=level" to another line of its class.
--
--   J.SPELL_TYPES     { key, name, icon, tip }, in the order shown
--   J.SpellType(name, class)       its type's key and its level; nil for a spell not listed
--   J.GeneralGroup(name, rank)     the card of the General tab it stands on: standard, professions, riding, or racials (other, for the status buffs, is TofuSpells.lua's own)

local J = Journal

local ICONS = "Interface\\Icons\\"
J.SPELL_TYPES = {
	{ key = "attack", name = "Attack", icon = ICONS .. "INV_Sword_04", tip = "Spells and strikes used for their damage." },
	{ key = "healing", name = "Healing", icon = ICONS .. "Spell_Holy_FlashHeal", tip = "Heals, and brings back the dead." },
	{ key = "defensive", name = "Defensive", icon = ICONS .. "INV_Shield_06", tip = "Stops damage, or keeps enemies off somebody." },
	{ key = "buff", name = "Buffs", icon = ICONS .. "Spell_Holy_WordFortitude", tip = "Makes you or your friends stronger." },
	{ key = "debuff", name = "Debuffs", icon = ICONS .. "Spell_Shadow_CurseOfTounges", tip = "Weakens or slows an enemy." },
	{ key = "control", name = "Control", icon = ICONS .. "Spell_Nature_Polymorph", tip = "Stuns, roots, fears, silences, and interrupts." },
	{ key = "utility", name = "Utility", icon = ICONS .. "Ability_Rogue_Sprint", tip = "Movement, taunts, stealth, getting mana back, and taking harmful effects away." },
	{ key = "summon", name = "Summons", icon = ICONS .. "Spell_Shadow_SummonVoidWalker", tip = "Pets, demons, and other helpers." },
	{ key = "other", name = "Other", icon = ICONS .. "INV_Misc_Book_09", tip = "Teleports, food and water, tracking, and the rest." },
}

local SPELLS = {
	MAGE = {
		attack = "Arcane Barrage=60|Arcane Blast=64|Arcane Explosion=14|Arcane Missiles=8|Blast Wave=30|Blizzard=20|Cone of Cold=26|Dragon's Breath=50|Fire Blast=6|Fireball=1|Flamestrike=16|Frostbolt=4|Frostfire Bolt=75|Ice Lance=66|Living Bomb=60|Pyroblast=20|Scorch=22",
		defensive = "Fire Ward=20|Frost Armor=1|Frost Ward=22|Ice Armor=30|Ice Barrier=40|Ice Block=30|Invisibility=68|Mana Shield=20",
		buff = "Amplify Magic=18|Arcane Brilliance=56|Arcane Intellect=1|Arcane Power=40|Combustion=40|Dalaran Brilliance=80|Dalaran Intellect=80|Dampen Magic=12|Focus Magic=20|Icy Veins=20|Mage Armor=34|Molten Armor=62|Presence of Mind=30",
		debuff = "Slow=50",
		control = "Counterspell=24|Deep Freeze=60|Frost Nova=10|Polymorph=8",
		utility = "Blink=20|Evocation=20|Remove Curse=18|Slow Fall=12|Spellsteal=70",
		summon = "Mirror Image=80|Summon Water Elemental=50",
		other = "Cold Snap=30|Conjure Food=6|Conjure Mana Gem=28|Conjure Refreshment=75|Conjure Water=4|Portal: Dalaran=74|Portal: Darnassus=50|Portal: Exodar=40|Portal: Ironforge=40|Portal: Orgrimmar=40|Portal: Shattrath=65|Portal: Silvermoon=40|Portal: Stonard=35|Portal: Stormwind=40|Portal: Theramore=35|Portal: Thunder Bluff=50|Portal: Undercity=40|Ritual of Refreshment=70|Teleport: Dalaran=71|Teleport: Darnassus=30|Teleport: Exodar=20|Teleport: Ironforge=20|Teleport: Orgrimmar=20|Teleport: Shattrath=60|Teleport: Silvermoon=20|Teleport: Stonard=20|Teleport: Stormwind=20|Teleport: Theramore=20|Teleport: Thunder Bluff=30|Teleport: Undercity=20",
	},
	WARRIOR = {
		attack = "Bladestorm=60|Bloodthirst=40|Cleave=20|Devastate=50|Execute=24|Heroic Strike=1|Heroic Throw=80|Mortal Strike=40|Overpower=12|Rend=4|Revenge=14|Shattering Throw=71|Shield Slam=40|Slam=30|Thunder Clap=6|Victory Rush=6|Whirlwind=36",
		healing = "Enraged Regeneration=75",
		defensive = "Last Stand=20|Shield Block=16|Shield Wall=28|Spell Reflection=64",
		buff = "Battle Shout=1|Battle Stance=1|Berserker Rage=32|Berserker Stance=30|Bloodrage=10|Commanding Shout=68|Death Wish=30|Defensive Stance=10|Recklessness=50|Retaliation=20|Sweeping Strikes=30|Vigilance=40",
		debuff = "Demoralizing Shout=14|Hamstring=8|Piercing Howl=20|Sunder Armor=10",
		control = "Concussion Blow=30|Disarm=18|Intimidating Shout=22|Pummel=38|Shield Bash=12|Shockwave=60",
		utility = "Challenging Shout=26|Charge=4|Heroic Fury=50|Intercept=30|Intervene=70|Mocking Blow=16|Taunt=10",
	},
	ROGUE = {
		attack = "Ambush=18|Backstab=4|Deadly Throw=64|Envenom=62|Eviscerate=1|Fan of Knives=80|Garrote=14|Ghostly Strike=20|Hemorrhage=30|Killing Spree=60|Mutilate=50|Riposte=20|Rupture=20|Shiv=70|Sinister Strike=1",
		defensive = "Cloak of Shadows=66|Evasion=8|Feint=16|Vanish=22",
		buff = "Adrenaline Rush=40|Blade Flurry=30|Cold Blood=30|Hunger For Blood=60|Premeditation=40|Shadow Dance=60|Slice and Dice=10",
		debuff = "Expose Armor=14",
		control = "Blind=34|Cheap Shot=26|Dismantle=20|Gouge=6|Kick=12|Kidney Shot=30|Sap=10",
		utility = "Disarm Trap=30|Distract=22|Pick Lock=16|Pick Pocket=4|Shadowstep=50|Sprint=10|Stealth=1|Tricks of the Trade=75",
		other = "Preparation=30",
	},
	HUNTER = {
		attack = "Aimed Shot=20|Arcane Shot=6|Auto Shot=1|Black Arrow=50|Chimera Shot=60|Counterattack=30|Explosive Shot=60|Explosive Trap=34|Immolation Trap=16|Kill Command=66|Kill Shot=71|Mongoose Bite=16|Multi-Shot=18|Raptor Strike=1|Serpent Sting=4|Steady Shot=50|Volley=40",
		healing = "Mend Pet=12",
		defensive = "Deterrence=60|Feign Death=30",
		buff = "Aspect of the Beast=30|Aspect of the Dragonhawk=74|Aspect of the Hawk=10|Aspect of the Monkey=4|Aspect of the Wild=46|Bestial Wrath=40|Rapid Fire=26|Trueshot Aura=40",
		debuff = "Concussive Shot=8|Frost Trap=28|Hunter's Mark=6|Scorpid Sting=22|Viper Sting=36|Wing Clip=12",
		control = "Freezing Arrow=60|Freezing Trap=20|Intimidation=30|Scare Beast=14|Scatter Shot=20|Silencing Shot=50|Wyvern Sting=40",
		utility = "Aspect of the Cheetah=16|Aspect of the Pack=40|Aspect of the Viper=20|Disengage=20|Distracting Shot=12|Flare=32|Master's Call=75|Misdirection=70|Tranquilizing Shot=60",
		summon = "Call Pet=10|Call Stabled Pet=80|Dismiss Pet=10|Revive Pet=10|Snake Trap=68|Tame Beast=10",
		other = "Beast Lore=24|Eagle Eye=14|Eyes of the Beast=14|Feed Pet=10|Readiness=30|Track Beasts=2|Track Demons=32|Track Dragonkin=50|Track Elementals=26|Track Giants=40|Track Hidden=24|Track Humanoids=10|Track Undead=18",
	},
	PRIEST = {
		attack = "Devouring Plague=20|Holy Fire=20|Mana Burn=24|Mind Blast=10|Mind Flay=20|Mind Sear=75|Shadow Word: Death=62|Shadow Word: Pain=4|Smite=1|Vampiric Touch=50",
		healing = "Binding Heal=64|Circle of Healing=50|Desperate Prayer=20|Divine Hymn=80|Flash Heal=20|Greater Heal=40|Heal=16|Holy Nova=20|Lesser Heal=1|Lightwell=40|Penance=60|Prayer of Healing=30|Prayer of Mending=68|Renew=8|Resurrection=10",
		defensive = "Dispersion=60|Fade=8|Fear Ward=20|Guardian Spirit=60|Pain Suppression=50|Power Word: Shield=6",
		buff = "Divine Spirit=30|Inner Fire=12|Inner Focus=20|Power Infusion=40|Power Word: Fortitude=1|Prayer of Fortitude=48|Prayer of Shadow Protection=56|Prayer of Spirit=60|Shadow Protection=30|Shadowform=40|Vampiric Embrace=30",
		control = "Mind Control=30|Psychic Horror=50|Psychic Scream=14|Shackle Undead=20|Silence=30",
		utility = "Abolish Disease=32|Cure Disease=14|Dispel Magic=18|Hymn of Hope=80|Levitate=34|Mass Dispel=70|Mind Soothe=20",
		summon = "Shadowfiend=66",
		other = "Mind Vision=22",
	},
	DRUID = {
		attack = "Claw=20|Ferocious Bite=32|Hurricane=40|Insect Swarm=30|Lacerate=66|Mangle (Bear)=50|Mangle (Cat)=50|Maul=10|Moonfire=4|Rake=24|Ravage=32|Rip=20|Shred=22|Starfall=60|Starfire=20|Swipe (Bear)=16|Swipe (Cat)=71|Typhoon=50|Wrath=1",
		healing = "Healing Touch=1|Lifebloom=64|Nourish=80|Rebirth=20|Regrowth=12|Rejuvenation=4|Revive=12|Swiftmend=40|Tranquility=30|Wild Growth=60",
		defensive = "Barkskin=44|Cower=28|Frenzied Regeneration=36|Survival Instincts=15",
		buff = "Bear Form=10|Berserk=60|Cat Form=20|Dire Bear Form=40|Enrage=25|Gift of the Wild=50|Mark of the Wild=1|Moonkin Form=40|Nature's Swiftness=30|Savage Roar=75|Thorns=6|Tiger's Fury=24|Tree of Life=50",
		debuff = "Demoralizing Roar=10|Faerie Fire=18|Faerie Fire (Feral)=18",
		control = "Bash=14|Cyclone=70|Entangling Roots=8|Hibernate=18|Maim=62|Nature's Grasp=10|Pounce=36",
		utility = "Abolish Poison=26|Aquatic Form=16|Challenging Roar=28|Cure Poison=14|Dash=26|Feral Charge - Bear=20|Feral Charge - Cat=20|Flight Form=60|Growl=10|Innervate=40|Prowl=20|Remove Curse=24|Soothe Animal=22|Swift Flight Form=71|Travel Form=16",
		summon = "Force of Nature=50",
		other = "Teleport: Moonglade=10|Track Humanoids=32",
	},
	PALADIN = {
		attack = "Avenger's Shield=50|Consecration=20|Crusader Strike=50|Divine Storm=60|Exorcism=20|Hammer of Wrath=44|Hammer of the Righteous=60|Holy Wrath=50|Judgement of Justice=22|Judgement of Light=4|Judgement of Wisdom=12|Shield of Righteousness=75",
		healing = "Beacon of Light=60|Flash of Light=20|Holy Light=1|Holy Shock=40|Lay on Hands=10|Redemption=12",
		defensive = "Divine Intervention=30|Divine Protection=6|Divine Sacrifice=20|Divine Shield=34|Hand of Protection=10|Hand of Sacrifice=46|Holy Shield=40|Sacred Shield=80",
		buff = "Aura Mastery=20|Avenging Wrath=70|Blessing of Kings=20|Blessing of Might=4|Blessing of Sanctuary=30|Blessing of Wisdom=14|Concentration Aura=22|Crusader Aura=62|Devotion Aura=1|Divine Favor=30|Divine Illumination=50|Fire Resistance Aura=36|Frost Resistance Aura=32|Greater Blessing of Kings=60|Greater Blessing of Might=52|Greater Blessing of Sanctuary=60|Greater Blessing of Wisdom=54|Retribution Aura=16|Righteous Fury=16|Seal of Command=20|Seal of Corruption=66|Seal of Justice=22|Seal of Light=30|Seal of Righteousness=1|Seal of Vengeance=64|Seal of Wisdom=38|Shadow Resistance Aura=28",
		control = "Hammer of Justice=8|Repentance=40|Turn Evil=24",
		utility = "Cleanse=42|Divine Plea=71|Hand of Freedom=18|Hand of Reckoning=16|Hand of Salvation=26|Purify=8|Righteous Defense=14",
		other = "Sense Undead=20",
	},
	WARLOCK = {
		attack = "Chaos Bolt=60|Conflagrate=40|Corruption=4|Curse of Agony=8|Curse of Doom=60|Drain Life=14|Drain Soul=10|Haunt=60|Hellfire=30|Immolate=3|Immolation Aura=60|Incinerate=64|Rain of Fire=20|Searing Pain=18|Seed of Corruption=70|Shadow Bolt=1|Shadow Cleave=60|Shadowburn=20|Shadowflame=75|Soul Fire=48|Unstable Affliction=50",
		healing = "Health Funnel=12",
		defensive = "Demon Armor=20|Demon Skin=1|Shadow Ward=32|Soul Link=20|Soulshatter=66",
		buff = "Demonic Empowerment=40|Fel Armor=62|Metamorphosis=60",
		debuff = "Curse of Exhaustion=30|Curse of Tongues=26|Curse of Weakness=4|Curse of the Elements=32",
		control = "Banish=28|Death Coil=42|Enslave Demon=30|Fear=8|Howl of Terror=40|Shadowfury=50",
		utility = "Challenging Howl=60|Dark Pact=40|Demon Charge=60|Demonic Circle: Summon=80|Demonic Circle: Teleport=80|Detect Invisibility=26|Drain Mana=24|Life Tap=6|Unending Breath=16",
		summon = "Eye of Kilrogg=22|Fel Domination=20|Inferno=50|Ritual of Doom=60|Summon Felguard=50|Summon Felhunter=30|Summon Imp=1|Summon Succubus=20|Summon Voidwalker=10",
		other = "Create Firestone=28|Create Healthstone=10|Create Soulstone=18|Create Spellstone=36|Ritual of Souls=68|Ritual of Summoning=20|Sense Demons=24",
	},
	SHAMAN = {
		attack = "Chain Lightning=32|Earth Shock=4|Fire Nova=12|Flame Shock=10|Frost Shock=20|Lava Burst=75|Lava Lash=45|Lightning Bolt=1|Magma Totem=26|Searing Totem=10|Stormstrike=40|Thunderstorm=60",
		healing = "Ancestral Spirit=12|Chain Heal=40|Earth Shield=50|Healing Stream Totem=20|Healing Wave=1|Lesser Healing Wave=20|Riptide=60",
		defensive = "Fire Resistance Totem=28|Frost Resistance Totem=24|Grounding Totem=30|Nature Resistance Totem=30|Shamanistic Rage=50|Stoneclaw Totem=8|Stoneskin Totem=4",
		buff = "Bloodlust=70|Earthliving Weapon=30|Elemental Mastery=40|Flametongue Totem=28|Flametongue Weapon=10|Frostbrand Weapon=20|Heroism=70|Lightning Shield=8|Mana Spring Totem=26|Nature's Swiftness=30|Rockbiter Weapon=1|Strength of Earth Totem=10|Tidal Force=20|Totem of Wrath=50|Water Shield=20|Windfury Totem=32|Windfury Weapon=30|Wrath of Air Totem=64",
		debuff = "Earthbind Totem=6",
		control = "Hex=80|Wind Shear=16",
		utility = "Cleanse Spirit=40|Cleansing Totem=38|Cure Toxins=16|Ghost Wolf=16|Mana Tide Totem=40|Purge=12|Tremor Totem=18|Water Breathing=22|Water Walking=28",
		summon = "Earth Elemental Totem=66|Feral Spirit=60|Fire Elemental Totem=68",
		other = "Astral Recall=30|Call of the Ancestors=40|Call of the Elements=30|Call of the Spirits=50|Far Sight=26|Reincarnation=30|Sentry Totem=34|Totemic Recall=30",
	},
	DEATHKNIGHT = {
		attack = "Blood Boil=58|Blood Strike=55|Corpse Explosion=55|Death Coil=55|Death Strike=56|Death and Decay=60|Frost Strike=55|Heart Strike=55|Howling Blast=60|Icy Touch=55|Obliterate=61|Pestilence=56|Plague Strike=55|Rune Strike=67|Scourge Strike=55|Unholy Blight=55",
		healing = "Death Pact=66|Rune Tap=55",
		defensive = "Anti-Magic Shell=68|Anti-Magic Zone=55|Bone Shield=55|Icebound Fortitude=62|Lichborne=55|Unbreakable Armor=55|Vampiric Blood=55",
		buff = "Blood Presence=55|Deathchill=55|Frost Presence=57|Ghoul Frenzy=55|Horn of Winter=65|Hysteria=55|Unholy Presence=70",
		debuff = "Chains of Ice=58|Mark of Blood=55",
		control = "Hungering Cold=55|Mind Freeze=57|Strangulate=59",
		utility = "Dark Command=65|Death Grip=55|Path of Frost=61",
		summon = "Army of the Dead=80|Dancing Rune Weapon=60|Raise Ally=72|Raise Dead=56|Summon Gargoyle=60",
		other = "Blood Tap=64|Death Gate=55|Empower Rune Weapon=75",
	},
}
-- What a race gives, whatever the class.
local RACIALS = {
	control = "Arcane Torrent|War Stomp", buff = "Berserking|Blood Fury", healing = "Cannibalize|Gift of the Naaru", defensive = "Shadowmeld|Stoneform|Will of the Forsaken|Shadow Resistance|Nature Resistance|Frost Resistance|Arcane Resistance|Quickness",
	utility = "Escape Artist|Every Man for Himself",
}

-- The cards of the General tab. A race's own say so in their rank.
local PROFESSIONS = "Alchemy|Blacksmithing|Enchanting|Engineering|Herbalism|Inscription|Jewelcrafting|Leatherworking|Mining|Skinning|Tailoring|Cooking|First Aid|Fishing|Smelting|Disenchant|Prospecting|Milling|Runeforging|Basic Campfire|Find Herbs|Find Minerals|Find Fish|Herb Gathering|Lifeblood|Toughness|Master of Anatomy"
	.. "|Armorsmith|Weaponsmith|Master Hammersmith|Master Swordsmith|Master Axesmith|Dragonscale Leatherworking|Elemental Leatherworking|Tribal Leatherworking|Gnomish Engineer|Goblin Engineer|Gnomish Engineering|Goblin Engineering|Mooncloth Tailoring|Shadoweave Tailoring|Spellfire Tailoring|Potion Master|Elixir Master|Transmutation Master|Northern Cloth Scavenging|Auto-Fishing|Mixology|Gem Perfection|Wormhole: Gadgetzan|Pick Lock|Poisons"
local RIDING = { ["Random Mount"] = 20, ["Random Ground Mount"] = 20, ["Apprentice Riding"] = 20, ["Journeyman Riding"] = 40, ["Expert Riding"] = 60, ["Artisan Riding"] = 70, ["Homeland Flying"] = 60, ["Cold Weather Flying"] = 77,
	["Summon Warhorse"] = 20, ["Summon Charger"] = 40, ["Warhorse"] = 20, ["Charger"] = 40, ["Felsteed"] = 20, ["Dreadsteed"] = 40, ["Acherus Deathcharger"] = 55 }

local byClass, professions = {}, {}
for name in PROFESSIONS:gmatch("[^|]+") do professions[name] = true end

local function add(to, kind, names)
	for entry in names:gmatch("[^|]+") do
		local name, level = entry:match("^(.-)=(%d+)$")
		to[name or entry] = { kind, tonumber(level) }
	end
end

local function listOf(class)
	local list = byClass[class]
	if list then return list end
	list = {}
	for kind, names in pairs(RACIALS) do add(list, kind, names) end
	for kind, names in pairs(SPELLS[class] or {}) do add(list, kind, names) end
	byClass[class] = list
	return list
end

function J.SpellType(name, class)
	local found = listOf(class)[name]
	if found then return found[1], found[2] end
	if RIDING[name] then return "other", RIDING[name] end
end

function J.GeneralGroup(name, rank)
	if (rank or ""):find("^Racial") then return "racials" end
	if RIDING[name] then return "riding" end
	return professions[name] and "professions" or "standard"
end

-- Tofu: what kinds of thing each Collections page has (claude/cj/collections.md, Categories): the categories that tools/build_collection_categories.py and tools/build_curiosities.py file every entry under. CollectionTree.lua reads them; tools/collection_tree_test.lua checks them against the SQL.

local J = Journal

-- { key, name, icon, { the same } }. A group has no entries of its own.
local OTHER = { "other", "Miscellaneous", "INV_Misc_Bag_08" }
J.COLLECTION_TYPES = {
	mounts = {
		{ "horse", "Horses", "Ability_Mount_RidingHorse" },
		{ "g-prowl", "Wolves, Cats, and Bears", "Ability_Mount_WhiteTiger", {
			{ "wolf", "Wolves", "Ability_Mount_BlackDireWolf" }, { "cat", "Big Cats", "Ability_Mount_WhiteTiger" }, { "bear", "Bears", "Ability_Hunter_Pet_Bear" } } },
		{ "g-pack", "Kodos, Rams, and Raptors", "Ability_Mount_Kodo_03", {
			{ "kodo", "Kodos and Bulls", "Ability_Mount_Kodo_03" }, { "ram", "Rams and Goats", "Ability_Mount_MountainRam" }, { "raptor", "Raptors and Lizards", "Ability_Mount_Raptor" },
			{ "boar", "Boars", "Ability_Hunter_Pet_Boar" }, { "camel", "Camels", "INV_Misc_Bag_10" }, { "critter", "Small Beasts", "INV_Box_PetCarrier_01" } } },
		{ "g-large", "Elekks and Mammoths", "Ability_Mount_RidingElekk", {
			{ "elekk", "Elekks", "Ability_Mount_RidingElekk" }, { "mammoth", "Mammoths and Rhinos", "Ability_Mount_Mammoth_Black" }, { "talbuk", "Talbuks", "INV_Misc_Foot_Centaur" }, { "deer", "Deer and Moose", "INV_Misc_Pelt_Wolf_01" } } },
		{ "g-bird", "Birds and Bats", "Ability_Mount_CockatriceMount", {
			{ "strider", "Striders and Cranes", "Ability_Mount_CockatriceMount" }, { "bird", "Birds of Prey", "INV_Misc_SummerFest_BrazierOrange" }, { "bat", "Bats", "Ability_Hunter_Pet_Bat" } } },
		{ "g-gryphon", "Gryphons and Wyverns", "Ability_Mount_Gryphon_01", {
			{ "gryphon", "Gryphons", "Ability_Mount_Gryphon_01" }, { "windrider", "Wind Riders", "Ability_Mount_Wyvern_01" }, { "hippogryph", "Hippogryphs", "Ability_Mount_WarHippogryph" } } },
		{ "g-dragon", "Dragons", "Ability_Mount_Drake_Blue", {
			{ "drake", "Drakes", "Ability_Mount_Drake_Blue" }, { "proto", "Proto-Drakes", "Ability_Mount_Drake_Proto" }, { "nether", "Netherdrakes", "Ability_Mount_NetherdrakePurple" },
			{ "dragonhawk", "Dragonhawks", "Ability_Hunter_Pet_DragonHawk" }, { "serpent", "Serpents and Wyrms", "Spell_Nature_GuardianWard" } } },
		{ "g-machine", "Machines and Magic", "INV_Gizmo_01", {
			{ "robot", "Machines", "Ability_Mount_MechaStrider" }, { "flyer", "Flying Machines", "Ability_Mount_Gyrocoptor" }, { "carpet", "Carpets and Brooms", "Ability_Mount_MagnificentFlyingCarpet" }, { "elemental", "Elementals", "Spell_Fire_Elemental_Totem" } } },
		{ "g-dark", "Undead and Demonic", "Spell_DeathKnight_SummonDeathCharger", {
			{ "undead", "Undead", "Spell_DeathKnight_SummonDeathCharger" }, { "demon", "Demons", "Ability_Mount_Dreadsteed" }, { "void", "Void and Shadow", "Spell_Shadow_Shadesofdarkness" } } },
		{ "g-sea", "Sea, Insects, and Plants", "Ability_Hunter_Pet_Turtle", {
			{ "sea", "Sea Creatures", "INV_Misc_Fish_30" }, { "turtle", "Turtles and Snails", "Ability_Hunter_Pet_Turtle" }, { "ray", "Rays", "Ability_Hunter_Pet_NetherRay" },
			{ "insect", "Insects and Spiders", "INV_Misc_QirajiCrystal_05" }, { "plant", "Plants", "Ability_Hunter_Pet_Sporebat" } } },
		OTHER,
	},
	pets = {
		{ "g-fur", "Cats, Dogs, and Bears", "INV_Box_PetCarrier_01", {
			{ "cat", "Cats", "INV_Box_PetCarrier_01" }, { "dog", "Dogs and Foxes", "Ability_Hunter_Pet_Wolf" }, { "bear", "Bears and Pandas", "Ability_Hunter_Pet_Bear" } } },
		{ "critter", "Small Critters", "INV_Crate_02" },
		{ "bird", "Birds", "Ability_Hunter_Pet_Owl" },
		{ "bat", "Bats", "Ability_Hunter_Pet_Bat" },
		{ "g-scale", "Reptiles and Frogs", "Ability_Hunter_Pet_WindSerpent", {
			{ "reptile", "Snakes and Lizards", "Ability_Hunter_Pet_WindSerpent" }, { "frog", "Frogs and Toads", "Spell_Shaman_Hex" }, { "turtle", "Turtles", "Ability_Hunter_Pet_Turtle" }, { "snail", "Snails and Slugs", "INV_Misc_Shell_01" } } },
		{ "dragon", "Dragons", "INV_Misc_Head_Dragon_Blue" },
		{ "g-sea", "Sea and Murlocs", "INV_Misc_Fish_02", {
			{ "sea", "Sea Creatures", "INV_Misc_Fish_02" }, { "murloc", "Murlocs", "INV_Misc_Head_Murloc_01" } } },
		{ "g-bug", "Insects and Spiders", "Ability_Hunter_Pet_Spider", {
			{ "insect", "Insects", "INV_Misc_AhnQirajTrinket_01" }, { "spider", "Spiders and Scorpions", "Ability_Hunter_Pet_Spider" } } },
		{ "g-machine", "Machines and Objects", "INV_Gizmo_01", {
			{ "mech", "Mechanical", "INV_Gizmo_01" }, { "object", "Living Objects", "INV_Misc_Book_09" } } },
		{ "g-nature", "Elementals and Plants", "Spell_Fire_Elemental_Totem", {
			{ "elemental", "Elementals", "Spell_Fire_Elemental_Totem" }, { "plant", "Plants and Fungi", "Ability_Hunter_Pet_Sporebat" } } },
		{ "g-dark", "Undead and Demonic", "INV_Misc_Bone_HumanSkull_01", {
			{ "undead", "Undead", "INV_Misc_Bone_HumanSkull_01" }, { "demon", "Demons", "Spell_Shadow_SummonImp" }, { "void", "Void and Shadow", "Spell_Shadow_Shadesofdarkness" } } },
		{ "human", "Humanoids", "INV_Misc_Head_Gnome_01" },
		{ "holiday", "Holiday", "INV_Holiday_Christmas_Present_01" },
		OTHER,
	},
	toys = {
		{ "form", "Transformations", "INV_Misc_Orb_02" },
		{ "summon", "Summons", "INV_Misc_Head_Dragon_Bronze" },
		{ "teleport", "Teleports", "INV_Misc_Rune_01" },
		{ "firework", "Fireworks and Throwables", "INV_Misc_MissileSmall_Red" },
		{ "gadget", "Gadgets", "INV_Gizmo_01" },
		{ "banner", "Banners and Outfits", "INV_BannerPVP_01" },
		{ "food", "Food and Party", "INV_Misc_Food_15" },
		{ "holiday", "Holiday", "INV_Holiday_Christmas_Present_01" },
		OTHER,
	},
	consumables = {
		{ "g-meal", "Food and Drink", "INV_Misc_Food_15", {
			{ "food", "Food", "INV_Misc_Food_15" }, { "bufffood", "Buff Food", "INV_Misc_Food_65" }, { "feast", "Health and Mana", "INV_Misc_Food_63" }, { "drink", "Drinks", "INV_Drink_07" }, { "alcohol", "Alcohol", "INV_Drink_05" } } },
		{ "g-potion", "Potions", "INV_Potion_54", {
			{ "healing", "Healing Potions", "INV_Potion_54" }, { "mana", "Mana Potions", "INV_Potion_76" }, { "rejuvenation", "Rejuvenation", "INV_Potion_47" }, { "protection", "Protection", "INV_Potion_24" }, { "potion-other", "Other Potions", "INV_Potion_95" } } },
		{ "g-elixir", "Elixirs and Flasks", "INV_Potion_32", {
			{ "battle", "Battle Elixirs", "INV_Potion_32" }, { "guardian", "Guardian Elixirs", "INV_Potion_43" }, { "elixir-other", "Other Elixirs", "INV_Potion_10" }, { "flask", "Flasks", "INV_Potion_41" } } },
		{ "g-scroll", "Scrolls", "INV_Scroll_07", {
			{ "scroll-agility", "Agility", "INV_Scroll_02" }, { "scroll-intellect", "Intellect", "INV_Scroll_01" }, { "scroll-protection", "Protection", "INV_Scroll_07" }, { "scroll-spirit", "Spirit", "INV_Scroll_01" },
			{ "scroll-stamina", "Stamina", "INV_Scroll_07" }, { "scroll-strength", "Strength", "INV_Scroll_02" }, { "scroll-other", "Other Scrolls", "INV_Scroll_03" } } },
		{ "bandage", "Bandages", "INV_Misc_Bandage_12" },
		{ "pvp", "PvP Supplies", "INV_BannerPVP_02" },
		{ "holiday", "Holiday", "INV_Holiday_Christmas_Present_01" },
		{ "g-tool", "Tools and Oddities", "INV_Misc_Bag_10", {
			{ "boost", "Temporary Boosts", "Spell_Nature_Strength" }, { "conjured", "Soulstones and Mana Gems", "INV_Misc_Gem_Emerald_01" }, { "utility", "Tricks and Bombs", "INV_Misc_Bomb_08" }, { "fun", "Just for Fun", "INV_Misc_Toy_10" }, { "container", "Packages", "INV_Crate_02" } } },
		OTHER,
	},
	appearance = {
		{ "g-tabard", "Tabards", "INV_Shirt_GuildTabard_01", {
			{ "tabard-city", "Cities", "INV_Shirt_GuildTabard_01" }, { "tabard-faction", "Factions", "INV_Misc_TabardPVP_01" }, { "tabard-pvp", "PvP", "INV_BannerPVP_01" }, { "tabard-event", "Special", "INV_Holiday_Christmas_Present_01" } } },
		{ "g-shirt", "Shirts", "INV_Shirt_White_01", {
			{ "shirt-crafted", "Tailored", "INV_Shirt_Blue_01" }, { "shirt-start", "Starting Outfits", "INV_Shirt_05" }, { "shirt-city", "City Doublets", "INV_Shirt_Red_01" }, { "shirt-other", "Other Shirts", "INV_Shirt_White_01" } } },
		OTHER,
	},
	curiosities = {
		{ "g-move", "Movement and Travel", "INV_Boots_02", {
			{ "movement", "Speed and Movement", "INV_Boots_02" }, { "teleport", "Teleports", "INV_Misc_Rune_01" } } },
		{ "g-summon", "Summons and Disguises", "INV_Misc_Head_Dragon_Bronze", {
			{ "summon", "Summons", "INV_Misc_Head_Dragon_Bronze" }, { "disguise", "Disguises", "INV_Misc_Orb_02" } } },
		{ "g-power", "Spells in a Bottle", "INV_Wand_01", {
			{ "control", "Control", "Spell_Nature_Polymorph" }, { "mana", "Mana and Health", "INV_Potion_76" }, { "ward", "Wards and Shields", "INV_Shield_06" }, { "blast", "Blasts", "Spell_Fire_FlameBolt" }, { "gadget", "Gadgets", "INV_Gizmo_01" } } },
		{ "proc", "Proc Weapons", "INV_Sword_27" },
		{ "figurine", "Figurines", "INV_Misc_Gem_Emerald_01" },
		{ "g-look", "Outfits", "INV_Chest_Cloth_17", {
			{ "holiday", "Holiday Outfits", "INV_Holiday_Christmas_Present_01" }, { "mask", "Hallow's End Masks", "INV_Mask_01" }, { "clothes", "Dress Clothes and Hats", "INV_Chest_Cloth_17" }, { "fun", "Just for Fun", "INV_Misc_Toy_10" } } },
		{ "cosmetic", "Cosmetic Consumables", "INV_Potion_10" },
		OTHER,
	},
	fish = {
		{ "g-fish", "Trophy Fish", "INV_Misc_Fish_35", {
			{ "held", "Held Fish", "INV_Misc_Fish_35" }, { "big", "Groupers and Lobsters", "INV_Misc_Fish_14" } } },
		{ "contest", "Contest Fish and Prizes", "INV_Misc_Note_01" },
		{ "gear", "Poles, Hats, and Boots", "INV_Fishingpole_02" },
		{ "treasure", "Fishing Treasures", "INV_Box_02" },
		{ "g-coin", "Dalaran Fountain Coins", "INV_Misc_Coin_01", {
			{ "coin-gold", "Gold Coins", "INV_Misc_Coin_01" }, { "coin-silver", "Silver Coins", "INV_Misc_Coin_03" }, { "coin-copper", "Copper Coins", "INV_Misc_Coin_05" } } },
		OTHER,
	},
}

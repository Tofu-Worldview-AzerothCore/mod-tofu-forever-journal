-- Tofu: what kinds of thing each Collections page has (claude/cj/collections.md, Categories): the categories that tools/build_collection_categories.py (mounts and pets) and tools/item_pages.tsv (every other page) file every entry under. CollectionTree.lua reads them; tools/collection_tree_test.lua checks them against the SQL.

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
		{ "shop", "Toy Shop", "INV_Misc_Toy_10" },
		{ "summon", "Summons", "INV_Misc_Head_Dragon_Bronze" },
		{ "form", "Transformations", "INV_Misc_Orb_02" },
		{ "gadget", "Gadgets", "INV_Gizmo_01" },
		{ "game", "Games and Banners", "INV_BannerPVP_01" },
		{ "holiday", "Holiday", "INV_Holiday_Christmas_Present_01" },
		OTHER,
	},
	consumables = {
		{ "g-food", "Food", "INV_Misc_Food_15", { { "bread", "Bread and Baking", "INV_Misc_Food_11" }, { "cheese", "Cheese", "INV_Misc_Food_06" }, { "fish", "Fish", "INV_Misc_Fish_02" }, { "fruit", "Fruit and Vegetables", "INV_Misc_Food_19" }, { "meat", "Meat", "INV_Misc_Food_14" }, { "mushroom", "Mushrooms", "INV_Mushroom_11" }, { "stew", "Stews and Feasts", "INV_Misc_Food_63" }, { "sweet", "Sweets and Snacks", "INV_Misc_Food_30" } } },
		{ "g-drink", "Drinks", "INV_Drink_07", { { "water", "Water, Tea, and Juice", "INV_Drink_07" }, { "alcohol", "Beer, Wine, and Spirits", "INV_Drink_05" } } },
		{ "potion", "Potions", "INV_Potion_54" },
		{ "bandage", "Bandages", "INV_Misc_Bandage_12" },
		{ "scroll", "Scrolls & Weapon Buffs", "INV_Scroll_03" },
		{ "pvp", "PvP", "INV_BannerPVP_02" },
		{ "class", "Class", "INV_Misc_Food_73CinnamonRoll" },
		{ "g-prof", "Professions", "Trade_BlackSmithing", {
			{ "alchemy", "Alchemy", "Trade_Alchemy" }, { "blacksmith", "Blacksmithing", "Trade_BlackSmithing" },
			{ "g-cook", "Cooking", "INV_Misc_Food_15", { { "cook-bread", "Bread and Baking", "INV_Misc_Food_11" }, { "cook-fish", "Fish", "INV_Misc_Fish_02" }, { "cook-fruit", "Fruit and Vegetables", "INV_Misc_Food_19" }, { "cook-meat", "Meat", "INV_Misc_Food_14" }, { "cook-mushroom", "Mushrooms", "INV_Mushroom_11" }, { "cook-stew", "Stews and Feasts", "INV_Misc_Food_63" }, { "cook-sweet", "Sweets and Snacks", "INV_Misc_Food_30" }, { "cook-water", "Water, Tea, and Juice", "INV_Drink_07" }, { "cook-alcohol", "Beer, Wine, and Spirits", "INV_Drink_05" } } },
			{ "enchant", "Enchanting", "Trade_Engraving" }, { "engineer", "Engineering", "Trade_Engineering" }, { "firstaid", "First Aid", "Spell_Holy_SealOfSacrifice" }, { "inscribe", "Inscription", "INV_Inscription_Tradeskill01" }, { "jewelcraft", "Jewelcrafting", "INV_Misc_Gem_01" }, { "leather", "Leatherworking", "Trade_LeatherWorking" }, { "tailor", "Tailoring", "Trade_Tailoring" } } },
		{ "g-odd", "Oddities", "INV_Potion_10", {
			{ "fun", "Fun and Cosmetic", "INV_Misc_Toy_10" }, { "firework", "Fireworks and Throwables", "INV_Misc_MissileSmall_Red" }, { "strange", "Strange Effects", "INV_Potion_10" } } },
		{ "holiday", "Holiday", "INV_Holiday_Christmas_Present_01" },
		OTHER,
	},
	appearance = {
		{ "g-tabard", "Tabards", "INV_Shirt_GuildTabard_01", {
			{ "tabard-city", "Cities", "INV_Shirt_GuildTabard_01" }, { "tabard-faction", "Factions", "INV_Misc_TabardPVP_01" }, { "tabard-pvp", "PvP", "INV_BannerPVP_01" }, { "tabard-event", "Special", "INV_Holiday_Christmas_Present_01" } } },
		{ "g-shirt", "Shirts", "INV_Shirt_White_01", {
			{ "shirt-crafted", "Tailored", "INV_Shirt_Blue_01" }, { "shirt-start", "Starting Outfits", "INV_Shirt_05" }, { "shirt-city", "City Doublets", "INV_Shirt_Red_01" }, { "shirt-other", "Other Shirts", "INV_Shirt_White_01" } } },
		{ "dress", "Dress Clothes", "INV_Chest_Cloth_17" },
		{ "hat", "Hats and Masks", "INV_Mask_01" },
		{ "holiday", "Holiday Outfits", "INV_Holiday_Christmas_Present_01" },
		{ "jewelry", "Jewelry", "INV_Jewelry_Ring_03" },
		{ "g-held", "Held Items", "INV_RoseBouquet01", {
			{ "held-flower", "Flowers", "INV_RoseBouquet01" }, { "held-drink", "Drinks", "INV_Drink_11" }, { "held-light", "Lights and Torches", "INV_Torch_Lit" }, { "held-fish", "Fish", "INV_Misc_Fish_35" }, { "held-tool", "Tools", "INV_Pick_02" }, { "held-prop", "Props", "INV_Staff_13" } } },
		OTHER,
	},
	curiosities = {
		{ "teleport", "Hearthstones and Teleports", "INV_Misc_Rune_01" },
		{ "disguise", "Disguises", "INV_Misc_Orb_02" },
		{ "movement", "Movement", "INV_Boots_02" },
		{ "summon", "Summons", "INV_Misc_Head_Dragon_Bronze" },
		{ "control", "Control", "Spell_Nature_Polymorph" },
		{ "g-bottle", "Spells in a Bottle", "INV_Wand_01", {
			{ "mana", "Mana and Health", "INV_Potion_76" }, { "ward", "Wards and Shields", "INV_Shield_06" }, { "blast", "Blasts", "Spell_Fire_FlameBolt" }, { "charge", "Charges", "Ability_Warrior_Charge" }, { "gadget", "Gadgets", "INV_Gizmo_01" }, { "odd", "Odd Effects", "INV_Potion_10" } } },
		{ "gamble", "Gambles", "INV_Misc_Dice_01" },
		{ "proc", "Proc Weapons", "INV_Sword_27" },
		{ "extra", "Extra Attacks", "Ability_Warrior_Cleave" },
		{ "figurine", "Figurines", "INV_Misc_Gem_Emerald_01" },
		OTHER,
	},
	fish = {
		{ "g-fish", "Fishing", "INV_Fishingpole_02", {
			{ "rod", "Rods", "INV_Fishingpole_02" }, { "fishgear", "Other Gear", "INV_Helmet_31" }, { "fishuse", "Fishing Consumables", "INV_Misc_Orb_03" }, { "contest", "Contest and Odd Fish", "INV_Misc_Fish_02" }, { "big", "Groupers and Lobsters", "INV_Misc_Fish_14" }, { "treasure", "Fished-up Treasures", "INV_Box_02" } } },
		{ "g-coin", "Fountain Coins", "INV_Misc_Coin_01", {
			{ "coin-gold", "Gold Coins", "INV_Misc_Coin_01" }, { "coin-silver", "Silver Coins", "INV_Misc_Coin_03" }, { "coin-copper", "Copper Coins", "INV_Misc_Coin_05" } } },
		{ "deck", "Darkmoon Decks", "INV_Misc_Ticket_Tarot_Stack_01" },
		{ "key", "Keys", "INV_Misc_Key_03" },
		{ "joke", "Joke Items", "INV_Misc_Dice_02" },
		{ "keepsake", "Gifts and Keepsakes", "INV_ValentinesCard01" },
		{ "story", "Gear with a Story", "INV_Helmet_41" },
		{ "bag", "Unreleased Bags", "INV_Misc_Bag_10" },
		-- The developers' own jokes: nobody was ever given one (Chris, 2026-12-31).
		{ "developer", "Developer Items", "INV_Chest_Samurai" },
		OTHER,
	},
}

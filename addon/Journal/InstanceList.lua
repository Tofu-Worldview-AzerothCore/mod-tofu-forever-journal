-- Dungeons & Raids: the list. Core's catalog page (CorePage.lua) with a wall of tiles in place of its rows and panel: each instance with its Dungeon Finder art, name, levels, and bosses defeated. Over the tiles, for a character that is still progressing, the raid tier that is open now, the next one with what opens it, and the one after. A search also finds instances by their acronyms, and bosses and loot, which the server looks for (F).
--
-- Entries: an instance for each expansion it has a version in, so 40 player Onyxia and Naxxramas stand beside the ones of Wrath. { id, inst, tier (0 Classic, 1 The Burning Crusade, 2 Wrath of the Lich King), name, stage (the one it opens at), era (the same on the Character view, 0 on every other: only there is anything locked, gray, or behind the Filter's "Locked by a later stage"; Chris, 2026-12-29), low, high, best (levels), short (acronyms) }.

local J = Journal
local setShown = J.SetShown
local KEY = "dungeons"

-- Raids in the order they're usually done (map ids), after their progression stage.
local RAID_ORDER = {
	409, 249, 309, 469, 509, 531, 533,          -- Molten Core, Onyxia, Zul'Gurub, Blackwing Lair, Ahn'Qiraj, Naxxramas
	532, 565, 544, 568, 548, 550, 534, 564, 580, -- Karazhan, Gruul, Magtheridon, Zul'Aman, Serpentshrine, Tempest Keep,
	                                             -- Hyjal, Black Temple, Sunwell
	615, 616, 624, 603, 649, 631, 724,          -- Obsidian Sanctum, Eye of Eternity, Archavon, Ulduar, Crusader,
	                                             -- Icecrown Citadel, Ruby Sanctum
}
local raidRank = {}
raidRank[229] = 0 -- Upper Blackrock Spire, before Molten Core
for i, map in ipairs(RAID_ORDER) do raidRank[map] = raidRank[map] or i end

local BLACKROCK_SPIRE = 229 -- one map with a dungeon and a raid
-- What players call them, by map. The first one is the usual one.
local ACRONYMS = {
	[389] = "RFC", [36] = "DM, VC", [43] = "WC", [33] = "SFK", [48] = "BFD", [34] = "Stocks", [47] = "RFK", [90] = "Gnomer", [189] = "SM", [129] = "RFD", [70] = "Ulda",
	[209] = "ZF", [349] = "Mara", [109] = "ST", [230] = "BRD", [429] = "DM", [289] = "Scholo", [329] = "Strat",
	[409] = "MC", [249] = "Ony", [469] = "BWL", [309] = "ZG", [509] = "AQ20", [531] = "AQ40", [533] = "Naxx",
	[543] = "Ramps", [542] = "BF", [547] = "SP", [546] = "UB", [557] = "MT", [558] = "AC", [560] = "OHF, OHB", [556] = "SH, Seth", [545] = "SV", [540] = "SH", [555] = "SL, Slabs", [269] = "BM", [554] = "Mech", [553] = "Bota", [552] = "Arc", [585] = "MGT",
	[532] = "Kara", [565] = "GL", [544] = "Mag", [548] = "SSC", [550] = "TK", [534] = "MH", [564] = "BT", [568] = "ZA", [580] = "SWP",
	[574] = "UK", [576] = "Nex", [601] = "AN", [619] = "OK", [600] = "DTK", [608] = "VH", [604] = "GD", [599] = "HoS", [602] = "HoL", [578] = "Occ", [595] = "CoS", [575] = "UP", [650] = "ToC", [632] = "FoS", [658] = "PoS", [668] = "HoR",
	[615] = "OS", [616] = "EoE", [624] = "VoA", [603] = "Uld", [649] = "ToC, ToGC", [631] = "ICC", [724] = "RS",
}
-- What brings a character to a stage (mod-individual-progression: checkKillProgression, and three quests).
J.STAGE_OPENED_BY = { -- for the instance's page too
	[1] = "Defeat Ragnaros in Molten Core", [3] = "Defeat Nefarian in Blackwing Lair", [4] = "Complete the quest Bang a Gong!", [6] = "Defeat C'Thun in Temple of Ahn'Qiraj",
	[8] = "Complete the quest Into the Breach", [9] = "Defeat Prince Malchezaar in Karazhan", [10] = "Defeat Kael'thas Sunstrider in Tempest Keep", [12] = "Defeat Illidan Stormrage in Black Temple",
	[13] = "Defeat Kil'jaeden in Sunwell Plateau", [14] = "Defeat Kel'Thuzad in Naxxramas", [15] = "Defeat Yogg-Saron in Ulduar", [16] = "Defeat Anub'arak in Trial of the Crusader",
	[17] = "Defeat The Lich King in Icecrown Citadel",
}

-- The card under an instance's map (Instance.lua), by map ("229R": the raid half of Blackrock Spire): one sentence of lore, what to bring, and what to watch for, both read after those words, and its place in the lore: zone, and entry (none: the zone's page). By hand, 2026-12-29: every curse, poison, disease, fear, stun, and dispel is from the base data's spells at core 020e207.
J.INSTANCE_NOTES = {
	[33] = { zone = 130, entry = 130003, lore = "Archmage Arugal called worgen to fight the Scourge, lost his mind when they turned on everyone, and rules them from the keep above Pyrewood.", bring = "curse removal for Arugal and Baron Silverlaine, and a poison cure for Fenrus.", watch = "for Arugal's Curse: it turns one of you against the group." }, -- Shadowfang Keep
	[34] = { zone = 1519, lore = "Stormwind's prison under the canal, taken over by its inmates, with Defias men among the leaders of the riot.", watch = "for Dextren Ward's fear, which runs you into the next cells, and Bazil Thredd's smoke bomb, which stuns." }, -- Stormwind Stockade
	[36] = { zone = 40, lore = "Edwin VanCleef hides his Defias Brotherhood in the mines under Moonbrook, where goblins build a ship for his revenge on Stormwind.", bring = "a poison cure for Captain Greenskin and Cookie.", watch = "for stuns (Rhahk'Zor, Mr. Smite) and fear (Sneed)." }, -- The Deadmines
	[43] = { zone = 17, entry = 17007, lore = "The druid Naralex sleeps in a nightmare he can't wake from, and his disciples, the Fanglords, have gone mad in the caves around him.", bring = "magic dispels: the four Fanglords put you to sleep.", watch = "for sleep on the healer. Mutanus, at the end, adds a fear." }, -- Wailing Caverns
	[47] = { zone = 17, entry = 17017, lore = "Charlga Razorflank leads the quilboar from a maze of giant thorns, grown where the blood of the demigod Agamaggan fell.", bring = "a magic dispel for Death Speaker Jargba's mind control.", watch = "for Agathelos, who rampages and stuns." }, -- Razorfen Kraul
	[48] = { zone = 331, lore = "A drowned temple of Elune on the coast of Ashenvale, where the Twilight's Hammer serves Aku'mai, a beast of the Old Gods.", bring = "magic dispels for Kelris's sleep, and a poison cure for Aku'mai.", watch = "for the long swims between the halls." }, -- Blackfathom Deeps
	[70] = { zone = 3, lore = "A vault of the titans under the Badlands, dug up by dwarves who hoped to learn where their people came from.", bring = "curse removal for Grimlok, and a magic dispel for Galgann Firehammer's flames.", watch = "for stomps that stun: Ironaya and Archaedas. Archaedas wakes the stone guards around him." }, -- Uldaman
	[90] = { zone = 1, entry = 1050, lore = "The gnomes' own city, lost to troggs and then to the radiation Mekgineer Thermaplugg let loose on it.", bring = "a poison cure for the Viscous Fallout, and a disease cure for the trash.", watch = "for alarm bots: one that gets away calls everything near it." }, -- Gnomeregan
	[109] = { zone = 8, entry = 8400, lore = "The trolls of the Atal'ai tried to call the blood god Hakkar here, and the green dragon Ysera sank their temple into the swamp.", bring = "curse removal for Jammal'an and the Avatar, and a magic dispel for Eranikus's sleep.", watch = "for Jammal'an's hex, and the Avatar of Hakkar, who can turn one of you on the group." }, -- The Temple of Atal'Hakkar
	[129] = { zone = 17, entry = 17017, lore = "The lich Amnennar the Coldbringer won the quilboar over to the Scourge and raises their dead from beneath the thorns.", bring = "a poison cure and curse removal for Tuten'kash, and a disease cure for the undead.", watch = "for fire all around Mordresh Fire Eye, and frost all around Amnennar." }, -- Razorfen Downs
	[189] = { zone = 85, entry = 85200, lore = "The Scarlet Crusade began as a war on the undead. Now it hunts everyone who isn't Scarlet from behind these walls.", bring = "curse removal for High Inquisitor Fairbanks, and an interrupt for Whitemane and Doan.", watch = "for Doan's Detonation: run from it. Whitemane brings Mograine back to life, so save something for the second round." }, -- Scarlet Monastery
	[209] = { zone = 440, entry = 440003, lore = "The Sandfury trolls guard their city in the desert of Tanaris, where the hydra Gahz'rilla sleeps in the sacred pool.", bring = "a disease cure: Theka and Nekrum carry the Fevered Plague.", watch = "for the fight on the stairs, wave after wave, and Sezz'ziz, who fears and heals." }, -- Zul'Farrak
	[229] = { zone = 51, entry = 51004, lore = "The lower halls of Blackrock Spire, where the orcs, trolls, and ogres of Rend Blackhand's Dark Horde have their camps.", bring = "cures for poison and disease, for Mother Smolderweb and Gizrul, and curse removal for Vosh'gajin.", watch = "for Vosh'gajin's hex on the tank, and Urok's fear." }, -- Lower Blackrock Spire
	[230] = { zone = 51, entry = 51004, lore = "The city of the Dark Iron dwarves in the heart of the mountain, where Emperor Thaurissan rules in the name of Ragnaros.", bring = "curse removal for Lord Incendius and Plugger Spazzring, and Fire resistance.", watch = "for its size: pick what you came for. The Emperor's hand stuns." }, -- Blackrock Depths
	[249] = { zone = 15, lore = "The brood mother of the black dragonflight, who once ruled Stormwind's court as Lady Katrana Prestor, lairs in Dustwallow Marsh.", bring = "Fire resistance, and something against fear.", watch = "for her head and her tail: stand at her side. In the air her breath crosses the whole cave." }, -- Onyxia's Lair
	[269] = { zone = 440, entry = 440022, lore = "Medivh is about to open the Dark Portal for the first time, and the infinite dragons want to stop him.", bring = "quick feet: 18 rifts open, one after another.", watch = "for Medivh's shield. It falls with every enemy that reaches him. Aeonus stops time for all near him." }, -- The Black Morass
	[289] = { zone = 28, lore = "In the cellars of Caer Darrow, Darkmaster Gandling teaches the Cult of the Damned how to raise the dead.", bring = "a disease cure for the ghouls and Polkelt, and curse removal for several of the teachers.", watch = "for Gandling, who sends you into the side rooms alone with his guardians." }, -- Scholomance
	[309] = { zone = 33, entry = 33001, lore = "The Gurubashi trolls called the blood god Hakkar back into the world, and the five high priests of the animal gods serve him against their will.", bring = "cures for poison and disease, and curse removal for Jin'do and Jeklik.", watch = "for Hakkar: he drains the raid, and only poisoned blood hurts him. The blood comes from the Sons of Hakkar." }, -- Zul'Gurub
	[329] = { zone = 139, entry = 139018, lore = "Prince Arthas killed the people of this city to keep them from the Scourge. The Scarlet Crusade holds one half now, and Baron Rivendare's dead the other.", bring = "a disease cure, and curse removal for Baroness Anastari and Maleki.", watch = "for Anastari, who takes over one of you, and for Ramstein's stun on the tank." }, -- Stratholme
	[349] = { zone = 405, lore = "The centaur bury their dead in the caves of Princess Theradras, who mourns Zaetar, the son of Cenarius they killed.", bring = "cures for poison and disease.", watch = "for Theradras: her gaze fears, her boulders stun, and her dust throws you." }, -- Maraudon
	[389] = { zone = 1637, lore = "Tunnels of lava right under Orgrimmar, where the Searing Blade cult hides from the Warchief who hunts it.", bring = "curse removal for Jergosh, and a poison cure for Bazzalan.", watch = "for Taragaman: his Uppercut throws you back, and lava is all around him." }, -- Ragefire Chasm
	[409] = { zone = 51, entry = 51004, lore = "Ragnaros the Firelord burns in the heart of Blackrock Mountain, where the Dark Iron dwarves once called him into the world.", bring = "Fire resistance, and curse removal for Lucifron, Gehennas, and Shazzrah.", watch = "for Baron Geddon's Living Bomb: whoever has it runs from the raid." }, -- Molten Core
	[429] = { zone = 357, entry = 357025, lore = "Eldre'Thalas, a city of the night elves older than the Sundering. Demons, ogres, and the last of its Highborne share the ruins.", bring = "curse removal for Lethtendris, cures for poison and disease in the east, and dispels.", watch = "for mind control (Kalendris) and fear (Kromcrush, Cho'Rush). The ogres in the north can be left alive, for a tribute at the end." }, -- Dire Maul
	[469] = { zone = 51, entry = 51004, lore = "Nefarian, eldest son of Deathwing, breeds a dragonflight of his own at the top of Blackrock Spire.", bring = "an Onyxia Scale Cloak for everyone: Shadow Flame kills those without one. Hourglass Sand for Chromaggus.", watch = "for Vaelastrasz's Burning Adrenaline, and Nefarian's call to each class in turn." }, -- Blackwing Lair
	[509] = { zone = 1377, lore = "The outer city of the qiraji, where General Rajaxx and Ossirian stand guard over the fallen kingdom.", bring = "Nature resistance, and poison cures.", watch = "for Ossirian: only the crystals make him weak, so plan the way from one to the next." }, -- Ruins of Ahn'Qiraj
	[531] = { zone = 1377, lore = "Under the temple lies C'Thun, an Old God the titans left for dead, whispering to the qiraji who serve him.", bring = "Nature resistance and poison cures for Huhuran and Viscidus, and Frost damage for Viscidus.", watch = "for Skeram's mind control, and C'Thun's Eye Beam: spread out before the first step inside." }, -- Temple of Ahn'Qiraj
	[532] = { zone = 41, entry = 41001, lore = "The tower of Medivh, the last Guardian. He is long dead, but the feasts, the plays, and the ghosts go on without him.", bring = "curse removal for Attumen, and something against fear for Nightbane.", watch = "for Aran's Flame Wreath: nobody moves. At Malchezaar, keep away from the infernals." }, -- Karazhan
	[533] = { zone = 65, entry = 65402, lore = "The flying necropolis of Kel'Thuzad, with a wing for each art of the Scourge.", bring = "poison and disease cures for the spiders and the plague wing, curse removal for Noth, and Frost resistance for Sapphiron.", watch = "for the dance at Heigan, the charges at Thaddius, and Sapphiron's breath: stand behind an ice block." }, -- Naxxramas
	[534] = { zone = 440, entry = 440022, lore = "The battle that ended the Third War: hold the camps of Jaina and Thrall until Archimonde reaches the World Tree.", bring = "the trinket for Archimonde: Tears of the Goddess, from Tyrande. Fire and Shadow resistance help.", watch = "for eight waves before each boss, and Kaz'rogal, who kills those without mana." }, -- Hyjal Summit
	[540] = { zone = 3483, entry = 3483007, lore = "The heart of Hellfire Citadel, where Warchief Kargath Bladefist trains the fel orcs of his Shattered Hand.", bring = "crowd control: the packs are large and hit hard.", watch = "for O'mrogg's fear, and Kargath's blade dance, which hits all near him." }, -- The Shattered Halls
	[542] = { zone = 3483, entry = 3483007, lore = "Here the fel orcs are made: with the blood of the pit lord Magtheridon, who hangs in chains below.", bring = "a poison cure for Broggok.", watch = "for Keli'dan's Burning Nova: run from him when he calls you closer. The Maker takes over one of you on heroic." }, -- The Blood Furnace
	[543] = { zone = 3483, entry = 3483007, lore = "The walls of Hellfire Citadel, from which the fel orcs watch the road to the Dark Portal.", bring = "curse removal for Omor.", watch = "for fire on the ground at Vazruden and his dragon Nazan, and healers that Gargolmar brings." }, -- Hellfire Ramparts
	[544] = { zone = 3483, entry = 3483007, lore = "Magtheridon once ruled Outland. Illidan took it from him and keeps him under the citadel, bled for his fel orcs.", bring = "five people who click the cubes, and five who take over from them.", watch = "for Blast Nova: only all five cubes at once stop it. Later the ceiling falls." }, -- Magtheridon's Lair
	[545] = { zone = 3521, lore = "Lady Vashj's naga pump the water out of Zangarmarsh from here, to give Illidan power over all that Outland drinks.", bring = "a magic dispel for Thespia.", watch = "for Kalithresh's tanks: break the one he drinks from at once. Steamrigger calls gnomes who repair him." }, -- The Steamvault
	[546] = { zone = 3521, lore = "The naga feed on what grows here, and the marsh giants and beasts of the bog have been twisted by it.", bring = "a disease cure for the trash.", watch = "for Hungarfen's mushrooms: move away as they grow. The Black Stalker throws one of you into the air." }, -- The Underbog
	[547] = { zone = 3521, lore = "The Broken who fled to Zangarmarsh are worked to death here for the pumps of Coilfang Reservoir.", bring = "a poison cure for Quagmirran.", watch = "for Mennu's totems, and Rokmar's Grievous Wound, which bleeds until you are healed to full." }, -- The Slave Pens
	[548] = { zone = 3521, lore = "Lady Vashj, once handmaiden of Queen Azshara, holds the deepest cavern of Coilfang for Illidan.", bring = "Nature and Frost resistance for the tanks of Hydross.", watch = "for the water at the Lurker, Leotheras's inner demons, and Vashj's tainted cores, which pass from hand to hand." }, -- Serpentshrine Cavern
	[550] = { zone = 3523, entry = 3523027, lore = "Kael'thas took the keep from the naaru, and from it he sells the last of the blood elves' hope to the Burning Legion.", bring = "a raid that knows its places: Kael'thas has five phases.", watch = "for Solarian's Wrath, which makes one of you a bomb, and the seven weapons Kael'thas throws at you: pick them up." }, -- Tempest Keep
	[552] = { zone = 3523, entry = 3523027, lore = "The naaru's prison for what was too dangerous to kill. Its warden is no longer himself, and the cells stand open.", bring = "a magic dispel for Zereketh's Seed of Corruption and Skyriss's fear.", watch = "for Skyriss's mind control, and Dalliah's whirlwind: interrupt the heal after it." }, -- The Arcatraz
	[553] = { zone = 3523, entry = 3523027, lore = "The gardens of Tempest Keep, where the blood elves grow plants no world has seen before.", bring = "a disease cure for Laj.", watch = "for Thorngrin's Sacrifice, which stuns one of you while he heals, and for Freywinn's seedlings." }, -- The Botanica
	[554] = { zone = 3523, entry = 3523027, lore = "The forge of Tempest Keep, where Pathaleon the Calculator builds the machines for Kael'thas's plans.", bring = "patience after the elevator: the packs come to you, one after another.", watch = "for Capacitus's charges, plus and minus, on heroic, and Sepethrea's fire, which follows one of you." }, -- The Mechanar
	[555] = { zone = 3519, entry = 3519402, lore = "The Shadow Council called Murmur, a being of pure sound, and blew Auchindoun apart. It is still down here.", bring = "a magic dispel for Murmur's Sonic Shock and Hellmaw's fear.", watch = "for Murmur's Sonic Boom: run from him when he draws breath. Blackheart sets the whole group on each other." }, -- Shadow Labyrinth
	[556] = { zone = 3519, entry = 3519402, lore = "The arakkoa of Talon King Ikiss took the ruin of Auchindoun for the sign of their god and wait here for his return.", bring = "a magic dispel for Ikiss's Polymorph.", watch = "for Ikiss's Arcane Explosion: hide behind a pillar when he blinks. Syth calls four elementals." }, -- Sethekk Halls
	[557] = { zone = 3519, entry = 3519402, lore = "Ethereals of the Consortium's rivals plunder the graves of the draenei for whatever still holds magic.", bring = "dispels: most of the trash casts.", watch = "for Pandemonius's shield: stop your spells. At Shaffar, kill the beacons before they become more ethereals." }, -- Mana-Tombs
	[558] = { zone = 3519, entry = 3519402, lore = "The draenei priests who watched over the dead heard them too long. Exarch Maladaar now calls the souls back.", bring = "curse removal and poison cures for the trash.", watch = "for Shirrak: he slows every spell near him. Maladaar steals one of your souls and fears everyone." }, -- Auchenai Crypts
	[560] = { zone = 440, entry = 440022, lore = "Years before the Third War, Thrall must escape Durnholde Keep, or there will be no new Horde.", bring = "a magic dispel for Skarloc's stun, and poison cures.", watch = "for Thrall himself: if he dies, you start the walk again. Epoch Hunter ends it." }, -- Old Hillsbrad Foothills
	[564] = { zone = 3520, entry = 3520019, lore = "Once the holiest place of the draenei, then the Legion's fortress. Illidan, the Betrayer, waits on its roof.", bring = "Shadow resistance for Mother Shahraz.", watch = "for the spine at Naj'entus, the ghosts at Teron Gorefiend, and Illidan's flames." }, -- Black Temple
	[565] = { zone = 3522, entry = 3522400, lore = "Gruul the Dragonkiller hung the black dragons on the peaks of Blade's Edge, and the ogres there call his sons their kings.", bring = "five who can tank or hold: Maulgar brings four friends.", watch = "for Shatter: spread out after Ground Slam. Gruul grows stronger the longer it takes." }, -- Gruul's Lair
	[568] = { zone = 3433, lore = "Warlord Zul'jin lost an eye and an arm to the high elves, and now gives his forest trolls the strength of their animal gods.", bring = "healing for bleeds: Nalorakk and Zul'jin.", watch = "for the clock: the prisoners live only if you are fast. At Akil'zon, stand under the one he lifts." }, -- Zul'Aman
	[574] = { zone = 495, lore = "The vrykul have woken from a long sleep in Howling Fjord, and Ingvar the Plunderer fights for the favor of the Lich King.", bring = "curse removal for Ingvar.", watch = "for Keleseth's Frost Tomb: break it fast. Ingvar gets up again, and his smash stuns whoever stands before him." }, -- Utgarde Keep
	[575] = { zone = 495, lore = "King Ymiron holds court above the keep, where vrykul are judged worthy to join the Lich King's undead.", bring = "a disease cure and a magic dispel for Ymiron.", watch = "for Skadi: shoot his drake down with the harpoons. At Ymiron, stop hitting while Bane is on him." }, -- Utgarde Pinnacle
	[576] = { zone = 3537, entry = 3537060, lore = "The lair of the blue dragonflight, where Malygos pulls the magic of the world together to take it from mortals.", bring = "dispels: most of the trash casts.", watch = "for Keristrasza: keep moving, or the cold grows on you. Anomalus's rifts must go before he does." }, -- The Nexus
	[578] = { zone = 3537, entry = 3537400, lore = "The rings above the Nexus, where dragons you set free carry you against the servants of Malygos.", bring = "a plan for the drakes: ruby, amber, and emerald play together.", watch = "for Urom's explosion: hide behind a pillar. At Eregos, stop when he shifts away." }, -- The Oculus
	[580] = { zone = 4080, entry = 4080009, lore = "Kael'thas gave the well of his people to Kil'jaeden, and the lord of the Burning Legion is climbing out of it.", bring = "curse removal for Kalecgos's demon, and Fire and Shadow resistance.", watch = "for Brutallus's Burn, Felmyst's fog, and the orbs of the blue dragon at Kil'jaeden." }, -- Sunwell Plateau
	[585] = { zone = 4080, entry = 4080000, lore = "Kael'thas lived through Tempest Keep, barely. In the palace on Quel'Danas he makes his last stand for the Legion.", bring = "crowd control and dispels for Priestess Delrissa and her friends.", watch = "for Selin's crystals: break the one he drinks from. At Kael'thas you float: stay away from the orbs." }, -- Magisters' Terrace
	[595] = { zone = 139, entry = 139400, lore = "The day Arthas turned on his own people. The infinite dragons want to change it, and you must see that it happens.", bring = "curse removal for Salramm and Epoch.", watch = "for the clock on heroic: 25 minutes for the Infinite Corruptor. Mal'Ganis puts one of you to sleep." }, -- The Culling of Stratholme
	[599] = { zone = 67, entry = 67024, lore = "The halls where the titans shaped the earthen. Brann Bronzebeard wants their secrets, and the iron dwarves want him dead.", bring = "a magic dispel for the Maiden of Grief and Sjonnir.", watch = "for the Tribunal: keep Brann alive. At Krystallus, spread out before he shatters you." }, -- Halls of Stone
	[600] = { zone = 394, entry = 394013, lore = "The Drakkari gave up this keep to the Scourge, and what the necromancers do with their dead goes on day and night.", bring = "curse removal for Novos, and cures for poison and disease.", watch = "for King Dred's fear and bleeds, and Tharon'ja, who takes the flesh off your bones: use the new abilities." }, -- Drak'Tharon Keep
	[601] = { zone = 65, lore = "The kingdom of the nerubians, beaten by the Lich King, whose dead king Anub'arak now rules it for him.", bring = "curse removal for Krik'thir, and a poison cure for Hadronox.", watch = "for Anub'arak's Pound: step out from in front of him." }, -- Azjol-Nerub
	[602] = { zone = 67, entry = 67024, lore = "Loken, the keeper who betrayed the titans' watch over Ulduar, waits at the end of a hall of iron and storm.", bring = "strong healing for Loken.", watch = "for Loken: his shockwave hurts more the farther you stand. At Ionar, spread out; at Bjarngrim, stop casting when he reflects." }, -- Halls of Lightning
	[603] = { zone = 67, entry = 67024, lore = "The titans built Ulduar as the prison of Yogg-Saron. Its keepers have lost their minds, and the prison is open.", bring = "people who can drive: the first boss is fought from siege engines.", watch = "for hard modes, a harder fight of your own choice at most bosses. At Yogg-Saron, look away from him, and mind your sanity." }, -- Ulduar
	[604] = { zone = 66, entry = 66031, lore = "The Drakkari killed their own animal gods to use their power against the Scourge, and the high prophet Gal'darah leads them.", bring = "a poison cure for Slad'ran, and healing for bleeds.", watch = "for Slad'ran's Poison Nova: run from him. Interrupt Moorabi before he turns into a mammoth." }, -- Gundrak
	[608] = { zone = 4395, entry = 4395010, lore = "Dalaran's prison, under attack: the blue dragons open portals inside it to break the city from within.", bring = "a full group at the door: 18 portals, and no time between them.", watch = "for the seal on the door: too many attackers break it. Two prisoners are let out on the way, and Cyanigosa comes last." }, -- The Violet Hold
	[615] = { zone = 65, entry = 65048, lore = "Under Wyrmrest Temple, Sartharion guards the eggs of the twilight dragonflight for its unknown master.", bring = "Fire resistance.", watch = "for the walls of fire: find the gap. Each of the three drakes you leave alive makes it harder and pays better." }, -- The Obsidian Sanctum
	[616] = { zone = 3537, entry = 3537400, lore = "Malygos, Aspect of Magic, would sooner drain the world of magic than let mortals use it. His own have come to stop him.", bring = "a word on the drakes before you start: the last phase is flown.", watch = "for the sparks: kill them where you stand. When he breathes in, get under the shield." }, -- The Eye of Eternity
	[619] = { zone = 65, lore = "The oldest halls of the nerubians, sunk far below Azjol-Nerub, where faceless servants of an Old God have woken.", bring = "a disease cure for Elder Nadox, and curse removal for Herald Volazj.", watch = "for Volazj's Insanity, in which each of you fights the others alone. Taldaram holds one of you until you hit him hard." }, -- Ahn'kahet: The Old Kingdom
	[624] = { zone = 4197, lore = "A titan vault under Wintergrasp Fortress. Whoever holds the fortress may fight the stone watchers inside.", bring = "the fortress: the vault opens only to the side that holds Wintergrasp.", watch = "for Emalon's overcharged minion: kill it at once. At Koralon and Toravon, keep out of the fire and the frost." }, -- Vault of Archavon
	[631] = { zone = 210, entry = 210023, lore = "The fortress of the Lich King, around the Frozen Throne where Arthas put on the helm. This is where it ends.", bring = "a disease cure for Rotface and the Lich King, and Frost resistance for Sindragosa.", watch = "for Defile: move off at once, or it swallows the platform. Before that, stay near the others at Festergut and away from them at Sindragosa's tomb." }, -- Icecrown Citadel
	[632] = { zone = 210, entry = 210023, lore = "The Scourge feeds its engines here with souls, and Jaina and Sylvanas both want what lies behind them.", bring = "an interrupt for the Devourer of Souls.", watch = "for Mirrored Soul: stop hitting, or you kill your own friend. At Bronjahm, stand close to him in the storm." }, -- The Forge of Souls
	[649] = { zone = 210, lore = "Tirion Fordring tests the best of Azeroth in the coliseum of the Argent Crusade, while something listens under the ice.", bring = "dispels for Lord Jaraxxus and the Faction Champions, and curse removal.", watch = "for the floor: Anub'arak waits under it. At the Val'kyr twins, match your color." }, -- Trial of the Crusader
	[650] = { zone = 210, lore = "The five best of each side meet in the lists, on horseback first, before the Black Knight ends the games.", bring = "a lance from the rack: you can't joust without one.", watch = "for your shields on horseback: keep three up. The Black Knight gets up twice." }, -- Trial of the Champion
	[658] = { zone = 210, entry = 210023, lore = "Slaves dig saronite, the blood of an Old God, for the Scourge under the eye of Scourgelord Tyrannus.", bring = "a poison cure for Ick.", watch = "for Garfrost's cold: hide behind the ore. Run from Ick when Krick sends him after you." }, -- Pit of Saron
	[668] = { zone = 210, entry = 210023, lore = "Frostmourne stands here without its master, and the Lich King is on his way back for it.", bring = "curse removal for Marwyn, and a magic dispel for Falric.", watch = "for ten waves, Falric and Marwyn among them. Then the Lich King walks after you: at each wall of ice, kill what he calls before he arrives." }, -- Halls of Reflection
	[724] = { zone = 65, entry = 65048, lore = "The black dragons came for the red dragons' own sanctum under Wyrmrest Temple, and Halion opened a second world inside it.", bring = "a magic dispel for Halion's Fiery Combustion.", watch = "for the cutter in the twilight: move with it. Fight Halion evenly on both sides." }, -- The Ruby Sanctum
	["229R"] = { zone = 51, entry = 51004, lore = "Warchief Rend Blackhand holds the upper spire for Nefarian, and General Drakkisath guards the way to Blackwing Lair.", bring = "Fire resistance: Emberseer, the Beast, and Drakkisath all burn.", watch = "for the Beast's fear, and Drakkisath's Conflagration, which takes the tank out of the fight." }, -- Upper Blackrock Spire
}
function J.InstanceNote(inst) return J.INSTANCE_NOTES[inst.map == BLACKROCK_SPIRE and inst.raid and "229R" or inst.map] end

local COLUMNS, TILE_HEIGHT, ART_HEIGHT, GAP = 4, 128, 84, 8
local BAR_HEIGHT, RESULT_ROW = 56, 30
local LEAST_ASKED = 3 -- letters the server's search needs

local home = CreateFrame("Frame", nil, J.pageArea)
home:SetAllPoints(J.pageArea)

-----------------------------------------
-- entries

local entries

local function lockByView()
	for _, e in ipairs(entries or {}) do e.era = J.ViewFor(KEY) == "C" and e.stage or 0 end
end
J.On("MASTER_VIEW", lockByView) -- before the page's own, which draws

local function buildEntries(list)
	local out = {}
	for _, inst in ipairs(list) do
		for tier in pairs(inst.tiers) do
			local era = 99
			for _, v in ipairs(J.VariantsFor(inst, tier)) do era = math.min(era, v.reqState or 0) end
			local low, high = J.TierLevels(inst, tier)
			local best = not inst.raid and (inst.targetLevel or 0) > 0 and inst.targetLevel or (low + high) / 2
			local short = inst.map == BLACKROCK_SPIRE and (inst.raid and "UBRS" or "LBRS") or ACRONYMS[inst.map]
			local words = { inst.name:lower() }
			for word in (short or ""):gmatch("[^, ]+") do table.insert(words, word:lower()) end
			table.insert(out, { id = inst.id * 10 + tier, inst = inst, tier = tier, name = inst.name, stage = J.Has(J.HELLO_PROGRESSION) and era or 0, low = low, high = high, best = best, short = short, words = words })
		end
	end
	table.sort(out, function (a, b)
		if a.stage ~= b.stage then return a.stage < b.stage end
		if a.inst.raid ~= b.inst.raid then return not a.inst.raid end
		local x, y = a.inst.raid and raidRank[a.inst.map] or a.best, b.inst.raid and raidRank[b.inst.map] or b.best
		if (x or 99) ~= (y or 99) then return (x or 99) < (y or 99) end
		return a.name < b.name
	end)
	return out
end

local function count(e) return J.BossCount(e.inst, J.ViewFor(KEY)) end
local function cleared(e, view)
	local done, total = J.BossCount(e.inst, view)
	return done ~= nil and total > 0 and done >= total
end
local function started(e, view)
	local done = J.BossCount(e.inst, view) or 0
	return done > 0 and not cleared(e, view)
end

-- The name whole or in part, or the start of an acronym.
local function matches(e, text)
	if e.words[1]:find(text, 1, true) then return true end
	for i = 2, #e.words do if e.words[i]:sub(1, #text) == text then return true end end
	return false
end

J.UseFilter(KEY, {
	J.Filters.Progress(cleared, { "cleared", "Fully cleared" }, { "untouched", "Not started" }, { "started", "In progress", started }),
	J.Filters.Locked(cleared),
})

-----------------------------------------
-- Organize

local ICONS = "Interface\\Icons\\"
local DUNGEONS = { id = "D", order = 1, name = "Dungeons", icon = ICONS .. "Achievement_Boss_EdwinVancleef" }
local RAIDS = { id = "R", order = 2, name = "Raids", icon = ICONS .. "INV_Misc_Bone_HumanSkull_01" }
local CONTINENTS = { ek = 1, kal = 2, out = 3, nor = 4 }
local LEVELS = { { 30, "Level 15 to 29", 20 }, { 45, "Level 30 to 44", 40 }, { 60.5, "Level 45 to 60", 60 }, { 70.5, "Level 61 to 70", 70 }, { 999, "Level 71 to 80", 80 } }

local function kindNode(e) return e.inst.raid and RAIDS or DUNGEONS end
local function expansionNode(e) return J.EXPANSIONS[e.tier + 1] end
local function under(top, node) return { top, J.Derive(node, { id = top.id .. "/" .. node.id }) } end

local continentOf -- [zone's name] = its continent's row
local function continentNode(e)
	if not continentOf then
		local rows = {}
		for _, c in ipairs(J.WORLD_CONTINENTS) do rows[c.key] = { id = c.key, order = CONTINENTS[c.key] or 9, name = c.name, icon = J.NameIcon(c.name) } end
		continentOf = { [""] = { id = "elsewhere", order = 10, name = "Elsewhere", icon = J.NameIcon("Dalaran") } }
		for _, z in pairs(J.WORLD_ZONES) do continentOf[z.name] = rows[z.continent] end
	end
	return continentOf[e.inst.zone] or continentOf[""]
end
local function levelNode(e)
	for i, l in ipairs(LEVELS) do if e.best < l[1] then return { id = "l" .. i, order = i, name = l[2], icon = ICONS .. "Achievement_Level_" .. l[3] } end end
end
local function stageNode(e)
	return { id = "s" .. e.stage, order = e.stage, name = "Stage " .. e.stage, icon = J.FACETS.expansion:of(e).icon, tip = J.TIER_NAMES[e.stage] }
end

local ORDERS = {
	{ key = "expansion", name = "By expansion", tip = "Each expansion's dungeons and raids.", path = function (e) return under(expansionNode(e), kindNode(e)) end },
	{ key = "kind", name = "By type", tip = "Dungeons, then raids, each by expansion.", path = function (e) return under(kindNode(e), expansionNode(e)) end },
	{ key = "zone", name = "By zone", tip = "Where the entrance is.", path = function (e)
		local zone = e.inst.zone ~= "" and e.inst.zone or "Unknown"
		return under(continentNode(e), { id = zone, name = zone, icon = J.NameIcon(zone) })
	end },
	{ key = "level", name = "By level", tip = "The levels each one is made for.", path = function (e) return under(levelNode(e), kindNode(e)) end },
	{ key = "stage", name = "By progression stage", tip = "The stage that opens each one.", when = function () return J.Has(J.HELLO_PROGRESSION) end, path = function (e) return under(stageNode(e), kindNode(e)) end },
}

-----------------------------------------
-- the raid tiers

-- { stage, raids = { entries }, also = { names of dungeons it opens beside them } }, by stage. Upper Blackrock Spire is no tier's raid.
local function raidTiers()
	local byStage, out = {}, {}
	for _, e in ipairs(entries) do
		if e.inst.raid and e.inst.map ~= BLACKROCK_SPIRE then
			local t = byStage[e.stage]
			if not t then
				t = { stage = e.stage, raids = {}, also = {} }
				byStage[e.stage] = t
				table.insert(out, t)
			end
			table.insert(t.raids, e)
		end
	end
	for _, e in ipairs(entries) do if not e.inst.raid and byStage[e.stage] then table.insert(byStage[e.stage].also, e.name) end end
	table.sort(out, function (a, b) return a.stage < b.stage end)
	return out
end

local function namesOf(tier)
	local names = {}
	for _, e in ipairs(tier.raids) do table.insert(names, e.name) end
	if #names < 3 then return table.concat(names, " and ") end
	names[#names] = "and " .. names[#names]
	return table.concat(names, ", ")
end

-- The open tier, and the two after it. nil for a character that isn't progressing, or is done with it.
local function currentTiers()
	if not J.Has(J.HELLO_PROGRESSION) or (J.state or 18) >= 18 then return nil end
	local all, at = raidTiers(), 0
	for i, t in ipairs(all) do if not J.StageLocked(t.stage) then at = i end end
	return all[at], all[at + 1], all[at + 2]
end

local function createTierBar(parent, page)
	local bar = J.CreateInset(parent)
	bar:SetHeight(BAR_HEIGHT)
	bar.cells = {}
	for i = 1, 3 do
		local c = CreateFrame("Button", nil, bar)
		c.title = c:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		c.name = c:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		c.how = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		for n, fs in ipairs({ c.title, c.name, c.how }) do
			fs:SetPoint("TOPLEFT", c, "TOPLEFT", 8, 6 - n * 14)
			fs:SetPoint("RIGHT", c, "RIGHT", -8, 0)
			fs:SetHeight(n == 2 and 14 or 12)
			fs:SetJustifyH("LEFT")
		end
		c.how:SetTextColor(0.75, 0.75, 0.75)
		J.CreateHighlight(c, 0.2)
		J.SetTooltip(c, function (tip, self)
			local t = self.tier
			if not t then return end
			tip:AddLine(self.title:GetText())
			tip:AddLine(namesOf(t), 1, 1, 1, true)
			if #t.also > 0 then tip:AddLine("Dungeons of this stage: " .. table.concat(t.also, ", ") .. ".", 0.8, 0.8, 0.8, true) end
			if self.howText then tip:AddLine(self.howText .. ".", 0.8, 0.8, 0.8, true) end
			tip:AddLine("Click to list what this stage opens.", 0.5, 1, 0.5)
		end)
		c:SetScript("OnClick", function (self)
			if self.tier then J.Step(page.OpenAt, "stage", "s" .. self.tier.stage) end
		end)
		bar.cells[i] = c
	end
	function bar:Update(width)
		local open, second, third = currentTiers()
		setShown(self, open ~= nil)
		if not open then return false end
		local each = (width - 8) / 3
		for i, t in ipairs({ open, second or false, third or false }) do
			local c = self.cells[i]
			setShown(c, t and true or false)
			c.tier = t or nil
			if t then
				c:ClearAllPoints()
				c:SetPoint("TOPLEFT", self, "TOPLEFT", 4 + (i - 1) * each, -4)
				c:SetSize(each, BAR_HEIGHT - 8)
				c.title:SetText((i == 1 and "Your raid tier" or i == 2 and "Next" or "After that") .. ", stage " .. t.stage)
				J.FitText(c.name, namesOf(t), each - 16, GameFontHighlight, GameFontHighlightSmall)
				c.howText = i > 1 and J.STAGE_OPENED_BY[t.stage] or nil
				if i == 1 then
					-- The stage is this character's own, and so is the count.
					local done, total = 0, 0
					for _, e in ipairs(t.raids) do
						local d, n = J.BossCount(e.inst, "C")
						done, total = done + (d or 0), total + (n or 0)
					end
					c.how:SetText(total > 0 and J.Count(done, total) .. " bosses defeated by this character" or "")
				else
					c.how:SetText(c.howText or "")
				end
			end
		end
		return true
	end
	return bar
end

-----------------------------------------
-- a tile

local GENERIC_BG = "Interface\\LFGFrame\\UI-LFG-BACKGROUND-QUESTPAPER"

-- The Dungeon Finder's art of an instance on a texture of its own shape, cropped to it: across is how much of the art's width shows. For the instance's page too.
function J.SetInstanceArt(texture, inst, width, height)
	if inst.texture and texture:SetTexture("Interface\\LFGFrame\\UI-LFG-BACKGROUND-" .. inst.texture) then
		-- The picture fills 0.03 to 0.66 across and 0.05 to 0.62 down of its file, which is twice as wide as high.
		local down = math.min(0.57, 0.63 * 2 * height / width)
		local top = 0.05 + (0.57 - down) / 2
		texture:SetTexCoord(0.03, 0.66, top, top + down)
		texture:SetVertexColor(1, 1, 1)
	else
		texture:SetTexture(GENERIC_BG)
		texture:SetTexCoord(0, 0.6, 0, 0.6 * height / width)
		texture:SetVertexColor(0.5, 0.45, 0.4)
	end
end

local function levelsText(e) return e.low == e.high and "Level " .. e.low or "Level " .. e.low .. "-" .. e.high end

-- "1-10M (5M stock)", or each size of a raid that has several.
local function playersText(e)
	local list, seen = {}, {}
	for _, v in ipairs(J.VariantsFor(e.inst, e.tier)) do
		local text = J.ModeSizeText(e.inst, v)
		if not seen[text] then
			seen[text] = true
			table.insert(list, { v.players, text })
		end
	end
	table.sort(list, function (a, b) return a[1] < b[1] end)
	for i, l in ipairs(list) do list[i] = l[2] end
	return table.concat(list, " or ")
end

local CHECK = "|TInterface\\RaidFrame\\ReadyCheck-Ready:14:14|t"

local function tileTip(self)
	local e = self.entry
	if not e then return end
	local inst, view = e.inst, J.ViewFor(KEY)
	local function draw(bosses)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(e.name .. " |cffffffff(" .. (e.low == e.high and e.low or e.low .. "-" .. e.high) .. ")|r")
		GameTooltip:AddLine((inst.raid and "Raid, " or "Dungeon, ") .. playersText(e), 1, 1, 1)
		local text = J.BossCountText(inst, view)
		if text then GameTooltip:AddDoubleLine(J.BossCountName(inst) .. " defeated", text, 1, 0.82, 0, 1, 1, 1) end
		-- the rares last, as in the instance's own list
		for _, rare in ipairs({ false, true }) do
			for _, b in ipairs(text and bosses or {}) do
				local done = J.BossDefeated(inst, b, view)
				if done ~= nil and J.IsRareBoss(inst, b) == rare then
					GameTooltip:AddDoubleLine(b.name .. (rare and " (rare)" or ""), done and CHECK or " ", done and 0.25 or 0.6, done and 1 or 0.6, done and 0.25 or 0.6, 1, 1, 1)
				end
			end
		end
		J.AddLockLine(GameTooltip, e.era)
		GameTooltip:Show()
	end
	local answered = false
	J.LoadBosses(inst, function (bosses)
		answered = true
		if self.entry == e and self.hovered then draw(bosses) end
	end)
	if not answered then draw() end
end

local function makeTile(parent)
	local t = CreateFrame("Button", nil, parent)
	t:SetHeight(TILE_HEIGHT)
	t.art = t:CreateTexture(nil, "BACKGROUND")
	t.art:SetPoint("TOPLEFT", t, "TOPLEFT", 3, -3)
	t.art:SetPoint("TOPRIGHT", t, "TOPRIGHT", -3, -3)
	t.art:SetHeight(ART_HEIGHT)
	t.strip = t:CreateTexture(nil, "BACKGROUND")
	t.strip:SetTexture(0.08, 0.06, 0.03, 1)
	t.strip:SetPoint("TOPLEFT", t.art, "BOTTOMLEFT")
	t.strip:SetPoint("BOTTOMRIGHT", t, "BOTTOMRIGHT", -3, 3)
	t.icon = t:CreateTexture(nil, "ARTWORK")
	t.icon:SetSize(36, 36)
	t.icon:SetPoint("TOPLEFT", t, "TOPLEFT", 9, -9)
	t.name = t:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	t.name:SetPoint("TOPLEFT", t.art, "BOTTOMLEFT", 7, -4)
	t.name:SetPoint("RIGHT", t, "RIGHT", -8, 0)
	t.name:SetHeight(14)
	t.name:SetJustifyH("LEFT")
	t.bosses = t:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	t.bosses:SetPoint("TOPRIGHT", t.name, "BOTTOMRIGHT", 0, -3)
	t.sub = t:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	t.sub:SetPoint("TOPLEFT", t.name, "BOTTOMLEFT", 0, -3)
	t.sub:SetPoint("RIGHT", t.bosses, "LEFT", -4, 0)
	t.sub:SetHeight(12)
	t.sub:SetJustifyH("LEFT")
	t.lock = J.CreateLock(t, 22)
	t.lock:SetPoint("TOPRIGHT", t, "TOPRIGHT", -8, -8)
	t.opens = t:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	t.opens:SetPoint("BOTTOM", t.art, "BOTTOM", 0, 6)
	t.opens:SetShadowOffset(1, -1)
	t.yours = J.CreateTag(t)
	t.yours:SetPoint("TOPRIGHT", t, "TOPRIGHT", -8, -8)
	t.yours.back = t.yours:CreateTexture(nil, "BACKGROUND")
	t.yours.back:SetTexture(0.1, 0.3, 0.42, 0.95)
	t.yours.back:SetAllPoints(t.yours)
	t.yours:Set("Your tier")
	t.border = CreateFrame("Frame", nil, t)
	t.border:SetAllPoints(t)
	J.SetBox(t.border, 14)
	t.border:EnableMouse(false)
	-- The border says how far it is; the pointer brightens the tile.
	J.CreateHighlight(t, 0.35)
	t:SetScript("OnEnter", function (self) self.hovered = true tileTip(self) end)
	t:SetScript("OnLeave", function (self) self.hovered = nil GameTooltip:Hide() end)
	t:SetScript("OnClick", function (self)
		if self.entry then J.OpenInstance(self.entry.inst.id, { tier = self.entry.tier }) end
	end)
	return t
end

-- How far an instance is: the colors of a tile's border and name.
local SUB_COLOR = { 0.83, 0.78, 0.66 }
local CLEARED = { border = { 0.25, 1, 0.25, 1 }, name = { 0.25, 1, 0.25 } }
local STARTED = { border = { 1, 0.82, 0, 1 }, name = { 1, 0.82, 0 } }
local UNTOUCHED = { border = { 1, 1, 1, 1 }, name = { 1, 0.82, 0 } }
local LOCKED = { border = { 0.4, 0.4, 0.4, 1 }, name = { 0.6, 0.6, 0.6 }, sub = { 0.6, 0.6, 0.6 } }

local function drawTile(t, e, width, yours)
	t.entry = e
	t:SetWidth(width)
	J.SetInstanceArt(t.art, e.inst, width - 6, ART_HEIGHT)
	local icon = e.inst.texture and "Interface\\LFGFrame\\LFGIcon-" .. e.inst.texture
	if icon and t.icon:SetTexture(icon) then
		J.SetPortrait(t.icon, icon)
		t.icon:Show()
	else
		t.icon:Hide()
	end
	local locked = J.StageLocked(e.era)
	t.art:SetDesaturated(locked)
	t.icon:SetDesaturated(locked)
	setShown(t.lock, locked)
	t.opens:SetText(locked and J.StageTag(e.era) or "")
	setShown(t.yours, yours and not locked)
	t.name:SetText(e.name)
	t.sub:SetText(levelsText(e))
	local text, complete = J.BossCountText(e.inst, J.ViewFor(KEY))
	t.bosses:SetText(text or "")
	local state = locked and LOCKED or complete and CLEARED or (count(e) or 0) > 0 and STARTED or UNTOUCHED
	t.name:SetTextColor(unpack(state.name))
	t.sub:SetTextColor(unpack(state.sub or SUB_COLOR))
	t.border:SetBackdropBorderColor(unpack(state.border))
end

-----------------------------------------
-- a boss or an item the search found

local function makeResult(parent)
	local b = CreateFrame("Button", nil, parent)
	b:SetHeight(RESULT_ROW)
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetSize(24, 24)
	b.icon:SetPoint("LEFT", b, "LEFT", 4, 0)
	b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	b.text:SetPoint("TOPLEFT", b.icon, "TOPRIGHT", 6, 1)
	b.text:SetPoint("RIGHT", b, "RIGHT", -4, 0)
	b.text:SetHeight(14)
	b.text:SetJustifyH("LEFT")
	b.sub = b:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	b.sub:SetPoint("TOPLEFT", b.text, "BOTTOMLEFT", 0, -1)
	b.sub:SetPoint("RIGHT", b, "RIGHT", -4, 0)
	b.sub:SetHeight(12)
	b.sub:SetJustifyH("LEFT")
	J.CreateHighlight(b)
	b:SetScript("OnClick", function (self)
		local r = self.found
		J.OpenInstance(r.instance, r.kind == "L" and { boss = r.boss, variant = r.variant, tab = "loot" } or { boss = r.boss })
	end)
	b:SetScript("OnEnter", function (self) if self.item then J.ShowItemTooltip(self, self.item) end end)
	b:SetScript("OnLeave", function () GameTooltip:Hide() end)
	return b
end

local function drawResult(b, r, inst)
	b.found, b.item = r, r.item
	local function bossName(set)
		J.LoadBosses(inst, function (bosses)
			if b.found ~= r then return end
			for _, boss in ipairs(bosses or {}) do if boss.key == r.boss then set(boss.name) end end
		end)
	end
	if r.kind == "B" then
		b.icon:SetTexture("Interface\\TargetingFrame\\UI-TargetingFrame-Skull")
		b.icon:SetTexCoord(0, 1, 0, 1)
		b.text:SetText("Boss")
		b.text:SetTextColor(1, 1, 1)
		b.sub:SetText(inst.name)
		bossName(function (name) b.text:SetText(name) end)
	else
		b.icon:SetTexture(J.ItemIcon(r.item))
		b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
		local name = GetItemInfo(r.item)
		if not name then J.QueryItem(r.item) end
		b.text:SetText(name or "Item " .. r.item)
		b.text:SetTextColor(J.QualityColor(r.quality))
		b.sub:SetText(J.Chance(r.chance) .. " - " .. inst.name)
		bossName(function (boss) b.sub:SetText(J.Chance(r.chance) .. " - " .. boss .. ", " .. inst.name) end)
	end
end

-----------------------------------------
-- the wall: the tier bar, the tiles, and what else a search found

local wall = {}

local function buildWall(frame, page)
	wall.frame = frame
	wall.bar = createTierBar(frame, page)
	wall.bar:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
	wall.bar:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
	wall.pane = J.CreateInset(frame)
	wall.pane:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
	wall.area = J.CreateScrollArea(wall.pane)
	wall.area:SetPoint("TOPLEFT", wall.pane, "TOPLEFT", 8, -8)
	wall.area:SetPoint("BOTTOMRIGHT", wall.pane, "BOTTOMRIGHT", -28, 8)
	wall.area:SetScript("OnMouseWheel", function (self, delta)
		local most = math.max(0, self.content:GetHeight() - self:GetHeight())
		self:SetVerticalScroll(math.max(0, math.min(most, self:GetVerticalScroll() - delta * 68)))
	end)
	local content = wall.area.content
	wall.tiles = J.CreatePool(function () return makeTile(content) end)
	wall.results = J.CreatePool(function () return makeResult(content) end)
	wall.heads = J.CreatePool(function ()
		local fs = content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		fs:SetJustifyH("LEFT")
		return fs
	end)
	wall.empty = wall.pane:CreateFontString(nil, "OVERLAY", "GameFontDisableLarge")
	wall.empty:SetPoint("CENTER", wall.pane, "CENTER")
	wall.area:HookScript("OnSizeChanged", function () if page.data and home:IsVisible() then page.DrawList() end end)
end

-- What the server finds beside the instances, asked once for each text.
local function lookUp(page)
	local text = page.search:Text():lower()
	if text == "" or #text < LEAST_ASKED then
		wall.asked, wall.found = nil, nil
		return
	end
	if wall.asked == text then return end
	wall.asked, wall.found = text, nil
	J.Search(text, function (list)
		if wall.asked ~= text then return end
		wall.found = list or {}
		if home:IsVisible() then page.DrawList() end
	end)
end

local function drawWall(_, page)
	lookUp(page)
	local bar = wall.bar:Update(wall.frame:GetWidth() or 0)
	wall.pane:SetPoint("TOPLEFT", wall.frame, "TOPLEFT", 0, bar and -BAR_HEIGHT - 4 or 0)
	wall.tiles:Reset()
	wall.results:Reset()
	wall.heads:Reset()
	local open = currentTiers()
	local content, width = wall.area.content, math.max(200, (wall.area:GetWidth() or 0) - 4)
	local each, y = math.floor((width - GAP * (COLUMNS - 1)) / COLUMNS), 0
	for i, e in ipairs(page.entries) do
		local t = wall.tiles:Get()
		local column, row = (i - 1) % COLUMNS, math.floor((i - 1) / COLUMNS)
		t:ClearAllPoints()
		t:SetPoint("TOPLEFT", content, "TOPLEFT", column * (each + GAP), -row * (TILE_HEIGHT + GAP))
		drawTile(t, e, each, open and e.inst.raid and e.inst.map ~= BLACKROCK_SPIRE and e.stage == open.stage)
		y = (row + 1) * (TILE_HEIGHT + GAP)
	end
	local found = 0
	for _, kind in ipairs({ { "B", "Bosses" }, { "L", "Loot" } }) do
		local n, half = 0, math.floor((width - GAP) / 2)
		for _, r in ipairs(wall.found or {}) do
			local inst = r.kind == kind[1] and J.Instance(r.instance)
			if inst then
				if n == 0 then
					local h = wall.heads:Get()
					h:ClearAllPoints()
					h:SetPoint("TOPLEFT", content, "TOPLEFT", 2, -y - 4)
					h:SetText(kind[2])
					y = y + 24
				end
				local b = wall.results:Get()
				b:ClearAllPoints()
				b:SetPoint("TOPLEFT", content, "TOPLEFT", n % 2 * (half + GAP), -y - math.floor(n / 2) * RESULT_ROW)
				b:SetWidth(half)
				drawResult(b, r, inst)
				n = n + 1
			end
		end
		y = y + math.ceil(n / 2) * RESULT_ROW
		found = found + n
	end
	wall.area:SetContentHeight(y)
	local waiting = wall.asked and not wall.found
	wall.empty:SetText(found == 0 and #page.entries == 0 and (waiting and "Searching..." or page.message) or "")
	local shown = page.org.Order() .. ":" .. tostring(page.org.Row()) .. ":" .. page.search:Text()
	if wall.shown ~= shown then
		wall.shown = shown
		wall.area:ScrollToTop()
	end
end

-----------------------------------------
-- the page

local asked = -100
local page -- once it was opened
local wanted -- a search asked for before the page is there

local function saved()
	JournalCharDB.dungeonList = JournalCharDB.dungeonList or {}
	return JournalCharDB.dungeonList
end

-- The two views of the sub-tab: this list, and the Dungeon Finder with the lockouts (TofuFinder.lua). For both pages.
J.DUNGEON_VIEWS = {
	choices = {
		{ "home", "Instance Record", "Every dungeon and raid, and what was ever defeated in it." },
		{ "finder", "Finder & Progress", "The Dungeon Finder, and what is locked, in progress, or fresh." },
	},
	now = function () return J.view.page == "finder" and "finder" or "home" end,
	pick = function (view) if J.view.page ~= view then J.Show({ page = view }) end end,
}

local function build()
	page = J.CreateCatalogPage(home, {
		key = KEY, saved = saved, loading = "Loading the dungeons and raids...", itemInfo = true,
		data = {
			peek = function () return entries end,
			load = function (_, done)
				asked = GetTime()
				J.LoadInstances(function (_, list)
					if not list then done(nil) return end
					entries = entries or buildEntries(list)
					lockByView()
					J.LoadBossKills(function () done(entries) end, true)
				end)
			end,
			outdated = function () return GetTime() - asked > 5 end,
			items = function (data) return data end,
			report = function () end, -- the count comes with the bosses defeated (Data.lua)
		},
		organize = {
			orders = ORDERS, tops = true,
			count = function (e)
				local done, total = count(e)
				return done or 0, total or 0
			end,
		},
		search = { least = 2, delay = 0.35, match = matches },
		switch = J.DUNGEON_VIEWS,
		list = { width = 10 },
		detail = {},
		scene = { build = buildWall, mode = function () return "full" end, draw = drawWall },
	})
	J.searchBox = page.search
end

-- The list, whole or with an expansion open (tier 0 Classic, 1 The Burning Crusade, 2 Wrath of the Lich King).
function J.OpenDungeonList(tier)
	J.Show({ page = "home" })
	if page and page.data and tier then page.OpenAt("expansion", J.EXPANSIONS[tier + 1].id) end
end

local function search(text)
	page.search:SetText(text)
	page.search:SetFocus()
end

function home:Refresh()
	if not page then
		J.LoadInstances(function (_, list) entries = list and buildEntries(list) or nil lockByView() end)
		build()
		J.LoadBossKills(function () end, true)
	else
		page.Open()
	end
	if wanted then
		local text = wanted
		wanted = nil
		search(text)
	end
end

J.On("SEARCH", function (text)
	wanted = text or ""
	if J.view.section ~= KEY or J.view.page ~= "home" then J.OpenSection(KEY, true) end
	if wanted and page and home:IsVisible() then
		wanted = nil
		search(text or "")
	end
end)
J.On("CACHE_RESET", function () entries = nil end)
J.On("BOSS_KILLS", function () if page and page.data and home:IsVisible() then page.Draw() end end)

J.ProvideProgress(KEY, function (fresh) if J.Has(J.HELLO_JOURNAL) then J.LoadBossKills(function () end, fresh) end end)
J.RegisterPage("home", home)

#!/usr/bin/env python3
"""Tofu Worldview: files every mount, pet, toy, and consumable of the Collections pages under one category.

Writes data/sql/db-world/updates/mod_forever_journal_tofu_collections_2026_12_26_00.sql (or --out): the table mod_forever_journal_tofu_collections_category, one row per entry (kind letter, the catalog's id, category key). The names, icons, and order of the categories are in addon/Journal/CollectionTypes.lua, and tools/collection_tree_test.lua checks that every key written here is there. An entry with no row shows under Miscellaneous.

Inputs, all read-only:
  --spell-dbc     Data/dbc/Spell.dbc of the server (3.3.5a layout, 234 fields)
  --skill-dbc     Data/dbc/SkillLineAbility.dbc of the server
  --items         item_template.sql of the core's data/sql/base/db_world
  --retail        data/collection.tsv of mod-retail-collection
  --retail-pets   data/pets.tsv of mod-retail-pets
  --lost-mounts   tools/lost-mounts/items.tsv of the internal repo: the mounts and pets that repo's custom SQL gives an item to
  --report DIR    also writes one text file per kind, category by category, to read through

How an entry is filed: mounts and pets by the hand lists (HAND) first, then the first rule that matches, by their name, then by their icon's file name, so a few are wrong: add those to HAND and run this again. Toys and consumables as tools/item_pages.tsv says. Curiosities, Treasures, and Wardrobe have their categories in their own table (tools/build_item_pages.py).
"""

import argparse
import collections
import csv
import os
import re
import struct

HERE = os.path.dirname(os.path.abspath(__file__))
UPDATES = os.path.join(HERE, "..", "data", "sql", "db-world", "updates")
PAGES = os.path.join(HERE, "item_pages.tsv") # the item pages, one line per item: page, category, item, name
OUT = "mod_forever_journal_tofu_collections_2026_12_26_00.sql"
RETAIL_PETS = 410000 # mod-retail-collection: mounts below, companions from here
TEMPORARY_MOUNTS = (42667, 42692, 42668, 42680, 42683) # Flying Broom, Rickety Magic Broom, and three that never came out: Swift Flying Broom, Old Magic Broom, Swift Magic Broom
CLASS_FORMS = (783, 1066, 33943, 40120, 2645) # Travel, Aquatic, Flight, and Swift Flight Form, Ghost Wolf

# ---- mounts and pets: category, then the words that name it, in order of preference. A word matches at a word's start, one with "=" only as a whole word. ----

MOUNT_RULES = [
    ("carpet", "carpet, broom, sweeper, =rug, flying quilt, prismatic disc, flying disc, cloudform, storybook, =kite, witchwick"),
    ("robot", "battlestrider, mechsuit, juggernaut, gearglider, mechano, chopper, mechano-hog, hog's, battle tank, siege tank, war tank, =turbo, turbostrider, motorcycle, deathwheel, treadblade, golem, crawler, shredder, mecha-, mechacycle, mechasuit, =atv, goblin trike, world spinner, meat wagon, crowd pummeler, bunmover, waveshredder, ballistic bronco, trashmaster, deathwalker, annihilator, automa, contraption, mimiron's head, dune buggy, scrapforged"),
    ("flyer", "rocket, flying machine, gyrocopter, copter, skychaser, interceptor, dirigible, zeppelin, airship, jumpjets, warplane, lunar launcher, brewfest bomber, x-53, aerial unit, corsair"),
    ("nether", "netherwing, nether drake, netherdrake, =netherstorm"),
    ("proto", "proto-, proto drake, goredrake"),
    ("dragonhawk", "dragonhawk"),
    ("bat", "dredwing, dreadwing, bloodwing, gravewing, =bat, bloodbat, =fel bat, plaguebat, gloombat, duskflutter, shriekwing"),
    ("undead", "deathcharger, skeletal, undead, bonesteed, gloomcharger, wraithcharger, ghastly, ghoulish, invincible, headless, deathrunner, vilebrood, soul eater, =bone, gargoyle, banshee, =risen, forsaken's, fallen charger, spectral steed, spectral wolf, deathlord, dreadwake, grotesque charger, chilling charger"),
    ("demon", "dreadsteed, felsteed, infernal, felstalker, felhound, ur'zul, wrathsteed, felbroken, =omen, charhound, gloomhound, dreadstalker, blightstalker, felcrusher, felbat, warp stalker, gronnling, felboar"),
    ("void", "void, devourer, gorger, shadowbarb, ny'alotha, mawsworn, mawrat, wastewarped, darkmaul, soulseeker, =maw, shadowguard"),
    ("serpent", "lunarsnake, writhes, serpent, wyrm, worm, wyrmling, =eel, electro eel, slitherer"),
    ("drake", "drake, dragon, vanquisher, vengeance, whelp, timereaver, worldchiller, handmaiden, aspects, twilight harbinger, twilight avenger, chrono corsair, cataclysm, grand wyvern, grand armored wyvern, dragonturtle"),
    ("windrider", "wind rider, windrider, wyvern"),
    ("hippogryph", "hippogryph, hippogriff"),
    ("gryphon", "gryphon, griffin"),
    ("ray", "necroray, stormray, waveray, nether ray, =ray, riding nether, manta, skate"),
    ("turtle", "turtle, tortoise, snail, =slug"),
    ("sea", "hippocampus, seahorse, jellyfish, =jelly, stingray, fathom, shark, crab, marsh hopper, croaker, =frog, toad, wavewhisker, grrloc, crawfish, otter, otto, =seal, dweller, fabious, dolphin, shoreglider, octopus, squid, bottom-feeder, brinedeep, pond nettle, crawdad, lobster, =shrimp, anemone, vashj'ir, crest-horn, waterstrider"),
    ("insect", "=gorm, skyrazor, animite, qiraji, scarab, moth, =bee, honeyback, butterfly, beetle, spider, scorpion, wasp, firefly, =fly, silithid, swarmite, =gnat, cricket, flitter, hornet, mantis, cinderbee, aqir, nerubian, tarantula, crawg, tick, crawler, centipede, krolusk, larva, scorpid, war creeper, skitter"),
    ("talbuk", "talbuk"),
    ("deer", "=deer, =elk, moose, =stag, elderhorn, thorngrazer, runestag, dreamstag, caribou, reindeer, ardenmoth, dreamrunner, breezestrider, lasher's"),
    ("elekk", "elekk"),
    ("mammoth", "mammoth, magmammoth, riverbeast, riverwallow, stegodon, armoredon, chloroceros, rhino, direhorn, triceratops, brutosaur, clefthoof, ruinstrider, mushan, =pango, thunder lizard, trampler, irontusk, rylak"),
    ("strider", "warstrider, hawkstrider, tallstrider, crane, axebeak, ottuk, ostrich, strider, springstrider, lovebird"),
    ("bird", "phoenix, =raven, raven lord, =crow, =owl, hawk, eagle, =roc, feather, parrot, polly, talonguard, al'ar, pterrordax, pterrorwing, direwing, duck, chicken, rooster, turkey, warturkey, gobbler, magpie, peafowl, sharptalon, stormtalon, thunderwing, kaliri, hornbill, albatross, vulture, parakeet, cockatrice, falcon, skyflayer, windcaller, spellwing, pelican, gull, dread raven, corvid, sunfeather, stormcrow, solar spirehawk, chimaera, talon, =wing"),
    ("wolf", "growler, chompactor, bonecrusher, wolf, worg, hound, =dog, =fox, vulpin, packmaster, snarler, wolfhawk, warwolf, hyena, jackal, mastiff, coyote, vulpine, frostwolf, blackpaw, direwolf, bruno, =pup, darkhound, shadehound"),
    ("cat", "furline, grimlynx, prideclaw, dawnsaber, mistsaber, stormsaber, flamesaber, quilen, shredclaw, saber, panther, tiger, lion, leopard, =cat, lynx, nightsaber, manticore, prowler, =stalker, frostsaber, cougar, warstalker, sabertooth, sabercat, shadowblade, larion, kitty, manasaber, panthara, courser of, =cub, moonsaber"),
    ("bear", "bear, owlbear, warbear, yeti, =panda"),
    ("boar", "boar, =pig, =hog, warpig, swine, tusker, =hogrus, warhog, helboar"),
    ("raptor", "raptor, ravasaur, basilisk, crocolisk, lizard, snaplizard, =iguana, salamander, =gecko, scythemaw, falcosaur, skullripper, sauropod, crocodile, bruce, saurolisk, armadillo, tuskscraper, razzashi, snapdragon, swampstalker, sauranok, kommu, dimetrodon, saurid"),
    ("kodo", "kodo, =bull, =yak, =ox, bison, buffalo, tauralus, =cow, bovine, hearthsteed, ram's"),
    ("ram", "=ram, goat, alpaca, sheep, ramolith, llama, bighorn, muskox"),
    ("camel", "camel, dromedary"),
    ("horse", "vorquin, horse, steed, charger, palomino, palamino, pinto, mare, stallion, pony, unicorn, bridle, mustang, donkey, zhevra, zebra, dapple gray, warhorse, =mule, bronco, colt, wilderling, courser, moonbeast, shu-zen, horselord, thoroughbred, =hooves, brown horse, stormhoof"),
    ("elemental", "elemental, =stone, rock, magma, =storm, crystal, cinder, lava, tempest, spirit of, shardhide, geode, living, fathom elemental, primal flame, stonehide"),
    ("plant", "snapvine, lasher, fungal, =spore, mushroom, sporebat, podling, shroom, sporeglider, treant, bloom"),
]

# By the icon's file name, for a name that says nothing.
MOUNT_ICON_RULES = [
    ("carpet", "carpet, broom, book, disc"), ("robot", "mechsuit, mechmount, shreddermech, dwarvenmech, crystalmech, overchargedmech, shreddermount, goblintrike, viciousgoblintrike, hunterkiller, juggernaut, automaton, brokermount, progenitorbot, motorcycle, mechano, mechastrider, mechacycle, siege, golem, vehicle, tank, robot, buggy, wagon"), ("flyer", "rocket, gyrocoptor, copter, airship, zeppelin, jetpack"),
    ("nether", "netherdrake"), ("proto", "protodrake, proto"), ("dragonhawk", "dragonhawk"), ("bat", "vampirebat, kaijubat, batmount, epicbat, felbat, bloodbat"), ("undead", "deathwarg, undead, skeletal, deathcharger, gargoyle, bone"), ("demon", "infernal, felstalker, warlock, dreadsteed, =fel"),
    ("serpent", "sky snake, =writhe, =coiler, coiled horror, writhing brood, serpent, wyrm, worm, eel"), ("drake", "drake, dragon"), ("windrider", "wyvern, windrider"), ("hippogryph", "hippogryph"), ("gryphon", "gryphon"), ("ray", "ray"), ("turtle", "turtle, snail"),
    ("sea", "seahorse, jellyfish, crab, frog, toad, otter, fish, shark, murloc, hopper"), ("insect", "bloodtick, ravager, decomposer, nerubian, moth, bee, beetle, spider, scorpion, silithid, qiraj, mantis, fly, wasp, gnat, crawg"), ("talbuk", "talbuk"), ("deer", "deer, elk, moose, stag"), ("elekk", "elekk"),
    ("mammoth", "hippo, stegodon, kareshroamer, rylak, mammoth, rhino, triceratops, brontosaur, clefthoof, mushan, brutosaur"), ("strider", "hawkstrider, strider, crane"), ("bird", "falcosaur, vulture, 30thbird, phoenix, raven, crow, owl, hawk, eagle, roc, bird, parrot, feather, pterrordax, pterodactyl, chimera"), ("wolf", "hyena, cerberus, wolf, dog, fox, hound, worg"),
    ("cat", "quilen, stalkermount, tiger, panther, lion, saber, =cat, lynx"), ("bear", "redpanda, yeti, wombat, bear"), ("boar", "boar, pig"), ("raptor", "salamander, warpstalker, chameleon, pangolin, raptor, basilisk, crocodile, lizard, crocolisk"), ("kodo", "oxmount, oxhome, kodo, yak, bull"), ("ram", "ram, goat, alpaca"), ("camel", "camel"), ("horse", "kirinmount, horse, charger, steed, pegasus, hose, pinto, mount_ridinghorse"),
    ("void", "void, shadow, maw, devour"), ("elemental", "ragnaros, elemental, stone, fire, storm"), ("carpet", "cloud"), ("plant", "ardenwealdpod, ancientmount, plant, spore, fungal"),
]

PET_RULES = [
    ("holiday", "winter reindeer, father winter, winter's little, tiny snowman, spirit of summer, spring rabbit, plump turkey, peddlefeet, sinister squashling, wolpertinger, pint-sized, =toothy, grumpling, lunar lantern, festival lantern, noblegarden, lovebird, bush chicken, blazing cindercrawler, stout alemental, cursed birman, creepy crate, feline familiar, widget the departed, =lumpy, jingles, naxxy, portentous present, living rose, snow buddy, greench, =argos, =arfus, heartseeker, helpful workshop, igneous flameling, =grunch, =elekk plushie, festive"),
    ("murloc", "murloc, murky, =murki, =terky, =gurky, =lurky, murkimus, murkablo, murkalot, murkidan, grommloc, gillvanas, finduin, murkastrasza, ysergle, brrrgl, thrrrdgl, emerrrgl, murk'atath, grrloc, mrrgl"),
    ("critter", "rabbit, =rat, =hare, squirrel, chipmunk, snowshoe, hedgehog"),
    ("reptile", "=snake, adder, coral snake"),
    ("elemental", "pandaren water, pandaren fire, pandaren air, pandaren earth"),
    ("human", "pandaren monk, oracle hatchling, brawler"),
    ("undead", "crypt fiend"),
    ("spider", "smolderweb, arachnoid"),
    ("object", "pet stone"),
    ("mech", "weather machine, clockbot, lil' xt, mechanical, =robo-chick, robot, -bot, =bot, clockwork, tonk, bombling, lil' smoky, mechanopeep, bot 0d, microbot, warbot, constructor, gyrocopter, alarm-o, blingtron, world destroyer, foe reaper, micro-defender, mini-tank, spider tank, mechantula, xs-001, roboraptor, drone, ultratonk, zeppelin, automaton, personal world, clock'em, fluxfire, rustbolt, iron starlette, =bling, lil' bling, darkmoon tonk, mecha, rocket chicken, turret, coilworm, pocket cannon, automated, overcharged, robo, rebuilt, contraption, wind-up, cog"),
    ("dragon", "whelp, dragon, drake, wyrmling, etherwyrm, netherwhelp, sprite darter, =wyrm, lil' deathwing, spawn of onyxia, nexus, chrominius, infinite, lil' tarecgosa, serpentling, serpent hatchling, thundering, wyrmy, azure windseeker"),
    ("cat", "=cat, =cats, kitten, tabby, siamese, panther, tiger, lion, cub, =saber, lynx, sabertooth, prowler, shadowcat, calico, nightsaber, manx, kitty, mr. bigglesworth, cinder kitten, =ocelot, bobcat"),
    ("dog", "=dog, =pup, pups, puppy, worg, wolf, hound, =fox, corgi, =pug, moon moon, hyena, =tito, jackal, vulpine, husky, ghostpup, coyote, mastiff, =shiba, terrier, =wolvar pup, doggo, foxling"),
    ("bear", "bear, panda, grizzly, koala, =poley"),
    ("frog", "=frog, frog, toad, jubling, mojo, croaker, tadpole, hopper, froglet, =newt, salamander"),
    ("turtle", "turtle, snapjaw, =speedy, tortoise, terrapin"),
    ("snail", "snail, =slug, slug, scooter"),
    ("sea", "=fish, =carp, =crab, strand crawler, =shark, baby shark, crawdad, pinchy, seahorse, sea pony, squid, octopus, otter, =seal, =eel, jelly, =ray, nautilus, lobster, shrimp, whale, clam, starfish, crustacean, tideskipper, leviathan, snips, bucketshell, anemone, manta, coral, dolphin, urchin, hermit, =bass, fry, spineclaw, shore, =gill, tuskarr kite, angler, crabling, =pengu, penguin, mr. chilly, waveling, coralline, mr. crabs, shell, snapper, seagull, =koi, siren"),
    ("reptile", "snake, cobra, serpent, python, viper, crocolisk, lizard, =gecko, iguana, raptor, darting hatchling, deviate hatchling, gundrak hatchling, leaping hatchling, obsidian hatchling, ravasaur, razormaw, razzashi, basilisk, skink, chameleon, muckbreath, snarly, =chuck, moccasin, adder, rattlesnake, kingsnake, racer, crocodile, direhorn, monitor, uromastyx, saurolisk, =asp, =boa, venomfang, croc, alligator, =saur, saurid, tegu, diamondback, sidewinder, ripper, trihorn, dimetrodon, =krolusk"),
    ("bird", "=owl, owl, macaw, cockatiel, cockatoo, parrot, chicken, plymouth, eagle, hawk, senegal, gryphon, hippogryph, dragonhawk, tickbird, strider, =crow, raven, gull, duck, rooster, turkey, goose, swan, robin, kaliri, albatross, crane, phoenix, parakeet, quill, peachick, =chick, peafowl, vulture, flayer, falcon, mulgore hatchling, feather, magpie, miniwing, condor, wind rider, pelican, egret, beak, sparrow, puffin, finch, talon, fledgling, =wren, =jay, cardinal, starling, swallow, polly, tern, heron, windfeather, hatchling"),
    ("spider", "spider, scorpion, scorpid, tarantula, widow, smolderweb, arachnid, skitterling, recluse, weaver, webspinner, =tick, spiderling, scuttler, creepling, arachis"),
    ("insect", "moth, firefly, cockroach, beetle, =bee, butterfly, cricket, =fly, grub, larva, =worm, caterpillar, scarab, silkworm, roach, mantis, dragonfly, wasp, =ant, centipede, silithid, locust, ladybug, =mite, swarm, buzz, hornet, aqir, weevil, flutter, maggot, glow bug, =bug, grasshopper, gnat, leech, crawler, mosquito, wriggler, =bumble, burrower, jumper, cicada, dung"),
    ("demon", "=fel, fel, mini diablo, imp, infernal, demon, succubus, shivarra, ur'zul, =doom, legion, eredar, corgnelius, fiend, observer, sister of temptation, hellhound, terrorguard, sargerite, corrupted nest, wrathling, nibbling, pocket reaver, abyssius"),
    ("void", "void, tentacle, =eye, faceless, n'raqi, abyssal, mindslayer, devourer, aberration, old god, c'thun, yogg, lurker, k'ute, corrupted, shadow, cosmic, dimensional, ethereal, unborn val'kyr, mana wyrmling"),
    ("undead", "ghost, ghoul, skelet, =bone, bone, undead, haunted, skull, banshee, zombie, gargoyle, crypt, spectral, abomination, lil' k.t., mummy, geist, soul, plague, macabre marionette, stitched, =lich, belcher, shade, wraith, scourge, =lost, restless, vengeful, frightened, stinkrot, grotesque, blightbreath, deathwhisper, blood boil, viscidus, boneshard, grave, drudge, blightling, eyeling"),
    ("bat", "=bat, bat, batling"),
    ("plant", "sproutling, lashling, mushroom, sporebat, spore, lasher, =plant, seedling, fungal, sprout, pumpkin, flower, =tree, sapling, ancient sprout, treant, snaplasher, turnip, bloom, thorn, shroom, rooter, sunflower, venus, podling, leaf, petal, =root, blossom, cactus, weed, pinecone, broccoli"),
    ("elemental", "manafiend, elemental, ooze, slime, flame, lava, ember, =wisp, wisp, water, =wave, =ice, snow, frost, rageling, pebble, rock, =stone, geode, crystal, core hound, corefire, =core, cinder, storm, wasteling, spark, blob, =living, cloud, revenant, totem, earthen, globule, essence, magma, fire, toxic, shard, =spirit, fragment of, spirit, =air, breeze, gust, gloop, transmutant, scorchling, =phoenix, ash, sand, mud, sludge, crackling, shale, quartz, harbinger of flame, searing, tempest, =dust"),
    ("human", "argent squire, argent gruntling, pandaren monk, grunty, zergling, tyrael, squire, gruntling, oracle, wolvar, =gnome, goblin, =orc, =peon, enthusiast, fanatic, guardling, naaru, guild page, guild herald, anubisath, gnoll, kobold, =troll, vermling, trader, puppet, knight, faeling, gremlin, guardian, minion, servant, familiar, custodian, brawler, apprentice, champion, tuskarr, =ogre, treasure goblin, yeti, monkey, bananas, snobold, hozen, ettin, gronn, saurok, k'arroc, ape, gorilla, pygmy, brownie, trogg, sasquatch, magnataur, servitor, sentry, sprite, faerie, mantid, broker, steward"),
    ("critter", "bandicoon, raccoon, tanuki, capybara, kapara, rabbit, =rat, squirrel, prairie dog, mouse, sheep, lamb, =pig, piglet, boar, =hare, hare, bunny, ferret, weasel, skunk, raccoon, =mole, marmot, badger, hedgehog, chinchilla, whiskers, fawn, elekk, peanut, willy, =egbert, =lucky, =hamster, beaver, porcupine, armadillo, =goat, calf, horse, pony, =deer, stag, =foal, rodent, gerbil, shrew, =elk, moose, mongoose, opossum, gopher, mr. wiggles, giraffe, =ram, alpaca, =yak, camel, zebra, rhino, mammoth, talbuk, sloth, lemur, critter, meerkat, =vole, chipmunk, =kid, clefthoof, =nuts, stinker, squeaker, brutosaur, bilby, snoot, otter, pachyderm, musk"),
    ("object", "=pet stone, balloon, broom, lantern, =lamp, =tome, libram, grimoire, =torch, =pen, crate, =orb, fetish, tiki, candle, =box, present, kite, =sword, =blade, =book, cauldron, =hearthy, pillow, plush"),
]

PET_ICON_RULES = [
    ("mech", "mechanical, robot, robo, tonk, eng_gizmo, xt002, mechagon, futurebot, cookbot, shreddermount, harvestgolem, progenitorbot, arcanegolem, futurebotpet, sapper"), ("murloc", "murloc"), ("dragon", "whelp, dragon, drake, drakonid, wyrm"), ("cat", "=cat, tiger, panther, lion, lynx, saber, quilen, quilin, manakitty"),
    ("dog", "dog, wolf, fox, hound, worg, corgi, mastiff, hyena, arfus, aussiepup, pixiu"), ("bear", "bear, panda, ursoc, winston"), ("frog", "frog, toad, shaman_hex, axolotl, hornswog, tadpole"), ("turtle", "turtle, speedy, tortollan"), ("snail", "snail, slug"),
    ("sea", "fish, crab, seahorse, squid, octopus, otter, =eel, penguin, shark, jelly, whale, lobster, lobstrok, shrimp, crawdad, sealpet, naga, trilobite, makrura, caveskipper, manaray, diversuit"), ("reptile", "snake, serpent, lizard, raptor, crocodile, crocolisk, basilisk, devilsaur, direhorn, gecko, hydra, chameleon, brontosaur, stegodon, crocsun, compy, viper, warpstalker"),
    ("bird", "=owl, bird, parrot, chicken, crow, raven, hawk, eagle, crane, phoenix, strider, gryphon, feather, vulture, duck, toucan, peacock, woodpecker, kakapo, pterrordax, swallow, windrider, chimera"), ("spider", "spider, scorpion, scorpid, cryptfiend, nerubian, blackstalker"), ("insect", "moth, beetle, butterfly, =bee, =fly, larva, roach, scarab, insect, mantid, wasp, silithid, ladybug, cricket, decomposer, ravager, ahnqiraj, rolypoly"),
    ("demon", "imp, felhunter, demon, infernal, warlock, babyobserver, doomguard, pitlord, monsterhorn"), ("void", "void, tentacle, oldgod, yoggsaron, devourers, tendrils"), ("undead", "ghost, bone, skull, skeleton, undead, ghoul, abomination, necro, mummy, mawhand, mawguard, banshee, kelthuzad"), ("bat", "=bat"),
    ("plant", "plant, mushroom, spore, herb, flower, lasher, seed, treepet, swamppet, ancientprotector, ardenweald_paladin, misc_food_54"), ("elemental", "elemental, =fire, frost, water, stone, slime, ooze, storm, nature, earth, geode, gooil, ragnaros, azerite, bloodboil, jewelcrafting_gem, galewinds, arcane_blast"),
    ("human", "goblin, gnome, =orc, troll, human, pandaren, gnoll, kobold, ogre, naaru, valkier, steward, needledoll, spriggan, berserker, wickerbeast, archon"), ("critter", "rabbit, =rat, squirrel, mouse, sheep, =pig, boar, goat, critter, ferret, deer, elekk, horse, rodent, mole, hedgehog, raccoon, capybara, beaver, skunk, sloth, marmoset, gorilla, babymoose, kirinbaby, dreamfawn, kodo, yakmount, monstertail, marmot"),
]

# ---- hand lists: kind letter -> { catalog id: category } ----

HAND = collections.defaultdict(dict)


def hand(kind, category, ids):
    for word in ids.split():
        assert int(word) not in HAND[kind], (kind, word)
        HAND[kind][int(word)] = category

hand("M", "critter", "400804 401290 90625 401594 90629 402204 402205 402209 402520 402521 402522 402523 402930 402931 90654 90655")
hand("M", "serpent", "402315 90640 403058 403060 403061 403062")
hand("M", "robot", "401346 90632 402278 402802 401217")
hand("M", "drake", "24576 401223 90626 401240 401727 403133")
hand("M", "cat", "10788 10792 400864 401576 783 400455")
hand("M", "bird", "400543 33943 40120 401545 403175")
hand("M", "wolf", "2645")
hand("M", "sea", "1066 401025")
hand("M", "raptor", "402339")
hand("M", "bat", "401211")
hand("M", "flyer", "402332")
hand("M", "carpet", "402832")
hand("P", "sea", "410384 413298")
hand("P", "snail", "411903")
hand("P", "undead", "410264 412080 412042 412546 412638 412959")
hand("P", "critter", "410381 411343 411346 411435 412116 412198 413024 413032 413039 413111 413112 413113 413118 413174 413176 413214 413338 413350 413358 413381 414701 414887 414884 411751 62067")
hand("P", "mech", "411636 412443 412444 414806 38842 410389 410666 412078 412088 412766 78381")
hand("P", "insect", "36467 410492 410903 411952 412451 412586 413097 413104 413105 413106 413141 413207 414467 414514 414515 414516 414616 414727 414836 414838 414839 414879 414880 414961 414952 415028 414960")
hand("P", "plant", "410509 411396 411803 413067 413079 414875 414929")
hand("P", "human", "410835 412437 412455 412456 412755 412967 413009 414285 414311 414543 412136 412084 413108 413109 413110 414859 414860 415169 410280 410281 410282 410283 411349")
hand("P", "elemental", "410310 413533 413581 414755 411183 411495 412049 412093 412842 412896 412901 412184 412079")
hand("P", "bird", "411471 411567 411715 412544 412563 412835 412900 413254 414568 414894 413250")
hand("P", "dragon", "413267 10700 411533 412621 412081")
hand("P", "reptile", "411574 412186 412693 414542")
hand("P", "object", "411604 411937 412482 412483 412484 413008 413036 413054 413274 411664 412158 411931 412899 413600 414517")
hand("P", "demon", "411691 412124 412126 411936 412623 414801 414802 411688")
hand("P", "void", "415173 411752 412591 412850 412898 413033 413037 413041 414292 414309 414733 414841 414842 414843 414881")
hand("P", "cat", "412189 412795 415116 415118 415119 412910")
hand("P", "bat", "413010 413083 413127 415042")

# ---- reading ----


def dbc(path):
    with open(path, "rb") as f:
        data = f.read()
    _, records, fields, size, _ = struct.unpack("<4s4I", data[:20])
    base = 20 + records * size

    def text(offset):
        start = base + offset
        return data[start:data.index(b"\0", start)].decode("utf-8", "replace")

    return [struct.unpack_from("<%dI" % fields, data, 20 + i * size) for i in range(records)], text


def read_items(path):
    with open(path, encoding="utf-8") as f:
        sql = f.read()
    columns = re.findall(r"^\s+`(\w+)`", sql[:sql.index("INSERT")], re.M)
    items = {}
    for m in re.finditer(r"^\((.*)\)[,;]\s*$", sql, re.M):
        row = next(csv.reader([m[1].replace("\\'", "\x01").replace('\\"', "\x02")], quotechar="'"))
        item = dict(zip(columns, row))
        item["name"] = item["name"].replace("\x01", "'").replace("\x02", '"')
        items[int(item["entry"])] = item
    return items


def read_removed():
    with open(os.path.join(HERE, "item_pages_removed.tsv"), encoding="utf-8", newline="") as f:
        rows = list(csv.DictReader(f, delimiter="\t", quoting=csv.QUOTE_NONE))
    for r in rows:
        r["item"] = int(r["item"])
    return rows


def read_pages():
    with open(PAGES, encoding="utf-8", newline="") as f:
        rows = list(csv.DictReader(f, delimiter="\t", quoting=csv.QUOTE_NONE))
    for r in rows:
        r["item"] = int(r["item"])
    return rows


# ---- filing ----


def matcher(rules):
    out = []
    for category, words in rules:
        parts = []
        for word in words.split(", "):
            whole = word.startswith("=")
            word = word.lstrip("=")
            parts.append((r"\b" if word[0].isalnum() else "") + re.escape(word) + (r"\b" if whole else ""))
        out.append((category, re.compile("|".join(parts))))
    return out


def first_match(rules, text):
    for category, pattern in rules:
        if pattern.search(text):
            return category
    return None


def file_creature(name, icon, by_name, by_icon):
    # The icon's file name in words: "ability_mount_jungletiger" keeps its parts, and a word may start inside one.
    found = first_match(by_name, name.lower().replace("\u2019", "'"))
    if found:
        return found
    icon = re.sub(r"^(ability_mount_|ability_hunter_pet_|ability_|inv_pet_|inv_misc_|inv_|spell_)", "", icon.lower())
    for category, words in by_icon:
        if any((w[1:] in icon.split("_")) if w.startswith("=") else w in icon for w in words.split(", ")):
            return category
    return "other"


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    for name in ("spell-dbc", "skill-dbc", "items", "retail", "retail-pets", "lost-mounts"):
        parser.add_argument("--" + name, required=True)
    parser.add_argument("--report")
    parser.add_argument("--out", default=os.path.join(UPDATES, OUT))
    args = parser.parse_args()

    records, text = dbc(args.spell_dbc)
    spells = {r[0]: {"name": text(r[136])} for r in records}
    lines, _ = dbc(args.skill_dbc)
    items = read_items(args.items)

    entries = [] # (kind, id, name, category, source)
    by_name, seen = {"M": matcher(MOUNT_RULES), "P": matcher(PET_RULES)}, set()
    by_icon = {"M": MOUNT_ICON_RULES, "P": PET_ICON_RULES}

    def creature(kind, spell, name, icon=""):
        if (kind, spell) in seen:
            return
        seen.add((kind, spell))
        name = re.sub(r"^Summon ", "", name)
        entries.append((kind, spell, name, HAND[kind].get(spell) or file_creature(name, icon, by_name[kind], by_icon[kind]), icon))

    # The temporary mounts (TEMPORARY_MOUNTS of src/JournalCollections.cpp): items that summon, so no skill line has to name them.
    # The forms of druids and shamans (CLASS_FORMS there): on the skill lines of their classes.
    for spell in TEMPORARY_MOUNTS + CLASS_FORMS:
        creature("M", spell, spells[spell]["name"])
    # Every spell an item teaches as a mount or pet, for the ones on no skill line.
    for line in lines:
        if line[1] in (777, 778) and line[2] in spells:
            creature("M" if line[1] == 777 else "P", line[2], spells[line[2]]["name"])
    for item in items.values():
        if item["class"] == "15" and item["subclass"] in ("2", "5"):
            for i in (1, 2):
                spell = int(item["spellid_%d" % i])
                if spell in spells and spell not in (483, 55884):
                    creature("M" if item["subclass"] == "5" else "P", spell, spells[spell]["name"])
    # Before the retail rows: a spell the custom SQL renamed is filed under its new name.
    with open(args.lost_mounts, encoding="utf-8") as f:
        for row in csv.DictReader(f, delimiter="\t"):
            creature("M" if row["type"] == "mount" else "P", int(row["spell"]), row["name"])
    with open(args.retail, encoding="utf-8") as f:
        for row in csv.DictReader(f, delimiter="\t", quoting=csv.QUOTE_NONE):
            creature("P" if int(row["id"]) >= RETAIL_PETS else "M", int(row["id"]), row["name"], row["icon"])
    with open(args.retail_pets, encoding="utf-8") as f:
        for row in csv.DictReader(f, delimiter="\t", quoting=csv.QUOTE_NONE):
            if row["spell"]:
                creature("P" if row["form"] == "pet" else "M", int(row["spell"]), row["name"], row["icon"])

    for row in read_pages():
        if row["page"] in ("toys", "consumables"):
            entries.append(("T" if row["page"] == "toys" else "K", row["item"], row["name"], row["category"], ""))

    known = {(e[0], e[1]) for e in entries}
    for kind in HAND:
        missing = [i for i in HAND[kind] if (kind, i) not in known]
        assert not missing, "hand list %s names ids that are not in the catalog: %s" % (kind, missing)

    counts = collections.Counter((e[0], e[3]) for e in entries)
    for (kind, category), n in sorted(counts.items()):
        print(kind, category, n)
    if args.report:
        os.makedirs(args.report, exist_ok=True)
        for kind in "MPTK":
            with open(os.path.join(args.report, kind + ".txt"), "w", encoding="utf-8") as f:
                for category in sorted({e[3] for e in entries if e[0] == kind}):
                    f.write("== %s\n" % category)
                    for e in entries:
                        if e[0] == kind and e[3] == category:
                            f.write("%d %s | %s\n" % (e[1], e[2], e[4].replace("\n", " ").replace("\r", " ")))

    filed = sorted({(e[0], e[1], e[3]) for e in entries if e[3] != "other"})
    with open(args.out, "w", encoding="utf-8", newline="\n") as f:
        f.write("-- mod-forever-journal, Tofu Worldview: the category of every entry of the Collections pages (acore_world).\n")
        f.write("-- Generated by tools/build_collection_categories.py; do not edit by hand, correct its rules or hand lists and rerun it. Names and icons of the categories: addon/Journal/CollectionTypes.lua. An entry with no row shows under Miscellaneous.\n")
        f.write("-- Check (SQL, acore_world): SELECT COUNT(*) FROM mod_forever_journal_tofu_collections_category;  -- %d\n\n" % len(filed))
        f.write("DROP TABLE IF EXISTS `mod_forever_journal_tofu_collections_category`;\n")
        f.write("CREATE TABLE `mod_forever_journal_tofu_collections_category` (\n  `Kind` CHAR(1) NOT NULL COMMENT 'M mount, P pet, T toy, K consumable',\n  `ID` INT UNSIGNED NOT NULL COMMENT 'the spell of a mount or pet, else the item',\n  `Category` VARCHAR(20) NOT NULL,\n  PRIMARY KEY (`Kind`, `ID`)\n) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='mod-forever-journal (Tofu): categories of the Collections pages';\n\n")
        for start in range(0, len(filed), 1000):
            f.write("INSERT INTO `mod_forever_journal_tofu_collections_category` (`Kind`, `ID`, `Category`) VALUES\n")
            f.write(",\n".join("('%s', %d, '%s')" % row for row in filed[start:start + 1000]) + ";\n")
    print(len(filed), "rows,", len(entries) - len(filed), "unfiled")


if __name__ == "__main__":
    main()

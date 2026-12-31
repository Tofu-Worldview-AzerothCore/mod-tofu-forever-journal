#!/usr/bin/env python3
"""Tofu Worldview fork: writes the Gear Vault's Final Boss Weapons, Famous Weapons, and PvP Weapons (tables mod_forever_journal_tofu_gear_card and mod_forever_journal_tofu_gear_weapon, read by src/JournalTofuGear.cpp), each card with the reason it is collected.

Final Boss Weapons are a rule, not a list: every epic item for the main hand, the off hand, or the ranged slot (weapons, shields, held items, relics) that the last boss of a raid drops, or that lies in the chest its death opens, read from this server's own loot. BOSSES names the bosses and chests. Legendaries are left out: they have a group of their own. Famous Weapons are the hand-made list FAMOUS, at most 100 cards. PvP Weapons are a rule too: every weapon, shield, held item, and relic whose name starts with a rank or a season (PVP), those that nothing on this server gives included (Chris, 2026-12-31). No item is here and on another page of Collections (tools/item_pages.tsv); the tool stops on one. A final boss weapon or a legendary is taken off the other page, a famous weapon gives way to it (Chris, 2026-12-27).

Usage: python3 -I tools/build_armory_weapons.py --here <internal repo>/tools/mount-origins/here.py --backup <tofu_server_*.tar.gz> --dbc <Data/dbc> [--cache FILE] [--report] > data/sql/db-world/updates/mod_forever_journal_tofu_gear_2026_12_26_00.sql
here.py reads the backup's acore_world (never another schema) and works out the loot chances. --report prints the cards to read through instead of the SQL. Standard library only.
"""

import argparse
import importlib.util
import pathlib
import sys

HANDS = {13, 14, 15, 17, 21, 22, 23, 25, 26, 28}  # InventoryType: one-hand, shield, bow, two-hand, main hand, off hand, held, thrown, gun and wand and crossbow, relic
TEN, TWENTYFIVE, TENH, TWENTYFIVEH = "10 player", "25 player", "10 player heroic", "25 player heroic"

# (category, order, reason, [(C creature or G chest, entry, version label)]). A Wrath boss has an entry of its own for each version.
BOSSES = [
    ("Molten Core", 1, "Dropped by Ragnaros the Firelord, the last boss of Molten Core.", [("C", 11502, "")]),
    ("Onyxia's Lair", 2, "Dropped by Onyxia, the only boss of her lair. Her level 80 version carries new makings of weapons from Molten Core's time.", [("C", 301000, "Level 60"), ("C", 10184, TEN), ("C", 36538, TWENTYFIVE)]),
    ("Blackwing Lair", 3, "Dropped by Nefarian, the last boss of Blackwing Lair.", [("C", 11583, "")]),
    ("Zul'Gurub", 4, "Dropped by Hakkar the Soulflayer, the last boss of Zul'Gurub.", [("C", 14834, "")]),
    ("Ruins of Ahn'Qiraj", 5, "Dropped by Ossirian the Unscarred, the last boss of the Ruins of Ahn'Qiraj.", [("C", 15339, "")]),
    ("Temple of Ahn'Qiraj", 6, "Dropped by C'Thun, the Old God at the end of the Temple of Ahn'Qiraj.", [("C", 15727, "")]),
    ("Naxxramas, level 60", 7, "Dropped by Kel'Thuzad in the 40 player Naxxramas, the last raid of the level 60 game.", [("C", 351019, "")]),
    ("Karazhan", 8, "Dropped by Prince Malchezaar, at the top of Karazhan.", [("C", 15690, "")]),
    ("Gruul's Lair", 9, "Dropped by Gruul the Dragonkiller, the last boss of his lair.", [("C", 19044, "")]),
    ("Magtheridon's Lair", 10, "Dropped by Magtheridon, the pit lord under Hellfire Citadel and the only boss of his lair.", [("C", 17257, "")]),
    ("Serpentshrine Cavern", 11, "Dropped by Lady Vashj, the last boss of Serpentshrine Cavern.", [("C", 21212, "")]),
    ("Tempest Keep", 12, "Dropped by Kael'thas Sunstrider, the last boss of Tempest Keep.", [("C", 19622, "")]),
    ("Hyjal Summit", 13, "Dropped by Archimonde, the last boss of the Battle for Mount Hyjal.", [("C", 17968, "")]),
    ("Black Temple", 14, "Dropped by Illidan Stormrage, the last boss of the Black Temple.", [("C", 22917, "")]),
    ("Zul'Aman", 15, "Dropped by Zul'jin, the last boss of Zul'Aman.", [("C", 23863, "")]),
    ("Sunwell Plateau", 16, "Dropped by Kil'jaeden, the last boss of the Burning Crusade.", [("C", 25315, "")]),
    ("Naxxramas", 17, "Dropped by Kel'Thuzad, the last boss of Naxxramas.", [("C", 15990, TEN), ("C", 30061, TWENTYFIVE)]),
    ("The Obsidian Sanctum", 18, "Dropped by Sartharion, the last boss of the Obsidian Sanctum.", [("C", 28860, TEN), ("C", 31311, TWENTYFIVE)]),
    ("The Eye of Eternity", 19, "In Alexstrasza's Gift, the chest that Malygos' death opens.", [("G", 193905, TEN), ("G", 193967, TWENTYFIVE)]),
    ("Ulduar", 20, "Dropped by Yogg-Saron, the Old God at the end of Ulduar.", [("C", 33288, TEN), ("C", 33955, TWENTYFIVE)]),
    ("Ulduar", 20, "In the Gift of the Observer, for defeating Algalon, the hidden last boss of Ulduar.", [("G", 194821, TEN), ("G", 194822, TWENTYFIVE)]),
    ("Trial of the Crusader", 21, "Dropped by Anub'arak, the last boss of the Trial of the Crusader.", [("C", 34564, TEN), ("C", 34566, TWENTYFIVE), ("C", 35615, TENH), ("C", 35616, TWENTYFIVEH)]),
    ("Argent Crusade Tribute Chest", 22, "In the tribute chest after a heroic Trial of the Grand Crusader, for finishing with attempts to spare.", [("G", 195665, TENH), ("G", 195666, TENH), ("G", 195667, TENH), ("G", 195668, TENH), ("G", 195669, TWENTYFIVEH), ("G", 195670, TWENTYFIVEH), ("G", 195671, TWENTYFIVEH), ("G", 195672, TWENTYFIVEH)]),
    ("Icecrown Citadel", 23, "Dropped by the Lich King, the last boss of Icecrown Citadel.", [("C", 36597, TEN), ("C", 39166, TWENTYFIVE), ("C", 39167, TENH), ("C", 39168, TWENTYFIVEH)]),
]

# Items whose versions have different names: the item's name -> its card.
CARD_OF = {}
for card, names in {
    "Vis'kag the Bloodletter": ["Singed Vis'kag the Bloodletter", "Tempered Vis'kag the Bloodletter"],
    "Deathbringer": ["Empowered Deathbringer", "Raging Deathbringer"],
    "Azuresong Mageblade": ["Glinting Azuresong Mageblade", "Polished Azuresong Mageblade"],
    "Obsidian Edged Blade": ["Keen Obsidian Edged Blade", "Sharpened Obsidian Edged Blade"],
    "Shadowstrike": ["Reclaimed Shadowstrike", "Reinforced Shadowstrike"],
    "Quel'Serrar, from Onyxia": ["Gleaming Quel'Serrar", "Burnished Quel'Serrar"],
    "Fang of the Mystics": ["Sharpened Fang of the Mystics", "Honed Fang of the Mystics"],
    "Blastershot Launcher": ["Snub-Nose Blastershot Launcher", "Rifled Blastershot Launcher"],
    "Gutgore Ripper": ["Rusted Gutgore Ripper", "Tarnished Gutgore Ripper"],
    "Ancient Cornerstone Grimoire": ["Antique Cornerstone Grimoire", "Antediluvian Cornerstone Grimoire"],
}.items():
    CARD_OF.update((name, card) for name in names)

# A card of Onyxia's level 80 makes: its original, which another boss drops, and what the card says then.
ORIGINALS = {
    "Azuresong Mageblade": (17103, "Molten Core"), "Obsidian Edged Blade": (18822, "Molten Core"), "Shadowstrike": (17074, "Molten Core"), "Blastershot Launcher": (17072, "Molten Core"), "Gutgore Ripper": (17071, "Molten Core"),
    "Fang of the Mystics": (17070, "Azuregos, the blue dragon of Azshara"),
}

# PvP Weapons: (start of the name, quality or 0 for any, category, order, reason). The categories are those of the sets (src/JournalTofuGear.cpp, SEASONS). The first that fits counts.
RANK = "High Warlord, Grand Marshal (Rank 14)"
PVP = [
    ("High Warlord's ", 4, RANK, 1, "For the highest rank of the old honor system, High Warlord or Grand Marshal."),
    ("Grand Marshal's ", 4, RANK, 1, "For the highest rank of the old honor system, High Warlord or Grand Marshal."),
    ("High Warlord's ", 3, "Burning Crusade Honor", 2, "The arms of the old highest rank, made again for the honor of the Burning Crusade."),
    ("Grand Marshal's ", 3, "Burning Crusade Honor", 2, "The arms of the old highest rank, made again for the honor of the Burning Crusade."),
    ("Merciless Gladiator's ", 0, "Merciless (S2)", 4, "From arena Season 2."),
    ("Vengeful Gladiator's ", 0, "Vengeful (S3)", 5, "From arena Season 3."),
    ("Brutal Gladiator's ", 0, "Brutal (S4)", 6, "From arena Season 4."),
    ("Savage Gladiator's ", 3, "Savage Honor (S5)", 7, "The first of three makes from arena Season 5."),
    ("Hateful Gladiator's ", 0, "Hateful Honor (S5)", 8, "The second of three makes from arena Season 5."),
    ("Deadly Gladiator's ", 0, "Deadly (S5)", 9, "The best of three makes from arena Season 5."),
    ("Furious Gladiator's ", 0, "Furious (S6)", 10, "From arena Season 6."),
    ("Relentless Gladiator's ", 0, "Relentless (S7)", 11, "From arena Season 7."),
    ("Wrathful Gladiator's ", 0, "Wrathful (S8)", 12, "From arena Season 8."),
    ("Gladiator's ", 0, "Gladiator (S1)", 3, "From arena Season 1."),
    ("Chancellor's ", 0, "Chancellor's (never released)", 20, "Part of a whole season of PvP gear that nothing on this server gives."),
]

# The other half of a pair that the last boss drops only one of: item -> (category, reason of the card).
PAIRS = {19866: ("Zul'Gurub", "A pair of swords: Hakkar, the last boss of Zul'Gurub, drops the main hand, and Bloodlord Mandokir the off hand.")}

QUESTS, CRAFTING, CLASSIC, LATER, WORLD, EVENTS, RAIDS = ("Quests", 1), ("Crafting", 2), ("Classic Dungeons", 3), ("Outland and Northrend Dungeons", 4), ("World", 5), ("Alterac Valley", 6), ("Raids", 7)

# Items made by using another item, which the source lookup does not know: item -> what it is made from.
MADE = {18608: [18659, 18665, 18646], 18609: [18659, 18665, 18646], 18713: [18707, 18724], 9372: [9379, 11086]}

# (category, card, reason, items or [(items, version label)])
FAMOUS = [
    (QUESTS, "Whirlwind Axe", "The warrior's own weapon quest: Bath'rah the Windwatcher makes one of three, and you keep only one.", [6975]),
    (QUESTS, "Whirlwind Sword", "The warrior's own weapon quest: Bath'rah the Windwatcher makes one of three, and you keep only one.", [6977]),
    (QUESTS, "Whirlwind Warhammer", "The warrior's own weapon quest: Bath'rah the Windwatcher makes one of three, and you keep only one.", [6976]),
    (QUESTS, "Verigan's Fist", "The paladin's own weapon quest, The Test of Righteousness, with parts gathered from several dungeons.", [6953]),
    (QUESTS, "Sword of Omen", "The Horde's reward for ending all four leaders of the Scarlet Monastery.", [6802]),
    (QUESTS, "Quel'Serrar", "The High Blade: an ancient elven sword that is made whole again in Onyxia's fire.", [18348]),
    (QUESTS, "Rhok'delar", "The hunter's epic quest bow, for hunters who bring down four demons alone.", [18713]),
    (QUESTS, "Lok'delar", "The hunter's staff that belongs with the bow Rhok'delar. Nothing on this server gives it.", [18715]),
    (QUESTS, "Benediction and Anathema", "The priest's epic quest staff. It turns from Benediction, for healing, into Anathema, for shadow, and back.", [18608, 18609]),
    (QUESTS, "Quel'Delar", "The sister blade of Quel'Serrar, found broken in Icecrown's halls and made whole at the Sunwell.", [([50046], "Cunning of the Shadows"), ([50047], "Lens of the Mind"), ([50048], "Might of the Faithful"), ([50049], "Ferocity of the Scorned")]),
    (QUESTS, "Staff of Westfall", "One of the Alliance's rewards for ending the Defias Brotherhood, the long story that starts in Westfall.", [2042]),
    (QUESTS, "Terokk's Quill", "The reward for gathering the relics of Terokk, the lost hero of the arakkoa.", [29329]),
    (CRAFTING, "Arcanite Reaper", "The best known axe a blacksmith could make in the first days of level 60.", [12784]),
    (CRAFTING, "Sulfuron Hammer", "Half of a legendary: with the Eye of Sulfuras it becomes Sulfuras, Hand of Ragnaros.", [17193]),
    (CRAFTING, "Dark Iron Destroyer", "An axe of dark iron, made with the lava cores of Molten Core.", [17016]),
    (CRAFTING, "Blackguard", "A parrying sword made with the cores of Molten Core.", [19168]),
    (CRAFTING, "Nightfall", "The axe that helps everyone else: its hits make the target take more damage from spells.", [19169]),
    (CRAFTING, "Blazefury", "The master swordsmith's one-hand sword, made in three steps, each from the last.", [([28425], "Fireguard"), ([28426], "Blazeguard"), ([28427], "Blazefury")]),
    (CRAFTING, "Lionheart Executioner", "The master swordsmith's two-hand sword, made in three steps, each from the last.", [([28428], "Lionheart Blade"), ([28429], "Lionheart Champion"), ([28430], "Lionheart Executioner")]),
    (CRAFTING, "Wicked Edge of the Planes", "The master axesmith's one-hand axe, made in three steps, each from the last.", [([28431], "The Planar Edge"), ([28432], "Black Planar Edge"), ([28433], "Wicked Edge of the Planes")]),
    (CRAFTING, "Bloodmoon", "The master axesmith's two-hand axe, made in three steps, each from the last.", [([28434], "Lunar Crescent"), ([28435], "Mooncleaver"), ([28436], "Bloodmoon")]),
    (CRAFTING, "Dragonstrike", "The master hammersmith's one-hand mace, made in three steps, each from the last.", [([28437], "Drakefist Hammer"), ([28438], "Dragonmaw"), ([28439], "Dragonstrike")]),
    (CRAFTING, "Stormherald", "The master hammersmith's two-hand mace, made in three steps, each from the last, and known for its stuns.", [([28440], "Thunder"), ([28441], "Deep Thunder"), ([28442], "Stormherald")]),
    (CRAFTING, "Titansteel Destroyer", "A great hammer of titansteel, the finest metal smiths work in Northrend.", [41257]),
    (CRAFTING, "Annihilator", "The axe that breaks armor: each of its marks wears the target's armor down further.", [12798]),
    (CRAFTING, "Hand of Eternity", "A healer's mace, one of the first epic weapons smiths could make in Outland.", [23556]),
    (CRAFTING, "Titansteel Bonecrusher", "Titansteel worked into a one-hand mace for fighters.", [41383]),
    (CLASSIC, "Cruel Barb", "Taken from Edwin VanCleef, the master of the Defias Brotherhood, at the end of the Deadmines.", [5191]),
    (CLASSIC, "Cookie's Tenderizer", "The kitchen mallet of Cookie, the murloc cook of the ship in the Deadmines.", [5197]),
    (CLASSIC, "Cookie's Stirring Rod", "A wand for casters, a kitchen spoon for Cookie, the murloc cook of the Deadmines.", [5198]),
    (CLASSIC, "Taskmaster Axe", "The axe of Sneed, the goblin inside the shredder of the Deadmines.", [5194]),
    (CLASSIC, "Smite's Mighty Hammer", "The hammer Mr. Smite fetches from his chest in the middle of the fight.", [7230]),
    (CLASSIC, "Butcher's Cleaver", "The rarer blade of Razorclaw the Butcher, in the kitchen of Shadowfang Keep.", [1292]),
    (CLASSIC, "Butcher's Slicer", "The other blade of Razorclaw the Butcher, in the kitchen of Shadowfang Keep.", [6633]),
    (CLASSIC, "Shadowfang", "The sword with Shadowfang Keep's own name, a very rare drop from the creatures inside.", [1482]),
    (CLASSIC, "Assassin's Blade", "The other very rare blade of Shadowfang Keep, a dagger that any of its creatures can carry.", [1935]),
    (CLASSIC, "Corpsemaker", "The great axe of Overlord Ramtusk, in Razorfen Kraul.", [6687]),
    (CLASSIC, "Hand of Righteousness", "The mace of High Inquisitor Whitemane, in the Scarlet Monastery.", [7721]),
    (CLASSIC, "Mograine's Might", "The hammer of Scarlet Commander Mograine, the champion Whitemane raises from the dead.", [7723]),
    (CLASSIC, "Illusionary Rod", "The staff of Arcanist Doan, who guards the library of the Scarlet Monastery.", [7713]),
    (CLASSIC, "Hypnotic Blade", "The caster's dagger of Arcanist Doan, in the library of the Scarlet Monastery.", [7714]),
    (CLASSIC, "Pendulum of Doom", "A very slow axe from Uldaman, known for the fatal wounds it deals by chance.", [9425]),
    (CLASSIC, "The Jackhammer", "A hammer from the dwarves of Uldaman that speeds up as it hits.", [9423]),
    (CLASSIC, "Sul'thraze the Lasher", "Two swords from two trolls of Zul'Farrak, joined into one.", [9372]),
    (CLASSIC, "Inventor's Focal Sword", "The caster's sword of Tinkerer Gizlock, the goblin of Maraudon.", [17719]),
    (CLASSIC, "Blade of Eternal Darkness", "The rarest drop of Princess Theradras in Maraudon, a dagger that gives mana back to its caster.", [17780]),
    (CLASSIC, "Barman Shanker", "The knife of Plugger Spazzring, the barman of the Grim Guzzler in Blackrock Depths.", [12791]),
    (CLASSIC, "Ironfoe", "The rarest drop of Emperor Dagran Thaurissan, a mace that strikes extra blows in a row.", [11684]),
    (CLASSIC, "Dreadforge Retaliator", "The great axe of Emperor Dagran Thaurissan, the last boss of Blackrock Depths.", [11931]),
    (CLASSIC, "Blackhand Doomsaw", "The polearm of Warchief Rend Blackhand, in Upper Blackrock Spire.", [12583]),
    (CLASSIC, "Felstriker", "One of the rarest drops of Warchief Rend Blackhand: for a few seconds, every hit is a critical strike.", [12590]),
    (CLASSIC, "Dal'Rend's Arms", "Warchief Rend Blackhand's own two swords, the pair that rogues and warriors wanted before raiding.", [12940, 12939]),
    (CLASSIC, "Demonshear", "The great sword of Balnazzar, the dreadlord behind the Scarlet Crusade of Stratholme.", [13348]),
    (CLASSIC, "Skullforge Reaver", "Baron Rivendare's other sword, which drains the life of those it brands.", [13361]),
    (CLASSIC, "Headmaster's Charge", "One of the rarest drops of Darkmaster Gandling, the headmaster of Scholomance. It makes a whole party wiser.", [13937]),
    (CLASSIC, "Rod of the Ogre Magi", "Part of the Gordok Tribute in Dire Maul, for becoming king of the ogres.", [18534]),
    (LATER, "Hellreaver", "From the last chest of Hellfire Ramparts, the first dungeon of Outland.", [24044]),
    (LATER, "Sonic Spear", "From Murmur, the elemental of sound at the end of the Shadow Labyrinth.", [27903]),
    (LATER, "Latro's Flurry", "A pair of swords, two dungeons apart: Aeonus drops one in the Black Morass, and Vexallus the other in Magisters' Terrace.", [28189, 34703]),
    (LATER, "Warp Splinter's Thorn", "A thorn of Warp Splinter, the great tree at the end of the Botanica.", [28345]),
    (LATER, "Red Sword of Courage", "From King Ymiron, the last boss of Utgarde Pinnacle, on heroic.", [37401]),
    (LATER, "Black Knight's Rondel", "The dagger of the Black Knight, who dies three times in the Trial of the Champion.", [49682]),
    (LATER, "Liar's Tongue", "From the Captain's Chest in the Halls of Reflection, for getting away from the Lich King.", [50302]),
    (LATER, "Tyrannical Beheader", "The axe of Scourgelord Tyrannus, the last boss of the Pit of Saron, on heroic.", [50267]),
    (WORLD, "Nightblade", "An epic world drop of level 39 that throws shadow bolts at whoever it hits.", [1982]),
    (WORLD, "Julie's Dagger", "A rare world drop with a blessing: by chance, it heals its wielder.", [6660]),
    (WORLD, "Shovelphlange's Mining Axe", "The mining axe of Digmaster Shovelphlange, a rare dwarf of the Badlands.", [9378]),
    (WORLD, "Bloodrazor", "An epic world drop of level 45 whose cuts keep bleeding.", [809]),
    (WORLD, "Glowing Brightwood Staff", "An epic world drop of level 49, for any caster who finds it.", [812]),
    (WORLD, "Staff of Jordan", "An epic world drop of level 35, a staff full of spell power.", [873]),
    (WORLD, "Fiery War Axe", "An epic world drop of level 35 that throws a fireball at whoever it hits.", [870]),
    (WORLD, "Flurry Axe", "An epic world drop known for its extra attacks.", [871]),
    (WORLD, "Destiny", "An epic world drop that gives its bearer bursts of great strength.", [647]),
    (WORLD, "Teebu's Blazing Longsword", "One of the rarest world drops of level 60, a sword in flames.", [1728]),
    (WORLD, "Gut Ripper", "An epic world drop, a quick dagger that deals deep wounds by chance.", [2164]),
    (WORLD, "Hand of Edward the Odd", "One of the rarest world drops of the high fifties, a mace that quickens its bearer.", [2243]),
    (WORLD, "Krol Blade", "An epic world drop, a sword made for critical strikes.", [2244]),
    (WORLD, "Kang the Decapitator", "An epic world drop, a great axe whose wounds keep bleeding.", [2291]),
    (WORLD, "Blade of Hanna", "One of the rarest world drops, a two-hand sword that raises every stat and nothing else.", [2801]),
    (WORLD, "Brain Hacker", "An epic world drop, an axe whose blows make the target less clever.", [1263]),
    (WORLD, "Bow of Searing Arrows", "An epic world drop, the bow that shoots fire.", [2825]),
    (WORLD, "Skullflame Shield", "An epic world drop, a shield that burns and drains those who strike it.", [1168]),
    (WORLD, "Blackskull Shield", "An epic world drop of level 41, a shield for the long way to 60.", [1169]),
    (WORLD, "Sword of Zeal", "A rare world drop that fills its bearer with zeal, for more damage and armor.", [6622]),
    (WORLD, "Hanzo Sword", "A rare world drop, a very fast sword that deals deep wounds by chance.", [8190]),
    (WORLD, "Alcor's Sunrazor", "One of the rarest world drops of level 60, a dagger that shoots fire.", [14555]),
    (WORLD, "Blade of Misfortune", "A rare world drop of Outland's first levels, a great sword for its time.", [31134]),
    (WORLD, "The Night Blade", "An epic world drop of level 70, a dagger that finds the gaps in armor.", [31331]),
    (EVENTS, "The Immovable Object", "One of a pair with The Unstoppable Force, for those who are Exalted with their side in Alterac Valley.", [19321]),
    (EVENTS, "The Unstoppable Force", "One of a pair with The Immovable Object, for those who are Exalted with their side in Alterac Valley.", [19323]),
    (RAIDS, "The Fists of Fury", "A pair of burning fist weapons, very rare drops from the creatures of Mount Hyjal.", [32946, 32945]),
]


def text(value):
    return "'" + value.replace("\\", "\\\\").replace("'", "''") + "'"


def elsewhere():
    """The items on another page of Collections: item -> page."""
    rows = (line.split("\t") for line in (pathlib.Path(__file__).resolve().parent / "item_pages.tsv").read_text(encoding="utf-8").splitlines()[1:])
    return {int(row[2]): row[0] for row in rows if len(row) > 2}


def cards(world):
    """Every card: [group, category, order, name, reason, [(item, version, label)]]"""
    out, by_name, taken = [], {}, {}

    def card(group, category, order, name, reason):
        key = (group, category, name)
        if key not in by_name:
            by_name[key] = [group, category, order, name, reason, []]
            out.append(by_name[key])
        return by_name[key]

    def put(c, item, label):
        if item in taken:
            sys.exit(f"{item} {world.items[item]['name']} is on two cards: {taken[item]} and {c[3]}")
        taken[item] = c[3]
        c[5].append((item, label))

    for category, order, reason, sources in BOSSES:
        for kind, entry, label in sources:
            template = (world.creatures if kind == "C" else world.objects).get(entry)
            if not template:
                sys.exit(f"{category}: {kind} {entry} does not exist")
            drops = world.drops("creature", template["lootid"]) if kind == "C" else world.drops("gameobject", template["Data1"])
            for item, (chance, quest, hard) in sorted(drops.items()):
                p = world.items.get(item)
                if not p or p["Quality"] != 4 or p["InventoryType"] not in HANDS or p["class"] not in (2, 4):
                    continue
                c = card("B", category, order, CARD_OF.get(p["name"], p["name"]), reason)
                version = label + (", hard version" if hard and label else "")
                if (item, version) in c[5]:
                    continue  # the same chest for another number of attempts
                put(c, item, version)
    for name, (item, place) in ORIGINALS.items():
        c = by_name["B", "Onyxia's Lair", name]
        c[4] = f"The level 80 Onyxia drops two new makings of it. The first one is from {place}."
        put(c, item, "Level 60")
    held = [(item, p, next((r for r in PVP if p["name"].startswith(r[0]) and r[1] in (0, p["Quality"])), None)) for item, p in world.items.items() if p["InventoryType"] in HANDS and p["class"] in (2, 4) and p["Quality"] in (3, 4)]
    for item, p, rule in sorted((x for x in held if x[2]), key=lambda x: (x[2][3], x[1]["name"], x[0])):
        put(card("W", *rule[2:4], p["name"].strip(), rule[4]), item, "")
    for item, (category, reason) in PAIRS.items():
        c = by_name["B", category, world.items[item]["name"]]
        c[4] = reason
        put(c, item, "")
    for (category, order), name, reason, items in FAMOUS:
        c = card("F", category, order, name, reason)
        if c[5]:
            sys.exit(f"{name} is in FAMOUS twice")
        for one in items:
            ids, label = one if isinstance(one, tuple) else ([one], "")
            for item in ids:
                if item not in world.items:
                    sys.exit(f"{name}: item {item} does not exist")
                put(c, item, label)
    if len(FAMOUS) > 100:
        sys.exit(f"FAMOUS has {len(FAMOUS)} cards, more than 100")
    pages = elsewhere()
    pages.update((item, "legendary weapons") for item, p in world.items.items() if p["Quality"] == 5)
    twice = [f"{world.items[item]['name']} ({item}): {pages[item]}" for item in taken if item in pages]
    if twice:
        sys.exit("also on another page, keep one: " + "; ".join(twice))
    order = {TEN: 1, TWENTYFIVE: 2, TENH: 3, TWENTYFIVEH: 4}
    for c in out:
        labels = sorted(dict.fromkeys(label for _, label in c[5]), key=lambda l: order.get(l.split(",")[0], 0))
        c[5] = [(item, labels.index(label), label) for item, label in c[5]]
        sent = sum(3 if ch in ",;:|%" else 1 for ch in c[4])
        if sent > 200 or len(c[3]) > 48:
            sys.exit(f"{c[3]}: the reason or the name is too long to send ({sent})")
    return out


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--here", required=True)
    parser.add_argument("--backup", required=True)
    parser.add_argument("--dbc", required=True)
    parser.add_argument("--cache")
    parser.add_argument("--report", action="store_true")
    args = parser.parse_args()
    spec = importlib.util.spec_from_file_location("here", args.here)
    here = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(here)
    world = here.World(here.load(args.backup, args.cache), args.dbc)
    found = cards(world)
    if args.report:
        last = None
        for group, category, _, name, reason, items in found:
            if (group, category) != last:
                last = (group, category)
                print(f"\n## {dict(B='Final Boss', F='Famous', W='PvP')[group]} Weapons, {category} ({sum(c[0] == group and c[1] == category for c in found)})")
            print(f"{name}: {', '.join(str(i) + (' ' + label if label else '') for i, _, label in items)}. {reason}")
        print(f"\n{sum(c[0] == 'B' for c in found)} final boss cards, {sum(c[0] == 'F' for c in found)} famous cards, {sum(c[0] == 'W' for c in found)} PvP cards, {sum(len(c[5]) for c in found)} items")
        return
    w = sys.stdout.write
    w("-- mod-forever-journal, Tofu Worldview fork: the Gear Vault's Final Boss Weapons, Famous Weapons, and PvP Weapons (src/JournalTofuGear.cpp). Generated by tools/build_armory_weapons.py; edit the tool, not this file.\n")
    w("DROP TABLE IF EXISTS `mod_forever_journal_tofu_gear_card`;\n")
    w("CREATE TABLE `mod_forever_journal_tofu_gear_card` (\n  `Card` SMALLINT UNSIGNED NOT NULL,\n  `Group` CHAR(1) NOT NULL COMMENT 'B Final Boss Weapons, F Famous Weapons, W PvP Weapons',\n  `Tier` VARCHAR(40) NOT NULL COMMENT 'the category shown',\n  `Sort` SMALLINT UNSIGNED NOT NULL COMMENT 'order of the category',\n  `Name` VARCHAR(48) NOT NULL,\n  `Reason` VARCHAR(200) NOT NULL COMMENT 'why it is collected, shown on its card',\n  PRIMARY KEY (`Card`)\n) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='mod-forever-journal (Tofu): the Armory''s weapon cards';\n\n")
    w("DROP TABLE IF EXISTS `mod_forever_journal_tofu_gear_weapon`;\n")
    w("CREATE TABLE `mod_forever_journal_tofu_gear_weapon` (\n  `ItemID` INT UNSIGNED NOT NULL,\n  `Card` SMALLINT UNSIGNED NOT NULL,\n  `Version` TINYINT UNSIGNED NOT NULL COMMENT 'items of one version count together',\n  `Label` VARCHAR(40) NOT NULL COMMENT 'the version, empty for none',\n  `MadeFrom` VARCHAR(40) NOT NULL COMMENT 'items it is made from by use, by spaces',\n  `Comment` VARCHAR(100) NOT NULL,\n  PRIMARY KEY (`ItemID`)\n) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='mod-forever-journal (Tofu): the items of the Armory''s weapon cards';\n\n")
    w("INSERT INTO `mod_forever_journal_tofu_gear_card` (`Card`, `Group`, `Tier`, `Sort`, `Name`, `Reason`) VALUES\n")
    w(",\n".join(f"({n}, '{c[0]}', {text(c[1])}, {c[2]}, {text(c[3])}, {text(c[4])})" for n, c in enumerate(found, 1)) + ";\n\n")
    w("INSERT INTO `mod_forever_journal_tofu_gear_weapon` (`ItemID`, `Card`, `Version`, `Label`, `MadeFrom`, `Comment`) VALUES\n")
    w(",\n".join(f"({item}, {n}, {version}, {text(label)}, '{' '.join(map(str, MADE.get(item, [])))}', {text(world.items[item]['name'])})" for n, c in enumerate(found, 1) for item, version, label in c[5]) + ";\n")


if __name__ == "__main__":
    main()

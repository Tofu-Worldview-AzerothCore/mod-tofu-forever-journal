#!/usr/bin/env python3
"""Tofu Worldview fork: writes the Gear tab's set list (mod_forever_journal_tofu_gear_set) from the server's ItemSet.dbc.

ItemSet.dbc has no tier field, so which sets are the official tier and PvP sets, and which are crafted, is the lists below, by set ID (checked against the 3.3.5a ItemSet.dbc of the Tofu Worldview server on 2026-12-18: 509 sets, highest ID 901). The tool reads the DBC only to check that every listed ID exists and to put each set's name in a comment. Pieces, item levels, classes, and sources are read live by the server (src/JournalTofuGear.cpp), never from here.

Usage: python3 -I tools/build_gear_sets.py <path to ItemSet.dbc> > data/sql/db-world/updates/mod_forever_journal_tofu_gear_<date>_00.sql
"""

import struct
import sys

# Groups D (dungeon sets), R (raid tiers), C (crafted sets, by expansion and armor type), and J (jewelry: necks, rings, and trinkets that belong together): (tier label, sort, split, set IDs). split 1: the set's pieces come in several item levels that are separate versions of the set (10 and 25 player, heroic), shown as variants; 0: one version (item levels differ by slot only).
TIERS = [
    ("D", "Classic Dungeons (D1)", 10, 0, [181, 182, 183, 184, 185, 186, 187, 188, 189]),
    ("D", "Classic Dungeons, Upgraded (D2)", 15, 0, [511, 512, 513, 514, 515, 516, 517, 518, 519]),
    ("D", "Outland Dungeons (D3)", 45, 0, [620, 623, 630, 637, 644, 647, 650, 653, 658, 659, 660, 661, 662]),
    ("R", "Molten Core (T1)", 20, 0, [201, 202, 203, 204, 205, 206, 207, 208, 209]),
    ("R", "Blackwing Lair (T2)", 30, 0, [210, 211, 212, 213, 214, 215, 216, 217, 218]),
    ("R", "Zul'Gurub", 32, 0, list(range(474, 483))),
    ("R", "Ruins of Ahn'Qiraj", 33, 0, [494, 495, 498, 500, 502, 504, 506, 508, 510]),
    ("R", "Temple of Ahn'Qiraj (T2.5)", 35, 0, [493, 496, 497, 499, 501, 503, 505, 507, 509]),
    ("R", "Naxxramas, level 60 (T3)", 40, 0, [521, 523, 524, 525, 526, 527, 528, 529, 530]),
    ("R", "Karazhan, Gruul, Magtheridon (T4)", 50, 0, [621, 624, 625, 626, 631, 632, 633, 638, 639, 640, 645, 648, 651, 654, 655, 663, 664]),
    ("R", "Serpentshrine, Tempest Keep (T5)", 60, 0, [622, 627, 628, 629, 634, 635, 636, 641, 642, 643, 646, 649, 652, 656, 657, 665, 666]),
    ("R", "Hyjal, Black Temple, Sunwell (T6)", 70, 0, list(range(668, 685))),
    ("R", "Naxxramas (T7)", 80, 1, list(range(787, 806))),
    ("R", "Ulduar (T8)", 90, 1, list(range(820, 839))),
    ("R", "Trial of the Crusader (T9)", 100, 1, list(range(843, 881))),
    ("R", "Icecrown Citadel (T10)", 110, 1, list(range(883, 902))),
    ("C", "Classic: Cloth", 10, 0, [421]),
    ("C", "Classic: Leather", 11, 0, [141, 142, 143, 144, 441, 442]),
    ("C", "Classic: Mail", 12, 0, [443, 489, 490, 491]),
    ("C", "Classic: Plate", 13, 0, [321, 444]),
    ("C", "Burning Crusade: Cloth", 20, 0, [552, 553, 554, 555, 556, 557, 558, 559, 570, 571, 572]),
    ("C", "Burning Crusade: Leather", 21, 0, [573, 574, 613, 614, 618, 619]),
    ("C", "Burning Crusade: Mail", 22, 0, [561, 575, 576, 611, 612, 616, 617]),
    ("C", "Burning Crusade: Plate", 23, 0, [560, 562, 563, 564, 565, 566, 569]),
    ("C", "Wrath: Cloth", 30, 0, [763, 764, 819]),
    ("C", "Wrath: Leather", 31, 0, [754, 757, 813, 815]),
    ("C", "Wrath: Mail", 32, 0, [755, 756, 817, 818]),
    ("C", "Wrath: Plate", 33, 0, [814, 816]),
    ("J", "Zul'Gurub", 10, 0, [462, 464, 465, 466]),
    ("J", "World Drops", 30, 0, [667, 759]),
]

CHANCELLOR = "Chancellor's (never released)"

# Sets that ItemSet.dbc lacks, or has as several: (set ID of our own, group, tier, sort, name, [(version label, items)]). Their pieces are in mod_forever_journal_tofu_gear_set_item, because item_template.itemset is stock.
OWN = [
    (100001, "J", "Onyxia's Lair", 20, "Shard of the Gods", [("Level 60", [17064, 17082]), ("10 player", [49310, 49463]), ("25 player", [49464, 49488])]),
] + [(100002 + n, "P", CHANCELLOR, 70, "Chancellor's " + name, [("", items)]) for n, (name, items) in enumerate([
    ("Dreadweave", range(32093, 32098)), ("Mooncloth", range(32098, 32103)), ("Satin", range(32103, 32108)), ("Silk", range(32108, 32113)),
    ("Dragonhide", range(32113, 32118)), ("Kodohide", [32118, 32119, 32121, 32122, 32123]), ("Leather", [32120, 32124, 32125, 32126, 32127]), ("Wyrmhide", range(32128, 32133)),
    ("Chain", range(32133, 32138)), ("Linked", range(32138, 32143)), ("Mail", range(32143, 32148)), ("Ringmail", range(32148, 32153)),
    ("Lamellar", range(32153, 32158)), ("Ornamented", range(32158, 32163)), ("Plate", range(32163, 32168)), ("Scaled", range(32168, 32173)),
])]

# Group P (PvP): the season of each piece comes from its name (src/JournalTofuGear.cpp, SEASONS), so one set can hold several seasons (the Burning Crusade and Wrath arena sets do).
PVP = (
    [281, 282, 301] + list(range(341, 349)) + [361, 362, 381, 382, 401, 522] + list(range(537, 552)) + [697, 718]  # vanilla rare (rank 7 to 10)
    + [383, 384] + list(range(386, 399)) + [402, 698, 717]  # vanilla epic (rank 12 and 13)
    + list(range(587, 611)) + [688, 689] + list(range(691, 697)) + list(range(738, 753))  # Burning Crusade honor
    + [567, 568] + list(range(577, 587)) + [615, 685, 686, 687, 690, 760] + list(range(765, 781))  # arena seasons 1 to 8 and their honor sets
)

# Sets whose own items are not class restricted (item_template.AllowableClass -1): the class they are made for. The crafted sets have none: whoever wears the armor type can use them. Classes: 1 warrior, 2 paladin, 4 hunter, 8 rogue, 16 priest, 32 death knight, 64 shaman, 128 mage, 256 warlock, 1024 druid.
CLASS_OVERRIDES = {
    181: 128, 182: 16, 183: 256, 184: 8, 185: 1024, 186: 4, 187: 64, 188: 2, 189: 1,
    511: 1, 512: 8, 513: 1024, 514: 16, 515: 4, 516: 2, 517: 128, 518: 256, 519: 64,
    521: 1024, 523: 1, 524: 8, 525: 16, 526: 128, 527: 64, 528: 2, 529: 256, 530: 4,
    620: 8, 623: 2, 630: 64, 637: 1024, 644: 256, 647: 128, 650: 4, 653: 1, 662: 16,  # Dungeon Set 3
    658: 16 | 128 | 256, 659: 8 | 1024, 660: 4 | 64, 661: 1 | 2,  # and its sets for several classes
    873: 32, 874: 32,
}

# 1 Alliance, 2 Horde (sets with no entry are for both).
ALLIANCE = [282, 343, 344, 346, 348, 362, 381, 401, 544, 545, 546, 547, 548, 549, 550, 551, 718, 384, 388, 389, 392, 394, 395, 397, 402, 717,
            589, 590, 591, 593, 595, 597, 599, 601, 603, 605, 607, 609, 688, 691, 693, 695,
            843, 846, 847, 849, 851, 853, 855, 857, 859, 861, 864, 865, 867, 869, 871, 873, 875, 877, 879]
HORDE = [281, 301, 341, 342, 345, 347, 361, 382, 522, 537, 538, 539, 540, 541, 542, 543, 697, 383, 386, 387, 390, 391, 393, 396, 398, 698,
         587, 588, 592, 594, 596, 598, 600, 602, 604, 606, 608, 610, 689, 692, 694, 696,
         844, 845, 848, 850, 852, 854, 856, 858, 860, 862, 863, 866, 868, 870, 872, 874, 876, 878, 880]


def read_names(path):
    data = open(path, "rb").read()
    magic, count, fields, size, strings = struct.unpack("<4s4I", data[:20])
    if magic != b"WDBC" or fields != 53:
        sys.exit(f"{path}: not a 3.3.5a ItemSet.dbc ({magic}, {fields} fields)")
    records, text = data[20:20 + count * size], data[20 + count * size:]
    names = {}
    for i in range(count):
        values = struct.unpack(f"<{fields}I", records[i * size:(i + 1) * size])
        start = values[1]
        names[values[0]] = text[start:text.index(b"\0", start)].decode("utf-8")
    return names


def sql_text(value):
    return "'" + value.replace("\\", "\\\\").replace("'", "''") + "'"


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    names = read_names(sys.argv[1])
    rows, seen = [], set()

    def add(set_id, group, tier, sort, split):
        if set_id in seen:
            sys.exit(f"set {set_id} listed twice")
        if set_id not in names:
            sys.exit(f"set {set_id} is not in ItemSet.dbc")
        seen.add(set_id)
        faction = 1 if set_id in ALLIANCE else 2 if set_id in HORDE else 0
        rows.append((set_id, group, tier, sort, split, faction, CLASS_OVERRIDES.get(set_id, 0), names[set_id], ""))

    for group, tier, sort, split, ids in TIERS:
        for set_id in ids:
            add(set_id, group, tier, sort, split)
    for set_id in PVP:
        add(set_id, "P", "", 0, 0)
    for set_id in ALLIANCE + HORDE:
        if set_id not in seen:
            sys.exit(f"faction set {set_id} is not listed")
    pieces = []
    for set_id, group, tier, sort, name, versions in OWN:
        if set_id in names:
            sys.exit(f"set {set_id} is in ItemSet.dbc")
        rows.append((set_id, group, tier, sort, 0, 0, 0, name, name))
        pieces += [(item, set_id, version, label) for version, (label, items) in enumerate(versions) for item in items]
    if len({p[0] for p in pieces}) != len(pieces):
        sys.exit("an item is in two sets of OWN")

    out = sys.stdout
    out.write("-- mod-forever-journal, Tofu Worldview fork: the Gear tab's sets (src/JournalTofuGear.cpp). Generated by tools/build_gear_sets.py from the server's ItemSet.dbc; edit the tool, not this file.\n")
    out.write("-- group: D dungeon set, R raid tier, C crafted set, J jewelry set, P PvP (season from each piece's name). split: 1 when the set's item levels are separate versions (10 player, 25 player, heroic). faction: 0 both, 1 Alliance, 2 Horde. class_mask: 0 to read it from the pieces. name: of a set of our own (set_id from 100000), whose pieces are in mod_forever_journal_tofu_gear_set_item.\n\n")
    out.write("DROP TABLE IF EXISTS `mod_forever_journal_tofu_gear_set`;\n")
    out.write("CREATE TABLE `mod_forever_journal_tofu_gear_set` (\n")
    out.write("  `set_id` INT UNSIGNED NOT NULL COMMENT 'ItemSet.dbc ID (item_template.itemset)',\n")
    out.write("  `group` CHAR(1) NOT NULL COMMENT 'D dungeon set, R raid tier, C crafted set, J jewelry set, P PvP',\n")
    out.write("  `tier` VARCHAR(64) NOT NULL DEFAULT '' COMMENT 'the tier shown; empty for P: read from the names of the pieces',\n")
    out.write("  `sort` SMALLINT UNSIGNED NOT NULL DEFAULT 0 COMMENT 'tier order',\n")
    out.write("  `split` TINYINT UNSIGNED NOT NULL DEFAULT 0 COMMENT '1: item levels are separate versions',\n")
    out.write("  `faction` TINYINT UNSIGNED NOT NULL DEFAULT 0 COMMENT '0 both, 1 Alliance, 2 Horde',\n")
    out.write("  `class_mask` INT UNSIGNED NOT NULL DEFAULT 0 COMMENT '0: from the pieces',\n")
    out.write("  `name` VARCHAR(48) NOT NULL DEFAULT '' COMMENT 'empty: the one of ItemSet.dbc',\n")
    out.write("  PRIMARY KEY (`set_id`)\n")
    out.write(") ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='mod-forever-journal: Gear tab sets';\n\n")
    out.write("INSERT INTO `mod_forever_journal_tofu_gear_set` (`set_id`, `group`, `tier`, `sort`, `split`, `faction`, `class_mask`, `name`) VALUES\n")
    lines = []
    for set_id, group, tier, sort, split, faction, class_mask, name, own in rows:
        lines.append(f"({set_id}, '{group}', {sql_text(tier)}, {sort}, {split}, {faction}, {class_mask}, {sql_text(own)}) -- {name}")
    for i, line in enumerate(lines):
        value, comment = line.split(" -- ", 1)
        out.write(value + ("," if i < len(lines) - 1 else ";") + " -- " + comment + "\n")
    out.write("\nDROP TABLE IF EXISTS `mod_forever_journal_tofu_gear_set_item`;\n")
    out.write("CREATE TABLE `mod_forever_journal_tofu_gear_set_item` (\n  `item` INT UNSIGNED NOT NULL COMMENT 'item_template entry',\n  `set_id` INT UNSIGNED NOT NULL COMMENT 'mod_forever_journal_tofu_gear_set, from 100000',\n  `version` TINYINT UNSIGNED NOT NULL COMMENT 'pieces of one version count together',\n  `label` VARCHAR(40) NOT NULL COMMENT 'the version, empty for none',\n  PRIMARY KEY (`item`)\n) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='mod-forever-journal: pieces of the Gear tab sets that ItemSet.dbc lacks';\n\n")
    out.write("INSERT INTO `mod_forever_journal_tofu_gear_set_item` (`item`, `set_id`, `version`, `label`) VALUES\n")
    out.write(",\n".join(f"({item}, {set_id}, {version}, {sql_text(label)})" for item, set_id, version, label in pieces) + ";\n")


if __name__ == "__main__":
    main()

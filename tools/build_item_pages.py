#!/usr/bin/env python3
"""Tofu Worldview fork: writes what is on the item pages of the Collections tab (Toys, Curiosities, Wardrobe, Treasures, and Consumables), and the Armory's Showpiece Weapons.

    python3 tools/build_item_pages.py --items <item_template.sql of the core's data/sql/base/db_world> [--report]

The list is tools/item_pages.tsv, edited by hand: page, category (a key of addon/Journal/CollectionTypes.lua), item, name. An item is on one page only, except a worn or held item with a use: it is on Toys and keeps its Wardrobe category, with one trophy slot for both (Chris, 2027-01-02). What leaves every page goes into tools/item_pages_removed.tsv (page it left, item, name), whose slots are emptied safely (src/JournalTofuCollectTrophy.cpp); take a line out of it when the item returns to a page. Wardrobe is for what is worn or held for its look: every shirt and tabard by its equipment slot, and otherwise nothing that is real gear. To add, move, or drop an item, change its line, run this tool, and when it is a toy or a consumable run tools/build_collection_categories.py too, which files those two pages.

Writes data/sql/db-world/updates/mod_forever_journal_tofu_collections_2026_12_26_01.sql:
  mod_forever_journal_tofu_collections_curiosity    Curiosities (page U), Treasures (F), and Wardrobe (A), with their categories
  mod_forever_journal_toy                           Toys; the upstream seed's rows go
  mod_forever_journal_tofu_collections_consumable   Consumables
  mod_forever_journal_tofu_collections_removed      what left every page, and the page it left
  mod_forever_journal_tofu_gear_item                ItemID, Tier, Sort (a card each in the Armory's group Showpiece Weapons)

What has no source on this server is listed as unobtainable, so leave out what was never finished: placeholders and test items (Chris, 2026-12-30). The developers' jokes have a category of their own on Treasures (Chris, 2026-12-31). The tool stops on an item the core doesn't have, one listed twice, a name that differs from the core's, and one on the wrong side of the rule for used-up things (Chris, 2026-12-26): a consumable is destroyed by its uses, however many (a negative spellcharges_1 to _5; Chris, 2027-01-02), and nothing on Toys, Curiosities, or Wardrobe is, except a fish that can be held (held-fish) and an item whose one charge only combines it (COMBINES). Custom items (900000 and up) are not in the core's file and are not checked.
"""
import argparse
import csv
import os

import build_collection_categories as base

OUT = "mod_forever_journal_tofu_collections_2026_12_26_01.sql"
LETTERS = {"curiosities": "U", "treasures": "F", "wardrobe": "A"}
PAGE_LETTERS = dict(LETTERS, toys="T", consumables="K")
CUSTOM = 900000
COMBINES = (11086,)  # Jang'thraze the Protector: its one charge joins it to its other half

# The Armory's Showpiece Weapons, not an item page: weapons and shields worth having for their look, name, or story: not legendary, not part of a set. Versions of one weapon with the same name share a card.
SHOWPIECES = [
    ("Quests and Crafting", "6975 6977 6976 6953 18348 18713 18715 18608 18609 12784 12791 17193 17016 19168 19169 28425 28426 28427 28432 28433 28434 28435 28437 28439 28440 28441 28442 28430 41257 50046 50047 50048 50049"),
    ("Classic Dungeons and World", "5191 5197 5198 5194 7230 1292 6633 6687 7717 6802 7721 7723 7713 7714 1982 9425 1482 1935 6660 9378 809 812 873 870 871 647 1728 2164 2243 2244 2291 2801 1168 1169 6622 9423 9477 8190 11684 11931 12583 12590 12592 13348 13505 13937 14555 17719 18534 10847"),
    ("Classic Raids", "17068 17071 17075 17076 17103 17104 17105 18803 18805 18816 18822 18832 17073 19321 19323 19349 19352 19356 19360 19361 19363 19364 19365 19854 19859 19861 19865 19866 19874 19918 19964 20038 21134 21635 21650 22691 22798 22799 22802 22807 22812 22813 22815 22942 23014 23039 23054 23056 23577"),
    ("The Burning Crusade", "24044 31134 31331 28524 28572 28573 28767 28768 28770 28771 28773 29924 29993 30082 30090 30902 32332 32348 32374 32471 34176 34214 34247 39769"),
    ("Wrath of the Lich King", "39370 40343 40383 40388 40395 40406 45165 45442 45516 45868 47884 48023 49981 50733 49992 50648 50012 50737 50070 50730 50415 50709 50425 50735 50426 50736 50427 50732 50428 50734 50429 50731 50267 51561 51834 50966 51887 49128 54806"),
]


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--items", required=True)
    ap.add_argument("--out", default=os.path.join(base.UPDATES, OUT))
    ap.add_argument("--report", action="store_true", help="also print every item by category")
    a = ap.parse_args()
    items = base.read_items(a.items)
    listed = base.read_pages()

    seen = {}
    for r in listed:
        i = r["item"]
        if i in seen:
            assert sorted((seen[i]["page"], r["page"])) == ["toys", "wardrobe"], "%d %s is listed twice" % (i, r["name"])
        seen[i] = r
        assert r["page"] in LETTERS or r["page"] in ("toys", "consumables"), r
        if i >= CUSTOM:
            continue
        assert i in items, "the core has no item %d" % i
        assert items[i]["name"].strip() == r["name"], "%d is %s, not %s" % (i, items[i]["name"], r["name"])
        gone = any(int(items[i]["spellcharges_%d" % n]) < 0 for n in range(1, 6))
        assert r["page"] != "consumables" or gone, "%d %s is not used up by its uses" % (i, r["name"])
        assert r["page"] not in ("toys", "curiosities", "wardrobe") or not gone or r["category"] == "held-fish" or i in COMBINES, "%d %s is used up" % (i, r["name"])
    removed = base.read_removed()
    for r in removed:
        assert r["item"] not in seen, "%d %s is on a page and in item_pages_removed.tsv" % (r["item"], r["name"])
        assert r["page"] in PAGE_LETTERS, r

    pieces, had = [], set()
    for sort, (tier, ids) in enumerate(SHOWPIECES, 1):
        for word in ids.split():
            item = int(word)
            assert item in items and items[item]["class"] in ("2", "4"), item
            assert item not in had and items[item]["Quality"] not in ("5", "6", "7"), (item, items[item]["name"])
            had.add(item)
            pieces.append((item, tier, sort))

    quote = lambda s: s.replace("'", "''")
    count = {p: sum(r["page"] == p for r in listed) for p in (*LETTERS, "toys", "consumables")}
    plain = lambda page: ",\n".join("(%d, '%s')" % (r["item"], quote(r["name"])) for r in listed if r["page"] == page) + ";"
    out = ["-- mod-forever-journal, Tofu Worldview: what is on the item pages of the Collections tab, and the Armory's Showpiece Weapons (acore_world).",
           "-- Generated by tools/build_item_pages.py from tools/item_pages.tsv; do not edit by hand, correct the list and rerun it.",
           "-- Check (SQL, acore_world): SELECT Page, COUNT(*) FROM mod_forever_journal_tofu_collections_curiosity GROUP BY Page;  -- A %d, F %d, U %d" % (count["wardrobe"], count["treasures"], count["curiosities"]),
           "-- Check (SQL, acore_world): SELECT (SELECT COUNT(*) FROM mod_forever_journal_toy), (SELECT COUNT(*) FROM mod_forever_journal_tofu_collections_consumable);  -- %d, %d" % (count["toys"], count["consumables"]),
           "", "DROP TABLE IF EXISTS `mod_forever_journal_tofu_collections_curiosity`;",
           "CREATE TABLE `mod_forever_journal_tofu_collections_curiosity` (", "  `ItemID` INT UNSIGNED NOT NULL,",
           "  `Page` CHAR(1) NOT NULL COMMENT 'U Curiosities, F Treasures, A Wardrobe',",
           "  `Category` VARCHAR(20) NOT NULL COMMENT 'a key of addon/Journal/CollectionTypes.lua',", "  `Comment` VARCHAR(100) NOT NULL,", "  PRIMARY KEY (`ItemID`, `Page`)",
           ") ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='mod-forever-journal (Tofu): the items of Curiosities, Treasures, and Wardrobe';", "",
           "INSERT INTO `mod_forever_journal_tofu_collections_curiosity` (`ItemID`, `Page`, `Category`, `Comment`) VALUES",
           ",\n".join("(%d, '%s', '%s', '%s')" % (r["item"], LETTERS[r["page"]], r["category"], quote(r["name"])) for r in listed if r["page"] in LETTERS) + ";", "",
           "DELETE FROM `mod_forever_journal_toy`;", "INSERT INTO `mod_forever_journal_toy` (`ItemID`, `Comment`) VALUES", plain("toys"), "",
           "DELETE FROM `mod_forever_journal_tofu_collections_consumable`;", "INSERT INTO `mod_forever_journal_tofu_collections_consumable` (`ItemID`, `Comment`) VALUES", plain("consumables"), "",
           "DROP TABLE IF EXISTS `mod_forever_journal_tofu_collections_removed`;", "CREATE TABLE `mod_forever_journal_tofu_collections_removed` (", "  `ItemID` INT UNSIGNED NOT NULL,",
           "  `Page` CHAR(1) NOT NULL COMMENT 'the page it left: T Toys, K Consumables, U Curiosities, F Treasures, A Wardrobe',", "  `Comment` VARCHAR(100) NOT NULL,", "  PRIMARY KEY (`ItemID`)",
           ") ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='mod-forever-journal (Tofu): items that left every item page, for their filled slots';", "",
           "INSERT INTO `mod_forever_journal_tofu_collections_removed` (`ItemID`, `Page`, `Comment`) VALUES",
           ",\n".join("(%d, '%s', '%s')" % (r["item"], PAGE_LETTERS[r["page"]], quote(r["name"])) for r in removed) + ";", "",
           "DROP TABLE IF EXISTS `mod_forever_journal_tofu_gear_item`;", "CREATE TABLE `mod_forever_journal_tofu_gear_item` (", "  `ItemID` INT UNSIGNED NOT NULL,",
           "  `Tier` VARCHAR(40) NOT NULL,", "  `Sort` SMALLINT UNSIGNED NOT NULL COMMENT 'order of the tier',", "  `Comment` VARCHAR(100) NOT NULL,", "  PRIMARY KEY (`ItemID`)",
           ") ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='mod-forever-journal (Tofu): the Armory''s Showpiece Weapons';", "",
           "INSERT INTO `mod_forever_journal_tofu_gear_item` (`ItemID`, `Tier`, `Sort`, `Comment`) VALUES",
           ",\n".join("(%d, '%s', %d, '%s')" % (i, t, s, quote(items[i]["name"])) for i, t, s in pieces) + ";", ""]
    with open(a.out, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(out))
    if a.report:
        groups = {}
        for r in listed:
            groups.setdefault((r["page"], r["category"]), []).append(r["name"])
        for (page, category), names in groups.items():
            print("%s %s (%d): %s" % (page, category, len(names), ", ".join(names)))
    print("%s; %d showpieces" % (", ".join("%s %d" % x for x in count.items()), len(pieces)))


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""Writes src/JournalTofuSummonedHomes.h: where the creatures live that raise a reputation, or sell for one, and have no spawn of their own, because a fight, a script, or a quest calls them.

    python3 -I tools/build_summoned_homes.py --core <core clone> --spell-dbc <Spell.dbc> --mysql "mariadb -uroot -S <socket>" --db acore_world

Needs a world database with the core's base files, updates, and the modules' SQL. A creature gets, in this order: the instance whose scripts name it (the folder of the instance script in src/server/scripts), or the creature or object that calls it: by SmartAI (action 12, or action 11 with a spell that summons it), or by a summon group. Run it again after a core update that adds such creatures; a creature the tool can't place stays out of the Journal's list.
"""
import argparse
import collections
import os
import re
import shlex
import struct
import subprocess

NAMED = re.compile(r"\b(?:NPC|CREATURE|BOSS|MOB|ENTRY)\w*\s*=\s*(\d{4,6})\b")
# Called by C++ outside an instance: the object or creature at whose place they appear, read in the scripts named.
BY_HAND = {
    **{entry: "O180456" for entry in (15209, 15211, 15212, 15307)},  # the templars: Lesser Wind Stone (go_wind_stone, Kalimdor/zone_silithus.cpp)
    **{entry: "O180461" for entry in (15206, 15207, 15208, 15220)},  # the dukes: Wind Stone
    **{entry: "O180466" for entry in (15203, 15204, 15205, 15305)},  # the lords: Greater Wind Stone
    21838: "O185928", 23161: "O185913", 23162: "O185913", 23163: "O185913", 23165: "O185913",  # Terokk: Ancient Skull Pile; the four of Skettis: Skull Pile
}
# Called inside an instance by a spell or a script that names no summoner the tool can follow: the instance each belongs to in 3.3.5a.
INSIDE = {
    30: (12050, 12051, 12053, 12096, 12127, 13179, 13216, 13218, 13256, 13284, 13324, 13326, 13328, 13331, 13332, 13358, 13359, 13419, 13421, 13422, 13438, 13440, 13443, 13577, 13617, 13797, 13798, 14282, 14283),  # Alterac Valley
    289: (11284, 14516),  # Scholomance
    309: (15068,),  # Zul'Gurub
    329: (10388, 10389),  # Stratholme
    509: (15537, 15538),  # Ruins of Ahn'Qiraj
    532: (17007, 17096, 17167, 17283, 19781, 19782, 19783, 19872, 19873, 19874, 19875, 19876),  # Karazhan
    540: (17621, 17622, 17623),  # The Shattered Halls
    542: (17429, 19016),  # The Blood Furnace
    543: (17540,),  # Hellfire Ramparts
    552: (20880,),  # The Arcatraz
    553: (19919, 19920, 19949, 20078, 20083),  # The Botanica
    554: (21062,),  # The Mechanar
    555: (18663,),  # Shadow Labyrinth
    556: (19203, 19204, 19205, 19206),  # Sethekk Halls
    558: (18478,),  # Auchenai Crypts
    560: (22128, 22398, 23176, 23178, 23180),  # Old Hillsbrad Foothills
    564: (23420, 23436),  # Black Temple
    601: (28924, 28925, 29051, 29213, 29214, 29349),  # Azjol-Nerub
    619: (30621, 30622, 30623, 30624),  # Ahn'kahet: The Old Kingdom
    631: (38104, 38184),  # Icecrown Citadel
}
INSTANCE_OF = {entry: map_id for map_id, entries in INSIDE.items() for entry in entries}


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    for name in ("core", "spell-dbc", "mysql", "db"):
        ap.add_argument("--" + name, required=True)
    ap.add_argument("--out", default="src/JournalTofuSummonedHomes.h")
    args = ap.parse_args()

    def q(sql):
        run = subprocess.run([*shlex.split(args.mysql), "-N", "-B", args.db, "-e", sql], capture_output=True, text=True, errors="replace", check=True)
        return [line.split("\t") for line in run.stdout.splitlines()]

    name, base = {}, {}
    for entry, text, *versions in q("SELECT entry, name, difficulty_entry_1, difficulty_entry_2, difficulty_entry_3 FROM creature_template"):
        name[int(entry)] = text
        for v in versions:
            if int(v):
                base[int(v)] = int(entry)
    spawned = {int(r[0]) for r in q("SELECT DISTINCT id FROM creature")}
    objects = {int(r[0]) for r in q("SELECT DISTINCT id FROM gameobject")}
    maps_of = collections.defaultdict(set)
    for entry, map_id in q("SELECT DISTINCT id, map FROM creature"):
        maps_of[int(entry)].add(int(map_id))
    wanted = {base.get(int(r[0]), int(r[0])) for r in q("SELECT creature_id FROM creature_onkill_reputation WHERE RewOnKillRepValue1 > 0 OR RewOnKillRepValue2 > 0")}
    wanted |= {int(r[0]) for r in q("SELECT DISTINCT v.entry FROM npc_vendor v JOIN item_template i ON i.entry = v.item WHERE i.RequiredReputationFaction > 0")}
    wanted = {entry for entry in wanted if entry in name and entry not in spawned}

    script_map = {script: int(map_id) for map_id, script in q("SELECT map, script FROM instance_template WHERE script <> ''")}
    inside = collections.defaultdict(set)
    for folder, _, files in os.walk(os.path.join(args.core, "src/server/scripts")):
        text = "\n".join(open(os.path.join(folder, f), errors="replace").read() for f in files if f.endswith((".cpp", ".h")))
        here = {script_map[s] for s in re.findall(r"\binstance_\w+", text) if s in script_map}
        if len(here) == 1:
            for number in NAMED.findall(text):
                inside[int(number)] |= here

    raw = open(args.spell_dbc, "rb").read()
    count, fields, size = struct.unpack("<4xIII", raw[:16])
    summons = collections.defaultdict(set)
    for i in range(count):
        row = struct.unpack_from("<%di" % fields, raw, 20 + i * size)
        summons[row[0]] = {row[110 + k] for k in range(3) if row[71 + k] in (28, 56) and row[110 + k] > 0}

    callers = collections.defaultdict(set)
    guid_entry = {int(g): int(e) for g, e in q("SELECT guid, id FROM creature WHERE guid IN (SELECT -entryorguid FROM smart_scripts WHERE entryorguid < 0 AND source_type = 0)")}
    for source, kind, action, value in ([int(x) for x in r] for r in q("SELECT entryorguid, source_type, action_type, action_param1 FROM smart_scripts WHERE action_type IN (11, 12, 85, 86, 134)")):
        if kind == 9:
            source = source // 100
            who = ("U", source) if source in name else ("O", source)
        elif kind in (0, 1):
            if source < 0 and kind == 1:
                continue
            who = ("UO"[kind], guid_entry.get(-source, 0) if source < 0 else source)
        else:
            continue
        for called in ({value} if action == 12 else summons.get(value, ())):
            callers[base.get(called, called)].add((who[0], base.get(who[1], who[1]) if who[0] == "U" else who[1]))
    group_map = {}
    for summoner, kind, entry in ([int(x) for x in r] for r in q("SELECT summonerId, summonerType, entry FROM creature_summon_groups")):
        entry = base.get(entry, entry)
        if kind == 2:
            group_map[entry] = summoner
        else:
            callers[entry].add(("UO"[kind], summoner))

    def home(entry, seen=()):
        """(map, caller): the map of an instance, or who calls it ("U<entry>", "O<entry>")."""
        if entry in INSTANCE_OF:
            return INSTANCE_OF[entry], ""
        if entry in BY_HAND:
            return 0, BY_HAND[entry]
        if len(inside[entry]) == 1:
            return next(iter(inside[entry])), ""
        if entry in group_map:
            return group_map[entry], ""
        for kind, who in sorted(callers[entry], key=lambda c: (c[0] == "O", c[1])):
            if who in seen or who == entry:
                continue
            if kind == "U" and who in spawned or kind == "O" and who in objects:
                return 0, kind + str(who)
        for kind, who in sorted(callers[entry]):
            if kind == "U" and who not in seen and who != entry:
                found = home(who, (*seen, entry))
                if found:
                    return found
        return None

    rows, lost = [], []
    for entry in sorted(wanted):
        found = home(entry)
        if found:
            map_id, caller = found
            rows.append("    { %d, %d, %s, %s }, // %s" % (entry, map_id, caller[1:] if caller[:1] == "U" else 0, caller[1:] if caller[:1] == "O" else 0, name[entry]))
        else:
            lost.append("%d %s" % (entry, name[entry]))
    with open(args.out, "w", newline="\n") as f:
        f.write("""/*
 * mod-forever-journal, Tofu Worldview fork: where creatures live that have no spawn of their own, because a fight, a script, or a quest calls them, for Reputations and the lists of goods. Generated by tools/build_summoned_homes.py; never edited by hand.
 *
 * Released under the MIT License.
 */

#ifndef MOD_JOURNAL_TOFU_SUMMONED_HOMES_H
#define MOD_JOURNAL_TOFU_SUMMONED_HOMES_H

#include "Define.h"

namespace Journal::Vendors
{
// map: the instance it appears in, when creature and object are 0; else it appears where that creature or object stands.
struct SummonedHome { uint32 entry; uint16 map; uint32 creature; uint32 object; };

constexpr SummonedHome SUMMONED_HOMES[] =
{
""" + "\n".join(rows) + "\n};\n}\n\n#endif\n")
    print(len(rows), "placed,", len(lost), "not:", "; ".join(lost))


if __name__ == "__main__":
    main()

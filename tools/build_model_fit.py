#!/usr/bin/env python3
"""Tofu Worldview fork: writes the numbers the Journal's model viewer frames each creature by: everything in addon/Journal/ModelView.lua below its MARK line.

    python tools/build_model_fit.py --display <CreatureDisplayInfo.dbc> --model <CreatureModelData.dbc> --race <CreatureModelData.dbc of the server> --sql <file with creature_template_model rows> [--sql ...] [--solid tools/model_solid.tsv] [--cameras <model_cameras.tsv>] [--looks <the Stable's looks .sql>] [--out addon/Journal/ModelView.lua]

--display and --model are the client's (wow-tofuworld-internal, client-patches/work/mount-skins/CreatureDisplayInfo.dbc and work/retail/lib-work/CreatureModelData.dbc after a publish). --sql: AzerothCore's base creature_template_model.sql, then mod-retail-collection's, mod-retail-pets', mod-forever-journal's own, and the internal repo's tofu_2026_12_26_04_lost_mounts_pets.sql; a later file wins. --solid tools/model_solid.tsv: models to frame by the box in that file, because the one in the table is far larger than what stands there (see its first line). --cameras is what wow-tofuworld-internal's client-patches/tools/model_cameras.py wrote. --looks data/sql/db-world/updates/mod_forever_journal_tofu_stable_2026_12_26_00.sql: every look in it is listed too, as LOOK plus its display.

How the 3.3.5a client frames a creature (read in Wow.exe 12340, 2026-12-26): it looks through the model file's own full-body camera (camera type 1), or, for a model without one, from a fixed point 5.56 yards in front of it and 2.42 up, at the middle of the bounding box in the file's header (head... in --cameras; not the box around its vertices). The display's and the creature's scale play no part. The camera's angle is a diagonal one: what a frame of width / height = a shows from top to bottom shrinks with 1 / sqrt(1 + a * a).

For every creature: the height of its middle in yards, and, when --cameras knows the model, the height the camera looks at (measured over the model's feet) and how tall and how wide it stands at the start angle as a share of what a square frame shows, its near end somewhat larger than its middle, and whether the client looks from its fixed point, or else where the file's camera is and how far the model reaches from its feet, for ModelView.lua to keep it inside what the camera sees. Where it isn't about 0 also how far the model's middle is before its feet (x) and to its left (y), and how far to the model's left the fixed camera looks past the feet (aim), because the middle of that header box is often to one side. Without --cameras the middle is taken as 0.47 of the box's top, which is where the cameras of 20 retail models look on average (0.32 to 0.60).
"""
import argparse
import csv
import math
import os
import re
import struct

FACING = 0.5  # VIEW_FACING in CoreModelViewer.lua
AIM = 0.47
DEFAULT_MIDDLE = 1.0  # what ModelView.lua uses for a creature not listed
MARK = "-- Generated from here on by tools/build_model_fit.py; don't edit by hand.\n"
FILL = 0.92  # as in ModelView.lua
STEP = 1.08  # numbers this close together share a row
LOOK = 20000000  # DISPLAY_CREATURES in src/Journal.h: a creature of this plus a display's number is that display
SUNK = 0.06  # a box whose middle lies this share of its height under the feet is a wrong one, not a model that floats
RACES = {1: "Human", 2: "Orc", 3: "Dwarf", 4: "NightElf", 5: "Scourge", 6: "Tauren", 7: "Gnome", 8: "Troll", 10: "BloodElf", 11: "Draenei"}


def dbc(path):
    b = open(path, "rb").read()
    n, fields, size, _ = struct.unpack("<4I", b[4:20])
    text = b[20 + n * size:]
    rows = {}
    for i in range(n):
        r = struct.unpack_from("<%dI" % fields, b, 20 + i * size)
        rows[r[0]] = r
    return rows, lambda o: text[o:text.index(b"\0", o)].decode("latin-1")


def real(u):
    return struct.unpack("<f", struct.pack("<I", u))[0]


def key(path):
    return re.sub(r"\.(mdx|mdl|m2)$", "", path.lower().replace("/", "\\"))


def displays(path):
    """creature -> its first display, from the INSERTs into and one-row UPDATEs of creature_template_model."""
    out, inside = {}, False
    for line in open(path, encoding="utf-8", errors="replace"):
        s = line.strip()
        m = re.match(r"UPDATE `creature_template_model` SET `CreatureDisplayID` = (\d+) WHERE `CreatureID` = (\d+)\b", s)
        if m:
            out[int(m[2])] = int(m[1])
            continue
        if s.upper().startswith(("INSERT", "REPLACE")):
            inside = "creature_template_model`" in s.split("(")[0]
            s = s[s.upper().find("VALUES") + 6:].strip() if "VALUES" in s.upper() else ""
        if inside:
            for m in re.finditer(r"\((\d+),\s*(\d+),\s*(\d+),", s):
                entry, idx, display = map(int, m.groups())
                if idx == 0:
                    out[entry] = display
            if s.endswith(";"):
                inside = False
    return out


def looks(path):
    """LOOK + display -> display, for every look of the Stable's table."""
    found = {int(m[1]) % 1000000 for m in re.finditer(r"^\(\d+, \d+, (\d+), '", open(path, encoding="utf-8").read(), re.M)}
    return {LOOK + display: display for display in found}


def cameras(path):
    out = {}
    if path:
        for r in csv.DictReader(open(path, encoding="utf-8"), delimiter="\t"):
            out[key(r["model"])] = {k: float(v) for k, v in r.items() if k not in ("model", "archive")}
    return out


def solid(path):
    out = {}
    if path:
        for r in csv.DictReader((x for x in open(path, encoding="utf-8") if x[0] != "#"), delimiter="\t"):
            out[key(r["model"])] = [float(r[k]) for k in ("minx", "miny", "minz", "maxx", "maxy", "maxz")]
    return out


def fit(box, cam):
    """(middle, aim, height, width, how far to the side it looks, fixed camera) of a model with that box; aim, height, and width are None when its camera isn't known."""
    unknown = (max(box[5], 0.02) * AIM, None, None, None, 0, False)
    if not cam:
        return unknown
    if cam["fov"] > 0:
        x, z, tx, ty, tz, fov = cam["x"], cam["z"], cam["tx"], 0, cam["tz"], cam["fov"]
    else:
        x, z, fov = 200 / 36, 87 / 36, 0.5
        tx, ty, tz = ((cam["headmin" + k] + cam["headmax" + k]) / 2 for k in "xyz")
    if x - tx < 0.01 or x < 0.05:
        return unknown
    aim = z + (tz - z) * x / (x - tx)  # where the line of sight passes over the feet
    side = ty * x / (x - tx)
    seen = 2 * math.hypot(x, side, z - aim) * math.tan(fov / math.sqrt(2) / 2)
    turned = (box[3] - box[0]) * math.sin(FACING) + (box[4] - box[1]) * math.cos(FACING)
    # A camera may look at the ground or under it (small ones), but not straight up or down (boxes that are only a placeholder).
    tall = box[5] - box[2]
    if abs(aim) > 200 or abs(side) > 200 or tall < 0.02 or (box[5] + box[2]) / 2 < -SUNK * tall:
        return unknown
    # What is nearer to the camera than the feet looks larger; halved, because the near end of a creature is rarely its tallest and widest part.
    near = FILL * max(box[3], 0) * math.cos(FACING) / math.hypot(x, side, z - aim) / 2
    return (box[5] + box[2]) / 2, aim, (box[5] - box[2]) / seen + near, turned / seen + near, side, cam["fov"] <= 0


def rounded(v):
    return None if v is None else math.copysign(round(STEP ** round(math.log(max(abs(v), 0.01), STEP)), 3), v)


def sideways(box, side):
    """((name, yards), ...): the numbers of a row that say how far off to a side things are, in steps of a fiftieth of the model's size, so that alike models share a row; none for what is less than a step."""
    step = STEP ** round(math.log(max(box[3] - box[0], box[4] - box[1], box[5] - box[2], 0.01), STEP)) / 50
    return tuple((k, float("%.3g" % (round(v / step) * step))) for k, v in (("x", (box[0] + box[3]) / 2), ("y", (box[1] + box[4]) / 2), ("side", side)) if abs(v) > step)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--display", required=True)
    ap.add_argument("--model", required=True)
    ap.add_argument("--race", required=True)
    ap.add_argument("--sql", action="append", required=True)
    ap.add_argument("--cameras")
    ap.add_argument("--solid")
    ap.add_argument("--looks")
    ap.add_argument("--out", default="addon/Journal/ModelView.lua")
    a = ap.parse_args()
    shown, _ = dbc(a.display)
    models, text = dbc(a.model)
    cams, boxes = cameras(a.cameras), solid(a.solid)
    creatures = {}
    for path in a.sql:
        found = displays(path)
        print("%s: %d creatures" % (os.path.basename(path), len(found)))
        creatures.update(found)
    if a.looks:
        creatures.update(looks(a.looks))
    groups, none, known = {}, 0, 0
    for entry, display in creatures.items():
        d = shown.get(display)
        m = d and models.get(d[1])
        cam = m and cams.get(key(text(m[2])))
        box = m and [real(v) for v in m[17:23]]
        if box and not any(box) and cam:
            # No size in the table (Swift Spectral Gryphon): the box around its vertices.
            box = [cam["box" + k] for k in ("minx", "miny", "minz", "maxx", "maxy", "maxz")]
        if not box or not any(box):
            none += 1
            continue
        box = boxes.get(key(text(m[2])), box)
        known += cam is not None
        *numbers, side, fixed = fit(box, cam)
        g = tuple(rounded(v) for v in numbers) + (fixed,)
        if not fixed and numbers[2] is not None:
            g += (round(cam["x"], 1), round(cam["z"], 1), rounded(math.hypot(max(-box[0], box[3]), max(-box[1], box[4]))))
        # About as tall as a person, or nothing to see (triggers).
        if g[1] is None and (abs(math.log(g[0] / DEFAULT_MIDDLE)) < 0.15 or g[0] < 0.02):
            continue
        groups.setdefault((g, sideways(box, side) if g[1] is not None else ()), []).append(entry)
    race_rows, race_text = dbc(a.race)
    bodies = {key(race_text(r[2])).split("\\")[-1]: r for r in race_rows.values() if race_text(r[2]).lower().startswith("character\\")}
    players = []
    for name in RACES.values():
        for sex in ("Male", "Female"):
            r = bodies.get((name + sex).lower())
            if r:
                *numbers, _, _ = fit([real(v) for v in r[17:23]], cams.get(key(race_text(r[2]))))
                players.append("\t%s = { %s }," % (name + sex, ", ".join("%.3g" % v for v in numbers if v is not None)))
    code = open(a.out, encoding="utf-8").read()
    if MARK not in code:
        raise SystemExit("%s has no line %r" % (a.out, MARK.strip()))
    data = ["-- A row: the height of the model's middle in yards; the height the client's camera looks at, and how tall and how wide the model stands as a share of what a square frame shows (nil where its camera isn't known); the creatures; true when the client looks from its fixed point, or false and where the file's own camera is, before the feet and over them, and how far the model reaches from its feet to any side. By name, each only where it isn't about 0: how far its middle is before its feet (x) and to its left (y), and how far to its left the fixed camera looks (side). One not listed has its middle at %g." % DEFAULT_MIDDLE, "M.LoadFits({"]
    for g, off in sorted(groups, key=lambda k: (tuple(-1 if v is None else v for v in k[0]), k[1])):
        data.append('\t{ %s, "%s"%s%s },' % (", ".join("nil" if v is None else "%g" % v for v in g[:4]), " ".join(map(str, sorted(groups[g, off]))), ", true" if g[4] else ", false, %g, %g, %g" % g[5:] if len(g) > 5 else "", "".join(", %s = %g" % o for o in off)))
    data += ["}, {", "\t-- The player's own character, by race and sex: the first four numbers."] + players + ["})"]
    with open(a.out, "w", encoding="utf-8", newline="\n") as f:
        f.write(code[:code.index(MARK)] + MARK + "\n".join(data) + "\n")
    print("%d creatures, %d without a size, %d with a known camera, %d rows, %d listed, %d player bodies, %d KB" % (len(creatures), none, known, len(groups), sum(map(len, groups.values())), len(players), os.path.getsize(a.out) // 1024))


if __name__ == "__main__":
    main()

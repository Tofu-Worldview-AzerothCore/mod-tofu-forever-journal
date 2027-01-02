#!/usr/bin/env python3
"""Tofu Worldview fork: checks that the Journal's model viewer shows every boss and rare. It runs the real ModelView.lua on a stand-in model and works out what the client's camera then sees.

    python tools/model_audit.py --display <CreatureDisplayInfo.dbc> --model <CreatureModelData.dbc> --cameras <model_cameras.tsv> --encounters <instance_encounters.sql> --creatures <creature_template.sql> --sql <file with creature_template_model rows> [--sql ...] [--solid tools/model_solid.tsv] [--list addon/Journal/ModelView.lua] [--bounty src/JournalTofuBountyList.h]

The inputs are the ones of build_model_fit.py (see its docstring), --encounters is the core's data/sql/base/db_world/instance_encounters.sql, and --creatures its creature_template.sql from the same folder. Needs lupa (pip install lupa).

Checked: every creature of rank 2 (rare elite), 3 (boss), or 4 (rare) in --creatures, the BOSSES and CALLED of --bounty, and the kill credits of --encounters (encounters credited by a spell are seen only by their rank). It fails on one whose model no --sql gives or the client's tables don't have, on one the list has no size for although the generator would write one, and on one less than 15% inside the frame at any of three frame shapes, by both the box around its model's vertices and the box in CreatureModelData.dbc. One that only starts off to a side is printed and passes. KNOWN below lists what can't be framed by the addon.
"""
import argparse
import math
import re
import sys

from lupa.lua54 import LuaRuntime

import build_model_fit as B

KNOWN = {
    14435: "the client's fixed camera aims at the middle of his model's header box, which lies behind the camera",
    32933: "Kologarn's left arm, a part of his body and not a boss of its own",
    33910: "Kologarn's left arm, a part of his body and not a boss of its own",
}
SHAPES = (0.8, 1.2, 1.6)  # width / height of the viewer's frame
SCREEN = 16 / 9
BY_SHAPE = 1 / (0.6 * math.sqrt(1 + SCREEN ** 2))

STAND_IN = """
UIParent = { GetWidth = function () return %f end, GetHeight = function () return 1000 end }
function UnitRace() return "Human", "Human" end
function UnitSex() return 2 end
local function noop() end
local function stub(t) return setmetatable(t, { __index = function (_, k) if k:match("^%%u") then return noop end end }) end
function CreateFrame() return stub({}) end
local width, height, scale, x, y, z, facing = 1, 1, 1, 0, 0, 0, 0
local model = stub({})
function model:GetLeft() return 0 end
function model:GetRight() return width end
function model:GetBottom() return 0 end
function model:GetTop() return height end
function model:GetEffectiveScale() return 1 end
function model:SetModelScale(s) scale = s end
function model:SetPosition(a, b, c) x, y, z = a, b, c end
function model:SetFacing(f) facing = f end
function model:GetFacing() return facing end
function wire() ModelViewLib.Wire(model) end
function show(entry, w) width, height = w * 500, 500 ModelViewLib.BeforeLoad(model) ModelViewLib.Frame(model, entry) return scale, x, y, z, facing end
""" % (SCREEN * 1000)


def ranked(path):
    """creature -> name, for every rare and boss in creature_template."""
    sql = open(path, encoding="utf-8").read()
    columns = re.findall(r"^\s*`(\w+)`", sql[sql.index("CREATE TABLE"):sql.index("PRIMARY KEY")], re.M)
    name, rank = columns.index("name"), columns.index("rank")
    found = {}
    for line in sql.splitlines():
        if line.startswith("("):
            row = re.findall(r"'(?:[^'\\]|\\.|'')*'|[^,]+", line[1:line.rindex(")")])
            if row[rank].strip() in ("2", "3", "4"):
                found[int(row[0])] = row[name].strip()[1:-1]
    return found


def sub(a, b):
    return [p - q for p, q in zip(a, b)]


def dot(a, b):
    return sum(p * q for p, q in zip(a, b))


def unit(a):
    return [v / math.sqrt(dot(a, a)) for v in a]


def seen(view, cam, box, shape):
    """(share of the box's points in the frame, how far its middle is from the frame's to the right and up, in half frames)."""
    scale, px, py, pz, facing = view
    fixed = cam["fov"] <= 0  # the client's own camera, for a model whose file has none
    # The fixed camera goes through neither factor of the screen's shape, a file's own camera through both at its copy.
    scale, pos = (scale * BY_SHAPE, (px, py, pz)) if fixed else (scale, (px / BY_SHAPE, py / BY_SHAPE, pz / BY_SHAPE))
    if fixed:
        eye, target, fov = (200 / 36, 0, 87 / 36), [(cam["headmin" + k] + cam["headmax" + k]) / 2 for k in "xyz"], 0.5
    else:
        eye, target, fov = (cam["x"], 0, cam["z"]), (cam["tx"], 0, cam["tz"]), cam["fov"]
    ahead = unit(sub(target, eye))
    right = unit((-ahead[1], ahead[0], 0))
    if right[1] < 0:
        right = [-v for v in right]
    up = (ahead[1] * right[2] - ahead[2] * right[1], ahead[2] * right[0] - ahead[0] * right[2], ahead[0] * right[1] - ahead[1] * right[0])
    if up[2] < 0:
        up = [-v for v in up]
    turn = (facing + math.pi) % (2 * math.pi) - math.pi
    tilt = round((facing - turn) / (2 * math.pi)) * 0.01
    half = math.tan(fov / math.sqrt(1 + shape ** 2) / 2)
    points, inside, total = [], 0, 0
    steps = [i / 4 for i in range(5)]
    for i in steps:
        for j in steps:
            for k in steps:
                x, y, z = (scale * (box[n] + (box[n + 3] - box[n]) * t) for n, t in enumerate((i, j, k)))
                x, y = x * math.cos(turn) - y * math.sin(turn), x * math.sin(turn) + y * math.cos(turn)
                x, z = x * math.cos(tilt) + z * math.sin(tilt), z * math.cos(tilt) - x * math.sin(tilt)
                d = sub((x + pos[0], y + pos[1], z + pos[2]), eye)
                depth = dot(d, ahead)
                total += 1
                if depth < 0.05:
                    continue
                u, v = dot(d, right) / depth / (half * shape), dot(d, up) / depth / half
                points.append((u, v))
                inside += abs(u) <= 1 and abs(v) <= 1
    if not points:
        return 0, 9, 9
    return inside / total, (min(p[0] for p in points) + max(p[0] for p in points)) / 2, (min(p[1] for p in points) + max(p[1] for p in points)) / 2


def main():
    ap = argparse.ArgumentParser()
    for name in ("--display", "--model", "--cameras", "--encounters", "--creatures"):
        ap.add_argument(name, required=True)
    ap.add_argument("--sql", action="append", required=True)
    ap.add_argument("--solid")
    ap.add_argument("--list", default="addon/Journal/ModelView.lua")
    ap.add_argument("--bounty", default="src/JournalTofuBountyList.h")
    a = ap.parse_args()
    shown, _ = B.dbc(a.display)
    models, text = B.dbc(a.model)
    cams, solid = B.cameras(a.cameras), B.solid(a.solid)
    creatures = {}
    for path in a.sql:
        B.displays(path, creatures)
    bosses = ranked(a.creatures)
    bounty = open(a.bounty, encoding="utf-8").read()
    for block in re.findall(r"\b(?:BOSSES|CALLED)\[\]\s*=\s*\{(.*?)\n\s*\};", bounty, re.S):
        for m in re.finditer(r"^\s*\{ (\d+), .*// (.*)$", block, re.M):
            bosses[int(m[1])] = m[2]
    for m in re.finditer(r"\(\d+,\s*0,\s*(\d+),", open(a.encounters, encoding="utf-8").read()):
        bosses.setdefault(int(m[1]), "dungeon or raid boss")
    code = open(a.list, encoding="utf-8").read()
    listed = {int(i) for row in re.finditer(r'^\t\{ [^"\n]*"([\d ]+)".*\},$', code, re.M) for i in row[1].split()}
    lua = LuaRuntime(unpack_returned_tuples=True)
    lua.execute(STAND_IN)
    lua.execute(code)
    lua.globals().wire()
    show = lua.globals().show
    failed, aside, unknown, checked = [], [], 0, 0
    for entry, name in sorted(bosses.items()):
        display = creatures.get(entry)
        if display is None:
            failed.append((entry, name, "no --sql file has its model"))
            continue
        d = shown.get(display)
        m = d and models.get(d[1])
        if not m:
            failed.append((entry, name, "the client's tables don't have its display %d" % display))
            continue
        cam = cams.get(B.key(text(m[2])))
        if not cam or (cam["fov"] > 0 and (cam["x"], cam["z"]) == (cam["tx"], cam["tz"])):
            unknown += 1
            continue
        checked += 1
        tall = [B.real(v) for v in m[17:23]]
        vertices = [cam["box" + k] for k in ("minx", "miny", "minz", "maxx", "maxy", "maxz")]
        if not any(tall):
            tall = vertices
        own = solid.get(B.key(text(m[2])))
        tall, vertices = own or tall, own or vertices
        if entry not in listed and B.fit(tall, cam)[1] is not None:
            failed.append((entry, name, "not in the list: make it again with build_model_fit.py"))
            continue
        worst, off = [], []
        for box in (vertices, tall):
            looks = [seen(show(entry, shape), cam, box, shape) for shape in SHAPES]
            worst.append(min(v for v, _, _ in looks))
            off.append(max(max(abs(x), abs(y)) for _, x, y in looks))
        if max(worst) < 0.15:
            failed.append((entry, name, "out of the frame"))
        elif min(off) > 0.35:
            aside.append((entry, name))
    for entry, name in aside:
        print("off to a side: %d %s" % (entry, name))
    for entry, name, why in failed:
        print("%s: %d %s: %s" % ("known" if entry in KNOWN else "FAIL", entry, name, KNOWN.get(entry, why)))
    bad = sum(entry not in KNOWN for entry, _, _ in failed)
    print("%d bosses and rares, %d checked, %d without a camera to check by, %d off to a side, %d failed" % (len(bosses), checked, unknown, len(aside), bad))
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""Tofu Worldview fork: every instance, and the 15 places of the world that lead to some of them, as 3D models for the Map tab: 3.3.5a model files made from the server's own floors.

    python3 tools/build_map_model.py --data <server Data folder> --sql <the core's data/sql/base/db_world> --out <wow-tofuworld-internal>/client-patches/assets/map-models [--maps 389,230] [--apart 230,10001]

It reads what build_instance_maps.py reads, with that file's own functions, and needs what it needs, and for the places outside (OUTSIDE) also dbc/AreaTrigger.dbc and their tiles of maps 0, 1, and 530 (build_instance_maps.py names a missing one).

Writes
    <out>/Map<id>.m2, Map<id>00.skin, Map<id>.blp   the model, its triangles, and its picture; client-patches ships them as Interface\\TofuMaps\\...
    <out>/Map<id>a.m2, Map<id>a00.skin              for the maps of --apart: the same with every level lifted off the one below
    src/JournalTofuOutside.h                        the places outside for the server: number, map of the world, boxes, and the instances whose doors are there
    addon/Journal/InstanceModelData.lua             where a place of the world is in each model, where its bosses, rares, and ways in are, and the view it starts from; with --maps only the rows of those. Also Journal.INSTANCE_OUTSIDE: which place outside belongs to an instance

Parts of an instance that lie far from each other (only a teleporter joins them) are moved together: an empty stretch of more than GAP yards along an axis shrinks to GAP. How far a place moves depends on that axis alone, so any place of the world can be moved the same way (cuts in the Lua file).

The model: every level is a grid of cells with the floor's height, a low wall around it, and a picture painted from above (height, slope, tiles, a shadow along the walls). The light is painted in, so the client draws it as it is. The model's middle is MIDDLE yards over its origin and it fits in a ball of 1 yard. Its camera is CAMERA yards away with the angle that ModelView.lua reckons with (2 * HALF_ANGLE), so that file needs no numbers of its own for it.

Limits: a model holds 65,535 corners, and a part of it 65,535 / 3 triangles; the grid gets coarser until both fit.
"""
import argparse
import collections
import math
import multiprocessing
import os
import re
import runpy
import struct
import sys

import cv2
import numpy as np
from scipy.spatial import cKDTree

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ap = argparse.ArgumentParser()
ap.add_argument('--data', required=True)
ap.add_argument('--sql', required=True)
ap.add_argument('--maps', default='')
ap.add_argument('--apart', default='230,10001')
ap.add_argument('--out', required=True)
ARGS = ap.parse_args()
sys.argv = ['x', '--data', ARGS.data, '--sql', ARGS.sql, '--data-only']
B = runpy.run_path(os.path.join(HERE, 'tools', 'build_instance_maps.py'), run_name='lib')

HALF_ANGLE, SEEN = 0.4, 2.8  # as in ModelView.lua
SQUARE = math.tan(HALF_ANGLE / math.sqrt(2))
CAMERA = 3.8
MIDDLE = 2 * CAMERA * SQUARE / SEEN
WALL, FOOT, THICK = 6.0, 3.0, 1.8  # yards: a wall over the floor, under it, and how thick
LUA = os.path.join(HERE, 'addon', 'Journal', 'InstanceModelData.lua')
SIZE = 1024  # the picture
SHADES, STRIP = 16, 64  # the walls' part of the picture: columns by how much light they get, from top to foot
WHOLE = {533}  # keeps every level of some size: the usual choice drops corridors of Naxxramas, and keeps lava under other caves out
MIDDLES = {(616, 0): (754.3, 1301.7, 266.2), (650, 0): (746.7, 618.5, 411.6), (650, 1): (746.7, 618.5, 411.6), (650, 2): (746.7, 618.5, 411.6)}  # bosses that wait off the floor they are fought on: its middle
GAP = 40  # yards
FAR = 300  # yards without a spawn: what lies past it is worked out by itself, which keeps the grids small
LIFT = 0.2  # yards of the model: a level over the one below, floors apart
LIFTS = {10001: 0.09}  # where so many levels would leave the frame
SHAPE, TILT = 1002 / 668, 0.85  # the frame that the start view is made for, and its tilt
EDGE = 0.06  # of the frame's height, left free around the map at the start
LIGHT = np.array([-0.45, 0.35, 0.82]) / np.linalg.norm([-0.45, 0.35, 0.82])

# Places outside: id -> name, world map, its boxes (as PARTS in build_instance_maps.py), and where players come in from the zones. The boxes leave out the ground over caves and around buildings. The ways were found by walking the navigation mesh from each door to the open world; into the Sunken Temple and Coilfang Reservoir one swims, and in Blackfathom Deeps the last steps lead into the water.
OUTSIDE = {
    10001: ('Blackrock Mountain', 0, [(-7710, -7345, -1400, -1000, 205, 330), (-7960, -7700, -1170, -1060, 180, 235), (-7720, -7165, -1240, -870, 100, 215)], [('Searing Gorge', -7350, -1090, 277), ('Burning Steppes', -7945, -1133, 180)]),
    10002: ('Wailing Caverns', 1, [(-860, -500, -2420, -1950, -60, 72), (-835, -785, -2065, -2015, 92, 112)], [('The Barrens', -747, -2058, 71)]),
    10003: ('Blackfathom Deeps', 1, [(4060, 4440, 640, 1010, -60, -2.5)], [('Ashenvale', 4118, 880, -8)]),
    10004: ('Uldaman', 0, [(-6310, -6045, -3245, -2850, 170, 275)], [('Badlands', -6096, -3236, 263)]),
    10005: ('Gnomeregan', 0, [(-5130, -4800, 620, 1000, 180, 291), (-5220, -5130, 610, 1000, 180, 291), (-5200, -5150, 565, 725, 291, 403)], [('Dun Morogh', -5178, 576, 401)]),
    10006: ('Sunken Temple', 0, [(-10540, -10130, -4110, -3720, -200, -2), (-10520, -10370, -3905, -3760, 21, 60)], [('Swamp of Sorrows', -10458, -3831, 55)]),
    10007: ('Scarlet Monastery', 0, [(2825, 2945, -875, -705, 157.5, 180), (2885, 3000, -785, -690, 140, 158)], [('Tirisfal Glades', 2861, -735, 158)]),
    10008: ('The Deadmines', 0, [(-11360, -11070, 1440, 1700, 0, 38)], [('Westfall', -11101, 1494, 38)]),
    10009: ('Dire Maul', 1, [(-4330, -3480, 690, 1345, 118, 200), (-4110, -3960, 60, 200, 0, 45), (-4140, -4065, 55, 130, 70, 80)], [('Feralas', -4315, 1328, 159), ('Feralas', -4058, 102, 45)]),
    10010: ('Maraudon', 1, [(-1600, -1120, 2560, 3070, 40, 101), (-1500, -1395, 2900, 3060, 95, 140)], [('Desolace', -1421, 2908, 137)]),
    10011: ('Caverns of Time', 1, [(-8900, -8150, -4560, -3930, -260, -185), (-8230, -8080, -4240, -4100, -190, -140), (-8540, -8070, -4725, -4560, -215, -95), (-8200, -8060, -4930, -4720, -115, 38)], [('Tanaris', -8171, -4801, 37)]),
    10012: ('Hellfire Citadel', 530, [(-310, 3115, 125, -55, 80), (-365, -265, 3020, 3135, -140, -85)], [('Hellfire Peninsula', -217, 3032, -4), ('Hellfire Peninsula', -396, 3024, -16), ('Hellfire Peninsula', -431, 3085, 23), ('The ditch around the citadel', -352, 3135, -100)]),
    10013: ('Coilfang Reservoir', 530, [(590, 950, 6620, 7100, -140, -58)], [('Zangarmarsh, through the pipe under the water', 690, 6866, -72)]),
    10014: ('Auchindoun', 530, [(-3360, 4943, 330, -125, -20)], [('Terokkar Forest', -3591, 4707, -23), ('Terokkar Forest', -3131, 4706, -23), ('Terokkar Forest', -3127, 5176, -23)]),
    10015: ('Karazhan', 0, [(-11200, -10965, -2110, -1850, 25, 130)], [('Deadwind Pass', -10965, -2024, 45)]),
}
KEPT = {10002: [(-797, -2037, 97)], 10009: [(-4103, 107, 76)]}  # quest givers on a level of their own, which would be left out as one that leads nowhere
ALSO = {469: 10001}  # instances without a door of their own in the world
HEADER = os.path.join(HERE, 'src', 'JournalTofuOutside.h')  # the same boxes for the server, which lists who stands there (JournalTofuInstancePlaces.cpp)
# What a door is called where an instance has more than one, by its trigger in areatrigger_teleport.
WINGS = {'Graveyard': 'Graveyard', 'Cathedral': 'Cathedral', 'Armory': 'Armory', 'Library': 'Library', 'East Wing [West]': 'East Wing, west door', 'East Wing [South]': 'East Wing, south door', 'East Wing [East]': 'East Wing, east door', 'West Wing [South]': 'West Wing, south door', 'West Wing [North]': 'West Wing, north door', 'North Wing': 'North Wing', 'Foulspore': 'Foulspore Cavern, the orange crystals', 'Wicked Grotto': 'The Wicked Grotto, the purple crystals', 'Train Depot': 'Train Depot', 'Karazhan, Main': 'Main door', 'Karazhan, Service': 'Side door', 'Molten Core': 'The window'}
CALLED = {}  # the names of creatures
DOORS = collections.defaultdict(list)  # place -> [(instance's map, x, y, z, what the door is called)]


def outside():
    """Makes maps of the places outside: their floors, spawns, and doors."""
    e, _ = B['dbc']('AreaTrigger.dbc')
    at = {int(r[0]): (int(r[1]),) + tuple(map(B['real'], r[2:5])) for r in e}
    rows = re.findall(r"\((\d+),(?:'((?:[^'\\]|\\.)*)'|NULL),(\d+),", open(B['BASE'] + 'areatrigger_teleport.sql').read())
    CALLED.update({int(q['entry']): q['name'] for q in B['sql_rows']('creature_template.sql')})
    leads = {e[0] for e in B['ENC'].values()}
    out = B['trig']()
    for i, (name, world, boxes, ways) in OUTSIDE.items():
        B['PARTS'][i] = world, boxes
        lost = [t for t in B['tiles_of'](boxes) if not os.path.exists(B['R'] + 'mmaps/%03d%s.mmtile' % (world, t))]
        if lost:
            sys.exit('%s: no tiles %s of map %d' % (name, ', '.join(lost), world))
        inside = lambda x, y, z, far=25: B['within']([(q[0], q[1], q[2] + far) + (q[-2] - 9, q[-1] + 9) if len(q) == 5 else (q[0] - far, q[1] + far, q[2] - far, q[3] + far, q[-2] - 9, q[-1] + 9) for q in boxes], x, y, z)
        for t, label, m in rows:
            a, m = at.get(int(t)), int(m)
            if a and a[0] == world and m in leads and inside(*a[1:]) and not any(o[0] == m and math.dist(o[1:4], a[1:]) < 15 for o in DOORS[i]):
                DOORS[i].append((m,) + a[1:] + (next((v for k, v in WINGS.items() if k in label), None),))
        # the doors' landings and the ways are kept, whatever stands there
        B['TR'][i] = [e for e in out[world] if inside(*e[1:4], 0)] + [w + (0,) for w in ways]
        # every floor of the place counts as lived in, so that none is left out
        B['S'][i] = [(e,) + p[1:] for e, l in B['SPAWN'].items() for p in l if p[0] == world and inside(*p[1:], 0)] + [(0,) + tuple(map(float, p)) for p in B['polys'](i)[0][:, :3].mean(1)[::40]]


def heights(d, l, step):
    """The floor of one level in cells of step yards: x0, y0, height or NaN."""
    k = round(step / B['G'])
    q = d['lv'] == l
    c, z = d['c'][q], d['z'][q]
    i, j = (c % d['w']) // k, (c // d['w']) // k
    i0, j0 = i.min(), j.min()
    s, n = np.zeros((j.max() - j0 + 1, i.max() - i0 + 1)), np.zeros((j.max() - j0 + 1, i.max() - i0 + 1))
    np.add.at(s, (j - j0, i - i0), z)
    np.add.at(n, (j - j0, i - i0), 1)
    z = np.where(n >= k * k * 0.35, s / np.maximum(n, 1), np.nan)
    # a hole of a few cells is a pillar or a rock: too small to be more than a stump, so the floor goes on over it
    _, part, stats, _ = cv2.connectedComponentsWithStats(np.pad(np.isnan(z), 1, constant_values=True).astype(np.uint8), connectivity=4)
    small = np.isin(part, np.nonzero(stats[:, cv2.CC_STAT_AREA] < 6)[0])[1:-1, 1:-1]
    return d['x0'] + i0 * step, d['y0'] + j0 * step, np.where(small, spread(z), z)


def spread(z):
    """The floor's height, going on past its edge."""
    while np.isnan(z).any():
        p = np.pad(z, 1, constant_values=np.nan)
        near = np.stack([p[1:-1, :-2], p[1:-1, 2:], p[:-2, 1:-1], p[2:, 1:-1]])
        n = (~np.isnan(near)).sum(0)
        z = np.where(np.isnan(z) & (n > 0), np.nansum(near, 0) / np.maximum(n, 1), z)
    return z


def corners(z):
    """The heights at the corners of the cells, NaN away from the floor, and how many of the four cells around each have floor."""
    p = np.pad(z, 1, constant_values=np.nan)
    four = np.stack([p[:-1, :-1], p[:-1, 1:], p[1:, :-1], p[1:, 1:]])
    n = (~np.isnan(four)).sum(0)
    return np.where(n > 0, np.nansum(four, 0) / np.maximum(n, 1), np.nan), n


def shape(x0, y0, z, step):
    """Corner places (smoothed along the edge), and the edge as pairs of corners with the floor on their left."""
    h, w = z.shape
    top, _ = corners(z)
    gx, gy = np.meshgrid(x0 + np.arange(w + 1) * step, y0 + np.arange(h + 1) * step)
    at = np.stack([gx, gy, top], 2).reshape(-1, 3)
    ok = np.pad(~np.isnan(z), 1)
    key = lambda j, i: j * (w + 1) + i
    rim = []
    for j, i in zip(*np.nonzero(~np.isnan(z))):
        a, b, c, e = key(j, i), key(j, i + 1), key(j + 1, i + 1), key(j + 1, i)
        for p, q, dj, di in ((a, b, -1, 0), (b, c, 0, 1), (c, e, 1, 0), (e, a, 0, -1)):
            if not ok[j + 1 + dj, i + 1 + di]:
                rim.append((p, q))
    rim = np.array(rim)
    for _ in range(5):
        s, n = np.zeros((len(at), 2)), np.zeros(len(at))
        for a, b in ((0, 1), (1, 0)):
            np.add.at(s, rim[:, a], at[rim[:, b], :2])
            np.add.at(n, rim[:, a], 1)
        m = n > 0
        at[m, :2] = at[m, :2] / 2 + s[m] / n[m, None] / 2
    return at, rim


def tiles(z, at, rim):
    """The floor's triangles: a pair for each cell, or one pair for 8 x 8, 4 x 4, or 2 x 2 of them where the floor is even, which leaves more for the rest."""
    h, w = z.shape
    top = at[:, 2].reshape(h + 1, w + 1)
    edge = np.zeros((h + 1) * (w + 1), bool)
    edge[rim.ravel()] = True
    edge = edge.reshape(h + 1, w + 1)
    free = ~np.isnan(z)
    out = []
    for n in (8, 4, 2, 1):
        for j in range(0, h - n + 1, n):
            for i in range(0, w - n + 1, n):
                if not free[j, i] or not free[j : j + n, i : i + n].all():
                    continue
                if n > 1:
                    if edge[j : j + n + 1, i : i + n + 1].any():
                        continue
                    q = top[j : j + n + 1, i : i + n + 1]
                    u = np.linspace(0, 1, n + 1)
                    even = np.outer(1 - u, (1 - u) * q[0, 0] + u * q[0, -1]) + np.outer(u, (1 - u) * q[-1, 0] + u * q[-1, -1])
                    if abs(q - even).max() > 0.5:
                        continue
                free[j : j + n, i : i + n] = False
                a, b = j * (w + 1) + i, (j + n) * (w + 1) + i
                out += [(a, a + n, b + n), (a, b + n, b)]
    return np.array(out)


def paint(x0, y0, z, step, k, low, span):
    """A level from above, k pixels a yard: rows along y, columns along x."""
    ok = ~np.isnan(z)
    h, w = z.shape
    size = (max(1, round(w * step * k)), max(1, round(h * step * k)))
    fill = spread(z)  # so that nothing dark bleeds in at the edge
    H = cv2.GaussianBlur(cv2.resize(fill.astype(np.float32), size, interpolation=cv2.INTER_CUBIC), (0, 0), step * k * 0.5)
    M = cv2.resize(ok.astype(np.float32), size, interpolation=cv2.INTER_LINEAR)
    gy, gx = np.gradient(H, 1 / k)
    lit = (-gx * LIGHT[0] - gy * LIGHT[1] + LIGHT[2]) / np.sqrt(gx * gx + gy * gy + 1) / LIGHT[2]
    t = np.clip((H - low) / span, 0, 1)[..., None]
    c = np.array([168, 140, 97]) + t * np.array([66, 69, 59])
    away = cv2.distanceTransform((M > 0.5).astype(np.uint8), cv2.DIST_L2, 5) / k
    shadow = 0.62 + 0.38 * np.clip(away / 5, 0, 1) ** 0.7
    yy, xx = np.mgrid[0:size[1], 0:size[0]] / k
    row = np.floor(yy / 7)
    fx, fy = xx / 7 + row % 2 / 2, yy / 7
    seam = np.maximum(abs(fx % 1 - 0.5), abs(fy % 1 - 0.5))
    stone = np.random.default_rng(7).random((512, 512))[row.astype(int) % 512, np.floor(fx).astype(int) % 512]
    c = c * (0.94 + 0.1 * stone[..., None]) * (1 - 0.15 * np.clip((seam - 0.44) / 0.05, 0, 1)[..., None])
    return np.clip(c * np.clip(0.35 + 0.65 * lit, 0.4, 1.15)[..., None] * shadow[..., None], 0, 255)


def pack(sizes):
    """Places of the levels' pictures, in rows from the tallest: [(x, y)] in yards, and the square's side."""
    gap = 6
    best = None
    for wide in sorted({s[0] + gap for s in sizes} | {sum(s[0] + gap for s in sizes)} | {max(s[0] for s in sizes) * f + gap for f in (1.25, 1.5, 2)}):
        if wide < max(s[0] for s in sizes) + gap:
            continue
        x = y = row = 0
        out = [None] * len(sizes)
        for i in sorted(range(len(sizes)), key=lambda i: -sizes[i][1]):
            if x + sizes[i][0] + gap > wide:
                x, y, row = 0, y + row, 0
            out[i] = (x + gap / 2, y + gap / 2)
            x += sizes[i][0] + gap
            row = max(row, sizes[i][1] + gap)
        side = max(wide, (y + row) * SIZE / (SIZE - STRIP))
        if best is None or side < best[1]:
            best = out, side
    return best


def landed(d, p):
    """A place on its floor; one in the air comes down to the floor under it."""
    for down in (0, 60, 120, 180):
        if B['find'](d, p[0], p[1], p[2] - down):
            return p[0], p[1], p[2] - down
    return None


def parts(m, pts):
    """The instance's levels, worked out for each group of spawns by itself: [(d, levels)]."""
    spawns, ways = B['S'][m], B['TR'].get(m, [])
    kept = spawns
    spawns = spawns + [(0,) + tuple(p) for p in pts if min([math.dist(p[:2], s[1:3]) for s in spawns] or [99]) > 50]  # a boss that is called in a place without a spawn
    at = np.array([s[1:3] for s in spawns] + [w[1:3] for w in ways])
    groups = [np.arange(len(at))]
    done = False
    while not done:
        done, out = True, []
        for g in groups:
            for axis in (0, 1):
                o = g[np.argsort(at[g, axis])]
                cut = np.nonzero(np.diff(at[o, axis]) > FAR)[0]
                if len(cut):
                    out += np.split(o, cut + 1)
                    done = False
                    break
            else:
                out.append(g)
        groups = out
    found = []
    for g in groups:
        lo, hi = at[g].min(0) - 60, at[g].max(0) + 60
        mine = [p for p in pts if (lo <= p[:2]).all() and (p[:2] <= hi).all()]
        ent = [ways[i - len(spawns)] for i in g if i >= len(spawns)]
        own = [spawns[i] for i in g if i < len(spawns)]
        if not own or not (mine or ent):
            continue
        B['S'][m], B['TR'][m] = own, ent
        try:
            d = B['levels'](m)
            size = np.bincount(d['lv'][d['lv'] >= 0])
            keep = np.nonzero(size > 0.015 * size.sum())[0].tolist() if m in WHOLE else []
            d = B['prune'](d, [q for q in (landed(d, p) for p in mine) if q], {'keep_levels': keep})
        except ValueError as e:  # no floor at all
            print('map %d: no floor around %.0f, %.0f (%s)' % (m, *at[g].mean(0), e))
            continue
        if d['lv'].max() >= 0:
            found.append(d)
    B['S'][m], B['TR'][m] = kept, ways
    return found


def closed(low, high):
    """Along one axis, from the levels' ends: [(from here on, how far it moves)]."""
    out, moved = [], 0
    order = np.argsort(low)
    end = high[order[0]]
    for i in order[1:]:
        if low[i] - end > GAP * 1.5:
            moved -= low[i] - end - GAP
            out.append(((low[i] + end) / 2, moved))
        end = max(end, high[i])
    return out


def move(p, cuts):
    """Places of the world with the empty stretches taken out."""
    p = np.array(p, float)
    for axis in range(3):
        v = p[..., axis].copy()
        for at, by in cuts[axis]:
            p[..., axis] = np.where(v > at, v + by, p[..., axis])
    return p


def stacked(ds):
    """How many levels lie under each one, in the order of the levels."""
    out = []
    for d in ds:
        n = d['lv'].max() + 1
        cells = [set((d['c'][q] % d['w'] // 8 * 100000 + d['c'][q] // d['w'] // 8).tolist()) for q in (d['lv'] == l for l in range(n))]
        high = [np.median(d['z'][d['lv'] == l]) for l in range(n)]
        up = [0] * n
        for l in np.argsort(high):
            for k in np.argsort(high):
                if k == l:
                    break
                if len(cells[k] & cells[l]) > 3:
                    up[l] = max(up[l], up[k] + 1)
        out += up
    return out


def start(W, ways):
    """The facing and zoom that show the whole map as large as it goes, a way in at the front: the steps of ModelView.lua's Place."""
    tall = math.tan(HALF_ANGLE / math.sqrt(1 + SHAPE**2)) / SQUARE
    ball = 1 / (CAMERA * SQUARE)
    fit = 0.92 * min(tall / ball, SHAPE * tall / ball)
    f = 0.5 / math.tan(HALF_ANGLE / math.sqrt(1 + SHAPE**2))
    P = W[:: max(1, len(W) // 6000)]
    c, s = math.cos(TILT), math.sin(TILT)

    def seen(face, zoom, P):
        k = fit * zoom
        a, b = math.cos(face), math.sin(face)
        x, y, z = k * (P[:, 0] * a - P[:, 1] * b), k * (P[:, 0] * b + P[:, 1] * a), k * P[:, 2]
        x, z = x * c + z * s, z * c - x * s
        away = CAMERA - x
        return away.min() > 0.4 and max((abs(y) * f / away).max() - SHAPE / 2, (abs(z) * f / away).max() - 0.5) < -EDGE

    best = (0, 0, 0)
    for turn in range(0, 360, 5):
        face = math.radians(turn)
        lo, hi = 0.5, 4.0
        for _ in range(12):
            mid = (lo + hi) / 2
            lo, hi = (mid, hi) if seen(face, mid, P) else (lo, mid)
        front = float(np.mean([w[0] * math.cos(face) - w[1] * math.sin(face) for w in ways])) if len(ways) else 0
        # nearly as large and with the way in at the front beats a little larger
        best = max(best, (lo * (1 + 0.08 * front), face, lo))
    return best[1], best[2]


def build(ds, step):
    levels = [heights(d, l, step) for d in ds for l in range(d['lv'].max() + 1)]
    box = np.array([(x0, y0, np.nanmin(z), x0 + z.shape[1] * step, y0 + z.shape[0] * step, np.nanmax(z)) for x0, y0, z in levels])
    cuts = [closed(box[:, a], box[:, a + 3]) for a in range(3)]
    low, high = move(box[:, :3], cuts)[:, 2].min(), move(box[:, 3:], cuts)[:, 2].max()
    span = max(12, high - low)
    where, side = pack([(z.shape[1] * step, z.shape[0] * step) for *_, z in levels])
    k = SIZE / side
    picture = np.zeros((SIZE, SIZE, 3), np.float32) + (120, 98, 66)
    fall = np.linspace(1, 0.45, STRIP)[:, None, None]
    shades = np.repeat(np.linspace(0.55, 1.15, SHADES), SIZE // SHADES)[None, :, None]
    picture[SIZE - STRIP:] = np.array([112, 82, 50]) * fall * shades
    V, N, T, F, which = [], [], [], [], []

    def add(points, normal, uv, faces):
        base = sum(map(len, V))
        V.append(points)
        which.append(np.full(len(points), level))
        N.append(normal)
        T.append(uv)
        F.append(np.asarray(faces) + base)

    for level, ((x0, y0, z), (px, py)) in enumerate(zip(levels, where)):
        im = paint(x0, y0, z + (move(box[level, :3], cuts) - box[level, :3])[2], step, k, low, span)
        r, c = round(py * k), round(px * k)
        im = cv2.copyMakeBorder(im.astype(np.float32), 2, 2, 2, 2, cv2.BORDER_REPLICATE)[:SIZE - STRIP - r + 2, :SIZE - c + 2]
        r, c = max(0, r - 2), max(0, c - 2)
        picture[r:r + im.shape[0], c:c + im.shape[1]] = im[:SIZE - STRIP - r, :SIZE - c]
        at, rim = shape(x0, y0, z, step)
        h, w = z.shape
        quads = tiles(z, at, rim)
        used = np.unique(np.concatenate([quads.ravel(), rim.ravel()]))
        new = np.full(len(at), -1)
        new[used] = np.arange(len(used))
        p = at[used]
        add(p, np.tile([0, 0, 1.0], (len(p), 1)), np.stack([(p[:, 0] - x0 + px) / side, (p[:, 1] - y0 + py) / side], 1), new[quads])
        # the wall: out from the edge at each corner
        dx, dy = (at[rim[:, 1]] - at[rim[:, 0]])[:, :2].T
        ln = np.hypot(dx, dy) + 1e-9
        out = np.zeros((len(at), 2))
        for e in (0, 1):
            np.add.at(out, rim[:, e], np.stack([dy / ln, -dx / ln], 1))
        out /= np.hypot(*out.T)[:, None] + 1e-9
        cr = np.unique(rim)
        idx = np.full(len(at), -1)
        idx[cr] = np.arange(len(cr))
        q, o = at[cr], np.column_stack([out[cr], np.zeros(len(cr))])
        up = np.array([0, 0, 1.0])
        e = idx[rim]

        def ring(near, far, normal, light, v0, v1):
            u = (np.clip(light, 0, 1) * (SHADES - 1) + 0.5) / SHADES
            f = lambda v: np.stack([u, np.full(len(u), (SIZE - STRIP + 1 + v * (STRIP - 3)) / SIZE)], 1)
            m = len(near)
            faces = np.concatenate([np.stack([e[:, 0], e[:, 1], e[:, 1] + m], 1), np.stack([e[:, 0], e[:, 1] + m, e[:, 0] + m], 1)])
            add(np.concatenate([near, far]), np.concatenate([normal, normal]), np.concatenate([f(v0), f(v1)]), faces)

        side_light = o @ LIGHT * 0.5 + 0.35
        inner, outer = q + up * WALL, q + o * THICK + up * WALL
        ring(inner, q, -o, 0.7 - side_light, 0.15, 0.7)
        ring(outer, inner, np.tile(up, (len(q), 1)), np.ones(len(q)), 0, 0)
        ring(outer, outer - up * (WALL + FOOT), o, side_light, 0.1, 1)
    V, which = np.concatenate(V), np.concatenate(which)
    V += (move(box[:, :3], cuts) - box[:, :3])[which]
    return V, np.concatenate(N), np.concatenate(T), np.concatenate(F), picture, which, cuts


def blp(rgb):
    """DXT1 with every smaller copy, so the picture stays calm from afar."""
    data, w, at = [], SIZE, 1172
    offs, lens = [0] * 16, [0] * 16
    for i in range(11):
        im = cv2.resize(rgb, (max(4, w), max(4, w)), interpolation=cv2.INTER_AREA)
        part = B['dxt1'](im)[1172:]
        offs[i], lens[i] = at, len(part)
        data.append(part)
        at += len(part)
        w //= 2
    return struct.pack('<4sI4B2I', b'BLP2', 1, 2, 0, 0, 1, SIZE, SIZE) + struct.pack('<16I', *offs) + struct.pack('<16I', *lens) + bytes(1024) + b''.join(data)


def m2(name, V, N, T):
    """A model with one bone that never moves, one empty animation, and its own camera."""
    out = bytearray(304)
    struct.pack_into('<4sI', out, 0, b'MD20', 264)

    def put(field, n, data):
        out.extend(bytes(-len(out) % 16))
        if n:
            struct.pack_into('<2I', out, field, n, len(out))
        at = len(out)
        out.extend(data)
        return at

    still = struct.pack('<2h4I', 0, -1, 0, 0, 0, 0)  # a track with nothing in it

    def track(values):  # one value, for the one animation
        times = put(0, 0, struct.pack('<I', 0))
        value = put(0, 0, values)
        t = put(0, 0, struct.pack('<2I', 1, times))
        v = put(0, 0, struct.pack('<2I', 1, value))
        return struct.pack('<2h4I', 0, -1, 1, t, 1, v)

    lo, hi = V.min(0), V.max(0)
    ball = float(np.linalg.norm(np.maximum(abs(lo), abs(hi))))
    box = struct.pack('<7f', *lo, *hi, ball)
    label = name.encode() + b'\0'
    put(8, len(label), label)
    put(28, 1, struct.pack('<2HIfIhH3I', 0, 0, 3333, 0.0, 32, 32767, 0, 0, 0, 150) + box + struct.pack('<hH', -1, 0))
    put(36, 1, struct.pack('<h', 0))
    put(44, 1, struct.pack('<iIhHI', -1, 0, -1, 0, 0) + still * 3 + struct.pack('<3f', 0, 0, 0))
    put(52, 1, struct.pack('<h', -1))
    v = np.zeros(len(V), np.dtype([('p', '<3f4'), ('w', '4u1'), ('b', '4u1'), ('n', '<3f4'), ('t', '<2f4'), ('u', '<2f4')]))
    v['p'], v['n'], v['t'] = V, N, T
    v['w'][:, 0] = 255
    put(60, len(V), v.tobytes())
    struct.pack_into('<I', out, 68, 1)
    path = ('Interface\\TofuMaps\\%s.blp' % name).encode() + b'\0'
    at = put(0, 0, path)
    put(80, 1, struct.pack('<4I', 0, 0, len(path), at))
    full = track(struct.pack('<h', 32767))
    put(88, 1, full)
    put(112, 1, struct.pack('<2H', 1 | 2 | 4, 0))  # no light, no fog, seen from both sides
    put(120, 1, struct.pack('<h', 0))
    put(128, 1, struct.pack('<h', 0))
    put(136, 1, struct.pack('<h', 0))
    put(144, 1, struct.pack('<h', 0))
    put(152, 1, struct.pack('<h', -1))
    out[160:188] = box
    out[188:216] = box
    # A track each, never one used twice: the client moves every track's pointers into place where it finds them, so shared ones would be moved twice and lead anywhere, which crashes it.
    place = track(bytes(36))
    target = track(bytes(36))
    roll = track(bytes(12))
    put(272, 1, struct.pack('<I3f', 1, 2 * HALF_ANGLE, 60, 0.1) + place + struct.pack('<3f', CAMERA, 0, MIDDLE) + target + struct.pack('<3f', 0, 0, MIDDLE) + roll)
    put(280, 2, struct.pack('<2h', -1, 0))  # looked up by kind: 0 a face, 1 the whole body
    return bytes(out)


def skin(V, F):
    """The triangles, in parts of at most 21,845."""
    out = bytearray(48)
    parts, flat = [], F.reshape(-1)
    for s in range(0, len(flat), 65535):
        idx = flat[s:s + 65535]
        a, b = int(idx.min()), int(idx.max())
        p = V[a:b + 1]
        mid = (p.min(0) + p.max(0)) / 2
        parts.append((struct.pack('<10H', 0, 0, a, b - a + 1, s, len(idx), 1, 0, 1, 0) + struct.pack('<7f', *mid, *mid, float(np.linalg.norm(p - mid, axis=1).max()))))
    tables = [(len(V), np.arange(len(V), dtype='<u2').tobytes()), (len(flat), flat.astype('<u2').tobytes()), (len(V), bytes(4 * len(V))), (len(parts), b''.join(parts)), (len(parts), b''.join(struct.pack('<2B11H', 16, 0, 0, i, i, 65535, 0, 0, 1, 0, 0, 0, 0) for i in range(len(parts))))]
    struct.pack_into('<4s', out, 0, b'SKIN')
    for i, (n, data) in enumerate(tables):
        out.extend(bytes(-len(out) % 16))
        struct.pack_into('<2I', out, 4 + 8 * i, n, len(out))
        out.extend(data)
    struct.pack_into('<I', out, 44, 21)
    return bytes(out)


def ground(W, F):
    """Every floor of a model as points close together, for grounded()."""
    a, b, c = W[F[:, 0]], W[F[:, 1]], W[F[:, 2]]
    n = np.cross(b - a, c - a)
    flat = abs(n[:, 2]) > 0.5 * np.linalg.norm(n, axis=1)
    a, b, c = a[flat], b[flat], c[flat]
    steps = np.linspace(0.05, 0.9, 6)
    return cKDTree(np.concatenate([a * (1 - u - v) + b * u + c * v for u in steps for v in steps if u + v < 1]))


def grounded(v, floors, k):
    """A pin more than 6 yards from any floor goes to the nearest one: a boss that waits in the air, or on a part that isn't drawn."""
    far, i = floors.query(v[:3])
    return v if far <= 6 * k else tuple(floors.data[i]) + tuple(v[3:])


def make(m, apart):
    """One map: writes its files and returns its rows for the Lua file."""
    place = OUTSIDE.get(m)
    if place:
        bosses, rares = {}, {e: l[0][1:] for e, l in ((e, [p for p in l if p[0] == place[1] and B['within'](place[2], *p[1:])]) for e, l in B['SPAWN'].items() if B['RANK'].get(e) in (2, 4)) if l}
    else:
        bosses, rares = B['points'](m)
    bosses.update({b: p for (k, b), p in MIDDLES.items() if k == m})
    ds = parts(m, [np.array(p) for p in list(bosses.values()) + list(rares.values()) + KEPT.get(m, [])])
    for step in (2, 2.5, 3, 3.5, 4, 4.5, 5, 6, 7, 8, 10):
        V, N, T, F, picture, which, cuts = build(ds, step)
        if len(V) <= 65535 and F.size <= 2 * 65535:
            break
    else:
        sys.exit('map %d is too large' % m)
    mid = (V.min(0) + V.max(0)) / 2
    k = 1 / np.linalg.norm(V - mid, axis=1).max()
    W = np.round((V - mid) * k * 8192) / 8192  # short numbers pack well, and are finer than an inch
    N = np.tile([0, 0, 1.0], (len(V), 1))  # no light falls on the model
    T = np.round(T * 8192) / 8192
    name = 'Map%d' % m
    write = lambda end, data: open(os.path.join(ARGS.out, name + end), 'wb').write(data)
    write('.m2', m2(name, W + (0, 0, MIDDLE), N, T))
    write('00.skin', skin(W, F))
    write('.blp', blp(np.clip(picture, 0, 255).astype(np.uint8)))
    first = np.cumsum([0] + [d['lv'].max() + 1 for d in ds])
    up = stacked(ds)
    lift = LIFTS.get(m, LIFT)
    if apart:
        A = W + np.outer(np.array(up)[which] * lift, (0, 0, 1))
        write('a.m2', m2(name, A + (0, 0, MIDDLE), N, T))
        write('a00.skin', skin(A, F))
    heights = ['{ lift = %.4f, gx = %d, gy = %d, w = %d, low = %s, step = %s, floor = "%s" }' % ((up[first[i] + l] * lift,) + B['grid'](d, l)) for i, d in enumerate(ds) for l in range(d['lv'].max() + 1)] if apart and not place else []

    def pin(p):
        hits = []
        for i, d in enumerate(ds):
            if d['x0'] - 60 <= p[0] <= d['x0'] + d['w'] * B['G'] + 60 and d['y0'] - 60 <= p[1] <= d['y0'] + d['h'] * B['G'] + 60:
                q = landed(d, p)
                if q:
                    f = B['find'](d, *q)
                    hits.append((f[4] + p[2] - q[2], first[i] + f[0], f[1]) + ((f[2], f[3]) if math.hypot(f[2] - p[0], f[3] - p[1]) > 1.5 else (p[0], p[1])))  # beside the floor: on it, not over its edge
        if not hits:
            return None
        _, level, z, x, y = min(hits)
        return tuple((move([x, y, z], cuts) - mid) * k) + ((up[level] * lift,) if apart and up[level] else ())

    text = lambda v: '{ %s }' % ', '.join('%.4f' % a for a in v)
    floors = ground(W, F)
    listed = lambda q: ', '.join('[%d] = %s' % (b, text(grounded(v, floors, k))) for b, v in sorted((b, pin(p)) for b, p in q.items()) if v)
    ways = []
    for d in ds:
        for w in d['ent']:
            v = pin(w)
            if v and all(math.dist(v[:3], o[:3]) > 0.03 for o in ways):
                ways.append(v)
    if place:
        ways = [(pin(w[1:]), w[0]) for w in place[3]]
        doors = [(pin(e[1:4]), e[0], e[4]) for e in DOORS[m]]
        lost = [w[-1] for w in ways + doors if not w[0]]
        if lost:
            sys.exit('%s: no floor at %s' % (place[0], lost))
    face, zoom = start(W, [w[0] for w in ways] if place else ways)
    lost = [b for b, p in list(bosses.items()) + list(rares.items()) if not pin(p)]
    print('map %d: %d parts, %d levels, cells of %g yards, %d corners, %d triangles, %.0f yards across, zoom %.2f%s' % (m, len(ds), len(up), step, len(V), len(F), 2 / k, zoom, ', NO PLACE %s' % lost if lost else ''), flush=True)
    out = '\t[%d] = { file = "Interface\\\\TofuMaps\\\\%s.m2",%s scale = %.7f, x = %.3f, y = %.3f, z = %.3f, facing = %.3f, zoom = %.2f,\n' % (m, name, ' apart = "Interface\\\\TofuMaps\\\\%sa.m2",' % name if apart else '', k, *mid, face, zoom)
    if any(cuts):
        out += '\t\tcuts = { %s },\n' % ', '.join('{ %s }' % ', '.join('{ %.1f, %.1f }' % c for c in axis) for axis in cuts)
    if place:
        said = lambda v, *more: '{ %s }' % ', '.join(['%.4f' % a for a in v] + [q for q in more if q])
        label = lambda t: t and 'text = "%s"' % t
        out += '\t\tname = "%s", world = %d, boxes = { %s },\n' % (place[0], place[1], ', '.join('{ %s }' % ', '.join('%g' % a for a in q) for q in place[2]))
        if rares:
            out += '\t\trares = { %s },\n\t\tnames = { %s },\n' % (listed(rares), ', '.join('[%d] = "%s"' % (e, CALLED[e].replace('"', '\\"')) for e in sorted(rares)))
        return out + '\t\tdoors = { %s },\n\t\tways = { %s } },\n' % (', '.join(said(v, 'map = %d' % to, label(t)) for v, to, t in doors), ', '.join(said(v, label(t)) for v, t in ways))
    if heights:
        out += '\t\tlevels = { %s },\n' % ', '.join(heights)
    return out + '\t\tbosses = { %s },\n%s\t\tways = { %s } },\n' % (listed(bosses), '\t\trares = { %s },\n' % listed(rares) if listed(rares) else '', ', '.join(map(text, ways)))


def main():
    os.makedirs(ARGS.out, exist_ok=True)
    apart = {int(m) for m in ARGS.apart.split(',') if m}
    B['TR'].update(B['trig']())
    outside()
    maps = sorted({e[0] for e in B['ENC'].values()}) + list(OUTSIDE)
    some = [int(m) for m in ARGS.maps.split(',') if m]
    with multiprocessing.Pool(2) as pool:
        made = pool.starmap(make, [(m, m in apart) for m in some or maps], 1)
    rows = {}
    if some and os.path.exists(LUA):
        rows = {int(i): row for row, i in re.findall(r'(\t\[(\d+)\] = \{ file.*?\} \},\n)(?=\t\[|\})', open(LUA).read(), re.S)}
    rows.update(zip(some or maps, made))
    text = """-- Written by tools/build_map_model.py; do not edit. Every instance as a 3D model.
-- file, apart: the model, and the one with its floors apart, if it has one. facing, zoom: the view it starts from.
-- A place of the world is one of the model by cuts, then (place - x, y, z) * scale, measured from the model's middle. cuts = for x, y, and z: { from here on, how far it moves }, the empty stretches that were taken out; the last one that applies counts.
-- bosses by encounter bit and rares (if any) by creature, as in InstanceMapData.lua, and ways: { x, y, z, and how far it is lifted in the model with floors apart }. levels, in a map with floors apart: each level's lift and floor, for J.LiftInMapModel; the floor is written as in InstanceMapData.lua.
-- From 10001 on a place of the world that leads to instances: name, its map (world) and the boxes it lies in there (x from, to, y from, to, z from, to, or a round one: x, y, radius, z from, to), doors = { x, y, z, lift, map = the instance's, text = what the door is called }, rares with their names, and ways with the zone they come from. INSTANCE_OUTSIDE: by an instance's map, the place outside of it.
-- fit and camera are what ModelView.lua reckons with.

Journal.INSTANCE_MODELS = {
"""
    ball = 1 / (CAMERA * SQUARE)
    text += '\tfit = { %.4f, %.4f, %.4f, %.4f },\n\tcamera = %.4f,\n%s}\n' % (MIDDLE, MIDDLE, ball, ball, CAMERA, ''.join(rows[m] for m in sorted(rows)))
    of = {e[0]: i for i in DOORS for e in DOORS[i]}
    text += '\nJournal.INSTANCE_OUTSIDE = { %s }\n' % ', '.join('[%d] = %d' % o for o in sorted({**of, **ALSO}.items()))
    with open(LUA, 'w', newline='\n') as f:
        f.write(text)
    header(of)


def header(of):
    """Writes HEADER; of: an instance's map -> the place its door is in."""
    lines = []
    for i, (name, world, boxes, _) in OUTSIDE.items():
        inside = ', '.join(str(m) for m, o in sorted({**of, **ALSO}.items()) if o == i)
        flat = ', '.join('{ %s }' % ', '.join('%.1ff' % a for a in ((q[0] - q[2], q[0] + q[2], q[1] - q[2], q[1] + q[2]) + q[3:] + (q[2],) if len(q) == 5 else tuple(q) + (0,))) for q in boxes)
        lines.append('        { %d, %d, { %s }, { %s } }, // %s' % (i, world, flat, inside, name))
    with open(HEADER, 'w', newline='\n') as f:
        f.write('''/*
 * mod-forever-journal, Tofu Worldview fork: the places of the world that lead to instances. Written by tools/build_map_model.py; do not edit.
 *
 * Released under the MIT License.
 */

#ifndef MOD_JOURNAL_TOFU_OUTSIDE_H
#define MOD_JOURNAL_TOFU_OUTSIDE_H

#include <cstdint>
#include <vector>

namespace Journal::Places
{
    // round: over 0 for a round box, its radius around the middle.
    struct OutsideBox
    {
        float x0, x1, y0, y1, z0, z1, round;

        bool Holds(float x, float y, float z) const
        {
            if (x < x0 || x > x1 || y < y0 || y > y1 || z < z0 || z > z1)
                return false;
            float const a = x - (x0 + x1) / 2.0f, b = y - (y0 + y1) / 2.0f;
            return round <= 0.0f || a * a + b * b <= round * round;
        }
    };

    struct Outside
    {
        uint32_t id;                        // as in the addon's INSTANCE_MODELS
        uint32_t map;                       // of the world
        std::vector<OutsideBox> boxes;
        std::vector<uint32_t> instances;    // the maps of the instances
    };

    inline std::vector<Outside> const OUTSIDE = {
%s
    };
}

#endif
''' % '\n'.join(lines))


main()

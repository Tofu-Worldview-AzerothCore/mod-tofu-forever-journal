#!/usr/bin/env python3
"""Tofu Worldview fork: the maps on an instance's Map tab.

    python3 tools/build_instance_maps.py --data <server Data folder> --sql <the core's data/sql/base/db_world> [--only 289,230] [--preview <folder>] [--data-only]

3.3.5a has no map of a Classic or Burning Crusade instance, so this draws them: each instance as models of its levels on parchment, seen from above at an angle, from the server's own navigation meshes. Nothing of another addon or of the client goes in. It needs numpy, scipy, opencv-python, and gcc (it compiles build_instance_maps.c beside it).

Reads
    <Data>/mmaps/<map><tile>.mmtile   the walkable floor; every tile that a level reaches must be there
    <Data>/vmaps, <Data>/maps         only for places without a navigation tile: Karazhan (532_35_52), the middle of Naxxramas (533_38_26, for the 3D map), and a part of the Ruins of Ahn'Qiraj (509, tile 49 29)
    <Data>/dbc                        DungeonEncounter, DungeonMap, WorldMapArea
    <sql>/creature.sql, creature_template.sql, instance_encounters.sql, areatrigger_teleport.sql
Writes
    addon/Journal/Art/Instances/<map>_<page>.blp   1024 x 1024 DXT1, a page of 1002 x 668 stretched over it
    addon/Journal/InstanceMapData.lua              the pages, the levels' place on them, and where each boss, rare, and way in is

How a drawing is made: the mesh goes into a grid of half yards, where a cell holds a floor for each storey; the floor near spawns is kept; it is split into rooms at its narrow places; rooms that lie over each other go to different levels; a level without a boss that leads nowhere is left out; the levels are packed on as few pages as keep them readable; and each is drawn as a turned height field, back to front.
"""

import argparse, collections, ctypes, glob, heapq, math, os, re, struct, subprocess, sys, tempfile, time
import cv2
import numpy as np
from scipy import ndimage as ni
from scipy.signal import fftconvolve
from scipy.sparse import coo_matrix

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
JOURNAL = os.path.join(HERE, 'addon', 'Journal')
ARGS = argparse.ArgumentParser()
ARGS.add_argument('--data', required=True)
ARGS.add_argument('--sql', required=True)
ARGS.add_argument('--only', default='')
ARGS.add_argument('--preview', default='')
ARGS.add_argument('--data-only', action='store_true')
ARGS = ARGS.parse_args()
R = os.path.join(ARGS.data, '')
BASE = os.path.join(ARGS.sql, '')
# The instances without a map in the client.
DRAWN = [
    33,
    34,
    36,
    43,
    47,
    48,
    70,
    90,
    109,
    129,
    189,
    209,
    229,
    230,
    249,
    269,
    289,
    309,
    329,
    349,
    389,
    409,
    429,
    469,
    509,
    531,
    532,
    534,
    540,
    542,
    543,
    544,
    545,
    546,
    547,
    548,
    550,
    552,
    553,
    554,
    555,
    556,
    557,
    558,
    560,
    564,
    565,
    568,
    580,
    585,
]
# The floor of the client's own map that a Wrath boss is on, by encounter bit; the rest are on floor 1. Floor 0: the map without floors.
FLOORS = {
    533: {2: 2, 0: 2, 1: 2, 6: 3, 7: 3, 8: 3, 3: 4, 4: 4, 5: 4, 13: 6, 14: 6},
    574: {1: 2, 2: 3},
    575: {1: 2, 2: 2, 3: 2},
    578: {1: 2, 2: 3, 3: 4},
    600: {3: 2},
    601: {0: 3, 1: 2},
    602: {1: 2, 2: 2, 3: 2},
    603: {0: 0, 1: 0, 2: 0, 3: 0, 6: 2, 7: 2, 8: 2, 9: 2, 10: 4, 11: 3, 12: 3},
    631: {2: 2, 3: 3, 4: 5, 5: 5, 6: 5, 7: 5, 8: 6, 9: 5, 10: 4, 11: 7, 12: 5},
    649: {4: 2},
}
WAY_IN = {533: 5, 575: 2, 601: 3, 603: 0}

# ---- the shapes: navigation meshes, and models where there is none ----
so = os.path.join(tempfile.mkdtemp(), 'maps.so')
subprocess.check_call(['gcc', '-O3', '-march=native', '-w', '-shared', '-fPIC', '-o', so, os.path.join(HERE, 'tools', 'build_instance_maps.c'), '-lm'])
L = ctypes.CDLL(so)
P = lambda a: a.ctypes.data_as(ctypes.c_void_p)
F32, I32 = np.float32, np.int32
G = 0.5
TILE = 533.33333


PARTS = {}  # parts of the world as maps of their own, filled by build_map_model.py: id -> (world map, boxes). A box is x0, x1, y0, y1, z0, z1, a round one x, y, radius, z0, z1


def within(boxes, x, y, z):
    """Which of the places x, y, z lie in one of the boxes."""
    ok = np.zeros(np.shape(x), bool)
    for q in boxes:
        ok |= (np.hypot(x - q[0], y - q[1]) <= q[2] if len(q) == 5 else (x >= q[0]) & (x <= q[1]) & (y >= q[2]) & (y <= q[3])) & (z >= q[-2]) & (z <= q[-1])
    return ok


def tiles_of(boxes):
    """The tiles that boxes lie on, as in the file names."""
    out = set()
    for q in boxes:
        x0, x1, y0, y1 = (q[0] - q[2], q[0] + q[2], q[1] - q[2], q[1] + q[2]) if len(q) == 5 else q[:4]
        out |= {'%02d%02d' % (i, j) for i in range(int(32 - x1 / TILE), int(32 - x0 / TILE) + 1) for j in range(int(32 - y1 / TILE), int(32 - y0 / TILE) + 1)}
    return sorted(out)


def polys(m):
    if m in PARTS:
        world, boxes = PARTS[m]
        files = [R + 'mmaps/%03d%s.mmtile' % (world, t) for t in tiles_of(boxes)]
        V, C, K = read_tiles(files)
        ok = within(boxes, *V[:, :3].mean(1).T)
        return V[ok], C[ok], K[ok]
    files = sorted(glob.glob(R + 'mmaps/%03d????.mmtile' % m))
    return read_tiles(files) if files else (np.zeros((0, 6, 3), F32), np.zeros(0, I32), np.zeros(0, I32))


def read_tiles(files):
    V = []
    C = []
    K = []
    for f in files:
        b = open(f, 'rb').read()
        o = b.find(b'VAND')
        h = struct.unpack('<4sI12i', b[o : o + 56])
        pc, vc = h[6], h[7]
        v = np.frombuffer(b, F32, vc * 3, o + 100).reshape(-1, 3)[:, [2, 0, 1]]
        p = np.frombuffer(b, np.dtype([('l', '<u4'), ('v', '<u2', 6), ('n', '<u2', 6), ('f', '<u2'), ('c', 'u1'), ('a', 'u1')]), pc, o + 100 + 12 * vc)
        area = p['a'] & 63
        ok = (p['c'] > 2) & (area != 16) & ((p['a'] >> 6) == 0)
        p = p[ok]
        area = area[ok]
        idx = np.minimum(p['v'], vc - 1)
        V.append(v[idx])
        C.append(p['c'].astype(I32))
        K.append(np.where(area == 8, 2, 1).astype(I32))
    return np.concatenate(V).astype(F32), np.concatenate(C), np.concatenate(K)


def rot(rx, ry, rz):  # fromEulerAnglesZYX(ry,rx,rz) as the server's ModelInstance
    c, s = math.cos, math.sin
    a, b, g = ry, rx, rz
    Z = np.array([[c(a), -s(a), 0], [s(a), c(a), 0], [0, 0, 1]])
    Y = np.array([[c(b), 0, s(b)], [0, 1, 0], [-s(b), 0, c(b)]])
    X = np.array([[1, 0, 0], [0, c(g), -s(g)], [0, s(g), c(g)]])
    return Z @ Y @ X


def spawns(f):
    b = open(f, 'rb').read()
    o = 8
    n = struct.unpack_from('<I', b, o)[0]
    o += 4
    out = []
    for _ in range(n):
        fl, ad, i = struct.unpack_from('<IHI', b, o)
        o += 10
        t = struct.unpack_from('<7f', b, o)
        o += 28
        if fl & 4:
            o += 24
        l = struct.unpack_from('<I', b, o)[0]
        o += 4
        nm = b[o : o + l].decode()
        o += l
        out.append((nm, t))
        o += 4
    return out


def wmo(name, t):
    b = open(R + 'vmaps/' + name + '.vmo', 'rb').read()
    o = 8 + 4 + 4 + 4
    assert b[o : o + 4] == b'GMOD'
    n = struct.unpack_from('<I', b, o + 4)[0]
    o += 8
    T = []
    for _ in range(n):
        o += 32
        assert b[o : o + 4] == b'VERT', b[o : o + 4]
        o += 4
        sz, c = struct.unpack_from('<II', b, o)
        v = np.frombuffer(b, F32, c * 3, o + 8).reshape(-1, 3)
        o += 8 + 12 * c
        if c == 0:
            continue
        assert b[o : o + 4] == b'TRIM'
        sz, c = struct.unpack_from('<II', b, o + 4)
        tr = np.frombuffer(b, np.uint32, c * 3, o + 12).reshape(-1, 3)
        o += 12 + 12 * c
        j = b.find(b'LIQU', o)
        lq = struct.unpack_from('<I', b, j + 4)[0]
        o = j + 8 + lq
        T.append(v[tr])
    T = np.concatenate(T)
    p = np.array(t[:3])
    T = (T * t[6]) @ rot(*[math.radians(q) for q in t[3:6]]).T + p
    mid = 32 * TILE
    return np.stack([mid - T[..., 0], mid - T[..., 1], T[..., 2]], -1)


def fill(V, C, K, x0, y0, w, h, merge=1.0):
    n = len(V)
    cap = int(4e7)
    c, z, k = np.empty(cap, I32), np.empty(cap, F32), np.empty(cap, I32)
    if V.shape[1] < 6:
        V = np.concatenate([V, np.zeros((n, 6 - V.shape[1], 3), F32)], 1)
    V = np.ascontiguousarray(V, F32)
    m = L.fill(n, P(V), P(np.ascontiguousarray(C, I32)), P(np.ascontiguousarray(K, I32)), ctypes.c_float(x0), ctypes.c_float(y0), ctypes.c_float(G), w, h, ctypes.c_float(merge), P(c), P(z), P(k), cap)
    assert m >= 0
    return c[:m].copy(), z[:m].copy(), k[:m].copy()


def terrain(m, tx, ty):
    b = open(R + 'maps/%03d%02d%02d.map' % (m, tx, ty), 'rb').read()
    h = struct.unpack_from('<4s10I', b, 0)
    o = h[5]
    fc, fl, g, gm = struct.unpack_from('<4sIff', b, o)
    o += 16
    N = 129 * 129
    if fl & 2:
        v = np.frombuffer(b, np.uint16, N, o) * (gm - g) / 65535 + g
    elif fl & 4:
        v = np.frombuffer(b, np.uint8, N, o) * (gm - g) / 255 + g
    else:
        v = np.frombuffer(b, F32, N, o)
    v = v.reshape(129, 129)
    s = TILE / 128
    i, j = np.mgrid[0:129, 0:129]
    X = (32 - tx) * TILE - i * s
    Y = (32 - ty) * TILE - j * s
    Q = np.stack([X, Y, v], -1)
    a, b_, c, d = Q[:-1, :-1], Q[1:, :-1], Q[1:, 1:], Q[:-1, 1:]
    return np.concatenate([np.stack([a, b_, c], -2).reshape(-1, 3, 3), np.stack([a, c, d], -2).reshape(-1, 3, 3)]).astype(F32)


def normal(T):
    n = np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0])
    return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)


def from_models(tris, box, step=0.45):
    """Walkable spans of raw triangles: floors that no wall and no low ceiling stands on."""
    x0, y0, w, h = box
    nz = np.abs(normal(tris)[:, 2])
    fl = tris[nz > 0.62]
    wl = tris[nz <= 0.62]
    c, z, k = fill(fl, np.full(len(fl), 3), np.ones(len(fl)), x0, y0, w, h, 0.4)
    # walls: sampled points in a voxel set
    a = np.linalg.norm(np.cross(wl[:, 1] - wl[:, 0], wl[:, 2] - wl[:, 0]), axis=1) / 2
    n = np.minimum(np.ceil(a / 0.05).astype(int) + 3, 200000)
    i = np.repeat(np.arange(len(wl)), n)
    r = np.random.default_rng(1)
    u, v = r.random(len(i)), r.random(len(i))
    f = u + v > 1
    u[f], v[f] = 1 - u[f], 1 - v[f]
    p = wl[i, 0] + u[:, None] * (wl[i, 1] - wl[i, 0]) + v[:, None] * (wl[i, 2] - wl[i, 0])
    q = np.floor((p[:, 0] - x0) / G).astype(int), np.floor((p[:, 1] - y0) / G).astype(int), np.floor((p[:, 2] + 500) / 0.5).astype(int)
    ok = (q[0] >= 0) & (q[1] >= 0) & (q[0] < w) & (q[1] < h)
    key = np.unique(((q[1] * w + q[0])[ok].astype(np.int64)) * 4096 + q[2][ok])
    fkey = np.unique(c.astype(np.int64) * 4096 + np.floor((z + 500) / 0.5).astype(int))
    bad = np.zeros(len(c), bool)
    for d in (0, 1, -1, w, -w):
        for dz in (2, 3):
            bad |= np.isin((c + d).astype(np.int64) * 4096 + np.floor((z + 500) / 0.5).astype(int) + dz, key)
    for dz in (2, 3, 4):
        bad |= np.isin(c.astype(np.int64) * 4096 + np.floor((z + 500) / 0.5).astype(int) + dz, fkey)
    return c[~bad], z[~bad], k[~bad]


# Where a boss without a spawn of its own is fought, and one that only mod_forever_journal_tofu_dungeon_boss lists: (map, boss key): x, y, z, and where that comes from.
HAND = {
    (36, 1): (-289.45, -513.01, 49.68, "spawn of Sneed's Shredder, 642"),
    (43, 7): (115.41, 240.02, -94.02, 'spawn of Naralex, 3679, whose waking brings it'),
    (90, 2): (-495.24, -90.81, -149.49, 'creature_summon_groups 7998'),
    (109, 7): (-420.85, 94.75, -174.20, 'object 148836, Altar of Hakkar'),
    (129, 0): (2487.94, 804.22, 43.11, 'creature_summon_groups 148917'),
    (209, 1): (1650.91, 1171.88, 10.90, "object 141832, Gong of Zul'Farrak"),
    (229, 4): (-14.35, -395.83, 48.51, "object 175621, Urok's Tribute Pile"),
    (229, 6): (-167.96, -411.78, 76.23, 'boss_halycon.cpp, SummonLocation'),
    (229, 10): (80.0, -280.0, 93.0, 'instance_blackrock_spire.cpp, SolakarPosBoss'),
    (230, 3): (625.56, -205.62, -52.74, 'instance_blackrock_depths.cpp, GrimstonePosition'),
    (289, 0): (314.87, 90.30, 101.65, 'boss_kirtonos_the_herald.cpp, PosMove'),
    (309, 4): (-11887.10, -1889.80, 63.50, 'object 180327, Brazier of Madness'),
    (309, 7): (-11569.20, -1627.87, 41.28, 'object 180526, Gong of Bethekk'),
    (329, 6): (3415.84, -3044.54, 136.81, 'spawn of Grand Crusader Dathrohan, 10812'),
    (409, 8): (759.54, -1173.43, -118.97, 'molten_core, MajordomoSummonPos'),
    (409, 9): (838.31, -831.47, -232.19, 'molten_core, RagnarosSummonPos'),
    (469, 7): (-7587.76, -1261.43, 482.21, 'spawn of Lord Victor Nefarius, 10162'),
    (531, 7): (-9173.09, 2107.33, -65.09, 'spawn of Ouro Spawner, 15957'),
    (532, 0): (-11126.30, -1929.11, 49.33, 'spawn of Midnight, 16151'),
    (533, 8): (2528.79, -2948.58, 245.63, 'spawn of Sir Zeliek, 16063'),
    (534, 0): (5084.07, -1789.03, 1322.65, 'spawn of Lady Jaina Proudmoore, 17772, whom the wave attacks'),
    (534, 1): (5084.07, -1789.03, 1322.65, 'the same'),
    (534, 2): (5450.54, -2723.97, 1485.59, 'spawn of Thrall, 17852, whom the wave attacks'),
    (534, 3): (5450.54, -2723.97, 1485.59, 'the same'),
    (543, 2): (-1378.46, 1698.25, 104.07, 'spawn of Vazruden the Herald, 17307'),
    (552, 3): (445.80, -169.01, 43.64, 'spawn of Warden Mellichar, 20904'),
    (556, 1): (-87.61, 287.84, 26.5, 'smart_scripts 2185100, the summon of Anzu'),
    (557, 2): (-235.563, -13.4403, 17.066, "object 185522, Shaffar's Stasis Chamber, which Yor comes out of"),
    (560, 0): (2640.49, 696.15, 64.31, 'old_hillsbrad.cpp, the summon of the Epoch Hunter'),
    (560, 1): (1995.78, 277.46, 66.64, 'old_hillsbrad.cpp, the summon of Captain Skarloc'),
    (564, 5): (497.77, 184.17, 94.60, 'spawn of Reliquary of the Lost, 22856'),
    (575, 0): (296.63, -346.08, 90.63, 'spawn of Svala, 29281'),
    (580, 0): (1704.22, 924.76, 53.16, 'spawn of Kalecgos, 24850'),
    (580, 2): (1477.94, 643.22, 21.21, 'spawn of Madrigosa, 24895, whose death brings it'),
    (580, 4): (1816.25, 625.48, 69.60, "spawn of M'uru, 25741"),
    (580, 5): (1698.87, 628.42, 28.20, 'spawn of Sunwell Caster Bunny, 37746, at the Sunwell'),
    (595, 0): (2351.45, 1197.81, 130.45, 'culling_of_stratholme.h, Meathook'),
    (595, 1): (2351.45, 1197.81, 130.45, 'culling_of_stratholme.h, Salramm'),
    (595, 2): (2451.81, 1112.90, 149.22, 'culling_of_stratholme.h, Epoch'),
    (595, 3): (2298.25, 1500.56, 128.37, "culling_of_stratholme.h, Mal'Ganis"),
    (603, 4): (1587.18, 121.03, 427.27, 'spawn of Steelbreaker, 32867'),
    (603, 7): (2000.85, -204.34, 432.76, 'spawn of Hodir, 32845'),
    (603, 8): (2131.02, -297.65, 438.33, 'spawn of Thorim, 32865'),
    (603, 9): (2338.46, -52.33, 425.55, 'spawn of Freya, 32906'),
    (603, 12): (1980.28, -25.59, 329.40, 'spawn of Sara, 33134'),
    (603, 13): (1632.53, -304.85, 417.32, 'ulduar.h, AlgalonSummonPos'),
    (600, 3): (-236.83, -675.41, 131.95, "spawn of The Prophet Tharon'ja, 26632"),
    (604, 1): (1672.96, 743.49, 143.34, 'spawn of Drakkari Colossus, 29307'),
    (608, 2): (1930.28, 804.41, 52.41, 'violet_hold.h, CyanigosasSpawnLocation'),
    (631, 2): (-539.85, 2281.12, 200.05, 'spawn of Skybreaker Marksman, 37144'),
    (631, 9): (4203.65, 2483.89, 364.96, 'spawn of Valithria Dreamwalker, 36789'),
    (631, 10): (4419.19, 2484.57, 203.38, 'boss_sindragosa.cpp, SindragosaLandPos'),
    (649, 0): (563.67, 139.57, 393.84, 'trial_of_the_crusader.h, LOC_CENTER'),
    (649, 1): (563.67, 139.57, 393.84, 'the same'),
    (649, 2): (563.67, 139.57, 393.84, 'the same'),
    (649, 3): (563.67, 139.57, 393.84, 'the same'),
    (650, 0): (746.67, 684.08, 412.5, 'instance_trial_of_the_champion.cpp, SpawnPosition'),
    (650, 1): (746.67, 684.08, 412.5, 'the same'),
    (650, 2): (746.67, 684.08, 412.5, 'the same'),
    (329, 11): (4032.20, -3378.06, 119.75, 'instance_stratholme.cpp, SlaughterPos'),
    (560, 2): (2172.76, 149.54, 87.98, 'instance_old_hillsbrad.cpp, Lieutenant Drake'),
    (649, 4): (785.90, 133.42, 142.61, 'trial_of_the_crusader.h, LOC_ANUB'),
    (668, 2): (5552.77, 2262.57, 733.01, 'spawn of The Lich King, 36954'),
    (548, 1): (40.41, -417.11, -21.84, 'object 184956, Strange Pool'),
    (599, 2): (880.41, 345.16, 203.71, 'object 190586, Tribunal Chest'),
    (658, 2): (1017.30, 168.97, 628.0, 'spawn of Rimefang, 36661'),
    (269, 0): (-2025.30, 7119.58, 22.75, 'spawn of Medivh, 15608: it comes out of any of the four rifts around him'),
    (269, 1): (-2025.30, 7119.58, 22.75, 'the same'),
    (269, 2): (-2025.30, 7119.58, 22.75, 'the same'),
    (309, 6): (-11698.10, -1771.50, 12.56, "object 180366, Battered Tackle Box, where it is fished up"),
    (209, 5): (1881.06, 1199.70, 8.9, 'instance_zulfarrak.cpp, pyramidSpawns'),
    (209, 6): (1886.30, 1199.65, 8.9, 'instance_zulfarrak.cpp, pyramidSpawns'),
    (604, 3): (1624.70, 891.43, 95.08, 'instance_gundrak.cpp, the summon of Eck'),
    (608, 3): (1942.04, 749.523, 30.9523, 'spawn of Ichoron, 29313'),
    (608, 4): (1908.42, 845.85, 38.7195, 'spawn of Xevozz, 29266'),
    (608, 5): (1844.56, 748.708, 38.742, 'spawn of Lavanthor, 29312'),
    (608, 6): (1934.15, 860.946, 47.295, 'spawn of Zuramat the Obliterator, 29314'),
    (631, 12): (4356.71, 2484.33, 371.531, 'spawn of Sister Svalna, 37126'),
    (33, 8): (-225.1, 2302.9, 94.8, 'spawn of Sever, 614682 (mod-individual-progression)'),
    (33, 9): (-208.1, 2217.4, 79.8, 'spawn of Apothecary Hummel, 36296'),
    (189, 7): (1797.8, 1233.7, 18.3, 'spawn of Scorn, 614693 (mod-individual-progression)'),
    (189, 8): (1762.9, 1347.6, 17.6, 'the grave the Headless Horseman, 23682, rises from'),
    (229, 14): (-15.9, -455.3, -18.6, 'where Mor Grayhoof is summoned'),
    (229, 15): (50.1, -534.5, 111.3, 'where Lord Valthalak is summoned'),
    (230, 19): (644.3, -176.0, -53.7, 'where Theldren waits in the Ring of Law'),
    (230, 20): (891.8, -129.2, -49.7, 'where Coren Direbrew stands'),
    (289, 13): (-24.9, 141.2, 84.0, 'where Kormok is summoned'),
    (289, 14): (145.4, 184.1, 94.3, 'where Death Knight Darkreaver is summoned'),
    (289, 15): (200.2, 150.8, 109.9, 'spawn of Lord Blackwood, 614695 (mod-individual-progression)'),
    (309, 10): (-11887.1, -1889.8, 63.5, 'the same'),
    (309, 11): (-11887.1, -1889.8, 63.5, 'the same'),
    (309, 12): (-11887.1, -1889.8, 63.5, 'the same'),
    (329, 13): (3420.1, -3056.9, 136.5, 'where Jarien and Sothos are summoned'),
    (329, 14): (3675.4, -3395.9, 132.9, 'where Postmaster Malown comes'),
    (329, 15): (3733.3, -3480.1, 131.0, 'spawn of Balzaphon, 614684 (mod-individual-progression)'),
    (429, 16): (263.0, -442.6, -120.0, 'where Isalien is summoned'),
    (429, 18): (-112.8, 583.8, -3.5, 'spawn of Revanchion, 614690 (mod-individual-progression)'),
    (532, 11): (-11099.5, -1967.8, 76.2, 'spawn of Prince Tenris Mirkblood, 28194'),
    (547, 3): (-95.3, -207.5, 16.3, 'where Ahune rises'),
    (560, 3): (2227.6, 1009.7, 53.8, 'spawn of Don Carlos, 28132'),
    (129, 4): (2583.2, 695.9, 56.8, "spawn of Lady Falther'ess, 614686 (mod-individual-progression)"),
}


# ---- the world database's base files ----
def sql_rows(name):
    t = open(BASE + name, encoding='utf8').read()
    h = re.search(r'CREATE TABLE.*?\n\)', t, re.S)[0]
    cols = re.findall(r'^\s+`(\w+)`', h, re.M)
    val = re.compile(r"'((?:[^'\\]|\\.|'')*)'|([^,()']+)")
    for line in t.split('\n'):
        if line.startswith('('):
            yield dict(zip(cols, [(a.replace("\\'", "'").replace("''", "'") if q.startswith("'") else b) for a, b, q in ((m[1], m[2], m[0]) for m in val.finditer(line[1 : line.rindex(')')]))]))


def dbc(name):
    b = open(R + 'dbc/' + name, 'rb').read()
    n, f, s, _ = struct.unpack('<4I', b[4:20])
    st = b[20 + n * s :]
    return [struct.unpack_from('<%di' % f, b, 20 + i * s) for i in range(n)], lambda o: st[o : st.index(b'\0', o)].decode('utf8')


real = lambda i: struct.unpack('<f', struct.pack('<i', i))[0]
SPAWN = collections.defaultdict(list)
S = collections.defaultdict(list)
for q in sql_rows('creature.sql'):
    e = int(q.get('id1') or q['id'])
    p = (int(q['map']), float(q['position_x']), float(q['position_y']), float(q['position_z']))
    SPAWN[e].append(p)
    if p[0] not in (0, 1, 530, 571):
        S[p[0]].append((e,) + p[1:])
RANK = {int(q['entry']): int(q['rank']) for q in sql_rows('creature_template.sql')}
NAME = {}
_e, _s = dbc('DungeonEncounter.dbc')
ENC = {r[0]: (r[1], r[2], r[4], _s(r[5])) for r in _e}
CREDIT = [(int(q['entry']), int(q['creditType']), int(q['creditEntry'])) for q in sql_rows('instance_encounters.sql')]


def points(m):
    """Where the bosses (by key) and the rares (by creature) of a map are."""
    P = {}
    heroic = {c: ENC[i][2] for i, t, c in CREDIT if i in ENC and ENC[i][:2] == (m, 1) and t == 0}
    for i, t, c in CREDIT:
        if i in ENC and ENC[i][0] == m and t == 0:
            key = heroic.get(c, ENC[i][2])  # Index::KeyOf in src/JournalIndex.cpp
            for s in SPAWN.get(c, []):
                if s[0] == m and key not in P:
                    P[key] = s[1:]
                    break
    for (k, b), h in HAND.items():
        if k == m:
            P[b] = h[:3]
    return P, {e: s[1:] for e, l in SPAWN.items() if RANK.get(e) in (2, 4) for s in l[:1] if s[0] == m}


# ---- levels ----
def trig():
    d = collections.defaultdict(list)
    for r in re.findall(r"\((\d+),(?:'((?:[^'\\]|\\.)*)'|NULL),(\d+),([-\d.e]+),([-\d.e]+),([-\d.e]+),([-\d.e]+)\)", open(BASE + 'areatrigger_teleport.sql').read()):
        d[int(r[2])].append((r[1],) + tuple(map(float, r[3:7])))
    return d


TR = trig()
CLIP = 75
# Round floors that the server has no navigation tile for: x, y, z, radius. Only the 3D maps use them.
DISCS = {649: [(563.7, 139.6, 394.1, 64)], 616: [(754.3, 1301.7, 266.2, 48)], 631: [(503.6, -2124.7, 840.9, 66)]}


def near_spans(c, z, x0, y0, w, h, pts, r=3.0, dz=6.0):
    out = []
    first = np.searchsorted(c, np.arange(w * h + 1))
    for x, y, Z in pts:
        q, p = int((x - x0) / G), int((y - y0) / G)
        best = (9e9, -1)
        k = int(r / G)
        for a in range(max(0, p - k), min(h, p + k + 1)):
            i, j = first[a * w + max(0, q - k)], first[a * w + min(w - 1, q + k) + 1]
            if i == j:
                continue
            zz = np.abs(z[i:j] - Z)
            X = (c[i:j] % w - q) * G
            Y = (a - p) * G
            D = np.where(zz < dz, zz * 1.0 + np.hypot(X, Y), 9e9)
            t = D.argmin()
            if D[t] < best[0]:
                best = (D[t], i + t)
        out.append(best[1])
    return np.array(out, int)


def levels(m, opt={}):
    t0 = time.time()
    sp = np.array([s[1:] for s in S[m]])
    ent = np.array([e[1:4] for e in TR.get(m, [])]).reshape(-1, 3)
    clip = opt.get('clip', CLIP)
    allp = np.concatenate([sp, ent])
    x0, y0 = allp[:, 0].min() - clip, allp[:, 1].min() - clip
    w = int((allp[:, 0].max() + clip - x0) / G)
    h = int((allp[:, 1].max() + clip - y0) / G)
    if m == 532:
        T = wmo(*[s for s in spawns(R + 'vmaps/532_35_52.vmtile') if 'Kharazan_I' in s[0]][0])
        c, z, k = from_models(T, (x0, y0, w, h))
    else:
        V, C, K = polys(m)
        lo, hi = V[..., :2].min(1), V[..., :2].max(1)
        ok = (V[:, 0, 0] > x0 - 20) & (V[:, 0, 0] < x0 + w * G + 20) & (V[:, 0, 1] > y0 - 20) & (V[:, 0, 1] < y0 + h * G + 20)
        V, C, K = V[ok], C[ok], K[ok]
        if m == 509:
            T = terrain(509, 49, 29)
            n = normal(T)[:, 2]
            T = T[np.abs(n) > 0.72]
            V = np.concatenate([V, np.concatenate([T, np.zeros((len(T), 3, 3), F32)], 1)])
            C = np.concatenate([C, np.full(len(T), 3, I32)])
            K = np.concatenate([K, np.ones(len(T), I32)])
        c, z, k = fill(V, C, K, x0, y0, w, h)
        more = []
        if m == 533:  # the tile with the middle: from the building
            T = wmo(*[q for q in spawns(R + 'vmaps/533_38_26.vmtile') if 'Stratholme_Raid' in q[0]][0])
            lo, hi = T[..., :2].min(1), T[..., :2].max(1)
            T = T[(hi[:, 0] > 5 * TILE) & (lo[:, 0] < 6 * TILE) & (hi[:, 1] > -7 * TILE) & (lo[:, 1] < -6 * TILE)]
            q = from_models(T, (x0, y0, w, h))
            X, Y = x0 + (q[0] % w + 0.5) * G, y0 + (q[0] // w + 0.5) * G
            ok = (X > 5 * TILE) & (X < 6 * TILE) & (Y > -7 * TILE) & (Y < -6 * TILE)
            more.append([a[ok] for a in q])
        for X, Y, Z, r in DISCS.get(m, []):
            j, i = np.mgrid[0:h, 0:w]
            q = np.nonzero(np.hypot(x0 + (i + 0.5) * G - X, y0 + (j + 0.5) * G - Y).ravel() < r)[0]
            more.append((q.astype(I32), np.full(len(q), Z, F32), np.ones(len(q), I32)))
        if more:
            c, z, k = (np.concatenate(a) for a in zip((c, z, k), *more))
            o = np.lexsort((z, c))
            c, z, k = c[o], z[o], k[o]
    # only what lies near a spawn or a way in
    im = np.ones((h, w), bool)
    im[np.clip(((allp[:, 1] - y0) / G).astype(int), 0, h - 1), np.clip(((allp[:, 0] - x0) / G).astype(int), 0, w - 1)] = 0
    d = cv2.distanceTransform(im.astype(np.uint8), cv2.DIST_L2, 5) * G
    ok = d.ravel()[c] < clip
    c, z, k = c[ok], z[ok], k[ok]

    def link(c, z, st=1.3):
        N = np.empty((len(c), 4), I32)
        L.link4(len(c), P(c), P(z), w, h, ctypes.c_float(st), P(N))
        return N

    N = link(c, z)
    pt = np.empty(len(c), I32)
    L.parts(len(c), P(N), P(pt))
    hit = near_spans(c, z, x0, y0, w, h, sp)
    he = near_spans(c, z, x0, y0, w, h, ent, 6, 8)
    cnt = collections.Counter(pt[hit[hit >= 0]])
    sz = np.bincount(pt, minlength=len(c))
    keep = [p for p, n in cnt.items() if sz[p] * G * G >= 60 and (n >= 2 or sz[p] * G * G >= 150)] + [pt[i] for i in he if i >= 0 and sz[pt[i]] * G * G >= 60]
    ok = np.isin(pt, keep)
    c, z, k = c[ok], z[ok], k[ok]
    N = link(c, z)
    edge = (N < 0).any(1).astype(np.uint8)
    wd = np.empty(len(c), I32)
    L.steps(len(c), P(N), P(edge), P(wd))
    wd[wd < 0] = 9999
    o = np.argsort(-wd, kind='stable').astype(I32)
    rm = np.empty(len(c), I32)
    L.rooms(len(c), P(N), P(wd), P(o), ctypes.c_float(opt.get('keep', 0.55)), P(rm))
    u, rm = np.unique(rm, return_inverse=True)
    n = len(u)
    area = np.bincount(rm)
    zm = np.bincount(rm, z) / area
    # overlaps
    ov = np.zeros((0, 2), int)
    for s in (1, 2, 3, 4, 5):
        q = np.nonzero((c[s:] == c[:-s]) & (z[s:] - z[:-s] > 1.5))[0]
        ov = np.concatenate([ov, np.stack([rm[q], rm[q + s]], 1)])
    ov = ov[ov[:, 0] != ov[:, 1]]
    O = coo_matrix((np.ones(len(ov)), (ov[:, 0], ov[:, 1])), (n, n)).tocsr()
    O = O + O.T
    i = np.nonzero(N >= 0)
    a, b = rm[i[0]], rm[N[i]]
    q = a != b
    A = coo_matrix((np.ones(q.sum()), (a[q], b[q])), (n, n)).tocsr()
    he = near_spans(c, z, x0, y0, w, h, ent, 6, 8)
    he = he[he >= 0]
    lay = np.full(n, -1)
    lz = []
    nl = 0
    tol = opt.get('tol', 0.05)
    order = list(rm[he]) + list(np.argsort(-area))

    def conflict(r, l):
        row = O.getrow(r)
        s = row.data[lay[row.indices] == l].sum()
        return s > max(24, tol * area[r])

    while (lay < 0).any():
        # next seed: beside what is drawn, else the largest
        seed = next((r for r in order[: len(he)] if lay[r] < 0), None)
        if seed is None:
            un = np.nonzero(lay < 0)[0]
            seed = un[area[un].argmax()]
        lay[seed] = nl
        pq = []
        zs, ws = zm[seed] * area[seed], area[seed]

        def push(r):
            for q in A.getrow(r).indices:
                if lay[q] < 0:
                    heapq.heappush(pq, (abs(zm[q] - zm[r]) + 0.15 * abs(zm[q] - zs / ws), q))

        push(seed)
        while pq:
            _, q = heapq.heappop(pq)
            if lay[q] >= 0 or conflict(q, nl):
                continue
            lay[q] = nl
            zs += zm[q] * area[q]
            ws += area[q]
            push(q)
        nl += 1
    # join levels that do not lie over each other
    hs = near_spans(c, z, x0, y0, w, h, sp)
    popl = np.bincount(rm[hs[hs >= 0]], minlength=n)
    ch = True
    while ch:
        ch = False
        ids = [l for l in range(nl) if (lay == l).any()]
        ar = {l: area[lay == l].sum() for l in ids}
        Y = coo_matrix((np.ones(n), (np.arange(n), lay)), (n, nl)).tocsr()
        LO = (Y.T @ O @ Y).toarray()
        LA = (Y.T @ A @ Y).toarray()
        pairs = []
        for a in ids:
            for b in ids:
                if a != b and LA[a, b] > 2 and ar[a] <= ar[b]:
                    f = LO[a, b] / ar[a]
                    if LO[a, b] <= max(24, tol * ar[a]) or (ar[a] * G * G < opt.get('small', 350) and f < 0.45):
                        pairs.append((f, -LA[a, b], a, b))
        if pairs:
            _, _, a, b = min(pairs)
            lay[lay == a] = b
            ch = True
    for l in range(nl):
        s = lay == l
        if s.any() and area[s].sum() * G * G < opt.get('drop', 200) and popl[s].sum() < 3 and not np.isin(rm[he], np.nonzero(s)[0]).any():
            lay[s] = -2
    ids = sorted({l for l in lay if l >= 0}, key=lambda l: l)
    mp = {l: i for i, l in enumerate(ids)}
    lv = np.array([mp.get(l, -1) for l in lay])[rm]
    ok = lv >= 0
    # joins
    j = np.nonzero(N >= 0)
    a, b = lv[j[0]], lv[N[j]]
    q = (a != b) & (a >= 0) & (b >= 0)
    J = np.stack([a[q], b[q], j[0][q]], 1)
    0 and print(
        m,
        'spans',
        len(c),
        'rooms',
        n,
        'levels',
        [(int(area[lay == l].sum() * G * G), round(float(np.ptp(np.percentile(z[lv == mp[l]], [1, 99])))), int(popl[lay == l].sum())) for l in ids],
        '%d/%d spawns on floor' % ((hs >= 0).sum(), len(sp)),
        'ent',
        len(ent),
        len(he),
        '%.0fs' % (time.time() - t0),
        flush=True,
    )
    return dict(m=m, x0=x0, y0=y0, w=w, h=h, c=c, z=z, k=k, lv=lv, rm=rm, J=J, ent=ent, hs=hs, sp=sp)


# ---- pages and drawing ----
W, H, Q = 1002, 668, 2
DEP, CPZ, WALL = 0.60, 0.80, 3.6
CELL = 6


def turn(yaw):
    c, s = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))
    return c, s


def uv(x, y, yaw):
    c, s = turn(yaw)
    a, b = -y, -x
    return a * c - b * s, a * s + b * c


class Level:
    def __init__(s, d, l, yaw):
        q = d['lv'] == l
        s.l = l
        c, z = d['c'][q], d['z'][q]
        s.z = z
        s.k = d['k'][q]
        s.x = d['x0'] + (c % d['w'] + 0.5) * G
        s.y = d['y0'] + (c // d['w'] + 0.5) * G
        lo, hi = np.percentile(z, [1, 99])
        s.lo, s.hi = lo, hi
        r = hi - lo
        s.cp = CPZ * min(1, 45 / max(r, 1))
        s.yaw = yaw
        s.u, s.v = uv(s.x, s.y, yaw)
        s.sy = s.v * DEP - (z - lo) * s.cp
        s.area = len(z) * G * G

    def mask(s, k):  # k: page pixels a yard
        f = k / CELL
        i, j = s.u * f, s.sy * f
        s.i0, s.j0 = np.floor(i.min()) - 1, np.floor(j.min() - WALL * s.cp * f) - 1
        i = (i - s.i0).astype(int)
        j = (j - s.j0).astype(int)
        M = np.zeros((j.max() + 4, i.max() + 3), bool)
        M[j, i] = 1
        top = int(np.ceil(WALL * s.cp * f))
        return ni.binary_dilation(M, np.ones((3 + 2 * top if top > 1 else 3, 3))) | np.roll(M, int(np.ceil(9 * s.cp * f)), 0) & True


def place(lv, k):
    """Where the levels go on a page at k pixels a yard: the largest first, each as near as it can to where it truly lies; None when they do not fit."""
    PH, PW = H // CELL - 2, W // CELL - 2
    busy = np.zeros((PH, PW), bool)
    pos = {}
    base = None
    for a in sorted(lv, key=lambda a: -a.area):
        M = a.mask(k)
        if M.shape[0] > PH or M.shape[1] > PW:
            return None
        hit = np.rint(fftconvolve(busy.astype(float), M[::-1, ::-1].astype(float), mode='valid')) if busy.any() else np.zeros((PH - M.shape[0] + 1, PW - M.shape[1] + 1))
        ok = hit < 0.5
        if not ok.any():
            return None
        jj, ii = np.nonzero(ok)
        if base is None:
            want = ((PH - M.shape[0]) / 2, (PW - M.shape[1]) / 2) if len(lv) == 1 else (0, 0)
        else:
            want = (base[0] + a.j0, base[1] + a.i0)
        t = np.hypot(jj - want[0], ii - want[1]).argmin()
        j, i = jj[t], ii[t]
        if base is None:
            base = (j - a.j0, i - a.i0)
        busy[j : j + M.shape[0], i : i + M.shape[1]] |= ni.binary_dilation(M, np.ones((3, 3)))
        pos[a.l] = ((i + 1 - a.i0) * CELL, (j + 1 - a.j0) * CELL)
    js, is_ = np.nonzero(busy)
    dx = ((PW - 1 - is_.max()) - is_.min()) / 2 * CELL
    dy = ((PH - 1 - js.max()) - js.min()) / 2 * CELL
    return {l: (x + dx, y + dy) for l, (x, y) in pos.items()}


def fit(lv, top=6.0):
    lo, hi, best = 0.05, top, None
    p = place(lv, hi)
    if p:
        return hi, p
    for _ in range(9):
        k = (lo * hi) ** 0.5
        p = place(lv, k)
        if p:
            lo, best = k, (k, p)
        else:
            hi = k
    return best


def pages(d, opt):
    n = d['lv'].max() + 1
    best = None
    par = list(range(n))

    def fd(a):
        while par[a] != a:
            a = par[a]
        return a

    for a, b, _ in d['J']:
        a, b = fd(a), fd(b)
        if a != b:
            par[max(a, b)] = min(a, b)
    ar = np.bincount(d['lv'][d['lv'] >= 0], minlength=n)
    tot = ar.sum()
    grp = collections.defaultdict(list)
    big = [r for r in {fd(l) for l in range(n)} if sum(ar[l] for l in range(n) if fd(l) == r) > 0.08 * tot]
    mid = {r: np.array([np.mean(d['c'][d['lv'] == r] % d['w']), np.mean(d['c'][d['lv'] == r] // d['w'])]) for r in range(n) if (d['lv'] == r).any()}
    for l in range(n):
        r = fd(l)
        if r not in big and big:
            r = min(big, key=lambda b: np.hypot(*(mid[b] - mid[l])))
        grp[r].append(l)
    yaws = opt.get('yaw') and [opt['yaw']] or [32, -32]
    for yaw in yaws:
        LV = [Level(d, l, yaw) for l in range(n)]
        out = []

        def split(ls):
            k, p = fit([LV[l] for l in ls])
            if len(ls) > 1 and k < opt.get('fine', 2.6):
                b = max(ls, key=lambda l: LV[l].area)
                k1, _ = fit([LV[b]])
                if k < opt.get('loss', 0.8) * min(k1, opt.get('fine', 2.6)):
                    # the largest keeps the small ones that cost it little
                    keep = [b]
                    for l in sorted(ls, key=lambda l: LV[l].area):
                        if l != b and LV[l].area < 0.25 * LV[b].area:
                            f = fit([LV[q] for q in keep + [l]])
                            if f and f[0] >= opt.get('loss', 0.8) * min(k1, opt.get('fine', 2.6)):
                                keep.append(l)
                    rest = [l for l in ls if l not in keep]
                    return split(keep) + split(rest) if rest else [(k, p)]
            return [(k, p)]

        for r in sorted(grp, key=lambda r: min(grp[r])):
            out += split(grp[r])
        q = (-len(out), np.mean([math.log(k) for k, _ in out]))
        if best is None or q > best[0]:
            best = (q, LV, out)
    return best[1], best[2]


rng = np.random.default_rng(5)


def noise():
    o = np.zeros((H * Q, W * Q), F32)
    for k, w in ((5, 1), (16, 0.6), (70, 0.35), (300, 0.25)):
        o += w * cv2.resize(rng.random((k, int(k * 1.5)), F32), (W * Q, H * Q), interpolation=cv2.INTER_CUBIC)
    return (o - o.min()) / (o.max() - o.min())


def paper():
    n = noise()[..., None]
    im = np.array((158, 122, 74.0), F32) * (1 - n) + np.array((206, 170, 114.0), F32) * n
    yy, xx = np.mgrid[0 : H * Q, 0 : W * Q]
    vg = np.clip(((xx / (W * Q) - 0.5) ** 2 + (yy / (H * Q) - 0.5) ** 2) * 1.5 - 0.12, 0, 0.5)[..., None]
    return (im * (1 - vg)).astype(F32)


PAPER = paper()


def raster(a, k):
    """A level as turned grids at k*Q pixels a yard: heights, kinds, colors."""
    PX = k * Q
    m = 6
    s = max(PX, 0.8)
    x1, y1 = a.x.max() + m, a.y.max() + m
    gw = int((y1 - a.y.min() + m) / G) + 1
    gh = int((x1 - a.x.min() + m) / G) + 1
    q, p = ((y1 - a.y) / G).astype(int), ((x1 - a.x) / G).astype(int)
    o = np.argsort(a.z)
    M = np.zeros((gh, gw), F32)
    Z = np.zeros((gh, gw), F32)
    Wt = np.zeros((gh, gw), np.uint8)
    M[p, q] = 1
    Z[p[o], q[o]] = a.z[o]
    Wt[p[o], q[o]] = a.k[o] == 2
    # cracks and small holes are closed where the floor goes on beyond them
    B = M > 0
    cl = cv2.morphologyEx(B.astype(np.uint8), cv2.MORPH_CLOSE, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (7, 7))) > 0
    ix = ni.distance_transform_edt(~B, return_distances=False, return_indices=True)
    Z = Z[tuple(ix)]
    Wt = Wt[tuple(ix)]
    flat = (cv2.dilate(Z, np.ones((5, 5))) - cv2.erode(Z, np.ones((5, 5)))) < 2.5
    B |= cl & flat
    n, lb, st, _ = cv2.connectedComponentsWithStats((~B).astype(np.uint8))
    sm = np.nonzero(st[1:, 4] < (5 / G) ** 2)[0] + 1
    B |= np.isin(lb, sm)
    n, lb, st, _ = cv2.connectedComponentsWithStats(B.astype(np.uint8))
    B &= ~np.isin(lb, np.nonzero(st[1:, 4] < (4 / G) ** 2)[0] + 1)
    Z = ni.median_filter(Z, size=5)
    # to pixels
    w, h = max(4, int(gw * G * PX)), max(4, int(gh * G * PX))
    up = lambda g, i=cv2.INTER_LINEAR: cv2.resize(g, (w, h), interpolation=i if PX * G >= 1 else cv2.INTER_AREA)
    B = up(cv2.GaussianBlur(B.astype(F32), (0, 0), 1.1)) > 0.5
    Z = up(Z)
    Wt = up(cv2.GaussianBlur(Wt.astype(F32), (0, 0), 1.5)) > 0.5
    wide = max(1.5 * PX, 2.2 * Q)
    dst, ix = cv2.distanceTransformWithLabels((~B).astype(np.uint8), cv2.DIST_L2, 5, labelType=cv2.DIST_LABEL_PIXEL)
    ys, xs = np.nonzero(B)
    tab = np.zeros(ix.max() + 1, F32)
    tab[ix[ys, xs]] = Z[ys, xs]
    Zf = tab[ix]
    wall = (dst > 0) & (dst <= wide)
    HH = np.where(wall, Zf + WALL, Z)
    K = np.where(B, np.where(Wt, 3, 1), np.where(wall, 2, 0)).astype(np.uint8)
    inn = cv2.distanceTransform(B.astype(np.uint8), cv2.DIST_L2, 5) / PX
    yy, xx = np.mgrid[0:h, 0:w]
    tl = 4 * PX if 4 * PX >= 9 * Q else 8 * PX if 8 * PX >= 9 * Q else 16 * PX
    lw = 0.7 * Q
    grid = (xx % tl < lw) | (yy % tl < lw)
    tile = cv2.resize(rng.random((int(h / tl) + 2, int(w / tl) + 2), F32), None, fx=tl, fy=tl, interpolation=cv2.INTER_NEAREST)[:h, :w]
    if tile.shape != (h, w):
        tile = cv2.resize(tile, (w, h), interpolation=cv2.INTER_NEAREST)
    alb = (0.92 + 0.12 * tile) * np.where(grid, 0.88, 1) * (0.70 + 0.30 * np.clip(inn / 3.5, 0, 1))
    alb = np.where(Wt & B, 0.94 + 0.10 * np.sin(xx / PX * 1.3 + np.sin(yy / PX * 0.9) * 1.5) * np.sin(yy / PX * 1.7), alb).astype(F32)
    c, sn = turn(a.yaw)
    nw, nh = int(w * c + h * abs(sn)) + 4, int(w * abs(sn) + h * c) + 4
    # page place of a grid pixel (gx, gy): y = y1 - gx / PX, x = x1 - gy / PX
    u0, v0 = uv(x1, y1, a.yaw)
    A = np.array([[c, -sn, 0], [sn, c, 0]])
    cor = np.array([[0, 0], [w, 0], [0, h], [w, h]]) @ A[:, :2].T
    mn = cor.min(0) - 2
    A[:, 2] = -mn
    wa = lambda g, i=cv2.INTER_NEAREST: cv2.warpAffine(g, A, (nw, nh), flags=i)
    a.off = (u0 * PX + mn[0], v0 * PX + mn[1])
    return wa(HH.astype(F32)), wa(K), wa(alb), PX


def paint(im, a, k, pos, G1):
    HH, K, alb, PX = G1
    nh, nw = K.shape
    cp = a.cp
    sh = np.ones((nh, nw), F32)
    T = np.where(K > 0, HH, -9999).astype(F32)
    for i in range(1, 20):
        t = i * 0.4
        o, ou = int(t * PX * 0.75), int(t * PX * 0.45)
        if o >= nw or ou >= nh:
            break
        R = np.full_like(T, -9999)
        R[ou:, o:] = T[: nh - ou, : nw - o]
        sh[R > HH + t * 0.8 + 1.1] = 0.62
    sh = cv2.GaussianBlur(sh, (0, 0), 1.5)
    ks = max(3, int(5 * PX) | 1)
    mn = cv2.erode(np.where(K > 0, HH, 9999).astype(F32), np.ones((ks, 1), np.uint8))
    ln = np.clip(HH - mn + 4, 4, 30) * cp * PX
    u = np.clip((HH - a.lo) / max(a.hi - a.lo, 6), 0, 1)[..., None]
    lo, hi = np.array((158, 126, 84.0)), np.array((240, 218, 172.0))
    top = (lo * (1 - u) + hi * u) * (alb * sh)[..., None]
    wat = np.array((92, 140, 150.0)) * (1 - u * 0.0)
    top[K == 3] = ((np.array((74, 118, 132.0)) * (1 - u) + np.array((120, 168, 176.0)) * u) * (alb * sh)[..., None])[K == 3]
    top[K == 2] = (112, 96, 82)
    side = np.where((K == 2)[..., None], np.array((92, 76, 62.0)), np.where((K == 3)[..., None], np.array((60, 84, 88.0)), np.array((120, 94, 62.0))))
    Hp = ((HH - a.lo) * cp * PX).astype(F32)
    c = np.ascontiguousarray
    ox, oy = pos[0] * Q + a.off[0], pos[1] * Q + a.off[1] * DEP
    L.draw(nw, nh, P(c(Hp)), P(c(K)), P(c(ln.astype(F32))), P(c(top.astype(F32))), P(c(side.astype(F32))), ctypes.c_float(DEP), ctypes.c_float(round(ox)), ctypes.c_float(oy), W * Q, H * Q, P(im))


def at(a, pos, k, x, y, z):
    u, v = uv(x, y, a.yaw)
    return pos[0] + u * k, pos[1] + (v * DEP - (z - a.lo) * a.cp) * k


def page(LV, k, pos, lines=()):
    im = PAPER.copy()
    sh = np.zeros((H * Q // 4, W * Q // 4), F32)
    RS = {}
    for l in pos:
        a = LV[l]
        X = ((pos[l][0] + a.u * k + 8) * Q / 4).astype(int)
        Y = ((pos[l][1] + a.sy * k + (14 if k > 1 else 8)) * Q / 4).astype(int)
        ok = (X >= 0) & (Y >= 0) & (X < W * Q // 4) & (Y < H * Q // 4)
        sh[Y[ok], X[ok]] = 1
    im *= (1 - 0.45 * cv2.resize(cv2.GaussianBlur(cv2.dilate(sh, np.ones((3, 3))), (0, 0), 3.5 * Q), (W * Q, H * Q)))[..., None]
    im = np.ascontiguousarray(np.clip(im, 0, 255).astype(np.uint8))
    for l in sorted(pos, key=lambda l: pos[l][1] + LV[l].sy.max() * k):
        paint(im, LV[l], k, pos[l], raster(LV[l], k))
    for p, q in lines:
        p, q = np.array(p) * Q, np.array(q) * Q
        D = np.hypot(*(q - p))
        t = 0
        while t < D:
            a, b = p + (q - p) * t / D, p + (q - p) * min(t + 9 * Q, D) / D
            i = lambda v: tuple(int(round(e)) for e in v)
            cv2.line(im, i(a), i(b), (30, 60, 80), 5 * Q, cv2.LINE_AA)
            cv2.line(im, i(a), i(b), (120, 200, 235), 3 * Q, cv2.LINE_AA)
            t += 16 * Q
    im = cv2.resize(im, (W, H), interpolation=cv2.INTER_AREA)
    cv2.rectangle(im, (0, 0), (W - 1, H - 1), (92, 64, 30), 3)
    return im


def joins(d, LV):
    """Where two levels meet: one place each way through, as (level, level, x, y, z)."""
    out = []
    J = d['J']
    for a in range(d['lv'].max() + 1):
        for b in range(a + 1, d['lv'].max() + 1):
            t = J[(J[:, 0] == a) & (J[:, 1] == b)][:, 2]
            if len(t) < 3:
                continue
            x, y, z = d['x0'] + (d['c'][t] % d['w'] + 0.5) * G, d['y0'] + (d['c'][t] // d['w'] + 0.5) * G, d['z'][t]
            left = np.ones(len(t), bool)
            X = np.stack([x, y, z * 1.5], 1)
            while left.any():
                g = np.zeros(len(t), bool)
                g[np.nonzero(left)[0][0]] = 1
                while True:
                    m = X[g].mean(0)
                    g2 = left & (np.linalg.norm(X - m, axis=1) < 22)
                    if (g2 == g).all() or not g2.any():
                        break
                    g = g2 | (g & False) if g2.any() else g
                    if g.sum() == 0:
                        break
                if not g.any():
                    g[np.nonzero(left)[0][0]] = 1
                if g.sum() >= 3:
                    i = np.nonzero(g)[0]
                    i = i[np.linalg.norm(X[i] - X[i].mean(0), axis=1).argmin()]
                    out.append((a, b, float(x[i]), float(y[i]), float(z[i]), int(g.sum())))
                left &= ~g
    return out


def find(d, x, y, z, ok=None):
    """The level a place is on: a floor under it, else the nearest one around."""
    for r, dz in ((3, 5), (8, 8), (20, 14), (45, 60)):
        c = d['c']
        first = d.setdefault('first', np.searchsorted(c, np.arange(d['w'] * d['h'] + 1)))
        q, p = int((x - d['x0']) / G), int((y - d['y0']) / G)
        k = int(r / G)
        best = (9e9, -1)
        for a in range(max(0, p - k), min(d['h'], p + k + 1)):
            if not 0 <= a < d['h']:
                continue
            i, j = first[a * d['w'] + min(d['w'] - 1, max(0, q - k))], first[a * d['w'] + max(0, min(d['w'] - 1, q + k)) + 1]
            if i >= j:
                continue
            l = d['lv'][i:j]
            zz = np.abs(d['z'][i:j] - z)
            D = np.hypot((c[i:j] % d['w'] - q) * G, (a - p) * G) + zz * (1.0 if r < 20 else 0.6)
            D = np.where((l >= 0) & (zz < dz), D, 9e9)
            t = D.argmin()
            if D[t] < best[0]:
                best = (D[t], i + t)
        if best[1] >= 0:
            i = best[1]
            return int(d['lv'][i]), float(d['z'][i]), d['x0'] + (c[i] % d['w'] + 0.5) * G, d['y0'] + (c[i] // d['w'] + 0.5) * G, best[0]
    return None


def prune(d, pts, opt={}):
    lv = d['lv']
    n = lv.max() + 1
    ar = np.bincount(lv[lv >= 0], minlength=n) * G * G
    pop = np.bincount(lv[d['hs'][d['hs'] >= 0]].clip(0), minlength=n)
    must = set()
    for p in pts:
        f = find(d, *p)
        if f and ar[f[0]] >= 500:
            must.add(f[0])
        elif f:
            keep = lv.copy()
            lv[lv == f[0]] = -1
            g = find(d, *p)
            d['lv'] = lv = keep
            if not g or g[4] > 45:
                must.add(f[0])
    for e in d['ent']:
        f = find(d, *e)
        if f and f[4] < 15:
            must.add(f[0])
    E = collections.defaultdict(set)
    for a, b, _ in d['J']:
        E[a].add(b)
        E[b].add(a)
    alive = set(range(n))
    must |= set(opt.get('keep_levels', ()))

    def whole():
        # do the kept ones that were joined stay joined?
        seen = {}
        k = 0
        for s in alive:
            if s in seen:
                continue
            q = [s]
            seen[s] = k
            while q:
                a = q.pop()
                for b in E[a]:
                    if b in alive and b not in seen:
                        seen[b] = k
                        q.append(b)
            k += 1
        return {a: seen[a] for a in must if a in seen}

    part = lambda w: sorted(tuple(sorted(a for a in w if w[a] == k)) for k in set(w.values()))
    w0 = part(whole())
    for l in sorted(alive - must, key=lambda l: (pop[l], ar[l])):
        if pop[l] < max(3, opt.get('few', 0.04) * pop.sum()) or ar[l] < 0.02 * ar.sum():
            alive.discard(l)
            if part(whole()) != w0:
                alive.add(l)
    ids = sorted(alive)
    mp = np.full(n + 1, -1)
    mp[ids] = range(len(ids))
    d['lv'] = mp[lv].astype(int)
    J = d['J']
    J = np.stack([mp[J[:, 0]], mp[J[:, 1]], J[:, 2]], 1) if len(J) else J.reshape(0, 3)
    d['J'] = J[(J[:, 0] >= 0) & (J[:, 1] >= 0)]
    return d


def few(J, d):
    """At most two joins between two levels, the widest, far from each other; none where both sides are water."""
    out = []
    for ab in {(j[0], j[1]) for j in J}:
        got = []
        for j in sorted([j for j in J if (j[0], j[1]) == ab], key=lambda j: -j[5]):
            if len(got) < 2 and all(math.hypot(j[2] - g[2], j[3] - g[3]) > 60 for g in got) and not (got and j[5] < 0.35 * got[0][5]):
                got.append(j)
        out += got
    return sorted(out)


# ---- output ----


def dxt1(rgb):
    """A BLP2 file, DXT1, without mipmaps."""
    h, w = rgb.shape[:2]
    b = rgb.reshape(h // 4, 4, w // 4, 4, 3).transpose(0, 2, 1, 3, 4).reshape(-1, 16, 3).astype(np.float32)
    n = len(b)
    mid = b.mean(1, keepdims=True)
    d = b - mid
    v = np.ones((n, 3), np.float32) * (d.max(1) - d.min(1) + 1e-3)
    for _ in range(4):
        v = np.einsum('nij,ni->nj', d, np.einsum('nij,nj->ni', d, v))
        v /= np.linalg.norm(v, axis=1, keepdims=True) + 1e-6
    t = np.einsum('nij,nj->ni', d, v)
    lo, hi = t.min(1, keepdims=True), t.max(1, keepdims=True)
    pad = (hi - lo) / 16
    to = lambda c: (np.rint(c[:, 0].clip(0, 255) * 31 / 255).astype(int) << 11) | (np.rint(c[:, 1].clip(0, 255) * 63 / 255).astype(int) << 5) | np.rint(c[:, 2].clip(0, 255) * 31 / 255).astype(int)
    a, z = to(mid[:, 0] + v * (hi - pad)), to(mid[:, 0] + v * (lo + pad))
    e0, e1 = np.maximum(a, z), np.minimum(a, z)
    back = lambda c: np.stack([(c >> 11) * 255 / 31, (c >> 5 & 63) * 255 / 63, (c & 31) * 255 / 31], 1)
    p, q = back(e0), back(e1)
    T = np.stack([p, q, (2 * p + q) / 3, (p + 2 * q) / 3], 1)
    code = ((b[:, :, None] - T[:, None]) ** 2).sum(3).argmin(2).astype(np.uint64)
    code[e0 == e1] = 0
    out = np.zeros(n, np.dtype([('a', '<u2'), ('b', '<u2'), ('c', '<u4')]))
    out['a'], out['b'], out['c'] = e0, e1, (code << (np.arange(16, dtype=np.uint64) * 2)).sum(1)
    data = out.tobytes()
    return struct.pack('<4sI4B2I', b'BLP2', 1, 2, 0, 0, 0, w, h) + struct.pack('<16I', 1172, *[0] * 15) + struct.pack('<16I', len(data), *[0] * 15) + bytes(1024) + data


def tga(name, img):
    h, w = img.shape[:2]
    open(os.path.join(JOURNAL, 'Art', 'Instances', name), 'wb').write(struct.pack('<12B2H2B', 0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0, w, h, 32, 8) + img[::-1, :, [2, 1, 0, 3]].tobytes())


def pins():
    """pins.tga, eight cells of 32: boss, boss killed, rare, way in, a way to another page, a point (an icon goes on it), and the ring; and arrow.tga, the player."""
    k = 8
    out = np.zeros((32, 256, 4), np.uint8)

    def cell(i, shapes):
        # shapes: (function that fills a mask, color), later ones on top
        rgb = np.zeros((32 * k, 32 * k, 3), F32)
        a = np.zeros((32 * k, 32 * k), F32)
        for f, c in shapes:
            m = np.zeros((32 * k, 32 * k), np.uint8)
            f(m)
            m = m[..., None] > 0
            rgb = np.where(m, np.array(c, F32), rgb)
            a = np.maximum(a, m[..., 0] * 255.0)
        s = lambda g: cv2.resize(g, (32, 32), interpolation=cv2.INTER_AREA)
        w = s(a)
        col = s(rgb * (a[..., None] / 255)) / np.maximum(w[..., None] / 255, 1e-3)
        return np.dstack([np.where(w[..., None] > 0, col, shapes[-1][1]).clip(0, 255), w]).astype(np.uint8)

    disc = lambda r, t=-1, y=0: (lambda m: cv2.circle(m, (16 * k, 16 * k + y), int(r * k), 255, t if t < 0 else int(t * k)))
    for i, c in enumerate(((150, 24, 20), (96, 92, 88), (74, 60, 120), (36, 110, 60), (38, 92, 120), (44, 38, 32))):
        light = [min(255, int(v * 1.35 + 18)) for v in c]
        out[:, i * 32 : i * 32 + 32] = cell(
            i,
            [
                (disc(15.5), (24, 14, 6)),
                (disc(14.6), (255, 214, 90) if i not in (1, 5) else (170, 164, 150)),
                (disc(12.2), c),
                (lambda m: cv2.ellipse(m, (16 * k, 12 * k), (8 * k, 5 * k), 0, 0, 360, 255, -1), light),
                (lambda m: cv2.ellipse(m, (16 * k, int(14.5 * k)), (10 * k, int(6.5 * k)), 0, 0, 360, 255, -1), c),
            ],
        )
    out[:, 192:224] = cell(6, [(disc(13, 3), (255, 230, 120))])
    tga('pins.tga', out)
    P = lambda q: (lambda m: cv2.fillPoly(m, [np.array(q, F32).__mul__(k).astype(I32)], 255))
    tga(
        'arrow.tga',
        cell(0, [(P([(16, 2), (26, 29), (16, 23), (6, 29)]), (20, 12, 4)), (P([(16, 5.500), (23.500, 26), (16, 20.500), (8.500, 26)]), (255, 220, 70)), (P([(16, 5.500), (16, 20.500), (8.500, 26)]), (255, 244, 170))]),
    )


FINE = 8
ABC = '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz'


def grid(d, l):
    """A level's floor in cells of 8 yards, for finding which level the player is on: west to east, south to north; a letter is the height in 62 steps, a point no floor. Runs of points are written ~<two letters>."""
    q = d['lv'] == l
    c, z = d['c'][q], d['z'][q]
    x, y = d['x0'] + (c % d['w'] + 0.5) * G, d['y0'] + (c // d['w'] + 0.5) * G
    gx, gy = (x // FINE).astype(int), (y // FINE).astype(int)
    a, b = gx.min(), gy.min()
    w, h = gx.max() - a + 1, gy.max() - b + 1
    k = (gy - b) * w + gx - a
    n = np.bincount(k, minlength=w * h)
    m = np.bincount(k, z, minlength=w * h) / np.maximum(n, 1)
    lo = m[n > 0].min()
    st = max((m[n > 0].max() - lo) / 61, 0.1)
    t = ''.join('.' if not n[i] else ABC[int(round((m[i] - lo) / st))] for i in range(w * h))
    return a, b, w, round(float(lo), 1), round(float(st), 3), re.sub(r'\.{4,}', lambda r: ''.join('~' + ABC[k // 62] + ABC[k % 62] for k in [3843] * (len(r[0]) // 3843) + [len(r[0]) % 3843] if k), t)


def build(m):
    B, rare = points(m)
    d = levels(m)
    d = prune(d, list(B.values()) + list(rare.values()))
    LV, PG = pages(d, {})
    J = few(joins(d, LV), d)
    # the page with the way in first
    way = [f for f in (find(d, *e) for e in d['ent']) if f and f[4] < 45]
    first = way[0][0] if way else (find(d, *B[min(B)]) or (0,))[0]
    PG.sort(key=lambda p: first not in p[1])
    home = {l: i for i, (k, p) in enumerate(PG) for l in p}

    def pin(p):
        f = find(d, *p)
        if not f:
            return None
        i = home[f[0]]
        k, pos = PG[i]
        x, y = (p[0], p[1]) if f[4] < 6 or math.hypot(f[2] - p[0], f[3] - p[1]) < 2 else (f[2], f[3])
        X, Y = at(LV[f[0]], pos[f[0]], k, x, y, f[1])
        return i + 1, round(X), round(Y)

    ends = []
    pair = 0
    for i, (k, pos) in enumerate(PG):
        near = [(at(LV[a], pos[a], k, x, y, z), at(LV[b], pos[b], k, x, y, z)) for a, b, x, y, z, _ in J if a in pos and b in pos]
        if ARGS.data_only:
            continue
        im = page(LV, k, pos, near)
        if ARGS.preview:
            cv2.imwrite(os.path.join(ARGS.preview, '%d_%d.png' % (m, i + 1)), im[..., ::-1])
        else:
            open(os.path.join(JOURNAL, 'Art', 'Instances', '%d_%d.blp' % (m, i + 1)), 'wb').write(dxt1(cv2.resize(im, (1024, 1024), interpolation=cv2.INTER_CUBIC)))
    for a, b, x, y, z, _ in J:
        if home[a] != home[b]:
            pair += 1
            for s, t in ((a, b), (b, a)):
                k, pos = PG[home[s]]
                X, Y = at(LV[s], pos[s], k, x, y, z)
                ends.append((home[s] + 1, round(X), round(Y), home[t] + 1, pair))
    out = ['\t[%d] = {' % m, '\t\tpages = %d,' % len(PG), '\t\tlevels = {']
    for l, a in enumerate(LV):
        k, pos = PG[home[l]]
        c, s = turn(a.yaw)
        # x on the page = ox + ux * x + uy * y; y on it = oy + vx * x + vy * y - vz * z
        gx, gy, w, lo, st, t = grid(d, l)
        out.append(
            '\t\t\t{ page = %d, ox = %.1f, ux = %.4f, uy = %.4f, oy = %.1f, vx = %.4f, vy = %.4f, vz = %.4f, gx = %d, gy = %d, w = %d, low = %s, step = %s, floor = "%s" },'
            % (home[l] + 1, pos[l][0], s * k, -c * k, pos[l][1] + a.lo * a.cp * k, -c * DEP * k, -s * DEP * k, a.cp * k, gx, gy, w, lo, st, t)
        )
    out.append('\t\t},')
    row = lambda n, q: '\t\t%s = { %s },' % (n, ', '.join('[%d] = { %d, %d, %d }' % ((k,) + v) for k, v in sorted(q.items()) if v))
    out.append(row('bosses', {b: pin(p) for b, p in B.items()}))
    out.append(row('rares', {e: pin(p) for e, p in rare.items()}))
    ways = []
    for e in d['ent']:
        p = pin(e)
        if p and all(p[0] != q[0] or math.hypot(p[1] - q[1], p[2] - q[2]) > 14 for q in ways):
            ways.append(p)
    out.append('\t\tways = { %s },' % ', '.join('{ %d, %d, %d }' % p for p in ways))
    out.append('\t\tends = { %s },' % ', '.join('{ %d, %d, %d, %d, %d }' % p for p in sorted(ends)))
    out.append('\t},')
    lost = [b for b, p in B.items() if not pin(p)] + [e for e, p in rare.items() if not pin(p)]
    print(m, 'pages', [round(k, 2) for k, _ in PG], 'levels', len(LV), 'bosses', len(B), 'rares', len(rare), 'ways', len(ways), 'ends', len(ends), 'NO PLACE ' + str(lost) if lost else '', flush=True)
    return '\n'.join(out)


def painted():
    """The Wrath instances: the client's own maps, so only which floor a boss is on and where."""
    fl = collections.defaultdict(dict)
    for r in dbc('DungeonMap.dbc')[0]:
        fl[r[1]][r[2]] = [real(x) for x in r[3:7]]
    wm, s = dbc('WorldMapArea.dbc')
    area = {r[1]: (s(r[3]), [real(x) for x in r[4:8]]) for r in wm if r[1] not in (0, 1, 530, 571)}
    out = []
    for m in sorted({e[0] for e in ENC.values()} - set(DRAWN)):
        folder, box = area[m]
        floors = sorted(fl[m])
        B, rare = points(m)
        if not floors or m == 603:
            floors = [0] + floors

        def span(f):
            # WorldMapArea holds y1, y2, x1, x2 from the top left; DungeonMap the lowest first
            b = box if f == 0 else fl[m][f]
            return min(b[:2]), max(b[:2]), min(b[2:]), max(b[2:])

        def pin(p, f):
            y0, y1, x0, x1 = span(f)
            X, Y = (y1 - p[1]) / (y1 - y0) * 1002, (x1 - p[0]) / (x1 - x0) * 668
            if not (-1 < X < 1003 and -1 < Y < 669):
                print(m, 'off the map', p, f, round(X), round(Y))
                return None
            return floors.index(f) + 1, round(X), round(Y)

        only = lambda b: FLOORS.get(m, {}).get(b, floors[0] if 1 not in floors else 1)
        row = lambda n, q: '\t\t%s = { %s },' % (n, ', '.join('[%d] = { %d, %d, %d }' % ((k,) + v) for k, v in sorted(q.items()) if v))
        ways = [pin(e[1:4], WAY_IN.get(m, floors[0] if 1 not in floors else 1)) for e in TR.get(m, [])]
        ways = [w for i, w in enumerate(ways) if w and w not in ways[:i]]
        out.append(
            '\n'.join(
                [
                    '\t[%d] = {' % m,
                    '\t\tfolder = "%s", floors = { %s },' % (folder, ', '.join(map(str, floors))),
                    '\t\tboxes = { %s },' % ', '.join('{ %.1f, %.1f, %.1f, %.1f }' % span(f) for f in floors),
                    row('bosses', {b: pin(p, only(b)) for b, p in B.items()}),
                    row('rares', {}),
                    '\t\tways = { %s },' % ', '.join('{ %d, %d, %d }' % w for w in ways),
                    '\t},',
                ]
            )
        )
        print(m, folder, floors, len(B), 'bosses', len(ways), 'ways')
        miss = sorted({e[2] for e in ENC.values() if e[0] == m} - set(B))
        if miss:
            print(m, 'NO PLACE', miss)
    return out


if __name__ == '__main__':
    from multiprocessing import Pool

    TR = trig()
    only = [int(x) for x in ARGS.only.split(',') if x] or DRAWN
    if not ARGS.preview:
        os.makedirs(os.path.join(JOURNAL, 'Art', 'Instances'), exist_ok=True)
    with Pool(2) as p:
        drawn = p.map(build, only, 1)
    if not ARGS.preview:
        pins()
    if ARGS.only:
        sys.exit(0)
    text = '-- Written by tools/build_instance_maps.py; do not edit. What the fields mean is at the top of TofuInstanceMap.lua.\n\nJournal.INSTANCE_MAPS = {\n' + '\n'.join(drawn + painted()) + '\n}\n'
    path = os.path.join(JOURNAL, 'InstanceMapData.lua')
    outside = '\n-- The places outside of instances, written by tools/build_outside_maps.py.'
    old = open(path).read() if os.path.exists(path) else ''
    text += outside + old.split(outside)[1] if outside in old else ''
    open(path, 'w', newline='\n').write(text)
    print(len(text) // 1024, 'KB of Lua')

#!/usr/bin/env python3
"""Tofu Worldview fork: an instance as a 3D model for its Map tab, a 3.3.5a model file made from the server's own floors.

    python3 tools/build_map_model.py --data <server Data folder> --sql <the core's data/sql/base/db_world> --maps 389 --out <wow-tofuworld-internal>/client-patches/assets/map-models

It reads what build_instance_maps.py reads, with that file's own functions, and needs what it needs.

Writes
    <out>/Map<id>.m2, Map<id>00.skin, Map<id>.blp   the model, its triangles, and its picture; client-patches ships them as Interface\\TofuMaps\\...
    addon/Journal/InstanceModelData.lua             where a place of the world is in each model, and where its bosses and ways in are

The model: every level is a grid of cells with the floor's height, a low wall around it, and a picture painted from above (height, slope, tiles, a shadow along the walls). The light is painted in, so the client draws it as it is. The model's middle is MIDDLE yards over its origin and it fits in a ball of 1 yard. Its camera is CAMERA yards away with the angle that ModelView.lua reckons with (2 * HALF_ANGLE), so that file needs no numbers of its own for it.

Limits: a model holds 65,535 corners, and a part of it 65,535 / 3 triangles; the grid gets coarser until both fit.
"""
import argparse
import math
import os
import runpy
import struct
import sys

import cv2
import numpy as np

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ap = argparse.ArgumentParser()
ap.add_argument('--data', required=True)
ap.add_argument('--sql', required=True)
ap.add_argument('--maps', required=True)
ap.add_argument('--out', required=True)
ARGS = ap.parse_args()
sys.argv = ['x', '--data', ARGS.data, '--sql', ARGS.sql, '--data-only']
B = runpy.run_path(os.path.join(HERE, 'tools', 'build_instance_maps.py'), run_name='lib')

HALF_ANGLE, SEEN = 0.4, 2.8  # as in ModelView.lua
SQUARE = math.tan(HALF_ANGLE / math.sqrt(2))
CAMERA = 3.8
MIDDLE = 2 * CAMERA * SQUARE / SEEN
WALL, FOOT, THICK = 6.0, 3.0, 1.8  # yards: a wall over the floor, under it, and how thick
SIZE = 1024  # the picture
SHADES, STRIP = 16, 64  # the walls' part of the picture: columns by how much light they get, from top to foot
LIGHT = np.array([-0.45, 0.35, 0.82]) / np.linalg.norm([-0.45, 0.35, 0.82])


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


def build(d, step):
    levels = [heights(d, l, step) for l in range(d['lv'].max() + 1)]
    low, high = min(np.nanmin(z) for *_, z in levels), max(np.nanmax(z) for *_, z in levels)
    span = max(12, high - low)
    where, side = pack([(z.shape[1] * step, z.shape[0] * step) for *_, z in levels])
    k = SIZE / side
    picture = np.zeros((SIZE, SIZE, 3), np.float32) + (120, 98, 66)
    fall = np.linspace(1, 0.45, STRIP)[:, None, None]
    shades = np.repeat(np.linspace(0.55, 1.15, SHADES), SIZE // SHADES)[None, :, None]
    picture[SIZE - STRIP:] = np.array([112, 82, 50]) * fall * shades
    V, N, T, F = [], [], [], []

    def add(points, normal, uv, faces):
        base = sum(map(len, V))
        V.append(points)
        N.append(normal)
        T.append(uv)
        F.append(np.asarray(faces) + base)

    for (x0, y0, z), (px, py) in zip(levels, where):
        im = paint(x0, y0, z, step, k, low, span)
        r, c = round(py * k), round(px * k)
        im = cv2.copyMakeBorder(im.astype(np.float32), 2, 2, 2, 2, cv2.BORDER_REPLICATE)[:SIZE - STRIP - r + 2, :SIZE - c + 2]
        r, c = max(0, r - 2), max(0, c - 2)
        picture[r:r + im.shape[0], c:c + im.shape[1]] = im[:SIZE - STRIP - r, :SIZE - c]
        at, rim = shape(x0, y0, z, step)
        h, w = z.shape
        used = np.nonzero(~np.isnan(at[:, 2]))[0]
        new = np.full(len(at), -1)
        new[used] = np.arange(len(used))
        jj, ii = np.nonzero(~np.isnan(z))
        a = jj * (w + 1) + ii
        quads = np.concatenate([np.stack([a, a + 1, a + w + 2], 1), np.stack([a, a + w + 2, a + w + 1], 1)])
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
    return np.concatenate(V), np.concatenate(N), np.concatenate(T), np.concatenate(F), picture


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
    zero = track(bytes(36))
    roll = track(bytes(12))
    put(272, 1, struct.pack('<I3f', 1, 2 * HALF_ANGLE, 60, 0.1) + zero + struct.pack('<3f', CAMERA, 0, MIDDLE) + zero + struct.pack('<3f', 0, 0, MIDDLE) + roll)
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


def main():
    os.makedirs(ARGS.out, exist_ok=True)
    rows = []
    for m in map(int, ARGS.maps.split(',')):
        bosses, rares = B['points'](m)
        d = B['prune'](B['levels'](m), list(bosses.values()) + list(rares.values()))
        for step in (2, 2.5, 3, 4, 5, 6, 8):
            V, N, T, F, picture = build(d, step)
            if len(V) <= 65535 and F.size <= 2 * 65535:
                break
        else:
            sys.exit('map %d is too large' % m)
        mid = (V.min(0) + V.max(0)) / 2
        k = 1 / np.linalg.norm(V - mid, axis=1).max()
        W = (V - mid) * k + (0, 0, MIDDLE)
        name = 'Map%d' % m
        for end, data in (('.m2', m2(name, W, N, T)), ('00.skin', skin(W, F)), ('.blp', blp(np.clip(picture, 0, 255).astype(np.uint8)))):
            open(os.path.join(ARGS.out, name + end), 'wb').write(data)

        def pin(p):
            f = B['find'](d, *p)
            return f and '%.4f, %.4f, %.4f' % tuple((np.array([p[0], p[1], f[1]]) - mid) * k)
        bs = {b: pin(p) for b, p in bosses.items()}
        ways = [w for w in map(pin, d['ent']) if w]
        rows.append('\t[%d] = { file = "Interface\\\\TofuMaps\\\\%s.m2", scale = %.7f, x = %.3f, y = %.3f, z = %.3f,\n\t\tbosses = { %s },\n\t\tways = { %s } },\n' % (m, name, k, *mid, ', '.join('[%d] = { %s }' % (b, v) for b, v in sorted(bs.items()) if v), ', '.join('{ %s }' % w for w in ways)))
        print('map %d: cells of %g yards, %d corners, %d triangles, %.0f yards across' % (m, step, len(V), len(F), 2 / k))
    ball = 2 / (2 * CAMERA * SQUARE)
    with open(os.path.join(HERE, 'addon', 'Journal', 'InstanceModelData.lua'), 'w', newline='\n') as f:
        f.write('-- Written by tools/build_map_model.py; do not edit. An instance as a 3D model: scale and x, y, z turn a place of the world into one of the model, measured from its middle; bosses are by their place in the list of encounters, as in InstanceMapData.lua. fit is what ModelView.lua reckons with.\n\nJournal.INSTANCE_MODELS = {\n\tfit = { %.4f, %.4f, %.4f, %.4f },\n\tcamera = %.4f,\n%s}\n' % (MIDDLE, MIDDLE, ball, ball, CAMERA, ''.join(rows)))


main()

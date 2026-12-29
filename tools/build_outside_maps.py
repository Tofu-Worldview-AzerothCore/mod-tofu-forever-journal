#!/usr/bin/env python3
"""Tofu Worldview fork: the flat maps of the places outside of instances, such as Blackrock Mountain (the button Map on an instance's map).

    python3 tools/build_outside_maps.py --models <internal repo>/client-patches/assets/map-models [--preview <folder>]

Draws each place of tools/build_map_model.py (numbers 10001 and on) from its own 3D model: on the parchment of the instances' maps, from above at an angle, north up. Run it after build_map_model.py made one of them anew. It needs numpy, opencv-python, and Pillow.

Reads   the models, and addon/Journal/InstanceModelData.lua
Writes  addon/Journal/Art/Instances/<place>_1.blp, and the end of addon/Journal/InstanceMapData.lua from MARK on, which tools/build_instance_maps.py keeps
"""

import argparse, math, os, re, struct

import cv2
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
JOURNAL = os.path.join(HERE, 'addon', 'Journal')
MARK = '-- The places outside of instances, written by tools/build_outside_maps.py.'
W, H, Q = 1002, 668, 2  # a page, and how much finer it is drawn
TILT = 1.1  # radians from the side; a quarter turn is straight down
EDGE = (60, 60, 46, 52)  # free at the left, top (the buttons), right, and bottom
MIDDLE = 0.7889  # of the models, over their origin
NUMBER = r'(-?[\d.]+)'
# The functions that the instances' maps are drawn with.
SOURCE = open(os.path.join(HERE, 'tools', 'build_instance_maps.py')).read()
SHARED = {'np': np, 'cv2': cv2, 'struct': struct, 'F32': np.float32, 'W': W, 'H': H, 'Q': Q, 'rng': np.random.default_rng(4)}
for name in ('noise', 'paper', 'dxt1'):
    exec(re.search(r'^def %s\(.*?(?=^\S)' % name, SOURCE, re.S | re.M)[0], SHARED)


def rows():
    """The places: number -> its text in the Lua file."""
    text = open(os.path.join(JOURNAL, 'InstanceModelData.lua')).read()
    return {int(i): t for i, t in re.findall(r'\n\t\[(1\d{4})\] = \{(.*?)(?=\n\t\[|\n\}\n)', text, re.S)}


def places(text, name):
    """{ x, y, z ... } of a list of the Lua file: [(what stands before it in brackets or None, (x, y, z))]."""
    m = re.search(r'\b%s = \{(.*?)\} \},?(?=\n|$| )' % name, text)
    return [(int(k) if k else None, tuple(map(float, p))) for k, *p in re.findall(r'(?:\[(\d+)\] = )?\{ ' + ', '.join([NUMBER] * 3), m[1] + '}')] if m else []


def model(folder, i):
    b = open(os.path.join(folder, 'Map%d.m2' % i), 'rb').read()
    n, o = struct.unpack_from('<2I', b, 60)
    v = np.frombuffer(b, '<f4', n * 12, o).reshape(n, 12)
    s = open(os.path.join(folder, 'Map%d00.skin' % i), 'rb').read()
    a = struct.unpack_from('<4I', s, 4)
    corners = np.frombuffer(s, '<u2', a[0], a[1])[np.frombuffer(s, '<u2', a[2], a[3])].reshape(-1, 3)
    # the triangles of a model with several parts count on from each part's first corner
    picture = np.asarray(Image.open(os.path.join(folder, 'Map%d.blp' % i)).convert('RGB'))
    return v[:, :3] - (0, 0, MIDDLE), v[:, 8:10], corners, picture


def look(p):
    """Right, down, and how near, of places of a model seen from above at an angle with north up."""
    p = np.asarray(p, float)
    c, s = math.cos(TILT), math.sin(TILT)
    return np.stack([-p[:, 1], -(p[:, 0] * s + p[:, 2] * c), p[:, 2] * s - p[:, 0] * c], 1)


def draw(p, uv, corners, picture):
    """The model's picture and where there is any: painter's work by a depth of its own, a triangle at a time."""
    h, w = H * Q, W * Q
    out, near = np.zeros((h, w, 3), np.uint8), np.full((h, w), -1e9, np.float32)
    t, u = p[corners], uv[corners] * picture.shape[0]
    for q, m in zip(t, u):
        x0, y0 = np.maximum(np.floor(q[:, :2].min(0)), 0).astype(int)
        x1, y1 = np.minimum(np.ceil(q[:, :2].max(0)), (w - 1, h - 1)).astype(int)
        if x1 < x0 or y1 < y0:
            continue
        (ax, ay), (bx, by), (cx, cy) = q[:, :2]
        d = (bx - ax) * (cy - ay) - (cx - ax) * (by - ay)
        if abs(d) < 1e-9:
            continue
        X, Y = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
        b = ((X - ax) * (cy - ay) - (cx - ax) * (Y - ay)) / d
        c = ((bx - ax) * (Y - ay) - (X - ax) * (by - ay)) / d
        a = 1 - b - c
        z = a * q[0, 2] + b * q[1, 2] + c * q[2, 2]
        part = near[y0 : y1 + 1, x0 : x1 + 1]
        ok = (a >= -1e-6) & (b >= -1e-6) & (c >= -1e-6) & (z > part)
        if not ok.any():
            continue
        part[ok] = z[ok]
        i = np.clip((a * m[0, 0] + b * m[1, 0] + c * m[2, 0])[ok].astype(int), 0, picture.shape[1] - 1)
        j = np.clip((a * m[0, 1] + b * m[1, 1] + c * m[2, 1])[ok].astype(int), 0, picture.shape[0] - 1)
        out[y0 : y1 + 1, x0 : x1 + 1][ok] = picture[j, i]
    return out, near > -1e8


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('--models', required=True)
    ap.add_argument('--preview', default='')
    args = ap.parse_args()
    paper = SHARED['paper']()
    lines = []
    for i, text in sorted(rows().items()):
        v, uv, corners, picture = model(args.models, i)
        s = look(v)
        low, high = s[:, :2].min(0), s[:, :2].max(0)
        k = min((W - EDGE[0] - EDGE[2]) / (high - low)[0], (H - EDGE[1] - EDGE[3]) / (high - low)[1])
        at = np.array([(W + EDGE[0] - EDGE[2]) / 2, (H + EDGE[1] - EDGE[3]) / 2]) - (low + high) / 2 * k
        put = lambda p: look([p])[0, :2] * k + at
        page = np.column_stack([(s[:, :2] * k + at) * Q, s[:, 2]])
        im, there = draw(page, uv, corners, picture)
        shade = cv2.GaussianBlur(np.roll(there.astype(np.float32), (7 * Q, 6 * Q), (0, 1)), (0, 0), 6 * Q)
        im = np.where(there[..., None], np.clip(im * 1.06, 0, 255), paper * (1 - 0.45 * shade[..., None])).astype(np.uint8)
        im = cv2.resize(im, (W, H), interpolation=cv2.INTER_AREA)
        cv2.rectangle(im, (0, 0), (W - 1, H - 1), (92, 64, 30), 3)
        if args.preview:
            cv2.imwrite(os.path.join(args.preview, '%d.png' % i), im[..., ::-1])
        else:
            open(os.path.join(JOURNAL, 'Art', 'Instances', '%d_1.blp' % i), 'wb').write(SHARED['dxt1'](cv2.resize(im, (1024, 1024), interpolation=cv2.INTER_LANCZOS4)))
        origin = put((0, 0, 0))
        axis = [put(np.eye(3)[n]) - origin for n in range(3)]
        listed = lambda name: ', '.join(('[%d] = ' % key if key else '') + '{ 1, %d, %d }' % tuple(np.rint(put(p)).astype(int)) for key, p in places(text, name))
        lines.append('\t[%d] = { whole = { ox = %.1f, ux = %.2f, uy = %.2f, oy = %.1f, vx = %.2f, vy = %.2f, vz = %.2f },\n\t\tdoors = { %s },\n\t\trares = { %s },\n\t\tways = { %s } },' % (i, origin[0], axis[0][0], axis[1][0], origin[1], axis[0][1], axis[1][1], -axis[2][1], listed('doors'), listed('rares'), listed('ways')))
        print(i, len(corners), 'triangles', [len(places(text, n)) for n in ('doors', 'rares', 'ways')], flush=True)
    if not args.preview:
        path = os.path.join(JOURNAL, 'InstanceMapData.lua')
        text = open(path).read().split('\n' + MARK)[0].rstrip('\n') + '\n'
        open(path, 'w', newline='\n').write(text + '\n' + MARK + '\nJournal.OUTSIDE_MAPS = {\n' + '\n'.join(lines) + '\n}\n')


if __name__ == '__main__':
    main()

#!/usr/bin/env python3
"""Tofu Worldview fork: draws the World pages' own art, all of it original: the ring, the round pin, and the dot of the Exploration map's lines, and the Library's shelves, books, and book titles.

    python3 tools/build_world_art.py        (needs cairosvg, numpy, opencv-python, and Pillow)

Writes into addon/Journal/:
    Art/World/icons.tga       256 x 256 in cells of 64: the ring (tinted by the addon) in the 11th and the round pin in the 12th
    Art/World/dot.tga         32 x 32: the dot of a line between two stops
    Art/Library/books.blp     1024 x 512: the leather of a spine (gray, tinted by the addon) and four kinds of metal and ribs over it, each for a title of one, two, and three lines; a scroll's rods and shade; a gravestone; the frame of a plaque; the worn edge of a poster
    Art/Library/wood.blp      the planks of the case; shelf.blp: a board; post.blp: an upright; shade.blp: what a board throws on what is under it
    Art/Library/titles<n>.blp the titles written down a spine: the 3.3.5a client can't turn text
    BookTitles.lua            where each of them is

The bronze, silver, stone, and parchment that plaques, scrolls, and posters are made of are the client's own textures, which the addon draws by their path: nothing of Blizzard's is in this repo.

The titles come from data/library/titles.txt: every readable object of the world database (the audit file journal_library_audit.tsv names them). A title that isn't there shows a blank spine, and its hover still names it.
"""
import io, itertools, os, struct, sys
import cairosvg, cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from build_world_map import dxt5, lua_text

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
JOURNAL = os.path.join(HERE, 'addon', 'Journal')

DOT = '<circle cx="16" cy="16" r="12.5" fill="#fff" stroke-width="4"/>'


def svg(body, w, h, box):
    png = cairosvg.svg2png(('<svg xmlns="http://www.w3.org/2000/svg" viewBox="%s" width="%d" height="%d">%s</svg>' % (box, w, h, body)).encode(), output_width=w, output_height=h)
    return np.array(Image.open(io.BytesIO(png)).convert('RGBA'))


def fill_clear(img):
    """Gives clear texels the color of what is near them, so a scaled edge has no dark rim."""
    a = img[..., 3:].astype(np.float32) / 255
    near = cv2.GaussianBlur(img[..., :3].astype(np.float32) * a, (0, 0), 2)
    weight = cv2.GaussianBlur(a[..., 0], (0, 0), 2)[..., None]
    rgb = np.where(a > 0, img[..., :3], np.where(weight > 1e-4, near / np.maximum(weight, 1e-4), 0))
    return np.dstack([rgb.clip(0, 255).astype(np.uint8), img[..., 3]])


def save(name, img):
    path = os.path.join(JOURNAL, 'Art', *name.split('/')) + '.blp'
    os.makedirs(os.path.dirname(path), exist_ok=True)
    open(path, 'wb').write(dxt5(img))


def save_tga(name, img):
    """An uncompressed 32-bit TGA, bottom row first: for art of many colors, which DXT5 blurs."""
    h, w = img.shape[:2]
    path = os.path.join(JOURNAL, 'Art', *name.split('/')) + '.tga'
    os.makedirs(os.path.dirname(path), exist_ok=True)
    open(path, 'wb').write(struct.pack('<3B2HB4H2B', 0, 0, 2, 0, 0, 0, 0, 0, w, h, 32, 8) + img[::-1, :, [2, 1, 0, 3]].tobytes())


def icons():
    # the ring and the round pin keep the 11th and 12th of 4 by 4 cells, where the addon looks for them
    sheet = np.zeros((256, 256, 4), np.uint8)
    for i, body in ((10, '<circle r="15.7" fill="none" stroke="#160d06" stroke-width="4.4"/><circle r="15.7" fill="none" stroke="#fff" stroke-width="3"/>'), (11, '<circle r="14.500" fill="#160d06"/><circle r="11" fill="#fff"/>')):
        y, x = i // 4 * 64, i % 4 * 64
        sheet[y:y + 64, x:x + 64] = fill_clear(svg(body, 64, 64, '-18 -18 36 36'))
    save_tga('World/icons', sheet)


def dot():
    save_tga('World/dot', fill_clear(svg('<g stroke="#120a04">%s</g>' % DOT, 32, 32, '-1 -1 34 34')))


# --- the Library: painted like the game's own item icons, at twice the size they are shown at -------------------------------------------------

SS = 2  # painted at twice the texture's size, then scaled down
U = 2 * SS  # a pixel of the screen: a texture is shown at half its size
GOLD = ((58, 30, 8), (158, 98, 24), (236, 178, 62), (255, 240, 170))
STEEL = ((24, 28, 36), (84, 94, 108), (150, 164, 180), (232, 240, 248))
HORN = ((30, 14, 6), (92, 52, 24), (150, 96, 48), (226, 178, 112))


def noise(h, w, seed, sizes, stretch=(1, 1)):
    """Soft blots of several sizes, 0 on average: brush strokes when stretched."""
    rng = np.random.default_rng(seed)
    out = np.zeros((h, w), np.float32)
    for size, much in sizes:
        small = rng.normal(0, 1, (max(2, int(h / size / stretch[0]) + 2), max(2, int(w / size / stretch[1]) + 2))).astype(np.float32)
        out += cv2.resize(small, (w, h), interpolation=cv2.INTER_CUBIC) * much
    return out


def ramp(light, colors):
    """A painter's ramp: shadow, body, light, and shine by how lit a pixel is."""
    stops = np.linspace(0, 1, len(colors))
    light = np.clip(light, 0, 1)
    return np.dstack([np.interp(light, stops, [c[i] for c in colors]) for i in range(3)])


def solid(mask, height, seed, rough=.5):
    """How lit a raised shape is: light from the upper left, by the slope of its height."""
    h = cv2.GaussianBlur(height.astype(np.float32), (0, 0), 1.2)
    gx, gy = cv2.Sobel(h, cv2.CV_32F, 1, 0, ksize=3) / 8, cv2.Sobel(h, cv2.CV_32F, 0, 1, ksize=3) / 8
    lit = .42 + (gx * .75 + gy) * .55
    return lit + noise(*mask.shape, seed, ((14, .05 * rough), (6, .04 * rough), (3, .02 * rough)))


def edge_of(mask, width):
    """How far inside a shape a pixel is, 0 at its edge to 1 at width pixels."""
    return np.clip(cv2.distanceTransform((mask > .5).astype(np.uint8), cv2.DIST_L2, 5) / width, 0, 1)


def layer(rgb, mask):
    return np.dstack([np.clip(rgb, 0, 255), np.clip(mask, 0, 1) * 255]).astype(np.float32)


def over(below, above):
    a, b = above[..., 3:] / 255, below[..., 3:] / 255
    out = a + b * (1 - a)
    return np.dstack([(above[..., :3] * a + below[..., :3] * b * (1 - a)) / np.maximum(out, 1e-4), out * 255])


def down(img):
    h, w = img.shape[:2]
    a = img[..., 3:] / 255
    small = cv2.resize(np.dstack([img[..., :3] * a, a]), (w // SS, h // SS), interpolation=cv2.INTER_AREA)
    rgb = small[..., :3] / np.maximum(small[..., 3:], 1e-4)
    return fill_clear(np.dstack([np.clip(rgb, 0, 255), np.clip(small[..., 3] * 255, 0, 255)]).round().astype(np.uint8))


def rounded(h, w, r, inset=0):
    m = np.zeros((h, w), np.uint8)
    i = int(inset)
    cv2.rectangle(m, (i + r, i), (w - 1 - i - r, h - 1 - i), 1, -1)
    cv2.rectangle(m, (i, i + r), (w - 1 - i, h - 1 - i - r), 1, -1)
    for y in (i + r, h - 1 - i - r):
        for x in (i + r, w - 1 - i - r):
            cv2.circle(m, (x, y), r, 1, -1)
    return m.astype(np.float32)


def dark_line(mask, width=3):
    """The dark outline the game's icons have, just inside the shape."""
    return layer(np.zeros((*mask.shape, 3)) + (14, 8, 5), mask * (1 - edge_of(mask, width) ** 1.5) * .95)


def leather(w, h):
    """The leather of a spine, gray: the addon tints it."""
    w, h = w * SS, h * SS
    mask = rounded(h, w, 9)
    x = np.linspace(-1, 1, w)[None, :]
    curve = .30 + .50 * np.sqrt(np.clip(1 - (x * .98) ** 2, 0, 1)) + .30 * np.exp(-((x + .38) / .17) ** 2) - .15 * np.clip(x, 0, 1)
    lit = np.repeat(curve, h, 0) * (1 + noise(h, w, 31 + w, ((40, .05), (10, .045), (4, .05), (2, .04)), (1.4, 1)))
    # worn at the edges, with fine scratches down the leather
    lit += (1 - edge_of(mask, 12)) * np.clip(noise(h, w, 5 + w, ((10, .3),)), 0, 1) * .5
    lit += np.clip(noise(h, w, 77 + w, ((2, .5),), (14, 1)) - .75, 0, 1) * .16
    g = np.clip(lit * 215, 0, 255)
    return over(layer(np.dstack([g] * 3), mask), dark_line(mask, 1.8 * U))


def fittings(kind, w, h):
    """The metal and the ribs of a spine, over its leather. They stay clear of the middle, where the title is."""
    w, h = w * SS, h * SS
    x = np.abs(np.linspace(-1, 1, w))[None, :]
    curve = np.sqrt(np.clip(1 - (np.linspace(-1, 1, w)[None, :] * .97) ** 2, 0, 1))
    out = layer(np.zeros((h, w, 3)), np.zeros((h, w)))
    y = np.arange(h)[:, None].astype(np.float32)
    cap = 12 * U
    for end in (0, 1):
        yy = y if end == 0 else h - 1 - y
        if kind == 0:    # gold caps with a point to the middle
            m = (yy < cap - 7 * U * x ** .8 + 1 * U)
        elif kind == 1:  # riveted steel
            m = np.repeat(yy < cap - 2 * U, w, 1)
        elif kind == 2:  # two raised ribs with gold on them
            m = np.repeat(((yy > 3 * U) & (yy < 6 * U)) | ((yy > 9 * U) & (yy < 12 * U)), w, 1)
        else:            # gold corners
            m = (yy < 1 * U + (cap - 1 * U) * np.clip(x * 1.25 - .12, 0, 1)) | (yy < 3 * U)
        m = (m & (rounded(h, w, 9) > .5)).astype(np.float32)
        rise = edge_of(m, 2.2 * U) ** .7 * 5
        lit = solid(m, rise * 3, 11 + kind + w, .8) * (.62 + .5 * curve) + .16 * curve * np.exp(-((np.linspace(-1, 1, w)[None, :] + .35) / .22) ** 2)
        if kind in (0, 3):   # an engraved line that follows the edge
            d = cv2.distanceTransform(m.astype(np.uint8), cv2.DIST_L2, 5)
            lit -= .34 * np.exp(-((d - 3.4 * U) / (.55 * U)) ** 2) - .16 * np.exp(-((d - 4.4 * U) / (.5 * U)) ** 2)
        shade = cv2.GaussianBlur(np.roll(m, 2 * U if end == 0 else U, 0), (0, 0), 1.6 * U) * (1 - m) * (rounded(h, w, 9))
        out = over(out, layer(np.zeros((h, w, 3)), shade * .7))
        out = over(out, layer(ramp(lit, STEEL if kind == 1 else GOLD), m))
        out = over(out, dark_line(m, 1.5 * U))
        studs = ((w * .22, 5.5 * U), (w * .78, 5.5 * U)) if kind == 1 else ((w * .5, 5.5 * U),) if kind == 0 else ()
        for sx, sy in studs:
            sy = sy if end == 0 else h - 1 - sy
            yg, xg = np.mgrid[0:h, 0:w]
            r = np.hypot(xg - sx, yg - sy) / (2.5 * U)
            ball = np.clip(1.1 - np.hypot(xg - sx + 1.6 * U * .6, yg - sy + 1.6 * U * .6) / (3.2 * U), 0, 1)
            colors = ((40, 4, 4), (150, 18, 14), (226, 60, 36), (255, 214, 190)) if kind == 0 else STEEL
            out = over(out, layer(np.zeros((h, w, 3)), np.clip((1.45 - r) * 3, 0, 1) * .8))
            out = over(out, layer(ramp(ball, colors), np.clip((1 - r) * 4, 0, 1)))
    return out


def rolled(w, h):
    """A scroll's rods and its shade. The parchment between them is the client's own."""
    w, h = w * SS, h * SS
    out = layer(np.zeros((h, w, 3)), np.zeros((h, w)))
    inset, rod = 4 * U, 9 * U
    x = np.linspace(-1, 1, w - 2 * inset)[None, :]
    shade = np.zeros((h, w), np.float32)
    shade[rod - 3 * U:h - rod + 3 * U, inset:w - inset] = np.clip(np.abs(x) ** 2.6 * .78 + .16 * np.clip(x, 0, 1), 0, .85)
    for end in (rod, h - rod):
        shade = np.maximum(shade, .62 * np.exp(-np.abs(np.arange(h)[:, None] - end) / (4 * U)) * (shade > 0))
    out = over(out, layer(np.zeros((h, w, 3)) + (44, 22, 6), shade))
    for top in (0, h - rod):
        m = np.zeros((h, w), np.float32)
        m[top:top + rod, :] = rounded(rod, w, 3 * U)
        yy = np.linspace(-1, 1, rod)[:, None]
        body = np.zeros((h, w), np.float32)
        body[top:top + rod] = .22 + .5 * np.sqrt(np.clip(1 - yy ** 2, 0, 1)) + .34 * np.exp(-((yy + .42) / .2) ** 2)
        body += noise(h, w, 91 + top, ((12, .07), (4, .05)), (1, 3))
        out = over(out, layer(ramp(body, HORN), m))
        knob = m.copy()
        knob[:, 5 * U:w - 5 * U] = 0
        out = over(out, layer(ramp(body + .04, GOLD), knob))
        out = over(out, dark_line(knob, 1.3 * U))
        out = over(out, dark_line(m, 1.6 * U))
    return out


def gravestone(w, h):
    w, h = w * SS, h * SS
    m = np.zeros((h, w), np.uint8)
    foot = 12 * U
    cv2.ellipse(m, (w // 2, int(h * .36)), (w // 2 - 5 * U, int(h * .36) - 1), 0, 180, 360, 1, -1)
    m[int(h * .36):h - foot + 2, 5 * U:w - 5 * U + 1] = 1
    rng = np.random.default_rng(3)  # chips out of its edge
    ring = np.argwhere(cv2.morphologyEx(m, cv2.MORPH_GRADIENT, np.ones((3, 3), np.uint8)) > 0)
    for y, x in ring[rng.choice(len(ring), 16)]:
        if y < h - foot - 6:
            cv2.circle(m, (int(x), int(y)), int(rng.integers(2, 6)), 0, -1)
    base = np.zeros((h, w), np.uint8)
    base[h - foot:h, :] = rounded(foot, w, 2 * U).astype(np.uint8)
    out = layer(np.zeros((h, w, 3)), np.zeros((h, w)))
    stone = ((24, 26, 30), (84, 88, 92), (140, 144, 144), (216, 218, 208))
    for k, part in enumerate((m, base)):
        part = part.astype(np.float32)
        rise = edge_of(part, 4 * U) * 8
        rough = noise(h, w, 44 + k, ((60, .06), (16, .045), (6, .05), (3, .045)))
        lit = solid(part, rise, 60 + k, 1) + rough - .05
        if k == 0:
            d = cv2.distanceTransform(part.astype(np.uint8), cv2.DIST_L2, 5)
            lit -= .24 * np.exp(-((d - 5 * U) / (.7 * U)) ** 2) - .15 * np.exp(-((d - 6.2 * U) / (.7 * U)) ** 2)
            for path in (((.80, .13), (.70, .22), (.74, .31), (.64, .38)), ((.09, .80), (.2, .74), (.24, .66))):
                crack = np.zeros((h, w), np.uint8)
                cv2.polylines(crack, [np.array([(int(a * w), int(b * h)) for a, b in path], np.int32)], False, 255, U, cv2.LINE_AA)
                c = crack / 255.
                lit += np.roll(c, (U, U), (0, 1)) * .16 - c * .42
        rgb = ramp(lit, stone)
        moss = np.clip(noise(h, w, 8 + k, ((20, .6), (7, .5))) + np.linspace(-1.5, .75, h)[:, None], 0, 1) * .75
        rgb = rgb * (1 - moss[..., None]) + ramp(lit * .95, ((14, 22, 8), (52, 74, 26), (104, 128, 48), (170, 190, 96))) * moss[..., None]
        out = over(out, layer(rgb, part))
        out = over(out, dark_line(part, 1.6 * U))
    return out


def plate(w, h):
    """The raised frame of a plaque with its bolts, gray: the addon tints it like the metal or stone it holds."""
    w, h = w * SS, h * SS
    m = rounded(h, w, 3 * U)
    band = 6 * U
    ring = m.copy()
    ring[band:h - band, band:w - band] = 0
    d = np.minimum(edge_of(m, band / 2), 1)
    inner = np.zeros((h, w), np.float32)
    inner[band:h - band, band:w - band] = 1
    dist = np.minimum(cv2.distanceTransform((m > 0).astype(np.uint8), cv2.DIST_L2, 5), cv2.distanceTransform((inner < 1).astype(np.uint8), cv2.DIST_L2, 5))
    lit = solid(ring, np.clip(dist / (band * .42), 0, 1) ** .8 * 9, 21, 1) + .10
    out = layer(np.dstack([np.clip(lit * 235, 0, 255)] * 3), ring)
    # the shade the frame throws on the plate
    fall = np.zeros((h, w), np.float32)
    yg, xg = np.mgrid[0:h, 0:w]
    near = np.minimum(np.minimum(xg - band, yg - band) * 1.0, np.minimum(w - band - xg, h - band - yg) * 1.8)
    fall[band:h - band, band:w - band] = np.exp(-np.clip(near, 0, None) / (3.2 * U))[band:h - band, band:w - band] * .75
    out = over(layer(np.zeros((h, w, 3)) + 6, fall), out)
    for sx in (3.4 * U, w - 3.4 * U):
        for sy in (3.4 * U, h - 3.4 * U):
            r = np.hypot(xg - sx, yg - sy) / (2.3 * U)
            ball = np.clip(1.15 - np.hypot(xg - sx + U, yg - sy + U) / (3 * U), 0, 1)
            out = over(out, layer(np.zeros((h, w, 3)), np.clip((1.5 - r) * 3, 0, 1) * .7))
            out = over(out, layer(np.dstack([ball * 255] * 3), np.clip((1 - r) * 4, 0, 1)))
    lines = np.maximum(1 - edge_of(m, 1.5 * U), np.exp(-((cv2.distanceTransform((inner < 1).astype(np.uint8), cv2.DIST_L2, 5)) / (.9 * U)) ** 2) * ring)
    return over(out, layer(np.zeros((h, w, 3)) + (10, 7, 5), lines * m * .9))


def nailed(w, h):
    """The worn edge and the nail of a poster, over the client's parchment."""
    w, h = w * SS, h * SS
    m = np.ones((h, w), np.float32)
    d = edge_of(np.pad(m, 1)[1:-1, 1:-1], 1)
    yg, xg = np.mgrid[0:h, 0:w]
    near = np.minimum(np.minimum(xg, w - 1 - xg), np.minimum(yg, h - 1 - yg)).astype(np.float32)
    burn = np.clip(1 - (near + noise(h, w, 15, ((12, 3 * U), (5, 1.5 * U)))) / (7 * U), 0, 1) ** 1.4
    out = layer(np.zeros((h, w, 3)) + (52, 24, 6), burn * .85)
    out = over(out, layer(np.zeros((h, w, 3)) + (16, 8, 3), np.clip(1 - near / (1.2 * U), 0, 1)))
    sx, sy = w / 2, 6 * U
    r = np.hypot(xg - sx, yg - sy) / (3 * U)
    out = over(out, layer(np.zeros((h, w, 3)), np.clip(1.4 - np.hypot(xg - sx - U, yg - sy - 2 * U) / (3 * U), 0, 1) * .6))
    return over(out, layer(ramp(np.clip(1.1 - np.hypot(xg - sx + U, yg - sy + U) / (3.6 * U), 0, 1), STEEL), np.clip((1 - r) * 4, 0, 1)))


# On the sheet, in its pixels: name -> x, y, width, height, and how to paint it. Shown at half this size.
SPINES = (52, 80, 106)  # a title of one, two, or three lines
SPINE_HIGH = 212


def books():
    sheet = np.zeros((512, 1024, 4), np.uint8)
    at, x, y, tall = {}, 0, 0, 0
    todo = [('leather%d' % (i + 1), w, SPINE_HIGH, lambda w=w: leather(w, SPINE_HIGH)) for i, w in enumerate(SPINES)]
    todo += [('fit%d_%d' % (k, i + 1), w, SPINE_HIGH, lambda w=w, k=k: fittings(k, w, SPINE_HIGH)) for k in range(4) for i, w in enumerate(SPINES)]
    todo += [('scroll%d' % (i + 1), w + 12, SPINE_HIGH, lambda w=w: rolled(w + 12, SPINE_HIGH)) for i, w in enumerate(SPINES)]
    todo += [('grave', 148, 192, lambda: gravestone(148, 192)), ('plate', 184, 136, lambda: plate(184, 136)), ('poster', 132, 164, lambda: nailed(132, 164))]
    for name, w, h, paint in todo:
        if x + w + 2 > sheet.shape[1]:
            x, y, tall = 0, y + tall + 2, 0
        sheet[y:y + h, x:x + w] = down(paint())
        at[name] = (x, y, w, h)
        x, tall = x + w + 2, max(tall, h)
        assert y + tall <= sheet.shape[0], name
    save('Library/books', sheet)
    return at


def wood(h, w, seed, colors, base, across, shape):
    """Planed wood whose grain runs along the image, down it or across it. It fades into itself, so that pieces of it can stand side by side."""
    more = (h, w // 4) if across else (h // 4, w)
    size = (h, w + more[1]) if across else (h + more[0], w)
    n = noise(*size, seed, ((30, .10), (12, .08)), (1, 6) if across else (6, 1)) + noise(*size, seed + 1, ((3, .10), (2, .05)), (1, 30) if across else (30, 1))
    if across:
        t = np.linspace(0, 1, more[1])[None, :]
        n[:, :more[1]] = n[:, :more[1]] * t + n[:, w:] * (1 - t)
        n = n[:, :w]
    else:
        t = np.linspace(0, 1, more[0])[:, None]
        n[:more[0]] = n[:more[0]] * t + n[h:] * (1 - t)
        n = n[:h]
    return np.dstack([ramp(base + n + shape, colors), np.full((h, w), 255)]).astype(np.uint8)


def shelves():
    """The case: the planks behind the books, a board, and an upright, and what a board throws on what is under it."""
    dark = ((10, 5, 3), (38, 22, 12), (66, 40, 22), (104, 68, 38))
    warm = ((24, 11, 4), (92, 50, 20), (158, 98, 44), (228, 168, 92))
    planks = np.zeros((256, 512), np.float32)
    for i, x in enumerate(range(0, 512, 64)):
        planks[:, x:x + 64] += (.03, -.04, .01, -.02, .02, -.01, -.05, .04)[i]
        planks[:, x:x + 2] -= .42
        planks[:, x + 2:x + 4] += .16
    save('Library/wood', wood(256, 512, 4, dark, .40, False, planks))
    y = np.arange(64)
    board = np.interp(y, [0, 2, 9, 11, 14, 17, 46, 50, 53, 58, 63], [.30, .42, .30, -.30, .10, .04, -.06, -.30, .06, -.10, -.42])[:, None]
    save('Library/shelf', wood(64, 512, 9, warm, .42, True, board))
    post = np.interp(y, [0, 2, 5, 9, 12, 15, 32, 48, 51, 54, 58, 61, 63], [-.42, .10, .22, .04, -.26, .02, .06, .0, -.26, .10, -.02, -.12, -.42])[None, :]
    save('Library/post', wood(256, 64, 19, warm, .36, False, post))
    fall = np.zeros((32, 32, 4), np.uint8)
    fall[..., 3] = (np.linspace(1, 0, 32) ** 1.6 * 190)[:, None]
    save('Library/shade', fall)


TITLE_HIGH, LINE, SHEET = 148, 25, 1024  # in the sheet's pixels: twice the size it is shown at


def titles():
    """The titles of what stands as a spine or a scroll, gold letters with a dark edge. They end where a spine's metal begins."""
    fonts = {size: ImageFont.truetype(os.path.join(HERE, 'data', 'library', 'Almendra-Bold.ttf'), size) for size in (25, 23, 21, 19, 17)}
    for old in os.listdir(os.path.join(JOURNAL, 'Art', 'Library')):
        if old.startswith('titles'):
            os.remove(os.path.join(JOURNAL, 'Art', 'Library', old))
    out, sheet, number, x, y = [], None, 0, SHEET, 0

    def lines_of(title, font):
        """The title in up to three lines as even as they can be, or nil when it needs more."""
        words, best = title.replace("-", "- ").split(), None
        for n in (1, 2, 3):
            for cuts in itertools.combinations(range(1, len(words)), n - 1):
                ends = (0, *cuts, len(words))
                lines = [' '.join(words[a:b]).replace('- ', '-') for a, b in zip(ends, ends[1:])]
                wide = max(font.getlength(line) for line in lines) + 4
                if wide <= TITLE_HIGH and (best is None or wide < best[0]):
                    best = wide, lines
            if best:
                return best[1]

    for title in open(os.path.join(HERE, 'data', 'library', 'titles.txt'), encoding='utf-8').read().split('\n'):
        if not title:
            continue
        shown, lines = title, None
        while not lines:
            for font in fonts.values():
                lines = lines_of(shown, font)
                if lines:
                    break
            else:  # too long at any size: its end goes
                shown = shown.rstrip('.').rsplit(' ', 1)[0].rstrip(' :-') + '...'
        w = LINE * len(lines) + 4
        if x + w > SHEET:
            x, y = 0, y + TITLE_HIGH + 2
            if sheet is None or y + TITLE_HIGH > SHEET:
                if sheet is not None:
                    save('Library/titles%d' % number, sheet)
                number, x, y = number + 1, 0, 0
                sheet = np.zeros((SHEET, SHEET, 4), np.uint8)
        flat = Image.new('RGBA', (TITLE_HIGH, w), (0, 0, 0, 0))
        draw = ImageDraw.Draw(flat)
        for i, line in enumerate(lines):
            draw.text((TITLE_HIGH / 2, w / 2 + LINE * (i - (len(lines) - 1) / 2)), line, font=font, fill=(255, 226, 150), anchor='mm', stroke_width=2, stroke_fill=(20, 10, 4))
        sheet[y:y + TITLE_HIGH, x:x + w] = fill_clear(np.array(flat.rotate(-90, expand=True)))  # read with the head to the right, as on an English spine
        out.append('\t[%s] = { %d, %d, %d, %d, %d },' % (lua_text(title), number, x, y, w, len(lines)))
        x += w + 2
    save('Library/titles%d' % number, sheet)
    return number, out


def lookup(at, number, titles):
    text = '-- Tofu Worldview fork: where the Library\'s art is, made by tools/build_world_art.py. Don\'t edit it: run the tool. Everything is in the pixels of its sheet and shown at half that size.\n'
    text += '-- BOOK_ART: on Art\\Library\\books.blp (1024 x 512), [name] = { x, y, width, height }. BOOK_TITLES: on Art\\Library\\titles<n>.blp (%d x %d, each %d high), [title] = { n, x, y, width, lines }.\n\n' % (SHEET, SHEET, TITLE_HIGH)
    text += 'Journal.BOOK_ART = {\n%s\n}\nJournal.BOOK_TITLES = {\n%s\n}\nJournal.BOOK_TITLE_HIGH = %d\n' % ('\n'.join('\t%s = { %d, %d, %d, %d },' % (k, *v) for k, v in at.items()), '\n'.join(titles), TITLE_HIGH)
    open(os.path.join(JOURNAL, 'BookTitles.lua'), 'w', encoding='utf-8', newline='\n').write(text)
    print(len(titles), 'titles on', number, 'sheets')


if __name__ == '__main__':
    icons()
    dot()
    shelves()
    lookup(books(), *titles())

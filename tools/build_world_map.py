#!/usr/bin/env python3
"""Tofu Worldview fork: builds World's Exploration map: the cells of every zone and place as textures, the tables the addon draws and looks them up with, and the server's list of places.

Run it after a change to data/world_map/places.json (which places a zone has) or to the look of the cells. It needs the server's extracted dbc and maps folders:

    python3 tools/build_world_map.py --dbc <Data/dbc> --maps <Data/maps> --painted <Interface/WorldMap>
    python3 tools/build_world_map.py --dbc <Data/dbc> --boxes      only where the maps lie (add_boxes); a full run does it too
    python3 tools/build_world_map.py --painted <Interface/WorldMap> --fit      only the cut to the painted maps (fit_painted); a full run does it too. Run --insets after it
    python3 tools/build_world_map.py --dbc <Data/dbc> --maps <Data/maps> --insets      only the zones off the painted maps (add_insets): GM Island; a full run does it too

--painted: the folders Azeroth, Kalimdor, and Expansion01 of Interface\\WorldMap from the client's locale-enUS.MPQ and expansion-locale-enUS.MPQ (client-patches/tools/mpqread.py of the internal repo reads them).

Writes:
    addon/Journal/WorldMapData.lua           the tables: continents, zones, their overlays, cells, and hover rows
    addon/Journal/Art/World/*.blp            z<zone>: a zone's cell on its continent; p<zone>: the cells of its places; n<n>: lands nobody can enter
    data/sql/db-world/updates/<--sql>        mod_forever_journal_tofu_place, which src/JournalTofuExplore.cpp reads

Geometry. The .map files hold one area ID for every 33.33 yards and the heights. A cell is the ground of its area, smoothed, without the sea. The blood elf and draenei zones are on map 530 but are drawn on the old continents: WorldMapTransforms.dbc moves them (SHIFT below). Everything is placed by WorldMapArea.dbc's boxes in pixels of the game's own painted maps (1002 x 668), so a cell lies over its land at any size.

A texel is white where the state's color goes (the addon tints it) and dark at the cell's edge, which stays dark under any tint.
"""
import argparse, collections, glob, json, os, re, struct, sys
import cv2
import numpy as np

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CHUNK = 100 / 3.0      # yards of one area ID
FINE = 4               # heights per chunk
MAP_W, MAP_H = 1002, 668
SHIFT = {'ek': (72, -72), 'kal': (-304, -528)}  # chunks (row, column) the map 530 zones move by: WorldMapTransforms.dbc
MOVED = {'ek': (3430, 3433, 3487, 4080), 'kal': (3524, 3525, 3557)}
CONTINENTS = {'kal': (1, 13, 'Kalimdor'), 'ek': (0, 14, 'Eastern Kingdoms'), 'nor': (571, 485, 'Northrend'), 'out': (530, 466, 'Outland')}
# Zones and areas that are no part of the map: seas, instances' ground, and unused land.
SKIP = {3540, 3479, 3455, 214, 308, 408, 332, 3979, 4258, 2037, 616, 876, 3478, 2557, 3968, 4019}
CITIES = (1519, 1537, 1657, 3557, 1637, 1638, 1497, 3487, 3703, 4395)
DALARAN_BOX = (1052.510009765625, 222.4949951171875, 6066.669921875, 5513.330078125)  # DungeonMap.dbc 27: WorldMapArea has none for Dalaran
FOLDER = {4395: ('Dalaran', 'Dalaran1_')}
# Zones that no painted continent has, or that would be too small to see on it: drawn larger, at a place of our choice in its sea. box = their zone map's left, right, top, and bottom in yards of the world (the WorldMapArea row, which is custom SQL: internal repo, tofu_2026_12_30_04_gm_island_zone_map); on = where that map lies on the continent's: x, y, width, height.
INSETS = {876: {'continent': 'kal', 'map': 'GMIsland', 'box': (16633, 16033, 16450, 16050), 'on': (629.1, 386.1, 92.6, 61.73)}}
# Off the terrain or without ground of their own; their place on the map: x, y in map pixels.
CITY_AT = {1537: (0, -5000, -900), 1497: (0, 1600, 240), 4395: (571, 5800, 640)}
# Gilneas, never built in 3.3.5a: drawn by hand behind the Greymane Wall (column, row in chunks).
GILNEAS = [(457, 554), (470, 551), (481, 551), (484, 560), (479, 570), (486, 582), (483, 594), (473, 605), (461, 607), (449, 601), (440, 591), (434, 577), (438, 565), (447, 557)]


class Dbc:
    def __init__(self, folder, name):
        b = open(os.path.join(folder, name), 'rb').read()
        _, rows, self.fields, size, _ = struct.unpack('<4s4I', b[:20])
        self.rows = [struct.unpack_from('<%dI' % self.fields, b, 20 + i * size) for i in range(rows)]
        self.strings = b[20 + rows * size:]

    def text(self, offset):
        return self.strings[offset:self.strings.index(b'\0', offset)].decode('utf-8', 'replace').strip()


def floats(ints):
    return struct.unpack('<%df' % len(ints), struct.pack('<%dI' % len(ints), *ints))


def read_grids(folder, mapid, every=2):
    """Area IDs (1024 x 1024 chunks) and heights (4096 x 4096; twice that with every = 1) of a continent."""
    side = 128 // every
    areas = np.zeros((1024, 1024), np.int32)
    heights = np.full((64 * side, 64 * side), -500, np.float32)
    for path in glob.glob(os.path.join(folder, '%03d*.map' % mapid)):
        b, n = open(path, 'rb').read(), os.path.basename(path)
        gx, gy = int(n[3:5]), int(n[5:7])
        head = struct.unpack('<4sII8I', b[:44])
        at, ground = head[3], head[5]
        flags, one = struct.unpack_from('<HH', b, at + 4)
        areas[gx * 16:gx * 16 + 16, gy * 16:gy * 16 + 16] = one if flags & 1 else np.frombuffer(b, np.uint16, 256, at + 8).reshape(16, 16)
        flags, low, high = struct.unpack_from('<Iff', b, ground + 4)
        if flags & 1:
            v = np.full((129, 129), low, np.float32)
        elif flags & 2:
            v = low + np.frombuffer(b, np.uint16, 129 * 129, ground + 16).reshape(129, 129) * ((high - low) / 65535)
        elif flags & 4:
            v = low + np.frombuffer(b, np.uint8, 129 * 129, ground + 16).reshape(129, 129) * ((high - low) / 255)
        else:
            v = np.frombuffer(b, np.float32, 129 * 129, ground + 16).reshape(129, 129)
        heights[gx * side:gx * side + side, gy * side:gy * side + side] = v[0:128:every, 0:128:every]
    return areas, heights


# ---- textures ---------------------------------------------------------------------------------------

def dxt5(rgba):
    """A BLP2 file, DXT5, without mipmaps."""
    h, w = rgba.shape[:2]
    blocks = rgba.reshape(h // 4, 4, w // 4, 4, 4).transpose(0, 2, 1, 3, 4).reshape(-1, 16, 4).astype(np.int32)
    n = len(blocks)
    a = blocks[:, :, 3]
    a0, a1 = a.max(1), a.min(1)
    flat = a0 == a1
    span = np.where(flat, 1, a0 - a1)
    step = np.where(flat[:, None], 0, np.rint((a0[:, None] - a) * 7 / span[:, None])).astype(np.uint64)  # 0 = a0 ... 7 = a1
    code = np.where(step == 0, 0, np.where(step == 7, 1, step + 1)).astype(np.uint64)
    abits = (code << (np.arange(16, dtype=np.uint64) * 3)).sum(1).astype(np.uint64)
    # the two colors: the brightest and the darkest texel that shows
    rgb = blocks[:, :, :3]
    lum = rgb.sum(2)
    shows = a > 8
    none = ~shows.any(1)
    hi = np.where(shows | none[:, None], lum, -1).argmax(1)
    lo = np.where(shows | none[:, None], lum, 9999).argmin(1)
    pick = np.arange(n)
    to565 = lambda c: ((c[:, 0] * 31 + 127) // 255 << 11) | ((c[:, 1] * 63 + 127) // 255 << 5) | ((c[:, 2] * 31 + 127) // 255)
    c0, c1 = to565(rgb[pick, hi]), to565(rgb[pick, lo])
    swap = c0 < c1
    e0, e1 = np.where(swap, c1, c0), np.where(swap, c0, c1)
    back = lambda c: np.stack([(c >> 11) * 255 // 31, (c >> 5 & 63) * 255 // 63, (c & 31) * 255 // 31], 1)
    p0, p1 = back(e0), back(e1)
    table = np.stack([p0, p1, (2 * p0 + p1) // 3, (p0 + 2 * p1) // 3], 1)
    far = ((rgb[:, :, None, :] - table[:, None, :, :]) ** 2).sum(3)
    cbits = (far.argmin(2).astype(np.uint64) << (np.arange(16, dtype=np.uint64) * 2)).sum(1).astype(np.uint32)
    out = np.zeros(n, np.dtype([('a0', 'u1'), ('a1', 'u1'), ('ab', 'V6'), ('c0', '<u2'), ('c1', '<u2'), ('cb', '<u4')]))
    out['a0'], out['a1'], out['c0'], out['c1'], out['cb'] = a0, a1, e0, e1, cbits
    out['ab'] = abits.astype('<u8').view('u1').reshape(-1, 8)[:, :6].copy().view('V6').reshape(-1)
    data = out.tobytes()
    head = struct.pack('<4sI4B2I', b'BLP2', 1, 2, 8, 7, 0, w, h) + struct.pack('<16I', 1172, *[0] * 15) + struct.pack('<16I', len(data), *[0] * 15) + bytes(1024)
    return head + data


def pow2(n, low=16):
    while low < n:
        low *= 2
    return low


FILL, EDGE = 118, 235        # how much of the cell's color and of its edge show


def cell_art(mask, scale, edge):
    """The texture of a cell: mask is a bool array of fine squares; scale the texels one square becomes, edge the texels of the dark line. Returns RGBA."""
    k = max(2, int(np.ceil(scale * 2)))
    big = cv2.resize(mask.astype(np.uint8) * 255, None, fx=k, fy=k, interpolation=cv2.INTER_NEAREST)
    big = cv2.GaussianBlur(big, (0, 0), 1.9 * k)
    inside = (big > 127).astype(np.uint8)
    depth = cv2.distanceTransform(inside, cv2.DIST_L2, 5) * (scale / k)
    size = (max(1, round(mask.shape[1] * scale)), max(1, round(mask.shape[0] * scale)))
    cover = cv2.resize(inside.astype(np.float32), size, interpolation=cv2.INTER_AREA)
    line = cv2.resize(np.clip(edge + 0.5 - depth, 0, 1).astype(np.float32) * inside, size, interpolation=cv2.INTER_AREA)
    line = np.where(cover > 0, line / np.maximum(cover, 1e-3), 1)
    out = np.zeros((size[1], size[0], 4), np.uint8)
    out[..., :3] = (255 - (255 - np.array([34, 22, 12])) * line[..., None]).astype(np.uint8)
    out[..., 3] = (cover * (FILL + (EDGE - FILL) * line)).astype(np.uint8)
    return out


def bounds(mask, pad=0):
    ys, xs = np.where(mask)
    return max(0, ys.min() - pad), min(mask.shape[0], ys.max() + 1 + pad), max(0, xs.min() - pad), min(mask.shape[1], xs.max() + 1 + pad)


def middle(mask):
    """The widest spot of a mask: column, row, and its radius, in squares."""
    d = cv2.distanceTransform(np.pad(mask, 1).astype(np.uint8), cv2.DIST_L2, 5)
    y, x = np.unravel_index(d.argmax(), d.shape)
    return x - 0.5, y - 0.5, float(d.max())


def nearest(ids, gaps):
    """ids with every square of gaps set to the id of the nearest square that has one."""
    _, label = cv2.distanceTransformWithLabels((ids == 0).astype(np.uint8), cv2.DIST_L2, 5, labelType=cv2.DIST_LABEL_PIXEL)
    owner = np.zeros(label.max() + 1, ids.dtype)
    owner[label[ids != 0]] = ids[ids != 0]
    return np.where(gaps, owner[label], ids)


# ---- the continents --------------------------------------------------------------------------------

class Continent:
    """areas, heights: the composite grids; zone: each chunk's top zone; land: the chunks of zones a player can enter; shore: the fine squares above the sea."""

    def __init__(self, key, grids, area, top):
        self.key = key
        self.map, self.wma, self.name = CONTINENTS[key]
        a, h = grids[self.map]
        a, h = a.copy(), h.copy()
        if key in SHIFT:
            dr, dc = SHIFT[key]
            theirs = np.isin(grids[530][0], [i for i in area if area[i]['map'] == 530 and top(i) in MOVED[key]])
            rows, cols = np.where(theirs)
            keep = (rows + dr >= 0) & (rows + dr < 1024) & (cols + dc >= 0) & (cols + dc < 1024)
            rows, cols = rows[keep], cols[keep]
            a[rows + dr, cols + dc] = grids[530][0][rows, cols]
            for i in range(FINE):
                for j in range(FINE):
                    y, x = (rows + dr) * FINE + i, (cols + dc) * FINE + j
                    h[y, x] = np.maximum(grids[530][1][rows * FINE + i, cols * FINE + j], -400)
        self.areas, self.heights = a, h
        self.gilneas = None
        if key == 'ek':
            m = np.zeros((4096, 4096), np.uint8)
            cv2.fillPoly(m, [np.array(GILNEAS, np.int32) * FINE], 1)
            rng = np.random.default_rng(8)
            rough = sum(cv2.resize(rng.normal(0, 1, (4096 // q, 4096 // q)).astype(np.float32), (4096, 4096), interpolation=cv2.INTER_CUBIC) * w for q, w in ((64, 40), (24, 22), (10, 9)))
            self.gilneas = (cv2.distanceTransform(m, cv2.DIST_L2, 5) + rough * 0.12 > 4) & (m > 0)
            h[self.gilneas & (h < 1)] = 20
        zone = np.zeros_like(a)
        for u in np.unique(a):
            if u in area:
                zone[a == u] = top(int(u))
        self.zone = zone
        above = cv2.resize((h > 0.5).astype(np.float32), (1024, 1024), interpolation=cv2.INTER_AREA)
        good = (zone > 0) & ~np.isin(zone, list(SKIP))
        if key == 'out':
            good &= ~np.isin(zone, MOVED['ek'] + MOVED['kal'])
        good &= ~np.isin(a, [i for i in area if re.search(r'\bSea\b|Unused|Development|Programmer', area[i]['name'])])
        low_basins = [3711, 490]  # Sholazar Basin and Un'Goro lie below the sea's height
        if key != 'out':
            _, parts = cv2.connectedComponents(((above < .35) | (zone == 0) | np.isin(zone, list(SKIP))).astype(np.uint8), connectivity=4)
            good &= (parts != parts[0, 0]) | np.isin(zone, low_basins)
        # scraps: single chunks at sea, flat ground of a developer's, and the far corner of Northrend's map
        count, parts, stats, _ = cv2.connectedComponentsWithStats(good.astype(np.uint8))
        coarse = cv2.resize(h, (1024, 1024), interpolation=cv2.INTER_AREA)
        largest = 1 + int(stats[1:, 4].argmax())
        for u in range(1, count):
            here = parts == u
            corner = key == 'nor' and stats[u, 0] + stats[u, 2] < stats[largest, 0] + 120 and stats[u, 1] + stats[u, 3] < stats[largest, 1] + 40
            if stats[u, 4] < 12 or coarse[here].std() < 3 or corner:
                good[here] = False
        count, parts, stats, _ = cv2.connectedComponentsWithStats((good & (zone == 2817)).astype(np.uint8))
        if count > 1:
            good &= ~((zone == 2817) & (parts != 1 + int(stats[1:, 4].argmax())))
        if key == 'nor':
            good |= zone == 4197
        self.land = good
        # ground with no zone players can enter, in pieces of a size that shows
        extra = np.zeros_like(good)
        if key in ('kal', 'ek'):
            count, parts, stats, _ = cv2.connectedComponentsWithStats((((zone == 0) | (zone == 3478) | np.isin(zone, [616])) & (above > .4) & ~good).astype(np.uint8))
            for u in range(1, count):
                if stats[u, 4] >= 60:
                    extra |= parts == u
        near = good | extra
        if self.gilneas is not None:
            near |= cv2.resize(self.gilneas.astype(np.float32), (1024, 1024), interpolation=cv2.INTER_AREA) > .1
        r0, r1, c0, c1 = bounds(near, 14)
        self.view = r0, r1, c0, c1
        big = lambda m: cv2.GaussianBlur(cv2.resize(m.astype(np.uint8) * 255, (4096, 4096), interpolation=cv2.INTER_NEAREST), (0, 0), 4) > 127
        shore = big(good)
        if key != 'out':
            _, parts = cv2.connectedComponents((cv2.GaussianBlur(h, (0, 0), 1.5) < 0).astype(np.uint8))
            shore &= parts != parts[r0 * FINE, c0 * FINE]
        shore = cv2.morphologyEx(shore.astype(np.uint8), cv2.MORPH_OPEN, np.ones((5, 5), np.uint8)) > 0
        shore |= cv2.resize(np.isin(zone, low_basins).astype(np.uint8), (4096, 4096), interpolation=cv2.INTER_NEAREST) > 0
        shore |= big(extra)
        if self.gilneas is not None:
            shore |= self.gilneas
        _, parts = cv2.connectedComponents((~shore).astype(np.uint8))
        self.shore = shore | (parts != parts[0, 0])
        self.named = self.closed()
        self.join_gaps()

    def join_gaps(self):
        """Ground between zones that the game gives no name (area ID 0), and Searing Gorge's lava around Blackrock Mountain, goes to the nearest zone, so that the land has no holes. joined: those chunks; no place of a zone gets them."""
        self.joined = np.zeros((1024, 1024), bool)
        if self.key not in ('kal', 'ek'):
            return
        rest = (cv2.resize(self.shore.astype(np.float32), (1024, 1024), interpolation=cv2.INTER_AREA) > .45) & ~self.land
        for _, _, mask in self.named:
            rest &= ~mask
        count, parts, stats, _ = cv2.connectedComponentsWithStats(rest.astype(np.uint8), connectivity=4)
        for u in range(1, count):
            if stats[u, 4] >= 40:
                self.joined |= parts == u
        self.zone = nearest(self.zone * self.land, self.joined)
        self.land = self.land | self.joined

    def closed(self):
        """The lands nobody can enter: (name, why, mask of chunks)."""
        r0, r1, c0, c1 = self.view
        rest = (cv2.resize(self.shore.astype(np.float32), (1024, 1024), interpolation=cv2.INTER_AREA) > .45) & ~self.land
        rr, cc = np.mgrid[0:1024, 0:1024]
        out = []
        if self.key == 'kal':
            hyjal = rest & (self.zone == 616) & (rr > 270) & (rr < 450) & (cc > 520) & (cc < 660)
            south = rest & (rr > 740) & (cc > 410) & (cc < 600)
            out = [('Mount Hyjal', 'The land is there, but the way in is closed.', hyjal), ('Uldum', 'The titan land behind its sealed gate. Empty ground.', south & (cc >= 490)), ("Ahn'Qiraj", 'The fallen kingdom behind the Scarab Wall. Only its raids can be entered.', south & (cc < 490))]
        if self.key == 'ek':
            gil = (cv2.resize(self.gilneas.astype(np.float32), (1024, 1024), interpolation=cv2.INTER_AREA) > .4) & ~self.land
            out.append(('Gilneas', 'The kingdom behind the Greymane Wall. Nobody can enter it.', gil))
        return [o for o in out if o[2].sum() >= 20]

    def fine(self, mask):
        """A mask of chunks as fine squares without the sea."""
        return (cv2.resize(mask.astype(np.uint8), (mask.shape[1] * FINE, mask.shape[0] * FINE), interpolation=cv2.INTER_NEAREST) > 0) & self.shore


# ---- the hover rows --------------------------------------------------------------------------------

def rle(values):
    """A row of small numbers as text: pairs of a value and how many of it, each a character from # on, without the backslash. WorldMapData.lua's reader is J.WorldCell (TofuExplore.lua)."""
    char = lambda v: chr(35 + v if 35 + v < 92 else 36 + v)
    out, i = '', 0
    while i < len(values):
        n = 1
        while i + n < len(values) and values[i + n] == values[i] and n < 90:
            n += 1
        out += char(int(values[i])) + char(n)
        i += n
    return out


def lua_text(s):
    return '"' + s.replace('\\', '\\\\').replace('"', '\\"') + '"'


def add_boxes(folder):
    """Writes into WorldMapData.lua where the painted maps lie. A continent's world = its map's left, right, top, and bottom edge in yards of the world, moved = how far north and west the ground of map 530 drawn on it is moved; a zone's on = its own map's place on the continent's: x, y, width, height."""
    d = Dbc(folder, 'WorldMapArea.dbc')
    boxes, zones = {r[0]: floats(r[4:8]) for r in d.rows}, {}
    for r in d.rows:
        zones.setdefault(r[2], r[0])
    path = os.path.join(HERE, 'addon', 'Journal', 'WorldMapData.lua')
    out, count = [], 0
    for line in open(path, encoding='utf-8').read().split('\n'):
        land = re.match(r'\t\{ key = "(\w+)", ', line)
        zone = re.match(r'\t\[(\d+)\] = \{ name = .*? continent = "(\w+)",', line)
        if land:
            key = land.group(1)
            row, column = SHIFT.get(key, (0, 0))
            line = re.sub(r' world = \{.*?\}, moved = \{.*?\},', '', line) + ' world = { %.1f, %.1f, %.1f, %.1f }, moved = { %.1f, %.1f },' % (*boxes[CONTINENTS[key][1]], -row * CHUNK, -column * CHUNK)
        elif zone and int(zone.group(1)) not in INSETS:
            z, key = int(zone.group(1)), zone.group(2)
            row, column = SHIFT[key] if z in MOVED.get(key, ()) else (0, 0)
            left, right, up, down = boxes[CONTINENTS[key][1]]
            a, b, c, e = DALARAN_BOX if z == 4395 else boxes[zones[z]]
            a, b, c, e = a - column * CHUNK, b - column * CHUNK, c - row * CHUNK, e - row * CHUNK
            on = ((left - a) / (left - right) * MAP_W, (up - c) / (up - down) * MAP_H, (a - b) / (left - right) * MAP_W, (c - e) / (up - down) * MAP_H)
            if 'moved_by' in line:
                dx, dy = BESIDE[z]
                on = on[0] + dx, on[1] + dy, on[2], on[3]
            line = re.sub(r' on = \{.*?\},', '', line)
            line = line[:zone.end()] + ' on = { %.2f, %.2f, %.3f, %.3f },' % on + line[zone.end():]
            count += 1
        out.append(line)
    open(path, 'w', encoding='utf-8', newline='\n').write('\n'.join(out))
    print('where', count, 'maps lie')


# ---- zones off the painted maps ----------------------------------------------------------------------

def unrle(text):
    """The numbers of a row that rle wrote."""
    value = lambda c: ord(c) - (36 if ord(c) > 92 else 35)
    return [value(text[i]) for i in range(0, len(text), 2) for _ in range(value(text[i + 1]))]


def inset_art(mask, height, scale):
    """A cell to be seen on painted sea: hardly transparent, its relief under the state's color."""
    art = cell_art(mask, scale, 2.0).astype(np.float32)
    h, w = art.shape[:2]
    ground = cv2.resize(cv2.GaussianBlur(np.maximum(height, 0), (0, 0), 1.6), (w, h), interpolation=cv2.INTER_CUBIC)
    down, right = np.gradient(ground)
    light = np.clip(.6 - (down + right) * .05 * scale / 1.5, .3, .9)
    art[..., :3] *= light[..., None]
    solid = np.clip(art[..., 3] / FILL, 0, 1)
    art[..., 3] = solid * 215
    return np.clip(art, 0, 255).astype(np.uint8)


def add_insets(dbc, maps):
    """Writes the zones of INSETS into WorldMapData.lua, with their cells and their squares of the continent's hover rows. They take the place of what an earlier run wrote."""
    d = Dbc(dbc, 'AreaTable.dbc')
    names = {r[0]: d.text(r[11]) for r in d.rows}
    path = os.path.join(HERE, 'addon', 'Journal', 'WorldMapData.lua')
    art = os.path.join(HERE, 'addon', 'Journal', 'Art', 'World')
    lines = open(path, encoding='utf-8').read().rstrip('\n').split('\n')
    f1 = lambda v: ('%.1f' % v).rstrip('0').rstrip('.')
    parts = 2 * FINE        # squares per chunk: every height of the terrain
    step = CHUNK / parts
    for z, inset in INSETS.items():
        key, (left, right, up, down), (ox, oy, ow, oh) = inset['continent'], inset['box'], inset['on']
        areas, heights = read_grids(maps, CONTINENTS[key][0], 1)
        r0, r1 = int((512 * CHUNK - up) / step), int(np.ceil((512 * CHUNK - down) / step))
        c0, c1 = int((512 * CHUNK - left) / step), int(np.ceil((512 * CHUNK - right) / step))
        rows, columns = np.mgrid[r0:r1, c0:c1]
        height = heights[r0:r1, c0:c1]
        mask = (areas[rows // parts, columns // parts] == z) & (height > .5)
        a, b, l, r = bounds(mask, 2)
        mask, height = mask[a:b, l:r], height[a:b, l:r]
        a, l = a - .5, l - .5     # a height is that of its square's corner
        r, b = l + mask.shape[1], a + mask.shape[0]
        sx, sy = step / (left - right) * MAP_W, step / (up - down) * MAP_H   # map pixels of a square
        x, y = (left - 512 * CHUNK) / (left - right) * MAP_W + (c0 + l) * sx, (up - 512 * CHUNK) / (up - down) * MAP_H + (r0 + a) * sy
        w, h = (r - l) * sx, (b - a) * sy
        mx, my, room = middle(mask)
        ax, ay, room = x + mx * sx, y + my * sy, room * sx

        def sheet(name, img):
            high, wide = img.shape[:2]
            full = np.zeros((pow2(high), pow2(wide), 4), np.uint8)
            full[..., :3] = 34, 22, 12
            full[:high, :wide] = img
            open(os.path.join(art, name + '.blp'), 'wb').write(dxt5(full))
            return wide / full.shape[1], high / full.shape[0]

        kx, ky = ow / MAP_W, oh / MAP_H
        u, v = sheet('z%d' % z, inset_art(mask, height, 1.5))
        pu, pv = sheet('p%d' % z, cell_art(mask, sx * .75, 1.6))
        soft = cv2.GaussianBlur(mask.astype(np.float32), (0, 0), 1.9) > .5
        cl = next(n for n, line in enumerate(lines) if line.startswith('\t{ key = "%s"' % key))
        world = [float(n) for n in re.search(r' world = \{(.*?)\}', lines[cl]).group(1).split(',')]
        times = ow / ((left - right) / (world[0] - world[1]) * MAP_W)
        entry = ['\t[%d] = { name = %s, continent = "%s", on = { %.2f, %.2f, %.3f, %.3f }, map = "%s", world = { %d, %d, %d, %d }, times = %.3f,' % (z, lua_text(names[z]), key, ox, oy, ow, oh, inset['map'], left, right, up, down, times),
                 '\t\tcell = { %s, %s, %s, %s, %.4f, %.4f }, at = { %s, %s, %s },' % (f1(ox + x * kx), f1(oy + y * ky), f1(w * kx), f1(h * ky), u, v, f1(ox + ax * kx), f1(oy + ay * ky), f1(room * kx)),
                 '\t\toverlays = {  },',
                 '\t\tplaces = {', '\t\t\t[%d] = { %s, %s, %s, %s, 0.0000, %.4f, 0.0000, %.4f, %s, %s, %s },' % (z, f1(x), f1(y), f1(w), f1(h), pu, pv, f1(ax), f1(ay), f1(room)), '\t\t},',
                 '\t\tlook = { x = %.3f, y = %.3f, w = %.5f, h = %.5f, ids = { %d }, rows = {' % (x, y, sx, sy, z)]
        entry += ['\t\t\t"%s",' % rle(row) for row in soft.astype(int)] + ['\t\t} },', '\t},']
        old = next((n for n, line in enumerate(lines) if line.startswith('\t[%d] = { name = ' % z)), None)
        if old is not None:
            del lines[old:next(n for n in range(old, len(lines)) if lines[n] == '\t},') + 1]
        lines[-1:-1] = entry

        # the continent's hover rows
        at = next(n for n in range(cl, len(lines)) if lines[n].startswith('\t\tlook = '))
        gx, gy, gw, gh = (float(re.search(r' %s = (-?[\d.]+)' % k, lines[at]).group(1)) for k in 'xywh')
        ids = [int(i) for i in re.search(r'ids = \{ (.*?) \}', lines[at]).group(1).split(',')]
        if z not in ids:
            ids.append(z)
            lines[at] = re.sub(r'ids = \{ .*? \}', 'ids = { %s }' % ', '.join(map(str, ids)), lines[at])
        mine = ids.index(z) + 1
        for n in range(at + 1, next(n for n in range(at, len(lines)) if lines[n].startswith('\t\t} },'))):
            row = [0 if i == mine else i for i in unrle(lines[n].split('"')[1])]
            fy = ((gy + (n - at - 1 + .5) * gh - oy) / ky - y) / sy
            if 0 <= fy < soft.shape[0]:
                for i in range(len(row)):
                    fx = ((gx + (i + .5) * gw - ox) / kx - x) / sx
                    if 0 <= fx < soft.shape[1] and soft[int(fy), int(fx)]:
                        if row[i]:
                            sys.exit('%s lies over zone %d' % (names[z], ids[row[i] - 1]))
                        row[i] = mine
            lines[n] = '\t\t\t"%s",' % rle(row)
        print(names[z], 'drawn', round(times, 2), 'times its size on', CONTINENTS[key][2])
    open(path, 'w', encoding='utf-8', newline='\n').write('\n'.join(lines) + '\n')


# ---- the painted maps -------------------------------------------------------------------------------

# The artists drew these lands beside their place in the world: how far, in map pixels. Their icons move along (moved_by in WorldMapData.lua).
BESIDE = {3430: (-1.3, 6), 3433: (-1.3, 6), 3487: (-1.3, 6), 4080: (-2.7, 7)}
FITTED = {'ek': (22, 3), 'kal': (6, 3), 'out': (7, 14)}  # how far from the cells painted land is looked for, and the narrowest spit of it that counts, in map pixels. Northrend's cells lie on its painted land as they are, and so does Netherstorm's.
AS_IT_IS = {3523}
SQ = 4                 # squares per map pixel


def fit_painted(folder):
    """Cuts the cells of WorldMapData.lua to the land of the game's painted continents (folder: the client's Interface/WorldMap, extracted). Painted land with no zone goes to the nearest one, and borders follow the painted ones where those are close. Reads the cells as they are, so it runs after a full run or on its own."""
    from PIL import Image
    path = os.path.join(HERE, 'addon', 'Journal', 'WorldMapData.lua')
    art = os.path.join(HERE, 'addon', 'Journal', 'Art', 'World')
    lines = open(path, encoding='utf-8').read().split('\n')
    f1 = lambda v: ('%.1f' % v).rstrip('0').rstrip('.')
    numbers = lambda text: [float(v) for v in re.findall(r'-?[\d.]+', text)]
    wide, high = MAP_W * SQ, MAP_H * SQ
    files = {f.lower(): os.path.join(at, f) for at, _, fs in os.walk(folder) for f in fs}

    # the cells: (name of the texture, line of WorldMapData.lua, continent, zone, or minus its place among the closed)
    cells, key, closed = [], None, 0
    for n, line in enumerate(lines):
        land = re.match(r'\t\{ key = "(\w+)", ', line)
        zone = re.match(r'\t\[(\d+)\] = \{ name = .*? continent = "(\w+)",', line)
        if land:
            key, closed = land.group(1), 0
        shut = re.match(r'\t\t\t\{ name = .*? art = "(n\d+)", cell', line)
        if shut:
            closed += 1
            cells.append((shut.group(1), n, key, -closed))
        if zone and int(zone.group(1)) not in INSETS and lines[n + 1].startswith('\t\tcell = '):
            cells.append(('z' + zone.group(1), n + 1, zone.group(2), int(zone.group(1))))

    for key, (reach, spit) in FITTED.items():
        start = next(n for n, line in enumerate(lines) if line.startswith('\t{ key = "%s"' % key))
        name = re.search(r' map = "(\w+)"', lines[start]).group(1)
        picture = Image.new('RGB', (1024, 768))
        for i in range(12):
            picture.paste(Image.open(files['%s%d.blp' % (name.lower(), i + 1)]).convert('RGB'), (i % 4 * 256, i // 4 * 256))
        picture = np.array(picture.crop((0, 0, MAP_W, MAP_H)).resize((wide, high), Image.LANCZOS))
        round_ = lambda d: cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (d, d))
        mine = [c for c in cells if c[2] == key]
        was = np.zeros((high, wide), np.int32)
        cities, masks = [], []
        for i, (tag, n, _, zone) in enumerate(mine):
            x, y, w, h, u, v = numbers(re.search(r'cell = \{(.*?)\}', lines[n]).group(1))[:6]
            dx, dy = BESIDE.get(zone, (0, 0)) if 'moved_by' not in lines[n - 1] else (0, 0)
            a = np.array(Image.open(os.path.join(art, tag + '.blp')).convert('RGBA'))[..., 3]
            a = a[:round(a.shape[0] * v), :round(a.shape[1] * u)]
            to = np.float32([[w * SQ / a.shape[1], 0, (x + dx) * SQ], [0, h * SQ / a.shape[0], (y + dy) * SQ]])
            m = cv2.warpAffine(a, to, (wide, high), flags=cv2.INTER_LINEAR) > 50
            masks.append(m)
            if zone in CITIES:
                cities.append(i)
            else:
                was[m] = i + 1
        edges = cv2.cvtColor(cv2.bilateralFilter(picture, 9, 40, 7), cv2.COLOR_RGB2BGR)
        off = cv2.distanceTransform((was == 0).astype(np.uint8), cv2.DIST_L2, 5) / SQ
        # land or sea: what a pixel's color is nearer to, the land's or the sea's around it
        deep = cv2.distanceTransform((was > 0).astype(np.uint8), cv2.DIST_L2, 5) / SQ
        color = cv2.cvtColor(picture, cv2.COLOR_RGB2HSV)[..., 1:].astype(np.float32)
        color = cv2.GaussianBlur(color, (0, 0), 1.2 * SQ)
        around = lambda m: cv2.GaussianBlur(color * m[..., None], (0, 0), 18 * SQ) / (cv2.GaussianBlur(m.astype(np.float32), (0, 0), 18 * SQ)[..., None] + 1e-6)
        ground, sea = around(deep > 4), around((off > reach) & (off < reach + 40))
        land = ((np.square(color - ground).sum(2) < np.square(color - sea).sum(2)) & (off < reach) | (deep > reach)).astype(np.uint8)
        land = cv2.morphologyEx(land, cv2.MORPH_OPEN, round_(spit * SQ + 1))
        land = cv2.morphologyEx(land, cv2.MORPH_CLOSE, round_(8 * SQ + 1))
        count, parts, stats, _ = cv2.connectedComponentsWithStats(land)
        for u in range(1, count):
            here = parts == u
            if stats[u, 4] < 20 * SQ * SQ or (was[here] > 0).mean() < .25:
                land[here] = 0
        for i, c in enumerate(mine):
            if c[3] in AS_IT_IS:
                land[(nearest(was, was == 0) == i + 1) & (off < reach)] = 0
                land[was == i + 1] = 1
        _, parts = cv2.connectedComponents(1 - land)  # its lakes are land
        land = (land > 0) | (parts != parts[0, 0])
        # sure of a cell: its middle, and land far from every cell
        seed = np.zeros_like(was)
        for i in range(len(mine)):
            seed[cv2.erode((was == i + 1).astype(np.uint8), round_(7 * SQ + 1)) > 0] = i + 1
        for i in range(len(mine)):  # one too small for that
            if i not in cities and not (seed == i + 1).any():
                seed[cv2.erode((was == i + 1).astype(np.uint8), round_(SQ + 1)) > 0] = i + 1
        far = cv2.distanceTransform((was == 0).astype(np.uint8), cv2.DIST_L2, 5) > 4 * SQ
        seed = np.where(far & land, nearest(was, far), seed) * land
        markers = np.where(land, np.where(seed > 0, seed + 1, 0), 1).astype(np.int32)
        cut = cv2.watershed(edges, markers.copy())
        cut = nearest(np.maximum(cut - 1, 0).astype(np.int32), land) * land
        # smooth, and no scraps: a piece cut off from its zone goes to the zone around it
        best, look = np.zeros((high, wide), np.float32), np.zeros_like(cut)
        for i in range(len(mine)):
            soft = cv2.GaussianBlur((cut == i + 1).astype(np.float32), (0, 0), 1.2 * SQ)
            look = np.where(soft > best, i + 1, look)
            best = np.maximum(best, soft)
        look = look * land
        scraps = np.zeros((high, wide), bool)
        for i in range(len(mine)):
            whole = (look == i + 1).astype(np.uint8)
            thick = cv2.dilate(cv2.morphologyEx(whole, cv2.MORPH_OPEN, round_(5 * SQ + 1)), round_(2 * SQ + 1))
            if thick.any():
                scraps |= (whole > 0) & (thick == 0)
        look = nearest(np.where(scraps, 0, look).astype(np.int32), scraps)
        scraps[:] = False
        for i in range(len(mine)):
            count, parts, stats, _ = cv2.connectedComponentsWithStats((look == i + 1).astype(np.uint8))
            for u in range(1, count):
                x, y, w, h, size = stats[u]
                if size < 60 * SQ * SQ and size < stats[1:, 4].max():
                    ring = cv2.dilate((parts == u).astype(np.uint8), np.ones((5, 5), np.uint8)) > 0
                    if (look[ring & (parts != u)] > 0).any():
                        scraps |= parts == u
        look = nearest(np.where(scraps, 0, look).astype(np.int32), scraps)
        for i in cities:
            look[masks[i] & land] = i + 1

        for i, (tag, n, _, zone) in enumerate(mine):
            mask = look == i + 1
            a, b, l, r = bounds(mask, 2 * SQ)
            side = max(b - a, r - l) / SQ
            texels = 1.7 if side < 75 else 1.33
            img = cell_art(mask[a:b, l:r], texels / SQ, 1.0)
            h, w = img.shape[:2]
            sheet = np.zeros((pow2(h), pow2(w), 4), np.uint8)
            sheet[..., :3] = 34, 22, 12
            sheet[:h, :w] = img
            open(os.path.join(art, tag + '.blp'), 'wb').write(dxt5(sheet))
            x, y, room = middle(mask[a:b, l:r])
            box = 'cell = { %s, %s, %s, %s, %.4f, %.4f }, at = { %s, %s, %s }' % (f1(l / SQ), f1(a / SQ), f1((r - l) / SQ), f1((b - a) / SQ), w / sheet.shape[1], h / sheet.shape[0], f1((x + l) / SQ), f1((y + a) / SQ), f1(room / SQ))
            lines[n] = re.sub(r'cell = \{.*?\}, at = \{.*?\}', box, lines[n])
            if zone in BESIDE and 'moved_by' not in lines[n - 1]:
                dx, dy = BESIDE[zone]
                name = re.sub(r' on = \{ ([\d.-]+), ([\d.-]+),', lambda m: ' on = { %.2f, %.2f,' % (float(m.group(1)) + dx, float(m.group(2)) + dy), lines[n - 1])
                lines[n - 1] = re.sub(r'( continent = "\w+",)', r'\1 moved_by = { %s, %s },' % (f1(dx), f1(dy)), name, count=1)

        # the hover rows, on the squares they have
        at = next(n for n in range(start, len(lines)) if lines[n].startswith('\t\tlook = '))
        x, y, w, h = numbers(re.search(r'x = .*?ids', lines[at]).group(0))[:4]
        ids = [int(v) for v in numbers(re.search(r'ids = \{(.*?)\}', lines[at]).group(1))]
        order = np.array([0] + [ids.index(c[3]) + 1 for c in mine])
        end = next(n for n in range(at, len(lines)) if lines[n].startswith('\t\t} },'))
        columns = 0
        row = lines[at + 1].split('"')[1]
        for i in range(1, len(row), 2):
            columns += ord(row[i]) - (36 if ord(row[i]) > 92 else 35)
        px = np.clip(((x + (np.arange(columns) + .5) * w) * SQ).astype(int), 0, wide - 1)
        py = np.clip(((y + (np.arange(end - at - 1) + .5) * h) * SQ).astype(int), 0, high - 1)
        grid = order[look[np.ix_(py, px)]]
        inside = np.zeros_like(land)
        inside[int(y * SQ):int((y + h * (end - at - 1)) * SQ), max(0, int(x * SQ)):int((x + w * columns) * SQ)] = True
        lines[at + 1:end] = ['\t\t\t"%s",' % rle(line).replace('"', '') for line in grid]
        print(name, len(mine), 'cells cut to', land.sum() // SQ // SQ, 'pixels of painted land,', (look > 0)[~inside].sum() // SQ // SQ, 'of them past the hover rows')
    open(path, 'w', encoding='utf-8', newline='\n').write('\n'.join(lines))


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('--dbc')
    p.add_argument('--maps')
    p.add_argument('--boxes', action='store_true')
    p.add_argument('--painted')
    p.add_argument('--fit', action='store_true')
    p.add_argument('--insets', action='store_true')
    p.add_argument('--sql', default='mod_forever_journal_tofu_world_2026_12_26_00.sql')
    p.add_argument('--preview', help='a folder for pictures of the cells')
    args = p.parse_args()
    if args.boxes:
        return add_boxes(args.dbc)
    if args.fit:
        return fit_painted(args.painted)
    if args.insets:
        return add_insets(args.dbc, args.maps)
    if not args.maps or not args.painted:
        p.error('--maps and --painted are needed for a full run')

    d = Dbc(args.dbc, 'AreaTable.dbc')
    area = {r[0]: {'map': r[1], 'parent': r[2], 'name': d.text(r[11]), 'team': r[28]} for r in d.rows}
    d = Dbc(args.dbc, 'WorldMapArea.dbc')
    wma, zone_map = {}, {}
    for r in d.rows:
        wma[r[0]] = {'name': d.text(r[3]), 'box': floats(r[4:8])}
        zone_map.setdefault(r[2], r[0])
    d = Dbc(args.dbc, 'WorldMapOverlay.dbc')
    overlays, hit = collections.defaultdict(list), {}
    for r in d.rows:
        if d.text(r[8]):
            overlays[r[1]].append((d.text(r[8]), r[9], r[10], r[11], r[12]))
        for a in r[2:6]:
            if a:
                hit.setdefault(a, (r[1], (r[14] + r[16]) / 2, (r[13] + r[15]) / 2))

    def top(i):
        while area[i]['parent'] in area:
            i = area[i]['parent']
        return i

    src = open(os.path.join(HERE, 'src', 'JournalQuests.cpp')).read()
    src = src[src.index('ZONE_LEVELS[]'):]
    levels = {int(a): (int(b), int(c)) for a, b, c in re.findall(r'\{ (\d+), (\d+), (\d+) \}', src[:src.index('};')])}
    places = {int(k): v['places'] for k, v in json.load(open(os.path.join(HERE, 'data', 'world_map', 'places.json'))).items()}

    art = os.path.join(HERE, 'addon', 'Journal', 'Art', 'World')
    os.makedirs(art, exist_ok=True)
    for old in glob.glob(os.path.join(art, '[znp][0-9]*.blp')):
        os.remove(old)
    grids = {m: read_grids(args.maps, m) for m in (0, 1, 530, 571)}
    lua = ['-- Tofu Worldview fork: the Exploration map\'s cells, made by tools/build_world_map.py. Don\'t edit it: run the tool.',
           '-- Positions are pixels of the game\'s painted maps, 1002 x 668. cell = { x, y, width, height, right and bottom texture coordinates }; at = where a name goes, and how much room it has around it.',
           '-- A lookup is { first column and row of the map grid, pixels per square across and down, rows = { text } }: read by J.WorldCell in TofuExplore.lua.', '', 'local J = Journal', '', 'J.WORLD_CONTINENTS = {']
    zones_lua = ['J.WORLD_ZONES = {']
    f1 = lambda v: ('%.1f' % v).rstrip('0').rstrip('.')
    seen = set()

    def box_of(w, zone=None):
        return DALARAN_BOX if zone == 4395 else wma[w]['box']

    # chunk column and row to pixels of a painted map
    def to_map(box, shift=(0, 0)):
        left, right, up, down = box
        sx, sy = CHUNK / (left - right) * MAP_W, CHUNK / (up - down) * MAP_H
        ox = (left - (512 + shift[1]) * CHUNK) / (left - right) * MAP_W
        oy = (up - (512 + shift[0]) * CHUNK) / (up - down) * MAP_H
        return sx, sy, ox, oy

    for key in ('kal', 'nor', 'out', 'ek'):
        c = Continent(key, grids, area, top)
        sx, sy, ox, oy = to_map(wma[c.wma]['box'])
        r0, r1, c0, c1 = c.view
        look = np.zeros((1024, 1024), np.int32)
        entries, order = [], []

        def draw(name, mask, texels):
            """Draws a cell of the continent; returns its Lua box and where its name goes."""
            a, b, l, r = bounds(mask, 1)
            fine = c.fine(mask)[a * FINE:b * FINE, l * FINE:r * FINE]
            scale = texels / FINE
            img = cell_art(fine, scale, 1.0)
            h, w = img.shape[:2]
            th, tw = pow2(h), pow2(w)
            sheet = np.zeros((th, tw, 4), np.uint8)
            sheet[..., :3] = 34, 22, 12
            sheet[:h, :w] = img
            open(os.path.join(art, name + '.blp'), 'wb').write(dxt5(sheet))
            x, y, room = middle(mask[a:b, l:r])
            return '{ %s, %s, %s, %s, %s, %s }' % (f1(ox + l * sx), f1(oy + a * sy), f1((r - l) * sx), f1((b - a) * sy), ('%.4f' % (w / tw)), ('%.4f' % (h / th))), '{ %s, %s, %s }' % (f1(ox + (x + l) * sx), f1(oy + (y + a) * sy), f1(room * sx))

        for z in sorted(int(u) for u in np.unique(c.zone[c.land])):
            mask = (c.zone == z) & c.land
            if z not in places or mask.sum() < 60 and z not in CITIES:
                continue
            seen.add(z)
            order.append(z)
            look[mask] = len(order)
            zones_lua.append(zone_entry(z, c, mask, draw, area, wma, zone_map, overlays, hit, places, levels, to_map, box_of, art, f1, args.preview))
        for z, (m, wx, wy) in CITY_AT.items():
            if m == c.map and z not in seen:
                seen.add(z)
                x, y = ox + (512 - wy / CHUNK) * sx, oy + (512 - wx / CHUNK) * sy
                zones_lua.append(zone_entry(z, c, None, None, area, wma, zone_map, overlays, hit, places, levels, to_map, box_of, art, f1, args.preview, (x, y)))
        closed = []
        for i, (name, why, mask) in enumerate(c.named):
            tag = 'n%s%d' % ({'kal': 1, 'nor': 2, 'out': 3, 'ek': 4}[key], i + 1)
            cell, at = draw(tag, mask, 1.0)
            order.append(-(i + 1))
            look[mask] = len(order)
            closed.append('{ name = %s, why = %s, art = "%s", cell = %s, at = %s }' % (lua_text(name), lua_text(why), tag, cell, at))
        if len(order) > 90:
            sys.exit('%s has %d cells; the hover rows hold 90' % (key, len(order)))
        lx0, ly0 = ox + c0 * sx, oy + r0 * sy
        lua.append('\t{ key = "%s", name = "%s", map = "%s", land = { %s, %s, %s, %s },' % (key, c.name, wma[c.wma]['name'], f1(lx0), f1(ly0), f1((c1 - c0) * sx), f1((r1 - r0) * sy)))
        lua.append('\t\tclosed = {' + ''.join('\n\t\t\t' + x + ',' for x in closed) + ('\n\t\t' if closed else '') + '},')
        lua.append('\t\tlook = { x = %.3f, y = %.3f, w = %.5f, h = %.5f, ids = { %s }, rows = {' % (lx0, ly0, sx, sy, ', '.join(map(str, order))))
        lua += ['\t\t\t"%s",' % rle(row).replace('"', '') for row in look[r0:r1, c0:c1]]
        lua.append('\t\t} },\n\t},')
        print(c.name, 'zones', len([o for o in order if o > 0]), 'closed', len(closed), 'land', lx0, ly0, (c1 - c0) * sx, (r1 - r0) * sy)
    missing = set(places) - seen - set(INSETS)
    if missing:
        sys.exit('zones without a cell: %s' % sorted(missing))
    lua += ['}', ''] + zones_lua + ['}', '']
    out = os.path.join(HERE, 'addon', 'Journal', 'WorldMapData.lua')
    open(out, 'w', newline='\n').write('\n'.join(lua))
    print(out, os.path.getsize(out), 'textures', sum(os.path.getsize(f) for f in glob.glob(art + '/*.blp')))

    fit_painted(args.painted)
    add_boxes(args.dbc)
    add_insets(args.dbc, args.maps)

    rows = sorted((a, z) for z, l in places.items() for a in l)
    sql = '-- mod-forever-journal, Tofu Worldview fork: the places of each zone on the Exploration map (src/JournalTofuExplore.cpp). Made by tools/build_world_map.py from data/world_map/places.json.\n\nCREATE TABLE IF NOT EXISTS `mod_forever_journal_tofu_place` (\n  `Area` INT UNSIGNED NOT NULL COMMENT \'AreaTable.dbc\',\n  `Zone` INT UNSIGNED NOT NULL COMMENT \'AreaTable.dbc\',\n  PRIMARY KEY (`Area`),\n  KEY `Zone` (`Zone`)\n) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT=\'mod-forever-journal: places of the Exploration map\';\n\nDELETE FROM `mod_forever_journal_tofu_place`;\nINSERT INTO `mod_forever_journal_tofu_place` (`Area`, `Zone`) VALUES\n' + ',\n'.join('(%d, %d)' % r for r in rows) + ';\n'
    open(os.path.join(HERE, 'data', 'sql', 'db-world', 'updates', args.sql), 'w', newline='\n').write(sql)
    print(len(rows), 'places')


def zone_entry(z, c, mask, draw, area, wma, zone_map, overlays, hit, places, levels, to_map, box_of, art, f1, preview, city_at=None):
    w = zone_map[z]
    folder, tile = FOLDER.get(z, (wma[w]['name'], wma[w]['name']))
    level = levels.get(z)
    team = {2: 'A', 4: 'H'}.get(area[z]['team'])
    out = ['\t[%d] = { name = %s, continent = "%s",%s%s%s map = "%s",%s' % (z, lua_text(area[z]['name']), c.key, ' level = { %d, %d },' % level if level else '', ' team = "%s",' % team if team else '', ' city = true,' if z in CITIES else '', folder, ' tile = "%s",' % tile if tile != folder else '')]
    if mask is not None:
        a, b, l, r = bounds(mask)
        side = max(b - a, r - l)
        cell, at = draw('z%d' % z, mask, 1.5 if side < 80 else 1.2)
        out.append('\t\tcell = %s, at = %s,' % (cell, at))
    else:
        out.append('\t\tat = { %s, %s, 0 },' % (f1(city_at[0]), f1(city_at[1])))
    out.append('\t\toverlays = { ' + ', '.join('{ "%s", %d, %d, %d, %d }' % o for o in overlays[w]) + ' },')
    cells, pictures, look = [], [], None
    if mask is not None:
        shift = SHIFT[c.key] if c.key in SHIFT and z in MOVED[c.key] else (0, 0)
        sx, sy, ox, oy = to_map(box_of(w, z), shift)
        a, b, l, r = bounds(mask, 1)
        look = np.zeros((b - a, r - l), np.int32)
        for n, place in enumerate(places[z]):
            here = mask & (c.areas == place) & ~c.joined
            if here.sum() < 2:
                continue
            look[here[a:b, l:r]] = n + 1
            pa, pb, pl, pr = bounds(here, 1)
            pictures.append([n, place, c.fine(here)[pa * FINE:pb * FINE, pl * FINE:pr * FINE], (pa, pb, pl, pr), middle(here[pa:pb, pl:pr])])
        # one sheet for the zone's places, at the largest scale that fits
        for size, scale in ((s, k) for s in ((512, 512),) for k in (1.0, .9, .8, .7, .6, .5, .42, .35)):
            spots = pack([(max(1, round(q[2].shape[1] * scale * sx / FINE)) + 2, max(1, round(q[2].shape[0] * scale * sx / FINE)) + 2) for q in pictures], size[0], size[1])
            if spots:
                break
        else:
            sys.exit('the places of zone %d do not fit' % z)
        used = max([y + round(q[2].shape[0] * scale * sx / FINE) + 2 for (x, y), q in zip(spots, pictures)] or [1])
        sheet = np.zeros((pow2(used), size[0], 4), np.uint8)
        sheet[..., :3] = 34, 22, 12
        for (x, y), (n, place, fine, (pa, pb, pl, pr), (mx, my, room)) in zip(spots, pictures):
            img = cell_art(fine, scale * sx / FINE, 1.1)
            h_, w_ = img.shape[:2]
            sheet[y:y + h_, x:x + w_] = img
            cells.append('[%d] = { %s, %s, %s, %s, %.4f, %.4f, %.4f, %.4f, %s, %s, %s }' % (place, f1(ox + pl * sx), f1(oy + pa * sy), f1((pr - pl) * sx), f1((pb - pa) * sy), x / size[0], (x + w_) / size[0], y / sheet.shape[0], (y + h_) / sheet.shape[0], f1(ox + (pl + mx) * sx), f1(oy + (pa + my) * sy), f1(room * sx)))
        if pictures:
            open(os.path.join(art, 'p%d.blp' % z), 'wb').write(dxt5(sheet))
    on = {q[1] for q in pictures}
    marks = []
    for place in places[z]:
        if place in on:
            continue
        spot = hit.get(place)
        if spot and spot[0] == w and spot[1] > 0:
            marks.append('[%d] = { %s, %s }' % (place, f1(spot[1]), f1(spot[2])))
        elif place == z:
            marks.append('[%d] = { %d, %d }' % (place, MAP_W // 2, MAP_H // 2))
        else:       # inside a building or a cave that the painted map doesn't show: a row in the list, and no dot
            print('  no spot on the map:', area[z]['name'], area[place]['name'])
    out.append('\t\tplaces = {' + ''.join('\n\t\t\t' + x + ',' for x in cells) + ('\n\t\t' if cells else '') + '},')
    if marks:
        out.append('\t\tmarks = { ' + ', '.join(marks) + ' },')
    if look is not None and pictures:
        out.append('\t\tlook = { x = %.3f, y = %.3f, w = %.5f, h = %.5f, ids = { %s }, rows = {' % (ox + l * sx, oy + a * sy, sx, sy, ', '.join(map(str, places[z]))))
        out += ['\t\t\t"%s",' % rle(row) for row in look]
        out.append('\t\t} },')
    out.append('\t},')
    return '\n'.join(out)


def pack(sizes, width, height):
    """Shelves, tallest first. The spots in the order of sizes, or None when they don't fit."""
    spots = [None] * len(sizes)
    x = y = row = 0
    for i in sorted(range(len(sizes)), key=lambda i: -sizes[i][1]):
        w, h = sizes[i]
        if w > width:
            return None
        if x + w > width:
            x, y, row = 0, y + row, 0
        if y + h > height:
            return None
        spots[i] = (x, y)
        x, row = x + w, max(row, h)
    return spots


if __name__ == '__main__':
    main()

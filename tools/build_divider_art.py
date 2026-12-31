#!/usr/bin/env python3
"""Draws the divider between groups of sub-tabs (layoutSubs in addon/Journal/Frame.lua): addon/Journal/Art/SubTabDivider.tga, 32 x 64, shown at 12 x 24. A gold line that fades at both ends, with a diamond in its middle. Standard library only.

Run: python3 -I tools/build_divider_art.py
"""
import os
import struct

W, H = 32, 64
LINE, FILL, SHINE, EDGE = (201, 162, 39), (255, 209, 0), (255, 236, 140), (74, 54, 8)
RADIUS, RIM = 10.7, 2.4
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'addon', 'Journal', 'Art', 'SubTabDivider.tga')


def sample(x, y):
    """The color and opacity at a point, from the middle of the picture."""
    far = abs(x) + abs(y)
    if far <= RADIUS - RIM:
        return (SHINE if y < 0 and x < 0 else FILL), 1.0
    if far <= RADIUS:
        return EDGE, 1.0
    if abs(x) <= 1.4:
        return LINE, max(0.0, min(1.0, (H / 2 - 1 - abs(y)) / 14))
    return LINE, 0.0


def pixel(px, py, n=8):
    r = g = b = a = 0.0
    for i in range(n):
        for j in range(n):
            c, o = sample(px + (i + 0.5) / n - W / 2, py + (j + 0.5) / n - H / 2)
            r, g, b, a = r + c[0] * o, g + c[1] * o, b + c[2] * o, a + o
    if a == 0:
        return bytes((LINE[2], LINE[1], LINE[0], 0))
    return bytes((round(b / a), round(g / a), round(r / a), round(255 * a / (n * n))))


# Uncompressed, 32 bits, rows from the bottom up, as the client reads it.
with open(OUT, 'wb') as f:
    f.write(struct.pack('<BBBHHBHHHHBB', 0, 0, 2, 0, 0, 0, 0, 0, W, H, 32, 8))
    for y in reversed(range(H)):
        for x in range(W):
            f.write(pixel(x, y))
print(OUT)

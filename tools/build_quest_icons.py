#!/usr/bin/env python3
"""Draws the Quests tab's icons for a quest that leaves for good: a violet ! (to pick up) and ? (to turn in), each with a small hourglass; and the red slash over a race or class that can't do a quest; and the white line that the outlines on the quest map are made of. Output: addon/Journal/Art/QuestTimedAvailable.tga, QuestTimedTurnIn.tga, QuestExcept.tga, and QuestLine.tga, 32 x 32, uncompressed 32-bit TGA, which the 3.3.5a client loads.

Usage: python3 tools/build_quest_icons.py   (needs pycairo)
"""
import math
import struct
from pathlib import Path

import cairo

SIZE = 32
OUT = Path(__file__).resolve().parent.parent / "addon" / "Journal" / "Art"
FILL, EDGE = (0.76, 0.55, 1.0), (0.16, 0.05, 0.28)


def outlined(c, width):
    c.set_line_join(cairo.LINE_JOIN_ROUND)
    c.set_source_rgb(*EDGE)
    c.set_line_width(width)
    c.stroke_preserve()
    c.set_source_rgb(*FILL)
    c.fill()


def exclamation(c):
    """The game's own shape (AvailableQuestIcon): a rounded top that narrows to the foot, over a flat dot."""
    c.move_to(10.5, 2.5)
    c.curve_to(14, 2.5, 15.5, 4.6, 15.3, 7.8)
    c.curve_to(15.1, 11.5, 12.6, 14.5, 11.5, 19.3)
    c.line_to(9.5, 19.3)
    c.curve_to(8.4, 14.5, 5.9, 11.5, 5.7, 7.8)
    c.curve_to(5.5, 4.6, 7, 2.5, 10.5, 2.5)
    c.close_path()
    outlined(c, 3)
    c.save()
    c.translate(10.5, 25.6)
    c.scale(4.6, 3.1)
    c.arc(0, 0, 1, 0, 2 * math.pi)
    c.restore()
    outlined(c, 3)


def question(c):
    c.set_line_cap(cairo.LINE_CAP_BUTT)
    for color, width in ((EDGE, 7.5), (FILL, 4.5)):
        c.set_source_rgb(*color)
        c.set_line_width(width)
        c.new_path()
        c.arc(10.5, 9, 5.2, math.pi, 2.25 * math.pi)
        c.curve_to(12, 15, 10.5, 15.5, 10.5, 20)
        c.stroke()
    c.arc(10.5, 26, 2.9, 0, 2 * math.pi)
    outlined(c, 3)


def hourglass(c):
    for color, width in ((EDGE, 4.5), (FILL, 2)):
        c.set_source_rgb(*color)
        c.set_line_width(width)
        c.set_line_join(cairo.LINE_JOIN_ROUND)
        c.new_path()
        c.move_to(20, 15)
        c.line_to(29, 15)
        c.line_to(20, 29)
        c.line_to(29, 29)
        c.close_path()
        c.stroke()
    c.move_to(22, 28)
    c.line_to(27, 28)
    c.line_to(24.5, 24)
    c.close_path()
    c.set_source_rgb(*FILL)
    c.fill()


def slash(c):
    c.set_line_cap(cairo.LINE_CAP_ROUND)
    for color, width in (((0.12, 0, 0), 8), ((1.0, 0.16, 0.12), 4.5)):
        c.set_source_rgb(*color)
        c.set_line_width(width)
        c.move_to(4.5, 27.5)
        c.line_to(27.5, 4.5)
        c.stroke()


def write(name, draw, timed=True):
    surface = cairo.ImageSurface(cairo.FORMAT_ARGB32, SIZE, SIZE)
    c = cairo.Context(surface)
    draw(c)
    if timed:
        hourglass(c)
    surface.flush()
    data, stride = surface.get_data(), surface.get_stride()
    out = bytearray(struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, SIZE, SIZE, 32, 8))
    for y in reversed(range(SIZE)):  # bottom row first
        for x in range(SIZE):
            b, g, r, a = data[y * stride + x * 4:y * stride + x * 4 + 4]
            if a:  # cairo's colors are premultiplied, the client's are not
                b, g, r = (min(255, round(v * 255 / a)) for v in (b, g, r))
            out += bytes((b, g, r, a))
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / name).write_bytes(out)


def line(name):
    """A white band from side to side that fades to clear over 6 pixels at its top and bottom, so that a thin line made of it has soft edges. TofuQuestMap.lua's drawLine takes 26 of the 32 pixels as its thickness."""
    out = bytearray(struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, SIZE, SIZE, 32, 8))
    fade = [min(255, round(255 * min(i, SIZE - 1 - i) / 6)) for i in range(SIZE)]
    for y in range(SIZE):
        out += bytes((255, 255, 255, fade[y])) * SIZE
    (OUT / name).write_bytes(out)


write("QuestTimedAvailable.tga", exclamation)
write("QuestTimedTurnIn.tga", question)
write("QuestExcept.tga", slash, timed=False)
line("QuestLine.tga")

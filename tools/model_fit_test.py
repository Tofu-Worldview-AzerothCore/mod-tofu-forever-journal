#!/usr/bin/env python3
"""Checks that the Journal's model viewer knows the size of every look of the Stable's Bestiary, and that the addon's list, its generator, and the server agree on the number a display is shown as.

    python3 -I tools/model_fit_test.py

A look without a row in addon/Journal/ModelView.lua is framed as a person would be: run tools/build_model_fit.py with --looks again.
"""
import os
import re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def read(path):
    return open(os.path.join(ROOT, path), encoding="utf-8").read()


base = int(re.search(r"DISPLAY_CREATURES = (\d+);", read("src/Journal.h"))[1])
assert base == int(re.search(r"^LOOK = (\d+)", read("tools/build_model_fit.py"), re.M)[1]), "LOOK in build_model_fit.py is not DISPLAY_CREATURES in Journal.h"
rows = re.findall(r'^\t\{ ([^"]+), "([\d ]+)"(.*) \},$', read("addon/Journal/ModelView.lua"), re.M)
listed = {int(n): (numbers, tail) for numbers, creatures, tail in rows for n in creatures.split()}
sql = read("data/sql/db-world/updates/mod_forever_journal_tofu_stable_2026_12_26_00.sql")
looks = {int(m[1]): m[2] for m in re.finditer(r"^\(\d+, \d+, (\d+), '(.*)'\)", sql, re.M)}
assert len(looks) > 200, "only %d looks read" % len(looks)
missing = [name for look, name in looks.items() if base + look % 1000000 not in listed]
assert not missing, "no size for: " + ", ".join(missing)
unplaced = [numbers for numbers, tail in listed.values() if "nil" not in numbers and not re.match(r", (true|false, -?[\d.]+, -?[\d.]+, [\d.]+)(, (x|y|side|camy) = -?[\d.e-]+)*$", tail)]
assert not unplaced, "%d creatures with a camera of their own have no place for it" % len(unplaced)
ram, cow = listed[2098][1], listed[2442][1]
assert re.search(r"side = -0\.[78]", ram) and "side" not in cow, "the Ram's camera looks to one side, the Cow's doesn't: %r, %r" % (ram, cow)
assert 9503000 in listed, "no size for Shade of Highlord Mograine (9503000), a module's creature: build_model_fit.py needs every module's creature SQL, and tools/model_audit.py checks the bosses and rares"
print("model fit test OK (%d looks)" % len(looks))

#!/usr/bin/env python3
"""Writes addon/Journal/RareLore.lua, the lore and icons of the Rares page (TofuBounty.lua), from data/rares/lore.json.

lore.json: { "<creature entry>": { "name", "lore" (1 or 2 sentences, 90 to 230 characters of ASCII), "basis" ("known": the game or its quests say something about this creature; "place": from its kind, its zone, and the quests there), "from" (what the text rests on), "icon" (a file of Interface\\Icons, without the path), "entry" (optional: the entry in data/lore whose text names it, for the button Read its lore) } }

    python3 tools/build_rare_lore.py            checks the texts and writes the file
    python3 tools/build_rare_lore.py --check    only checks them

A creature without a row gets a plain sentence from the page itself. A new rare is a row in lore.json.
"""
import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
SOURCE = ROOT / "data" / "rares" / "lore.json"
OUT = ROOT / "addon" / "Journal" / "RareLore.lua"


def quoted(text):
    return '"' + text.replace("\\", "\\\\").replace('"', '\\"') + '"'


def main():
    rows = json.loads(SOURCE.read_text(encoding="utf-8"))
    known = {}
    for path in (ROOT / "data" / "lore").glob("*.json"):
        zone = json.loads(path.read_text(encoding="utf-8"))
        for entry in zone["entries"]:
            known[entry["id"]] = zone["zone"]
    problems = []
    for key, row in rows.items():
        lore = row.get("lore", "")
        if not 90 <= len(lore) <= 230:
            problems.append(f"{key} {row.get('name')}: {len(lore)} characters")
        if not lore.isascii() or ";" in lore or "|" in lore:
            problems.append(f"{key} {row.get('name')}: a character the texts don't use")
        if not re.fullmatch(r"[A-Za-z0-9_]+", row.get("icon", "")):
            problems.append(f"{key} {row.get('name')}: no icon")
        if row.get("basis") not in ("known", "place") or not row.get("from"):
            problems.append(f"{key} {row.get('name')}: no basis")
        if "entry" in row and row["entry"] not in known:
            problems.append(f"{key} {row.get('name')}: lore entry {row['entry']} doesn't exist")
    for problem in problems:
        print(problem)
    print(f"{len(rows)} rares, {len(problems)} problems")
    if problems:
        return 1
    if "--check" not in sys.argv[1:]:
        lines = [
            "-- Tofu Worldview fork: the lore and the icon of each rare, for the Rares page (TofuBounty.lua). Generated from data/rares/lore.json by tools/build_rare_lore.py; edit the JSON, not this file.",
            "-- [creature] = { text, icon, zone and entry of Exploration's lore that names it, when one does }",
            "",
            "Journal.RARE_LORE = {",
        ]
        for key in sorted(rows, key=int):
            row = rows[key]
            more = f", {known[row['entry']]}, {row['entry']}" if "entry" in row else ""
            lines.append(f"\t[{key}] = {{ {quoted(row['lore'])}, {quoted(row['icon'])}{more} }}, -- {row['name']}")
        OUT.write_text("\n".join(lines) + "\n}\n", encoding="utf-8", newline="\n")
        print(f"wrote {OUT.relative_to(ROOT)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())

#!/usr/bin/env python3
"""Fails when a page of the Journal has its own version of something the pages share.

Run from the repo's root, before every push that touches addon/Journal or src: python3 -I tools/shared_parts_test.py
Expected: shared parts test OK.

Three checks:
  1. What addon/Journal/Parts.lua and Widgets.lua make (progress bars, search boxes, padlocks, lists that scroll by rows, dates, percentages, lock texts, the factions' names and colors) is made nowhere else. RULES has each with the call to use instead.
  2. No block of BLOCK or more lines is in two places of the addon, or of src: move it to Parts.lua (or the page family's own shared file: TofuAccomplish.lua, TofuPvp.lua), or to src/JournalShared.h.

  3. The master systems (Filter, Organize, the sidebar, the model viewer, the detail panel, the page) are used through the core's templates. MASTERS has each with the pages that still put it together by hand: a page not on its list fails, and so does a listed page that no longer needs to be, so the lists only get shorter.

A line that really needs its own version says so and why: "-- own: <reason>" at its end (Lua), "// own: <reason>" (C++).
"""
import collections
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
ADDON = ROOT / "addon" / "Journal"
SRC = ROOT / "src"
BLOCK = 8

# Tables made by a tool or typed from the game's data, and files that hold nothing else.
DATA = {"WorldMapData.lua", "InstanceMapData.lua", "PetTalentData.lua", "BookTitles.lua"}
# Pages still to move, with what is left to do there. Take a file off once it is done; never add one.
WAITING = {"TofuStats.lua": "the Character Stats page: its bars, highlights, and search box"}

PARTS = {"Parts.lua", "Widgets.lua"} | {p.name for p in ADDON.glob("Core*.lua")}
RULES = [
    (r'CreateFrame\("StatusBar"', PARTS, "J.CreateBar"),
    (r"UI-LFG-ICON-LOCK", PARTS, "J.CreateLock, or J.LOCK_TEXTURE"),
    (r"FauxScrollFrame_|FauxScrollFrameTemplate", PARTS, "J.CreateList"),
    (r"J\.CreateEditBox\([^)]*\)(?!.*own:)", PARTS, "J.CreateSearch (a box for a number passes true as its third value)"),
    (r'\bdate\("%', PARTS, "J.FormatDate"),
    (r"math\.floor\(100 \*|\* 100\) \.\. \"%\"", PARTS, "J.Percent, J.CountPercent, or J.Rate"),
    (r'\.\. " / " \.\. (?!J\.Money|A\.AmountText|\(GetMax|num\()', PARTS, "J.Count"),
    (r'"(\|c\w{8})?(Opens at p|P)rogression stage " \.\.', PARTS, "J.StageLine or J.StageTag"),
    (r"Locked: ", PARTS, "J.LockLine"),
    (r"> \(J\.state or", PARTS, "J.StageLocked"),
    (r'"(6aa8ff|ff5a4a)"|0\.42, 0\.66, 1\b|\b1, 0\.35, 0\.29', PARTS, "J.FACTION_COLOR, J.FACTION_RGB, or J.FactionText"),
    (r'\|cff\w{6}(Horde|Alliance)\|r', PARTS, "J.FactionText"),
    (r'WARRIOR = 1, PALADIN = 2, HUNTER = 3', PARTS, "J.CLASS_ID and J.CLASS_FILE"),
    (r'part isn\'t answering', PARTS, "J.LoadingText"),
]
# (what a page must not do itself, the core's way, the pages still to move). The core itself, and the shared files of a page family, may.
FAMILIES = {"TofuAccomplish.lua", "TofuPvp.lua"}
MASTERS = [
    (r"J\.RegisterFilter\(", "J.UseFilter with the options of J.Filters", {"TofuCollectStable.lua", "TofuStats.lua"}),
    (r'section = "(Progress|Progression|Availability)"', "J.Filters.Progress, .Locked, or .Unobtainable", {"TofuCollectStable.lua"}),
    (r"J\.CreateOrganize\(", "J.CreateOrganizer, or J.CreateCatalogPage", {"Collections.lua", "QuestTab.lua", "TofuCollectStable.lua", "TofuCompendium.lua", "TofuProfessions.lua"}),
    (r"J\.CreateRail\(", "J.CreateCatalogPage", {"Collections.lua", "DirectoryTab.lua", "QuestTab.lua", "TofuCollectStable.lua", "TofuCompendium.lua", "TofuExplore.lua", "TofuLibrary.lua", "TofuProfessions.lua", "TofuServer.lua"}),
    (r"J\.CreateListHead\(", "J.CreateCatalogPage's list.head", {"Collections.lua", "TofuCollectStable.lua"}),
    (r"J\.CreateModelView\(", "J.CreateDetailPanel, or a kind of J.MODEL_KINDS", {"Collections.lua", "Overview.lua", "TofuCollectStable.lua", "TofuPvpBosses.lua", "TofuServices.lua"}),
    (r'"INV_Misc_Map_01" \}|name = "The Burning Crusade", icon', "J.EXPANSIONS and J.FACETS.expansion", {"TofuCollectStable.lua"}),
]
CPP_RULES = [
    (r"IsRandomBot\(player\) \|\| .*IsAddclassBot\(player\)", {"JournalAccount.cpp"}, "Account::Tracked"),
    (r"GetPlayerbotAI\(player\)", {"JournalShared.cpp"}, "Shared::PlayedByBot"),
    (r"map == 0 \|\| map == 1 \|\| map == 530", {"JournalShared.h"}, "Shared::IsOpenMap"),
]
TRIVIAL = {"end)", "end,", "else", "return", "});", "break;", "end", "{", "}", "};"}


def code(path, comment):
    for number, raw in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        line = raw.strip()
        if "own: " in line or line.startswith((comment, "*", "/*", "#include")):
            continue
        yield number, re.sub(rf"\s+{re.escape(comment)} .*$", "", line)


def check_rules(files, comment, rules, problems):
    for path in files:
        for number, line in code(path, comment):
            for pattern, homes, instead in rules:
                match = path.name not in homes and re.search(pattern, line)
                if match and not (instead.startswith("J.CreateSearch") and match.group(0).endswith("true)")):
                    problems.append(f"{path.relative_to(ROOT)}:{number}: its own version of a shared part; use {instead}: {line[:90]}")


def check_masters(files, problems):
    for pattern, instead, waiting in MASTERS:
        users = set()
        for path in files:
            if path.name in PARTS or path.name in FAMILIES:
                continue
            for number, line in code(path, "--"):
                if re.search(pattern, line):
                    users.add(path.name)
                    if path.name not in waiting:
                        problems.append(f"{path.relative_to(ROOT)}:{number}: puts a master system together by hand; use {instead}: {line[:90]}")
        for name in sorted(waiting - users):
            problems.append(f"tools/shared_parts_test.py: {name} no longer needs to wait for {instead.split(',')[0]}; take it off the list")


def check_copies(files, comment, problems):
    lines, windows = {}, collections.defaultdict(list)
    for path in files:
        lines[path] = [(n, re.sub(r"\s+", " ", c)) for n, c in code(path, comment) if len(c) > 3 and c not in TRIVIAL]
        for i in range(len(lines[path]) - BLOCK + 1):
            windows["\n".join(c for _, c in lines[path][i:i + BLOCK])].append((path, i))
    seen = set()
    for places in windows.values():
        first = places[0]
        for other in places[1:]:
            follows = (first[0], first[1] - 1, other[0], other[1] - 1) in seen
            seen.add((*first, *other))
            if not follows:
                a, b = lines[first[0]][first[1]][0], lines[other[0]][other[1]][0]
                problems.append(f"{other[0].relative_to(ROOT)}:{b}: copied from {first[0].relative_to(ROOT)}:{a}; move the block to a shared file")


def main():
    problems = []
    addon = [p for p in sorted(ADDON.glob("*.lua")) if p.name not in DATA and p.name not in WAITING]
    src = sorted([*SRC.glob("*.cpp"), *SRC.glob("*.h")])
    check_rules(addon, "--", RULES, problems)
    check_masters([p for p in sorted(ADDON.glob("*.lua")) if p.name not in DATA], problems)
    check_copies(addon, "--", problems)
    check_rules(src, "//", CPP_RULES, problems)
    check_copies(src, "//", problems)
    for name, left in WAITING.items():
        if (ADDON / name).exists():
            print(f"still to move: {name} ({left})")
    print("pages still put together by hand: " + ", ".join(sorted(set().union(*(w for _, _, w in MASTERS)))))
    print("\n".join(problems) if problems else "shared parts test OK")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())

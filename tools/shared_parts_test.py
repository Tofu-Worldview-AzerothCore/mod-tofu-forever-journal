#!/usr/bin/env python3
"""Fails when a page of the Journal has its own version of something the pages share.

Run from the repo's root, before every push that touches addon/Journal or src: python3 -I tools/shared_parts_test.py
Expected: shared parts test OK.

Five checks:
  1. What addon/Journal/Parts.lua and Widgets.lua make (progress bars, search boxes, padlocks, lists that scroll by rows, dates, percentages, lock texts, the factions' names and colors) is made nowhere else. RULES has each with the call to use instead.
  2. No block of BLOCK or more lines is in two places of the addon, or of src: move it to Parts.lua (or the page family's own shared file: TofuAccomplish.lua, TofuPvp.lua), or to src/JournalShared.h.

  3. The master systems (Filter, Organize, the sidebar, the model viewer, the detail panel, the page) are used through the core's templates. MASTERS has each with the pages that still put it together by hand: a page not on its list fails, and so does a listed page that no longer needs to be, so the lists only get shorter.
  4. Bordered boxes and links put into the chat are not made by hand. BY_HAND has each with how many lines of it every file still has: more fails, and so does fewer until the number here is lowered.
  5. No function of the addon is a reworded copy of one in another file: two of NEAR_TOKENS or more tokens that are NEAR alike once their own names, texts, and numbers are left out. NEAR_KNOWN has the pairs still to merge; it only gets shorter. It sees neither copies inside one file nor C++.

A function that has to stay beside its like has "-- own: <reason>" at the end of its first line.
A line that really needs its own version says so and why: "-- own: <reason>" at its end (Lua), "// own: <reason>" (C++).
"""
import collections
import difflib
import itertools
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
    (r"J\.RegisterFilter\(", "J.UseFilter with the options of J.Filters", {"TofuCollectStable.lua"}),
    (r'section = "(Progress|Progression|Availability)"', "J.Filters.Progress, .Locked, or .Unobtainable", {"TofuCollectStable.lua"}),
    (r"J\.CreateOrganize\(", "J.CreateOrganizer, or J.CreateCatalogPage", {"Collections.lua", "QuestTab.lua", "TofuCollectStable.lua", "TofuCompendium.lua", "TofuProfessions.lua"}),
    (r"J\.CreateRail\(", "J.CreateCatalogPage", {"Collections.lua", "DirectoryTab.lua", "QuestTab.lua", "TofuCollectStable.lua", "TofuCompendium.lua", "TofuExplore.lua", "TofuLibrary.lua", "TofuProfessions.lua", "TofuServer.lua"}),
    (r"J\.CreateListHead\(", "J.CreateCatalogPage's list.head", {"Collections.lua", "TofuCollectStable.lua"}),
    (r"J\.CreateModelView\(", "J.CreateDetailPanel, or a kind of J.MODEL_KINDS", {"Collections.lua", "TofuCollectStable.lua", "TofuPvpBosses.lua", "TofuServices.lua"}),
    (r'"INV_Misc_Map_01" \}|name = "The Burning Crusade", icon', "J.EXPANSIONS and J.FACETS.expansion", set()),
]
# (what is made by hand, the core's way, the lines each file still has). Lower or remove a number once its lines are moved; never raise one or add a file.
BY_HAND = [
    (r":SetBackdrop\(\{", "J.CreateCard or J.CreateInset; a box with another look is an option of theirs", {
        "Frame.lua": 1, "Instance.lua": 1, "InstanceList.lua": 1, "InstanceScaling.lua": 1, "Loot.lua": 1, "Lore.lua": 1, "Overview.lua": 1, "TofuAccomplish.lua": 3, "TofuCompendium.lua": 1, "TofuExplore.lua": 1, "TofuInstanceMap.lua": 1, "TofuPvp.lua": 1, "TofuQuestLog.lua": 1, "TofuReputations.lua": 1, "TofuServices.lua": 3, "TofuSkills.lua": 1, "TofuSpells.lua": 1, "TofuStats.lua": 4, "TofuTryGear.lua": 1,
    }),
    (r"ChatEdit_InsertLink\(", "J.HandleItemClick for an item; for any other link one shared function in Widgets.lua, which also opens the chat when no box is open", {
        "Collections.lua": 1, "Quests.lua": 2, "TofuAchievements.lua": 1, "TofuCabinet.lua": 1, "TofuProfessionOverview.lua": 1, "TofuProfessions.lua": 2, "TofuPvpBosses.lua": 1, "TofuSpells.lua": 2, "TofuStats.lua": 1, "TofuTalents.lua": 2,
    }),
]
NEAR = 0.8
NEAR_TOKENS = 60
NEAR_LINES = range(6, 81)
# Pairs of functions still to merge into one shared function. Take a pair off once it is merged; never add one.
NEAR_KNOWN = {
    ("Collections.lua:holders", "TofuCabinet.lua:d.Holders"),
    ("Core.lua:J.SpellDescription", "TofuCabinet.lua:J.ItemUseText"),
    ("CoreDetail.lua:d.Line", "TofuReputations.lua:line"),
    ("Data.lua:J.LoadQuestHeadings", "Lore.lua:J.LoadLoreZones"),
    ("TofuCollectStable.lua:countLooks", "TofuProfessions.lua:countPage"),
    ("TofuPatches.lua:line", "TofuServer.lua:line"),
    ("TofuProfessionOverview.lua:shown", "TofuProfessions.lua:knownBy"),
    ("TofuReputations.lua:loadFaction", "TofuWorldEvents.lua:loadEvent"),
    ("TofuServices.lua:act", "TofuTalents.lua:act"),
}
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


def check_by_hand(files, problems):
    for pattern, instead, known in BY_HAND:
        found = collections.defaultdict(list)
        for path in files:
            if path.name not in PARTS:
                found[path.name] += [(number, line) for number, line in code(path, "--") if re.search(pattern, line)]
        for name in sorted(set(known) | set(found)):
            have, allowed = found.get(name, []), known.get(name, 0)
            if len(have) > allowed:
                problems.append(f"addon/Journal/{name}: {len(have)} made by hand where {allowed} are known (lines {', '.join(str(n) for n, _ in have)}); use {instead}")
            elif len(have) < allowed:
                problems.append(f"tools/shared_parts_test.py: {name} has {len(have)} left of {allowed} for {pattern}; lower its number in BY_HAND, or take it off at 0")


LUA_WORDS = set("and break do else elseif end false for function if in local nil not or repeat return then true until while".split())


def functions(path):
    lines = path.read_text(encoding="utf-8").splitlines()
    for start, line in enumerate(lines):
        head = re.match(r"^(\s*)(?:local )?function ([\w.:]+)", line)
        if not head or "own: " in line:
            continue
        end = next((i for i in range(start + 1, len(lines)) if lines[i].rstrip() == head.group(1) + "end"), None)
        if end is None or end - start not in NEAR_LINES:
            continue
        shape, before = [], ""
        for token in re.findall(r'"[^"]*"|\w+|[^\s\w]', "\n".join(re.sub(r"--.*", "", x) for x in lines[start + 1:end])):
            # What is called on something (.SetText, :Show) keeps its name; a function's own names, texts, and numbers do not.
            shape.append("S" if token[0] == '"' else "N" if token[0].isdigit() else "V" if (token[0].isalpha() or token[0] == "_") and token not in LUA_WORDS and before not in (".", ":") else token)
            before = token
        if len(shape) >= NEAR_TOKENS:
            yield path.name, start + 1, head.group(2), shape, collections.Counter(shape)


def near_pairs(files):
    found = {}
    for a, b in itertools.combinations([f for path in files for f in functions(path)], 2):
        if a[0] == b[0]:
            continue
        size = len(a[3]) + len(b[3])
        if 2 * min(len(a[3]), len(b[3])) < NEAR * size or 2 * sum((a[4] & b[4]).values()) < NEAR * size:
            continue
        ratio = difflib.SequenceMatcher(None, a[3], b[3], False).ratio()
        if ratio >= NEAR:
            found[tuple(sorted((f"{a[0]}:{a[2]}", f"{b[0]}:{b[2]}")))] = (ratio, a, b)
    return found


def check_near(files, problems):
    found = near_pairs(files)
    for pair, (ratio, a, b) in sorted(found.items()):
        if pair not in NEAR_KNOWN:
            problems.append(f"addon/Journal/{b[0]}:{b[1]}: {b[2]} is {ratio:.0%} the same as {a[2]} in {a[0]}:{a[1]}; make one shared function of them, with what differs as an argument")
    for pair in sorted(NEAR_KNOWN - set(found)):
        problems.append(f"tools/shared_parts_test.py: {' and '.join(pair)} are no longer alike; take the pair off NEAR_KNOWN")


def main():
    problems = []
    addon = [p for p in sorted(ADDON.glob("*.lua")) if p.name not in DATA and p.name not in WAITING]
    src = sorted([*SRC.glob("*.cpp"), *SRC.glob("*.h")])
    check_rules(addon, "--", RULES, problems)
    every = [p for p in sorted(ADDON.glob("*.lua")) if p.name not in DATA]
    check_masters(every, problems)
    check_by_hand(every, problems)
    check_near(every, problems)
    check_copies(addon, "--", problems)
    check_rules(src, "//", CPP_RULES, problems)
    check_copies(src, "//", problems)
    for name, left in WAITING.items():
        if (ADDON / name).exists():
            print(f"still to move: {name} ({left})")
    print("pages still put together by hand: " + ", ".join(sorted(set().union(*(w for _, _, w in MASTERS)))))
    print(f"still by hand: {sum(BY_HAND[0][2].values())} boxes, {sum(BY_HAND[1][2].values())} chat links, {len(NEAR_KNOWN)} pairs of functions alike")
    print("\n".join(problems) if problems else "shared parts test OK")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())

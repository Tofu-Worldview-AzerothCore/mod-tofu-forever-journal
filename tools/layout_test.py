"""Finds text of the Journal that leaves its card, its page, or its own place over another text.

Runs every tools/*_test.lua with the real places and widths of tools/layout_geometry.lua added to the stand-in for the game, and looks at every page those tests open. Run from the repo's root, before every push that touches addon/Journal: python3 -I tools/layout_test.py. Needs lupa (pip install lupa). Expected: layout test OK.

  PAST   a text ends beside its card or page
  BELOW  a text ends under its card
  OVER   two texts share the same place
  LONG   the same would happen with a name of 40 letters, as the longest quests, items, and achievements have
  CUT    a text ends in "..." for want of room, and no hover has the whole of it
  MORE   a text can be drawn on more lines than its page made room for, because the client draws letters a little wider than it says (J.TextWidth and J.TextHeight in Parts.lua allow for that)
  LOST   nothing places the text (with --all)

A finding that is right as it is goes in KNOWN with its reason. --all shows those too.
"""
import glob
import os
import sys
from concurrent.futures import ProcessPoolExecutor

# (kind, file the text is made in, part of the text or of the finding): why it is right.
KNOWN = {
    ("PAST", "TofuChallenges.lua", "Outland"): "the test's Progression has 2 tiers where the server has 18, so its segments are too wide",
    ("PAST", "TofuChallenges.lua", "Northrend"): "the same",
    ("LONG", "TofuExplore.lua", "Westfall"): "zone names on the map are fixed, and f:Label fits each into its room",
    ("LONG", "button |cffffd200Westfall", ""): "the zone buttons over a quest's map are as wide as their names",
    ("OVER", "TofuWorldCalendar.lua", "Naxxramas"): "a day of the calendar gives a name two lines, and the client cuts it there, as in the game's own calendar",
    ("LONG", "button |cffffd200Orgrimmar", ""): "the same over a faction's map",
    ("LONG", "button |cffb0b0b0Icecrown", ""): "the same",
    ("LONG", "TofuServices.lua", "Newborn"): "a character's name has 12 letters at most, which fits beside the button with the dead mark",
    ("LONG", "TofuServices.lua", "Oldwick"): "the same, without the mark",
}

# Files whose CUT, MORE, and "by measuring" texts still wait, because another thread held them when the rule came (2026-12-30): only take files off. Every other kind of finding counts in them too.
WAITING = {"CorePage.lua", "TofuAccomplish.lua", "TofuCabinet.lua", "TofuCompendium.lua", "TofuProfessions.lua", "TofuPvpMap.lua", "TofuQuestLog.lua", "TofuReputations.lua"}

GEOMETRY_AT = "math.atan2 = math.atan2 or math.atan"
STEP = 'local function step(name, fn)\n'
LOOK = "do local wait = tick tick = function (seconds) wait(seconds) AUDIT(NOW or 'the login') end end\n"


def run(test):
    import lupa.lua54 as lupa

    smoke = open("tools/addon_smoke_test.lua", encoding="utf-8").read()
    for mark in (GEOMETRY_AT, STEP):
        if mark not in smoke:
            sys.exit("tools/addon_smoke_test.lua no longer has: " + mark)
    smoke = smoke.replace(GEOMETRY_AT, open("tools/layout_geometry.lua", encoding="utf-8").read() + "\n" + GEOMETRY_AT, 1).replace(STEP, LOOK + STEP + "	NOW = name\n", 1)
    lines = []
    lua = lupa.LuaRuntime(unpack_returned_tuples=True)
    g = lua.globals()
    g.SMOKE, g.TEST, g.print = smoke, test, lambda *parts: lines.append(" ".join(str(p) for p in parts))
    lua.execute("""
        arg = { [0] = TEST, "addon/Journal" }
        local open = io.open
        io.open = function (path, ...)
            if path ~= "tools/addon_smoke_test.lua" then return open(path, ...) end
            return { read = function () return SMOKE end, close = function () end }
        end
        local chunk = TEST == "tools/addon_smoke_test.lua" and assert(load(SMOKE, "=smoke")) or assert(loadfile(TEST))
        os.exit = function () error("exit") end
        RAN, WHY = pcall(chunk)
    """)
    if not g.RAN and "error(s)" not in str(g.WHY) and "exit" not in str(g.WHY):
        lines.append("@@STOPPED\t%s\t\t%s\t" % (test, str(g.WHY).splitlines()[0]))
    if "--count" in sys.argv:
        print(test, dict(g.SEEN or {}))
    return [tuple(line[2:].split("\t")) for line in lines if line.startswith("@@")]


def main():
    everything = "--all" in sys.argv
    tests = sorted(glob.glob("tools/*_test.lua"))
    found = {}
    with ProcessPoolExecutor() as pool:
        for rows in pool.map(run, tests):
            for kind, made, step, more, text in rows:
                found.setdefault((kind, made, "".join(c for c in text if not c.isdigit())[:24]), (kind, made, step, more, text))
    shown, waiting = 0, set()
    for kind, made, step, more, text in sorted(found.values()):
        why = next((why for (k, where, part), why in KNOWN.items() if k == kind and where in made and (part in text or part in more)), None)
        if kind == "LOST":
            why = why or "nothing places it in the test"
        if not why and made.split(":")[0] in WAITING and (kind in ("CUT", "MORE") or " by measuring" in more):
            why = "its file waits (WAITING)"
            waiting.add(made.split(":")[0])
        if why and not everything:
            continue
        shown += 0 if why else 1
        print(f"{kind}  {made}  {more}  '{text}'  [{step}]" + (f"  KNOWN: {why}" if why else ""))
    if waiting:
        print("still to move to J.TextWidth, J.TextHeight, and J.FitText: " + ", ".join(sorted(waiting)))
    for name in sorted(WAITING - waiting):
        print(f"{name} has none left: take it out of WAITING")
    print("layout test OK" if not shown else f"{shown} text(s) out of place")
    return 1 if shown else 0


if __name__ == "__main__":
    sys.exit(main())

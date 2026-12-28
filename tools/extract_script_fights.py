#!/usr/bin/env python3
"""
Reads AzerothCore creature scripts (C++) and writes, per ScriptName, how often the script uses each
spell and what it does when its health falls to a mark, as SQL for
mod_forever_journal_tofu_dungeon_timer and mod_forever_journal_tofu_dungeon_mark. Boss scripts keep
this in code alone. SmartAI creatures need no reading: the server has their events.

Run it against the core this server runs, as extract_script_spells.py, whose reading of files,
constants, and script names it shares:

    python3 tools/extract_script_fights.py \
        --out data/sql/db-world/updates/mod_forever_journal_tofu_dungeon_script_fights.sql \
        /path/to/azerothcore/src/server/scripts \
        /path/to/mod-individual-progression/src

What it isn't sure of it leaves out: no row is better than a wrong one.

Timers. A spell's row has when it is first used and how long until it is used again, each a range in
milliseconds, NULL where the script doesn't say it plainly.
  * read are ScheduleEvent(EVENT_X, ...) with its case in the same script, scheduler Schedule(...)
    with its task, and ScheduleTimedEvent(...);
  * the spells are those cast in the case or the task itself, not in functions it calls;
  * the repeat is the one after the cast; with none after it, the one before it. Two different ones
    are unknown (a retry after a failed cast mostly stands before the cast, so it doesn't count);
  * the first use counts from the pull, so it is only written when it is scheduled there
    (JustEngagedWith, Reset, or a function they call), once, and under no condition;
  * a time that depends on anything (the difficulty, a variable) is unknown;
  * a task that picks one of several spells, rolls whether to cast, or asks for its health, gives no rows;
  * a spell with two different timers (one for each phase, mostly) has its repeat only when both agree.

Marks. A row for each health percentage the script waits for, with the spells it casts or starts
then ("a/b/c"), empty when it only does something else.
  * ScheduleHealthCheckEvent(...) always;
  * if (HealthBelowPct(n)) and if (HealthBelowPctDamaged(n, damage)) only where the branch changes
    the fight: it sets a phase, starts, stops, or drops timers, or the test is made while damage is
    taken.
    A test inside an event's case is one only when the event is named for health;
  * 2 percent and less is the end of the fight, no mark, and neither is a point where it only talks;
  * a test for less than 51 percent is written as 50, and so on.
"""

import argparse
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import extract_script_spells as spells  # noqa: E402

CAST = re.compile(r"\b(?:DoCast\w*|CastSpell|CastCustomSpell|AddAura|DoCastSpell|CastAura)\s*\(")
TIMER_CALL = re.compile(r"\b(ScheduleTimedEvent|Schedule)\s*\(")
EVENT_CALL = re.compile(r"\b(?:ScheduleEvent|RescheduleEvent|ScheduleNextEvent)\s*\(")
REPEAT_CALL = re.compile(r"\bRepeat(?:Event)?\s*\(")
CASE = re.compile(r"\bcase\s+(\w+)\s*:")
HEALTH_EVENT = re.compile(r"\bScheduleHealthCheckEvent\s*\(")
HEALTH_TEST = re.compile(r"\bHealthBelowPct(?:Damaged)?\s*\(\s*(\d+)(?:\.0?f?)?\s*[,)]")
CHANGES_FIGHT = re.compile(r"\b(?:Schedule\w*|SetPhase\w*|SetEventMask|CancelAll|CancelEvent\w*|RemoveEvent\w*|DoAction)\s*\(|\bevents\w*\s*\.\s*Reset\s*\(|\b_?[pP]hase\w*\s*(?:=[^=]|\+\+)|\+\+_?[pP]hase")
PICKS = re.compile(r"\bRAND\s*\(|\bswitch\s*\(|\burand\s*\(|\brand_chance|\belse\b|\bSelectRandomContainerElement|\?")
ROLLS = re.compile(r"\broll_chance_[if]\s*\(|\bHealth(?:Below|Above)Pct\w*\s*\(")
NO_CAST = re.compile(r"Remove\w*Aura|HasAura|GetAura|Immun|Interrupt|HasSpellCooldown|IsNonMelee|FindCurrentSpell")
MILLISECONDS = {None: 1, "ms": 1, "s": 1000, "min": 60000, "h": 3600000, "Milliseconds": 1, "Seconds": 1000, "Minutes": 60000}
FLOAT_TIME = re.compile(r"^(\d+\.\d+)\s*(s|min)$")
LAST_MARK = 2
TALK = re.compile(r"\b(?:Talk|TalkToMap|Yell|Say|TextEmote|PlaySound\w*|DoPlaySoundToSet|PlayDirectSound)\s*\(")


def as_told(health):
    """HealthBelowPct(51) is true from 50.99 percent on: 50, as players know it."""
    return {67: 66, 34: 33}.get(health, health - 1 if health % 5 == 1 and health > 5 else health)


def does_something(branch):
    """Whether a branch does more than talk."""
    out = branch
    for m in reversed(list(TALK.finditer(branch))):
        _, end = spells.call_args(branch, m.end() - 1)
        out = out[:m.start()] + out[end:]
    return re.search(r"\w\s*\(|[^=!<>]=[^=]|\+\+", re.sub(r"^\s*\[[^\]]*\]\s*(?:\(\s*\))?", "", out)) is not None


def ms_of(arg):
    """A fixed time in milliseconds, else None."""
    arg = arg.strip()
    m = FLOAT_TIME.match(arg)
    if m:
        return int(round(float(m.group(1)) * MILLISECONDS[m.group(2)]))
    m = spells.DURATION.match(arg)
    if not m:
        return None
    if m.group(1):
        # A bare number is a group, or a time from before the literals; 0 is both.
        return int(m.group(1)) * MILLISECONDS[m.group(2)] if m.group(2) or int(m.group(1)) == 0 else None
    return int(m.group(4)) * MILLISECONDS[m.group(3)]


def span_ms(args):
    """(from, to) of a call's leading time arguments, and how many they are; None when the first isn't fixed."""
    first = ms_of(args[0]) if args else None
    if first is None:
        return None, 1
    second = ms_of(args[1]) if len(args) > 1 and re.match(r"^[\d.]+\s*(ms|s|min|h)$|^\w+\s*\(\s*\d+\s*\)$", args[1]) else None
    if second is None:
        # A second time that can't be read (IsHeroic() ? 5s : 8s) makes the first one no fixed time.
        if len(args) > 1 and re.search(r"\d\s*(ms|s|min)\b|\bRAID_MODE\b|\bDUNGEON_MODE\b", args[1]) and "{" not in args[1]:
            return None, 2
        return (first, first), 1
    return (min(first, second), max(first, second)), 2


def blank_nested(text):
    """The text with the bodies of tasks scheduled inside it blanked, so that what they cast isn't read as cast here."""
    out = list(text)
    for m in re.finditer(r"\b(?:Schedule|ScheduleTimedEvent|AddEventAtOffset|ScheduleHealthCheckEvent)\s*\(", text):
        _, end = spells.call_args(text, m.end() - 1)
        for i in range(m.end(), end - 1):
            if out[i] != "\n":
                out[i] = " "
    return "".join(out)


def casts_in(text, consts):
    """[(position, spell)] of the casts in a text."""
    out = []
    for m in CAST.finditer(text):
        args, end = spells.call_args(text, m.end() - 1)
        call = text[m.start():end]
        for ident in spells.SPELL_IDENT.findall(call):
            if ident in consts:
                out.append((m.start(), consts[ident]))
        for number in spells.CAST_NUMBER_FIRST.findall(call) + spells.CAST_NUMBER_SECOND.findall(call):
            out.append((m.start(), int(number)))
    return out


class Script:
    def __init__(self, body, consts):
        self.body = body
        self.consts = consts
        self.functions = []
        for m in spells.FUNCTION.finditer(body):
            if m.group(1) not in spells.NOT_FUNCTIONS:
                span = spells.span_of(body, m.end() - 1)
                if span:
                    self.functions.append((m.group(1), span))
        self.engage = set(spells.ENGAGE)
        for name, (lo, hi) in self.functions:
            if name in spells.ENGAGE:
                for other, _ in self.functions:
                    if re.search(r"\b" + other + r"\s*\(", body[lo:hi]):
                        self.engage.add(other)
        self.cases = self.read_cases()

    def read_cases(self):
        """event -> [(start, end)] of the text its case runs, falling through to what follows."""
        out = {}
        for m in CASE.finditer(self.body):
            if not m.group(1).startswith("EVENT"):
                continue
            at, depth, i = m.end(), 0, m.end()
            while i < len(self.body):
                c = self.body[i]
                if c == "{":
                    depth += 1
                elif c == "}":
                    depth -= 1
                    if depth < 0:
                        break
                elif depth == 0 and c == "b" and re.match(r"break\s*;", self.body[i:]):
                    break
                elif depth == 0 and c == "r" and re.match(r"return\b", self.body[i:]) and not self.body[i - 1].isalnum():
                    # "return;" at the case's own level, unless it hangs on an if.
                    before = self.body[max(self.body.rfind(x, at, i) for x in ";{}:") + 1:i]
                    if not re.search(r"\b(if|else)\b", before):
                        break
                elif depth == 0 and c == "c" and i > at and re.match(r"case\s+\w+\s*:", self.body[i:]) and self.body[at:i].strip():
                    break
                elif depth == 0 and c == "d" and re.match(r"default\s*:", self.body[i:]):
                    break
                i += 1
            out.setdefault(m.group(1), []).append((at, i))
        return out

    def function_at(self, pos):
        inner = None
        for name, (lo, hi) in self.functions:
            if lo < pos < hi and (inner is None or lo > inner[1]):
                inner = (name, lo)
        return inner

    def in_task(self, pos, lo):
        """Is pos inside a task (a lambda) of the function whose body starts at lo?"""
        for m in re.finditer(r"\[[^\[\]]*\]\s*(?:\([^()]*\))?\s*(?:mutable\s*)?\{", self.body[lo:pos]):
            span = spells.span_of(self.body, lo + m.end() - 1)
            if span and span[0] < pos < span[1]:
                return True
        return False

    def conditional(self, pos, lo):
        def before(at):
            start = max(self.body.rfind(c, lo, at) for c in ";{}")
            return self.body[start + 1:at]
        if re.search(r"\b(if|else|switch|case)\b", before(pos)):
            return True
        depth = 0
        for i in range(pos - 1, lo, -1):
            if self.body[i] == "}":
                depth += 1
            elif self.body[i] == "{":
                if depth == 0:
                    if re.search(r"\b(if|else|switch|for|while)\b", before(i)):
                        return True
                else:
                    depth -= 1
        return False

    def from_pull(self, pos):
        inner = self.function_at(pos)
        return inner is not None and inner[0] in self.engage and not self.conditional(pos, inner[1]) and not self.in_task(pos, inner[1])

    def uses(self, text, own=None):
        """What a case or a task does: {spell: repeat}, the repeat (from, to), "once", or None for unknown. own is the text's own event, whose ScheduleEvent is a repeat; for a task its first delay, for a bare Repeat()."""
        flat = blank_nested(text)
        casts = casts_in(flat, self.consts)
        distinct = {spell for _, spell in casts}
        if not distinct or ROLLS.search(flat) or (len(distinct) > 1 and PICKS.search(flat)):
            return {}
        repeats = []
        for m in REPEAT_CALL.finditer(flat):
            args, _ = spells.call_args(flat, m.end() - 1)
            if args == [""] or not args:
                repeats.append((m.start(), own if isinstance(own, tuple) else None))
            else:
                span, used = span_ms(args)
                repeats.append((m.start(), span if used == len(args) else None))
        if isinstance(own, str):
            for m in EVENT_CALL.finditer(flat):
                args, _ = spells.call_args(flat, m.end() - 1)
                if args and args[0] == own:
                    repeats.append((m.start(), span_ms(args[1:])[0]))
        out = {}
        for spell in distinct:
            last = max(pos for pos, s in casts if s == spell)
            after = {r for pos, r in repeats if pos > last}
            if not after:
                after = {r for pos, r in repeats}
            out[spell] = "once" if not after else after.pop() if len(after) == 1 else None
        return out

    def timers(self):
        """[(spell, first or None, repeat, "once", or None)]"""
        out = []
        for m in TIMER_CALL.finditer(self.body):
            args, _ = spells.call_args(self.body, m.end() - 1)
            at = next((i for i, a in enumerate(args) if "{" in a), None)
            if at is None or at == 0:
                continue
            first, used = span_ms(args[:at])
            pulled = self.from_pull(m.start())
            task = args[at]
            if m.group(1) == "ScheduleTimedEvent":
                rest = args[at + 1:]
                again = span_ms(rest)[0] if rest else None
                if len(rest) >= 3 and rest[2] not in ("0", ""):
                    again = "once"
                for spell in self.uses(task, (None,)):
                    out.append((spell, first if pulled else None, again))
            else:
                for spell, again in self.uses(task, first if first else (None,)).items():
                    out.append((spell, first if pulled else None, None if again == (None,) else again))

        sites = {}
        for m in EVENT_CALL.finditer(self.body):
            args, _ = spells.call_args(self.body, m.end() - 1)
            if len(args) < 2:
                continue
            event = args[0]
            if any(lo <= m.start() < hi for lo, hi in self.cases.get(event, [])):
                continue
            sites.setdefault(event, []).append((span_ms(args[1:])[0], self.from_pull(m.start())))
        for event, spans in self.cases.items():
            if event not in sites or len(spans) != 1:
                continue
            pulls = {first for first, pulled in sites[event] if pulled}
            first = pulls.pop() if len(pulls) == 1 else None
            for spell, again in self.uses(self.body[spans[0][0]:spans[0][1]], event).items():
                # An event that doesn't repeat itself but is scheduled again elsewhere comes back at times this can't tell.
                if again == "once" and len(sites[event]) > 1:
                    again = None
                out.append((spell, first, again))
        return out

    def started(self, text):
        """The spells a branch casts or starts, in their order: its own casts, its tasks', and those of the events it schedules."""
        found = list(casts_in(text, self.consts))
        # A list of spells that a loop casts names them outside of the cast.
        for line in re.finditer(r"[^\n]+", text):
            if not NO_CAST.search(line.group(0)):
                found.extend((line.start() + m.start(), self.consts[m.group(1)]) for m in spells.SPELL_IDENT.finditer(line.group(0)) if m.group(1) in self.consts)
        for m in EVENT_CALL.finditer(text):
            args, _ = spells.call_args(text, m.end() - 1)
            for lo, hi in self.cases.get(args[0], []) if args else []:
                found.extend((m.start(), spell) for _, spell in casts_in(blank_nested(self.body[lo:hi]), self.consts))
        # A function of the script that the branch calls, one level down.
        for name, (lo, hi) in self.functions:
            if name not in self.engage and name not in spells.OUT_OF_FIGHT:
                for m in re.finditer(r"(?<![\w.>:])" + name + r"\s*\(", text):
                    found.extend((m.start(), spell) for _, spell in casts_in(blank_nested(self.body[lo:hi]), self.consts))
        out = []
        for _, spell in sorted(found, key=lambda f: f[0]):
            if spell not in out:
                out.append(spell)
        return out

    def marks(self):
        """{health percentage: [spells]}"""
        out = {}
        for m in HEALTH_EVENT.finditer(self.body):
            args, _ = spells.call_args(self.body, m.end() - 1)
            if len(args) < 2 or not re.match(r"^\{?[\d\s,]+\}?$", args[0]):
                continue
            if not does_something(args[1]):
                continue
            for health in re.findall(r"\d+", args[0]):
                out.setdefault(int(health), []).extend(self.started(args[1]))
        for m in HEALTH_TEST.finditer(self.body):
            inner = self.function_at(m.start())
            if inner is None or any(lo <= m.start() < hi for event, spans in self.cases.items() if "HEALTH" not in event for lo, hi in spans) or self.in_task(m.start(), inner[1]):
                continue
            start = max(self.body.rfind(c, inner[1], m.start()) for c in ";{}")
            head = re.search(r"\bif\s*\(", self.body[start + 1:m.start()])
            # "!HealthBelowPct" and "return" branches are no marks; a test of somebody else's health isn't either.
            owner = re.search(r"(\w+)\s*->\s*$", self.body[start + 1:m.start()])
            if not head or re.search(r"!\s*(?:me\s*->\s*)?$", self.body[start + 1:m.start()]) or (owner and owner.group(1) != "me"):
                continue
            condition, end = spells.call_args(self.body, start + 1 + head.end() - 1)
            rest = self.body[end:]
            if rest.lstrip().startswith("{"):
                lo, hi = spells.span_of(self.body, end)
                branch = self.body[lo:hi + 1]
            else:
                branch = rest[:rest.find(";") + 1]
            if re.match(r"\s*return\s*;", branch.strip("{} \n")):
                continue
            named = any("HEALTH" in event and lo <= m.start() < hi for event, spans in self.cases.items() for lo, hi in spans)
            if not does_something(branch) or (inner[0] != "DamageTaken" and not named and not CHANGES_FIGHT.search(branch)):
                continue
            out.setdefault(int(m.group(1)), []).extend(self.started(branch))
        told = {}
        for health, found in out.items():
            if LAST_MARK < health < 100:
                told.setdefault(as_told(health), []).extend(found)
        return {health: list(dict.fromkeys(found)) for health, found in told.items()}


def merge(timers):
    """spell -> (first, again), where two readings of one spell must agree."""
    out = {}
    for spell, first, again in timers:
        if spell not in out:
            out[spell] = [first, again]
            continue
        # Read twice: what happens at the pull is one of them, and the repeat holds when both say it.
        if first is not None:
            out[spell][0] = first if out[spell][0] in (None, first) else None
        if out[spell][1] != again:
            out[spell][1] = None
    return {spell: (first, again) for spell, (first, again) in out.items() if first is not None or again not in (None, "once")}


def scripts_in(path, headers):
    """script name -> (timers, marks)"""
    timers, marks = {}, {}
    for name, body, consts in spells.bodies_in(path, headers):
        script = Script(body, consts)
        timers.setdefault(name, []).extend(script.timers())
        for health, found in script.marks().items():
            into = marks.setdefault(name, {}).setdefault(health, [])
            into.extend(s for s in found if s not in into)
    return {name: (merge(timers[name]), marks.get(name, {})) for name in timers}


def number(value):
    return "NULL" if value is None else str(value)


def main():
    ap = argparse.ArgumentParser(description="Timers and health marks of C++ creature scripts, as SQL.")
    ap.add_argument("roots", nargs="+", help="directories with creature scripts")
    ap.add_argument("--out", required=True, help="SQL file to write")
    args = ap.parse_args()

    result = {}
    for path, headers in spells.walk(args.roots):
        for name, (timers, marks) in scripts_in(path, headers).items():
            # A module's script of the same name takes the core's place.
            if timers or marks:
                result[name] = (timers, marks)

    timer_rows, mark_rows = [], []
    for name in sorted(result):
        timers, marks = result[name]
        for spell in sorted(timers):
            first, again = timers[spell]
            first = first or (None, None)
            again = (0, 0) if again == "once" else again or (None, None)
            timer_rows.append("('%s', %d, %s, %s, %s, %s)" % ((name, spell) + tuple(number(v) for v in first + again)))
        for health in sorted(marks, reverse=True):
            mark_rows.append("('%s', %d, '%s')" % (name, health, "/".join(str(s) for s in marks[health][:20])))

    with open(args.out, "w", encoding="utf-8", newline="\n") as out:
        out.write("-- mod-forever-journal, Tofu Worldview fork: how often C++ creature scripts use their spells, and what they do at a mark of their health.\n")
        out.write("-- Generated by tools/extract_script_fights.py; do not edit by hand.\n\n")
        out.write("-- Milliseconds. First: from the pull. Again: until the next use, 0 for never. NULL: the script doesn't say it plainly.\n")
        out.write("DROP TABLE IF EXISTS `mod_forever_journal_tofu_dungeon_timer`;\n"
                  "CREATE TABLE `mod_forever_journal_tofu_dungeon_timer` (\n"
                  "  `ScriptName` VARCHAR(64) NOT NULL,\n"
                  "  `Spell` INT UNSIGNED NOT NULL,\n"
                  "  `FirstMin` INT UNSIGNED NULL,\n"
                  "  `FirstMax` INT UNSIGNED NULL,\n"
                  "  `AgainMin` INT UNSIGNED NULL,\n"
                  "  `AgainMax` INT UNSIGNED NULL,\n"
                  "  PRIMARY KEY (`ScriptName`, `Spell`)\n"
                  ") ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='mod-forever-journal: ability timers from C++ scripts';\n\n")
        out.write("INSERT INTO `mod_forever_journal_tofu_dungeon_timer` (`ScriptName`, `Spell`, `FirstMin`, `FirstMax`, `AgainMin`, `AgainMax`) VALUES\n")
        out.write(",\n".join(timer_rows) + ";\n\n")
        out.write("-- Spells: cast or started at that percentage of its health, with / between.\n")
        out.write("DROP TABLE IF EXISTS `mod_forever_journal_tofu_dungeon_mark`;\n"
                  "CREATE TABLE `mod_forever_journal_tofu_dungeon_mark` (\n"
                  "  `ScriptName` VARCHAR(64) NOT NULL,\n"
                  "  `Health` TINYINT UNSIGNED NOT NULL,\n"
                  "  `Spells` VARCHAR(255) NOT NULL DEFAULT '',\n"
                  "  PRIMARY KEY (`ScriptName`, `Health`)\n"
                  ") ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='mod-forever-journal: health marks from C++ scripts';\n\n")
        out.write("INSERT INTO `mod_forever_journal_tofu_dungeon_mark` (`ScriptName`, `Health`, `Spells`) VALUES\n")
        out.write(",\n".join(mark_rows) + ";\n")
    print("%d timers and %d marks of %d scripts -> %s" % (len(timer_rows), len(mark_rows), len(result), args.out), file=sys.stderr)


if __name__ == "__main__":
    main()

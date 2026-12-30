"""Every {} of a format string in src has its argument, and every argument its {}: fmt drops one too many without a word, so an answer to the addon can lose its last fields.

Run in the repo's folder: python3 -I tools/format_args_test.py. Expected: format args test OK (<n> strings)
"""
import glob
import re
import sys

CALLS = re.compile(r"\b(?:StringFormat|LOG_\w+|PSendSysMessage|SendSysMessage|Query|AsyncQuery|Execute|DirectExecute|Append)\(")
STRINGS = re.compile(r'"((?:[^"\\]|\\.)*)"')


def arguments(text, i):
    """The arguments of the call whose bracket opens just before i."""
    out, depth, quote, start = [], 1, None, i
    while i < len(text):
        c = text[i]
        if quote:
            if c == "\\":
                i += 1
            elif c == quote:
                quote = None
        elif c == '"' or c == "'" and not text[i - 1].isalnum():
            quote = c
        elif c in "([{":
            depth += 1
        elif c in ")]}":
            depth -= 1
            if depth == 0:
                break
        elif c == "," and depth == 1:
            out.append(text[start:i].strip())
            start = i + 1
        i += 1
    return out + [text[start:i].strip()]


def main():
    checked, wrong = 0, 0
    for path in sorted(glob.glob("src/*.cpp") + glob.glob("src/*.h")):
        text = open(path, encoding="utf-8").read()
        for call in CALLS.finditer(text):
            args = arguments(text, call.end())
            if call.group().startswith("LOG_"):
                args = args[1:]
            if not args or not re.fullmatch(r'("(?:[^"\\]|\\.)*"\s*)+', args[0]) or any("..." in a for a in args):
                continue
            fields = re.findall(r"\{(\d*)(?::[^{}]*)?\}", "".join(STRINGS.findall(args[0])).replace("{{", "").replace("}}", ""))
            wanted = max([int(f) + 1 for f in fields if f] + [sum(not f for f in fields)])
            checked += 1
            if wanted != len(args) - 1:
                wrong += 1
                print(f"{path}:{text.count(chr(10), 0, call.start()) + 1}: {wanted} fields, {len(args) - 1} arguments")
    print(f"format args test {'FAILED' if wrong else 'OK'} ({checked} strings)")
    return wrong > 0


sys.exit(main())

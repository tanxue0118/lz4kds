#!/usr/bin/env python3
"""Static consistency checks for the android14-6.1 LZ4KDS port tree."""
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
NEW = os.path.join(HERE, "new")
ZC = os.path.join(NEW, "drivers/block/zram")

SRC = []
for root, _dirs, files in os.walk(ZC):
    for f in files:
        if f.endswith((".c", ".h")):
            SRC.append(os.path.join(root, f))
SRC.sort()

text = {}
for p in SRC:
    text[p] = open(p, encoding="utf-8").read()

problems = []


def rel(p):
    return os.path.relpath(p, NEW).replace(os.sep, "/")


# 1. brace / paren / bracket balance per file (ignoring strings, comments, chars)
def strip_code(s):
    s = re.sub(r"/\*.*?\*/", " ", s, flags=re.S)
    s = re.sub(r"//[^\n]*", " ", s)
    s = re.sub(r'"(\\.|[^"\\])*"', '""', s)
    s = re.sub(r"'(\\.|[^'\\])*'", "''", s)
    return s


for p, body in text.items():
    code = strip_code(body)
    for open_c, close_c in (("{", "}"), ("(", ")"), ("[", "]")):
        d = code.count(open_c) - code.count(close_c)
        if d:
            problems.append(f"{rel(p)}: unbalanced {open_c}{close_c} delta={d}")

# 2. every zram_sddc_* / zcomp_* identifier used must be defined or declared
ids = {}
for p, body in text.items():
    for m in re.finditer(r"\b((?:zram_sddc|zcomp)_[a-z0-9_]+)\s*\(", strip_code(body)):
        ids.setdefault(m.group(1), set()).add(rel(p))

defined = set()
for p, body in text.items():
    code = strip_code(body)
    for m in re.finditer(r"\b((?:zram_sddc|zcomp)_[a-z0-9_]+)\s*\(", code):
        # definition: preceded by a type-ish token and followed by )\n{
        pass
    for m in re.finditer(r"^\s*(?:static\s+)?(?:inline\s+)?[A-Za-z_][\w \t\*]*\b((?:zram_sddc|zcomp)_[a-z0-9_]+)\s*\(",
                         code, flags=re.M):
        defined.add(m.group(1))
    # struct member style pointers, e.g. ops->compress not matched; fine

missing = sorted(i for i in ids if i not in defined)
print("== identifiers used but never defined in the port tree ==")
for i in missing:
    print(f"  {i}  <- {sorted(ids[i])}")

# 3. 6.6-only zram members that 6.1 lacks
BAD = ["comps[", "comp_algs", "num_active_comps", "zram_destroy_comps",
       "comp_algorithm_set", "zram_read_from_zspool", "zram_set_priority",
       "ZRAM_MAX_COMPS]", "writeback_target"]
print("== 6.6-only constructs still present ==")
found = False
for p, body in text.items():
    for b in BAD:
        if b in body:
            for n, line in enumerate(body.splitlines(), 1):
                if b in line:
                    print(f"  {rel(p)}:{n}: {line.strip()}")
                    found = True
if not found:
    print("  none")

# 4. line ending / BOM hygiene
print("== file hygiene ==")
for p, body in text.items():
    raw = open(p, "rb").read()
    if b"\r" in raw:
        problems.append(f"{rel(p)}: CR present")
    if raw.startswith(b"\xef\xbb\xbf"):
        problems.append(f"{rel(p)}: BOM present")

print("== problems ==")
if problems:
    for x in problems:
        print("  " + x)
    sys.exit(1)
print("  none")
print(f"checked {len(SRC)} files")

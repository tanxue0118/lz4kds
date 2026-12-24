#!/usr/bin/env python3
"""Report tokens used by the port tree that 6.1 does not provide."""
import glob
import os
import re

HERE = os.path.dirname(os.path.abspath(__file__))
NEW = os.path.join(HERE, "new", "drivers", "block", "zram")
BASE = os.path.join(HERE, "base", "drivers", "block", "zram")

files = [p for p in glob.glob(os.path.join(NEW, "**", "*"), recursive=True)
         if p.endswith((".c", ".h"))]
texts = {p: open(p, encoding="utf-8").read() for p in files}

tokens = set()
for body in texts.values():
    tokens |= set(re.findall(r"\b(CONFIG_[A-Z0-9_]+|ZRAM_[A-Z0-9_]+|ZS_[A-Z0-9_]+)\b",
                             body))

ref = ""
for name in ("zram_drv.h", "zram_drv.c", "zcomp.h", "Kconfig", "Makefile"):
    ref += open(os.path.join(BASE, name), encoding="utf-8").read()
ref += open(os.path.join(HERE, "base", "arch", "arm64", "configs",
                         "gki_defconfig"), encoding="utf-8").read()
ref += open(os.path.join(HERE, "..", "..", "..", "work", "6.1-base",
                         "include", "linux", "zsmalloc.h"),
            encoding="utf-8").read()

port_defined = set()
for body in texts.values():
    port_defined |= set(re.findall(r"#\s*define\s+([A-Z0-9_]+)", body))
    port_defined |= set(re.findall(r"^config\s+([A-Z0-9_]+)", body, flags=re.M))

missing = sorted(t for t in tokens if t not in ref and t not in port_defined)
print("tokens used:", len(tokens))
print("=== not found in 6.1 base and not defined by the port ===")
for m in missing:
    where = sorted(os.path.relpath(p, NEW) for p, b in texts.items()
                   if re.search(rf"\b{m}\b", b))
    print(f"  {m:32s} {where}")
if not missing:
    print("  none")

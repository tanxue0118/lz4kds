#!/usr/bin/env python3
"""Generate the ACK 6.1.138 + modern-clang build workaround patch.

Kleaf builds with -Werror.  arch/arm64/kernel/proton-pack.c at 6.1.138 keeps
two MIDR tables (k132/k38) that no code path references yet, so current clang
reports -Wunused-variable and the build stops before drivers/block/zram is
even reached.  Marking them __maybe_unused is a no-op for generated code.
"""
import difflib
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
SRC = os.path.join(ROOT, "work", "6.1-base", "arch", "arm64", "kernel",
                   "proton-pack.c")
OUT = os.path.join(HERE, "out", "0000-clang-6.1.138-proton-pack-unused.patch")
REL = "arch/arm64/kernel/proton-pack.c"

PAIRS = [
    ("\tstatic const struct midr_range spectre_bhb_k132_list[] = {",
     "\tstatic const struct midr_range spectre_bhb_k132_list[] __maybe_unused = {"),
    ("\tstatic const struct midr_range spectre_bhb_k38_list[] = {",
     "\tstatic const struct midr_range spectre_bhb_k38_list[] __maybe_unused = {"),
]


def main() -> int:
    old = open(SRC, encoding="utf-8").read()
    if old.startswith("\ufeff"):
        raise SystemExit("BOM in source")
    new = old
    for before, after in PAIRS:
        if new.count(before) != 1:
            raise SystemExit(f"pattern not unique/missing: {before!r}")
        new = new.replace(before, after)

    body = list(difflib.unified_diff(old.splitlines(), new.splitlines(),
                                     fromfile=f"a/{REL}", tofile=f"b/{REL}",
                                     n=3, lineterm=""))
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(f"diff --git a/{REL} b/{REL}\n")
        fh.write("\n".join(body) + "\n")
    print(f"patch: {OUT} ({os.path.getsize(OUT)} bytes)")
    print("\n".join(body))
    return 0


if __name__ == "__main__":
    sys.exit(main())

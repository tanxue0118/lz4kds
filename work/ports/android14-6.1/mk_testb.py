#!/usr/bin/env python3
"""Build experiment B: same zram.ko, but the module selects stock `lz4`.

Why: with `lz4kds` the codec runs; with `lz4` zram goes through our rewritten
zcomp.c crypto backend. Same driver, same hooks, one variable changed.
SDDC stays off (the nosddc KO defaults `sddc=0`, and crypto lz4 exposes no
delta ops either way).
"""
import os
import shutil
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
PUB = os.path.join(ROOT, "_publish")
TPL = os.path.join(PUB, "模块模板", "小米")
KO = os.path.join(ROOT, "dist", "zram", "zram-6.1-android14-11-nosddc.ko")
WORK = os.path.join(HERE, "build-testb")
PY = sys.executable

# (exact text, replacement, why)
EDITS = [
    ("echo lz4kds > /sys/block/zram0/comp_algorithm",
     "echo lz4 > /sys/block/zram0/comp_algorithm",
     "选 stock lz4 而不是 lz4kds"),
    ('log "\u7b97\u6cd5\u5df2\u9009: lz4kds"',
     'log "\u7b97\u6cd5\u5df2\u9009: lz4 (TEST-B codec isolated)"',
     "日志标注实验 B"),
]


def main() -> int:
    if not os.path.isfile(KO):
        raise SystemExit(f"missing KO: {KO}")
    if os.path.isdir(WORK):
        shutil.rmtree(WORK)
    shutil.copytree(TPL, WORK)

    script = os.path.join(WORK, "post-fs-data.sh")
    body = open(script, encoding="utf-8").read()
    for old, new, why in EDITS:
        n = body.count(old)
        if n != 1:
            raise SystemExit(f"anchor count {n} for {why}: {old!r}")
        body = body.replace(old, new)
    with open(script, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(body)

    print("post-fs-data.sh edits applied:")
    for old, new, why in EDITS:
        print(f"  - {why}")
    for n, line in enumerate(body.splitlines(), 1):
        if "comp_algorithm" in line or "TEST-B" in line:
            print(f"    {n:4d}: {line.strip()}")

    rc = subprocess.call([PY, os.path.join(HERE, "build_zip.py"),
                          "--ko", KO,
                          "--template", WORK,
                          "--variant", "testb-lz4"])
    return rc


if __name__ == "__main__":
    sys.exit(main())

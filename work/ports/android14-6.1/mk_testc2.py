#!/usr/bin/env python3
"""Build experiment C': stock ACK zram.ko, algorithm check bypassed.

The first C package was useless: a stock ACK zram.ko has no `lz4kds` backend,
so post-fs-data.sh hit its "FAIL: KO did not register lz4kds" branch and
rolled the module back, which removes zram entirely. This variant drops the
lz4kds gate and simply selects stock lz4, so the stock ACK driver actually
runs and the experiment can answer its question.
"""
import os
import shutil
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
PUB = os.path.join(ROOT, "_publish")
TPL = os.path.join(PUB, "模块模板", "小米")
WORK = os.path.join(HERE, "build-testc")
PY = sys.executable

OLD = """if [ -w /sys/block/zram0/comp_algorithm ]; then
\tAVAIL=$(cat /sys/block/zram0/comp_algorithm 2>/dev/null)
\tcase "$AVAIL" in
\t\t*lz4kds*)
\t\t\tif echo lz4kds > /sys/block/zram0/comp_algorithm 2>>"$LOG"; then
\t\t\t\tlog "\u7b97\u6cd5\u5df2\u9009: lz4kds"
\t\t\telse
\t\t\t\tlog "WARN: \u7b97\u6cd5\u5199\u5165\u5931\u8d25\uff0c\u7ee7\u7eed\u89c2\u5bdf"
\t\t\tfi
\t\t\t;;
\t\t*)
\t\t\t# \u81ea\u7f16 KO \u91cc\u6ca1\u6709 lz4kds \u540e\u7aef \u2014\u2014 \u8bf4\u660e\u6e90\u7801/\u7f16\u8bd1\u914d\u7f6e\u4e0d\u5bf9\uff0c
\t\t\t# \u8fd9\u65f6\u5019\u4fdd\u7559\u8fd9\u4e2a KO \u6beb\u65e0\u610f\u4e49\uff0c\u76f4\u63a5\u56de\u6eda\u66f4\u5b89\u5168
\t\t\tlog "FAIL: KO \u672a\u6ce8\u518c lz4kds\uff08\u53ef\u7528: $AVAIL\uff09\uff0c\u56de\u6eda"
\t\t\trollback
\t\t\texit 0
\t\t\t;;
\tesac
fi
"""

NEW = """if [ -w /sys/block/zram0/comp_algorithm ]; then
\tAVAIL=$(cat /sys/block/zram0/comp_algorithm 2>/dev/null)
\tlog "TEST-C: \u53ef\u7528\u7b97\u6cd5 = $AVAIL"
\t# Experiment C: stock ACK zram.ko has no lz4kds backend by design, so do
\t# not treat that as a reason to roll back. Just select stock lz4.
\tif echo lz4 > /sys/block/zram0/comp_algorithm 2>>"$LOG"; then
\t\tlog "\u7b97\u6cd5\u5df2\u9009: lz4 (TEST-C stock ACK driver)"
\telse
\t\tlog "WARN: \u7b97\u6cd5\u5199\u5165\u5931\u8d25\uff0c\u7ee7\u7eed\u89c2\u5bdf"
\tfi
fi
"""


def main() -> int:
    ko = os.path.join(ROOT, "dist", "zram", "zram-6.1-android14-11-stockack.ko")
    if not os.path.isfile(ko):
        raise SystemExit("missing stock KO: %s" % ko)

    if os.path.isdir(WORK):
        shutil.rmtree(WORK)
    shutil.copytree(TPL, WORK)

    script = os.path.join(WORK, "post-fs-data.sh")
    body = open(script, encoding="utf-8").read()
    if body.count(OLD) != 1:
        raise SystemExit("algorithm block not found exactly once "
                         "(count=%d)" % body.count(OLD))
    body = body.replace(OLD, NEW)
    with open(script, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(body)

    print("post-fs-data.sh: lz4kds gate removed, selects stock lz4")
    for n, line in enumerate(body.splitlines(), 1):
        if "TEST-C" in line or "comp_algorithm" in line:
            print("  %4d: %s" % (n, line.strip()))

    return subprocess.call([PY, os.path.join(HERE, "build_zip.py"),
                            "--ko", ko,
                            "--template", WORK,
                            "--variant", "testc2-stockack-nogate"])


if __name__ == "__main__":
    sys.exit(main())

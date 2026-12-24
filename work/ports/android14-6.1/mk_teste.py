#!/usr/bin/env python3
"""Build experiment E: the ORIGINAL vendor zram.ko, hot-swapped by our module.

Why this is the cleanest control: the KO is byte-identical to what the device
already loads at boot, so vermagic/srcversion/CRC all match perfectly. If the
device still freezes, the fault is in the hot-swap mechanism itself (rmmod /
insmod ordering, the vendor swap service, init timing) and has nothing to do
with our code or with ACK's build.
"""
import os
import shutil
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
PUB = os.path.join(ROOT, "_publish")
KO_SRC = r"D:\zram.ko"
WORK = os.path.join(HERE, "build-teste")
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
\tlog "TEST-E: \u53ef\u7528\u7b97\u6cd5 = $AVAIL"
\t# Experiment E: the ORIGINAL vendor zram.ko, so lz4kds is absent by design.
\t# Select stock lz4 and keep going.
\tif echo lz4 > /sys/block/zram0/comp_algorithm 2>>"$LOG"; then
\t\tlog "\u7b97\u6cd5\u5df2\u9009: lz4 (TEST-E \u539f\u5382 KO \u70ed\u66ff\u6362)"
\telse
\t\tlog "WARN: \u7b97\u6cd5\u5199\u5165\u5931\u8d25\uff0c\u7ee7\u7eed\u89c2\u5bdf"
\tfi
fi
"""


def main() -> int:
    if not os.path.isfile(KO_SRC):
        raise SystemExit("missing vendor KO: %s" % KO_SRC)
    tpl_src = os.path.join(PUB, "模块模板", "小米")
    if os.path.isdir(WORK):
        shutil.rmtree(WORK)
    shutil.copytree(tpl_src, WORK)

    script = os.path.join(WORK, "post-fs-data.sh")
    body = open(script, encoding="utf-8").read()
    if body.count(OLD) != 1:
        raise SystemExit("algorithm block count=%d" % body.count(OLD))
    body = body.replace(OLD, NEW)
    with open(script, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(body)

    print("post-fs-data.sh: selects stock lz4, no lz4kds gate")
    for n, line in enumerate(body.splitlines(), 1):
        if "TEST-E" in line or "echo lz4 " in line:
            print("  %4d: %s" % (n, line.strip()))

    # vendor KO straight into the template so build_zip picks it up as zram.ko
    return subprocess.call([PY, os.path.join(HERE, "build_zip.py"),
                            "--ko", KO_SRC,
                            "--template", WORK,
                            "--variant", "teste-vendorko"])


if __name__ == "__main__":
    sys.exit(main())

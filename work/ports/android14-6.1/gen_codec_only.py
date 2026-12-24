#!/usr/bin/env python3
"""Generate experiment D: codec present, zero zram_drv hooks.

D tree difference vs 0001:
  - drivers/block/zram/zram_drv.c  : reverted to pristine 6.1 (no hooks at all)
  - drivers/block/zram/zram_drv.h  : reverted to pristine 6.1 (no sddc fields)
  - drivers/block/zram/Makefile    : only codec + lz4kd objects, no zram_sddc.o
  - sddc/zram_sddc.c / .h          : absent
  - everything else                : identical to the 0001 tree

So the only new code that can run is: zcomp.c backend dispatch, the codec,
and the lz4kd encoder/decoder. Nothing in the zram driver is touched.
"""
import difflib
import os
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
BASE = os.path.join(HERE, "base")
NEW = os.path.join(HERE, "new")
D = os.path.join(HERE, "new-d")
OUT = os.path.join(HERE, "out", "0001z-zram-lz4kds-codec-only.patch")

TAKE = [
    "arch/arm64/configs/gki_defconfig",
    "drivers/block/zram/Kconfig",
    "drivers/block/zram/zcomp.c",
    "drivers/block/zram/zcomp.h",
    "drivers/block/zram/sddc/zram_sddc_codec.c",
    "drivers/block/zram/sddc/zram_sddc_codec.h",
    "drivers/block/zram/sddc/lz4kd/lz4kd.h",
    "drivers/block/zram/sddc/lz4kd/lz4kd_decode.c",
    "drivers/block/zram/sddc/lz4kd/lz4kd_encode.c",
    "drivers/block/zram/sddc/lz4kd/lz4kd_encode_delta.c",
    "drivers/block/zram/sddc/lz4kd/lz4kd_encode_private.h",
    "drivers/block/zram/sddc/lz4kd/lz4kd_neon.c",
    "drivers/block/zram/sddc/lz4kd/lz4kd_neon.h",
    "drivers/block/zram/sddc/lz4kd/lz4kd_private.h",
]

MAKEFILE = """# SPDX-License-Identifier: GPL-2.0-only
zram-y	:=	zcomp.o zram_drv.o

# Experiment D: codec only.  zram_sddc.o is deliberately absent so that no
# SDDC hook is linked in and zram_drv.c stays byte-identical to 6.1.
zram-$(CONFIG_ZRAM_SDDC) += \\
\tsddc/zram_sddc_codec.o \\
\tsddc/lz4kd/lz4kd_encode.o \\
\tsddc/lz4kd/lz4kd_encode_delta.o \\
\tsddc/lz4kd/lz4kd_decode.o

obj-$(CONFIG_ZRAM)	+=	zram.o
"""

ORDER = [
    "arch/arm64/configs/gki_defconfig",
    "drivers/block/zram/Kconfig",
    "drivers/block/zram/Makefile",
    "drivers/block/zram/zcomp.c",
    "drivers/block/zram/zcomp.h",
    "drivers/block/zram/sddc/zram_sddc_codec.c",
    "drivers/block/zram/sddc/zram_sddc_codec.h",
    "drivers/block/zram/sddc/lz4kd/lz4kd.h",
    "drivers/block/zram/sddc/lz4kd/lz4kd_decode.c",
    "drivers/block/zram/sddc/lz4kd/lz4kd_encode.c",
    "drivers/block/zram/sddc/lz4kd/lz4kd_encode_delta.c",
    "drivers/block/zram/sddc/lz4kd/lz4kd_encode_private.h",
    "drivers/block/zram/sddc/lz4kd/lz4kd_neon.c",
    "drivers/block/zram/sddc/lz4kd/lz4kd_neon.h",
    "drivers/block/zram/sddc/lz4kd/lz4kd_private.h",
]


def read_text(path):
    data = open(path, "rb").read()
    if data.startswith(b"\xef\xbb\xbf"):
        raise SystemExit("BOM in %s" % path)
    if b"\r" in data:
        raise SystemExit("CR in %s" % path)
    return data.decode("utf-8")


def main() -> int:
    if os.path.isdir(D):
        shutil.rmtree(D)

    for rel in TAKE:
        src = os.path.join(NEW, rel.replace("/", os.sep))
        if not os.path.isfile(src):
            raise SystemExit("missing in 0001 tree: %s" % rel)
        dst = os.path.join(D, rel.replace("/", os.sep))
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        shutil.copyfile(src, dst)

    mk = os.path.join(D, "drivers/block/zram/Makefile")
    with open(mk, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(MAKEFILE)

    blocks = []
    for rel in ORDER:
        npath = os.path.join(D, rel.replace("/", os.sep))
        bpath = os.path.join(BASE, rel.replace("/", os.sep))
        new_text = read_text(npath)
        if os.path.isfile(bpath):
            body = list(difflib.unified_diff(read_text(bpath).splitlines(),
                                             new_text.splitlines(),
                                             fromfile="a/" + rel,
                                             tofile="b/" + rel,
                                             n=3, lineterm=""))
            if body:
                blocks.append("diff --git a/%s b/%s" % (rel, rel))
                blocks += body
        else:
            lines = new_text.splitlines()
            blocks.append("diff --git a/%s b/%s" % (rel, rel))
            blocks.append("new file mode 100644")
            blocks.append("--- /dev/null")
            blocks.append("+++ b/%s" % rel)
            blocks.append("@@ -0,0 +1,%d @@" % len(lines))
            blocks += ["+" + ln for ln in lines]

    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w", encoding="utf-8", newline="\n") as fh:
        fh.write("\n".join(blocks) + "\n")

    print("patch: %s (%d bytes)" % (OUT, os.path.getsize(OUT)))
    print("files: %d" % len(ORDER))
    print("zram_drv.c present in D tree:",
          os.path.isfile(os.path.join(D, "drivers/block/zram/zram_drv.c")))
    print("zram_sddc.c present in D tree:",
          os.path.isfile(os.path.join(D, "drivers/block/zram/sddc/zram_sddc.c")))
    return 0


if __name__ == "__main__":
    sys.exit(main())

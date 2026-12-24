#!/usr/bin/env python3
"""Generate the android14-6.1 LZ4KDS patch from base/ -> new/.

Produces a `git apply`-compatible unified diff (no index lines needed) with
a/ and b/ prefixes relative to the kernel tree root.
"""
import difflib
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
BASE = os.path.join(HERE, "base")
NEW = os.path.join(HERE, "new")
OUT = os.path.join(HERE, "out", "0001-zram-lz4kds-6.1.patch")

ORDER = [
    "arch/arm64/configs/gki_defconfig",
    "drivers/block/zram/Kconfig",
    "drivers/block/zram/Makefile",
    "drivers/block/zram/zcomp.c",
    "drivers/block/zram/zcomp.h",
    "drivers/block/zram/zram_drv.c",
    "drivers/block/zram/zram_drv.h",
    "drivers/block/zram/sddc/zram_sddc.c",
    "drivers/block/zram/sddc/zram_sddc.h",
    "drivers/block/zram/sddc/zram_sddc_codec.c",
    "drivers/block/zram/sddc/zram_sddc_codec.h",
    "drivers/block/zram/sddc/zram_sddc_codec_test.c",
    "drivers/block/zram/sddc/lz4kd/lz4kd.h",
    "drivers/block/zram/sddc/lz4kd/lz4kd_decode.c",
    "drivers/block/zram/sddc/lz4kd/lz4kd_encode.c",
    "drivers/block/zram/sddc/lz4kd/lz4kd_encode_delta.c",
    "drivers/block/zram/sddc/lz4kd/lz4kd_encode_private.h",
    "drivers/block/zram/sddc/lz4kd/lz4kd_neon.c",
    "drivers/block/zram/sddc/lz4kd/lz4kd_neon.h",
    "drivers/block/zram/sddc/lz4kd/lz4kd_private.h",
]


def read(path):
    data = open(path, "rb").read()
    if data.startswith(b"\xef\xbb\xbf"):
        raise SystemExit(f"BOM in {path}")
    if b"\r" in data:
        raise SystemExit(f"CR in {path}")
    if data and not data.endswith(b"\n"):
        raise SystemExit(f"missing trailing newline: {path}")
    return data.decode("utf-8")


def new_file_block(rel, text):
    lines = text.splitlines()
    out = [
        f"diff --git a/{rel} b/{rel}",
        "new file mode 100644",
        "--- /dev/null",
        f"+++ b/{rel}",
        f"@@ -0,0 +1,{len(lines)} @@",
    ]
    out += ["+" + ln for ln in lines]
    return out


def modified_block(rel, old, new):
    body = list(
        difflib.unified_diff(
            old.splitlines(),
            new.splitlines(),
            fromfile=f"a/{rel}",
            tofile=f"b/{rel}",
            n=3,
            lineterm="",
        )
    )
    if not body:
        return []
    return [f"diff --git a/{rel} b/{rel}"] + body


def main() -> int:
    blocks = []
    touched = []
    for rel in ORDER:
        npath = os.path.join(NEW, rel.replace("/", os.sep))
        if not os.path.isfile(npath):
            print(f"MISSING new/: {rel}")
            return 1
        bpath = os.path.join(BASE, rel.replace("/", os.sep))
        new_text = read(npath)
        if os.path.isfile(bpath):
            old_text = read(bpath)
            blk = modified_block(rel, old_text, new_text)
            if blk:
                touched.append(rel)
                blocks += blk
        else:
            touched.append(rel + " (new)")
            blocks += new_file_block(rel, new_text)

    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w", encoding="utf-8", newline="\n") as fh:
        fh.write("\n".join(blocks) + "\n")

    print(f"patch: {OUT}")
    print(f"files: {len(touched)}")
    for t in touched:
        print("  " + t)
    print(f"bytes: {os.path.getsize(OUT)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())

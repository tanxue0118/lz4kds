#!/usr/bin/env python3
"""Build the 6.1 (android14-6.1) LZ4KDS port working tree.

base/  = pristine ACK android14-6.1 @ 4c7f06c5da94 (Merge 6.1.138 into android14-6.1-lts)
new/   = ported tree (6.1 base + SDDC integration)
"""
import os
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
BASE_SRC = os.path.join(ROOT, "work", "6.1-base")
NEW66 = os.path.join(ROOT, "work", "sddc-fix", "new")

BASE_FILES = [
    "Makefile",
    "arch/arm64/configs/gki_defconfig",
    "drivers/block/zram/Kconfig",
    "drivers/block/zram/Makefile",
    "drivers/block/zram/zcomp.c",
    "drivers/block/zram/zcomp.h",
    "drivers/block/zram/zram_drv.c",
    "drivers/block/zram/zram_drv.h",
]

# files taken verbatim from the 6.6 定版 tree (normalised to LF, no BOM)
TAKE_66 = [
    "drivers/block/zram/zcomp.c",
    "drivers/block/zram/zcomp.h",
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


def norm(data: bytes) -> bytes:
    if data.startswith(b"\xef\xbb\xbf"):
        data = data[3:]
    return data.replace(b"\r\n", b"\n").replace(b"\r", b"\n")


def put(path: str, data: bytes) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as fh:
        fh.write(data)


def main() -> int:
    base_dir = os.path.join(HERE, "base")
    new_dir = os.path.join(HERE, "new")
    for d in (base_dir, new_dir):
        if os.path.isdir(d):
            shutil.rmtree(d)

    for rel in BASE_FILES:
        src = os.path.join(BASE_SRC, rel)
        if not os.path.isfile(src):
            print(f"MISSING base: {rel}")
            return 1
        data = norm(open(src, "rb").read())
        put(os.path.join(base_dir, rel), data)
        put(os.path.join(new_dir, rel), data)
        print(f"base   {rel:52s} {len(data):8d} B")

    for rel in TAKE_66:
        src = os.path.join(NEW66, rel)
        if not os.path.isfile(src):
            print(f"MISSING 6.6: {rel}")
            return 1
        data = norm(open(src, "rb").read())
        put(os.path.join(new_dir, rel), data)
        print(f"take66 {rel:52s} {len(data):8d} B")
    return 0


if __name__ == "__main__":
    sys.exit(main())

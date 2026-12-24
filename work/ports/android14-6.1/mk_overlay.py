#!/usr/bin/env python3
"""Build the overlay package: no rmmod/insmod, the KO is shipped as a file that
Magisk/KSU overlays onto system_dlkm before init modprobes it.

Layout:
  module.prop customize.sh post-fs-data.sh service.sh uninstall.sh
  zram.ko                      <- for customize.sh + sha256 bookkeeping
  system_dlkm/lib/modules/<ver>/kernel/drivers/block/zram/zram.ko
  system_dlkm/lib/modules/<ver2>/kernel/drivers/block/zram/zram.ko
"""
import hashlib
import os
import sys
import zipfile
from datetime import date

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
PUB = os.path.join(ROOT, "_publish")
TPL = os.path.join(HERE, "overlay-template")
KO = os.path.join(ROOT, "dist", "zram", "zram-6.1-android14-11-nosddc.ko")

VERSIONS = [
    "6.1.138-android14-11-g965475777129-mi",
    "6.1.138-android14-11-g0c3d559bcd85-ab14529422",
]
REL = "kernel/drivers/block/zram/zram.ko"
SCRIPTS = ["module.prop", "customize.sh", "post-fs-data.sh",
           "service.sh", "uninstall.sh"]


def sha256(b):
    return hashlib.sha256(b).hexdigest()


def main() -> int:
    if not os.path.isfile(KO):
        raise SystemExit("missing KO: %s" % KO)
    ko = open(KO, "rb").read()
    digest = sha256(ko)

    prop = open(os.path.join(TPL, "module.prop"), encoding="utf-8").read()
    lines = []
    for line in prop.splitlines():
        if line.startswith("version="):
            line = "1.0-android14-11-ack6.1-overlay"
        elif line.startswith("versionCode="):
            line = "versionCode=5"
        elif line.startswith("description="):
            line = ("description=LZ4KD+SDDC | overlay(不改模块) | android14-11 / ACK 6.1.138"
                    " | 由 Magisk/KSU 在 early boot 覆盖 system_dlkm 的 zram.ko")
        lines.append(line)
    prop = "\n".join(lines) + "\n"

    payload = {}
    for name in SCRIPTS:
        if name == "module.prop":
            payload[name] = prop.encode("utf-8")
        else:
            payload[name] = open(os.path.join(TPL, name), "rb").read()
    payload["zram.ko"] = ko
    payload["zram.ko.sha256"] = ("%s  zram.ko\n" % digest).encode()
    for v in VERSIONS:
        payload["system_dlkm/lib/modules/%s/%s" % (v, REL)] = ko

    info = [
        "mode=overlay (no rmmod/insmod)",
        "target_kmi=android14-11",
        "ack_commit=4c7f06c5da944a3a34fb4a73c3d3b0b638ffe5a8",
        "zram_ko_sha256=%s" % digest,
        "zram_ko_size=%d" % len(ko),
        "overlay_paths=%s" % ",".join(VERSIONS),
    ]
    payload["BUILD-INFO.txt"] = ("\n".join(info) + "\n").encode()

    note = """LZ4KDS overlay package
=======================
This build does NOT replace zram.ko at runtime.  It ships the module as
system_dlkm/lib/modules/<version>/kernel/drivers/block/zram/zram.ko so that the
Magisk/KSU overlay mounts it before init runs modprobe.  The vendor swap
service therefore never sees a module swap.

If the overlay does not take effect the phone simply keeps using the stock
driver, which is the safe outcome.  Check /data/adb/modules/lz4kds_sidecar/load.log.
"""
    payload["NOTICE.txt"] = note.encode()

    out_dir = os.path.join(PUB, "dist")
    os.makedirs(out_dir, exist_ok=True)
    out = os.path.join(out_dir, "lz4kds侧载-xiaomi-overlay-%s-%s.zip"
                       % (date.today().strftime("%Y%m%d"), digest[:8]))

    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as zf:
        for name, data in payload.items():
            zi = zipfile.ZipInfo(name, date_time=(2026, 1, 1, 0, 0, 0))
            zi.external_attr = (0o755 if name.endswith(".sh") else 0o644) << 16
            zi.compress_type = zipfile.ZIP_DEFLATED
            zf.writestr(zi, data)

    print("zip: %s" % out)
    print("size: %d B  sha256 %s" % (os.path.getsize(out),
                                     sha256(open(out, "rb").read())))
    with zipfile.ZipFile(out) as zf:
        for n in zf.namelist():
            print("  %8d  %s" % (zf.getinfo(n).file_size, n))
    return 0


if __name__ == "__main__":
    sys.exit(main())

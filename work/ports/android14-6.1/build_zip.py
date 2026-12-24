#!/usr/bin/env python3
"""Pack the android14-6.1 LZ4KDS magazine module zip.

Layout (KernelSU / Magisk):
  module.prop customize.sh post-fs-data.sh service.sh uninstall.sh
  zram.ko zram.ko.sha256 BUILD-INFO.txt
  source/<patches> NOTICE.txt        (GPL-2.0 source hand-off)

--no-customize drops customize.sh: KernelSU refuses to install a module that
ships a custom installer while a metamodule is present but disabled.
"""
import argparse
import hashlib
import os
import sys
import zipfile
from datetime import date

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
PUB = os.path.join(ROOT, "_publish")
TPL = os.path.join(PUB, "模块模板", "小米")
PATCHES = os.path.join(PUB, "patches", "ack", "common-android14-6.1")

SCRIPT_FILES = ["module.prop", "customize.sh", "post-fs-data.sh",
                "service.sh", "uninstall.sh"]

NOTICE = """LZ4KDS sidecar module (android14-11 / ACK 6.1.138)
=====================================================

This package ships GPL-2.0 code as a prebuilt zram.ko plus its source patches
under source/.  Rebuild it with .github/workflows/build-6.1.yml on branch
android14-6.1 (patches/ack/common-android14-6.1/).

Variants
  (no suffix)      full lz4kds: LZ4KD single page + SDDC similarity/delta
  -nosddc          bisect: LZ4KD single page only, SDDC disabled (zram.sddc=0)
  -testb-lz4       experiment B: same driver, but the module selects stock lz4
                   instead of lz4kds, so the LZ4KD codec never runs
  -testc-stockack  experiment C: stock ACK 6.1 zram.ko (no LZ4KDS at all),
                   module selects stock lz4

Upstream attribution
  - LZ4KD / LZ4K codec: HiSilicon (Huawei), per source headers
  - SDDC similarity/delta engine: Crystal HybridSwap (GPL-2.0-or-later)
  - zram driver skeleton: upstream Linux / Google ACK (Dual BSD/GPL)
  - zram integration + sddc layer: jkHXQ adapter layer, 一只做梦的猫 packaging
  - xiaomi route port (boot_id fuse, stock rollback, crash attribution): 2108282

Only for devices with an unlocked bootloader and KernelSU/Magisk.
"""


def sha256(path):
    return hashlib.sha256(open(path, "rb").read()).hexdigest()


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--ko", required=True)
    ap.add_argument("--out-dir", default=os.path.join(PUB, "dist"))
    ap.add_argument("--variant", default="",
                    help="variant tag, e.g. nosddc; appended to the version")
    ap.add_argument("--template", default=TPL,
                    help="template directory (defaults to 模块模板/小米)")
    ap.add_argument("--no-customize", action="store_true",
                    help="drop customize.sh (KernelSU metamodule guard rejects "
                         "modules that ship a custom installer)")
    args = ap.parse_args()

    tpl = os.path.abspath(args.template)
    files = [f for f in SCRIPT_FILES
             if not (args.no_customize and f == "customize.sh")]
    ko = os.path.abspath(args.ko)
    digest = sha256(ko)
    for name in files:
        if not os.path.isfile(os.path.join(tpl, name)):
            raise SystemExit("template file missing: %s" % name)

    prop = open(os.path.join(tpl, "module.prop"), encoding="utf-8").read()
    if args.variant:
        out = []
        for line in prop.splitlines():
            if line.startswith("version="):
                line = "%s-%s" % (line, args.variant)
            elif line.startswith("description="):
                line = "%s|%s" % (line, args.variant)
            out.append(line)
        prop = "\n".join(out) + "\n"

    patches = sorted(p for p in os.listdir(PATCHES) if p.endswith(".patch"))
    os.makedirs(args.out_dir, exist_ok=True)
    tag = "%s-%s" % (date.today().strftime("%Y%m%d"), digest[:8])
    out_zip = os.path.join(args.out_dir, "lz4kds侧载-xiaomi-%s.zip" % tag)

    version = "1.0-android14-11-ack6.1"
    if args.variant:
        version = "%s-%s" % (version, args.variant)

    info = [
        "target_kmi=android14-11",
        "kernel=6.1.138-android14-11",
        "ack_branch=common-android14-6.1",
        "ack_commit=4c7f06c5da944a3a34fb4a73c3d3b0b638ffe5a8",
        "zram_ko_sha256=%s" % digest,
        "zram_ko_size=%d" % os.path.getsize(ko),
        "module_version=%s" % version,
        "variant=%s" % (args.variant or "full"),
        "customize_sh=%s" % ("absent" if args.no_customize else "present"),
    ]
    for p in patches:
        info.append("patch_sha256[%s]=%s" % (p, sha256(os.path.join(PATCHES, p))))

    payload = {}
    for name in files:
        if name == "module.prop":
            payload[name] = prop.encode("utf-8")
        else:
            payload[name] = open(os.path.join(tpl, name), "rb").read()

    with zipfile.ZipFile(out_zip, "w", zipfile.ZIP_DEFLATED) as zf:
        for name in files:
            zi = zipfile.ZipInfo(name, date_time=(2026, 1, 1, 0, 0, 0))
            zi.external_attr = (0o755 if name.endswith(".sh") else 0o644) << 16
            zi.compress_type = zipfile.ZIP_DEFLATED
            zf.writestr(zi, payload[name])

        zi = zipfile.ZipInfo("zram.ko", date_time=(2026, 1, 1, 0, 0, 0))
        zi.external_attr = 0o644 << 16
        zi.compress_type = zipfile.ZIP_DEFLATED
        zf.writestr(zi, open(ko, "rb").read())

        zf.writestr("zram.ko.sha256", "%s  zram.ko\n" % digest)
        zf.writestr("BUILD-INFO.txt", "\n".join(info) + "\n")
        zf.writestr("NOTICE.txt", NOTICE)
        for p in patches:
            zf.writestr("source/%s" % p,
                        open(os.path.join(PATCHES, p), "rb").read())

    print("zip: %s" % out_zip)
    print("size: %d B" % os.path.getsize(out_zip))
    with zipfile.ZipFile(out_zip) as zf:
        for n in zf.namelist():
            print("  %9d  %s" % (zf.getinfo(n).file_size, n))
    print("--- module.prop ---")
    print(prop.rstrip())
    return 0


if __name__ == "__main__":
    sys.exit(main())

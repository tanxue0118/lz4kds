#!/usr/bin/env python3
"""Install a freshly built zram.ko as the android14-6.1 deliverable.

- dist/zram/zram-6.1-android14-11.ko (+ .sha256) in both the workspace and _publish
- 模块模板/小米/{zram.ko,zram-6.1-android14-11.ko} + .sha256, old 6.6 copies dropped
- module.prop version/description pointed at android14-11 / ACK 6.1
"""
import argparse
import hashlib
import os
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
PUB = os.path.join(ROOT, "_publish")
KO_NAME = "zram-6.1-android14-11.ko"

MODULE_PROP = """id=lz4kds_sidecar
name=LZ4KDS侧载
version=1.0-android14-11-ack6.1
versionCode=4
author=一只做梦的猫
description=LZ4KD+SDDC 侧载｜标准 zram.ko 热替换｜android14-11 / ACK 6.1.138｜arm64 4K 页｜失败自动回滚原厂
"""


def sha256(path):
    return hashlib.sha256(open(path, "rb").read()).hexdigest()


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--ko", required=True, help="zram.ko built by CI")
    args = ap.parse_args()
    ko = os.path.abspath(args.ko)
    if not os.path.isfile(ko) or os.path.getsize(ko) == 0:
        raise SystemExit(f"bad KO: {ko}")

    digest = sha256(ko)
    print(f"KO {os.path.basename(ko)} {os.path.getsize(ko)} B sha256={digest}")

    for tree in (ROOT, PUB):
        dist = os.path.join(tree, "dist", "zram")
        os.makedirs(dist, exist_ok=True)
        dst = os.path.join(dist, KO_NAME)
        shutil.copyfile(ko, dst)
        with open(dst + ".sha256", "w", newline="\n") as fh:
            fh.write(f"{digest}  {KO_NAME}\n")
        print(f"  -> {dst}")

    tpl = os.path.join(PUB, "模块模板", "小米")
    for stale in ("zram-6.6-android15-8.ko", "zram-6.6-android15-8.ko.sha256"):
        p = os.path.join(tpl, stale)
        if os.path.exists(p):
            os.remove(p)
            print(f"  removed stale {stale}")

    for name in ("zram.ko", KO_NAME):
        shutil.copyfile(ko, os.path.join(tpl, name))
        with open(os.path.join(tpl, name + ".sha256"), "w", newline="\n") as fh:
            fh.write(f"{digest}  {name}\n")
        print(f"  template -> {name}")

    with open(os.path.join(tpl, "module.prop"), "w", encoding="utf-8",
              newline="\n") as fh:
        fh.write(MODULE_PROP)
    print("  module.prop -> 1.0-android14-11-ack6.1")
    return 0


if __name__ == "__main__":
    sys.exit(main())

#!/usr/bin/env python3
"""用已编译 zram.ko 打小米模块包；原厂 stock 回滚件可选。

默认不改写模块模板，只创建 dist/lz4kds侧载-xiaomi-*.zip。

最简用法（方案 A：无 stock；失败后重启由系统恢复原厂）：
  python tools/pack_xiaomi_module.py

想要带 stock 的即时回滚时：
  python tools/pack_xiaomi_module.py \
    --stock-archive C:\\path\\lz4kds_stock_xiaomi.tgz

也可以显式指定编译产物：
  python tools/pack_xiaomi_module.py --zram dist\\zram\\zram-6.6-android15-8.ko

只有提供 --stock-archive 时，才从取证包读取 stock KO / device / uname / page size，
生成 stock/ 与可选的 .target_device / .target_kernel，并进行 KMI 交叉校验。
不提供时不要求设备取证包，不生成 stock/ 或目标指纹门禁。
"""
from __future__ import annotations

import argparse
import hashlib
import io
import os
import re
import shutil
import sys
import tarfile
import tempfile
import zipfile
from datetime import datetime
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
TEMPLATE = ROOT / "模块模板" / "小米"
DEFAULT_ZRAM = TEMPLATE / "zram-6.6-android15-8.ko"
DIST = ROOT / "dist"

REQUIRED_TEMPLATE = (
    "module.prop",
    "customize.sh",
    "post-fs-data.sh",
    "service.sh",
    "uninstall.sh",
)


def sha256(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def read_clean(path: Path) -> str:
    # \r must be stripped too: the packaged .target_* files are compared
    # verbatim against `getprop` / `uname -r` output inside customize.sh and
    # post-fs-data.sh, and a stray \r makes "dada" != "dada".
    return path.read_text(encoding="utf-8", errors="replace").replace("\r", "").strip()


def write_lf(path: Path, text: str) -> None:
    """Write text with hard LF endings.

    Path.write_text() translates "\n" into os.linesep on Windows, so a module
    packed there ended up with ".target_device" == b"dada\\r\\n". Everything
    shipped to the phone must be LF-only: shell scripts, .target_* fingerprints
    and checksum files are all consumed by Android /system/bin/sh and toybox.
    """
    with open(path, "w", encoding="utf-8", newline="") as handle:
        handle.write(text.replace("\r\n", "\n"))


def kmi_of(release: str) -> str | None:
    """Extract Android GKI KMI token, e.g. android16-6 from uname/vermagic."""
    match = re.search(r"(?:^|[-_])(android\d+-\d+)(?:[-_.]|$)", release)
    return match.group(1) if match else None


def read_vermagic(path: Path) -> str | None:
    """Read the vermagic string directly from the ELF module without host modinfo."""
    data = path.read_bytes()
    match = re.search(rb"vermagic=([^\x00\s]+)", data)
    return match.group(1).decode("ascii", errors="replace") if match else None


def safe_extract_tgz(archive: Path, destination: Path) -> None:
    """安全解压本地取证包，拒绝路径穿越和链接成员。"""
    with tarfile.open(archive, "r:*" ) as tf:
        root = destination.resolve()
        for member in tf.getmembers():
            target = (destination / member.name).resolve()
            if os.path.commonpath((str(root), str(target))) != str(root):
                raise RuntimeError(f"取证包含越界路径: {member.name}")
            if member.issym() or member.islnk():
                raise RuntimeError(f"取证包包含链接成员，拒绝处理: {member.name}")
        tf.extractall(destination)


def find_member(root: Path, name: str) -> Path | None:
    direct = root / name
    if direct.is_file():
        return direct
    hits = [p for p in root.rglob(name) if p.is_file()]
    return hits[0] if hits else None


def copy_template(stage: Path) -> None:
    if not TEMPLATE.is_dir():
        raise RuntimeError(f"小米模板目录不存在: {TEMPLATE}")
    for name in REQUIRED_TEMPLATE:
        if not (TEMPLATE / name).is_file():
            raise RuntimeError(f"模板缺少必需文件: {TEMPLATE / name}")

    for src in TEMPLATE.iterdir():
        # module.zip 是旧产物，绝不嵌套进新包；所有版本化 KO/校验文件
        # 只作本地留档，包内只注入下方经 KMI 门禁选择的 zram.ko。
        if (src.name in {"module.zip", "stock"}
                or src.name == "zram.ko"
                or src.name.endswith(".ko")
                or src.name.endswith(".ko.sha256")
                or src.name.startswith("BUILD-INFO")):
            continue
        dst = stage / src.name
        if src.is_dir():
            shutil.copytree(src, dst)
        else:
            shutil.copy2(src, dst)


def write_target(stage: Path, stock_root: Path) -> None:
    device = find_member(stock_root, "device.txt")
    uname = find_member(stock_root, "uname.txt")
    if device:
        write_lf(stage / ".target_device", read_clean(device) + "\n")
    if uname:
        write_lf(stage / ".target_kernel", read_clean(uname) + "\n")


def build(args: argparse.Namespace) -> Path:
    zram = Path(args.zram).resolve() if args.zram else DEFAULT_ZRAM.resolve()
    archive = Path(args.stock_archive).resolve() if args.stock_archive else None
    if not zram.is_file():
        raise RuntimeError(f"编译产物不存在: {zram}")
    if archive is not None and not archive.is_file():
        raise RuntimeError(f"原厂取证包不存在: {archive}")

    zram_hash = sha256(zram)
    with tempfile.TemporaryDirectory(prefix="lz4kds-xiaomi-") as td:
        work = Path(td)
        stock_root = work / "stock-extracted"
        stage = work / "module"
        stock_root.mkdir()
        stage.mkdir()

        stock_zram = None
        stock_zsmalloc = None
        device_uname = ""
        device_kmi = ""
        page_size = ""

        if archive is not None:
            safe_extract_tgz(archive, stock_root)
            stock_zram = find_member(stock_root, "zram.ko")
            if stock_zram is None:
                raise RuntimeError("取证包里没有原厂 zram.ko，无法生成可靠回滚包")
            if stock_zram.stat().st_size == 0:
                raise RuntimeError("取证包中的原厂 zram.ko 是空文件")
            stock_zsmalloc = find_member(stock_root, "zsmalloc.ko")

            # The package is pinned to the KMI the phone itself reports. Do not let
            # a valid but wrong-KMI module turn into another
            # `insmod: invalid module format` on the device.
            device_uname_file = find_member(stock_root, "uname.txt")
            device_page_file = find_member(stock_root, "page_size.txt")
            if device_uname_file is None or device_page_file is None:
                raise RuntimeError("取证包缺少 uname.txt 或 page_size.txt；请用新版 extract_stock_zram.sh 重新提取")
            device_uname = read_clean(device_uname_file)
            device_kmi = kmi_of(device_uname)
            # --expect-kmi lets the same tool serve every GKI generation
            # (android15-8 / android16-6 ...). Without it the historical
            # android16-6 default is kept so old callers behave identically.
            expect_kmi = args.expect_kmi or "android16-6"
            if device_kmi != expect_kmi:
                raise RuntimeError(
                    f"手机内核 KMI={device_kmi or '无法识别'}，本包要求 {expect_kmi}；"
                    f"设备 uname={device_uname}（如确需为该 KMI 打包，传 --expect-kmi）")
            page_size = read_clean(device_page_file)
            if page_size != "4096":
                raise RuntimeError(f"手机 PAGE_SIZE={page_size}，本包要求 4096")
            vermagic = read_vermagic(zram)
            compiled_kmi = kmi_of(vermagic or "")
            if compiled_kmi != device_kmi:
                raise RuntimeError(f"编译 KO KMI={compiled_kmi or '无法从 vermagic 识别'} 与设备 KMI={device_kmi} 不一致；vermagic={vermagic}")
        else:
            # 方案 A：不提供取证包也能出包，此时不做设备/KMI 交叉校验，
            # 也不放 stock/ 回滚件；失败恢复依赖 rmmod + 重启。
            vermagic = read_vermagic(zram)
            compiled_kmi = kmi_of(vermagic or "")
            print("[warn] 未提供 --stock-archive：不生成 stock/ 回滚件，"
                  "不做设备/KMI 交叉校验", flush=True)

        copy_template(stage)
        (stage / "zram.ko").write_bytes(zram.read_bytes())
        write_lf(stage / "zram.ko.sha256", f"{zram_hash}  zram.ko\n")
        if stock_zram is not None:
            (stage / "stock").mkdir()
            shutil.copy2(stock_zram, stage / "stock" / "zram.ko")
            if stock_zsmalloc:
                shutil.copy2(stock_zsmalloc, stage / "stock" / "zsmalloc.ko")
            write_target(stage, stock_root)

        # 记录构建来源，方便以后核对包内 zram.ko。
        metadata = [
            "# generated by tools/pack_xiaomi_module.py",
            f"generated_at={datetime.now().isoformat(timespec='seconds')}",
            f"compiled_zram_sha256={zram_hash}",
            f"compiled_zram_vermagic={vermagic}",
            f"compiled_zram_kmi={compiled_kmi}",
            f"device_uname={device_uname or '(未提供取证包)'}",
            f"device_kmi={device_kmi or '(未提供取证包)'}",
            f"device_page_size={page_size or '(未提供取证包)'}",
            f"stock_zram_sha256={sha256(stage / 'stock' / 'zram.ko') if stock_zram else '(无 stock 回滚件)'}",
            f"compiled_zram_source={zram}",
            f"stock_archive={archive or '(未提供)'}",
        ]
        write_lf(stage / "BUILD-INFO.txt", "\n".join(metadata) + "\n")

        required_files = ["zram.ko", "zram.ko.sha256"]
        if stock_zram is not None:
            required_files.append("stock/zram.ko")
        for required in required_files:
            if not (stage / required).is_file():
                raise RuntimeError(f"阶段目录缺少必需文件: {required}")

        # Hard gate: no CR may reach the phone in any text file. A single \r
        # in .target_device already made customize.sh fail with
        # "设备不匹配: 本包仅用于 'dada'，当前 'dada'".
        for text_file in (".target_device", ".target_kernel", "zram.ko.sha256",
                          "BUILD-INFO.txt", "module.prop", "customize.sh",
                          "post-fs-data.sh", "service.sh", "uninstall.sh"):
            candidate = stage / text_file
            if not candidate.is_file():
                continue
            blob = candidate.read_bytes()
            if b"\r" in blob:
                raise RuntimeError(
                    f"打包中止: {text_file} 含 CR 字节（行尾必须 LF）；"
                    f"首个 CR 在偏移 {blob.index(bytes([13]))}，内容={blob[:64]!r}")
            # .target_* must hold exactly one bare token, nothing else.
            if text_file in (".target_device", ".target_kernel"):
                token = blob.decode("utf-8", "replace")
                if not token.strip() or token != token.strip() + "\n" or "\n" in token.strip():
                    raise RuntimeError(
                        f"打包中止: {text_file} 必须是单行纯值，实际={blob!r}")

        DIST.mkdir(exist_ok=True)
        stamp = datetime.now().strftime("%Y%m%d")
        output = DIST / f"lz4kds侧载-xiaomi-{stamp}-{zram_hash[:8]}.zip"
        if output.exists():
            output.unlink()
        with zipfile.ZipFile(output, "w", zipfile.ZIP_DEFLATED) as zf:
            for p in sorted(stage.rglob("*")):
                if p.is_file():
                    zf.write(p, p.relative_to(stage).as_posix())

    return output


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--zram", help="已编译 zram.ko；默认使用本仓库下载的 ACK 6.12 产物")
    parser.add_argument("--stock-archive", required=False, default=None,
                        help="可选：手机 extract_stock_zram.sh 输出的 .tgz。"
                             "提供则生成 stock/ 回滚件并做设备/KMI 交叉校验；"
                             "不提供则出通用包（无回滚件，失败靠 rmmod + 重启恢复）")
    parser.add_argument("--expect-kmi",
                        help="要求的目标 KMI，如 android15-8 / android16-6；默认 android16-6")
    args = parser.parse_args()
    try:
        output = build(args)
    except Exception as exc:
        print(f"FAILED: {exc}", file=sys.stderr)
        return 1
    print(f"OK: {output}")
    print(f"SHA256: {sha256(output)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

#!/usr/bin/env python3
"""打包 zram-score 分发包。

设计原则：**三个文件放同一层，不建 bin/ 子目录**。

原因：不同解压工具对子目录的处理不一致 ——
  - 有的正常创建 bin/
  - 有的把压缩包内的文件全部拍平到同一层
  - 有的多套一层目录
放同一层就绕开了这个问题，score.sh 会自动在同层找 fio 与 mkcorpus。

同时手工构造 ZIP（不用 Windows Compress-Archive），因为后者会写反斜杠，
Android unzip 会把 "bin\\fio" 当成单个文件名。
"""
import os
import zipfile

BASE = r"D:\download\ProcessKill\lz4kds"
SRC = os.path.join(BASE, "dist", "zram-score")
OUT = os.path.join(BASE, "dist", "zram-score.zip")

# (压缩包内路径, 源文件, 权限)
FILES = [
    ("zram-score/score.sh",   "score.sh",      0o755),
    ("zram-score/fio",        "bin/fio",       0o755),
    ("zram-score/mkcorpus",   "bin/mkcorpus",  0o755),
]


def main():
    if os.path.exists(OUT):
        os.remove(OUT)

    missing = [s for _, s, _ in FILES if not os.path.exists(os.path.join(SRC, s))]
    if missing:
        raise SystemExit(f"缺少文件: {missing}")

    with zipfile.ZipFile(OUT, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as zf:
        # 只建一层目录条目
        zi = zipfile.ZipInfo("zram-score/")
        zi.external_attr = (0o40755 << 16) | 0x10
        zf.writestr(zi, "")

        for arc, src, mode in FILES:
            zi = zipfile.ZipInfo(arc)
            zi.external_attr = mode << 16
            zi.compress_type = zipfile.ZIP_DEFLATED
            with open(os.path.join(SRC, src), "rb") as fh:
                zf.writestr(zi, fh.read())

    print(f"打包完成: {OUT}  ({os.path.getsize(OUT)} B)")
    print("内容：")
    with zipfile.ZipFile(OUT) as zf:
        for i in zf.infolist():
            print(f"  {i.filename:<26} {i.file_size:>9} B  mode={oct(i.external_attr >> 16)}")


if __name__ == "__main__":
    main()

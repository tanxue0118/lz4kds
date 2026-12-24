#!/usr/bin/env bash
# 重新解包朋友的模块，专门查它的 KO 是怎么来的、走哪条路线
set -u
SRC="$HOME/Downloads/Telegram Desktop/lz4kds-v1.0.0 (1).zip"
OUT=/d/download/ProcessKill/lz4kds/_tmp_f2
[ -f "$SRC" ] || { echo "缺源文件"; exit 1; }
rm -rf "$OUT"; mkdir -p "$OUT"
cd "$OUT" || exit 1
unzip -o -q "$SRC"
echo "解包完成"
ls -1

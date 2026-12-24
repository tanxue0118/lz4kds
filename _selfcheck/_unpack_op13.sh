#!/usr/bin/env bash
# 解包 op13_zram_extend.zip 到临时目录（只读原 zip，不动原文件）
set -u
SRC=/d/download/ProcessKill/lz4kds/op13_zram_extend.zip
[ -f "$SRC" ] || { echo "缺 $SRC"; exit 1; }
OUT=/d/download/ProcessKill/lz4kds/archive/reference-packages/op13-zram-extend
rm -rf "$OUT"; mkdir -p "$OUT"
cd "$OUT" || exit 1
unzip -o -q "$SRC"
echo "=== 文件清单 ==="
find . -type f -printf '%10s  %p\n' | sort -k2
echo
echo "=== module.prop ==="
cat module.prop 2>/dev/null
echo
echo "=== initrc/early.rc ==="
cat initrc/early.rc 2>/dev/null || echo "(无)"
echo
echo "=== customize.sh ==="
cat customize.sh 2>/dev/null

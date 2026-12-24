#!/usr/bin/env bash
echo "=== strings 在哪 ==="
command -v strings || echo "PATH 里没有"
ls -la /d/mingw64/mingw64/bin/strings 2>/dev/null || echo "不是这个路径"
echo
echo "=== 直接用绝对路径试 ==="
S=/d/mingw64/mingw64/bin/strings
[ -x "$S" ] || S=$(command -v strings)
echo "用: $S"
"$S" /d/download/ProcessKill/lz4kds/archive/reference-packages/op13-zram-extend/oplus_bsp_hybridswap_zram.ko 2>/dev/null | grep -c 'lz4kds'
echo
echo "=== which 顺序 ==="
echo "$PATH" | tr ':' '\n'

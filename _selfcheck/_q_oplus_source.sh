#!/usr/bin/env bash
cd "$(dirname "$0")/.." || exit 1
echo "================= 1. source-oplus 编出来是什么 ================="
echo "--- Makefile 产物 ---"
grep -nE 'obj-|\.ko|KONAME' source-oplus/Makefile 2>/dev/null | head -20
echo
echo "--- Kconfig 里的模块名 ---"
grep -nE 'config |tristate |bool ' source-oplus/Kconfig 2>/dev/null | head -20

echo
echo "================= 2. source-oplus 是否含 hybridswap 全套 ================="
ls -1 source-oplus/hybridswap/ 2>/dev/null | sed 's/^/  /'
echo "  hybridswap.c 行数: $(wc -l < source-oplus/hybridswap/hybridswap.c 2>/dev/null)"

echo
echo "================= 3. 我们有没有一加设备的取证 ================="
ls -1 devices/ | sed 's/^/  /'
echo
echo "--- 各设备 build.conf 里的 arch 与内核树 ---"
for d in devices/*/; do
  [ -f "$d/build.conf" ] || continue
  echo "  [$(basename $d)]"
  grep -E '^type|^repo|^branch' "$d/build.conf" 2>/dev/null | sed 's/^/    /'
done

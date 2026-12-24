#!/usr/bin/env bash
cd "$(dirname "$0")/.." || exit 1

echo "================= source-oplus 依赖的私有符号 ================="
echo "--- zs_*_oplus（OPPO 私有导出）---"
grep -rhoE '\bzs_[a-z_]*_oplus\b' source-oplus/ 2>/dev/null | sort -u | head -20
echo "  共 $(grep -rhoE '\bzs_[a-z_]*_oplus\b' source-oplus/ 2>/dev/null | sort -u | wc -l) 个"

echo
echo "--- 其他 oplus 私有符号 ---"
grep -rhoE '\boplus_[a-z_]+\b' source-oplus/ 2>/dev/null | sort -u | head -20

echo
echo "================= 原厂 KO 实际导入了哪些符号 ================="
KO=repos/RMX5010-lz4kds-zram/module/preinit/oplus_bsp_hybridswap_zram.ko
if [ -f "$KO" ]; then
  echo "--- zs_* 相关（它要用的 zsmalloc 接口）---"
  (strings "$KO" 2>/dev/null || grep -aoE '[ -~]{4,}' "$KO") | grep -oE '^zs_[a-z_]+' | sort -u | sed 's/^/  /'
  echo
  echo "--- 关键：是 zs_*_oplus 还是标准 zs_*？ ---"
  ALL=$( (strings "$KO" 2>/dev/null || grep -aoE '[ -~]{4,}' "$KO") | grep -oE '^zs_[a-z_]+' | sort -u )
  echo "$ALL" | grep -q '_oplus$' && echo "  使用 zs_*_oplus（OPPO 私有命名空间）" || echo "  使用标准 zs_*"
fi

echo
echo "================= 对比：ACK 的 zram.ko 依赖什么 ================="
A=dist/zram-android15-6.6.ko
( strings "$A" 2>/dev/null || grep -aoE '[ -~]{4,}' "$A") | grep -m1 '^depends=' | sed 's/^/  /'
echo "  zs_ 符号："
( strings "$A" 2>/dev/null || grep -aoE '[ -~]{4,}' "$A") | grep -oE '^zs_[a-z_]+' | sort -u | sed 's/^/    /'
echo "  （空或只有标准 zs_* = 用的是内核自带 zsmalloc）"

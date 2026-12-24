#!/usr/bin/env bash
# 判定朋友模块的 KO 走哪条路线
set -u
cd /d/download/ProcessKill/lz4kds/_tmp_f2 || exit 1
KO=lkm/oplus_bsp_hybridswap_zram.ko

echo "================= 1. 文件名 ================="
echo "  $(basename "$KO")"
echo "  → 名字就是 OPPO 私有驱动，不是标准 zram.ko"
echo

echo "================= 2. vermagic ================="
( strings "$KO" 2>/dev/null || grep -aoE '[ -~]{4,}' "$KO") | grep -m1 '^vermagic=' | sed 's/^/  /'
echo

echo "================= 3. 它用哪套 zs_* 符号 ================="
echo "  导入的 zsmalloc 接口："
( strings "$KO" 2>/dev/null || grep -aoE '[ -~]{4,}' "$KO") | grep -oE '^zs_[a-z_]+' | sort -u | sed 's/^/    /'
echo
if ( strings "$KO" 2>/dev/null || grep -aoE '[ -~]{4,}' "$KO") | grep -qE '^zs_[a-z_]+_oplus$'; then
  echo "  ★ 用的是 zs_*_oplus（OPPO 私有命名空间）"
  echo "  → 结论：这必须用 **OPPO 厂商内核树** 编译，ACK 编不出来"
else
  echo "  用的是标准 zs_*"
fi
echo

echo "================= 4. hybridswap 节点（证明它是 OPPO 私有驱动）================"
N=$( (strings "$KO" 2>/dev/null || grep -aoE '[ -~]{4,}' "$KO") | grep -cE '^hybridswap_')
echo "  hybridswap_* 字符串: $N 个"
echo "  举例："
( strings "$KO" 2>/dev/null || grep -aoE '[ -~]{4,}' "$KO") | grep -E '^hybridswap_(enable|core_enable|quota|swapd|zram_increase)$' | sort -u | sed 's/^/    /'
echo

echo "================= 5. 它的加载方式 ================="
echo "  early.sh 里怎么讲的："
grep -nE 'insmod|lkmloader|zsmalloc' early.sh | sed 's/^/    /'
echo
echo "  → 它 insmod 的是 /vendor_dlkm/lib/modules/oplus_bsp_zsmalloc.ko"
echo "    （原厂 zsmalloc，提供 zs_*_oplus）"
echo "    然后加载自己的 hybridswap KO"
echo "    = 完全走 oplus 路线，和我们的「一加模板」同路线"

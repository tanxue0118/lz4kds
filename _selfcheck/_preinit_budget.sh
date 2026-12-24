#!/usr/bin/env bash
# 核算 preinit 目录预算（KernelSU runner/ksud 的 4 MiB 硬限制）
set -u
cd "$(dirname "$0")/.." || exit 1

LIMIT_TOTAL=$((4 * 1024 * 1024))   # preinit.rs: const LIMIT_TOTAL = 4 << 20
RESERVE=$((8 * 1024 * 1024))       # /metadata 要给 vold keys / OTA 留 8 MiB
BLOCK=4096

echo "KernelSU preinit 预算: LIMIT_TOTAL=$LIMIT_TOTAL B (4 MiB)"
echo "  另外 /metadata 必须留 RESERVE=$RESERVE B (8 MiB) 空闲"
echo

check () {
  local name="$1" hsw="$2" zsm="$3"
  local hs=$(stat -c %s "$hsw" 2>/dev/null || echo 0)
  local zs=$(stat -c %s "$zsm" 2>/dev/null || echo 0)
  local conf=400
  # 目录本身 + manifest 占 2 个块，这是 ksud 的 used 初始值
  local used=$((2 * BLOCK + hs + zs + conf))
  printf '%-34s hybridswap=%9s zsmalloc=%7s 合计=%9s B (= %.2f MiB)\n' \
    "$name" "$hs" "$zs" "$used" "$(awk -v b="$used" 'BEGIN{printf "%.2f", b/1048576}')"
  if [ "$used" -gt "$LIMIT_TOTAL" ]; then
    printf '   ✗ 超预算 %s B —— preinit 会标记 no_space，**静默不加载**\n' "$((used - LIMIT_TOTAL))"
  else
    printf '   ✓ 余量 %s B (%.2f MiB)\n' "$((LIMIT_TOTAL - used))" \
      "$(awk -v b="$((LIMIT_TOTAL - used))" 'BEGIN{printf "%.2f", b/1048576}')"
  fi
}

check "RMX5010（jkHXQ 参照件）" \
  "repos/RMX5010-lz4kds-zram/module/preinit/oplus_bsp_hybridswap_zram.ko" \
  "repos/RMX5010-lz4kds-zram/module/preinit/oplus_bsp_zsmalloc.ko"

check "一加13（op13_zram_extend）" \
  "archive/reference-packages/op13-zram-extend/oplus_bsp_hybridswap_zram.ko" \
  "repos/RMX5010-lz4kds-zram/module/preinit/oplus_bsp_zsmalloc.ko"

echo
echo "=== 反推：多大的 hybridswap KO 会撑爆预算 ==="
H=$((LIMIT_TOTAL - 2*BLOCK - 51144 - 400))
echo "  在 zsmalloc=51144 B 时，hybridswap KO 上限 = $H B ($(awk -v b=$H 'BEGIN{printf "%.2f", b/1048576}') MiB)"
echo "  一加13 那份是 3054688 B —— 再大 $(awk -v a=$H -v b=3054688 'BEGIN{printf "%.0f", a-b}') B 就会超"

#!/usr/bin/env bash
K=/d/download/ProcessKill/lz4kds/archive/reference-packages/op13-zram-extend/oplus_bsp_hybridswap_zram.ko
echo "=== 方案A: grep -aoE '[ -~]{4,}' ==="
grep -aoE '[ -~]{4,}' "$K" 2>/dev/null | wc -l
grep -aoE '[ -~]{4,}' "$K" 2>/dev/null | grep -c 'lz4kds'
echo
echo "=== 方案B: LC_ALL=C grep -aoE '[[:print:]]{4,}' ==="
LC_ALL=C grep -aoE '[[:print:]]{4,}' "$K" 2>/dev/null | wc -l
LC_ALL=C grep -aoE '[[:print:]]{4,}' "$K" 2>/dev/null | grep -c 'lz4kds'
echo
echo "=== 方案C: tr 提取可打印 ==="
tr -c '[:print:]' '\n' < "$K" 2>/dev/null | grep -c 'lz4kds'
echo
echo "=== 方案D: LC_ALL=C grep -a 直接找 ==="
LC_ALL=C grep -ac 'lz4kds' "$K"
echo
echo "=== 方案E: sed 提取（最稳） ==="
LC_ALL=C sed -n 's/[^[:print:]]\{1,\}/\n/gp' "$K" 2>/dev/null | grep -c 'lz4kds'

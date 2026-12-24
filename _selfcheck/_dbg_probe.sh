#!/usr/bin/env bash
set -uo pipefail
K=/d/download/ProcessKill/lz4kds/archive/reference-packages/op13-zram-extend/oplus_bsp_hybridswap_zram.ko

ko_strings() {
  if command -v strings >/dev/null 2>&1; then
    strings "$1" 2>/dev/null
  else
    grep -aoE '[ -~]{4,}' "$1" 2>/dev/null
  fi
}

KO_STR=$(ko_strings "$K")
echo "KO_STR 长度 = ${#KO_STR}"
echo "行数 = $(printf '%s' "$KO_STR" | wc -l)"
echo
echo "--- 测试1: printf 管道 grep -q ---"
if printf '%s' "$KO_STR" | grep -q 'lz4kds'; then echo "  HIT"; else echo "  MISS (exit=$?)"; fi
echo
echo "--- 测试2: 加 -a ---"
if printf '%s' "$KO_STR" | grep -aq 'lz4kds'; then echo "  HIT"; else echo "  MISS"; fi
echo
echo "--- 测试3: 直接对文件 grep -a ---"
if grep -aq 'lz4kds' "$K"; then echo "  HIT"; else echo "  MISS"; fi
echo
echo "--- 测试4: case 匹配 ---"
case "$KO_STR" in *lz4kds*) echo "  HIT";; *) echo "  MISS";; esac
echo
echo "--- 测试5: KO_STR 里搜第一个 lz4kds 位置 ---"
case "$KO_STR" in
  *lz4kds*) idx=${KO_STR%%lz4kds*}; echo "  偏移=${#idx}";;
esac

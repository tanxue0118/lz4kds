#!/usr/bin/env bash
# 对比一加 13（op13_zram_extend）与 realme GT7 Pro（jkHXQ）两份 oplus hybridswap KO 的参数体系
cd /d/download/ProcessKill/lz4kds || exit 1
OP13=archive/reference-packages/op13-zram-extend/oplus_bsp_hybridswap_zram.ko
GT7=repos/RMX5010-lz4kds-zram/module/preinit/oplus_bsp_hybridswap_zram.ko
for ko in "$OP13" "$GT7"; do
  echo "########## $ko"
  [ -f "$ko" ] || { echo "  缺文件"; continue; }
  printf '  size = %s\n' "$(stat -c %s "$ko")"
  echo "  --- vermagic ---"
  strings "$ko" | grep -m1 vermagic
  echo "  --- 模块参数（modinfo 或 strings） ---"
  for p in zram_algo zram_size_mb lz4kds_nodegrade selftest_codec selftest_io num_devices memory_opt writeback_size; do
    if grep -aq -- "$p" "$ko"; then echo "    FOUND   $p"; else echo "    MISSING $p"; fi
  done
  echo "  --- 是否有 lz4kds 后端 ---"
  grep -aq "lz4kds" "$ko" && echo "    有 lz4kds 字符串" || echo "    无 lz4kds（纯原厂，不含 SDDC 后端）"
  echo
done

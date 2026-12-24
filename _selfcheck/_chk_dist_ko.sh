#!/usr/bin/env bash
cd /d/download/ProcessKill/lz4kds || exit 1
KO=dist/zram-android15-6.6.ko
echo "=== dist KO 关键字符串（grep -a 全量） ==="
for p in hybridswap_enable sddc_stat zms_stat writeback_cold_stat "primary compressor locked" "comp_algorithm" "converted" "lz4kds" "Cannot change disksize"; do
  printf '%-32s ' "$p"
  c=$(grep -ac -- "$p" "$KO" 2>/dev/null)
  echo "hits=$c"
done
echo
echo "=== 是否编入 LOCK_DEF_COMP（-EPERM 锁死） ==="
if grep -aq "primary compressor locked" "$KO"; then echo "YES 已锁"; else echo "NO 未锁 -> 厂商脚本仍可覆盖 comp_algorithm"; fi
echo
echo "=== 是否含 num_devices / memory_opt 等模块参数 ==="
for p in num_devices memory_opt writeback_size zram_algo zram_size_mb; do
  printf '%-18s ' "$p"; grep -aq -- "$p" "$KO" && echo FOUND || echo MISSING
done
echo
echo "=== source-xiaomi 里是否有 nodegrade / LOCK_DEF_COMP 的使用 ==="
grep -rn "nodegrade\|LOCK_DEF_COMP\|lz4kds_nodegrade" source-xiaomi/ 2>/dev/null || echo "(无)"

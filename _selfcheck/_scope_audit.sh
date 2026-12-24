#!/usr/bin/env bash
cd "$(dirname "$0")/.." || exit 1
echo "=== 一加模板当前文件 ==="
ls -1 模块模板/一加/
echo
echo "=== 越界动作检查（写容量/swap/vm参数/回写）==="
HIT=0
for f in 模块模板/一加/*.sh; do
  out=$(grep -nE 'disksize|mkswap|swapon|swapoff|swappiness|page-cluster|stat_interval|min_ttl|backing_dev|recomp_algorithm|mem_limit|writeback|hybridswap_' "$f" 2>/dev/null)
  if [ -n "$out" ]; then
    echo "--- $f ---"
    echo "$out" | sed 's/^/    /'
    HIT=1
  fi
done
[ "$HIT" = 0 ] && echo "  (无越界动作)"

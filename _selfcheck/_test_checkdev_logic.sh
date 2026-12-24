#!/usr/bin/env bash
# 用真实 kallsyms 验证 check_dev.sh 的核心判据逻辑是否有效
cd "$(dirname "$0")/.." || exit 1
K=devices/xaga-5.10.66-android12/kallsyms.txt

echo "================= 用真实设备的 kallsyms 测判据 ================="
echo "设备: xaga (Redmi K50, 5.10.66-android12) —— 这是小米系，走标准 zram"
echo "kallsyms 行数: $(wc -l < $K)"
echo

echo "--- 标准 zs_* 是否导出 ---"
MISS=0
for s in zs_create_pool zs_destroy_pool zs_malloc zs_free zs_map_object zs_unmap_object zs_get_total_pages; do
  printf '  %-24s ' "$s"
  if grep -qE "[[:space:]]$s$" "$K" 2>/dev/null; then
    echo "有"
  else
    echo "✗ 缺"
    MISS=$((MISS+1))
  fi
done
echo "  缺失数: $MISS"
echo

echo "--- OPPO 私有 zs_*_oplus ---"
for s in zs_malloc_oplus zs_create_pool_oplus; do
  printf '  %-24s ' "$s"
  grep -qE "[[:space:]]$s$" "$K" 2>/dev/null && echo "有" || echo "无（小米没有，符合预期）"
done
echo

echo "--- 其他标准 zram 依赖 ---"
for s in zcomp_available_algorithm crypto_has_comp blk_alloc_disk register_blkdev; do
  printf '  %-30s ' "$s"
  grep -qE "[[:space:]]$s$" "$K" 2>/dev/null && echo "有" || echo "✗ 缺"
done
echo

echo "================= 判定逻辑结论 ================="
if [ "$MISS" = "0" ]; then
  echo "  ✓ 小米设备标准 zs_* 齐全 → 标准 zram.ko 可用（已验证路线）"
else
  echo "  ✗ 缺 $MISS 个 → 标准 zram.ko 不可用"
fi

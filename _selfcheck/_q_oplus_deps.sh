#!/usr/bin/env bash
cd "$(dirname "$0")/.." || exit 1

echo "================= source-oplus 引用的 oplus 私有头文件 ================="
grep -rhoE '#include <[^>]*oplus[^>]*>' source-oplus/ 2>/dev/null | sort -u | sed 's/^/  /'
grep -rhoE '#include "[^"]*oplus[^"]*"' source-oplus/ 2>/dev/null | sort -u | sed 's/^/  /'

echo
echo "================= source-oplus 用到的 oplus 内存框架 API ================="
for sym in oplus_mm_common_hook oplus_read_mm_config oplus_test_mm_feature_disable oplus_mm_kobj; do
  n=$(grep -rc "$sym" source-oplus/ 2>/dev/null | awk -F: '{s+=$2} END{print s+0}')
  printf '  %-34s 出现 %s 次\n' "$sym" "$n"
done

echo
echo "================= 这些符号 ACK 有没有 ================="
echo "  ACK 是 Google 的通用内核，不含 OPPO 的 vendor 扩展。"
echo "  逐个核对我们的 ACK 产物（dist/zram-android15-6.6.ko）里有没有："
A=dist/zram-android15-6.6.ko
for sym in oplus_mm_common_hook oplus_read_mm_config oplus_test_mm_feature_disable zs_malloc_oplus zs_create_pool_oplus; do
  printf '    %-34s ' "$sym"
  ( strings "$A" 2>/dev/null || grep -aoE '[ -~]{4,}' "$A") | grep -qx "$sym" && echo "有" || echo "无"
done

echo
echo "================= 结论性判据 ================="
echo "  source-oplus 需要："
echo "    1) 11 个 zs_*_oplus  —— 只有 OPPO 改过的 zsmalloc 才导出"
echo "    2) oplus_mm_* 框架   —— 只有 OPPO 内核树才有"
echo "    3) vendor/oplus/... 目录结构"
echo "  ACK 提供："
echo "    - 标准 zs_*（无 _oplus 后缀）"
echo "    - 无 oplus_mm_* 框架"
echo "    - drivers/block/zram 标准布局"

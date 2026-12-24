#!/usr/bin/env bash
cd "$(dirname "$0")/.." || exit 1
echo "=== 文档引用的脚本可复跑性 ==="
for f in _selfcheck/_sddc_mechanism.sh _selfcheck/_sddc_space.sh _selfcheck/_calc_sddc_gain.sh; do
  printf '  %-42s ' "$f"
  if [ -f "$f" ]; then
    if bash "$f" >/dev/null 2>&1; then echo "OK"; else echo "退出码非0"; fi
  else
    echo "缺！"
  fi
done
echo
echo "=== 文档里引用的源码行号是否还对得上 ==="
echo -n "  DESIGN.md 第 30-35 行（形态表）: "
sed -n '30,35p' source-xiaomi/sddc/DESIGN.md | grep -q 'ALIAS' && echo "对得上" || echo "行号漂移了"
echo -n "  DESIGN.md 第 96-108 行（wire 格式）: "
sed -n '96,108p' source-xiaomi/sddc/DESIGN.md | grep -q 'magic' && echo "对得上" || echo "行号漂移了"
echo -n "  zcomp.c 的 compress_delta: "
grep -q 'zcomp_compress_delta' source-oplus/zcomp.c && echo "存在" || echo "缺"
echo -n "  zram_drv.c 的 handle=0: "
grep -q 'zram_set_handle(zram, index, 0)' source-oplus/zram_drv.c && echo "存在" || echo "缺"

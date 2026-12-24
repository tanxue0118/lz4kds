#!/usr/bin/env bash
cd "$(dirname "$0")/.." || exit 1
echo "=== ALIAS / SDDC_REF / SDDC_DELTA 在 zram_drv.c 里的使用 ==="
grep -nE 'CRYSTAL_SDDC_|sddc_read|sddc_write|is_alias|handle.*0' source-oplus/zram_drv.c | head -20 | sed 's/^/  /'
echo
echo "=== sddc 读路径（alias 怎么还原数据）==="
grep -nA8 'crystal_sddc_read' source-oplus/zram_drv.c | head -30 | sed 's/^/  /'
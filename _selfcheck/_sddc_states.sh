#!/usr/bin/env bash
cd "$(dirname "$0")/.." || exit 1

echo "================= REF / ALIAS / DELTA 三种形态的语义 ================="
sed -n '1,60p' source-oplus/sddc/crystal_sddc.h | grep -nE 'CRYSTAL_SDDC_|/\*|\*' | head -30 | sed 's/^/  /'

echo
echo "=== 源码里对三种形态的解释（找注释）==="
grep -nB2 -A6 'CRYSTAL_SDDC_REF' source-oplus/sddc/crystal_sddc.h | head -40 | sed 's/^/  /'

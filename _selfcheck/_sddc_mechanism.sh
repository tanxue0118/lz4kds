#!/usr/bin/env bash
cd "$(dirname "$0")/.." || exit 1

echo "================= 1. lz4kd 和 lz4kds 在 zcomp 里怎么分的 ================="
sed -n '90,240p' source-oplus/zcomp.c | grep -nE 'lz4kd|lz4kds|backend_ops|compress_delta|decompress_delta|strcmp' | sed 's/^/  /'

echo
echo "================= 2. lz4kds 特有的 delta 路径 ================="
grep -nE 'compress_delta|decompress_delta' source-oplus/zcomp.c | head -20 | sed 's/^/  /'

echo
echo "================= 3. SDDC 三种存储形态 ================="
grep -nE 'CRYSTAL_SDDC_(REF|ALIAS|DELTA|PLAIN)|enum.*state' source-oplus/sddc/crystal_sddc.h | head -20 | sed 's/^/  /'

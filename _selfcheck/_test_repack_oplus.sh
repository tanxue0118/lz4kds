#!/usr/bin/env bash
# 验证 repack.sh 修改后语法与 oplus 分支行为
set -u
cd /d/download/ProcessKill/lz4kds || exit 1
export PATH="/d/dsh-portable-full.tar.gz/dsh-portable-full/data/dsh-runtimes/dsh-next-primary-runtime/dependencies/python:$PATH"

echo "=== 1) 语法 ==="
bash -n tools/repack.sh && echo "  OK" || { echo "  FAIL"; exit 1; }

echo
echo "=== 2) mock oplus 设备目录 ==="
M=/tmp/mockop_$$
rm -rf "$M"; mkdir -p "$M"
printf '6.6.89-android15-8-o-ge808d335c11f-4k\n' > "$M/uname.txt"
printf 'RMX5010\n' > "$M/device.txt"
cp repos/RMX5010-lz4kds-zram/module/preinit/oplus_bsp_hybridswap_zram.ko "$M/" 2>/dev/null
cp repos/RMX5010-lz4kds-zram/module/preinit/oplus_bsp_zsmalloc.ko "$M/" 2>/dev/null

echo
echo "=== 3A) 用「有 zram_algo」的 KO（RMX5010 参照件）==="
mkdir -p /tmp/fakebuild_$$ && cp "$M/oplus_bsp_hybridswap_zram.ko" /tmp/fakebuild_$$/
ARCH=oplus ALGO=lz4kds FRESH_DIR=/tmp/fakebuild_$$ DEVICE_DIR="$M" \
  bash tools/repack.sh /tmp/fakebuild_$$/oplus_bsp_hybridswap_zram.ko "$M/oplus_bsp_zsmalloc.ko" 2>&1 | sed 's/^/  /'
Z=$(ls -t dist/lz4kds侧载-oplus-*.zip 2>/dev/null | head -1)
echo "  --- preinit.conf ---"
unzip -p "$Z" preinit/preinit.conf 2>/dev/null | sed 's/^/    /'
echo "  --- stock/ 内容 ---"
unzip -l "$Z" | grep -E 'stock/|preinit/' | sed 's/^/    /'

echo
echo "=== 3B) 用「没有 zram_algo」的 KO（一加13 op13 的）==="
rm -rf /tmp/fakebuild2_$$ && mkdir -p /tmp/fakebuild2_$$
cp archive/reference-packages/op13-zram-extend/oplus_bsp_hybridswap_zram.ko /tmp/fakebuild2_$$/
mkdir -p /tmp/mockop13_$$ && cp archive/reference-packages/op13-zram-extend/oplus_bsp_hybridswap_zram.ko /tmp/mockop13_$$/
printf '6.6.118-android15-8-o-4k\n' > /tmp/mockop13_$$/uname.txt
printf 'PJZ110\n' > /tmp/mockop13_$$/device.txt
cp repos/RMX5010-lz4kds-zram/module/preinit/oplus_bsp_zsmalloc.ko /tmp/mockop13_$$/
ARCH=oplus ALGO=lz4kds FRESH_DIR=/tmp/fakebuild2_$$ DEVICE_DIR=/tmp/mockop13_$$ \
  bash tools/repack.sh /tmp/fakebuild2_$$/oplus_bsp_hybridswap_zram.ko repos/RMX5010-lz4kds-zram/module/preinit/oplus_bsp_zsmalloc.ko 2>&1 | sed 's/^/  /'
Z2=$(ls -t dist/lz4kds侧载-oplus-*.zip 2>/dev/null | head -1)
echo "  --- preinit.conf（关键：不能有 zram_algo=）---"
unzip -p "$Z2" preinit/preinit.conf 2>/dev/null | sed 's/^/    /'

rm -rf "$M" /tmp/fakebuild_$$ /tmp/fakebuild2_$$ /tmp/mockop13_$$

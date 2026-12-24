#!/usr/bin/env bash
set -u
cd "$(dirname "$0")/.." || exit 1
export PATH="/d/dsh-portable-full.tar.gz/dsh-portable-full/data/dsh-runtimes/dsh-next-primary-runtime/dependencies/python:/usr/bin:/bin"
rm -f dist/lz4kds侧载-*.zip

M=/tmp/ac_$$; FB=/tmp/acf_$$; mkdir -p "$M" "$FB"
printf '6.6.118-android15-8-o-4k\n' > "$M/uname.txt"
printf 'PJZ110\n' > "$M/device.txt"
cp archive/reference-packages/op13-zram-extend/oplus_bsp_hybridswap_zram.ko "$M/"
cp repos/RMX5010-lz4kds-zram/module/preinit/oplus_bsp_zsmalloc.ko "$M/"
cp archive/reference-packages/op13-zram-extend/oplus_bsp_hybridswap_zram.ko "$FB/"

ARCH=oplus ALGO=lz4kds FRESH_DIR="$FB" DEVICE_DIR="$M" \
  bash tools/repack.sh "$FB/oplus_bsp_hybridswap_zram.ko" \
  repos/RMX5010-lz4kds-zram/module/preinit/oplus_bsp_zsmalloc.ko >/tmp/ac.log 2>&1
grep -E 'action|module.prop' /tmp/ac.log || echo "  (日志里没有 action 相关行)"

Z=$(ls -t dist/lz4kds侧载-oplus-*.zip | head -1)
echo
echo "=== 包内 module.prop ==="
unzip -p "$Z" module.prop | sed 's/^/  /'
echo
echo "=== 包内是否有 action.sh ==="
unzip -l "$Z" | grep -E 'action|algo|preinit.conf|service' | sed 's/^/  /'

rm -rf "$M" "$FB" /tmp/ac.log
rm -f dist/lz4kds侧载-*.zip

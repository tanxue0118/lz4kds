#!/usr/bin/env bash
set -u
cd "$(dirname "$0")/.." || exit 1
export PATH="/d/dsh-portable-full.tar.gz/dsh-portable-full/data/dsh-runtimes/dsh-next-primary-runtime/dependencies/python:/usr/bin:/bin"
rm -f dist/lz4kds侧载-*.zip

M=/tmp/full_$$; FB=/tmp/fullf_$$; mkdir -p "$M" "$FB"
printf '6.6.118-android15-8-o-4k\n' > "$M/uname.txt"
printf 'PJZ110\n' > "$M/device.txt"
cp archive/reference-packages/op13-zram-extend/oplus_bsp_hybridswap_zram.ko "$M/"
cp repos/RMX5010-lz4kds-zram/module/preinit/oplus_bsp_zsmalloc.ko "$M/"
cp archive/reference-packages/op13-zram-extend/oplus_bsp_hybridswap_zram.ko "$FB/"

ARCH=oplus ALGO=lz4kds FRESH_DIR="$FB" DEVICE_DIR="$M" \
  bash tools/repack.sh "$FB/oplus_bsp_hybridswap_zram.ko" \
  repos/RMX5010-lz4kds-zram/module/preinit/oplus_bsp_zsmalloc.ko 2>&1 \
  | grep -E '能力|体积|余量|生成|算法写入|stock/|action'

Z=$(ls -t dist/lz4kds侧载-oplus-*.zip | head -1)
echo
echo "================= 包内完整文件清单 ================="
unzip -l "$Z" | sed 's/^/  /'

echo
echo "================= 新组件是否都在 ================="
for f in action.sh io_selftest.sh param_guard.sh param_guard_start.sh service.sh customize.sh uninstall.sh algo preinit/preinit.conf preinit/oplus_bsp_hybridswap_zram.ko stock/oplus_bsp_hybridswap_zram.ko; do
  printf '  %-42s ' "$f"
  unzip -l "$Z" | grep -q " $f\$" && echo "在" || echo "缺"
done
rm -rf "$M" "$FB"
rm -f dist/lz4kds侧载-*.zip

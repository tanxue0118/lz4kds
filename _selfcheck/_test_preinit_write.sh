#!/usr/bin/env bash
# 单独验证：一加13（无 zram_algo）必须生成 preinit write 动作
set -u
cd "$(dirname "$0")/.." || exit 1
export PATH="/d/dsh-portable-full.tar.gz/dsh-portable-full/data/dsh-runtimes/dsh-next-primary-runtime/dependencies/python:/usr/bin:/bin"
rm -f dist/lz4kds侧载-*.zip

M=/tmp/w13_$$; FB=/tmp/w13f_$$; mkdir -p "$M" "$FB"
printf '6.6.118-android15-8-o-4k\n' > "$M/uname.txt"
printf 'PJZ110\n' > "$M/device.txt"
cp archive/reference-packages/op13-zram-extend/oplus_bsp_hybridswap_zram.ko "$M/"
cp repos/RMX5010-lz4kds-zram/module/preinit/oplus_bsp_zsmalloc.ko "$M/"
cp archive/reference-packages/op13-zram-extend/oplus_bsp_hybridswap_zram.ko "$FB/"

ARCH=oplus ALGO=lz4kds FRESH_DIR="$FB" DEVICE_DIR="$M" \
  bash tools/repack.sh "$FB/oplus_bsp_hybridswap_zram.ko" \
  repos/RMX5010-lz4kds-zram/module/preinit/oplus_bsp_zsmalloc.ko 2>&1 | grep -E '能力|preinit 体积|余量|生成|算法写入|stock/'

Z=$(ls -t dist/lz4kds侧载-oplus-*.zip | head -1)
echo
echo "=== 包内 preinit.conf（一加13 应带 write 动作）==="
unzip -p "$Z" preinit/preinit.conf | sed 's/^/  /'
echo
echo "=== 断言 ==="
if unzip -p "$Z" preinit/preinit.conf | grep -q '^write /sys/block/zram0/comp_algorithm lz4kds'; then
  echo "  ✓ 有 preinit write 动作"
else
  echo "  ✗ 缺 write 动作"
fi
if unzip -p "$Z" preinit/preinit.conf | grep -q '^insmod .*zram_algo='; then
  echo "  ✗ insmod 行不该带 zram_algo"
else
  echo "  ✓ insmod 行未带 zram_algo"
fi
# 顺序：write 必须在 insmod 之后（zram0 得先存在）
WL=$(unzip -p "$Z" preinit/preinit.conf | grep -n '^insmod .*hybridswap' | cut -d: -f1)
RL=$(unzip -p "$Z" preinit/preinit.conf | grep -n '^write ' | cut -d: -f1)
echo "  hybridswap insmod 行=$WL, write 行=$RL"
[ -n "$WL" ] && [ -n "$RL" ] && [ "$RL" -gt "$WL" ] && echo "  ✓ 顺序正确（先 insmod 再 write）" || echo "  ✗ 顺序错"

rm -rf "$M" "$FB"
rm -f dist/lz4kds侧载-*.zip

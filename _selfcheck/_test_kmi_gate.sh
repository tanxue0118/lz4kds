#!/usr/bin/env bash
# 验证新加的 KMI 一致性门禁（含正例与反例）
set -u
cd "$(dirname "$0")/.." || exit 1
export PATH="/d/dsh-portable-full.tar.gz/dsh-portable-full/data/dsh-runtimes/dsh-next-primary-runtime/dependencies/python:$PATH"
rm -f dist/lz4kds侧载-*.zip

echo "=== 语法 ==="
bash -n tools/repack.sh && echo "  OK"

echo
echo "=== 用例1（反例）：android15-6.6 的 KO 打到 android12-5.10 设备 ==="
M=/tmp/kmi_bad_$$; mkdir -p "$M"
printf '5.10.66-android12-9-00001-g41ff3fa8fff9-ab8171928\n' > "$M/uname.txt"
printf 'xaga\n' > "$M/device.txt"
FB=/tmp/kmi_fb_$$; mkdir -p "$FB"; cp dist/zram-android15-6.6.ko "$FB/zram.ko"
ARCH=xiaomi ALGO=lz4kds FRESH_DIR="$FB" DEVICE_DIR="$M" \
  bash tools/repack.sh "$FB/zram.ko" 2>&1 | sed 's/^/  /'
echo "  exit=$?"
ls dist/lz4kds侧载-xiaomi-*.zip 2>/dev/null && echo "  ✗ 竟然出包了" || echo "  ✓ 正确拒绝出包"

echo
echo "=== 用例2（正例）：KMI 对得上 ==="
M2=/tmp/kmi_ok_$$; mkdir -p "$M2"
printf '6.6.144-android15-8-some-localversion\n' > "$M2/uname.txt"
printf 'mockdev\n' > "$M2/device.txt"
cp devices/xaga-5.10.66-android12/modules__vendor_lib_modules/zram.ko "$M2/zram.ko"
cp devices/xaga-5.10.66-android12/modules__vendor_lib_modules/zsmalloc.ko "$M2/zsmalloc.ko"
ARCH=xiaomi ALGO=lz4kds FRESH_DIR="$FB" DEVICE_DIR="$M2" \
  bash tools/repack.sh "$FB/zram.ko" 2>&1 | sed 's/^/  /'
Z=$(ls -t dist/lz4kds侧载-xiaomi-*.zip 2>/dev/null | head -1)
[ -n "$Z" ] && echo "  ✓ 正常出包: $(basename "$Z")" || echo "  ✗ 没出包"

rm -rf "$M" "$M2" "$FB"

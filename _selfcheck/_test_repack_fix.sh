#!/usr/bin/env bash
# 验证 repack.sh 修复：mock 一个设备目录，跑 xiaomi 分支，看 .target_kernel 是否完整
set -u
ROOT=/d/download/ProcessKill/lz4kds
cd "$ROOT" || exit 1

echo "=== 1) repack.sh 语法检查 ==="
bash -n tools/repack.sh && echo "  SYNTAX OK" || { echo "  SYNTAX FAIL"; exit 1; }

echo
echo "=== 2) mock 设备目录（长 localversion） ==="
M=/tmp/mockdev_$$
rm -rf "$M"; mkdir -p "$M"
KREL="5.10.66-android12-9-00001-g41ff3fa8fff9-ab8171928"
printf '%s\n' "$KREL" > "$M/uname.txt"
printf 'xaga\n' > "$M/device.txt"
mkdir -p "$M/modules"
cp devices/xaga-5.10.66-android12/modules__vendor_lib_modules/zram.ko "$M/modules/zram.ko"
cp devices/xaga-5.10.66-android12/modules__vendor_lib_modules/zsmalloc.ko "$M/modules/zsmalloc.ko"

echo
echo "=== 3) 跑 repack（xiaomi，DEVICE_DIR=mock） ==="
ARCH=xiaomi ALGO=lz4kds DEVICE_DIR="$M" bash tools/repack.sh dist/zram-android15-6.6.ko 2>&1 | sed 's/^/  /'

ZIP=$(ls -t dist/lz4kds侧载-xiaomi-*.zip 2>/dev/null | head -1)
echo
echo "=== 4) 检查包内 .target_kernel 内容 ==="
if [ -n "$ZIP" ]; then
  unzip -p "$ZIP" .target_kernel | od -c | head -5
  GOT=$(unzip -p "$ZIP" .target_kernel)
  echo "  expect = $KREL"
  echo "  got    = $GOT"
  if [ "$GOT" = "$KREL" ]; then
    echo "  判定: 完整写入 OK（旧版 head -c 40 会截成 ${KREL:0:40}）"
  else
    echo "  判定: 仍不完整"
  fi
  echo
  echo "=== 5) 模拟 customize.sh 的门禁判断 ==="
  EXPECT="$GOT"
  if case "$KREL" in "$EXPECT"|"$EXPECT"-*) true ;; *) false ;; esac; then
    echo "  customize.sh 内核门禁: PASS"
  else
    echo "  customize.sh 内核门禁: FAIL（装不上）"
  fi
  echo
  echo "=== 6) 包内文件清单 ==="
  unzip -l "$ZIP" | sed 's/^/  /'
else
  echo "  没生成 zip，跳过"
fi
rm -rf "$M"

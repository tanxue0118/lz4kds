#!/usr/bin/env bash
# 验证：不同 KMI 编出的 zram.ko，走 xiaomi 模板打包时的门禁行为
set -u
cd "$(dirname "$0")/.." || exit 1
export PATH="/d/dsh-portable-full.tar.gz/dsh-portable-full/data/dsh-runtimes/dsh-next-primary-runtime/dependencies/python:/usr/bin:/bin"
rm -f dist/lz4kds侧载-*.zip

echo "================= 场景：编了 3 个不同 KMI 的 zram.ko ================="
echo
echo "你的实际用法是：编完一个 → 打包 → 装。所以每个包只该对应一个 KMI。"
echo

# 用现有的 6.6 KO 当样本，模拟打到不同 KMI 的设备上
KO=dist/zram-android15-6.6.ko
FB=/tmp/mk_$$; mkdir -p "$FB"; cp "$KO" "$FB/zram.ko"

test_case () {
  local krel="$1" desc="$2"
  local M=/tmp/md_$$_$RANDOM; mkdir -p "$M/zram"
  printf '%s\n' "$krel" > "$M/uname.txt"
  printf 'testdev\n' > "$M/device.txt"
  # 放一个假的 stock zram.ko（回滚用）
  head -c 1000 /dev/zero > "$M/zram/zram.ko"

  printf '  %-46s ' "$desc"
  OUT=$(ARCH=xiaomi ALGO=lz4kds FRESH_DIR="$FB" DEVICE_DIR="$M" \
        bash tools/repack.sh "$FB/zram.ko" 2>&1)
  if echo "$OUT" | grep -q 'FAILED: KO 的 KMI'; then
    echo "拒绝（KMI 不符）"
    echo "$OUT" | grep 'FAILED: KO 的 KMI' | sed 's/^/       /'
  elif echo "$OUT" | grep -q 'done:'; then
    echo "出包 OK"
  else
    echo "其他失败"
    echo "$OUT" | tail -3 | sed 's/^/       /'
  fi
  rm -rf "$M"
}

echo "你的 KO vermagic = 6.6.144-android15-8（KMI=android15-8）"
echo
echo "--- 打到不同设备 ---"
test_case "6.6.144-android15-8-xxx"        "同 KMI 设备（应该出包）"
test_case "6.6.30-android15-8-o-abc"       "同 KMI 不同小版本（应该出包）"
test_case "6.1.138-android14-11-g0c3d559"  "android14-6.1 设备（应拒绝）"
test_case "6.12.30-android16-6.12-abc"     "android16-6.12 设备（应拒绝）"
test_case "5.10.66-android12-9-g41ff3fa"   "android12-5.10 设备（应拒绝）"

rm -rf "$FB"
rm -f dist/lz4kds侧载-*.zip

#!/usr/bin/env bash
# 干净重测：先清掉旧的侧载 zip，再看每个用例实际生成的 preinit.conf
set -u
cd "$(dirname "$0")/.." || exit 1
export PATH="/d/dsh-portable-full.tar.gz/dsh-portable-full/data/dsh-runtimes/dsh-next-primary-runtime/dependencies/python:$PATH"

rm -f dist/lz4kds侧载-oplus-*.zip dist/lz4kds侧载-xiaomi-*.zip

run_case () {
  local name="$1" ko="$2" dev="$3"
  local fb=/tmp/fb_$$_$RANDOM
  mkdir -p "$fb"; cp "$ko" "$fb/"
  echo "########## 用例: $name"
  ARCH=oplus ALGO=lz4kds FRESH_DIR="$fb" DEVICE_DIR="$dev" \
    bash tools/repack.sh "$fb/$(basename "$ko")" repos/RMX5010-lz4kds-zram/module/preinit/oplus_bsp_zsmalloc.ko 2>&1 \
    | grep -E 'KO 能力|不导出|preinit.conf 生成|算法写入|stock/|WARNING|FAILED'
  local z
  z=$(ls -t dist/lz4kds侧载-oplus-*.zip | head -1)
  echo "  产物: $(basename "$z")"
  echo "  --- preinit.conf ---"
  unzip -p "$z" preinit/preinit.conf | grep -vE '^\s*$' | sed 's/^/    /'
  echo "  --- algo 文件 ---"
  unzip -p "$z" algo | sed 's/^/    /'
  echo
  rm -rf "$fb"
}

# 用例 A：老的一加/realme 系 KO（导出 zram_algo）
M1=/tmp/a_$$; mkdir -p "$M1"
printf '6.6.89-android15-8-o-ge808d335c11f-4k\n' > "$M1/uname.txt"; printf 'RMX5010\n' > "$M1/device.txt"
cp repos/RMX5010-lz4kds-zram/module/preinit/oplus_bsp_hybridswap_zram.ko "$M1/"
cp repos/RMX5010-lz4kds-zram/module/preinit/oplus_bsp_zsmalloc.ko "$M1/"
run_case "RMX5010 参照 KO（有 zram_algo）" "repos/RMX5010-lz4kds-zram/module/preinit/oplus_bsp_hybridswap_zram.ko" "$M1"

# 用例 B：一加 13 系 KO（无 zram_algo）
M2=/tmp/b_$$; mkdir -p "$M2"
printf '6.6.118-android15-8-o-4k\n' > "$M2/uname.txt"; printf 'PJZ110\n' > "$M2/device.txt"
cp archive/reference-packages/op13-zram-extend/oplus_bsp_hybridswap_zram.ko "$M2/"
cp repos/RMX5010-lz4kds-zram/module/preinit/oplus_bsp_zsmalloc.ko "$M2/"
run_case "一加13 op13 KO（无 zram_algo）" "archive/reference-packages/op13-zram-extend/oplus_bsp_hybridswap_zram.ko" "$M2"

rm -rf "$M1" "$M2"

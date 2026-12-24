#!/usr/bin/env bash
# 测 pack-ko.sh 的三条主路径
set -u
cd "$(dirname "$0")/.." || exit 1
export PATH="/d/dsh-portable-full.tar.gz/dsh-portable-full/data/dsh-runtimes/dsh-next-primary-runtime/dependencies/python:/usr/bin:/bin"
rm -f dist/lz4kds侧载-*.zip

echo "================= 1. 不给设备目录（应拒绝）================="
bash pack-ko.sh dist/zram-android15-6.6.ko 2>&1 | tail -8 | sed 's/^/  /'
echo "  exit=$?"

echo
echo "================= 2. 给匹配的设备目录（应成功）================="
M=/tmp/pk_$$; mkdir -p "$M/zram"
printf '6.6.144-android15-8-testdevice\n' > "$M/uname.txt"
printf 'testdev\n' > "$M/device.txt"
printf 'TestModel\n' > "$M/model.txt"
printf 'TestBrand\n' > "$M/brand.txt"
head -c 5000 /dev/zero > "$M/zram/zram.ko"
bash pack-ko.sh dist/zram-android15-6.6.ko "$M" 2>&1 | sed 's/^/  /'

echo
echo "================= 3. 给不匹配的设备目录（应拒绝 exit 6）================="
M2=/tmp/pk2_$$; mkdir -p "$M2/zram"
printf '6.1.138-android14-11-g0c3d559bcd85\n' > "$M2/uname.txt"
printf 'otherdev\n' > "$M2/device.txt"
head -c 5000 /dev/zero > "$M2/zram/zram.ko"
bash pack-ko.sh dist/zram-android15-6.6.ko "$M2" 2>&1 | tail -12 | sed 's/^/  /'

echo
echo "================= 4. ALLOW_NO_DEVICE=1（应出包但告警）================="
ALLOW_NO_DEVICE=1 bash pack-ko.sh dist/zram-android15-6.6.ko 2>&1 | grep -E '⚠|出包|FAILED|done' | sed 's/^/  /'

rm -rf "$M" "$M2"
rm -f dist/lz4kds侧载-*.zip

#!/usr/bin/env bash
# 在本地模拟 zram 环境，真跑一遍跑分脚本，验证逻辑
set -u
cd "$(dirname "$0")/.." || exit 1
T=/tmp/bench_$$; rm -rf "$T"
mkdir -p "$T/zctl" "$T/sys/zram0" "$T/sys/zram7" "$T/block" "$T/data"

echo "================= 造假 zram 环境 ================="
printf 'lzo lzo-rle [lz4] zstd lz4kd lz4kds \n' > "$T/sys/zram0/comp_algorithm"
printf '8589934592\n' > "$T/sys/zram0/disksize"
printf '8000000000 1600000000 5000000000 120000 0 0 0 0 0\n' > "$T/sys/zram0/mm_stat"
printf 'enabled: 1\nrefs: 100\naliases: 50\ndeltas: 20\nsaved_bytes: 1000000\n' > "$T/sys/zram0/sddc_stat"
: > "$T/sys/zram7/comp_algorithm"
printf '0\n' > "$T/sys/zram7/disksize"
printf '0 0 0 0 0\n' > "$T/sys/zram7/mm_stat"
: > "$T/block/zram7"
printf '7\n' > "$T/zctl/hot_add"
printf 'Filename Type Size Used Priority\n/dev/block/zram0 partition 8388608 1048576 -2\n' > "$T/swaps"

echo
echo "================= 改写脚本指向假环境 ================="
cp tools/跑分.sh "$T/bench.sh"
sed -i \
  -e "s#^ZCTL=/sys/class/zram-control#ZCTL=$T/zctl#" \
  -e "s#^ZSYS_PREFIX=/sys/block#ZSYS_PREFIX=$T/sys#" \
  -e "s#^ZDEV_PREFIX=/dev/block#ZDEV_PREFIX=$T/block#" \
  -e "s#^TMPD=/data/adb/zrambench#TMPD=$T/data#" \
  -e "s#^[[:space:]]*TMPD=/data/local/tmp/zrambench#  TMPD=$T/data#" \
  -e "s#/sys/block/zram0#$T/sys/zram0#g" \
  -e "s#/proc/swaps#$T/swaps#g" \
  -e "s#getprop ro.product.device 2>/dev/null#echo testdev#" \
  -e "s#getprop ro.product.model 2>/dev/null#echo TestModel#" \
  -e "s#getconf PAGE_SIZE 2>/dev/null#echo 4096#" \
  "$T/bench.sh"
# 设备节点用普通文件
sed -i "s#\[ -b \"\${ZDEV_PREFIX}/zram\${IDX}\" \]#[ -e \"\${ZDEV_PREFIX}/zram\${IDX}\" ]#g" "$T/bench.sh"
sed -i "s#while \[ ! -b \"\${ZDEV_PREFIX}/zram\${IDX}\" \]#while [ ! -e \"\${ZDEV_PREFIX}/zram\${IDX}\" ]#" "$T/bench.sh"
# mm_stat 用假的（写普通文件不会产生真实压缩统计）
sed -i 's#read ORIG COMP _ < "$ZSYS/mm_stat" 2>/dev/null#ORIG=$BYTES; COMP=$((BYTES / 3))#' "$T/bench.sh"
# comp_algorithm 切换：假环境下"写"就是追加算法名（模拟内核接受）
# 注意：不能破坏 $ZSYS 变量名，只在赋值语句后追加一行
sed -i 's#^\(	*\)echo "$BYTES" > "$ZSYS/disksize"#\1printf "%s " "$ALGO" > "$ZSYS/comp_algorithm"\n\1echo "$BYTES" > "$ZSYS/disksize"#' "$T/bench.sh"

echo "  ZCTL=$(grep -m1 '^ZCTL=' $T/bench.sh)"
echo "  ZSYS_PREFIX=$(grep -m1 '^ZSYS_PREFIX=' $T/bench.sh)"

echo
echo "================= 真跑（8 MiB）================="
sh "$T/bench.sh" 8 lz4 lz4kd lz4kds 2>&1 | sed 's/^/  /'

echo
echo "================= 检查残留 ================="
[ -e "$T/block/zram7" ] && echo "  ⚠ 临时设备残留" || echo "  ✓ 临时设备已清理"
[ -d "$T/data" ] && echo "  数据目录: $(ls $T/data 2>/dev/null | tr '\n' ' ')" || echo "  ✓ 数据目录已清理"

rm -rf "$T"

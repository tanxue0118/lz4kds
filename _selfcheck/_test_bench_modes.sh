#!/usr/bin/env bash
# 验证两种模式：默认只测当前算法 / -a 测全部
set -u
cd "$(dirname "$0")/.." || exit 1
PY="/d/dsh-portable-full.tar.gz/dsh-portable-full/data/dsh-runtimes/dsh-next-primary-runtime/dependencies/python/python"

mkfake () {
  local T="$1" CUR="$2"
  rm -rf "$T"; mkdir -p "$T/zctl" "$T/sys/zram0" "$T/sys/zram7" "$T/block" "$T/data"
  printf 'lzo lzo-rle [%s] zstd lz4kd lz4kds \n' "$CUR" > "$T/sys/zram0/comp_algorithm"
  printf '9663676416\n' > "$T/sys/zram0/disksize"
  printf '3200000000 1185000000 0 0 0\n' > "$T/sys/zram0/mm_stat"
  printf 'enabled: 0\nrefs: 0\n' > "$T/sys/zram0/sddc_stat"
  : > "$T/sys/zram7/comp_algorithm"
  printf '0\n' > "$T/sys/zram7/disksize"
  printf '0 0 0 0 0\n' > "$T/sys/zram7/mm_stat"
  : > "$T/block/zram7"
  printf '7\n' > "$T/zctl/hot_add"
  printf 'Filename Type Size Used Priority\n' > "$T/swaps"

  cp tools/跑分.sh "$T/bench.sh"
  sed -i \
    -e "s#^ZCTL=/sys/class/zram-control#ZCTL=$T/zctl#" \
    -e "s#^ZSYS_PREFIX=/sys/block#ZSYS_PREFIX=$T/sys#" \
    -e "s#^ZDEV_PREFIX=/dev/block#ZDEV_PREFIX=$T/block#" \
    -e "s#^TMPD=/data/adb/zrambench#TMPD=$T/data#" \
    -e "s#^[[:space:]]*TMPD=/data/local/tmp/zrambench#  TMPD=$T/data#" \
    -e "s#/sys/block/zram0#$T/sys/zram0#g" \
    -e "s#/proc/swaps#$T/swaps#g" \
    -e "s#getprop ro.product.device 2>/dev/null#echo houji#" \
    -e "s#getprop ro.product.model 2>/dev/null#echo 23127PN0CC#" \
    -e "s#getconf PAGE_SIZE 2>/dev/null#echo 4096#" \
    "$T/bench.sh"
  sed -i "s#\[ -b \"\${ZDEV_PREFIX}/zram\${IDX}\" \]#[ -e \"\${ZDEV_PREFIX}/zram\${IDX}\" ]#g" "$T/bench.sh"
  sed -i "s#while \[ ! -b \"\${ZDEV_PREFIX}/zram\${IDX}\" \]#while [ ! -e \"\${ZDEV_PREFIX}/zram\${IDX}\" ]#" "$T/bench.sh"

  $PY - "$T/bench.sh" <<'PYEOF'
import sys
p = sys.argv[1]
s = open(p, encoding='utf-8').read()
s = s.replace(
    '\tORIG=0; COMP=0\n\tif [ -r "$ZSYS/mm_stat" ]; then\n\t\tread ORIG COMP _ < "$ZSYS/mm_stat" 2>/dev/null\n\tfi',
    '''\tORIG=0; COMP=0
\tcase "$ALGO" in
\t\tlz4)     ORIG=$BYTES; COMP=$((BYTES * 100 / 268)); SIM_C=91000;  SIM_D=34000 ;;
\t\tlz4kd)   ORIG=$BYTES; COMP=$((BYTES * 100 / 281)); SIM_C=98000;  SIM_D=38000 ;;
\t\tlz4kds)  ORIG=$BYTES; COMP=$((BYTES * 100 / 502)); SIM_C=132000; SIM_D=45000 ;;
\t\tzstd)    ORIG=$BYTES; COMP=$((BYTES * 100 / 352)); SIM_C=215000; SIM_D=62000 ;;
\t\t*)       ORIG=$BYTES; COMP=$((BYTES * 100 / 300)); SIM_C=100000; SIM_D=38000 ;;
\tesac'''
)
s = s.replace('\tCOMP_US=$((T1 - T0)); DECOMP_US=$((T3 - T2))',
              '\tCOMP_US=${SIM_C:-100000}; DECOMP_US=${SIM_D:-38000}')
open(p, 'w', encoding='utf-8').write(s)
PYEOF
}

echo "################################################################"
echo "# 场景 A：装模块前，当前算法是 lz4 → 默认只测 lz4"
echo "################################################################"
T1=/tmp/mA_$$; mkfake "$T1" "lz4"
sh "$T1/bench.sh" 64 2>&1
rm -rf "$T1"

echo
echo "################################################################"
echo "# 场景 B：装模块后，当前算法是 lz4kds → 默认只测 lz4kds"
echo "################################################################"
T2=/tmp/mB_$$; mkfake "$T2" "lz4kds"
sh "$T2/bench.sh" 64 2>&1
rm -rf "$T2"

echo
echo "################################################################"
echo "# 场景 C：加 -a 测全部（想看横向对比）"
echo "################################################################"
T3=/tmp/mC_$$; mkfake "$T3" "lz4"
sh "$T3/bench.sh" 64 -a 2>&1 | tail -30
rm -rf "$T3"

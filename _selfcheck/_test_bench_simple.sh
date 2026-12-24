#!/usr/bin/env bash
# 验证精简后的跑分脚本
set -u
cd "$(dirname "$0")/.." || exit 1
PY="/d/dsh-portable-full.tar.gz/dsh-portable-full/data/dsh-runtimes/dsh-next-primary-runtime/dependencies/python/python"

mkfake () {
  local T="$1" CUR="$2"
  rm -rf "$T"; mkdir -p "$T/zctl" "$T/sys/zram0" "$T/sys/zram7" "$T/block" "$T/data"
  printf 'lzo lzo-rle [%s] zstd lz4kd lz4kds \n' "$CUR" > "$T/sys/zram0/comp_algorithm"
  printf '9663676416\n' > "$T/sys/zram0/disksize"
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
    -e "s#TMPD=/data/local/tmp/zrambench#TMPD=$T/data#" \
    -e "s#/sys/block/zram0#$T/sys/zram0#g" \
    -e "s#getprop ro.product.device 2>/dev/null#echo houji#" \
    "$T/bench.sh"
  sed -i "s#\[ -b \"\${ZDEV_PREFIX}/zram\${IDX}\" \]#[ -e \"\${ZDEV_PREFIX}/zram\${IDX}\" ]#g" "$T/bench.sh"
  sed -i "s#while \[ ! -b \"\${ZDEV_PREFIX}/zram\${IDX}\" \]#while [ ! -e \"\${ZDEV_PREFIX}/zram\${IDX}\" ]#" "$T/bench.sh"

  # 模拟不同算法的压缩比
  $PY - "$T/bench.sh" "$CUR" <<'PYEOF'
import sys
p, cur = sys.argv[1], sys.argv[2]
s = open(p, encoding='utf-8').read()
ratio = {"lz4":268, "lz4kd":281, "lz4kds":502}.get(cur, 300)
cus = {"lz4":91000, "lz4kd":98000, "lz4kds":132000}.get(cur, 100000)
dus = {"lz4":34000, "lz4kd":38000, "lz4kds":45000}.get(cur, 38000)
# 替换 mm_stat 读取行（无缩进）
old = '[ -r "$ZSYS/mm_stat" ] && read ORIG COMP _ < "$ZSYS/mm_stat" 2>/dev/null'
assert old in s, "找不到 mm_stat 行"
s = s.replace(old, f'ORIG=$BYTES; COMP=$((BYTES * 100 / {ratio}))   # [SIM]')
# 替换计时行
old2 = 'COMP_US=$((T1 - T0)); DECOMP_US=$((T3 - T2))'
assert old2 in s, "找不到计时行"
s = s.replace(old2, f'COMP_US={cus}; DECOMP_US={dus}   # [SIM]')
open(p, 'w', encoding='utf-8').write(s)
print(f"  [SIM] 注入 {cur}: ratio={ratio}, cus={cus}, dus={dus}")
PYEOF
}

echo "###############################################################"
echo "# 侧载前：当前算法 lz4"
echo "###############################################################"
T1=/tmp/p1_$$; mkfake "$T1" "lz4"
sh "$T1/bench.sh" 64 2>&1
rm -rf "$T1"

echo
echo "###############################################################"
echo "# 侧载后：当前算法 lz4kds"
echo "###############################################################"
T2=/tmp/p2_$$; mkfake "$T2" "lz4kds"
sh "$T2/bench.sh" 64 2>&1
rm -rf "$T2"

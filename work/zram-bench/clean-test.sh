#!/system/bin/sh
# 干净测试：每次尝试之间等 3 秒，让上一次的 46MB vzalloc 与 workqueue 完全释放
# 对照组：等 0.2 秒（快速连打），看失败是否只是释放延迟造成的假象
snap() { awk '/zone *Normal/ { printf "o7=%s o8=%s o9=%s", $12, $13, $14 }' /proc/buddyinfo; }

try() {
  IDX=$(cat /sys/class/zram-control/hot_add 2>/dev/null)
  sleep 0.7
  S=/sys/block/zram$IDX
  [ -d "$S" ] || { echo "    hot_add 失败"; return; }
  echo lz4kds > "$S/comp_algorithm" 2>/dev/null
  echo 23771217920 > "$S/disksize" 2>/dev/null
  EN=$(awk -F': ' '/^enabled:/{print $2}' "$S/sddc_stat")
  echo "    before[$(snap)] enabled=$EN"
  echo 1 > "$S/reset" 2>/dev/null
  echo "$IDX" > /sys/class/zram-control/hot_remove 2>/dev/null
}

echo "===== A: 间隔 3 秒（干净）====="
i=0; OK=0; BAD=0
while [ $i -lt 8 ]; do
  i=$((i+1))
  OUT=$(try)
  echo "$OUT" | sed 's/^/  #'"$i"'/'
  case "$OUT" in *"enabled=1"*) OK=$((OK+1));; *"enabled=0"*) BAD=$((BAD+1));; esac
  sleep 3
done
echo "  结果: enabled=1 $OK 次, enabled=0 $BAD 次"

echo
echo "===== B: 间隔 0.2 秒（快速连打）====="
i=0; OK2=0; BAD2=0
while [ $i -lt 12 ]; do
  i=$((i+1))
  OUT=$(try)
  echo "$OUT" | sed 's/^/  #'"$i"'/'
  case "$OUT" in *"enabled=1"*) OK2=$((OK2+1));; *"enabled=0"*) BAD2=$((BAD2+1));; esac
  sleep 0.2
done
echo "  结果: enabled=1 $OK2 次, enabled=0 $BAD2 次"

echo
echo "===== dmesg 最近失败 ====="
dmesg 2>/dev/null | grep "SDDC metadata" | tail -6
echo "总失败次数: $(dmesg 2>/dev/null | grep -c 'SDDC metadata')"

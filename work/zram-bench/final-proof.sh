#!/system/bin/sh
# 最终确认：order8=0 与 order8>=1 的严格二分
# 手法：用 dd 占位精确控制 order-8 的有无
free_o8() { awk '/zone *Normal/ { print $13 }' /proc/buddyinfo; }

try1() {
  IDX=$(cat /sys/class/zram-control/hot_add 2>/dev/null)
  sleep 0.7
  S=/sys/block/zram$IDX
  [ -d "$S" ] || { echo "NA"; return; }
  echo lz4kds > "$S/comp_algorithm" 2>/dev/null
  echo 23771217920 > "$S/disksize" 2>/dev/null
  EN=$(awk -F': ' '/^enabled:/{print $2}' "$S/sddc_stat")
  echo 1 > "$S/reset" 2>/dev/null
  echo "$IDX" > /sys/class/zram-control/hot_remove 2>/dev/null
  sleep 1
  echo "$EN"
}

echo "===== 找到能压掉 order-8 的临界占位量 ====="
MB=0
while [ $MB -lt 5000 ]; do
  dd if=/dev/zero of=/data/local/tmp/.p bs=1M count=500 2>/dev/null
  sync
  O8=$(free_o8)
  MB=$((MB+500))
  echo "  已占 ${MB}MB  order8=$O8  avail=$(awk '/MemAvailable/{print int($2/1024)}' /proc/meminfo)MB"
  if [ "$O8" = "0" ]; then
    echo "  → 在 ${MB}MB 时 order-8 归零"
    break
  fi
done

echo
echo "===== order8=0 状态下连测 3 次（预期全失败）====="
i=0
while [ $i -lt 3 ]; do
  i=$((i+1))
  O8=$(free_o8)
  R=$(try1)
  echo "  #$i order8=$O8 enabled=$R"
done

echo
echo "===== 释放占位 ====="
rm -f /data/local/tmp/.p
sync
sleep 2
echo "  释放后 order8=$(free_o8) avail=$(awk '/MemAvailable/{print int($2/1024)}' /proc/meminfo)MB"

echo
echo "===== order8>=1 状态下连测 3 次（预期全成功）====="
i=0
while [ $i -lt 3 ]; do
  i=$((i+1))
  O8=$(free_o8)
  R=$(try1)
  echo "  #$i order8=$O8 enabled=$R"
done

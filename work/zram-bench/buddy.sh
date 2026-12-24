#!/system/bin/sh
# 关键实验：每次尝试时同时记录 buddyinfo 的各 order 空闲块数 + SDDC 结果
# 目的：验证失败与 order-8 连续块的相关性
# buddyinfo 字段：Node 0, zone Normal  order0 order1 ... order10
#   -> $5=order0 $6=order1 ... $13=order8 $14=order9 $15=order10

snap() {
  awk '/zone *Normal/ {
    printf "%s %s %s %s %s %s", $8, $9, $10, $11, $12, $13
  }' /proc/buddyinfo
}

echo "order3 order4 order5 order6 order7 order8 | enabled"
echo "---------------------------------------------"

i=0
OK=0; BAD=0
while [ $i -lt 24 ]; do
  i=$((i + 1))
  B=$(snap)
  IDX=$(cat /sys/class/zram-control/hot_add 2>/dev/null)
  sleep 0.7
  S=/sys/block/zram$IDX
  [ -d "$S" ] || { echo "  hot_add 失败"; continue; }
  echo lz4kds > "$S/comp_algorithm" 2>/dev/null
  echo 23771217920 > "$S/disksize" 2>/dev/null
  EN=$(awk -F': ' '/^enabled:/{print $2}' "$S/sddc_stat")
  [ "$EN" = "1" ] && OK=$((OK+1)) || BAD=$((BAD+1))
  echo "  $B | $EN"
  echo 1 > "$S/reset" 2>/dev/null
  echo "$IDX" > /sys/class/zram-control/hot_remove 2>/dev/null
  sleep 0.3
done
echo "---------------------------------------------"
echo "enabled=1 : $OK 次"
echo "enabled=0 : $BAD 次"

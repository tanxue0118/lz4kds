#!/system/bin/sh
# 因果实验：故意制造内存碎片，看 SDDC 是否随之失败
D=/data/local/tmp/zram-bench-package
BIG=23771217920

free_o8() { awk '/zone *Normal/ { print $13 }' /proc/buddyinfo; }

try1() {
  IDX=$(cat /sys/class/zram-control/hot_add 2>/dev/null)
  sleep 0.7
  S=/sys/block/zram$IDX
  [ -d "$S" ] || { echo "NA"; return; }
  echo lz4kds > "$S/comp_algorithm" 2>/dev/null
  echo $BIG > "$S/disksize" 2>/dev/null
  EN=$(awk -F': ' '/^enabled:/{print $2}' "$S/sddc_stat")
  echo 1 > "$S/reset" 2>/dev/null
  echo "$IDX" > /sys/class/zram-control/hot_remove 2>/dev/null
  sleep 1
  echo "$EN"
}

echo "===== 阶段 1：干净状态，基线失败率 ====="
echo "  order8 空闲: $(free_o8)"
i=0; OK=0; BAD=0
while [ $i -lt 5 ]; do
  i=$((i+1)); R=$(try1)
  echo "  #$i enabled=$R"
  [ "$R" = "1" ] && OK=$((OK+1)) || BAD=$((BAD+1))
done
echo "  基线: 成功 $OK / 失败 $BAD"

echo
echo "===== 阶段 2：制造碎片（大量成对页面分配后释放一半）====="
# 用 dd 占内存再释放，制造不连续空闲页
dd if=/dev/zero of=/data/local/tmp/.f1 bs=1M count=1200 2>/dev/null
dd if=/dev/zero of=/data/local/tmp/.f2 bs=1M count=1200 2>/dev/null
sync
echo "  已占 2.4GB 连续写盘文件，内存被压"
echo "  order8 空闲: $(free_o8)"
rm -f /data/local/tmp/.f1 /data/local/tmp/.f2
sync
sleep 1
echo "  释放后 order8 空闲: $(free_o8)"

echo
echo "===== 阶段 3：碎片状态下测试 ====="
i=0; OK2=0; BAD2=0
while [ $i -lt 5 ]; do
  i=$((i+1)); R=$(try1)
  echo "  #$i enabled=$R (当次 order8=$(free_o8))"
  [ "$R" = "1" ] && OK2=$((OK2+1)) || BAD2=$((BAD2+1))
done
echo "  碎片后: 成功 $OK2 / 失败 $BAD2"

echo
echo "===== 阶段 4：极限压制内存（占满再测）====="
dd if=/dev/zero of=/data/local/tmp/.f3 bs=1M count=3000 2>/dev/null
sync
echo "  占 3GB 后 MemAvailable=$(awk '/MemAvailable/{print int($2/1024)}' /proc/meminfo)MB order8=$(free_o8)"
i=0; OK3=0; BAD3=0
while [ $i -lt 4 ]; do
  i=$((i+1)); R=$(try1)
  echo "  #$i enabled=$R"
  [ "$R" = "1" ] && OK3=$((OK3+1)) || BAD3=$((BAD3+1))
done
rm -f /data/local/tmp/.f3
sync
echo "  内存压制下: 成功 $OK3 / 失败 $BAD3"

echo
echo "===== 恢复后 order8=$(free_o8) MemAvailable=$(awk '/MemAvailable/{print int($2/1024)}' /proc/meminfo)MB ====="
echo "===== dmesg 失败样本 ====="
dmesg 2>/dev/null | grep "SDDC metadata" | tail -8

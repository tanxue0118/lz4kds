#!/system/bin/sh
# 验证真正卡住的是 46MB 的 mutation_seq (vzalloc) 还是 725KB 的 observe_pending (kmalloc)
# 关键：小尺寸能成功 -> 说明分配路径本身没问题，只是总量随 nr_pages 线性增长
# mutation_seq = nr_pages * 8 字节
# 精确计算不同 disksize 对应的 mutation_seq 大小

echo "===== 各 disksize 的 mutation_seq 需求 ====="
for sz in 536870912 4294967296 8589934592 17179869184 23771217920 30064771072; do
  PAGES=$((sz / 4096))
  MS=$((PAGES * 8))
  MSMB=$((MS / 1048576))
  echo "  disksize=$((sz / 1048576))MB pages=$PAGES  mutation_seq=${MSMB}MB  order=$(awk -v p=$(( (MS + 4095) / 4096 )) 'BEGIN{ o=0; n=1; while(n<p){n*=2;o++} print o }')"
done

echo
echo "===== vmalloc 空间现状 ====="
grep -E "VmallocUsed|VmallocTotal|VmallocChunk" /proc/meminfo

echo
echo "===== 逐尺寸成功率测试（每个 4 次）====="
test_sz() {
  SZ=$1; LB=$2
  ok=0; bad=0
  i=0
  while [ $i -lt 4 ]; do
    i=$((i+1))
    IDX=$(cat /sys/class/zram-control/hot_add 2>/dev/null)
    sleep 0.7
    S=/sys/block/zram$IDX
    [ -d "$S" ] || continue
    echo lz4kds > "$S/comp_algorithm" 2>/dev/null
    echo $SZ > "$S/disksize" 2>/dev/null
    EN=$(awk -F': ' '/^enabled:/{print $2}' "$S/sddc_stat")
    [ "$EN" = "1" ] && ok=$((ok+1)) || bad=$((bad+1))
    echo 1 > "$S/reset" 2>/dev/null
    echo "$IDX" > /sys/class/zram-control/hot_remove 2>/dev/null
    sleep 0.8
  done
  echo "  $LB : 成功 $ok / 失败 $bad"
}
test_sz 4294967296  "4GiB   (mutation_seq 8MB)"
test_sz 8589934592  "8GiB   (mutation_seq 16MB)"
test_sz 17179869184 "16GiB  (mutation_seq 32MB)"
test_sz 23771217920 "22.14GiB (mutation_seq 44MB)"

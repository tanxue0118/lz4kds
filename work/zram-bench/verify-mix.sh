#!/system/bin/sh
# 混合样本正确性：写入临时 zram 后逐字节读回
MIX=/data/local/tmp/mix.bin
RT=/data/local/tmp/rt.bin
setenforce 0

IDX=$(cat /sys/class/zram-control/hot_add 2>/dev/null)
i=0
while [ ! -d "/sys/block/zram$IDX" ] && [ "$i" -lt 50 ]; do sleep 0.1; i=$((i+1)); done
S=/sys/block/zram$IDX
DEV=/dev/block/zram$IDX
[ -b "$DEV" ] || DEV=/dev/zram$IDX
[ -d "$S" ] || { echo HOT_ADD_FAIL; setenforce 1; exit 1; }

SZ=$(wc -c < "$MIX")
echo "SIZE=$SZ DEV=$DEV"

echo lz4kds > "$S/comp_algorithm" 2>/dev/null
echo "$SZ" > "$S/disksize" || { echo DISKSIZE_FAIL; echo "$IDX" > /sys/class/zram-control/hot_remove; setenforce 1; exit 1; }
dd if="$MIX" of="$DEV" bs=4096 conv=fsync 2>/dev/null
sync
sleep 2

dd if="$DEV" of="$RT" bs=4096 count=$((SZ/4096)) 2>/dev/null
if cmp -s "$MIX" "$RT"; then echo "READBACK=IDENTICAL"; else echo "READBACK=MISMATCH"; fi

OK=0; BAD=0
for r in 1 2 3 4; do
  dd if="$DEV" of=/data/local/tmp/rt$r.bin bs=4096 count=$((SZ/4096)) 2>/dev/null
  if cmp -s "$MIX" /data/local/tmp/rt$r.bin; then OK=$((OK+1)); else BAD=$((BAD+1)); fi
done
echo "REPEAT ok=$OK bad=$BAD"

echo "---- sddc_stat ----"
cat "$S/sddc_stat" 2>/dev/null

echo 1 > "$S/reset" 2>/dev/null
echo "$IDX" > /sys/class/zram-control/hot_remove 2>/dev/null
rm -f "$RT" /data/local/tmp/rt1.bin /data/local/tmp/rt2.bin /data/local/tmp/rt3.bin /data/local/tmp/rt4.bin
setenforce 1
echo "SELINUX=$(getenforce)"

#!/system/bin/sh
# LZ4KDS 救援窗口 v2 —— 快攻版：探针优先，证据其次（窗口只有 ~25s，一秒都不能浪费）
R=/data/local/tmp/lz4kds-rescue
D=/data/local/tmp/lz4kds-live
mkdir -p "$R" "$D"
TS=$(date '+%H%M%S')
echo "=== rescue-v2 $TS uptime=$(cut -d' ' -f1 /proc/uptime)s ==="

# 1. 最优先：把上一轮探针攒下的"临终 dmesg"归档（上一轮冻死前的最后内核输出 = 判层金矿）
if [ -s "$D/dmesg-cycle.txt" ]; then
  mv "$D/dmesg-cycle.txt" "$R/dying-dmesg-$TS.txt"
  sync
fi
if [ -s "$D/logcat-cycle.txt" ]; then
  mv "$D/logcat-cycle.txt" "$R/dying-logcat-$TS.txt" 2>/dev/null
fi

# 2. 立刻布新探针（本轮冻死时它写下的就是下一轮要拿的临终日志）
pkill -f 'dmesg-cycle' 2>/dev/null
pkill -f 'logcat-cycle' 2>/dev/null
pkill -f 'sync; sleep 3' 2>/dev/null
nohup sh -c 'D=/data/local/tmp/lz4kds-live; last=0; while true; do n=$(dmesg | wc -l); if [ "$n" -gt "$last" ]; then dmesg | tail -n +$((last+1)) >> "$D/dmesg-cycle.txt"; sync; fi; last=$n; sleep 1; done' >/dev/null 2>&1 &
nohup logcat -b all -v threadtime -f "$D/logcat-cycle.txt" -r 2048 -n 4 >/dev/null 2>&1 &
nohup sh -c 'while true; do sync; sleep 3; done' >/dev/null 2>&1 &

# 3. 快速证据（只跑快的；load.log 在模块目录里本来就跨重启持久，不必每次全 cp）
{
  echo "ts: $TS uptime=$(cat /proc/uptime)"
  echo "bootreason: $(getprop ro.boot.bootreason)"
  echo "boot_completed: $(getprop sys.boot_completed)"
  echo "comp_algorithm: $(cat /sys/block/zram0/comp_algorithm 2>&1)"
  echo "sddc_enabled: $(head -1 /sys/block/zram0/sddc_stat 2>&1)"
} > "$R/state-$TS.txt"
tail -n 30 /data/adb/modules/lz4kds_sidecar/load.log > "$R/loadlog-tail-$TS.txt" 2>/dev/null
tail -n 40 "$D/dmesg-cycle.txt" > "$R/cycle-dmesg-tail-$TS.txt" 2>/dev/null
sync

echo "--- state ---"; cat "$R/state-$TS.txt" 2>/dev/null
echo "--- load.log tail ---"; cat "$R/loadlog-tail-$TS.txt" 2>/dev/null
echo "--- rescue dir ---"; ls -la "$R"
echo "=== done $TS ==="

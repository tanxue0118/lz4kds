#!/system/bin/sh
# LZ4KDS 崩溃循环救援窗口脚本：抢救证据 + 重新布点（先不 disable，决策权在用户）
R=/data/local/tmp/lz4kds-rescue
D=/data/local/tmp/lz4kds-live
M=/data/adb/modules/lz4kds_sidecar
mkdir -p "$R" "$D"
echo "=== rescue $(date '+%F %T') uptime=$(cut -d' ' -f1 /proc/uptime)s ==="

# 0. 清掉上次救援残留的循环日志进程（防止同文件重复追加）
for pid in $(ps -A -o PID 2>/dev/null | tail -n +2); do
  cl=$(tr '\0' ' ' < /proc/$pid/cmdline 2>/dev/null)
  case "$cl" in
    *dmesg-cycle*|*logcat-cycle*) kill -9 $pid 2>/dev/null ;;
  esac
done

# 1. 模块目录快照（load.log = 判层核心证据；boot_count = 验证熔断为何没触发）
ls -la "$M" > "$R/moddir-ls.txt" 2>&1
for f in load.log load.log.old selftest.log boot_count boot_count_bid module.prop; do
  cp "$M/$f" "$R/" 2>/dev/null
done
[ -f "$M/.replacing" ] && cp "$M/.replacing" "$R/replacing.flag"
[ -f "$M/data/safe_mode" ] && cp "$M/data/safe_mode" "$R/safe_mode.flag"
[ -f "$M/disable" ] && cp "$M/disable" "$R/disable.flag"

# 2. 本轮开机状态快照（任务书的 4 条验证在崩溃循环里照跑）
{
  echo "date: $(date '+%F %T')"
  echo "uptime: $(cat /proc/uptime)"
  echo "bootreason: $(getprop ro.boot.bootreason)"
  echo "boot_completed: $(getprop sys.boot_completed)"
  echo "--- lsmod zram ---"
  lsmod | grep -E 'zram|zsmalloc|lz4'
  echo "--- comp_algorithm ---"
  cat /sys/block/zram0/comp_algorithm 2>&1
  echo "--- sddc_stat ---"
  cat /sys/block/zram0/sddc_stat 2>&1
  echo "--- dmesg: SDDC disabled 行 ---"
  dmesg | grep -i 'SDDC disabled'
  echo "--- dmesg: lz4kds/sddc 命中 ---"
  dmesg | grep -icE 'lz4kds|sddc'
  echo "--- dmesg: lz4kds/sddc/zram tail ---"
  dmesg | grep -iE 'lz4kds|sddc|zram' | tail -40
  echo "--- dmesg: BUG/panic/trace ---"
  dmesg | grep -iE 'BUG:|Unable to handle|Call trace|panic|watchdog' | tail -20
  echo "--- dmesg tail 15 ---"
  dmesg | tail -15
  echo "--- pstore ---"
  ls -la /sys/fs/pstore/ 2>&1
} > "$R/state.txt" 2>&1

# 3. 重新布点：下一轮崩溃发生时，内核末段日志有概率落盘
nohup sh -c 'D=/data/local/tmp/lz4kds-live; last=0; while true; do n=$(dmesg | wc -l); if [ "$n" -gt "$last" ]; then dmesg | tail -n +$((last+1)) >> "$D/dmesg-cycle.txt"; fi; last=$n; sleep 1; done' >/dev/null 2>&1 &
nohup logcat -b all -v threadtime -f "$D/logcat-cycle.txt" -r 2048 -n 4 >/dev/null 2>&1 &
nohup sh -c 'while true; do sync; sleep 3; done' >/dev/null 2>&1 &

# 4. 立即回显（窗口可能随时被冻结掐断，先看关键内容）
echo "--- load.log tail 200 ---"
tail -n 200 "$R/load.log" 2>/dev/null
echo "--- state.txt ---"
cat "$R/state.txt" 2>/dev/null
echo "--- rescue dir ---"
ls -la "$R"
echo "=== rescue done ==="

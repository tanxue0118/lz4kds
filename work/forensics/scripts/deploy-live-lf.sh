#!/system/bin/sh
# LZ4KDS 阶段2 常驻日志部署脚本（避免多层引号转义问题，推到设备执行）
D=/data/local/tmp/lz4kds-live

# 0. 清掉本脚本上次可能残留的半坏进程（只匹配 lz4kds-live 特征，不碰系统进程）
for pid in $(ps -A -o PID 2>/dev/null | tail -n +2); do
  cl=$(tr '\0' ' ' < /proc/$pid/cmdline 2>/dev/null)
  case "$cl" in
    *lz4kds-live*) kill -9 $pid 2>/dev/null; echo "killed $pid: $cl" ;;
  esac
done
sleep 1

mkdir -p "$D"
: > "$D/dmesg.txt"

# 1. dmesg 增量循环（每秒）
nohup sh -c 'D=/data/local/tmp/lz4kds-live; last=0; while true; do n=$(dmesg | wc -l); if [ "$n" -gt "$last" ]; then dmesg | tail -n +$((last+1)) >> "$D/dmesg.txt"; fi; last=$n; sleep 1; done' >/dev/null 2>&1 &

# 2. logcat 全缓冲 4MB×8 �4194304 字节轮转（-r 4096 单位是 KB）
nohup logcat -b all -v threadtime -f "$D/logcat.txt" -r 4096 -n 8 >/dev/null 2>&1 &

# 3. 定期 sync
nohup sh -c 'while true; do sync; sleep 5; done' >/dev/null 2>&1 &

sleep 4
echo "=== 部署后检查 ==="
ls -l "$D"
echo "--- 进程确认（应至少 3 个：dmesg 循环 sh / logcat / sync sh） ---"
for pid in $(ps -A -o PID 2>/dev/null | tail -n +2); do
  cl=$(tr '\0' ' ' < /proc/$pid/cmdline 2>/dev/null)
  case "$cl" in
    *lz4kds-live*|*'sync; sleep'*) echo "PID $pid : $cl" ;;
  esac
done
echo "--- dmesg.txt 行数（应 >0 且持续增长） ---"
wc -l "$D/dmesg.txt"

#!/system/bin/sh
# 抢窗口循环：设备每个重启循环中 adbd 存活的窗口内执行 rescue-window-lf.sh
S="${ANDROID_SERIAL:?Set ANDROID_SERIAL}"
SCRIPT=${FORENSICS_DIR:-.}/scripts/rescue-window-lf.sh
OUT=${FORENSICS_DIR:-.}/rescue-captures
mkdir -p "$OUT"
n=0
while true; do
  ST=$(adb -s $S get-state 2>/dev/null)
  if [ "$ST" = "device" ]; then
    n=$((n+1))
    TS=$(date '+%H%M%S')
    echo "[$(date '+%H:%M:%S')] WINDOW #$n 抓到，执行救援脚本..."
    # su 授权可能需要窗口内设备端确认（KSU 通常已记住授权）
    timeout 60 adb -s $S shell "su -c sh" < "$SCRIPT" > "$OUT/capture-$TS.txt" 2>&1
    RC=$?
    echo "[$(date '+%H:%M:%S')] rescue rc=$RC → $OUT/capture-$TS.txt ($(wc -l < "$OUT/capture-$TS.txt") 行)"
    # 立刻拉回模块目录快照与状态（能在窗口内完成多少是多少）
    timeout 40 adb -s $S pull //data/local/tmp/lz4kds-rescue/ "$OUT/rescue-$TS/" >> "$OUT/capture-$TS.txt" 2>&1
    echo "[$(date '+%H:%M:%S')] pull 完成: $(ls "$OUT/rescue-$TS" 2>/dev/null | wc -l) 个文件"
    if [ -s "$OUT/rescue-$TS/load.log" ]; then
      echo "[$(date '+%H:%M:%S')] ✅ load.log 已抢到 ($(wc -l < "$OUT/rescue-$TS/load.log") 行) —— 关键证据到手"
    fi
    # 窗口内还活着就顺手把当前轮 dmesg 全量拉走
    timeout 30 adb -s $S shell "su -c 'dmesg'" > "$OUT/dmesg-live-$TS.txt" 2>&1
  else
    echo "[$(date '+%H:%M:%S')] state=${ST:-offline}，继续等窗口..."
  fi
  sleep 8
done

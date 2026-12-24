#!/system/bin/sh
# overlay 模式：不做 rmmod/insmod。
# zram.ko 由 Magisk/KSU 在 early boot 阶段覆盖 system_dlkm 里的原厂文件，
# init 自己 modprobe 的就是我们的驱动，厂商 swap 服务看到的是"正常加载"。
#
# 本脚本只负责记录现场，不做任何替换动作。

MODDIR=${0%/*}
LOG=$MODDIR/load.log

log() { echo "[$(date '+%m-%d %H:%M:%S')] $*" >> "$LOG"; }

[ -f "$LOG" ] && [ "$(wc -c < "$LOG" 2>/dev/null || echo 0)" -gt 262144 ] && \
	mv -f "$LOG" "$LOG.old" 2>/dev/null

log "=== post-fs-data (OVERLAY mode, no rmmod/insmod) ==="
log "uname: $(uname -r)"
log "comp_algorithm: $(cat /sys/block/zram0/comp_algorithm 2>/dev/null)"
log "disksize: $(cat /sys/block/zram0/disksize 2>/dev/null)"
log "zram module: $(grep -E '^zram ' /proc/modules 2>/dev/null)"
log "zsmalloc   : $(grep -E '^zsmalloc ' /proc/modules 2>/dev/null)"

if [ -e /sys/block/zram0/sddc_stat ]; then
	log "sddc_stat: 存在 -> 我们编的 KO 已生效"
	head -3 /sys/block/zram0/sddc_stat >> "$LOG" 2>&1
else
	log "sddc_stat: 不存在 -> 仍是原厂 KO（overlay 未生效或 SDDC 未编入）"
fi

case "$(cat /sys/block/zram0/comp_algorithm 2>/dev/null)" in
	*lz4kds*) log "算法表里出现 lz4kds -> overlay 生效" ;;
	*)        log "算法表里没有 lz4kds -> overlay 没生效，继续用原厂" ;;
esac

log "=== done (nothing replaced) ==="
exit 0

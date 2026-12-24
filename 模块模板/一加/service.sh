#!/system/bin/sh
# 开机完成后：核对侧载是否真的生效
#
# 算法怎么钉住的（按 KO 代次分两种情况）：
#   A 代（RMX5010 等，导出 zram_algo）：
#     preinit 里 `insmod ...  zram_algo=lz4kds` 直接定算法，且 KO 内的
#     lz4kds_nodegrade 会把厂商脚本的 "lz4" 写入变成 no-op。
#   B 代（一加 13 系，无 zram_algo）：
#     KO 里没有 nodegrade，靠 repack 生成的 `write comp_algorithm lz4kds`
#     在 preinit 阶段（init.rc 解析前）抢先写入。
#
#   两种都不需要本脚本去改算法。本脚本只做**核对与兜底**，绝不重建在用设备。
#
# 本模块不修改容量、不写分区、不动回写策略。

MODDIR=${0%/*}
LOG=$MODDIR/selftest.log
P=/sys/module/oplus_bsp_hybridswap_zram/parameters
ALGO_FILE=$MODDIR/algo
ALGO=$(cat "$ALGO_FILE" 2>/dev/null | tr -d ' \r\n')
[ -n "$ALGO" ] || ALGO=lz4kds

log() { echo "[$(date '+%m-%d %H:%M:%S')] $*" >> "$LOG"; }

# 日志轮转（超过 512K 就归档，避免无限增长）
if [ -f "$LOG" ] && [ "$(wc -c < "$LOG" 2>/dev/null || echo 0)" -gt 524288 ]; then
	mv -f "$LOG" "$LOG.old" 2>/dev/null
fi

i=0
while [ "$i" -lt 60 ]; do
	[ "$(getprop sys.boot_completed 2>/dev/null)" = "1" ] && break
	sleep 2
	i=$((i + 1))
done

ZDEV=/sys/block/zram0
CUR=$(cat "$ZDEV/comp_algorithm" 2>/dev/null | tr -d ' []\r\n')

log "=== boot_completed=$(getprop sys.boot_completed) uptime=$(cut -d' ' -f1 /proc/uptime)"

# ── 1. 核对 preinit 到底被执行了没有 ──
# preinit 有 4 MiB 预算，超了会被 ksud 标 no_space 并**静默跳过**。
# 发生后唯一的现象就是"模块装了但 zram 还是原厂的"，用户完全看不出原因。
# 这里把 ksud 的状态原样记下来，省掉一轮盲猜。
if command -v ksud >/dev/null 2>&1; then
	PS=$(ksud module preinit status 2>/dev/null)
	if [ -n "$PS" ]; then
		echo "--- ksud module preinit status ---" >> "$LOG" 2>/dev/null
		printf '%s\n' "$PS" >> "$LOG" 2>/dev/null
	fi
	case "$PS" in
		*no_space*)
			log "FAIL: preinit 超 4MiB 预算被跳过（no_space）—— KO 太大，需 strip 调试段" ;;
		*unsupported*)
			log "FAIL: 当前内核不支持 preinit（需带 preinit runner 的 KernelSU）" ;;
		*bootloop*)
			log "FAIL: preinit 因连续失败开机被停用（ksud module preinit reset 可重置）" ;;
	esac
fi

# ── 2. 算法核对（只核对与兜底，不重建）──
if [ -z "$CUR" ]; then
	log "读不到 comp_algorithm（zram0 不存在？）"
elif [ "$CUR" = "$ALGO" ]; then
	log "算法正确: $CUR"
else
	DS=$(cat "$ZDEV/disksize" 2>/dev/null)
	INITSTATE=$(cat "$ZDEV/initstate" 2>/dev/null)
	log "算法不是目标值: 当前 $CUR / 目标 $ALGO (disksize=$DS initstate=$INITSTATE)"

	if [ "$INITSTATE" = "0" ] && { [ -z "$DS" ] || [ "$DS" = "0" ]; }; then
		# 设备还没初始化：直接写，无损
		if echo "$ALGO" > "$ZDEV/comp_algorithm" 2>>"$LOG"; then
			log "兜底写入成功: $(cat "$ZDEV/comp_algorithm" 2>/dev/null)"
		else
			log "WARN: 算法写入失败 —— 该 KO 可能不含 $ALGO 后端"
		fi
	else
		# 已经当 swap 在用。换算法必须重建 zram，会丢当前 swap 内容。
		# 本模块只做算法侧载，不做有损重建 —— 留给下次开机（preinit 会先钉住）。
		log "SKIP: zram0 已初始化在用，不在线重建（重启后 preinit 生效）"
	fi
fi

# ── 3. 状态快照（只读，不改任何参数）──
{
	echo "selftest: codec=$(cat $P/selftest_codec 2>/dev/null) io=$(cat $P/selftest_io 2>/dev/null)"
	echo "module_params: $(ls $P 2>/dev/null | tr '\n' ' ')"
	echo "disksize=$(cat "$ZDEV/disksize" 2>/dev/null)"
	echo "comp=$(cat "$ZDEV/comp_algorithm" 2>/dev/null)"
	echo "swap: $(grep zram /proc/swaps 2>/dev/null | tr '\t' ' ')"
	grep -E "^(enabled|refs|aliases|deltas|saved_bytes|conversion_failures|decode_failures):" \
		"$ZDEV/sddc_stat" 2>/dev/null
} >> "$LOG" 2>/dev/null

# 日志只保留最近 300 行
tail -300 "$LOG" > "$LOG.tmp" 2>/dev/null && mv "$LOG.tmp" "$LOG"

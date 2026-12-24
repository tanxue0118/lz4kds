#!/system/bin/sh
# ============================================================================
# 跑分.sh —— 测当前正在用的压缩算法，输出成绩，退出
#
# 用法：
#   sh 跑分.sh          # 默认 64 MiB 样本
#   sh 跑分.sh 128      # 自定义样本大小（MiB）
#
# 结果自己记录。侧载前跑一次记下来，侧载后再跑一次记下来，自己比。
#
# 安全：全程不碰 zram0。
#   通过 hot_add 建临时设备，在它上面测，测完 hot_remove 销毁。
#   不 mkswap、不 swapon、不 swapoff、不改任何 VM 参数。
#
# 样本为什么要混合构成：
#   lz4kds = LZ4KD + SDDC，SDDC 靠"相似页"吃饭。
#   样本若全是随机数据，SDDC 无事可做，侧载前后分数会一样。
#   所以按真实 Android 内存构成造：相似页 40% + 可压 35% + 随机 25%。
# ============================================================================
set -u

SIZE_MB="${1:-64}"
ZCTL=/sys/class/zram-control
ZSYS_PREFIX=/sys/block
ZDEV_PREFIX=/dev/block
TMPD=/data/adb/zrambench
IDX=""
HAVE_NS=0

mkdir -p "$TMPD" 2>/dev/null || { TMPD=/data/local/tmp/zrambench; mkdir -p "$TMPD" 2>/dev/null; }

cleanup () {
	[ -n "$IDX" ] || return 0
	case "$IDX" in 0|"") return 0 ;; esac
	grep -q "zram${IDX}" /proc/swaps 2>/dev/null && return 0
	echo 1 > "${ZSYS_PREFIX}/zram${IDX}/reset" 2>/dev/null
	echo "$IDX" > "$ZCTL/hot_remove" 2>/dev/null
	echo "[清理] 已销毁临时设备 zram${IDX}"
}
trap 'cleanup; rm -rf "$TMPD"; exit 130' INT TERM
trap 'cleanup; rm -rf "$TMPD"' EXIT

# ── 计时 ──
d=$(date +%s%N 2>/dev/null)
case "$d" in
	''|*[!0-9]*) HAVE_NS=0 ;;
	*) [ ${#d} -ge 19 ] && HAVE_NS=1 ;;
esac
now_us () {
	if [ "$HAVE_NS" = "1" ]; then
		date +%s%N | cut -c1-16
	else
		awk '{printf "%d", $1 * 1000000}' /proc/uptime
	fi
}

# 从 "lzo lzo-rle [lz4] zstd" 取出方括号里那个
cur_algo () { echo "$1" | sed -n 's/.*\[\([^]]*\)\].*/\1/p'; }

# ── 当前算法 ──
CUR_RAW=$(cat /sys/block/zram0/comp_algorithm 2>/dev/null)
ALGO=$(cur_algo "$CUR_RAW")
[ -z "$ALGO" ] && ALGO=$(echo "$CUR_RAW" | awk '{print $1}')

if [ -z "$ALGO" ]; then
	echo "读不到当前算法（zram0 不存在？）"
	exit 1
fi

echo "=============================================================="
echo " zram 跑分 —— 当前算法: $ALGO"
echo "=============================================================="
echo " 设备: $(getprop ro.product.device 2>/dev/null) | 内核: $(uname -r)"
echo " 样本: ${SIZE_MB} MiB"
if [ "$HAVE_NS" != "1" ]; then
	echo " 计时精度: 10ms（此内核 date 不支持纳秒，误差会偏大）"
fi
echo

# ── 建临时设备 ──
if [ ! -w "$ZCTL/hot_add" ]; then
	echo "本内核不支持 zram hot_add，无法临时建测试设备。"
	echo "（不能碰 zram0 —— 那是你正在用的 swap）"
	exit 1
fi

IDX=$(cat "$ZCTL/hot_add" 2>/dev/null)
case "$IDX" in
	''|*[!0-9]*) IDX=""; echo "hot_add 失败"; exit 1 ;;
esac
if [ "$IDX" = "0" ]; then
	echo "hot_add 返回 0（主设备），放弃"
	IDX=""; exit 1
fi

i=0
while [ ! -b "${ZDEV_PREFIX}/zram${IDX}" ] && [ $i -lt 20 ]; do
	sleep 0.1; i=$((i+1))
done
[ -b "${ZDEV_PREFIX}/zram${IDX}" ] || { echo "临时设备节点未出现"; exit 1; }

ZDEV="${ZDEV_PREFIX}/zram${IDX}"
ZSYS="${ZSYS_PREFIX}/zram${IDX}"
BYTES=$((SIZE_MB * 1024 * 1024))

# ── 造样本 ──
echo "----- 生成样本 -----"
rm -rf "$TMPD"; mkdir -p "$TMPD"
SAMPLE=$TMPD/sample.bin
BASE=$TMPD/base.bin

BASE_MB=$(( SIZE_MB * 40 / 100 )); [ "$BASE_MB" -lt 1 ] && BASE_MB=1
COMP_MB=$(( SIZE_MB * 35 / 100 )); [ "$COMP_MB" -lt 1 ] && COMP_MB=1
RND_MB=$(( SIZE_MB - BASE_MB - COMP_MB ))

# 相似页基底：用真实可压数据
: > "$BASE"
for f in /proc/kallsyms /system/framework/framework.jar /system/lib64/libc.so; do
	[ -f "$f" ] || continue
	cat "$f" >> "$BASE" 2>/dev/null
	[ "$(wc -c < "$BASE")" -ge $((BASE_MB * 1048576)) ] && break
done
# 不够就重复拼接，制造大量相同页
n=0
while [ "$(wc -c < "$BASE" 2>/dev/null || echo 0)" -lt $((BASE_MB * 1048576)) ] && [ $n -lt 20 ]; do
	cat "$BASE" > "$BASE.tmp" 2>/dev/null && mv "$BASE.tmp" "$BASE"
	n=$((n+1))
done
[ "$(wc -c < "$BASE" 2>/dev/null || echo 0)" -eq 0 ] && dd if=/dev/zero of="$BASE" bs=1M count="$BASE_MB" 2>/dev/null
head -c $((BASE_MB * 1048576)) "$BASE" > "$SAMPLE"

# 可压数据
{
	for f in /system/lib64/libart.so /system/lib64/libc.so /system/framework/framework.jar /proc/kallsyms; do
		[ -f "$f" ] && cat "$f" 2>/dev/null
	done
} 2>/dev/null | head -c $((COMP_MB * 1048576)) >> "$SAMPLE"

# 不可压
[ "$RND_MB" -gt 0 ] && dd if=/dev/urandom bs=1M count="$RND_MB" 2>/dev/null >> "$SAMPLE"

# 补齐
GOT=$(wc -c < "$SAMPLE" 2>/dev/null || echo 0)
if [ "$GOT" -lt "$BYTES" ]; then
	dd if=/dev/zero bs=1M count=$(( (BYTES - GOT + 1048575) / 1048576 )) 2>/dev/null | head -c $((BYTES - GOT)) >> "$SAMPLE"
fi
head -c "$BYTES" "$SAMPLE" > "$SAMPLE.trim" && mv "$SAMPLE.trim" "$SAMPLE"
rm -f "$BASE"
echo "  $(wc -c < "$SAMPLE") B（相似 ${BASE_MB}M / 可压 ${COMP_MB}M / 随机 ${RND_MB}M）"
echo

# ── 测 ──
echo "----- 测试 $ALGO -----"
echo 1 > "$ZSYS/reset" 2>/dev/null

if ! echo "$ALGO" > "$ZSYS/comp_algorithm" 2>/dev/null; then
	echo "该算法不被临时设备接受，无法测试"
	exit 1
fi
NOW_RAW=$(cat "$ZSYS/comp_algorithm" 2>/dev/null)
NOW=$(cur_algo "$NOW_RAW")
[ -z "$NOW" ] && NOW=$(echo "$NOW_RAW" | awk '{print $1}')
if [ "$NOW" != "$ALGO" ]; then
	echo "设置后实际是 $NOW，与预期的 $ALGO 不符"
	exit 1
fi

echo "$BYTES" > "$ZSYS/disksize" 2>/dev/null || { echo "设置容量失败"; exit 1; }

T0=$(now_us)
dd if="$SAMPLE" of="$ZDEV" bs=1M count="$SIZE_MB" conv=fsync 2>/dev/null
T1=$(now_us)

T2=$(now_us)
dd if="$ZDEV" of=/dev/null bs=1M count="$SIZE_MB" 2>/dev/null
T3=$(now_us)

ORIG=0; COMP=0
[ -r "$ZSYS/mm_stat" ] && read ORIG COMP _ < "$ZSYS/mm_stat" 2>/dev/null

COMP_US=$((T1 - T0)); DECOMP_US=$((T3 - T2))
[ "$COMP_US"   -le 0 ] && COMP_US=1
[ "$DECOMP_US" -le 0 ] && DECOMP_US=1

echo
echo "=============================================================="
echo " 成绩: $ALGO"
echo "=============================================================="
awk -v o="${ORIG:-0}" -v c="${COMP:-0}" -v b="$BYTES" -v cu="$COMP_US" -v du="$DECOMP_US" 'BEGIN{
	comp = b/1048576*1000000/cu;
	dec  = b/1048576*1000000/du;
	if (o>0 && c>0) {
		printf "  压缩比    : %.2fx\n", o/c;
		printf "  压缩后占用: %.1f MiB（原始 %.1f MiB）\n", c/1048576, o/1048576;
	} else {
		printf "  压缩比    : 读不到（mm_stat 为空）\n";
	}
	printf "  压缩速度  : %.0f MB/s\n", comp;
	printf "  解压速度  : %.0f MB/s\n", dec;
}'
echo "=============================================================="

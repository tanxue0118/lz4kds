#!/system/bin/sh
# ==============================================================================
# score.sh —— zram 压缩算法跑分
#
# 只测「当前正在使用」的算法（读 /sys/block/zram0/comp_algorithm 里的 [方括号]）。
# 脚本不替你切换算法：想测别的，自己把系统压缩算法改过去再跑一次。
#
# 全部结果直接打在终端，**不写任何文件、不留日志、不产生报告**。
# 临时样本和临时 zram 设备在结束时自动删除。
#
# 用法：
#   sh score.sh              跑分
#   sh score.sh -v           额外打印每一步原始数据
#   sh score.sh --runtime 20 每档 fio 20 秒（默认 30）
#   sh score.sh --mb 256     样本改 256 MiB（默认 512）
#   sh score.sh --no-lock    不锁 CPU/DDR（快，但分数只能横向看）
#
# 评分（4 项加权，权重和为 100）：
#   内存效率 40   physical 压缩比            标称 2.0
#   读吞吐   35   4K/8K/16K/32K 随机读均值    标称 3000/4000/5000/6000 MiB/s
#   写吞吐   15   写入 MiB/s                 标称 200 MiB/s
#   读延迟   10   4K p50                     标称 5.00 µs
#
#   得分 = 100 × 实测 / 标称        （延迟方向相反）
#   总分 = (40×内存 + 35×读 + 15×写 + 10×延迟) / 100
#
#   标称值是设计目标水平，不是某台机器实测值；嫌松紧就改下面的 NOM_*。
#
# 安全：只用 hot_add 临时 zram，不 swapoff / 不 rmmod / 不改系统 zram0；
#       结束自动恢复 CPU 与 DDR 频率、删除临时设备与样本。
# ==============================================================================

set -u
set +e

D=$(cd "$(dirname "$0")" && pwd)
PG=4096
DDR_DIR=/sys/devices/system/cpu/bus_dcvs/DDR

VERBOSE=0
DO_LOCK=1
FIO_RUNTIME=${FIO_RUNTIME:-30}
SAMPLE_MB=${SAMPLE_MB:-512}
FIO=${FIO:-}
MKCORPUS=${MKCORPUS:-}
SAMPLE_SRC=${SAMPLE_SRC:-/dev/block/zram0}
FIO_JOBS=${FIO_JOBS:-$(grep -c '^processor' /proc/cpuinfo 2>/dev/null || echo 4)}
IO_ORDERS=${IO_ORDERS:-0 1 2 3}

# 锁频目标
CPU_LITTLE_MHZ=${CPU_LITTLE_MHZ:-1552}
CPU_BIG_MHZ=${CPU_BIG_MHZ:-1689}
DDR_MTS=${DDR_MTS:-6389}

# 评分标称值（达到即 100 分）
NOM_RATIO=${NOM_RATIO:-2.0}
NOM_WRITE=${NOM_WRITE:-200}
NOM_READ_4K=${NOM_READ_4K:-3000}
NOM_READ_8K=${NOM_READ_8K:-4000}
NOM_READ_16K=${NOM_READ_16K:-5000}
NOM_READ_32K=${NOM_READ_32K:-6000}
NOM_LAT_NS=${NOM_LAT_NS:-5000}

W_PHYS=${W_PHYS:-40}
W_READ=${W_READ:-35}
W_WRITE=${W_WRITE:-15}
W_LAT=${W_LAT:-10}
SCORE_CAP=${SCORE_CAP:-300}

cpu_locked=0
ddr_locked=0
CPU_LOCK_OK=1
DDR_LOCK_OK=1
CPU_DESC=''
DDR_DESC=''
DDR_VALS=''
CPU_CHMOD_LIST=''
fio_pid=''
bench_idx=''
bench_created=0
TMPD=''

# ---------------------------------------------------------------- 输出
say()  { printf '%s\n' "$*" >&2; }
info() { [ "$VERBOSE" = "1" ] && printf '%s\n' "$*" >&2; return 0; }
part() { printf '%s' "$*" >&2; }
die()  { printf '\n错误: %s\n' "$*" >&2; cleanup; exit 1; }

# ---------------------------------------------------------------- 参数
while [ $# -gt 0 ]; do
    case "$1" in
        -v|--verbose) VERBOSE=1 ;;
        --no-lock)    DO_LOCK=0 ;;
        --runtime)    shift; FIO_RUNTIME=${1:-30} ;;
        --mb)         shift; SAMPLE_MB=${1:-512} ;;
        -h|--help)    sed -n '2,33p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *)            die "未知参数: $1（--help 看用法）" ;;
    esac
    shift
done

fsize() { wc -c < "$1" 2>/dev/null | tr -d ' \t\r\n'; }
ms_now(){ awk '{ printf "%.0f\n", $1 * 1000 }' /proc/uptime; }
sddc_val() { awk -F: -v k="$2" '$1 == k { gsub(/[ \t]/, "", $2); print $2 }' "$1" 2>/dev/null; }
zdev() { if [ -b "/dev/block/zram$1" ]; then echo "/dev/block/zram$1"; else echo "/dev/zram$1"; fi; }

# ---------------------------------------------------------------- 算法识别
detect_algo() {
    ca=/sys/block/zram0/comp_algorithm
    [ -r "$ca" ] || die "读不到 $ca —— 没有 zram0 或内核没开 comp_algorithm"
    ALGO=$(sed -n 's/.*\[\([^]]*\)\].*/\1/p' "$ca" 2>/dev/null | head -1)
    [ -n "$ALGO" ] || die "comp_algorithm 里没有 [方括号] 标记当前算法"
    AVAIL=$(cat "$ca" 2>/dev/null | tr -d '[]')
    case " $AVAIL " in
        *" $ALGO "*) : ;;
        *) die "当前算法 $ALGO 不在可用列表：$AVAIL" ;;
    esac
    info "被测算法 $ALGO；可用：$AVAIL"
}

# ---------------------------------------------------------------- CPU 锁频
pick_freq() {
    f=$1; t=$2
    if [ -r "$f" ]; then
        awk -v t="$t" 'BEGIN{best="";bd=-1}
            { for(i=1;i<=NF;i++){ d=$i-t; if(d<0)d=-d;
                if(bd<0||d<bd){bd=d;best=$i} } }
            END{print best}' "$f"
    else
        echo "$t"
    fi
}

# scaling_min_freq / scaling_max_freq 在 Android 上常是 -r--r--r--（system:system）。
# root 也写不进去，必须 chmod 644 才能写；结束 chmod 444 还原。
# 不能用 test -w 判断（root 对 -rw-r--r-- 也报可写但 SELinux 拒），
# 也不能先试写一次（预写会让内核把节点标成不可再写）。所以只 chmod，不预写。
cpu_node_writable() {
    n=$1
    [ -e "$n" ] || return 0
    if chmod 644 "$n" 2>/dev/null; then
        CPU_CHMOD_LIST="${CPU_CHMOD_LIST:-} $n"
    fi
    return 0
}

lock_cpu() {
    [ "$DO_LOCK" = "1" ] || { CPU_DESC="未锁（--no-lock）"; CPU_LOCK_OK=0; return 0; }
    cpu_locked=1
    CPU_LOCK_OK=1
    CPU_CHMOD_LIST=""
    CPU_DESC=""
    lo=$(cat /sys/devices/system/cpu/cpufreq/policy0/cpuinfo_min_freq 2>/dev/null || echo 0)
    hi=$(cat /sys/devices/system/cpu/cpufreq/policy0/cpuinfo_max_freq 2>/dev/null || echo 0)
    mid=$(((lo + hi) / 2))
    [ "$lo" = "$hi" ] && mid=$lo
    for p in /sys/devices/system/cpu/cpufreq/policy*; do
        [ -r "$p/scaling_governor" ] || continue
        cap=$(cat "$p/cpuinfo_max_freq" 2>/dev/null || echo 0)
        t=$((CPU_BIG_MHZ * 1000))
        [ "$cap" -gt "$mid" ] || t=$((CPU_LITTLE_MHZ * 1000))
        f=$(pick_freq "$p/scaling_available_frequencies" "$t")

        cpu_node_writable "$p/scaling_max_freq" || true
        cpu_node_writable "$p/scaling_min_freq" || true

        # 先放宽 max -> 抬 min -> 收 max，避免中间态 min>max 被拒
        { echo "$cap" > "$p/scaling_max_freq"; } 2>/dev/null || true
        { echo "$f"   > "$p/scaling_min_freq"; } 2>/dev/null || true
        { echo "$f"   > "$p/scaling_max_freq"; } 2>/dev/null || true

        got_min=$(cat "$p/scaling_min_freq" 2>/dev/null || echo 0)
        got_max=$(cat "$p/scaling_max_freq" 2>/dev/null || echo 0)
        cur=$(cat "$p/scaling_cur_freq" 2>/dev/null || echo 0)
        CPU_DESC="${CPU_DESC:+$CPU_DESC, }${p##*/} $((got_min/1000))-$((${got_max}/1000))MHz(实测$((cur/1000)))"
        if [ "$got_min" != "$f" ] || [ "$got_max" != "$f" ]; then
            CPU_LOCK_OK=0
        fi
        info "  ${p##*/}: gov=$(cat "$p/scaling_governor" 2>/dev/null) min=$got_min max=$got_max cur=$cur"
    done
    [ "$CPU_LOCK_OK" = "1" ] || CPU_DESC="$CPU_DESC ⚠未完全锁死"
}

restore_cpu() {
    [ "$cpu_locked" = "1" ] || return 0
    for p in /sys/devices/system/cpu/cpufreq/policy*; do
        [ -r "$p/cpuinfo_max_freq" ] || continue
        fmin=$(cat "$p/cpuinfo_min_freq" 2>/dev/null); fmax=$(cat "$p/cpuinfo_max_freq" 2>/dev/null)
        { echo "$fmax" > "$p/scaling_max_freq"; } 2>/dev/null || true
        { echo "$fmin" > "$p/scaling_min_freq"; } 2>/dev/null || true
        { echo "$fmax" > "$p/scaling_max_freq"; } 2>/dev/null || true
    done
    for n in $CPU_CHMOD_LIST; do
        chmod 444 "$n" 2>/dev/null || true
    done
    CPU_CHMOD_LIST=""
    cpu_locked=0
}

# ---------------------------------------------------------------- DDR 锁频
ddr_desc() { echo "$(($1 / 1000)) MHz (≈$(($1 * 2 / 1000)) MT/s)"; }

lock_ddr() {
    [ "$DO_LOCK" = "1" ] || { DDR_DESC="未锁（--no-lock）"; DDR_LOCK_OK=0; return 0; }
    DDR_LOCK_OK=1
    if [ ! -r "$DDR_DIR/cur_freq" ]; then
        DDR_DIR=""
        DDR_DESC="未锁（内核无 bus_dcvs/DDR）"
        DDR_LOCK_OK=0
        return 0
    fi
    target=$(pick_freq "$DDR_DIR/available_frequencies" $((DDR_MTS * 1000 / 2)))
    [ -n "$target" ] || target=$(cat "$DDR_DIR/hw_max_freq" 2>/dev/null)
    hwmax=$(cat "$DDR_DIR/hw_max_freq" 2>/dev/null)
    ddr_locked=1
    for v in "$DDR_DIR"/*/min_freq; do
        v=${v%/min_freq}
        [ -f "$v/max_freq" ] || continue
        { echo "$hwmax"  > "$v/max_freq"; } 2>/dev/null || true
        { echo "$target" > "$v/min_freq"; } 2>/dev/null || true
        { echo "$target" > "$v/max_freq"; } 2>/dev/null || true
    done
    [ -w "$DDR_DIR/boost_freq" ] && { echo "$target" > "$DDR_DIR/boost_freq"; } 2>/dev/null || true
    for f in "${DDR_DIR%/*}"/*/*/second_vote_limit; do
        [ -f "$f" ] || continue
        { echo "$target" > "$f"; } 2>/dev/null || true
    done
    sleep 0.5
    cur=$(cat "$DDR_DIR/cur_freq" 2>/dev/null || echo "$target")
    DDR_DESC="锁定 $(ddr_desc "$target")"
    [ "$cur" != "$target" ] && { DDR_DESC="锁定 $(ddr_desc "$target")，回读 $(ddr_desc "$cur")"; DDR_LOCK_OK=0; }
    info "  DDR 目标 ${target}kHz, cur=$cur"
}

restore_ddr() {
    [ "$ddr_locked" = "1" ] || return 0
    ddr_locked=0
    [ -n "$DDR_DIR" ] && [ -r "$DDR_DIR/hw_max_freq" ] || return 0
    hwmin=$(cat "$DDR_DIR/hw_min_freq" 2>/dev/null); hwmax=$(cat "$DDR_DIR/hw_max_freq" 2>/dev/null)
    for v in "$DDR_DIR"/*/min_freq; do
        v=${v%/min_freq}
        [ -f "$v/max_freq" ] || continue
        { echo "$hwmax" > "$v/max_freq"; } 2>/dev/null || true
        { echo "$hwmin" > "$v/min_freq"; } 2>/dev/null || true
        { echo "$hwmax" > "$v/max_freq"; } 2>/dev/null || true
    done
    [ -w "$DDR_DIR/boost_freq" ] && { echo "$hwmin" > "$DDR_DIR/boost_freq"; } 2>/dev/null || true
    for f in "${DDR_DIR%/*}"/*/*/second_vote_limit; do
        [ -f "$f" ] || continue
        { echo "$hwmax" > "$f"; } 2>/dev/null || true
    done
}

# 采样一次 DDR 当前频率（不上后台、不落盘）
ddr_note() {
    [ -n "$DDR_DIR" ] || return 0
    v=$(cat "$DDR_DIR/cur_freq" 2>/dev/null)
    [ -n "$v" ] && DDR_VALS="${DDR_VALS:-}$((v / 1000)) "
}

# ---------------------------------------------------------------- 清理（不留任何东西）
cleanup() {
    [ -n "${fio_pid:-}" ] && { kill "$fio_pid" 2>/dev/null || true; wait "$fio_pid" 2>/dev/null || true; fio_pid=""; }
    if [ -n "${bench_idx:-}" ] && [ -d "/sys/block/zram$bench_idx" ]; then
        { echo 1 > "/sys/block/zram$bench_idx/reset"; } 2>/dev/null || true
        if [ "${bench_created:-0}" = "1" ]; then
            { echo "$bench_idx" > /sys/class/zram-control/hot_remove; } 2>/dev/null || true
        fi
        bench_idx=""
    fi
    restore_cpu
    restore_ddr
    [ -n "${TMPD:-}" ] && [ -d "$TMPD" ] && rm -rf "$TMPD" 2>/dev/null
    TMPD=""
    [ -n "${TOOLDIR:-}" ] && [ -d "$TOOLDIR" ] && rm -rf "$TOOLDIR" 2>/dev/null
    TOOLDIR=""
}
trap 'cleanup' EXIT
trap 'cleanup; exit 130' INT TERM HUP

# ---------------------------------------------------------------- 临时目录与样本
make_tmp() {
    TMPD=${TMPDIR:-/data/local/tmp}/.zram-score-$$
    rm -rf "$TMPD" 2>/dev/null
    mkdir -p "$TMPD" 2>/dev/null || die "无法创建临时目录 $TMPD"
    SAMPLE=$TMPD/sample.bin
    info "临时目录 $TMPD（结束自动删除）"
}

export_sample() {
    [ -n "$MKCORPUS" ] && [ -x "$MKCORPUS" ] || die "缺少 mkcorpus（和 score.sh 一起发的那个文件）"
    [ -b "$SAMPLE_SRC" ] || die "$SAMPLE_SRC 不是块设备"
    want=$((SAMPLE_MB * 1024 * 1024 / PG))
    part "[样本] 从 $SAMPLE_SRC 导出 $want 页... "
    if ! out=$("$MKCORPUS" -o "$SAMPLE" -n "$want" -i "$SAMPLE_SRC" 2>&1); then
        die "mkcorpus 失败: $out"
    fi
    SAMPLE_BYTES=$(fsize "$SAMPLE")
    pages=$((SAMPLE_BYTES / PG))
    if [ "$pages" -lt 8192 ]; then
        die "只导出 $pages 页（<32 MiB）。zram0 里数据太少，先多开应用让 swap 长起来，或 --mb 调小"
    fi
    say "完成 ($((SAMPLE_BYTES / 1048576)) MiB)"
}

# ---------------------------------------------------------------- 临时 zram
reserve_zram() {
    [ -r /sys/class/zram-control/hot_add ] || die "本机不支持 zram hot_add，无法安全测分"
    bench_idx=$(cat /sys/class/zram-control/hot_add 2>/dev/null)
    bench_created=1
    case "$bench_idx" in ''|*[!0-9]*) die "hot_add 失败: $bench_idx" ;; esac
    i=0
    while [ ! -b "$(zdev "$bench_idx")" ] && [ "$i" -lt 50 ]; do sleep 0.1; i=$((i + 1)); done
    if grep -q "zram$bench_idx " /proc/swaps 2>/dev/null; then
        die "zram$bench_idx 正被用作 swap，为安全起见中止"
    fi
    info "临时设备 $(zdev "$bench_idx")"
}

wait_pending() {
    st="$1/sddc_stat"
    [ -r "$st" ] || { sleep 2; return 0; }
    p=$(sddc_val "$st" pending)
    [ -n "$p" ] || { sleep 2; return 0; }
    i=0
    while [ "$p" != "0" ] && [ "$i" -lt 120 ]; do
        part "."
        sleep 0.5; i=$((i + 1))
        p=$(sddc_val "$st" pending)
        [ -n "$p" ] || break
    done
    sleep 2
}

# fio JSON（从 stdin 解析）-> 写全局 F_BW F_IOPS F_MEAN F_P50 F_P90 F_P99 F_P999
parse_fio() {
    awk '
        /"read" : \{/  { r = 1; next }
        /"write" : \{/ { r = 0 }
        !r { next }
        { gsub(/[",]/, "") }
        $1 == "bw_bytes" { bw = $3 }
        $1 == "iops"     { iops = $3 }
        $1 == "clat_ns"  { c = 1 }
        $1 == "lat_ns"   { c = 0 }
        c && $1 == "mean"       { mean = $3 }
        c && $1 == "50.000000"  { p50 = $3 }
        c && $1 == "90.000000"  { p90 = $3 }
        c && $1 == "99.000000"  { p99 = $3 }
        c && $1 == "99.900000"  { p999 = $3 }
        END {
            if (bw == "") exit 1
            printf "%.1f %.0f %s %s %s %s %s\n", bw/1048576, iops, mean, p50, p90, p99, p999
        }'
}

# ---------------------------------------------------------------- 测量
measure() {
    sys=/sys/block/zram$bench_idx
    dev=$(zdev "$bench_idx")

    { echo 1 > "$sys/reset"; } 2>/dev/null || true
    { echo "$ALGO" > "$sys/comp_algorithm"; } 2>/dev/null \
        || die "在临时设备上设置算法 $ALGO 失败"
    { echo "$SAMPLE_BYTES" > "$sys/disksize"; } 2>/dev/null \
        || die "设置临时设备 disksize 失败"
    info "设备 $dev, disksize $SAMPLE_BYTES"

    SDDC_ENABLED=0
    [ -r "$sys/sddc_stat" ] && SDDC_ENABLED=$(sddc_val "$sys/sddc_stat" enabled)
    [ -n "$SDDC_ENABLED" ] || SDDC_ENABLED=0

    # 写
    part " 写入"
    t0=$(ms_now)
    if ! dd_out=$(dd if="$SAMPLE" of="$dev" bs=4k oflag=direct 2>&1); then
        info "dd oflag=direct 不支持，改缓冲写"
        dd_out=$(dd if="$SAMPLE" of="$dev" bs=4k 2>&1) || die "写入临时设备失败: $(echo "$dd_out" | tail -1)"
    fi
    ms=$(($(ms_now) - t0)); [ "$ms" -gt 0 ] || ms=1
    WRITE_MIB=$(awk -v b="$SAMPLE_BYTES" -v ms="$ms" 'BEGIN{printf "%.1f", b/1048576*1000/ms}')

    # 压缩比
    part " 压缩"
    wait_pending "$sys"
    mmstat=$(cat "$sys/mm_stat" 2>/dev/null) || die "读不到临时设备 mm_stat"
    set -- $mmstat
    ORIG=$1; COMPR=$2; MEMUSED=$3
    [ "${ORIG:-0}" -gt 0 ] || die "mm_stat 首列为 0，写入没进 zram"
    PAYLOAD=$(awk -v a="$ORIG" -v b="$COMPR" 'BEGIN{printf "%.4f", (b>0? a/b:0)}')
    PHYS=$(awk -v a="$ORIG" -v b="$MEMUSED" 'BEGIN{printf "%.4f", (b>0? a/b:0)}')
    SAVED=$(awk -v a="$ORIG" -v b="$MEMUSED" 'BEGIN{printf "%.1f", (a-b)/1048576}')
    info "payload=$PAYLOAD phys=$PHYS 写=${WRITE_MIB}MiB/s 省=${SAVED}MiB"

    # 读（fio 结果只在内存里，不落盘）
    for o in $IO_ORDERS; do
        bs=$((4 << o))k
        part " $((4 << o))K"
        json=$("$FIO" --readonly --name=randread --filename="$dev" --direct=1 \
                --rw=randread --ioengine=psync --randrepeat=0 --bs="$bs" \
                --numjobs="$FIO_JOBS" --iodepth=1 --group_reporting=1 \
                --time_based=1 --runtime="$FIO_RUNTIME" \
                --output-format=json 2>/dev/null) \
            || die "fio 失败（bs=$bs）"
        vals=$(printf '%s' "$json" | parse_fio) || die "fio 输出解析失败（bs=$bs）"
        set -- $vals
        eval "READ_$o=\$1"; eval "P50_$o=\$4"
        ddr_note
        info "  $((4 << o))K: $1 MiB/s, p50 $4 ns"
        [ "$o" != "3" ] && sleep 1
    done

    { echo 1 > "$sys/reset"; } 2>/dev/null || true
}

# ---------------------------------------------------------------- 打分
compute_score() {
    RAW=$(awk -v w_phys="$W_PHYS" -v w_read="$W_READ" -v w_write="$W_WRITE" -v w_lat="$W_LAT" \
              -v cap="$SCORE_CAP" \
              -v nr="$NOM_RATIO" -v nw="$NOM_WRITE" -v nl="$NOM_LAT_NS" \
              -v n4="$NOM_READ_4K" -v n8="$NOM_READ_8K" -v n16="$NOM_READ_16K" -v n32="$NOM_READ_32K" \
              -v phys="${PHYS:-0}" -v write="${WRITE_MIB:-0}" -v lat="${P50_0:-0}" \
              -v s4="${READ_0:-0}" -v s8="${READ_1:-0}" -v s16="${READ_2:-0}" -v s32="${READ_3:-0}" \
        'function hi(v, n) { if (n <= 0 || v <= 0) return 0; s = 100*v/n; return s > cap ? cap : s }
         function lo(v, n) { if (n <= 0 || v <= 0) return 0; s = 100*n/v; return s > cap ? cap : s }
         BEGIN {
            sp = hi(phys + 0, nr + 0)
            sw = hi(write + 0, nw + 0)
            sl = lo(lat + 0, nl + 0)
            n = 0; sr = 0
            if (s4  + 0 > 0) { sr += hi(s4  + 0, n4  + 0); n++ }
            if (s8  + 0 > 0) { sr += hi(s8  + 0, n8  + 0); n++ }
            if (s16 + 0 > 0) { sr += hi(s16 + 0, n16 + 0); n++ }
            if (s32 + 0 > 0) { sr += hi(s32 + 0, n32 + 0); n++ }
            if (n > 0) sr = sr / n
            total = (w_phys*sp + w_read*sr + w_write*sw + w_lat*sl) / 100
            printf "%.1f %.1f %.1f %.1f %.1f\n", total, sp, sr, sw, sl
         }')
    set -- $RAW
    TOTAL=$1; S_PHYS=$2; S_READ=$3; S_WRITE=$4; S_LAT=$5
}

# ---------------------------------------------------------------- 报告（只打终端）
print_report() {
    ddr_seen=''
    if [ -n "$DDR_VALS" ]; then
        ddr_seen=$(echo "$DDR_VALS" | awk '{ n=0; for(i=1;i<=NF;i++){ if(!(i>1&&$i==$(i-1))) a[++n]=$i }
            if (n==1) print a[1]; else { printf "%s", a[1]; for(j=2;j<=n;j++) printf "/%s", a[j] } }')
    fi

    say ""
    say "╔══════════════════════════════════════════════════════════════════╗"
    say "║  zram 跑分                                                       ║"
    say "╚══════════════════════════════════════════════════════════════════╝"
    say ""
    say "算法    $ALGO$([ "$SDDC_ENABLED" = "1" ] && echo '  (SDDC 已启用)')"
    say "内核    $(uname -r 2>/dev/null)"
    say "设备    $(getprop ro.product.device 2>/dev/null) / $(getprop ro.product.model 2>/dev/null)"
    say "样本    $((SAMPLE_BYTES / 1048576)) MiB"
    say "CPU     $CPU_DESC"
    say "DDR     $DDR_DESC$([ -n "$ddr_seen" ] && echo "（fio 期间 $ddr_seen MHz）")"
    say "fio     随机读 psync direct, ${FIO_JOBS} jobs, 每档 ${FIO_RUNTIME}s"
    if [ "$CPU_LOCK_OK" != "1" ] || [ "$DDR_LOCK_OK" != "1" ]; then
        say ""
        say "⚠ 锁频不完整，本轮分数仅供本次参考（不要和别的时段比）"
    fi
    say ""
    printf '%-24s %16s %10s %8s\n' "指标" "实测" "标称" "得分" >&2
    printf '%-24s %16s %10s %8s\n' "──────────────────────" "──────────────" "────────" "──────" >&2
    printf '%-24s %16s %10s %8s\n' "物理压缩比" "$PHYS" "$NOM_RATIO" "$S_PHYS" >&2
    printf '%-24s %16s %10s %8s\n' "有效压缩比(payload)" "$PAYLOAD" "—" "—" >&2
    printf '%-24s %16s %10s %8s\n' "每 ${SAMPLE_MB}MiB 省下" "${SAVED} MiB" "—" "—" >&2
    printf '%-24s %16s %10s %8s\n' "写入吞吐" "${WRITE_MIB} MiB/s" "$NOM_WRITE" "$S_WRITE" >&2
    for o in $IO_ORDERS; do
        eval "rv=\$READ_$o"
        case $o in
            0) nn=$NOM_READ_4K;  sc=$(awk -v v="${rv:-0}" -v n="$NOM_READ_4K" -v c="$SCORE_CAP" 'BEGIN{s=n>0&&v>0?100*v/n:0; print (s>c?c:s)}') ;;
            1) nn=$NOM_READ_8K;  sc=$(awk -v v="${rv:-0}" -v n="$NOM_READ_8K" -v c="$SCORE_CAP" 'BEGIN{s=n>0&&v>0?100*v/n:0; print (s>c?c:s)}') ;;
            2) nn=$NOM_READ_16K; sc=$(awk -v v="${rv:-0}" -v n="$NOM_READ_16K" -v c="$SCORE_CAP" 'BEGIN{s=n>0&&v>0?100*v/n:0; print (s>c?c:s)}') ;;
            3) nn=$NOM_READ_32K; sc=$(awk -v v="${rv:-0}" -v n="$NOM_READ_32K" -v c="$SCORE_CAP" 'BEGIN{s=n>0&&v>0?100*v/n:0; print (s>c?c:s)}') ;;
        esac
        printf '%-24s %16s %10s %8s\n' "读 $((4 << o))K 吞吐" "${rv:-—} MiB/s" "$nn" "$(awk -v x="$sc" 'BEGIN{printf "%.1f", x}')" >&2
    done
    for o in $IO_ORDERS; do
        eval "pv=\$P50_$o"
        printf '%-24s %16s %10s %8s\n' "读 $((4 << o))K 延迟 p50" \
            "$(awk -v n="${pv:-0}" 'BEGIN{printf "%.2f µs", n/1000}')" "—" "—" >&2
    done
    printf '%-24s %16s %10s %8s\n' "4K 延迟(越低越好)" \
        "$(awk -v n="${P50_0:-0}" 'BEGIN{printf "%.2f µs", n/1000}')" \
        "$(awk -v n="$NOM_LAT_NS" 'BEGIN{printf "%.2f µs", n/1000}')" "$S_LAT" >&2
    say ""
    say "────────────────────── 加权总分 ──────────────────────────────────"
    printf '%-28s %6s %9s %10s\n' "维度" "权重" "得分" "贡献" >&2
    printf '%-28s %6s %9s %10s\n' "────────────────────────────" "──────" "────────" "─────────" >&2
    printf '%-28s %6s %9s %10s\n' "内存效率（压缩比）" "$W_PHYS" "$S_PHYS" \
        "$(awk -v w="$W_PHYS" -v s="$S_PHYS" 'BEGIN{printf "%.1f", w*s/100}')" >&2
    printf '%-28s %6s %9s %10s\n' "读吞吐" "$W_READ" "$S_READ" \
        "$(awk -v w="$W_READ" -v s="$S_READ" 'BEGIN{printf "%.1f", w*s/100}')" >&2
    printf '%-28s %6s %9s %10s\n' "写吞吐" "$W_WRITE" "$S_WRITE" \
        "$(awk -v w="$W_WRITE" -v s="$S_WRITE" 'BEGIN{printf "%.1f", w*s/100}')" >&2
    printf '%-28s %6s %9s %10s\n' "4K 延迟" "$W_LAT" "$S_LAT" \
        "$(awk -v w="$W_LAT" -v s="$S_LAT" 'BEGIN{printf "%.1f", w*s/100}')" >&2
    say "──────────────────────────────────────────────────────────────────"
    say ""
    printf '\n  总分  %s\n\n' "$TOTAL" >&2
    say "  每项「标称」= 该项 100 分（设计目标，不是某台机器实测）。"
    say "  同一台设备比总分有意义；看单项分找短板。"
    say ""
}

# ---------------------------------------------------------------- 找依赖
# score.sh 需要 fio 与 mkcorpus。
#
# 只看两个地方：脚本所在目录，和它的上一层。
#   1) score.sh 与 fio 同层
#   2) score.sh 与 bin/ 同层，fio 在 bin/ 里
#   3) 在子目录里跑，bin/ 在上一层
# 每一层都看 bin/<name> 和 <name>，命中即用。不再往上找更多层、也不全盘搜。
#
# 另外：解压工具经常丢可执行位，所以找到文件后先补 chmod +x 再用，
# 避免出现“文件明明在旁边却说缺 fio”。
find_tool() {
    name=$1
    dir=$D
    depth=0
    while [ "$depth" -le 1 ]; do
        for p in "$dir/bin/$name" "$dir/$name"; do
            [ -f "$p" ] || continue
            [ -x "$p" ] || chmod +x "$p" 2>/dev/null || true
            if [ -x "$p" ]; then
                printf '%s\n' "$p"
                return 0
            fi
            # 原地补不上权限（只读挂载等），复制到可写目录再补
            if [ -n "${TOOLDIR:-}" ]; then
                mkdir -p "$TOOLDIR" 2>/dev/null
                cp "$p" "$TOOLDIR/$name" 2>/dev/null \
                    && chmod +x "$TOOLDIR/$name" 2>/dev/null \
                    && [ -x "$TOOLDIR/$name" ] && printf '%s\n' "$TOOLDIR/$name" && return 0
            fi
        done
        # 到根目录就停
        [ "$dir" = "/" ] && break
        parent=$(dirname "$dir")
        [ "$parent" = "$dir" ] && break
        dir=$parent
        depth=$((depth + 1))
    done

    # 最后看 PATH
    p=$(command -v "$name" 2>/dev/null)
    [ -n "$p" ] && [ -x "$p" ] && printf '%s\n' "$p" && return 0
    return 1
}

# 兜底复制目录：原地补可执行位失败时用
TOOLDIR=${TMPDIR:-/data/local/tmp}/.zram-score-tools-$$
FIO=$(find_tool fio) || FIO=""
MKCORPUS=$(find_tool mkcorpus) || MKCORPUS=""

if [ -z "$FIO" ] || [ -z "$MKCORPUS" ]; then
    say ""
    say "找不到跑分需要的文件。"
    [ -z "$FIO" ] && say "  缺 fio"
    [ -z "$MKCORPUS" ] && say "  缺 mkcorpus"
    say ""
    say "score.sh 要和 fio、mkcorpus 放一起。压缩包解开后应该是："
    say "    zram-score/score.sh"
    say "    zram-score/fio"
    say "    zram-score/mkcorpus"
    say ""
    say "脚本现在的位置：$D"
    say "这个目录里实际有："
    ls -la "$D" 2>/dev/null | sed 's/^/    /' >&2
    say ""
    say "如果 fio / mkcorpus 在别的目录，两种修法任选："
    say "  1) cp /path/to/fio /path/to/mkcorpus \"$D/\""
    say "  2) FIO=/path/to/fio MKCORPUS=/path/to/mkcorpus sh score.sh"
    say ""
    die "缺少必要文件，无法继续"
fi
info "fio=$FIO"
info "mkcorpus=$MKCORPUS"

detect_algo
say ""
say "══ zram 跑分 ══"
say "算法  $ALGO"

lock_cpu
lock_ddr
make_tmp
export_sample
reserve_zram

part "[测量]"
measure
say ""

compute_score
print_report

# 结尾主动清理一次，确保终端返回后什么都没留下
cleanup
exit 0

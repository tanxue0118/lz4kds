#!/usr/bin/env bash
# 真跑 service.sh：把 /sys/block/zram0 换成临时目录（用 sed 改副本，不动模板）
set -u
cd "$(dirname "$0")/.." || exit 1
T=/tmp/svc_$$; rm -rf "$T"; mkdir -p "$T/mod" "$T/sys/zram0" "$T/params"

cp 模块模板/一加/service.sh "$T/mod/service.sh"
printf 'lz4kds\n' > "$T/mod/algo"

# 伪造 sysfs
printf 'lz4 lz4kds lzo-rle [lz4] ' > "$T/sys/zram0/comp_algorithm"
printf '0\n' > "$T/sys/zram0/disksize"
printf '0\n' > "$T/sys/zram0/initstate"
cat > "$T/sys/zram0/sddc_stat" <<'EOF'
enabled: 1
refs: 0
aliases: 0
deltas: 0
saved_bytes: 0
conversion_failures: 0
decode_failures: 0
EOF
printf '0\n' > "$T/params/selftest_codec"
printf '0\n' > "$T/params/selftest_io"

# 把脚本里的绝对路径换成本地，并让 boot_completed 立即为 1
sed -i \
  -e "s#/sys/block/zram0#$T/sys/zram0#g" \
  -e "s#/sys/module/oplus_bsp_hybridswap_zram/parameters#$T/params#g" \
  -e "s#getprop sys.boot_completed 2>/dev/null#echo 1 #g" \
  "$T/mod/service.sh"

echo "=== 跑 service.sh（模拟：厂商已把算法降级成 lz4，zram 未初始化）==="
sh "$T/mod/service.sh" 2>&1 | sed 's/^/  /'

echo
echo "=== 写回后的 comp_algorithm ==="
cat "$T/sys/zram0/comp_algorithm" | sed 's/^/  /'
echo
echo "=== selftest.log ==="
cat "$T/mod/selftest.log" 2>/dev/null | sed 's/^/  /'
echo
echo "=== 语法 ==="
sh -n "$T/mod/service.sh" && echo "  OK"

# 第二个场景：已初始化在用，应 SKIP 而不是乱写
echo
echo "=== 场景2：zram 已当 swap 在用（initstate=1, disksize 非 0）==="
printf 'lz4 lz4kds [lz4] ' > "$T/sys/zram0/comp_algorithm"
printf '9663676416\n' > "$T/sys/zram0/disksize"
printf '1\n' > "$T/sys/zram0/initstate"
: > "$T/mod/selftest.log"
sh "$T/mod/service.sh" 2>&1 | sed 's/^/  /'
echo "  comp_algorithm 未被改写: $(cat "$T/sys/zram0/comp_algorithm")"
grep -q "SKIP" "$T/mod/selftest.log" && echo "  ✓ 正确跳过（未在线重建）" || echo "  ✗ 没跳过"

rm -rf "$T"

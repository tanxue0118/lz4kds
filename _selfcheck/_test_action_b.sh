#!/usr/bin/env bash
# 验证 action.sh 在 B 代（带 wb_* 键）下也能正确显示
set -u
cd "$(dirname "$0")/.." || exit 1
T=/tmp/actb_$$; rm -rf "$T"; mkdir -p "$T/mod" "$T/sys/zram0" "$T/params"
cp 模块模板/一加/action.sh "$T/mod/"
printf 'lz4 lz4kd [lz4kds] ' > "$T/sys/zram0/comp_algorithm"
printf '17179869184\n' > "$T/sys/zram0/disksize"   # 16 GiB，验 32 位溢出
printf '1\n' > "$T/sys/zram0/initstate"
cat > "$T/sys/zram0/sddc_stat" <<'EOF'
enabled: 1
queued: 9000
refs: 2481
aliases: 69
deltas: 42
saved_bytes: 213909504
saved_bytes_total: 400000000
wb_deltas: 17
wb_delta_bytes: 8192
wb_aliases: 5
wb_alias_bytes: 4096
conversion_failures: 0
decode_failures: 0
EOF
printf 'lz4kds\n' > "$T/mod/algo"
printf 'id=lz4kds_sidecar\nversion=1.0-B\n' > "$T/mod/module.prop"
: > "$T/params_dir"
sed -i -e "s#/sys/block/zram0#$T/sys/zram0#g" \
       -e "s#/sys/module/oplus_bsp_hybridswap_zram/parameters#$T/params#g" \
       -e "s#/proc/modules#$T/modules.txt#g" \
       -e "s#/proc/swaps#$T/swaps.txt#g" "$T/mod/action.sh"
# B 代：无 selftest 参数
printf 'oplus_bsp_hybridswap_zram 3054688 0 - Live 0x0\noplus_bsp_zsmalloc 51144 1 - Live 0x0\n' > "$T/modules.txt"
printf 'Filename Type Size Used Priority\n' > "$T/swaps.txt"

echo "=== B 代场景（16 GiB + wb_* 键 + 无 selftest 参数）==="
sh "$T/mod/action.sh" 2>&1 | sed 's/^/  /'

echo
echo "=== 断言 ==="
OUT=$(sh "$T/mod/action.sh" 2>&1)
echo "$OUT" | grep -q '16384 MiB' && echo "  ✓ 16 GiB 换算正确（32 位溢出已避开）" || echo "  ✗ 换算错"
echo "$OUT" | grep -q 'wb_deltas' && echo "  ✓ B 代回写统计已显示" || echo "  ✗ 回写统计缺失"
echo "$OUT" | grep -q '该 KO 无 selftest 参数' && echo "  ✓ 正确说明 B 代无 selftest" || echo "  ✗ 提示不对"
rm -rf "$T"

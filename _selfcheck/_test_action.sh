#!/usr/bin/env bash
cd "$(dirname "$0")/.." || exit 1
echo "=== 模板语法 ==="
for f in 模块模板/一加/action.sh 模块模板/一加/service.sh 模块模板/一加/customize.sh \
         模块模板/一加/uninstall.sh 模块模板/一加/preinit/preinit.conf \
         模块模板/小米/customize.sh 模块模板/小米/post-fs-data.sh \
         模块模板/小米/service.sh 模块模板/小米/uninstall.sh tools/repack.sh; do
  printf '  %-42s ' "$f"
  if sh -n "$f" 2>/dev/null; then echo OK; else echo FAIL; fi
done

echo
echo "=== action.sh 试跑（假 sysfs）==="
T=/tmp/act_$$; rm -rf "$T"; mkdir -p "$T/mod" "$T/sys/zram0" "$T/params"
cp 模块模板/一加/action.sh "$T/mod/"
printf 'lz4kds lz4 [lz4kds] ' > "$T/sys/zram0/comp_algorithm"
printf '9663676416\n' > "$T/sys/zram0/disksize"
printf '1\n' > "$T/sys/zram0/initstate"
cat > "$T/sys/zram0/sddc_stat" <<'EOF'
enabled: 1
refs: 1234
aliases: 69
deltas: 42
saved_bytes: 213909504
conversion_failures: 0
decode_failures: 0
EOF
printf '0\n' > "$T/params/selftest_codec"
printf '0\n' > "$T/params/selftest_io"
printf 'lz4kds\n' > "$T/mod/algo"
printf 'id=lz4kds_sidecar\nversion=1.0-test\n' > "$T/mod/module.prop"

sed -i \
  -e "s#/sys/block/zram0#$T/sys/zram0#g" \
  -e "s#/sys/module/oplus_bsp_hybridswap_zram/parameters#$T/params#g" \
  -e "s#/proc/modules#$T/modules.txt#g" \
  -e "s#/proc/swaps#$T/swaps.txt#g" \
  "$T/mod/action.sh"
printf 'oplus_bsp_hybridswap_zram 3054688 0 - Live 0x0\noplus_bsp_zsmalloc 51144 1 - Live 0x0\n' > "$T/modules.txt"
printf 'Filename Type Size Used Priority\n/dev/block/zram0 partition 9437184 1048576 -2\n' > "$T/swaps.txt"

sh "$T/mod/action.sh" 2>&1 | sed 's/^/  /'
rm -rf "$T"

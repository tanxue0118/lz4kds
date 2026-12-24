#!/usr/bin/env bash
# 用假目录模拟 xiaomi post-fs-data.sh 的门禁链（不 insmod，只验判断顺序）
set -u
cd "$(dirname "$0")/.." || exit 1
T=/tmp/pfd_$$; rm -rf "$T"; mkdir -p "$T/mod/stock" "$T/sys/zram0/holders"
cp 模块模板/小米/post-fs-data.sh "$T/mod/post-fs-data.sh"

printf '0\n' > "$T/mod/data/../zram.ko" 2>/dev/null || true
printf 'dummy-ours\n' > "$T/mod/zram.ko"
printf 'dummy-stock\n' > "$T/mod/stock/zram.ko"
printf 'dummy-zsm\n'   > "$T/mod/stock/zsmalloc.ko"
sha256sum "$T/mod/zram.ko" | awk '{print $1}' > "$T/mod/zram.ko.sha256"
printf '0\n' > "$T/sys/zram0/disksize"
printf '0\n' > "$T/sys/zram0/initstate"

echo "=== 场景A：正常条件（除 insmod 外全过）==="
sed -i \
  -e "s#/sys/block/zram0#$T/sys/zram0#g" \
  -e "s#getprop ro.boot.bootreason 2>/dev/null#echo '' #" \
  -e "s#getprop ro.product.device 2>/dev/null#echo mockdev #" \
  -e "s#/proc/sys/kernel/random/boot_id#/tmp/bid_$$#g" \
  -e "s#grep -q '^zram ' /proc/modules#true #" \
  -e "s#grep -q '^zsmalloc ' /proc/modules#true #" \
  -e "s#grep -q 'zram' /proc/swaps#false #" \
  -e "s#insmod #echo [DRY-RUN insmod] #g" \
  -e "s#rmmod zram#echo [DRY-RUN rmmod] zram#g" \
  "$T/mod/post-fs-data.sh"
printf 'bid-test-1\n' > /tmp/bid_$$
sh -n "$T/mod/post-fs-data.sh" && echo "  语法 OK"
sh "$T/mod/post-fs-data.sh" 2>&1 | sed 's/^/  /'
echo "  --- load.log ---"
cat "$T/mod/load.log" 2>/dev/null | sed 's/^/    /'

echo
echo "=== 场景B：KO sha256 被篡改（应拒绝加载）==="
printf 'corrupted\n' > "$T/mod/zram.ko"
: > "$T/mod/load.log"
sh "$T/mod/post-fs-data.sh" 2>&1 | sed 's/^/  /'
grep -q "sha256 不匹配" "$T/mod/load.log" && echo "  ✓ 正确拒绝" || echo "  ✗ 没拒绝"
echo "  --- load.log ---"
cat "$T/mod/load.log" | sed 's/^/    /'

echo
echo "=== 场景C：zram0 已被初始化（应拒绝热替换）==="
sha256sum <(printf 'dummy-ours\n') 2>/dev/null | awk '{print $1}' > /dev/null
printf 'dummy-ours\n' > "$T/mod/zram.ko"
sha256sum "$T/mod/zram.ko" | awk '{print $1}' > "$T/mod/zram.ko.sha256"
printf '9663676416\n' > "$T/sys/zram0/disksize"
printf '1\n' > "$T/sys/zram0/initstate"
: > "$T/mod/load.log"
sh "$T/mod/post-fs-data.sh" 2>&1 | sed 's/^/  /'
grep -q "拒绝热替换" "$T/mod/load.log" && echo "  ✓ 正确拒绝" || echo "  ✗ 没拒绝"
cat "$T/mod/load.log" | sed 's/^/    /'

echo
echo "=== 场景D：safe_mode 存在（应跳过）==="
mkdir -p "$T/mod/data"; touch "$T/mod/data/safe_mode"
: > "$T/mod/load.log"
sh "$T/mod/post-fs-data.sh" 2>&1 | sed 's/^/  /'
grep -q "safe_mode 存在" "$T/mod/load.log" && echo "  ✓ 正确跳过" || echo "  ✗ 没跳过"

rm -rf "$T" /tmp/bid_$$

#!/system/bin/sh
# check_ksymtab.sh — 判断自编 zram.ko 需要的符号是否被当前内核导出
# 全程只读，不改任何东西。root 执行。

set -u

SYMS='__flush_workqueue __mutex_init __xa_erase __xa_insert _find_first_bit _find_next_bit
alloc_workqueue bcmp bio_chain bitmap_free bitmap_zalloc destroy_workqueue
ida_alloc_range ida_destroy ida_free sort submit_bio_wait xa_find xa_find_after
xas_load xas_store'

if [ "$(id -u 2>/dev/null)" != "0" ]; then
	echo "需要 root：su -c 'sh $0'"
	exit 1
fi

echo "kernel=$(uname -r)"
echo "page_size=$(getconf PAGE_SIZE)"
echo

# kallsyms 里导出符号表现为 __ksymtab_<name> 与 __ksymtab_strings 内的名字
KS=$(mktemp /data/local/tmp/ksym.XXXXXX 2>/dev/null) || KS=/data/local/tmp/ksym.txt
cat /proc/kallsyms > "$KS" 2>/dev/null
echo "kallsyms_entries=$(wc -l < "$KS")"
echo

printf '%-22s %-8s %-8s\n' SYMBOL EXPORTED PRESENT
echo '--------------------------------------------'
missing=0
for s in $SYMS; do
	if grep -q "__ksymtab_${s}\$" "$KS" 2>/dev/null; then exp=YES; else exp=no; fi
	if grep -q " ${s}\$" "$KS" 2>/dev/null; then pre=YES; else pre=no; fi
	[ "$exp" = "no" ] && missing=$((missing + 1))
	printf '%-22s %-8s %-8s\n' "$s" "$exp" "$pre"
done
rm -f "$KS"

echo
echo "未导出的符号数: $missing"
echo

# 内核是否裁剪未使用导出符号
for cfg in /proc/config.gz; do
	[ -r "$cfg" ] || continue
	zcat "$cfg" 2>/dev/null | grep -E 'CONFIG_(TRIM_UNUSED_KSYMS|UNUSED_KSYMS_WHITELIST|MODVERSIONS|MODULE_SIG|MODULE_SIG_FORCE|MODULE_SIG_ALL)=' \
		|| echo "$cfg 无相关项"
done
if [ ! -r /proc/config.gz ]; then
	echo "无 /proc/config.gz，尝试从 /boot 或 device tree 读 CONFIG_IKCONFIG"
fi

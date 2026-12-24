#!/system/bin/sh
# 模块状态自检 —— 可直接在终端跑，也用于 KernelSU 的「操作」按钮
#
# 回答三件事：KO 起了吗？算法钉住了吗？SDDC 真的在工作吗？
# 借鉴 zram-lkm 的 action.sh 思路：不依赖 dmesg（部分厂商内核读不到），
# 只读 /proc 与 /sys 这类总是可读的节点。

MODDIR=${0%/*}
[ "$MODDIR" = "$0" ] && MODDIR=/data/adb/modules/lz4kds_sidecar
P=/sys/module/oplus_bsp_hybridswap_zram/parameters
Z=/sys/block/zram0

echo "===== LZ4KDS 侧载状态 ====="
echo "内核     : $(uname -r)"
echo "模块版本 : $(grep -m1 '^version=' "$MODDIR/module.prop" 2>/dev/null | cut -d= -f2)"
echo "目标算法 : $(cat "$MODDIR/algo" 2>/dev/null | tr -d ' \r\n')"
echo

echo "----- 1. KO 是否加载 -----"
if grep -q '^oplus_bsp_hybridswap_zram ' /proc/modules 2>/dev/null; then
	echo "  [OK]   oplus_bsp_hybridswap_zram 已加载"
	# 参数表能反映编进去的是哪一代（A 代有 zram_algo，B 代没有）
	echo "  参数   : $(ls $P 2>/dev/null | tr '\n' ' ')"
else
	echo "  [FAIL] oplus_bsp_hybridswap_zram 未加载 —— 模块没生效"
	echo "         查: cat $MODDIR/selftest.log / dmesg | grep ksu_preinit"
fi
grep -q '^oplus_bsp_zsmalloc ' /proc/modules 2>/dev/null \
	&& echo "  [OK]   oplus_bsp_zsmalloc 已加载（hybridswap 的 zs_*_oplus 依赖）" \
	|| echo "  [WARN] oplus_bsp_zsmalloc 未加载"
echo

echo "----- 2. 算法 -----"
CUR=$(cat $Z/comp_algorithm 2>/dev/null)
TGT=$(cat "$MODDIR/algo" 2>/dev/null | tr -d ' \r\n')
echo "  当前   : $CUR"
case "$CUR" in
	*"[$TGT]"*) echo "  [OK]   目标算法 $TGT 已生效" ;;
	*)
		if [ -z "$CUR" ]; then
			echo "  [WARN] 读不到 comp_algorithm（zram0 不存在）"
		else
			echo "  [FAIL] 未在 $TGT 上 —— 被厂商脚本降级，或 KO 不含该后端"
		fi
		;;
esac
echo

echo "----- 3. zram 运行状态 -----"
DS=$(cat $Z/disksize 2>/dev/null)
if [ -n "$DS" ] && [ "$DS" != "0" ]; then
	# mksh 的 $(( )) 是 32 位，容量字节数会溢出，必须用 awk
	echo "  disksize: $DS B ($(awk -v d="$DS" 'BEGIN{printf "%.0f", d/1048576}') MiB)"
else
	echo "  disksize: ${DS:-不可读}（0 = 还没被系统配置）"
fi
echo "  initstate: $(cat $Z/initstate 2>/dev/null)"
SW=$(grep zram $Z/../zram0/../zram0 2>/dev/null); :
if grep -q zram /proc/swaps 2>/dev/null; then
	echo "  swap   : $(grep zram /proc/swaps | tr '\t' ' ')"
else
	echo "  swap   : zram 不在 /proc/swaps（没当 swap 用）"
fi
echo

echo "----- 4. SDDC 是否真的在工作 -----"
if [ -r $Z/sddc_stat ]; then
	S=$(cat $Z/sddc_stat 2>/dev/null)
	# 两代共有的键，一定能读到
	echo "$S" | grep -E '^(enabled|refs|aliases|deltas|saved_bytes|conversion_failures|decode_failures):' | sed 's/^/  /'
	# B 代（一加 13 系 Crystal 驱动）额外有回写统计，有就一并显示
	WB=$(echo "$S" | grep -E '^(wb_deltas|wb_aliases|wb_delta_bytes|wb_alias_bytes):')
	[ -n "$WB" ] && { echo "  -- 回写统计（B 代才有）--"; echo "$WB" | sed 's/^/  /'; }
	EN=$(echo "$S" | sed -n 's/^enabled: *//p')
	DF=$(echo "$S" | sed -n 's/^decode_failures: *//p')
	if [ "$EN" = "0" ]; then
		echo "  [WARN] SDDC 未启用 —— 只是普通 lz4kd 单页压缩"
	fi
	case "$DF" in
		""|0) : ;;
		*) echo "  [FAIL] decode_failures=$DF —— 有解码失败，数据可能损坏，建议禁用模块" ;;
	esac
else
	echo "  [--]   无 sddc_stat 节点（该 KO 不带 SDDC，或 zram0 不存在）"
fi
echo

echo "----- 5. 自检参数（A 代 KO 才有）-----"
if [ -e $P/selftest_codec ]; then
	echo "  selftest_codec: $(cat $P/selftest_codec 2>/dev/null)  (0=通过)"
	echo "  selftest_io   : $(cat $P/selftest_io 2>/dev/null)  (0=通过)"
else
	echo "  [--]   该 KO 无 selftest 参数（一加 13 系 KO 就没导出）"
fi
echo

echo "----- 6. 最近日志 -----"
tail -15 "$MODDIR/selftest.log" 2>/dev/null || echo "  (无日志)"

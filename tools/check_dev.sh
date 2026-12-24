#!/usr/bin/env bash
# ============================================================================
# check_dev.sh —— 在一加/OPPO 设备上判断「能不能用 ACK 编的标准 zram.ko」
#
# 用法（手机上跑，需要 root）：
#   adb push check_dev.sh /data/local/tmp/ && adb shell su -c 'sh /data/local/tmp/check_dev.sh'
#
# 或直接复制内容到手机的终端里跑。
#
# 全程只读，不写任何分区、不动 zram。
# ============================================================================
K=/proc/kallsyms

echo "=============================================="
echo " 设备能否替换为标准 zram.ko —— 判据检查"
echo "=============================================="
echo "内核: $(uname -r)"
echo "设备: $(getprop ro.product.device) / $(getprop ro.product.model)"
echo

# ── ① zram 是模块还是内建 ──
echo "----- ① CONFIG_ZRAM 形态 -----"
if [ -f /proc/config.gz ]; then
	ZR=$(zcat /proc/config.gz 2>/dev/null | grep -E '^CONFIG_ZRAM=')
	echo "  $ZR"
elif [ -f "/boot/config-$(uname -r)" ]; then
	echo "  $(grep -E '^CONFIG_ZRAM=' "/boot/config-$(uname -r)" 2>/dev/null)"
else
	echo "  读不到 config.gz，改看实际模块："
	if ls /vendor/lib/modules/ 2>/dev/null | grep -q zram; then
		echo "  /vendor/lib/modules 下有 zram 相关 KO → 大概率是 m"
	fi
fi
echo "  说明：必须 CONFIG_ZRAM=m。y 的话驱动编进内核，无法替换。"
echo

# ── ② 原厂加载的是什么驱动 ──
echo "----- ② 当前加载的 zram 驱动 -----"
if grep -q '^oplus_bsp_hybridswap_zram ' /proc/modules 2>/dev/null; then
	echo "  oplus_bsp_hybridswap_zram（OPPO 私有驱动）已加载"
	OPLUS=1
elif grep -q '^zram ' /proc/modules 2>/dev/null; then
	echo "  zram（标准驱动）已加载"
	OPLUS=0
else
	echo "  zram 未加载（可能还没到 zram 初始化阶段）"
	OPLUS="?"
fi
ls -la /vendor/lib/modules/*zram* /vendor_dlkm/lib/modules/*zram* /system_dlkm/lib/modules/*zram* 2>/dev/null | sed 's/^/    /'
echo

# ── ③ 关键：标准 zs_* 有没有导出 ──
echo "----- ③ 标准 zsmalloc 符号是否可用（最关键）-----"
echo "  这一条决定标准 zram.ko 能不能挂上 zsmalloc。"
echo
echo "  标准符号（需要有）："
MISS=0
for s in zs_create_pool zs_destroy_pool zs_malloc zs_free zs_map_object zs_unmap_object zs_get_total_pages; do
	printf '    %-24s ' "$s"
	if grep -qE "[[:space:]]$s$" "$K" 2>/dev/null; then
		ADDR=$(grep -E "[[:space:]]$s$" "$K" | head -1 | awk '{print $1}')
		if [ "$ADDR" = "0000000000000000" ]; then
			echo "有（地址隐藏，kptr_restrict）"
		else
			echo "有 @$ADDR"
		fi
	else
		echo "✗ 缺"
		MISS=$((MISS + 1))
	fi
done
echo
echo "  OPPO 私有符号（一加原厂驱动用的）："
for s in zs_malloc_oplus zs_create_pool_oplus zs_free_oplus zs_map_object_oplus; do
	printf '    %-24s ' "$s"
	grep -qE "[[:space:]]$s$" "$K" 2>/dev/null && echo "有" || echo "无"
done
echo

# ── ④ 其他标准 zram 依赖（仅供参考，非判据）──
echo "----- ④ 其他标准 zram.ko 依赖（参考）-----"
echo "  注：这里缺可能只是 kallsyms 被裁剪，不代表真缺。"
echo "      核心判据只看 ③ 的 zs_* 。"
for s in zcomp_available_algorithm register_blkdev; do
	printf '  %-30s ' "$s"
	grep -qE "[[:space:]]$s$" "$K" 2>/dev/null && echo "有" || echo "未在 kallsyms 中找到"
done
echo

# ── ⑤ 原厂 KO 能否 rmmod ──
echo "----- ⑤ 原厂驱动能否卸载 -----"
if [ "$OPLUS" = "1" ]; then
	REF=$(lsmod 2>/dev/null | grep oplus_bsp_hybridswap_zram | awk '{print $3}')
	echo "  oplus_bsp_hybridswap_zram 引用计数: ${REF:-未知}"
	if [ "${REF:-0}" = "0" ]; then
		echo "  → 计数 0，理论上可以 rmmod（但不要现在试）"
	else
		echo "  → 计数非 0，有别的模块/用户持有，rmmod 会失败"
	fi
fi
echo

# ── 结论 ──
echo "=============================================="
echo " 结论"
echo "=============================================="
if [ "$MISS" = "0" ]; then
	echo "  ✓ 标准 zs_* 全部导出 —— 可以尝试用 ACK 编的标准 zram.ko"
	echo
	echo "  但还要确认两件事："
	echo "    1) CONFIG_ZRAM 必须是 m（见 ①），且原厂 KO 能 rmmod（见 ⑤）"
	echo "    2) 原来的 hybridswap 回写/swapd 功能会消失；"
	echo "       一加系统若依赖 hybridswap_* 节点，可能出现异常行为"
	echo
	echo "  这条路走的是：模块模板/小米（post-fs-data 热替换）"
else
	echo "  ✗ 缺 $MISS 个标准 zs_* 符号 —— **不能用 ACK 的标准 zram.ko**"
	echo
	echo "  原因：OPPO 把 zsmalloc 改成了私有版本（zs_*_oplus），"
	echo "        没有导出标准名。标准 zram.ko 加载时会 Unknown symbol。"
	echo
	echo "  该走的路：用厂商内核树编 oplus_bsp_hybridswap_zram.ko"
	echo "           （pipeline.sh 的 oplus 分支）"
fi
echo
echo "（本次检查全程只读，未修改任何东西）"

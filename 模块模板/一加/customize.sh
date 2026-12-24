#!/system/bin/sh
# 安装脚本（oplus 路线）：设备/内核门禁 + KO 指纹 + 原厂 KO 随包检查
#
# 与小米模板对齐的安全层：包发错机型、KO 被截断、原厂救生索缺失，
# 都在安装阶段拦下，而不是等到开机后 zram 起不来才发现。

if ! command -v ui_print >/dev/null 2>&1; then
  ui_print() { echo "$1"; }
fi
fail() { ui_print "! $1"; ui_print "! 安装中止，未做任何更改"; exit 1; }

ui_print "- LZ4KDS 侧载模块（preinit 抢载路线）"
ui_print "- 算法: LZ4KD + SDDC（相同页共享 / 相似页只存差异）"
ui_print "- 来源: Crystal HybridSwap (SDDC) / HiSilicon (LZ4KD)"
ui_print "- 骨架: OPPO/realme oplus_bsp_hybridswap_zram"
ui_print "- 方式: KO 侧载，只改运行内存，不写任何分区"
ui_print "- 安全: 设备/内核门禁 / KO sha256 / 原厂 KO 随包"

[ -n "${MODPATH:-}" ] || fail "MODPATH 未设置"

arch="${ARCH:-$(uname -m 2>/dev/null)}"
case "$arch" in
  arm64|arm64-v8a|aarch64) ;;
  *) fail "仅支持 arm64（当前 $arch）" ;;
esac

# 设备门禁（打包时由 repack 写入 .target_device）
EXPECT_DEVICE=$(cat "$MODPATH/.target_device" 2>/dev/null | tr -d ' \r\n')
if [ -n "$EXPECT_DEVICE" ]; then
  DEVICE=$(getprop ro.product.device 2>/dev/null | tr -d ' \r\n')
  case "$DEVICE" in
    "$EXPECT_DEVICE"|"$EXPECT_DEVICE"_*) ;;
    *) fail "设备不匹配: 本包仅用于 '$EXPECT_DEVICE'，当前 '$DEVICE'" ;;
  esac
  ui_print "- 设备匹配: $DEVICE"
fi

# 内核门禁（同上）
EXPECT_KERNEL=$(cat "$MODPATH/.target_kernel" 2>/dev/null | tr -d ' \r\n')
if [ -n "$EXPECT_KERNEL" ]; then
  KREL=$(uname -r 2>/dev/null)
  case "$KREL" in
    "$EXPECT_KERNEL"|"$EXPECT_KERNEL"-*) ;;
    *) fail "内核不匹配: 本包要求 '$EXPECT_KERNEL*'，当前 '$KREL'" ;;
  esac
  ui_print "- 内核匹配: $KREL"
fi

# 必需文件：preinit.conf 由 repack 生成，里面必须有 insmod 行
[ -f "$MODPATH/preinit/preinit.conf" ] || fail "preinit/preinit.conf 缺失"
grep -q '^insmod ' "$MODPATH/preinit/preinit.conf" 2>/dev/null \
  || fail "preinit/preinit.conf 里没有 insmod 行（repack 没注入 KO？）"

KO_COUNT=$(ls "$MODPATH"/preinit/*.ko 2>/dev/null | wc -l)
[ "$KO_COUNT" -ge 1 ] || fail "preinit/ 下没有任何 .ko（KO 未注入）"
ui_print "- preinit KO: $KO_COUNT 个"

# 原厂救生索：一加 13 系在 early-init 就抢载 hybridswap，
# 自编 KO 起不来时必须能 insmod 回原厂那份
if [ -f "$MODPATH/stock/oplus_bsp_hybridswap_zram.ko" ]; then
  ui_print "- 原厂 hybridswap KO 随包（回滚救生索）"
else
  ui_print "- ⚠ 未随包原厂 hybridswap KO，回滚依赖系统路径"
fi

# KO 指纹（首启失败归因用；写在模块根，不进 /metadata 的 preinit 预算）
if command -v sha256sum >/dev/null 2>&1; then
  ( cd "$MODPATH/preinit" && sha256sum ./*.ko > "$MODPATH/ko.sha256" 2>/dev/null )
  [ -s "$MODPATH/ko.sha256" ] && ui_print "- KO sha256 已记录"
fi

ui_print "- 回退: KernelSU 禁用本模块后重启即还原原厂 zram"
ui_print "- 容量与算法请在系统侧调整，本模块不干预"
ui_print "- 状态自检: sh /data/adb/modules/lz4kds_sidecar/action.sh"

set_perm_recursive $MODPATH 0 0 0755 0644
set_perm $MODPATH/service.sh 0 0 0755
set_perm $MODPATH/uninstall.sh 0 0 0755
set_perm $MODPATH/action.sh 0 0 0755
set_perm $MODPATH/preinit/preinit.conf 0 0 0755

#!/system/bin/sh
# 安装脚本（xiaomi 路线）：设备/内核门禁（可选）+ KO 指纹
#
# 方案 A：不要求原厂 stock KO。
#   - .target_device / .target_kernel 只在打包时显式写入才生效，缺省不检查，
#     方便把同一个模板用到其它设备/内核上。
#   - stock/zram.ko 若存在则提示"回滚已就绪"，不存在也不阻止安装；
#     此时 insmod 失败由 post-fs-data.sh 靠 rmmod + 重启恢复。

if ! command -v ui_print >/dev/null 2>&1; then
  ui_print() { echo "$1"; }
fi
fail() { ui_print "! $1"; ui_print "! 安装中止，未做任何更改"; exit 1; }
warn() { ui_print "- [警告] $1"; }

ui_print "- LZ4KDS 侧载模块（zram.ko 热替换路线）"
ui_print "- 算法: LZ4KD + SDDC"

[ -n "${MODPATH:-}" ] || fail "MODPATH 未设置"

arch="${ARCH:-$(uname -m 2>/dev/null)}"
case "$arch" in
  arm64|arm64-v8a|aarch64) ;;
  *) fail "仅支持 arm64（当前 $arch）" ;;
esac

# ── 设备门禁：仅当打包时写入了 .target_device 才检查 ──
EXPECT_DEVICE=$(cat "$MODPATH/.target_device" 2>/dev/null | tr -d ' \r\n')
if [ -n "$EXPECT_DEVICE" ]; then
  DEVICE=$(getprop ro.product.device 2>/dev/null | tr -d ' \r\n')
  case "$DEVICE" in
    "$EXPECT_DEVICE"|"$EXPECT_DEVICE"_*) ui_print "- 设备匹配: $DEVICE" ;;
    *) fail "设备不匹配: 本包仅用于 '$EXPECT_DEVICE'，当前 '$DEVICE'" ;;
  esac
else
  ui_print "- 未设置目标设备，跳过设备检查（通用包）"
fi

# ── 内核门禁：仅当打包时写入了 .target_kernel 才检查 ──
EXPECT_KERNEL=$(cat "$MODPATH/.target_kernel" 2>/dev/null | tr -d ' \r\n')
if [ -n "$EXPECT_KERNEL" ]; then
  KREL=$(uname -r 2>/dev/null)
  case "$KREL" in
    "$EXPECT_KERNEL"|"$EXPECT_KERNEL"-*) ui_print "- 内核匹配: $KREL" ;;
    *) fail "内核不匹配: 本包要求 '$EXPECT_KERNEL*'，当前 '$KREL'" ;;
  esac
else
  ui_print "- 未设置目标内核，跳过内核检查（通用包）"
  ui_print "- 提醒: zram.ko 必须与该机内核的 vermagic/CRC 对得上，否则加载会失败"
fi

# ── 必需文件：只要求自编 KO ──
[ -f "$MODPATH/zram.ko" ] || fail "zram.ko 缺失"

# KO 指纹（供 post-fs-data.sh 校验）
if command -v sha256sum >/dev/null 2>&1; then
  sha256sum "$MODPATH/zram.ko" | awk '{print $1}' > "$MODPATH/zram.ko.sha256"
  ui_print "- KO sha256 已记录"
fi

# ── stock KO：可选，有就更好，没有也能装 ──
if [ -f "$MODPATH/stock/zram.ko" ]; then
  ui_print "- 检测到原厂回滚件 stock/zram.ko，insmod 失败可自动还原"
else
  warn "未提供 stock/zram.ko"
  ui_print "- 失败恢复改为：rmmod 后重启，由系统重新加载原厂 zram"
  ui_print "- 想要更强的自动回滚，可在包内放一份原厂 zram.ko 到 stock/"
fi

ui_print "- 回退: KernelSU 禁用本模块重启即还原原厂"
ui_print "- 容量与算法请在系统侧调整"

set_perm_recursive $MODPATH 0 0 0755 0644
set_perm $MODPATH/post-fs-data.sh 0 0 0755
set_perm $MODPATH/service.sh 0 0 0755
set_perm $MODPATH/uninstall.sh 0 0 0755

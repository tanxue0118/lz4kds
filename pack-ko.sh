#!/usr/bin/env bash
# ============================================================================
# pack-ko.sh —— 把「已经编好的 zram.ko」直接打成侧载模块
#
# 适用场景（这正是当前工作流）：
#   KO 在 GitHub Actions 上编好并下载到本地，不需要在本地跑内核编译器。
#   你只要告诉它：KO 在哪、目标设备是谁，它就出一个可以刷的 zip。
#
# 用法:
#   bash pack-ko.sh <zram.ko> <设备取证目录>
#   bash pack-ko.sh dist/zram-android15-6.6.ko devices/xxx-6.6.144-android15-8
#
#   只给 KO、不给设备目录时，跳过设备指纹与 stock 回滚（不推荐）
#   bash pack-ko.sh dist/zram-android15-6.6.ko
#
# 环境变量:
#   ALGO      算法名，默认 lz4kds
#   ARCH      xiaomi（默认）| oplus
#   ALLOW_NO_DEVICE=1  允许不给设备目录
#
# 它做的正是 repack.sh 的 xiaomi 分支，只是省掉了「必须自己编」这条前提。
# 所有门禁照旧：KO 能力探测、KMI 一致性、preinit 预算（oplus）、stock 随包。
# ============================================================================
set -uo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT"

usage () {
  cat <<'EOF'
用法:
  bash pack-ko.sh <zram.ko> <设备取证目录>

例子:
  bash pack-ko.sh dist/zram-android15-6.6.ko devices/mock-6.6.144-android15-8

设备取证目录用 tools/recon.sh 在手机上跑出来（见 tools/给用户的取证说明.md）。
它会提供 uname.txt（做 KMI 门禁）和原厂 zram.ko（做回滚救生索）。
EOF
}

KO="${1:-}"
DEVDIR="${2:-}"

[ -n "$KO" ] || { usage; exit 2; }
[ -f "$KO" ] || { echo "[pack] FAILED: KO 不存在: $KO"; exit 2; }

ALGO="${ALGO:-lz4kds}"
ARCH="${ARCH:-xiaomi}"

echo "=============================================================="
echo " pack-ko: 直接打包已编好的 KO"
echo "=============================================================="
echo "  KO      : $KO"
echo "  大小    : $(wc -c < "$KO") B"
echo "  架构    : $ARCH"
echo "  算法    : $ALGO"
echo "  设备目录: ${DEVDIR:-（未给）}"
echo

# 没有设备目录时，明确告知会缺什么
if [ -z "$DEVDIR" ] || [ ! -d "$DEVDIR" ]; then
  if [ "${ALLOW_NO_DEVICE:-0}" != "1" ]; then
    echo "[pack] 缺少设备取证目录。这会缺两样东西："
    echo "       1) KMI 一致性门禁（无法确认这个 KO 是否为目标设备编的）"
    echo "       2) stock/zram.ko 回滚救生索（insmod 失败时无原厂可退）"
    echo
    echo "       确实要先打包看看，加 ALLOW_NO_DEVICE=1 重跑："
    echo "       ALLOW_NO_DEVICE=1 bash pack-ko.sh $KO"
    exit 2
  fi
  echo "[pack] ⚠ ALLOW_NO_DEVICE=1：跳过设备指纹与 stock 随包"
  DEVDIR=""
else
  # 打印设备信息，便于人工核对
  for f in device.txt uname.txt model.txt brand.txt; do
    [ -f "$DEVDIR/$f" ] && printf '  %-14s %s\n' "$f:" "$(tr -d '\r\n' < "$DEVDIR/$f")"
  done
fi
echo

# 交给 repack.sh 的 xiaomi 分支（它内部会做全部门禁）
ARCH="$ARCH" ALGO="$ALGO" DEVICE_DIR="$DEVDIR" \
  bash "$ROOT/tools/repack.sh" "$KO"
RC=$?

echo
if [ "$RC" -eq 0 ]; then
  ZIP=$(ls -t dist/lz4kds侧载-*.zip 2>/dev/null | head -1)
  echo "=============================================================="
  echo " 出包成功: $ZIP"
  echo "=============================================================="
  echo
  echo " 刷入: KernelSU Manager -> 模块 -> 从存储安装 -> 重启"
  echo " 回退: 禁用模块后重启（原厂 zram 自动恢复）"
  echo " 验状态: sh /data/adb/modules/lz4kds_sidecar/action.sh"
  echo
  echo " 注意: 这个包只对 KMI 匹配的设备有效。换内核后必须重新打包。"
else
  echo "=============================================================="
  echo " 打包失败（repack exit=$RC），没有产生可刷的包"
  echo "=============================================================="
  case "$RC" in
    5) echo " 原因: KO 里没有 lz4kds 后端 —— 检查 Actions 编译时 SDDC 补丁是否生效" ;;
    6) echo " 原因: KMI 不一致 —— 这个 KO 不是给该设备内核编的" ;;
    7) echo " 原因: preinit 超过 4MiB 预算（仅 oplus 路线）" ;;
    *) echo " 原因见上方 [repack] 输出" ;;
  esac
fi
exit "$RC"

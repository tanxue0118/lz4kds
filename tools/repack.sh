#!/usr/bin/env bash
# repack.sh —— 用编译产物打发行 zip（双架构支持）
#
# 用法:
#   ARCH=oplus  bash repack.sh <新编 hybridswap.ko> <zsmalloc.ko> [--allow-reuse KO]
#   ARCH=xiaomi bash repack.sh <新编 zram.ko>
#
# 环境变量:
#   ARCH      oplus | xiaomi   目标架构，默认 oplus
#   ALGO      算法名，默认 lz4kds（写入 preinit.conf，仅 oplus 有效）
#   FRESH_DIR 编译产物目录；指定后强制校验传入 KO 必须来自该目录内
#
# 产物: dist/lz4kds侧载-<架构>-<日期>-<hash>.zip
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

ARCH="${ARCH:-oplus}"
ALGO="${ALGO:-lz4kds}"
FRESH_DIR="${FRESH_DIR:-}"
DEVICE_DIR="${DEVICE_DIR:-}"

case "$ARCH" in
  oplus|xiaomi) ;;
  *) echo "[repack] FAILED: ARCH 必须是 oplus 或 xiaomi（当前: $ARCH）"; exit 2 ;;
esac

case "$ARCH" in
  oplus) TPL="模块模板/一加" ;;
  xiaomi) TPL="模块模板/小米" ;;
esac
[ -d "$TPL" ] || { echo "[repack] FAILED: 缺模块模板目录 $TPL"; exit 2; }

[ $# -ge 1 ] || { echo "[repack] 用法: ARCH=<oplus|xiaomi> bash repack.sh <ko> [more.ko ...]"; exit 2; }
for ko in "$@"; do
  [ -f "$ko" ] || { echo "[repack] FAILED: KO 不存在: $ko"; exit 2; }
done

# ── 强制新鲜度校验：禁止把仓库里的历史 KO 误打包 ──
# 只校验第 1 个参数（= 本次编译产物）。第 2 个起是设备提供的原厂 KO（如 oplus_bsp_zsmalloc.ko），
# 它们本来就不该来自编译目录。
if [ -n "$FRESH_DIR" ]; then
  FRESH_ABS=$(cd "$FRESH_DIR" 2>/dev/null && pwd) || { echo "[repack] FAILED: FRESH_DIR 不存在: $FRESH_DIR"; exit 2; }
  KO_ABS=$(cd "$(dirname "$1")" && pwd)/$(basename "$1")
  case "$KO_ABS" in
    "$FRESH_ABS"/*) echo "[repack] 新鲜度校验通过（编译产物来自 $FRESH_ABS）" ;;
    *) echo "[repack] FAILED: $1 不在编译产物目录 $FRESH_ABS 内 —— 疑似误用历史 KO"; exit 3 ;;
  esac
  shift_extra=$#
  if [ "$shift_extra" -gt 1 ]; then
    echo "[repack] 另 $((shift_extra - 1)) 个 KO 视为设备提供的原厂件，不做新鲜度校验"
  fi
fi

# ── KO 能力探测：决定 preinit.conf 能写哪些参数 ──
# 内核 6.x 对未知 module param 直接 -EINVAL，整个 insmod 会失败的。
# 而 oplus hybridswap 的参数集在各机型间并不一致（实测一加 13 只有
# num_devices/memory_opt/writeback_size，没有 zram_algo/zram_size_mb），
# 所以参数必须按 KO 实际导出的来写，不能硬编码。

# 取 KO 里的可打印字符串。privileged 主机可能没装 binutils 的 strings，
# 此时用 grep -a 兜底 —— 绝不能在缺工具时静默当成"KO 没有该能力"。
ko_strings() {
  if command -v strings >/dev/null 2>&1; then
    strings "$1" 2>/dev/null
  else
    grep -aoE '[ -~]{4,}' "$1" 2>/dev/null
  fi
}
if ! command -v strings >/dev/null 2>&1; then
  echo "[repack] NOTE: 无 strings，改用 grep -a 提取字符串（结果等价）"
fi

KO_STR=$(ko_strings "$1")
if [ -z "$KO_STR" ]; then
  echo "[repack] FAILED: 无法从 $1 提取任何字符串 —— 文件损坏或不可读"
  exit 5
fi
# 用 case 做匹配，不用 `printf|grep -q`：
# KO 的字符串表可能上 MB，管道里 grep 提前退出会让 printf 收到 SIGPIPE，
# 整条命令返回 141 被当成"没匹配到"，探测结果就反了。
KO_HAS_ALGO=0; KO_HAS_SIZE=0; KO_HAS_BACKEND=0
case "$KO_STR" in *zram_algo*)    KO_HAS_ALGO=1 ;; esac
case "$KO_STR" in *zram_size_mb*) KO_HAS_SIZE=1 ;; esac
case "$KO_STR" in *lz4kds*)       KO_HAS_BACKEND=1 ;; esac

if [ "$ARCH" = "oplus" ]; then
  echo "[repack] KO 能力探测: zram_algo=$KO_HAS_ALGO zram_size_mb=$KO_HAS_SIZE lz4kds后端=$KO_HAS_BACKEND"
  if [ "$ALGO" != "off" ] && [ "$KO_HAS_BACKEND" = "0" ]; then
    echo "[repack] FAILED: 这个 KO 里没有 lz4kds 后端字符串 —— 它提供不了 $ALGO"
    echo "[repack]    检查 source-oplus 是否完整（zcomp.c/sddc/ 是否都在），或换参照 KO"
    exit 5
  fi
  if [ "$KO_HAS_ALGO" = "0" ]; then
    echo "[repack] ⚠ 该 KO 不导出 zram_algo 参数（一加 13 系就是这样）"
    echo "[repack]    -> preinit.conf 不写 zram_algo，算法改由 post-boot 写入 comp_algorithm"
  fi
fi

# ── vermagic 一致性：KO 的 vermagic 必须能对上目标设备的 uname -r ──
# GKI 的 same_magic() 只比对 KMI 段，localversion 可不同。
#
# KMI 是固定枚举值（Android 大版本 + 内核主.次版本），形如：
#   android12-5.10  android13-5.10  android13-5.15  android14-5.15
#   android14-6.1   android15-6.6   android16-6.12
# 注意 localversion 里也有 "android14-11" 这种长得像但**不是** KMI 的段
# （11 是厂商的 localversion 计数）。所以必须从 uname -r 的**内核版本号**
# 反推 KMI，不能直接抓 "android数字-数字"。
#
# 判据来源：
#   vermagic 里内核版本在开头（6.6.144-android15-8-...）
#   uname -r 里内核版本在开头（5.10.66-android12-9-...）
#   两边的 "android<N>" 必须相同，且内核主.次版本相同。
KMI_KNOWN="android12-5.10 android13-5.10 android13-5.15 android14-5.15 android14-6.1 android15-6.6 android16-6.12"

# 从 (内核版本, android段) 反推 KMI
kmi_of () {
  local kver="$1" andr="$2"
  case "$kver:$andr" in
    5.10:android12) echo "android12-5.10" ;;
    5.10:android13) echo "android13-5.10" ;;
    5.15:android13) echo "android13-5.15" ;;
    5.15:android14) echo "android14-5.15" ;;
    6.1:android14)  echo "android14-6.1"  ;;
    6.6:android15)  echo "android15-6.6"  ;;
    6.12:android16) echo "android16-6.12" ;;
    *)
      # 未列入枚举的组合：退化为 "android<N>-<kver>"，至少能比对
      [ -n "$kver" ] && [ -n "$andr" ] && echo "${andr}-${kver}"
      ;;
  esac
}

# 从一串内核版本描述里抽 (主.次, androidN)
split_kdesc () {
  local s="$1"
  local kv an
  kv=$(printf '%s' "$s" | grep -oE '\b[0-9]+\.[0-9]+(\.[0-9]+)?' | head -1 | grep -oE '^[0-9]+\.[0-9]+')
  an=$(printf '%s' "$s" | grep -oE 'android[0-9]+' | head -1)
  echo "$kv|$an"
}

VERMAGIC=""
case "$KO_STR" in
  *vermagic=*)
    VERMAGIC=$(printf '%s\n' "$KO_STR" | sed -n 's/.*\(vermagic=[^ ]*\).*/\1/p' | head -1 | cut -d= -f2-)
    ;;
esac
if [ -n "$VERMAGIC" ]; then
  echo "[repack] 编译产物 vermagic: $VERMAGIC"
  IFS='|' read -r KO_KV KO_AN <<EOF
$(split_kdesc "$VERMAGIC")
EOF
  KMI_OF_KO=$(kmi_of "$KO_KV" "$KO_AN")
  echo "[repack] KO 内核=$KO_KV android段=$KO_AN -> KMI=${KMI_OF_KO:-未识别}"

  DEV_KREL=""
  if [ -n "$DEVICE_DIR" ] && [ -f "$DEVICE_DIR/uname.txt" ]; then
    DEV_KREL=$(tr -d '\r\n[:space:]' < "$DEVICE_DIR/uname.txt")
  fi
  if [ -n "$DEV_KREL" ]; then
    IFS='|' read -r DEV_KV DEV_AN <<EOF
$(split_kdesc "$DEV_KREL")
EOF
    KMI_OF_DEV=$(kmi_of "$DEV_KV" "$DEV_AN")
    echo "[repack] 设备内核=$DEV_KV android段=$DEV_AN -> KMI=${KMI_OF_DEV:-未识别}"

    if [ -z "$KMI_OF_KO" ] || [ -z "$KMI_OF_DEV" ]; then
      echo "[repack] ⚠ KMI 无法解析（KO='${KMI_OF_KO}' 设备='${KMI_OF_DEV}'），跳过一致性检查"
    elif [ "$KMI_OF_KO" != "$KMI_OF_DEV" ]; then
      echo "[repack] FAILED: KO 的 KMI=$KMI_OF_KO，目标设备 KMI=$KMI_OF_DEV —— 跨 KMI 一定加载失败"
      echo "[repack]    请用目标设备的取证包与对应内核树重新编译"
      exit 6
    else
      echo "[repack] KMI 一致: $KMI_OF_KO ✓"
    fi
  else
    echo "[repack] ⚠ 未设 DEVICE_DIR 或无 uname.txt，跳过 KMI 一致性检查"
  fi
fi

STAGE=$(mktemp -d)
mkdir -p dist

# ── 1. 复制模板 ──
cp -r "$TPL"/. "$STAGE/"

# ── 2. 注入 KO 到正确位置 ──
if [ "$ARCH" = "oplus" ]; then
  mkdir -p "$STAGE/preinit"
  # oplus 需要两个 KO：zsmalloc 先、hybridswap 后
  ZSM_KO=""; HSW_KO=""
  for ko in "$@"; do
    case "$(basename "$ko")" in
      *zsmalloc*) ZSM_KO="$ko" ;;
      *hybridswap*) HSW_KO="$ko" ;;
      *) echo "[repack] WARN: 未识别归属的 KO: $(basename "$ko")，仍放入 preinit/" ;;
    esac
    cp "$ko" "$STAGE/preinit/$(basename "$ko")"
  done
  [ -n "$HSW_KO" ] || { rm -rf "$STAGE"; echo "[repack] FAILED: oplus 架构必须提供 hybridswap KO"; exit 4; }
  if [ -z "$ZSM_KO" ]; then
    echo "[repack] ⚠⚠ WARNING: 未提供 oplus_bsp_zsmalloc.ko"
    echo "[repack]    生成的 preinit.conf 将缺少 zsmalloc 加载行，hybridswap 会因符号缺失加载失败"
    echo "[repack]    若确需如此请确认设备上 zsmalloc 已由其他途径加载，否则必须补上该 KO"
  fi

  # oplus 侧原厂 KO 随包（救生索）：
  # 一加 13 等机型会在 early-init 用 bind mount 抢载 hybridswap，
  # 一旦自编 KO 起不来，必须能把原厂那份 insmod 回去 —— 不能指望系统路径
  DEVICE_DIR="${DEVICE_DIR:-}"
  mkdir -p "$STAGE/stock"
  for pair in "oplus_bsp_hybridswap_zram.ko:hybridswap" "oplus_bsp_zsmalloc.ko:zsmalloc"; do
    fn=${pair%%:*}; tag=${pair##*:}
    if [ -n "$DEVICE_DIR" ] && [ -d "$DEVICE_DIR" ]; then
      SF=$(find "$DEVICE_DIR" -name "$fn" 2>/dev/null | grep -v 'built-' | head -1)
      if [ -n "$SF" ]; then
        cp "$SF" "$STAGE/stock/$fn"
        echo "[repack] stock/$fn 随包（$tag 回滚救生索）"
      else
        echo "[repack] ⚠ WARNING: 设备目录缺原厂 $fn，$tag 回滚只能依赖系统路径"
      fi
    fi
  done

  {
    echo "#!/system/bin/sh"
    echo "# 本文件由 repack.sh 自动生成，勿手工修改"
    echo "# 加载顺序固定：zsmalloc 必须先于 hybridswap（后者依赖前者的 zs_*_oplus 导出）"
    echo "# KO 能力: zram_algo=$KO_HAS_ALGO zram_size_mb=$KO_HAS_SIZE lz4kds=$KO_HAS_BACKEND"
    echo ""
    [ -n "$ZSM_KO" ] && echo "insmod $(basename "$ZSM_KO")"
    if [ "$KO_HAS_ALGO" = "1" ] && [ "$ALGO" != "off" ]; then
      echo "insmod $(basename "$HSW_KO") zram_algo=${ALGO}"
    else
      echo "insmod $(basename "$HSW_KO")"
      echo ""
      echo "# 该 KO 无 zram_algo 参数（一加 13 系）—— 用 preinit 的 write 动作直接钉算法。"
      echo "# preinit 时机 = init selinux_setup 被 execve 时，init.rc 尚未解析，"
      echo "# 厂商脚本还没机会写 lz4，所以此刻写 comp_algorithm 是有效的、且无需重建设备。"
      if [ "$ALGO" != "off" ]; then
        echo "write /sys/block/zram0/comp_algorithm ${ALGO}"
      fi
    fi
  } > "$STAGE/preinit/preinit.conf"
  echo "[repack] preinit.conf 生成: 算法写入=$( [ "$KO_HAS_ALGO" = "1" ] && echo "insmod 参数" || echo "preinit write 动作" )（zsmalloc=$(basename "${ZSM_KO:-无}")）"
  # service.sh 读这个文件决定开机后再核对一次
  printf '%s\n' "$ALGO" > "$STAGE/algo"
  echo "[repack] 算法写入 $STAGE/algo: $ALGO（service.sh 开机后核对）"

  # action.sh 是 KernelSU 模块页的「操作」按钮：不需要 root shell 也能看状态
  if [ -f "$STAGE/action.sh" ]; then
    echo "action=sh /data/adb/modules/${MODID:-lz4kds_sidecar}/action.sh" >> "$STAGE/module.prop"
    echo "[repack] module.prop 已挂 action.sh（KernelSU 操作按钮）"
  fi

  # ── preinit 4 MiB 预算检查（KernelSU 硬限制）──
  # 必须在 preinit.conf 生成之后算，否则少算它自己的体积。
  # ksud 的 preinit.rs: const LIMIT_TOTAL = 4 << 20;
  # 超预算的模块会被标成 no_space 并**静默跳过** —— 开机后 zram 还是原厂的，
  # 用户完全看不出为什么，这是最难查的一类故障。
  PRE_TOTAL=0
  for f in "$STAGE"/preinit/*; do
    [ -f "$f" ] && PRE_TOTAL=$((PRE_TOTAL + $(wc -c < "$f")))
  done
  # 目录本身 + .manifest 各占一个块
  PRE_TOTAL=$((PRE_TOTAL + 4096 * 2))
  PRE_LIMIT=$((4 * 1024 * 1024))
  echo "[repack] preinit 体积: $PRE_TOTAL B / 上限 $PRE_LIMIT B (4 MiB)"
  if [ "$PRE_TOTAL" -gt "$PRE_LIMIT" ]; then
    rm -rf "$STAGE"
    echo "[repack] FAILED: preinit/ 超过 KernelSU 的 4 MiB 预算（超 $((PRE_TOTAL - PRE_LIMIT)) B）"
    echo "[repack]    超预算时 ksud 会标 no_space 并静默跳过，开机后 zram 仍是原厂的"
    echo "[repack]    处理：KO 关 CONFIG_DEBUG_INFO、strip 掉调试段，或减少 preinit 里的文件"
    exit 7
  fi
  echo "[repack]   余量 $((PRE_LIMIT - PRE_TOTAL)) B（$(awk -v b="$((PRE_LIMIT - PRE_TOTAL))" 'BEGIN{printf "%.2f", b/1048576}') MiB）"
else
  # xiaomi: zram.ko 必须叫 zram.ko + sha256 指纹
  cp "$1" "$STAGE/zram.ko"
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$STAGE/zram.ko" | awk '{print $1}' > "$STAGE/zram.ko.sha256"
  else
    PY_AVAILABLE="$PY"; [ -z "$PY_AVAILABLE" ] && PY_AVAILABLE="python"
    "$PY_AVAILABLE" - "$STAGE/zram.ko" "$STAGE/zram.ko.sha256" <<'PYSHA'
import sys, hashlib
data = open(sys.argv[1],'rb').read()
open(sys.argv[2],'w').write(hashlib.sha256(data).hexdigest() + '\n')
PYSHA
  fi
  echo "[repack] zram.ko 注入 + sha256 指纹记录"

  # 2.1 stock KO 随包（回滚救生索）: 从设备取证目录找原厂 zram.ko
  DEVICE_DIR="${DEVICE_DIR:-}"
  mkdir -p "$STAGE/stock"
  if [ -n "$DEVICE_DIR" ] && [ -d "$DEVICE_DIR" ]; then
    STOCK_FOUND=$(find "$DEVICE_DIR" -name 'zram.ko' 2>/dev/null | grep -v built- | head -1)
    if [ -n "$STOCK_FOUND" ]; then
      cp "$STOCK_FOUND" "$STAGE/stock/zram.ko"
      echo "[repack] stock/zram.ko 随包（回滚救生索）: $STOCK_FOUND"
    else
      echo "[repack] ⚠ WARNING: 设备目录里没找到原厂 zram.ko，stock/ 为空 —— 回滚将依赖系统路径"
    fi
    STOCK_ZSM=$(find "$DEVICE_DIR" -name 'zsmalloc.ko' 2>/dev/null | grep -v built- | head -1)
    [ -n "$STOCK_ZSM" ] && cp "$STOCK_ZSM" "$STAGE/stock/zsmalloc.ko" && \
      echo "[repack] stock/zsmalloc.ko 随包"
  else
    echo "[repack] ⚠ WARNING: 未设 DEVICE_DIR，stock/ 为空 —— 建议传设备取证目录"
  fi

  # 2.2 设备/内核指纹（安装时与运行时双重门禁）
  if [ -n "$DEVICE_DIR" ] && [ -d "$DEVICE_DIR" ]; then
    [ -f "$DEVICE_DIR/device.txt" ] && \
      tr -d '\r\n[:space:]' < "$DEVICE_DIR/device.txt" > "$STAGE/.target_device"
    # 内核指纹必须写完整 uname -r：旧实现用 head -c 40 截断，
    # 长 localversion（如 5.10.66-android12-9-00001-g41ff3fa8fff9-ab8171928，49 字符）
    # 会被切成 "…g41ff3fa8fff9-" 末尾带连字符，customize.sh 的
    # case "$EXPECT"|"$EXPECT"-*) 两个分支都不匹配 -> 安装永久性失败。
    [ -f "$DEVICE_DIR/uname.txt" ] && \
      tr -d '\r\n[:space:]' < "$DEVICE_DIR/uname.txt" > "$STAGE/.target_kernel"
    echo "[repack] 设备/内核指纹写入 (.target_device / .target_kernel)"
    echo "[repack]   target_device=$(cat "$STAGE/.target_device" 2>/dev/null)"
    echo "[repack]   target_kernel=$(cat "$STAGE/.target_kernel" 2>/dev/null)"
  fi
fi

# ── 3. 版本号 ──
STAMP=$(date +%Y%m%d)
HASH=$(sha256sum "$1" | cut -c1-8)
sed -i.bak "s/^version=.*/version=1.0-${STAMP}-${HASH}/" "$STAGE/module.prop" 2>/dev/null \
  || sed -i "s/^version=.*/version=1.0-${STAMP}-${HASH}/" "$STAGE/module.prop"
rm -f "$STAGE/module.prop.bak"

# ── 4. 打包 ──
ZIP="dist/lz4kds侧载-${ARCH}-${STAMP}-${HASH}.zip"
PY=""
for c in python3 python; do command -v "$c" >/dev/null 2>&1 && { PY="$c"; break; }; done

if command -v zip >/dev/null 2>&1; then
  (cd "$STAGE" && zip -r "$ROOT/$ZIP" . >/dev/null 2>&1) || true
fi
# zip 不可用 / 失败 / 未产出文件 → 回退 python zipfile
if [ ! -f "$ROOT/$ZIP" ] && [ -n "$PY" ]; then
  "$PY" - "$STAGE" "$ROOT/$ZIP" <<'PYEOF' || { rm -rf "$STAGE"; echo "[repack] FAILED: python zip error"; exit 1; }
import sys, os, zipfile
stage, dest = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(dest, 'w', zipfile.ZIP_DEFLATED) as z:
    for root, _, files in os.walk(stage):
        for fn in files:
            full = os.path.join(root, fn)
            z.write(full, os.path.relpath(full, stage))
print("[repack] packed with python zipfile")
PYEOF
fi
rm -rf "$STAGE"
[ -f "$ROOT/$ZIP" ] || { echo "[repack] FAILED: zip 未生成 $ROOT/$ZIP（zip 与 python 均不可用？）"; exit 1; }

echo "[repack] done: $ZIP"
echo "[repack] 用户侧: KSU Manager -> 模块 -> 从存储安装 -> 重启"

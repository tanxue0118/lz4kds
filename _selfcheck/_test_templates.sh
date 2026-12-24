#!/usr/bin/env bash
# 1) 所有模板脚本语法检查
# 2) 用假 sysfs 模拟 service.sh 的算法钉逻辑（三种场景）
set -u
cd "$(dirname "$0")/.." || exit 1

echo "======== 1. 模板语法检查 ========"
fail=0
for f in 模块模板/一加/customize.sh 模块模板/一加/service.sh 模块模板/一加/uninstall.sh \
         模块模板/小米/customize.sh 模块模板/小米/post-fs-data.sh 模块模板/小米/service.sh 模块模板/小米/uninstall.sh; do
  printf '  %-40s ' "$f"
  if sh -n "$f" 2>/dev/null; then echo "OK"; else echo "FAIL"; fail=1; fi
done
[ "$fail" = 0 ] && echo "  全部通过" || echo "  有失败"

echo
echo "======== 2. service.sh 算法钉逻辑模拟 ========"
# 复刻 service.sh 的核心判断，喂不同 sysfs 状态
sim () {
  local desc="$1" CUR="$2" DS="$3" INIT="$4" ALGO="${5:-lz4kds}"
  printf '  %-46s cur=%-8s ds=%-12s init=%-2s -> ' "$desc" "${CUR:-空}" "${DS:-空}" "${INIT:-空}"
  if [ -n "$CUR" ] && [ "$CUR" != "$ALGO" ]; then
    if [ "$INIT" = "0" ] && { [ -z "$DS" ] || [ "$DS" = "0" ]; }; then
      echo "写 comp_algorithm=$ALGO（未初始化，无损）"
    else
      echo "SKIP（已初始化在用，不在线重建）"
    fi
  else
    echo "已是目标值，不动"
  fi
}
sim "厂商已降级成 lz4，zram 还没起来"      "lz4"  "0"         "0"
sim "厂商已降级成 lz4，disksize 空"        "lz4"  ""          "0"
sim "厂商已降级成 lz4，但当 swap 在用"      "lz4"  "9663676416" "1"
sim "算法本来就是 lz4kds"                  "lz4kds" "0"       "0"
sim "zram0 还没出现（cur 空）"              ""     ""          ""

echo
echo "======== 3. 确定这些改动没碰二进制 ========"
echo "  repack.sh 仍只做 cp + sha256:"
grep -cE 'sed .*\.ko|tr .*\.ko|iconv' tools/repack.sh | sed 's/^/    对 KO 做文本处理的语句数: /'

#!/usr/bin/env bash
# 一次跑完所有自检
cd "$(dirname "$0")/.." || exit 1
export PATH="/d/dsh-portable-full.tar.gz/dsh-portable-full/data/dsh-runtimes/dsh-next-primary-runtime/dependencies/python:/usr/bin:/bin"

TOTAL_OK=0; TOTAL_BAD=0
tally () {
  local name="$1" out="$2"
  local ok bad
  ok=$(printf '%s' "$out" | grep -c '✓')
  bad=$(printf '%s' "$out" | grep -c '✗')
  TOTAL_OK=$((TOTAL_OK + ok)); TOTAL_BAD=$((TOTAL_BAD + bad))
  printf '  %-30s ✓%-3s ✗%-3s %s\n' "$name" "$ok" "$bad" "$([ "$bad" = 0 ] && echo PASS || echo FAIL)"
}

echo "================= 核心回归 ================="
R=$(bash _selfcheck/_regress.sh 2>&1)
tally "_regress.sh" "$R"
printf '%s' "$R" | grep '✗' | sed 's/^/      /'

echo
echo "================= 范围审计（只侧载，不动容量/swap/vm）================"
A=$(bash _selfcheck/_scope_audit.sh 2>&1)
BADWRITE=0
for pat in mkswap swapon swapoff "swappiness > " "disksize > " "echo 1 > "; do
  printf '%s' "$A" | grep -qF "$pat" && BADWRITE=1
done
if [ "$BADWRITE" = 0 ]; then
  echo "  ✓ 无越界写入（只有读取）"; TOTAL_OK=$((TOTAL_OK+1))
else
  echo "  ✗ 发现越界写入"; TOTAL_BAD=$((TOTAL_BAD+1))
fi

echo
echo "================= 单项自检 ================="
for t in _test_kmi_parse.sh _test_multi_kernel.sh _test_pack_ko.sh _test_xiaomi_e2e.sh \
         _test_action_b.sh _test_preinit_write.sh _test_templates.sh \
         _test_xiaomi_pfd.sh _test_service.sh _test_kmi_gate.sh _test_repack_fix.sh; do
  [ -f "_selfcheck/$t" ] || continue
  O=$(bash "_selfcheck/$t" 2>&1)
  tally "$t" "$O"
  printf '%s' "$O" | grep '✗' | sed 's/^/      /'
done

echo
echo "================= 语法 ================="
S=$(bash _selfcheck/_syntax_all.sh 2>&1)
nb=$(printf '%s' "$S" | grep -c FAIL)
if [ "$nb" = 0 ]; then
  n=$(printf '%s' "$S" | grep -c OK)
  echo "  ✓ 全部 $n 个脚本语法通过"; TOTAL_OK=$((TOTAL_OK+n))
else
  echo "  ✗ $nb 个脚本语法失败"; TOTAL_BAD=$((TOTAL_BAD+nb))
  printf '%s' "$S" | grep FAIL | sed 's/^/      /'
fi

echo
echo "================= 汇总 ================="
echo "  通过 $TOTAL_OK 项，失败 $TOTAL_BAD 项"
[ "$TOTAL_BAD" = 0 ] && echo "  全部通过" || echo "  有失败项"
exit $([ "$TOTAL_BAD" = 0 ] && echo 0 || echo 1)

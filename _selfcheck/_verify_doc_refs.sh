#!/usr/bin/env bash
# 验证文档里引用的复跑脚本都存在且能跑
cd "$(dirname "$0")/.." || exit 1
echo "=== 文档引用的脚本是否存在 ==="
for f in _selfcheck/_q_symbols.sh _selfcheck/_q_oplus_deps.sh _selfcheck/_q_xiaomi_source.sh \
         _selfcheck/_f2_unpack.sh _selfcheck/_f2_route.sh _selfcheck/_f2_vermagic_cmp.sh \
         tools/check_dev.sh pack-ko.sh; do
  printf '  %-42s ' "$f"
  [ -f "$f" ] && echo "存在" || echo "缺！"
done

echo
echo "=== 逐个试跑（只看是否正常退出）==="
for f in _selfcheck/_q_symbols.sh _selfcheck/_q_oplus_deps.sh _selfcheck/_q_xiaomi_source.sh _selfcheck/_f2_route.sh _selfcheck/_f2_vermagic_cmp.sh; do
  printf '  %-42s ' "$f"
  if bash "$f" >/dev/null 2>&1; then echo "OK"; else echo "退出码非0（可能正常，看内容）"; fi
done

echo
echo "=== check_dev.sh 语法 ==="
sh -n tools/check_dev.sh && echo "  语法 OK"
echo
echo "=== pack-ko.sh 语法 ==="
bash -n pack-ko.sh && echo "  语法 OK"

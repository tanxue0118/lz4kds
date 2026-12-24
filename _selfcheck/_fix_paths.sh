#!/usr/bin/env bash
# 把自检脚本里硬编码的 /d/download/... 路径改成相对脚本自身，便于复跑
set -u
cd /d/download/ProcessKill/lz4kds || exit 1
for f in _selfcheck/_regress.sh _selfcheck/_test_kmi_gate.sh _selfcheck/_test_repack_oplus2.sh \
         _selfcheck/_test_service.sh _selfcheck/_test_templates.sh _selfcheck/_test_xiaomi_pfd.sh \
         _selfcheck/_test_repack_fix.sh _selfcheck/_chk_target_kernel.sh ; do
  [ -f "$f" ] || continue
  sed -i 's#^cd /d/download/ProcessKill/lz4kds || exit 1#cd "$(dirname "$0")/.." || exit 1#' "$f"
  sed -i 's#^cd /d/download/ProcessKill/lz4kds$#cd "$(dirname "$0")/.." || exit 1#' "$f"
  echo "改写: $f"
done
echo
echo "=== 验证语法 ==="
for f in _selfcheck/*.sh; do printf '  %-40s ' "$f"; bash -n "$f" 2>/dev/null && echo OK || echo FAIL; done

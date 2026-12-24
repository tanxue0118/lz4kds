#!/usr/bin/env bash
set -u
cd /d/download/ProcessKill/lz4kds || exit 1
echo "=== 删除回归测试生成的假包 ==="
for f in dist/lz4kds侧载-*.zip; do
  [ -f "$f" ] || continue
  abs="$(cd dist && pwd)/$(basename "$f")"
  printf '  %s ... ' "$abs"
  rm -f "$abs" && echo 已删
done
echo
echo "=== 收尾：自检脚本 ==="
for f in _do_cleanup.sh _fix_paths.sh _find_strings.sh _probe_strings.sh _dbg_probe.sh; do
  [ -f "$f" ] && mv -f "$f" _selfcheck/ && echo "  moved: $f"
done
echo
echo "=== dist 现状 ==="
ls -la dist/
echo
echo "=== 根目录残留 _*.sh ==="
ls _*.sh 2>/dev/null || echo "  (无)"
echo
echo "=== 最终改动清单 ==="
echo "--- 模板 ---"
find 模块模板 -type f | sort
echo "--- 工具 ---"
ls -la tools/repack.sh

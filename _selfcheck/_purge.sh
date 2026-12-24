#!/usr/bin/env bash
# 最终清理：回归测试会生成假包，跑完必须删掉，避免被当成真实产物发出去
set -u
cd "$(dirname "$0")/.." || exit 1
echo "=== 待删的测试产物 ==="
for f in dist/lz4kds侧载-*.zip; do
  [ -f "$f" ] || continue
  abs="$(pwd)/$(basename "$f")"
  printf '  %s (%s B) ... ' "${f}" "$(stat -c %s "$f")"
  rm -f "$abs" && echo 已删
done
echo
echo "=== dist 最终状态 ==="
ls -la dist/

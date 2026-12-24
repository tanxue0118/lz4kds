#!/usr/bin/env bash
echo "=== 依赖探测 ==="
for c in zip unzip python3 python sha256sum strings; do
  printf '%-12s ' "$c"
  if command -v "$c" >/dev/null 2>&1; then command -v "$c"; else echo "NONE"; fi
done
echo
echo "=== PATH ==="
echo "$PATH" | tr ':' '\n' | head -20

#!/usr/bin/env bash
cd "$(dirname "$0")/.." || exit 1
echo "=== 全部模板脚本语法 ==="
for f in 模块模板/一加/*.sh 模块模板/一加/preinit/preinit.conf 模块模板/小米/*.sh tools/repack.sh pipeline.sh; do
  printf '  %-46s ' "$f"
  if sh -n "$f" 2>/dev/null; then echo OK; else echo FAIL; fi
done

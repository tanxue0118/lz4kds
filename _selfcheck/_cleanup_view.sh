#!/usr/bin/env bash
cd /d/download/ProcessKill/lz4kds || exit 1
echo "=== 本次测试生成的假包（要删）==="
ls -la dist/lz4kds侧载-*.zip 2>/dev/null || echo "  (无)"
echo
echo "=== dist 里该留的 ==="
ls -la dist/
echo
echo "=== 测试脚本（保留还是删？先列出来）==="
ls -la _*.sh 2>/dev/null
echo
echo "=== archive/reference-packages/op13-zram-extend 解包目录大小 ==="
du -sh archive/reference-packages/op13-zram-extend 2>/dev/null

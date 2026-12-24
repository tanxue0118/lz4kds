#!/usr/bin/env bash
cd /d/download/ProcessKill/lz4kds || exit 1
echo "=== source-oplus/sddc sddc_stat 输出键 ==="
grep -n "seq_printf" source-oplus/sddc/crystal_sddc.c | head -30
echo
echo "=== oplus 模板 service.sh 读取的 sddc_stat 键 ==="
grep -oE "^\\\\s*\(enabled|aliases|deltas|saved_bytes|decode_failures|conversion_failures\)" /dev/null 2>/dev/null
grep -n "saved_bytes\|aliases\|deltas\|decode_failures\|conversion_failures" "模块模板/一加/service.sh"
echo
echo "=== 内核实际输出的键（从 source-oplus 找） ==="
grep -nE '"(enabled|aliases|deltas|saved_bytes|decode_failures|conversion_failures)' source-oplus/sddc/crystal_sddc.c | head -20

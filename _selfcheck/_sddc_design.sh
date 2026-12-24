#!/usr/bin/env bash
cd "$(dirname "$0")/.." || exit 1
D=source-xiaomi/sddc/DESIGN.md
echo "================= DESIGN.md 里 REF/ALIAS/DELTA 的定义 ================="
grep -nE 'REF|ALIAS|DELTA|alias|delta|reference' "$D" 2>/dev/null | head -40 | sed 's/^/  /'

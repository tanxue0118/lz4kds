#!/usr/bin/env bash
cd "$(dirname "$0")/.." || exit 1

echo "================= source-xiaomi（Crystal 完整驱动）依赖什么 ================="
echo "--- 它 include 的私有头 ---"
grep -rhoE '#include <[^>]*>' source-xiaomi/ 2>/dev/null | grep -vE '<(linux|asm|net|uapi|crypto|trace|generated)/' | sort -u | head -20 | sed 's/^/  /'
grep -rhoE '#include "[^"]*"' source-xiaomi/ 2>/dev/null | sort -u | head -20 | sed 's/^/  /'

echo
echo "--- 它用标准 zs_* 还是 zs_*_oplus ---"
grep -rhoE '\bzs_[a-z_]+' source-xiaomi/ 2>/dev/null | sort -u | sed 's/^/  /'

echo
echo "--- 是否有 oplus 私有 API ---"
grep -rhoE '\boplus_[a-z_]+\b' source-xiaomi/ 2>/dev/null | sort -u | sed 's/^/  /' || echo "  (无)"

echo
echo "================= source-xiaomi 的 Makefile 是否树外可编 ================="
head -20 source-xiaomi/Makefile | sed 's/^/  /'

echo
echo "================= 这份能不能装到一加设备上？================"
echo "  source-xiaomi 编出来的 KO 名：" 
grep -nE 'obj-m|zram-y' source-xiaomi/Makefile | head -10 | sed 's/^/    /'

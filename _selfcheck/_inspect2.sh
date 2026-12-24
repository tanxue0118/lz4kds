#!/usr/bin/env bash
cd /d/download/ProcessKill/lz4kds || exit 1
echo "=== dist ==="; ls -la dist 2>/dev/null
echo; echo "=== 所有 .ko 体积（排除内核树/归档树） ==="
find . -name '*.ko' -not -path './work/*' -not -path './archive/legacy-work/*' -printf '%10s  %p\n' 2>/dev/null | sort -n
echo; echo "=== xaga page_size.txt 原始字节 ==="; od -c "devices/xaga-5.10.66-android12/page_size.txt"
echo; echo "=== xaga build.conf ==="; cat "devices/xaga-5.10.66-android12/build.conf"
echo; echo "=== xaga modules 目录 ==="; ls -la "devices/xaga-5.10.66-android12/modules__vendor_lib_modules" | head
echo; echo "=== work/xaga build.log 尾部 ==="; tail -40 "work/xaga-5.10.66-android12/build.log" 2>/dev/null || echo "(无日志)"

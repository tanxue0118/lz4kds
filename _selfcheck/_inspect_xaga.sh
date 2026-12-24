#!/usr/bin/env bash
# 只读取证包关键字段，不写任何文件
D="/d/download/ProcessKill/lz4kds/devices/xaga-5.10.66-android12"
echo "=== 00_summary ==="; cat "$D/00_summary.txt"
echo; echo "=== uname ==="; cat "$D/uname.txt"
echo; echo "=== page_size ==="; cat "$D/page_size.txt"
echo; echo "=== RESULT.md ==="; cat "$D/RESULT.md"
echo; echo "=== CONFIG 关键项 ==="
grep -nE "^CONFIG_(ZRAM|ZSMALLOC|CRYPTO_LZ4|CRYPTO_LZ4HC|CRYPTO_ZSTD|CRYPTO_LZO|CRYPTO_842|MODVERSIONS|LZ4_COMPRESS|MODULE_SIG)" "$D/config.txt"
echo; echo "=== vendor_module_list 里 zram/zsmalloc/lz4 ==="
grep -iE "zram|zsmalloc|lz4|zstd" "$D/vendor_module_list.txt"
echo; echo "=== 目录 ==="
ls -la "$D" | head -40

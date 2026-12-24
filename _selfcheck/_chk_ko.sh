#!/usr/bin/env bash
cd /d/download/ProcessKill/lz4kds || exit 1
echo "=== 标准 zram.ko（xaga 原厂 5.10）backends 字符串 ==="
strings "devices/xaga-5.10.66-android12/modules__vendor_lib_modules/zram.ko" | grep -E '^(lzo|lzo-rle|lz4|lz4hc|842|zstd|deflate|lz4kd|lz4kds)$' | sort -u
echo
echo "=== xaga 原厂 zram.ko 的 vermagic ==="
strings "devices/xaga-5.10.66-android12/modules__vendor_lib_modules/zram.ko" | grep -m1 vermagic
echo
echo "=== xaga zram.ko 里 zram_algo/hybridswap 出现次数 ==="
strings "devices/xaga-5.10.66-android12/modules__vendor_lib_modules/zram.ko" | grep -cE 'zram_algo|hybridswap'
echo
echo "=== dist/zram-android15-6.6.ko backends ==="
strings dist/zram-android15-6.6.ko | grep -E '^(lzo|lzo-rle|lz4|lz4hc|842|zstd|deflate|lz4kd|lz4kds)$' | sort -u
echo
echo "=== dist/zram-android15-6.6.ko 依赖 ==="
strings dist/zram-android15-6.6.ko | grep -E '^depends=|^intree=|^name='

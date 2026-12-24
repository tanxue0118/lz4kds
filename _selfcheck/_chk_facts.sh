#!/usr/bin/env bash
cd /d/download/ProcessKill/lz4kds || exit 1
echo "=== dist KO 里 hybridswap 相关字符串 ==="
strings dist/zram-android15-6.6.ko | grep -i hybridswap | head -20
echo "(空 = 一个都没有)"
echo
echo "=== dist KO 是否有 lzo（默认算法线索） ==="
strings dist/zram-android15-6.6.ko | grep -xE 'lzo|lzo-rle' | sort -u
echo
echo "=== source-xiaomi num_devices 默认值 ==="
sed -n '78,82p' source-xiaomi/zram_drv.c
echo
echo "=== source-xiaomi Makefile 里有没有定义 DEF_COMP / LOCK_DEF_COMP ==="
grep -n "DEF_COMP" source-xiaomi/Makefile || echo "(Makefile 完全没有定义 DEF_COMP)"
echo
echo "=== source-xiaomi zram_drv.h 里 DEF_COMP 的兜底值 ==="
sed -n '38,42p' source-xiaomi/zram_drv.h
echo
echo "=== source-oplus zram_drv.c nodegrade 拦截条件 ==="
sed -n '1055,1080p' source-oplus/zram_drv.c

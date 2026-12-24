#!/system/bin/sh
# 用法: sh run-one.sh <结果目录名> [算法顺序，默认 "lz4kds lz4"]
D=/data/local/tmp/zram-bench-package
R=$D/results/$1
ORDER=${2:-"lz4kds lz4"}
setenforce 0
cd "$D" || exit 1
ALGOS="$ORDER" FIO_RUNTIME=15 IO_ORDERS=0 FIXED_DDR_MTS=6389 RESULT_DIR="$R" sh "$D/zram-bench.sh"
RC=$?
setenforce 1
echo "BENCH_RC=$RC"
echo "SELINUX=$(getenforce)"

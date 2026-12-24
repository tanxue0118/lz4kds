#!/system/bin/sh
cd /data/local/tmp/zram-bench-package || exit 1
export ALGOS="lz4kds lz4"
export BASELINE=lz4
export FIO_RUNTIME=30
export IO_ORDERS="0 1 2 3"
export RESULT_DIR=/data/local/tmp/zram-bench-package/results/main
sh zram-bench.sh

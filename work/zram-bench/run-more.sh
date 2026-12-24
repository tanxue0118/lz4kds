#!/system/bin/sh
# 连续跑 3 轮，用于判断差异是否稳定（README 建议 3 次以上）
cd /data/local/tmp/zram-bench-package || exit 1
for i in 2 3; do
  echo "########## round $i ##########"
  ALGOS="lz4kds lz4" BASELINE=lz4 FIO_RUNTIME=30 IO_ORDERS="0 1 2 3" \
    RESULT_DIR=/data/local/tmp/zram-bench-package/results/main$i \
    sh zram-bench.sh
done

#!/usr/bin/env bash
# 把 DSH 自带的 python 挂进 PATH，然后跑 repack 测试
export PATH="/d/dsh-portable-full.tar.gz/dsh-portable-full/data/dsh-runtimes/dsh-next-primary-runtime/dependencies/python:$PATH"
command -v python && python -V
echo "----"
bash /d/download/ProcessKill/lz4kds/_test_repack_fix.sh

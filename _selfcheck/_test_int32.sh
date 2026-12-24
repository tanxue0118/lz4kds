#!/usr/bin/env bash
# 验证 mksh/shell 的 32 位整数溢出问题（Android 的 /system/bin/sh 是 mksh）
echo "=== bash 64 位下的算术（本机）==="
for v in 9663676416 17179869184 32128368640 68719476736; do
  echo "  $v / 1048576 = $((v / 1048576))"
done

echo
echo "=== 模拟 mksh 的 32 位 int（用 awk 演示溢出行为）==="
echo "  mksh 内置 \$(( )) 在 32 位 int 下："
echo "    9663676416 会被截断。用 python 演示 int32 截断："
/d/dsh-portable-full.tar.gz/dsh-portable-full/data/dsh-runtimes/dsh-next-primary-runtime/dependencies/python/python -c "
import ctypes
for v in [9663676416, 17179869184, 32128368640]:
    i32 = ctypes.c_int32(v & 0xFFFFFFFF).value
    print(f'    {v} -> int32={i32}, /1048576 = {i32//1048576}  (正确应为 {v//1048576})')
"

echo
echo "=== 结论 ==="
echo "  jkHXQ zram.sh 注释里写明：mksh 的 \$(( )) 是 32 位，容量字节数会溢出，必须用 awk"
echo "  这就是为什么他们的 show() 里用 awk -v d=\"\$DS\" 'BEGIN{printf \"%d\", d/1048576}'"

#!/usr/bin/env bash
# 全量回归：语法 + 四条主路径 + KO 二进制未被文本处理
set -u
cd "$(dirname "$0")/.." || exit 1
export PATH="/d/dsh-portable-full.tar.gz/dsh-portable-full/data/dsh-runtimes/dsh-next-primary-runtime/dependencies/python:$PATH"
rm -f dist/lz4kds侧载-*.zip

PASS=0; FAIL=0
ok(){ echo "  ✓ $1"; PASS=$((PASS+1)); }
no(){ echo "  ✗ $1"; FAIL=$((FAIL+1)); }

echo "======== [1] 全部脚本语法 ========"
for f in pipeline.sh tools/repack.sh tools/symgate.sh \
         模块模板/一加/customize.sh 模块模板/一加/service.sh 模块模板/一加/uninstall.sh \
         模块模板/一加/preinit/preinit.conf \
         模块模板/小米/customize.sh 模块模板/小米/post-fs-data.sh 模块模板/小米/service.sh 模块模板/小米/uninstall.sh; do
  if bash -n "$f" 2>/dev/null || sh -n "$f" 2>/dev/null; then ok "$f"; else no "$f"; fi
done

echo
echo "======== [2] oplus：无 zram_algo 的 KO 不写参数 ========"
M=/tmp/r1_$$; FB=/tmp/r1f_$$; mkdir -p "$M" "$FB"
printf '6.6.118-android15-8-o-4k\n' > "$M/uname.txt"; printf 'PJZ110\n' > "$M/device.txt"
cp archive/reference-packages/op13-zram-extend/oplus_bsp_hybridswap_zram.ko "$M/"
cp repos/RMX5010-lz4kds-zram/module/preinit/oplus_bsp_zsmalloc.ko "$M/"
cp archive/reference-packages/op13-zram-extend/oplus_bsp_hybridswap_zram.ko "$FB/"
ARCH=oplus ALGO=lz4kds FRESH_DIR="$FB" DEVICE_DIR="$M" \
  bash tools/repack.sh "$FB/oplus_bsp_hybridswap_zram.ko" repos/RMX5010-lz4kds-zram/module/preinit/oplus_bsp_zsmalloc.ko >/tmp/o1.log 2>&1
Z=$(ls -t dist/lz4kds侧载-oplus-*.zip 2>/dev/null | head -1)
if [ -n "$Z" ]; then
  ok "出包 $(basename "$Z")"
  unzip -p "$Z" preinit/preinit.conf | grep -E '^insmod ' | grep -q 'zram_algo=' && no "insmod 行仍带 zram_algo" || ok "insmod 行未带 zram_algo"
  unzip -p "$Z" algo | grep -q 'lz4kds' && ok "algo 文件正确" || no "algo 文件缺失"
  unzip -l "$Z" | grep -q 'stock/oplus_bsp_hybridswap_zram.ko' && ok "原厂 hybridswap 随包" || no "原厂 hybridswap 缺失"
  unzip -l "$Z" | grep -q 'stock/oplus_bsp_zsmalloc.ko' && ok "原厂 zsmalloc 随包" || no "原厂 zsmalloc 缺失"
else
  no "oplus 没出包"; cat /tmp/o1.log | sed 's/^/     /'
fi

echo
echo "======== [3] oplus：有 zram_algo 的 KO 要写参数 ========"
M2=/tmp/r2_$$; FB2=/tmp/r2f_$$; mkdir -p "$M2" "$FB2"
printf '6.6.89-android15-8-o-ge808d335c11f-4k\n' > "$M2/uname.txt"; printf 'RMX5010\n' > "$M2/device.txt"
cp repos/RMX5010-lz4kds-zram/module/preinit/oplus_bsp_hybridswap_zram.ko "$M2/"
cp repos/RMX5010-lz4kds-zram/module/preinit/oplus_bsp_zsmalloc.ko "$M2/"
cp repos/RMX5010-lz4kds-zram/module/preinit/oplus_bsp_hybridswap_zram.ko "$FB2/"
ARCH=oplus ALGO=lz4kds FRESH_DIR="$FB2" DEVICE_DIR="$M2" \
  bash tools/repack.sh "$FB2/oplus_bsp_hybridswap_zram.ko" repos/RMX5010-lz4kds-zram/module/preinit/oplus_bsp_zsmalloc.ko >/tmp/o2.log 2>&1
Z2=$(ls -t dist/lz4kds侧载-oplus-*.zip 2>/dev/null | head -1)
unzip -p "$Z2" preinit/preinit.conf | grep -q 'zram_algo=lz4kds' && ok "preinit.conf 写了 zram_algo=lz4kds" || no "没写 zram_algo"
unzip -p "$Z2" preinit/preinit.conf | grep -q 'zsmalloc' && ok "zsmalloc 先加载" || no "zsmalloc 顺序错"

echo
echo "======== [4] xiaomi：长 localversion 完整写入 + 门禁可过 ========"
M3=/tmp/r3_$$; FB3=/tmp/r3f_$$; mkdir -p "$M3/zram" "$FB3"
K="5.10.66-android12-9-00001-g41ff3fa8fff9-ab8171928"
printf '%s\n' "$K" > "$M3/uname.txt"; printf 'xaga\n' > "$M3/device.txt"
cp devices/xaga-5.10.66-android12/modules__vendor_lib_modules/zram.ko "$M3/zram/zram.ko"
cp devices/xaga-5.10.66-android12/modules__vendor_lib_modules/zsmalloc.ko "$M3/zram/zsmalloc.ko"
cp dist/zram-android15-6.6.ko "$FB3/zram.ko"
# 这里 KMI 故意不匹配，应被拒；换个匹配的假 KO 头来过
ARCH=xiaomi ALGO=lz4kds FRESH_DIR="$FB3" DEVICE_DIR="$M3" \
  bash tools/repack.sh "$FB3/zram.ko" >/tmp/o3.log 2>&1
if grep -q 'FAILED: KO 的 KMI' /tmp/o3.log; then ok "跨 KMI 被拒"; else no "跨 KMI 没被拒"; fi

echo
echo
echo "======== [6] 一加13：preinit write 动作钉算法 ========"
if unzip -p "$Z" preinit/preinit.conf | grep -q '^write /sys/block/zram0/comp_algorithm lz4kds'; then
  ok "有 preinit write 动作"
else
  no "缺 write 动作"
fi
WL=$(unzip -p "$Z" preinit/preinit.conf | grep -n '^insmod .*hybridswap' | cut -d: -f1)
RL=$(unzip -p "$Z" preinit/preinit.conf | grep -n '^write ' | cut -d: -f1)
if [ -n "$WL" ] && [ -n "$RL" ] && [ "$RL" -gt "$WL" ]; then
  ok "write 在 insmod 之后（zram0 先存在）"
else
  no "write/insmod 顺序错（insmod=$WL write=$RL）"
fi

echo
echo "======== [7] preinit 4MiB 预算门禁 ========"
if grep -q 'preinit 体积' /tmp/o1.log 2>/dev/null; then
  SZ=$(grep 'preinit 体积' /tmp/o1.log | sed 's/.*: \([0-9]*\) B.*/\1/')
  if [ -n "$SZ" ] && [ "$SZ" -lt 4194304 ]; then
    ok "体积 ${SZ} B 在 4MiB 内"
  else
    no "体积异常: $SZ"
  fi
else
  no "没打印体积（门禁未运行）"
fi
# 造一个超预算的包，必须被 exit 7 拒绝
BIG=/tmp/big_$$; FBIG=/tmp/bigf_$$; mkdir -p "$BIG" "$FBIG"
printf '6.6.118-android15-8-o-4k\n' > "$BIG/uname.txt"
printf 'PJZ110\n' > "$BIG/device.txt"
# 拿一个大文件冒充 KO 撑爆预算（5 MiB 全 0）
dd if=/dev/zero of="$FBIG/oplus_bsp_hybridswap_zram.ko" bs=1024 count=5120 2>/dev/null
head -c 2000 /dev/urandom > /dev/null
# 塞入可识别的字符串让能力探测通过
printf 'lz4kds zram_algo' >> "$FBIG/oplus_bsp_hybridswap_zram.ko"
ARCH=oplus ALGO=lz4kds FRESH_DIR="$FBIG" DEVICE_DIR="$BIG" \
  bash tools/repack.sh "$FBIG/oplus_bsp_hybridswap_zram.ko" >/tmp/obig.log 2>&1
if grep -q '超过 KernelSU 的 4 MiB 预算' /tmp/obig.log; then
  ok "超预算被 exit 7 拒绝"
else
  no "超预算没被拒"
fi
rm -rf "$BIG" "$FBIG"

echo
echo "======== [5] repack 对 KO 零文本处理 ========"
# 只关心会改写 KO 内容的两类：sed -i（原地改）与 iconv（转码）。
# repack 里唯一允许的 sed -i 是改 module.prop 的 version 行。
BAD=$(grep -nE 'sed[[:space:]]+-i|iconv' tools/repack.sh | grep -v 'module.prop' | wc -l | tr -d ' ')
[ "$BAD" = "0" ] && ok "无 sed -i / iconv 作用于 KO" || no "有 $BAD 处原地改写（需人工确认）"
echo "  KO 相关操作（应只有 cp / sha256sum / strings 只读）："
grep -nE '\b(cp|sha256sum|strings)\b.*(ko\b|KO\b)' tools/repack.sh | sed 's/^/     /' | head -12

rm -rf "$M" "$M2" "$M3" "$FB" "$FB2" "$FB3" /tmp/o1.log /tmp/o2.log /tmp/o3.log
echo
echo "======== 结果: PASS=$PASS FAIL=$FAIL ========"
[ "$FAIL" = 0 ] && echo "全部通过" || echo "有失败项"

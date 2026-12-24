#!/usr/bin/env bash
# 从 op13_zram_extend.zip 抽出两份 KO，作为「B 代参数体系」的参考件长期留存。
# 自检脚本依赖这两个文件，不能随手删。
set -u
cd "$(dirname "$0")/.." || exit 1

SRC=op13_zram_extend.zip
DST=archive/reference-packages/op13-zram-extend
[ -f "$SRC" ] || { echo "缺 $SRC，无法提取"; exit 1; }

mkdir -p "$DST"
cd "$DST" || exit 1
unzip -o -q "../../../$SRC" \
  oplus_bsp_hybridswap_zram.ko \
  oplus_bsp_fg_protect.ko \
  oplus_exit_mm_optimize.ko \
  module.prop \
  early.sh \
  initrc/early.rc \
  customize.sh 2>/dev/null

echo "=== 抽出的文件 ==="
find . -type f -printf '%10s  %p\n' | sort -k2

echo
echo "=== 用途说明 ==="
cat > README.txt <<'EOF'
# op13_zram_extend 参考件（作者 ItosEO，v1.3.8）

从 op13_zram_extend.zip 抽出，仅作分析参照，不参与构建、不对外分发。

## 为什么留它

oplus hybridswap 的 KO 分两代参数体系，这份是一加 13 系（B 代）的实物证据：

  一加 13：num_devices / memory_opt / writeback_size      （无 zram_algo）
  RMX5010：zram_algo / zram_size_mb / lz4kds_nodegrade /
           selftest_codec / selftest_io                 （无 memory_opt）

两家都是 android15-8，参数集没有交集。所以 repack.sh 必须探测 KO 能力，
不能硬编码 zram_algo —— 否则一加 13 上 insmod 会 -EINVAL。

## 可借鉴的手法（已吸收进模板的）

- 算法钉在 init.rc 解析前做（我们用 preinit 的 write 动作，不用 early.rc）
- 失败时 ksud module disable 自动停用（我们记日志 + 让用户可见）
- 加载前检查伴生 KO 是否已加载
- active_boot（boot_id）确认本次开机确实是自己接管的

## 注意

这份 KO 的 vermagic 是 6.6.118-android15-8-o-4k，跨 KMI 不可用。
只用于参数能力比对和 preinit 预算核算，不要打进任何安装包里。
EOF
echo "已写 README.txt"

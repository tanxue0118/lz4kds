#!/usr/bin/env bash
cd "$(dirname "$0")/.." || exit 1

echo "================= 关键问题：一加能不能用「标准 zram.ko」替换 ================="
echo
echo "两条路线对比："
echo
echo "【路线 1】一加原厂 = oplus_bsp_hybridswap_zram.ko"
echo "  来源：OPPO 私有，需 vendor/oplus/kernel/mm/hybridswap_zram"
echo "  依赖：11 个 zs_*_oplus + oplus_mm_* 框架 + ../kernel/oplus_cpu/... 头"
echo "  能不能用 ACK 编：不能（ACK 没这些私有符号）"
echo "  能不能用厂商树编：能（pipeline.sh 的 oplus 分支就是干这个）"
echo
echo "【路线 2】Crystal 完整驱动 = 标准 zram.ko（source-xiaomi）"
echo "  来源：Crystal HybridSwap（GPL 公开代码）"
echo "  依赖：只用标准 zs_*，无 oplus 私有 API"
echo "  能不能用 ACK 编：能（Makefile 明确写了 out-of-tree 用法）"
echo "  能不能装到一加：取决于下面几点"
echo

echo "================= 装到一加的前提条件 ================="
cat <<'EOF'
  ① 内核必须 CONFIG_ZRAM=m（模块形态），不能是 y（编进内核）
     - 一加原厂是 m（有 oplus_bsp_hybridswap_zram.ko 这个文件就说明是 m）
     - 但原厂那个 KO 是「私有驱动」，不是标准 zram

  ② 原厂 KO 必须能 rmmod
     - 如果一加 13 在 early-init 用 bind mount 抢载并 hold 住，rmmod 会失败
     - 这时 post-fs-data 的「rmmod → insmod」路径走不通

  ③ 符号必须对得上
     - 标准 zs_* 在 GKI 内核里都是 EXPORT_SYMBOL 的
     - 但一加厂商内核可能只导出 zs_*_oplus，不导出标准 zs_*
     - 这一点必须用设备 kallsyms 验证

  ④ 原来的 hybridswap 功能会消失
     - 标准 zram.ko 没有 hybridswap 回写/swapd/memcg 策略
     - 一加系统的内存管理可能依赖这些节点
EOF

echo
echo "================= 我们能不能验证 ③ ================="
echo "  需要一台一加设备的 kallsyms.txt。当前 devices/ 下只有："
ls -1 devices/ | grep -v TEMPLATE | sed 's/^/    /'
echo "  没有一加设备取证，所以 ③ 无法验证。"

#!/usr/bin/env bash
# 小米路线端到端：拿现成 KO → pack-ko.sh → 检查包内容
set -u
cd "$(dirname "$0")/.." || exit 1
export PATH="/d/dsh-portable-full.tar.gz/dsh-portable-full/data/dsh-runtimes/dsh-next-primary-runtime/dependencies/python:/usr/bin:/bin"
rm -f dist/lz4kds侧载-*.zip

echo "=============================================================="
echo " 小米路线端到端演练"
echo "=============================================================="

# 用现有 ACK 产物 + 模拟一台 6.6.144 的小米设备
KO=dist/zram-android15-6.6.ko
D=/tmp/mi_$$; mkdir -p "$D/modules"
printf '6.6.144-android15-8-g1234567-ab890\n' > "$D/uname.txt"
printf 'houji\n' > "$D/device.txt"
printf '23127PN0CC\n' > "$D/model.txt"
printf 'Xiaomi\n' > "$D/brand.txt"
# 用 ACK 产物冒充原厂 zram.ko 作回滚件（真实场景是设备上的原厂 KO）
cp "$KO" "$D/modules/zram.ko"
printf 'zsmalloc-fake\n' > "$D/modules/zsmalloc.ko"

echo
echo "--- 设备信息 ---"
for f in device.txt model.txt brand.txt uname.txt; do
  printf '  %-12s %s\n' "$f" "$(tr -d '\r\n' < "$D/$f")"
done

echo
echo "--- 打包 ---"
bash pack-ko.sh "$KO" "$D" 2>&1 | grep -vE '^\s*$' | sed 's/^/  /'

Z=$(ls -t dist/lz4kds侧载-xiaomi-*.zip 2>/dev/null | head -1)
if [ -n "$Z" ]; then
  echo
  echo "--- 包内容 ---"
  unzip -l "$Z" | grep -E '\.sh|\.ko|\.prop|sha256|target|preinit' | sed 's/^/  /'

  echo
  echo "--- 关键检查 ---"
  printf '  %-40s ' "zram.ko 已注入"
  unzip -l "$Z" | grep -q ' zram.ko$' && echo 在 || echo 缺
  printf '  %-40s ' "stock/zram.ko 回滚件"
  unzip -l "$Z" | grep -q 'stock/zram.ko' && echo 在 || echo 缺
  printf '  %-40s ' "sha256 指纹"
  unzip -l "$Z" | grep -q 'zram.ko.sha256' && echo 在 || echo 缺
  printf '  %-40s ' ".target_device"
  unzip -l "$Z" | grep -q '.target_device' && echo 在 || echo 缺
  printf '  %-40s ' ".target_kernel"
  unzip -l "$Z" | grep -q '.target_kernel' && echo 在 || echo 缺
  printf '  %-40s ' "post-fs-data.sh（热替换）"
  unzip -l "$Z" | grep -q 'post-fs-data.sh' && echo 在 || echo 缺
  printf '  %-40s ' "没有 preinit/（小米不走 preinit）"
  unzip -l "$Z" | grep -q 'preinit/' && echo "有（不对）" || echo "正确"

  echo
  echo "--- target_kernel 内容（必须完整）---"
  echo "  期望: 6.6.144-android15-8-g1234567-ab890"
  echo "  实际: $(unzip -p "$Z" .target_kernel)"
fi

rm -rf "$D"
rm -f dist/lz4kds侧载-*.zip

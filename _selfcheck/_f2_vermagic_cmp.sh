#!/usr/bin/env bash
cd /d/download/ProcessKill/lz4kds || exit 1
echo "================= 三份 KO 的 vermagic 对比 ================="
printf '%-46s %s\n' "来源" "vermagic"
printf '%-46s %s\n' "----------------------------------------------" "-----------------------------"
for pair in \
  "_tmp_f2/lkm/oplus_bsp_hybridswap_zram.ko|朋友 (Overflow)" \
  "archive/reference-packages/op13-zram-extend/oplus_bsp_hybridswap_zram.ko|op13 (ItosEO, 一加13)" \
  "repos/RMX5010-lz4kds-zram/module/preinit/oplus_bsp_hybridswap_zram.ko|jkHXQ (RMX5010)" \
  "dist/zram-android15-6.6.ko|我们的 ACK 产物" ; do
  f=${pair%%|*}; name=${pair##*|}
  [ -f "$f" ] || continue
  vm=$( (strings "$f" 2>/dev/null || grep -aoE '[ -~]{4,}' "$f") | grep -m1 '^vermagic=' | cut -d= -f2- | awk '{print $1}')
  printf '%-46s %s\n' "$name" "$vm"
done

echo
echo "================= 关键观察 ================="
cat <<'EOF'
  朋友那份:  6.6.127-4k-g46a034eca005-dirty
             ↑ 没有 android15-8 段！

  这意味着什么：
    - 它是从「非 GKI 标注」的内核树编的（自己去掉了 androidXX 标识，或自定义内核）
    - 这种 vermagic 的 KO，加载时 same_magic() 比对方式不同
    - 在标准 GKI 设备上可能加载失败，除非目标内核也是同源自定义内核

  op13 那份: 6.6.118-android15-8-o-4k
             ↑ 有完整 KMI 段，标准 OPPO 厂商内核

  jkHXQ 那份: 6.6.89-android15-8-o-ge808d335c11f-4k
             ↑ 同上

  我们的 ACK: 6.6.144-android15-8-maybe-dirty-4k
             ↑ 有 KMI 段（-maybe-dirty 是因为改过源码）
EOF

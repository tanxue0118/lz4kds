#!/usr/bin/env bash
cd "$(dirname "$0")/.." || exit 1
echo "=== A 代（source-oplus）sddc_stat 键 ==="
sed -n '/sddc_stat_show/,/^}/p' source-oplus/zram_drv.c | grep -oE '"[a-z_]+: ' | tr -d '": ' | sort > /tmp/a_keys.txt
cat /tmp/a_keys.txt | tr '\n' ' '; echo

echo
echo "=== B 代（source-xiaomi）sddc_stat 键 ==="
sed -n '/sddc_stat_show/,/^}/p' source-xiaomi/zram_drv.c | grep -oE '"[a-z_]+: ' | tr -d '": ' | sort > /tmp/b_keys.txt
cat /tmp/b_keys.txt | tr '\n' ' '; echo

echo
echo "=== 两代共有键 ==="
comm -12 /tmp/a_keys.txt /tmp/b_keys.txt | tr '\n' ' '; echo

echo
echo "=== action.sh 里 grep 的键 ==="
grep -oE '\^(enabled\|[a-z_|]+)' 模块模板/一加/action.sh | head -1
grep -oE 'enabled\|[a-z_|]+' 模块模板/一加/action.sh | head -1

echo
echo "=== 核对：action.sh 用的键是否都在共有集合里 ==="
for k in enabled refs aliases deltas saved_bytes conversion_failures decode_failures; do
  if comm -12 /tmp/a_keys.txt /tmp/b_keys.txt | grep -qx "$k"; then
    printf '  %-22s 共有 ✓\n' "$k"
  else
    printf '  %-22s 不是共有 ✗ (A:%s B:%s)\n' "$k" \
      "$(grep -cx "$k" /tmp/a_keys.txt)" "$(grep -cx "$k" /tmp/b_keys.txt)"
  fi
done
rm -f /tmp/a_keys.txt /tmp/b_keys.txt

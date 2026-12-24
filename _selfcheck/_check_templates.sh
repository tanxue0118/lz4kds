#!/usr/bin/env bash
# 模板语法自检（只做 sh -n，不改任何文件）
cd "$(dirname "$0")" || exit 1
fail=0
for f in \
  模块模板/一加/customize.sh \
  模块模板/一加/service.sh \
  模块模板/一加/uninstall.sh \
  模块模板/一加/preinit/preinit.conf \
  模块模板/小米/customize.sh \
  模块模板/小米/post-fs-data.sh \
  模块模板/小米/service.sh \
  模块模板/小米/uninstall.sh ; do
  printf '%-42s ' "$f"
  if out=$(sh -n "$f" 2>&1); then
    echo "SYNTAX OK"
  else
    echo "SYNTAX FAIL: $out"
    fail=1
  fi
done
echo "---- 检查关键调用点 ----"
echo "[一加] service.sh 里硬编码 MOD 路径:"
grep -n '^MOD=' 模块模板/一加/service.sh || echo "  (无)"
echo "[小米] post-fs-data.sh 用 MODDIR:"
grep -n '^MODDIR=' 模块模板/小米/post-fs-data.sh || echo "  (无)"
exit $fail

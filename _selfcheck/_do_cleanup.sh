#!/usr/bin/env bash
# 清理：删本次测试生成的假包 + 把自检脚本收进 _selfcheck/
set -u
cd /d/download/ProcessKill/lz4kds || exit 1

echo "=== 删除测试生成的假安装包 ==="
for f in \
  "dist/lz4kds侧载-oplus-20261126-c46a5b85.zip" \
  "dist/lz4kds侧载-oplus-20261126-ec708383.zip" ; do
  abs="$(cd dist && pwd)/$(basename "$f")"
  printf '  %s ... ' "$abs"
  if [ -f "$abs" ]; then
    rm -f "$abs" && echo "已删"
  else
    echo "不存在"
  fi
done

echo
echo "=== 自检脚本收进 _selfcheck/ ==="
mkdir -p _selfcheck
for f in _check_templates.sh _chk_dist_ko.sh _chk_facts.sh _chk_ko.sh _chk_sddc_keys.sh \
         _chk_target_kernel.sh _cmp_oplus_kos.sh _dep.sh _inspect2.sh _inspect_xaga.sh \
         _regress.sh _run_with_py.sh _test_kmi_gate.sh _test_repack_fix.sh _test_repack_oplus.sh \
         _test_repack_oplus2.sh _test_service.sh _test_templates.sh _test_xiaomi_pfd.sh \
         _unpack_op13.sh _cleanup_view.sh ; do
  if [ -f "$f" ]; then mv -f "$f" _selfcheck/ && echo "  moved: $f"; fi
done

echo
echo "=== dist 现状 ==="
ls -la dist/
echo
echo "=== 根目录残留 _*.sh ==="
ls _*.sh 2>/dev/null || echo "  (无)"
echo
echo "=== _selfcheck/ ==="
ls _selfcheck/

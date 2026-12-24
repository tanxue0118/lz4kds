#!/system/bin/sh
# 卸载清理
#
# 要清的东西：
#   1) ksud 的 preinit 同步副本（否则卸载后内核 runner 仍照旧副本 insmod）
#   2) 模块自身的 algo / 指纹 / 日志
#
# preinit 副本的真实路径由 ksud 决定，按 preinit_ksu_dir() 的优先序依次清：
#   /metadata/vold/ksu/       （uapi>=6 且 /metadata/vold 存在时首选）
#   /metadata/watchdog/ksu/
#   /metadata/ksu/
MODDIR=${0%/*}
ID=$(grep -m1 '^id=' "$MODDIR/module.prop" 2>/dev/null | cut -d= -f2 | tr -d ' \r\n')
[ -n "$ID" ] || ID=lz4kds_sidecar

for base in /metadata/vold/ksu /metadata/watchdog/ksu /metadata/ksu; do
	rm -rf "$base/preinit/$ID" 2>/dev/null
	rm -rf "$base/preinit/.$ID.tmp" "$base/preinit/.$ID.old" 2>/dev/null
done

rm -f "$MODDIR/algo" "$MODDIR/ko.sha256" 2>/dev/null
rm -f "$MODDIR/selftest.log" "$MODDIR/selftest.log.old" 2>/dev/null

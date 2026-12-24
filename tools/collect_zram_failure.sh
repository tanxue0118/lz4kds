#!/system/bin/sh
# collect_zram_failure.sh — collect evidence after Xiaomi zram.ko insmod failure
# Run as root. Writes only under /sdcard/lz4kds_zram_diag_*/.

set -u

MODDIR=/data/adb/modules/lz4kds_sidecar
DEVICE=$(getprop ro.product.device 2>/dev/null | tr -cd 'A-Za-z0-9._-')
[ -n "$DEVICE" ] || DEVICE=unknown
STAMP=$(date '+%Y%m%d_%H%M%S' 2>/dev/null)
[ -n "$STAMP" ] || STAMP=unknown
OUT="/sdcard/lz4kds_zram_diag_${DEVICE}_${STAMP}"
mkdir -p "$OUT" || { echo "Cannot create $OUT"; exit 1; }

log() { echo "[diag] $*"; }

if [ "$(id -u 2>/dev/null)" != "0" ]; then
	echo "Run as root: su -c 'sh /data/local/tmp/collect_zram_failure.sh'"
	exit 1
fi

{
	echo "device=$(getprop ro.product.device 2>/dev/null)"
	echo "model=$(getprop ro.product.model 2>/dev/null)"
	echo "android=$(getprop ro.build.version.release 2>/dev/null)"
	echo "build=$(getprop ro.build.version.incremental 2>/dev/null)"
	echo "kernel=$(uname -r 2>/dev/null)"
	echo "page_size=$(getconf PAGE_SIZE 2>/dev/null)"
	echo "bootreason=$(getprop ro.boot.bootreason 2>/dev/null)"
	echo
	echo "=== loaded modules ==="
	grep -E '^(zram|zsmalloc) ' /proc/modules 2>/dev/null || true
	echo
	echo "=== zram state ==="
	for f in /sys/block/zram0/initstate /sys/block/zram0/disksize \
	         /sys/block/zram0/comp_algorithm /sys/block/zram0/mm_stat; do
		[ -r "$f" ] || continue
		echo "--- $f ---"
		cat "$f" 2>/dev/null
	done
	echo
	echo "=== swaps ==="
	cat /proc/swaps 2>/dev/null
	echo
	echo "=== installed module directory ==="
	ls -l "$MODDIR" "$MODDIR/stock" 2>/dev/null || true
} > "$OUT/device-state.txt" 2>&1

# Save the full kernel buffer before reboot; the exact Unknown symbol line is decisive.
dmesg > "$OUT/dmesg.txt" 2>&1 || true
grep -iE 'zram|zsmalloc|unknown symbol|disagrees about version|invalid module|unknown parameter|module verification|vermagic' \
	"$OUT/dmesg.txt" > "$OUT/dmesg-zram-filtered.txt" 2>/dev/null || true

# pstore may preserve an earlier boot's kernel log.
mkdir -p "$OUT/pstore"
for f in /sys/fs/pstore/console-ramoops* /sys/fs/pstore/dmesg-ramoops*; do
	[ -f "$f" ] && cp "$f" "$OUT/pstore/" 2>/dev/null
done

# Copy the two exact KOs used by the failed attempt, so their ELF/vermagic/imports can be checked.
for pair in "custom-zram.ko:$MODDIR/zram.ko" "stock-zram.ko:$MODDIR/stock/zram.ko" \
            "stock-zsmalloc.ko:$MODDIR/stock/zsmalloc.ko"; do
	name=${pair%%:*}
	src=${pair#*:}
	[ -f "$src" ] || continue
	cp "$src" "$OUT/$name" 2>/dev/null || continue
	{
		echo "=== $name ==="
		ls -l "$OUT/$name" 2>/dev/null
		sha256sum "$OUT/$name" 2>/dev/null || true
		if command -v strings >/dev/null 2>&1; then
			strings "$OUT/$name" 2>/dev/null | grep -E '^(vermagic|depends|name)=' || true
		fi
		if command -v file >/dev/null 2>&1; then file "$OUT/$name" 2>/dev/null; fi
	} >> "$OUT/module-files.txt"
done

# Find the stock zram files on standard DLKM mounts; record paths/hash for comparison.
{
	for d in /system_dlkm/flatten/lib/modules /system_dlkm/lib/modules \
	         /vendor_dlkm/lib/modules /vendor/lib/modules /odm/lib/modules; do
		[ -d "$d" ] || continue
		for f in "$d"/zram.ko "$d"/zram.ko.xz "$d"/zram.ko.gz "$d"/zram.ko.zst; do
			[ -f "$f" ] || continue
			echo "candidate=$f"
			ls -l "$f" 2>/dev/null
			sha256sum "$f" 2>/dev/null || true
		done
	done
} > "$OUT/dlkm-candidates.txt" 2>&1

TGZ="$OUT.tgz"
if command -v tar >/dev/null 2>&1; then
	( cd /sdcard && tar czf "$TGZ" "${OUT#/sdcard/}" ) || {
		log "tar failed; directory remains at $OUT"
		exit 1
	}
else
	log "tar unavailable; directory remains at $OUT"
	exit 1
fi

log "Collected diagnostics: $TGZ"
log "Pull from computer: adb pull $TGZ"
log "Send the tgz back; it contains no IMEI/serial collection."

#!/system/bin/sh
# extract_stock_zram.sh —— 只提取原厂 zram.ko（小米/标准 GKI 路线）
#
# 用途：LZ4KDS 侧载模块的 stock/ 回滚件。
#       repack.sh 需要它才能生成"加载失败自动还原原厂"的包。
#
# 全程只读：除 /sdcard 外不写任何位置，不改分区、不改 SELinux、不联网。
#
# 用法（手机端，需 su）：
#   adb push extract_stock_zram.sh /data/local/tmp/
#   adb shell su -c 'sh /data/local/tmp/extract_stock_zram.sh'
#
# 产物：/sdcard/lz4kds_stock/lz4kds_stock_<机型>.tgz
#   内含 zram.ko / zsmalloc.ko（若有）/ uname.txt / device.txt / SHA256SUMS.txt / MANIFEST.txt

set -u

OUT=/sdcard/lz4kds_stock
STAGE=$OUT/stage
DEVICE=$(getprop ro.product.device 2>/dev/null | tr -d ' \r\n')
[ -n "$DEVICE" ] || DEVICE=unknown
MODEL=$(getprop ro.product.model 2>/dev/null | tr -d '\r\n')
KREL=$(uname -r 2>/dev/null)

say() { echo "[stock] $*"; }
die() { echo "[stock] FATAL: $*" >&2; exit 1; }

say "机型=$DEVICE ($MODEL)"
say "内核=$KREL"

# ── root 检查 ──
[ "$(id -u 2>/dev/null)" = "0" ] || die "需要 root（su -c 'sh $0'）"

# ── 页大小门禁（16K 页设备与 4K 的 KO 不通用）──
PS=$(getconf PAGE_SIZE 2>/dev/null || echo 0)
say "PAGE_SIZE=$PS"
[ "$PS" = "4096" ] || echo "[stock] WARN: PAGE_SIZE=$PS，本侧载只支持 4096；提取仍继续，但 KO 对本机不可用"

rm -rf "$STAGE"
mkdir -p "$STAGE" || die "无法创建 $STAGE"

# ── 1. 定位原厂 zram.ko ──
# 小米 GKI 的 zram.ko 通常在 system_dlkm，部分机型在 vendor_dlkm / vendor。
# 优先取"已加载模块"的真实路径，最准。
say "定位原厂 zram.ko ..."
CANDIDATES=""

# /proc/modules 只说明模块是否加载，不含文件路径；文件仍按标准目录查。
if grep -q '^zram ' /proc/modules 2>/dev/null; then
	say "  zram 已加载（lsmod 可见），按标准目录查找文件"
fi

for d in /system_dlkm/flatten/lib/modules \
         /system_dlkm/lib/modules \
         /vendor_dlkm/lib/modules \
         /vendor/lib/modules \
         /odm/lib/modules \
         /lib/modules; do
	[ -d "$d" ] || continue
	for f in "$d"/zram.ko "$d"/zram.ko.xz "$d"/zram.ko.gz "$d"/zram.ko.zst; do
		[ -f "$f" ] && CANDIDATES="$CANDIDATES $f"
	done
done

[ -n "$CANDIDATES" ] || die "没找到 zram.ko。请确认 CONFIG_ZRAM=m（用 check_dev.sh 查），或把 /system_dlkm 挂载检查后重试"

say "找到候选:"
for f in $CANDIDATES; do say "  $f  ($(wc -c < "$f" 2>/dev/null) B)"; done

# ── 2. 取第一个可解码的（压缩过的先解压）──
PICK=""
for f in $CANDIDATES; do
	case "$f" in
		*.xz)
			if command -v xz >/dev/null 2>&1; then
				xz -dc "$f" > "$STAGE/zram.ko" 2>/dev/null && PICK="$f" && break
			fi
			;;
		*.gz)
			if command -v gzip >/dev/null 2>&1; then
				gzip -dc "$f" > "$STAGE/zram.ko" 2>/dev/null && PICK="$f" && break
			fi
			;;
		*.zst)
			if command -v zstd >/dev/null 2>&1; then
				zstd -dc "$f" > "$STAGE/zram.ko" 2>/dev/null && PICK="$f" && break
			fi
			;;
		*)
			cp -f "$f" "$STAGE/zram.ko" 2>/dev/null && PICK="$f" && break
			;;
	esac
done

[ -n "$PICK" ] || die "候选都存在但无法解码（缺 xz/gzip/zstd）。请手工解压后放到 $STAGE/zram.ko"
say "选用: $PICK"

# ── 3. 校验产物确实是 ELF 且是 aarch64 模块 ──
if command -v file >/dev/null 2>&1; then
	file "$STAGE/zram.ko" | tee -a "$STAGE/MANIFEST.txt"
fi
# ELF magic 0x7f 'E' 'L' 'F'
head -c 4 "$STAGE/zram.ko" 2>/dev/null | od -An -tx1 2>/dev/null | \
	grep -q '7f 45 4c 46' || echo "[stock] WARN: 解出的文件不像 ELF，请人工确认"
# vermagic 里应含 aarch64
if command -v strings >/dev/null 2>&1; then
	VM=$(strings "$STAGE/zram.ko" 2>/dev/null | grep -m1 '^vermagic=')
	[ -n "$VM" ] && say "$VM" && echo "$VM" >> "$STAGE/MANIFEST.txt"
fi

# ── 4. zsmalloc.ko（依赖，缺失时 post-fs-data 用它兜底）──
for d in /system_dlkm/flatten/lib/modules \
         /system_dlkm/lib/modules \
         /vendor_dlkm/lib/modules \
         /vendor/lib/modules \
         /odm/lib/modules; do
	[ -d "$d" ] || continue
	for f in "$d"/zsmalloc.ko "$d"/zsmalloc.ko.xz "$d"/zsmalloc.ko.gz "$d"/zsmalloc.ko.zst; do
		[ -f "$f" ] || continue
		case "$f" in
			*.xz)  xz -dc "$f" > "$STAGE/zsmalloc.ko" 2>/dev/null ;;
			*.gz)  gzip -dc "$f" > "$STAGE/zsmalloc.ko" 2>/dev/null ;;
			*.zst) zstd -dc "$f" > "$STAGE/zsmalloc.ko" 2>/dev/null ;;
			*)     cp -f "$f" "$STAGE/zsmalloc.ko" 2>/dev/null ;;
		esac
		[ -s "$STAGE/zsmalloc.ko" ] && say "zsmalloc.ko: $f" && break 2
	done
done
[ -s "$STAGE/zsmalloc.ko" ] || say "zsmalloc.ko 未找到（zram 已内建 zsmalloc 时不需要）"

# ── 5. 设备/内核指纹（repack.sh 会写进 .target_device / .target_kernel）──
printf '%s\n' "$DEVICE" > "$STAGE/device.txt"
printf '%s\n' "$KREL"   > "$STAGE/uname.txt"
printf '%s\n' "$PS"     > "$STAGE/page_size.txt"
getprop ro.build.version.release > "$STAGE/android_ver.txt" 2>/dev/null
getprop ro.build.id              > "$STAGE/build_id.txt" 2>/dev/null

{
	echo "# LZ4KDS 侧载 stock 提取记录"
	echo "device=$DEVICE"
	echo "model=$MODEL"
	echo "kernel=$KREL"
	echo "page_size=$PS"
	echo "source=$PICK"
	echo "time=$(date '+%F %T')"
} > "$STAGE/MANIFEST.txt"

# ── 6. SHA256SUMS ──
( cd "$STAGE" && sha256sum zram.ko zsmalloc.ko 2>/dev/null > SHA256SUMS.txt )
# 部分 toybox 的 sha256sum 不支持多参数，兜底逐个算
if [ ! -s "$STAGE/SHA256SUMS.txt" ]; then
	for f in zram.ko zsmalloc.ko; do
		[ -f "$STAGE/$f" ] && sha256sum "$STAGE/$f" | sed "s|$STAGE/||" >> "$STAGE/SHA256SUMS.txt"
	done
fi

# ── 7. 打包 ──
TGZ=$OUT/lz4kds_stock_${DEVICE}.tgz
rm -f "$TGZ"
if command -v tar >/dev/null 2>&1; then
	( cd "$OUT" && tar czf "$TGZ" stage ) && say "打包完成: $TGZ"
else
	say "WARN: 无 tar，文件留在 $STAGE，请手工 adb pull $STAGE"
fi

echo
echo "================ 结果 ================"
cat "$STAGE/SHA256SUMS.txt" 2>/dev/null
echo "--------------------------------------"
echo "回传命令（电脑执行）："
[ -f "$TGZ" ] && echo "  adb pull $TGZ"
echo "  或直接拉整个目录：adb pull $STAGE"
echo
echo "拿到后放进去：lz4kds/模块模板/小米/stock/zram.ko"
echo "======================================"

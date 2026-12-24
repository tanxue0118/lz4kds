#!/usr/bin/env bash
# 验证 repack.sh 里 head -c 40 生成 .target_kernel 后，customize.sh 的匹配是否还能通过
KREL="5.10.66-android12-9-00001-g41ff3fa8fff9-ab8171928"
EXPECT="$(printf '%s' "$KREL" | head -c 40 | tr -d '\r\n')"
echo "真实 uname -r      : $KREL  (len=${#KREL})"
echo "head -c 40 截断结果: $EXPECT  (len=${#EXPECT})"
if case "$KREL" in "$EXPECT"|"$EXPECT"-*) true ;; *) false ;; esac; then
  echo "判定: 匹配 -> 能装"
else
  echo "判定: 不匹配 -> customize.sh fail() '内核不匹配' 安装中止"
fi
echo
echo "---- 再看一个 6.6 厚 localversion 的一加例子 ----"
for K in "6.6.89-android15-8-o-ge808d335c11f-4k" "6.6.118-android15-8-o-4k" "6.1.138-android14-11-g0c3d559bcd85-ab14529422"; do
  E="$(printf '%s' "$K" | head -c 40 | tr -d '\r\n')"
  if case "$K" in "$E"|"$E"-*) true ;; *) false ;; esac; then R="OK"; else R="FAIL"; fi
  printf '%-50s len=%-3s expect=%-42s -> %s\n' "$K" "${#K}" "$E" "$R"
done

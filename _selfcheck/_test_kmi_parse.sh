#!/usr/bin/env bash
# 验证 KMI 推导：真实 localversion 各种形态都要正确
set -u
cd "$(dirname "$0")/.." || exit 1

# 从 repack.sh 里抽出 kmi_of / split_kdesc 两个函数来单测
eval "$(sed -n '/^# 从 (内核版本, android段) 反推 KMI/,/^}/p' tools/repack.sh)"
eval "$(sed -n '/^# 从一串内核版本描述里抽/,/^}/p' tools/repack.sh)"

check () {
  local desc="$1" want="$2"
  local r kv an got
  r=$(split_kdesc "$desc")
  kv=${r%%|*}; an=${r##*|}
  got=$(kmi_of "$kv" "$an")
  if [ "$got" = "$want" ]; then
    printf '  ✓ %-52s -> %s\n' "$desc" "$got"
  else
    printf '  ✗ %-52s -> %s（期望 %s）\n' "$desc" "${got:-空}" "$want"
  fi
}

echo "================= vermagic 形态 ================="
check "6.6.144-android15-8-maybe-dirty-4k SMP preempt" "android15-6.6"
check "6.6.89-android15-8-o-ge808d335c11f-4k SMP"     "android15-6.6"
check "6.6.118-android15-8-o-4k SMP preempt"          "android15-6.6"
check "6.1.138-android14-11-g0c3d559bcd85 SMP"        "android14-6.1"
check "5.10.66-android12-9-g0a772a3aca91 SMP"         "android12-5.10"
check "5.15.123-android13-8-abc SMP"                  "android13-5.15"
check "6.12.30-android16-6-abc SMP"                   "android16-6.12"

echo
echo "================= uname -r 形态 ================="
check "5.10.66-android12-9-00001-g41ff3fa8fff9-ab8171928" "android12-5.10"
check "6.6.144-android15-8-some-localversion"             "android15-6.6"
check "6.1.138-android14-11-g0c3d559bcd85-ab14529422"     "android14-6.1"
check "6.6.118-android15-8-o-4k"                          "android15-6.6"

echo
echo "================= 关键：不能被 localversion 骗 ================="
echo "  以前的正则 android[0-9]+-[0-9]+ 会把 android14-11 当成 KMI，"
echo "  修完必须识别成 android14-6.1："
check "6.1.138-android14-11-g0c3d559bcd85" "android14-6.1"

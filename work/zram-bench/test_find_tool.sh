#!/usr/bin/env bash
# find_tool must look ONLY at script dir and one level up.
set -u

SRC="/d/download/ProcessKill/lz4kds/work/zram-bench/score.sh"
BASE="/tmp/ft6"

rm -rf "$BASE"
mkdir -p "$BASE"

FN=$(awk '/^find_tool\(\) \{/ { f = 1 } f { print } f && /^\}$/ { exit }' "$SRC")
if [ -z "$FN" ]; then
    echo "FAIL: cannot extract find_tool"
    exit 1
fi

PASS=0
FAIL=0

t() {
    label=$1
    rundir=$2
    expect=$3
    cat > "$rundir/_t.sh" <<EOF
set -u
D='$rundir'
TOOLDIR=''
$FN
F=\$(find_tool fio) || F=''
echo "F=\${F:-none}"
EOF
    out=$(bash "$rundir/_t.sh" 2>&1)
    gf=$(printf '%s\n' "$out" | sed -n 's/^F=//p')
    if [ "$expect" = "found" ]; then
        if [ "$gf" != "none" ]; then
            echo "  OK   $label -> $gf"
            PASS=$((PASS + 1))
        else
            echo "  FAIL $label -> not found (expected found)"
            FAIL=$((FAIL + 1))
        fi
    else
        if [ "$gf" = "none" ]; then
            echo "  OK   $label -> not found (expected)"
            PASS=$((PASS + 1))
        else
            echo "  FAIL $label -> found $gf (expected NOT found)"
            FAIL=$((FAIL + 1))
        fi
    fi
}

echo "=== depth 0: script dir ==="
d="$BASE/same"; mkdir -p "$d"
cp "$SRC" "$d/score.sh"; cp "$SRC" "$d/fio"
t "same dir" "$d" found

d="$BASE/bin"; mkdir -p "$d/bin"
cp "$SRC" "$d/score.sh"; cp "$SRC" "$d/bin/fio"
t "bin/ subdir" "$d" found

echo "=== depth 1: one level up ==="
d="$BASE/up1"; mkdir -p "$d/zram-score" "$d/bin"
cp "$SRC" "$d/zram-score/score.sh"; cp "$SRC" "$d/bin/fio"
t "script in subdir, bin in parent" "$d/zram-score" found

d="$BASE/up1b"; mkdir -p "$d/zram-score"
cp "$SRC" "$d/zram-score/score.sh"; cp "$SRC" "$d/fio"
t "script in subdir, fio in parent" "$d/zram-score" found

echo "=== depth 2+: must NOT be searched ==="
d="$BASE/up2"; mkdir -p "$d/a/b"
cp "$SRC" "$d/a/b/score.sh"; cp "$SRC" "$d/fio"
t "fio 2 levels up" "$d/a/b" notfound

echo "=== absent ==="
d="$BASE/absent"; mkdir -p "$d"
cp "$SRC" "$d/score.sh"
t "fio absent" "$d" notfound

echo ""
echo "PASS=$PASS FAIL=$FAIL"
rm -rf "$BASE"
[ "$FAIL" -eq 0 ]

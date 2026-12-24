#!/usr/bin/env python3
"""替换 score.sh 里的 find_tool 区块：改成只沿脚本目录向上找 bin/。

手机上没有 D 盘这种概念，也不该全盘 find（慢且容易被权限卡住）。
真实场景就三种：
  1) zram-score/score.sh + zram-score/fio            ← 同层
  2) zram-score/score.sh + zram-score/bin/fio        ← 有 bin/
  3) 在某个子目录里跑脚本，bin/ 在上一级               ← 向上找

所以策略：从脚本目录开始，最多向上 4 层，每层都看 "当前层/bin/<name>" 和
"当前层/<name>"，命中即用。再兜底 PATH。
"""
import io
import re

P = r"D:\download\ProcessKill\lz4kds\work\zram-bench\score.sh"

NEW_BLOCK = r'''# ---------------------------------------------------------------- 找依赖
# score.sh 需要同目录（或上层某处）的 fio 与 mkcorpus。
#
# 手机上不必全盘搜索，也不该那么做：真实解压结构就几种 ——
#   1) score.sh 与 fio 同层
#   2) score.sh 与 bin/ 同层，fio 在 bin/ 里
#   3) 在子目录里跑，bin/ 在上一层
# 所以从脚本所在目录开始，最多向上 4 层，每层都看 bin/<name> 和 <name>，命中即用。
#
# 另外：解压工具经常丢可执行位，所以找到文件后先补 chmod +x 再用，
# 避免出现“文件明明在旁边却说缺 fio”。
find_tool() {
    name=$1
    dir=$D
    depth=0
    while [ "$depth" -le 4 ]; do
        for p in "$dir/bin/$name" "$dir/$name"; do
            [ -f "$p" ] || continue
            [ -x "$p" ] || chmod +x "$p" 2>/dev/null || true
            if [ -x "$p" ]; then
                printf '%s\n' "$p"
                return 0
            fi
            # 原地补不上权限（只读挂载等），复制到可写目录再补
            if [ -n "${TOOLDIR:-}" ]; then
                mkdir -p "$TOOLDIR" 2>/dev/null
                cp "$p" "$TOOLDIR/$name" 2>/dev/null \
                    && chmod +x "$TOOLDIR/$name" 2>/dev/null \
                    && [ -x "$TOOLDIR/$name" ] && printf '%s\n' "$TOOLDIR/$name" && return 0
            fi
        done
        # 到根目录就停
        [ "$dir" = "/" ] && break
        parent=$(dirname "$dir")
        [ "$parent" = "$dir" ] && break
        dir=$parent
        depth=$((depth + 1))
    done

    # 最后看 PATH
    p=$(command -v "$name" 2>/dev/null)
    [ -n "$p" ] && [ -x "$p" ] && printf '%s\n' "$p" && return 0
    return 1
}

'''


def main():
    with io.open(P, encoding="utf-8") as fh:
        txt = fh.read()

    # 从 "# ---------------------------------------------------------------- 主流程" 之后
    # 的 "# 找 fio / mkcorpus。" 开始，一直到 "FIO=$(find_tool fio)" 之前，整段换掉
    start_marker = "# 找 fio / mkcorpus。"
    end_marker = "# 兜底复制目录"

    i = txt.find(start_marker)
    j = txt.find(end_marker)
    if i < 0 or j < 0:
        raise SystemExit(f"找不到标记 i={i} j={j}")

    txt = txt[:i] + NEW_BLOCK + txt[j:]

    with io.open(P, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(txt)

    print(f"已替换 find_tool 区块，文件 {len(txt)} B")
    # 打印新块便于核对
    out = io.open(P, encoding="utf-8").read().split("\n")
    for k, l in enumerate(out):
        if l.startswith("find_tool() {"):
            print("\n".join(f"{n+1:5}: {out[n]}" for n in range(k, min(k + 36, len(out)))))
            break


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""用 score.sh 里同一套评分公式，代入三轮真实数据，验证分数合理。

测三件事：
  1) lz4 自己跑分应接近 100（基准自洽性）；
  2) lz4kds 应明显高于 100（压缩比优势）；
  3) 分数对各项变化的敏感度（改一个变量，看分数动多少）。
"""
import csv
import os

BASE = r"D:\download\ProcessKill\lz4kds\work\zram-bench\results"
ROUNDS = ["main4", "main5", "main6"]

# 与 score.sh 完全一致的权重与基准
W_PHYS, W_READ, W_WRITE, W_LAT = 40, 35, 15, 10
REF_PHYS = 2.4882
REF_WRITE = 212.8
REF_READ = {4: 5130.4, 8: 5830.4, 16: 6818.5, 32: 7032.2}
REF_P50_NS = 4620
CAP = 200


def collect(round_name):
    """返回 {algo: {phys, write, read{bs:MiB}, p50{bs:ns}}}"""
    d = os.path.join(BASE, round_name)
    out = {}
    with open(os.path.join(d, "compression.csv"), encoding="utf-8") as fh:
        for r in csv.DictReader(fh):
            out.setdefault(r["algo"], {})["phys"] = float(r["physical-ratio"])
            out[r["algo"]]["write"] = float(r["write-MiB-s"])
    with open(os.path.join(d, "read-speed.csv"), encoding="utf-8") as fh:
        for r in csv.DictReader(fh):
            bs = int(r["bs"].rstrip("K"))
            a = r["algo"]
            out.setdefault(a, {}).setdefault("read", {})[bs] = float(r["MiB-s"])
            out[a].setdefault("p50", {})[bs] = float(r["p50-ns"])
    return out


def sc(v, ref):
    if ref <= 0:
        return 0.0
    return min(100.0 * v / ref, CAP)


def sci(v, ref):
    if v <= 0:
        return 0.0
    return min(100.0 * ref / v, CAP)


def score(m, verbose=False):
    sp = sc(m["phys"], REF_PHYS)
    sw = sc(m["write"], REF_WRITE)
    reads = [sc(m["read"][bs], REF_READ[bs]) for bs in m["read"] if bs in REF_READ]
    sr = sum(reads) / len(reads) if reads else 0.0
    sl = sci(m["p50"].get(4, 0), REF_P50_NS)
    total = (W_PHYS * sp + W_READ * sr + W_WRITE * sw + W_LAT * sl) / 100
    if verbose:
        print(f"      phys={m['phys']:.4f} -> {sp:6.1f} (w{W_PHYS})")
        print(f"      read={sr:6.1f} (w{W_READ})  写={sw:6.1f} (w{W_WRITE})")
        print(f"      4K p50={m['p50'].get(4,0)/1000:.2f}us -> {sl:6.1f} (w{W_LAT})")
    return total, sp, sr, sw, sl


print("=" * 78)
print("三轮真实数据代入评分公式")
print("=" * 78)
acc = {}
for r in ROUNDS:
    data = collect(r)
    print(f"\n--- {r} ---")
    for algo in ("lz4kds", "lz4"):
        total, sp, sr, sw, sl = score(data[algo], verbose=True)
        print(f"   {algo:<8} 总分 {total:6.1f}")
        acc.setdefault(algo, []).append(total)

print()
print("=" * 78)
print("汇总")
print("=" * 78)
for algo, lst in acc.items():
    avg = sum(lst) / len(lst)
    print(f"  {algo:<8} 三轮 {['%.1f' % x for x in lst]}  均值 {avg:.1f}")

print()
print("=" * 78)
print("基准自洽性检查")
print("=" * 78)
lz4_avg = sum(acc["lz4"]) / len(acc["lz4"])
kds_avg = sum(acc["lz4kds"]) / len(acc["lz4kds"])
print(f"  lz4    均值 {lz4_avg:.1f}  (期望接近 100: {'✓' if 97 <= lz4_avg <= 103 else '✗ 偏差大'})")
print(f"  lz4kds 均值 {kds_avg:.1f}  (期望明显 >100: {'✓' if kds_avg > 110 else '✗'})")
print(f"  两者差     {kds_avg - lz4_avg:+.1f} 分")

print()
print("=" * 78)
print("敏感度：单项变动对总分的影响（lz4kds 第 main4 轮为基准）")
print("=" * 78)
base = collect("main4")["lz4kds"]
b_total, *_ = score(base)
cases = [
    ("physical 压缩比 +10%", {**base, "phys": base["phys"] * 1.10}),
    ("写吞吐 +10%", {**base, "write": base["write"] * 1.10}),
    ("4K 读吞吐 -10%", {**base,
                      "read": {**base["read"], 4: base["read"][4] * 0.9}}),
    ("4K p50 延迟 +10%", {**base,
                        "p50": {**base["p50"], 4: base["p50"][4] * 1.10}}),
]
print(f"  基准总分 {b_total:.1f}")
for name, m in cases:
    t, *_ = score(m)
    print(f"    {name:<26} -> {t:6.1f}  ({t - b_total:+.1f})")

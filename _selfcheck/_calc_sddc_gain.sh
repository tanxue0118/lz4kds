#!/usr/bin/env bash
# 按机制算：不同相似度下 lz4kds 相对 lz4kd 能省多少
cd "$(dirname "$0")/.." || exit 1

PY="/d/dsh-portable-full.tar.gz/dsh-portable-full/data/dsh-runtimes/dsh-next-primary-runtime/dependencies/python/python"
$PY - <<'PYEOF'
PAGE = 4096
HDR  = 24   # delta wire 头

def lz4kd_page(ratio=2.8):
    """单页压缩后占多少字节"""
    return int(PAGE / ratio)

def sddc_impact(n_pages, p_alias, p_delta, base_ratio=2.8, delta_ratio=8.0):
    """
    n_pages   : 总页数
    p_alias   : 完全重复页的占比
    p_delta   : 只差一点的页的占比（这些页原本会各压一份）
    base_ratio: lz4kd 的单页压缩比
    delta_ratio: delta 相对"原始压缩流"的压缩倍数（差异很小，所以倍数高）
    """
    normal = int(n_pages * (1 - p_alias - p_delta))
    alias  = int(n_pages * p_alias)
    delta  = n_pages - normal - alias

    per_page = lz4kd_page(base_ratio)

    # lz4kd：每页各占 per_page
    cost_kd = n_pages * per_page

    # lz4kds：
    #   normal 页照常
    #   alias 页占 0
    #   delta 页占 (头 + 差异载荷) = per_page / delta_ratio + HDR
    cost_delta_page = int(per_page / delta_ratio) + HDR
    cost_ds = normal * per_page + alias * 0 + delta * cost_delta_page

    return cost_kd, cost_ds, normal, alias, delta

print("=" * 78)
print(" 按 SDDC 机制算：lz4kds 相对 lz4kd 的内存节省")
print(" 假设：4KiB 页，lz4kd 单页压缩比 2.8x（每页压到 ~1463 B）")
print("=" * 78)
print()
print(f"{'场景':<26} {'alias':>7} {'delta':>7} {'lz4kd':>11} {'lz4kds':>11} {'节省':>8}")
print("-" * 78)

scenarios = [
    ("纯随机数据（无相似）",        0.00, 0.00),
    ("少量重复（真实下限）",        0.05, 0.03),
    ("轻负载（社交/浏览器）",       0.15, 0.10),
    ("典型 Android（多进程）",      0.25, 0.18),
    ("重负载（多 App 后台）",       0.35, 0.22),
    ("极端（大量同构进程）",        0.45, 0.25),
]

N = 10000   # 10000 页 = 40 MiB
for name, pa, pd in scenarios:
    kd, ds, nrm, al, dl = sddc_impact(N, pa, pd)
    save = (1 - ds / kd) * 100
    print(f"{name:<26} {pa*100:6.0f}% {pd*100:6.0f}% "
          f"{kd/1048576:9.1f}M {ds/1048576:9.1f}M {save:7.1f}%")

print()
print("=" * 78)
print(" 换算成压缩比（同样 40 MiB 原始数据）")
print("=" * 78)
print(f"{'场景':<26} {'lz4kd':>10} {'lz4kds':>10} {'提升':>10}")
print("-" * 78)
for name, pa, pd in scenarios:
    kd, ds, _, _, _ = sddc_impact(N, pa, pd)
    raw = N * PAGE
    r_kd = raw / kd
    r_ds = raw / ds
    print(f"{name:<26} {r_kd:9.2f}x {r_ds:9.2f}x {(r_ds/r_kd-1)*100:9.1f}%")

print()
print("=" * 78)
print(" 关键结论")
print("=" * 78)
print("""
  1. 差距**完全**由数据里相似页的占比决定，没有固定倍数。
     纯随机数据：lz4kds = lz4kd（SDDC 无事可做，退化成普通压缩）
     典型 Android：能多压 30-50%
     大量同构进程：可能多压 70% 以上

  2. ALIAS 是"免费的"——占 0 字节。所以完全相同的页越多，收益越夸张。
     一个 100 页全相同的场景，lz4kd 占 100 份，lz4kds 只占 1 份。

  3. DELTA 不是免费的，但很便宜。
     只存差异 + 24 字节头。差异越小越划算。

  4. 所以"lz4kds 比 lz4kd 好多少"这个问题**没有通用答案**，
     必须在你自己的设备上、用你自己的负载去测。
     这就是跑分脚本存在的意义。
""")
PYEOF

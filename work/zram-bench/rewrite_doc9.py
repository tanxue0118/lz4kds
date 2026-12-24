#!/usr/bin/env python3
"""把 docs/适配总记录.md 的第 9 节整体替换为最终版（零残留、只打终端）。"""
import io
import os

P = r"D:\download\ProcessKill\lz4kds\docs\适配总记录.md"

NEW = r"""
## 9. score.sh —— zram 算法跑分（2026-11-28）

### 9.1 定位

`work/zram-bench/score.sh` 把第 8 节的多指标测量压成**一个分数**，用于换内核、
换算法、调参数时判断变好还是变差。

三条硬要求：

1. **只测当前正在使用的算法**（读 `comp_algorithm` 的 `[方括号]`），脚本**不替用户切换算法**。
2. **分数是绝对分**，不依赖 lz4 或任何其他算法的实测值，换任何手机都能直接跑。
3. **跑完不留任何东西**：不产生报告文件、不写日志、不建结果目录；
   样本与临时 zram 设备在结束时删除。

### 9.2 分数怎么算

4 个维度加权，权重和为 100。每项有**固定标称值**，达到即 100 分。

| 维度 | 权重 | 指标 | 标称值（=100 分） | 方向 |
|---|---:|---|---:|---|
| 内存效率 | 40 | physical 压缩比 `orig / mem_used` | 2.0 | 越高越好 |
| 读吞吐 | 35 | 4K/8K/16K/32K 随机读得分均值 | 3000/4000/5000/6000 MiB/s | 越高越好 |
| 写吞吐 | 15 | `样本大小 / 写入耗时` | 200 MiB/s | 越高越好 |
| 读延迟 | 10 | 4K 随机读 p50 | 5000 ns（5.00 µs） | 越低越好 |

```text
越高越好：  score = 100 × 实测 / 标称        （单项上限 300）
越低越好：  score = 100 × 标称 / 实测        （只有延迟用这条）
总分   =  (40×内存 + 35×读 + 15×写 + 10×延迟) / 100
```

**标称值是「Android 手机 zram 的合理水平」，不是任何一台机器的实测数据。**
这一点决定了脚本可分发：换设备、换内核都不用改常量。
嫌松/严就改脚本顶部 `NOM_*`。

单项上限 300 分，避免某一项把小项全吃掉。

### 9.3 用法

```sh
sh score.sh               # 跑分
sh score.sh -v            # 额外打印每一步原始数据
sh score.sh --runtime 20  # 每档 fio 20 秒（默认 30）
sh score.sh --mb 256      # 样本改 256 MiB（默认 512）
sh score.sh --no-lock     # 不锁频（快，但分数只能横向看）
```

输出示例（dada / lz4kds / 10 s 档）：

```text
算法    lz4kds  (SDDC 已启用)
CPU     policy0 1785-1785MHz(实测1785), policy6 1689-1689MHz(实测1689)
DDR     锁定 3187 MHz (≈6374 MT/s)（fio 期间 3187 MHz）

指标                             实测     标称   得分
物理压缩比                    3.0287        2.0    151.4
写入吞吐                  164.6 MiB/s        200     82.3
读 4K 吞吐                4058.0 MiB/s       3000    135.3
...
  总分  121.6
```

### 9.4 零残留设计

这是本版的重点。脚本不创建任何持久文件：

| 项 | 做法 |
|---|---|
| 报告文件 | **不生成**，全部 `printf` 到 stderr 终端 |
| 日志 | **不写**，无 `LOG=` 重定向 |
| 结果目录 | **不建**，无 `score-YYYYmmdd-HHMMSS/` |
| 历史分数 | **不记**，无 `scores.tsv` |
| fio JSON | 走 `--output-format=json` 到 stdout，用管道喂给 awk，**不落盘** |
| DDR 采样 | 原来用后台进程写文件，改成每档读一次当前值记在变量里 |
| 样本 | 放 `$TMPDIR/.zram-score-$$/sample.bin`，EXIT trap `rm -rf` |
| 临时 zram | `hot_add` 出来的设备，`reset` + `hot_remove` |
| CPU 节点权限 | `chmod 644` 过的节点，结束还原 `chmod 444` |

**实测验证**（dada）：

```text
运行前 /data/local/tmp 顶层条目数   115
运行后 /data/local/tmp 顶层条目数   115
.zram-score-* 临时目录残留          无
scores.tsv / score-2* / sample.bin  无
```

数量完全一致，证明脚本跑完确实什么都没留下。

### 9.5 安全边界

| 项目 | 做法 |
|---|---|
| 系统 zram0 | **全程不动**：不 swapoff、不 rmmod、不改 disksize、不改算法 |
| 测试设备 | `hot_add` 临时 zram，测完删除 |
| CPU/DDR | 锁频后测量，结束恢复全频段 |
| 样本内容 | 含真实内存内容，权限 0600，脚本不联网、不外传，结束即删 |
| 中断 | `trap EXIT/INT/TERM/HUP` 保证 Ctrl-C 或 kill 也能恢复与清理 |

### 9.6 锁频（踩过的坑，务必保留这些结论）

| 节点 | 权限 | 直接写 | 正确做法 |
|---|---|---|---|
| `scaling_min_freq` | `-r--r--r--`（system:system） | **EACCES** | `chmod 644` 后再写 |
| `scaling_max_freq` | `-r--r--r--`（system:system） | **EACCES** | `chmod 644` 后再写 |
| `scaling_governor` | `-r--r--r--`（root:root） | **EACCES**，chmod 也改不了 | 不强求；`min=max` 已能锁死 |
| `DDR/*/min_freq`、`max_freq` | 可写 | 直接写 | 直接写 |

三个反直觉的点：

1. **不能用 `[ -w ]` 判断**。root 对 `-rw-r--r--` 也返回「可写」，但 SELinux 仍拒绝。
   正确做法：对这两个节点**无条件 `chmod 644`**，结束 `chmod 444` 还原。
2. **不能「先试写一次」来探测**。预写会让内核把该节点标成不可再写，
   之后即使权限是 644 也会 EACCES。只能 chmod，不能预写。
3. **锁频顺序**：先放宽 `max` → 再抬 `min` → 最后收 `max`，
   否则中间态 `min > max` 会被内核拒绝。

脚本会回读校验 `got_min == got_max == 目标`，不相等就在报告里打
`⚠未完全锁死`，明确告知这分数不能跨时段比较。

### 9.7 真机实测（2026-11-28，dada / Xiaomi 15）

| 运行 | 算法 | 总分 | 内存 | 读 | 写 | 延迟 |
|---|---|---:|---:|---:|---:|---:|
| 10 s 档 | lz4kds（SDDC 启用） | **121.6** | 151.4 | 112.3 | 82.3 | 93.6 |
| 12 s 档 | lz4kds | 117.7 | 154.6 | 108.4 | 57.8 | 92.5 |
| 12 s 档 | lz4kds | 119.1 | 153.3 | 102.3 | 84.0 | 93.6 |

三次在 117~122 之间。波动主要来自写吞吐（短档位受瞬时负载影响大），
用默认 30 s 档更稳。

**单项解读**：内存分 ~151（远高于 100）、写分 58~84（低于 100），
这正是 SDDC 的特性 —— 用写速度换压缩比。读分 100~112 说明读基本不吃亏。

### 9.8 分发包

```text
dist/zram-score-20261128.zip        743342 B
└── zram-score/
    ├── score.sh                    23149 B   (0755)
    └── bin/
        ├── fio                   1698808 B   (0755)  Android arm64
        └── mkcorpus               800464 B   (0755)  Android arm64
```

ZIP 内路径用正斜杠、带目录条目、保留可执行位。**不能用 Windows
`Compress-Archive`**：它写反斜杠，Android `unzip` 会把 `zram-score\bin\fio`
当成单个文件名，解压后没有 `bin/` 目录。打包脚本：
`work/zram-bench/pack_score.py`。

使用：

```sh
adb push zram-score /data/local/tmp/
adb shell
su
cd /data/local/tmp/zram-score
chmod 755 score.sh bin/fio bin/mkcorpus
sh score.sh
```

### 9.9 已知限制

1. **分数依赖设备状态**。后台应用、温度、电量策略都会影响，跑前清后台。
2. **权重是主观设定**（40/35/15/10），偏向「省内存」这个项目目标。
   想换目标改脚本顶部 `W_PHYS` / `W_READ` / `W_WRITE` / `W_LAT`。
3. **标称值是经验值**，不是从某台机器实测反推。若某类设备普遍偏高/偏低，
   应调 `NOM_*` 而不是当成"该设备更强/更弱"。
4. **不同设备不要硬比总分**，CPU 与 DDR 带宽差异会盖过算法差异。
5. 脚本会 `chmod` CPU 节点，正常结束还原 0444；若被 `kill -9` 打断，
   重启一次即恢复。

---

> 本文档以后持续追加更新，作为所有 LZ4KDS 内核构建的长期唯一状态入口。
"""


def main():
    with io.open(P, encoding="utf-8") as fh:
        lines = fh.read().split("\n")

    idx = None
    for i, l in enumerate(lines):
        if l.startswith("## 9. score.sh"):
            idx = i
            break
    if idx is None:
        raise SystemExit("找不到第 9 节起点")

    head = "\n".join(lines[:idx]).rstrip()
    with io.open(P, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(head + "\n\n" + NEW.strip("\n") + "\n")

    print(f"第 9 节已重写，{os.path.getsize(P)} B，"
          f"{len(io.open(P, encoding='utf-8').read().split(chr(10)))} 行")


if __name__ == "__main__":
    main()

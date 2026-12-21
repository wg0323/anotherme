# 主机指标：看什么、怎么判断

按「利用率 / 饱和度 / 错误」逐资源检查（Brendan Gregg 的 USE 方法）。本文件对应笔记 2.2.2 的七类资源。

## 总表

| 资源 | 常用命令 | 看什么 |
| --- | --- | --- |
| 负载 | `uptime` / `top` | CPU 负载、1/5/15 分钟趋势判断突增还是持续 |
| CPU | `top`、`mpstat -P ALL 1`、`pidstat -u -t 1`、`top -H` | CPU 在用户态、内核态、软中断、未完成 IO 上的时间 |
| 内存 | `free -h`、`vmstat 1`、`dmesg -T \| grep -i oom` | 可用内存、swap 是否被使用、OOM Killer 杀进程记录 |
| 磁盘 IO | `iostat -x 1`、`iotop` | IO 处理时间、等待时间、每秒读写请求数 |
| 磁盘空间 | `df -h`、`df -i` | 磁盘空间与 inode |
| 网络 | `ss -s`、`ss -ant \| awk`、`sar -n DEV/TCP 1` | 连接池泄漏、带宽打满 |
| 中断 / 上下文切换 | `vmstat` 的 `in/cs`、`/proc/interrupts` | 软中断、上下文切换 |

## 1. 负载

| 指标 | 出自 | 含义 |
| --- | --- | --- |
| `load average: 0.5, 1.2, 3.4` | `uptime`、`top` 第一行、`w` | 过去 1 / 5 / 15 分钟的负载平均值 |
| 核数 | `nproc`（或 `lscpu`、`/proc/cpuinfo` 的 processor 数） | 逻辑 CPU 个数 |

关键点：Linux 的负载**包含 D 状态进程**。所以「load 很高但 CPU 很闲」几乎一定是 IO 等待 / swap / 存储卡住，不是 CPU 忙。

## 2. CPU

`top` 和 `mpstat` 的百分比字段含义一样，区别在视角：`mpstat -P ALL 1` 按核逐个显示（看负载是否均衡、软中断是否集中在一个核），`pidstat -u -t 1` 按进程/线程显示，`top -H` 是线程级视图。

| 指标 | 出自 | 含义 | 判断 |
| --- | --- | --- | --- |
| `%us`（`us`） | `top`、`mpstat`、`vmstat` 的 `us` 列、`pidstat -u` | CPU 花在用户态的时间：业务代码计算、GC 线程、JIT 编译 | 高 → 业务计算重、GC 频繁、死循环 |
| `%sy`（`sy`） | 同上 | CPU 花在内核态的时间：系统调用、上下文切换、锁竞争（futex）、内存分配 | 高 → 系统调用多、锁竞争、频繁切换 |
| `%si` | `top`、`mpstat` 的 `%soft` | 软中断 CPU 占比：网络包收发（NET_RX/NET_TX）、定时器 | 高 → 大量小包、网卡队列不均，配合 `/proc/softirqs` 看分布 |
| `%wa`（`wa`） | `top`、`mpstat`、`vmstat` 的 `wa` 列 | iowait：CPU 空闲但有未完成 IO 请求的时间占比（与 `id` 分开统计，互斥） | 高 → 在等磁盘/存储；注意它不是 CPU 在忙 |
| `%hi` | `top`、`mpstat` 的 `%irq` | 硬中断 CPU 占比 | 高 → 外设中断风暴 |
| `%st` | `top` 的 `st`、`mpstat` | steal time：虚拟机被宿主机抢占的时间 | 高 → 宿主机超卖/资源争抢，找云厂商 |
| `%id` | `top`、`vmstat` 的 `id`、`mpstat` 的 `%idle` | 空闲 | 越低越忙 |
| `%ni` | `top`、`mpstat` | nice 调整过的用户进程占比 | 通常可忽略 |

## 3. 内存

| 指标 | 出自 | 含义 | 判断 |
| --- | --- | --- | --- |
| `available`（`MemAvailable`） | `free -h`、`/proc/meminfo` | 估算的可用内存 ≈ free + 大部分可回收的 page cache/slab（扣内核保留水位） | **看它，不看 `free`**；`free` 小是 cache 占着，正常 |
| `free` | `free -h`、`vmstat` 的 `free` 列 | 完全没被使用的内存 | 单看没意义，Linux 会把空闲内存拿来做缓存 |
| `buff/cache` | `free -h`、`vmstat` 的 `buff`/`cache` | 内核缓冲 + 页缓存 | 可回收，不算真正占用 |
| `si` / `so` | `vmstat 1` 的 `si`/`so` 列 | swap in / swap out 速率（KB/s） | **非 0 说明在用 swap**，性能会断崖式下降 |
| `swpd` | `vmstat` | 已用 swap 总量 | 长期很大说明内存不够 |
| `b` | `vmstat` 的 `b` 列 | 处于不可中断睡眠（等 IO）的进程数 | 比 `r` 更能说明 IO / 内存卡住 |
| `r` | `vmstat` 的 `r` 列 | 可运行队列长度（真正在排队等 CPU 的） | 持续 > 核数 → CPU 饱和 |
| OOM Killer 日志 | `dmesg -T \| grep -i oom`、`/var/log/messages` | 内存不足时内核杀进程的记录（`Out of memory: Killed process ...`） | 出现说明进程被杀过，可能表现为「重启 / 丢请求」 |

## 4. 磁盘 IO

`iostat -x` 每行一个设备，关键列：

| 指标 | 含义 | 判断 |
| --- | --- | --- |
| `%util` | 设备处理 IO 时间的百分比（设备有多忙） | 接近 100% 表示设备饱和；SSD/NVMe 有并行能力，%util 高不一定慢，要结合 await 看 |
| `await`（`r_await` / `w_await`） | 平均每次 IO 的等待时间（ms）= 队列等待 + 实际服务时间 | 数值大（几十 ms 以上）说明 IO 慢或排队 |
| `r/s`、`w/s` | 每秒读 / 写请求数（IOPS） | 与设备能力对比，突增说明 IO 压力 |
| `aqu-sz`（旧版 `avgqu-sz`） | 平均请求队列长度 | > 1 常表示排队 |
| `rMB/s`、`wMB/s`（旧版 `rkB/s`、`wkB/s`） | 每秒读写吞吐 | 看是否打满带宽 |
| `svctm` | 平均每次 IO 的服务时间（旧版字段，已废弃，不准） | 可忽略 |
| `iotop` | 按进程显示实时磁盘读写 | 定位「谁在狂写盘」：日志刷盘、临时文件、大查询 |

## 5. 磁盘空间

| 指标 | 出自 | 含义 | 判断 |
| --- | --- | --- | --- |
| `Use%`、`Avail` | `df -h` | 文件系统容量使用率 | 满 → 写日志失败、DB 无法写入 |
| `IUse%`、`IFree` | `df -i` | inode 使用率：每个文件/目录占一个 inode | 大量小文件（日志切割碎片、session 文件、缓存文件）耗尽 inode 时，`df -h` 空间还很多但已经写不进新文件 |

inode：Linux 文件系统中用来描述一个文件的元数据记录。

## 6. 网络

| 指标 | 出自 | 含义 | 判断 |
| --- | --- | --- | --- |
| `Total`、`TCP: estab`、`timewait`、`orphaned` 等 | `ss -s` | 连接数统计：estab = ESTABLISHED、timewait = TIME_WAIT、orphaned = 孤儿 socket | 连接总数暴涨 → 连接泄漏或流量突增 |
| `ESTAB` 等状态计数 | `ss -ant \| awk '{print $1}' \| sort \| uniq -c` | 各 TCP 状态的数量 | 看哪个状态异常 |
| `CLOSE_WAIT` | 同上 | 对端已发 FIN 关闭，本端应用还没调 close | 堆积 → 应用没关连接：连接池泄漏、忘了 close、线程卡死拿着连接不释放 |
| `TIME_WAIT` | 同上 | 本端主动关闭后等待 2MSL，保证最后一个 ACK 能重传 | 数量巨大 → 短连接过多（没用 keep-alive/连接池）；可用内核参数缓解，不是「泄漏」 |
| `SYN_RECV` | 同上 | 收到 SYN 但握手未完成 | 大量 → SYN Flood 或对端不响应 |
| `rxkB/s`、`txkB/s`、`%ifutil` | `sar -n DEV 1`（或 `iftop`） | 网卡每秒收发字节数 / 接口带宽利用率 | 接近网卡带宽上限 → 网络打满 |
| `active/s`、`passive/s` | `sar -n TCP 1` | 每秒主动发起 / 被动接受的连接数 | 看连接建立压力 |
| `retrans/s` | `sar -n ETCP 1` | 每秒 TCP 重传段数 | 高 → 网络质量差、丢包、拥塞 |
| `iftop` | 实时按连接显示流量 | 谁在占带宽 | — |

## 7. 中断 / 上下文切换

| 指标 | 出自 | 含义 | 判断 |
| --- | --- | --- | --- |
| `in` | `vmstat` 的 `in` 列 | 每秒中断次数（含时钟中断） | 异常高 → 设备中断多（网络小包最常见） |
| `cs` | `vmstat` 的 `cs` 列 | 每秒上下文切换次数 | 高 → 线程多、锁竞争、频繁阻塞唤醒；结合 `pidstat -w` 找进程 |
| 各 IRQ 计数 | `/proc/interrupts` | 每个中断号、每个 CPU 核上的触发次数 | 看是否某个中断集中在单核（网卡多队列没配好） |
| 各软中断计数 | `/proc/softirqs` | `NET_RX`、`NET_TX`、`TIMER` 等每核计数 | 配合 `mpstat -P ALL` 的 `%soft` 看软中断是否都在一个核 |
| `cswch/s` | `pidstat -w 1` | 进程自愿上下文切换（等资源主动让出 CPU） | 高 → 在等 IO / 锁 |
| `nvcswch/s` | `pidstat -w 1` | 非自愿切换（被时间片抢占） | 高 → CPU 不够分，排不上队 |
| `sar -q` / `sar -w` | — | 运行队列长度、每秒切换次数 | 同 `vmstat` 的 `r`、`cs` |

## 8. 现场采集对照

`scripts/diag.sh` 采哪些原始输出（`raw/` 目录）：`top` / `mpstat` / `pidstat`、`free` / `vmstat` / dmesg OOM、`iostat -x`、`df -hT` / `df -i`、`ss -s` + TCP 状态计数 + `sar -n DEV`、`/proc/interrupts` 与 `/proc/softirqs`。缺 `sysstat` 时相关项跳过并在报告「采集完成度」写明；缺工具时用 `vmstat` / `top` / `ss` 等系统自带命令继续判断。

# 症状 → 优先怀疑 → 处置 → 去哪看

先查本表缩小范围，再按「去哪看」列的证据取证；每条判断附命令输出或平台数据（PT-4）。

| 症状 | 优先怀疑 | 处置 | 去哪看 |
| --- | --- | --- | --- |
| load 高但 CPU 不高 | IO 等待（`%wa`）、大量 D 状态进程、锁 / swap | `iostat`、`vmstat` 的 b 列、`dmesg` 查 OOM | `references/host-metrics.md`（IO / 内存 / 负载）；先跑 `iostat -x 1`、`vmstat 1` |
| CPU `%us` 高 | 业务计算、GC 线程、死循环、正则、序列化 | `top -H` + 线程栈映射，`jstat` 区分 GC | `references/jvm.md` + `references/host-metrics.md` |
| CPU `%sy` 高 | 上下文切换、锁竞争、频繁系统调用、网络小包 | `pidstat -w`、`vmstat cs` | `references/host-metrics.md`（CPU / 中断与上下文切换） |
| 内存持续上涨不降 | 泄漏、缓存无淘汰、堆外内存（Netty / 直接缓冲） | `jmap histo/dump`、`pmap` / NMT | `references/jvm.md`；平台侧看容器 / 进程内存曲线 |
| 接口 RT 升高但 CPU 空闲 | 等下游、连接池 / 线程池耗尽、锁等待、DB 慢查询 | 链路追踪、`jstack` 看阻塞点、DB 慢日志 | `references/logs-traces.md` + `references/jvm.md` + `references/dependencies.md` |
| 间歇性卡顿 | Full GC、STW、定时任务、日志刷盘 | GC 日志；safepoint 停顿日志（JDK 8：`-XX:+PrintGCApplicationStoppedTime`，JDK 9+：`-Xlog:safepoint`） | `references/jvm.md`；`diag.sh` 的 jstat / jstack 快照 |
| 大量 `CLOSE_WAIT` | 应用未关闭连接（连接泄漏 / 无超时） | 排查代码连接释放、HTTP 客户端超时 | `references/host-metrics.md`（网络）；先跑 `ss -ant \| awk '{print $1}' \| sort \| uniq -c` |

## 补充入口

- 范围、时间点、变更先定界：`references/methodology.md`。
- `diag.sh` 报告的「需关注项汇总」是阈值提示（不等同根因），按上表逐条核对原始输出（`raw/`）。
- 平台侧数据（大盘、链路、日志、变更）先在现有系统查，不重复采集（PT-7）。

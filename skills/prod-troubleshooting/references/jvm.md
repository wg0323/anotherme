# JVM：采集顺序、风险与常见根因

本文件对应笔记 2.2.3。JVM 层先看 GC 和线程，再碰堆。`diag.sh` 默认只做只读快照（`jps` / `jstat` / `jcmd VM.flags` / `jstack`），不自动执行 `jmap -histo:live` 与堆转储。

## 1. 采集顺序

```bash
jps -l                                          # 找到 Java 进程
jstat -gcutil <pid> 1000 10                     # GC 频率、各代占用、耗时——是否频繁 Full GC
jstack <pid> > stack1.log                       # 间隔 5 秒抓 3 次，统计线程状态
jmap -histo:live <pid> | head -30               # 对象分布，找大对象/泄漏嫌疑（会触发 Full GC/STW）
jmap -dump:live,format=b,file=heap.hprof <pid>  # 堆快照（MAT 分析，触发 Full GC/STW 且占大量磁盘）
```

> **注意**：`jmap -histo:live` 和 `jmap -dump:live` 执行前会先触发 Full GC（STW），大堆可能停顿数秒到数十秒，dump 文件还会占用大量磁盘。线上高负载时不要直接执行：优先依赖提前配置的 `-XX:+HeapDumpOnOutOfMemoryError` 自动留现场；必须手动 dump 时先摘流、确认堆大小与磁盘余量，并给命令加 `timeout`。JDK 9+ 可用 `jcmd <pid> GC.heap_dump` 替代；`jstack` 需与 Java 进程同用户执行。

执行前置检查（PT-5）：

- `jps` / `jstat` / `jstack` / `jcmd` 与目标 JVM 版本尽量一致；版本差异或权限不足会失败，记录原因，不反复重试。
- 不在高负载时直接跑 `jmap -histo:live` / `jmap -dump:live`；必须跑时先摘流、确认磁盘余量（至少 ≥ 2× 进程 RSS）、加 `timeout`。
- 不自动使用 `jstack -F`（用于进程挂起等特殊情况，可能造成额外停顿）。

## 2. 常见 Java 侧根因

- **频繁 Full GC**：堆泄漏（静态集合、不释放的大对象、缓存无淘汰）、`-Xmx` 太小、大对象直入老年代、元空间泄漏（动态代理 / 热部署）。
- **线程池打满**：jstack 看到大量线程卡在 `WAITING`（锁、队列）、`RUNNABLE` 在 Socket 读 / 写 → 下游慢导致池耗尽。
- **锁竞争**：`thread -b`、大量 `BLOCKED` on monitor。
- **CPU 100% 空转**：死循环、正则回溯、频繁创建线程、序列化大对象。
- **死锁**：jstack 里 `Found one Java-level deadlock`。

## 3. 何时升级到深度工具

| 需求 | 工具 | 去 `references/tools.md` 看 |
| --- | --- | --- |
| 方法耗时、入参出参、热更新、线程阻塞点 | Arthas（`trace` / `watch` / `thread -b` / `dashboard`） | 命令与前提 |
| 低开销 CPU / 内存分配 / 锁竞争采样、火焰图 | async-profiler（`asprof -d 30 -f flamegraph.html <PID>`） | 命令与前提 |

## 4. 容器与边界（PT-10）

- Java 进程跑在容器内时，宿主机 `jps` 看不到：进入容器执行（`docker exec <容器> ...`）或使用 Arthas。
- `diag.sh` 只采宿主机侧 Java 进程；不自动做 `jmap -histo:live`；堆转储必须 `--with-heap-dump <PID>` 显式指定。
- `diag.sh` 采集的 `jstat` 是累计值（YGC / FGC 自进程启动累计），判断「是否频繁」要对照进程运行时长或在两次采样间看增量。

# 工具选择：开源优先，受限用 diag.sh

现场采集按优先级选：能安装 / 上传 / 下载就用开源工具；受限（不能装、不能下载、权限受限、赶时间）用 `scripts/diag.sh`。

## 1. 选择决策

| 问题 | 结论 |
| --- | --- |
| 目标机可安装包 / 可上传二进制或 jar / 可下载？ | 是 → 优先开源工具；否 → `diag.sh` |
| 需要系统侧全景、可接受产出体积大与 root？ | 是 → `sos report` |
| 需要 JVM 方法耗时、入参出参、线程阻塞点？ | 是 → Arthas |
| 需要低开销 CPU / 分配 / 锁采样火焰图？ | 是 → async-profiler |
| 只想要一份不装任何东西、随时可跑的只读快照 + 报告？ | 是 → `diag.sh` |
| 是否接受 STW？ | 不接受 → 不做 `jmap -histo:live` / `jmap -dump`，用 `diag.sh` 默认快照 |

`diag.sh` 只探测工具是否可用，**不自动调用** `sos` / Arthas / async-profiler。

## 2. sos report（系统侧全景）

- 安装：CentOS 7 `sudo yum install sos`；CentOS 8+ `sudo dnf install sos`（RHEL 系官方仓库提供）。
- 执行：CentOS 7 `sudo sosreport --batch`；CentOS 8+ `sudo sos report --batch`。
- 产出：默认落在 `/var/tmp/`（`sosreport-*.tar.xz`，以命令输出为准）。
- 限制：需要 root；耗时较长；产出体积大且包含系统日志与配置（含敏感信息），适合给支持方或完整归档，不适合赶时间与窄带宽场景。

## 3. Arthas（JVM 在线诊断）

- 获取：`arthas-boot.jar` 可在开发机下载后上传到目标机（受限环境可走离线拷贝）。
- 启动：`java -jar arthas-boot.jar`，按提示选择目标 Java 进程附加。
- 常用命令：`dashboard`（概览）、`thread` / `thread -n 3` / `thread -b`（线程与阻塞）、`trace`（方法耗时与调用链）、`monitor`（方法 QPS/RT）、`watch`（入参出参/异常）、`profiler`（火焰图）、`logger`（动态日志级别）。
- 前提：目标 JVM 可达（同用户或具备 attach 权限）；官方 README 声明 4.x 支持 JDK 8+（含 JDK 17 / 21 / 25）；观察者模式，不改代码不重启。

## 4. async-profiler（CPU / 分配 / 锁采样）

- 获取：下载 release 二进制包（Linux x64 / arm64）上传解压；当前稳定版 4.6。
- 用法：`./asprof -d 30 -f flamegraph.html <PID>`（采样 30 秒输出交互式火焰图）。
- 适用：CPU 热点、堆分配、锁竞争；低开销采样，不依赖 safepoint 偏差。
- 限制：attach 需要与目标 JVM 同用户或权限；部分模式依赖 `perf_event` 权限，受限时用可用的采样模式并记录。

## 5. perf（系统级采样，简提）

`perf top` 看实时热点；`perf record -F 99 -a -g -- sleep 10` 采样 10 秒后 `perf report`。需要安装 `perf` 且 `kernel.perf_event_paranoid` 允许（无权限时会失败）。

## 6. diag.sh（受限兜底）

- 位置：`scripts/diag.sh`（单文件 bash，CentOS 7/8/9，不依赖 Python，可上传或粘贴执行）。
- 用法：

```bash
bash diag.sh                          # 默认采样窗口 5 秒
bash diag.sh --seconds 10             # 采样窗口 1~60 秒
bash diag.sh --out /tmp               # 指定输出根目录
bash diag.sh --no-jvm                 # 跳过 JVM
bash diag.sh --with-heap-dump <PID>   # 仅对指定 PID 做堆转储（显式门控：磁盘 ≥ 2×RSS、timeout 180）
bash diag.sh --help
```

- 输出：

```text
<out>/diag-<hostname>-<YYYYMMDD-HHMMSS>/
├── report.md     # 六节：采集概览 / 需关注项汇总 / 主机指标 / JVM 摘要 / 采集完成度与 skipped / 增强工具探测与下一步
└── raw/          # 原始命令输出（含 _skipped.txt）
<out>/diag-<hostname>-<YYYYMMDD-HHMMSS>.tar.gz
```

- 退出码：`0` 采集完成（允许存在 skipped 项）；`1` 参数错误或无法创建输出目录。
- 与开源工具的差异：零依赖只读基线快照，随时可跑，输出统一报告；不等同于深度诊断（无方法级 trace、无火焰图、无 histo:live、不采容器内进程）。
- 堆转储文件（`heap-<PID>.hprof`）保存于输出目录但不打入 tar 包，需单独取回；报告与 `--help` 会提示。
- 已知限制：容器内 JVM 不采（PT-10）；中间件状态、日志全文不采；JDK 工具与目标 JVM 版本不一致时 `jstat` / `jstack` 可能失败（记 skipped）；CentOS 7/8/9 优先，其他发行版未验证；Windows 开发机不能直接运行。

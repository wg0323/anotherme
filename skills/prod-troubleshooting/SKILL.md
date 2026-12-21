---
name: prod-troubleshooting
description: |
  线上故障排查与现场采集。当用户遇到线上/生产环境故障——接口 RT 升高、QPS 或错误率异常、
  CPU 飙高、load 高、内存持续上涨、Full GC、OOM、线程池打满、连接数异常（CLOSE_WAIT/TIME_WAIT）、
  服务超时或不可用、日志报错激增——或需要采集服务器与 JVM 现场、生成诊断报告时使用：
  先定界再按「入口→主机→JVM→中间件→代码」线路排查；可安装开源工具时优先用
  sos report / Arthas / async-profiler，受限时用内置 scripts/diag.sh 只读采集主机与 JVM 并产出报告。
  不适用于开发环境与 IDE 工具链故障（归 `env-troubleshooting`）与业务代码缺陷修复。
---

# 线上故障排查与现场采集

线上现象靠猜没有用：先把范围、时间点和变更钉死，再按固定线路逐层取证据。能用现有平台看的先看平台，能安装开源工具的优先用开源，受限时用 `scripts/diag.sh` 一键采现场。

## 核心铁律

- **PT-1**〔通用〕先定界后深入：先确认范围（单机/全局）、起始时间、伴随变更（发布/配置/DDL/扩容/定时任务），再进入资源层排查；定界结论写出来。
- **PT-2**〔通用〕排查线路固定：入口流量 → 主机资源（CPU/内存/IO/网络）→ JVM → DB/Redis/MQ/下游/第三方 → 代码；不跳层乱试命令。
- **PT-3**〔通用〕止损与留现场：先止损（回滚/限流/降级/扩缩容）；重启前按顺序保留现场（top/ss/iostat 输出、jstack、GC 日志，heap dump 仅在必要时），留现场优先于重启。
- **PT-4**〔通用〕证据纪律：每条结论对应一条命令与输出（或监控/链路数据），未验证的推测标注为推测；没有输出支撑的断言不写进结论。
- **PT-5**〔通用〕只读原则：诊断阶段只读，不安装软件、不改配置、不重启、不清理；`jmap -histo:live`、`jmap -dump`、`jstack -F` 执行前确认 STW / 磁盘 / 权限并加 timeout，需显式门控。
- **PT-6**〔通用〕开源优先、受限用脚本：可安装或可运行开源工具时优先（系统侧 `sos report`，JVM 深度 Arthas / async-profiler，见 `references/tools.md`）；安装下载受限或赶时间时用 `scripts/diag.sh` 一键采集（主机 + JVM + 报告）。
- **PT-7**〔通用〕平台侧数据不重复采集：RT/QPS/错误率大盘、链路追踪、集中日志、发布变更、云监控、慢 SQL 一律查现有系统，不猜测平台数据。
- **PT-8**〔通用〕诊断包处理：`diag.sh` 产出的 `diag-*.tar.gz` 带回本地后先读 `report.md` 的提示与跳过项，再按证据出结论；阈值提示不等于根因。
- **PT-9**〔通用〕动态日志级别：临时开 DEBUG 必须记录并恢复；日志量突增本身列入根因候选。
- **PT-10**〔通用〕容器边界：Java 进程在容器内时宿主机 `jps` 不可见，进入容器执行（`docker exec`）或用 Arthas；`diag.sh` 只采宿主机侧进程。

## 排查主线

| 层 | 先看什么 | 去哪看 |
| --- | --- | --- |
| 现象与变更 | RT/QPS/错误率、起始时间、最近发布/配置/DDL | 监控大盘 + 发布系统（PT-7） |
| 入口流量 | 流量突增、热点、LB 不均、上游重试 | 网关/LB/WAF 监控 |
| 主机资源 | load / CPU / 内存 / IO / 磁盘 / 网络连接 | 登机命令或 `diag.sh`，详见 `references/host-metrics.md` |
| JVM | GC、线程栈、堆参数、死锁 | `diag.sh` 或 jstat/jstack，详见 `references/jvm.md` |
| 日志与链路 | 首个报错、traceId、慢 span | 日志平台 + 链路平台，详见 `references/logs-traces.md` |
| 中间件/下游 | 慢 SQL/锁、Redis、MQ 堆积、下游超时 | 各自控制台 + 命令，详见 `references/dependencies.md` |

## 症状入口

常见症状（load 高 CPU 不高等 7 类）先查 `references/symptom-matrix.md` 的「症状 → 优先怀疑 → 处置」表，再按表中去向取证。

## 现场采集：先开源，后脚本

1. 目标机可安装或可上传：按 `references/tools.md` 选择 `sos report`（系统侧）/ Arthas / async-profiler（JVM 深度）。
2. 受限（不能装、不能下载、权限受限、赶时间）：把 `scripts/diag.sh` 传到目标机，执行 `bash diag.sh`（可选 `--seconds N`、`--with-heap-dump PID`），把 `diag-<host>-<时间>.tar.gz` 带回本地按 PT-8 分析。

## 详细规范（按场景读取）

| 场景 | 参考文件 |
| ---- | -------- |
| 定界、排查线路、时间点对齐、止损与留现场 | `references/methodology.md` |
| 负载 / CPU / 内存 / 磁盘 IO / 空间 / 网络 / 中断指标含义 | `references/host-metrics.md` |
| JVM 命令序列、STW 警告、常见根因、何时上 Arthas | `references/jvm.md` |
| 日志聚合、traceId、链路追踪、动态日志级别 | `references/logs-traces.md` |
| MySQL / Redis / MQ / 下游 / 第三方、流量入口层 | `references/dependencies.md` |
| 症状 → 优先怀疑 → 处置决策表 | `references/symptom-matrix.md` |
| 处置闭环：止损 / 保留现场 / 修复验证 / 复盘 | `references/playbook.md` |
| 开源工具选择与最小命令、diag.sh 用法与差异 | `references/tools.md` |

## 边界

- 开发环境与 IDE 工具链故障归 `env-troubleshooting`；业务代码缺陷修复归各语言规范技能。
- 性能优化方案设计、容量规划与压测不在本技能范围。
- `diag.sh` 只做宿主机只读基线采集：不采容器内进程、中间件状态、应用日志全文，不改任何配置。

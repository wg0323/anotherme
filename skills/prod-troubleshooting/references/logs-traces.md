# 日志与链路：对齐时间、串起请求

本文件对应笔记 2.2.4。日志与链路优先查现有平台（ELK / Loki / SLS、SkyWalking / Zipkin / OpenTelemetry / 云 ARMS）；登机时只用 grep 做本机聚合，不批量拉全量日志。

## 1. 应用日志

- 先按问题时间点对齐日志，看首个报错时间与异常栈；用 `grep` / `zgrep` 兼顾已归档的切割日志。
- 按异常类型聚合找主因：

```bash
grep -oE '[A-Za-z0-9_.]+Exception' app.log | sort | uniq -c | sort -rn | head
```

- 按分钟统计 ERROR 数量看是否突增（判断是否与问题起始时间吻合）。
- 多节点部署先确认问题节点，或直接查集中日志平台。

## 2. traceId 关联

- 日志 MDC 里带 traceId，才能从一条报错串起完整请求链路（网关 → 服务 → 下游调用）。
- 没有 traceId 时退化为「时间点 + 线程名 + 请求参数 / 用户标识」关联。

## 3. 链路追踪

- SkyWalking / Zipkin / OpenTelemetry（或云 ARMS）：输入 traceId 看慢在哪个 span：入口 → 网关 → 应用 → DB / Redis / MQ / 下游 HTTP。
- 重点看：span 耗时占比、状态码 / 异常、重试次数。
- 同一接口多个 trace 都慢在同一个下游 → 基本可以锁定方向。

## 4. 动态日志级别

- 临时调 DEBUG 可用 Arthas `logger` 或 Spring Boot Actuator 的 `/actuator/loggers`；排查完及时恢复，避免日志暴涨刷盘打满磁盘。
- 日志本身也可能是根因：日志量突增或同步打日志会拖高 RT、打满磁盘 IO。临时开过 DEBUG 必须记录并恢复（PT-9）。

## 5. 常见链路现象

| 现象 | 说明 |
| --- | --- |
| 下游 span 耗时突增 | 下游慢 / 超时 |
| 重试导致 span 数翻倍 | 重试风暴放大流量 |
| 链路在网关 / LB 层就返回 5xx | 不是应用问题，查入口层 |
| 异步线程 / 线程池里 traceId 丢失 | 链路断在异步边界 |
| 日志时间与监控时间对不上 | 注意时区：服务器 UTC vs 东八区 |

# 依赖、中间件与入口层

本文件对应笔记 2.2.5 与 2.2.6。中间件与入口层优先看各自控制台 / 云监控 / 慢 SQL 平台；登机命令用于补齐平台看不到的现场。`diag.sh` 不采集中间件状态（需要连接串与凭据，属环境事实）。

## 1. MySQL

- `show full processlist` 看卡住的 SQL / 锁等待。
- 慢查询日志 + `pt-query-digest` 聚合。
- 查长事务：

```sql
SELECT * FROM information_schema.innodb_trx ORDER BY trx_started;
```

- 常见方向：新上线的 SQL 没走索引 / 大表 DDL 锁表 / 连接池耗尽。
- 平台侧：慢 SQL 平台、云数据库控制台（会话、锁等待、慢日志）。

## 2. Redis

- `slowlog get` 看慢命令。
- 大 key：`redis-cli --bigkeys`；热 key 看业务侧访问分布。
- 命中率骤降、连接数打满、持久化阻塞（fork / RDB）。
- 平台侧：云 Redis 控制台（连接数、命中率、慢日志、大 key 分析）。

## 3. MQ

- 堆积量、消费 RT、消费者是否挂掉。
- 平台侧：MQ 控制台 / 云 MQ 监控的堆积与消费速率。

## 4. 下游 HTTP

- 超时、重试风暴（A 慢 → 重试 → B 更慢 → 雪崩）、熔断未生效。
- 对照链路追踪里下游 span 的耗时与重试次数（见 `references/logs-traces.md`）。

## 5. 第三方接口

- 限流、DNS、TLS 握手慢。
- 用 `curl -w` 分段耗时或链路追踪确认耗时在 DNS / 建连 / TLS / 等待响应哪一段。

## 6. 流量 / 入口层

突发流量、热点 key、缓存雪崩 / 击穿、爬虫或攻击、LB 分配不均、多租户大客户、定时任务与高峰撞车、上游重试放大。

平台侧：网关 / LB / WAF 的 QPS、错误率、上游超时与重试指标，入口层异常优先在平台确认。

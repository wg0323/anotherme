# 事务性 Outbox 的 Spring AMQP 实现

通用骨架（表结构、状态机、投递流程、崩溃语义）以 `mq-reliability` 的 `references/outbox-generic.md` 为准；本文件只写 Spring AMQP 的落地映射，不重复通用流程。

## 与通用骨架的映射

| 通用骨架环节 | RabbitMQ / Spring AMQP 写法 |
| --- | --- |
| 发布调用 | `RabbitTemplate.convertAndSend` 异步发布，不在回调线程中立即连续重发 |
| 业务标识透传 | `event_id` 写入 AMQP `messageId` |
| 发送次数透传 | `publish_attempt` 写入应用自定义 header，同时传给 `CorrelationData` |
| 发送确认 | correlated `publisher-confirm` 的 ACK / nack 回调按 `message_id + publish_attempt` 条件更新状态 |
| 不可路由失败 | `publisher-returns`（mandatory）表示未路由到任何队列，标记路由失败并告警，拓扑修复后再重放；Return 后的迟到 ACK 不得覆盖为成功 |
| 确认超时回收 | Confirm 长时间未到达时，定时任务回收超过 `lease_until` 的 `SENDING` 记录；超时结果未知，重发复用 `event_id` 并依赖消费幂等 |
| 状态回写 | 回调只提取事件 ID、发送次数与结果，交给有界工作队列更新，不执行长耗时业务 |
| 终态重放 | 达到重试上限的 `FAILED` 记录保留 payload 与 Exchange / routing key，按 `blueprint.md` 的重放要求处理（保持 `message_id` 不变，递增 `replay_attempt`） |

## AMQP 专属注意事项

- 确认回调与 Return 回调的所有状态更新必须带 `publish_attempt` 条件，过期尝试的迟到回调不得覆盖新尝试状态。
- 批量确认可降低数据库压力，但批量提交前崩溃同样可能重发，不能以此取消消费幂等。
- 监控按通用骨架执行；此外关注 Confirm 延迟与 Return 计数。

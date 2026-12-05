---
name: cache-spec
description: |
  Redis 缓存使用规范与防护基线。当用户编写或审查缓存代码、设置过期时间、处理缓存穿透/雪崩/击穿、
  设计负缓存或失效策略、评估布隆过滤器与互斥重建时使用本技能。
  负责"缓存怎么写才不出事故"；Redis 客户端选型归 backend-stack，接口分层与限流脱敏归 springboot-spec。
---

# 缓存使用规范（Redis）

默认目标是"最便宜的 80 分方案"：TTL 抖动、负缓存、cache-aside 顺序、key 与容量约束全部由 framework 的 CacheHelper 落地。击穿互斥与布隆过滤器是条件方案，不默认开启。成因与升级决策见 `references/patterns.md`，实现骨架与测试清单见 `references/implement.md`。

## 一、默认参数

| 项 | 默认值 |
| --- | --- |
| TTL 抖动 | 基础 TTL 的 0~10%，单次增量上限 5 分钟 |
| 负缓存 TTL | 30~60 秒随机 |
| value 上限 | JSON 序列化后 ≤ 10KB |
| 集合元素上限 | 单 key ≤ 1000 |
| key 格式 | `{app}:{module}:{biz}:{id}`，小写冒号分隔 |

## 二、铁律

**CC-1**〔通用〕业务缓存一律经 framework 的 CacheHelper 读写：写入时 TTL = 基础 TTL + 随机增量（0~10%，单次上限 5 分钟），值统一 JSON 序列化；禁止业务代码裸调 `opsForValue().set()` 自拼 TTL。精确 TTL 语义的键——验证码、refresh token、幂等键（SB-16）、限流窗口、分布式锁——走原生 API，不经过 CacheHelper、不加抖动。

**CC-2**〔通用〕单键查询的穿透防护：查无数据时写负缓存，值用专用哨兵常量，TTL 30~60 秒；新增、更新、删除成功后必须删除同一 key。只对"按唯一键查单条"启用，列表与组合条件查询不适用；负缓存命中按"数据不存在"处理，禁止把哨兵当业务值返回。

**CC-3**〔通用〕校验前置：ID 格式、取值范围、分页参数在进入缓存与 DB 之前完成；非法入参直接返回，不查缓存、不写负缓存，防止用随机 key 灌爆 Redis。

**CC-4**〔通用〕cache-aside 失效顺序：先写 DB、再删缓存，删除动作挂在事务提交后（`TransactionSynchronization#afterCommit`）；禁止"先删缓存再写 DB"，禁止用"更新缓存"代替删除。删除失败记日志并进入补偿重试，TTL 兜底。

**CC-5**〔通用〕key 与容量约束：key 固定 `{app}:{module}:{biz}:{id}`；序列化后单 key ≤ 10KB、集合元素 ≤ 1000，超限拆 key 或 hash 分片；禁止 `KEYS *`，按前缀遍历用 `SCAN`。

**CC-6**〔条件〕击穿防护：热点 key 或回源查询昂贵时启用单飞——miss 后 Redisson `tryLock`（等待上限 200ms）+ 双重检查 + 拿不到锁先重读缓存、仍为空快速失败；只对登记在热点清单的 key 启用，默认不开。骨架见 `references/implement.md`。

**CC-7**〔通用〕Redis 故障降级：缓存层异常禁止裸回源放大流量——按业务选择快速失败或限流回源（限流按 `springboot-spec` 的安全基线），连接与命令不设无限重试；降级开关放配置，不写死在代码里。

## 三、按场景读取

| 场景 | 参考文件 |
| --- | --- |
| 穿透/雪崩/击穿/热点的成因、默认与升级方案、布隆过滤器与软硬 TTL 的边界、决策表 | `references/patterns.md` |
| CacheHelper 骨架、负缓存与写后失效示例、击穿单飞骨架、测试用例清单 | `references/implement.md` |

## 四、与其他技能的分工

| 维度 | 以谁为准 |
| --- | --- |
| 缓存写法与穿透/雪崩/击穿防护 | 本技能 |
| Redis 客户端与服务端选型、版本 | `backend-stack` |
| 接口分层、幂等键实现、限流与脱敏 | `springboot-spec` |
| 测试执行与收尾 | `test-execution` |
| 交付验收与证据 | `code-gate` |
| 方案设计阶段的缓存策略规划 | `solution-design` + `common_rule`「方案与设计阶段的技能绑定」 |

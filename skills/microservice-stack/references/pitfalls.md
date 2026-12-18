# 微服务避坑清单（坑 → 后果 → 正确做法）

每条对应本技能铁律或 references 的具体条款；拿不准时按「正确做法」一栏执行。来源以官方文档与成熟实践为准，高频踩坑主要集中在这 8 组。

## 一、版本与依赖

| 坑 | 后果 | 正确做法 |
| --- | --- | --- |
| Boot 3.5 配 Spring Cloud 2025.1（或 SCA 2025.1、Boot 4 配 SC 2025.0） | 启动报类找不到 / 自动配置不生效，越查越乱 | 三件套严格成对：Boot 3.5.16 + SC 2025.0.3 + SCA 2025.0.0.0（MS-1） |
| 沿用老教程的 `spring-cloud-starter-gateway` | 日志弃用警告，5.x 后会移除 | 改用 `spring-cloud-starter-gateway-server-webflux` |
| Gateway 用旧配置前缀 `spring.cloud.gateway.routes` | 2025.0.x 只是启动时一次性迁移映射，5.x 静默失效 | 新前缀 `spring.cloud.gateway.server.webflux.*` |
| 网关引了 `spring-boot-starter-web`（Servlet 栈） | 与 WebFlux 网关冲突、起不来或行为异常 | 网关模块只留 WebFlux 依赖，不引 web/mvc |
| 子模块里各自写 `<version>` | 版本漂移、冲突难查 | BOM 三层管理，子模块不写版本 |

## 二、拆分

| 坑 | 后果 | 正确做法 |
| --- | --- | --- |
| 过细拆分（纳米服务） | 网络开销、运维数量、分布式事务全套压上来 | 起步 3~5 个服务，同事务数据不拆（`references/split-boundary.md`） |
| 按技术层拆服务 | 每次请求跨网络穿透所有层 | 按业务能力 / 限界上下文拆 |
| 一表一服务 | 表关联变网络关联，事务泛滥 | 同一事务改的表留在同服务 |
| 同步调用链过长（A→B→C→D） | 延迟叠加，一处慢全线挂 | 同步链 ≤ 2 跳；跨域通知改事件 |
| 为「看起来先进」上微服务 | 复杂度暴涨、收益为零 | 过准入判断；不成立就留在单体 |

## 三、数据与一致性

| 坑 | 后果 | 正确做法 |
| --- | --- | --- |
| 多个服务共用一个库 / 一张表 | 边界名存实亡，改表牵连所有服务 | database per service + 独立账号（MS-4） |
| 跨服务 JOIN 查数据 | 表结构变更直接打穿调用方 | 批量 API 或事件本地投影 |
| 把跨服务操作包本地事务 | 伪原子性，失败一半没有回滚 | 本地事务 + Outbox + 事件，最终一致 |
| 一上来就上 Seata/TCC | 复杂度高、回滚语义难控、运维重 | 默认 Outbox + MQ；Seata 仅扩展位，先有设计文档 |
| 消费端不做幂等 | 消息重投导致重复扣款/重复创建 | 业务唯一键或去重记录，按 `mq-reliability` 的 MQ-4 执行 |
| 主键雪花多实例 workerId 撞号 | 唯一键冲突 / 主键重复 | 按 `db-spec` 主键策略：实例级注入 workerId/datacenterId |

## 四、服务调用

| 坑 | 后果 | 正确做法 |
| --- | --- | --- |
| Feign 不设超时（沿用默认无限等） | 下游慢拖垮线程池，级联雪崩 | 连接 2s / 读取 5s 起，按接口调整（MS-5） |
| 写死 IP/端口、用 RestTemplate 直连服务 | 实例扩缩容即失效 | 服务名 + LoadBalancer：`http://{service-name}` / `lb://` |
| 重试风暴（Feign + 网关重试叠加，无退避无幂等） | 故障放大、重复写 | 默认不重试；只对幂等查询开退避重试；写靠幂等键 |
| 无降级或 fallback 吞异常当成功 | 故障被掩盖，数据错乱 | Sentinel `fallbackFactory` 显式失败或明确降级值 |
| N+1 次远程调用（循环里调 Feign） | 延迟线性放大 | 批量接口一次取回，内存拼装 |
| 服务间共享 Entity 类 | 服务边界靠类耦合穿透 | DTO 放 `{app}-api`，Entity 不出服务（MS-9） |

## 五、网关与安全

| 坑 | 后果 | 正确做法 |
| --- | --- | --- |
| 网关里写业务逻辑 | 网关变胖，成为发布与扩缩瓶颈 | 网关只做路由/鉴权入口/CORS/限流/审计 |
| 业务服务直接暴露公网端口 | 绕过网关鉴权与限流 | 只暴露网关端口，其余走内网/容器网络（MS-6） |
| 不剥离客户端伪造的内部头（`X-User-Id` 等） | 身份伪造，越权 | 网关入口剥离同名头，身份只来自验签结果 |
| 业务服务各自配 CORS | 响应头冲突、预检失败 | CORS 统一在网关配置 |
| 生产 Knife4j 文档裸奔 | 接口结构泄露 | 生产 `knife4j.production=true`，文档不暴露公网（SB-10） |
| 内部 `/internal/**` 接口不鉴权 | 内网横向任意调用 | 内部接口同样要求有效 token，Feign 透传 Authorization |

## 六、配置

| 坑 | 后果 | 正确做法 |
| --- | --- | --- |
| 配置写死在代码 / 本地 yml 塞满业务配置 | 改配置要发版、多环境漂移 | 业务配置进 Nacos，本地只留启动必需项（MS-7） |
| 密钥 / 密码明文进 Git 或 Nacos | 泄露风险 | 环境变量占位；Nacos 开鉴权；`.env` 进 .gitignore |
| 继续用 `bootstrap.yml` / `shared-configs` / `extension-configs` | SCA 2025.0.x 起不生效，服务启动成功但配置丢失 | `spring.config.import` + 明确 DataId |
| Nacos 单机模式当生产 | 单点，重启丢数据 | 生产集群 + 持久化 + 鉴权 |
| dev 与 prod 共用 namespace | 配置串环境，事故源 | 按环境建 namespace（`NACOS_NAMESPACE`） |
| 所有服务共用一份大配置 | 改一处全服务生效 | 公共 `{app}-common.yaml` + 各服务自己的 dataId |

## 七、可观测

| 坑 | 后果 | 正确做法 |
| --- | --- | --- |
| 没有 traceId / 日志按文件割裂 | 跨服务排障只能猜 | Micrometer Tracing + Brave + Zipkin，traceId 进日志 MDC（MS-8） |
| 生产采样率设 1.0 | Zipkin 被打爆 | dev 1.0 / 生产 0.1 |
| 不开 `/actuator/health` | Nacos 探活、运维检查无依据 | 暴露 `health,info`；需要时显式开 Nacos HealthIndicator |
| 无优雅停机 | 发版瞬间在途请求被砍断 | `server.shutdown: graceful` + shutdown 超时 |

## 八、运维与本地环境

| 坑 | 后果 | 正确做法 |
| --- | --- | --- |
| Nacos 3.x 控制台 8080 和网关 8080 抢端口 | 本地起不来、访问串台 | 宿主机映射 `18080:8080`（`references/scaffold.md` 端口表） |
| 端口 / 服务名随口起、不登记 | 过一周自己都不认识 | 端口表写进 README，一次分配不得随意改 |
| 没有 Dockerfile / 启动顺序说明 | 部署靠口口相传 | 每个服务独立 Dockerfile，README 写启动顺序与验证步骤 |
| 实例下线不及时、请求打到已停实例 | 发布期间短暂 5xx | 优雅停机 + Nacos 健康检查 + 网关/负载均衡重试策略对齐 |
| 网关旧 starter 残留 + 新旧组件混搭（Resilience4j 与 Sentinel 并存） | 依赖冲突、熔断不生效 | `mvn dependency:tree` 定查；一套技术线走到底 |

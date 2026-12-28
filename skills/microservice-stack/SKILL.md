---
name: microservice-stack
description: |
  微服务默认技术栈、拆分方法论与构建约束（Spring Cloud Alibaba 2025.0.0.0 线，JDK 17 + Boot 3.5.16）。
  当用户新建或搭建微服务项目、选型微服务组件（Nacos 注册配置、Gateway 网关、OpenFeign、Sentinel、链路追踪）、
  规划多服务模块划分与命名、判断拆分边界与粒度、设计服务间调用 / 网关 / 配置中心 / 观测，或询问微服务避坑时使用本技能。
  负责「微服务选什么、怎么按权威依据拆、多服务怎么摆、服务之间怎么连」；含权威来源总结的六步拆分法、冲突裁决、拆分设计记录与高星开源项目验证；
  服务内写法归 `springboot-spec`，Java 编码归 `java-spec`，
  MQ 可靠性归 `mq-reliability` + `rabbitmq-reliability`。不适用于单体多模块项目（归 `backend-stack` + `springboot-spec`）。
---

# 微服务技术栈（Spring Cloud Alibaba）

JDK 17 下的默认微服务方案：Spring Boot 3.5.16 + Spring Cloud 2025.0.3 + Spring Cloud Alibaba 2025.0.0.0（Nacos 3.0.3、Sentinel 1.8.9；Seata 2.5.0 仅扩展位）。只在 `backend-stack` 扩展位条件成立（单体多模块无法承载团队与部署边界，且已立项）时启用；细节见 `references/versions.md` 与 `references/split-boundary.md`。

## 核心铁律

**MS-1**〔新建〕版本三件套成对：JDK 17 + Spring Boot 3.5.16 + Spring Cloud 2025.0.3 BOM + Spring Cloud Alibaba 2025.0.0.0 BOM；依赖版本三层管理（Boot BOM / SC 与 SCA BOM / BOM 外显式锁），子模块不写 `<version>`；禁止跨线混搭（不得混入 Boot 4、SC 2025.1、SCA 2025.1 或 Boot 2.x 线）；写法与废弃对照见 `references/versions.md`。

**MS-2**〔通用〕场景判定与拆分：按 `references/decomposition-methodology.md` 第 1 步先判模式：业务交付按四项准入（独立部署/发布、独立伸缩、团队/所有权、强隔离/合规），判据不成立或前置能力不足则回复单体方案（`backend-stack` 单体多模块）；学习/技术验证（含为掌握技术而引入微服务）须选择中大型项目——至少 3 个可独立说清职责的业务能力/子域，且存在跨业务域流程或真实状态流转/数据复杂度，单表 CRUD/纯脚手架/无业务边界 demo 不适用——记录学习目标与验证问题后可直接进入微服务，不要求四项准入、不记为偏离；按六步法以业务能力/子域/限界上下文为候选，禁止按技术层拆、一表一服务、一聚合一服务；准入判据、场景判定、服务-表归属登记表与反模式见 `references/split-boundary.md`。

**MS-3**〔新建〕仓库与命名：monorepo，`{app}-parent/` 为唯一聚合根（仓库根不放 pom），`<modules>` 列出 `{app}-common`、`{app}-framework`、`{app}-api`、`{app}-gateway`、`{app}-auth`、`{app}-{domain}-service`（domain 小写单数）；`spring.application.name` 与 artifactId 一致；端口按端口表分配（gateway 8080、auth 8081、业务服务 8082 起）并登记 README；业务服务只依赖共享模块与 `{app}-api`；目录、命名与 pom 见 `references/scaffold.md`。

**MS-4**〔通用〕数据边界：每服务独立数据库 `{app}_{service}` + 独立账号（database per service）；禁止跨服务直连对方库与跨服务 JOIN；跨服务取数走批量 API 或事件本地投影；跨服务写一致性默认 Outbox + RabbitMQ，Seata 属扩展位默认不引。

**MS-5**〔通用〕同步调用：服务间同步调用统一 `@FeignClient`（接口与 DTO 放 `{app}-api`，命名 `{Domain}Client`）走 Nacos 服务名 + LoadBalancer；禁止写死 IP/端口、禁止 RestTemplate 直连服务；必须配置连接与读取超时（基线 2s / 5s）；重试默认关闭，仅幂等查询可开有限重试，写靠 `Idempotency-Key`；细节见 `references/communication.md`。

**MS-6**〔通用〕网关与鉴权边界：外部流量一律经 `{app}-gateway`，业务服务不暴露公网端口；网关入口剥离客户端伪造的内部信任头（`X-User-Id` 等）；网关与业务服务双层验签 JWT（同一套 BS-4 密钥与 token 结构），Feign 透传 `Authorization`；身份只来自验签结果；网关路由、白名单、CORS 与头剥离见 `references/gateway-security.md`。

**MS-7**〔通用〕配置管理：Nacos 配置一律用 `spring.config.import`（缺配置可启动用 `optional:nacos:`），禁止 `bootstrap.yml` 与 `shared-configs` / `extension-configs`；本地 `application.yml` 只留启动必需项；敏感配置用环境变量占位、不进 Git；按环境 namespace 隔离（`NACOS_NAMESPACE`）。

**MS-8**〔通用〕可观测与生命周期：每个服务接入 Micrometer Tracing + Brave（Zipkin 上报，`micrometer-tracing-bridge-brave` + `zipkin-reporter-brave`），日志带 traceId/spanId；暴露 Actuator `health,info`；`server.shutdown: graceful` 优雅停机；采样率 dev 1.0 / 生产 0.1；细节见 `references/observability.md`。

**MS-9**〔通用〕服务内写法不另起炉灶：分层、DTO/VO、幂等（SB-16）、日志、异常、安全仍按 `springboot-spec` 与 `java-spec`；`{app}-api` 只放 Feign 接口、跨服务 DTO 与事件契约，Entity 不出服务，服务间 DTO 不得复用对方 Entity。

**MS-10**〔通用〕事件与异步契约：事件名 `{domain}.{entity}.{action}`（小写点分），事件 DTO 放 `{app}-api`；只做向后兼容演进（加可选字段可以，删改已有字段不行）；消息可靠性按 `mq-reliability` 与 `rabbitmq-reliability`，Outbox 表建在各服务自己的库里。

**MS-11**〔通用〕服务间幂等与错误：写请求透传 `Idempotency-Key` / `Content-Digest`（SB-16）；服务间错误统一 `Result` + 错误码透传（ErrorDecoder）；Feign 降级用 `fallbackFactory` 显式失败或明确降级值，禁止吞异常当成功。

**MS-12**〔新建〕本地环境与交付：本地中间件（Nacos 3.0.3 / MySQL / Redis / RabbitMQ / Zipkin）由 `deploy/docker-compose.yml` 一键起，Nacos 控制台宿主机映射 18080→容器 8080（避让网关 8080）；每个服务独立 Dockerfile；Compose 命名、资源限制与分档按 `deploy-spec`（顶层 `name: {app}`、每服务 `deploy.resources.limits` 占位）；README 写清端口表、启动顺序与验证步骤；敏感值放 `deploy/.env` 不入库。

**MS-13**〔通用〕拆分设计记录与生成校验：按 `references/decomposition-methodology.md` 执行六步法；动代码前在仓库 `docs/microservice-decomposition.md` 落盘项目模式与判定（业务交付/学习技术验证）、学习目标与复用验证设计（学习模式必填）、上下文映射、服务-表/库归属、同步调用图、跨服务一致性、所有权与质量驱动；代码必须与记录一致，生成后按 `references/scaffold.md` 交付前验证清单逐项核对；高星项目只作验证样本，不得用其共享库等简化覆盖 MS-4；验证记录见 `references/project-validation.md`。

## 速查表

| 维度 | 规则 |
| --- | --- |
| 版本基线 | Boot 3.5.16 + Spring Cloud 2025.0.3 + SCA 2025.0.0.0（Nacos 3.0.3 / Sentinel 1.8.9） |
| 仓库形态 | monorepo：`{app}-parent/` 下共享模块 + gateway + auth + 各业务服务 |
| 模块命名 | `{app}-common` / `{app}-framework` / `{app}-api` / `{app}-gateway` / `{app}-auth` / `{app}-{domain}-service` |
| 端口 | gateway 8080、auth 8081、业务 8082 起；Nacos 8848/9848/18080；Zipkin 9411 |
| 数据边界 | database per service（`{app}_{service}`），禁跨服务直连与 JOIN |
| 拆分依据 | 业务能力/限界上下文 + 数据自治/团队所有权 + 质量驱动；跨事务拆分必须设计并记录一致性方案（MS-13） |
| 项目模式 | 业务交付按四项准入；学习/技术验证选择中大型项目并记录学习目标即可，不要求四项准入（MS-2） |
| 服务调用 | `@FeignClient`（`{app}-api`）+ LoadBalancer；超时 2s/5s；默认不重试 |
| 网关 | Gateway WebFlux 新 starter，`spring.cloud.gateway.server.webflux.*`，`lb://` 路由 |
| 配置 | `spring.config.import`（Nacos），按环境 namespace，密钥走环境变量 |
| 链路 | Micrometer Tracing + Brave + Zipkin，traceId 进日志 |

## 按场景读取

| 场景 | 参考文件 |
| --- | --- |
| 版本矩阵、三 BOM 管理、废弃写法对照、组件取舍、扩展位、核实方式 | `references/versions.md` |
| 仓库布局、模块职责、命名、端口表、pom 要点、application.yml 基线、docker-compose、起步顺序、验证清单 | `references/scaffold.md` |
| 场景判定（业务准入/学习技术验证）、拆分快速规则、服务-表登记、database per service、跨服务查询模式、反模式 | `references/split-boundary.md` |
| 权威来源总结、冲突裁决、业务交付/学习技术验证双模式、六步拆分法、拆分设计记录模板、代码复用验证、拆分/合并信号 | `references/decomposition-methodology.md` |
| 高星开源项目验证结果、共享库反例与技能修订记录 | `references/project-validation.md` |
| Feign 契约、超时/重试/熔断降级、ErrorDecoder、幂等透传、服务间鉴权、事件契约、分布式事务边界 | `references/communication.md` |
| 网关路由、JWT 鉴权边界、不可信头剥离、CORS、限流、文档暴露、端口暴露约束 | `references/gateway-security.md` |
| Micrometer Tracing + Zipkin、traceId 日志、Actuator、优雅停机、采样 | `references/observability.md` |
| 避坑清单（版本/拆分/数据/调用/网关/配置/观测/运维，坑→后果→正确做法） | `references/pitfalls.md` |

## 与其他技能的分工

| 维度 | 以谁为准 |
| --- | --- |
| 微服务技术栈、多服务骨架、拆分与命名、网关、服务间调用、链路 | 本技能 |
| 服务内工程结构与分层、DTO/VO、幂等、日志、异常、API 文档 | `springboot-spec` |
| Java 编码规范 | `java-spec` |
| 单体选型与骨架 | `backend-stack` |
| 建表、索引、SQL | `db-spec` |
| 缓存写法 | `cache-spec` |
| 消息可靠性 | `mq-reliability` + `rabbitmq-reliability` |
| 测试范围与执行 | `test-execution` |
| 交付验收与证据 | `code-gate` |
| 容器编排、Compose 命名与资源限制 | `deploy-spec` |

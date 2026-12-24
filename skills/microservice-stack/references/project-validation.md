# 高星开源微服务项目验证记录

本文记录用高星开源项目核对 `references/decomposition-methodology.md` 的过程、证据与修订结论。开源项目是验证样本，不是规范来源；样本中的演示简化不能覆盖方法论规则。

## 一、选取标准与核对方式

- 检索日期：2026-12-24；星标数与最近推送时间取自 GitHub API（`api.github.com/repos/{owner}/{repo}`）。
- 选取条件：星标 > 5,000；近一年有推送；覆盖官方参考实现与 Java/Spring Cloud Alibaba 生态；既有正面样本也保留反例。
- 核对方式：读取仓库 README、顶层/`src` 目录结构、数据库与配置（docker-compose、AppHost、Nacos 配置样本），核对服务边界、数据归属、同步/异步通信与基础设施服务。
- 未做的事：未启动项目、未做运行时压测；结论仅针对结构与配置层面的拆分验证，不评价业务代码质量。

## 二、样本总览

| 项目 | 星标/复刻（2026-12-24） | 最近推送 | 定位 | 核对结论 |
| --- | --- | --- | --- | --- |
| [GoogleCloudPlatform/microservices-demo](https://github.com/GoogleCloudPlatform/microservices-demo)（Online Boutique） | 21,282 / 10,846 | 2026-12-22 | Google Cloud 官方微服务示例 | 业务能力拆分、自有数据、聚合编排服务成立；无网关/鉴权、同步编排长链是示例特质，不作为生产模板 |
| [dotnet/eShop](https://github.com/dotnet/eShop) | 11,082 / 3,954 | 2026-12-21 | Microsoft 官方 .NET 参考应用 | 领域拆分、每服务独立数据库、Redis/RabbitMQ、后台处理器与 BFF 均成立，是最接近方法论正面样本 |
| [macrozheng/mall-swarm](https://github.com/macrozheng/mall-swarm) | 13,226 / 5,530 | 2026-07-31 | Java/Spring Cloud Alibaba 商城 | 业务能力服务与网关/认证拆分成立；所有服务共用 `mall` 库与 `mall-mbg` 共享模型，违反数据自治，作为反例 |
| [pig-mesh/pig](https://github.com/pig-mesh/pig) | 6,706 / 1,110 | 2026-12-23 | Java/Spring Cloud Alibaba 权限平台 | 同一代码库支持微服务与单体双模式；服务按网关/认证/权限/支撑拆分；单一 MySQL 初始化，数据自治不足，作为反例与双模式样本 |

## 三、逐项目证据

### 1. GoogleCloudPlatform/microservices-demo

- README 主表列出 11 个服务（含压测工具 `loadgenerator`，业务服务 10 个）：`frontend`、`cartservice`、`productcatalogservice`、`currencyservice`、`paymentservice`、`shippingservice`、`emailservice`、`checkoutservice`、`recommendationservice`、`adservice`、`loadgenerator`；源码 `src/` 另有可选的 `shoppingassistantservice`（Gemini 购物助手组件，按 kustomize 启用）；按业务能力/零售流程拆分，服务数量较多但每个职责单一。
- 数据自持：`cartservice` 独占 Redis 存购物车；`productcatalogservice` 从自有 JSON 文件提供商品；未出现跨服务共享数据库或跨服务 JOIN。
- 通信：服务间通过 gRPC；`checkoutservice` 是明确的编排服务，一次结账同步调用购物车、商品目录、货币、运费、支付、邮件等多个服务。
- 缺口：示例无统一网关、无用户登录/鉴权体系（frontend 自动生成 session ID）；`checkoutservice` 同步调用链长且无生产级降级语义，这是官方演示定位的结果。

**对方法论的验证/修订**：验证业务能力拆分、服务自有数据、聚合/编排服务可以存在；修订“同步链 ≤ 2 跳”的绝对表述为“业务同步链目标 ≤ 2 跳；显式编排/聚合服务可扇出，但必须逐跳超时、降级、幂等，跨服务写与长流程仍走异步/补偿”。不把其无网关、无鉴权的演示做法引入生产骨架。

### 2. dotnet/eShop

- `src/` 下按业务能力/职责拆分：`Identity.API`、`Basket.API`、`Catalog.API`、`Ordering.API`（`Ordering.Domain` / `Ordering.Infrastructure` 分层）、`OrderProcessor`、`PaymentProcessor`、`Webhooks.API`、`eShop.AppHost`、`WebApp`，以及 YARP 反向代理的 `mobile-bff` 和 `WebhookClient`。`Ordering` 内部用 DDD 分层，说明“服务内高内聚、服务间业务拆分”可并存。
- 数据所有权明确：`AppHost.cs` 创建独立数据库 `catalogdb`、`identitydb`、`orderingdb`、`webhooksdb`；`basket-api` 只引用 Redis；每个数据库分别注入对应服务；`order-processor` 引用 `orderingdb` 并以 `Ordering.API` 迁移就绪为前置。符合 Database per Service。
- 通信：`Basket.API`、`Catalog.API`、`Ordering.API`、`OrderProcessor`、`PaymentProcessor`、`Webhooks.API` 共用 RabbitMQ `eventbus`；跨服务写/通知靠集成事件和后台处理器；`mobile-bff` 是 YARP 反向代理的移动 BFF；`WebApp` 是前端应用。应用内用 `eShop.ServiceDefaults` 统一健康检查/可观测/服务发现等横切默认值。
- 与目标栈差异：使用 .NET/Aspire/PostgreSQL，不用 Nacos/Spring Cloud；但边界、数据自治、异步集成、BFF/默认值分层与目标栈同构。

**对方法论的验证/修订**：验证限界上下文/业务能力拆分、DDD 分层留在服务内、每服务独立数据库、跨服务事件、后台处理器与 BFF 均可落地；支撑 `docs/microservice-decomposition.md` 的服务-表-事件归属模板；说明“服务数量可随业务域增长，起步仍保持 3~5 个进程”。

### 3. macrozheng/mall-swarm

- README 列出模块：`mall-auth`（认证）、`mall-gateway`（网关）、`mall-admin`（后台管理）、`mall-search`（搜索，连接 Elasticsearch）、`mall-portal`（移动端商城）、`mall-demo`（远程调用示例）、`mall-monitor`（监控），以及 `mall-common`、`mall-mbg` 共享库。按业务能力/客户端场景拆分，网关路由见 `mall-gateway` 配置：`lb://mall-auth`、`mall-admin`、`mall-portal`、`mall-search`、`mall-demo`。
- 数据配置：`config/admin/mall-admin-dev.yaml`、`config/portal/mall-portal-dev.yaml`、`config/search/mall-search-dev.yaml` 的数据源 URL 均为 `jdbc:mysql://localhost:3306/mall`；`mall-portal` 另外使用 MongoDB `mall-port` 与 RabbitMQ；`mall-mbg` 放 MyBatis Generator 生成的数据库操作代码，供多个服务依赖。
- 结果：服务按业务/场景分开，但共享同一 MySQL `mall` 库与同一数据模型模块，任一服务可直接访问其他服务表；这违反“一张表一个写入方、独立库、禁止跨服务 JOIN/共享表”。

**对方法论的验证/修订**：验证 Java/SCA 场景下 gateway/auth/业务服务/搜索服务的分组方式可用；同时作为反例强化：高星与功能完整不等于数据边界正确；方法论的“数据所有权门”必须为硬规则，不能因学习项目或参考大厂示例而放松。`{app}-api` 只放 Feign/DTO/事件契约，禁止共享 DB 实体或 Mapper 实现模块。

### 4. pig-mesh/pig

- README 说明同时支持微服务架构与单体架构：`-Pcloud` 使用 `pig-register`（Nacos）、`pig-gateway`（9999）、`pig-auth`（3000）、`pig-upms-biz`（4000）、`pig-monitor`（5001）、`pig-codegen`（5003）、`pig-quartz`（5007）；`-Pboot` 启用 `pig-boot` 单体启动器（9999）。
- `docker-compose.yml` 启动 `pig-mysql`、`pig-redis`、`pig-register`、`pig-gateway`、`pig-auth`、`pig-upms`、`pig-monitor`、`pig-quartz`、`pig-codegen`；README 说明业务表初始化到 `pig` 库、Nacos 配置初始化到 `pig_config`。`pig-auth` 与 `pig-upms-biz` 的 `application.yml` 未声明独立数据库，业务表通过统一 MySQL 使用；数据自治不足。
- 结果：同一套业务代码按部署模式切换单体/微服务；网关、认证、权限业务、监控/代码生成/定时任务等支撑能力分开；微服务拆分对组织/部署是可选模式，不是代码必须。

**对方法论的验证/修订**：验证“模块化单体与微服务可共用同一领域边界，先保模块边界再按项目模式切换部署形态”；验证支撑/可视化工具不应与核心业务混在一个服务，但也不默认把每个工具都拆成独立微服务；再次确认共享库反例不能作为规范。学习/技术验证现为技能支持的合法模式：选择中大型项目并记录学习目标即可，不按准入偏离处理；数据自治等工程规则不降。

## 四、横向结论与已落地的技能修订

| 观察 | 结论 | 对技能的影响 |
| --- | --- | --- |
| Google 与 eShop 都按业务能力/职责拆服务，且核心服务各自拥有状态/data | 业务能力/限界上下文 + 数据所有权是可复用的主依据 | 方法论六步法第 2~4 步；`split-boundary.md` 保留服务-表登记与 Database per Service |
| eShop 每服务独立数据库，mall-swarm/pig 共享单库 | 数据自治是生产硬规则，不能用高星项目覆盖 | 强化 MS-4；在 `split-boundary.md`、`pitfalls.md`、`scaffold.md` 增加共享库/共享 Mapper 模块反例与校验项 |
| Google checkout 同步编排多个服务；eShop 用 RabbitMQ 集成事件与后台处理器 | 同步仅用于即时查询/聚合编排；跨服务写与长流程异步；同步链限制应有编排例外 | 将“同步链 ≤ 2 跳”改为目标值；新增编排/BFF 例外条件与一致性门 |
| eShop 有 YARP `mobile-bff`；Google 有 `frontend`/`checkoutservice` 聚合职责 | BFF/聚合/编排服务可以独立存在，但不承载跨服务写事务 | 方法论允许显式编排/BFF；禁止把写一致性寄托在编排服务本地事务 |
| pig 同一代码库支持 cloud/boot 双模式 | 微服务是部署与组织选择，单个项目先保业务模块边界 | 保留业务交付准入与“不成立则模块化单体”；新增学习/技术验证模式（选择中大型项目并记录学习目标，不要求四项业务准入），两种模式共用领域边界与工程规则 |
| eShop ServiceDefaults / Google protos；mall-swarm mall-mbg / pig 单库模型 | 横切默认值与接口契约适合平台复用；共享 DB 模型/业务实现会破坏自治 | 新增“学习模式与代码复用验证”：服务标注复用定位（平台/可跨项目候选/项目专属），跨项目验证后再抽模板/starter/独立服务 |
| Google/eShop 服务数 8~11，Java 脚手架 6~8 | 成熟参考项目服务数可多，但不能作为新建项目起步标准 | 保留起步 3~5 个进程；新增“每个业务服务必须有能力、owner 与质量驱动” |
| 没有任何样本把“同一事务”当绝对禁令；跨服务事务普遍用事件/补偿而非大事务 | 拆开事务要付出一致性设计成本，不是禁止拆 | `split-boundary.md` 第 1 条改为“优先同服务，拆开须设计并记录一致性方案”；新增设计记录模板 |

## 五、验证局限与再验证时机

- 本研究只核对公开仓库结构与配置，不代表这些项目在生产环境无缺陷；Google Online Boutique 与 mall-swarm/pig 的部分做法（无鉴权、共享库）属于示例/脚手架取舍。
- 星标与推送时间会变化；技能每半年或大幅改动拆分规则时，按第一节口径重取 GitHub API 数据并更新本记录。
- 若后续在真实生成的项目中发现方法论导致错误拆分（例如过度拆分、跨服务一致性缺口、数据边界被绕过），应把案例补进本文件并回改方法论与 `SKILL.md`。

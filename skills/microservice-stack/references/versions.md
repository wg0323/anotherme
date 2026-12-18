# 版本基线、兼容矩阵与扩展位

核实时间 2026-12-18。数据来源：Spring 官方项目元数据（`api.spring.io/projects/spring-boot/generations` 与 `/releases`）、Spring Cloud 2025.0 Release Notes（GitHub `spring-cloud/spring-cloud-release` wiki）、Spring Cloud Alibaba 官方《版本发布说明》2025.x（`sca.aliyun.com/docs/2025.x/overview/version-explain/`）、Nacos 官方 Docker 快速开始（3.x 控制台独立端口 8080）、Spring Boot 3.5 可观测性文档（Micrometer Tracing + Zipkin）。半年后按第七节重查，结论是否仍成立以重查结果为准。

## 一、为什么是这组版本

JDK 17 是硬约束，直接决定版本线：

| 版本线 | 组合 | JDK 要求 | 结论 |
| --- | --- | --- | --- |
| 本栈默认 | Boot 3.5.16 + Spring Cloud 2025.0.3（Northfields）+ SCA 2025.0.0.0 | 17+ | 本技能默认 |
| 下一线 | Boot 4.0.x + Spring Cloud 2025.1.x（Oakwood）+ SCA 2025.1.0.0 | 21+ | JDK 17 不可用，JDK 升级后另立迁移任务 |
| 老线 | Boot 2.x + SC 2021/2022 + SCA 2.x | 8 / 11 | 存量项目照常，不套本技能 |

- Spring Boot 3.5.16 是 3.5 线最后一个 OSS 补丁（2026-06-25 发布，OSS 支持 2026-06-30 结束），与 `backend-stack` 的既定裁决一致：内网与自用项目接受，公网项目走 Boot 4 迁移扩展位。
- Spring Cloud 2025.0.x 对应 Boot 3.5.x，最后 OSS 版本为 2025.0.3；SC 与 Boot 必须成对，禁止 Boot 3.5 配 SC 2025.1，也禁止 Boot 4 配 SC 2025.0。
- Spring Cloud Alibaba 2025.0.0.0 官方适配 Boot 3.5.x 与 Spring Cloud 2025.0.x，自带组件版本 Nacos 3.0.3、Sentinel 1.8.9、Seata 2.5.0。

## 二、版本矩阵（默认栈）

| 维度 | 选型 | 版本来源 | 用途 |
| --- | --- | --- | --- |
| 运行环境 | JDK 17 | 固定 `<maven.compiler.release>17</maven.compiler.release>` | 编译/运行 |
| 基座 | `spring-boot-starter-parent` | 3.5.16 | parent pom（`{app}-parent/pom.xml`） |
| Spring Cloud | `org.springframework.cloud:spring-cloud-dependencies` | 2025.0.3 | BOM 导入 |
| Spring Cloud Alibaba | `com.alibaba.cloud:spring-cloud-alibaba-dependencies` | 2025.0.0.0 | BOM 导入 |
| 注册 + 配置中心 | Nacos Server 3.0.3（客户端经 SCA starter） | SCA 2025.0.0.0 绑定 | 服务发现 / 配置管理 |
| 网关 | Spring Cloud Gateway Server WebFlux（`spring-cloud-starter-gateway-server-webflux`，4.3.x） | SC BOM | 统一入口、路由、鉴权、跨域 |
| 服务调用 | Spring Cloud OpenFeign（`spring-cloud-starter-openfeign`，4.3.x）+ Spring Cloud LoadBalancer | SC BOM | 服务间同步调用 |
| 限流熔断 | Sentinel 1.8.9（`spring-cloud-starter-alibaba-sentinel`） | SCA BOM | 限流、熔断、降级 |
| 链路追踪 | `io.micrometer:micrometer-tracing-bridge-brave`、`io.zipkin.reporter2:zipkin-reporter-brave`（Zipkin 服务端 9411） | Boot BOM | traceId/spanId 与上报 |
| 可观测端点 | `spring-boot-starter-actuator` | Boot BOM | health / info |
| 分布式事务 | Seata 2.5.0 只列扩展位，**默认不引入**；跨服务一致性走 Outbox + RabbitMQ | — | — |
| 安全 | Spring Security 6.5.11 + jjwt 0.13.0 | 同 `backend-stack` | JWT 认证 |
| DAO / DB | MyBatis-Plus 3.5.19、MySQL 8.x、`mysql-connector-j` | 同 `backend-stack` | 持久层 |
| 缓存 | Spring Data Redis + Lettuce + Redisson 3.52.0；Redis 8.x | 同 `backend-stack` | 缓存 / 锁 / 幂等 |
| MQ | RabbitMQ 4.3+ + Spring AMQP | 同 `backend-stack` | 异步 / Outbox |
| API 文档 | Knife4j fork `com.baizhukui` 5.9.2 | 同 `backend-stack` | 在线接口文档 |
| 对象转换 | MapStruct 1.6.3 + Hutool 5.8.48 | 同 `backend-stack` | DTO/VO 转换 |

## 三、版本管理三层

1. **第 1 层 Boot BOM**：`spring-boot-starter-parent` 3.5.16 托管的依赖（Actuator、Micrometer Tracing、Jackson、Lombok、JUnit、`mysql-connector-j` 等）一律不写 `<version>`。
2. **第 2 层 Spring Cloud / SCA BOM**：在 `{app}-parent/pom.xml` 的 `<dependencyManagement>` 导入两个 BOM；Nacos discovery/config、OpenFeign、LoadBalancer、Gateway、Sentinel 的 starter 不写版本。
3. **第 3 层 BOM 外显式锁定**：MyBatis-Plus、Knife4j fork、Redisson、jjwt、MapStruct、Hutool 与 `backend-stack` 一致，在 parent pom 的 `<properties>` + `<dependencyManagement>` 锁死；子模块只写 `groupId`/`artifactId`，不出现 `<version>`。

parent pom 片段（`{app}-parent/pom.xml`）：

```xml
<properties>
  <java.version>17</java.version>
  <maven.compiler.release>17</maven.compiler.release>
  <maven.test.skip>true</maven.test.skip>
  <spring-cloud.version>2025.0.3</spring-cloud.version>
  <spring-cloud-alibaba.version>2025.0.0.0</spring-cloud-alibaba.version>
  <!-- MyBatis-Plus / Knife4j / Redisson / jjwt / MapStruct / Hutool 版本沿用 backend-stack 的锁法 -->
</properties>

<dependencyManagement>
  <dependencies>
    <dependency>
      <groupId>org.springframework.cloud</groupId>
      <artifactId>spring-cloud-dependencies</artifactId>
      <version>${spring-cloud.version}</version>
      <type>pom</type>
      <scope>import</scope>
    </dependency>
    <dependency>
      <groupId>com.alibaba.cloud</groupId>
      <artifactId>spring-cloud-alibaba-dependencies</artifactId>
      <version>${spring-cloud-alibaba.version}</version>
      <type>pom</type>
      <scope>import</scope>
    </dependency>
  </dependencies>
</dependencyManagement>
```

查某依赖实际解析到的版本，不靠印象：

```bash
mvn dependency:tree -Dincludes=org.springframework.cloud
mvn dependency:tree -Dincludes=com.alibaba.cloud
```

## 四、已废弃与易错写法对照

| 场景 | 已废弃 / 错误写法 | 当前正确写法 |
| --- | --- | --- |
| Gateway starter（SC 2025.0 起） | `spring-cloud-starter-gateway`、`spring-cloud-starter-gateway-mvc`（旧名仍可用但日志出弃用警告，将来移除） | `spring-cloud-starter-gateway-server-webflux`（本栈默认）；Servlet 栈才用 `spring-cloud-starter-gateway-server-webmvc` |
| Gateway 配置前缀 | `spring.cloud.gateway.routes`（旧前缀） | `spring.cloud.gateway.server.webflux.routes` |
| Nacos 配置加载 | `bootstrap.yml` + `spring-cloud-starter-bootstrap`；`spring.cloud.nacos.config.shared-configs` / `extension-configs`（SCA 2023.0.1.3 起废弃） | `spring.config.import: nacos:{dataId}?group=...`；缺配置可启动用 `optional:nacos:` |
| Nacos DataId 自动生成 | 依赖 `${spring.application.name}.${file-extension}` 自动生成 DataId | 在 `spring.config.import` 里逐条写明 DataId |
| Nacos HealthIndicator | 旧版本默认开启 | SCA 2025.0.x 起默认关闭，需显式 `spring.cloud.nacos.discovery.health-indicator.enabled=true` |
| Nacos 3.x 端口 | 只映射 8848 | 8848（HTTP/OpenAPI）+ 9848（gRPC）+ 8080（控制台，宿主机本地映射 18080 避让网关） |
| 熔断 | 同时引入 Sentinel 与 Resilience4j 两套 | SCA 生态默认 Sentinel，一个服务只留一套熔断实现 |
| 版本线 | Boot 3.5 配 SC 2025.1 / SCA 2025.1；Boot 4 配 SC 2025.0 | 严格按第一节的表成对选择 |

## 五、组件取舍

| 组件 | 默认 | 理由 / 触发条件 |
| --- | --- | --- |
| Nacos（注册 + 配置） | 引入 | SCA 生态一体两用，一个进程覆盖注册与配置 |
| Spring Cloud Gateway（WebFlux） | 引入 | 统一入口、鉴权、跨域、限流 |
| OpenFeign + LoadBalancer | 引入 | 服务间同步调用默认形态 |
| Sentinel | 引入 starter，规则按需配置 | 熔断降级与流量防护，不对每个接口预置规则 |
| Micrometer Tracing + Brave + Zipkin | 引入 | 链路追踪，traceId 进日志 |
| Seata | 扩展位 | 仅在 Outbox + 事件确认无法覆盖（需跨服务强一致回滚）且已立项时评估 |
| SkyWalking | 扩展位 | 已有观测平台时再评估，不与 Zipkin 并行 |
| K8s 部署 | 扩展位 | 单机/小规模先用 docker-compose + Dockerfile |
| 网关限流（Sentinel 网关插件 / Redis RateLimiter） | 扩展位 | 有真实限流需求时启用 |

### 扩展位（预留，不默认引入）

| 组件 | 触发条件 | 届时选型 | 接入前提 |
| --- | --- | --- | --- |
| Seata（分布式事务） | Outbox + MQ 的最终一致确实无法覆盖，必须跨服务强一致回滚，且已立项 | Seata 2.5.0（SCA 2025.0.0.0 绑定） | 先写清事务边界与回滚语义的设计文档；禁止无设计直接加依赖 |
| SkyWalking | 已有观测平台（公司/环境）要求接入，且已立项 | 按到时最新稳定版 | 与 Micrometer Tracing + Zipkin 二选一，不并行上报 |
| K8s 部署 | 单机/小规模 docker-compose 已不够用，且已立项 | 按到时集群规范 | 先完成每个服务的 Dockerfile 与健康检查 |
| 网关限流 | 有真实限流需求（防刷 / 防爬 / 大促） | Sentinel 网关插件或 Gateway Redis RateLimiter | 先有压测数据与限流规则，不预置 |

## 六、已知风险

- **Boot 3.5.16 与 Spring Cloud 2025.0.3 的 OSS 支持均已结束**（Boot 3.5 止于 2026-06-30）：后续 CVE 不再有社区补丁；内网与自用可接受，公网项目按 `backend-stack` 的 Boot 4 迁移扩展位处理。任何场景不得声称本栈「仍在 OSS 支持期」。
- Gateway 旧 starter 名自 SC 2025.0 起弃用：`mvn dependency:tree` 里不得再出现 `spring-cloud-starter-gateway`（无 `-server-webflux` 后缀）。
- Nacos 3.0.3 单机模式（`MODE=standalone`）只用于本地开发与测试；生产必须集群 + 持久化 + 开启鉴权（Nacos 官方快速开始页明确说明）。
- SCA 2025.0.x 与 Nacos Server 3.x 组合下，使用 public 或空字符串 namespace ID 需 Nacos Server 3.x（本栈已满足）。
- SCA 2025.0.x 起 Nacos 的旧配置写法（bootstrap / shared-configs / extension-configs）全部失效：现象是服务能启动但配置不生效，排查时先看是否还在用旧写法。
- Sentinel 1.8.9 规则默认存内存、重启丢失；生产需对接 Nacos 数据源持久化（属规则配置阶段，不在骨架内）。

## 七、核实方式（半年重查）

1. Spring Boot 支持周期与补丁：`https://api.spring.io/projects/spring-boot/generations` 与 `/releases`。
2. Spring Cloud 列车与组件清单：GitHub `spring-cloud/spring-cloud-release` wiki 的 Spring Cloud 2025.0 Release Notes。
3. Spring Cloud Alibaba 版本对应：`https://sca.aliyun.com/docs/2025.x/overview/version-explain/`。
4. Nacos Server 版本、端口与鉴权：`https://nacos.io/docs/latest/quickstart/quick-start-docker/`。
5. 工程实际解析：`mvn dependency:tree -Dincludes=org.springframework.cloud`、`-Dincludes=com.alibaba.cloud`，以输出为准、不以 pom 声明为准。

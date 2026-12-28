---
name: backend-stack
description: |
  后端默认技术栈的固定选型与新建工程约束。当用户新建 SpringBoot 后端项目、给系统补后端、
  选后端框架或中间件、确定 JDK/SpringBoot/MyBatis-Plus/Redis/RabbitMQ 的版本与单体多模块骨架时使用本技能。
  负责"选什么、版本从哪来、从哪起步"；工程结构与写法归 springboot-spec，Java 编码归 java-spec，
  消息可靠性归 rabbitmq-reliability。
---

# 后端默认技术栈

固定一套 JDK 17 下的主流方案：Spring Boot 3.5.16 单体多模块。选型只按"用的人多、资料好查、支持周期可查"排序，不追新版本线。版本依据、BOM 托管清单与扩展位见 `references/versions.md`（2026-12-05 核实）。存量项目已用其他栈就沿用现有栈；Boot 2.x 老项目按 `springboot-spec` 的 2.x 档处理，不套本技能。

## 一、默认栈

| 维度 | 选型 | 版本归属 |
| --- | --- | --- |
| 运行环境 | JDK 17 | 固定，`<maven.compiler.release>17` |
| 框架 | Spring Boot 3.5.16（3.x 最后补丁） | 父 pom 锁定 |
| 架构 | 单体多模块：后端收在 `{app}-parent/`，其 pom 为 parent，下辖 `{app}-common` / `{app}-framework` / `{app}-server`（`{app}` = 项目名全小写） | 骨架见 `references/scaffold.md` |
| Web | Spring MVC + Bean Validation | BOM 托管 |
| 安全 | Spring Security 6.5.11 + jjwt 0.13.0 | Security 随 BOM，jjwt 显式锁 |
| DAO | MyBatis-Plus 3.5.19（`mybatis-plus-spring-boot3-starter`） | 显式锁 |
| 数据库 | MySQL 8.x + HikariCP | driver 随 BOM |
| 缓存 | Spring Data Redis + Lettuce + Redisson 3.52.0；服务端 Redis 8.x | Lettuce 随 BOM，Redisson 显式锁 |
| MQ | RabbitMQ 4.3+ + Spring AMQP 3.2.12 | 随 BOM |
| API 文档 | Knife4j fork `com.baizhukui` 5.9.2 | 显式锁 |
| 对象转换 | MapStruct 1.6.3 + Hutool 5.8.48（框架层 `BeanUtils` 封装） | 均显式锁 |
| 构建/测试 | Maven 3.9.x；JUnit 5 | 随 BOM |

分层、接口+实现、DTO/VO、对象转换（`BeanUtils`/MapStruct）、幂等、日志、异常、UTF-8 五处对齐等写法一律按 `springboot-spec`，本技能不重复。

## 二、铁律

**BS-1**〔新建〕新建后端工程固定 JDK 17 + Spring Boot 3.5.16：`<parent>` 用 `spring-boot-starter-parent` 3.5.16，`<java.version>` 与 `<maven.compiler.release>` 均为 17。禁止自行换到 4.x 或 2.x 版本线；Boot 4 迁移是独立任务，触发条件见 `references/versions.md` 的「扩展位」。

**BS-2**〔通用〕依赖版本三层管理，缺一即不合规：① Boot BOM 已托管的依赖（Spring Security、Spring AMQP、Spring Data Redis、Lettuce、mysql-connector-j、Lombok、Jackson、Caffeine、JUnit）不写 `<version>`；② BOM 之外的 MyBatis-Plus、Knife4j（`com.baizhukui`）、Redisson、jjwt、MapStruct、Hutool——在 parent pom（`{app}-parent/pom.xml`）的 `<properties>` + `dependencyManagement` 统一锁死，`lombok-mapstruct-binding` 只在注解处理器路径中锁版本；③ 子模块只声明 groupId/artifactId，不出现 `<version>`。

**BS-3**〔新建〕仓库布局与模块命名（缺一即不合规）：① 后端 Maven 工程收在独立目录 `{app}-parent/`，其 `pom.xml` 是唯一 parent（packaging=pom），`<modules>` 只列 `{app}-common`、`{app}-framework`、`{app}-server` 三个子模块；**仓库根不放 pom.xml，仓库根不是 Maven 工程**。② `{app}` 一律替换为项目名全小写（仓库目录 `INTERVIEW` → `interview-common`），模块目录名与 Maven artifactId 必须带 `{app}-` 前缀；禁止把 `common`、`framework`、`server`、`miniapp`、`admin` 等裸名用作目录名或 artifactId。正文可用 common/framework/server 指代模块角色，但产出目录树、pom、README 项目结构时必须写全前缀。③ 前端模块与 `{app}-parent/` 平级、各自独立工程、天然不进 Maven `<modules>`：命名 `{app}-<端名>`（`{app}-admin`、`{app}-miniapp`），同端多个时加业务后缀（`{app}-admin-ops`、`{app}-miniapp-wechat`）。④ 根级目录 `assets/`、`db/`、`deploy/`、`docs/`、`logs/`、`.vscode/` 不带前缀，与 `{app}-parent/` 平级。⑤ 职责边界：common 只放响应体、异常、常量、枚举、工具；framework 只放安全、JWT、MyBatis-Plus、Redis、MQ 与 Web 全局配置；server 放启动类与业务模块包，业务类在 server 内按 SB-18「先模块后分层」。禁止新增业务域 Maven 模块，禁止把配置类放进 common 或 server。

**BS-4**〔通用〕认证固定 Spring Security 6（`SecurityFilterChain` Bean + lambda DSL）+ JWT（jjwt 0.13.0），会话 `STATELESS`，token 必须可撤销（Refresh Token 存 Redis 或 access token 黑名单）。禁止手写拦截器鉴权、禁止自研加解密。接线骨架见 `references/security-jwt.md`；越权、注入、脱敏、限流等安全基线按 `springboot-spec` 的 `references/security.md`。

**BS-5**〔通用〕缓存客户端固定 Spring Data Redis + Lettuce + Redisson：普通读写用 `StringRedisTemplate`/`RedisTemplate`，分布式锁与幂等状态用 Redisson；禁止引入 Jedis、禁止两套客户端并存。缓存服务端默认 Redis 8.x；6.2 仍兼容，既有环境照常使用。缓存写法（TTL 抖动、负缓存、cache-aside、击穿防护）一律按 `cache-spec` 执行。

**BS-6**〔通用〕消息队列固定 RabbitMQ + Spring AMQP，发布确认、Outbox、手动 ack、消费幂等、死信等可靠性写法一律按 `mq-reliability` 与 `rabbitmq-reliability` 执行（通用决定见前者，AMQP 实现见后者），本技能不重复其结论；不引入第二套 MQ。

**BS-7**〔通用〕默认栈之外的组件（Elasticsearch、Caffeine、Kafka/RocketMQ、Spring Cloud 等）先按 `references/versions.md` 的「扩展位」核对触发条件，经用户确认后引入，并把选型与理由写进项目 README 技术栈表；扩展件版本同样在 parent pom 锁死。Spring Cloud / 微服务方向已独立为 `microservice-stack` 技能，准入条件成立后按该技能执行。

## 三、按场景读取

| 场景 | 参考文件 |
| --- | --- |
| 版本基线、BOM 托管清单、核实来源、扩展位触发条件（ES/Caffeine/MQ/Boot 4）、已知风险 | `references/versions.md` |
| 仓库顶层布局（含 `{app}-miniapp` / `{app}-admin` / `assets` / `deploy` / `logs`）、三模块骨架、各模块 pom 要点、依赖清单、起步顺序、README 交付 | `references/scaffold.md` |
| 认证骨架：Security 6 过滤器链、jjwt 用法、token 结构与 Redis 键、登出 | `references/security-jwt.md` |

## 四、与其他技能的分工

| 维度 | 以谁为准 |
| --- | --- |
| 选什么框架/中间件/版本、模块骨架 | 本技能 |
| 微服务技术栈（Spring Cloud Alibaba）、多服务骨架、服务拆分/网关/链路 | `microservice-stack` |
| 工程结构分包、分层、DI、日志、异常、幂等、API 文档注解、README | `springboot-spec` |
| Java 编码规范 | `java-spec` |
| 建表、字段、索引、SQL | `db-spec` |
| MQ 可靠性写法 | `rabbitmq-reliability` |
| 缓存写法与穿透/雪崩/击穿防护 | `cache-spec` |
| 支付/退款接入、通知回调、对账与渠道适配器 | `payment-spec` |
| 测试范围与执行 | `test-execution` |
| 交付验收与证据 | `code-gate` |
| 前端与移动端选型 | `frontend-stack` |
| 容器编排、Compose 命名与资源限制 | `deploy-spec` |
| 方案设计阶段的入口与绑定 | `solution-design` + `common_rule`「方案与设计阶段的技能绑定」 |

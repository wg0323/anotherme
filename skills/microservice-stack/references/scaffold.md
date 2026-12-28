# 微服务仓库布局与模块骨架：从零到可启动

本文给新建微服务仓库的目录布局、模块职责、命名、端口表、pom 要点、配置基线、本地中间件与起步顺序。服务内的分层、DTO/VO、幂等、日志、异常、安全写法按 `springboot-spec` 与 `java-spec` 执行；版本基线见 `references/versions.md`；消息、缓存、建表分别按 `mq-reliability` + `rabbitmq-reliability`、`cache-spec`、`db-spec`；拆分依据与设计记录按 `references/decomposition-methodology.md`。

## 〇、拆分设计记录（动代码前门禁）

- 按 `references/decomposition-methodology.md` 完成六步法，先在仓库 `docs/microservice-decomposition.md` 落盘：项目模式与判定（业务交付/学习技术验证）、学习目标与代码复用验证设计（学习模式必填）、业务能力/限界上下文与上下文映射、服务-表/库归属、同步调用图、跨服务写一致性、所有权与质量驱动、被否决方案（模板见方法论第四节）。
- 后续目录布局、库名、端口表、网关路由、Feign 接口与事件契约必须与设计记录一致；未产出记录不得开始搭模块或写业务代码。
- 设计记录中每个业务服务须有唯一业务能力、独立库/表归属与 owner；`gateway`、`auth` 属基础模块单列；不把监控、代码生成、任务调度等支撑工具默认拆成业务服务。
- 学习/技术验证模式同样执行本门禁与第九节校验，并须记录学习目标、验证问题与成功标准，以及各服务的复用定位（平台/可跨项目业务能力候选/项目专属）与外部依赖；放宽的只是业务准入，工程规则不降。
- 生成完成后按第九节验证；边界或一致性方案变化先更新设计记录，再改代码。

## 一、目录布局

```text
{APP}/                                   # 仓库根：不是 Maven 工程，不放 pom.xml
├── .vscode/                             # settings.json / launch.json（不入库）
├── .gitignore
├── README.md                            # 全仓库一份（doc-writing 的 references/readme-template.md）
├── {app}-parent/                        # 唯一 Maven 聚合根，mvn 在此执行
│   ├── pom.xml                          # parent：packaging=pom，<modules> 列全部模块
│   ├── {app}-common/                    # 共享类型：Result/PageResult/BizException/ErrorCode/常量/枚举/util
│   ├── {app}-framework/                 # 共享基础配置：Security+JWT、Jackson(Long→String)、全局异常、Redis/MyBatis 基线
│   ├── {app}-api/                       # 跨服务契约：Feign 接口 + 跨服务 DTO + 事件契约（不含 Entity）
│   ├── {app}-gateway/                   # 网关：路由、JWT 验签、CORS、限流入口
│   ├── {app}-auth/                      # 认证授权服务：登录、token 签发/刷新/注销
│   └── {app}-{domain}-service/          # 业务服务（示例 {app}-user-service、{app}-order-service）
│       ├── Dockerfile
│       └── src/main/
│           ├── java/com/{company}/{app}/
│           │   ├── {Module}Application.java   # 本服务启动类，放根包
│           │   └── {module}/                 # SB-18 先模块后分层
│           │       ├── controller/
│           │       ├── service/
│           │       ├── service/impl/
│           │       ├── mapper/
│           │       ├── entity/
│           │       ├── dto/
│           │       └── vo/
│           └── resources/
│               ├── application.yml
│               ├── logback-spring.xml
│               └── mapper/                   # 使用原生 MyBatis 时的 XML
├── {app}-admin/                         # 前端后台（Vue3 + Element Plus），与 {app}-parent 平级
├── {app}-miniapp/                       # 小程序/App（uni-app），与 {app}-parent 平级
├── assets/                              # 设计稿、效果图等 UI 资源
├── db/                                  # 按服务分目录：db/{service}/*.sql，人工执行（SB-15）
├── deploy/                              # docker-compose.yml、.env.example、nginx 等部署资产
├── docs/                                # 含 microservice-decomposition.md（MS-13）
└── logs/
```

放置规则：

- 模块目录与 artifactId 一律带 `{app}-` 前缀（`{app}` = 项目名全小写）；根级目录（`assets`、`db`、`deploy`、`docs`、`logs`、`.vscode`）不带前缀。
- 仓库根不是 Maven 工程；`{app}-parent/pom.xml` 是唯一 parent，`<modules>` 列出全部共享模块与服务。
- 前端模块与 `{app}-parent/` 平级，不进 Maven。
- 每个服务模块自带启动类与 `Dockerfile`，可独立打包 `java -jar` 启动；服务内包结构仍按 `springboot-spec` SB-18「先模块后分层」，共享包 `common` / `framework` / `api` 在 `com.{company}.{app}` 之下。

## 二、模块职责

| 模块 | 职责 | 禁止 |
| --- | --- | --- |
| `{app}-common` | `Result<T>`、`PageResult<T>`、`BizException`、`ErrorCode`、枚举、常量、`BeanUtils` 等工具 | 不引 Spring Web、不连数据库、不放业务 |
| `{app}-framework` | Security + JWT、Jackson 全局配置（Long→String，SB-14）、`@ControllerAdvice` 全局异常（SB-5）、Redis/MyBatis-Plus 基线配置、公共日志模板 | 不放业务逻辑；不引 mysql 驱动 |
| `{app}-api` | 服务间 Feign 接口 + 跨服务 DTO + 事件契约 | 不放 Entity、实现类、Controller；不放共享 DB Entity/Mapper 实现模块；不被业务服务实现反向依赖 |
| `{app}-gateway` | 路由、JWT 验签、CORS、限流入口、不可信头剥离 | 不做业务逻辑、不直连数据库、不引 Servlet 栈依赖 |
| `{app}-auth` | 登录/注册/刷新/注销、JWT 签发、refresh token 存 Redis | 不承载业务领域逻辑 |
| `{app}-{domain}-service` | 业务域 CRUD + 自有数据库 + 对外 REST + `/internal/**` 内部接口 + 发/收事件 | 不访问其他服务数据库；不依赖其他业务服务的实现模块；不共享 DB 实体/Mapper 模块 |

## 三、命名规则

| 对象 | 规则 | 示例 |
| --- | --- | --- |
| 聚合根目录 / parent artifactId | `{app}-parent` | `shop-parent` |
| 共享模块 / 基础服务 | `{app}-common`、`{app}-framework`、`{app}-api`、`{app}-gateway`、`{app}-auth` | 同左 |
| 业务服务 | `{app}-{domain}-service`，`{domain}` 为小写单数英文单词 | `shop-order-service` |
| 服务注册名 `spring.application.name` | 与模块 artifactId 完全一致 | `shop-order-service` |
| 启动类 | `{模块名去连字符转大驼峰}Application`，放根包 | `ShopOrderServiceApplication` |
| Java 包名 | `com.{company}.{app}`；共享包 `common` / `framework` / `api`；业务包在 `{app}.{module}` | `com.acme.shop.order.entity` |
| Nacos 配置 dataId | 公共 `{app}-common.yaml` + 各服务 `{spring.application.name}.yaml` | `shop-order-service.yaml` |
| 数据库 | `{app}_{service}`（service 取 domain 或服务短名），独立账号同名 | `shop_order` |
| 网关路由路径 | `/api/{domain}/**` → `lb://{app}-{domain}-service` | `/api/order/**` → `lb://shop-order-service` |

## 四、端口表

| 组件 / 服务 | 宿主机端口 | 说明 |
| --- | --- | --- |
| `{app}-gateway` | 8080 | 唯一对外暴露端口 |
| `{app}-auth` | 8081 | |
| 业务服务 | 8082 起顺序分配 | 分配后登记进 README 端口表，此后不得随意改动 |
| Nacos HTTP | 8848 | 客户端 OpenAPI |
| Nacos gRPC | 9848 | 客户端 gRPC |
| Nacos 控制台 | 18080 → 容器 8080 | 3.x 控制台独立端口，宿主机改 18080 避让网关 |
| MySQL | 3306 | |
| Redis | 6379 | |
| RabbitMQ | 5672 / 15672 | 管理台 15672 |
| Zipkin | 9411 | |

## 五、各模块 pom 要点

| 模块 | 关键依赖 | 版本来源 |
| --- | --- | --- |
| `{app}-parent/pom.xml` | `spring-boot-starter-parent` 3.5.16；导入 `spring-cloud-dependencies` 2025.0.3 与 `spring-cloud-alibaba-dependencies` 2025.0.0.0（写法见 `references/versions.md`）；锁 MyBatis-Plus / Knife4j / Redisson / jjwt / MapStruct / Hutool；`maven.test.skip`（SB-11）；`-parameters` 与 MapStruct 注解处理器三件套（写法见 `springboot-spec` 的 `references/bean-conversion.md`） | parent 自身 |
| `{app}-common` | lombok（optional）、hutool-core | Boot BOM / parent |
| `{app}-framework` | common、spring-boot-starter-web、spring-boot-starter-security、spring-boot-starter-validation、spring-boot-starter-data-redis、spring-boot-starter-amqp、mybatis-plus-spring-boot3-starter、redisson-spring-boot-starter、knife4j-openapi3-jakarta-spring-boot-starter（`com.baizhukui`）、jjwt 三件、lombok | Boot BOM / parent |
| `{app}-api` | common、spring-cloud-starter-openfeign、lombok | Boot BOM / SC BOM |
| `{app}-gateway` | spring-cloud-starter-gateway-server-webflux、spring-cloud-starter-loadbalancer、spring-cloud-starter-alibaba-nacos-discovery、spring-cloud-starter-alibaba-nacos-config、spring-cloud-starter-alibaba-sentinel、spring-boot-starter-security、spring-boot-starter-actuator、micrometer-tracing-bridge-brave、zipkin-reporter-brave、lombok | Boot BOM / SC BOM / SCA BOM |
| `{app}-auth` | framework、spring-cloud-starter-alibaba-nacos-discovery、spring-cloud-starter-alibaba-nacos-config、spring-cloud-starter-openfeign、spring-cloud-starter-loadbalancer、spring-cloud-starter-alibaba-sentinel、spring-boot-starter-actuator、micrometer-tracing-bridge-brave、zipkin-reporter-brave、mysql-connector-j（runtime）、lombok、mapstruct、spring-boot-starter-test（test） | Boot BOM / SC BOM / SCA BOM / parent |
| 业务服务 | 同 `{app}-auth`，另加 `{app}-api` | 同上 |

- 子模块的 `<parent>` 指向 `{app}-parent`，子模块内不出现 `<version>`。
- mysql 驱动只进需要数据库的服务（auth、业务服务），runtime 作用域；gateway 不引。
- gateway 是 WebFlux 栈：不引 `spring-boot-starter-web`、不引 MyBatis-Plus，它的配置类与 Servlet 版 Security 不适用。
- `spring-cloud-starter-loadbalancer` 显式引入：Gateway 4.3 移除 Ribbon 后没有它 `lb://` 无法解析；OpenFeign 用服务名调用同样依赖它。

## 六、配置基线（application.yml）

网关 `{app}-gateway/src/main/resources/application.yml`：

```yaml
server:
  port: 8080
  shutdown: graceful

spring:
  application:
    name: {app}-gateway
  config:
    import:
      - optional:nacos:{app}-common.yaml
      - optional:nacos:${spring.application.name}.yaml
  cloud:
    nacos:
      server-addr: ${NACOS_ADDR:127.0.0.1:8848}
      username: ${NACOS_USERNAME:nacos}
      password: ${NACOS_PASSWORD:}
      discovery:
        namespace: ${NACOS_NAMESPACE:dev}
      config:
        namespace: ${NACOS_NAMESPACE:dev}
    gateway:
      server:
        webflux:
          routes:
            - id: {app}-auth
              uri: lb://{app}-auth
              predicates:
                - Path=/auth/**
            - id: {app}-user-service
              uri: lb://{app}-user-service
              predicates:
                - Path=/api/user/**
              filters:
                - StripPrefix=1
  lifecycle:
    timeout-per-shutdown-phase: 30s

management:
  endpoints:
    web:
      exposure:
        include: health,info
  tracing:
    sampling:
      probability: 0.1
  zipkin:
    tracing:
      endpoint: ${ZIPKIN_ENDPOINT:http://127.0.0.1:9411/api/v2/spans}
```

业务服务 `{app}-user-service/src/main/resources/application.yml`：

```yaml
server:
  port: 8082              # 按端口表分配
  shutdown: graceful

spring:
  application:
    name: {app}-user-service
  config:
    import:
      - optional:nacos:{app}-common.yaml
      - optional:nacos:${spring.application.name}.yaml
  cloud:
    nacos:
      server-addr: ${NACOS_ADDR:127.0.0.1:8848}
      username: ${NACOS_USERNAME:nacos}
      password: ${NACOS_PASSWORD:}
      discovery:
        namespace: ${NACOS_NAMESPACE:dev}
      config:
        namespace: ${NACOS_NAMESPACE:dev}
    openfeign:
      client:
        config:
          default:
            connect-timeout: 2000
            read-timeout: 5000
  lifecycle:
    timeout-per-shutdown-phase: 30s

management:
  endpoints:
    web:
      exposure:
        include: health,info
  tracing:
    sampling:
      probability: 0.1
  zipkin:
    tracing:
      endpoint: ${ZIPKIN_ENDPOINT:http://127.0.0.1:9411/api/v2/spans}
```

- 本地 `application.yml` 只留启动必需项（服务名、端口、Nacos 地址、namespace、采样率）；数据源、Redis、业务开关等放 Nacos 对应 dataId，或走环境变量占位。
- 每个业务服务的 Nacos dataId（`{spring.application.name}.yaml`）配置自己的数据源：`spring.datasource.url` 指向 `{app}_{service}` 库、账号为独立账号（与库同名，密码走环境变量）；禁止所有服务复用同一数据源或账号。
- `spring.config.import` 的写法以 SCA 官方快速开始为准（`optional:nacos:{dataId}` 缺配置也能启动）；**禁止** `bootstrap.yml` 与 `shared-configs` / `extension-configs`（MS-7）。
- 凭据与密钥（`NACOS_PASSWORD`、DB 密码、JWT 密钥）只写环境变量占位符，禁止写死进仓库。
- Gateway 配置前缀是 2025.0 起的 `spring.cloud.gateway.server.webflux.*`；旧 `spring.cloud.gateway.routes` 已弃用，写旧前缀会在 5.x 静默失效。

## 七、本地中间件（deploy/docker-compose.yml）

```yaml
name: {app}              # 顶层显式固定 Compose 项目名，不依赖目录名（deploy-spec DS-2）

services:
  nacos:
    image: nacos/nacos-server:v3.0.3
    container_name: {app}-nacos
    environment:
      MODE: standalone
      JVM_XMS: 256m          # 镜像默认堆 1g，按容器 limit 调低（deploy-spec DS-5）
      JVM_XMX: 512m
      NACOS_AUTH_ENABLE: "true"
      NACOS_AUTH_TOKEN: ${NACOS_AUTH_TOKEN:?set NACOS_AUTH_TOKEN in deploy/.env}
      NACOS_AUTH_IDENTITY_KEY: ${NACOS_AUTH_IDENTITY_KEY:?set NACOS_AUTH_IDENTITY_KEY in deploy/.env}
      NACOS_AUTH_IDENTITY_VALUE: ${NACOS_AUTH_IDENTITY_VALUE:?set NACOS_AUTH_IDENTITY_VALUE in deploy/.env}
    ports:
      - "8848:8848"
      - "9848:9848"
      - "18080:8080"       # 3.x 控制台容器内 8080，宿主机 18080 避让网关
    volumes:
      - nacos-data:/home/nacos/data
    restart: unless-stopped
    deploy:
      resources:
        limits:
          memory: ${NACOS_MEM_LIMIT:-1g}
          cpus: "${NACOS_CPU_LIMIT:-1.0}"

  mysql:
    image: mysql:8.4
    environment:
      MYSQL_ROOT_PASSWORD: ${MYSQL_ROOT_PASSWORD:?set MYSQL_ROOT_PASSWORD in deploy/.env}
    ports:
      - "3306:3306"
    volumes:
      - mysql-data:/var/lib/mysql
    restart: unless-stopped
    deploy:
      resources:
        limits:
          memory: ${MYSQL_MEM_LIMIT:-768m}
          cpus: "${MYSQL_CPU_LIMIT:-1.0}"

  redis:
    image: redis:8
    ports:
      - "6379:6379"
    restart: unless-stopped
    deploy:
      resources:
        limits:
          memory: ${REDIS_MEM_LIMIT:-256m}
          cpus: "${REDIS_CPU_LIMIT:-0.5}"

  rabbitmq:
    image: rabbitmq:4.3-management
    ports:
      - "5672:5672"
      - "15672:15672"
    restart: unless-stopped
    deploy:
      resources:
        limits:
          memory: ${RABBITMQ_MEM_LIMIT:-512m}
          cpus: "${RABBITMQ_CPU_LIMIT:-1.0}"

  zipkin:
    image: openzipkin/zipkin
    ports:
      - "9411:9411"
    restart: unless-stopped
    deploy:
      resources:
        limits:
          memory: ${ZIPKIN_MEM_LIMIT:-384m}
          cpus: "${ZIPKIN_CPU_LIMIT:-0.5}"

volumes:
  nacos-data:
  mysql-data:
```

- 敏感值放 `deploy/.env`（加进 `.gitignore`），另提交 `deploy/.env.example` 模板（只写键名，不写真实值）；`NACOS_AUTH_TOKEN` 需 Base64 编码且长度达标（以 Nacos 官方要求为准）。
- 资源限制默认值是 32G 开发机档（本栈中间件合计约 2.9G，容器总预算 ≤ 8G）；测试/生产按 `deploy-spec` 分档在部署机 `deploy/.env` 覆盖（如 `MYSQL_MEM_LIMIT=2g`），不改 compose 文件。
- 本 compose 只用于本地开发；Nacos `MODE=standalone` 不是生产部署（生产需集群 + 持久化 + 鉴权）。
- 首次打开 `http://127.0.0.1:18080` 会要求初始化管理员密码；随后在控制台创建 `dev` namespace 与各 dataId（`{app}-common.yaml`、`{app}-gateway.yaml`、`{app}-auth.yaml`、`{app}-user-service.yaml` …）。

## 八、起步顺序（每步带验证点）

0. 完成 `docs/microservice-decomposition.md` 并通过第〇节门禁 → 验证：项目模式与判定、学习/复用目标、上下文映射、服务-表归属、同步调用图、一致性方案齐全；用户确认的扩展位（Seata/Saga/TCC）已记录（学习模式不按偏离处理）。
1. 建 `{app}-parent/` 与 parent pom，及 `{app}-common`、`{app}-framework`、`{app}-api`、`{app}-gateway`、`{app}-auth`、第一个业务服务目录 → 验证：`cd {app}-parent && mvn -q compile` 通过；仓库根不存在 `pom.xml`；没有裸名模块目录；模块与记录一致。
2. `docker compose -f deploy/docker-compose.yml up -d` → 验证：`http://127.0.0.1:18080` 能打开 Nacos 控制台；在控制台建好 `dev` namespace 与各 dataId。
3. 配 gateway（application.yml、路由、JWT 验签过滤器）→ 验证：启动 `{app}-gateway`，Nacos 服务列表出现 `{app}-gateway`，`http://127.0.0.1:8080/actuator/health` 返回 UP。
4. 配 auth（framework Security/JWT、登录接口）→ 验证：经网关调 `/auth/login` 能拿到 token；Nacos 列表出现 `{app}-auth`。
5. 建第一个业务服务（SB-18 结构、REST 接口经网关可达、Feign 调其他服务）→ 验证：`/api/{domain}/...` 经 8080 可达；日志带 traceId；Zipkin（`http://127.0.0.1:9411`）能查到 gateway → 业务服务的链路。
6. 补 Dockerfile、README（端口表、启动顺序）、`db/{service}/` 建表脚本 → 验证：照 README 从零再走一遍成功。

## 九、交付前验证清单

- `docs/microservice-decomposition.md` 存在且与代码一致：服务模块、数据库、端口、网关路由、Feign/事件契约逐项对得上；没有记录之外的服务/表。
- 学习/技术验证模式的项目满足中大型门槛（≥3 个独立业务能力/子域 + 跨域流程/真实状态复杂度）；设计记录含学习目标、验证问题/成功标准、各服务复用定位（平台/可跨项目候选/项目专属）与外部依赖；工程规则与业务模式同样执行。
- 每个业务服务的数据源指向自己的 `{app}_{service}` 库与独立账号；`db/{service}/` 有对应 DDL；无跨服务数据源、无跨服务表访问、无共享 DB 实体/Mapper 模块。
- 同步调用图与设计记录一致；跨服务写走 Outbox/事件/幂等或记录中的 Saga/TCC 方案；显式编排/BFF 逐跳有超时、降级、幂等；无跨服务本地事务。
- 每个业务服务有明确业务能力、owner 与质量驱动；不存在无驱动力凑数的纳米服务。
- `mvn -q compile` 零错误；每个服务 `mvn -pl {module} -am package` 能独立出 jar。
- Nacos 服务列表注册齐全；至少一条 `lb://` 路由经网关转发成功。
- `spring.config.import` 生效：改 Nacos 上的配置能热更新（`@RefreshScope` 或 `@ConfigurationProperties` 验证）。
- 日志含 traceId；Zipkin UI 有跨服务链路；`/actuator/health` UP。
- 停服务时能看到 graceful shutdown 生效。
- 端口表、dataId、数据库名与 README 一致；仓库内无硬编码 IP、无明文密码。
- 子模块 `<parent>` 指向 `{app}-parent`、无 `<version>`；依赖树无 `spring-cloud-starter-gateway`（旧名）。

# 网关、鉴权与流量边界

本文管「外部怎么进来」：`{app}-gateway` 的路由、JWT 验签、不可信头剥离、CORS、限流与文档暴露，以及服务端口暴露约束。业务服务内部的安全基线仍按 `springboot-spec` SB-6 与 `backend-stack` BS-4。

## 一、流量边界

- **外部流量一律经 `{app}-gateway`**（默认 8080）；业务服务、auth、Nacos 控制台、Zipkin 等都不直接暴露公网。
- 宿主机/容器编排只暴露网关端口；业务服务在容器网络/内网互访。本地开发允许临时映射业务端口直连调试，但不得带进部署配置。
- 网关只做：路由、鉴权入口、跨域、限流入口、审计日志、不可信头剥离。**不做业务逻辑、不直连数据库**。

## 二、网关技术栈与路由

- WebFlux 栈：`spring-cloud-starter-gateway-server-webflux` + `spring-cloud-starter-loadbalancer` + Nacos discovery；不引 `spring-boot-starter-web`（Servlet）与 MyBatis。
- 路由配置前缀是 `spring.cloud.gateway.server.webflux.*`（2025.0 起，旧 `spring.cloud.gateway.*` 已弃用）。
- 路由到服务用 `lb://{service-name}`（服务名 = `spring.application.name` = 模块 artifactId）。

```yaml
spring:
  cloud:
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
```

- 路由路径约定：`/api/{domain}/**` → `lb://{app}-{domain}-service`；`/auth/**` → `lb://{app}-auth`（登录相关不剥前缀）。
- 不要用 `http://127.0.0.1:8082` 这类硬编码目标；不要用 `discovery.locator.enabled: true` 暴露全部服务名当路由（默认关闭）。

## 三、鉴权边界（两层防线）

| 层 | 做什么 | 不做什么 |
| --- | --- | --- |
| 网关（WebFlux） | 对除白名单外的请求验签 JWT；失败返回 401 JSON；通过后原样透传 `Authorization` | 不做角色/业务权限细判（由业务服务按需判断） |
| 业务服务（Servlet） | 作为资源服务器再验一次 JWT（SB-4 的 Security 6 + jjwt 0.13.0） | 不信任任何自报身份头 |

- 网关与业务服务使用**同一套 JWT 密钥/公私钥与 token 结构**（沿用 BS-4），`JWT_SECRET` 走环境变量注入。
- 网关是 WebFlux 栈：过滤器用 `WebFilter` / `GlobalFilter`，**不要照抄 Servlet 版 `SecurityConfig`（`HttpSecurity`、`OncePerRequestFilter` 在 WebFlux 不存在）**。
- 白名单路径（示例，按项目调整）：`/auth/login`、`/auth/register`、`/auth/refresh`、`/actuator/health`、开发环境的文档路径。白名单放配置文件，不散落在代码里。

```yaml
security:
  jwt:
    secret: ${JWT_SECRET}          # 环境变量注入，禁止明文入库
    whitelist:
      - /auth/login
      - /auth/register
      - /auth/refresh
      - /actuator/health
```

网关鉴权过滤器要点（示例逻辑）：

1. 命中白名单 → 直接放行；
2. 取 `Authorization: Bearer <token>`，缺失或验签失败 → 401 JSON（统一响应体）；
3. 验签通过 → 继续链路，并把 `Authorization` 透传给下游服务用于二次验签。

## 四、不可信头剥离（强制）

客户端可以伪造任意请求头，网关入口必须剥离内部信任头，再由网关按验签结果按需写入：

- 必剥清单：`X-User-Id`、`X-User-Name`、`X-User-Roles`、`X-Internal-*`、`X-Forwarded-Prefix` 等网关不主动生成的头。
- 实现可用网关 `default-filters` 的 `RemoveRequestHeader`（先剥后写），或全局过滤器统一处理：

```yaml
spring:
  cloud:
    gateway:
      server:
        webflux:
          default-filters:
            - RemoveRequestHeader=X-User-Id
            - RemoveRequestHeader=X-User-Name
            - RemoveRequestHeader=X-User-Roles
```

- 业务服务的 `CurrentUserProvider` 只从 Spring Security 验签结果读取身份（沿用 SB-16 的约定：网关透传场景下身份头一定是网关剥离后注入的），禁止直读客户端自报头。

## 五、CORS 统一在网关

- 跨域只在网关配置（`globalcors`），业务服务不各自配 CORS，避免响应头重复冲突。

```yaml
spring:
  cloud:
    gateway:
      server:
        webflux:
          globalcors:
            cors-configurations:
              '[/**]':
                allowed-origins:
                  - "http://localhost:5173"
                allowed-methods:
                  - GET
                  - POST
                  - PUT
                  - DELETE
                allowed-headers:
                  - "*"
                allow-credentials: true
```

- `allowed-origins` 按环境（dev / prod 前端域名）从配置中心注入，生产禁止 `"*"` 配 `allow-credentials: true`。

## 六、限流（扩展位）

- 默认不配置限流规则；有真实需求（防刷 / 防爬 / 大促）时启用：Sentinel 网关插件或 Spring Cloud Gateway 的 Redis RateLimiter。
- 限流针对外部入口（按 IP / 用户 / 路由维度），触发条件与选型见 `references/versions.md` 扩展位。

## 七、API 文档暴露

- 开发环境：可以直接访问服务的 `/doc.html`（本机直连服务端口）或经网关按需转发；仅限开发。
- 生产环境：每个服务 `knife4j.production=true`（SB-10），文档路径不暴露公网；网关不要为 `/doc.html` 配公开路由。
- 文档聚合不是默认需求：确需聚合时按独立任务评估，不默认打开。

## 八、端口与访问约束

| 对象 | 谁能访问 | 备注 |
| --- | --- | --- |
| `{app}-gateway` 8080 | 公网 / 前端 | 唯一对外入口 |
| `{app}-auth`、业务服务（8081、8082+） | 容器网络 / 内网（网关、服务间 Feign） | 不映射公网；本地开发可临时映射 |
| Nacos 8848 / 9848 / 控制台 18080 | 内网 | 控制台不开公网；Nacos 3.x 控制台容器内 8080、宿主机 18080 |
| Zipkin 9411、MySQL 3306、Redis 6379、RabbitMQ 5672/15672 | 内网 | 同上 |

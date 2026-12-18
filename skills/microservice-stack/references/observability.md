# 可观测性与生命周期：链路、日志与优雅停机

每个服务都要「能被看见、能被找回来」：一条请求从网关进来，跨 N 个服务后能在 Zipkin 里串成一条 trace，在任何一处日志里能按同一个 traceId 搜出全链路。依赖与配置以 Spring Boot 3.5 与 SC 2025.0.x 官方为准。

## 一、依赖（版本随 Boot BOM，不写版本号）

| 依赖 | 坐标 | 用途 |
| --- | --- | --- |
| Actuator | `org.springframework.boot:spring-boot-starter-actuator` | `/actuator/health`、`/actuator/info` |
| Tracing 桥 | `io.micrometer:micrometer-tracing-bridge-brave` | Micrometer Tracing + Brave |
| Zipkin 上报 | `io.zipkin.reporter2:zipkin-reporter-brave` | 把 span 报给 Zipkin |
| Zipkin 服务端 | 容器 `openzipkin/zipkin`（端口 9411） | 本地/开发查看链路（`deploy/docker-compose.yml`） |

## 二、配置基线

```yaml
management:
  endpoints:
    web:
      exposure:
        include: health,info
  tracing:
    sampling:
      probability: 0.1            # dev 本地用 1.0，生产 0.1
  zipkin:
    tracing:
      endpoint: ${ZIPKIN_ENDPOINT:http://127.0.0.1:9411/api/v2/spans}

server:
  shutdown: graceful

spring:
  lifecycle:
    timeout-per-shutdown-phase: 30s
```

- 采样率：dev / 本地 `management.tracing.sampling.probability: 1.0`（看全量链路）；生产 `0.1` 起步（10%），不要在生产配 1.0（Zipkin 与带宽会被打爆）。
- Zipkin 端点通过 `ZIPKIN_ENDPOINT` 环境变量注入，各环境各自配置。
- 网关与每个业务服务都要有这几项；网关是链路的第一跳。

## 三、traceId / spanId 进日志

- Micrometer Tracing 会自动把 `traceId`、`spanId` 写进 MDC（键名 `traceId` / `spanId`）；Feign、RestTemplate、Gateway 等（Micrometer Observation 集成的 HTTP 客户端）会自动传播 trace 上下文。
- 沿用 `springboot-spec` SB-9 的 `logback-spring.xml`（include `defaults.xml`，用内置 `${CONSOLE_LOG_PATTERN}` / `${FILE_LOG_PATTERN}`）；Spring Boot 3 启用 Tracing 后默认日志格式已带 traceId/spanId。若自定义了 pattern，保留 `${LOG_CORRELATION_PATTERN}` 或显式加入 `%X{traceId:-}` 与 `%X{spanId:-}`：

```xml
<!-- 仅在自定义 pattern 时参考；优先沿用 SB-9 的 logback-spring.xml 与内置 pattern -->
<property name="CONSOLE_LOG_PATTERN"
          value="%d{yyyy-MM-dd HH:mm:ss.SSS} %5p [%15.15t] [%X{traceId:-},%X{spanId:-}] %-40.40logger{39} : %m%n"/>
```

- 业务日志仍按 SB-4：`@Slf4j`、`{}` 占位符；禁止把 traceId 拼进 message 字符串（MDC 会自动带）。

## 四、Actuator 与健康检查

- 暴露 `health,info`（不暴露 `*`）：`management.endpoints.web.exposure.include: health,info`；`/actuator/health` 用于 Nacos 探活与人工验证，`/actuator/info` 可放版本信息。
- Nacos HealthIndicator 在 SCA 2025.0.x 起默认关闭：需要把 Nacos 健康检查并入 Actuator 时显式配置 `spring.cloud.nacos.discovery.health-indicator.enabled: true`；不配不影响注册与心跳。
- Actuator 端点同样只在内网/容器网络可达，不对外暴露（见 `references/gateway-security.md` 第八节）。

## 五、优雅停机

- 每个服务配置 `server.shutdown: graceful` + `spring.lifecycle.timeout-per-shutdown-phase: 30s`：停进程时先停止接收新请求、等在途请求处理完（最多 30s）再退出。
- Nacos 侧表现为：进程优雅停机后心跳停止，临时实例被摘除；发布顺序是先停止流量再停进程（有序下线属部署规范，K8s 的 preStop 等属扩展位）。
- 验证：停服务时日志能看到 graceful shutdown 过程（如 `Commencing graceful shutdown`），期间新请求由网关/负载均衡的其他实例承接。

## 六、验证步骤

1. 起中间件与两个服务（如 gateway + 业务服务），访问一个会触发跨服务调用的接口；
2. 业务服务日志中能看到 `[traceId,spanId]`，且两个服务的 traceId 相同；
3. 打开 `http://127.0.0.1:9411`（Zipkin UI），能搜到该 traceId 的完整链路（gateway → 业务服务）；
4. `curl http://127.0.0.1:8080/actuator/health` 返回 `{"status":"UP"}`；
5. 停服务观察 graceful shutdown 日志，期间接口无 5xx 尖刺。

## 七、与扩展位的关系

- SkyWalking 属扩展位：已有观测平台要求接入且已立项时才评估；与 Micrometer Tracing + Zipkin 二选一，不要并行上报（见 `references/versions.md` 扩展位）。
- 指标（Prometheus/Grafana）与日志聚合（ELK）不在默认骨架内，属扩展位；骨架先保证 traceId 能串起日志。

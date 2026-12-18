# 服务间调用、契约与一致性边界

本文管「服务之间怎么连」：Feign 契约放哪、超时重试怎么设、熔断降级怎么写、错误与幂等怎么传、事件契约怎么定、分布式事务边界在哪。服务内的分层/Controller/Service 写法仍按 `springboot-spec` 与 `java-spec`。

## 一、Feign 契约放 `{app}-api`

- 所有服务间同步接口统一用 `@FeignClient`，接口与 DTO 只放在 `{app}-api` 模块（包 `com.{company}.{app}.api.{domain}`），命名 `{Domain}Client`。
- 被调用方在 `/internal/{domain}/**` 下提供 REST 实现（Controller 在自己的服务里，支持 Service 按 `springboot-spec`）；调用方只依赖 `{app}-api`。
- `{app}-api` 不含 Entity、不含实现类；业务服务之间不得互相依赖实现模块。

```java
// {app}-api 模块：com.{company}.{app}.api.order.OrderClient
@FeignClient(name = "{app}-order-service", path = "/internal/orders")
public interface OrderClient {

    @GetMapping("/{id}")
    Result<OrderDto> getById(@PathVariable("id") Long id);

    @PostMapping("/batch")
    Result<List<OrderDto>> listByIds(@RequestBody List<Long> ids);

    @PostMapping("/{id}/cancel")
    Result<Void> cancel(@PathVariable("id") Long id);
}
```

- 调用方启动类（或配置类）标注 `@EnableFeignClients(basePackages = "com.{company}.{app}.api")`；启动类本身按 `springboot-spec`。
- 参数注解写全名字（`@PathVariable("id")`、`@RequestParam("status")`），不依赖编译期 `-parameters` 猜测。
- 跨服务 DTO 的 `@Schema` 描述按 SB-10 执行；DTO 字段变更按「向后兼容」处理。

## 二、超时基线（必须设置）

所有 Feign 客户端必须设置连接与读取超时，禁止沿用无限等待默认值：

| 项 | 基线 | 说明 |
| --- | --- | --- |
| connectTimeout | 2000 ms | 建连失败快速暴露 |
| readTimeout | 5000 ms | 按接口实测耗时调整，慢接口单独配置 |

全局默认配在配置中心或本地 `application.yml`；个别接口慢时用 `{client-name}` 覆盖（`{client-name}` 取 `@FeignClient(name=...)` 或 `contextId`）：

```yaml
spring:
  cloud:
    openfeign:
      client:
        config:
          default:
            connect-timeout: 2000
            read-timeout: 5000
          {app}-order-service:      # 订单服务单独放宽
            connect-timeout: 2000
            read-timeout: 8000
```

## 三、重试策略

- **默认不重试**：Spring Cloud OpenFeign 默认 `Retryer.NEVER_RETRY`，保持不变。
- 只对**幂等查询**（GET / 幂等批量查询）开启有限重试：最多 3 次、带指数退避或固定退避，且仅限对应客户端。
- **写接口禁止自动重试**：服务间写操作的重试依赖 `Idempotency-Key` 幂等（SB-16）；重复送达由下游去重，不靠客户端层面盲目重发。
- 网关、Feign、Sentinel 三者不得叠加同一次请求的重试次数（重试风暴）。

## 四、熔断与降级（Sentinel）

- 依赖 `spring-cloud-starter-alibaba-sentinel`（SCA BOM 管版本），开启 OpenFeign 与 Sentinel 的集成（配置键以 SCA 2025 官方文档为准，常见为 `spring.cloud.openfeign.sentinel.enabled: true`，旧教程的 `feign.sentinel.enabled` 不再作为首选写法）。
- 需要降级的客户端提供 `fallbackFactory`（禁止用 `fallback` 覆盖类，丢失异常）：记录日志并返回明确的失败 `Result` 或业务降级值，**禁止把失败吞掉当成功返回**：

```java
@FeignClient(
        name = "{app}-order-service",
        path = "/internal/orders",
        fallbackFactory = OrderClientFallbackFactory.class)
public interface OrderClient {
    // 方法同上
}

@Component
@Slf4j
@RequiredArgsConstructor
public class OrderClientFallbackFactory implements FallbackFactory<OrderClient> {

    @Override
    public OrderClient create(Throwable cause) {
        return new OrderClient() {
            @Override
            public Result<OrderDto> getById(Long id) {
                log.warn("order-service 降级 getById id={}", id, cause);
                return Result.fail(ErrorCode.REMOTE_SERVICE_UNAVAILABLE, "订单服务暂不可用");
            }
            // 其余方法同样返回明确失败码
        };
    }
}
```

- 熔断规则按业务需要配置，不预置堆规则；Sentinel 规则持久化数据源属配置阶段（见 `references/versions.md` 已知风险）。

## 五、错误传递

- 统一响应仍是 `Result<T>` + `ErrorCode`（`{app}-common`，SB-5）。
- 下游业务失败（4xx/业务错误码）经 `ErrorDecoder` 还原为 `BizException`，错误码透传；下游 5xx 转为统一的远程失败码，不把堆栈透给调用方。
- 禁止在 Feign 层抛未识别的原始异常；禁止把下游 5xx 当成功分支继续处理。

```java
@Configuration
public class FeignErrorDecoderConfig {

    @Bean
    public ErrorDecoder errorDecoder() {
        return (methodKey, response) -> {
            if (response.status() >= 400 && response.status() < 500) {
                return new BizException(ErrorCode.REMOTE_BAD_REQUEST, "下游返回业务错误: " + methodKey);
            }
            return new BizException(ErrorCode.REMOTE_SERVICE_ERROR, "下游服务异常: " + methodKey);
        };
    }
}
```

（示例骨架，具体错误码按 `{app}-common` 的 `ErrorCode` 枚举定义。）

## 六、Idempotency-Key 与请求头透传

- 网关收到的 `Idempotency-Key`、`Content-Digest`（SB-16）与 `Authorization` 经 Feign `RequestInterceptor` 透传到下游：

```java
@Component
public class FeignHeaderInterceptor implements RequestInterceptor {

    private static final List<String> PASS_HEADERS =
            List.of("Authorization", "Idempotency-Key", "Content-Digest");

    @Override
    public void apply(RequestTemplate template) {
        ServletRequestAttributes attrs =
                (ServletRequestAttributes) RequestContextHolder.getRequestAttributes();
        if (attrs == null) {
            return;   // 非 HTTP 上下文（定时任务/消息消费）不自动透传，写操作需显式使用业务幂等键
        }
        HttpServletRequest request = attrs.getRequest();
        for (String name : PASS_HEADERS) {
            String value = request.getHeader(name);
            if (value != null) {
                template.header(name, value);
            }
        }
    }
}
```

- 下游写接口按 SB-16 标注 `@Idempotent` 并校验幂等头；同一 key 同指纹重复到达返回首次结果。
- 消息消费或定时任务发起的写调用没有 HTTP 请求头，按业务幂等键去重，不要伪造幂等头。

## 七、服务间鉴权

- 服务间 Feign 调用必须透传 `Authorization`（见上一节拦截器）；内部路径 `/internal/**` 同样要求有效 token，不得匿名开放。
- 业务服务是资源服务器：自行验签 JWT（沿用 `backend-stack` BS-4 的 Security 6 + jjwt 0.13.0）；不信任任何客户端自报的用户标识头（`X-User-Id` 等），身份只取自验签结果。
- 网关是不可信头的第一道剥离点（见 `references/gateway-security.md`）。

## 八、异步事件契约

- 事件命名：小写点分 `{domain}.{entity}.{action}`，如 `order.created`、`order.cancelled`、`inventory.reserved`。
- 事件 DTO 放 `{app}-api`（`api.{domain}.event` 包），与同步 DTO 同样不得含 Entity。
- 只做**向后兼容演进**：加可选字段可以；改字段含义、删字段、改类型不行（需要时发新事件类型）。
- 可靠性完全按 `mq-reliability`（MQ-1 ~ MQ-6）与 `rabbitmq-reliability`：Outbox 与业务库同事务、至少一次投递 + 消费端幂等；服务的 Outbox 表建在自己的库里。
- 消费幂等键：优先业务操作级唯一键（如订单号 + 事件类型），无业务唯一键时用 `(consumer_group, message_id)` 去重记录。

## 九、分布式事务边界

- 默认不做跨服务强一致；跨服务写一致性走「本地事务 + Outbox + RabbitMQ + 消费幂等」（见 `references/split-boundary.md` 第六节）。
- Seata / Saga / TCC 属扩展位：没有设计文档与用户确认不得引入；引入前先写清事务边界、回滚语义、补偿方案。
- 判定顺序：本地事务能完成 → 不拆；不能 → 最终一致；必须跨服务强一致回滚且已立项 → 才评估 Seata。

## 十、禁止事项汇总

- 禁止服务间 `RestTemplate` 直连、写死 IP/端口、绕过 Nacos 服务名。
- 禁止不设超时的 Feign 调用；禁止写请求自动重试。
- 禁止 fallback 吞异常当成功；禁止把下游 5xx 当成功分支。
- 禁止跨服务共享 Entity、api 模块引实现、实现模块被别的服务依赖。
- 禁止把跨服务写包进本地事务；禁止没有设计文档就引 Seata。

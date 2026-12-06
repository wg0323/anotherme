# 四模块骨架：从零到可启动

本文给新建工程的目录、pom 要点与起步顺序。分层写法、接口+实现、DTO/VO、幂等、日志、异常、UTF-8 五处对齐仍按 `springboot-spec` 执行，这里只解决"模块怎么摆、依赖放哪、先做什么"。

## 一、目录布局

```text
{app}/
├── pom.xml                          # parent：packaging=pom，锁版本
├── {app}-common/
│   └── src/main/java/com/{company}/{app}/common/
│       ├── response/                # Result<T>、PageResult<T>
│       ├── exception/               # BizException、ErrorCode
│       ├── constant/                # 跨模块常量
│       ├── enums/
│       └── util/                    # BeanUtils、ObjectUtils（写法见 springboot-spec 的 bean-conversion.md）
├── {app}-framework/
│   └── src/main/java/com/{company}/{app}/framework/
│       ├── config/                  # MybatisPlusConfig、RedisConfig、JacksonConfig、Knife4jConfig
│       ├── security/                # SecurityConfig、JwtAuthenticationFilter、JwtTokenProvider、CurrentUserProvider
│       ├── cache/                   # CacheHelper（TTL 抖动与负缓存，按 cache-spec）
│       └── handler/                 # 全局异常处理（按 SB-5）
├── {app}-server/
│   ├── src/main/java/com/{company}/{app}/
│   │   ├── {App}Application.java    # 启动类，根包
│   │   └── {module}/                # 业务模块，SB-18 结构
│   │       ├── controller/
│   │       ├── service/
│   │       ├── service/impl/
│   │       ├── mapper/
│   │       ├── entity/
│   │       ├── dto/
│   │       └── vo/
│   └── src/main/resources/
│       ├── application.yml
│       ├── application-dev.yml
│       ├── logback-spring.xml       # 按 SB-9
│       └── mapper/                  # XML 映射（使用原生 MyBatis 语句时）
└── db/                              # 建表与初始化 SQL，人工执行（SB-15）
```

放置规则：

- 启动类包名 `com.{company}.{app}` 覆盖 `...common.*` 与 `...framework.*`，两个共享模块的 Bean 才能被扫描到；framework 与 common 不放 `@SpringBootApplication`。
- SB-18 的「先模块后分层」在 server 内执行；SB-18 要求"留在根包"的 config、constant、enums、exception、utils，在本骨架中由 common 与 framework 两个 Maven 模块承载，Java 包名仍在 `com.{company}.{app}` 之下，不构成例外。
- 业务模块只放业务；跨模块配置一律进 framework，公共类型一律进 common。

## 二、各模块 pom 要点

| 模块 | 关键依赖 | 版本来源 |
| --- | --- | --- |
| `{app}-parent` | `spring-boot-starter-parent` 3.5.16；`dependencyManagement` 锁 MyBatis-Plus/Knife4j/Redisson/jjwt/MapStruct/Hutool | 根 pom |
| `{app}-common` | lombok（optional）、hutool-core | BOM + 根 pom 锁定 |
| `{app}-framework` | common、web、security、validation、data-redis、amqp、MyBatis-Plus、Redisson、Knife4j、jjwt 三件、lombok | BOM + 根 pom 锁定 |
| `{app}-server` | common、framework、mysql-connector-j（runtime）、lombok、mapstruct、spring-boot-starter-test（test） | BOM + 根 pom 锁定 |

- parent 的 `<properties>` 至少包含：`java.version` 17、`maven.compiler.release` 17、`maven.test.skip` true（SB-11），以及 MyBatis-Plus/Knife4j/Redisson/jjwt/MapStruct/Hutool/lombok-mapstruct-binding 的版本号（写法见 `references/versions.md` 第三节）。
- `jjwt-impl`、`jjwt-jackson` 用 `runtime` 作用域，`jjwt-api` 用默认作用域。
- mysql 驱动只进 server 模块的 runtime，不进 framework。
- 需要 `-parameters` 编译参数（Knife4j 取参数名，见 SB-10），在 parent 的 `maven-compiler-plugin` 配置里统一开启；同一插件同时配置 MapStruct 注解处理器三件套（lombok → lombok-mapstruct-binding → mapstruct-processor，写法见 `springboot-spec` 的 `references/bean-conversion.md`）。

## 三、配置基线（application.yml）

```yaml
server:
  port: 8080
  servlet:
    encoding:
      charset: UTF-8
      enabled: true
      force: true

spring:
  application:
    name: {app}
  datasource:
    url: jdbc:mysql://localhost:3306/{db}?useUnicode=true&characterEncoding=utf8&serverTimezone=Asia/Shanghai
    username: {user}
    password: {password}
    driver-class-name: com.mysql.cj.jdbc.Driver
  data:
    redis:                 # Boot 3.x 键名；Boot 2.x 的 spring.redis.* 在此不适用
      host: localhost
      port: 6379
  rabbitmq:
    host: localhost
    port: 5672

mybatis-plus:
  global-config:
    db-config:
      id-type: ASSIGN_ID   # SB-14

knife4j:
  enable: true
  production: false        # 上生产改 true，关闭文档裸奔
```

- Jackson 的 `Long` → 字符串序列化在 framework 的 `JacksonConfig` 注册（SB-14，`Long.class` 与 `Long.TYPE` 都要注册）。
- framework 的 `cache/` 产出 `CacheHelper`（TTL 抖动、负缓存、写后失效，按 `cache-spec`），所有业务缓存经它读写。
- `logback-spring.xml` 按 SB-9 产出，日志落 `logs/`。
- 数据库脚本放 `db/`，人工执行（SB-15），不引入 Flyway/Liquibase。

## 四、起步顺序（每步带验证点）

1. 建四个模块目录与 pom，parent 聚合 common/framework/server → 验证：`mvn -q compile` 通过。
2. common 建 `Result<T>`、`PageResult<T>`、`BizException`、`ErrorCode`、`BeanUtils`、`ObjectUtils` → 验证：编译通过，无 Spring Web 依赖混入。
3. framework 接 Security/JWT（按 `references/security-jwt.md`）、MyBatis-Plus、Redis、Jackson → 验证：启动类能启动，无 Bean 冲突。
4. 写 `application.yml` 与 `logback-spring.xml` → 验证：`/doc.html` 可打开、`logs/` 有日志文件、控制台中文不乱码（SB-13）。
5. 建第一个业务模块（SB-18 结构：controller/service/service.impl/mapper/entity/dto/vo）→ 验证：接口出现在 `/doc.html`，详情接口返回的 `Long` id 是字符串（SB-14）。
6. 交付 README（骨架按 `doc-writing` 的 `references/readme-template.md`，栈差异说明按 SB-12）→ 验证：照 README 从零启动一遍成功。

## 五、交付前验证清单

- `mvn -q compile` 零错误；启动无 Bean 冲突与循环依赖。
- `/doc.html` 打开且 `@Tag`/`@Operation`/`@Schema` 正常渲染（SB-10）。
- Redis 配置以 `spring.data.redis.*` 生效，客户端只有 Lettuce + Redisson，无 Jedis（BS-5）。
- 业务模块路径符合 SB-18，配置类全部位于 framework（BS-3）。
- `converter` 包只放 MapStruct `@Mapper` 接口，简单转换在调用处 `BeanUtils.toBean` 一行完成（SB-2）。
- 写接口带 `@Idempotent`，Redis 中能看到幂等键（SB-16）。
- README 中的启动命令逐条可执行，环境要求写的是本栈实际版本（JDK 17 / Boot 3.5.16 / MySQL 8.x / Redis 8.x / RabbitMQ 4.3+）。

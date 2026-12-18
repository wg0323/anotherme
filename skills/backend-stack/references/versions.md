# 版本基线、兼容矩阵与扩展位

核实时间 2026-12-05。数据来源：Spring 官方发布 API（`api.spring.io/projects/spring-boot/generations` 与 `/releases`）、Boot 3.5.16 依赖坐标页（`docs.spring.io/spring-boot/3.5.16/appendix/dependency-versions/coordinates.html`）、Maven 中央仓库 `maven-metadata.xml`。半年后按第六节重查一次，结论是否仍成立以重查结果为准。

## 一、为什么是 Spring Boot 3.5.16

"JDK 17 只能配 3.x"不成立：Boot 4.2 官方系统要求仍是 Java 17+。真正的约束是支持周期与仓库规范覆盖。2026-12 官方支持周期如下：

| 版本线 | 最新 OSS 补丁 | OSS 支持截止 | 结论 |
| --- | --- | --- | --- |
| 3.5.x | 3.5.16 | 2026-06-30（已结束；商业支持到 2032-06-30） | 本栈默认 |
| 4.0.x | 4.0.10 | 2026-12-31 | 不选 |
| 4.1.x | 4.1.3 | 2027-07-31 | 将来迁移候选 |
| 4.2.x | 4.2.0 | 2027-12-31 | 新线，发布不足一个月，不选 |

已裁决记录：明知 3.5.16 的 OSS 补丁已停仍选它，理由有三——`springboot-spec`、`rabbitmq-reliability`、幂等与 Knife4j 方案全部按 3.x 写；中文资料与第三方兼容信息 3.5 最齐；个人项目以内网与自用为主。代价与迁移触发条件见第四、五节。

## 二、版本基线（Boot 3.5.16 实际解析）

| 依赖 | 坐标 | 版本 | 版本来源 | 用途 |
| --- | --- | --- | --- | --- |
| Spring Boot | `org.springframework.boot:spring-boot-starter-parent` | 3.5.16 | parent pom（`{app}-parent/pom.xml`） | 全家桶 BOM |
| Spring Security | `org.springframework.security:*` | 6.5.11 | BOM | 认证授权 |
| Spring AMQP | `org.springframework.amqp:spring-rabbit` | 3.2.12 | BOM | RabbitMQ |
| Spring Data Redis | `org.springframework.data:spring-data-redis` | 3.5.13 | BOM | 缓存访问 |
| Lettuce | `io.lettuce:lettuce-core` | 6.6.0.RELEASE | BOM | Redis 客户端 |
| MySQL 驱动 | `com.mysql:mysql-connector-j` | 9.7.0 | BOM | JDBC |
| Lombok | `org.projectlombok:lombok` | 1.18.46 | BOM | 编译期 |
| MapStruct | `org.mapstruct:mapstruct` / `org.mapstruct:mapstruct-processor` | 1.6.3 | 显式锁 | 对象转换（编译期生成） |
| Hutool | `cn.hutool:hutool-core` | 5.8.48 | 显式锁 | `BeanUtils.toBean` 底层，只引 core 不引 all |
| lombok-mapstruct-binding | `org.projectlombok:lombok-mapstruct-binding` | 0.2.0 | 显式锁 | Lombok 与 MapStruct 注解处理器协同（仅编译期） |
| MyBatis-Plus | `com.baomidou:mybatis-plus-spring-boot3-starter` | 3.5.19 | 显式锁 | DAO |
| Knife4j | `com.baizhukui:knife4j-openapi3-jakarta-spring-boot-starter` | 5.9.2 | 显式锁 | API 文档 |
| Redisson | `org.redisson:redisson-spring-boot-starter` | 3.52.0 | 显式锁 | 锁/幂等 |
| jjwt | `io.jsonwebtoken:jjwt-api` / `jjwt-impl` / `jjwt-jackson` | 0.13.0 | 显式锁 | JWT |
| Caffeine（扩展位） | `com.github.ben-manes.caffeine:caffeine` | 3.2.4 | BOM | 本地缓存 |
| ES 客户端（扩展位） | `co.elastic.clients:elasticsearch-java` | 8.18.8 | BOM | 全文检索 |

## 三、版本管理三层

1. Boot BOM 已托管的依赖一律不写 `<version>`：Security、AMQP、Data Redis、Lettuce、mysql-connector-j、Lombok、Jackson、Caffeine、JUnit。
2. BOM 之外的版本一律在 parent pom 的 `<properties>` + `dependencyManagement` 统一锁死：MyBatis-Plus、Knife4j（`com.baizhukui`）、Redisson、jjwt、MapStruct（API 与 processor 共用版本）、Hutool（`hutool-core`）；`lombok-mapstruct-binding` 只在注解处理器路径中锁版本，不参与 `dependencyManagement`。
3. 子模块只声明 `groupId`/`artifactId`，不出现 `<version>`；发现子模块写版本即为版本漂移，改回父 pom。

parent pom 骨架片段（`{app}-parent/pom.xml`）：

```xml
<properties>
  <java.version>17</java.version>
  <maven.compiler.release>17</maven.compiler.release>
  <maven.test.skip>true</maven.test.skip>
  <mybatis-plus.version>3.5.19</mybatis-plus.version>
  <knife4j.version>5.9.2</knife4j.version>
  <redisson.version>3.52.0</redisson.version>
  <jjwt.version>0.13.0</jjwt.version>
  <mapstruct.version>1.6.3</mapstruct.version>
  <hutool.version>5.8.48</hutool.version>
  <lombok-mapstruct-binding.version>0.2.0</lombok-mapstruct-binding.version>
</properties>

<dependencyManagement>
  <dependencies>
    <dependency>
      <groupId>com.baomidou</groupId>
      <artifactId>mybatis-plus-spring-boot3-starter</artifactId>
      <version>${mybatis-plus.version}</version>
    </dependency>
    <dependency>
      <groupId>com.baizhukui</groupId>
      <artifactId>knife4j-openapi3-jakarta-spring-boot-starter</artifactId>
      <version>${knife4j.version}</version>
    </dependency>
    <dependency>
      <groupId>org.redisson</groupId>
      <artifactId>redisson-spring-boot-starter</artifactId>
      <version>${redisson.version}</version>
    </dependency>
    <dependency>
      <groupId>io.jsonwebtoken</groupId>
      <artifactId>jjwt-api</artifactId>
      <version>${jjwt.version}</version>
    </dependency>
    <dependency>
      <groupId>io.jsonwebtoken</groupId>
      <artifactId>jjwt-impl</artifactId>
      <version>${jjwt.version}</version>
      <scope>runtime</scope>
    </dependency>
    <dependency>
      <groupId>io.jsonwebtoken</groupId>
      <artifactId>jjwt-jackson</artifactId>
      <version>${jjwt.version}</version>
      <scope>runtime</scope>
    </dependency>
    <dependency>
      <groupId>org.mapstruct</groupId>
      <artifactId>mapstruct</artifactId>
      <version>${mapstruct.version}</version>
    </dependency>
    <dependency>
      <groupId>cn.hutool</groupId>
      <artifactId>hutool-core</artifactId>
      <version>${hutool.version}</version>
    </dependency>
  </dependencies>
</dependencyManagement>
```

MapStruct 的 `annotationProcessorPaths` 三件套（lombok → lombok-mapstruct-binding → mapstruct-processor）写法见 `springboot-spec` 的 `references/bean-conversion.md`，本文件只锁版本。

`maven.test.skip` 属 `springboot-spec` 的 SB-11（构建默认跳过测试），本文件只给出位置，不重复其理由。

查某依赖实际解析到的版本，不靠印象：

```bash
mvn dependency:tree -Dincludes=org.springframework.security
```

## 四、扩展位（预留，不默认引入）

| 组件 | 触发条件 | 届时选型 | 接入前提 |
| --- | --- | --- | --- |
| Elasticsearch | 出现全文检索、复杂检索需求，明确以 ES 替代 MySQL 的 LIKE 与全文索引 | `elasticsearch-java` / Spring Data Elasticsearch（Boot 3.5 BOM 托管 8.18.x） | 独立任务接入；先定索引结构与 MySQL 数据同步方案；MySQL 仍为主库 |
| Caffeine | 出现热点数据本地缓存需求 | `spring-boot-starter-cache` + Caffeine（BOM 3.2.4） | 单机缓存与 Redis 的失效同步方案一并设计；不使用 Ehcache |
| Kafka / RocketMQ | RabbitMQ 明确不适配（高吞吐日志流、分区顺序要求等），且已立项 | 按到时最新稳定版评估 | 先在仓库补齐对应可靠性规范，再接入；禁止两套 MQ 并行 |
| Spring Cloud / 微服务 | 单体多模块无法承载团队与部署边界，且已立项 | `microservice-stack` 技能（Spring Cloud Alibaba 2025.0.0.0 线） | 不因"看起来先进"拆分 |
| Boot 4 迁移 | `springboot-spec` 完成 Boot 4 档扩写，或项目上公网且要求持续 OSS 安全补丁 | 届时以 4.1.x 起的最新支持线为准，重核全部坐标 | 整体迁移：坐标、配置键、API 同步换档，禁止 3.5 与 4.x 混档 |

## 五、已知风险

- **3.5.16 的 OSS 支持已于 2026-06-30 结束**：此后 CVE 修复只进商业支持版（至 2032-06-30）。内网与自用项目可接受；公网项目按扩展位的 Boot 4 迁移条件处理。任何场景都不得声称本栈"仍在 OSS 支持期"。
- Knife4j 用的是社区 fork（`com.baizhukui`），非原版 `com.github.xiaoymin` 4.5.0（原版在 Boot 3.4/3.5 失效）。升级前核对 fork 的兼容矩阵，不跨大版本盲升。
- Redisson starter 3.x 与 4.x 分别绑定 Spring Data Redis 3.x 与 4.x：Boot 3.5 必须用 3.52.0，换 4.x 会拉入 4.x 的 spring-data-redis 造成不匹配。
- jjwt 0.13.0 是支持 Java 7 的最后分支，0.12 起的 API 与 0.13 相同；升到 0.14+ 前重核 API。
- Redis 服务端：新建环境默认 8.x（2026-12 最新 8.12，稳基线 8.6/8.8，8.x 每季度一个功能小版本）；6.2 已过社区维护（2025-02 起），既有环境照常使用。客户端 Lettuce 6.6 与 Redisson 3.52 兼容 Redis 3.0 至最新，换服务端版本不需要改代码。
- RabbitMQ 服务端：4.2 及以下已 EOL（4.2 止于 2026-07），新部署用 4.3/4.4；Spring AMQP 3.2 兼容 3.12 与 4.x。
- MySQL：新部署用 8.4 LTS，存量 8.0 照常；驱动坐标是 `com.mysql:mysql-connector-j`（Boot 2 时代的 `mysql:mysql-connector-java` 是错坐标）。
- MyBatis-Plus 3.5.19 起对 3.5.x 内已弃用 API 做了移除（如 `deleteBatchIds`），从旧版升级时按官方 Release Notes 逐项替换。
- MapStruct 1.7 仍是 Beta（Maven Central 当前为 1.7.0.Beta2），锁 1.6.3，不升 Beta 线；Hutool 只引 `hutool-core`，不引 `hutool-all`，5.8.48 为 5.8 维护线最新，升级前核对变更日志。

## 六、核实方式（半年重查）

1. 支持周期与最新补丁：访问 `https://api.spring.io/projects/spring-boot/generations` 与 `https://api.spring.io/projects/spring-boot/releases`。
2. BOM 托管版本：打开 `https://docs.spring.io/spring-boot/3.5.16/appendix/dependency-versions/coordinates.html`，搜索坐标名。
3. BOM 外依赖（MyBatis-Plus、Knife4j fork、Redisson、jjwt、MapStruct、Hutool）：查 `https://repo1.maven.org/maven2/<groupId路径>/<artifactId>/maven-metadata.xml` 的 `<release>` 字段。
4. 工程实际解析：`mvn dependency:tree -Dincludes=<groupId>`，以输出为准，不以 pom 声明为准。

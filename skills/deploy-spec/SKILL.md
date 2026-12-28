---
name: deploy-spec
description: |
  Docker 容器编排与资源限制规范：demo 单容器 / 正式 docker compose 的分层、Compose 项目与容器命名、
  容器内存与 CPU 上限及开发/测试/生产分档、Java 容器内存与 JVM 堆比例对齐。
  当用户编写或修改 docker-compose.yml、给容器设置内存或 CPU 限制、命名 Compose 项目或容器、
  决定 demo 或正式项目用单容器还是 compose 编排、为开发机与测试/生产配置不同资源档位时使用本技能。
  不适用于 K8s 集群编排与 CI/CD 流水线。
---

# 容器编排与资源限制规范（Docker）

一台机器上共存多个项目、Android 模拟器与 IDE 时，容器必须有明确上限与统一命名空间。
核心结论：demo 可用单容器、正式必须 compose 编排；所有容器（含 demo）都设上限；开发档默认值写死在 compose，
测试/生产按机器内存分档在部署机 `.env` 放宽（禁止不设限）；Compose 项目名 `{app}`，共享中间件 `infra-{name}`。
官方依据、三档预算表、可复制 compose 基线与验证命令见 `references/tiers-and-baseline.md`。

## 一、铁律

**DS-1**〔通用〕编排分层：demo / 一次性验证项目允许单容器 `docker run`；正式项目（≥2 个容器，或单个容器带数据持久化）一律 `docker compose` 编排。单容器同样遵守 DS-2 命名与 DS-3 资源限制，不得因 demo 豁免。

**DS-2**〔通用〕Compose 命名：compose 文件顶层显式声明 `name: {app}`（`{app}` 为项目名全小写 kebab-case，与仓库/模块前缀一致），禁止依赖目录名推导；共享中间件或不属于单一项目的栈命名 `infra-{name}`（如 `infra-rocketmq`）；服务名用短逻辑名（mysql/redis/rabbitmq/app）不加前缀；默认不写 `container_name`（Compose 自动生成 `{project}-{service}-1`），必须固定时用 `{app}-{service}`（写了就不能 scale）；命名卷不写死 `name`；仅同一主机共存多套同名栈时才用 `{app}-{env}`（`COMPOSE_PROJECT_NAME` 或 `-p` 覆盖）。

**DS-3**〔通用〕每个 compose 服务必须写 `deploy.resources.limits`（memory + cpus），禁止无限制运行；限制值用环境变量占位并带开发档默认值 `memory: ${MYSQL_MEM_LIMIT:-768m}`，测试/生产在部署机 `deploy/.env` 覆盖放宽，compose 文件不按环境分叉；禁止与旧字段 `mem_limit` 混写；要禁 swap 用服务级 `memswap_limit` 与 memory 设同值。

**DS-4**〔通用〕内存分档：开发机 32G 档——全部容器合计 ≤ 8G、单个后端单体栈 ≤ 2.5G（给 IDE、Android 模拟器与系统留余量）；测试与生产——整套栈 limits 合计 ≤ 机器内存 60%，生产单容器 limit 按监控实测峰值 ×1.5~2 校准；任何环境不得省略 limit。

**DS-5**〔通用〕容器内 Java 进程必须设置 `JAVA_TOOL_OPTIONS` 基线：`-XX:MaxRAMPercentage=75 -XX:InitialRAMPercentage=75 -XX:+HeapDumpOnOutOfMemoryError -XX:HeapDumpPath=/logs/heapdump.hprof`（堆上限取容器内存 75%，初始堆同最大堆，OOM 自动堆转储且 `/logs` 挂持久卷）——JDK 17 容器感知默认开启，但 MaxRAMPercentage 默认仅 25%（limit 512m 时堆仅约 128m）、InitialRAMPercentage 默认仅 1.5625%；GC 用 JDK 17 默认 G1，禁止手调 `-Xmn`/`-XX:NewRatio` 等；中间件镜像自带的默认堆参数（如 Nacos `JVM_XMS/JVM_XMX` 默认 1g）同样按容器 limit 调低；JVM 最大堆不得达到或超过容器 memory limit。

**DS-6**〔通用〕生效验证：`docker stats --no-stream` 的 MEM USAGE / LIMIT 列必须等于设定值（显示宿主机总内存 = 未生效，检查 CLI 是否为 docker compose v2）；必要时 `docker inspect --format '{{.HostConfig.Memory}}' <容器>` 核对；容器 OOM 退出码 137 时先查泄漏或按档位调大 limit，不得删除 limit 了事。

## 二、速查表

| 维度 | 规则 |
| ---- | ---- |
| demo / 正式分层 | 单容器 `docker run` / `docker compose`；资源与命名规则同样适用 |
| Compose 项目名 | 顶层 `name: {app}`；共享中间件 `infra-{name}`；同机多套 `{app}-{env}` |
| 容器名 | 默认不写 `container_name`（自动 `{project}-{service}-1`） |
| 资源限制字段 | `deploy.resources.limits.memory` / `cpus`（docker compose v2 单机生效） |
| 分环境 | `${VAR:-开发档默认}` + 部署机 `deploy/.env` 覆盖 |
| 预算 | 32G 开发机容器合计 ≤ 8G；测试/生产 ≤ 机器内存 60% |
| JVM 对齐 | `JAVA_TOOL_OPTIONS`：`-XX:MaxRAMPercentage=75 -XX:InitialRAMPercentage=75 -XX:+HeapDumpOnOutOfMemoryError -XX:HeapDumpPath=/logs/...`；GC 用默认 G1 不手调 |
| 验证 | `docker stats` 的 LIMIT 列；`docker inspect` HostConfig.Memory |

## 三、按场景读取

| 场景 | 参考文件 |
| ---- | ---- |
| 官方依据、三档预算表、compose 与 JVM 基线、demo 单容器命令、禁 swap、验证与避坑 | `references/tiers-and-baseline.md` |

## 四、与其他技能的分工

| 维度 | 以谁为准 |
| ---- | ---- |
| 容器编排方式、Compose 命名、资源限制与分档、JVM 容器内存对齐 | 本技能 |
| `deploy/` 目录位置、工程骨架、中间件选型与版本 | `backend-stack` / `microservice-stack` |
| 中间件业务写法（缓存 / 消息） | `cache-spec` / `mq-reliability` |
| Java 编码 | `java-spec` |
| 测试执行与收尾清理 | `test-execution` |
| 交付验收与证据 | `code-gate` |

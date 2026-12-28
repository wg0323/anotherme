# 资源分档、Compose 基线与依据

本文是 `deploy-spec` 的细则：官方依据、三档预算、可复制基线、验证命令与避坑。

## 一、官方依据（已核实）

| 结论 | 出处 |
| --- | --- |
| `deploy.resources.limits.memory` / `cpus` 是 Compose Deploy Specification 的资源上限字段（limits = 平台必须阻止容器分配超过该值的资源）；docker compose v2 单机 `docker compose up` 即把 `Deploy.Resources.Limits` 映射为容器内存与 CPU 上限（官方源码 `pkg/compose/create.go` 的 setLimits）；旧版 docker-compose v1 忽略 deploy 字段 | `docs.docker.com/reference/compose-file/deploy/`、`github.com/docker/compose` |
| Compose 项目名优先级：`-p` > `COMPOSE_PROJECT_NAME` > 顶层 `name:` > compose 文件所在目录名；只允许小写字母、数字、连字符、下划线且以小写字母或数字开头；顶层 `name:` 定义后同时暴露为 `COMPOSE_PROJECT_NAME` 供插值 | `docs.docker.com/compose/project-name/`、`docs.docker.com/reference/compose-file/version-and-name/` |
| 服务写了 `container_name` 后，Compose 不能再对该服务扩容（scale 超过 1 个容器会报错） | `docs.docker.com/reference/compose-file/services/` |
| 不指定 `container_name` 时容器名默认 `{project}-{service}-{index}`；命名卷默认 `{project}_{volume}` | Compose 默认行为 |
| `.env` 默认放在项目目录（与 compose 文件同级）；放在其他位置用 `--env-file` 指定 | `docs.docker.com/compose/how-tos/environment-variables/variable-interpolation/` |
| JDK 17 容器感知 `-XX:+UseContainerSupport` 默认开启；`-XX:MaxRAMPercentage` 默认 25%（"The default value is 25 percent"）——容器 limit 512m 时默认堆只有约 128m；`-XX:InitialRAMPercentage` 默认 1.5625%，Oracle 文档：服务端部署常把初始堆与最大堆设成同值 | `docs.oracle.com/en/java/javase/17/docs/specs/man/java.html` |
| JDK 9 起 G1 为默认 GC（JEP 248）；G1 默认目标最大停顿 200ms（`-XX:MaxGCPauseMillis` 软目标） | `openjdk.org/jeps/248`、`docs.oracle.com/en/java/javase/17/docs/specs/man/java.html` |
| Nacos 镜像环境变量 `JVM_XMS` / `JVM_XMX` 默认 1g；限内存的容器要同步调低，否则默认堆就超出容器上限 | `nacos.io/docs/latest/manual/admin/system-configurations/` |
| 服务级 `memswap_limit` 与 memory 同值 = 禁用 swap；不写时默认允许与 memory 等量的 swap | Compose Specification services |

## 二、三档预算

| 档位 | 预算约束 | 后端单体栈（mysql / redis / rabbitmq / app） | 微服务中间件栈（nacos / mysql / redis / rabbitmq / zipkin） |
| --- | --- | --- | --- |
| 开发机 32G（compose 默认档） | 全部容器合计 ≤ 8G（给 IDE、Android 模拟器与系统留余量）；单个后端栈 ≤ 2.5G | 768m / 256m / 512m / 768m | 1g / 768m / 256m / 512m / 384m ≈ 2.9G |
| 测试机 | 整套栈 limits 合计 ≤ 机器内存 60% | 8G 机示例：2g / 512m / 1g / 1g | 8G 机示例：1.5g / 2g / 512m / 1g / 512m，业务服务另加 |
| 生产 | 整套栈 ≤ 机器内存 60%；单容器按监控实测峰值 ×1.5~2 校准；禁止不设限 | 按监控数据校准 | 按监控数据校准 |

- 为什么不能不设 limit：内存泄漏或失控的单容器会吃光宿主机内存，内核 OOM killer 无差别挑进程（可能杀掉数据库甚至 SSH），单服务故障放大为整机雪崩。
- 为什么默认值写在 compose、环境差异放 `.env`：一套 compose 文件走到所有环境，开发机开箱即用，测试/生产只改部署机 `deploy/.env`（如 `MYSQL_MEM_LIMIT=2g`），不维护多份 compose。
- 数字是起点：以 `docker stats` 实测为准调整，调整后同步 README 与 `.env.example`。

## 三、Compose 基线（后端单体栈）

`deploy/docker-compose.yml`：

```yaml
name: {app}

services:
  mysql:
    image: mysql:8.4
    environment:
      MYSQL_ROOT_PASSWORD: ${MYSQL_ROOT_PASSWORD:?set in deploy/.env}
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

  app:
    build: ../{app}-parent/{app}-server
    environment:
      JAVA_TOOL_OPTIONS: -XX:MaxRAMPercentage=75 -XX:InitialRAMPercentage=75 -XX:+HeapDumpOnOutOfMemoryError -XX:HeapDumpPath=/logs/heapdump.hprof
    volumes:
      - ../logs:/logs        # 堆快照落仓库根 logs/，容器重建不丢
    ports:
      - "8080:8080"
    depends_on:
      - mysql
      - redis
      - rabbitmq
    restart: unless-stopped
    deploy:
      resources:
        limits:
          memory: ${APP_MEM_LIMIT:-768m}
          cpus: "${APP_CPU_LIMIT:-1.0}"

volumes:
  mysql-data:
```

`deploy/.env.example`（键名模板，部署机复制成 `.env` 后填值；限制键只在需要放宽的环境覆盖）：

```dotenv
MYSQL_ROOT_PASSWORD=
# 测试/生产按档位覆盖（开发档默认值已写在 compose）
# MYSQL_MEM_LIMIT=2g
# MYSQL_CPU_LIMIT=2.0
```

- `.env` 放 `deploy/`、与 compose 文件同级（项目目录）；在其他目录执行命令时显式加 `--env-file deploy/.env`，或先 `cd deploy` 再执行 `docker compose up -d`。
- 容器 JVM 基线（DS-5）：`-XX:MaxRAMPercentage=75` 把堆上限设为容器 limit 的 75%，余 25% 留给非堆（Metaspace、线程栈、Code Cache、直接内存）；`-XX:InitialRAMPercentage=75` 初始堆与最大堆同值（默认仅 1.5625%，运行期会反复扩堆）；`-XX:+HeapDumpOnOutOfMemoryError` + `HeapDumpPath` 在 OOM 时自动留堆快照。统一走镜像 `ENV JAVA_TOOL_OPTIONS="..."` 或 compose `environment`，禁止写死 `-Xmx`（换机器/改 limit 后就不匹配）。
- GC 用 JDK 17 默认 G1（JDK 9 起默认），不手调 `-Xmn` / `-XX:NewRatio` 等：参数只决定内存预算，治不了代码内存泄漏与短命对象分配过多；是否「频繁 GC」看数据判断（`jstat -gcutil` 的 OU / FGC / GCT、GC 日志），不看感觉。

## 四、Demo 单容器

```bash
docker run -d --name {app}-demo \
  --memory 512m --memory-swap 512m --cpus 1 \
  -e JAVA_TOOL_OPTIONS="-XX:MaxRAMPercentage=75 -XX:InitialRAMPercentage=75 -XX:+HeapDumpOnOutOfMemoryError -XX:HeapDumpPath=/logs/heapdump.hprof" \
  -v ./logs:/logs \
  -p 8080:8080 {app}-server:latest
```

- 单容器同样限内存、同样 `{app}` 前缀命名（DS-1 / DS-2 / DS-3）；`--memory-swap` 与 `--memory` 同值即禁 swap（不写时默认允许等量 swap）。
- demo 变成多容器、或需要持久化数据时，升级为 compose 编排。

## 五、验证与排障

```bash
docker stats --no-stream                  # MEM USAGE / LIMIT 列应为设定值
docker inspect --format '{{.HostConfig.Memory}} {{.HostConfig.NanoCpus}}' <容器>
docker inspect --format '{{.State.OOMKilled}}' <容器>   # OOM 被杀时为 true，退出码 137
docker exec <容器> jcmd 1 VM.flags        # 实际生效的 JVM 参数（Java 非 1 号进程时先 jps -l 查 PID）
```

- LIMIT 列显示宿主机总内存 = 限制没生效：先确认 CLI 是 docker compose v2（`docker compose version`），不是旧版 docker-compose v1。
- JVM 参数生效核对：768m limit 的堆上限应约 576m（75%）；`jcmd <pid> VM.flags` 或 `java -XX:+PrintFlagsFinal -version | grep MaxHeapSize`。
- 容器 OOM：先查泄漏或按档位调大 limit；禁止删掉 limit 了事。

## 六、避坑

| 坑 | 后果 | 正确做法 |
| --- | --- | --- |
| 用旧版 docker-compose v1 | `deploy.resources.limits` 被静默忽略 | 统一 `docker compose`（v2）；用 `docker stats` 的 LIMIT 列验证 |
| 同时写 `mem_limit` 与 `deploy.resources.limits` | 规范要求两者一致、不一致时优先级不明 | 只写 `deploy.resources.limits`；禁 swap 用服务级 `memswap_limit` |
| 限了容器内存不设 `MaxRAMPercentage` | JVM 默认堆仅容器内存的 25%，Spring Boot 起不来或频繁 Full GC | `JAVA_TOOL_OPTIONS` 设 `-XX:MaxRAMPercentage=75 -XX:InitialRAMPercentage=75`，加 `-XX:+HeapDumpOnOutOfMemoryError` 留现场 |
| 限了 Nacos 内存不调 `JVM_XMS/JVM_XMX` | 默认堆 1g，加非堆超出容器 limit 被 OOM 杀 | 按 limit 调低（如 Xms 256m / Xmx 512m 配 limit 1g） |
| compose 文件放 `deploy/` 不写 `name:` | 项目名变成 `deploy`，与其他项目撞命名空间 | 顶层显式 `name: {app}` |
| 写死 `container_name` | 不能 scale；同机多环境同名冲突 | 默认不写；必须固定时 `{app}-{service}` |

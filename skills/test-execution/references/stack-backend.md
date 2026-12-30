# 后端执行手册（Spring Boot / Maven）

## 一、必知前提

`springboot-spec` 要求新建工程在 `pom.xml` 里默认 `maven.test.skip=true`（同时跳过测试的编译与执行）。因此：

- 直接跑 `mvn test` 会得到 `Tests run: 0`，退出码可能仍为 0，属于"没测过"，不是通过。
- 要真的执行测试，命令必须显式覆盖：`mvn test -Dmaven.test.skip=false`。
- `skipTests=true` 只跳过执行、仍编译测试代码，与 `maven.test.skip` 语义不同，不要混用。

## 二、类型与命令

| 类型 | 命令 | 产物与判据 |
| ---- | ---- | -------- |
| 静态检查 | `mvn -q compile`；项目配了 Enforcer 或 ArchUnit 时随测试一起跑 | 编译通过；架构断言类无失败 |
| 单元测试（单类或单方法） | `mvn test -Dmaven.test.skip=false -Dtest=UserServiceImplTest` | surefire 报告；`Tests run` > 0 且 Failures = 0、Errors = 0 |
| 单元测试（模块或全量） | `mvn test -Dmaven.test.skip=false` | 同上；核对 `target/surefire-reports/` 时间戳为本轮 |
| 集成测试 | 带 `@SpringBootTest` 或 Testcontainers 的测试类 | 上下文或容器启动日志 + 测试报告 |
| 契约比对（API） | 启动后导出 `curl -s http://localhost:8080/v3/api-docs -o docs/api/openapi.json`，再 `git diff` | diff 可解释，无未声明的破坏性变更 |
| 契约比对（DB） | `git diff db/` 只允许新增脚本；在影子库从零执行 `db/` 全部脚本 | 历史脚本未被改动；新库能从零建起 |
| 契约比对（MQ） | 人工核对消息体字段增删与消费端兼容性 | 交付证据写清字段变化与是否需要双写过渡 |
| 冒烟 | 项目脚本或 HTTP 文件逐条跑核心旅程 | 每条判据成立，产物时间戳为本轮 |

切片测试（`@WebMvcTest`、`@DataJpaTest`）优先于全上下文 `@SpringBootTest`：全上下文启动慢、失败定位难。

## 三、耗时基线与超时

| 场景 | 典型耗时 | 超时上限建议 |
| ---- | -------- | ------------ |
| 单类单测（热） | 秒级到十几秒 | 60 秒 |
| 模块单测（热） | 十几秒到分钟级 | 5 分钟 |
| 全量单测加编译（热） | 分钟级 | 15 分钟 |
| 集成测试（Spring 上下文或容器） | 十几秒到分钟级 | 10 分钟 |
| 首次运行（含依赖下载） | 可达十分钟级 | 单独高估，不复用热启动基线 |

超时取预估的 2 倍以上；终止后确认"仅耗时低估、无真实故障"才可调高重跑一次，并说明依据。

## 四、常见卡住

| 现象 | 常见原因 | 先检查 |
| ---- | -------- | ------ |
| 秒退且 `Tests run: 0` | `maven.test.skip` 未覆盖，或 `-Dtest` 拼错 | 命令是否带 `-Dmaven.test.skip=false`；测试类名是否存在 |
| 长时间无输出、CPU 低 | 依赖服务（DB、Redis、MQ）未启动，连接重试 | 依赖端口是否监听 |
| 长时间无输出、CPU 高 | 死循环或死锁 | 线程 dump |
| 构建成功但无测试统计 | 用例被 `@Disabled` 或全部 skip | surefire 报告里的 skipped 计数 |
| 与上次行为不一致 | 残留进程占用端口，或未重新编译 | 端口占用、class 时间戳 |

管道会吞退出码：`mvn ... | tail` 的退出码取 `tail`，判断成败要分开执行或看 `PIPESTATUS`。

## 五、清理

- 本次启动的应用服务按 PID 终止，终止前核对命令行确为本次启动；禁止 `taskkill /IM java.exe /F`。
- 既有或共享的 MySQL、Redis、RabbitMQ 不停；本次专用临时实例按容器或 PID 归属停止。
- 临时脚本、导出文件、日志在采集结论后删除；`target/` 保留。
- 自动化测试数据按框架回滚；手工验证留下的诊断数据保留并说明。

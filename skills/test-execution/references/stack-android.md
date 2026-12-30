# Android 执行手册（Kotlin / View 与 Compose）

## 一、官方分类与选型口径

Android 官方从三个角度分类（官方测试文档，2026-10-08 更新）：

- 按主题：功能测试、性能测试、可访问性测试、兼容性测试。
- 按范围：单元（小型）测试、中型测试（两个以上单元的集成）、端到端（大型）测试。
- 按运行位置：instrumented tests 跑在真机或模拟器上；local tests 跑在开发机或服务器上。

官方同时要求测试分布呈金字塔形：小型测试多、大型测试少。选型时先问"这个缺陷最低能在哪一层被发现"，而不是默认上端到端。

## 二、类型与命令

| 类型 | 命令 | 前置条件 | 产物与判据 |
| ---- | ---- | -------- | ---------- |
| 静态检查 | `./gradlew lint ktlintCheck detekt` | 无 | 无 error；`warningsAsErrors` 打开后新增告警即失败 |
| 单元测试（local） | `./gradlew testDebugUnitTest` | 无 | 测试统计：运行数 > 0 且失败为 0 |
| 仪器测试（instrumented） | `./gradlew connectedDebugAndroidTest` | 设备或模拟器在线 | 测试统计 + 设备上的实际运行结果 |
| Compose UI 测试 | 随仪器测试执行 | 同上 | 断言语义节点（文本、`testTag`、`contentDescription`），禁止断言像素坐标 |
| 冒烟 | 核心页面能进入、能展示核心数据、能触发主操作 | 自动化不可行时手工 | 判据成立；手工执行按留痕要求记录 |
| 构建验证 | `./gradlew assembleRelease`（或对应 variant） | 无 | 产物生成且时间戳为本轮 |

协程测试用 `runTest` + `TestDispatcher` + `MainDispatcherRule`（`Dispatchers.setMain`），用 `advanceTimeBy` / `runCurrent` / `advanceUntilIdle` 推进虚拟时间，禁止 `Thread.sleep`。网络、数据库、时间、随机数等依赖通过构造函数注入，测试里用假实现，禁止连真实后端。完整纪律见 `android-spec`。

## 三、耗时基线与超时

| 场景 | 典型耗时 | 超时上限建议 |
| ---- | -------- | ------------ |
| 静态检查三件套（热） | 十几秒到分钟级 | 5 分钟 |
| 单元测试（热） | 十几秒到分钟级 | 10 分钟 |
| 仪器测试（含模拟器启动） | 分钟级到十分钟级 | 20 分钟 |
| 首次构建（含依赖下载） | 可达十分钟级以上 | 单独高估 |

仪器测试的时间主要花在模拟器启动与安装上，不要用热启动基线估首次运行。

## 四、常见卡住

| 现象 | 常见原因 | 先检查 |
| ---- | -------- | ------ |
| `connectedDebugAndroidTest` 立刻失败 | 没有在线设备或模拟器 | 在线设备列表（`adb devices`）是否为空 |
| 长时间无输出 | Gradle 首次下载依赖、daemon 启动 | 进程 CPU 与 Gradle 输出 |
| 构建卡在 lint | 历史告警未收口 | 是否存在 `lint-baseline.xml`；基线只减不增 |
| 单元测试失败但代码没变 | 时间、随机数、Dispatcher 未固定 | 是否注入 `TestDispatcher`、是否用了真实时钟 |
| 与上次行为不一致 | 残留模拟器或旧安装包 | 关掉残留实例后重跑 |

## 五、清理

- 本次为验证启动的模拟器、adb 进程、Gradle daemon 按归属处理：本次启动的模拟器关闭；用户既有的设备连接与 IDE 关联进程不动。
- 临时脚本、导出的日志与截图在采集结论后删除；`build/` 保留。
- 禁止按映像名批量终止 `java.exe`、`adb.exe`。

---
name: android-spec
description: |
  Kotlin + Android 工程规范（View 与 Compose 双栈）。当用户编写、修改、审查或生成 Android 代码
  （.kt 源文件、@Composable、Activity/Fragment/ViewModel/Repository、AndroidManifest.xml、res 资源、
  build.gradle.kts、libs.versions.toml），或新建/初始化 Android 工程与模块时必须使用本技能。
  涵盖版本判档、命名与资源、空安全、协程与 Flow、Compose 状态与副作用、模块分包、四大组件、线程、存储、
  网络与 WebView 安全、权限隐私、性能、构建与测试门禁。
  不适用于纯 Java 后端（归 `java-spec` / `springboot-spec`）与非 Android 的 Kotlin/JVM 代码。
---

# Android 工程规范（Kotlin + View / Compose）

## 版本基线（动手前先判档）

- 按序读取三处，命中即停：`gradle/libs.versions.toml` → 各模块 `build.gradle.kts` 与 `settings.gradle.kts` → `AndroidManifest.xml`。
- 动手前确定七项事实：Kotlin 版本、Compose 编译器版本、AGP 版本、`compileSdk`/`minSdk`/`targetSdk`、UI 栈（纯 View / 纯 Compose / 混用）、DI 方案（Hilt / Koin / 手写）、注解处理（KSP / kapt）。
- 版本决定写法是否可用：`data object`、`enum entries` 需 Kotlin 1.9+；强跳过模式需 Compose 编译器 2.0.20+；低于门槛时不得出现对应写法。
- 判档命令、兼容矩阵与官方来源见 `references/version-baseline.md`；禁止凭记忆写版本号。

## 条款适用判定

| 标记 | 含义 | 豁免条件 |
| --- | --- | --- |
| 〔通用〕 | 存量、新建、单文件改动一律适用 | 无。不得以“存量工程”“任务很小”“只是改几行”为由跳过 |
| 〔新建〕 | 本次新建工程或新建模块时触发 | 本次未新增工程、模块或构建文件 |
| 〔存量〕 | 只约束新增代码，不要求回改存量 | 说明差异用，本身不构成豁免 |

判“不适用”必须给触发条件不成立的事实（如“本次未新增模块，AN-23 的 convention plugin 条件不成立”）；对账格式遵循 `spec-gate`。

## 核心铁律

**AN-1**〔通用〕判档门禁：动手前读取工程实际版本与 UI 栈，七项事实齐全后再写代码；禁止按记忆假设 Kotlin、Compose、AGP、SDK 版本或依赖坐标。
**AN-2**〔通用〕UI 栈跟随工程现状，不新增第二套栈：纯 Compose 工程不新增 XML 布局，纯 View 工程不引入 Compose 依赖；混用工程新页面默认 Compose，Compose 只在壳层（Activity/Fragment）用 `ComposeView` 承载并显式设置 `viewCompositionStrategy`，业务层不混写。
**AN-3**〔通用〕命名与资源：类/接口/注解 UpperCamelCase；产出 UI 的 `@Composable` 用名词 UpperCamelCase（`MessageCard`），不产出 UI 的用 lowerCamelCase；普通函数/属性/局部变量 lowerCamelCase；`const val` 与深层不可变常量 UPPER_SNAKE_CASE。资源名固定「类型前缀_语义_描述」全小写加下划线（`activity_`/`fragment_`/`item_`、`ic_`、`bg_`/`shape_`/`sel_`、`img_`、`color_`、`dp_`/`sp_`），id 用小驼峰加类型后缀（`btnSubmit`、`rvOrderList`）；禁止拼音、单字母变量（循环索引与 lambda 参数除外）、`tmp`/`str`/`data1` 一类无信息命名与 `a1.png` 一类资源名。
**AN-4**〔通用〕空安全：禁止 `!!`；需要断言用 `requireNotNull(x) { "上下文" }` 或 `checkNotNull`；Java 平台类型返回值先显式声明可空性再使用。
**AN-5**〔通用〕状态建模：互斥状态用 `sealed interface` 表达，禁止多个 `Boolean` 拼状态（`isLoading` + `isEmpty` + `isError` 必然出现互斥矛盾）。
**AN-6**〔通用〕协程作用域：禁止 `GlobalScope`；协程绑定 `viewModelScope`、`lifecycleScope` 或 `repeatOnLifecycle` 提供的作用域；`viewModelScope`/`lifecycleScope` 自带 `SupervisorJob`，不重复创建。
**AN-7**〔通用〕Dispatcher 注入：`CoroutineDispatcher` 作为构造函数参数注入，生产默认值写 `= Dispatchers.IO`，测试注入 `TestDispatcher` 替换；禁止在函数体内 `withContext(Dispatchers.IO)` 写死。`suspend` 函数必须 main-safe，IO 用 `withContext(注入的 dispatcher)` 切换。
**AN-8**〔通用〕协程异常：禁止用 `runCatching` 包住挂起调用（它吞掉 `CancellationException`，取消失效），改用 `try/catch` 只捕业务异常并重抛 `CancellationException`；`launch` 体内自行 `try/catch` 或在根作用域安装 `CoroutineExceptionHandler`，外层包住 `launch` 调用无效；`async` 必须有 `await`，否则异常无人接收。
**AN-9**〔通用〕Flow 收集：Compose 用 `collectAsStateWithLifecycle()`；View/Fragment 用 `repeatOnLifecycle(Lifecycle.State.STARTED)`，禁止裸 `lifecycleScope.launch { collect }`；UI 状态用 `stateIn(viewModelScope, SharingStarted.WhileSubscribed(超时毫秒常量), initial)`；`flowOn` 只影响上游，不用于包装下游。
**AN-10**〔通用〕Compose 签名与 modifier：参数顺序为必填 → `modifier: Modifier = Modifier` → 其他可选参数；每个组件必须接受并向下传递 `modifier`，默认值只能是裸 `Modifier`，禁止 `Modifier.padding(16.dp)` 一类默认值；modifier 链顺序表达真实意图（`padding` 在 `background` 前是外距、在后是内衬；`clickable` 放在背景之后才包含背景区域）。
**AN-11**〔通用〕状态提升：Screen 是无状态纯函数，状态由 Route/ViewModel 持有并以参数传入、事件 lambda 传出；`remember` 只放 UI 临时状态，跨配置变更与进程重建的用 `rememberSaveable`；禁止在组合体内写状态，写入只发生在事件回调或副作用中。
**AN-12**〔通用〕副作用：广播、传感器、位置、动画、监听器等注册型资源必须在 `DisposableEffect` 的 `onDispose` 注销；`LaunchedEffect` 的 key 覆盖函数体读取的全部外部变量，初始化只跑一次用稳定 key；禁止在组合体或 `SideEffect` 里发起网络与 IO；事件触发的临时协程用 `rememberCoroutineScope()`。
**AN-13**〔通用〕列表：`LazyColumn`/`LazyRow` 的 `items` 必须传稳定唯一 `key`，多种布局类型必须传 `contentType`；item 内禁止耗时计算、图片解码与正则，结果在 ViewModel 或后台线程算好。
**AN-14**〔通用〕边到边与 Insets：targetSdk 35+ 强制 edge-to-edge，Activity 调用 `enableEdgeToEdge()`；内容用 `Scaffold` 的 padding 或 `Modifier.safeDrawingPadding()` / `WindowInsets.safeDrawing` 消化系统栏；禁止用固定 dp 模拟状态栏高度。
**AN-15**〔通用〕工程结构与分层：按 feature 分包不按技术分层，模块依赖单向 `app → feature → core`，feature 之间禁止互相依赖（共享逻辑下沉 core）；Compose 页面拆 Route（有状态：取 ViewModel、收集状态、转发事件、导航）与 Screen（无状态纯函数，可 Preview 可测）；导航集中在 Route 层，Screen 不依赖 `NavController`。
**AN-16**〔通用〕View 存量：使用 ViewBinding，禁止 `findViewById` 与已废弃的 Kotlin Synthetics；列表用 `RecyclerView` + `DiffUtil`/`ListAdapter`，禁止 `notifyDataSetChanged()`；`onBindViewHolder` 内重置监听与状态，禁止图片解码、格式化等耗时操作。
**AN-17**〔通用〕组件与生命周期：带 `<intent-filter>` 的组件显式声明 `android:exported`，不需外部调用的一律 `false`；Activity/Fragment 不得被静态字段或长生命周期单例持有，需要 Context 时传 `applicationContext`；`onSaveInstanceState` 只放轻量可序列化数据，大对象放 ViewModel；`Application.onCreate` 禁止耗时初始化（DB、网络、SDK、埋点），用 App Startup 或首次使用懒加载并判多进程；Application 不缓存业务数据。
**AN-18**〔通用〕线程：禁止 `new Thread()` 与 `Executors.newFixedThreadPool`/`newCachedThreadPool`；需要线程池时显式构造 `ThreadPoolExecutor`（有界队列、命名线程、明确拒绝策略），新代码优先协程；主线程禁止网络、数据库、文件 IO；`Handler` 的 `Runnable`/`Message` 必须可移除（`onDestroy` 内 `removeCallbacksAndMessages(null)`），Handler 用静态内部类 + `WeakReference`。
**AN-19**〔通用〕存储：禁止硬编码 `/sdcard/`、`/storage/emulated/0/`，路径经 `getExternalFilesDir()`、`MediaStore`、`FileProvider` 获取；跨应用共享文件用 `FileProvider` + `content://`，禁止 `file://`；数据库批量写包事务，`Cursor` 用 `use {}` 关闭，SQL 一律参数化；Room 禁止 `allowMainThreadQueries()`，结构变更走 `Migration` 并写测试；SharedPreferences 写用 `apply()`，`commit()` 只在子线程用于确需确认落盘的场景，新代码优先 `DataStore`。
**AN-20**〔通用〕网络与安全：禁止明文 HTTP（`usesCleartextTraffic` 保持 false），兼容旧域名用 `network_security_config` 白名单；禁止全信任 `TrustManager` 与恒真 `HostnameVerifier`；密钥、AppSecret、签名盐值禁止出现在代码与 `BuildConfig` 明文（编译期配置放不入库的 `local.properties`，运行时密钥走服务端下发或 Android Keystore）；`android:allowBackup="false"` 或 `backup_rules` 排除敏感数据；`PendingIntent` 必须带 `FLAG_IMMUTABLE`；`WebView` 关闭 `setAllowFileAccess`、`setAllowFileAccessFromFileURLs`、`setAllowUniversalAccessFromFileURLs`，`setJavaScriptEnabled` 默认关闭且只对可信内容开启，加载 URL 必须白名单校验；登录态判断、支付签名等敏感逻辑不下放客户端。
**AN-21**〔通用〕权限与隐私：权限按需、用时申请，禁止启动批量申请，拒绝后必须有降级路径且不得死循环弹窗；读取相册统一 `PickVisualMedia`（Photo Picker），禁止为此申请 `READ_EXTERNAL_STORAGE`；Android 13+ 通知先运行时申请 `POST_NOTIFICATIONS`；首次启动展示隐私政策，同意后才初始化采集类 SDK；targetSdk 31+ 在 Manifest 同时声明 `data_extraction_rules` 与 `fullBackupContent`。
**AN-22**〔通用〕性能：图片统一走 Coil（Glide 兼容），禁止直接 `BitmapFactory.decodeFile` 解大图，确需手动解码先算 `inSampleSize`；`onDraw`/`onLayout` 禁止创建对象（`Paint`、`Rect`、`String.format`）；传感器、位置、广播、`ContentObserver` 注册后必须在对应生命周期注销；`largeHeap` 不作为 OOM 解法，debug 包常开 LeakCanary 与 StrictMode；release 开启 R8 与 `shrinkResources`。
**AN-23**〔通用〕依赖与构建：版本统一由 Version Catalog（`libs.versions.toml`）管理，模块内禁止硬编码版本号；release 禁止动态版本（`+`、`latest.release`、`SNAPSHOT`）；同一库不得并存多版本（`./gradlew dependencies` 排查，必要时 `constraints` 统一）；第三方 SDK 引入前评估体积、权限、隐私合规与 16KB page size 支持；编译配置收敛到 `build-logic` convention plugin，模块只写差异。
**AN-24**〔通用〕质量门禁：提交前本地通过 `lint`、`ktlintCheck`、`detekt`；新增业务逻辑必须带单元测试，ViewModel/Repository/纯函数优先；协程测试用 `runTest` + `TestDispatcher` + `MainDispatcherRule`（`Dispatchers.setMain`），禁止 `Thread.sleep` 等待；UI 断言用语义节点，禁止断言像素坐标。
**AN-25**〔存量〕废弃 API 不新增：`AsyncTask`、`IntentService`、`LocalBroadcastManager`、Kotlin Synthetics、`notifyDataSetChanged()`、`file://` URI、`MANAGE_EXTERNAL_STORAGE`、`GlobalScope`、`!!`、`configChanges` 规避重建、用 `dp` 替代 `sp`，替代方案与逐条处置见 `references/legacy-alibaba.md`。
**AN-26**〔通用〕界面素材：图标用 Material Symbols / 项目既有 vector asset（`ic_` 资源）或设计稿导出素材；头像、小图、插画用真实图片资源（设计稿导出、用户素材、图库或图片生成工具）放入 `res/drawable` 或 `assets/`；禁止用 `Text` 单个汉字 / 首字母、emoji、色块加文字充当图标或头像；有设计稿时按 `docs/design-assets.md` 资产清单使用，完整规则见 `ui-fidelity` 技能的 `references/design-assets.md`。

## 生产级差距维度（交付时对账）

**默认落实**（本次需求已有功能直接按此写，不降级）：release 构建开启 R8 与 `shrinkResources`（AN-22）、备份与导出规则排除敏感数据（AN-20/AN-21）、权限时机与拒绝降级路径（AN-21）、崩溃分支不留白。

**只列清单**（超出需求范围不实施，写入差距清单与最小生产方案）：release 签名与密钥管理（keystore 不入库）、混淆 mapping 归档、崩溃/ANR 监控上报、隐私合规检测（权限声明与 SDK 合规）、上架材料（商店信息与隐私标签）、升级策略（应用内更新 / 商店灰度）。

存在差距时按 `common_rule` 的「生产级对齐与差距告知」输出三段式说明，差距与方案仅告知、不擅自实施。最小生产方案示例：debug 包验证 → release 签名 + R8 + 隐私政策（必须项），崩溃监控与商店隐私标签（增强项）。

## 常见错误速查（❌ → ✅）

| 错误写法 | 正确写法 | 条款 |
| --- | --- | --- |
| `Text("提交")` | `Text(stringResource(R.string.submit))` | AN-3 |
| `viewModel.state.collectAsState()` | `viewModel.state.collectAsStateWithLifecycle()` | AN-9 |
| `viewModelScope.launch { runCatching { api.load() } }` | `try/catch` + 重抛 `CancellationException` | AN-8 |
| `fun Card(d: Data, modifier: Modifier = Modifier.padding(16.dp))` | `modifier: Modifier = Modifier`，padding 写在组件内部 | AN-10 |
| `items(list) { it.id }` | `items(list, key = { it.id })` | AN-13 |
| `lifecycleScope.launch { flow.collect { } }` | `repeatOnLifecycle(STARTED) { flow.collect { } }` | AN-9 |
| `Modifier.padding(8.dp).background(...)` 想要内衬背景 | `Modifier.background(...).padding(8.dp)` | AN-10 |
| `Thread.sleep(1000)` 等异步结果 | `advanceTimeBy(1000)` / `runCurrent()` | AN-24 |
| `Text("家")` 加圆角色块当头像 / 图标 | `Icon` / `Image` 加载真实图标或图片资源 | AN-26 |

## 详细规范（按场景读取）

| 场景 | 参考文件 |
| --- | --- |
| 版本判档命令、Kotlin/Compose/AGP 兼容矩阵、官方来源、升级顺序 | `references/version-baseline.md` |
| Kotlin 命名与格式、空安全、数据建模、函数、常量、日志、协程与 Flow 正反例 | `references/kotlin.md` |
| Compose 签名与 modifier 顺序、状态提升、副作用、列表、Insets、性能、Preview 与 UI 测试 | `references/compose.md` |
| 模块分包、Route/Screen、导航、DI（Hilt + KSP）、数据层（Room/DataStore/网络）、View 与 Compose 迁移 | `references/architecture.md` |
| 四大组件与生命周期、线程、存储、网络与 WebView 安全、权限隐私、性能与包体积 | `references/platform.md` |
| Version Catalog、build-logic、lint/ktlint/detekt、CI 流水线、单元测试纪律 | `references/build-and-test.md` |
| 废弃 API 黑名单与替代、阿里巴巴手册逐条处置 | `references/legacy-alibaba.md` |
| 新建工程根目录 `.gitignore`（`.gradle/`、`build/`、`local.properties`、keystore） | `gitflow` 的 `references/gitignore.md` |

## 交付前自检（按条款对账）

按 `spec-gate` 三态逐条对账，只列本次触及的条款；不适用须给触发条件，偏差未裁决不得交付。

1. [AN-1][AN-2] 版本与 UI 栈已从工程读取；未新增第二套栈，混用工程新页面为 Compose。
2. [AN-3] 命名与资源前缀合规，无硬编码文案（Compose 用 `stringResource`）。
3. [AN-4][AN-5] 无 `!!`；互斥状态用 `sealed interface`。
4. [AN-6][AN-7][AN-8] 作用域绑定生命周期；Dispatcher 注入；无 `runCatching` 包挂起调用。
5. [AN-9] Compose 用 `collectAsStateWithLifecycle`，View 用 `repeatOnLifecycle`。
6. [AN-10]～[AN-14] modifier 传递与顺序、状态提升、资源注销、列表 key/contentType、edge-to-edge 与 Insets。
7. [AN-15][AN-16] Route/Screen 分离，模块单向依赖；View 存量无 `findViewById`、`notifyDataSetChanged`。
8. [AN-17]～[AN-19] `exported`、无静态 Context 泄漏、Application 无耗时初始化；无线程池裸建；存储与 Room 合规。
9. [AN-20][AN-21] 明文、证书、密钥、备份、PendingIntent、WebView、权限时序逐项通过。
10. [AN-22]～[AN-24] 性能项、Version Catalog、三件套与单测已实际通过。
11. [AN-25] 未新增废弃 API。
12. [生产级差距] 存在生产级差距时，已按 `common_rule`「生产级对齐与差距告知」输出交付定位、差距清单与最小生产方案；默认落实项已直接落地。
13. [AN-26] 图标与图片为真实素材或既有矢量资源，无文字 / emoji / 色块冒充；有设计稿时已按资产清单使用。

本自检属于生成者自证，不单独作为可交付结论；交付证据按 `code-gate` 格式给出。

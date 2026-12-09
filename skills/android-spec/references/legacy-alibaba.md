# 废弃 API 黑名单与《阿里巴巴 Android 开发手册》处置

来源：阿里巴巴 Android 开发手册 v1.0.1 中仍然有效的平台层条目，逐条核对现行 Android 行为后的结论。与 Google 官方现行文档冲突时，以官方为准。

## 一、黑名单：新代码禁止使用

| 废弃项 | 现状 | 替代 |
| --- | --- | --- |
| `AsyncTask` | API 30 起废弃 | `viewModelScope` + 协程；保证执行用 `WorkManager` |
| `IntentService` | API 30 起废弃；Android 8.0 后台限制使其不再适用 | `WorkManager`（需保证执行）+ 协程（短任务） |
| `LocalBroadcastManager` | AndroidX 中已标记弃用 | `SharedFlow` 事件总线 / ViewModel 状态 |
| Kotlin Synthetics | 插件废弃 | ViewBinding / Compose |
| `findViewById` | 易空指针、无类型安全 | ViewBinding / Compose |
| `notifyDataSetChanged()` | 全量刷新，丢失动画与局部更新 | `DiffUtil` / `ListAdapter` |
| `file://` 跨应用共享 | Android 7.0+ 抛 `FileUriExposedException` | `FileProvider` + `content://` |
| `MANAGE_EXTERNAL_STORAGE` | 分区存储下仅文件管理器类必需 | 应用专属目录 / `MediaStore` / Photo Picker |
| `GlobalScope` | 脱离生命周期，无法取消 | `viewModelScope` / `lifecycleScope` / `repeatOnLifecycle` |
| `!!` | 崩溃无上下文 | `requireNotNull` / `checkNotNull` / 早返回 |
| `android:configChanges` 规避重建 | 掩盖问题，分屏与字体变化仍错乱 | ViewModel + `rememberSaveable` + 正确处理配置变更 |
| 用 `dp` 替代 `sp` 作为文本单位 | 与无障碍、系统字体缩放冲突 | 一律 `sp`，仅固定尺寸图标内文字等极少数场景用 `dp` 并注释 |
| `largeHeap` 解决 OOM | 只是推迟崩溃 | 图片采样、释放监听、LeakCanary 排查 |
| 静态注册隐式广播 | Android 8.0+ 大部分禁止 | 动态注册 + `repeatOnLifecycle`，或 `WorkManager` |
| 手动 LRU 图片缓存 | 易出错、重复造轮子 | Coil（Glide 兼容） |

## 二、仍然有效、已吸收进主条款的条目

| 手册条目 | 对应条款 |
| --- | --- |
| 组件 `exported` 显式声明 | AN-17 |
| 单例不持有 Activity Context | AN-17 |
| `TransactionTooLargeException` 与 `onSaveInstanceState` | AN-17 |
| `Application` 不做耗时初始化、不缓存业务数据 | AN-17 |
| 禁止 `Executors` 直接建池 | AN-18 |
| `Handler` 泄漏与可移除 | AN-18 |
| `Cursor` 关闭、SQL 参数化 | AN-19 |
| `FileProvider`、禁止硬编码外部路径 | AN-19 |
| Bitmap 采样 | AN-22 |
| `allowBackup=false` | AN-20 |
| 日志脱敏 | `references/kotlin.md` 第八节 |
| 资源命名体系 | AN-3 |
| HTTPS 与证书校验 | AN-20 |
| WebView 安全 | AN-20 |

## 三、手册未覆盖、由本技能补充的领域

- Kotlin 语言规范（命名、空安全、数据建模、扩展函数）。
- 协程与 Flow（结构化并发、Dispatcher 注入、异常与取消、`stateIn`、`repeatOnLifecycle`、`collectAsStateWithLifecycle`）。
- Jetpack Compose（签名与 modifier、状态提升、副作用、列表性能、Insets、Preview）。
- ViewModel 与状态管理、导航。
- `WorkManager`、`DataStore`、Hilt 依赖注入与 KSP。
- Version Catalog 与 `build-logic`。
- Baseline Profile、Android 13+ 通知权限、Photo Picker、分区存储、16KB page size、隐私政策与 SDK 初始化时序、edge-to-edge。

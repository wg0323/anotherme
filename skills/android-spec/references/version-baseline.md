# 版本判档与兼容基线

本文件只记判据、机制与官方来源，不锁具体版本号。版本的真值在工程的 `gradle/libs.versions.toml` 与构建脚本里，技能结论不能替代真实配置。

## 一、判档读取顺序

按序读取，命中即停：

1. `gradle/libs.versions.toml`：`[versions]` 段是唯一版本来源，`[libraries]`/`[plugins]` 只引用别名。
2. 模块 `build.gradle.kts`：`android { compileSdk }`、`defaultConfig { minSdk / targetSdk }`、`buildFeatures { compose = true }`、`composeCompiler {}`、`ksp(...)`。
3. 根 `build.gradle.kts` 与 `settings.gradle.kts`：AGP、Kotlin、KSP、Hilt 插件版本。
4. `gradle/wrapper/gradle-wrapper.properties`：Gradle 版本，必须与 AGP 配对。
5. `AndroidManifest.xml`：`usesCleartextTraffic`、`allowBackup`、`exported`、权限声明。

```powershell
Get-Content gradle\libs.versions.toml -TotalCount 60
Select-String -Path app\build.gradle.kts -Pattern 'compileSdk|minSdk|targetSdk|compose|ksp'
Select-String -Path build.gradle.kts -Pattern 'com.android.application|org.jetbrains.kotlin|ksp'
Get-Content gradle\wrapper\gradle-wrapper.properties
```

## 二、七项事实及影响的条款

| 事实 | 读取位置 | 影响 |
| --- | --- | --- |
| Kotlin 版本 | `libs.versions.toml` | AN-1、语言特性门槛（`data object`、`enum entries`） |
| Compose 编译器版本 | Kotlin 2.0 起与 Kotlin 同号，由 `org.jetbrains.kotlin.plugin.compose` 提供 | AN-1、AN-10～AN-13、强跳过模式 |
| AGP 版本 | 根 `build.gradle.kts` 的 `plugins` | AN-14、AN-23、Lint 能力与 `compileSdk` 上限 |
| `compileSdk`/`minSdk`/`targetSdk` | 模块 `build.gradle.kts` | AN-14、AN-17、AN-21、AN-25（API 可用性） |
| UI 栈 | `buildFeatures.compose`、是否存在 `res/layout/*.xml` | AN-2、AN-15、AN-16 |
| DI 方案 | 是否存在 `@HiltAndroidApp`、`hilt-android` 依赖 | AN-15、架构 reference |
| 注解处理 | `ksp(...)` 还是 `kapt(...)` | AN-23、Room/Hilt 代码生成 |

判档结论写进本次任务的说明里，供 `spec-gate` 台账逐条对账；不得跳过判档直接按规范正文的示例写。

## 三、版本耦合关系（只记判据）

| 关系 | 判据 | 不满足时 |
| --- | --- | --- |
| Compose 编译器 ↔ Kotlin | Kotlin 2.0+ 由 `org.jetbrains.kotlin.plugin.compose` 提供，版本与 Kotlin 同号 | 编译报编译器版本不匹配；不得手工指定编译器扩展版本 |
| Compose 编译器 ↔ Compose 运行时 | 官方 Compose-Kotlin 兼容表给出可用组合 | 运行期崩溃或编译告警 |
| AGP ↔ Gradle | AGP 发布说明的最低 Gradle 版本 | `./gradlew` 直接失败 |
| AGP ↔ `compileSdk` | AGP 发布说明的 "maximum supported compileSdk" | 构建警告或失败 |
| Compose 运行时 Lint ↔ AGP | Compose 版本说明给出最低 Lint 版本 | Lint 崩溃，或需在 `gradle.properties` 固定 `android.experimental.lint.version` |
| KSP ↔ Kotlin | KSP 版本号形如 `<kotlin 版本>-<ksp 补丁>` | 注解处理器不生成代码，编译找不到 `_HiltComponents` / `Xxx_Impl` |
| `activity-compose` ↔ `enableEdgeToEdge` | activity 1.8.0+ | 方法不存在 |
| `activity` ↔ `PickVisualMedia` | activity 1.7.0+ | 类不存在 |
| `lifecycle-runtime-compose` ↔ `collectAsStateWithLifecycle` | 需显式添加该依赖 | 方法不存在 |

## 四、语言与 API 门槛

| 写法 | 最低门槛 | 低于门槛时的替代 |
| --- | --- | --- |
| `data object` | Kotlin 1.9 | `object : 密封类型` |
| `enum entries` | Kotlin 1.9 | `values()` |
| `composeCompiler {}` 配置块 | Kotlin 2.0 + Compose 插件 | `composeOptions { kotlinCompilerExtensionVersion }` |
| 强跳过模式默认开启 | Compose 编译器 2.0.20 | 显式 `composeCompiler { enableStrongSkippingMode = true }` |
| 类型安全导航路由 | Navigation 2.8+ | 字符串路由 |
| `enableEdgeToEdge()` | activity 1.8+ | `WindowCompat.setDecorFitsSystemWindows(window, false)` + 手动 Insets |
| `PickVisualMedia` | activity 1.7+ | `ActivityResultContracts.GetContent` + SAF |
| KSP | 与 Kotlin 同代 | kapt（仅存量工程，新代码不引入） |

写法降级只允许"按项目版本选可用语法"，不允许为了用新语法擅自升级构建版本；升级按第六节流程单独进行。

## 五、官方来源（按优先级）

| 要查的内容 | 来源 |
| --- | --- |
| Compose 与 Kotlin 兼容关系 | `https://developer.android.com/jetpack/androidx/releases/compose-kotlin` |
| Compose BOM 与各库版本映射 | `https://developer.android.com/jetpack/compose/bom/bom-mapping` |
| AGP 最低 Gradle、最大 compileSdk、弃用项 | `https://developer.android.com/build/releases/gradle-plugin` |
| Kotlin 新特性与语言版本 | `https://kotlinlang.org/docs/releases.html` |
| KSP 版本与 Kotlin 对应 | `https://github.com/google/ksp/releases` |
| ktlint 规则与版本 | `https://pinterest.github.io/ktlint/` |
| detekt 配置与版本 | `https://detekt.dev/` |
| Compose Lint 与 API 指南 | `https://developer.android.com/develop/ui/compose/api-guidelines` |

官方页面查不到结论时，才降级参考 Android 开发者社区文章，并注明来源与核对日期。

## 六、升级顺序与验收

1. 先在 Version Catalog 改版本，一次只升一层：Gradle wrapper → AGP → Kotlin 与 Compose 编译器（同号）→ KSP → `compileSdk`/`targetSdk`。
2. 每步执行 `./gradlew lint ktlintCheck detekt testDebugUnitTest`，再手动冒烟首屏、列表滚动、进入后台再回前台。
3. `targetSdk` 升级后单独跑一遍权限与 Insets 相关页面，新系统版本的强制行为集中在这两处暴露。
4. 跨大版本升级拆成多次提交，失败按步回退；不把升级与业务改动混在同一次提交。

## 七、禁止事项

- 禁止在代码注释、技能或文档里写"当前最新版本是 X"式结论，版本以官方发布页为准。
- 禁止 `+`、`latest.release`、`SNAPSHOT` 进入 release 构建。
- 禁止为了匹配示例代码而擅自升级 AGP/Kotlin/Compose，先按第四节降级写法。

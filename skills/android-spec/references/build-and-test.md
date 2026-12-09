# 构建与测试：Version Catalog、质量门禁、CI

主文件 AN-23、AN-24 的展开。配置片段只给结构，版本号一律从 `libs.versions.toml` 引用。

## 一、Version Catalog

```toml
# gradle/libs.versions.toml
[versions]
agp = "<从官方矩阵选定>"
kotlin = "<与 Compose 编译器同号>"
ksp = "<kotlin 版本>-<ksp 补丁>"
composeBom = "<官方 BOM 映射表选定>"
hilt = "<官方发布页选定>"
lifecycle = "<官方发布页选定>"

[libraries]
compose-bom = { group = "androidx.compose", name = "compose-bom", version.ref = "composeBom" }
compose-ui = { group = "androidx.compose.ui", name = "ui" }
lifecycle-runtime-compose = { group = "androidx.lifecycle", name = "lifecycle-runtime-compose", version.ref = "lifecycle" }
hilt-android = { group = "com.google.dagger", name = "hilt-android", version.ref = "hilt" }
hilt-compiler = { group = "com.google.dagger", name = "hilt-android-compiler", version.ref = "hilt" }

[plugins]
android-application = { id = "com.android.application", version.ref = "agp" }
kotlin-android = { id = "org.jetbrains.kotlin.android", version.ref = "kotlin" }
kotlin-compose = { id = "org.jetbrains.kotlin.plugin.compose", version.ref = "kotlin" }
ksp = { id = "com.google.devtools.ksp", version.ref = "ksp" }
hilt = { id = "com.google.dagger.hilt.android", version.ref = "hilt" }
```

- `[versions]` 是唯一版本来源；模块里禁止出现字面量版本号。
- Compose 库用 BOM 统一版本，单个库不单独写版本。
- 具体版本值从官方矩阵选定并写在本文件，不写进技能或代码注释。

## 二、模块构建骨架

```kotlin
plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.android)
    alias(libs.plugins.kotlin.compose)
    alias(libs.plugins.ksp)
    alias(libs.plugins.hilt)
}

android {
    compileSdk = libs.versions.compileSdk.get().toInt()

    defaultConfig {
        minSdk = libs.versions.minSdk.get().toInt()
        targetSdk = libs.versions.targetSdk.get().toInt()
    }

    buildFeatures { compose = true }

    lint {
        warningsAsErrors = true
        abortOnError = true
    }
}

dependencies {
    implementation(platform(libs.compose.bom))
    implementation(libs.compose.ui)
    implementation(libs.lifecycle.runtime.compose)
    implementation(libs.hilt.android)
    ksp(libs.hilt.compiler)
}
```

- `compileSdk`/`minSdk`/`targetSdk` 同样进 Version Catalog，避免各模块不一致。
- 编译配置收敛到 `build-logic` convention plugin，模块只写差异（依赖、namespace、少量开关）。
- Compose 编译器随 Kotlin 插件提供（`org.jetbrains.kotlin.plugin.compose`），不再手写 `kotlinCompilerExtensionVersion`。

## 三、Lint / ktlint / detekt

```kotlin
// build.gradle.kts（根）
plugins {
    alias(libs.plugins.ktlint)
    alias(libs.plugins.detekt)
}

ktlint {
    version.set(libs.versions.ktlint.get())
}
```

```ini
# .editorconfig（仓库根）
root = true

[*.{kt,kts}]
ktlint_code_style = android_studio
max_line_length = 100
```

```kotlin
// build.gradle.kts（根），detekt 1.x 插件 ID 为 io.gitlab.arturbosch.detekt，2.x 起为 dev.detekt
detekt {
    config.setFrom(files("$rootDir/config/detekt/detekt.yml"))
    buildUponDefaultConfig = true
    parallel = true
}
```

- ktlint 代码风格走 `.editorconfig` 的 `ktlint_code_style`，不用插件里的 `android.set(true)`，避免插件版本行为差异。
- 团队强制规则（禁止 `!!`、禁止 `GlobalScope`、禁止 `android.util.Log`）写成自定义 Lint 规则放 `lintChecks` 模块，用 `lintChecks(project(":lint-checks"))` 接入；规则内容与 AN 条款一一对应。
- API 级别与权限问题由 Android Lint 覆盖；`warningsAsErrors` 打开后新增告警即构建失败，历史告警用 `lint-baseline.xml` 收口，基线只减不增。

## 四、CI 流水线

```yaml
# 任意 CI 的等价步骤，提交必跑
- ./gradlew ktlintCheck detekt lint testDebugUnitTest
- ./gradlew assembleRelease
# 夜间或发版前
- ./gradlew connectedDebugAndroidTest
```

- 上述任一步失败即构建失败，禁止"下个版本再修"。
- 核心模块行覆盖率门禁 ≥60%：`buildTypes { debug { enableUnitTestCoverage = true } }` + JaCoCo 报告，CI 低于阈值即失败。
- Gradle 配置缓存与构建缓存打开，CI 复用缓存，避免全量构建。

## 五、单元测试

```kotlin
// 协程测试的地基：替换 Main，否则 viewModelScope 启动即失败
class MainDispatcherRule(
    private val dispatcher: TestDispatcher = UnconfinedTestDispatcher(),
) : TestWatcher() {
    override fun starting(description: Description) = Dispatchers.setMain(dispatcher)
    override fun finished(description: Description) = Dispatchers.resetMain()
}
```

```kotlin
class HomeViewModelTest {
    @get:Rule
    val mainDispatcherRule = MainDispatcherRule()

    @Test
    fun `refresh failure emits retryable error`() = runTest {
        val repo = FakeOrderRepository(refreshResult = Result.failure(IOException("timeout")))
        val vm = HomeViewModel(repo)

        vm.refresh()
        advanceUntilIdle()

        val state = vm.uiState.value as HomeUiState.Error
        assertTrue(state.retryable)
    }
}
```

- 协程测试用 `runTest` + `TestDispatcher`，用 `advanceTimeBy` / `runCurrent` / `advanceUntilIdle` 推进虚拟时间，禁止 `Thread.sleep`。
- 新增业务逻辑必须带单测：ViewModel、Repository、纯函数优先；UI 逻辑下沉到可测层，不在 Composable 里写分支逻辑。
- 依赖外部（网络、数据库、时间、随机数）通过构造函数注入，测试用假实现；禁止测试里连真实后端。
- 测试命名用反引号描述行为（`` `refresh failure emits retryable error` ``），不写 `test1`。

## 六、Compose UI 测试

```kotlin
androidTestImplementation(platform(libs.compose.bom))
androidTestImplementation(libs.compose.ui.test.junit4)
debugImplementation(libs.compose.ui.test.manifest)
```

- 断言语义节点（文本、`testTag`、`contentDescription`），禁止断言像素坐标。
- 关键页面加冒烟用例：能进入、能展示核心数据、能触发主操作；每个版本跑一次全量回归。

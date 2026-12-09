# Kotlin 语言与协程细则

主文件铁律的展开与正反例。命名、空安全、建模、函数、常量、日志、协程与 Flow。

## 一、命名

| 对象 | 规则 | 示例 |
| --- | --- | --- |
| 包名 | 全小写、无下划线、单数 | `com.xxx.feature.home` |
| 类 / 接口 / 注解类 | UpperCamelCase | `OrderRepository` |
| 产出 UI 的 `@Composable` | UpperCamelCase 名词 | `MessageCard`、`LoginScreen` |
| 不产出 UI 的 `@Composable` | lowerCamelCase | `rememberScrollState` |
| 函数 / 属性 / 局部变量 | lowerCamelCase | `loadOrders()` |
| `const val`、深层不可变常量 | UPPER_SNAKE_CASE | `MAX_RETRY_COUNT` |
| 泛型参数 | 单参数 `T`，多参数 `T`/`K`/`V`，其余 UpperCamelCase + `T` | `Box<T>`、`Map<K, V>` |
| 测试类 | 被测类名 + `Test` | `OrderRepositoryTest` |
| 布尔属性 | `is`/`has`/`can`/`should` 前缀 | `isLoading`、`hasPermission` |

- 禁止拼音、单字母变量（循环索引 `i`/`j` 与 lambda 参数除外）、`tmp`/`str`/`data1`。
- 扩展函数集中放 `XxxExt.kt`，常量放 `XxxConstants.kt`；不为单次使用建工具文件。

## 二、文件组织

- 一个文件只放一个**公开**顶层声明，文件名与它同名。
- 允许同文件的例外：`sealed interface` 的子类型、宿主页面强相关的私有 `@Composable`、`@Preview`、私有扩展函数。判断标准是"删掉这个文件会不会同时删掉这些声明"，会，就放一起。

## 三、格式

- 缩进 4 空格，续行 8 空格，禁止 Tab；单行 ≤100 字符（ktlint `android_studio` 风格）。
- 格式化统一交给 ktlint，禁止手工对齐、禁止提交未格式化代码。
- import 不用通配符 `*`，顺序由 ktlint 管理。
- 单表达式函数用表达式体；多步逻辑、`when` 分支、需要早返回时用块体。

```kotlin
// ✅ 单表达式
fun formatPrice(cents: Long): String = "¥%.2f".format(cents / 100.0)

// ✅ 有分支时用块体
fun parseStatus(raw: String?): Status {
    if (raw == null) return Status.Unknown
    return Status.entries.firstOrNull { it.name == raw } ?: Status.Unknown
}
```

`enum entries` 需 Kotlin 1.9+，低版本用 `values()`；`data object` 同理，门槛见 `references/version-baseline.md`。

## 四、空安全

```kotlin
// ❌ 双击或异步回调里崩溃
val name = user!!.name

// ✅ 带上下文的断言
val user = requireNotNull(repo.current()) { "未登录时不应进入个人页" }
```

- Java 平台类型（`String!`）先声明可空性：`val raw: String? = javaApi.getTitle()`。
- 判空嵌套不超过 3 层，用 `?.let`、`?.takeIf`、早返回压平。
- 集合取值用 `firstOrNull()`、`getOrNull(index)`，禁止对可能为空的集合用 `first()`、`last()`。

## 五、数据建模

```kotlin
sealed interface HomeUiState {
    data object Loading : HomeUiState
    data class Success(val items: List<Order>) : HomeUiState
    data class Error(val message: String, val retryable: Boolean) : HomeUiState
}
```

- 禁止用 `isLoading` + `isEmpty` + `isError` 三个布尔拼状态，互斥关系必然出现矛盾组合。
- `data class` 只用于不可变值对象；含集合字段的 UI 模型用 `kotlinx.collections.immutable` 的 `PersistentList` 并标 `@Immutable`，否则 Compose 判定为 unstable，重组优化失效。
- DTO 与领域模型分离，网络字段用 `@SerialName` 显式映射，不依赖字段顺序与默认值。

## 六、函数与扩展

- 普通函数 ≤60 行、参数 ≤5 个，超出拆函数或改参数对象。`@Composable` 不受参数个数限制：Compose 组件按 API 惯例声明多个带默认值的可选参数，为凑个数拆参数对象是错误的。
- 禁止吞异常：`catch (e: Exception) { }` 不允许，至少记录日志或转换错误类型上报。
- 扩展函数不改接收者状态；确需修改时命名体现写操作（`addOrReplace`、`mutateXxx`），不用只读式命名偷偷写入。
- 公共 API 写 KDoc，说明参数、返回值、异常与线程约束。

## 七、常量与文案

```kotlin
// ❌ 魔法值
if (type == 3) delay(5000)

// ✅ 有名字
if (type == UserType.VIP) delay(REFRESH_DELAY_MS)

// Compose 里的文案
Text(stringResource(R.string.submit))
```

- 用户可见文案一律进 `strings.xml`；View 用 `getString`，Compose 用 `stringResource`，禁止 `Text("中文")`。
- `strings.xml` 的 key 按模块前缀命名（`home_title`、`login_error_pwd`），禁止 `text1`、`string_1`。

## 八、日志

- 统一走封装后的 `AppLog`，禁止直接用 `android.util.Log`；release 关闭 debug 日志。
- 禁止打印手机号、身份证、token、密码、Cookie；排查需要时脱敏（`138****1234`）。

## 九、协程与 Flow

### 作用域

```kotlin
// ❌ 脱离生命周期，页面销毁后仍在跑
GlobalScope.launch { repo.sync() }

// ✅ 跟随 ViewModel
viewModelScope.launch { repo.sync() }
```

`viewModelScope` 与 `lifecycleScope` 自带 `SupervisorJob`，直接使用；自建 `CoroutineScope` 时才需要显式选 `SupervisorJob`（子任务互不影响）或 `Job`（一败俱败）。

### Dispatcher 注入

```kotlin
// ✅ 默认值用于生产，测试注入 TestDispatcher 替换
class OrderRepository(
    private val api: OrderApi,
    private val io: CoroutineDispatcher = Dispatchers.IO,
) {
    suspend fun load(): Result<List<Order>> = withContext(io) {
        try {
            Result.success(api.list().map { it.toDomain() })
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            Result.failure(e)
        }
    }
}
```

```kotlin
// ❌ 函数体内写死，单测无法替换
suspend fun load() = withContext(Dispatchers.IO) { api.list() }
```

### 异常

```kotlin
// ❌ runCatching 吞掉 CancellationException，取消与超时都不再生效
viewModelScope.launch {
    val r = runCatching { repo.load() }
}

// ✅ 业务异常与取消分开处理
viewModelScope.launch {
    try {
        _state.value = HomeUiState.Success(repo.load())
    } catch (e: CancellationException) {
        throw e
    } catch (e: Exception) {
        _state.value = HomeUiState.Error(e.message.orEmpty(), retryable = true)
    }
}
```

- `launch` 的异常在协程内处理，或用根作用域的 `CoroutineExceptionHandler`；`try/catch` 包住 `launch` 调用不生效。
- `async` 的异常在 `await()` 处抛出；结果没人 `await` 的（如 `SupervisorJob` 作用域）必须在协程内捕获。

### Flow

```kotlin
// ViewModel：共享上游，订阅停止 5 秒后取消
val uiState: StateFlow<HomeUiState> = repo.observe()
    .map { HomeUiState.Success(it) }
    .stateIn(viewModelScope, SharingStarted.WhileSubscribed(SUBSCRIPTION_TIMEOUT_MS), HomeUiState.Loading)

// Compose：随生命周期收集
val state by viewModel.uiState.collectAsStateWithLifecycle()

// View/Fragment：STARTED 才收集，后台自动停
viewLifecycleOwner.lifecycleScope.launch {
    viewLifecycleOwner.repeatOnLifecycle(Lifecycle.State.STARTED) {
        viewModel.uiState.collect { render(it) }
    }
}
```

- `SUBSCRIPTION_TIMEOUT_MS` 是具名常量（如 `5_000L`），不就地写裸数字。
- `flowOn` 只影响上游，下游的 `map` 仍在收集方线程。
- 禁止 `lifecycleScope.launch { flow.collect { } }` 裸收集，后台仍在跑。

### 测试

```kotlin
@get:Rule
val mainDispatcherRule = MainDispatcherRule(UnconfinedTestDispatcher())

@Test
fun `load success emits Success`() = runTest {
    val repo = FakeOrderRepository(result = Result.success(orders))
    val vm = HomeViewModel(repo)
    vm.load()
    assertEquals(HomeUiState.Success(orders), vm.uiState.value)
}
```

- `MainDispatcherRule` 用 `Dispatchers.setMain` / `resetMain` 包住 `TestWatcher`，否则 `viewModelScope` 启动即报 "Main dispatcher had failed to initialize"。
- 禁止 `Thread.sleep` 等异步；用 `advanceTimeBy`、`runCurrent`、`advanceUntilIdle`。

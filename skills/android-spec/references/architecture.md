# 工程结构、分层与依赖注入

主文件 AN-15 的展开：模块、分包、Route/Screen、导航、DI、数据层与 View/Compose 迁移。

## 一、模块与依赖方向

```text
app/                        # 壳工程：DI 装配、导航图、Application
feature/
  home/                     # 首页：内部再分 ui / domain / data
  profile/
core/
  ui/                       # 设计系统、公共 Compose 组件、主题
  data/                     # 网络、数据库、DataStore 基础设施
  common/                   # 工具、扩展函数
build-logic/                # convention plugins，统一编译配置
```

- 依赖单向：`app → feature → core`；`feature` 之间禁止互相依赖，共享逻辑下沉 `core`。
- 不为了"架构好看"把模块切碎；单模块编译超过 30 秒或多人并行开发同一大模块时才拆。
- `app` 只做装配：Application、导航宿主、DI 入口，不写业务逻辑。

## 二、包内组织

```text
feature/home/
  HomeRoute.kt              # 有状态入口：取 ViewModel、收状态、转发事件、导航
  HomeScreen.kt             # 无状态纯函数 + Preview
  HomeViewModel.kt
  HomeUiState.kt            # sealed interface / data class
  domain/                   # 用例与领域模型（按需）
  data/                     # Repository 实现、数据源（按需）
```

按功能分包，不按技术分层建 `ui/`、`network/`、`model/` 三个大目录：一个需求涉及的代码聚在一起，改需求不必跨六个目录。

## 三、Route 与 Screen

```kotlin
@Composable
fun HomeRoute(
    onOrderClick: (String) -> Unit,
    viewModel: HomeViewModel = hiltViewModel(),
) {
    val state by viewModel.uiState.collectAsStateWithLifecycle()
    HomeScreen(
        state = state,
        onRetry = viewModel::retry,
        onOrderClick = onOrderClick,
    )
}

@Composable
fun HomeScreen(
    state: HomeUiState,
    onRetry: () -> Unit,
    onOrderClick: (String) -> Unit,
    modifier: Modifier = Modifier,
) {
    when (state) {
        HomeUiState.Loading -> LoadingView(modifier)
        is HomeUiState.Success -> OrderList(state.items, onOrderClick, modifier)
        is HomeUiState.Error -> ErrorView(state.message, state.retryable, onRetry, modifier)
    }
}
```

- `Route` 负责四件事：取 ViewModel、收集状态、转发事件、触发导航；不写布局细节。
- `Screen` 是无状态纯函数，只能靠参数与回调工作，因此可直接 Preview 与测试。
- 禁止把 `viewModel()` 写进 `Screen`，也禁止在 `Screen` 里调用导航控制器；导航以 lambda 形式从 `Route` 传入。

## 四、导航

- `NavHost` 与路由表集中在 `app` 模块，feature 只暴露 `Route` 组合函数。
- 新代码用当前 Navigation 版本支持的路由方式（2.8+ 可用类型安全路由，低版本用字符串路由），同一工程不混用两套。
- 页面间传参用 ID 与不可变值，禁止把大对象序列化进路由参数；复杂数据由目标页自行按 ID 读取。

## 五、依赖注入

判定顺序：工程已有 Hilt → 沿用 Hilt；已有 Koin → 沿用 Koin；全新工程 → Hilt + KSP。禁止在已有 DI 框架的项目里新引入第二套，也禁止手写 ServiceLocator 单例作为业务依赖来源。

```kotlin
@HiltAndroidApp
class App : Application()

@AndroidEntryPoint
class MainActivity : ComponentActivity()

@HiltViewModel
class HomeViewModel @Inject constructor(
    private val repo: OrderRepository,
) : ViewModel()
```

```kotlin
@Module
@InstallIn(SingletonComponent::class)
abstract class DataModule {
    @Binds
    abstract fun bindOrderRepository(impl: DefaultOrderRepository): OrderRepository

    companion object {
        @Provides
        @IoDispatcher
        fun provideIoDispatcher(): CoroutineDispatcher = Dispatchers.IO
    }
}
```

- 依赖通过构造函数注入，禁止字段注入；测试用假实现替换构造参数。
- `@Provides` 提供第三方类型（Retrofit、Room、Dispatcher），`@Binds` 绑定接口到实现。
- 注解处理用 KSP：`ksp("com.google.dagger:hilt-android-compiler")`、`ksp("androidx.room:room-compiler")`；kapt 只存在于存量工程，新代码不引入。
- Screen 不接触 DI 容器；`hiltViewModel()` 只出现在 `Route`。

## 六、数据层

```kotlin
interface OrderRepository {
    fun observeOrders(): Flow<List<Order>>
    suspend fun refresh(): Result<Unit>
}

class DefaultOrderRepository @Inject constructor(
    private val api: OrderApi,
    private val dao: OrderDao,
    private val io: CoroutineDispatcher = Dispatchers.IO,
) : OrderRepository {

    override fun observeOrders(): Flow<List<Order>> =
        dao.observeAll().map { rows -> rows.map { it.toDomain() } }

    override suspend fun refresh(): Result<Unit> = withContext(io) {
        try {
            dao.upsertAll(api.list().map { it.toEntity() })
            Result.success(Unit)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            Result.failure(e)
        }
    }
}
```

- ViewModel 只依赖 Repository 接口，不直接调 API 或 DAO。
- DTO（网络）、Entity（数据库）、领域模型分开；转换函数放 `data` 层，禁止把 `@SerialName` 或 Room 注解泄漏到 UI 模型。
- 错误用 `Result` 或自定义 `sealed` 类型表达，UI 只消费已分类的错误（可重试 / 不可重试）。
- Room：DAO 返回 `Flow` 做观察，写操作 `suspend`；跨表批量写包 `@Transaction`；结构变更写 `Migration` 与迁移测试。
- 键值存储新代码用 `DataStore`；SharedPreferences 只维护存量。

## 七、View 与 Compose 混用与迁移

```kotlin
// XML 里嵌入 Compose
binding.composeView.apply {
    viewCompositionStrategy(ViewCompositionStrategy.DisposeOnViewTreeLifecycleDestroyed)
    setContent {
        AppTheme { OrderCard(order = order, onClick = { onOrderClick(order.id) }) }
    }
}
```

```xml
<androidx.compose.ui.platform.ComposeView
    android:id="@+id/composeView"
    android:layout_width="match_parent"
    android:layout_height="wrap_content" />
```

- 迁移方向单向：新页面用 Compose，存量 View 页面只修 bug 不重写；不因迁移顺手重构业务。
- `ComposeView` 必须显式设置 `viewCompositionStrategy`，避免 Fragment/RecyclerView 场景下生命周期错配；不依赖各版本默认策略。
- 同一页面内不交错两套状态管理：Compose 部分用状态提升，View 部分用 ViewModel + LiveData/Flow，边界只在壳层。

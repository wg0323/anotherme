# Compose 规范细则

主文件 AN-10 至 AN-14 的展开：签名、状态、副作用、列表、Insets、Preview 与 UI 测试。

## 一、组件签名与 modifier

```kotlin
@Composable
fun OrderCard(
    order: Order,                                 // 必填参数在前
    onClick: () -> Unit,                          // 必填事件
    modifier: Modifier = Modifier,                // modifier 紧随必填参数
    highlighted: Boolean = false,                 // 其他可选参数在后
) {
    Column(modifier = modifier.padding(16.dp)) { /* ... */ }
}
```

- 每个组件接受并向下传递 `modifier`；组件内部不写死宽高与外边距，否则外层无法控制布局。
- 默认值只能是裸 `Modifier`；`Modifier.padding(16.dp)` 一类默认值会把内边距焊死在组件里。

### modifier 链顺序

顺序改变视觉效果与点击区域，写之前先想清楚是外距还是内衬：

```kotlin
// ❌ 背景只画在内容区，padding 区域是透明且不可点击
Modifier
    .padding(16.dp)
    .background(Color.White)
    .clickable(onClick = onClick)

// ✅ 背景与点击区覆盖整块，内容内缩 16dp
Modifier
    .fillMaxWidth()
    .background(Color.White)
    .clickable(onClick = onClick)
    .padding(16.dp)
```

| 需求 | 顺序 |
| --- | --- |
| 背景包含内边距 | `background` → `padding` |
| 背景不包含内边距 | `padding` → `background` |
| 点击区包含背景 | `background` → `clickable` |
| 裁剪后再画背景 | `clip` → `background` |

## 二、状态

- 状态提升：Screen 不持有业务状态，状态以参数传入、事件以 lambda 传出；只有 UI 临时状态（展开、焦点）才用 `remember`。
- 跨配置变更与进程重建保留的用 `rememberSaveable`；复杂对象提供自定义 `Saver`，禁止把大对象塞进 `Bundle`。
- 禁止在组合体内写状态：

```kotlin
// ❌ 组合中读取又写入，触发无限重组
var selected by remember { mutableStateOf(false) }
if (selected) selected = false

// ✅ 写入放在事件回调
Button(onClick = { selected = false }) { Text("取消") }
```

- 派生值用 `derivedStateOf` 去重重组，但它不承担耗时计算：

```kotlin
val enabled by remember { derivedStateOf { selectedIds.size in 1 until 10 } }
```

- `CompositionLocal` 只承载主题、尺寸、Locale 这类隐式环境；禁止承载业务数据、ViewModel、导航控制器。

## 三、副作用

| API | 用途 | 常见错误 |
| --- | --- | --- |
| `LaunchedEffect(key)` | 进入组合执行一次，key 变化重跑 | key 用 `Unit` 但函数体读外部变量，读到旧值 |
| `DisposableEffect(key)` | 成对注册与注销 | 忘记 `onDispose` 释放监听、广播、传感器 |
| `SideEffect` | 每次成功重组后同步非 Compose 状态 | 在里面发起网络请求 |
| `rememberCoroutineScope()` | 点击等事件触发的临时协程 | 用它做页面初始化加载 |
| `produceState` | 把回调式数据源转为 State | 回调式资源未在 `awaitDispose` 中注销 |

```kotlin
// ✅ 注册与注销成对，key 覆盖读取的外部变量
DisposableEffect(lifecycleOwner) {
    val observer = LifecycleEventObserver { _, event -> /* ... */ }
    lifecycleOwner.lifecycle.addObserver(observer)
    onDispose { lifecycleOwner.lifecycle.removeObserver(observer) }
}

// ✅ 初始化只跑一次用稳定 key，不在体内读易变状态
LaunchedEffect(Unit) { viewModel.loadOnce() }
```

## 四、列表与性能

```kotlin
LazyColumn {
    items(
        items = orders,
        key = { it.id },
        contentType = { order -> if (order.coverUrl != null) "withImage" else "textOnly" },
    ) { order ->
        OrderCard(order = order, onClick = { onOrderClick(order.id) })
    }
}
```

- `key` 必须稳定唯一（服务端 id），禁止用索引；`contentType` 在多布局类型列表里必须传，复用池按类型分开。
- item 内不做排序、格式化大列表、正则、图片解码；在 ViewModel 或后台线程算好结果。
- 事件参数用 lambda（`onClick: () -> Unit`），不传持有易变对象引用的函数类型；Kotlin 2.0.20+ 强跳过模式默认记忆不稳定捕获的 lambda，低版本需显式开启后才能依赖这一点。
- UI 数据模型用 `@Immutable` 或全 `val` 字段；集合用 `PersistentList`，否则被判 unstable。
- 列表项避免 `wrapContentHeight` 内嵌 `TextField` 等测量不稳定元素。

## 五、Insets 与 edge-to-edge

targetSdk 35+ 系统强制 edge-to-edge，应用不再能靠 `windowFullscreen` 关闭：

```kotlin
class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
        setContent { AppTheme { App() } }
    }
}
```

```kotlin
// ✅ Scaffold 消费 Insets，内容不被状态栏与导航栏遮挡
Scaffold { innerPadding ->
    HomeScreen(modifier = Modifier.padding(innerPadding))
}

// ✅ 不用 Scaffold 时按 safeDrawing 留白
Box(Modifier.fillMaxSize().safeDrawingPadding()) { /* ... */ }
```

- 禁止硬编码状态栏高度（`statusBarHeight` 常量、手写 `padding(top = 24.dp)`），多窗口、折叠屏、刘海屏全部错位。
- 沉浸式背景（图片顶到状态栏）用 `WindowInsets.safeDrawing.only(WindowInsetsSides.Bottom)` 只给底部留白。

## 六、Preview

- 每个有异步状态的页面级 Screen 提供 `@Preview`，覆盖 Loading / Success / Error；纯静态页面给一组即可。
- `@Preview` 只作用在无状态 Screen，不依赖 ViewModel、网络、数据库；多组状态用 `@PreviewParameter`。

```kotlin
@Preview(showBackground = true)
@Composable
private fun HomeScreenErrorPreview() {
    AppTheme {
        HomeScreen(
            state = HomeUiState.Error("网络不可用", retryable = true),
            onRetry = {},
            onOrderClick = {},
        )
    }
}
```

## 七、UI 测试

- 用 `createComposeRule()` + 语义节点断言，禁止断言像素坐标。

```kotlin
@get:Rule
val rule = createComposeRule()

@Test
fun errorState_showsRetryButton() {
    rule.setContent { HomeScreen(HomeUiState.Error("失败", true), {}, {}) }
    rule.onNodeWithText("重试").assertIsDisplayed()
    rule.onNodeWithText("重试").performClick()
}
```

- 断言优先用 `onNodeWithText`、`onNodeWithTag`（关键节点加 `Modifier.testTag`）、`onNodeWithContentDescription`；文本断言依赖 `strings.xml` 的实际值。

# 平台层细则：组件、线程、存储、安全、权限、性能

主文件 AN-17 至 AN-22 的展开。View 与 Compose 通用。

## 一、四大组件与生命周期

```xml
<!-- Android 12+ 带 intent-filter 的组件必须显式声明 exported -->
<activity
    android:name=".ui.MainActivity"
    android:exported="true">
    <intent-filter>
        <action android:name="android.intent.action.MAIN" />
        <category android:name="android.intent.category.LAUNCHER" />
    </intent-filter>
</activity>

<service android:name=".sync.SyncService" android:exported="false" />
```

- 不需要外部调用的组件一律 `exported="false"`；显式声明不是可选项，缺了会安装失败。
- Activity/Fragment 不被静态字段、单例、匿名内部类持有；需要 Context 时用 `applicationContext`。
- `onSaveInstanceState` 只放轻量可序列化数据；长列表、Bitmap 会触发 `TransactionTooLargeException`，跨重建数据放 ViewModel。
- `Application.onCreate` 不做 DB、网络、SDK、埋点初始化；用 App Startup 或首次使用时懒加载，并按 `processName` 判断多进程，避免每个进程重复初始化。
- `Service` 只用于用户可感知的前台任务（播放、定位、上传长任务）；一次性后台任务用 `WorkManager`，短任务用协程。
- 广播用动态注册并跟随生命周期（`repeatOnLifecycle` / `onStart`-`onStop`），Android 8.0+ 隐式广播禁止静态注册。
- 广播 `onReceive` 内不做耗时：前台广播 10 秒、后台广播 60 秒触发 ANR。

## 二、线程与并发

```kotlin
// ❌ 无界队列或无限线程，高峰直接 OOM
Executors.newFixedThreadPool(8)
Executors.newCachedThreadPool()

// ✅ 有界队列 + 命名线程 + 明确拒绝策略
private val executor = ThreadPoolExecutor(
    2, 4,
    30L, TimeUnit.SECONDS,
    ArrayBlockingQueue<Runnable>(64),
    ThreadFactory { r -> Thread(r, "image-io") },
    ThreadPoolExecutor.AbortPolicy(),
)
```

- 新代码优先协程与 `Dispatchers.IO`，线程池只用于必须阻塞且需限流的场景。
- 主线程只做 UI：网络、数据库、文件 IO、大 JSON 解析全部下放。
- `Handler` 用静态内部类（Kotlin 中避免匿名类隐式持有 Activity），`onDestroy` 里 `removeCallbacksAndMessages(null)`。
- 全局可变状态用 `Atomic*` 或协程 `Mutex` 保护；`synchronized` 可以用，但不锁整个方法体。

## 三、存储与文件

- 路径一律经 `Context.getExternalFilesDir()`、`MediaStore`、`FileProvider` 获取，禁止硬编码 `/sdcard/`、`/storage/emulated/0/`。
- 公共目录写入前判断外部存储可用性；应用专属目录不需要。
- 跨应用共享文件用 `FileProvider` + `content://`，`file://` 在 Android 7.0+ 直接抛 `FileUriExposedException`。
- 数据库批量写包事务；`Cursor` 用 `use {}` 关闭；SQL 一律参数化，禁止字符串拼接。
- Room 禁止 `allowMainThreadQueries()`；表结构变更写 `Migration` 与迁移测试，禁止 `fallbackToDestructiveMigration` 进生产。
- SharedPreferences 写用 `apply()`；确需同步确认落盘才用 `commit()`，且必须在子线程；新代码用 DataStore。
- 分区存储下不申请 `MANAGE_EXTERNAL_STORAGE`（文件管理器类应用除外，且需商店审核说明）。

## 四、网络与安全

```xml
<!-- network_security_config：按域名白名单放开明文，不全局关闭 -->
<network-security-config>
    <base-config cleartextTrafficPermitted="false" />
    <domain-config cleartextTrafficPermitted="true">
        <domain includeSubdomains="false">legacy.example.com</domain>
    </domain-config>
</network-security-config>
```

- 禁止全信任 `TrustManager`、禁止 `HostnameVerifier` 恒返回 true；证书固定要有备用证书与降级策略，否则换证书即全量不可用。
- 密钥分层：编译期配置（签名密码、构建开关）放不入库的 `local.properties` 由 Gradle 读取；运行时密钥走服务端下发或 Android Keystore；任何进入 APK 的明文都不算秘密。
- `android:allowBackup="false"`，或配置 `backup_rules` 排除 token、账号、缓存目录。
- `PendingIntent` 必须 `FLAG_IMMUTABLE`（Android 12+ 强制）：

```kotlin
PendingIntent.getActivity(
    context, 0, intent,
    PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
)
```

- WebView 基线：

```kotlin
webView.settings.apply {
    allowFileAccess = false
    allowContentAccess = false
    allowFileAccessFromFileURLs = false
    allowUniversalAccessFromFileURLs = false
    javaScriptEnabled = false        // 仅可信内容按需开启
    domStorageEnabled = false        // 同上
}
if (url.host in TRUSTED_HOSTS) webView.loadUrl(url)  // 白名单校验
```

- 登录态判断、支付签名、风控等敏感逻辑不下放客户端；客户端校验只做体验优化。
- AES 用 GCM 模式，禁止 ECB；密钥存 Android Keystore。

## 五、权限与隐私

```kotlin
// 相册读取统一走 Photo Picker，不需要 READ_EXTERNAL_STORAGE
val pickMedia = rememberLauncherForActivityResult(
    ActivityResultContracts.PickVisualMedia(),
) { uri: Uri? -> uri?.let(onImagePicked) }

pickMedia.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))
```

- 权限按需、用时申请，禁止启动即批量申请；被拒绝要有降级路径（少功能可用），禁止死循环弹窗，用户勾选"不再询问"后引导到系统设置。
- Android 13+ 通知先运行时申请 `POST_NOTIFICATIONS`，未授权前不依赖通知渠道逻辑。
- 首次启动展示隐私政策，同意后才初始化采集类 SDK（网络、设备信息、崩溃上报）。
- targetSdk 31+ 必须同时声明两套备份规则：API 31+ 用 `data_extraction_rules`，API 30 及以下用 `fullBackupContent`。

```xml
<application
    android:dataExtractionRules="@xml/data_extraction_rules"
    android:fullBackupContent="@xml/backup_rules" />

<!-- res/xml/data_extraction_rules.xml -->
<data-extraction-rules>
    <cloud-backup>
        <exclude domain="sharedpref" path="session.xml" />
    </cloud-backup>
    <device-transfer>
        <exclude domain="sharedpref" path="session.xml" />
    </device-transfer>
</data-extraction-rules>
```

- 精确定位、通讯录、短信等敏感权限必须有业务必要性，并在申请前向用户说明用途。
- `targetSdk` 每个版本周期跟进到应用商店要求的最低版本，不长期停留旧版本。

## 六、性能与包体积

- 图片统一走 Coil（存量 Glide 兼容），禁止直接 `BitmapFactory.decodeFile` 解大图；确需手动解码先用 `inJustDecodeBounds` 读尺寸算 `inSampleSize`。
- `onDraw`/`onLayout` 禁止创建对象（`Paint`、`Rect`、`String.format`），对象提到成员变量复用。
- 监听器（传感器、位置、广播、`ContentObserver`）注册后必须在对应生命周期注销，这是内存泄漏最高发来源。
- `largeHeap` 不作为 OOM 解法；debug 包常开 LeakCanary 与 StrictMode（磁盘、网络、主线程违规）。
- release 开启 R8 与 `shrinkResources`，`keep` 规则最小化；定期用 APK Analyzer 看体积增量。
- 启动优化关注首帧：Baseline Profile + 延迟初始化 + 首屏骨架屏，不在 `Application.onCreate` 堆初始化。
- 第三方 SDK 引入前评估：包体积、权限、隐私合规、16KB page size 支持（targetSdk 35+ 上架要求）。

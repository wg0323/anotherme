# .gitignore 模板：Spring Boot / Vue3 后台 / uni-app / Android / Tauri

新建仓库或补齐忽略规则时，按下方「按仓库形态取值」复制对应段到仓库根 `.gitignore`，不要逐条现场发挥。已有代码但没 `.gitignore`、或构建产物已经入库的，按第五节处理。本文是唯一真相源，各栈技能只做指向，不各自维护副本。

## 一、按仓库形态取值

| 仓库形态 | 取哪些段 |
| --- | --- |
| 单仓库多端（`backend-stack` 布局：后端 + admin + miniapp 同仓） | 全部 |
| 后端独立仓库 | 通用 + Spring Boot |
| 管理后台独立仓库 | 通用 + 前端公共 |
| uni-app 独立仓库（H5 / 小程序 / App） | 通用 + 前端公共 + uni-app |
| Android 独立仓库 | 通用 + Android |
| Tauri 桌面工具 | 通用 + 前端公共 + Tauri |

## 二、模板正文

```gitignore
# ============================================================
# 通用（所有仓库）
# ============================================================
# IDE 与系统垃圾文件。.vscode/ 整目录忽略，已含 settings.json 与 launch.json；与 .idea/ 一样属本机配置，不入库
.idea/
.vscode/
*.iml
*.ipr
*.iws
Thumbs.db
desktop.ini
.DS_Store
*.log

# 构建产物：Maven 与 Cargo 都用 target/
target/

# 签名私钥，绝不入库
*.jks
*.keystore

# 本地环境覆盖
.env.local
.env.*.local

# 本地资产：数据库脚本/导出、部署配置、人读文档按个人约定不入库；需要随仓库共享时删掉对应行
db/
deploy/
docs/

# ============================================================
# Spring Boot 后端
# ============================================================
# 运行日志（backend-stack 约定日志落仓库根 logs/）
logs/
# JVM 崩溃转储
hs_err_pid*.log
replay_pid*.log
# 个人本地配置；application-dev.yml 属项目配置，要入库
application-local.yml
application-local.properties

# ============================================================
# 前端公共（Vue3 后台 / uni-app / Tauri 壳）
# ============================================================
node_modules/
dist/
dist-ssr/
coverage/
*.local
*.tsbuildinfo
.eslintcache
.stylelintcache
.vite/
npm-debug.log*
yarn-debug.log*
yarn-error.log*
pnpm-debug.log*

# ============================================================
# uni-app 特有
# ============================================================
# HBuilderX 与 CLI 构建产物
unpackage/
.hbuilderx/
# 微信开发者工具私有配置（原生小程序工程出现）
project.private.config.json

# ============================================================
# Android（Kotlin + Compose）
# ============================================================
.gradle/
build/
# 本机 SDK 路径，必须忽略（AN-20）
local.properties
captures/
.cxx/
.externalNativeBuild/
.kotlin/
*.apk
*.aab
*.hprof

# ============================================================
# Tauri 2 桌面端
# ============================================================
# 前端 dist 与 Rust target 已由上方覆盖，这里只补 CLI 生成的 schema
src-tauri/gen/schemas/
```

## 三、必须入库的文件（反向清单）

提交前逐条核对，这些文件出现在 `git status` 里是正常的，不要“顺手忽略”：

| 文件 | 为什么必须入库 |
| --- | --- |
| `mvnw`、`mvnw.cmd`、`.mvn/wrapper/` | Maven wrapper，换机后无需装指定版本 Maven |
| `gradlew`、`gradlew.bat`、`gradle/wrapper/` | Gradle wrapper，同上 |
| `gradle/libs.versions.toml`、`gradle.properties` | Android 版本统一入口（AN-23） |
| `package.json` 与锁文件（`pnpm-lock.yaml` / `package-lock.json`） | 依赖版本锁定，frontend-stack 的依赖纪律 |
| `application-dev.yml` 等非 local 配置 | 项目配置只有 `application-local.*` 属于个人 |
| `assets/` | 设计稿、效果图静态 HTML、图片等 UI 资源 |
| `src-tauri/gen/android`、`src-tauri/gen/apple` | 移动端壳工程，重新生成会丢本地改动 |

## 四、常见误配

| 误配 | 后果 | 正确写法 |
| --- | --- | --- |
| 写 `*.jar` | 把 `maven-wrapper.jar`、`gradle-wrapper.jar` 一起忽略，换机无法构建 | 只忽略 `target/`、`build/` |
| 已有产物入库后才加规则，没执行 `git rm --cached` | `.gitignore` 对已跟踪文件不生效，产物照样提交 | 按第五节从索引移除后再提交 |
| 忽略 `application*.yml` | 项目配置也被忽略，别人拉下来起不来 | 只忽略 `application-local.*` |
| 只忽略 `dist/` 不忽略 `unpackage/` | HBuilderX 构建产物被提交 | 前端公共段与 uni-app 段都取 |
| 忽略 `*.pem`、`*.key` | 公钥与测试证书通常需要入库 | 只忽略签名私钥 `*.jks`、`*.keystore` |
| 忽略整个 `src-tauri/gen/` | 移动端壳工程被忽略，换机无法打包 | 只忽略 `src-tauri/gen/schemas/` |

## 五、已有代码但没 `.gitignore`（或产物已入库）

`.gitignore` 只影响**未跟踪**的文件。已经 commit 过的文件即使命中规则也照样留在版本库里，光落文件不够。

先判状态：

```bash
git log --oneline -1    # 有输出 = 已有提交；报 fatal: your current branch ... does not have any commits = 从未提交
```

### 情况 A：从未提交过

直接按第二节模板落 `.gitignore`，`git status` 立刻生效，按正常首次提交流程走完即可。

### 情况 B：已有提交

1. 按第二节落 `.gitignore`。
2. 列出「已被跟踪、且命中忽略规则」的文件（Git 2.32+）：

```bash
git ls-files -i -c --exclude-standard
```

3. 确认清单里的都是产物后，按路径从索引移除（本地文件保留）：

```bash
git rm -r --cached --ignore-unmatch target logs node_modules
```

- `--cached` 只动索引，工作区文件不会删；漏掉这一步，下次提交仍会带着产物。
- 只移除清单里实际出现的路径，`git rm -r --cached .` 会把源码也踢出索引，禁止使用。
- PowerShell 里按清单逐条处理：

```powershell
git ls-files -i -c --exclude-standard | ForEach-Object { git rm --cached --ignore-unmatch -- $_ }
```

4. 提交这次移除：

```bash
git commit -m "chore: 补充 .gitignore 并移除已入库的构建产物"
```

- 单人仓库到此结束。多人仓库提前告知：其他人 pull 后本地文件会保留，但若有未提交改动可能在这一步冲突。
- 历史体积不会因此变小——旧 commit 里仍存着大文件。仓库只增不减能接受就不管；要真正瘦身得用 `git filter-repo` / BFG 重写历史，属破坏性操作，单独评估并先备份，不在本次范围。

### 收尾检查

`git check-ignore -v <路径>` 确认关键文件命中预期规则；`git status --ignored --short` 确认剩下被忽略的都是产物。

## 六、验收

1. `git status --ignored --short`：构建产物（`target/`、`node_modules/`、`dist/`、`build/`、`unpackage/`）全部在忽略清单，源码目录不在。
2. `git check-ignore -v <路径>`：抽查 `local.properties`、`application-local.yml`、`*.jks` 命中预期规则。
3. 新克隆到临时目录，按仓库形态择一构建：后端 `mvn -q compile`、前端 `pnpm install && pnpm build`、Android `gradlew assembleDebug`、桌面 `npm run tauri build`。

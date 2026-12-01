# VSCode 集成终端：入口清单与编码基线

终端配置改了不生效，多数不是配置写错，而是**改的那个入口不是出问题的入口**。VSCode 里的"终端"不是单个窗口，而是一类对象：手工开的、任务拉起的、调试拉起的，各自可能读到不同的 profile。

终端编码的目标不是"把报乱码的那个窗口修好"，而是**让每个入口都落在同一个 UTF-8 profile 上**。

## 入口清单：三类集成终端 + 两类非集成出口

| 入口 | 典型触发 | 读哪个配置 |
| ---- | -------- | ---------- |
| 手工终端 | `` Ctrl+` ``、终端面板 `+`、拆分终端、下拉菜单里手选 shell | `defaultProfile` 指向的 profile；手选时以选中的那个为准 |
| 任务终端 | "运行任务"、`tasks.json` 的 `type: shell`、npm/pnpm/maven 任务 | `automationProfile`；未配则跟随 `defaultProfile` |
| 调试终端 | F5 调试、`launch.json` 的 `console: integratedTerminal` | 同任务终端 |
| Debug Console | `launch.json` 的 `console: internalConsole` | 不读终端 profile，也不响应 `chcp` |
| 外部终端 | `console: externalTerminal`、单独打开的 Windows Terminal / cmd | 不读项目 settings.json |

后两类不属于集成终端：Debug Console 的中文乱码只能靠改成 `integratedTerminal` 绕开，外部终端窗口不归项目配置管（详见 `console-encoding.md`）。

`tasks.json` 里 `type: process` 的任务不创建终端，输出直接进任务输出面板，不涉及代码页；有终端编码问题的只有 `type: shell` 的任务。

判据：**在手工终端里运行同一程序正常、只有跑任务或按 F5 时才乱 → 任务/调试入口没对齐；两处都乱 → 手工入口也没对齐。** 别用 PowerShell 的 `echo 中文` 判断终端是否正常：它走 Unicode 输出，代码页错了照样显示正常。要验证就用受代码页影响的程序（JVM 应用，或 `cmd /c echo 中文`）。

## 编码基线：settings.json 一次配全

项目 `.vscode/settings.json` 里落这一段，覆盖两个内置 profile：

```json
"terminal.integrated.profiles.windows": {
  "Command Prompt": {
    "path": ["${env:windir}\\System32\\cmd.exe"],
    "args": ["/k", "chcp", "65001"]
  },
  "PowerShell": {
    "source": "PowerShell",
    "args": ["-NoExit", "-Command", "chcp 65001 > $null"]
  }
}
```

为什么是覆盖内置而不是新建一个 profile：

- 覆盖后，无论手工从下拉菜单选 cmd 还是 PowerShell，都落在 UTF-8 配置里；新建独立 profile 只在它被选为 `defaultProfile` 时才生效，手选别的照样回到 936。
- `automationProfile` **留空**，任务与调试终端就自动跟随 `defaultProfile`，一处配置覆盖三个集成终端入口。
- 工程里**已存在** `automationProfile` 时，它不再跟随 default：要么把它的 `args` 补成同样的 `chcp 65001`，要么删掉这一项让位给 default。只改 default 不会影响它。
- 需要给所有入口注入编码环境变量（如 `PYTHONUTF8=1`）时，再加 `terminal.integrated.env.windows`，它对所有 profile 生效。
- 先确认 `defaultProfile` 指向 cmd 或 PowerShell。它若被设成 Git Bash / WSL，任务与调试终端也会跟随过去，而这两类 shell 没有 `chcp` 概念，得按 locale 处理，不要照搬本段。

## 不要用启动脚本兜编码

在 `.bat`/`.cmd`/`.ps1`、`package.json` 的 scripts、或任务命令前拼 `chcp 65001` 都能让那一次运行显示正常，但它修的是"被这个脚本拉起的那一条路径"：

- 手工新开的终端读 profile，不读脚本，仍是 936；
- 换一个任务、换一个调试配置、换个人点 F5，乱码重现；
- 脚本里的 `chcp` 会掩盖定界结论，下次排查得从业务命令开始重新怀疑。

终端编码的落点只有 `.vscode/settings.json` 的 `terminal.integrated.*`。唯一的例外是脚本**自身**要打印中文且不依赖终端设置（如打包脚本输出进度条），那与修 IDE 终端编码是两件事，不构成项目级方案。

## 四个键名与值形态

| 配置项 | 值的形式 | 说明 |
| ------ | -------- | ---- |
| `terminal.integrated.profiles.windows` | 对象：`{ "名字": { profile 定义 } }` | 定义可用 profile，不决定用哪个 |
| `terminal.integrated.defaultProfile.windows` | **字符串：profile 名字** | 手工终端的默认 profile |
| `terminal.integrated.automationProfile.windows` | **对象：profile 定义** | 只给 tasks/debug 用；不配则跟随 default |
| `terminal.integrated.env.windows` | 对象：环境变量 | 对所有 profile 生效，可放 `PYTHONUTF8` 等 |

最容易踩的错：`defaultProfile` 要写**名字**，`automationProfile` 要写 **profile 定义对象**。两者形式互换，VSCode 不报错，只是不生效。

## profile 写法：覆盖内置，还是新建

两种改法效果不同，选一种，不要混。

覆盖内置 profile（不用改 `defaultProfile`，手工手选也覆盖，推荐）：

```json
"terminal.integrated.profiles.windows": {
  "Command Prompt": {
    "path": ["${env:windir}\\System32\\cmd.exe"],
    "args": ["/k", "chcp", "65001"]
  }
}
```

新建独立 profile（必须同步改 `defaultProfile`，且只覆盖"用默认 profile"的场景）：

```json
"terminal.integrated.profiles.windows": {
  "UTF-8 PowerShell": {
    "source": "PowerShell",
    "args": ["-NoExit", "-Command", "chcp 65001 > $null"]
  }
},
"terminal.integrated.defaultProfile.windows": "UTF-8 PowerShell"
```

`"path": "cmd"` 这种写法靠 PATH 解析，能用但不稳——PATH 被改动或存在同名程序时会指向别处，建议写 `${env:windir}\\System32\\cmd.exe`。

## 三种 shell 的编码启动参数

| shell | 写法 | 副作用与注意 |
| ----- | ---- | ------------ |
| cmd | `"args": ["/k", "chcp", "65001"]` | `/k` 让窗口在 chcp 后保持；`65001` 即 UTF-8 |
| PowerShell 5.1 | `"args": ["-NoExit", "-Command", "chcp 65001 > $null"]` | `> $null` 屏蔽"活动代码页：65001"提示行；仍乱时追加 `; [Console]::OutputEncoding = [System.Text.Encoding]::UTF8` |
| PowerShell 7 | 无需 chcp | 默认 UTF-8，加了也不影响 |
| Git Bash | 无 `chcp` 概念 | 编码由 locale 决定，照抄 chcp 方案不会生效 |

PowerShell 里两个编码变量管的不是一回事，排查时别混：

- `[Console]::OutputEncoding`：**接收**外部程序（java、mvn）输出的编码，乱码主要看它；
- `$OutputEncoding`：PowerShell 把内容通过管道**喂给**外部程序的编码，PowerShell 5.1 默认 `us-ascii`，它不负责解码输出。

## 生效条件（改完逐条核）

1. **关闭所有已打开的终端实例**。profile 只在创建终端时应用，旧标签页不会热更新。
2. `defaultProfile` 的值必须与 `profiles.windows` 里的键名逐字符一致（含空格与大小写差异）。
3. 改的是哪个作用域要清楚：工作区 `.vscode/settings.json` 覆盖用户设置；改错了地方，重载也不会生效。
4. 工程里若存在 `automationProfile`，确认它已同步改成 UTF-8 或被删除——它的存在会让任务与调试终端绕过 default。
5. 不需要重启 VSCode，新开终端即可——这一条与扩展宿主 JDK 不同，后者需要完整重启。

## 常见错误

| 写了什么 | 实际效果 | 正确做法 |
| -------- | -------- | -------- |
| 只在启动脚本里加 `chcp 65001` | 只有该脚本拉起的进程正常，手工终端与其它任务照旧 | 迁到 `.vscode/settings.json` 的 `terminal.integrated.*`，脚本里的 chcp 撤掉 |
| 只配 `automationProfile` | 只有 tasks/debug 终端变了，手动终端照旧 | 手工终端也乱时补 `defaultProfile` 或改 profiles |
| 已有 `automationProfile` 后又只改 `defaultProfile` | 跑程序仍用旧 profile，不会跟随 | 同步改 `automationProfile`，或删掉它让 tasks/debug 跟随 default |
| 新建了 profile 但没改 `defaultProfile` | 新 profile 从未被使用 | 同步改 `defaultProfile` |
| 用 `terminal.integrated.shell.windows` | 该设置已废弃，被静默忽略 | 全部迁到 `profiles.windows` + `defaultProfile` |
| 改了配置但没关旧终端 | 旧终端继续用旧编码 | 关闭所有终端标签再新开 |

`automationProfile` 未配置时会跟随 default profile；一旦单独配置，它就**不再跟随**。所以"我改了 default 为什么跑程序还乱"的答案通常是这个设置存在。

## 验证：逐入口过一遍

三个入口分别执行，缺一个就会漏掉入口错配。

```powershell
chcp
# 预期：活动代码页: 65001

[Console]::OutputEncoding.WebName
# 预期：utf-8

java -version
mvn -v
# 预期：中文输出正常，且 JDK 版本与项目编译版本一致（版本被改动见 jdk-and-extension.md）
```

| 验证入口 | 怎么进 | 期望 |
| -------- | ------ | ---- |
| 手工终端 | 关掉全部终端标签后 `` Ctrl+` `` 新开一个 | `chcp` = 65001 |
| 任务终端 | "终端 → 运行任务"跑一个 `type: shell` 的任务 | `chcp` = 65001 |
| 调试终端 | 按 F5，`console` 为 `integratedTerminal` | `chcp` = 65001，且日志中文正常 |

只验手工终端就收工，是最常见的返工来源：任务与调试终端跟不跟随 default，取决于 `automationProfile` 有没有被单独配过。

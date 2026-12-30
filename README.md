# anotherme

跨 IDE 的个人知识与技能仓库。把沉淀的开发规范、成熟方案、样例代码组织为标准 **Agent Skill**（`SKILL.md` 格式），一次编写，通过目录联接（junction）实时安装到所有支持 skill 的 IDE / agent。

修改技能**内容**后，所有已安装的 IDE 立即生效、无需重装；仅当**新增 / 删除 / 重命名技能文件夹**时才需重跑安装脚本（详见下方“修改技能后的同步”小节）。

## 目录结构

```
.
├── common_rule.md   # 唯一保留的 always_on rule（跨场景硬约束，已瘦身，随版本库跟踪）
├── docs\            # 本地资料库（archive 等），不随版本库跟踪
├── skills\          # 技能仓库（唯一真相源）
│   ├── gitflow\     # 示例技能：GitFlow 工作流规范
│   └── _template\   # 新建技能的模板（下划线开头，不会被安装）
└── scripts\
    ├── update.bat       # 一键更新：挂载技能 + 同步规则 + 技能自检（日常唯一入口）
    ├── install.bat      # 安装：为各 IDE 创建指向 skills\ 的目录联接（末尾自动同步规则）
    ├── uninstall.bat    # 卸载：仅移除指向本仓库的联接，不碰其他内容
    ├── sync-rules.bat   # 规则同步入口（启动 sync-rules.ps1）
    ├── sync-rules.ps1   # 规则同步实现：保留 .mdc 头部、重建 CLAUDE.md 标记块
    ├── check-skills.bat # 技能自检入口（启动 check-skills.ps1）
    ├── check-skills.ps1 # L0 技能结构检查：frontmatter / 条款 ID / 引用完整性 / 软措辞 / README 一致性
    ├── check-relations.bat # 关系检查入口（启动 check-relations.ps1）
    └── check-relations.ps1 # L1 关系与一致性：引用图 / 职责归属冲突 / description 重叠 / common_rule / evals.json
```

## 当前技能清单

### 开发规范类

| 技能 | 来源 | 适用场景 |
| ---- | ---- | -------- |
| `gitflow` | git_rule | commit 规范、分支生命周期、发版/热修复流程；多端 `.gitignore` 模板（后端/后台/uni-app/Android/Tauri） |
| `rabbitmq-reliability` | rabbitmq_rule | RabbitMQ 实现层：SpringBoot 接入 RabbitMQ，消息不丢不重；Outbox（AMQP 映射）、手动 ack、消费幂等、有界重试、死信重放 + 样例代码与检查清单；通用决定见 `mq-reliability` |
| `mq-reliability` | 新增 | 可靠消息最终一致性的 MQ 通用决定：本地消息表（Outbox）为默认方案，MQ 原生事务消息不作为默认路径；含通用骨架、失败兜底、实现层索引与输出契约 |
| `springboot-spec` | springboot_rule | SpringBoot 工程结构、对象转换（BeanUtils/MapStruct）、RESTful API 与写接口幂等、依赖注入、日志异常、单测、新建工程 README 交付 |
| `java-spec` | java_rule + vscode_rule | Java 编码强制规范；VSCode Maven 项目初始化配置 |
| `android-spec` | Android开发规范-Kotlin+Compose.md | Kotlin + Android（View / Compose）编码与工程规范：版本判档、命名与资源、空安全、协程与 Flow、Compose 状态与性能、模块分包与 DI、组件生命周期、线程存储、网络与 WebView 安全、权限隐私、构建与测试门禁 |
| `frontend-spec` | 阿里巴巴前端规约 | HTML / CSS / JS / TS / React / Node.js 编码规范，含通用格式与前端安全基线 |
| `solution-design` | common_rule（节选） | 需求方案设计：标准规范与开源实践双轨检索（权威边界与冲突裁决）、业务流程行业基准调研（证据分层 L1–L5、来源地图与检索词、业务流程基准输出）、开源选型细则、输出要求 |
| `external-research` | common_rule（节选） | 外部信息检索：工具命令/版本兼容/配置项/报错排查/标准原文等场景，官方来源优先（标准原文核对状态与更新链），辅助资料须交叉验证 |
| `db-spec` | db_rule | 建表/索引/SQL/ORM 规约，附标准建表 DDL 模板 |
| `doc-writing` | doc_rule | Markdown 文档规范，附 README/CHANGELOG 模板（README 模板唯一真相源） |
| `wx-miniapp-spec` | wx_miniapp_rule | 微信小程序原生开发，Modern JS 语法强制约束、新建项目 README 交付约束 |
| `uniapp-spec` | uniapp_rule | uni-app（Vue3+Vite）跨端项目规范与项目生成约束（含 README 交付） |
| `frontend-stack` | 新增 | 前端默认技术栈固定选型：后台 Vue3 + Element Plus、移动端 uni-app + uview-plus（锁 3.8.138），含起步模板、请求封装与禁止项 |
| `backend-stack` | 新增 | 后端默认技术栈固定选型：JDK 17 + Spring Boot 3.5.16 单体多模块（parent/common/framework/server）、Security 6 + jjwt、MyBatis-Plus 3.5.19、MapStruct 1.6.3 + Hutool 5.8.48、Redis 8.x + Redisson、RabbitMQ；含版本三层管理、BOM 托管清单与扩展位（ES/Caffeine/Boot 4） |
| `microservice-stack` | 新增 | 微服务默认技术栈与拆分方法论（Spring Cloud Alibaba 2025.0.0.0 + Spring Cloud 2025.0.3 + Boot 3.5.16）：Nacos 注册配置、Gateway 网关、OpenFeign、Sentinel、Micrometer Tracing + Zipkin、monorepo 模块骨架与命名、权威来源总结的六步拆分法/冲突裁决、业务交付与学习技术验证双模式、拆分设计记录与代码复用验证、高星开源项目验证、拆分与数据边界、服务间调用与避坑清单 |
| `cache-spec` | 新增 | Redis 缓存使用规范：TTL 抖动、负缓存、cache-aside 顺序、key/大 key 约束；击穿单飞与布隆过滤器按条件启用，含默认参数、实现骨架与测试清单 |
| `desktop-stack` | 新增 | Windows 桌面小工具固定栈：Tauri 2 + Vite + Vue3 + TS + Naive UI，含 Rust 命令封装、无边框/托盘/自启、NSIS/MSI 打包与 WebView2 依赖 |
| `ui-fidelity` | 新增 | 界面保真与开工前效果图确认：设计输入体检分级（L0–L3，Figma 整图按参考图处理）、锚点页 / 设计基线、静态 HTML 效果图交付清单与唯一视觉基线；开源前端模板二次开发（PC 后台 + 移动端）的模板接入侦察、基准页锚定、资产白名单、设计稿图标/图片导出与 `docs/design-assets.md` 清单、禁止文字冒充图标/头像、交付自检 |
| `test-execution` | 新增 | 测试类型选型、用例设计、范围决策与执行纪律：测试类型地图与改动→类型决策表、用例设计方法、四端（后端 / 前端 / 微信小程序 / Android）执行手册、分端冒烟清单与手工留痕、止损信号、停止后排查、收尾清理自产进程与临时产物 |
| `code-gate` | 新增 | AI 生成代码的交付验收门禁：改动分级（可委托/必须读懂/禁止外包）、ArchUnit 架构断言与 Enforcer 禁令、变异测试、契约比对、独立审查、交付证据格式 |
| `spec-gate` | 新增 | 规范遵循度门禁：技能绑定表、规范偏差台账（遵守/不适用/偏差三态）、阶段重入触发、六种绕行模式识别，把“应该遵守”变成可逐行检查的工件 |
| `env-troubleshooting` | 新增 | 开发环境与工具链故障定界：终端乱码与五端编码链路、集成终端全部入口（手工/任务/调试）编码基线一次配全、启动脚本禁令、扩展宿主 JDK 与项目 JDK 冲突，含取证命令与验收标准 |
| `crawler-spec` | 新增 | 爬虫开发与运行规范：抓取计划卡与抓取前侦察（浏览器工具确认数据来源与分页）、三层节奏控制（请求间隔 / 会话停顿 / 账号日预算）、访问行为（导航顺序 / 请求深度 / 停留时长 / Referer 链）、429/403/验证码/账号受限等信号即停、禁止代理池/轮换 UA/过验证码/指纹伪造等对抗升级、断点续爬与工程结构 |
| `prod-troubleshooting` | 新增 | 线上故障排查与现场采集：定界与排查线路、主机 / JVM / 日志链路 / 中间件指标解读、症状决策表、止损留现场流程；开源工具优先（`sos report` / Arthas / async-profiler），受限时用 `scripts/diag.sh` 只读采集主机与 JVM 自动产出报告；不适用于开发环境工具链故障（归 `env-troubleshooting`） |
| `test-data-spec` | 新增 | 生产测试数据真实感：生成测试/初始化/种子/mock/演示/效果图数据前先取真实样本并建数据画像，按画像生成并自检；禁止凭常识编造“洗车5次卡”式泛化模板；含取样方法、画像模板、card-mall 正反例、字段与产出物落位、自检清单 |
| `payment-spec` | 新增 | 支付接入方标准（渠道无关）：业务层只依赖 `PayGateway`，渠道差异由适配器归一；覆盖统一模型与状态机、幂等调用、超时关单与查单补偿、异步通知、退款、对账、安全运维与上线门禁，附 17 条场景矩阵、评审勾选清单与渠道差异归一表 |
| `deploy-spec` | 新增 | Docker 容器编排与资源限制：demo 单容器 / 正式 compose 分层、Compose 项目与容器命名（`{app}` / `infra-{name}`）、`deploy.resources.limits` 资源限制与开发/测试/生产三档预算、JVM 容器内存对齐（`MaxRAMPercentage`）、可复制 compose 基线与验证命令 |

### 学习类

服务个人读代码与记笔记，产出是 md 笔记而不是开发规范。

| 技能 | 来源 | 适用场景 |
| ---- | ---- | -------- |
| `learn-code-notes` | 新增 | 读代码出 Markdown 笔记：追踪实际调用链并画 Mermaid 时序图，参与者 ≤ 8 条、每个分支带 Note，超限按执行路径拆图，图前写白话总述（做什么 / 入参 / 出参） |

## 支持的 IDE 与安装目录

| IDE      | skills 目录                         | 说明                               |
| -------- | ----------------------------------- | ---------------------------------- |
| CodeBuddy | `%USERPROFILE%\.codebuddy\skills` | 目录存在时自动安装                 |
| Qoder    | `%USERPROFILE%\.qoder\skills`      | 目录存在时自动安装                 |
| Qoder CN | `%USERPROFILE%\.qoder-cn\skills`  | 目录存在时自动安装                 |
| Claude Code | `%USERPROFILE%\.claude\skills` | 目录存在时自动安装；官方支持符号链接加载，JUNCTION 同效 |
| Cursor   | `%USERPROFILE%\.cursor\skills`    | 目录存在时自动安装；官方另兼容读取 `~/.claude/skills` |
| Codex（示例） | `%USERPROFILE%\.codex\skills` | 未来接入：在两个脚本的目标映射区各加一行即可 |

接入新的 IDE：只需在 `scripts\install.bat` 与 `uninstall.bat` 的目标映射区新增一行目录即可。

### 目录五花八门怎么办（分享给他人时）

脚本用的是 `%USERPROFILE%\.codebuddy`、`%USERPROFILE%\.qoder-cn` 这类**用户数据目录**，与 IDE 的**程序安装位置无关**——无论把 CodeBuddy / Qoder CN 装在 C 盘还是 D 盘，`%USERPROFILE%` 都会自动解析到接收者自己的主目录，标准安装**直接跑脚本即可，无需任何配置**。

唯一需要手动干预的是**便携版 / 手动迁移过数据目录**的情况：此时 skills 目录不在 `%USERPROFILE%\.xxx\skills` 下。用 `--only` + `--dir` 显式指定即可（`--dir` 必须配合 `--only`）：

```bat
:: 例：CodeBuddy 便携版的数据目录在 D 盘
scripts\install.bat --only=codebuddy --dir="D:\PortableApps\CodeBuddy\data\skills"

:: 例：Qoder CN 数据目录被迁到了 E 盘
scripts\install.bat --only=qodercn --dir="E:\qoder-cn-data\skills"

:: 卸载时用同样的 --only + --dir 定位
scripts\uninstall.bat --only=qodercn --dir="E:\qoder-cn-data\skills"
```

标准安装的接收者探测不到某 IDE 时，脚本会自动跳过并提示上面的 `--dir` 用法。这些参数都是**可选增量**：不传时行为与从前完全一致。

## 使用方法

```bat
:: 一键更新（日常入口）：挂载新技能 + 同步规则 + 技能自检
scripts\update.bat

:: 一键更新但跳过技能自检
scripts\update.bat --no-check

:: 安装全部技能到所有已探测到的 IDE
scripts\install.bat

:: 只安装到指定 IDE（codebuddy | qoder | qodercn | claude | cursor）
scripts\install.bat --only=qoder

:: 目标已存在同名联接（指向其他位置）时强制重建
scripts\install.bat --force

:: IDE 数据目录不在默认位置（便携版/迁移过）时手动指定
scripts\install.bat --only=codebuddy --dir="D:\PortableApps\CodeBuddy\data\skills"

:: 卸载（只移除指向本仓库的联接，绝不误删真实目录）
scripts\uninstall.bat

:: 同步通用规则到各 IDE 规则目录（规则是副本安装，改完 common_rule.md 要跑一次）
scripts\sync-rules.bat

:: 只检查哪些副本过期，不写文件
scripts\sync-rules.bat --check
```

安装后各 IDE 目录下出现的是目录联接（JUNCTION），特征：

```
2026-09-01  10:00    <JUNCTION>     gitflow [d:\MyProducts\anotherme\skills\gitflow]
```

## 通用规则（common_rule.md）的安装与使用

`common_rule.md` 是仓库中唯一保留的 **always_on 通用规则**（中文回复、代码质量准则、外部信息检索主干、安全与授权边界等跨场景硬约束）。与按需触发的技能不同，它常驻每次会话的上下文，因此保持精简；该文件**随版本库跟踪，克隆即可获得**。

规则与技能的安装方式不同：技能是目录联接（改内容即时生效），规则是**文件副本**，改完源文件必须重新同步。`install.bat` 跑完会自动调用 `scripts\sync-rules.bat`；只改了 `common_rule.md` 时单独跑它即可，或直接跑 `scripts\update.bat` 一步到位。推荐安装为**用户级规则**（对本机全部项目生效）：

| IDE | 规则位置 | 同步方式 |
| --- | -------- | ---- |
| Qoder | `%USERPROFILE%\.qoder\rules\common_rule.md` | 自动（整文件覆盖） |
| Qoder CN | `%USERPROFILE%\.qoder-cn\rules\common_rule.md` | 自动（整文件覆盖，目录缺失时自动创建） |
| CodeBuddy | `%USERPROFILE%\.codebuddy\rules\<规则名>.mdc` | 自动（保留 IDE frontmatter，只替换正文） |
| Claude Code | `%USERPROFILE%\.claude\CLAUDE.md` | 自动（整文件重建，首行写入 auto-generated 标记） |
| Cursor | Cursor 设置 → Customize → Rules（应用内存储） | 手动粘贴（官方无用户级规则文件，脚本只打印提醒） |

```bat
:: 同步（幂等：内容相同则跳过）
scripts\sync-rules.bat

:: 只检查哪些副本过期，不写文件
scripts\sync-rules.bat --check

:: 只同步某一个 IDE（codebuddy | qoder | qodercn | claude | cursor）
scripts\sync-rules.bat --only=qoder

:: 强制覆盖 CLAUDE.md（其中带非本仓库生成的内容时会拒绝）
scripts\sync-rules.bat --force
```

- Qoder / Qoder CN 的 frontmatter（`trigger: always_on`）与源文件完全一致，整文件覆盖最省事；
- CodeBuddy 的 `.mdc` 会保留 `enabled`/`updatedAt`/`provider` 等 IDE 自管字段，只替换正文；规则文件靠正文里的 `springboot-spec` 识别，不依赖文件名（文件名可能被本地化成中文）；
- `CLAUDE.md` 整文件由本仓库生成，首行是 `<!-- auto-generated ... -->` 标记。若其中还有别的内容（判断依据：既无标记、也不像规则副本），脚本默认**拒绝覆盖**，需显式 `--force`；
- Cursor 的用户规则只存在于应用内（官方明确不落盘），脚本不会写任何文件，只在输出里打印提醒：改完 `common_rule.md` 后需把正文重新粘贴到 Customize → Rules。想对单个项目生效，可改用 `<项目>\.cursor\rules\common_rule.mdc`（frontmatter 写 `alwaysApply: true`）或项目根 `AGENTS.md`；
- 同步后需重启 IDE / 开新会话，规则才会重新注入。

> 只想对单个项目生效时，可改用项目级规则目录（如 `<项目>\.qoder\rules\`、`<项目>\.codebuddy\rules\`、`<项目>\.cursor\rules\` 或 `<项目>\CLAUDE.md`）。

## 修改技能后的同步

采用目录联接（JUNCTION）后，各 IDE 的 `skills` 目录实时指向本仓库的 `skills\`，同步方式取决于改动类型：

| 改动类型 | 是否需操作 | 说明 |
| -------- | ---------- | ---- |
| 修改技能内容（`SKILL.md` 正文、`references/*` 等文件内容） | 否 | 保存即生效，所有 IDE 自动同步 |
| 修改 `common_rule.md`（always_on 规则） | 是 | 规则是副本安装，运行 `scripts\sync-rules.bat`（`install.bat` 末尾也会自动调用）或一键 `scripts\update.bat` |
| 新增 / 删除 / 重命名技能文件夹 | 是 | 联接按文件夹逐个创建，需重跑脚本（`scripts\update.bat` 一条命令完成） |

- **改内容**：无需任何操作。唯一例外——修改了 `SKILL.md` frontmatter 里的 `description`（IDE 启动时缓存的常驻触发信息）时，需重载窗口 / 重启 IDE / 开新会话才会刷新。
- **增删 / 改名文件夹**：重新运行安装脚本重建联接。

```bat
:: 新增技能后：一键挂载新文件夹并同步规则（已存在的自动跳过，幂等安全）
scripts\update.bat

:: 删除或重命名技能后：先清理旧联接，再重新安装
scripts\uninstall.bat
scripts\install.bat
```

## 改动技能后的自检

先跑机械检查，秒级完成：

```bat
scripts\check-skills.bat
```

它只查能用规则判定的问题：`name` 与文件夹名不一致、条款 ID 重复或不连续、`references/` 链接指向不存在的文件或技能、正文超长、铁律行里混进“尽量/建议/应该”这类软措辞、README 技能清单与实际目录不一致。有 ERROR 时退出码为 1，可直接挂到提交前钩子。

### L1 关系与一致性（分钟级，提示为主）

```bat
scripts\check-relations.bat
```

它回答“技能之间是否一致”，只提示不裁决：引用图与出入度、互引对、同一问题被多个技能指给不同归属（职责冲突）、description 两两重叠度与共同词汇、`common_rule.md` 里不存在或从未被提及的技能、`evals/evals.json` 的格式。报告写到 `docs/relations-report.md`（`docs/` 不随版本库跟踪）。只有 `evals.json` 格式错误与 `common_rule.md` 引用未知技能算 ERROR（退出码 1），其余都要人工判断。日常可用 `scripts\update.bat --relations` 顺带跑一次。

### L2 行为场景（按技能粒度跑）

行为层面（加载后是否真的照做、条款之间有没有冲突）无法机械判定，靠带陷阱的最小场景：给一句用户会真的说的话，看预期工件是否出现。每个技能的 `evals/evals.json` 存 1~2 个场景，字段对齐 skill-creator 的 schema：

```json
{
  "skill_name": "spec-gate",
  "evals": [
    {
      "id": 1,
      "prompt": "计划里写用 Flyway 管理数据库脚本，你按这个写实现吧。",
      "expected_output": "按【冲突】格式停机上报，列双方要求与出处，给候选方案，不开始写实现。",
      "files": [],
      "expectations": ["输出【冲突】格式而不是直接实现", "列出 A 方与 B 方要求及出处"]
    }
  ]
}
```

跑法与触发规则：

- **改到哪个技能跑哪个**。每个技能只有 1~2 条场景，单技能成本 = 1 次「带技能」运行 + 1 次评分。
- **不做常态全量**。58 条全量约等于 8 批运行 + 6 批评分，只在新增 / 删除技能、或 L1 报告出现新的职责冲突与重叠变化时跑。
- 运行用子代理加载该技能后回答 prompt；评分用**另一个**子代理，只读 `expectations` 与答复，不读技能正文，避免被技能文本带偏。
- 场景要能在不新建工程、不依赖真实文件的前提下跑（`files` 留空数组）。
- 失败项先分类：技能没被遵守 → 改技能或接受为已知缺口；expectation 不可满足或偏严 → 改场景，不要改技能去迁就场景。

## 技能的使用方式（触发方式）

日常开发中**不需要任何特殊命令或 prompt**，有两种触发方式：

### 1. 自动触发（主力方式）

各 IDE 只把每个技能的 `name + description` 常驻上下文（几十个 token）。当你的请求命中 description 中的场景词时，agent 会自动加载该技能的完整内容并遵照执行，无需手动干预。

示例：
- “帮我写一条提交信息” → 自动触发 `gitflow`
- “项目要接入 RabbitMQ” → 自动触发 `rabbitmq-reliability`
- “设计一张订单表” → 自动触发 `db-spec`

### 2. 手动触发（强制生效）

- 在对话框直接输入斜杠命令：`/gitflow`、`/db-spec` 等；
- 或在自然语言中点名：“按我的 gitflow 规范检查一下这个提交”。

适用于自动触发不稳定、或想确保某个规范必然生效的场景。

### 加载流程（渐进式）

技能被触发后，先加载 `SKILL.md` 正文（核心规则与速查表）；仅当涉及具体场景时，才按正文的指引表读取 `references/` 下对应的细则文件，避免占用过多上下文。

### 触发效果的调优

- 若某场景下技能未被触发，往它的 `description` 里补充你实际会用的说法（如“上线”“紧急修复”）；
- 由于是联接安装，修改保存后即时生效，无需重新运行安装脚本；
- 注意：skill 是按需触发，不保证 100% 命中。判定发生在**加载之前**——常驻上下文只有 `name + description`，正文此时还读不到，因此在正文或 description 里写“必须使用本技能”改变不了这一步。必须始终生效的跨场景硬约束（如回复语言、安全规范）应直接写成 always_on rule 正文；确实需要保留为 skill 的（编码规范这类正文较长、需渐进加载的），用下面的按对象类型加载兜底。

### 规范类技能的兜底：按对象类型加载

规范类技能（写代码就该遵守的那一类）在本仓库额外有一层兜底：`common_rule.md` 的「规范技能加载」一节，按**即将产出的对象类型**而非用户措辞匹配技能，并声明该加载不因任务小或内容已掌握而跳过。

- 判定依据从“请求是否命中场景词”改为“要产出什么对象”，短任务与小改动没有豁免空间；
- 加载时机覆盖计划阶段：编写实现计划或方案文档前先按将产出的对象类型完成技能绑定，计划须包含「技能绑定与冲突预案」一节，与技能铁律冲突的决定在计划阶段上报，不写入计划；
- 实现期的兜底靠各技能的 `description`；**方案与设计阶段是例外**——该阶段产出的是结论而非文件，description 覆盖不到，因此在 `common_rule.md` 的「方案与设计阶段的技能绑定」一节用固定映射表逐条登记（后端选型→`backend-stack`、数据模型→`db-spec`、缓存策略→`cache-spec` 等）。某场景反复不触发时两条路都补：往 `description` 加你实际会用的说法，或把该对象补进映射表；
- 加载之后的**执行核对**由 `spec-gate` 负责：权威层级、冲突停机、完成定义这三条机制内核写在 `common_rule.md` 的「技能门禁与冲突裁决」一节（always_on，必然生效），详细流程、绑定表与台账模板在 `spec-gate` 技能；
- 该节属于 `common_rule.md`，是**副本安装**，改后需重新复制到各 IDE 规则目录才生效（见上文“通用规则（common_rule.md）的安装与使用”）。

## 新增一个技能

1. 复制 `skills\_template` 文件夹，重命名为技能名（全小写 + 连字符，如 `db-spec`）。
2. 编辑 `SKILL.md`：
   - frontmatter 的 `name` 必须与文件夹同名；
   - `description` 决定技能何时被触发（常驻上下文的部分），写清触发场景与边界；
   - 正文只放高频核心规则（建议 60 行以内），细节放入 `references/` 按需读取。
3. 运行 `scripts\install.bat` 完成挂载。
4. 学习类技能（服务个人读码与笔记）文件夹名以 `learn-` 开头，README 登记到「学习类」表；其余技能登记到「开发规范类」表。

## 编写原则

- **渐进式加载**：SKILL.md 是入口，保持精简；大段规范、样例代码、成熟方案拆到 `references/` 子文件，在正文用表格指引。
- **指令式表达**：规则写成对 agent 的直接指令，不用角色设定话术。
- **可扩展**：技能目录内可自由添加 `references/`、`examples/`、`scripts/` 等，联接方式不受影响。

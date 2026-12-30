# 前端执行手册（Vue / React / uni-app H5）

## 一、必知前提

- `frontend-stack` 把"单测 / E2E"列在"只列清单、不擅自实施"里，所以多数前端工程目前没有测试脚本。没有脚本时不要假装跑过：按 `references/test-types.md` 的决策表判断需要哪几类，不能自动化的走手工留痕。
- Vitest 默认进入 watch 模式，命令不会自己退出；一次性验证必须用 `vitest run`（或 `--run`）。CI 或非交互终端下 `vitest` 会自动切到 run 模式，本地手工执行不要依赖这个行为。

## 二、类型与命令

| 类型 | 命令 | 产物与判据 |
| ---- | ---- | -------- |
| 静态检查 | 项目已配置的 lint 与类型检查脚本（如 `npm run lint`、`npx tsc --noEmit`） | 无 error；warning 是否阻断按项目配置 |
| 单元测试（全量） | `npx vitest run` | 测试统计：运行数 > 0 且失败为 0 |
| 单元测试（按路径过滤） | `npx vitest run <关键字或路径>`；过滤只做包含匹配，不支持正则与 glob | 只跑路径包含该关键字的测试文件 |
| 单元测试（按用例名） | `npx vitest run -t "<正则>"` | 匹配到的用例全部通过 |
| 单元测试（指定行） | Vitest 3 起支持 `npx vitest run basic/foo.test.ts:10`，需写完整文件名 | 目标用例通过 |
| 报告 | `--reporter <name>`（default、dot、json、junit、verbose 等） | 按需产出 junit 或 json 供留档 |
| 端到端（全量） | `npx playwright test` | 默认 headless、默认并行；全部通过 |
| 端到端（筛选） | 文件名、目录或关键字直接跟在命令后；按标题用 `-g "<title>"`；按浏览器用 `--project <name>` | 只跑目标集合 |
| 端到端（只跑上次失败） | `npx playwright test --last-failed` | 上次失败清单来自 `<outputDir>/.last-run.json` |
| 端到端（调试） | `--headed` 看真实操作、`--ui` 可视化、`--debug` 打开 Inspector | 仅用于排查，不作为通过判据 |
| 报告查看 | `npx playwright show-report` | 有失败时 HTML 报告默认自动打开 |
| 构建验证 | `npm run build`（或 pnpm） | 产物生成且时间戳为本轮 |

找不到测试时不要当通过：Vitest 提供 `--passWithNoTests`（找不到测试也算通过），未显式开启时不要把"没有测试运行"写成通过结论。

## 三、耗时基线与超时

| 场景 | 典型耗时 | 超时上限建议 |
| ---- | -------- | ------------ |
| 单文件单测 | 秒级 | 60 秒 |
| 全量单测（热） | 秒级到分钟级 | 5 分钟 |
| 端到端（单浏览器） | 分钟级 | 10 分钟 |
| 端到端（多浏览器） | 分钟级到十分钟级 | 20 分钟 |
| 首次运行（含依赖安装、浏览器下载） | 可达十分钟级 | 单独高估 |

## 四、常见卡住

| 现象 | 常见原因 | 先检查 |
| ---- | -------- | ------ |
| 命令一直不退出 | 进了 watch 模式 | 是否用了 `vitest run` |
| 端到端报浏览器缺失 | 未安装 Playwright 浏览器 | 按官方安装文档补装浏览器后重跑 |
| 端到端卡在等待元素 | 选择器变了，或页面异步未就绪 | 用 `--headed` 或 `--ui` 看现场，不靠加长等待解决 |
| 端口被占、启动失败 | 上次 dev server 未退出 | 按 PID 查占用，不按映像名批量杀 |
| 本地通过、CI 失败 | watch 与非交互差异、环境变量不同 | 显式用 run 模式、固定环境变量 |

## 五、清理

- 本次启动的 dev server 与测试进程按 PID 终止；禁止按映像名批量杀 `node.exe`。
- Playwright 报告目录与临时截图在采集结论后删除；`node_modules/`、`dist/` 保留。
- 手工验证留下的截图按需保留，并在结论中说明。

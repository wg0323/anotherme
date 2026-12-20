---
name: wx-miniapp-spec
description: |
  微信小程序原生框架开发规范。当用户编写、修改、重构或审查微信小程序的
  页面、组件、.js/.ts 业务逻辑、API 调用时必须使用本技能。
  核心目标：杜绝 AI 生成过时的 ES5 语法（var、function 回调、字符串拼接等），
  确保输出符合 Modern JavaScript（ES2020+）。仅适用于微信小程序原生开发，
  不适用于 uni-app 等跨端框架项目。
---

# 微信小程序开发规范

## 项目结构

- `components`：存放小程序的自定义组件，每个组件单独一个文件夹。
- `pages`：存放小程序的页面，每个页面单独一个文件夹。
- `api`：存放调用后端服务的文件，按模块划分，每个模块一个文件，文件命名：`**Api.js`。
- `config`：存放小程序的配置，主要是环境（dev、test、prod）和请求的 URL，默认是 dev 环境。
- `static`：存放其他常用 js 或者静态资源图片。

## JavaScript 语法强制约束（最高优先级）

- **严禁使用 `var`**，所有变量声明必须使用 `const`（优先）或 `let`。
- **严禁使用 `function` 关键字定义回调/箭头函数场景**，必须使用箭头函数 `=>`（除页面/组件生命周期、options 对象方法外）。
- **严禁使用字符串拼接 `+`**，必须使用模板字符串 `` `${}` ``。
- **严禁使用 `arguments` 对象**，必须使用剩余参数 `...args`。
- **严禁使用 `for...in` 遍历数组**，必须使用 `for...of`、`forEach`、`map` 等迭代方法。
- **严禁手动编写 Promise 链式调用处理异步**，必须使用 `async/await` + `try/catch`。
- **严禁使用 `==` / `!=`**，必须使用 `===` / `!==`。
- 对象/数组操作优先使用解构赋值、展开运算符 `...`、可选链 `?.`、空值合并 `??`。
- 导出统一使用 ES Module 语法（`export default` / `export const`），不使用 `module.exports`。

## 微信小程序开发规范

- 保持小程序导航使用原生导航，在 json 中配置。
- 使用微信小程序原生框架进行开发，合理使用组件化开发。
- 遵循微信小程序设计规范，确保良好的用户体验。
- 利用微信小程序提供的 API 进行功能开发，如登录、支付、地理位置等。
- 使用分包加载优化小程序体积和加载性能。
- 合理使用页面生命周期函数和组件生命周期函数。
- 编写详细的代码注释，并在代码中添加必要的错误处理和日志记录。
- 合理使用本地存储和缓存机制。
- **效果图门禁**：新建或改造界面前，先按 `common_rule`「界面效果图确认门禁」确认静态 HTML 效果图（设计输入分级与交付清单见 `ui-fidelity` 技能的 `references/mockup-gate.md`）；未确认前不写页面代码。
- **界面素材**：图标用设计稿导出素材或本地 SVG/PNG（放 `static/`），头像、小图、插画用真实图片文件并落盘 `static/`；禁止用单个汉字、首字母、emoji、色块加文字冒充。素材在效果图阶段按 `docs/design-assets.md` 清单落盘登记（有稿按稿、无稿按锚点页基线），开发按清单使用，完整规则见 `ui-fidelity` 技能的 `references/design-assets.md`。
- wx API 的回调形式必须 Promise 化：基础库 2.10.2+ 异步 API 不传 success/fail/complete 时默认返回 Promise，或自行封装 / 使用 `miniprogram-api-promise`（微信无内置 `wx.promisify`），禁止嵌套回调。
- 组件 properties 必须声明类型和默认值，data 初始化必须完整。
- 后端返回雪花 ID 时以字符串形式下发，`api` 层与页面一律按字符串透传，禁止 `Number(id)` / `parseInt(id)`；`wx.request` 的 `res.data` 已完成 JSON 解析，精度在解析瞬间即丢失，无法事后补救。契约见 `frontend-spec` 的 `references/api-contract.md`。
- 页面/组件的 JS 文件顶部必须添加文件头注释，说明用途、作者、创建日期。

## 新建项目自述文件（强制）

- **文件名固定**：项目根目录 `README.md`（与 `project.config.json`、`app.json` 同级，全大写 + `.md`），禁止 `readme.md`/`README.MD`/`README_CN.md`/`项目说明.md` 等变体。
- 章节骨架、按项目类型裁剪与填写红线统一遵循 `doc-writing` 技能的 `references/readme-template.md`（唯一真相源，未安装该技能时按其骨架生成）。本栈差异项：
  - 环境要求写微信开发者工具版本 + 最低基础库版本 + AppID；
  - 界面预览覆盖主要页面，截图存仓库根 `assets/`；
  - 快速开始写「克隆 → 微信开发者工具导入项目根目录 → 填写 AppID →（使用 npm 时）工具栏构建 npm → 编译预览」，命令逐条带注释；
  - 配置说明写 `config/` 各环境 URL 与 `project.config.json` 的 appid/setting；
  - 项目结构须体现 `pages`/`components`/`api`/`config`/`static`；
  - 部署指南写上传体验版 → 提交审核 → 发布，章节名不改。

## 生产级差距维度（交付时对账）

**默认落实**（本次需求已有功能直接按此写，不降级）：真实接口（禁 mock 写死）、`api` 层统一错误处理与 Promise 化、页面/组件生命周期内的失败分支、生产包不含调试日志。

**只列清单**（超出需求范围不实施，写入差距清单与最小生产方案）：基础库版本兼容与降级、合法域名白名单（`request` / `uploadFile` / `downloadFile` / `socket` 均须 HTTPS 备案域名）、分包与按需注入、隐私协议与授权时机（隐私接口声明等）、`setData` 性能与长列表、内容安全（`msgSecCheck`）与审核类目、发布流程（体验版 → 审核 → 分阶段发布）、错误与性能监控。

存在差距时按 `common_rule` 的「生产级对齐与差距告知」输出三段式说明，差距与方案仅告知、不擅自实施。最小生产方案示例：开发者工具跑通 → 域名白名单 + 隐私声明 + 体验版走审核（必须项），错误监控与分阶段发布（增强项）。

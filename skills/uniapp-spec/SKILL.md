---
name: uniapp-spec
description: |
  uni-app（Vue3 + Vite）跨端项目开发规范。当用户涉及以下场景时必须使用本技能：
  创建 uni-app 项目、编写页面/组件、封装 uni API 与请求、跨端适配（H5/小程序/App）、
  分包与性能优化。不适用于微信小程序原生开发项目。
---

# uni-app 跨端开发规范

## 一、JS/TS 与组件规范（强制）

1. **语法底线**：禁 `var`/`==`/`!=`/`arguments`/`for...in`/`+`拼接/`module.exports`；优先 `const`、箭头函数、模板字符串、ESModule、解构、可选链 `?.`、空值合并 `??`。
2. **异步处理**：统一 `async/await + try-catch`；仅简短场景用 `.then`；uni API 必须 Promise 化（推荐 `@dcloudio/uni-promisify`），禁回调地狱。
3. **Vue3 Setup**：统一 `<script setup lang="ts">`，禁 Options-API；`defineProps/Emits` 必须显式泛型声明类型 + 默认值。
4. **注释要求**：文件头注明用途/作者/日期/模块；复杂逻辑必注释；生产环境禁 `console.log`。

## 二、uni-app 跨端工程规范

1. **目录约定**：`components`（easycom）、`pages`（含分包）、`api`（按模块拆分 `xxx.Api.ts`）、`config`、`static`、`utils`、`store`（Pinia）、`uni_modules`。
2. **请求与路由**：禁裸调 `uni.request`，必须二次封装（拦截器/Token/错误处理）；跳转优先 JS-API 便于埋点，禁硬编码路由。后端返回雪花 ID（字符串形式）时，ID 一律按字符串透传，禁止 `Number()` / `parseInt()` 与按 ID 比较排序，契约见 `frontend-spec` 的 `references/api-contract.md`。
3. **跨端适配**：样式优先 `rpx`（px 仅限 H5/1px 边框）；条件编译 `#ifdef` 仅必要时用；区分页面生命周期（onLoad）与组件生命周期（onMounted）。
4. **性能与体积**：导航栏/TabBar 优先原生配置；大图走 CDN；微信主包 ≤2MB；按需分包优化首屏。
5. **界面素材**：图标用 uview-plus `up-icon` 或设计稿导出素材；头像、小图、插画用真实图片文件并落盘 `src/static/`；禁止用单个汉字、首字母、emoji、色块加文字冒充。素材在效果图阶段按 `docs/design-assets.md` 清单落盘登记（有稿按稿、无稿按锚点页基线），开发按清单使用，完整规则见 `ui-fidelity` 技能的 `references/design-assets.md`。

## 三、AI 生成项目硬性约束（最高优先级）

> 生成 uni-app 项目时，严格复刻 HBuilderX 官方 Vue3 默认模板，做到零缺失、零截断。
>
> 界面效果图门禁：创建或改造界面前，先按 `common_rule`「界面效果图确认门禁」确认静态 HTML 效果图（设计输入分级与交付清单见 `ui-fidelity` 技能的 `references/mockup-gate.md`）；未确认前不创建工程、不写页面代码。

### 完整性校验

- 根目录必含：`App.vue`、`main.js`、`index.html`、`manifest.json`、`pages.json`、`uni.scss`、`.gitignore`、`README.md`；`.gitignore` 内容取 `gitflow` 的 `references/gitignore.md`（通用 + 前端公共 + uni-app 段），禁止空文件。
- 基础文件夹必含：`pages`（含 `index/index.vue`）、`static`、`components`、`uni_modules`、`unpackage`。
- `manifest.json` 填全 H5/小程序/App 配置；`pages.json` 配全路由与窗口样式；`main.js` 标准 `createApp` 挂载；`App.vue` 含 `onLaunch`。

### README 交付

- **文件名固定**：根目录 `README.md`（全大写 + `.md`），禁止 `readme.md`/`README.MD`/`README_CN.md`/`项目说明.md` 等变体。
- 章节骨架、按项目类型裁剪与填写红线统一遵循 `doc-writing` 技能的 `references/readme-template.md`（唯一真相源，未安装该技能时按其骨架生成）。本栈差异项：
  - 环境要求写 Node 版本 + HBuilderX 或 CLI 版本 + 微信开发者工具版本；
  - 界面预览至少覆盖首页与主流程页面，截图存仓库根 `assets/`；
  - 快速开始按「安装依赖 → 监听编译（`pnpm dev:mp-weixin`）→ 编译（`pnpm build:mp-weixin`）」给出逐条带注释的命令，并注明用微信开发者工具导入 `dist/dev/mp-weixin`；
  - 配置说明写 `manifest.json` 的 appid 与 `config/` 各环境接口地址；
  - 部署指南写 H5 构建产物目录与小程序上传体验版流程；
  - 项目结构体现分包划分与主包 ≤2MB 约束。

### 输出铁律

- **顺序**：完整树形目录 → 根文件 → pages → components。
- **质量**：所有文件输出**完整可运行源码**，禁省略/截断/只写 template；路径统一 `@/`；生成后自查补全，缺文件视为不合格。

## 四、生产级差距维度（交付时对账）

**默认落实**（本次需求已有功能直接按此写，不降级）：目标端真实接口与登录态（禁 mock 写死；各端存储差异与过期处理）、loading / empty / error 三态、请求封装与统一错误码、生产环境禁 `console.log`。

**只列清单**（超出需求范围不实施，写入差距清单与最小生产方案）：真机多端验证（H5 / 微信 / App 按目标端真机走通）、域名白名单与 HTTPS（小程序 / App）、分包与主包体积（微信主包 ≤2MB）、隐私合规（授权时机、隐私政策、App 权限声明）、发布（小程序审核、App 签名上架、H5 部署）、弱网与错误上报。

存在差距时按 `common_rule` 的「生产级对齐与差距告知」输出三段式说明，差距与方案仅告知、不擅自实施。最小生产方案示例：仅 H5 验证 → 补目标端真机回归 + 域名白名单 + 隐私弹窗（必须项），错误上报与弱网重试（增强项）。

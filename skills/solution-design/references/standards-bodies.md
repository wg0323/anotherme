# 标准组织与开源社区的权威边界及检索清单

> 本文件是 `solution-design` 技能「核心铁律一」「输出要求」中标准规范检索与权威边界的操作细则。
> 结论先行：标准规范与开源项目不是二选一——标准回答“协议/语义/互操作应该是什么”，开源回答“工程上怎么落地、哪个实现还活着”；冲突按问题类型裁决。

---

## 一、权威边界与冲突裁决

### 1.1 按问题类型定第一权威

| 要回答的问题 | 第一权威 | 证据形式 | 冲突时 |
| --- | --- | --- | --- |
| 协议语义、报文/数据格式、字段与错误码、认证授权流程、加密与安全要求、互操作性 | 标准组织现行规范 | RFC / BCP、W3C Recommendation、ECMA 标准、ISO/IEC 标准、OpenID Foundation Final Specification 等 | 标准是契约。开源实现与之不符 → 记录实现偏差、版本与规避方案（自补/换库/降级），不得用 Star 数或“大家都这么写”覆盖标准 |
| 选哪个库/框架/中间件、哪个版本、实际行为、维护状态 | 开源项目源码 + 官方文档 + Release / Issue | 源码与标签版本、Release Notes、Issue / PR、本地实测 | 以指定版本的源码与实测为准；方案中标注版本号 |
| 架构分层、代码组织、工程惯例、集成方式 | 成熟开源项目与官方工程指南 | 仓库结构、官方文档、生产案例 | 以项目约束、团队规模与验证结果为准；标准不规定内部结构 |
| 标准是否现行、是否被替代 | 标准组织官网文档状态 | RFC Editor info（Updated by / Obsoleted by / Errata）、W3C TR 状态、ISO 版次、OpenID 规范页 | 以官网为准；Internet-Draft / Working Draft / 社区草案只作趋势参考，不得写成“标准要求” |

**判断口诀**：先问“这是协议语义问题还是工程实现问题”。协议语义 → 标准优先；工程实现 → 开源与官方文档优先；两者都涉及 → 用标准定契约，用开源定落地，两条都写进方案。

### 1.2 常见冲突场景的处理

| 场景 | 处理 |
| --- | --- |
| 流行开源项目实现与现行标准不符 | 以标准为协议契约；核对是否 documented deviation、版本 bug 或扩展；方案写清「标准要求 X / 实现行为 Y / 规避或替换方案」，必要时本地测试验证 |
| 开源文档宣称支持某标准，但实际只实现草案或部分条款 | 以官方支持清单 + 源码/实测为准；标明实现的是草案还是正式规范及版本。例：OAuth 2.1 仍为 Internet-Draft 时，不能写成“已按 OAuth 2.1 RFC 实现” |
| 标准已过时 / 被更新 / 有 errata | 引用现行链：原 RFC + Updated by / Obsoleted by。例：RFC 6749 被 RFC 8252、RFC 8996、RFC 9700 更新，讲 OAuth 2.0 安全要求时须连同 RFC 9700（BCP 240）一起引用 |
| 标准未规定 / 无公开标准（如内部微服务拆分、目录结构） | 以成熟开源实践 + 官方文档为基线；方案里标注「无公开标准，按开源实践锚定」 |
| 标准条款是 SHOULD / MAY / OPTIONAL | `MUST` / `MUST NOT` 不得违反；偏离 `SHOULD` / `SHOULD NOT` 须写理由与风险；`MAY` 由场景决定，不得把可选写成强制，也不得把强制降为可选 |

### 1.3 文档状态速查

| 体系 | 现行 / 正式 | 草案 / 过程文档（不得当强制基线） | 核对位置 |
| --- | --- | --- | --- |
| IETF | Standards Track（Proposed Standard / Internet Standard）、BCP（Best Current Practice） | Internet-Draft、Experimental、Informational、Historic | RFC Editor info 页的 Status / Updated by / Obsoleted by / Errata |
| W3C | Recommendation（REC）；Candidate Recommendation（CR）为候选 | Working Draft（WD）、Editor's Draft、Note（非规范性） | `w3.org/TR` 规范页状态 |
| WHATWG | Living Standard（持续更新的事实标准） | — | `whatwg.org` |
| Ecma / TC39 | 正式发布的 Ecma 标准（如 ECMA-262 第 N 版） | TC39 Stage 0–3 提案（Stage 4 已完成，进入下一版标准） | `ecma-international.org`、`tc39.es` |
| OpenID Foundation | Final Specification | Implementer's Draft、Draft | `openid.net` 规范页 |
| ISO / IEC | 正式发布标准（带年份/版次，含 Amd、Cor） | 工作草案不公开 | `iso.org` 标准页 |
| JCP | Final Release、Maintenance Release | Early Draft、Public Review、Proposed Final Draft | `jcp.org` JSR 页 |
| CNCF 等基金会 | Graduated / Incubating 项目及其官方规范文档 | Sandbox 项目、项目博客/提案（非规范） | 项目官网、`cncf.io` |

---

## 二、标准组织与权威来源清单

> 用法：按领域找到入口 → 搜索现行规范 → 核对 1.3 的状态 → 按「组织 + 编号 + 标题 + 状态/版本 + 章节」记录。

### 2.1 互联网协议、Web、身份与安全

| 组织 / 入口 | 主要产出与代表规范 | 什么时候查 |
| --- | --- | --- |
| **IETF** — `ietf.org`；RFC：`rfc-editor.org`；进度：`datatracker.ietf.org` | RFC：HTTP（RFC 9110–9114）、OAuth 2.0（RFC 6749/6750，安全 BCP 为 RFC 9700）、JWT/JWS/JWE/JWK（RFC 7515–7519）、PKCE（RFC 7636）、Problem Details（RFC 9457）、Web Linking（RFC 8288）、Cookies（RFC 6265）、TLS/DNS/QUIC 等 | 协议语义、字段/错误码、认证授权流程、安全最佳实践、跨厂商互操作 |
| **W3C** — `w3.org` | CSS、SVG、WCAG、ARIA、WebAuthn（与 FIDO 合作）、CSP、Trace Context / Baggage、WebAssembly、Verifiable Credentials 等 | Web 平台标准、无障碍与国际化、浏览器安全策略、跨服务追踪上下文 |
| **WHATWG** — `whatwg.org` | Living Standards：HTML、DOM、Fetch、URL、Encoding、WebSockets、Console、Infra 等 | 浏览器实际行为；HTML/DOM/Fetch 等与 W3C 重叠时以 WHATWG Living Standard 核对 |
| **ECMA International / TC39** — `ecma-international.org`；`tc39.es` | ECMAScript（ECMA-262）、JSON（ECMA-404）、C# / CLI 等；TC39 proposals | JavaScript 语言语义、标准库、新语法可行性（Stage 3/4） |
| **OpenID Foundation** — `openid.net` | OpenID Connect Core / Discovery / RP-Initiated Logout、FAPI 1.0 / FAPI 2.0（2.0 于 2025-02 成为 Final Specification）等 | 在 OAuth 2.0 之上做身份认证、单点登录、金融级授权；OIDC 规范不在 IETF |
| **FIDO Alliance** — `fidoalliance.org` | FIDO2 / CTAP、Passkeys | 无密码登录、硬件安全密钥；WebAuthn 规范由 W3C 发布 |
| **OASIS Open** — `oasis-open.org` | SAML、XACML、MQTT、AMQP 1.0、OpenDocument、CSAF 等 | 企业身份联邦、消息协议、文档格式、安全通告交换 |
| **IANA** — `iana.org` | 协议参数注册表：媒体类型、端口、HTTP 状态码、JOSE/OAuth 参数、TLS 参数等 | 查字段枚举与注册值、确认扩展字段是否已注册 |
| **NIST** — `nist.gov` | SP 800-63 数字身份、SP 800-53 控制、FIPS 197/203/204/205 等 | 安全合规、密码算法选型、政府/金融项目基线（非互联网协议标准） |
| **OWASP** — `owasp.org` | ASVS、Top 10、Cheat Sheet Series、WSTG | 应用安全实践基线（社区共识，不是正式标准，与正式标准互补） |
| **Unicode Consortium** — `unicode.org` | Unicode Standard、UAX/UTS（编码、规范化、排序、分词、UTS #46 IDNA 等） | 字符编码、国际化、emoji、正则与排序、用户名/文本校验 |

### 2.2 语言、运行时与平台

| 组织 / 入口 | 主要产出 | 什么时候查 |
| --- | --- | --- |
| **JCP** — `jcp.org` | JSR（含 Java SE 伞形 JSR，如 JSR 400 → Java SE 25、JSR 401 → Java SE 26；组件 JSR 如 JSR 269 注解处理）；规范 + TCK | Java 平台规范与版本对应；具体特性提案走 OpenJDK JEP，企业 Java 规范看 Jakarta EE |
| **OpenJDK JEP** — `openjdk.org/jeps/0` | JEP（JDK Enhancement Proposal）及 Status | 查某语言特性/API 从哪个 JDK 版本开始可用、是 Preview 还是正式 |
| **Eclipse Foundation / Jakarta EE** — `jakarta.ee`；`eclipse.org`；`microprofile.io` | Jakarta EE 规范（Servlet、JPA、CDI、Bean Validation、REST 等）、MicroProfile、Adoptium | 企业 Java 规范与 `jakarta.*` 命名空间、应用服务器兼容性 |
| **Apache Software Foundation** — `apache.org` | 开源项目与部分格式规范（Avro、Parquet、Kafka 协议文档等） | 选型成熟组件、查项目维护状态；基金会本身不是标准组织，规范文本以项目页为准 |
| **PHP-FIG** — `php-fig.org` | PSR（PSR-4 自动加载、PSR-7 HTTP 消息、PSR-12 风格等） | PHP 生态互操作约定（社区事实标准） |
| **Python PEP** — `peps.python.org` | PEP（PEP 8、PEP 484、PEP 517/518 等） | Python 语言、打包与类型标注行为 |
| **Rust RFC / Reference** — `rust-lang.org`；`github.com/rust-lang/rfcs` | RFC 文档、Language Reference | Rust 语言语义与标准库能力边界 |
| **Go Spec / Proposals** — `go.dev/ref/spec`；`github.com/golang/proposal` | 语言规范、提案 | Go 语法语义、标准库与语言演进 |
| **Kotlin KEEP** — `kotlinlang.org`；`github.com/Kotlin/KEEP` | 语言参考与增强提案 | Kotlin 语言特性演进；Android 平台行为另查 AOSP/Android 文档 |
| **ISO/IEC JTC 1/SC 22** — `iso.org` | C（ISO/IEC 9899）、C++（ISO/IEC 14882）等 | C/C++ 语言标准语义（cppreference 只作文档，不替代标准） |

### 2.3 云原生、基础设施、API 与事件

| 组织 / 入口 | 主要产出 | 什么时候查 |
| --- | --- | --- |
| **CNCF** — `cncf.io` | 托管 Kubernetes、Prometheus、OpenTelemetry、Envoy、Helm、etcd、containerd、CoreDNS、Argo 等；项目成熟度 | 云原生组件选型与事实标准（K8s API、指标、可观测性、服务网格）；基金会不是正式标准机构 |
| **OCI** — `opencontainers.org` | 镜像规范（image-spec）、运行时规范（runtime-spec）、分发规范（distribution-spec） | 容器镜像/运行时互操作、自研容器工具 |
| **OpenSSF** — `openssf.org` | SLSA、Sigstore、Scorecard 等 | 供应链安全、构建来源证明、制品签名 |
| **OpenTelemetry** — `opentelemetry.io`（CNCF 项目） | API/SDK、Semantic Conventions、Collector 配置 | 链路追踪/指标/日志统一埋点与字段命名 |
| **OpenAPI Initiative** — `openapis.org`（Linux Foundation） | OpenAPI Specification | REST API 契约设计（Spring/Knife4j/springdoc 的规范源头） |
| **AsyncAPI Initiative** — `asyncapi.com`（Linux Foundation） | AsyncAPI Specification | 消息/事件驱动 API 契约（Kafka、RabbitMQ、MQTT 等） |
| **CloudEvents** — `cloudevents.io`（CNCF） | CloudEvents 规范及 SDK/绑定 | 跨系统事件格式互通 |
| **GraphQL Foundation** — `graphql.org`（Linux Foundation） | GraphQL 规范 | GraphQL 模式与执行语义 |
| **JSON Schema** — `json-schema.org` | JSON Schema 规范（2020-12 等） | 请求/响应/配置校验；OpenAPI 3.1 采用 JSON Schema 2020-12 |
| **SPIFFE/SPIRE** — `spiffe.io`（CNCF） | SPIFFE ID、SVID 工作负载身份规范 | 零信任工作负载身份、mTLS 身份签发 |
| **Bytecode Alliance** — `bytecodealliance.org` | WASI 系统接口规范、Wasmtime 等 | WebAssembly 服务端/插件系统；Wasm 核心规范由 W3C 发布 |
| **Linux Foundation 生态** — `linuxfoundation.org`；`openjsf.org`；`spdx.dev` | OpenJS Foundation（Node.js、Electron、ESLint 等）、SPDX 许可证标识等 | 查开源项目归属、许可证标识、JS 生态官方入口 |

### 2.4 国际基础与行业标准

| 组织 / 入口 | 主要产出 | 什么时候查 |
| --- | --- | --- |
| **ISO / IEC** — `iso.org`；`iec.ch` | ISO 8601 日期时间、ISO 3166 国家/地区代码、ISO 4217 货币代码、ISO/IEC 9075 SQL、ISO/IEC 27001/27002 安全治理、ISO/IEC 25010 质量模型等 | 跨系统数据格式、合规、质量/安全体系、SQL 基线（实际方言仍看数据库文档） |
| **IEEE** — `ieee.org` | IEEE 754 浮点、802.3 以太网、802.11 Wi-Fi、POSIX（与 The Open Group 合作） | 底层数值语义、网络/硬件协议 |
| **The Open Group** — `opengroup.org` | POSIX、UNIX 认证、TOGAF / ArchiMate | 可移植性、企业架构方法论 |
| **国家标准（中国）** — `openstd.samr.gov.cn` | GB 18030 编码、GB/T 2260 行政区划代码、GB/T 7408 日期时间等 | 国内合规、编码、政务/行业数据字典；推荐性国标（GB/T）按项目要求采用 |
| **HL7** — `hl7.org/fhir` | FHIR（医疗数据交换） | 医疗健康领域接口 |
| **EMVCo / PCI SSC** — `emvco.com`；`pcisecuritystandards.org` | EMV 支付规范/Tokenization；PCI DSS | 支付终端、卡数据合规 |
| **ISO 20022 / Berlin Group / Open Banking** — `iso20022.org`；`berlin-group.org`；`openbanking.org.uk` | 金融报文与开放银行 API 规范 | 银行/支付接口 |
| **3GPP** — `3gpp.org` | 3G/4G/5G 移动通信规范 | 移动通信相关（一般业务开发很少直接查） |
| **GS1** — `gs1.org` | 商品条码/GTIN、EPCIS 等 | 零售/供应链标识与数据交换 |
| **OGC** — `ogc.org` | 地理空间服务规范（WMS/WFS 等） | GIS/地图服务（GeoJSON 本身是 IETF RFC 7946） |

---

## 三、检索与引用方法

- **入口优先**：用 `site:` 限定官方域名或直达官网，如 `site:rfc-editor.org`、`site:datatracker.ietf.org`、`site:w3.org/TR`、`site:whatwg.org`、`site:openid.net`、`site:docs.oasis-open.org`、`site:iso.org`；不依赖搜索引擎自然排序与二手博客。
- **IETF 检索步骤**：关键词 + RFC → 打开 RFC Editor info 页 → 确认 Status、Updated by / Obsoleted by、Errata → 读正文相关章节与 Security Considerations → 引用。
- **引用格式**：
  - 标准：`组织 文档编号（状态/版本，年份）标题 §章节`，如 `RFC 9700 (BCP 240, Jan 2025) Best Current Practice for OAuth 2.0 Security §2.1`、`OpenID Connect Core 1.0 §3.1.3`。
  - 开源：项目名 + 仓库链接 + 版本/Release 日期 + Star/最近更新 + 引用的维度；实现细节写清版本号或 commit。
- **先验证再下结论**：标准条款与库实际行为不一致时，写最小可复现验证或查源码/Issue；禁止凭记忆补细节。

> 注意：MDN、cppreference、框架官方文档属于文档/工程资料，不等于标准原文；查协议语义与强制条款仍须回到标准组织规范。

---

## 四、示例：OAuth 2.0 该查什么（标准 + 开源双轨）

| 层 | 文档/项目 | 状态与说明 |
| --- | --- | --- |
| IETF 基础框架 | RFC 6749 OAuth 2.0 Authorization Framework；RFC 6750 Bearer Token Usage | Proposed Standard（2012-10）；RFC 6749 被 RFC 8252（原生应用）、RFC 8996（弃用 TLS 1.0/1.1）、RFC 9700 更新 |
| IETF 安全最佳实践 | RFC 9700 Best Current Practice for OAuth 2.0 Security（BCP 240，2025-01） | 更新 6749/6750/6819；要求授权服务器支持 PKCE、公共客户端必须用 PKCE、`redirect_uri` 精确匹配；资源所有者密码模式 MUST NOT 使用，隐式授权 SHOULD NOT 使用；建议发送方约束令牌（mTLS / DPoP） |
| IETF 扩展 | RFC 7636（PKCE）、RFC 8414（AS Metadata）、RFC 7662（Token Introspection）、RFC 7009（Revocation）、RFC 9126（PAR）、RFC 9449（DPoP）、RFC 8705（mTLS） | 按场景选读；逐个核对状态与更新链 |
| 身份层 | OpenID Connect Core 1.0（OpenID Foundation） | 构建在 OAuth 2.0 之上；做登录/身份认证时需同时看两套规范 |
| 发展中的草案 | OAuth 2.1（IETF Internet-Draft） | 引用前在 datatracker 核对是否已发布为 RFC；未发布时只能标为草案，不得写成现行标准 |
| 开源实现参考 | Spring Authorization Server、Keycloak 等 | 以官方文档支持清单 + 源码/实测确认实现了哪些 RFC/草案与版本；例如 Spring Authorization Server 官方概览列出的规范包含 OAuth 2.1（draft）、OIDC 1.0 与多项 RFC，选型时逐项核对 |

> 这个例子说明：标准是一组文档链，不是单篇 RFC。查 OAuth 2.0 时只看 RFC 6749 会漏掉 RFC 8252 / RFC 8996 / RFC 9700 的更新。

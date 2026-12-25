---
name: external-research
description: |
  外部信息检索规范：需要外部权威信息时，按“官方来源优先、官方不理想才降级参考辅助性博客”执行检索与引用；
  引用标准规范原文时核对现行状态与更新链。
  当用户查询或生成工具/命令行用法（kubectl、node/npm、docker 等）、版本兼容性与对应关系、
  配置项取值、依赖/平台 API 用法、报错排查、升级迁移、安全公告、规范标准原文时使用本技能。
  不适用于开源项目/成熟方案检索选型与业务流程行业基准调研（归 solution-design）。
---

# 外部信息检索规范

**需要外部权威信息时：先查官方来源；官方结果不理想时，才降级参考辅助性质的博客/社区文章。**

## 适用场景（包括但不限于）

- 工具/命令行用法与参数（kubectl、node/npm、docker、git、nginx 等）；
- 版本兼容性与对应关系（框架 ↔ 运行时/依赖的版本矩阵）；
- 配置项名称、取值与默认值；
- 依赖/类库/第三方平台 API 用法与行为语义；
- 报错排查（错误信息的官方解释、已知问题）；
- 版本升级与迁移（Breaking Changes、废弃 API 迁移指南）；
- 安全漏洞与修复版本（CVE、官方安全公告）；
- 规范/标准原文与官方推荐做法（IETF RFC/BCP、W3C/WHATWG、ECMA、ISO/IEC、OpenID Foundation、OASIS 等）；
- 开源协议条款原文。

## 来源优先级

1. **官方来源（第一优先）**：官网文档、官方仓库（README / Releases / Changelog / Wiki / Issue）、官方公告、标准组织官网发布的现行规范原文（IETF RFC/BCP、W3C/WHATWG、ECMA、ISO/IEC、OpenID Foundation、OASIS 等）；
2. **辅助资料（降级参考）**：官方来源不存在、未覆盖该问题或与所用版本不匹配时，才参考技术博客、社区文章等；只作参考线索，关键结论必须与官方来源交叉验证。

## 检索与引用要求

- 用 `site:` 限定官方域名（如 `site:kubernetes.io`），或直接访问已知官方文档地址，不依赖搜索引擎自然排序；
- 引用标准规范原文前核对文档状态与更新链：RFC 看 Status / Updated by / Obsoleted by / Errata（RFC Editor info 页），W3C 看 Recommendation / Candidate Recommendation / Working Draft 状态，Internet-Draft / Working Draft 只作趋势参考；
- 引用标准写明「组织 + 文档编号 + 标题 + 状态/版本 + 章节」；标准条款与实际实现行为冲突时分别记录，不混写；标准组织清单与「标准 vs 开源」权威边界见 `solution-design` 技能的 `references/standards-bodies.md`；
- 关键结论注明来源出处；官方来源与辅助资料冲突时，一律以官方为准；
- 业务流程与行业惯例检索的证据分层、领域入口与输出模板见 `solution-design` 技能的 `references/business-flow-research.md`。

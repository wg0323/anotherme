# 抓取前侦察

侦察用少量请求把"数据在哪、怎么分页、有没有登录墙"搞清楚，避免边写边试的盲抓。盲抓本身就会积累无效请求，是触发风控的常见原因。

## 固定顺序

1. 读 `robots.txt`：目标路径是否被 `Disallow`，`Crawl-delay` 有没有具体要求；
2. 读站点条款：ToS 是否允许自动化访问，是否限制登录后抓取；
3. 找官方渠道：开放 API、数据导出、RSS、公开数据集（对应 CRAWL-1）；
4. 判数据来源：页面是服务端渲染（HTML 里已有数据）还是前端请求接口（XHR / fetch 拿 JSON）；
5. 判分页机制：URL 参数、游标、无限滚动、点击加载更多；
6. 判登录墙与频控：未登录能否访问、有无"访问过于频繁"提示、验证码在什么条件下出现；
7. 产出接口清单。

前 3 步只读文档，不发业务请求；4–6 步用浏览器工具做少量真实浏览。

## 用浏览器工具做侦察

`chrome-devtools` 技能配合 MCP 适合这一步：打开目标页看 Network 面板，比读 HTML 更快定位真实数据接口。

| 要确认的事 | 做法 |
| --- | --- |
| 数据是否来自接口 | `list_network_requests` 过滤 `xhr` / `fetch`，看响应体是不是 JSON |
| 接口的完整参数 | `get_network_request` 看 URL、query、请求头、`Referer` |
| 分页字段是什么 | 翻到第 2 页，对比两次请求的参数差异 |
| 是否需要登录鉴权 | 对比登录前后的请求头，看 `Cookie` 或 `Authorization` 是否必需 |
| 页面结构的真实形态 | `take_snapshot` 取可访问性树，比解析 HTML 稳 |
| 频控提示长什么样 | 正常浏览时留意 toast、弹窗、429 响应 |

侦察阶段的请求量控制在个位数到几十次，属于人工浏览强度，不构成压力，但也计入计划卡的范围上限。

## 接口清单

侦察产出物是一张表，直接决定抓取代码怎么写：

```text
接口：GET /api/users?page=1&size=20
鉴权：Cookie 会话（需登录）
分页：page 从 1 递增，size 上限 50，响应含 totalPage
限流：响应头 X-RateLimit-Remaining，实测低于 100 时开始返回 429
字段：id / name / bio / avatar_url
用途：替代解析列表页 HTML
```

清单落到交付说明里，后面调试与复用都以此为准。

## 边界

- **侦察不等于抓取**：`chrome-devtools`、Playwright、Selenium 这类工具用于确认结构，不承担批量抓取。自动化浏览器特征（`navigator.webdriver`、CDP 连接痕迹）比 `requests` 明显得多，批量跑只会更快触发风控；
- 不在 `evaluate_script` 里写循环发请求，那是把浏览器当抓取器，与上一条同类；
- 侦察拿到的接口，抓取时仍按 `references/rate-control.md` 与 `references/session-pacing.md` 限速，不因为"是接口"就放宽；
- 侦察发现登录墙时回到 CRAWL-11 判断该不该抓，不直接拿账号试。

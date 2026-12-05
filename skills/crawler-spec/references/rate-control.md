# 请求节制与节奏控制

目标不是"骗过网站"，而是让流量接近一个克制的人类用户：总量少、节奏散、可识别、可停止。

本文件只管**请求级（L1）**：两次请求隔多久、按什么维度计数、失败后退多久。会话停顿（L2）与账号日预算（L3）见 `references/session-pacing.md`；只调本文件的参数不满足 CRAWL-12。

## 为什么禁止固定节奏

- 固定 `sleep(1)` 形成等间隔脉冲，是最容易被识别的机器特征之一；
- 固定节奏会与对方业务高峰叠加，把压力集中在同一时段；
- 真实访问间隔呈长尾分布（大量短间隔 + 少量长间隔），均匀随机只是下限，指数分布更接近。

最低做法：每次请求前 `time.sleep(random.uniform(1.0, 3.0))`。不用 `random.choice([1, 2, 3])` 这类固定档位，不"整点跑一轮"。以上是公开页面的 L1 档位；登录态用 8–20s，并在其上叠加会话停顿。

## 按域名限速，不按进程限速

- 限速维度是目标域名，不是本进程。多线程、多脚本、多机器抓同一站点时，必须共享同一份配额。
- 单机多脚本：限速器做成单例，按 host 分桶。
- 多机：令牌桶放进 Redis（Lua 脚本保证原子性），所有节点共用；节点数增加不改变总 QPS。
- 不同域名可并行，但全局并发设上限（默认 2–3），避免本机出口被整体限流。

## 令牌桶参数（并发 > 1 时使用）

| 参数 | 含义 | 保守取值 |
| --- | --- | --- |
| rate | 每秒补充令牌数 | 0.5 |
| capacity | 桶容量（允许的突发量） | 1–2 |
| 等待上限 | 单次排队最长时间 | 60s |

并发为 1 时不需要令牌桶，维护一个"下次可请求时间"变量即可，见 `references/crawl-engine.md` 的骨架。登录态取 `rate = 0.1`（10 秒一个），并发固定 1。

## 退避公式

- 有 `Retry-After`：严格按它等待，可加 0–10% 抖动，不能提前。值为 HTTP-date 时先用 `email.utils.parsedate_to_datetime` 换算成秒。
- 无 `Retry-After`：full jitter，`sleep = random.uniform(0, min(300, 30 * 2 ** attempt))`。
- 退避期间不发任何新请求，包括其他 URL。

## 减少请求量的手段（优先于提速）

- 条件请求：首次记录 `ETag` / `Last-Modified`，后续带 `If-None-Match` / `If-Modified-Since`，304 不传正文；
- 复用 `requests.Session()` 保持连接，减少握手；
- `Accept-Encoding: gzip, deflate`，装了 brotli 再加 `br`；
- 用 sitemap、列表页、站内搜索缩小范围，不遍历无意义链接；
- 能只抓列表页就不抓详情页，能取 JSON 接口就不解析 HTML；
- 本地缓存与去重，重复 URL 不再请求。

## 请求头模板

```python
headers = {
    "User-Agent": "my-crawler/1.0 (+https://example.com/about; contact@example.com)",
    "Accept": "text/html,application/xhtml+xml,application/json;q=0.9,*/*;q=0.8",
    "Accept-Language": "zh-CN,zh;q=0.9",
    "Accept-Encoding": "gzip, deflate",
}
```

- UA 用"产品名/版本 (+联系方式)"，与 HTTP 惯例一致，方便站点出问题时联系你而不是直接封；
- 被 UA 拦截时视为封禁信号，按 `block-signals.md` 处置，不靠轮换 UA 强行通过；
- 不伪造 `Referer` 链，不冒充 Googlebot / Bingbot 等搜索引擎爬虫。

## 反例

```python
# 固定节奏：等间隔脉冲
for url in urls:
    requests.get(url)
    time.sleep(1)

# 无限并发：瞬间打满对方
with ThreadPoolExecutor(max_workers=50) as pool:
    pool.map(fetch, urls)

# 重试风暴：失败后立刻重来
while True:
    if requests.get(url).status_code == 200:
        break
```

三种写法的共同问题是缺少"总量上限 + 时间分布 + 停止条件"，与限速参数调多少无关。

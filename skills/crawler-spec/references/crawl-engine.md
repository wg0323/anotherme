# 抓取工程结构与最小骨架

## 分层

```text
调度（URL 队列 + 硬上限）
  └─ 下载（限速 · 重试 · 熔断 · 原始响应落盘）
       └─ 解析（纯函数：bytes → 结构化数据，可重复执行）
            └─ 归一化与去重（URL / 内容哈希）
                 └─ 存储（文件 / 数据库）
```

- 下载层是唯一发请求的地方，限速、重试、熔断全部集中在这里；业务代码只调用 `fetch(url)`。
- 解析层不发起网络请求，输入原始字节、输出结构；页面改版时重跑解析，不用重抓。
- 原始响应先落盘再解析，解析失败可离线复算。

## 试爬流程（固定三步）

1. 抓 1 页：确认状态码、编码、关键字段选择器或 JSON 路径；
2. 抓 10 条：核对字段完整率、去重是否生效、翻页逻辑是否正确；
3. 放量到上限：过程中盯错误率，触发熔断即停。

任一步失败回到上一步，不跳步。

## 断点续爬

checkpoint 至少包含：已完成 URL 集合（或分页游标）、已抓数量、开始时间、配置哈希、最后成功时间。

- 用 SQLite 或 JSON Lines 追加写入，进程被杀也不丢；
- 启动时读 checkpoint，跳过已完成 URL；
- 配置变更（间隔、UA、范围）时记新版本，不混用旧进度。

## URL 归一化

去重前统一：小写 scheme 与 host、去默认端口、去 fragment、query 参数排序、去掉追踪参数（`utm_*`、`spm`、`from`）、相对路径转绝对、合并重复斜杠。

## 增量抓取

- 记录每个 URL 的 `last_seen` 与内容哈希；
- 内容哈希未变则跳过解析与入库；
- 有 `ETag` / `Last-Modified` 时用条件请求，304 直接跳过；
- 列表页按时间倒序抓取，连续 N 条已存在即停止。

## 指标与日志

每次运行输出一行汇总：请求总数、2xx/3xx/4xx/5xx 分布、重试次数、平均与 P95 响应时间、当前 QPS、去重命中数、停止原因。

## 最小骨架（Python）

```python
import gzip
import hashlib
import json
import random
import time
from pathlib import Path

import requests

GAP = (1.0, 3.0)      # 公开页面基础间隔；登录态改 (8.0, 20.0) 并叠加会话停顿
MAX_RETRY = 3
FAIL_LIMIT = 3        # 连续失败熔断


class Crawler:
    def __init__(self, ua: str, raw_dir: str = "data/raw"):
        self.session = requests.Session()
        self.session.headers.update({
            "User-Agent": ua,
            "Accept-Encoding": "gzip, deflate",
        })
        self.next_at = 0.0
        self.fails = 0
        self.raw_dir = Path(raw_dir)

    def _pace(self) -> None:
        now = time.monotonic()
        if self.next_at > now:
            time.sleep(self.next_at - now)
        self.next_at = time.monotonic() + random.uniform(*GAP)

    def _archive(self, url: str, body: bytes) -> None:
        digest = hashlib.sha256(body).hexdigest()[:16]
        self.raw_dir.mkdir(parents=True, exist_ok=True)
        with gzip.open(self.raw_dir / f"{digest}.html.gz", "wb") as fh:
            fh.write(body)
        meta = {"url": url, "sha256": digest, "fetched_at": time.time()}
        (self.raw_dir / f"{digest}.json").write_text(
            json.dumps(meta, ensure_ascii=False), encoding="utf-8"
        )

    def fetch(self, url: str) -> bytes:
        for attempt in range(MAX_RETRY + 1):
            self._pace()
            resp = self.session.get(url, timeout=(5, 15))

            if resp.status_code == 200:
                self.fails = 0
                self._archive(url, resp.content)
                return resp.content

            if resp.status_code in (429, 503):
                retry_after = resp.headers.get("Retry-After")
                if retry_after:
                    wait = float(retry_after) * random.uniform(1.0, 1.1)
                else:
                    wait = min(300.0, 30 * 2 ** attempt) * random.random()
                time.sleep(wait)
                continue

            self.fails += 1
            if resp.status_code in (401, 403, 451) or self.fails >= FAIL_LIMIT:
                raise RuntimeError(f"停止抓取：HTTP {resp.status_code} {url}")
            time.sleep(2 ** attempt * random.random())

        raise RuntimeError(f"重试耗尽：{url}")
```

这段骨架只覆盖"礼貌且可停止"的最小闭环，解析、去重、checkpoint 按上面的结构补。

注意事项：

- `Retry-After` 若是 HTTP-date，用 `email.utils.parsedate_to_datetime` 换算成秒；
- 并发 > 1 时把 `_pace` 换成按域名分桶的令牌桶，并加锁；
- 200 但结构校验失败时按软封禁处理，见 `references/block-signals.md`；
- 登录态抓取在 `_pace` 之上再套会话控制：由调度层调用 `session_length()` 与 `next_session_gap()`，见 `references/session-pacing.md`。

# 完整示例：读 `OrderServiceImpl#create`

示例只用方法签名与图表，不放 Java / SQL 源码；真实笔记里也建议这样，避免把代码整段搬进笔记。

## 1. 入口

| 项 | 值 |
| ---- | ---- |
| 入口 | `OrderServiceImpl#create(OrderCreateDTO)` |
| 触发方式 | 被 `OrderController#create` 调用，`POST /orders` |

## 2. 实际读过的文件

| 文件 | 看什么 |
| ---- | ---- |
| `OrderController#create` | 参数绑定、校验注解、响应包装 |
| `OrderServiceImpl#create` | 事务边界、分支、异常 |
| `StockService#deduct` 与其实现 | 是否同事务、扣减失败的语义 |
| `StockMapper.xml#deductStock` | UPDATE 条件与影响行数判断 |
| `OrderMapper.xml#insert` | 幂等键唯一索引、字段默认值 |
| `GlobalExceptionHandler` | `BusinessException` 如何转成响应 |

## 3. 参与者取舍

| 候选 | 决定 | 理由 |
| ---- | ---- | ---- |
| `OrderController` | 保留，作为发起方 | 图需要调用起点 |
| `OrderServiceImpl` | 保留 | 事务边界与分支都在这里 |
| `StockService` | 保留 | 跨模块调用，失败语义在此 |
| `StockMapper` | 折叠 | 只有一条 UPDATE，消息文字已表达 |
| `OrderMapper` | 保留 | 唯一索引兜底是图里信息量最大的一条 |
| `MySQL` | 保留 | 跨边界，影响行数决定走哪个分支 |
| Spring 事务代理、`AuthInterceptor` | 折叠 | 每次请求都发生，写进 Note 与「未体现的点」 |

最终 6 条 lifeline，未触发拆分。

## 4. 这段流程做了什么

```text
做什么：用户下单时先扣库存再落订单，库存不够就整单失败，不留半张订单。
入参：OrderCreateDTO —— 谁买（userId）、买什么（skuId）、买几件（qty）、本次请求编号（requestId，防重复提交）。
出参：成功返回订单号 orderId，由统一响应体包装；库存不足抛 BusinessException，调用方拿到 code=1001。
```

## 5. 成品图

```mermaid
sequenceDiagram
    autonumber
    participant C as OrderController
    participant S as OrderServiceImpl
    participant K as StockService
    participant M as OrderMapper
    participant D as MySQL

    C->>S: create(dto)
    Note over S: @Transactional 边界，从这里开始
    S->>K: deduct(skuId, qty)
    Note over K: 同事务传播（REQUIRED），内部经 StockMapper#deductStock 执行 UPDATE
    K->>D: UPDATE stock ... WHERE qty >= ?
    D-->>K: 影响行数 0 / 1
    alt 影响行数为 0（库存不足）
        Note over K,S: 抛 BusinessException，事务回滚，订单不落库
        S-->>C: 异常上抛
    else 扣减成功
        S->>M: insert(order)
        M->>D: INSERT INTO orders ...
        Note over M,D: 幂等键（user_id + sku_id + request_id）唯一索引兜底重复提交
        S-->>C: orderId
    end
```

## 6. 图中未体现的点

- 事务提交发生在图结束之后，`orderId` 返回时可能尚未落盘。
- `BusinessException` 由 `GlobalExceptionHandler` 转成 `code=1001` 的 200 响应。
- `AuthInterceptor` 与参数校验在 `create(dto)` 之前执行，失败不会进入 Service。

## 7. 如果入口是 Controller

入口标注改为 `OrderController#create` + `POST /orders`，发起方换成 HTTP 客户端或直接省略，其余不变。Controller 只做参数绑定与响应包装时，也可以折叠成一条 Note，仍从 Service 方法开始画。

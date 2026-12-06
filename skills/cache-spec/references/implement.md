# 实现骨架：CacheHelper、负缓存、单飞与测试清单

本文给可直接照抄的骨架，落地位置是 `backend-stack` 骨架里 framework 模块的 `cache/` 包。序列化统一 JSON，不使用 JDK 序列化。

## 一、CacheHelper 接口

```java
public interface CacheHelper {

    /** 未命中与负缓存命中都返回 null，业务统一按"不存在"处理 */
    <T> T get(String key, Class<T> type);

    /** TTL = baseTtl + 0~10% 随机增量，单次增量上限 5 分钟 */
    void put(String key, Object value, Duration baseTtl);

    /** 负缓存，TTL 30~60 秒随机 */
    void putNull(String key);

    /** 写路径成功后调用 */
    void evict(String key);
}
```

## 二、Redis 实现

```java
@Slf4j
@Component
@RequiredArgsConstructor
public class RedisCacheHelper implements CacheHelper {

    private static final String NULL_SENTINEL = "__NULL__";
    private static final double JITTER_RATIO = 0.10;
    private static final Duration JITTER_CAP = Duration.ofMinutes(5);
    private static final Duration NULL_TTL_MIN = Duration.ofSeconds(30);
    private static final Duration NULL_TTL_MAX = Duration.ofSeconds(60);

    private final StringRedisTemplate redis;
    private final ObjectMapper objectMapper;

    @Override
    public <T> T get(String key, Class<T> type) {
        String raw = redis.opsForValue().get(key);
        if (raw == null || NULL_SENTINEL.equals(raw)) {
            return null;
        }
        try {
            return objectMapper.readValue(raw, type);
        } catch (JsonProcessingException e) {
            log.warn("cache deserialize failed, key={}", key, e);
            redis.delete(key);   // 旧格式或脏数据直接清掉，回源重建
            return null;
        }
    }

    @Override
    public void put(String key, Object value, Duration baseTtl) {
        try {
            redis.opsForValue().set(key, objectMapper.writeValueAsString(value), withJitter(baseTtl));
        } catch (JsonProcessingException e) {
            throw new IllegalStateException("cache serialize failed: " + key, e);
        }
    }

    @Override
    public void putNull(String key) {
        redis.opsForValue().set(key, NULL_SENTINEL, randomBetween(NULL_TTL_MIN, NULL_TTL_MAX));
    }

    @Override
    public void evict(String key) {
        redis.delete(key);
    }

    private Duration withJitter(Duration baseTtl) {
        long base = baseTtl.toMillis();
        long jitter = (long) (base * ThreadLocalRandom.current().nextDouble(JITTER_RATIO));
        return Duration.ofMillis(base + Math.min(jitter, JITTER_CAP.toMillis()));
    }

    private Duration randomBetween(Duration min, Duration max) {
        long lower = min.toMillis();
        long upper = max.toMillis();
        return Duration.ofMillis(ThreadLocalRandom.current().nextLong(lower, upper + 1));
    }
}
```

要点：

- `StringRedisTemplate` 默认 String 序列化，值由 `ObjectMapper` 转 JSON；不要混用 JDK 序列化的 `RedisTemplate`。
- 脏数据（格式不匹配）读取时清除并回源，不抛异常打断业务。
- 哨兵值选业务不可能产生的字符串（如 `__NULL__`），类型转换后统一返回 null。

## 三、业务用法：查单条 + 负缓存 + 写后失效

```java
public UserVO getById(Long id) {
    if (id == null || id <= 0) {                       // CC-3 校验前置
        throw new BizException(ErrorCode.INVALID_PARAM);
    }
    String key = "app:user:detail:" + id;              // CC-5 key 规范
    UserVO cached = cacheHelper.get(key, UserVO.class);
    if (cached != null) {
        return cached;
    }
    User entity = userMapper.selectById(id);
    if (entity == null) {
        cacheHelper.putNull(key);                      // CC-2 负缓存
        return null;
    }
    UserVO vo = BeanUtils.toBean(entity, UserVO.class);
    cacheHelper.put(key, vo, Duration.ofMinutes(30));
    return vo;
}

@Transactional
public void update(UserDTO dto) {
    userMapper.updateById(toEntity(dto));              // CC-4 先写 DB
    Long id = dto.getId();
    TransactionSynchronizationManager.registerSynchronization(new TransactionSynchronization() {
        @Override
        public void afterCommit() {
            cacheHelper.evict("app:user:detail:" + id); // 提交后再删，避免并发读回填旧值
        }
    });
}
```

删除动作放在 `afterCommit`：事务提交前删缓存，可能被并发读把未提交前的旧值重新回填，导致脏数据活到 TTL 到期。

## 四、击穿单飞（条件启用，CC-6）

只对登记在热点清单的 key 启用；普通查询用上面的直查路径。

```java
public UserVO getHotById(Long id) {
    String key = "app:user:detail:" + id;
    UserVO cached = cacheHelper.get(key, UserVO.class);
    if (cached != null) {
        return cached;
    }
    RLock lock = redisson.getLock("lock:cache:rebuild:" + key);
    boolean locked = false;
    try {
        locked = lock.tryLock(200, 3000, TimeUnit.MILLISECONDS);
        if (!locked) {
            cached = cacheHelper.get(key, UserVO.class);   // 拿不到锁：再读一次
            if (cached != null) {
                return cached;
            }
            throw new BizException(ErrorCode.SYSTEM_BUSY); // 仍为空则快速失败，不叠加回源
        }
        cached = cacheHelper.get(key, UserVO.class);       // 双重检查
        if (cached != null) {
            return cached;
        }
        User entity = userMapper.selectById(id);
        if (entity == null) {
            cacheHelper.putNull(key);
            return null;
        }
        UserVO vo = BeanUtils.toBean(entity, UserVO.class);
        cacheHelper.put(key, vo, Duration.ofMinutes(30));
        return vo;
    } catch (InterruptedException e) {
        Thread.currentThread().interrupt();
        throw new BizException(ErrorCode.SYSTEM_BUSY);
    } finally {
        if (locked && lock.isHeldByCurrentThread()) {
            lock.unlock();
        }
    }
}
```

多实例部署时单机锁无效，必须用 Redisson 分布式锁；锁的等待与租期都要设上限，避免请求堆积。

## 五、测试用例清单

| 用例 | 预期 |
| --- | --- |
| 并发 100 请求同一不存在 ID | DB 只查 1 次（负缓存生效）；60 秒后可重新查询 |
| 新增后立即按 ID 查询 | 命中新数据，负缓存已被删除 |
| 写 1000 个相同基础 TTL 的 key，读 `PTTL` | 过期时间有随机差异，且不超过基础 TTL + 5 分钟 |
| 非法 ID（负数、超长、非数字） | 不进缓存、不产生 Redis 键 |
| 旧格式或脏数据 | 读取时清除并回源，不抛异常 |
| Redis 停机或超时 | 按降级配置执行，无无限重试、无请求堆积 |
| 热点 key 并发失效（启用单飞） | 回源只有 1 次，其余请求等待或快速失败 |

测试范围与执行方式按 `test-execution`，交付证据按 `code-gate`。

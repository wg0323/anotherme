# 认证骨架：Spring Security 6 + JWT（jjwt）

选型级接线：过滤器链、token 结构、Redis 键。分层写法（接口+实现、异常、日志）按 `springboot-spec`，安全基线（水平越权、注入、脱敏、限流）按 `springboot-spec` 的 `references/security.md`，本文不重复。

## 一、依赖与位置

| 依赖 | 作用域 | 位置 |
| --- | --- | --- |
| `spring-boot-starter-security`（BOM 6.5.11） | compile | framework |
| `jjwt-api` 0.13.0 | compile | framework |
| `jjwt-impl` 0.13.0 | runtime | framework |
| `jjwt-jackson` 0.13.0 | runtime | framework |
| Redisson（已在栈内） | compile | framework，用于 token 撤销 |

## 二、过滤器链

顺序：CORS（前后端分离且未走网关时再加）→ `JwtAuthenticationFilter`（`OncePerRequestFilter`，放在 `UsernamePasswordAuthenticationFilter` 之前）→ `AuthorizationFilter`。

放行清单只含认证入口与文档：`/auth/login`、`/auth/refresh`、`/doc.html`、`/webjars/**`、`/v3/api-docs/**`；其余一律 `authenticated()`。上生产时 `knife4j.production=true`，或把文档路径从放行清单移除。

```java
@Configuration
@EnableWebSecurity
@RequiredArgsConstructor
public class SecurityConfig {

    private final JwtAuthenticationFilter jwtAuthenticationFilter;
    private final RestAuthenticationEntryPoint authenticationEntryPoint;
    private final RestAccessDeniedHandler accessDeniedHandler;

    @Bean
    public SecurityFilterChain securityFilterChain(HttpSecurity http) throws Exception {
        http.csrf(AbstractHttpConfigurer::disable)   // 无状态 Token 在 Header，天然免疫 CSRF
                .sessionManagement(s -> s.sessionCreationPolicy(SessionCreationPolicy.STATELESS))
                .authorizeHttpRequests(auth -> auth
                        .requestMatchers("/auth/login", "/auth/refresh",
                                "/doc.html", "/webjars/**", "/v3/api-docs/**").permitAll()
                        .anyRequest().authenticated())
                .exceptionHandling(e -> e
                        .authenticationEntryPoint(authenticationEntryPoint)
                        .accessDeniedHandler(accessDeniedHandler))
                .addFilterBefore(jwtAuthenticationFilter, UsernamePasswordAuthenticationFilter.class);
        return http.build();
    }

    @Bean
    public PasswordEncoder passwordEncoder() {
        return new BCryptPasswordEncoder();
    }
}
```

`RestAuthenticationEntryPoint` 与 `RestAccessDeniedHandler` 输出统一 `Result` JSON（401/403），不返回 HTML 错误页。

## 三、Token 设计

| 项 | 约定 |
| --- | --- |
| access token | 15~30 分钟；claims：`sub`（userId）、`jti`、`typ=access`、`iat`、`exp` |
| refresh token | 7 天；`typ=refresh`；只存 Redis，不放进响应体之外的任何地方 |
| 签名 | HS256，密钥从 `app.jwt.secret` 读取，不少于 32 字节，启动时校验长度 |
| payload | 不放密码、手机号等敏感信息（JWT 可解码）；角色权限按短 TTL 或查库获取 |

```java
@Component
public class JwtTokenProvider {

    private final SecretKey key;
    private final Duration accessTtl;

    public JwtTokenProvider(@Value("${app.jwt.secret}") String secret,
                            @Value("${app.jwt.access-ttl:PT30M}") Duration accessTtl) {
        this.key = Keys.hmacShaKeyFor(secret.getBytes(StandardCharsets.UTF_8));
        this.accessTtl = accessTtl;
    }

    public String createAccessToken(Long userId) {
        Instant now = Instant.now();
        return Jwts.builder()
                .subject(String.valueOf(userId))
                .id(UUID.randomUUID().toString())
                .claim("typ", "access")
                .issuedAt(Date.from(now))
                .expiration(Date.from(now.plus(accessTtl)))
                .signWith(key, Jwts.SIG.HS256)
                .compact();
    }

    public Claims parse(String token) {
        return Jwts.parser().verifyWith(key).build()
                .parseSignedClaims(token).getPayload();
    }
}
```

过滤器只做三件事：取 Bearer、验签过期、查黑名单后写入 `SecurityContext`；非法 token 清空上下文并放行到 entryPoint，由它统一输出 401。

```java
@Override
protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response,
                                FilterChain chain) throws ServletException, IOException {
    String token = resolveBearer(request);
    if (token != null && SecurityContextHolder.getContext().getAuthentication() == null) {
        try {
            Claims claims = tokenProvider.parse(token);
            if (!tokenBlacklist.isBlacklisted(claims.getId())) {
                var authentication = new UsernamePasswordAuthenticationToken(
                        Long.valueOf(claims.getSubject()), null, List.of());
                SecurityContextHolder.getContext().setAuthentication(authentication);
            }
        } catch (JwtException | IllegalArgumentException e) {
            SecurityContextHolder.clearContext();
        }
    }
    chain.doFilter(request, response);
}
```

## 四、Redis 键与撤销

| 键 | TTL | 用途 |
| --- | --- | --- |
| `auth:refresh:{userId}:{jti}` | 7 天 | refresh token 白名单；登出、改密、踢端时删除 |
| `auth:blacklist:{jti}` | access token 剩余有效期 | 登出或踢下线后让 access 立即失效 |

- 校验顺序：本地验签与过期 → 黑名单查询 → 放行。黑名单查询失败快速失败（503/401），不降级放行，与 SB-16 的 Redis 快速失败口径一致。
- 多端登录：refresh 键按 `jti` 多条并存，踢单端删对应键；踢全部按前缀 `SCAN` 删除，禁止 `KEYS *`。
- 登出：删 refresh 键 + 写 access 黑名单，两步都要落 Redis。

## 五、CurrentUserProvider

接口放 `framework/security`，从 `SecurityContextHolder` 取 principal：

```java
public interface CurrentUserProvider {
    Long getUserId();        // 未登录返回 null
    Long requireUserId();    // 未登录抛 401 业务异常
}
```

服务层与幂等切面统一经它取 `userId`（SB-16），禁止从请求头、参数或客户端自报字段获取。

## 六、禁止项

- 手写拦截器、自定义注解或自研加密实现鉴权；认证入口之外不新增第二套 token 校验逻辑。
- 把 token、密码写入日志或在接口中返回给未认证请求。
- 用 `HttpSession`、`spring-session` 承载登录态。
- access token 有效期超过 30 分钟或设置永不过期。

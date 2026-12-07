# 对象转换（BeanCopy）

一句话口径：**工具分层，按复杂度选，不搞一刀切**。同名简单拷贝统一走 `BeanUtils.toBean`（运行时反射，一行完成）；字段名不一致、多源合并、需要 ignore 或自定义类型转换时用 MapStruct（编译期生成，类型安全）；复杂组装写显式代码，不堆注解表达式。

适用 SpringBoot 2.x/3.x 两档：MapStruct 1.6.3 与 Hutool 5.8.x 均兼容 JDK 8+，写法不分档。版本归属见 `backend-stack` 的 `references/versions.md`。

## 一、选型决策表

| 场景 | 使用方式 | 原因 |
| --- | --- | --- |
| 同名字段简单拷贝（DTO→Entity、Entity→VO、集合批量转换） | `BeanUtils.toBean(...)` | 零配置，一行完成 |
| 多源参数合并、字段名不一致、需要 `@Mapping(ignore)`、自定义类型转换 | MapStruct `@Mapper` 接口 | 编译期生成实现，字段对不上编译期报错 |
| 同类型对象复制并清空主键（按模板生成新记录） | `ObjectUtils.cloneIgnoreId(...)` | 深拷贝语义，主键置空 |
| Entity→Entity 且源对象属性很多、只需拷贝部分字段 | 手写 setter，明确拒绝 MapStruct | 避免嵌套属性被意外整体复制 |
| 多源 + 需要查库/拼装的业务逻辑 | `default` 方法 + `BeanUtils.toBean` 打底 | 显式代码可读可控 |

判定顺序：先看能不能一行 `toBean` 解决，能解决就不建转换器。出现上表第二行的任一情形才建 MapStruct 接口，全部放该模块的 `converter` 包，命名 `{实体名}Converter`。

## 二、统一工具类 BeanUtils

框架层提供、业务层直接调用，不在业务代码里重复封装。包名固定单数 `util`：单模块工程放根包 `util`，多模块骨架放 `{app}-common` 的 `util` 包（模块划分见 `backend-stack`）；类名保持复数后缀（`BeanUtils`、`ObjectUtils`），包名不随之写成 `utils`。

```java
import cn.hutool.core.bean.BeanUtil;
import cn.hutool.core.bean.copier.CopyOptions;

import java.util.ArrayList;
import java.util.List;
import java.util.function.Consumer;

public final class BeanUtils {

    private BeanUtils() {
    }

    public static <T> T toBean(Object source, Class<T> targetClass) {
        return BeanUtil.toBean(source, targetClass);            // 底层 Hutool BeanUtil
    }

    /** 拷贝后补字段，省掉中间变量 */
    public static <T> T toBean(Object source, Class<T> targetClass, Consumer<T> peek) {
        T target = BeanUtil.toBean(source, targetClass);
        if (target != null && peek != null) {
            peek.accept(target);
        }
        return target;
    }

    public static <T> List<T> toBean(List<?> source, Class<T> targetType) {
        return toBean(source, targetType, null);
    }

    public static <T> List<T> toBean(List<?> source, Class<T> targetType, Consumer<T> peek) {
        if (source == null || source.isEmpty()) {
            return new ArrayList<>();
        }
        List<T> list = new ArrayList<>(source.size());
        for (Object item : source) {
            T target = toBean(item, targetType, peek);
            if (target != null) {
                list.add(target);
            }
        }
        return list;
    }

    /**
     * 显式声明 null 也覆盖目标。
     * 不要写成 Hutool 的 copyProperties(source, target, false)：那个布尔参数是 ignoreCase（忽略大小写），
     * 不是 ignoreNullValue，注释写错会误导后来人。
     */
    public static void copyProperties(Object source, Object target) {
        if (source == null || target == null) {
            return;
        }
        BeanUtil.copyProperties(source, target, CopyOptions.create().setIgnoreNullValue(false));
    }
}
```

要点：

- **禁止直接调用 `org.springframework.beans.BeanUtils`**：本栈统一走自有 `BeanUtils`。两套工具同时存在时 null 覆盖行为不一致，会出现"有的字段被清空、有的没被清空"，排查成本高于收益。
- 分页转换用 MyBatis-Plus 自带的 `IPage.convert`，不为分页另写转换方法：`page.convert(entity -> BeanUtils.toBean(entity, UserVO.class))`。项目自封装了 `PageResult` 的，在 `BeanUtils` 加一个 `toBean(PageResult, Class, Consumer)` 重载：list 批量转换、total 原样透传。
- `BeanUtil.toBean` 要求目标类可实例化（无参构造 + setter）。`@Builder`、`@Value`、record 目标没有 setter，改走 MapStruct 的构造器/Builder 映射。
- 同名但类型不同（`Date` ↔ `LocalDateTime`、枚举 ↔ 整型、`Long` ↔ `String`）不抛异常、不打日志，直接跳过。这类字段必须经 `peek`、`default` 方法或 MapStruct `@Mapping` 显式转换，转换后逐字段核对。

### 同类型复制并清空主键

```java
import cn.hutool.core.util.ObjectUtil;
import cn.hutool.core.util.ReflectUtil;

import java.lang.reflect.Field;
import java.util.function.Consumer;

public final class ObjectUtils {

    private ObjectUtils() {
    }

    /** 克隆并清空主键 id，用于按模板/存量记录生成新记录 */
    public static <T> T cloneIgnoreId(T object, Consumer<T> peek) {
        if (object == null) {
            return null;
        }
        T result = ObjectUtil.clone(object);              // 非 Cloneable 对象走序列化式深拷贝
        Field field = ReflectUtil.getField(object.getClass(), "id");
        if (field != null) {
            ReflectUtil.setFieldValue(result, field, null);
        }
        if (peek != null) {
            peek.accept(result);
        }
        return result;
    }
}
```

前提与边界：

- `ObjectUtil.clone` 对实现 `Cloneable` 的对象走 `clone()`，其余走序列化深拷贝，**要求实体实现 `Serializable`**，否则抛 `UtilException`。
- 主键字段名固定 `id`（SB-14 已强制 `Long id`）；字段找不到时跳过，不误清其他字段。
- 序列化深拷贝有开销，只用于"复制模板"这类低频操作，不进热点路径。

## 三、DTO → Entity：简单场景用 BeanUtils

```java
public Long createUser(UserCreateDTO createDTO) {
    User user = BeanUtils.toBean(createDTO, User.class);
    user.setStatus(CommonStatusEnum.ENABLE.getStatus());
    user.setPassword(encodePassword(createDTO.getPassword()));   // 敏感字段拷贝后显式重新赋值
    userMapper.insert(user);
    return user.getId();
}

public void updateUser(UserUpdateDTO updateDTO) {
    updateDTO.setPassword(null);                                  // 先置 null，再 toBean 即"该字段不更新"
    User updateObj = BeanUtils.toBean(updateDTO, User.class);
    userMapper.updateById(updateObj);
}
```

- 拷贝后用 setter 覆盖敏感/计算字段；密码等敏感字段禁止依赖 ignore 配置，漏一条配置就是明文入库或泄露。
- "部分字段不更新"靠先把源字段置 null（`copyProperties` 显式 `setIgnoreNullValue(false)`，null 会覆盖目标），不写一堆 ignore 配置。
- 该技巧依赖 MyBatis-Plus 默认的 `NOT_NULL` 更新策略（`update-strategy` 未显式改成 `ALWAYS`）；改成 `ALWAYS` 后置 null 会把库里的值清空。

## 四、DTO → Entity：复杂多源用 MapStruct

满足任一条件才引入：字段名不一致、多源参数合并、需要 `@Mapping(ignore)`、需要自定义类型转换。接口统一放 `converter` 包，以静态 `INSTANCE` 暴露，不注册成 Spring Bean。

### 依赖与编译配置（一次配好）

```xml
<properties>
  <mapstruct.version>1.6.3</mapstruct.version>
  <hutool.version>5.8.48</hutool.version>
  <lombok-mapstruct-binding.version>0.2.0</lombok-mapstruct-binding.version>
</properties>

<dependency>
  <groupId>org.mapstruct</groupId>
  <artifactId>mapstruct</artifactId>
  <version>${mapstruct.version}</version>
</dependency>

<dependency>
  <groupId>cn.hutool</groupId>
  <artifactId>hutool-core</artifactId>
  <version>${hutool.version}</version>
</dependency>

<plugin>
  <groupId>org.apache.maven.plugins</groupId>
  <artifactId>maven-compiler-plugin</artifactId>
  <configuration>
    <annotationProcessorPaths>
      <path>
        <groupId>org.projectlombok</groupId>
        <artifactId>lombok</artifactId>
        <version>${lombok.version}</version>
      </path>
      <path>
        <groupId>org.projectlombok</groupId>
        <artifactId>lombok-mapstruct-binding</artifactId>
        <version>${lombok-mapstruct-binding.version}</version>
      </path>
      <path>
        <groupId>org.mapstruct</groupId>
        <artifactId>mapstruct-processor</artifactId>
        <version>${mapstruct.version}</version>
      </path>
    </annotationProcessorPaths>
  </configuration>
</plugin>
```

- 三件套缺一不可、顺序固定：lombok → lombok-mapstruct-binding → mapstruct-processor。缺 binding 时 Lombok 生成的 getter/setter 对 MapStruct 不可见，生成的实现类里全是空赋值，且不报错。
- `${lombok.version}` 由 `spring-boot-dependencies` 提供，不另写版本。
- `mapstruct-processor` 只进 `annotationProcessorPaths`，不声明为普通依赖。

### 多源转换示例

```java
import org.mapstruct.Mapper;
import org.mapstruct.Mapping;
import org.mapstruct.factory.Mappers;

@Mapper
public interface OrderConverter {

    OrderConverter INSTANCE = Mappers.getMapper(OrderConverter.class);

    @Mapping(target = "id", ignore = true)
    @Mapping(source = "createDTO.couponId", target = "couponId")
    @Mapping(source = "createDTO.remark", target = "userRemark")
    @Mapping(target = "remark", ignore = true)
    @Mapping(source = "calculateRespBO.price.totalPrice", target = "totalPrice")
    @Mapping(source = "calculateRespBO.price.payPrice", target = "payPrice")
    Order convert(Long userId, OrderCreateDTO createDTO, PriceCalculateRespBO calculateRespBO);
}
```

方法参数名就是 `source` 里引用的前缀。可用能力：

- 多源参数与嵌套属性：`source = "参数名.属性.嵌套属性"`。
- `@Mapping(ignore = true)` 排除字段；多个 `@Mapping` 直接重复标注，或用 `@Mappings` 聚合。
- `@Mapper(uses = {XxxConverter.class})` 复用其他转换器；`@MappingTarget` 更新已有对象；`@Named` + `qualifiedByName` 自定义类型转换。
- 生成实现类在 `target/generated-sources/annotations`，不手写、不进版本库。

两个高频坑：

- `@Mapper` 是 `org.mapstruct.Mapper`，与本栈 MyBatis 的 `org.apache.ibatis.annotations.Mapper` 同名。converter 接口只允许前者；同一类必须同时标注时写全限定名。
- 类型对不上时 MapStruct 直接编译报错，这是特性不是障碍。不要用 `@Mapping(expression = "java(...)")` 救火，转换逻辑写进 `default` 方法。

## 五、Entity → Entity：三种策略

### 1）复制并清空主键

`ObjectUtils.cloneIgnoreId(template, copy -> copy.setName(template.getName() + "（副本）"))`，实现与前提见第二节。

### 2）跨实体部分字段组装

字段来自不同实体、需要默认值或状态初始化时，显式 setter，不建转换器：

```java
public static Coupon convert(CouponTemplate template, Long userId) {
    Coupon coupon = new Coupon();
    coupon.setTemplateId(template.getId());
    coupon.setName(template.getName());
    coupon.setTakeType(template.getTakeType());
    coupon.setUsePrice(template.getUsePrice());
    coupon.setStatus(CouponStatusEnum.UNUSED.getStatus());
    coupon.setUserId(userId);
    return coupon;
}
```

### 3）大对象只拷贝指定字段——明确拒绝 MapStruct

源对象属性很多、目标只要其中一部分时，**手写 setter 是要求，不是退让**。`toBean` 或 MapStruct 的整对象映射会把 `id`、`createTime`、`deleted`、嵌套对象一并带过去，产生"意想不到的赋值"：

```java
// 复制任务实例：只搬业务字段，主键 / 时间戳 / 状态字段保持目标对象自己的值
public void copyTo(Task parentTask, Task childTask) {
    childTask.setName(parentTask.getName());
    childTask.setDescription(parentTask.getDescription());
}
```

## 六、Entity → VO：BeanUtils 打底 + default 方法补齐

MapStruct 接口内用 `default` 方法写"打底 + 补字段"的组合逻辑，不写 `expression`：

```java
@Mapper
public interface UserConverter {

    UserConverter INSTANCE = Mappers.getMapper(UserConverter.class);

    default UserVO convert(User user, Dept dept) {
        UserVO vo = BeanUtils.toBean(user, UserVO.class);
        if (dept != null) {
            vo.setDeptName(dept.getName());
        }
        return vo;
    }

    default List<UserVO> convertList(List<User> users, Map<Long, Dept> deptMap) {
        return BeanUtils.toBean(users, UserVO.class, vo -> {
            Dept dept = deptMap.get(vo.getDeptId());
            if (dept != null) {
                vo.setDeptName(dept.getName());
            }
        });
    }
}
```

约定：

- 纯同名拷贝不进 `converter`：调用处 `BeanUtils.toBean(entity, UserVO.class)` 一行即可；MapStruct 接口只承载非等价映射与多源组装。
- 复杂逻辑放 `default` 方法；全库不使用 `expression = "java(...)"`。
- Convert 接口不注入 Spring 服务：MapStruct 实例是 `Mappers.getMapper` 出来的静态单例，拿不到容器依赖。查库数据由调用方查好、经参数传入。

## 七、反模式清单

- 所有转换一律 MapStruct：简单 DTO↔Entity 也建接口，接口数量爆炸。
- 用 `@Mapping(expression = "java(...)")` 堆逻辑：编译期黑盒，排错靠读生成代码。
- 用 `copyProperties` 做"部分字段更新"：先置源字段 null 再 `toBean`，意图更直白。
- 在 Convert 接口注入 Spring 服务或 Mapper：静态单例拿不到容器依赖，等于把业务逻辑塞进转换器。
- 敏感字段依赖 ignore 配置：拷贝后必须显式清空或重新赋值。
- 直接使用 `org.springframework.beans.BeanUtils` 或引入 `commons-beanutils`：与自有 `BeanUtils` 语义不一致，后者无使用场景。
- 同名全量字段连续逐行 `setXxx(getXxx())`：应一行 `toBean`；有选择、有计算、有脱敏的显式 setter 不在此列。
- 对 Entity→Entity 大对象用 `toBean`/MapStruct 整体映射：嵌套属性与审计字段被意外复制。

## 八、交付前自检

1. 简单同名拷贝一行 `BeanUtils.toBean` 完成，没有多出来的转换类。
2. `converter` 包里只有 MapStruct `@Mapper` 接口，import 的是 `org.mapstruct.Mapper`。
3. `pom.xml` 的 `annotationProcessorPaths` 三件套齐全，顺序为 lombok → lombok-mapstruct-binding → mapstruct-processor。
4. Entity→Entity 大对象为手写 setter，只对目标需要的字段赋值。
5. 部分字段更新走"源字段置 null + toBean"，没有堆 ignore 配置。
6. 敏感字段在拷贝后被显式覆盖或清空。
7. 工程未引入 `commons-beanutils`，业务代码未直接调用 `org.springframework.beans.BeanUtils`。

package com.fresh.service.impl;

import com.baomidou.mybatisplus.core.MybatisConfiguration;
import com.baomidou.mybatisplus.core.conditions.query.LambdaQueryWrapper;
import com.baomidou.mybatisplus.core.metadata.TableInfoHelper;
import com.baomidou.mybatisplus.core.toolkit.GlobalConfigUtils;
import com.fresh.common.SqlLikeUtil;
import com.fresh.entity.Dish;
import com.fresh.mapper.DishMapper;
import com.fresh.service.RecommendService;
import com.fresh.service.SeckillSessionResolver;
import org.apache.ibatis.builder.MapperBuilderAssistant;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.test.util.ReflectionTestUtils;

import java.math.BigDecimal;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

import static org.junit.jupiter.api.Assertions.assertDoesNotThrow;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

/**
 * P11-35 搜索 LIKE 元字符转义单测（C 端 {@code DishServiceImpl#likeSearch} + 商家端 {@code MerchantDishServiceImpl#list}）。
 *
 * <p><b>要钉的事</b>：用户输入 {@code %} / {@code _} / {@code \} 必须按<b>字面</b>参与 LIKE 匹配。
 * 修复前 {@code GET /api/dishes?keyword=%} 实测返回全库 28 条（{@code name LIKE '%%%'}），
 * {@code keyword=100%} 命中凡名含 {@code 100} 的商品——这不是 SQL 注入（值全程走 {@code #{}} 绑定），
 * 是检索语义被用户输入改写为通配。</p>
 *
 * <p><b>证明方式：不重抄条件，拿生产代码真渲染出的那段 SQL 在内存表上求值。</b>
 * mapper 是 mock，但 {@code selectList} 的应答不是固定列表——它把生产代码交进来的 wrapper 的
 * {@code getSqlSegment()} 与 {@code getParamNameValuePairs()} 解析出来，用本类实现的
 * MySQL LIKE 语义（{@code %} 任意串 / {@code _} 单字符 / {@code \} 转义）逐行求值。
 * 于是断言对象是「真正会发给数据库的模式串」而不是「测试里另写一遍的期望串」：生产代码若退回
 * {@code like(column, kw)}，本类的模式串解析会拿到 {@code %%} 这种原样通配值，用例自然红。</p>
 *
 * <p><b>「转义后的 kw 真的传给了 mapper」怎么证</b>：每条用例都从
 * {@code getParamNameValuePairs()} 反查实际参数值（不是只 verify 方法被调用过），
 * {@link #C端通配符关键词_转义后的值真的进了参数表()} 直接断言参数值逐字为 {@code \%} / {@code \_} / {@code \\}。</p>
 *
 * <p><b>回归两组</b>：正常关键词（{@code 肉}）的命中集合与「独立算出的朴素 contains」逐条一致——防过度转义
 * 把正常召回打掉；空白关键词仍是全量——防 {@code !kw.isEmpty()} 条件位写错。</p>
 *
 * <p><b>本类测不成什么（免得留假收据）</b>：MySQL 对 {@code CONCAT('%', ?, '%')} 的真实执行计划与排序，
 * 以及连接级 {@code sql_mode} 是否含 {@code NO_BACKSLASH_ESCAPES}（那会让本转义失效，现网 my.ini 实测不含）。
 * 这两件事由 {@code GET /api/dishes?keyword=...} 的接口验收收口。</p>
 */
class LikeEscapeTest {

    /** 生产渲染出的 LIKE 子句（apply 形态）：{@code name LIKE CONCAT('%', #{ew.paramNameValuePairs.MPGENVALn}, '%')} */
    private static final Pattern CONCAT_LIKE = Pattern.compile(
            "name\\s+LIKE\\s+CONCAT\\('(?:%|\\\\%)',\\s*#\\{(?:ew\\.)?paramNameValuePairs\\.(\\w+)},\\s*'(?:%|\\\\%)'\\)",
            Pattern.CASE_INSENSITIVE);

    /** MP 原生 like() 的渲染形态：{@code name LIKE #{ew.paramNameValuePairs.MPGENVALn}}（参数值自带 %...%） */
    private static final Pattern PLAIN_LIKE = Pattern.compile(
            "name\\s+LIKE\\s*#\\{(?:ew\\.)?paramNameValuePairs\\.(\\w+)}",
            Pattern.CASE_INSENSITIVE);

    private static final String BACKSLASH = "\\";

    private final DishMapper dishMapper = mock(DishMapper.class);
    private final RecommendService recommendService = mock(RecommendService.class);
    private final SeckillSessionResolver resolver = mock(SeckillSessionResolver.class);

    private DishServiceImpl dishService;
    private MerchantDishServiceImpl merchantDishService;

    /** 当前用例的「内存表」内容 */
    private List<Dish> table = List.of();
    /** 生产代码交进 mapper 的 wrapper（C 端 likeSearch 或商家端 list） */
    private LambdaQueryWrapper<Dish> lastWrapper;

    /**
     * LambdaQueryWrapper 的列名解析依赖实体 TableInfo（生产由 MP 启动扫 mapper 时装配），
     * 本测试不起容器也不连库，故按 MP 官方入口手工灌一次内存缓存（形态照 DishSeckillFilterTest）。
     */
    @BeforeAll
    static void primeMybatisPlusColumnCache() {
        MybatisConfiguration configuration = new MybatisConfiguration();
        GlobalConfigUtils.setGlobalConfig(configuration, GlobalConfigUtils.defaults());
        MapperBuilderAssistant assistant = new MapperBuilderAssistant(configuration, "");
        assistant.setCurrentNamespace("com.fresh.mapper");
        TableInfoHelper.initTableInfo(assistant, Dish.class);
    }

    @BeforeEach
    void setUp() {
        dishService = new DishServiceImpl();
        ReflectionTestUtils.setField(dishService, "dishMapper", dishMapper);
        ReflectionTestUtils.setField(dishService, "recommendService", recommendService);
        ReflectionTestUtils.setField(dishService, "seckillSessionResolver", resolver);

        merchantDishService = new MerchantDishServiceImpl();
        ReflectionTestUtils.setField(merchantDishService, "dishMapper", dishMapper);

        when(dishMapper.selectList(any())).thenAnswer(inv -> {
            lastWrapper = inv.getArgument(0);
            return runWhereOnMemoryTable();
        });
        // ≥2 字关键词先走 MATCH/别名，0 命中才回退 LIKE：桩成空集让回退路径成为被测路径
        when(dishMapper.selectIdsByFulltext(any())).thenReturn(List.of());
        when(dishMapper.selectDishIdsByAlias(any())).thenReturn(List.of());
    }

    // ================================================================
    // 一、转义工具本身（顺序问题是这一类实现最易翻车的地方）
    // ================================================================

    @Test
    void escapeLike_三个元字符逐个转义() {
        assertEquals("\\%", SqlLikeUtil.escapeLike("%"), "% 必须成 \\%");
        assertEquals("\\_", SqlLikeUtil.escapeLike("_"), "_ 必须成 \\_");
        assertEquals("\\\\", SqlLikeUtil.escapeLike(BACKSLASH), "\\ 必须成 \\\\");
    }

    @Test
    void escapeLike_先转反斜杠再转百分号_不得二次转义() {
        // 顺序写反的典型翻车：先转 % 得 \%，再把反斜杠翻倍成 \\%，通配符复活
        assertEquals("\\\\\\%", SqlLikeUtil.escapeLike(BACKSLASH + "%"),
                "入参 \\% 必须成 \\\\%（= 字面反斜杠 + 字面百分号），不能成 \\\\\\%（二次转义）");
        assertEquals("100\\%\\_wild\\\\card", SqlLikeUtil.escapeLike("100%_wild" + BACKSLASH + "card"),
                "混合串逐字符按序转义");
    }

    @Test
    void escapeLike_正常关键词逐字不变_防过度转义() {
        assertEquals("肉", SqlLikeUtil.escapeLike("肉"), "中文关键词不得被改动");
        assertEquals("abc123", SqlLikeUtil.escapeLike("abc123"), "字母数字不得被改动");
        assertEquals("", SqlLikeUtil.escapeLike(""), "空串进空串出");
        assertNull(SqlLikeUtil.escapeLike(null), "null 原样回 null（不抛）");
    }

    // ================================================================
    // 二、C 端：通配符按字面匹配（契约 §3 前四行）
    // ================================================================

    @Test
    void C端keyword为百分号_不再返回全库() {
        table = fixtureTable();

        List<Dish> result = dishService.getDishes(null, "%");

        assertEquals(List.of(1L, 6L), idsOf(result),
                "% 必须只命中名字真含 % 的两件，而不是全库 8 件；渲染段=" + rendered());
        assertTrue(result.size() < table.size(),
                "命中数必须小于全表（修复前 keyword=% 实测返回全库）；渲染段=" + rendered());
    }

    @Test
    void C端keyword为下划线_不再返回全库() {
        table = fixtureTable();

        List<Dish> result = dishService.getDishes(null, "_");

        assertEquals(List.of(5L), idsOf(result),
                "_ 必须只命中名字真含下划线的一件；渲染段=" + rendered());
    }

    @Test
    void C端keyword为100百分号_不得命中仅含100的商品() {
        table = fixtureTable();

        List<Dish> result = dishService.getDishes(null, "100%");

        assertEquals(List.of(1L, 6L), idsOf(result),
                "只收名字真含「100%」的两件；「100元组合装」(id=2) 只含 100 不含 %，不得命中；渲染段=" + rendered());
        assertFalse(idsOf(result).contains(2L), "「100元组合装」被命中 = % 仍被当通配符；渲染段=" + rendered());
    }

    @Test
    void C端keyword为反斜杠_不抛异常且按字面处理() {
        table = fixtureTable();

        List<Dish> result = assertDoesNotThrow(() -> dishService.getDishes(null, BACKSLASH));

        assertEquals(List.of(7L), idsOf(result),
                "\\ 必须只命中名字真含反斜杠的一件（不是「转义后吃掉后一个字符」）；渲染段=" + rendered());
    }

    @Test
    void C端通配符关键词_转义后的值真的进了参数表() {
        table = fixtureTable();

        dishService.getDishes(null, "%");
        assertEquals("\\%", onlyLikeParamValue(), "传给 mapper 的 LIKE 参数值必须是已转义的 \\%");

        dishService.getDishes(null, "_");
        assertEquals("\\_", onlyLikeParamValue(), "传给 mapper 的 LIKE 参数值必须是已转义的 \\_");

        dishService.getDishes(null, BACKSLASH);
        assertEquals("\\\\", onlyLikeParamValue(), "传给 mapper 的 LIKE 参数值必须是已转义的 \\\\");
    }

    // ================================================================
    // 三、C 端回归：正常召回与空白全量不变
    // ================================================================

    @Test
    void C端正常关键词_命中与朴素包含一致() {
        table = fixtureTable();

        List<Dish> result = dishService.getDishes(null, "肉");

        // 期望值独立算（不读生产 wrapper）：朴素 contains，即修复前 like(column, kw) 的行为
        assertEquals(naiveContains(table, "肉"), sortedIds(result),
                "正常关键词的召回不得因转义而变；渲染段=" + rendered());
        assertEquals(List.of(4L), idsOf(result), "正向对照：恰好命中鲜嫩鸡胸肉");
    }

    @Test
    void C端空白关键词_仍是全量() {
        table = fixtureTable();

        assertEquals(idsOf(table), idsOf(dishService.getDishes(null, "")),
                "空串 keyword 全量（T-M3-12 语义不变）；渲染段=" + rendered());
        assertEquals(idsOf(table), idsOf(dishService.getDishes(null, "   ")),
                "纯空白 keyword trim 后为空，同样全量；渲染段=" + rendered());
        assertEquals(idsOf(table), idsOf(dishService.getDishes(null, null)),
                "null keyword 全量；渲染段=" + rendered());
        assertTrue(likeParamKey() == null, "空白 keyword 不得渲染出 LIKE 子句；渲染段=" + rendered());
    }

    @Test
    void C端MATCH分支收到的是原始关键词_未转义() {
        // 契约红线：MATCH AGAINST 分支不动。它走的是自写 SQL 的 #{} 参数，不该被 LIKE 转义污染，
        // 否则「100%」在全文侧会被搜成「100\%」这个三段词，语义反而变了
        table = fixtureTable();
        org.mockito.ArgumentCaptor<String> captor = org.mockito.ArgumentCaptor.forClass(String.class);

        dishService.getDishes(null, "100%");

        org.mockito.Mockito.verify(dishMapper).selectIdsByFulltext(captor.capture());
        org.mockito.Mockito.verify(dishMapper).selectDishIdsByAlias(captor.capture());
        assertEquals(List.of("100%", "100%"), captor.getAllValues(),
                "MATCH 与别名精确等值仍收原始 kw（转义只发生在 LIKE 回退路径）");
    }

    // ================================================================
    // 四、商家端：同一口径 + R3' 归属条件不被挤掉
    // ================================================================

    @Test
    void 商家端keyword为百分号_只按字面匹配且归属条件仍在首位() {
        table = fixtureTable();

        List<Dish> result = merchantDishService.list(1L, "all", null, "%");

        assertEquals(List.of(1L, 6L), idsOf(result),
                "商家端与 C 端同口径：% 只命中名字真含 % 的两件；渲染段=" + rendered());
        String segment = rendered();
        assertTrue(segment.startsWith("(merchant_id = #") || segment.matches("^\\(?merchant_id\\s*=.*"),
                "R3' 红线：merchant_id 等值必须是渲染出的第一个条件；渲染段=" + segment);
    }

    @Test
    void 商家端通配符关键词_转义后的值真的进了参数表() {
        table = fixtureTable();

        merchantDishService.list(1L, "all", null, "_");

        assertEquals("\\_", onlyLikeParamValue(), "商家端传给 mapper 的 LIKE 参数值必须是已转义的 \\_");
    }

    @Test
    void 商家端正常关键词与空白关键词_召回不变() {
        table = fixtureTable();

        assertEquals(List.of(4L), idsOf(merchantDishService.list(1L, "all", null, "肉")),
                "正常关键词召回不变；渲染段=" + rendered());
        assertEquals(idsOf(table), idsOf(merchantDishService.list(1L, "all", null, "")),
                "空白 keyword 全量不变；渲染段=" + rendered());
    }

    // ================================================================
    // fixture
    // ================================================================

    /** 8 行内存表：覆盖「名真含 %」「名含 100 但不含 %」「名含 _」「名含反斜杠」「纯中文」五类 */
    private static List<Dish> fixtureTable() {
        return List.of(
                dish(1L, "100%纯果汁"),
                dish(2L, "100元组合装"),
                dish(3L, "冷鲜纯牛奶250ml"),
                dish(4L, "鲜嫩鸡胸肉"),
                dish(5L, "AI_模型玩具"),
                dish(6L, "特价100%"),
                dish(7L, "反斜杠" + BACKSLASH + "测试"),
                dish(8L, "普通商品"));
    }

    private static Dish dish(long id, String name) {
        Dish d = new Dish();
        d.setId(id);
        d.setName(name);
        d.setPrice(new BigDecimal("10.00"));
        d.setSeckill(0);
        d.setAuditStatus(Dish.AUDIT_OK);
        d.setMerchantId(1L);
        return d;
    }

    private static List<Long> idsOf(List<Dish> rows) {
        return rows.stream().map(Dish::getId).toList();
    }

    /** 与 naiveContains 可比的有序 id 集（生产代码按 id desc 输出，比对前统一升序） */
    private static List<Long> sortedIds(List<Dish> rows) {
        return rows.stream().map(Dish::getId).sorted().toList();
    }

    /** 朴素包含：修复前 {@code like(column, kw)} 在「kw 不含通配符」时的语义，作回归基线独立算 */
    private static List<Long> naiveContains(List<Dish> rows, String kw) {
        return rows.stream().filter(r -> r.getName().contains(kw)).map(Dish::getId).sorted().toList();
    }

    // ================================================================
    // 内存表求值：只吃生产代码真渲染出的那段 SQL
    // ================================================================

    /** 把 wrapper 的 LIKE 子句用在内存表上，其余条件（audit_status / merchant_id）按本类已知语义守门 */
    private List<Dish> runWhereOnMemoryTable() {
        String segment = rendered();
        Map<String, Object> params = lastWrapper.getParamNameValuePairs();
        assertFalse(segment.toUpperCase().contains(" OR "),
                "求值器只保证 AND 语义，出现 OR 须显式改写本类而不是猜：segment=" + segment);

        String paramKey = likeParamKey();
        List<Dish> kept = new ArrayList<>();
        for (Dish row : table) {
            if (paramKey == null) {
                kept.add(row); // 无 LIKE 子句 = 空白 keyword 全量语义
                continue;
            }
            String likePattern = likePattern(paramKey, segment, params);
            if (mysqlLike(likePattern, String.valueOf(row.getName()))) {
                kept.add(row);
            }
        }
        return kept;
    }

    /** 从渲染段里取出 LIKE 参数键；没有 LIKE 子句回 null，出现两种以上形态直接失败（不猜） */
    private String likeParamKey() {
        String segment = rendered();
        Matcher concat = CONCAT_LIKE.matcher(segment);
        Matcher plain = PLAIN_LIKE.matcher(segment);
        boolean hasConcat = concat.find();
        boolean hasPlain = plain.find();
        assertFalse(hasConcat && hasPlain, "同一段里出现两种 LIKE 形态，本类不解释：segment=" + segment);
        if (hasConcat) {
            return concat.group(1);
        }
        return hasPlain ? plain.group(1) : null;
    }

    /**
     * 还原真正发给 MySQL 的模式串：
     * CONCAT 形态 = {@code '%' + 参数 + '%'}；MP 原生 like 形态 = 参数本身（值已自带两侧 %）。
     */
    private String likePattern(String paramKey, String segment, Map<String, Object> params) {
        assertTrue(params.containsKey(paramKey),
                "LIKE 占位符没有对应参数值：key=" + paramKey + " params=" + params);
        Object value = params.get(paramKey);
        boolean concatForm = CONCAT_LIKE.matcher(segment).find();
        return concatForm ? "%" + value + "%" : String.valueOf(value);
    }

    /** 唯一一个 LIKE 参数值（用例只喂一个关键词时用它反查「转义后的值真的传给了 mapper」） */
    private String onlyLikeParamValue() {
        String key = likeParamKey();
        assertTrue(key != null, "期望渲染出 LIKE 子句，实际没有；渲染段=" + rendered());
        Object value = lastWrapper.getParamNameValuePairs().get(key);
        assertTrue(value != null, "LIKE 参数值为 null；渲染段=" + rendered());
        return String.valueOf(value);
    }

    private String rendered() {
        return lastWrapper == null ? "<no wrapper>" : lastWrapper.getSqlSegment();
    }

    /**
     * MySQL LIKE 语义求值：{@code %} 匹配任意串（含空）、{@code _} 匹配恰好一个字符、
     * {@code \} 为转义符（转义下一个字符为字面量；模式串末尾孤立反斜杠按字面反斜杠处理）。
     * 大小写敏感比较——本类夹具全为中文与数字，不存在把 ci 行为差异伪装成通过的可能。
     */
    private static boolean mysqlLike(String pattern, String text) {
        return mysqlLike(pattern, 0, text, 0, new HashMap<>());
    }

    private static boolean mysqlLike(String p, int pi, String s, int si, Map<Long, Boolean> memo) {
        long key = ((long) pi << 32) | si;
        Boolean cached = memo.get(key);
        if (cached != null) {
            return cached;
        }
        boolean result;
        if (pi == p.length()) {
            result = si == s.length();
        } else {
            char pc = p.charAt(pi);
            if (pc == '\\' && pi + 1 < p.length()) {
                result = si < s.length()
                        && s.charAt(si) == p.charAt(pi + 1)
                        && mysqlLike(p, pi + 2, s, si + 1, memo);
            } else if (pc == '\\') {
                result = si < s.length()
                        && s.charAt(si) == '\\'
                        && mysqlLike(p, pi + 1, s, si + 1, memo);
            } else if (pc == '%') {
                result = mysqlLike(p, pi + 1, s, si, memo)
                        || (si < s.length() && mysqlLike(p, pi, s, si + 1, memo));
            } else if (pc == '_') {
                result = si < s.length() && mysqlLike(p, pi + 1, s, si + 1, memo);
            } else {
                result = si < s.length()
                        && s.charAt(si) == pc
                        && mysqlLike(p, pi + 1, s, si + 1, memo);
            }
        }
        memo.put(key, result);
        return result;
    }
}

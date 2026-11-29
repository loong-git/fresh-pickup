package com.fresh.common;

/**
 * LIKE 模式串元字符转义（P11-35）：用户输入按<b>字面</b>参与 LIKE 匹配，防通配符注入造成宽召回。
 *
 * <p><b>要解决的问题</b>：MyBatis-Plus 的 {@code like(column, kw)} 把 kw 原样拼进模式串
 * （{@code name LIKE '%kw%'}），不转义 {@code %} / {@code _} / {@code \}。它们是 LIKE 的模式元字符，
 * 于是用户输入 {@code %} 或 {@code _} 等价于「匹配任意串」——{@code GET /api/dishes?keyword=%}
 * 实测返回全库 28 条（应 0 条），{@code keyword=100%} 命中凡名含 {@code 100} 的商品而非「100%」。
 * 注：这不是 SQL 注入（值全程走 {@code #{}} 参数绑定），是检索<b>语义</b>被用户输入改写。</p>
 *
 * <p><b>与 MATCH AGAINST 分支的同族关系</b>：全文检索侧早已剔除 BOOLEAN MODE 运算符
 * （{@code + - > < ( ) ~ * "}，见 {@code DishServiceImpl#getDishes}），本类是 LIKE 回退路径的同类处理——
 * 同一个「用户输入不得改变检索语义」纪律在两种检索语法上的各自落地。</p>
 *
 * <p><b>转义顺序是正确性的一部分</b>：必须先把 {@code \} 自身翻倍，再给 {@code %} / {@code _} 加反斜杠前缀。
 * 反过来先转 {@code %} 会把刚加的反斜杠再翻倍一次（{@code %} → {@code \%} → {@code \\%} = 字面反斜杠 + 通配符），
 * 转义失效且模式串被污染。{@link #escapeLike} 的三次 replace 链即按此顺序书写，勿调整。</p>
 *
 * <p><b>配套前提</b>：调用处的 SQL 使用 MySQL 默认转义符 {@code \}（未显式写 {@code ESCAPE}），
 * 本工具产出的模式串与之匹配。若今后把连接级 {@code sql_mode} 加上 {@code NO_BACKSLASH_ESCAPES}
 * （反斜杠不再是转义符、而是普通字符），本转义会退化为「字面反斜杠 + 通配符」，即本类失效——
 * 现网 {@code @@sql_mode} 为 {@code ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,
 * NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION}，不含该模式（2026-11-29 实测 my.ini）。</p>
 *
 * <p><b>正常输入零影响</b>：不含 {@code %} {@code _} {@code \} 的关键词（中文、字母、数字、空格）
 * 转义前后逐字相同，故召回结果与修复前一致（回归用例锁死，防过度转义）。</p>
 *
 * <p>形态照 {@link PhoneMask} / {@link PasswordUtil}：不可实例化、纯静态、无状态。</p>
 */
public final class SqlLikeUtil {

    /** LIKE 默认转义符（MySQL 未开启 NO_BACKSLASH_ESCAPES 时的模式串转义符） */
    private static final String ESCAPE_CHAR = "\\";

    private SqlLikeUtil() {
    }

    /**
     * 转义 LIKE 模式串元字符：{@code \} → {@code \\}、{@code %} → {@code \%}、{@code _} → {@code \_}。
     *
     * <p>顺序固定：{@code \} 先自身翻倍，后续两处替换新增的反斜杠才不会再被处理。
     * 入参 null 原样回 null（调用方普遍先做 {@code keyword == null ? "" : trim()}，
     * 这里只保证「传 null 不炸」，不对空值语义做额外承诺）。</p>
     *
     * @param kw 用户输入片段（将嵌入 {@code CONCAT('%', kw, '%')} 或 {@code '%' + kw + '%'} 中间）
     * @return 已转义的片段；非元字符字符原样保留
     */
    public static String escapeLike(String kw) {
        if (kw == null) {
            return null;
        }
        return kw.replace(ESCAPE_CHAR, ESCAPE_CHAR + ESCAPE_CHAR)
                .replace("%", ESCAPE_CHAR + "%")
                .replace("_", ESCAPE_CHAR + "_");
    }
}

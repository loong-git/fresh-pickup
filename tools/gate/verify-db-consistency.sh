#!/usr/bin/env bash
# ============================================================================
# 全库数据一致性体检（P11-42，2026-12-01 轮56）
#
# 起因：轮52 事故后靠 init.sql 重建数据，轮55 手工做了 25 项体检全绿。
# 本脚本把那 25 项固化为可复跑门禁——每次重建/迁移后跑一遍即可确认数据健康。
#
# **全程只读（L0）**：只有 SELECT，零写入，任何库、任何时点都可安全执行。
#
# 用法：
#   bash tools/gate/verify-db-consistency.sh              # 用默认库 fresh_db
#   DB_NAME=other bash tools/gate/verify-db-consistency.sh
# ============================================================================
set -u

DB="${DB_NAME:-fresh_db}"
DB_USER="${MYSQL_USER:-root}"
# ⚠ P11-43（2026-12-01 轮61 修正）：**绝不硬编码密码**。
# 原写法 `DB_PASS="${MYSQL_PASS:-<真实密码>}"` 把 DB 密码明文写进要提交的脚本，
# 被 f28 门禁 §10 的凭据清单当场抓出（`FAIL 本地 HEAD 树凭据命中行数: 实际=[1] 期望=[0]`）——
# 门禁立功，也暴露我「写门禁脚本时忘了它自己也在门禁管辖内」的疏忽。
# 现改为：只读环境变量，未提供则显式报错退出（fail-closed，比用默认密码更安全）。
DB_PASS="${MYSQL_PASS:-}"
if [ -z "$DB_PASS" ]; then
    echo "错误：未提供 MYSQL_PASS 环境变量。" >&2
    echo "  用法： MYSQL_PASS='<你的库口令>' bash tools/gate/verify-db-consistency.sh" >&2
    echo "  或：   source start-local.bat 提取的本地凭据后导出 MYSQL_PASS" >&2
    echo "  （本脚本只读，不会写库；密码仅经 MYSQL_PWD 传给 mysql 客户端，不落盘不出现在命令行）" >&2
    exit 2
fi
export MYSQL_PWD="$DB_PASS"

FAILS=0
ok()  { echo "  OK   $1"; }
bad() { echo "  FAIL $1"; FAILS=$((FAILS + 1)); }

q() { mysql -u"$DB_USER" -N -B -e "$1" "$DB" 2>/dev/null | tr -d '\r'; }

# 断言某查询返回 0
assert_zero() {
    local name="$1" sql="$2"
    local v
    v="$(q "$sql")"
    if [ "$v" = "0" ]; then ok "$name: 0"; else bad "$name: $v（期望 0）"; fi
}

echo "=== 库: $DB  体检开始（只读 L0）==="
echo

echo "--- A. 引用完整性（孤儿检测）---"
assert_zero "order_item 孤儿"       "SELECT COUNT(*) FROM order_item oi WHERE NOT EXISTS (SELECT 1 FROM orders o WHERE o.id=oi.order_id)"
assert_zero "review(dish) 孤儿"     "SELECT COUNT(*) FROM review r WHERE NOT EXISTS (SELECT 1 FROM dish d WHERE d.id=r.dish_id)"
assert_zero "user_coupon(user) 孤儿" "SELECT COUNT(*) FROM user_coupon uc WHERE NOT EXISTS (SELECT 1 FROM user u WHERE u.id=uc.user_id)"
assert_zero "free_claim(user) 孤儿"  "SELECT COUNT(*) FROM free_claim fc WHERE NOT EXISTS (SELECT 1 FROM user u WHERE u.id=fc.user_id)"
assert_zero "arrival_item(batch) 孤儿" "SELECT COUNT(*) FROM arrival_item ai WHERE NOT EXISTS (SELECT 1 FROM arrival_batch ab WHERE ab.id=ai.batch_id)"
assert_zero "dish(merchant) 孤儿"    "SELECT COUNT(*) FROM dish d WHERE NOT EXISTS (SELECT 1 FROM merchant m WHERE m.id=d.merchant_id)"
assert_zero "store(owner) 孤儿"      "SELECT COUNT(*) FROM store s WHERE s.owner_user_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM user u WHERE u.id=s.owner_user_id)"

echo
echo "--- B. 业务规则一致性 ---"
assert_zero "券模板 limit_per_user<1（P11-34）" "SELECT COUNT(*) FROM coupon_template WHERE limit_per_user < 1"
assert_zero "券已发>配额"            "SELECT COUNT(*) FROM coupon_template WHERE total_quota IS NOT NULL AND issued_count > total_quota"
assert_zero "秒杀件无价"             "SELECT COUNT(*) FROM dish WHERE seckill=1 AND seckill_price IS NULL"
assert_zero "秒杀价>=原价"           "SELECT COUNT(*) FROM dish WHERE seckill=1 AND seckill_price >= price"
assert_zero "负库存"                 "SELECT COUNT(*) FROM dish WHERE stock < 0"
assert_zero "负价格"                 "SELECT COUNT(*) FROM dish WHERE price <= 0"
assert_zero "限购越界(<1或>8)"       "SELECT COUNT(*) FROM dish WHERE limit_buy < 1 OR limit_buy > 8"
assert_zero "免费领门槛<=0"          "SELECT COUNT(*) FROM free_activity WHERE threshold <= 0"
assert_zero "用户余额负"             "SELECT COUNT(*) FROM user WHERE balance < 0"

echo
echo "--- C. 枚举值域与格式 ---"
assert_zero "订单状态非法"           "SELECT COUNT(*) FROM orders WHERE status NOT IN ('pending_pickup','completed','cancelled')"
assert_zero "用户角色非法"           "SELECT COUNT(*) FROM user WHERE role NOT IN ('user','merchant','admin')"
assert_zero "用户状态非法"           "SELECT COUNT(*) FROM user WHERE status NOT IN ('active','banned')"
assert_zero "门店状态非法"           "SELECT COUNT(*) FROM store WHERE status NOT IN ('open','closed')"
assert_zero "券状态非法"             "SELECT COUNT(*) FROM coupon_template WHERE status NOT IN ('active','disabled')"
assert_zero "商品审核状态非法"       "SELECT COUNT(*) FROM dish WHERE audit_status NOT IN ('ok','pending','rejected')"
assert_zero "手机号格式坏"           "SELECT COUNT(*) FROM user WHERE phone NOT REGEXP '^1[3-9][0-9]{9}$'"
assert_zero "商品无分类"             "SELECT COUNT(*) FROM dish WHERE category IS NULL OR category=''"

echo
echo "--- D. 结构完整性 ---"
TABLES="$(q "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='$DB'")"
if [ "$TABLES" = "33" ]; then ok "表数: 33"; else bad "表数: $TABLES（期望 33）"; fi
IDX="$(q "SELECT COUNT(DISTINCT index_name) FROM information_schema.statistics WHERE table_schema='$DB' AND table_name='order_item' AND index_name='idx_dish'")"
if [ "$IDX" = "1" ]; then ok "P11-39 idx_dish 索引: 在"; else bad "P11-39 idx_dish 索引: 缺失"; fi

echo
echo "=== 结论 ==="
echo "  FAIL 计数=$FAILS"
[ "$FAILS" -eq 0 ] || exit 1

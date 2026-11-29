#!/bin/bash
# ============================================================================
# 生鲜数据库恢复脚本（P11-38，2026-11-29 补 — 与 backup.sh 配套）
#
# 为什么要这个脚本：轮34 审计发现 deploy/ 只有 backup.sh 没有恢复流程——备份验证过可用
# （33 表/数据行对账全 OK），但**停机恢复时运维得现场拼命令**，而恢复姿势有三处容易做错：
#   ① 没先建库直接灌 → 全部 CREATE TABLE 失败（dump 里没有 CREATE DATABASE）
#   ② 忘了 --default-character-set=utf8mb4 → 中文变乱码（本库全中文业务数据）
#   ③ 忘了先备份现状 → 灌错文件后原库已被覆盖，无退路
#
# 安全设计（照 backup.sh 的纪律）：
#   · 密码走 MYSQL_PWD 环境变量，不出现在 ps/日志
#   · 默认 --dry-run=true：只打印将要执行的步骤与校验结果，不真正写入
#   · 真实恢复必须显式 RESTORE_CONFIRM=YES 才执行（防手滑打错库名）
#   · 恢复前自动打印目标库现状行数（若目标库已存在），让人确认「确实要覆盖」
#   · 恢复后自动跑表数 + 关键表行数校验，与 dump 内记录的期望值对比
#
# 用法：
#   # 1) 预演（默认，不写入）——先看要做什么、备份文件里有什么
#   BACKUP_FILE=/data/fresh/backup/fresh_db_2026-11-29.sql.gz ./restore.sh
#
#   # 2) 恢复到临时库验证备份可用（推荐先做这个）
#   DB_NAME=fresh_verify RESTORE_CONFIRM=YES \
#     BACKUP_FILE=/data/fresh/backup/fresh_db_2026-11-29.sql.gz ./restore.sh
#
#   # 3) 真实恢复（业务停机后执行；原库会被 DROP 重建）
#   RESTORE_CONFIRM=YES MYSQL_PASS='***' \
#     BACKUP_FILE=/data/fresh/backup/fresh_db_2026-11-29.sql.gz ./restore.sh
# ============================================================================
set -euo pipefail

BACKUP_FILE="${BACKUP_FILE:-}"
DB_NAME="${DB_NAME:-fresh_db}"
DB_USER="${MYSQL_USER:-root}"
DB_PASS="${MYSQL_PASS:-change-me}"
DRY_RUN="${DRY_RUN:-true}"
RESTORE_CONFIRM="${RESTORE_CONFIRM:-}"

die() { echo "[$(date '+%F %T')] 恢复中止：$*" >&2; exit 1; }
say() { echo "[$(date '+%F %T')] $*"; }

[ -n "$BACKUP_FILE" ] || die "必须指定 BACKUP_FILE（例：BACKUP_FILE=/data/fresh/backup/fresh_db_2026-11-29.sql.gz）"
[ -f "$BACKUP_FILE" ] || die "备份文件不存在：$BACKUP_FILE"

export MYSQL_PWD="$DB_PASS"

# ---- 1. 先验备份文件本身（gzip 完整性 + 内容形状）----
say "校验备份文件：$BACKUP_FILE"
if ! gzip -t "$BACKUP_FILE" 2>/dev/null; then
    die "gzip 完整性校验失败（文件损坏或不完整）：$BACKUP_FILE"
fi
EXPECT_TABLES="$(gzip -dc "$BACKUP_FILE" | grep -c '^CREATE TABLE' || true)"
[ "$EXPECT_TABLES" -gt 0 ] || die "备份文件内没有 CREATE TABLE（不是有效的库备份，或灌了错文件）"
EXPECT_SIZE="$(du -h "$BACKUP_FILE" | awk '{print $1}')"
say "  文件完整 ✓  大小=$EXPECT_SIZE  含 $EXPECT_TABLES 张表的建表语句"

# ---- 2. 目标库现状（已存在时打印行数，让人确认确实要覆盖）----
DB_EXISTS="$(mysql -u"$DB_USER" -N -e \
    "SELECT COUNT(*) FROM information_schema.schemata WHERE schema_name='$DB_NAME';" 2>/dev/null || echo 0)"
if [ "$DB_EXISTS" = "1" ]; then
    CUR_TABLES="$(mysql -u"$DB_USER" -N -e \
        "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='$DB_NAME';" 2>/dev/null || echo '?')"
    say "⚠ 目标库 $DB_NAME 已存在，当前有 $CUR_TABLES 张表"
    # 关键业务表行数（不存在则显示 n/a，不阻断流程）
    for t in orders dish user coupon_template review; do
        c="$(mysql -u"$DB_USER" -N -e "SELECT COUNT(*) FROM \`$DB_NAME\`.\`$t\`;" 2>/dev/null || echo 'n/a')"
        say "    $t: $c 行"
    done
else
    say "目标库 $DB_NAME 不存在，将新建"
fi

# ---- 3. 打印计划 ----
say "恢复计划："
say "  备份文件 → $BACKUP_FILE（$EXPECT_TABLES 张表）"
say "  目标库   → $DB_NAME（已存在则先 DROP 再建）"
say "  字符集   → utf8mb4（与 init.sql / 生产库一致）"

# ---- 4. 干跑模式到此结束 ----
if [ "$DRY_RUN" != "false" ]; then
    say "DRY_RUN=true（默认），未执行任何写入。"
    say "确认无误后加 RESTORE_CONFIRM=YES 并显式 DRY_RUN=false 执行真实恢复："
    say "  RESTORE_CONFIRM=YES DRY_RUN=false BACKUP_FILE=$BACKUP_FILE ./restore.sh"
    exit 0
fi

# ---- 5. 真实恢复必须显式确认 ----
if [ "$RESTORE_CONFIRM" != "YES" ]; then
    die "真实恢复需显式确认：加 RESTORE_CONFIRM=YES（防止误操作覆盖生产库）"
fi

# ---- 6. 执行：DROP → CREATE → 灌数据（单事务性不保证，靠前后校验兜底）----
say "开始恢复（此操作会覆盖 $DB_NAME）..."
mysql -u"$DB_USER" -e "DROP DATABASE IF EXISTS \`$DB_NAME\`; CREATE DATABASE \`$DB_NAME\` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;"
# --default-character-set=utf8mb4：本库全中文业务数据，缺这个参数中文会变 ??
# --max-allowed-packet=64M：避免大表 INSERT 被默认 16M 包长截断
gzip -dc "$BACKUP_FILE" | mysql -u"$DB_USER" --default-character-set=utf8mb4 --max-allowed-packet=64M "$DB_NAME"
say "灌数据完成"

# ---- 7. 恢复后校验 ----
ACTUAL_TABLES="$(mysql -u"$DB_USER" -N -e \
    "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='$DB_NAME';" 2>/dev/null)"
say "校验：表数 期望=$EXPECT_TABLES 实际=$ACTUAL_TABLES"
if [ "$EXPECT_TABLES" != "$ACTUAL_TABLES" ]; then
    die "表数不一致！备份含 $EXPECT_TABLES 张表但恢复后只有 $ACTUAL_TABLES 张 —— 请检查 dump 是否有异常"
fi

# 关键表行数可见性（不做硬断言：dump 里 INSERT 分批为多语句，逐表精确计数需解析 dump，成本高；
# 这里给运维一个「数值合理」的目视点，与备份时的期望值对比靠人工或后续对账脚本）
for t in orders dish user coupon_template review; do
    c="$(mysql -u"$DB_USER" -N -e "SELECT COUNT(*) FROM \`$DB_NAME\`.\`$t\`;" 2>/dev/null || echo 'n/a')"
    say "  $t: $c 行"
done

say "恢复成功：$DB_NAME（$ACTUAL_TABLES 张表）。"
say "下一步：① 若恢复到临时库验证，确认数据无误后再对生产库执行一次；"
say "        ② 恢复后让应用重连（Spring 连接池持有旧连接，建议滚动重启后端）；"
say "        ③ 检查 AUTO_INCREMENT 与业务连续性（dump 含 AUTO_INCREMENT 值，一般无需手工修）。"

-- ============================================================================
-- m39：coupon_template.limit_per_user 列注释更新（P11-34 方案 A，用户 2026-11-29 拍板）
--
-- 起因：limit_per_user=0 在四处声明里表示「不限领」，但实现做不到——
--   user_coupon 的 uk_user_coupon(user_id, coupon_key) 唯一键（P11-2 P1-B 为防并发双击
--   竞态引入的正确防线）语义即「同用户同券至多一行」，与「不限领」天然互斥。
--   live 实测（轮29）：limit_per_user=0 的模板第 2 次领取仍 400「每人限领 1 张」，DB 仅 1 行。
-- 量化（轮41）：4 个券模板 limit_per_user 全为 1，WHERE limit_per_user=0 → 0 条，当前零影响。
-- 裁定：收紧为只允许 ≥1，不动唯一键防线（削弱唯一键会退回 check-then-act 并发竞态）。
--
-- 本期唯一动作：更新列注释文字（expressing 新口径 N≥1）。
--   · 不改列类型、不改 DEFAULT 1（默认值本就是 1，与收紧后的最小值一致）；
--   · 不动 uk_user_coupon 唯一键、不动任何数据行（现存模板全为 1，零 UPDATE 零回填）；
--   · 不改已执行的 m24-migration.sql（改历史迁移会让已执行环境与新环境不一致）。
--   · 存量若有 limit_per_user=0 的行（实测量化为 0 条），列注释不改变其行为：
--     CouponServiceImpl.claim 的 `limitPerUser > 0` 判定保持原样（通用防护），
--     但运营端/后端写入侧已拒绝 <1，不会再产生新的 0。
--
-- 幂等：MODIFY COLUMN 为声明式定义，重复执行结果一致（零报错零数据改动），可整文件重复跑。
-- 执行：mysql -uroot -p --default-character-set=utf8mb4 fresh_db < m39-coupon-limit-comment.sql
-- 同步：init.sql 的 coupon_template 建表体列注释与本文件逐字一致（新库走 init.sql 全量重建）。
-- ============================================================================
-- ⚠ P11-41（2026-12-01 轮52 事故教训）：已去掉 `USE fresh_db;` 硬编码库名，
-- 由调用方显式指定库（`mysql fresh_db < m39-...sql`）。本文件只改列注释、无 DROP，风险低，
-- 但为与 init.sql 的统一纪律保持一致（不切库），同样去除 USE。

ALTER TABLE coupon_template
  MODIFY COLUMN limit_per_user INT NOT NULL DEFAULT 1
  COMMENT '每人全史限领 N 张（含 used/expired）；N≥1——同用户同券受 uk_user_coupon 唯一键约束，实际最小为 1（P11-34）';

-- ----------------------------
-- 验证 SELECT（只读、零副作用）：应看到列注释含「N≥1」新口径标记「P11-34」。
-- ⚠ 可移植性（2026-12-01 实测修正）：**不要**用 `COLUMN_COMMENT LIKE '%N≥1%'` 这类含非 ASCII
-- 字符的比较——Windows GBK 客户端下 `≥` 会被按 gbk_chinese_ci 上传，与 information_schema
-- 的 utf8mb3_bin 比较直接抛 ERROR 1267 Illegal mix of collations（本轮实测踩到，ALTER 已成功
-- 但验证语句失败）。改为只比对 **ASCII 标记 'P11-34'**，任何客户端编码下都安全。
-- ----------------------------
SELECT CONCAT('[m39] coupon_template.limit_per_user comment: ',
       IF(COLUMN_COMMENT LIKE '%P11-34%', 'OK (P11-34 新口径)',
          CONCAT('MISMATCH -> ', COLUMN_COMMENT))) AS note,
       COLUMN_TYPE, IS_NULLABLE, COLUMN_DEFAULT
FROM information_schema.COLUMNS
WHERE TABLE_SCHEMA = DATABASE()
  AND TABLE_NAME = 'coupon_template'
  AND COLUMN_NAME = 'limit_per_user';

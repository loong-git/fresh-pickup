-- ============================================================================
-- m38：order_item.dish_id 索引补齐（P11-39，2026-11-29 轮37 索引审计）
--
-- 起因：轮37 用 information_schema 检出 11 个无索引的 _id 列，EXPLAIN 逐个实测后
-- 只有 order_item.dish_id 命中「有真实高频查询路径 + 数据量会增长」两个条件：
--
--   OrderItemMapper#countByUserIdAndDishId（购买关系校验，C 端评价资格）
--     SELECT COUNT(*) FROM order_item oi JOIN orders o ON oi.order_id = o.id
--     WHERE o.user_id = ? AND oi.dish_id = ?
--
--   EXPLAIN 实测（80 行数据）：
--     order_item: type=ALL, key=NULL, rows=80, Extra=Using where   ← 全表扫描
--
-- orders.user_id 已有 idx_user_id（实测 SHOW INDEX 确认），故唯一缺口是本索引。
--
-- 影响：当前数据量 80 行无感；数据增长到万级后，用户每次点「评价」都扫全表。
--       属前瞻性修复，收益在数据增长后兑现。
--
-- 为什么单列足够：查询对 dish_id 是等值（= ?）、order_id 只作 JOIN 连接键
--   （已由既有 idx_order_id 覆盖），无需复合索引。
--
-- 幂等：先查 information_schema 再决定是否建（重复执行安全）。
-- ============================================================================

SET @idx_exists := (
    SELECT COUNT(*) FROM information_schema.STATISTICS
    WHERE TABLE_SCHEMA = DATABASE()
      AND TABLE_NAME = 'order_item'
      AND INDEX_NAME = 'idx_dish'
);

SET @ddl := IF(@idx_exists = 0,
    'ALTER TABLE order_item ADD INDEX idx_dish (dish_id)',
    'SELECT ''idx_dish 已存在，跳过'' AS notice');

PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

-- 验证（执行后应看到 key=idx_dish 且 type=ref）
-- EXPLAIN SELECT COUNT(*) FROM order_item oi JOIN orders o ON oi.order_id = o.id
--   WHERE o.user_id = 2 AND oi.dish_id = 5;

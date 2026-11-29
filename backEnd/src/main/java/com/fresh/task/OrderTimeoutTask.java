package com.fresh.task;

import com.fresh.service.OrderService;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

/**
 * 未支付订单超时自动关单调度（T-超时关单，@EnableScheduling 在 FreshApplication 开启）：
 * - fixedDelay：上轮跑完再计时，轮次不重叠；initialDelay 等一个间隔再首扫，避开启动期竞争；
 * - 扫描/关单/回补口径全部在 OrderServiceImpl#closeTimeoutOrders（状态机条件更新保证
 *   与手动取消/支付并发下只关一次，已支付订单绝不触碰），本类只负责调度与结果日志；
 * - P11-3 R5：closeTimeoutOrders 单轮带 LIMIT 200 分批、每单独立事务，本调度不再做轮内
 *   循环清空——积压超过一批时，未扫完的剩余单由下一轮（60 秒后）自然续扫，批间让出连接与行锁；
 * - 异常不打断调度：Spring 默认 ErrorHandler 会记录 ERROR 日志，下一轮照常执行。
 */
@Slf4j
@Component
public class OrderTimeoutTask {

    /** 扫描间隔（毫秒）：60 秒；生产可调大（如 300_000=5 分钟，足以覆盖 30 分钟超时口径），按运营节奏改这里 */
    private static final long SCAN_INTERVAL_MS = 60_000L;

    @Autowired
    private OrderService orderService;

    @Scheduled(fixedDelay = SCAN_INTERVAL_MS, initialDelay = SCAN_INTERVAL_MS)
    public void closeTimeoutOrders() {
        int closed = orderService.closeTimeoutOrders();
        // P11-36 方案 A（轮41 量化后采用）：**每轮恒定打一行**，不再只在 closed>0 时打——
        // 原写法在无超时单时完全静默（实测启动后 3 分钟零日志，无法从日志判断任务是否在跑），
        // 而调度器静默楔死是真实发生过的失效模式（同机另一项目实测 order-scheduler 71 分钟零执行）。
        // 恒定输出让日志有心跳节奏，运维可 grep 判断任务活性；60s 一行（约 1440 行/天）成本可接受。
        // 若后续采用 P11-36 方案 B（内存 lastRunAt + /api/admin/task-health 端点），此行可降回 debug 级。
        log.info("超时关单扫描: closed={}", closed);
    }
}

package com.fresh.task;

import com.fresh.service.RateLimitHitService;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.context.event.ApplicationReadyEvent;
import org.springframework.context.event.EventListener;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

import java.time.LocalDateTime;

/**
 * 限流命中日志每日清理调度（F-121 §2，照 OrderTimeoutTask 模式，@EnableScheduling 在 FreshApplication 开启）：
 * - cron 每日一次（03:30 运营低峰，写死常量——契约 §4 红线不新增 yml 键）；
 * - 删除口径钉在 RateLimitHitMapper#deleteByHitTimeBefore：DELETE WHERE hit_time &lt; cutoff
 *   （cutoff = 现在 − 30 天），只动窗口外旧行、30 天内一行不碰；删除行数进本类日志（一行含行数）；
 * - P11-44：两个触发点共用同一套清理（私有 run(trigger)）——① cron 每日 03:30（trigger=cron）；
 *   ② 启动完成补跑一次（trigger=startup，@EventListener(ApplicationReadyEvent.class)）。
 *   补跑原因：cron 只认 03:30 那一刻、错过不补——2026-12-19 实测库里 282 行中 61 行已超 30 天
 *   （后端 12-01~12-19 从未在 03:30 运行过，过期行原样留存），dev / 非常驻环境实际永不清理；
 *   补跑后「30 天外的行至多存活到启动完成」；
 * - 异常口径两条路径不同：cron 路径不兜——Spring 默认 ErrorHandler 会记录 ERROR 日志，下一日照常执行；
 *   启动路径必须自己兜——ApplicationReadyEvent 监听器抛出的异常会从 SpringApplication.run 冒出、
 *   导致启动失败，观测表的清理绝不能拖垮启动（catch 后只记 ERROR，下一次 cron 照常）。
 */
@Slf4j
@Component
public class RateLimitHitCleanupTask {

    /** 保留窗口（天）：契约 §2 定稿 30 天 */
    private static final int RETENTION_DAYS = 30;

    /** 每日 03:30 清理（cron 六位：秒 分 时 日 月 周） */
    private static final String DAILY_CRON = "0 30 3 * * ?";

    @Autowired
    private RateLimitHitService rateLimitHitService;

    /**
     * 触发点 ①：cron 每日 03:30（P11-44 D1——签名与可见性不变，单测直接调用）。
     * 不加 try/catch：异常由 Spring 调度器 ErrorHandler 记 ERROR，下一日照常。
     */
    @Scheduled(cron = DAILY_CRON)
    public void cleanupExpiredHits() {
        run("cron");
    }

    /**
     * 触发点 ②：启动完成补跑一次（P11-44 D2/D4）。
     * cron 只认 03:30 那一刻、错过不补：2026-12-19 实测 282 行里 61 行已超 30 天，
     * 因后端 12-01~12-19 从未在 03:30 运行过而一直没被清。
     * 必须自己兜异常：ApplicationReadyEvent 监听器抛出的异常会从 SpringApplication.run 冒出、
     * 导致启动失败——观测表的清理绝不能拖垮启动，失败只记 ERROR（带堆栈），下一次 cron 照常。
     */
    @EventListener(ApplicationReadyEvent.class)
    public void cleanupOnStartup() {
        try {
            run("startup");
        } catch (Exception e) {
            log.error("限流命中日志启动补跑失败（不影响启动；下一次 cron 照常）", e);
        }
    }

    /** 两条触发路径共用（P11-44 D3，trigger 取值 cron / startup）：cutoff = 现在 − 30 天 → DELETE → 一行日志含删除行数与触发来源 */
    private void run(String trigger) {
        LocalDateTime cutoff = LocalDateTime.now().minusDays(RETENTION_DAYS);
        int deleted = rateLimitHitService.deleteHitsBefore(cutoff);
        log.info("限流命中日志清理完成: cutoff={}, deleted={}, trigger={}", cutoff, deleted, trigger);
    }
}
